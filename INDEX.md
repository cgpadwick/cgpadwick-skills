# Repository index

`cgpadwick-skills` provides five Claude Code skills for planning GitHub Issues and experiments, executing them in isolated git worktrees, reviewing changes, and opening pull requests.

See [README.md](README.md) for installation, configuration, and the complete workflow.

## File tree

```text
.
├── .github/
│   └── workflows/
│       └── test.yml                  # Shell lint and installer/skill tests
├── skills/
│   ├── execute-experiment-issue/
│   │   └── SKILL.md                  # Execute experiment Issues and produce PRs
│   ├── experiment-planner/
│   │   └── SKILL.md                  # Plan experiments as GitHub Issues
│   ├── issue-board-setup/
│   │   ├── SKILL.md                  # Configure repositories and Project boards
│   │   └── assets/
│   │       ├── dev-issue.md          # Development Issue template
│   │       ├── experiment-proposal.md # Experiment Issue template
│   │       ├── experiments-log.md    # Experiment log template
│   │       ├── experiments-README.md # Experiment write-up conventions template
│   │       └── experiments.yml       # Shared skill configuration template
│   ├── issue-executor/
│   │   └── SKILL.md                  # Execute development Issues and produce PRs
│   └── issue-planner/
│       └── SKILL.md                  # Plan development work as GitHub Issues
├── tests/
│   └── test_install.sh               # Front-matter, cross-reference, and installer tests
├── install.sh                        # Install, list, or uninstall the skills
├── LICENSE                           # MIT license
├── README.md                         # User documentation and workflow overview
└── INDEX.md                          # This file
```

## Skills

| Skill | Entry point | Purpose | Related files |
|---|---|---|---|
| `issue-board-setup` | [SKILL.md](skills/issue-board-setup/SKILL.md) | Prepare a repository's configuration, templates, labels, and GitHub Project board. | [Assets](skills/issue-board-setup/assets/) |
| `issue-planner` | [SKILL.md](skills/issue-planner/SKILL.md) | Plan bugs, features, and tasks; support shallow planning, deep dives, and existing-Issue completion. | [Development Issue template](skills/issue-board-setup/assets/dev-issue.md) |
| `issue-executor` | [SKILL.md](skills/issue-executor/SKILL.md) | Execute an approved development Issue, run checks, review changes, and open a PR. | [Development Issue template](skills/issue-board-setup/assets/dev-issue.md) |
| `experiment-planner` | [SKILL.md](skills/experiment-planner/SKILL.md) | Plan experiments, variant matrices, result storage, and comparison criteria. | [Experiment Proposal template](skills/issue-board-setup/assets/experiment-proposal.md) |
| `execute-experiment-issue` | [SKILL.md](skills/execute-experiment-issue/SKILL.md) | Execute approved experiments, save raw results, compare variants, and open PRs. | [Experiment conventions](skills/issue-board-setup/assets/experiments-README.md) and [log](skills/issue-board-setup/assets/experiments-log.md) |

The two planners hand their approved plans to their corresponding executor. `issue-board-setup` supplies the shared templates and configuration those skills read from a target repository.

## Bundled assets

| Asset | Role |
|---|---|
| [experiments.yml](skills/issue-board-setup/assets/experiments.yml) | Template for `.github/experiments.yml`; holds repository, Project, path, and command settings. |
| [dev-issue.md](skills/issue-board-setup/assets/dev-issue.md) | Template for `.github/ISSUE_TEMPLATE/dev-issue.md`. |
| [experiment-proposal.md](skills/issue-board-setup/assets/experiment-proposal.md) | Template for `.github/ISSUE_TEMPLATE/experiment-proposal.md`. |
| [experiments-README.md](skills/issue-board-setup/assets/experiments-README.md) | Template for the experiment directory's write-up and naming conventions. |
| [experiments-log.md](skills/issue-board-setup/assets/experiments-log.md) | Template for the experiment log. |

## Tooling and tests

-- [install.sh](install.sh) detects Claude Code, OMP, Codex, and OpenCode executables and installs every `skills/*/SKILL.md` as a symlink in each detected agent's user skill directory. It also supports copies, listing, uninstalling, explicit destinations, forcing, and dry runs.
- [tests/test_install.sh](tests/test_install.sh) validates skill front matter and cross-references, then exercises installer behavior in a temporary directory.
- [.github/workflows/test.yml](.github/workflows/test.yml) runs ShellCheck and `bash tests/test_install.sh` on pushes to `main` and pull requests.

## Quick navigation

- **New to this repository:** start with [README.md](README.md).
- **Looking for a skill:** use the [Skills table](#skills).
- **Looking for templates or configuration:** use [Bundled assets](#bundled-assets).
- **Working on installation or tests:** see [Tooling and tests](#tooling-and-tests).
