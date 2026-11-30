#!/bin/sh
# Windows only: exercise session-shared through a UNC path, the way git sees a network share.
# Uses the local administrative share \\localhost\C$ to reach a temporary project, with an
# isolated global git config. It deletes nothing; it prints the temporary folder at the end.
#   sh tests/unc.sh
set -u
command -v cygpath >/dev/null 2>&1 || { echo "skip: Windows (Git Bash) only"; exit 0; }
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
REPO=$(dirname "$HERE")
T=$(mktemp -d)
GIT_CONFIG_GLOBAL="$T/gitconfig"
export GIT_CONFIG_GLOBAL
git config --global user.name "UNC Tester"
git config --global user.email unc@example.invalid
unset CLAUDECODE CLAUDE_CODE_SESSION_ID CODEX_THREAD_ID CLAUDE_PROJECT_DIR 2>/dev/null

L="$T/unc-proj"
mkdir -p "$L"
echo hi >"$L/a.txt"
cp -R "$REPO/dist/." "$L/"
W=$(cygpath -m "$L")
DRIVE=$(printf '%s' "$W" | cut -c1)
REST=$(printf '%s' "$W" | cut -c3-)
U="//localhost/$DRIVE\$$REST"
ls "$U" >/dev/null 2>&1 || { echo "skip: the administrative share //localhost/$DRIVE\$ is not reachable"; exit 0; }
echo "project via UNC: $U"

PASS=0
FAILS=0
check() { if [ "$2" = 0 ]; then PASS=$((PASS + 1)); echo "  ok   $1"; else FAILS=$((FAILS + 1)); echo "  FAIL $1"; fi; }

cd "$U" || exit 1
sh ss.sh init >/dev/null 2>&1
check "init through a UNC path" $?
sh ss.sh join alice >/dev/null 2>&1
check "join through a UNC path" $?
git config --global --get-all safe.directory | grep -q '^%(prefix)///localhost/'
check "safe.directory written in the %(prefix)/// form" $?
git config --global --get-all safe.directory | grep -q '/\*$'
check "safe.directory covers the worktrees (/*)" $?
cd "$U/users/alice" || exit 1
git ss status >/dev/null 2>&1
check "plain git ss works in the worktree without overrides" $?
OUT=$(CLAUDE_CODE_SESSION_ID=uncuncun-0000-1111-2222-333344445555 git ss start 2>&1)
printf '%s' "$OUT" | grep -q 'session-shared team digest'
check "start prints the digest" $?
printf '%s' "$OUT" | grep -q '//localhost'
check "digest contains no UNC paths" $((1 - $?))
grep -q 'gitdir: \.\./\.\./\.git/worktrees/alice' .git
check "worktree link stays relative" $?
git ss note pitfall "UNC check" -m "Symptom: none" >/dev/null 2>&1 && CLAUDE_CODE_SESSION_ID=uncuncun-0000-1111-2222-333344445555 git ss end >/dev/null 2>&1
check "note + end commit over UNC" $?
git ss doctor 2>&1 | grep -q 'through a mapped drive letter'
check "doctor notices the network path" $?

echo "$PASS passed, $FAILS failed"
echo "temporary folder (safe to delete): $T"
[ "$FAILS" = 0 ]
