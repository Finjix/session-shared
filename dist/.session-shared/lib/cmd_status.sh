# shellcheck shell=sh
# git ss status : team overview from the shared repository and worktrees.

ss_cmd_status() {
  ss_require_ctx
  _ss_last=$(git log -1 --format='%h %ad' --date=short --grep='^ss: consolidate' "$SS_BASE" 2>/dev/null)
  ss_say "project $SS_PROJ - $SS_BASE @ $(git rev-parse --short "$SS_BASE" 2>/dev/null); last consolidation: ${_ss_last:-never}"
  _ss_lk="$SS_COMMON/ss/consolidate.lock"
  [ -d "$_ss_lk" ] && ss_say "consolidation in progress: $(tr '\n' ' ' <"$_ss_lk/owner" 2>/dev/null)"
  printf '%-16s %-12s %-14s %s\n' MEMBER "AHEAD/BEHIND" "LAST-ACTIVITY" NOW
  for _ss_m in $(ss_members); do
    _ss_ab=$(git rev-list --left-right --count "$SS_BASE...refs/heads/$_ss_m" 2>/dev/null)
    _ss_b=$(printf '%s' "$_ss_ab" | awk '{print $1+0}')
    _ss_a=$(printf '%s' "$_ss_ab" | awk '{print $2+0}')
    _ss_act=$(ss_perl newest "$SS_ROOT/users/$_ss_m/.team")
    _ss_now=$(ss_perl now-line "$SS_ROOT/users/$_ss_m/.team/inbox/$_ss_m/NOW.md")
    _ss_me=; [ "$_ss_m" = "$SS_MEMBER" ] && _ss_me=' (you)'
    printf '%-16s %-12s %-14s %s\n' "$_ss_m$_ss_me" "+$_ss_a/-$_ss_b" "$_ss_act" "$_ss_now"
  done
}
