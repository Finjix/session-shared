# shellcheck shell=sh
# git ss capture [--hook] [--file PATH] [--harness H] [--session ID]
# Mirror a transcript incrementally into .team/raw/<harness>/<session>.jsonl (thinking and
# reasoning removed, secrets redacted). In --hook mode nothing is printed and the exit code
# is always 0, so a capture problem never disturbs the agent.

ss_cmd_capture() {
  _cp_hook=0; _cp_file=; _cp_harg=; _cp_sarg=
  while [ $# -gt 0 ]; do
    case $1 in
      --hook) _cp_hook=1 ;;
      --file) _cp_file=${2:-}; shift ;;
      --harness) _cp_harg=${2:-}; shift ;;
      --session) _cp_sarg=${2:-}; shift ;;
      *) [ "$_cp_hook" = 1 ] && return 0; ss_die "capture: unknown option $1" ;;
    esac
    shift
  done
  _pl_sid=; _pl_tp=
  if [ "$_cp_hook" = 1 ]; then
    exec >/dev/null
    ss_read_payload
  fi
  if ! ss_ctx || [ "$SS_IS_MAIN" = 1 ] || [ -z "$SS_MEMBER" ]; then
    [ "$_cp_hook" = 1 ] && return 0
    ss_die "run capture inside your member worktree (users/<name>/)"
  fi
  if [ "$_cp_hook" = 1 ] && mkdir -p "$SS_TOP/.team/raw" 2>/dev/null; then
    exec 2>>"$SS_TOP/.team/raw/.log"
  fi

  _cp_tp=${_pl_tp:-$(ss_unixpath "$_cp_file")}
  _cp_h=$(ss_detect_harness "$_cp_tp" "$_cp_harg")
  _cp_sid=${_pl_sid:-${_cp_sarg:-$(ss_env_session)}}
  if [ -z "$_cp_sid" ] && [ -n "$_cp_tp" ]; then
    _cp_sid=$(basename "$_cp_tp" | sed -e 's/\.jsonl.*$//' -e 's/^rollout-.*-\([0-9a-fA-F-]\{36\}\)$/\1/')
  fi
  if [ -z "$_cp_tp" ]; then
    # Hook environments do not always say which harness runs them: look in every known store.
    for _cp_try in "$_cp_h" claude-code codex; do
      _cp_tp=$(ss_locate_transcript "$_cp_try" "$_cp_sid") && { _cp_h=$_cp_try; break; }
    done
  fi
  if [ -z "$_cp_tp" ] || [ ! -f "$_cp_tp" ]; then
    ss_hooklog "capture: no transcript found (harness=$_cp_h session=$_cp_sid)"
    [ "$_cp_hook" = 1 ] && return 0
    ss_die "no transcript found for harness '$_cp_h' session '$_cp_sid' (pass --file <path>)"
  fi
  if ! ss_capture_one "$_cp_h" "$_cp_sid" "$_cp_tp"; then
    ss_hooklog "capture: failed for $_cp_h/$_cp_sid ($_cp_tp)"
    [ "$_cp_hook" = 1 ] && return 0
    ss_die "capture failed (see .team/raw/.log)"
  fi
  [ "$_cp_hook" = 1 ] || ss_say "mirrored $_cp_h session $_cp_sid -> .team/raw/$_cp_h/$_cp_sid.jsonl"
  return 0
}
