# shellcheck shell=sh
# git ss note pitfall|memory "<title>" [-m "<body>"]
# git ss note now "<what you are working on>"
# git ss note feedback <ID> "<helpful|wrong|outdated>: <why>"

ss_cmd_note() {
  _nt_kind=${1:-}
  [ $# -gt 0 ] && shift
  case $_nt_kind in
    pitfall|memory|now|feedback) ;;
    *) ss_die 'usage: git ss note pitfall|memory "<title>" [-m "<body>"] | note now "<text>" | note feedback <ID> "<text>"' ;;
  esac
  ss_require_member
  _nt_h=$(ss_detect_harness "" "$(ss_state_get harness)")
  _nt_sid=$(ss_env_session)
  [ -n "$_nt_sid" ] || _nt_sid=$(ss_state_get session)
  mkdir -p "$SS_TOP/$SS_INBOX"

  case $_nt_kind in
    now)
      [ $# -gt 0 ] || ss_die 'usage: git ss note now "<what you are working on, which areas/files>"'
      ss_perl render "$SS_SUITE/templates/now.md" "member=$SS_MEMBER" "updated=$(ss_now)" "text=$*" >"$SS_TOP/$SS_INBOX/NOW.md"
      ss_say "updated $SS_INBOX/NOW.md"
      ;;
    feedback)
      _nt_id=${1:-}
      [ $# -gt 0 ] && shift
      printf '%s' "$_nt_id" | grep -Eq '^[PDCEA]-[0-9]{4}$' || ss_die 'usage: git ss note feedback <ID> "<helpful|wrong|outdated>: <why>"'
      [ $# -gt 0 ] || ss_die "feedback text is required"
      _nt_rel="$SS_INBOX/feedback/$(ss_stamp)-$_nt_id.md"
      mkdir -p "$SS_TOP/$SS_INBOX/feedback"
      ss_perl render "$SS_SUITE/templates/feedback.md" "member=$SS_MEMBER" "created=$(ss_now)" "entry=$_nt_id" "text=$*" >"$SS_TOP/$_nt_rel"
      ss_say "recorded feedback on $_nt_id: $_nt_rel"
      ;;
    pitfall|memory)
      _nt_title=${1:-}
      [ -n "$_nt_title" ] || ss_die "usage: git ss note $_nt_kind \"<title>\" [-m \"<body>\"]"
      shift
      _nt_body=
      while [ $# -gt 0 ]; do
        case $1 in
          -m|--message) [ $# -ge 2 ] || ss_die "-m needs a value"; _nt_body="${_nt_body:+$_nt_body
}$2"; shift ;;
          *) ss_die "note: unknown argument '$1' (quote the title; pass the body with -m)" ;;
        esac
        shift
      done
      _nt_slug=$(ss_perl slug "$_nt_title")
      if [ "$_nt_kind" = pitfall ]; then
        _nt_rel="$SS_INBOX/pitfalls/$(ss_stamp)-$_nt_slug.md"
        [ -n "$_nt_body" ] || _nt_body='- Symptom:
- Cause:
- Fix:
- Scope:
- Verified-by:'
      else
        _nt_rel="$SS_INBOX/memory/$_nt_slug.md"
        [ -e "$SS_TOP/$_nt_rel" ] && _nt_rel="$SS_INBOX/memory/$_nt_slug-$(ss_stamp).md"
        [ -n "$_nt_body" ] || _nt_body='<!-- the fact, convention or reference; then "Basis:" where you saw it or how you verified it -->'
      fi
      mkdir -p "$(dirname "$SS_TOP/$_nt_rel")"
      ss_perl render "$SS_SUITE/templates/$_nt_kind.md" "member=$SS_MEMBER" "harness=$_nt_h" "session=$_nt_sid" \
        "created=$(ss_now)" "title=$_nt_title" "body=$_nt_body" >"$SS_TOP/$_nt_rel"
      ss_say "created $_nt_rel (visible to the team now; edit it to add details)"
      ;;
  esac
}
