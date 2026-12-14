---
name: Experiment Proposal
about: Propose an experiment (spike, analysis, benchmark, or anything else) using the standard template
title: "[Experiment] "
labels: experiment
assignees: ""
---

## Hypothesis

*A question framing what you want to find out.*

> Example: "Does framework B serve the same model with lower p95 latency than framework A at 32 concurrent
> requests on the shared cluster?"

---

## Success Criteria

*What result confirms or refutes the hypothesis? Name the primary (and any secondary) metrics with units,
the direction or threshold that counts as success, and the baseline being compared against (an existing
result, a prior experiment, or a control variant in this experiment).*

---

## Subject & Environment

*What is being tested (code paths, tools, frameworks, datasets) and where it runs (local machine, cluster,
hardware). Pin every version that must not drift between variants.*

---

## Method

*The procedure. Include controls, warm-up, number of repetitions, how variance is reported, and exactly how
each metric is measured (what is timed or counted, from where to where).*

---

## Dependencies

*List any PRs, data, access, or other experiments that must land first.*

- [ ] None

---

## Execution Plan

*A high-level brief that an agent with no prior context can execute with the `execute-experiment-issue`
skill. State intent and constraints, not code; the executor reads the codebase itself.*

### Setup

*Commands that prepare the experiment's worktree environment (install, build, credentials check), or
`None`.*

### Code Changes

*Files or modules to touch, the intended behavior, the tests to add, and the test command — or
`None — no code changes`. Optionally start with a `**Base commit:**` line saying how to resolve the commit
to start from instead of the default branch.*

### Variant Matrix

**experiment_name:** `<unique snake_case name>`

| Variant | What changes | How it runs | Outputs |
|---------|--------------|-------------|---------|
| | | | |

### Evaluation & Comparison

*What is compared (variants and baseline), which metrics are primary, and how the comparison is computed
from the saved outputs.*

### Suggested Tools

*Hints such as skills, scripts, or CLIs. The executor chooses from what is available to it.*

### Stop Conditions

*When the executor must stop and report instead of continuing — e.g. tests still failing after 3 fix
attempts, any variant failing twice, required environment or data unavailable.*

### Out of Scope

*What the executor must not change. Say so here if the experiment code must never merge.*
