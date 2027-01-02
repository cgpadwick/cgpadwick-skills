---
name: execute-experiment-issue
description: "Execute an approved experiment GitHub Issue end to end, unsupervised after one up-front plan approval: implement any planned code changes with tests, have a separate subagent review them and fix the problems it finds before anything runs, run every variant, save raw results, post the comparison, and open a PR with the code, results, and write-up. Checkpoints progress so an interrupted run (Ctrl-C, closed shell) resumes where it stopped. Use for 'execute #123', 'run experiment issue 123', 'resume #123', or 'list' to show resumable experiments. For bugs, features and tasks use issue-executor. The repository must be set up with issue-board-setup."
argument-hint: "#<issue-number> | resume #<issue-number> | list"
---

# Execute Experiment Issue

Run one experiment Issue from approved plan to a review-ready PR, unattended. The Issue body (filled from
`.github/ISSUE_TEMPLATE/experiment-proposal.md` by the `experiment-planner` skill) is the plan; the Issue comment thread is your durable state.
Apart from the single up-front plan approval (E1.9), there is no human gate until the PR exists. The
executor never edits the plan: changes are made on the Issue, then the executor is re-run.

## Commands

- **`#<n>`** (or `execute #<n>`): run the Issue, resuming automatically if it was started before (E1.3).
- **`resume #<n>`**: the same flow, for an execution you expect to continue. If the current user has posted
  no markers on `#<n>`, there is nothing to resume: say so and suggest `execute #<n>` instead of starting.
- **`list`**: read-only; see **List resumable experiments** at the end. Never claims, comments, or runs.

## Configuration

Find the main checkout, `MAIN=$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")`, and
read `$MAIN/.github/experiments.yml` first. Every repository-specific value comes from it: `github.host`,
`github.owner` and `github.repo` (written `$OWNER/$REPO`), `project.owner`, `project.number`,
`project.status_field`, `project.statuses.in_progress`, `project.statuses.review`, `label`, `title_prefix`,
`paths.experiments_dir` (`$EXP`), `paths.worktrees_dir`, and `defaults.test_command`. A missing file or
required key is a stop (E1, no comment); never guess a value. When the file is missing, tell the user the
repository is not set up and suggest the `issue-board-setup` skill.

Use only direct `gh api --hostname <github.host>` REST and GraphQL calls for GitHub; never use high-level
`gh issue`, `gh pr`, or `gh project` commands. Pass string GraphQL variables with `-f` and numbers with `-F`.

## Guardrails

- Never edit the Issue body; record deviations and decisions in Issue comments.
- Never invent metrics, job IDs, or results; every reported number comes from a file under `results/` or
  from the comparison computed from those files.
- Never reuse another experiment's `experiment_name`; never push to the default branch.
- Never merge a PR, fill in the write-up's Interpretation or Decision, close the Issue, or move the Project
  item to any status other than the two configured here. Those are team decisions.
- Never write secrets, tokens, or credentials into results, `run.md`, comments, or commits. Redact them from
  captured environment details and logs.
- Never commit generated HTML, drafts, or scratch files. The E7 `summary.html` is the one exception.
- Follow the repository's `AGENTS.md` and `CLAUDE.md` rules as well; where they forbid something this skill
  allows, they win.

## State markers

Every comment you post starts with one hidden marker line so a later run can resume:

```text
<!-- execute-experiment-issue {"step":"<step-name>","branch":"<$BRANCH>", ...} -->
```

Step names: `started` (add `"base"`: the full base commit SHA), `implemented` (add `"sha"`), `jobs-submitted` (add `"sha"` and
`"jobs":[{"variant":"<name>","job_id":"<id>"}]`), `ran` (add `"sha"`), `compared` (add `"verdict"`; this is
the comparison comment itself), `pr` (add `"url"`, and
`"writeup_url"` when E8 opened a separate write-up PR), `finished`, `stopped` (add `"reason"` and `"at"`: the
step that stopped, e.g. `"E1.9"` or `"E5"`).

## Local checkpoint

Markers record finished steps. To resume inside a step after an interruption (Ctrl-C, a closed shell, a
crash) the executor also keeps a checkpoint file beside the worktree, outside any git checkout so it is never
committed: `CKPT="$WT.state.json"` (`$WT` from E3). Example:

```json
{
  "issue": 14, "branch": "experiment/14-my-slug", "run_sha": "<sha or null>",
  "step": "E5", "updated": "2026-11-24T23:36:40Z",
  "variants": {
    "concat-baseline": {"state": "done", "fingerprint": "<sha256>", "failures": 0, "attempts": []},
    "join": {"state": "submitting", "fingerprint": "<sha256>", "failures": 1, "attempts": [
      {"job_id": "412", "submission_started_at": "2026-11-24T23:10:02Z", "outcome": "failed"},
      {"job_id": null, "submission_started_at": "2026-11-24T23:36:38Z", "outcome": null}
    ]}
  },
  "prs": {"experiment": null, "writeup": null}
}
```

- **Write it** at the start of each step from E3 on, and after every unit of work inside a step: a variant
  starting, finishing, or failing; a job ID being returned; a PR being opened. Write to `$CKPT.tmp`, then
  `mv` it over `$CKPT`, so an interruption never leaves a half-written file.
- Variant `state` is one of `pending`, `submitting` (a remote submission is in flight and no job ID is
  recorded yet), `running`, `fetching` (job finished, outputs being copied), `done`, or `failed`.
  `failures` counts real failures toward the plan's "fails twice" limit; interruptions never count.
- `fingerprint` binds a variant's progress to the plan that produced it: the SHA-256 of `RUN_SHA`, the
  variant's Variant Matrix row, and the **Subject & Environment**, **Setup**, and **Method** sections, all
  after amendments and run-time answers
  (`printf '%s\n' "$RUN_SHA" "$ROW" "$ENV" "$SETUP" "$METHOD" | sha256sum`). Set it when the variant
  starts.
- `attempts` lists remote submissions only (empty for local runs). Append an attempt with
  `submission_started_at` set to the current UTC time just before submitting, fill in its `job_id` when the
  submission returns, and set its `outcome` (`succeeded`, `failed`, or `superseded`) when it ends. Never
  rewrite an earlier attempt. Only the last attempt is current; earlier ones are never polled again.
- `updated` is the time of the last write; it is used only to order `list` output, never as a scheduler
  search bound.
- **Read it** on resume once `$WT` is known (E3). Use it only if its `issue` and `branch` match. The Issue
  markers are authoritative and decide where to re-enter: continue from the step after the latest marker as
  E1.3 says, passing through any steps that are already done or skipped (e.g. reusing `$WT`, skipping E4),
  and use the checkpoint's detail (variant states, job IDs, PR URLs) once you reach the step it names. A
  checkpoint naming a later step than the markers is normal (that step was interrupted before its marker).
  If it names an earlier step than the latest marker, or is missing or unreadable, ignore it and resume from
  the markers alone (re-doing that step's work, but still never resubmitting a job listed in a marker).
- Keep the file after `finished` (with `"step":"finished"`); the team removes it with the worktree.

## E1: Load and validate

1. Fetch the Issue and all comments (`--paginate`). Resolve the current user:
   `gh api --hostname <github.host> user --jq .login`. Resolve the default branch:
   `DEFAULT=$(gh api --hostname <github.host> repos/$OWNER/$REPO --jq .default_branch)`.
2. Refuse and stop (no comment) if any holds:
   - `state` is `closed`;
   - the configured `label` is absent;
   - the body has no `## Execution Plan` section, or its Variant Matrix has no `experiment_name`;
   - it is assigned to someone other than the current user, or has a `started` marker posted by another user
     who has `write`, `maintain`, or `admin` permission on the repository
     (`GET repos/$OWNER/$REPO/collaborators/<login>/permission`, field `permission`). Ignore markers posted by
     anyone without that permission, here and in every resume decision; mention ignored markers to the user.
3. **Resume:** if the current user already posted markers, take the latest one and continue from the step
   after it, reusing its branch, `sha`, and job IDs. Exception: after `jobs-submitted`, resume E5's polling
   (query the listed job IDs and wait for terminal state and saved outputs) before E6. Never resubmit a job
   listed in a `jobs-submitted` marker. A `stopped` marker is not a step to advance past: retry its `at`
   step, using the state from the latest non-`stopped` marker. With no `started` marker yet (e.g. a stop at
   E1.9), run E1 in full again, including asking E1.9, before E2. An interrupted run leaves no `stopped`
   marker; resume it the same way, from its latest marker plus the **Local checkpoint**. Tell the user
   which step you are resuming at and, when the checkpoint has detail, what within it is already done.

   **Amended since `started`:** before choosing the resume step, compare the plan recorded in the
   `started` comment with the plan after E1.4's amendments. If a section that already-finished work used
   has changed, resume at the earliest step it affects instead, and redo every later step:
   **Code Changes** after `implemented` → E4; **Subject & Environment**, **Setup**, **Method** or the
   Variant Matrix after `jobs-submitted`/`ran` → E5 (E5's fingerprint check reruns exactly the affected
   variants); **Success Criteria** or **Evaluation & Comparison** after `compared` → E6. Never resume past
   such a change. Ask for E1.9 approval again, repeating the changed sections, and record it in a new
   `started` comment. If the redone work would supersede an already posted `compared` comment or an open
   PR, stop instead (`stopped`, `at` the earliest affected step): a human decides whether to rerun.
4. Apply plan amendments from Issue comments posted after the Issue was created by the Issue author or a
   repository collaborator (e.g. "drop variant C"); later comments win. List the amendments you applied in
   your `started` comment.

   **Readiness:** the amended plan must be executable without guessing. Refuse and stop (no comment) and
   list every gap if any holds:
   - **Success Criteria** does not name a primary metric with units, the direction or threshold that counts
     as success, and the baseline;
   - the baseline is not a Variant Matrix row and the plan does not name a retrievable source for its
     numbers (a file path at a stated commit, an Issue comment URL, or a prior write-up's `results/` folder);
   - **Method** does not say how each metric in Success Criteria is measured;
   - **Code Changes** (ignoring an optional leading `**Base commit:**` line, here and in E4) is neither
     `None — no code changes` nor names the files/modules, intended behavior,
     tests to add, and a test command (a configured non-empty `defaults.test_command` stands in for a
     missing test command);
   - the Variant Matrix has no variant row, or a row lacks *What changes*, *How it runs*, or *Outputs*;
   - two variant names give the same result-folder name under the slug rule in E1.6 (e.g. `cache_on` and
     `cache-on`), a variant name gives an empty folder name, or a variant is named `baseline` while the
     baseline is not a Variant Matrix row (that folder is reserved for E5's baseline snapshot);
   - **Setup**, **Evaluation & Comparison**, **Stop Conditions**, or **Out of Scope** is empty;
   - an unchecked **Dependencies** item other than `None` is not yet satisfied;
   - any section still holds template guidance text, `<...>` placeholders, `TBD`, or blank table cells,
     other than values the plan marks *Confirm with the user at run time* and the reserved `<issue#>` and
     `<slug>` tokens (E1.6 fills them in).

   Tell the user to complete the Issue with a deep dive (`experiment-planner` deep dive mode on `#<n>`),
   then re-run `execute #<n>`.
5. Derive `<experiment_name>` from the Variant Matrix.
6. Derive `<slug>` with the rule in `$MAIN/$EXP/README.md`: lowercase `experiment_name`, replace `_` with
   `-`, drop characters outside `[a-z0-9-]`, truncate to 50 characters. Stop if
   `$MAIN/$EXP/log.md` already has a row with this `experiment_name` for a different Issue. Then fill in the
   reserved tokens everywhere in the amended plan: `<issue#>` becomes `<n>` and `<slug>` becomes the slug
   (a plan is written before its Issue number exists, so it names the experiment folder
   `<experiments_dir>/<issue#>-<slug>/`). E1.9 repeats the plan back with the tokens filled in.
7. Derive the branch name `BRANCH=experiment/<n>-<slug>`, with a `-do-not-merge` suffix
   (`experiment/<n>-<slug>-do-not-merge`) when the Execution Plan's **Out of Scope** forbids merging the
   experiment code.
8. Derive the base commit: `BASE` is the commit named by a **Base commit** line in the Execution Plan's
   **Code Changes** (resolve it as that line describes); otherwise `origin/$DEFAULT`. After
   `git -C "$MAIN" fetch origin`, stop if `git -C "$MAIN" cat-file -e "$BASE^{commit}"` fails, then pin it to
   a full SHA (`BASE=$(git -C "$MAIN" rev-parse "$BASE^{commit}")`) so a moving `origin/$DEFAULT` cannot change
   the approved base. On resume after `started`, use the `base` recorded in its marker instead of resolving
   again; stop if that commit cannot be fetched.
9. **Plan approval and run-time confirmations:** before E2, send the user one message that repeats the plan
   back: hypothesis, success criteria, environment, method, base commit, branch name, setup, code changes,
   each Variant Matrix row, stop conditions, applied amendments, and every value the plan marks to confirm
   at run time (e.g. which machine or cluster) with the plan's suggestion. Ask the user to approve the plan and answer
   those values. This is the only question the executor asks.
   - **Approved:** record the approval and answers in the `started` comment and use the answers wherever the
     plan's placeholder (e.g. `<CLUSTER>`) appears.
   - **Changes requested** (anything other than approval, apart from answering the run-time values): do not
     apply them. End without claiming or commenting, and tell the user to change the plan on the Issue
     (`experiment-planner` on `#<n>`, or an amendment comment per E1.4), then re-run `execute #<n>`.
   - **No answer** (no user can respond): end without claiming or commenting, and report that the plan was
     not approved.

   On resume after `started`, do not ask again: reuse the approval and answers recorded there (the latest
   `started` comment), and never use a placeholder without a recorded answer. The one exception is a plan
   amended since `started` (E1.3), which needs approval again.

## E2: Claim

1. Assign: `POST repos/$OWNER/$REPO/issues/<n>/assignees` with `--input` JSON `{"assignees":["<login>"]}`
   (a `-f 'assignees[]=...'` field is silently ignored). Re-fetch the Issue and stop if `<login>` is not
   among its assignees.
2. Find the Issue's Project item and status field:

   ```bash
   gh api --hostname <github.host> graphql -f owner=$OWNER -f repo=$REPO -F n=<n> \
     -f field=<project.status_field> -f query='
   query($owner:String!,$repo:String!,$n:Int!,$field:String!){
     repository(owner:$owner,name:$repo){ issue(number:$n){ projectItems(first:20){ nodes{
       id project{ id number title owner{ ... on Organization{ login } ... on User{ login } }
         field(name:$field){ ... on ProjectV2SingleSelectField{ id options{ id name } } } } } } } } }'
   ```

   Use the item whose project `number` and owner `login` match the configured `project.number` and
   `project.owner`; if there is none, stop with that reason. If GraphQL returns `INSUFFICIENT_SCOPES`, stop
   and report that the `gh` token needs the `project` scope
   (`gh auth refresh -h <github.host> -s project`).
3. Set the status to the option named `project.statuses.in_progress` (from the query above; stop if absent):

   ```bash
   gh api --hostname <github.host> graphql -f project=<projectId> -f item=<itemId> -f field=<fieldId> \
     -f option=<optionId> -f query='
   mutation($project:ID!,$item:ID!,$field:ID!,$option:String!){
     updateProjectV2ItemFieldValue(input:{projectId:$project,itemId:$item,fieldId:$field,
       value:{singleSelectOptionId:$option}}){ projectV2Item{ id } } }'
   ```

4. Post the `started` comment (marker includes `"base"`): branch name, base commit SHA, who approved the plan, run-time confirmations,
   applied amendments, and the plan you will execute.

## E3: Isolate

Each Issue gets its own worktree, so parallel executions never share a checkout:

```bash
git -C "$MAIN" fetch origin
WT="$MAIN/<paths.worktrees_dir>/<n>-<slug>"
git -C "$MAIN" worktree add "$WT" -b "$BRANCH" "$BASE"   # on resume: reuse existing $WT
```

On resume, if `$WT` is missing, recreate it: from the existing branch when it exists
(`git -C "$MAIN" worktree add "$WT" "$BRANCH"`, tracking `origin/$BRANCH` when only the remote has it),
otherwise exactly as above (an interruption before E3 created the branch). Re-entry still follows the
markers (E1.3): with no `implemented` marker, E4 runs in full when the plan has code changes, because
uncommitted implementation work is lost with the worktree. Results are not committed until E7, so a
recreated worktree has none. If E5 had begun (a `jobs-submitted` or `ran` marker, or a checkpoint at E5)
and there is no `compared` marker, resume at E5 and run every variant again, resetting each to `pending`
in the checkpoint but keeping its attempts (re-fetch remote jobs whose current attempt has a job ID
instead of resubmitting them). With a `compared` marker but no write-up commit, stop, because the posted
comparison can no longer be backed by saved results and a human must decide whether to rerun.

Work only in `$WT` from here on. Run the plan's **Setup** commands in `$WT` unless it is `None` (on resume,
skip commands whose effect is already present, e.g. an existing virtual environment). Never install packages
into the main checkout's environment. A Setup failure is a stop.

## E4: Implement

Skip to E5 when **Code Changes**, apart from an optional **Base commit** line, is `None — no code changes`.

1. Read the code the plan names, then make the planned changes and add the planned tests. Respect
   **Out of Scope**.
2. Run the plan's test command (or `defaults.test_command`) in `$WT`. On failure, fix and re-run; the plan's
   stop condition sets the attempt limit (default 3). Never weaken or delete a test to make it pass; on the
   limit, stop.
3. Commit only when there are changes (on a resume the branch may already hold the implementation: check
   that it covers the plan, finish anything missing, and still run step 2's tests and step 4's review).
4. **Review** the change before any variant runs, so every variant runs on reviewed code. Run at most two
   review rounds. Run the second round only when the first round changed code; it reviews the whole change
   again, not only the fixes. Each round:
   1. Start a new subagent with the Agent tool (a general-purpose agent with no context from this
      session). Give it only: the path `$WT`; the commands that show the change,
      `git -C "$WT" diff $BASE..HEAD` and `git -C "$WT" log --oneline $BASE..HEAD`, with `$WT` and `$BASE`
      written out as the actual path and SHA (the subagent's shell does not have these variables); the
      amended plan (the Issue body, the amendments applied in E1.4, and the run-time answers); and the
      checklist below. Do not
      give it your own notes or conclusions about the change. Tell it to read the changed files, their
      callers, and their tests as it needs, to change no files, and to return a list of findings. Each
      finding has a file, a line, a severity (`blocking` or `minor`), and a concrete failure scenario: the
      input or state, and the wrong result. `blocking` means wrong behavior, a result that would not measure
      what the plan says, or a broken repository rule. Style preferences that no repository rule requires
      are not findings. The checklist:
      - correctness bugs in the changed code: wrong logic, inputs or edge cases that are not handled, errors
        that are caught and hidden, resources that are not released, and callers the change breaks;
      - the code does what **Code Changes** describes, and the planned tests exist and assert it; no
        existing test was deleted, skipped, or weakened;
      - anything that would make a variant measure something other than what its Variant Matrix row and
        the **Method** say: a variant setting the code ignores, state or caches shared between variants,
        timing that includes setup the Method excludes, or a metric computed differently from **Method**;
      - no change outside the files in **Code Changes**, and nothing that **Out of Scope** excludes;
      - the rules in the repository's `AGENTS.md` and `CLAUDE.md`;
      - no secrets, scratch files, debug output, or generated artifacts in the commits.

      If you cannot start a subagent, review the change yourself against the same checklist, and record in
      the `implemented` comment and the experiment PR body that the review was not independent.
   2. Verify each finding against the code before acting on it, because a reviewer can be wrong. Where
      practical, confirm a reported bug with a test that fails. Record each finding as `confirmed`,
      `rejected` (with the reason it is not a real problem), or `pre-existing` (the same problem exists at
      `$BASE` in code this change did not touch; record it, do not fix it).
   3. Fix every `confirmed` finding whose fix stays within the files in **Code Changes** and does not touch
      anything **Out of Scope** excludes, adding or extending a test when practical. Record a `confirmed`
      finding that needs a change outside those limits as `not fixed`, with the reason. If such a finding
      is `blocking`, stop with reason `review finding needs a change outside the plan`.
   4. When the round changed code, run step 2's tests again under step 2's rules, with a new attempt count
      for this round, and commit the fixes.
5. Push `$BRANCH` (`git push -u origin "$BRANCH"`, a no-op when already pushed) and record
   `RUN_SHA=$(git rev-parse HEAD)`. Stop if `RUN_SHA` is still `$BASE` after implementing. Otherwise, post
   `implemented` with `"sha"` set to `RUN_SHA`, the test results, and the review: the number of rounds, each
   finding with its severity and outcome (`fixed` with the commit, `rejected`, `pre-existing`, or
   `not fixed`, each with the reason), and whether the review was independent.

## E5: Run

Choose how to run each variant from the skills and tools available to you; **Suggested Tools** are hints,
not requirements.

- `RUN_SHA` is the recorded `sha` on resume; when E4 was skipped, `RUN_SHA=$(git -C "$WT" rev-parse HEAD)`.
  Run every variant from `$WT` at `RUN_SHA`, following its *How it runs* and the **Method** (warm-up,
  repetitions, order).
- Save each variant's outputs to `$WT/$EXP/<n>-<slug>/results/<variant>/` and write a `run.md` there with the
  exact command, `RUN_SHA`, start and end times (UTC), and the environment details the plan pins (versions,
  hosts, hardware) — redacted per the guardrails. `<variant>` is the Variant Matrix name slugged with the
  E1.6 rule (unique per row, as readiness checked); use this same row-to-folder mapping for local runs,
  fetched remote outputs, and E6.
- **Historical baseline:** when the baseline is not a Variant Matrix row, copy the baseline numbers from the
  source the plan names into `results/baseline/`, with a `run.md` recording the source (path and commit, or
  URL), when it was retrieved, and how it was originally measured. If the source cannot be read, stop.
- **Resuming E5**, per variant, in the plan's order:
  1. **Plan changed:** recompute the `fingerprint` from the amended plan. If it differs from the
     checkpoint's and no remote attempt is in flight (a remote attempt is in flight only when the variant has
     attempts and its state is `submitting`, `running`, or `fetching`; an interrupted local run is not),
     clear `results/<variant>/`, reset it to `pending` with `failures` 0 and no attempts, and run it again,
     recording `rerun after plan amendment` in `run.md`. If a remote attempt is in flight, stop: a human
     decides whether to cancel that job or keep its results.
  2. **Complete:** `done` with an end time in `run.md` and a matching fingerprint: skip it.
  3. **Local, interrupted** (no attempts, any other state, files in `results/<variant>/`): clear the
     folder and run it again, recording `rerun after interruption` in `run.md` (not a failure).
  4. **Remote:** follow **Resuming remote jobs** below; never rerun a remote variant from scratch because
     of partial local files.
- **Remote or long-running jobs** (a cluster, a queue, anything that returns a job ID): just before
  submitting, set the variant to `submitting` and append a new attempt (see **Local checkpoint**); the
  moment the submission returns, record the attempt's `job_id` and set `running`, before submitting the
  next variant. After all submissions, post `jobs-submitted`
  with `RUN_SHA` and every variant name and job ID. Poll each job with single status calls at least 120 s
  apart, one job at a time; never run a tight polling loop or retry loop. When a job finishes, set
  `fetching`, fetch its outputs into `results/<variant>/`, then set `done`.
- **Resuming remote jobs:** act only on each variant's current (last) attempt; when the checkpoint is
  missing, the variant's job ID in the latest `jobs-submitted` marker is its current attempt. Never resubmit
  a recorded job.
  - `running`: keep polling that job.
  - `fetching`: the job has finished; delete the partial local copies in `results/<variant>/` and fetch its
    outputs again from that job. Set `done` only when every Output the plan lists and `run.md` are complete.
  - `submitting` (interrupted before the job ID was saved): the job may have been accepted. Search the
    scheduler's own listing for it (job name, user, and a submit time at or after that attempt's
    `submission_started_at`), adopt a match as this attempt's `job_id`, and resubmit (as a new attempt) only
    when the listing shows none. If the scheduler cannot be queried for this, stop and ask a human to
    check, rather than risk a duplicate job.
- A failed variant may be rerun (or resubmitted as a new attempt) once; set the failed attempt's `outcome`,
  record why in its `run.md`, and increment `failures`. A second failure is a stop condition.
- Every variant must have its Outputs saved before E6. Then post `ran` with `RUN_SHA` and the list of
  result folders.

## E6: Compare

1. Compute the comparison only from the files in `results/`. When it takes more than reading a few numbers,
   write the computation as a script at `$WT/$EXP/<n>-<slug>/compare.<ext>` and run it; its output is the
   comparison.
2. Post exactly one comparison comment on the Issue, carrying the `compared` marker (add `"verdict"`): a
   table of every variant and the baseline on the primary and secondary metrics (with spread when there
   were repetitions), how it was computed, the `RUN_SHA`, and a one-paragraph verdict against
   **Success Criteria**: `succeeded`, `refuted`, or `inconclusive`. It is the authoritative evidence for the
   write-up.

## E7: Write-up

Follow `$MAIN/$EXP/README.md` (the worktree may be on a base that predates these conventions).

1. **Choose where the write-up is committed.** Use a separate write-up branch when the Execution Plan's
   **Out of Scope** forbids merging the experiment code, or when `$BASE` predates the framework
   (`git -C "$WT" cat-file -e "$BASE:$EXP/log.md"` fails); a branch from that base would add its own
   `log.md` and conflict with the default branch's. In that case create `WRITEUP_BRANCH=experiment/<n>-<slug>-writeup`
   from `origin/$DEFAULT` in a second worktree
   (`git -C "$MAIN" worktree add "$WT-writeup" -b "$WRITEUP_BRANCH" "origin/$DEFAULT"`; reuse both on resume), copy
   into `$WT-writeup/$EXP/<n>-<slug>/` only the files of `$WT/$EXP/<n>-<slug>/` that are not tracked on
   `$BRANCH` (`results/`, `compare.<ext>`; check with `git -C "$WT" ls-files`), so E4's code and tests stay
   on `$BRANCH` and never reach the mergeable write-up PR, and set `$T=$WT-writeup`. Otherwise `$T=$WT`.
   In the separate case, `$BRANCH` keeps only the code changes; never commit the write-up, results, or
   `log.md` on it.
2. If `$T/$EXP/log.md` does not exist, create it with the title, introduction, and table header from
   `$MAIN/$EXP/log.md` (no rows).
3. Write `$T/$EXP/<n>-<slug>/README.md` with the sections the conventions list. Results come only from
   `results/`; Comparison links the E6 comment; Interpretation and Decision are exactly
   `Pending team review`.
4. Write `$T/$EXP/<n>-<slug>/summary.html`, a short, self-contained summary for sharing outside the team.
   Aim for about three pages; use fewer when the result is simple, and more only when a finding needs it.
   Start from `summary-template.html` beside this skill and keep its stylesheet unchanged.
   - **Goal, question, answer:** page 1 opens with the template's Goal / Question / Answer block. Goal says
     what the team wanted to achieve, Question the hypothesis in everyday words (what was held fixed and what
     changed), and Answer the result in plain English a reader outside the field can repeat. Translate the
     E6 verdict: `succeeded` or `refuted` becomes a plain yes or no with how big the effect is in everyday
     terms ("about 3 in 4 tasks"), how sure it is, and what to do about it; `inconclusive` says plainly
     that the experiment could not tell, and why (for example, the difference was too small to separate
     from noise). Avoid jargon and unexplained abbreviations in all three; keep statistics for the charts.
   - **Content:** below that block, page 1 holds the headline result on the primary metric, up to three key
     statistics and the test setup. Each further page holds one finding from the secondary metrics, such as
     speed, cost or a behavioural observation, and the last page ends with the caveats. When the
     experiment measured only its primary metric, use the further pages for primary-metric detail (per
     slice or per variant), the method, or the limitations, state that no secondary metrics were collected,
     or stop after fewer pages. Every `h1` states that page's finding as one sentence.
   - **Numbers:** take every number from `results/` or the E6 comparison, and draw bar widths to scale.
     Report intervals and significance as the comparison does. Never state a difference the comparison
     calls insignificant as a win.
   - **Stand-alone:** the reader has no Issue, PR or prior experiment. Name the subject, versions and
     hardware; do not refer to Issue numbers, other experiments or repository paths.
   - **Check:** if a headless Chrome or Chromium is available, print the summary to PDF
     (`--headless=new --no-pdf-header-footer --print-to-pdf=<tmp>.pdf`) and confirm the PDF has exactly one
     sheet per `.page` section (`pdfinfo`, or count `/Type /Page` objects). When a section spills onto a
     second sheet, condense it or move content to another page; never shrink the stylesheet's print
     sizing. Also look at the rendered pages for overlapping or clipped text. Do not commit the PDF or any
     image.
   - **Link:** add a line before the write-up's Comparison section: "A short standalone summary for
     sharing is in [`summary.html`](summary.html) (self-contained; download and open in a browser, or print to
     PDF)."
5. Add the experiment's row to `$T/$EXP/log.md` (verdict, Result Summary `TODO`, Decision `Pending`) only if
   it has no row for `#<n>` yet, so a resumed run never adds a second row.
6. Do not commit any results file larger than 5 MB; leave it out of the commit and record in its `run.md`
   where it is stored.
7. In `$T`, commit `$EXP/<n>-<slug>/` and `$EXP/log.md` (skip the commit when nothing changed), and push.

## E8: Pull requests

Before opening any PR here (including on resume), look for an existing open PR from the same head
(`GET repos/$OWNER/$REPO/pulls?state=open&head=$OWNER:<branch>`) and reuse it instead of opening another.
Open PRs with `POST repos/$OWNER/$REPO/pulls` via `--input <json file>`. Every body starts with `Refs #<n>`
(never `Closes`) and includes `RUN_SHA`, a link to the comparison comment, and the verdict. Do not merge.

1. **Experiment PR** — when `$BRANCH` has commits beyond `$BASE` (always true unless E7 used a separate
   write-up branch and there were no code changes):
   `{"title":"[Experiment #<n>] <Issue title without title_prefix>","head":"$BRANCH","base":"<PR_BASE>","body":"<body>"}`.
   - `PR_BASE` is `$DEFAULT` when `git -C "$WT" merge-base --is-ancestor "$BASE" "origin/$DEFAULT"`
     succeeds. Otherwise `$BASE` carries commits that are not on the default branch, and a PR against it
     would show them as experiment changes: push `$BASE` as `BASE_BRANCH=$BRANCH-base`
     (`git -C "$WT" push origin "$BASE:refs/heads/$BASE_BRANCH"`) and set `PR_BASE=$BASE_BRANCH`, so the
     diff holds only the experiment's own commits. Leave `RUN_SHA` untouched. When `$BASE` is not
     `origin/$DEFAULT`, state the base commit in the body, and for a divergent base also state that the PR
     targets `$BASE_BRANCH`.
   - Body also: summary of code changes (or `No code changes`), test command and result, the code review,
     the write-up path (or the write-up PR, below) and the `summary.html` path. For the code review: when E4
     ran, give each finding from the `implemented` comment with its outcome and whether the review was
     independent, and link the comment; when E4 was skipped, write `No code changes to review`. State that
     the team fills in Interpretation and Decision during review.
   - When the Execution Plan's **Out of Scope** forbids merging the experiment code, open it with
     `"draft":true`, prefix the title with `[DO NOT MERGE]`, and state in the body that the branch exists
     only to record the code behind `RUN_SHA`.
2. **Write-up PR** — when E7 used `WRITEUP_BRANCH`: head `$WRITEUP_BRANCH`, base `$DEFAULT`, title
   `[Experiment #<n>] Write-up: <Issue title without title_prefix>`, body also linking the experiment PR (if
   any) and stating that the team fills in Interpretation and Decision during review. Add the write-up PR's
   link to the experiment PR's body (`PATCH repos/$OWNER/$REPO/pulls/<pr>`) unless it is already there.

Post `pr` with `"url"` (the experiment PR, or `null` when there is none) and `"writeup_url"` when a write-up
PR was opened.

## E9: Hand off

Do these in order, so an interruption never leaves a `finished` marker in front of unfinished work:

1. Set the Project status to the option named `project.statuses.review` with the E2.3 mutation (on resume,
   only if it is not already set).
2. Write the checkpoint with `"step":"finished"`.
3. Post `finished` on the Issue, last: verdict, comparison link, PR URL(s), and the next step: "Team reviews
   the PR and fills in the write-up's Interpretation and Decision." Leave the worktree in place (the team
   may review on it); report its path.

## Stop conditions

Stop on any **Stop Conditions** entry in the plan, on any stop named above, or when a required tool,
credential, or permission is unavailable. Post `stopped` with the reason, the step that stopped (`at`),
completed steps, remaining steps, and what a human must do; then end. Re-running `execute #<n>` (or
`resume #<n>`) retries the stopped step (E1.3). Stops before E2 (refusals, readiness gaps, E1.9 changes
requested) post no comment.

An interruption (Ctrl-C, closed shell, crash) is not a stop: nothing is posted, and `resume #<n>` continues
from the latest marker and the **Local checkpoint**.

## List resumable experiments

For `list`, derive `MAIN` as in **Configuration**, read the configuration from it, resolve the current user, and change
nothing:

1. Fetch open Issues with the configured `label` assigned to the current user
   (`GET repos/$OWNER/$REPO/issues?labels=<label>&state=open&assignee=<login>`, `--paginate`).
2. For each, fetch its comments and take the latest `execute-experiment-issue` marker posted by the current
   user. Skip Issues with no such marker or whose latest marker is `finished`.
3. From the marker's `branch`, derive `<n>-<slug>` (drop the `experiment/` prefix and any `-do-not-merge`
   suffix) and `WT="$MAIN/<paths.worktrees_dir>/<n>-<slug>"`; note
   whether `$WT` exists and, if `$WT.state.json` matches (same `issue` and `branch`), its step and variant
   progress.
4. Print one row per Issue, oldest update first. **Updated** is the later of the latest marker comment's
   `created_at` and the matching checkpoint's `updated`:

   ```text
   | Issue | Title | Last marker | Updated | Local worktree | Checkpoint |
   | #14 | <title> | jobs-submitted | 2026-11-24 23:36Z | yes | E5: 3/5 variants done, 2 running |
   ```

   A `stopped` marker shows as `stopped at <at>: <reason>`. A missing worktree means the resume runs E3
   again on this machine.
5. End with: "Resume one with `resume #<n>`." Also list any `$MAIN/<paths.worktrees_dir>/*.state.json` whose
   Issue was not listed (closed, unassigned, or finished), under "Local checkpoints without an active
   Issue", so the user can clean them up; never delete them yourself.
