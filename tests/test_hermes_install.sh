#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/bin" "$TMP/home" "$TMP/hermes-home"
printf '#!/bin/sh\nexit 0\n' > "$TMP/bin/hermes"
chmod +x "$TMP/bin/hermes"

export HOME="$TMP/home"
export CLAUDE_CONFIG_DIR="$TMP/claude-config"
export CODEX_HOME="$TMP/codex-home"
export XDG_CONFIG_HOME="$TMP/xdg-config"
export HERMES_HOME="$TMP/hermes-home"
export PATH="$TMP/bin:$PATH"

if bash "$REPO_DIR/install.sh" --copy >"$TMP/out" 2>&1; then
  echo "ok   - installer exited successfully"
else
  echo "FAIL - installer exited successfully"
  cat "$TMP/out"
  exit 1
fi

for skill in execute-experiment-issue experiment-planner issue-board-setup issue-executor issue-planner; do
  if [ -f "$HERMES_HOME/skills/$skill/.installed-by-cgpadwick-skills" ]; then
    echo "ok   - $skill installed for Hermes"
  else
    echo "FAIL - $skill installed for Hermes"
    cat "$TMP/out"
    exit 1
  fi
done

echo "All Hermes installer tests passed."
