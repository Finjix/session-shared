# shellcheck shell=sh
# git ss end [--harness H] [--session ID]
# Final capture, mark the session notes as done, and commit .team/inbox/<you>/ only.

ss_cmd_end() {
  _en_harg=; _en_sarg=
  while [ $# -gt 0 ]; do
    case $1 in
      --harness) _en_harg=${2:-}; shift ;;
      --session) _en_sarg=${2:-}; shift ;;
      *) ss_die "end: unknown option $1" ;;
    esac
    shift
  done
  ss_require_member
  _en_sid=${_en_sarg:-$(ss_env_session)}
  [ -n "$_en_sid" ] || _en_sid=$(ss_state_get session)
  _en_h=$(ss_detect_harness "" "${_en_harg:-$(ss_state_get harness)}")

  if [ -n "$_en_sid" ] && _en_tp=$(ss_locate_transcript "$_en_h" "$_en_sid"); then
    ss_capture_one "$_en_h" "$_en_sid" "$_en_tp" >/dev/null 2>&1 || ss_warn "transcript capture failed (see .team/raw/.log)"
  fi
  _en_j=
  [ -n "$_en_sid" ] && _en_j=$(ss_journal_for "$_en_sid")
  if [ -n "$_en_j" ]; then
    ss_perl fm-set "$SS_TOP/$_en_j" status done
    ss_perl fm-set "$SS_TOP/$_en_j" ended "$(ss_now)"
    ss_say "session notes finalized: $_en_j"
  else
    ss_warn "no session notes file found for this session (run git ss start to create one)"
  fi
  _en_before=$(git rev-parse -q --verify HEAD)
  ss_commit_inbox "ss($SS_MEMBER): session notes and inbox" "$_en_h" "$_en_sid" || ss_die "commit failed"
  if [ "$(git rev-parse -q --verify HEAD)" != "$_en_before" ]; then
    ss_say "committed .team/inbox/$SS_MEMBER/ on branch $SS_MEMBER ($(git rev-parse --short HEAD))"
  else
    ss_say "nothing new to commit in .team/inbox/$SS_MEMBER/"
  fi
}
