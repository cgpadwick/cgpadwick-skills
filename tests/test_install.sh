#!/usr/bin/env bash
# check() runs its condition through eval, so shellcheck cannot see where the variables in those conditions
# are used.
# shellcheck disable=SC2034
# Tests for the skills' front matter and for install.sh. Runs against a temporary folder, never ~/.claude.
#   bash tests/test_install.sh
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
DEST="$TMP/skills"
FAILS=0

pass() { echo "ok   - $1"; }
fail() { echo "FAIL - $1"; FAILS=$((FAILS + 1)); }
check() { if eval "$2"; then pass "$1"; else fail "$1"; fi; }
install() { bash "$REPO_DIR/install.sh" --dest "$DEST" "$@" >"$TMP/out" 2>&1; }

# --- front matter -------------------------------------------------------------------------------------------
for f in "$REPO_DIR"/skills/*/SKILL.md; do
  dir="$(basename "$(dirname "$f")")"
  fm="$(awk 'NR==1 && $0=="---"{on=1; next} on && $0=="---"{exit} on' "$f")"
  name="$(printf '%s\n' "$fm" | sed -n 's/^name: *//p')"
  desc="$(printf '%s\n' "$fm" | sed -n 's/^description: *//p')"
  check "$dir: front matter name matches the folder" '[ "$name" = "$dir" ]'
  check "$dir: description is present and under 1024 characters" '[ -n "$desc" ] && [ ${#desc} -lt 1024 ]'
done

# Every skill named in a SKILL.md as `../<name>/SKILL.md` exists.
for ref in $(grep -oh '\.\./[a-z-]*/SKILL\.md' "$REPO_DIR"/skills/*/SKILL.md | sort -u); do
  target="$(echo "$ref" | cut -d/ -f2)"
  check "cross-reference $ref exists" '[ -f "$REPO_DIR/skills/$target/SKILL.md" ]'
done

# --- install.sh ----------------------------------------------------------------------------------------------
n_skills=$(find "$REPO_DIR/skills" -mindepth 2 -maxdepth 2 -name SKILL.md | wc -l)

if install; then pass "link install exits 0"; else fail "link install exits 0"; cat "$TMP/out"; fi
check "link install creates one symlink per skill" \
  '[ "$(find "$DEST" -mindepth 1 -maxdepth 1 -type l | wc -l)" -eq "$n_skills" ]'
check "symlinks point into the checkout" \
  '[ "$(readlink "$DEST/issue-planner")" = "$REPO_DIR/skills/issue-planner" ]'

install
check "second link install is a no-op" 'grep -q "already linked" "$TMP/out"'

install --list
check "--list reports linked skills" 'grep -q "issue-executor *linked" "$TMP/out"'

install --uninstall
check "uninstall removes the symlinks" '[ -z "$(ls -A "$DEST")" ]'

install --copy
check "copy install creates real folders with a marker" \
  '[ -d "$DEST/issue-planner" ] && [ ! -L "$DEST/issue-planner" ] && [ -f "$DEST/issue-planner/.installed-by-cgpadwick-skills" ]'
install
check "link install replaces an earlier copy" '[ -L "$DEST/issue-planner" ]'
install --uninstall

mkdir -p "$DEST/issue-planner"
echo "mine" > "$DEST/issue-planner/SKILL.md"
if install; then fail "install exits non-zero when a foreign skill blocks it"; else pass "install exits non-zero when a foreign skill blocks it"; fi
check "a foreign skill of the same name is left alone" 'grep -qx mine "$DEST/issue-planner/SKILL.md"'
install --uninstall
check "uninstall leaves a foreign skill alone" '[ -f "$DEST/issue-planner/SKILL.md" ] && [ ! -L "$DEST/issue-planner" ]'
install --force
check "--force moves the foreign skill aside" \
  '[ -L "$DEST/issue-planner" ] && grep -rqx mine "$DEST/.backup-cgpadwick-skills/"'
install --uninstall

ln -s "$TMP/does-not-exist" "$DEST/issue-executor"
install
check "a broken symlink of the same name is replaced" '[ "$(readlink "$DEST/issue-executor")" = "$REPO_DIR/skills/issue-executor" ]'
install --uninstall

install --dry-run
check "--dry-run changes nothing" '[ -z "$(find "$DEST" -mindepth 1 -maxdepth 1 ! -name ".backup-cgpadwick-skills")" ]'

# --- automatic agent detection ----------------------------------------------------------------
agent_bin="$TMP/agent-bin"
agent_home="$TMP/agent-home"
test_path="$TMP/test-bin"
mkdir -p "$agent_bin" "$agent_home" "$test_path"
for tool in bash git gh date readlink cp mv rm mkdir find ln basename dirname sed grep cut tr; do
  tool_path="$(type -P "$tool" 2>/dev/null || true)"
  [ -z "$tool_path" ] || ln -s "$tool_path" "$test_path/$tool"
done

agent_install() {
  if HOME="$agent_home" CLAUDE_CONFIG_DIR='' CODEX_HOME='' XDG_CONFIG_HOME='' PATH="$agent_bin:$test_path" \
    bash "$REPO_DIR/install.sh" >"$TMP/agent-out" 2>&1; then
    pass "automatic agent install exits 0"
  else
    fail "automatic agent install exits 0"
    cat "$TMP/agent-out"
  fi
}

for agent in omp codex opencode; do
  printf '#!/bin/sh\nexit 0\n' > "$agent_bin/$agent"
  chmod +x "$agent_bin/$agent"
done
agent_install
check "OMP is detected and installed" \
  '[ "$(readlink "$agent_home/.omp/agent/skills/issue-planner")" = "$REPO_DIR/skills/issue-planner" ]'
check "Codex is detected and installed" \
  '[ "$(readlink "$agent_home/.codex/skills/issue-planner")" = "$REPO_DIR/skills/issue-planner" ]'
check "OpenCode is detected and installed" \
  '[ "$(readlink "$agent_home/.config/opencode/skills/issue-planner")" = "$REPO_DIR/skills/issue-planner" ]'
check "undetected Claude Code is not installed" '[ ! -e "$agent_home/.claude" ]'

if HOME="$agent_home" CLAUDE_CONFIG_DIR='' CODEX_HOME='' XDG_CONFIG_HOME='' PATH="$agent_bin:$test_path" \
  bash "$REPO_DIR/install.sh" --list >"$TMP/agent-out" 2>&1; then
  pass "multi-agent list exits 0"
else
  fail "multi-agent list exits 0"
fi
check "list includes every detected agent" \
  'grep -q "for omp into\|for omp in" "$TMP/agent-out" && grep -q "for codex in" "$TMP/agent-out" && grep -q "for opencode in" "$TMP/agent-out"'

if HOME="$agent_home" CLAUDE_CONFIG_DIR='' CODEX_HOME='' XDG_CONFIG_HOME='' PATH="$agent_bin:$test_path" \
  bash "$REPO_DIR/install.sh" --uninstall >"$TMP/agent-out" 2>&1; then
  pass "multi-agent uninstall exits 0"
else
  fail "multi-agent uninstall exits 0"
fi
check "uninstall removes every detected agent installation" \
  '[ -z "$(find "$agent_home" -type l -print -quit)" ]'

mkdir -p "$agent_bin"
printf '#!/bin/sh\nexit 0\n' > "$agent_bin/codex"
printf '#!/bin/sh\nexit 0\n' > "$agent_bin/opencode"
chmod +x "$agent_bin/codex" "$agent_bin/opencode"
if HOME="$agent_home" CLAUDE_CONFIG_DIR='' CODEX_HOME="$agent_home/custom-codex" XDG_CONFIG_HOME="$agent_home/custom-config" \
  PATH="$agent_bin:$test_path" bash "$REPO_DIR/install.sh" >"$TMP/agent-out" 2>&1; then
  pass "custom agent home install exits 0"
else
  fail "custom agent home install exits 0"
  cat "$TMP/agent-out"
fi
check "Codex honors CODEX_HOME" \
  '[ "$(readlink "$agent_home/custom-codex/skills/issue-planner")" = "$REPO_DIR/skills/issue-planner" ]'
check "OpenCode honors XDG_CONFIG_HOME" \
  '[ "$(readlink "$agent_home/custom-config/opencode/skills/issue-planner")" = "$REPO_DIR/skills/issue-planner" ]'
if HOME="$agent_home" CLAUDE_CONFIG_DIR='' CODEX_HOME="$agent_home/custom-codex" XDG_CONFIG_HOME="$agent_home/custom-config" \
  PATH="$agent_bin:$test_path" bash "$REPO_DIR/install.sh" --uninstall >"$TMP/agent-out" 2>&1; then
  pass "custom agent home uninstall exits 0"
else
  fail "custom agent home uninstall exits 0"
fi
check "custom agent home uninstall removes installations" \
  '[ -z "$(find "$agent_home/custom-codex" "$agent_home/custom-config" -type l -print -quit)" ]'
rm "$agent_bin/codex" "$agent_bin/opencode"

printf '#!/bin/sh\nexit 0\n' > "$agent_bin/omp"
chmod +x "$agent_bin/omp"
if HOME="$agent_home" CLAUDE_CONFIG_DIR='' CODEX_HOME='' XDG_CONFIG_HOME='' PATH="$agent_bin:$test_path" \
  bash "$REPO_DIR/install.sh" --dest "$TMP/explicit" >"$TMP/agent-out" 2>&1; then
  pass "explicit destination install exits 0"
else
  fail "explicit destination install exits 0"
  cat "$TMP/agent-out"
fi
check "--dest bypasses automatic detection" '[ -L "$TMP/explicit/issue-planner" ] && grep -q "Installing 5 skills for custom into $TMP/explicit" "$TMP/agent-out" && ! grep -q "for omp into" "$TMP/agent-out"'

rm -f "$agent_bin/omp" "$agent_bin/codex" "$agent_bin/opencode"
agent_install
if [ "$(readlink "$agent_home/.claude/skills/issue-planner")" = "$REPO_DIR/skills/issue-planner" ]; then
  pass "no detected agent falls back to Claude Code"
else
  fail "no detected agent falls back to Claude Code"
fi

echo
if [ "$FAILS" -eq 0 ]; then echo "All tests passed."; else echo "$FAILS test(s) failed."; exit 1; fi
