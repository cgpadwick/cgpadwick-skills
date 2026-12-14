# Experiments

Each experiment is planned as a GitHub Issue (`experiment-planner` skill) and run by the
`execute-experiment-issue` skill, which opens one PR containing the experiment's code changes, raw results,
and write-up. Repository settings live in `.github/experiments.yml`. The skills come from
https://github.com/cgpadwick/cgpadwick-skills.

## Slug and folder

The slug comes from the Issue's `experiment_name`: lowercase it, replace `_` with `-`, drop every character
outside `[a-z0-9-]`, and truncate to 50 characters. Example: `llm_serving_latency_v2` →
`llm-serving-latency-v2`.

Each experiment gets its own folder, and its branch is `experiment/<issue#>-<slug>` (with a
`-do-not-merge` suffix when the plan forbids merging the experiment code):

```text
experiments/<issue#>-<slug>/
  README.md              # the write-up
  results/<variant>/     # raw outputs, one folder per Variant Matrix row
  compare.*              # optional script that computes the comparison from results/
```

Every `results/<variant>/` holds the raw outputs plus a `run.md` with the exact command, the commit it ran
at, start/end times, and the relevant environment (versions, hosts, hardware). Never record secrets or
credentials there. A results file larger than 5 MB is not committed; `run.md` records where it is stored.

## Write-up (`README.md`)

Sections, in order:

1. **Hypothesis** — copied from the Issue.
2. **Setup** — Issue link, commit the variants ran at, environment summary.
3. **Method** — what was actually done, including any recorded deviations from the plan.
4. **Results** — a table built only from `results/`.
5. **Comparison** — link to the Issue's comparison comment.
6. **Verdict** — `succeeded`, `refuted`, or `inconclusive` against the Success Criteria, with one paragraph
   of reasoning.
7. **Interpretation** — `Pending team review`.
8. **Decision** — `Pending team review`.

The executor never fills in Interpretation or Decision; the team does during PR review.

## Log (`log.md`)

One row per experiment, added by the executor in the experiment's PR with Result Summary `TODO` and
Decision `Pending`:

```text
| #<issue> | <experiment_name> | [write-up](<issue#>-<slug>/README.md) | <verdict> | TODO | Pending |
```
