#!/usr/bin/env bash
# Install the skills in this repository as personal Claude Code skills, so every Claude Code session on this
# machine can use them. By default each skill is a symlink into this checkout, so `git pull` updates them.
#
#   ./install.sh               install (symlinks) into ~/.claude/skills
#   ./install.sh --copy        install copies instead of symlinks (re-run after `git pull` to update)
#   ./install.sh --list        show what is installed
#   ./install.sh --uninstall   remove the skills this installer installed
#
# Options: --dest DIR (default: $CLAUDE_CONFIG_DIR/skills or ~/.claude/skills), --force (move aside a skill
# of the same name that this installer did not install), --dry-run, -h/--help.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
SRC="$REPO_DIR/skills"
DEST="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/skills"
MARKER=".installed-by-cgpadwick-skills"
ACTION=install
MODE="link"
FORCE=0
DRY=0

usage() { sed -n '2,11p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; }

while [ $# -gt 0 ]; do
  case "$1" in
    --copy) MODE="copy" ;;
    --link) MODE="link" ;;
    --list) ACTION=list ;;
    --uninstall) ACTION=uninstall ;;
    --force) FORCE=1 ;;
    --dry-run) DRY=1 ;;
    --dest) [ $# -ge 2 ] || { echo "--dest needs a directory" >&2; exit 2; }; DEST="$2"; shift ;;
    --dest=*) DEST="${1#--dest=}" ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
  shift
done

run() { if [ "$DRY" = 1 ]; then echo "  (dry run) $*"; else "$@"; fi; }

# Every folder under skills/ with a SKILL.md is a skill.
SKILLS=()
for d in "$SRC"/*/; do
  [ -f "$d/SKILL.md" ] && SKILLS+=("$(basename "$d")")
done
[ ${#SKILLS[@]} -gt 0 ] || { echo "No skills found under $SRC" >&2; exit 1; }

# Prints the state of $DEST/<name>: missing, linked (symlink to this checkout), copied (a copy made by this
# installer), stale-link (a broken symlink), or other (anything else: not ours, never touched without --force).
state_of() {
  local dst="$DEST/$1"
  if [ -L "$dst" ]; then
    if [ "$(readlink "$dst")" = "$SRC/$1" ]; then echo linked
    elif [ ! -e "$dst" ]; then echo stale-link
    else echo other
    fi
  elif [ -d "$dst" ] && [ -f "$dst/$MARKER" ]; then echo copied
  elif [ -e "$dst" ]; then echo other
  else echo missing
  fi
}

install_one() {
  local name="$1" src="$SRC/$1" dst="$DEST/$1" state
  state="$(state_of "$name")"
  case "$state" in
    linked)
      if [ "$MODE" = link ]; then echo "  = $name (already linked)"; return; fi
      run rm "$dst" ;;
    copied) run rm -rf "$dst" ;;
    stale-link) run rm "$dst" ;;
    other)
      if [ "$FORCE" != 1 ]; then
        echo "  ! $name: $dst exists and was not installed by this script; skipped (use --force to move it aside)"
        SKIPPED=$((SKIPPED + 1))
        return
      fi
      local backup
      backup="$DEST/.backup-cgpadwick-skills/$name-$(date +%Y%m%d-%H%M%S)"
      run mkdir -p "$(dirname "$backup")"
      run mv "$dst" "$backup"
      echo "  moved the existing $name to $backup" ;;
    missing) ;;
  esac
  if [ "$MODE" = link ]; then
    run ln -s "$src" "$dst"
    echo "  + $name -> $src"
  else
    run cp -R "$src" "$dst"
    if [ "$DRY" != 1 ]; then
      {
        echo "source: $src"
        echo "commit: $(git -C "$REPO_DIR" rev-parse --short HEAD 2>/dev/null || echo unknown)"
        echo "installed: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
      } > "$dst/$MARKER"
    fi
    echo "  + $name (copied)"
  fi
}

uninstall_one() {
  local name="$1" dst="$DEST/$1"
  case "$(state_of "$name")" in
    linked|stale-link) run rm "$dst"; echo "  - $name" ;;
    copied) run rm -rf "$dst"; echo "  - $name" ;;
    other) echo "  ! $name: $dst was not installed by this script; left alone" ;;
    missing) echo "  = $name (not installed)" ;;
  esac
}

# Warns about missing tools; the skills need git and the GitHub CLI with the `project` scope.
check_prereqs() {
  local ok=1
  command -v git >/dev/null 2>&1 || { echo "  ! git is not installed"; ok=0; }
  if ! command -v gh >/dev/null 2>&1; then
    echo "  ! the GitHub CLI (gh) is not installed: https://cli.github.com"; ok=0
  elif ! gh auth status >/dev/null 2>&1; then
    echo "  ! gh is not logged in: run 'gh auth login'"; ok=0
  else
    local scopes
    scopes="$(gh api -i user 2>/dev/null | tr -d '\r' | sed -n 's/^[Xx]-[Oo][Aa]uth-[Ss]copes: //p')"
    if [ -n "$scopes" ] && ! printf '%s\n' "$scopes" | tr ',' '\n' | sed 's/^ *//' | grep -qx project; then
      echo "  ! your gh token lacks the 'project' scope the skills need to update Project boards."
      echo "    Run: gh auth refresh -h github.com -s project"
      ok=0
    fi
  fi
  [ "$ok" = 1 ] && echo "  git and gh are ready."
  return 0
}

case "$ACTION" in
  list)
    echo "Skills from $REPO_DIR in $DEST:"
    for s in "${SKILLS[@]}"; do printf '  %-26s %s\n' "$s" "$(state_of "$s")"; done
    ;;
  uninstall)
    echo "Removing skills from $DEST:"
    for s in "${SKILLS[@]}"; do uninstall_one "$s"; done
    ;;
  install)
    SKIPPED=0
    echo "Installing ${#SKILLS[@]} skills into $DEST ($MODE mode):"
    run mkdir -p "$DEST"
    for s in "${SKILLS[@]}"; do install_one "$s"; done
    echo "Checking prerequisites:"
    check_prereqs
    echo
    if [ "$SKIPPED" -gt 0 ]; then
      echo "$SKIPPED skill(s) were skipped because a skill of the same name already exists (see above)."
    fi
    echo "Done. New Claude Code sessions will load these skills."
    echo "In each repository, run the issue-board-setup skill once before planning Issues."
    [ "$SKIPPED" -eq 0 ] || exit 1
    ;;
esac
