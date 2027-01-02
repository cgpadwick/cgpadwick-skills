#!/usr/bin/env bash
# Install the skills in this repository as personal skills for detected coding agents, so every session on this
# machine can use them. By default each skill is a symlink into this checkout, so `git pull` updates them.
#
#   ./install.sh               install (symlinks) for each detected agent
#   ./install.sh --copy        install copies instead of symlinks (re-run after `git pull` to update)
#   ./install.sh --list        show what is installed
#   ./install.sh --uninstall   remove the skills this installer installed
#
# Options: --dest DIR (install only there, bypassing detection), --force (move aside a skill
# of the same name that this installer did not install), --dry-run, -h/--help.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
SRC="$REPO_DIR/skills"
DEST="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/skills"
DESTS=()
AGENTS=()
DEST_ARG=0
MARKER=".installed-by-cgpadwick-skills"
ACTION=install
MODE="link"
LIST_ARG=0
UNINSTALL_ARG=0
COPY_ARG=0
LINK_ARG=0
FORCE=0
DRY=0

usage() { sed -n '2,11p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; }

while [ $# -gt 0 ]; do
  case "$1" in
    --copy) MODE="copy"; COPY_ARG=1 ;;
    --link) MODE="link"; LINK_ARG=1 ;;
    --list) ACTION=list; LIST_ARG=1 ;;
    --uninstall) ACTION=uninstall; UNINSTALL_ARG=1 ;;
    --force) FORCE=1 ;;
    --dry-run) DRY=1 ;;
    --dest) [ $# -ge 2 ] || { echo "--dest needs a directory" >&2; exit 2; }; DEST="$2"; DEST_ARG=1; shift ;;
    --dest=*) DEST="${1#--dest=}"; DEST_ARG=1 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
  shift
done

if [ "$LIST_ARG" = 1 ]; then
  if [ "$UNINSTALL_ARG" = 1 ] || [ "$COPY_ARG" = 1 ] || [ "$LINK_ARG" = 1 ] || [ "$FORCE" = 1 ]; then
    echo "--list cannot be combined with --uninstall, install/mode options, or --force" >&2
    exit 2
  fi
fi
if [ "$COPY_ARG" = 1 ] && [ "$LINK_ARG" = 1 ]; then
  echo "--copy cannot be combined with --link" >&2
  exit 2
fi
if [ "$UNINSTALL_ARG" = 1 ] && { [ "$COPY_ARG" = 1 ] || [ "$LINK_ARG" = 1 ]; }; then
  echo "--uninstall cannot be combined with --copy or --link" >&2
  exit 2
fi

dest_for_agent() {
  case "$1" in
    claude) AGENT_DEST="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/skills" ;;
    omp) AGENT_DEST="$HOME/.omp/agent/skills" ;;
    codex) AGENT_DEST="${CODEX_HOME:-$HOME/.codex}/skills" ;;
    opencode) AGENT_DEST="${XDG_CONFIG_HOME:-$HOME/.config}/opencode/skills" ;;
    hermes) AGENT_DEST="${HERMES_HOME:-$HOME/.hermes}/skills" ;;
  esac
}

# Detect user-global skill directories from the agent CLIs on PATH. --dest is an explicit override.
detect_agents() {
  local agent
  for agent in claude omp codex opencode hermes; do
    if command -v "$agent" >/dev/null 2>&1; then
      dest_for_agent "$agent"
      AGENTS+=("$agent")
      DESTS+=("$AGENT_DEST")
    fi
  done
}

if [ "$DEST_ARG" = 1 ]; then
  AGENTS=(custom)
  DESTS=("$DEST")
else
  detect_agents
  if [ ${#DESTS[@]} -eq 0 ]; then
    echo "No supported agent CLI found on PATH; defaulting to Claude Code."
    AGENTS=(claude)
    DESTS=("${CLAUDE_CONFIG_DIR:-$HOME/.claude}/skills")
  fi
fi

run() { if [ "$DRY" = 1 ]; then echo "  (dry run) $*"; else "$@"; fi; }

# Every folder under skills/ with a SKILL.md is a skill.
SKILLS=()
for d in "$SRC"/*/; do
  [ -f "$d/SKILL.md" ] && SKILLS+=("$(basename "$d")")
done
[ ${#SKILLS[@]} -gt 0 ] || { echo "No skills found under $SRC" >&2; exit 1; }

# A marker is ownership evidence only when its single source record names this skill.
marker_matches_source() {
  local marker="$1" expected="$2"
  [ -f "$marker" ] || return 1
  [ "$(sed -n 's/^source: //p' "$marker")" = "$expected" ]
}

# Prints the state of $DEST/<name>: missing, linked (an exact symlink to this checkout),
# copied (a copy made by this installer), or other (anything else: not ours, never touched
# without --force). Foreign broken links are other, not stale managed links.
state_of() {
  local dst="$DEST/$1"
  if [ -L "$dst" ]; then
    if [ "$(readlink "$dst")" = "$SRC/$1" ]; then echo linked; else echo other; fi
  elif [ -d "$dst" ] && marker_matches_source "$dst/$MARKER" "$SRC/$1"; then echo copied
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
      run rm -f "$dst" ;;
    copied) run rm -rf "$dst" ;;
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
    if [ "$DRY" = 1 ]; then
      run ln -s "$src" "$dst"
      echo "  + $name -> $src"
    elif ln -s "$src" "$dst" 2>/dev/null && [ -L "$dst" ]; then
      echo "  + $name -> $src"
    else
      # Some Windows shells report success without creating a symlink.
      # Remove only the partial destination created by this attempt, then copy.
      if [ -e "$dst" ] && [ ! -L "$dst" ]; then rm -rf "$dst"; fi
      run cp -R "$src" "$dst"
      if [ "$DRY" != 1 ]; then
        {
          echo "source: $src"
          echo "commit: $(git -C "$REPO_DIR" rev-parse --short HEAD 2>/dev/null || echo unknown)"
          echo "installed: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
        } > "$dst/$MARKER"
      fi
      echo "  + $name (copied; symlink unavailable)"
    fi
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
    linked) run rm -f "$dst"; echo "  - $name" ;;
    copied) run rm -rf "$dst"; echo "  - $name" ;;
    other)
      if [ "$FORCE" = 1 ] && [ -L "$dst" ] && [ ! -e "$dst" ]; then
        # A forced uninstall removes only the foreign broken link, never its target.
        run rm -f "$dst"; echo "  - $name (foreign broken link; forced)"
      else
        echo "  ! $name: $dst was not installed by this script; left alone"
      fi ;;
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
    scopes="$(gh api -i user 2>/dev/null | tr -d '\r' | { grep -i '^x-oauth-scopes:' || true; } | cut -d' ' -f2-)"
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
    for i in "${!DESTS[@]}"; do
      DEST="${DESTS[$i]}"
      echo "Skills from $REPO_DIR for ${AGENTS[$i]} in $DEST:"
      for s in "${SKILLS[@]}"; do printf '  %-26s %s\n' "$s" "$(state_of "$s")"; done
    done
    ;;
  uninstall)
    for i in "${!DESTS[@]}"; do
      DEST="${DESTS[$i]}"
      echo "Removing skills for ${AGENTS[$i]} from $DEST:"
      for s in "${SKILLS[@]}"; do uninstall_one "$s"; done
    done
    ;;
  install)
    SKIPPED=0
    for i in "${!DESTS[@]}"; do
      DEST="${DESTS[$i]}"
      echo "Installing ${#SKILLS[@]} skills for ${AGENTS[$i]} into $DEST ($MODE mode):"
      run mkdir -p "$DEST"
      for s in "${SKILLS[@]}"; do install_one "$s"; done
    done
    echo "Checking prerequisites:"
    check_prereqs
    echo
    if [ "$SKIPPED" -gt 0 ]; then
      echo "$SKIPPED skill(s) were skipped because a skill of the same name already exists (see above)."
    fi
    echo "Done. New agent sessions will load these skills."
    echo "In each repository, run the issue-board-setup skill once before planning Issues."
    [ "$SKIPPED" -eq 0 ] || exit 1
    ;;
esac
