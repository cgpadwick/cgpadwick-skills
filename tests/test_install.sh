#!/usr/bin/env bash
# check() runs its condition through eval, so shellcheck cannot see where the variables in those conditions
# are used.
# shellcheck disable=SC2034
# Tests for the skills' front matter and for install.sh. Runs against temporary folders.
#   bash tests/test_install.sh
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
TMP="$(mktemp -d)"
trap cleanup_tmp EXIT
DEST="$TMP/skills"
FAILS=0

pass() { echo "ok   - $1"; }
fail() { echo "FAIL - $1"; FAILS=$((FAILS + 1)); }
check() { if eval "$2"; then pass "$1"; else fail "$1"; fi; }
install() { bash "$REPO_DIR/install.sh" --dest "$DEST" "$@" >"$TMP/out" 2>&1; }

cleanup_tmp() {
  if command -v powershell.exe >/dev/null 2>&1 && command -v cygpath >/dev/null 2>&1; then
    local windows_tmp windows_helpers
    windows_tmp="$(cygpath -w "$TMP")"
    windows_helpers="$(cygpath -w "$REPO_DIR/tests/helpers.ps1")"
    powershell.exe -NoProfile -Command \
      ". '$windows_helpers'; Remove-PSTestTree -Path '$windows_tmp'" >/dev/null 2>&1 || true
    return 0
  fi
  rm -rf "$TMP"
}

symlinks_work() {
  local probe="$TMP/.symlink-probe"
  rm -rf "$probe"
  mkdir -p "$probe/target"
  ln -s "$probe/target" "$probe/link" 2>/dev/null && [ -L "$probe/link" ]
}

# Git Bash on Windows can report success for ln without creating a link. Use a junction
# as a test fixture when that happens so the broken-link safety tests still run there.
make_test_link() {
  local path="$1" target="$2"
  if command -v powershell.exe >/dev/null 2>&1 && command -v cygpath >/dev/null 2>&1; then
    local windows_path windows_target
    windows_path="$(cygpath -w "$path")"
    windows_target="$(cygpath -w "$target")"
    powershell.exe -NoProfile -Command \
      "New-Item -ItemType Junction -Path '$windows_path' -Target '$windows_target' -ErrorAction Stop | Out-Null" \
      >/dev/null 2>&1
    [ -L "$path" ]
    return
  fi
  ln -s "$target" "$path" 2>/dev/null && [ -L "$path" ]
}

make_test_broken_link() {
  local path="$1" target="$2"
  mkdir -p "$target"
  if ! make_test_link "$path" "$target"; then return 1; fi
  rmdir "$target"
  [ -L "$path" ] && [ ! -e "$path" ]
}

if symlinks_work; then
  LINK_MODE=link
  LINK_ARGS=()
else
  LINK_MODE=copy
  LINK_ARGS=(--copy)
fi

installed_matches() {
  local path="$1"
  local expected="$2"
  if [ "$LINK_MODE" = link ]; then
    [ "$(readlink "$path")" = "$expected" ]
  else
    [ -d "$path" ] && [ ! -L "$path" ] && [ -f "$path/.installed-by-cgpadwick-skills" ]
  fi
}

no_installed() {
  if [ "$LINK_MODE" = link ]; then
    [ -z "$(find "$1" -type l -print -quit 2>/dev/null)" ]
  else
    [ -z "$(find "$1" -name .installed-by-cgpadwick-skills -print -quit 2>/dev/null)" ]
  fi
}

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

if install "${LINK_ARGS[@]}"; then pass "link install exits 0"; else fail "link install exits 0"; cat "$TMP/out"; fi
if [ "$LINK_MODE" = link ]; then
  check "link install creates one symlink per skill" \
    '[ "$(find "$DEST" -mindepth 1 -maxdepth 1 -type l | wc -l)" -eq "$n_skills" ]'
  check "symlinks point into the checkout" \
    '[ "$(readlink "$DEST/issue-planner")" = "$REPO_DIR/skills/issue-planner" ]'
else
  check "copy fallback creates one real folder with a marker per skill" \
    '[ "$(find "$DEST" -mindepth 2 -maxdepth 2 -name .installed-by-cgpadwick-skills | wc -l)" -eq "$n_skills" ]'
fi

install "${LINK_ARGS[@]}"
if [ "$LINK_MODE" = link ]; then
  check "second link install is a no-op" 'grep -q "already linked" "$TMP/out"'
else
  check "second copy install is repeatable" \
    '[ -f "$DEST/issue-planner/.installed-by-cgpadwick-skills" ] && grep -q "copied" "$TMP/out"'
fi

install --list
check "--list reports installed skills" 'grep -Eq "issue-executor *(linked|copied)" "$TMP/out"'

install --uninstall
check "uninstall removes the installed skills" '[ -z "$(ls -A "$DEST")" ]'

install --copy
check "copy install creates real folders with a marker" \
  '[ -d "$DEST/issue-planner" ] && [ ! -L "$DEST/issue-planner" ] && [ -f "$DEST/issue-planner/.installed-by-cgpadwick-skills" ]'
install "${LINK_ARGS[@]}"
check "link install replaces an earlier copy" \
  'installed_matches "$DEST/issue-planner" "$REPO_DIR/skills/issue-planner"'
install --uninstall

mkdir -p "$DEST/issue-planner"
echo "mine" > "$DEST/issue-planner/SKILL.md"
if install "${LINK_ARGS[@]}"; then fail "install exits non-zero when a foreign skill blocks it"; else pass "install exits non-zero when a foreign skill blocks it"; fi
check "a foreign skill of the same name is left alone" 'grep -qx mine "$DEST/issue-planner/SKILL.md"'
install --uninstall
check "uninstall leaves a foreign skill alone" '[ -f "$DEST/issue-planner/SKILL.md" ] && [ ! -L "$DEST/issue-planner" ]'
install "${LINK_ARGS[@]}" --force
check "--force moves the foreign skill aside" \
  'installed_matches "$DEST/issue-planner" "$REPO_DIR/skills/issue-planner" && grep -rqx mine "$DEST/.backup-cgpadwick-skills/"'
install --uninstall

# Broken links are only safe to replace or remove when they exactly match this checkout.
managed_repo="$TMP/managed-repo"
managed_dest="$TMP/managed-dest"
mkdir -p "$managed_repo/skills/issue-planner" "$managed_dest"
cp "$REPO_DIR/install.sh" "$managed_repo/install.sh"
printf '%s\n' '---' 'name: issue-planner' 'description: test skill' '---' > "$managed_repo/skills/issue-planner/SKILL.md"

if make_test_broken_link "$managed_dest/issue-planner" "$TMP/foreign-target"; then
  if bash "$managed_repo/install.sh" --dest "$managed_dest" --link >"$TMP/broken-out" 2>&1; then
    fail "foreign broken link is not replaced without force"
  else
    pass "foreign broken link is not replaced without force"
  fi
  check "foreign broken link is preserved without force" \
    '[ -L "$managed_dest/issue-planner" ] && [ "$(readlink "$managed_dest/issue-planner")" = "$TMP/foreign-target" ]'

  if bash "$managed_repo/install.sh" --dest "$managed_dest" --uninstall >"$TMP/broken-out" 2>&1; then
    pass "uninstall exits successfully with a foreign broken link"
  else
    fail "uninstall exits successfully with a foreign broken link"
  fi
  check "uninstall preserves a foreign broken link without force" \
    '[ -L "$managed_dest/issue-planner" ] && [ ! -e "$managed_dest/issue-planner" ]'

  if bash "$managed_repo/install.sh" --dest "$managed_dest" --uninstall --force >"$TMP/broken-out" 2>&1; then
    pass "forced uninstall exits successfully"
  else
    fail "forced uninstall exits successfully"
  fi
  check "forced uninstall removes only the foreign broken link" \
    '[ ! -L "$managed_dest/issue-planner" ] && [ ! -e "$managed_dest/issue-planner" ]'

  if make_test_broken_link "$managed_dest/issue-planner" "$TMP/foreign-target"; then
    if bash "$managed_repo/install.sh" --dest "$managed_dest" --copy --force >"$TMP/broken-out" 2>&1; then
      pass "forced install exits successfully"
    else
      fail "forced install exits successfully"
    fi
    check "forced install moves a foreign broken link aside" \
      '[ -n "$(find "$managed_dest/.backup-cgpadwick-skills" -type l -print -quit 2>/dev/null)" ]'
    check "forced install creates a managed copy" \
      '[ -f "$managed_dest/issue-planner/.installed-by-cgpadwick-skills" ] && grep -qx "source: $managed_repo/skills/issue-planner" "$managed_dest/issue-planner/.installed-by-cgpadwick-skills"'
    bash "$managed_repo/install.sh" --dest "$managed_dest" --uninstall >"$TMP/broken-out" 2>&1 || true
  else
    pass "forced broken-link install test skipped on host without link creation"
  fi
else
  pass "broken symlink tests skipped on host without link creation"
fi

managed_link_dest="$TMP/managed-link-dest"
mkdir -p "$managed_link_dest"
if make_test_link "$managed_link_dest/issue-planner" "$managed_repo/skills/issue-planner"; then
  if bash "$managed_repo/install.sh" --dest "$managed_link_dest" --link >"$TMP/managed-out" 2>&1; then
    pass "exact managed link is retained"
  else
    fail "exact managed link is retained"
  fi
  check "exact managed link remains managed" \
    'grep -q "already linked" "$TMP/managed-out" && [ "$(readlink "$managed_link_dest/issue-planner")" = "$managed_repo/skills/issue-planner" ]'
  if bash "$managed_repo/install.sh" --dest "$managed_link_dest" --uninstall >"$TMP/managed-out" 2>&1; then
    pass "uninstall removes an exact managed link"
  else
    fail "uninstall removes an exact managed link"
  fi
  check "exact managed link is removed by uninstall" '[ ! -L "$managed_link_dest/issue-planner" ]'
else
  pass "managed link test skipped on host without link creation"
fi

# A marker alone does not prove ownership: its source must match this skill.
mkdir -p "$DEST/issue-planner"
printf 'foreign marker\n' > "$DEST/issue-planner/SKILL.md"
printf 'source: %s\n' "$TMP/foreign-source" > "$DEST/issue-planner/.installed-by-cgpadwick-skills"
if install --copy; then
  fail "foreign marker does not authorize replacement without force"
else
  pass "foreign marker does not authorize replacement without force"
fi
check "foreign marked directory is preserved without force" \
  'grep -qx "foreign marker" "$DEST/issue-planner/SKILL.md"'
install --list
check "list does not treat another source marker as installed" \
  'grep -Eq "issue-planner *other" "$TMP/out"'
install --uninstall
check "uninstall preserves a foreign marked directory without force" \
  'grep -qx "foreign marker" "$DEST/issue-planner/SKILL.md"'
if install --copy --force; then
  pass "forced install replaces a foreign marked directory"
else
  fail "forced install replaces a foreign marked directory"
fi
check "forced install backs up the foreign marked directory" \
  'grep -rqx "foreign marker" "$DEST/.backup-cgpadwick-skills/"'
check "managed marker records the expected source" \
  'grep -qx "source: $REPO_DIR/skills/issue-planner" "$DEST/issue-planner/.installed-by-cgpadwick-skills"'
install --list
check "list recognizes a marker for the expected source" \
  'grep -Eq "issue-planner *copied" "$TMP/out"'
install --uninstall

# Conflicting actions and modes must be rejected before any installer action runs.
expect_rejected() {
  local description="$1"
  shift
  local status
  if install "$@"; then status=0; else status=$?; fi
  if [ "$status" -eq 2 ]; then
    pass "$description"
  else
    fail "$description (expected exit 2, got $status)"
  fi
}

install --copy
expect_rejected "--list with --uninstall is rejected" --list --uninstall
check "rejected list/uninstall performs no uninstall" \
  '[ -f "$DEST/issue-planner/.installed-by-cgpadwick-skills" ]'
expect_rejected "--list with --copy is rejected" --list --copy
expect_rejected "--list with --link is rejected" --list --link
expect_rejected "--list with --force is rejected" --list --force
expect_rejected "--copy with --link is rejected" --copy --link
expect_rejected "--uninstall with --copy is rejected" --uninstall --copy
expect_rejected "--uninstall with --link is rejected" --uninstall --link
if install --list --dry-run; then
  pass "--list with --dry-run remains valid"
else
  fail "--list with --dry-run remains valid"
fi
install --uninstall

install "${LINK_ARGS[@]}" --dry-run
check "--dry-run changes nothing" '[ -z "$(find "$DEST" -mindepth 1 -maxdepth 1 ! -name ".backup-cgpadwick-skills")" ]'

# --- automatic agent detection ----------------------------------------------------------------
agent_bin="$TMP/agent-bin"
agent_home="$TMP/agent-home"
test_path="$TMP/test-bin"
mkdir -p "$agent_bin" "$agent_home" "$test_path"
for tool in bash git gh date readlink cp mv rm mkdir find ln basename dirname sed grep cut tr; do
  tool_path="$(type -P "$tool" 2>/dev/null || true)"
  [ -z "$tool_path" ] || {
    if [ "$LINK_MODE" = link ]; then
      ln -s "$tool_path" "$test_path/$tool"
    else
      printf '#!/bin/sh\nexec "%s" "$@"\n' "$tool_path" > "$test_path/$tool"
      chmod +x "$test_path/$tool"
    fi
  }
done

agent_install() {
  if HOME="$agent_home" CLAUDE_CONFIG_DIR='' CODEX_HOME='' XDG_CONFIG_HOME='' PATH="$agent_bin:$test_path" \
    bash "$REPO_DIR/install.sh" "${LINK_ARGS[@]}" >"$TMP/agent-out" 2>&1; then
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
  'installed_matches "$agent_home/.omp/agent/skills/issue-planner" "$REPO_DIR/skills/issue-planner"'
check "Codex is detected and installed" \
  'installed_matches "$agent_home/.codex/skills/issue-planner" "$REPO_DIR/skills/issue-planner"'
check "OpenCode is detected and installed" \
  'installed_matches "$agent_home/.config/opencode/skills/issue-planner" "$REPO_DIR/skills/issue-planner"'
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
check "uninstall removes every detected agent installation" 'no_installed "$agent_home"'

mkdir -p "$agent_bin"
printf '#!/bin/sh\nexit 0\n' > "$agent_bin/codex"
printf '#!/bin/sh\nexit 0\n' > "$agent_bin/opencode"
chmod +x "$agent_bin/codex" "$agent_bin/opencode"
if HOME="$agent_home" CLAUDE_CONFIG_DIR='' CODEX_HOME="$agent_home/custom-codex" XDG_CONFIG_HOME="$agent_home/custom-config" \
  PATH="$agent_bin:$test_path" bash "$REPO_DIR/install.sh" "${LINK_ARGS[@]}" >"$TMP/agent-out" 2>&1; then
  pass "custom agent home install exits 0"
else
  fail "custom agent home install exits 0"
  cat "$TMP/agent-out"
fi
check "Codex honors CODEX_HOME" \
  'installed_matches "$agent_home/custom-codex/skills/issue-planner" "$REPO_DIR/skills/issue-planner"'
check "OpenCode honors XDG_CONFIG_HOME" \
  'installed_matches "$agent_home/custom-config/opencode/skills/issue-planner" "$REPO_DIR/skills/issue-planner"'
if HOME="$agent_home" CLAUDE_CONFIG_DIR='' CODEX_HOME="$agent_home/custom-codex" XDG_CONFIG_HOME="$agent_home/custom-config" \
  PATH="$agent_bin:$test_path" bash "$REPO_DIR/install.sh" --uninstall >"$TMP/agent-out" 2>&1; then
  pass "custom agent home uninstall exits 0"
else
  fail "custom agent home uninstall exits 0"
fi
check "custom agent home uninstall removes installations" \
  'no_installed "$agent_home/custom-codex" && no_installed "$agent_home/custom-config"'
rm "$agent_bin/codex" "$agent_bin/opencode"

printf '#!/bin/sh\nexit 0\n' > "$agent_bin/omp"
chmod +x "$agent_bin/omp"
if HOME="$agent_home" CLAUDE_CONFIG_DIR='' CODEX_HOME='' XDG_CONFIG_HOME='' PATH="$agent_bin:$test_path" \
  bash "$REPO_DIR/install.sh" "${LINK_ARGS[@]}" --dest "$TMP/explicit" >"$TMP/agent-out" 2>&1; then
  pass "explicit destination install exits 0"
else
  fail "explicit destination install exits 0"
  cat "$TMP/agent-out"
fi
check "--dest bypasses automatic detection" \
  'installed_matches "$TMP/explicit/issue-planner" "$REPO_DIR/skills/issue-planner" && grep -q "Installing 5 skills for custom into $TMP/explicit" "$TMP/agent-out" && ! grep -q "for omp into" "$TMP/agent-out"'

rm -f "$agent_bin/omp" "$agent_bin/codex" "$agent_bin/opencode"
agent_install
if installed_matches "$agent_home/.claude/skills/issue-planner" "$REPO_DIR/skills/issue-planner"; then
  pass "no detected agent falls back to Claude Code"
else
  fail "no detected agent falls back to Claude Code"
fi

echo
if [ "$FAILS" -eq 0 ]; then echo "All tests passed."; else echo "$FAILS test(s) failed."; exit 1; fi
