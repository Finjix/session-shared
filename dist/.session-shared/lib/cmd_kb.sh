# shellcheck shell=sh
# git ss kb                       print the knowledge-base index
# git ss kb new <category> "<title>"   (project root, during consolidation)
# git ss kb index | validate

ss_cmd_kb() {
  _kb_sub=${1:-list}
  [ $# -gt 0 ] && shift
  ss_require_ctx
  _kb_dir="$SS_TOP/.team/kb/entries"
  case $_kb_sub in
    list|show)
      cat "$SS_ROOT/.team/kb/INDEX.md" 2>/dev/null || git show "$SS_BASE:.team/kb/INDEX.md"
      ;;
    new)
      [ "$SS_IS_MAIN" = 1 ] || ss_die "knowledge-base entries are created in the project root during a consolidation"
      _kb_cat=${1:-}; _kb_title=${2:-}
      [ -n "$_kb_cat" ] && [ -n "$_kb_title" ] || ss_die 'usage: git ss kb new <pitfall|decision|convention|environment|architecture> "<title>"'
      _kb_id=$(ss_perl kb-next "$_kb_dir" "$_kb_cat") || exit 1
      mkdir -p "$_kb_dir"
      ss_perl render "$SS_SUITE/templates/kb-entry.md" "id=$_kb_id" "title=$_kb_title" "updated=$(ss_today)" >"$_kb_dir/$_kb_id.md"
      ss_say ".team/kb/entries/$_kb_id.md"
      ;;
    index)
      ss_perl kb-index "$_kb_dir" "$SS_TOP/.team/kb/INDEX.md" && ss_say "regenerated .team/kb/INDEX.md"
      ;;
    validate)
      ss_perl kb-validate "$_kb_dir" && ss_say "knowledge base is valid"
      ;;
    *) ss_die "usage: git ss kb [list|new|index|validate]" ;;
  esac
}
