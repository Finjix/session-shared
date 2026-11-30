# shellcheck shell=sh
# ss.cmd init [--yes]   (or: sh ss.sh init)
# Install session-shared into the project folder that contains .session-shared/.
# Safe to run again: it only adds or refreshes what is missing.

ss_cmd_init() {
  _in_yes=0
  while [ $# -gt 0 ]; do
    case $1 in --yes|-y) _in_yes=1 ;; *) ss_die "init: unknown option $1" ;; esac
    shift
  done
  if [ -n "${SS_ROOT_HINT:-}" ]; then
    cd "$(ss_unixpath "$SS_ROOT_HINT")" 2>/dev/null || cd "$SS_ROOT_HINT" || ss_die "cannot enter $SS_ROOT_HINT"
  fi
  [ -f .session-shared/bin/ss ] || ss_die "run init in the project folder that contains .session-shared/ (copy the suite there first)"
  ss_git_version_ok || ss_die "git 2.48 or newer is required on every machine (found: $(git --version))"
  perl -MJSON::PP -e 1 2>/dev/null || ss_die "perl with JSON::PP is required (install the full Git for Windows, not MinGit)"

  _in_fresh=0
  if git rev-parse --git-dir >/dev/null 2>&1; then
    [ -z "$(git rev-parse --show-prefix)" ] || ss_die "this folder is inside another git repository ($(git rev-parse --show-toplevel)); session-shared needs the project root to be the repository root"
    [ "$(git rev-parse --git-dir)" = .git ] || ss_die "run init in the main worktree of the repository (git dir: $(git rev-parse --git-dir))"
  else
    git init -q -b main . || ss_die "git init failed"
    _in_fresh=1
  fi
  ss_ctx || ss_die "cannot read the repository"

  _in_base=$(git config --get ss.base 2>/dev/null) || _in_base=
  [ -n "$_in_base" ] || _in_base=$(git symbolic-ref --short -q HEAD) || ss_die "HEAD is detached; check out the main branch first"
  [ "$(git symbolic-ref --short -q HEAD)" = "$_in_base" ] || ss_die "check out $_in_base in the project root first"
  SS_BASE=$_in_base

  # Shared repository config (read by every worktree). See docs/troubleshooting.md for why.
  git config ss.base "$_in_base"
  git config ss.version "$SS_VERSION"
  git config alias.ss '!sh .session-shared/bin/ss'
  git config core.hooksPath .session-shared/githooks
  git config worktree.useRelativePaths true
  git config gc.auto 0
  git config maintenance.auto false
  git config gc.worktreePruneExpire never
  git config core.filesRefLockTimeout 5000
  git config core.packedRefsTimeout 10000
  git config core.fsmonitor false
  git config core.untrackedCache false
  git config fetch.writeCommitGraph false
  git config core.longpaths true
  git config core.quotepath false

  _in_t="$SS_SUITE/templates"
  ss_perl block .gitattributes "$_in_t/gitattributes" '# >>> session-shared' '# <<< session-shared' >/dev/null
  ss_perl block .gitignore "$_in_t/gitignore" '# >>> session-shared' '# <<< session-shared' >/dev/null
  ss_perl block AGENTS.md "$_in_t/root/AGENTS.md" '<!-- session-shared:begin' '<!-- session-shared:end' >/dev/null
  ss_perl block AGENTS.md "$_in_t/root/AGENTS.md" '<!-- session-shared:conventions:begin' '<!-- session-shared:conventions:end' keep >/dev/null
  if [ ! -f CLAUDE.md ]; then
    cp "$_in_t/root/CLAUDE.md" CLAUDE.md
  elif ! grep -qx '@AGENTS.md' CLAUDE.md; then
    { printf '@AGENTS.md\n\n'; cat CLAUDE.md; } >CLAUDE.md.ss-tmp && mv CLAUDE.md.ss-tmp CLAUDE.md
  fi
  ss_perl merge-json .claude/settings.json "$_in_t/root/claude-settings.json" >/dev/null || ss_die "could not update .claude/settings.json"
  ss_perl merge-json .codex/hooks.json "$_in_t/root/codex-hooks.json" >/dev/null || ss_die "could not update .codex/hooks.json"
  mkdir -p .team/kb/entries
  [ -f .team/kb/entries/.gitkeep ] || : >.team/kb/entries/.gitkeep
  [ -f .team/ledger.tsv ] || printf '# consolidation\tmember\tpath\tblob\toutcome\tdate\n' >.team/ledger.tsv
  [ -f .team/kb/INDEX.md ] || ss_perl kb-index .team/kb/entries .team/kb/INDEX.md
  [ -f .team/README.md ] || cp "$_in_t/team-readme.md" .team/README.md

  if [ "$_in_fresh" = 1 ] || ! git rev-parse -q --verify HEAD >/dev/null; then
    git add -A . || ss_die "git add failed"
    _in_n=$(git diff --cached --name-only | wc -l | tr -d ' ')
    if [ "$_in_n" -gt 5000 ] && [ "$_in_yes" != 1 ]; then
      git reset -q
      ss_die "the first commit would contain $_in_n files. Add build outputs and dependency folders (node_modules, dist, ...) to .gitignore, then run init again (or pass --yes)."
    fi
  else
    set --
    for _in_p in .session-shared ss.cmd ss.sh AGENTS.md CLAUDE.md .claude/settings.json .codex/hooks.json .gitignore .gitattributes .team; do
      [ -e "$_in_p" ] && set -- "$@" "$_in_p"
    done
    git add -A -- "$@" || ss_die "git add failed"
  fi
  for _in_p in .session-shared/bin/ss .session-shared/githooks/pre-commit ss.sh; do
    [ -f "$_in_p" ] && git add --chmod=+x -- "$_in_p" 2>/dev/null
  done
  if git diff --cached --quiet; then
    ss_say "session-shared $SS_VERSION is already installed and up to date."
  else
    SS_CONSOLIDATE=1 git commit -q -m "ss: install session-shared $SS_VERSION" ||
      ss_die "commit failed (is your git identity set? git config --global user.name \"Your Name\"; git config --global user.email you@example.com)"
    ss_say "session-shared $SS_VERSION installed on branch $_in_base ($(git rev-parse --short HEAD))."
  fi
  ss_safe_dir_ensure "." >/dev/null 2>&1

  cat <<EOF

Next steps:
  1. Share this folder on the network; every member needs read/write access.
  2. Each member maps the share to a drive letter (the same letter for everyone is best) and runs once:
       <drive>:\\...\\$SS_PROJ\\ss.cmd join <name>        (macOS/Linux: sh ss.sh join <name>)
  3. Each member opens users/<name>/ (through the drive letter) in Claude Code, Codex or another agent.
The project root itself is reserved for consolidation: git ss consolidate prepare / apply / propagate.
EOF
}
