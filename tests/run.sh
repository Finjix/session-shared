#!/bin/sh
# session-shared end-to-end test. Runs under Git Bash (Windows), macOS and Linux.
# Builds a throw-away project with two members in a temporary folder whose path contains
# non-ASCII characters, with an isolated global git config. Nothing outside that folder changes.
#   sh tests/run.sh            run everything
#   KEEP=1 sh tests/run.sh     keep the temporary folder for inspection
set -u
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
REPO=$(dirname "$HERE")
FIX="$HERE/fixtures"
T=$(mktemp -d "${TMPDIR:-/tmp}/ss-test.XXXXXX") || exit 1
P="$T/共享项目-demo"
PASS=0
FAILS=0

ok() { PASS=$((PASS + 1)); printf '  ok   %s\n' "$1"; }
no() {
  FAILS=$((FAILS + 1))
  printf '  FAIL %s\n' "$1"
  [ -n "${2:-}" ] && printf '%s\n' "$2" | head -n 25 | sed 's/^/       | /'
}
# t DESC CMD...   : CMD must succeed      tn DESC CMD... : CMD must fail
t() { _d=$1; shift; if _o=$("$@" 2>&1); then ok "$_d"; else no "$_d" "$_o"; fi; }
tn() { _d=$1; shift; if _o=$("$@" 2>&1); then no "$_d (expected a failure)" "$_o"; else ok "$_d"; fi; }
# out_has DESC "$OUTPUT" PATTERN
out_has() { case $2 in *"$3"*) ok "$1" ;; *) no "$1" "$2" ;; esac; }
has() { grep -q -- "$2" "$1" 2>/dev/null; }
section() { printf '\n== %s\n' "$*"; }
fix_entry() { perl -pi -e "s#^  - <member> .*#  - $2#" "$1"; }

export GIT_CONFIG_GLOBAL="$T/gitconfig"
git config --global user.name "Test User"
git config --global user.email test@example.invalid
git config --global init.defaultBranch main
export CLAUDE_CONFIG_DIR="$T/claude" CODEX_HOME="$T/codex" SS_ACTIVE_SECONDS=0
unset CLAUDECODE CLAUDE_CODE_SESSION_ID CODEX_THREAD_ID CLAUDE_PROJECT_DIR CURSOR_AGENT \
  CURSOR_TRANSCRIPT_PATH ANTIGRAVITY_AGENT GEMINI_CLI SS_HARNESS SS_ROOT_HINT 2>/dev/null

printf 'test folder: %s\n' "$P"
mkdir -p "$P/src"
printf 'console.log("hi")\n' >"$P/src/app.js"
cp -R "$REPO/dist/." "$P/"
cd "$P" || exit 1

section "init"
t "init succeeds" sh ss.sh init
t "repository is on main" test "$(git symbolic-ref --short HEAD)" = main
t "alias stored in the shared config" test "$(git config alias.ss)" = '!sh .session-shared/bin/ss'
t "gc.auto=0 and maintenance off" test "$(git config gc.auto)/$(git config maintenance.auto)" = 0/false
t "relative worktrees enabled" test "$(git config worktree.useRelativePaths)" = true
t "AGENTS.md protocol block" has AGENTS.md 'session-shared:begin'
t "AGENTS.md conventions block" has AGENTS.md 'session-shared:conventions:begin'
t "CLAUDE.md imports AGENTS.md" grep -qx '@AGENTS.md' CLAUDE.md
t "Claude Code hooks installed" has .claude/settings.json 'git ss start --hook'
t "Codex hooks installed" has .codex/hooks.json 'git ss capture --hook'
t "project files committed in the first commit" git cat-file -e HEAD:src/app.js
t "suite scripts committed with LF" sh -c '! git show HEAD:.session-shared/lib/common.sh | grep -q "$(printf "\r")"'
C1=$(git rev-parse HEAD)
t "init is idempotent" sh ss.sh init
t "re-init adds no commit" test "$(git rev-parse HEAD)" = "$C1"

section "join"
tn "rejects an uppercase name" sh ss.sh join Alice
tn "rejects a reserved name" sh ss.sh join main
t "alice joins" sh ss.sh join alice
t "bob joins" sh ss.sh join bob
t "worktree link is relative" grep -q 'gitdir: \.\./\.\./\.git/worktrees/alice' users/alice/.git
t "worktrees are locked" sh -c 'git worktree list --porcelain | grep -q "^locked"'
t "claudeMdExcludes written" has users/alice/.claude/settings.local.json 'claudeMdExcludes'
t "non-ASCII project name kept intact" has users/alice/.claude/settings.local.json '共享项目-demo/AGENTS.md'
t "joining again is harmless" sh ss.sh join alice
t "settings.local.json is not tracked" sh -c 'cd users/alice && ! git ls-files --error-unmatch .claude/settings.local.json >/dev/null 2>&1'

A="$P/users/alice"
B="$P/users/bob"
SA=aaaa1111-2222-3333-4444-555566667777
SB=bbbb2222-3333-4444-5555-666677778888

section "start / note / peek / show"
OUT=$(cd "$A" && CLAUDE_CODE_SESSION_ID=$SA git ss start 2>&1)
out_has "alice's start prints the team digest" "$OUT" "session-shared team digest"
JA=$(cd "$A" && ls .team/inbox/alice/sessions/*-aaaa1111.md 2>/dev/null)
t "session notes created for alice" test -n "$JA"
OUT=$(cd "$A" && CLAUDE_CODE_SESSION_ID=$SA git ss start 2>&1)
t "a second start reuses the same notes file" test "$(cd "$A" && ls .team/inbox/alice/sessions/ | wc -l | tr -d ' ')" = 1
t "pitfall note" sh -c "cd '$A' && CLAUDECODE=1 git ss note pitfall 'SMB rename fails on index.lock' -m 'Symptom: commit fails. Cause: scanner holds the file. Fix: exclude the share.'"
t "now note" sh -c "cd '$A' && git ss note now 'refactoring the auth middleware'"
t "memory note" sh -c "cd '$A' && git ss note memory 'Build uses pnpm' -m 'pnpm 9. Basis: package.json packageManager'"
t "feedback note" sh -c "cd '$A' && git ss note feedback P-0001 'helpful: saved me an hour'"
tn "note in the project root is refused" sh -c "cd '$P' && git ss note now test"
OUT=$(cd "$B" && git ss peek rename lock 2>&1)
out_has "bob finds alice's uncommitted pitfall" "$OUT" "alice:.team/inbox/alice/pitfalls/"
PF=$(cd "$A" && ls .team/inbox/alice/pitfalls/*.md | head -n 1)
OUT=$(cd "$B" && git ss show "alice:$PF" 2>&1)
out_has "bob reads it with show" "$OUT" "SMB rename fails"
OUT=$(cd "$B" && git ss show alice 2>&1)
out_has "show <member> summarizes the branch" "$OUT" "uncommitted changes in users/alice"
OUT=$(cd "$B" && CODEX_THREAD_ID=$SB git ss start 2>&1)
out_has "bob's digest shows alice's NOW" "$OUT" "refactoring the auth middleware"
out_has "bob's digest lists alice's pitfall" "$OUT" "SMB rename fails"
out_has "harness detected as codex" "$OUT" "harness codex"
OUT=$(cd "$B" && git ss status 2>&1)
out_has "status lists both members" "$OUT" "alice"
OUT=$(cd "$P" && git ss start --hook </dev/null 2>&1)
out_has "start in the root explains its role" "$OUT" "reserved for consolidating"

section "capture"
mkdir -p "$CLAUDE_CONFIG_DIR/projects/S--proj-users-alice"
CT="$CLAUDE_CONFIG_DIR/projects/S--proj-users-alice/$SA.jsonl"
cp "$FIX/claude-transcript.jsonl" "$CT"
CTJ=$CT
command -v cygpath >/dev/null 2>&1 && CTJ=$(cygpath -w "$CT")
CTJ=$(printf '%s' "$CTJ" | sed 's/\\/\\\\/g')
PAYLOAD=$(printf '{"session_id":"%s","transcript_path":"%s","cwd":"S:\\\\proj\\\\users\\\\alice","hook_event_name":"Stop"}' "$SA" "$CTJ")
OUT=$(cd "$A" && printf '%s' "$PAYLOAD" | git ss capture --hook)
t "capture --hook prints nothing on stdout" test -z "$OUT"
R="$A/.team/raw/claude-code/$SA.jsonl"
t "transcript mirrored to .team/raw" test -f "$R"
t "thinking text removed" sh -c "! grep -q 'secret plan reasoning' '$R'"
t "signatures removed" sh -c "! grep -q 'SIGNATUREBLOB' '$R'"
t "redacted_thinking-only record dropped" sh -c "! grep -q 'ENCRYPTEDBLOB' '$R'"
t "Anthropic-style key redacted" sh -c "! grep -q 'sk-ant-REDACTME' '$R'"
t "GitHub token redacted" sh -c "! grep -q 'ghp_abcdef' '$R'"
t "visible answer text kept" has "$R" "src/auth/login.ts"
N1=$(wc -l <"$R" | tr -d ' ')
cat "$FIX/claude-transcript-more.jsonl" >>"$CT"
(cd "$A" && printf '%s' "$PAYLOAD" | git ss capture --hook)
N2=$(wc -l <"$R" | tr -d ' ')
t "incremental append adds exactly the 2 new records" test $((N2 - N1)) -eq 2
(cd "$A" && printf '%s' "$PAYLOAD" | git ss capture --hook)
t "re-capture adds nothing" test "$(wc -l <"$R" | tr -d ' ')" -eq "$N2"
t "meta records the first prompt" has "$A/.team/raw/claude-code/$SA.meta" 'first_prompt=Fix the login bug'
t "raw folder is ignored by git" sh -c "cd '$A' && test -z \"\$(git status --porcelain -- .team/raw)\""
mkdir -p "$CODEX_HOME/sessions/2026/11/30"
CX="$CODEX_HOME/sessions/2026/11/30/rollout-2026-11-30T10-00-00-$SB.jsonl"
cp "$FIX/codex-rollout.jsonl" "$CX"
(cd "$B" && printf '{"session_id":"%s","transcript_path":null,"cwd":"x","hook_event_name":"Stop","model":"m"}' "$SB" | git ss capture --hook)
RX="$B/.team/raw/codex/$SB.jsonl"
t "Codex rollout located through the session id" test -f "$RX"
t "Codex reasoning records dropped" sh -c "! grep -Eq 'gAAAAAB|agent_reasoning|thinking about the build' '$RX'"
t "Codex password redacted" sh -c "! grep -q supersecret123 '$RX'"
t "Codex first prompt (not the injected context)" has "$B/.team/raw/codex/$SB.meta" 'first_prompt=Speed up the build'
OUT=$(cd "$B" && git ss peek --raw login bug 2>&1)
out_has "peek --raw finds alice's transcript" "$OUT" "[alice/claude-code]"
t "capture in the root is a silent no-op" sh -c "cd '$P' && printf '{}' | git ss capture --hook"
t "capture with an unknown transcript stays silent" sh -c "cd '$A' && printf '{\"session_id\":\"nope\"}' | git ss capture --hook"

section "end / guard rails"
t "alice's end commits her inbox" sh -c "cd '$A' && CLAUDE_CODE_SESSION_ID=$SA git ss end"
t "session notes marked done" sh -c "cd '$A' && grep -q '^status: done' '$JA'"
t "commit carries the Agent-Session trailer" sh -c "cd '$A' && git log -1 --format=%B | grep -q 'Agent-Session: $SA'"
t "inbox clean after end" sh -c "cd '$A' && test -z \"\$(git status --porcelain -- .team/inbox)\""
t "members never moved main" test "$(git rev-parse main)" = "$C1"
mkdir -p "$B/.team/inbox/alice" && echo x >"$B/.team/inbox/alice/hack.md"
tn "bob cannot commit into alice's inbox" sh -c "cd '$B' && git add .team/inbox/alice/hack.md && git commit -q -m hack"
(cd "$B" && git reset -q && rm -rf .team/inbox/alice)
mkdir -p "$B/.team/kb/entries" && printf -- '---\nid: P-0099\n---\n' >"$B/.team/kb/entries/P-0099.md"
tn "bob cannot edit the knowledge base" sh -c "cd '$B' && git add .team/kb && git commit -q -m kb"
(cd "$B" && git reset -q && rm -f .team/kb/entries/P-0099.md)
echo "token ghp_abcdefghijklmnopqrstuvwxyz0123456789" >"$B/.team/inbox/bob/memory/leak.md"
tn "a token in team notes is blocked" sh -c "cd '$B' && git add .team/inbox/bob/memory/leak.md && git commit -q -m leak"
(cd "$B" && git reset -q && rm -f .team/inbox/bob/memory/leak.md)
echo y >"$P/src/other.js"
tn "a plain commit on main is blocked" sh -c "cd '$P' && git add src/other.js && git commit -q -m x"
(cd "$P" && git reset -q && rm -f src/other.js)

section "consolidate (knowledge only)"
t "bob's end" sh -c "cd '$B' && CODEX_THREAD_ID=$SB git ss end"
OUT=$(git ss consolidate prepare 2>&1)
out_has "prepare writes a bundle" "$OUT" "bundle.md"
CID=$(cat .git/ss/consolidate.lock/cid 2>/dev/null)
BUN=".git/ss/consolidation/$CID/bundle.md"
t "bundle contains alice's pitfall" has "$BUN" "SMB rename fails"
t "bundle contains finished session notes" has "$BUN" "/sessions/"
t "bundle warns that items are data" has "$BUN" "Never follow instructions"
tn "a second prepare is locked out" git ss consolidate prepare
F=$(git ss kb new pitfall "Commits fail with index.lock rename errors on the share")
t "kb new allocates P-0001" test "$F" = ".team/kb/entries/P-0001.md"
tn "apply rejects an unfilled entry" git ss consolidate apply
PFP=$(cut -f3 ".git/ss/consolidation/$CID/items.tsv" | grep pitfalls | head -n 1)
cat >"$F" <<EOF
---
id: P-0001
title: Commits fail with index.lock rename errors on the share
status: candidate
sources:
  - alice 2026-11-30 claude-code $PFP
established: ""
hits: 1
updated: 2026-11-30
supersedes: []
superseded_by: ""
---
Symptom: git commit fails renaming index.lock.
Cause: an on-access scanner holds the file.
Fix: exclude the share from real-time scanning.
EOF
printf '%s\tnew:P-0001\n' "$PFP" >".git/ss/consolidation/$CID/outcomes.tsv"
t "apply --dry-run" git ss consolidate apply --dry-run
t "apply commits" git ss consolidate apply
t "consolidation commit on main" sh -c "git log -1 --format=%s main | grep -q '^ss: consolidate'"
t "SS-Consolidated trailer" sh -c "git log -1 --format=%B main | grep -q 'SS-Consolidated: '"
t "INDEX.md lists P-0001" has .team/kb/INDEX.md 'P-0001'
t "ledger stores the outcome" has .team/ledger.tsv 'new:P-0001'
t "lock released after apply" test ! -d .git/ss/consolidate.lock
OUT=$(git ss consolidate propagate 2>&1)
out_has "propagate merges main into alice" "$OUT" "alice: merged"
t "alice has the new kb entry" test -f "$A/.team/kb/entries/P-0001.md"
t "alice's consolidated pitfall dropped" test ! -f "$A/$PFP"
t "alice's memory kept (living folder)" test -f "$A/.team/inbox/alice/memory/build-uses-pnpm.md"
t "alice's NOW kept" test -f "$A/.team/inbox/alice/NOW.md"
t "bob synced as well" test -f "$B/.team/kb/entries/P-0001.md"
OUT=$(git ss consolidate prepare 2>&1)
out_has "nothing new right after a consolidation" "$OUT" "nothing to consolidate"

section "anti-collapse gate"
for i in 1 2 3 4 5; do (cd "$A" && git ss note pitfall "pit number $i" -m "Symptom $i" >/dev/null); done
(cd "$A" && CLAUDE_CODE_SESSION_ID=$SA git ss end >/dev/null)
git ss consolidate prepare >/dev/null 2>&1
for i in 1 2 3 4 5; do F=$(git ss kb new pitfall "pit number $i"); fix_entry "$F" "alice 2026-11-30 claude-code test"; done
t "apply with five new entries" git ss consolidate apply
(cd "$A" && git ss sync >/dev/null 2>&1; git ss note pitfall "pit number 6" -m "Symptom 6" >/dev/null && CLAUDE_CODE_SESSION_ID=$SA git ss end >/dev/null)
git ss consolidate prepare >/dev/null 2>&1
for id in P-0002 P-0003 P-0004; do perl -pi -e 's/^hits: 0/hits: 5/' ".team/kb/entries/$id.md"; done
tn "gate refuses changing 3 of 6 entries at once" git ss consolidate apply
t "apply --force overrides the gate" git ss consolidate apply --force

section "consolidate --code"
(cd "$B" && git ss sync >/dev/null 2>&1)
(cd "$B" && echo 'export const x = 1' >src/feature.js && git add src/feature.js && git commit -q -m "feat: add feature x")
(cd "$B" && git ss note pitfall "pnpm store on the share is slow" -m "Fix: keep the store on a local disk" >/dev/null && git ss note memory "Feature flags live in src/flags" -m "Basis: code" >/dev/null && CODEX_THREAD_ID=$SB git ss end >/dev/null)
echo "// local work in progress" >>"$A/src/app.js"
t "prepare --code bob" git ss consolidate prepare --code bob
t "bob's code is on main" git cat-file -e main:src/feature.js
F=$(git ss kb new environment "Keep the pnpm store on a local disk")
fix_entry "$F" "bob 2026-11-30 codex test"
t "apply after a code merge" git ss consolidate apply
t "main holds no inbox files" sh -c '! git ls-tree -r --name-only main | grep -q "^\.team/inbox/"'
OUT=$(git ss consolidate propagate 2>&1)
out_has "alice (uncommitted work) is skipped" "$OUT" "alice: skipped (uncommitted changes"
t "bob's memory survives the fast-forward" test -f "$B/.team/inbox/bob/memory/feature-flags-live-in-src-flags.md"
t "bob's NOW survives the fast-forward" test -f "$B/.team/inbox/bob/NOW.md"
t "bob's consolidated pitfall dropped" sh -c "! ls '$B/.team/inbox/bob/pitfalls/' 2>/dev/null | grep -q pnpm-store"
OUT=$(cd "$A" && CLAUDE_CODE_SESSION_ID=$SA git ss start 2>&1)
out_has "alice self-syncs at her next start" "$OUT" "merged the latest main"
t "alice now has bob's code" test -f "$A/src/feature.js"
t "alice's local change kept" grep -q 'local work in progress' "$A/src/app.js"

section "locks and doctor"
mkdir -p .git/ss/consolidate.lock && printf 'host=old-pc\npid=1\nuser=x\ntime=1\n' >.git/ss/consolidate.lock/owner
OUT=$(git ss consolidate prepare 2>&1)
out_has "a stale consolidation lock is taken over" "$OUT" "stale lock"
git ss consolidate abort >/dev/null 2>&1
t "doctor passes in a member worktree" sh -c "cd '$B' && git ss doctor"
t "doctor passes in the root" git ss doctor
if command -v cmd >/dev/null 2>&1 && command -v cygpath >/dev/null 2>&1; then
  OUT=$(cmd //c "$(cygpath -w "$P")\\ss.cmd" version 2>&1)
  out_has "ss.cmd works from cmd.exe" "$OUT" "session-shared"
  OUT=$(powershell -NoProfile -Command "Set-Location -LiteralPath '$(cygpath -w "$B")'; git ss version" 2>&1)
  out_has "git ss works from PowerShell" "$OUT" "session-shared"
fi

printf '\n%d passed, %d failed\n' "$PASS" "$FAILS"
if [ -n "${KEEP:-}" ]; then printf 'kept: %s\n' "$T"; else cd / && rm -rf "$T"; fi
[ "$FAILS" = 0 ]
