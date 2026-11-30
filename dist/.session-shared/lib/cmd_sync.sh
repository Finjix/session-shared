# shellcheck shell=sh
# git ss sync : merge the latest main into your branch and drop consolidated inbox items.

ss_cmd_sync() {
  ss_require_member
  if ss_sync_main; then
    ss_say "$SS_MEMBER: $SS_SYNC_STATUS${SS_PRUNED:+; dropped $SS_PRUNED consolidated inbox item(s)}"
  else
    ss_say "$SS_MEMBER: $SS_SYNC_STATUS"
    ss_say "  To merge by hand: git merge $SS_BASE  (resolve conflicts, commit), then run git ss sync again."
    return 1
  fi
}
