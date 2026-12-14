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

echo
if [ "$FAILS" -eq 0 ]; then echo "All tests passed."; else echo "$FAILS test(s) failed."; exit 1; fi
