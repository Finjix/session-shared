# Troubleshooting

**`fatal: detected dubious ownership`** - Git for Windows 2.55+ requires every repository on a network
share to be trusted explicitly. Run `ss.cmd join <name>` (it adds the entries), or by hand:
`git config --global --add safe.directory "%(prefix)///server/share/path/project"` and the same
with `/*` appended (the `/*` form does not match the folder itself).

**`git ss` is not a git command** - you are outside the project, or git refused the repository
(see above). Inside the project the alias comes from the shared `.git/config`.

**`$'\r': command not found` / scripts fail** - the suite was converted to CRLF. `.gitattributes`
forces LF; restore with `git rm -r --cached -q .session-shared && git checkout -- .session-shared`.

**Paths look like `//server/share/...`** - git resolves mapped drives to UNC. That is fine for git,
but always open your worktree in agents and IDEs through the drive letter.

**VS Code based IDEs refuse the folder** - add the host to `security.allowedUNCHosts`, or (better)
open it through the mapped drive letter.

**A consolidation lock is left behind** - `git ss consolidate abort` in the project root. Locks older
than 6 hours are considered stale automatically.

**Merge of main into my branch was skipped** - you have uncommitted changes in files that main also
changed, or there is a conflict. Commit, then `git ss sync`; for conflicts `git merge main`, resolve,
commit, `git ss sync`.

**`git worktree list` shows "prunable"** - another machine reached the share under a different host
name. Worktrees are locked and `gc.worktreePruneExpire=never`, so nothing is deleted; `git worktree
repair` fixes the links.

**Housekeeping** - `gc.auto` and `maintenance.auto` are off so that no client repacks the shared
repository while others use it. Run `git gc` and `git fsck` from the project root at a quiet time.

**Why these git settings** - `worktree.useRelativePaths` keeps worktree links valid whatever drive
letter or host name a client uses; longer ref-lock timeouts absorb SMB latency; fsmonitor and the
untracked cache rely on local file-system events that network shares do not provide.
