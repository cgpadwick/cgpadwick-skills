---
name: Development Issue
about: Plan a bug fix, feature, or development task an agent can execute with issue-executor
title: "[Dev] "
labels: ""
assignees: ""
---

## Type

`bug` / `feature` / `task`

---

## Summary

*What should change and why, in two or three sentences.*

---

## Bug Details

*Bug only; otherwise write `N/A — <type>`.*

**Observed:** *what happens, with the exact error or wrong output.*

**Expected:** *what should happen instead.*

**Repro Steps:**

1. *Smallest local steps (commands, inputs) that show the bug.*

**Root-Cause Hypothesis:** *Where and why the bug is believed to occur (file, function, condition). This is a
hypothesis: the executor must confirm it with a failing test before fixing.*

---

## Acceptance Criteria

*Checkable statements that are all true when the work is done.*

- [ ]

---

## Affected Area

*Modules, scripts, tests, docs, or CI this touches.*

---

## Parent Issue

*The epic or parent Issue this belongs to (`#<number>`; it is also added as a sub-issue), or `None`.*

---

## Dependencies

*List any PRs, Issues, or other work that must land first.*

- [ ] None

---

## Execution Plan

*A high-level brief that an agent with no prior context can execute with the `issue-executor` skill. State
intent and constraints, not code; the executor reads the codebase itself.*

### Code Changes

*Files or modules to touch and the intended behavior. Optionally begin with a `**Base commit:**` line when
the work must start from a commit other than the default branch.*

### Tests

*Tests to add or update and what each asserts. For a bug, name the failing test that reproduces it.*

### Verification

*Exact local commands that must pass, e.g. the repository's test command. Local checks only: no remote or
rented compute, cluster or batch jobs, deployments, or long-running jobs such as training, evaluation, or data
generation. Tests that need special hardware (e.g. a GPU) only when the change needs them and the machine has
the hardware.*

### Stop Conditions

*When the executor must stop and report instead of continuing — e.g. the bug cannot be reproduced by a
failing test, tests still failing after 3 fix attempts.*

### Out of Scope

*What the executor must not change.*
