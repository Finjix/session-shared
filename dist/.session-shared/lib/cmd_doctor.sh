# shellcheck shell=sh
# git ss doctor : check this machine, the shared repository and the current worktree.

ss_cmd_doctor() {
  _dr_bad=0
  _dr_ok()   { printf '  ok    %s\n' "$*"; }
  _dr_fix()  { printf '  FIX   %s\n' "$*"; _dr_bad=$((_dr_bad + 1)); }
  _dr_note() { printf '  note  %s\n' "$*"; }

  ss_say "session-shared doctor ($SS_VERSION)"
  if ss_git_version_ok; then _dr_ok "$(git --version)"; else _dr_fix "git 2.48+ required: $(git --version)"; fi
  if perl -MJSON::PP -e 1 2>/dev/null; then _dr_ok "perl + JSON::PP"; else _dr_fix "perl with JSON::PP missing (install the full Git for Windows, not MinGit)"; fi
  if git config --get user.name >/dev/null 2>&1; then _dr_ok "git identity: $(git config --get user.name)"; else _dr_fix 'git identity missing: git config --global user.name "Your Name"'; fi

  if ! ss_ctx; then
    _dr_fix "not inside a git worktree (or git refuses the share: run ss.cmd join <name> once to trust it)"
    return 1
  fi
  _dr_ok "repository $SS_ROOT (base branch $SS_BASE)"
  [ "$(git config --get alias.ss)" = '!sh .session-shared/bin/ss' ] && _dr_ok "alias git ss" || _dr_fix "alias.ss missing: run ss.cmd init in the project root"
  for _dr_kv in gc.auto=0 maintenance.auto=false worktree.useRelativePaths=true gc.worktreePruneExpire=never core.hooksPath=.session-shared/githooks; do
    _dr_k=${_dr_kv%%=*}; _dr_v=${_dr_kv#*=}
    [ "$(git config --get "$_dr_k")" = "$_dr_v" ] && _dr_ok "$_dr_k=$_dr_v" || _dr_fix "$_dr_k should be $_dr_v (re-run ss.cmd init)"
  done
  _dr_cr=$(printf '\r')
  if grep -l "$_dr_cr" "$SS_SUITE/bin/ss" "$SS_SUITE"/lib/*.sh "$SS_SUITE/githooks/pre-commit" >/dev/null 2>&1; then
    _dr_fix "suite scripts have CRLF line endings; check .gitattributes, then: git rm -r --cached -q .session-shared && git checkout -- .session-shared"
  else
    _dr_ok "suite scripts use LF line endings"
  fi
  case $SS_TOP in
    //*) _dr_note "git sees this worktree as $SS_TOP; open it in your agent through a mapped drive letter, never the \\\\server path" ;;
  esac

  if [ "$SS_IS_MAIN" = 1 ]; then
    _dr_note "this is the project root ($SS_BASE): reserved for consolidation; members work in users/<name>/"
  elif [ -n "$SS_MEMBER" ]; then
    [ "$SS_BRANCH" = "$SS_MEMBER" ] && _dr_ok "member $SS_MEMBER on branch $SS_BRANCH" || _dr_fix "users/$SS_MEMBER is on branch '$SS_BRANCH' (git switch $SS_MEMBER)"
    if grep -q 'claudeMdExcludes' "$SS_TOP/.claude/settings.local.json" 2>/dev/null; then _dr_ok ".claude/settings.local.json (claudeMdExcludes)"; else _dr_fix ".claude/settings.local.json missing: run ss.cmd join $SS_MEMBER again"; fi
    if grep -q 'autoMemoryDirectory' "$SS_TOP/.claude/settings.local.json" 2>/dev/null; then _dr_ok "Claude Code auto memory redirected into $SS_INBOX/memory/claude-code"
    else _dr_note "Claude Code auto memory is mirrored per turn (join through ss.cmd to redirect it)"; fi
  else
    _dr_fix "this folder is neither the project root nor users/<name>/"
  fi

  grep -qx '@AGENTS.md' "$SS_TOP/CLAUDE.md" 2>/dev/null && _dr_ok "CLAUDE.md imports AGENTS.md" || _dr_fix "CLAUDE.md does not import AGENTS.md (re-run init)"
  if grep -q '<!-- session-shared:begin' "$SS_TOP/AGENTS.md" 2>/dev/null; then
    _dr_sz=$(wc -c <"$SS_TOP/AGENTS.md" | tr -d ' ')
    [ "$_dr_sz" -lt 32768 ] && _dr_ok "AGENTS.md protocol present ($_dr_sz bytes)" || _dr_fix "AGENTS.md is $_dr_sz bytes; Codex reads at most 32 KiB"
  else
    _dr_fix "AGENTS.md has no session-shared block (re-run init)"
  fi
  grep -q 'git ss start --hook' "$SS_TOP/.claude/settings.json" 2>/dev/null && _dr_ok "Claude Code hooks (.claude/settings.json)" || _dr_fix "Claude Code hooks missing in .claude/settings.json"
  grep -q 'git ss start --hook' "$SS_TOP/.codex/hooks.json" 2>/dev/null && _dr_ok "Codex hooks (.codex/hooks.json; trust them once with /hooks)" || _dr_fix "Codex hooks missing in .codex/hooks.json"

  if [ -n "${CODEX_SANDBOX:-}" ]; then
    case $(uname -s 2>/dev/null) in
      MINGW*|MSYS*|CYGWIN*) _dr_fix "Codex runs sandboxed; on Windows its sandbox cannot use network drives: start Codex with --sandbox danger-full-access" ;;
      *) _dr_note "Codex runs sandboxed: add $SS_COMMON to sandbox_workspace_write.writable_roots so git can commit" ;;
    esac
  fi
  if [ "$_dr_bad" = 0 ]; then ss_say "all checks passed"; else ss_say "$_dr_bad item(s) to fix"; return 1; fi
}
