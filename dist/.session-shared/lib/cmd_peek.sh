# shellcheck shell=sh
# git ss peek <keywords...> [--raw] [--max N]
# Search the knowledge base, every member's inbox on the share (committed or not), recent
# commits on all branches and, with --raw, mirrored transcripts.

ss_cmd_peek() {
  _pk_raw=0; _pk_max=25; _pk_q=
  while [ $# -gt 0 ]; do
    case $1 in
      --raw) _pk_raw=1 ;;
      --max) _pk_max=${2:-25}; shift ;;
      *) _pk_q="${_pk_q:+$_pk_q }$1" ;;
    esac
    shift
  done
  [ -n "$_pk_q" ] || ss_die "usage: git ss peek <keywords...> [--raw]"
  ss_require_ctx

  _pk_kb="$SS_ROOT/.team/kb/entries"
  [ -d "$_pk_kb" ] || _pk_kb="$SS_TOP/.team/kb/entries"
  set -- --max "$_pk_max" --src "kb|$_pk_kb|"
  for _pk_m in $(ss_members); do
    set -- "$@" --src "$_pk_m|$SS_ROOT/users/$_pk_m/.team/inbox/$_pk_m|.team/inbox/$_pk_m/"
  done
  ss_say "== Knowledge base and team notes (open with: git ss show <ID> | git ss show <member>:<path>)"
  ss_perl peek "$@" -- "$_pk_q"

  set --
  for _pk_t in $_pk_q; do set -- "$@" "--grep=$_pk_t"; done
  _pk_log=$(git log --all --no-merges -i --since=60.days -n 12 --source --format='  %h %ad [%S] %s' --date=short "$@" 2>/dev/null | sed 's#\[refs/heads/#[#')
  ss_say "== Commits on all branches (last 60 days; inspect with git show <hash>)"
  ss_say "${_pk_log:-  (no matching commit messages)}"

  if [ "$_pk_raw" = 1 ]; then
    set -- --max 10
    for _pk_m in $(ss_members); do
      set -- "$@" --src "$_pk_m|$SS_ROOT/users/$_pk_m/.team/raw"
    done
    ss_say "== Mirrored transcripts (all keywords must match)"
    ss_perl peek-raw "$@" -- "$_pk_q"
  fi
}
