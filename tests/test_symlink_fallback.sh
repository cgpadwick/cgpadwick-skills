#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/bin" "$TMP/home" "$TMP/dest"
printf '#!/bin/sh\nexit 0\n' > "$TMP/bin/ln"
chmod +x "$TMP/bin/ln"

export HOME="$TMP/home"
export CLAUDE_CONFIG_DIR="$TMP/claude-config"
export CODEX_HOME="$TMP/codex-home"
export XDG_CONFIG_HOME="$TMP/xdg-config"
export PATH="$TMP/bin:$PATH"

if bash "$REPO_DIR/install.sh" --dest "$TMP/dest" >"$TMP/out" 2>&1; then
  echo "ok   - installer exited successfully"
else
  echo "FAIL - installer exited successfully"
  cat "$TMP/out"
  exit 1
fi

if [ -f "$TMP/dest/issue-planner/.installed-by-cgpadwick-skills" ]; then
  echo "ok   - unsuccessful symlink creation falls back to a copied install"
else
  echo "FAIL - unsuccessful symlink creation falls back to a copied install"
  cat "$TMP/out"
  exit 1
fi

echo "Symlink fallback test passed."
