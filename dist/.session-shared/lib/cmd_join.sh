# shellcheck shell=sh
# ss.cmd join <name>   (or: sh ss.sh join <name>, or git ss join <name>)
# Create branch <name> from main and its worktree users/<name>/, trust the share for git,
# and write the member's local agent settings.

ss_cmd_join() {
  _jn_name=${1:-}
  ss_require_ctx
  [ -n "$_jn_name" ] || ss_die "usage: ss.cmd join <name>   (2-31 lowercase letters, digits or '-', e.g. zhangsan)"
  ss_valid_name "$_jn_name" || ss_die "invalid name '$_jn_name': use 2-31 lowercase ASCII letters, digits or '-', starting with a letter; main/master/users/... are reserved"
  ss_git_version_ok || ss_die "git 2.48 or newer is required (found: $(git --version))"
  git config --get user.name >/dev/null 2>&1 && git config --get user.email >/dev/null 2>&1 ||
    ss_die "set your git identity first:
  git config --global user.name \"Your Name\"
  git config --global user.email you@example.com"
  ss_safe_dir_ensure "$SS_ROOT"

  _jn_wt="$SS_ROOT/users/$_jn_name"
  if [ -f "$_jn_wt/.git" ]; then
    ss_say "users/$_jn_name already exists; refreshing its local settings."
  else
    if git show-ref -q --verify "refs/heads/$_jn_name"; then
      git worktree add -q --relative-paths --lock --reason "session-shared member worktree" "$_jn_wt" "$_jn_name"
    else
      git worktree add -q --relative-paths --lock --reason "session-shared member worktree" -b "$_jn_name" "$_jn_wt" "$SS_BASE"
    fi || ss_die "git worktree add failed"
  fi

  # Drive-letter form of the project root (ss.cmd passes the folder it was started from).
  _jn_win=
  if [ -n "${SS_ROOT_HINT:-}" ]; then
    _jn_win=$(ss_winpath "$SS_ROOT_HINT")
    _jn_win=${_jn_win%/}
    case $_jn_win in //*|\\\\*) _jn_win= ;; esac
  fi
  _jn_mem=
  [ -n "$_jn_win" ] && _jn_mem="$_jn_win/users/$_jn_name/.team/inbox/$_jn_name/memory/claude-code"
  ss_perl local-settings "$_jn_wt/.claude/settings.local.json" "$SS_PROJ" "$_jn_mem" || ss_die "could not write .claude/settings.local.json"

  (
    cd "$_jn_wt" || exit 1
    _jn_in=".team/inbox/$_jn_name"
    mkdir -p "$_jn_in/sessions" "$_jn_in/pitfalls" "$_jn_in/memory/claude-code"
    [ -f "$_jn_in/NOW.md" ] || ss_perl render "$SS_SUITE/templates/now.md" "member=$_jn_name" "updated=$(ss_now)" \
      "text=_Nothing yet. Update with: git ss note now \"<what you are working on>\"_" >"$_jn_in/NOW.md"
    [ -f "$_jn_in/memory/claude-code/.gitkeep" ] || : >"$_jn_in/memory/claude-code/.gitkeep"
    git add -A -- "$_jn_in" && { git diff --cached --quiet -- "$_jn_in" || git commit -q -m "ss($_jn_name): join" -- "$_jn_in"; }
  ) || ss_die "could not create the inbox for $_jn_name"

  if [ -n "$_jn_win" ]; then
    _jn_show=$(printf '%s/users/%s' "$_jn_win" "$_jn_name" | tr '/' '\\')
    command -v cygpath >/dev/null 2>&1 || _jn_show="$_jn_win/users/$_jn_name"
  else
    _jn_show="<project folder>/users/$_jn_name"
  fi
  [ -n "$_jn_mem" ] || _jn_note="
  (Claude Code memory is mirrored from your machine on each turn; run join through ss.cmd to redirect it directly.)"
  cat <<EOF
Joined as $_jn_name (branch $_jn_name, worktree users/$_jn_name).

Open this folder as your agent workspace, through the drive letter (never \\\\server\\share):
  $_jn_show

- Claude Code: open the folder and trust it; the project hooks then run by themselves.${_jn_note:-}
- Codex: open the folder, trust the project, then run /hooks and trust the session-shared hooks.
  On Windows start Codex with --sandbox danger-full-access: its sandbox cannot use network drives.
- Other agents read AGENTS.md; they run git ss start / note / end themselves.
EOF
}
