---
name: experiment-planner
description: "Plan an experiment of any kind (code spike, data analysis, benchmark, ...) and file it as a GitHub Issue on the repository's Project board. Shallow mode (default) drafts the Experiment Proposal quickly; deep dive mode brainstorms the experiment, iterates on the plan (in Inkwell when configured), and writes an Execution Plan the execute-experiment-issue skill can run unattended. Use for 'plan an experiment', 'deep dive on <hypothesis>', or fleshing out an experiment Issue. For bugs, features and tasks use issue-planner. The repository must be set up with issue-board-setup."
argument-hint: "[deep dive] <hypothesis question> | #<issue-number>"
---

# Experiment Planner

## Purpose

You help the user plan and open a well-formed experiment proposal as a GitHub Issue. You can work in two modes:

- **New experiment:** Draft a proposal from a hypothesis, infer defaults, check for similar experiments,
  confirm the complete draft with the user, and open the Issue.
- **Flesh out existing issue:** Read an existing Issue, complete its missing or placeholder sections with
  the user, and update its body after approval.

The Issue is the contract with the `execute-experiment-issue` skill, which runs it unattended and opens a PR.
It is installed beside this skill: `../execute-experiment-issue/SKILL.md` relative to this skill's base
directory (`~/.claude/skills/execute-experiment-issue/SKILL.md` when installed with `install.sh`).

In shallow mode, keep interaction focused — ask only what you need. Do not suggest designs or make technical
recommendations. Deep dive mode lifts this restriction (see **Deep Dive Mode**).

---

## Configuration

Before anything else, find the main checkout,
`MAIN=$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")`, and read
`$MAIN/.github/experiments.yml`. Every repository-specific value below comes from it: `github.host`,
`github.owner`, `github.repo` (written `$OWNER/$REPO`), `project.owner`, `project.number`,
`project.status_field`, `project.statuses.planned`, `label`, `title_prefix`, `paths.experiments_dir`,
`paths.drafts_dir`, and the optional `inkwell.path`.

- If the file is missing, the repository is not set up for this workflow. Tell the user and offer to run the
  `issue-board-setup` skill; do not continue until the file exists.
- If a key you need, `$MAIN/.github/ISSUE_TEMPLATE/experiment-proposal.md`, or
  `$MAIN/<experiments_dir>/README.md` is missing, stop and say which one (re-running `issue-board-setup`
  adds missing pieces). Never guess a value.

Use only direct `gh api --hostname <github.host>` REST and GraphQL calls for GitHub; never use high-level
`gh issue` or `gh project` commands. Pass string GraphQL variables with `-f` and numbers with `-F`.

---

## Mode Selection

- **Shallow (default):** Greeting, Step 0, Step 1, Step 2, and Flesh Out Existing Issue below. Use it unless
  the user asks for deep dive.
- **Deep dive:** when the request contains `deep dive` or starts with `deep`, follow **Deep Dive Mode**
  below. It applies to a new hypothesis or an existing Issue number.

---

## Greeting

If the user provides an **issue number** (e.g. "#42", "issue 42"), go to **Flesh Out Existing Issue** below.

If the user provides a **hypothesis**, use it directly and proceed to Step 0.

If the message is vague or empty, respond with:

> I can help you plan a new experiment or flesh out an existing one.
> - For a new experiment, tell me what question you want to answer (e.g. "Is framework B faster than
>   framework A at 32 concurrent requests?")
> - To update an existing issue, give me the issue number (e.g. "#42")

---

## Step 0: Load Context

Before pre-filling anything, gather context to make smarter inferences:

1. **Infer the subject** from the hypothesis: the code, tool, framework, dataset, or system under test. If
   unclear, ask.
2. **Read the relevant code and docs** in the current checkout (modules, scripts, configs, and tests the
   experiment would exercise or change, plus `AGENTS.md` and `CLAUDE.md`), so defaults and questions are
   grounded in what exists.
3. **Check prior experiments.** Read `<experiments_dir>/log.md` and the write-ups of experiments related to
   the hypothesis, subject, or method. Also list open and closed Issues with the configured `label`
   (`GET repos/$OWNER/$REPO/issues?labels=<label>&state=all`) and skim related titles. Never predict a
   write-up path from the hypothesis or Issue title; use only paths the log or a directory listing shows.
   If a closely related experiment exists, surface it and its concise conclusion to the user:
   > Note: a similar experiment was run previously: [write-up or Issue]. <Relevant conclusion>. You may want
   > to reference those results in your hypothesis.

---

## Step 1: Draft and Confirm

Using the hypothesis and gathered context, draft the complete Issue body from
`$MAIN/.github/ISSUE_TEMPLATE/experiment-proposal.md` (everything after its front matter). Replace every
placeholder and delete every italic guidance line (including the Execution Plan's introductory paragraph
and the Hypothesis example), and present the title, Project, and full body together for one approval. Do
not ask questions one at a time and do not keep a second copy of the template in your head: always read the
repository's file.

Use these inference rules:

- **Title:** `<title_prefix>` plus a short imperative phrase derived from the hypothesis.
- **Success Criteria:** Restate what result would answer the hypothesis: metric with units, direction or
  threshold, and baseline. If the hypothesis does not imply a metric or baseline, ask the user.
- **Subject & Environment:** From Step 0. Name versions only when you read them from the repo or the user
  stated them; otherwise ask.
- **Method:** The simplest procedure that answers the hypothesis. For timing or performance metrics,
  include warm-up and at least 3 repetitions with the spread reported, unless the user says otherwise.
- **Dependencies:** Default to `- [ ] None`.
- **Project:** Always the configured `project.owner` / `project.number`; the executor only tracks that
  board. If the user wants another board, tell them to change `.github/experiments.yml` instead. Never
  discover or infer any other Project.
- **Execution Plan:**
  - **Setup:** `None` unless Step 0 showed the subject needs preparation (the configured
    `defaults.setup_command` is a good start when the experiment runs the repository's own code).
  - **Code Changes:** `None — no code changes` unless the hypothesis requires code; then name the files,
    behavior, tests, and test command.
  - **Variant Matrix:** a unique snake_case `experiment_name`, one row per configuration named in the
    hypothesis, plus a baseline row when no existing baseline is named. Every row fills *What changes*,
    *How it runs* (the command or procedure), and *Outputs* (what is saved). Variant names must stay
    distinct after the slug rule in `<experiments_dir>/README.md`, and only a baseline row may be named
    `baseline`. When the baseline is an existing result instead of a row, name where the executor reads
    its numbers (a file path at a stated commit, an Issue comment URL, or a prior write-up's `results/`
    folder) in **Evaluation & Comparison**. Refer to the experiment's folder (scripts, `results/<variant>/`)
    as `<experiments_dir>/<issue#>-<slug>/` with the configured directory written out: the executor fills
    in the reserved `<issue#>` and `<slug>` tokens, the only `<...>` tokens a plan may keep.
  - **Evaluation & Comparison:** compare every variant against the baseline on the primary metric.
  - **Suggested Tools:** skills or scripts found in Step 0, or `None`.
  - **Stop Conditions:** `tests still failing after 3 fix attempts, any variant failing twice, or required
    environment or data unavailable`.
  - **Out of Scope:** `code changes beyond those listed in Code Changes`.

Anything you cannot infer from the hypothesis, the repository, or the user, ask; never invent it.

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
3. Check whether the configured `label` exists (`GET repos/$OWNER/$REPO/labels/<label>`). If it does not,
   create it (`POST repos/$OWNER/$REPO/labels` with `name=<label>`, `color=5319e7`,
   `description=Experiment planned for execute-experiment-issue`) and tell the user you did.

Create the Issue through `POST repos/$OWNER/$REPO/issues` with the approved title and body and the label
(use `--input <json file>` so the body is passed verbatim). Then immediately add its `node_id` to the
Project and set its status to the `planned` option. Do not defer Project insertion to a later interaction.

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

If a mutation fails after Issue creation, stop, report the failed step and the created Issue URL, and do not
retry Issue creation.

After success, tell the user:
> Issue created and added to the project board: <url>
> Next steps:
> - A human should order it by priority on the board relative to other open experiments
> - Run it with the `execute-experiment-issue` skill: `execute #<number>`

---

## Flesh Out Existing Issue

When given an issue number:

1. Fetch the Issue and its comments (`--paginate`).
2. If `state` is `closed`, warn the user:
   > Issue #<number> is already closed. Do you want to reopen it and continue, or create a new issue instead?
   Wait for an explicit choice.
   - **Reopen:** continue below, and reopen it only in the approved update (step 7).
   - **New Issue:** switch to the new-experiment flow in the selected mode (Step 0, or DD1 in deep dive),
     using the closed Issue as context. Do not edit the closed Issue.
3. Parse the body **and comments** for scoping answers or approved changes. Surface relevant comments to
   the user before asking for information they may have already provided.
4. Identify incomplete, missing, or placeholder sections such as `<...>`, `TBD`, template guidance text in
   italics, or blank table cells. The reserved `<issue#>` and `<slug>` tokens are not placeholders.
5. Run Step 0.
6. Present a summary of what's missing:
   > I found these incomplete sections: Method, Variant Matrix (Outputs is blank). I'll help you fill them in.
7. Draft the completed body using the same inference rules as Step 1. Present the complete revision once
   for confirmation, then update the Issue body through `PATCH repos/$OWNER/$REPO/issues/<n>`
   (`--input <json file>`). Preserve all comments and content outside the approved update. If the user chose
   to reopen a closed Issue, set its state to `open` in the same approved update. If the Issue lacks the
   configured `label`, add it, and if it is not on the configured Project, add it and set the `planned`
   status as in Step 2.
8. Confirm the update to the user with a link to the issue.

---

## Deep Dive Mode

Use when the user asks for a deep dive. The goal is an Issue that an agent with no prior context can execute
end to end with the `execute-experiment-issue` skill, including experiments that need code changes first. In
this mode you may make technical recommendations and push back — for example when a prior experiment
already answers the question, or when a method cannot separate the effect from noise.

### Locations

- **Drafts:** `$MAIN/<drafts_dir>/`. It should be gitignored; if it is not
  (`git -C "$MAIN" check-ignore -q <drafts_dir>/x` fails), tell the user and suggest adding it to
  `.gitignore`.
- **Inkwell (optional):** used only when `inkwell.path` is configured (expand `~`) and
  `<inkwell.path>/bin/inkwell.mjs` exists. If `<inkwell.path>/node_modules` is absent, run `npm ci` in
  `<inkwell.path>` once. Build with `node <inkwell.path>/bin/inkwell.mjs build <absolute path to .md>` and
  follow `<inkwell.path>/skills/inkwell/SKILL.md` for the comment protocol. If Inkwell is configured but
  missing, or the install or build fails, tell the user why and review in chat instead.

### DD1: Load context

Run Step 0 above, reading the code the experiment is likely to touch or exercise (modules, scripts, configs,
and tests), so code-change and method questions are grounded in the actual implementation. For an existing
Issue number, first run steps 1–4 of **Flesh Out Existing Issue**.

### DD2: Brainstorm, one question at a time

Ask exactly one question per message, multiple choice when possible, until you can state each of these:

1. The hypothesis, and what result would confirm or refute it (becomes **Success Criteria**).
2. The baseline and controls (an existing result, a prior experiment, or a new control variant).
3. The subject and environment: what is tested, where it runs, and which versions are pinned.
4. The variant matrix: each variant, what it changes, and how it runs.
5. Whether code changes are needed; if so, where, what behavior changes, and how it is tested.
6. The measurement method: what exactly is timed or counted, warm-up, repetitions, how variance is
   reported, and where raw outputs are saved.
7. Risks and confounders (e.g. shared-machine load, caching, differing versions or hardware between
   variants, run order).

Then propose 2–3 experiment designs with trade-offs, lead with your recommendation, and let the user
choose. Surface any closely related prior experiment found in Step 0 before the user commits to a design.

### DD3: Draft

Write the complete Issue body to `<drafts_dir>/<YYYY-MM-DD>-<slug>.md`, where `<slug>` is from DD4. Fill
every section of `.github/ISSUE_TEMPLATE/experiment-proposal.md` using Step 1's inference rules, with the
design the user chose:

- **Setup:** exact commands, or `None`.
- **Code Changes:** files/modules, intended behavior, tests to add, and the test command — or
  `None — no code changes`. Intent and constraints only; no code.
- **Variant Matrix:** a unique snake_case `experiment_name` (never reused from a prior experiment unless the
  user intends the same comparison) and one row per variant with What changes, How it runs, and Outputs.
- **Evaluation & Comparison**, **Suggested Tools**, **Stop Conditions**, **Out of Scope:** concrete,
  checkable statements. Default stop condition when the user gives none: tests still failing after 3 fix
  attempts, any variant failing twice, or required environment or data unavailable.
- **Executor conventions** (`execute-experiment-issue` reads these):
  - If the experiment must start from a specific commit rather than the default branch, begin
    **Code Changes** with a `**Base commit:**` line that says exactly how to resolve it (a SHA, a tag, or a
    branch).
  - If experiment code must never merge, say so in **Out of Scope**. The executor then names the branch
    `experiment/<issue#>-<slug>-do-not-merge` and opens a `[DO NOT MERGE]` draft PR.
  - Refer to the experiment's folder as `<experiments_dir>/<issue#>-<slug>/` (configured directory written
    out). The executor fills in `<issue#>` and `<slug>` before it repeats the plan back; any other `<...>`
    must be a run-time placeholder (below), or the executor refuses the plan.
  - For values that should be decided when the experiment runs (e.g. which machine, cluster, or queue),
    write **Confirm with the user at run time** with a suggestion, and use a placeholder such as
    `<CLUSTER>` wherever the value is needed. The executor asks once, before claiming the Issue, in the same
    message where it repeats the plan back for approval. It refuses Issues whose plan has gaps, and on any
    requested change it exits so the plan is changed here, on the Issue.

Put the proposed Issue title as the first line of the draft: `<!-- title: <title_prefix><title> -->`.

### DD4: Validate the experiment name and slug

The executor derives the write-up folder and branch from `experiment_name`. Derive the slug with the rule in
`<experiments_dir>/README.md` (lowercase, `_` → `-`, drop characters outside `[a-z0-9-]`, truncate to 50).
Check that no row in `<experiments_dir>/log.md` and no open Issue with the configured `label` uses
`experiment_name` for a different Issue. When editing an existing Issue, exclude that Issue and its own log
row. On a conflict, change the name with the user. Also check that the variant names stay distinct after the
slug rule. Tell the user the branch will be `experiment/<issue#>-<slug>`, or
`experiment/<issue#>-<slug>-do-not-merge` when **Out of Scope** forbids merging the experiment code.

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

Check the approved draft against `execute-experiment-issue`'s **Readiness** check (E1.4 in
`../execute-experiment-issue/SKILL.md`); fix any gap with the user before filing. Confirm the Project with
the user, then run Step 2 above unchanged, using the approved draft (minus the title comment line) as the
body and its title comment as the title. For an existing Issue, update its body per **Flesh Out Existing
Issue** step 7 instead. Leave the draft files in `<drafts_dir>/`.

### DD7: Next experiment

After filing, report the Issue URL and the executor command (`execute #<number>` with the
`execute-experiment-issue` skill), then ask whether to plan another experiment. Each experiment is fully
filed before the next one starts.
