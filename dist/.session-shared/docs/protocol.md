# session-shared protocol reference

`AGENTS.md` holds the rules every agent follows. This page gives the details behind them.

## Layout
```
<project>/                      project root = worktree of branch main (consolidation only)
  .git/                         the one repository; all worktrees share its objects and refs
  AGENTS.md  CLAUDE.md          protocol (CLAUDE.md imports AGENTS.md for Claude Code)
  .claude/settings.json         Claude Code hooks + permission for `git ss`
  .codex/hooks.json             Codex hooks
  .session-shared/              this suite
  .team/kb/INDEX.md             generated index of the knowledge base
  .team/kb/entries/<ID>.md      one knowledge item per file
  .team/ledger.tsv              which inbox items each consolidation processed
  users/<member>/               the member's worktree (branch <member>), opened as agent workspace
    .team/inbox/<member>/       that member's new knowledge (tracked on the member branch)
      sessions/ pitfalls/ memory/ feedback/ NOW.md
    .team/raw/<harness>/        mirrored transcripts + .meta (not in git, visible on the share)
```

## Life cycle of knowledge
1. While working, agents write session notes, pitfalls and memory into their own inbox.
   The files are visible on the share immediately, so `git ss peek` finds them before any commit.
2. `git ss end` (or the next `git ss start`) commits the inbox on the member branch.
3. A member runs `git ss consolidate prepare` in the project root. New inbox items (those not in
   the ledger with the same blob) become a bundle; an agent turns them into kb entries following
   `.session-shared/prompts/consolidate.md`; `apply` validates, regenerates the index, records
   the ledger and commits to main; `propagate` merges main into every idle member branch.
4. On the next sync a member branch drops the inbox files whose exact content is now in the
   ledger (memory/ stays: it is a living folder).

## Commands
| Command | Purpose |
|---|---|
| `git ss start` | sync main, create session notes, print the team digest |
| `git ss peek <kw...> [--raw]` | search kb, all inboxes (incl. uncommitted), commits; `--raw` adds transcripts |
| `git ss show <ID>` / `<member>:<path>` / `<member>` | print a kb entry / a teammate's file / a teammate's branch summary |
| `git ss note pitfall "<title>" -m "<body>"` | new pitfall file |
| `git ss note memory "<title>" -m "<body>"` | new memory item |
| `git ss note now "<text>"` | what you are working on (shown to teammates) |
| `git ss note feedback <ID> "<helpful/wrong/outdated>: <why>"` | remark on a kb entry |
| `git ss capture [--file F]` | mirror a transcript (hooks do it automatically) |
| `git ss end` | finalize session notes, commit your inbox |
| `git ss sync` | merge main, drop consolidated inbox items |
| `git ss status` | members, ahead/behind, last activity, NOW |
| `git ss doctor` | check the setup |
| `git ss kb` | print the kb index |

## Note formats
Session notes (`sessions/<date>-<time>-<harness>-<id8>.md`): frontmatter `member, harness, session,
started, status (active|done), topic`; sections Goal, Outcome, Decisions, Pitfalls & dead ends,
Open items, Links. Results only, not the reasoning process.

Pitfall (`pitfalls/<stamp>-<slug>.md`): `# title`, then Symptom / Cause / Fix / Scope / Verified-by.

Memory (`memory/<slug>.md`): `# title`, the fact or convention, and its basis.

## Commit trailers
Agents add `Agent-Harness: <claude-code|codex|...>` and `Agent-Session: <id>` to commit messages, so
a commit can be traced to the mirrored transcript `.team/raw/<harness>/<id>.jsonl`.

## What is never shared
Thinking/reasoning blocks (removed during capture), credentials stored by harnesses (only the
transcript file itself is copied), anything in `.team/raw/` going into git.
