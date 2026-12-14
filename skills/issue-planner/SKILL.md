---
name: issue-planner
description: "Plan a bug fix, feature, or development task and file it as a GitHub Issue on the repository's Project board. Shallow mode (default) drafts the Issue quickly; deep dive mode brainstorms the work, investigates bugs to a root-cause hypothesis, iterates on the plan (in Inkwell when configured), and writes an Execution Plan the issue-executor skill can run unattended. Use for 'plan a fix/feature/task', 'deep dive on <bug or feature>', or fleshing out a development Issue. For experiments use experiment-planner. The repository must be set up with issue-board-setup."
argument-hint: "[deep dive] <what to fix or build> | #<issue-number>"
---

# Issue Planner

## Purpose

You help the user plan development work in the current repository and file it as a well-formed GitHub Issue
from the repository's `.github/ISSUE_TEMPLATE/dev-issue.md`. One template covers three types:

- **bug:** something is broken; the Issue carries repro steps and a root-cause hypothesis.
- **feature:** new behavior or capability.
- **task:** refactors, tooling, documentation, cleanup.

Experiments (a hypothesis answered by running variants and comparing results) are not development work: send
those to the `experiment-planner` skill.

You can work in two modes:

- **New issue:** Draft the Issue from the user's request, infer defaults, check for duplicates, confirm the
  complete draft with the user, and open the Issue.
- **Flesh out existing issue:** Read an existing Issue, complete its missing or placeholder sections with the
  user, and update its body after approval.

The Issue is the contract with the `issue-executor` skill, which implements it unattended and opens a PR. It
is installed beside this skill: `../issue-executor/SKILL.md` relative to this skill's base directory
(`~/.claude/skills/issue-executor/SKILL.md` when installed with `install.sh`). Never
write implementation code in the Issue: state intent and constraints only.

In shallow mode, keep interaction focused — ask only what you need and do not propose designs. Deep dive
mode lifts this restriction (see **Deep Dive Mode**).

---

## Configuration

Before anything else, find the main checkout,
`MAIN=$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")`, and read
`$MAIN/.github/experiments.yml`. Every repository-specific value below comes from it: `github.host`,
`github.owner`, `github.repo` (written `$OWNER/$REPO`), `project.owner`, `project.number`,
`project.status_field`, `project.statuses.planned`, `dev_issues.title_prefix`, `dev_issues.ready_label`,
`label` (the experiment label, which a development Issue never carries), `paths.drafts_dir`,
`paths.experiments_dir`, `defaults.test_command`, and the optional `inkwell.path`.

- If the file is missing, the repository is not set up for this workflow. Tell the user and offer to run the
  `issue-board-setup` skill; do not continue until the file exists.
- If a key you need, or `$MAIN/.github/ISSUE_TEMPLATE/dev-issue.md`, is missing, stop and say which one
  (re-running `issue-board-setup` adds missing pieces). Never guess a value.

Use only direct `gh api --hostname <github.host>` REST and GraphQL calls for GitHub; never use high-level
`gh issue` or `gh project` commands. Pass string GraphQL variables with `-f` and numbers with `-F`.

---

## Mode Selection

- **Shallow (default):** Greeting, Step 0, Step 1, Step 2, and Flesh Out Existing Issue below. Use it unless
  the user asks for deep dive.
- **Deep dive:** when the request contains `deep dive` or starts with `deep`, follow **Deep Dive Mode**
  below. It applies to a new request or an existing Issue number.

---

## Greeting

If the user provides an **issue number** (e.g. "#42", "issue 42"), go to **Flesh Out Existing Issue** below.

If the user describes **work to do**, use it directly and proceed to Step 0.

If the message is vague or empty, respond with:

> I can help you plan a bug fix, feature, or development task, or flesh out an existing Issue.
> - For new work, tell me what to fix or build (e.g. "Fix the CSV export dropping the header row")
> - To update an existing Issue, give me the issue number (e.g. "#42")

---

## Step 0: Load Context

1. **Infer the type** (`bug`, `feature`, `task`) and the **affected area** (modules, scripts, tests, docs,
   CI) from the request. If either is unclear, ask.
2. **Read the code** the work touches, and its tests, in the current checkout. Use the repository's code
   index when it has one (for example `graft`: `graft ask`, `graft grep`, `graft callers`) to locate code and
   its callers; otherwise search. Read `AGENTS.md`, `CLAUDE.md`, and any doc the affected area relies on.
3. **Check for duplicates.** Search open Issues and PRs, e.g.
   `gh api --hostname <github.host> -X GET search/issues -f q="repo:$OWNER/$REPO is:open <keywords>"` (double
   quotes, so `$OWNER` and `$REPO` expand). If a closely related Issue or PR exists, surface its number,
   title, and state to the user before drafting:
   > Note: #<n> looks related: <title> (<state>). You may want to extend it instead of filing a new Issue.
4. **Find a parent Issue (optional).** If the user named one, fetch it and confirm it is open. Otherwise list
   open Issues with the `epic` label
   (`gh api --hostname <github.host> -X GET repos/$OWNER/$REPO/issues -f labels=epic -f state=open --paginate`)
   and suggest the one the work clearly belongs to, if any. Never pick a parent without the user's approval;
   the default is `None`.

---

## Step 1: Draft and Confirm

Using the request and gathered context, draft the complete Issue body from
`$MAIN/.github/ISSUE_TEMPLATE/dev-issue.md` (everything after its front matter). Replace every placeholder
and delete every italic guidance line, and present the title, labels, Project, and full body together for one
approval. Do not ask questions one at a time and do not keep a second copy of the template in your head:
always read the repository's file.

Use these inference rules:

- **Title:** `<dev_issues.title_prefix>` plus a short imperative phrase.
- **Type:** from Step 0; state it in the **Type** section as a single value.
- **Bug Details:** for `bug`, fill Observed, Expected, and Repro Steps from what the user reported. In
  shallow mode, write a **Root-Cause Hypothesis** only when the user or the code you read clearly supports
  one; otherwise write `Unknown — needs deep dive`. For `feature` and `task`, write `N/A — <type>`.
- **Acceptance Criteria:** checkable statements derived from the request; for a bug, include "a regression
  test reproduces the bug and now passes".
- **Affected Area:** from Step 0.
- **Parent Issue:** from Step 0.4, as `#<number>`, or `None`.
- **Dependencies:** default to `- [ ] None`.
- **Code Changes:** files/modules and intended behavior, from the code you read.
- **Tests:** the tests to add or update, where the repository keeps them, and what each asserts. Mark a test
  as needing special hardware (e.g. a GPU, using the repository's existing marker convention) only when it
  needs it; prefer a test that runs on any machine when the behavior allows.
- **Verification:** `defaults.test_command`, plus a narrower command for just the changed tests when useful,
  plus commands for hardware-only tests only when the change touches code that only runs on that hardware.
  Local commands only.
- **Stop Conditions:** default `the bug cannot be reproduced by a failing test (bug only); tests still
  failing after 3 fix attempts; the change needs remote or rented compute, a cluster or batch job, a
  deployment, or a long-running job such as training, evaluation, or data generation`.
- **Out of Scope:** default `unrelated refactors; behavior changes beyond the Acceptance Criteria; remote,
  deployed, or long-running jobs`.
- **Labels:** the type label — `bug` for `bug`, `enhancement` for `feature`, `enhancement` for `task`
  unless it only changes documentation (then `documentation`). Add `dev_issues.ready_label` only when the
  body passes `issue-executor`'s **Readiness** check (E1.4 in `../issue-executor/SKILL.md`); otherwise omit
  it, list the gaps, and suggest a deep dive to close them. Never add the experiment `label`.
- **Project:** Always the configured `project.owner` / `project.number`; the executor only tracks that
  board. If the user wants another board, tell them to change `.github/experiments.yml` instead. Never
  discover or infer any other Project.

Anything you cannot infer from the request, the repository, or the user, ask; never invent it.

Show the completed draft to the user and ask: **"Does this look right, or would you like to change anything?"**

Do not proceed to Step 2 until the user approves the draft. Project priority and ordering are human
decisions: never choose a priority or reorder Project items.

---

## Step 2: Open the Issue

Once the user approves, create the Issue and add it to the configured Project.

Before creating the Issue:

1. Resolve exactly the configured Project (never list, discover, or infer Projects):

   ```bash
   gh api --hostname <github.host> graphql -f owner=<project.owner> -F n=<project.number> \
     -f field=<project.status_field> -f query='
   query($owner:String!,$n:Int!,$field:String!){
     repositoryOwner(login:$owner){ ... on ProjectV2Owner { projectV2(number:$n){ id title
       field(name:$field){ ... on ProjectV2SingleSelectField { id options { id name } } } } } } }'
   ```

2. Verify the Project ID, the status field ID, and the ID of the option named `project.statuses.planned`.
   Stop before Issue creation if any value is unavailable. If GraphQL returns `INSUFFICIENT_SCOPES`, stop and
   tell the user to run `gh auth refresh -h <github.host> -s project`.
3. Check that each approved label exists (`GET repos/$OWNER/$REPO/labels/<label>`). If
   `dev_issues.ready_label` is approved and missing, create it (`POST repos/$OWNER/$REPO/labels` with
   `name=<ready_label>`, `color=0e8a16`, `description=Development Issue ready for issue-executor`) and tell
   the user you did. Never create any other label; report a missing type label and file without it.

Create the Issue through `POST repos/$OWNER/$REPO/issues` with the approved title, body, and labels (use
`--input <json file>` so the body is passed verbatim). Then immediately add its `node_id` to the Project and
set its status to the `planned` option. Do not defer Project insertion to a later interaction.

```bash
gh api --hostname <github.host> graphql -f project=<projectId> -f content=<issue node_id> -f query='
mutation($project:ID!,$content:ID!){
  addProjectV2ItemById(input:{projectId:$project,contentId:$content}){ item{ id } } }'

gh api --hostname <github.host> graphql -f project=<projectId> -f item=<itemId> -f field=<fieldId> \
  -f option=<optionId> -f query='
mutation($project:ID!,$item:ID!,$field:ID!,$option:String!){
  updateProjectV2ItemFieldValue(input:{projectId:$project,itemId:$item,fieldId:$field,
    value:{singleSelectOptionId:$option}}){ projectV2Item{ id } } }'
```

When **Parent Issue** is not `None`, add the new Issue as its sub-issue, using the new Issue's numeric REST
`id` (not its number):

```bash
gh api --hostname <github.host> --method POST \
  repos/$OWNER/$REPO/issues/<parent>/sub_issues -F sub_issue_id=<id>
```

If a mutation fails after Issue creation, stop, report the failed step and the created Issue URL, and do not
retry Issue creation.

After success, tell the user:
> Issue created and added to the project board: <url>
> Next steps:
> - A human should order it by priority on the board relative to other open work
> - Run it with the `issue-executor` skill: `implement #<number>` (requires the `<ready_label>` label)

---

## Flesh Out Existing Issue

When given an issue number:

1. Fetch the Issue and its comments (`--paginate`).
2. If it carries the experiment `label`, tell the user to use `experiment-planner` instead and stop.
3. If `state` is `closed`, warn the user:
   > Issue #<number> is already closed. Do you want to reopen it and continue, or create a new issue instead?
   Wait for an explicit choice.
   - **Reopen:** continue below, and reopen it only in the approved update (step 8).
   - **New Issue:** switch to the new-issue flow in the selected mode (Step 0, or DD1 in deep dive), using
     the closed Issue as context. Do not edit the closed Issue.
4. Parse the body **and comments** for answers or approved changes. Surface relevant comments to the user
   before asking for information they may have already provided.
5. If the body does not follow `.github/ISSUE_TEMPLATE/dev-issue.md`, map its content into the template
   sections. Identify incomplete, missing, or placeholder sections such as `<...>`, `TBD`, template guidance
   text in italics, or blank items. Ask for the type or affected area when absent.
6. Run Step 0 once the type and affected area are known.
7. Present a summary of what's missing:
   > I found these incomplete sections: Acceptance Criteria, Tests, Verification. I'll help you fill them in.
8. Draft the completed body using the same inference rules as Step 1. Present the complete revision and the
   label changes once for confirmation, then update the Issue body and labels through
   `PATCH repos/$OWNER/$REPO/issues/<n>` (`--input <json file>`). Preserve all comments and content outside
   the approved update. If the user chose to reopen a closed Issue, set its state to `open` in the same
   approved update.
9. If the Issue is not on the configured Project, add it and set the `planned` status as in Step 2. If the
   approved **Parent Issue** is not `None` and the Issue is not already its sub-issue, add it as in Step 2.
10. Confirm the update to the user with a link to the issue.

---

## Deep Dive Mode

Use when the user asks for a deep dive. The goal is an Issue that an agent with no prior context can execute
end to end with the `issue-executor` skill. In this mode you may recommend designs and push back — for
example when an open Issue or PR already covers the work, when the request is too large for one PR, or when
it is really an experiment.

### Locations

- **Drafts:** `$MAIN/<drafts_dir>/`. It should be gitignored; if it is not
  (`git -C "$MAIN" check-ignore -q <drafts_dir>/x` fails), tell the user and suggest adding it to
  `.gitignore`.
- **Scratch files:** `<drafts_dir>/scratch/`; never commit them.
- **Inkwell (optional):** used only when `inkwell.path` is configured (expand `~`) and
  `<inkwell.path>/bin/inkwell.mjs` exists. If `<inkwell.path>/node_modules` is absent, run `npm ci` in
  `<inkwell.path>` once. Build with `node <inkwell.path>/bin/inkwell.mjs build <absolute path to .md>` and
  follow `<inkwell.path>/skills/inkwell/SKILL.md` for the comment protocol. If Inkwell is configured but
  missing, or the install or build fails, tell the user why and review in chat instead.

### DD1: Load context

Run Step 0 above, reading the affected code in depth: callers (two levels up), callees, configs, and existing
tests. For an existing Issue number, first run steps 1–5 of **Flesh Out Existing Issue**.

If the request bundles several independent changes, say so and propose splitting it into one Issue per PR.
Plan the first one here; each is fully filed before the next starts (DD7).

### DD2: Investigate (bug only)

Find the root cause before designing the fix:

1. Trace the reported symptom through the code to the condition that produces it.
2. Try a cheap local repro (a unit-test-sized input, a short script run with the repository's own tooling).
   Never use remote or rented compute, submit cluster or batch jobs, deploy, or start long-running jobs such
   as training, evaluation, or data generation. A local repro on special hardware (e.g. a GPU) is fine when
   this machine has it and the bug needs it.
3. State the result to the user: reproduced or not, the file/function/condition you believe is responsible,
   and the evidence. Whatever the evidence, record it in the Issue as a **Root-Cause Hypothesis**; the
   executor confirms it with a failing test.

### DD3: Brainstorm, one question at a time

Ask exactly one question per message, multiple choice when possible, until you can state each of these:

1. The goal, or for a bug the confirmed symptom and expected behavior.
2. The acceptance criteria (becomes **Acceptance Criteria**).
3. Where the change goes and what behavior changes (becomes **Code Changes**).
4. The tests that prove it, including the reproducing test for a bug, and whether any need special hardware
   (becomes **Tests**).
5. What must not change (becomes **Out of Scope**), and any base commit other than the default branch.
6. Risks: callers affected; public APIs, file formats, or schemas whose compatibility the change could
   break; security- or correctness-critical code it touches; recorded results (for example under
   `<experiments_dir>/`) the change would invalidate.
7. The parent Issue, if any (Step 0.4).

Then propose 2–3 approaches with trade-offs, lead with your recommendation, and let the user choose. Surface
any related open Issue or PR found in Step 0 before the user commits to an approach.

### DD4: Draft

Derive `<slug>`: the title without its `<dev_issues.title_prefix>`, lowercased, non-alphanumeric runs
replaced by `-`, trimmed to at most 40 characters at a word boundary, with no leading or trailing `-`.

Write the complete Issue body to `<drafts_dir>/<YYYY-MM-DD>-<slug>.md`. Fill every section of
`.github/ISSUE_TEMPLATE/dev-issue.md` using Step 1's inference rules and the DD2–DD3 answers:

- **Code Changes:** files/modules and intended behavior. Intent and constraints only; no code.
- **Tests**, **Verification**, **Stop Conditions**, **Out of Scope:** concrete, checkable statements.
  Verification is local commands only.
- **Executor conventions** (`issue-executor` reads these):
  - If the work must start from a specific commit rather than the default branch, begin **Code Changes**
    with a `**Base commit:**` line that says exactly how to resolve it (a SHA or a branch name).
  - The executor names its branch `<prefix>/<issue#>-<slug>` with prefix `fix` for `bug`, `feat` for
    `feature`, and `task` for `task`, and opens a ready-for-review PR with `Closes #<issue#>`.
  - The executor asks for approval once, repeating the plan back, before claiming the Issue. It refuses
    Issues whose plan has gaps, and on any requested change it exits so the plan is changed here, on the
    Issue.

Put the proposed Issue title as the first line of the draft: `<!-- title: <title_prefix><title> -->`, and
the labels as the second: `<!-- labels: <type label>, <ready_label> -->`. Tell the user the branch name the
executor will use.

### DD5: Review loop

With Inkwell (see **Locations**):

1. Build the draft and tell the user to open the generated `.html`, comment with the **Comments** button,
   and **Export** `<YYYY-MM-DD>-<slug>.comments.json`.
2. When the user returns comments (beside the draft, or under WSL in their Windows Downloads folder,
   `/mnt/c/Users/<user>/Downloads/`), move the file beside the draft, then for each unresolved comment make
   the real edit in the draft and append one agent reply per the Inkwell protocol (never rewrite a human
   message; `done` only with a corresponding edit; `question` when you need input).
3. Rebuild and repeat until the user explicitly approves the draft.

Without Inkwell: show the full draft in chat, apply each requested change to the draft file, show the
changed sections, and repeat until the user explicitly approves.

### DD6: File the Issue

Check the approved draft against `issue-executor`'s **Readiness** check (E1.4 in
`../issue-executor/SKILL.md`); fix any gap with the user before filing. Confirm the Project with the user,
then run Step 2 above unchanged, using the approved draft (minus its two comment lines) as the body, its
title comment as the title, and its labels comment as the labels. For an existing Issue, run **Flesh Out
Existing Issue** steps 8–10 instead (update the body and labels, add it to the Project and parent Issue if
missing, confirm). Leave the draft files in `<drafts_dir>/`.

### DD7: Next issue

After filing, report the Issue URL and the executor command (`implement #<number>` with the
`issue-executor` skill), then ask whether to plan another Issue. Each Issue is fully filed before the next
one starts.
