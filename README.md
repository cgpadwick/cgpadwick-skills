# cgpadwick-skills

Skills for planning work as GitHub Issues and having an agent carry out each Issue on its own,
from an approved plan to a pull request ready for review.

## The skills

| Skill | What it does | Example |
|---|---|---|
| `issue-board-setup` | Prepares a repository for the other four skills: config file, issue templates, labels, and a GitHub Project board. Run it once per repository. | `/issue-board-setup` |
| `issue-planner` | Plans a bug fix, feature, or task with you and files it as a GitHub Issue on the board. | `/issue-planner deep dive the CSV export drops the header row` |
| `issue-executor` | Implements one planned Issue: writes the tests and the code in a separate git worktree, runs the tests, has a separate subagent review the change, fixes the problems the review finds, and opens a PR that closes the Issue. | `/issue-executor #42` |
| `experiment-planner` | Plans an experiment (benchmark, spike, data analysis) with you and files it as a GitHub Issue on the board. | `/experiment-planner deep dive Is library B faster than library A?` |
| `execute-experiment-issue` | Runs one planned experiment: makes any code changes and has them reviewed and fixed, runs every variant, saves the raw results, posts a comparison on the Issue, and opens a PR with the results and a write-up. | `/execute-experiment-issue #43` |

You can also ask in plain words ("plan a fix for ...", "implement #42"); Claude picks the matching skill.

## How the workflow runs

1. **Plan.** The planner reads the code, checks for duplicate Issues, drafts the Issue, and files it after
   you approve the draft. It adds the Issue to the Project board in the "planned" column.
   - The default (shallow) mode drafts the Issue quickly.
   - **Deep dive** mode (`deep dive <request>` or `deep dive #42`) asks you one question at a time,
     investigates a bug down to a likely root cause, proposes two or three approaches, and writes an
     Execution Plan detailed enough for the executor. For dev Issues, the planner adds the `agent-ready`
     label only when the plan passes the executor's readiness check.
2. **Order.** You order the Issues on the board. The skills never set priorities.
3. **Execute.** The executor repeats the plan back to you and asks for approval once. After that it asks no
   more questions. It assigns the Issue to you, moves the card to "In progress", creates a branch and a git
   worktree, writes the tests and code, runs the planned checks, pushes, has the change reviewed and fixes
   what the review finds, opens the PR, and moves the card to "In review".
4. **Review.** You review and merge the PR. The executors never merge, close Issues, or push to the default
   branch.

The executors only run checks on the local machine. They stop instead of using remote or rented compute,
submitting cluster jobs, deploying, or starting long-running jobs such as training runs.

### Code review before the PR

Before an executor opens a PR, it starts a separate subagent to review the change. The subagent gets the
diff, the plan from the Issue, and a checklist, but not the executor's own notes, so it reads the code
without the executor's assumptions. It looks for bugs, unmet acceptance criteria, missing or weakened
tests, changes outside the plan's scope, and broken `AGENTS.md` or `CLAUDE.md` rules. For experiments it
also looks for code that would make a variant measure something other than what the plan says.

The executor checks each finding against the code, fixes the real ones that fit within the plan's
**Code Changes** and **Out of Scope**, re-runs the tests, and pushes the fixes. If the fixes changed code, a
second subagent reviews the whole change again; there is no third round. The PR body lists every finding
and what happened to it: fixed (with the commit), rejected (with the reason), already present before the
change, or not fixed because the fix is outside the plan. If a real finding means the change behaves
wrongly, misses an acceptance criterion, or breaks a repository rule, and the fix is outside the plan, the
executor stops instead of opening the PR.

`issue-executor` reviews after it pushes the implementation and before it opens the PR.
`execute-experiment-issue` reviews before it runs any variant, so the results come from the reviewed code.

### Resuming

The executors record each finished step in a hidden marker comment on the Issue. If a run stops or is
interrupted, `resume #42` continues from the last finished step. `execute-experiment-issue list` shows your
experiments that are part-way through.

## Requirements

- One of [Claude Code](https://code.claude.com), OMP, Codex, OpenCode, or Hermes.
- git, and a repository hosted on GitHub.
- The [GitHub CLI](https://cli.github.com) (`gh`), logged in, with a token that has the `repo` and `project`
  scopes. Add the `project` scope with:

  ```bash
  gh auth refresh -h github.com -s project
  ```

- A GitHub Project board for each repository. `issue-board-setup` can create one or connect an existing one.

## Install

Both installers detect `claude`, `omp`, `codex`, `opencode`, and `hermes` executables on `PATH`. They put one
link or marked copy per skill in each detected agent's user skill directory.

### Bash / Git Bash

```bash
git clone https://github.com/cgpadwick/cgpadwick-skills.git
cd cgpadwick-skills
./install.sh
```

### PowerShell (Windows)

```powershell
git clone https://github.com/cgpadwick/cgpadwick-skills.git
cd cgpadwick-skills
.\install.ps1
```

If your execution policy blocks scripts, run `powershell.exe -ExecutionPolicy Bypass -File .\install.ps1` for this
invocation rather than changing the machine-wide policy.

| Agent | User skill directory |
|---|---|
| Claude Code | `$CLAUDE_CONFIG_DIR/skills/` or `~/.claude/skills/` |
| OMP | `~/.omp/agent/skills/` |
| Codex | `${CODEX_HOME:-~/.codex}/skills/` |
| OpenCode | `${XDG_CONFIG_HOME:-~/.config}/opencode/skills/` |
| Hermes | `${HERMES_HOME:-~/.hermes}/skills/` |

For a Hermes profile, set `HERMES_HOME` to `~/.hermes/profiles/<profile>` or use an explicit destination.

| Action | Bash | PowerShell |
|---|---|---|
| Install links when supported | `./install.sh` | `.\install.ps1 -Link` |
| Install marked copies | `./install.sh --copy` | `.\install.ps1 -Copy` |
| List installations | `./install.sh --list` | `.\install.ps1 -List` |
| Uninstall managed skills | `./install.sh --uninstall` | `.\install.ps1 -Uninstall` |
| Overwrite foreign skills | `./install.sh --force` | `.\install.ps1 -Force` |
| Explicit destination | `./install.sh --dest DIR` | `.\install.ps1 -Dest DIR` |
| Dry run | `./install.sh --dry-run` | `.\install.ps1 -DryRun` |

The Bash installer uses symlinks when available and falls back to marked copies if symlink creation fails. The
PowerShell installer uses junctions on Windows and symbolic links elsewhere, with the same marked-copy fallback.
Use the copy option explicitly when you want updates to require a reinstall after `git pull`.

If no supported executable is found, the installer falls back to Claude Code. The skill instructions are still
written with Bash-based workflow examples; the installers do not translate those instructions into PowerShell.

The Bash installer also checks that `git` and `gh` are installed, that `gh` is logged in, and that its token has
the `project` scope.

## Set up a repository

Open Claude Code in the repository and run `/issue-board-setup` (or say "set up the issue board"). It:

1. reads the GitHub owner and repository name from the `origin` remote;
2. proposes the test command (and an optional setup command for new worktrees) from your CI workflows and
   build files, and asks you to confirm them;
3. creates a Project board linked to the repository, or connects an existing one by number, and makes sure
   its Status field has options for planned, in progress, and in review;
4. shows you the files it will write and asks for approval:
   - `.github/experiments.yml` — the configuration all the skills read;
   - `.github/ISSUE_TEMPLATE/dev-issue.md` and `.github/ISSUE_TEMPLATE/experiment-proposal.md`;
   - `experiments/README.md` and `experiments/log.md` — the conventions and index for experiment write-ups;
   - a `.gitignore` entry for `.issue-drafts/`, where deep dive drafts are kept;
5. creates the labels (`agent-ready`, `experiment`, and `bug`, `enhancement`, `documentation` if missing);
6. asks whether to commit the files on a branch and open a PR, commit them directly, or leave them
   uncommitted.

It never overwrites an existing file, so you can re-run it to add pieces that are missing.

## Configuration

All repository-specific values live in `.github/experiments.yml` in the repository; the skills contain none.
The file is named after the experiment workflow, which came first, but it configures both workflows.

| Key | Used for |
|---|---|
| `github.host`, `github.owner`, `github.repo` | The repository the skills file Issues and PRs in. |
| `project.owner`, `project.number` | The Project board (user or organization login, and board number). |
| `project.status_field`, `project.statuses.planned` / `in_progress` / `review` | The Status field and the option names for each stage. |
| `dev_issues.title_prefix`, `dev_issues.ready_label` | Title prefix of dev Issues (`[Dev] `) and the label that marks a dev Issue ready to execute (`agent-ready`). |
| `label`, `title_prefix` | The experiment label (`experiment`) and title prefix (`[Experiment] `). |
| `paths.experiments_dir` | Where experiment write-ups and `log.md` live. |
| `paths.drafts_dir` | Where deep dive drafts are written (gitignored). |
| `paths.worktrees_dir` | Where executors create one git worktree per Issue, relative to the repository root. |
| `defaults.test_command` | The test suite the executors run before opening a PR. |
| `defaults.setup_command` | Optional. Installs dependencies in a new worktree (e.g. `uv sync`, `npm ci`). |
| `inkwell.path` | Optional. A local [Inkwell](#reviewing-drafts-in-inkwell) checkout for reviewing drafts in the browser. |

The skills also follow the repository's `AGENTS.md` and `CLAUDE.md`. Put repository rules there, for
example "never run the GPU tests" or "the integration tests need `docker compose up` first".

### Reviewing drafts in Inkwell

In deep dive mode the planners review the draft Issue with you in chat. If `inkwell.path` points to a local
Inkwell checkout, they build the draft as an HTML page you can comment on in the browser instead.

## Repositories that have their own copies of these skills

Claude Code gives personal skills (`~/.claude/skills/`) priority over project skills
(`<repo>/.claude/skills/`) with the same name. In a repository that has its own `issue-planner`,
`issue-executor`, `experiment-planner` or `execute-experiment-issue`, Claude Code runs the copy installed by
this repository instead. The skills read the same `.github/experiments.yml` keys, so they work in such a
repository without changes.

## Tests

```bash
bash tests/test_install.sh
bash tests/test_hermes_install.sh
bash tests/test_symlink_fallback.sh
```

```powershell
foreach ($test in Get-ChildItem ./tests/test*.ps1 | Sort-Object Name) {
  pwsh -NoProfile -File $test.FullName
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}
```

The tests check each skill's front matter and the links between skills, and run both installers against temporary
folders. CI runs `shellcheck`, the Bash tests, and the PowerShell tests on Windows.

## License

MIT
