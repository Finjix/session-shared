# shellcheck shell=sh
# session-shared: building blocks shared by several commands (sourced by bin/ss).

ss_hooklog() {
  [ -n "${SS_TOP:-}" ] || return 0
  mkdir -p "$SS_TOP/.team/raw" 2>/dev/null
  printf '%s %s\n' "$(ss_now)" "$*" >>"$SS_TOP/.team/raw/.log" 2>/dev/null
}

# ss_fresh FILE SECONDS : true if FILE was modified within SECONDS
ss_fresh() { perl -e 'my @s = stat $ARGV[0]; exit(@s && time - $s[9] < $ARGV[1] ? 0 : 1)' "$1" "$2"; }

# ss_locate_transcript HARNESS SESSION_ID : print the harness-local transcript path
ss_locate_transcript() {
  [ -n "${2:-}" ] || return 1
  case $1 in
    claude-code)
      _lt_base="$(ss_unixpath "${CLAUDE_CONFIG_DIR:-$HOME/.claude}")/projects"
      for _lt_f in "$_lt_base"/*/"$2".jsonl; do
        [ -f "$_lt_f" ] && { printf '%s\n' "$_lt_f"; return 0; }
      done
      ;;
    codex)
      _lt_base="$(ss_unixpath "${CODEX_HOME:-$HOME/.codex}")/sessions"
      _lt_f=$(find "$_lt_base" -type f -name "rollout-*$2.jsonl" 2>/dev/null | head -n 1)
      [ -n "$_lt_f" ] && { printf '%s\n' "$_lt_f"; return 0; }
      ;;
  esac
  return 1
}

# ss_capture_one HARNESS SESSION_ID TRANSCRIPT : incremental mirror into .team/raw/<harness>/
ss_capture_one() {
  _co_h=$1; _co_sid=$2; _co_src=$3
  [ -n "$_co_sid" ] && [ -f "$_co_src" ] || return 1
  _co_raw="$SS_TOP/.team/raw/$_co_h"
  mkdir -p "$_co_raw" "$SS_TOP/.team/raw/.locks" 2>/dev/null
  _co_lk="$SS_TOP/.team/raw/.locks/$_co_sid"
  ss_lock "$_co_lk" 120 20 || return 1
  ss_perl capture --src "$_co_src" --dst "$_co_raw/$_co_sid.jsonl" --meta "$_co_raw/$_co_sid.meta" \
    --harness "$_co_h" --session "$_co_sid" --member "$SS_MEMBER" --host "$(ss_host)"
  _co_rc=$?
  ss_unlock "$_co_lk"
  # Claude Code auto memory: if it is not redirected into the inbox, mirror the local folder.
  if [ "$_co_h" = claude-code ] && ! grep -q '"autoMemoryDirectory"' "$SS_TOP/.claude/settings.local.json" 2>/dev/null; then
    ss_perl mirror "$(dirname "$_co_src")/memory" "$SS_TOP/$SS_INBOX/memory/claude-code"
  fi
  return $_co_rc
}

# Session notes ("journal") of a session id, relative to the worktree.
ss_journal_for() {
  _jf_id8=$(printf '%s' "$1" | cut -c1-8)
  [ -n "$_jf_id8" ] || return 1
  for _jf_f in "$SS_TOP/$SS_INBOX"/sessions/*-"$_jf_id8".md; do
    [ -f "$_jf_f" ] && { printf '%s\n' "${_jf_f#"$SS_TOP"/}"; return 0; }
  done
  return 1
}

# ss_journal_create HARNESS SESSION_ID : create session notes from the template, print the path
ss_journal_create() {
  _jc_id8=$(printf '%s' "$2" | cut -c1-8)
  _jc_rel="$SS_INBOX/sessions/$(date '+%Y%m%d-%H%M')-$1-$_jc_id8.md"
  mkdir -p "$SS_TOP/$SS_INBOX/sessions"
  ss_perl render "$SS_SUITE/templates/session.md" "member=$SS_MEMBER" "harness=$1" "session=$2" "started=$(ss_now)" >"$SS_TOP/$_jc_rel"
  printf '%s\n' "$_jc_rel"
}

# Last session seen in this worktree (fallback for harnesses that expose no session id).
ss_state_set() {
  mkdir -p "$SS_TOP/.team/raw/.state" 2>/dev/null
  printf 'harness=%s\nsession=%s\njournal=%s\n' "$1" "$2" "$3" >"$SS_TOP/.team/raw/.state/last-session"
}
ss_state_get() { sed -n "s/^$1=//p" "$SS_TOP/.team/raw/.state/last-session" 2>/dev/null; }

# ss_commit_inbox MESSAGE [HARNESS] [SESSION] : commit only this member's inbox
ss_commit_inbox() {
  _ci_msg=$1; _ci_h=${2:-}; _ci_s=${3:-}
  [ -d "$SS_TOP/$SS_INBOX" ] || return 0
  git add -A -- "$SS_INBOX" || return 1
  git diff --cached --quiet -- "$SS_INBOX" && return 0
  set -- -q -m "$_ci_msg"
  [ -n "$_ci_h" ] && set -- "$@" --trailer "Agent-Harness: $_ci_h"
  [ -n "$_ci_s" ] && set -- "$@" --trailer "Agent-Session: $_ci_s"
  git commit "$@" -- "$SS_INBOX"
}

# Commit inbox leftovers of earlier sessions, unless another session of this member is active.
ss_autosave() {
  [ -d "$SS_TOP/$SS_INBOX" ] || return 0
  [ -n "$(git status --porcelain -- "$SS_INBOX" 2>/dev/null)" ] || return 0
  for _as_m in "$SS_TOP"/.team/raw/*/*.meta; do
    [ -f "$_as_m" ] || continue
    [ "$(basename "$_as_m" .meta)" = "${1:-}" ] && continue
    ss_fresh "$_as_m" 600 && return 0
  done
  ss_commit_inbox "ss($SS_MEMBER): autosave inbox from earlier sessions" >/dev/null 2>&1
}

# Merge the base branch into this member branch when it moved; sets SS_SYNC_STATUS.
ss_sync_main() {
  SS_PRUNED=
  _sm_pre=$(git rev-parse -q --verify HEAD)
  if git merge-base --is-ancestor "$SS_BASE" HEAD 2>/dev/null; then
    SS_SYNC_STATUS="up to date with $SS_BASE"
  elif git merge -q --no-edit "$SS_BASE" >/dev/null 2>&1; then
    SS_SYNC_STATUS="merged the latest $SS_BASE"
    ss_keep_own_inbox "$_sm_pre"
  else
    git merge --abort >/dev/null 2>&1
    SS_SYNC_STATUS="$SS_BASE has updates but merging was skipped (conflict or uncommitted changes in the same files); run git ss sync when ready"
    return 1
  fi
  ss_prune_inbox
  return 0
}

# A member's inbox is owned by the member, never by main. After `consolidate --code` merged this
# branch into main, main deletes the inbox again; a fast-forward would carry that deletion here.
# Restore the inbox exactly as it was before the merge (pruning then removes consolidated items).
ss_keep_own_inbox() {
  [ -n "${1:-}" ] || return 0
  git diff --quiet "$1" HEAD -- "$SS_INBOX/" 2>/dev/null && return 0
  if git cat-file -e "$1:$SS_INBOX" 2>/dev/null; then
    git checkout -q "$1" -- "$SS_INBOX/" 2>/dev/null
  fi
  git diff --name-only --diff-filter=A "$1" HEAD -- "$SS_INBOX/" 2>/dev/null |
    while IFS= read -r _ko_p; do git rm -q --ignore-unmatch -- "$_ko_p" >/dev/null 2>&1; done
  git add -A -- "$SS_INBOX" 2>/dev/null
  git diff --cached --quiet -- "$SS_INBOX" ||
    git commit -q -m "ss($SS_MEMBER): keep own inbox after syncing $SS_BASE" -- "$SS_INBOX" >/dev/null 2>&1
}

# Drop inbox items that consolidation already processed (identical blob in the ledger).
# memory/ is a living folder and is never pruned.
ss_prune_inbox() {
  _pi_ledger="$SS_TOP/.team/ledger.tsv"
  [ -f "$_pi_ledger" ] || return 0
  _pi_tmp=$(mktemp) || return 1
  git ls-tree -r HEAD -- "$SS_INBOX/" | awk -F'\t' '{ split($1, a, " "); print $2 "\t" a[3] }' >"$_pi_tmp.tree"
  git diff --name-only HEAD -- "$SS_INBOX/" >"$_pi_tmp.dirty"
  awk -F'\t' -v m="$SS_MEMBER" -v tree="$_pi_tmp.tree" -v dirty="$_pi_tmp.dirty" '
    BEGIN {
      while ((getline l < tree) > 0) { split(l, t, "\t"); blob[t[1]] = t[2] }
      while ((getline l < dirty) > 0) { d[l] = 1 }
    }
    /^#/ { next }
    $2 == m && ($3 in blob) && blob[$3] == $4 && !($3 in d) && $3 !~ /\/memory\// && $3 !~ /\/NOW\.md$/ { print $3 }
  ' "$_pi_ledger" | sort -u >"$_pi_tmp"
  if [ -s "$_pi_tmp" ]; then
    while IFS= read -r _pi_p; do git rm -q -- "$_pi_p" >/dev/null 2>&1; done <"$_pi_tmp"
    git commit -q -m "ss($SS_MEMBER): drop inbox items already consolidated into the knowledge base" -- "$SS_INBOX" >/dev/null 2>&1
    SS_PRUNED=$(wc -l <"$_pi_tmp" | tr -d ' ')
  fi
  rm -f "$_pi_tmp" "$_pi_tmp.tree" "$_pi_tmp.dirty"
  return 0
}

# Hook payload -> _pl_sid _pl_tp _pl_src _pl_ev _pl_cwd (reads stdin)
ss_read_payload() {
  _pl_file=$(mktemp) || return 1
  cat >"$_pl_file"
  _pl_out=$(ss_perl payload "$_pl_file")
  rm -f "$_pl_file"
  {
    IFS= read -r _pl_sid
    IFS= read -r _pl_tp
    IFS= read -r _pl_src
    IFS= read -r _pl_ev
    IFS= read -r _pl_cwd
  } <<EOF
$_pl_out
EOF
  [ -n "$_pl_tp" ] && _pl_tp=$(ss_unixpath "$_pl_tp")
  return 0
}
