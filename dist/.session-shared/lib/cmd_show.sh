# shellcheck shell=sh
# git ss show <ID>                 knowledge-base entry, e.g. P-0003
# git ss show <member>:<path>      a file from a teammate's worktree (uncommitted version first)
# git ss show <member>             a teammate's branch: commits, changed files, uncommitted work

ss_cmd_show() {
  [ $# -ge 1 ] || ss_die "usage: git ss show <ID> | <member>:<path> | <member>"
  ss_require_ctx
  _sh_a=$1
  case $_sh_a in
    [PDCEA]-[0-9][0-9][0-9][0-9])
      _sh_f="$SS_ROOT/.team/kb/entries/$_sh_a.md"
      if [ -f "$_sh_f" ]; then cat "$_sh_f"; else git show "$SS_BASE:.team/kb/entries/$_sh_a.md"; fi
      ;;
    *:*)
      _sh_m=${_sh_a%%:*}; _sh_p=${_sh_a#*:}
      case $_sh_p in /*|*..*|[A-Za-z]:*) ss_die "the path must be relative to the member's worktree" ;; esac
      if [ -f "$SS_ROOT/users/$_sh_m/$_sh_p" ]; then
        cat "$SS_ROOT/users/$_sh_m/$_sh_p"
      else
        git show "refs/heads/$_sh_m:$_sh_p" || ss_die "not found: $_sh_a"
      fi
      ;;
    *)
      _sh_m=$_sh_a
      git show-ref -q --verify "refs/heads/$_sh_m" || ss_die "no member branch named '$_sh_m'"
      ss_say "== $_sh_m: commits not in $SS_BASE"
      git log --oneline -n 20 "$SS_BASE..refs/heads/$_sh_m"
      ss_say "== $_sh_m: files changed compared with $SS_BASE"
      git diff --stat "$SS_BASE...refs/heads/$_sh_m" | tail -n 25
      if [ -f "$SS_ROOT/users/$_sh_m/.git" ]; then
        ss_say "== $_sh_m: uncommitted changes in users/$_sh_m"
        git -C "$SS_ROOT/users/$_sh_m" status --short 2>/dev/null | head -n 30
        ss_say "== $_sh_m: NOW"
        ss_perl now-line "$SS_ROOT/users/$_sh_m/.team/inbox/$_sh_m/NOW.md"
      fi
      ;;
  esac
}
