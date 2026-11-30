#!/bin/sh
# session-shared bootstrap (macOS, Linux, Git Bash). Run from anywhere:
#   sh ss.sh init            install into this project (once, by whoever deploys it)
#   sh ss.sh join <name>     become a member: branch <name> + worktree users/<name>/
# Afterwards use `git ss <command>` inside your worktree.
here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd) || exit 1
cd "$here" || exit 1
SS_ROOT_HINT=$here
export SS_ROOT_HINT
exec git -c safe.directory='*' -c 'alias.ssx=!sh .session-shared/bin/ss' ssx "$@"
