---
name: issue-board-setup
description: "Set up the current GitHub repository for the issue-planner, issue-executor, experiment-planner and execute-experiment-issue skills: write .github/experiments.yml, the issue templates and the experiment log, create the labels, and create or connect a GitHub Project board with Planned / In progress / In review statuses. Safe to re-run: it only adds what is missing. Use for 'set up the issue board', 'set up issue planning in this repo', or when another of those skills reports that .github/experiments.yml is missing."
argument-hint: "[dev | experiments | both]"
---

# Issue Board Setup

Prepare one repository so the four planning and execution skills can run in it:

- `issue-planner` and `issue-executor` (bugs, features, tasks)
- `experiment-planner` and `execute-experiment-issue` (experiments)

They need a configuration file, issue templates, labels, and a GitHub Project board whose status field has
an option for each of three stages: planned, in progress, and in review. This skill creates whichever of
those are missing. It never overwrites an existing file or value without the user's approval, so it is safe
to re-run on a repository that is already partly set up.

Files bundled with this skill are in its `assets/` folder, inside this skill's base directory
(`~/.claude/skills/issue-board-setup/` when installed with this repository's `install.sh`):
`experiments.yml`, `dev-issue.md`, `experiment-proposal.md`, `experiments-README.md`, `experiments-log.md`.

Use only direct `gh api --hostname <host>` REST and GraphQL calls for GitHub; never use high-level
`gh issue`, `gh pr`, or `gh project` commands. Pass string GraphQL variables with `-f`, numbers with `-F`.

## S1: Check prerequisites

1. `MAIN=$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")` is the main checkout. Stop if
   this is not a git repository.
2. Read the `origin` remote (`git -C "$MAIN" remote get-url origin`) and derive the host, owner and repo
   (`git@github.com:owner/repo.git` and `https://github.com/owner/repo` both give `github.com`, `owner`,
   `repo`). Stop if there is no `origin` remote or it is not a GitHub host; tell the user to push the
   repository to GitHub first.
3. Check `gh` is installed and logged in to that host (`gh auth status -h <host>`). If not, tell the user to
   run `gh auth login -h <host>` (they can type `! gh auth login -h <host>` in Claude Code) and stop.
4. Check the token can write Project boards. Read the scopes with
   `gh api --hostname <host> -i user | grep -i '^x-oauth-scopes'`. The list must contain `project` as its own
   entry (`read:project` is not enough). If the header is absent (a fine-grained token), skip this check;
   a later GraphQL error will show any missing permission. If `project` is missing, tell the user to run
   `gh auth refresh -h <host> -s project` (or `! gh auth refresh -h <host> -s project`), and stop until it
   is done.
5. Read the repository (`GET repos/<owner>/<repo>`): note `default_branch`, `has_issues`, and `owner.type`
   (`User` or `Organization`). If `has_issues` is false, ask the user whether to enable Issues
   (`PATCH repos/<owner>/<repo>` with `has_issues=true`); stop if they decline.

## S2: Read what already exists

1. If `$MAIN/.github/experiments.yml` exists, read it and keep every value it already has. Only missing keys
   are added in S5.
2. Note which of these exist: `.github/ISSUE_TEMPLATE/dev-issue.md`,
   `.github/ISSUE_TEMPLATE/experiment-proposal.md`, `<experiments_dir>/README.md`, `<experiments_dir>/log.md`,
   and a `.gitignore` entry covering `<drafts_dir>/`.
3. Choose the workflows: the argument (`dev`, `experiments`, or `both`), otherwise ask the user, with `both`
   as the suggestion. The configuration file always gets every key, because each skill reads a few keys of
   the other workflow; the choice only decides which templates and folders are created.

## S3: Choose the commands

1. **Test command** (`defaults.test_command`): the command CI runs for the test suite. Read the CI workflows
   (`.github/workflows/*.yml`), `AGENTS.md`, `CLAUDE.md`, the README, and the build files (`pyproject.toml`,
   `uv.lock`, `package.json`, `Cargo.toml`, `go.mod`, `Makefile`) and propose the command they show. Never
   invent one the repository does not support: if nothing shows how tests run, ask the user.
2. **Setup command** (`defaults.setup_command`, optional): the command that installs dependencies into a
   fresh checkout, e.g. `uv sync`, `npm ci`, `cargo fetch`. Propose it from the same files, or propose
   leaving it out when the repository needs no setup.

Ask the user to confirm or correct both in one message.

## S4: Project board

Ask the user whether to create a new Project board for this repository or use an existing one (by number,
owned by the repository owner or by another user or organization they name). Suggest a new board titled
`<repo>` when the repository has none.

Look up the owner's node ID and the repository's node ID:

```bash
gh api --hostname <host> graphql -f owner=<project owner> -f repo=<repo> -f repoOwner=<owner> -f query='
query($owner:String!,$repoOwner:String!,$repo:String!){
  repositoryOwner(login:$owner){ id __typename }
  repository(owner:$repoOwner,name:$repo){ id } }'
```

**New board:**

```bash
gh api --hostname <host> graphql -f owner=<ownerId> -f repo=<repositoryId> -f title='<title>' -f query='
mutation($owner:ID!,$repo:ID!,$title:String!){
  createProjectV2(input:{ownerId:$owner,repositoryId:$repo,title:$title}){
    projectV2{ id number url } } }'
```

**Existing board:** resolve it by number (never list or guess boards):

```bash
gh api --hostname <host> graphql -f owner=<project owner> -F n=<number> -f query='
query($owner:String!,$n:Int!){
  repositoryOwner(login:$owner){ ... on ProjectV2Owner { projectV2(number:$n){ id number title url
    field(name:"Status"){ ... on ProjectV2SingleSelectField { id options { id name color description } } }
  } } } }'
```

When the configuration already names a `project.status_field`, query that field instead of `Status`
(here and below). Stop and report if the board is not found. If the board is not yet linked to the repository, link it so it shows
on the repository's Projects tab (`linkProjectV2ToRepository(input:{projectId,repositoryId})`).

**Status options.** Read the `Status` field's options (the query above, for a new board too). The workflow
needs three of them:

| Key | Meaning | Suggested option |
|---|---|---|
| `planned` | the planner filed the Issue | `Todo` on a new board, otherwise an existing backlog-like option |
| `in_progress` | an executor claimed it | `In Progress` |
| `review` | an executor opened the PR | `In review` |

Map each key to an existing option when one fits (show the user the mapping). For any key with no fitting
option, propose a new option name, and on approval add it while keeping every existing option. Pass each
existing option back with its `id`, `name`, `color` and `description` so items keep their status, and the
new option without an `id`:

```bash
gh api --hostname <host> graphql --input options.json   # {"query": "...", "variables": {...}}
```

with the query
`mutation($field:ID!,$opts:[ProjectV2SingleSelectFieldOptionInput!]!){ updateProjectV2Field(input:{fieldId:$field,singleSelectOptions:$opts}){ projectV2Field{ ... on ProjectV2SingleSelectField{ options{ id name } } } } }`.
Use the colors `GRAY` for a planned option, `YELLOW` for in progress, and `PURPLE` for review; the
description may be empty. If the mutation fails, give the user the board URL and the option names to add by
hand under the board's Status field settings, and continue once they confirm.

If a GraphQL call returns `INSUFFICIENT_SCOPES`, stop and tell the user to run
`gh auth refresh -h <host> -s project`.

## S5: Write the files

Prepare every file first, then show the user the list (path, created or changed) and the full
`experiments.yml`, and ask for one approval before writing.

1. **`.github/experiments.yml`** from `assets/experiments.yml`: replace each `{{...}}` placeholder (host,
   owner, repo, Project owner, number and title, the three status option names, the test and setup
   commands). Remove the `setup_command` line and its comment when there is none. When the file already
   exists, add only the missing keys and leave existing values and comments as they are.
2. **Dev workflow:** `.github/ISSUE_TEMPLATE/dev-issue.md` from `assets/dev-issue.md`. Its front matter
   `title` must equal `dev_issues.title_prefix`.
3. **Experiment workflow:** `.github/ISSUE_TEMPLATE/experiment-proposal.md` from
   `assets/experiment-proposal.md` (front matter `title` equal to `title_prefix`, `labels` equal to
   `label`), `<experiments_dir>/README.md` from `assets/experiments-README.md`, and `<experiments_dir>/log.md`
   from `assets/experiments-log.md`. When `experiments_dir` is not `experiments`, replace `experiments/` in
   the README's paths with the configured directory.
4. **`.gitignore`:** add `<drafts_dir>/` (default `.issue-drafts/`) if it is not already ignored
   (`git -C "$MAIN" check-ignore -q <drafts_dir>/x` fails).

Never overwrite an existing template, README or log. If one exists and differs from the asset, leave it and
tell the user how it differs; the skills read the repository's copy, and they depend on its section headings
(`## Execution Plan`, `### Code Changes`, and so on), so warn if a heading the asset has is missing.

## S6: Labels

For each label below, check it (`GET repos/<owner>/<repo>/labels/<name>`) and create the missing ones
(`POST repos/<owner>/<repo>/labels` with `name`, `color`, `description`):

| Workflow | Name (from the config) | Color | Description |
|---|---|---|---|
| dev | `dev_issues.ready_label` | `0e8a16` | Development Issue ready for issue-executor |
| dev | `bug` | `d73a4a` | Something isn't working |
| dev | `enhancement` | `a2eeef` | New feature or request |
| dev | `documentation` | `0075ca` | Improvements or additions to documentation |
| experiments | `label` | `5319e7` | Experiment planned for execute-experiment-issue |

## S7: Commit

Ask the user how to land the files, suggesting the first option:

- commit them on a new branch `chore/issue-board-setup`, push it, and open a PR against the default branch
  (`POST repos/<owner>/<repo>/pulls`, not a draft); or
- commit them directly on the current branch without pushing; or
- leave them uncommitted.

The skills read the configuration from the main checkout's working tree, so they work as soon as the files
exist locally. GitHub only offers the issue templates on its "New issue" page after they reach the default
branch.

## S8: Report

Tell the user:

- the Project board URL and the three status option names it uses;
- the files written and labels created, and the PR URL if one was opened;
- the next steps: plan work with `issue-planner` (or `experiment-planner`), order Issues on the board, then
  run them with `issue-executor` (`implement #<n>`) or `execute-experiment-issue` (`execute #<n>`).
