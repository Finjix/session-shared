# shellcheck shell=sh
# session-shared: generic helpers (POSIX sh). Sourced by bin/ss.

SS_VERSION=$(cat "$SS_SUITE/VERSION" 2>/dev/null || echo dev)
SS_PL="$SS_SUITE/lib/ss.pl"
SS_TAB=$(printf '\t')

ss_die()  { printf 'session-shared: %s\n' "$*" >&2; exit 1; }
ss_warn() { printf 'session-shared: warning: %s\n' "$*" >&2; }
ss_say()  { printf '%s\n' "$*"; }
ss_perl() { perl "$SS_PL" "$@"; }

ss_now()   { date '+%Y-%m-%dT%H:%M:%S%z'; }
ss_today() { date '+%Y-%m-%d'; }
ss_stamp() { date '+%Y%m%d-%H%M%S'; }
ss_epoch() { date '+%s'; }
ss_host()  { hostname 2>/dev/null || uname -n 2>/dev/null || echo unknown; }
ss_rand8() { od -An -N4 -tx1 /dev/urandom 2>/dev/null | tr -d ' \n' || printf '%08x' "$$"; }

ss_usage() {
  cat <<'EOF'
session-shared - shared memory, session notes and pitfalls for agent teams (git ss <command>)

Setup (from the project root, via ss.cmd on Windows or sh ss.sh elsewhere):
  init                      install session-shared into this project (once)
  join <name>               create your branch + worktree users/<name>/ (once per member)

In your worktree:
  start [--harness H]       begin a session: sync main, create session notes, print team digest
  peek <keywords> [--raw]   search knowledge base, everyone's notes (incl. uncommitted), commits
  show <ID>|<member>:<path>|<member>
                            print a kb entry, a teammate's file, or a teammate's branch summary
  note pitfall|memory "<title>" [-m "<body>"]
  note now "<what you are working on>"
  note feedback <ID> "<helpful|wrong|outdated>: <why>"
  capture [--file F]        mirror the current transcript to .team/raw (hooks do this automatically)
  end                       finalize session notes and commit .team/inbox/<you>/
  sync                      merge main into your branch, drop consolidated inbox items
  status                    team overview
  doctor                    check this machine and project setup

In the project root (main), to consolidate knowledge:
  consolidate prepare [--code <b1,b2>|--code-all] | apply [--dry-run] [--force] | propagate | abort
  kb new <pitfall|decision|convention|environment|architecture> "<title>" | kb index | kb validate
EOF
}

# --- repository context -----------------------------------------------------------------
# Sets SS_TOP (this worktree), SS_COMMON (shared .git), SS_ROOT (project root = main worktree),
# SS_BASE (consolidation branch), SS_BRANCH, SS_PROJ, SS_MEMBER, SS_IS_MAIN.
ss_ctx() {
  SS_TOP=$(git rev-parse --show-toplevel 2>/dev/null) || return 1
  SS_COMMON=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || return 1
  SS_ROOT=$(dirname "$SS_COMMON")
  SS_BASE=$(git config --get ss.base 2>/dev/null) || SS_BASE=main
  SS_BRANCH=$(git symbolic-ref --short -q HEAD 2>/dev/null) || SS_BRANCH=
  SS_PROJ=$(basename "$SS_ROOT")
  SS_MEMBER=
  SS_IS_MAIN=0
  if [ "$SS_TOP" = "$SS_ROOT" ]; then
    SS_IS_MAIN=1
  else
    case $SS_TOP in
      "$SS_ROOT"/users/*)
        SS_MEMBER=${SS_TOP#"$SS_ROOT"/users/}
        case $SS_MEMBER in */*) SS_MEMBER= ;; esac
        ;;
    esac
  fi
  SS_INBOX=".team/inbox/$SS_MEMBER"
  return 0
}

ss_require_ctx() {
  ss_ctx || ss_die "not inside a git worktree of a session-shared project"
  git config --get alias.ss >/dev/null 2>&1 || ss_die "this project is not initialized (run ss.cmd init in the project root)"
}

ss_require_member() {
  ss_require_ctx
  if [ "$SS_IS_MAIN" = 1 ]; then
    ss_die "you are in the project root (branch $SS_BASE), which is reserved for consolidation.
  Join once with:  ss.cmd join <name>   (or: git ss join <name>)
  then open users/<name>/ as your agent workspace."
  fi
  [ -n "$SS_MEMBER" ] || ss_die "this worktree is not a member worktree (expected users/<name>/)"
  [ "$SS_BRANCH" = "$SS_MEMBER" ] || ss_die "worktree users/$SS_MEMBER is on branch '${SS_BRANCH:-detached}', expected '$SS_MEMBER' (git switch $SS_MEMBER)"
}

ss_require_main() {
  ss_require_ctx
  [ "$SS_IS_MAIN" = 1 ] || ss_die "run this in the project root (the $SS_BASE worktree), not in users/$SS_MEMBER"
  [ "$SS_BRANCH" = "$SS_BASE" ] || ss_die "the project root must be on branch $SS_BASE (currently '${SS_BRANCH:-detached}')"
}

# Member names: lowercase ASCII, so branches never collide on case-insensitive shares.
ss_valid_name() {
  case $1 in
    main|master|head|origin|users|kb|inbox|ss|team|consolidate) return 1 ;;
  esac
  [ "$1" = "$SS_BASE" ] && return 1
  printf '%s' "$1" | grep -Eq '^[a-z][a-z0-9-]{1,30}$'
}

# Member worktrees present on the share (prints names).
ss_members() {
  [ -d "$SS_ROOT/users" ] || return 0
  for _d in "$SS_ROOT"/users/*; do
    [ -f "$_d/.git" ] || continue
    basename "$_d"
  done
}

# --- locking: mkdir is atomic on SMB; owner file records host/pid/time --------------------
# ss_lock DIR STALE_SECONDS [WAIT_SECONDS]
ss_lock() {
  _ld=$1; _stale=${2:-600}; _wait=${3:-0}; _t=0
  mkdir -p "$(dirname "$_ld")" 2>/dev/null
  while :; do
    if mkdir "$_ld" 2>/dev/null; then
      printf 'host=%s\npid=%s\nuser=%s\ntime=%s\n' "$(ss_host)" "$$" "${USER:-${USERNAME:-unknown}}" "$(ss_epoch)" >"$_ld/owner"
      return 0
    fi
    _since=$(sed -n 's/^time=//p' "$_ld/owner" 2>/dev/null)
    [ -n "$_since" ] || _since=$(perl -e 'print +((stat shift)[9] || 0)' "$_ld")
    if [ $(($(ss_epoch) - ${_since:-0})) -gt "$_stale" ]; then
      ss_warn "removing stale lock $(basename "$_ld") ($(sed -n 's/^host=//p' "$_ld/owner" 2>/dev/null))"
      rm -rf "$_ld"
      continue
    fi
    [ "$_t" -ge "$_wait" ] && return 1
    sleep 1
    _t=$((_t + 1))
  done
}
ss_unlock() { rm -rf "$1"; }

# --- harness detection --------------------------------------------------------------------
# ss_detect_harness [transcript-path] [fallback]
ss_detect_harness() {
  if [ -n "${1:-}" ]; then
    _dh_p=$(ss_unixpath "$1")
    if [ -n "${CLAUDE_CONFIG_DIR:-}" ]; then
      case $_dh_p in "$(ss_unixpath "$CLAUDE_CONFIG_DIR")"/projects/*) echo claude-code; return ;; esac
    fi
    if [ -n "${CODEX_HOME:-}" ]; then
      case $_dh_p in "$(ss_unixpath "$CODEX_HOME")"/*) echo codex; return ;; esac
    fi
  fi
  case ${1:-} in
    */.claude/projects/*|*\\.claude\\projects\\*) echo claude-code; return ;;
    */.codex/*|*\\.codex\\*|*/rollout-*.jsonl*|*\\rollout-*.jsonl*) echo codex; return ;;
    */.cursor/*|*\\.cursor\\*) echo cursor; return ;;
    *antigravity*) echo antigravity; return ;;
    */.gemini/*|*\\.gemini\\*) echo gemini; return ;;
  esac
  if [ -n "${SS_HARNESS:-}" ]; then echo "$SS_HARNESS"
  elif [ -n "${CODEX_THREAD_ID:-}" ]; then echo codex
  elif [ -n "${CURSOR_AGENT:-}${CURSOR_TRANSCRIPT_PATH:-}" ]; then echo cursor
  elif [ -n "${ANTIGRAVITY_AGENT:-}" ]; then echo antigravity
  elif [ -n "${GEMINI_CLI:-}" ]; then echo gemini
  elif [ -n "${CLAUDE_CODE_SESSION_ID:-}${CLAUDECODE:-}${CLAUDE_PROJECT_DIR:-}" ]; then echo claude-code
  elif [ -n "${2:-}" ]; then echo "$2"
  else echo other
  fi
}

# Session id of the agent running this shell, if the harness exposes it.
ss_env_session() {
  if [ -n "${CLAUDE_CODE_SESSION_ID:-}" ]; then echo "$CLAUDE_CODE_SESSION_ID"
  elif [ -n "${CODEX_THREAD_ID:-}" ]; then echo "$CODEX_THREAD_ID"
  fi
}

# Unix-style path for a Windows path (no-op elsewhere).
ss_unixpath() {
  case $1 in
    [A-Za-z]:[\\/]*|\\\\*) if command -v cygpath >/dev/null 2>&1; then cygpath -u "$1"; else printf '%s\n' "$1" | tr '\\' '/'; fi ;;
    *) printf '%s\n' "$1" ;;
  esac
}

# Mixed Windows path (C:/x/y) when on Windows; unchanged elsewhere.
ss_winpath() {
  if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else printf '%s\n' "$1"; fi
}

# git safe.directory entries for the project (global config; repo config is ignored by git).
ss_safe_dir_ensure() {
  _p=$(git -c safe.directory='*' -C "$1" rev-parse --show-toplevel 2>/dev/null) || return 1
  case $_p in //*) _e="%(prefix)/$_p" ;; *) _e=$_p ;; esac
  _have=$(git config --global --get-all safe.directory 2>/dev/null)
  printf '%s\n' "$_have" | grep -qxF '*' && return 0
  for _v in "$_e" "$_e/*"; do
    if ! printf '%s\n' "$_have" | grep -qxF -- "$_v"; then
      git config --global --add safe.directory "$_v" && ss_say "git: trusted $_v (global safe.directory)"
    fi
  done
}

ss_git_version_ok() {
  _v=$(git --version | sed -n 's/^git version \([0-9]*\)\.\([0-9]*\).*/\1 \2/p')
  set -- $_v
  [ "${1:-0}" -gt 2 ] || { [ "${1:-0}" -eq 2 ] && [ "${2:-0}" -ge 48 ]; }
}
