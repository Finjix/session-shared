# .team: shared knowledge of this project (session-shared)

- `kb/INDEX.md`: generated index of the team knowledge base. Every session reads it.
- `kb/entries/<ID>.md`: one knowledge item per file. IDs: P pitfall/dead end, D decision, C convention, E environment, A architecture. Only consolidation (in the project root) edits these.
- `inbox/<member>/`: new knowledge from one member, written only on that member's branch:
  `sessions/` session notes, `pitfalls/` one file per pitfall, `memory/` memory items, `feedback/` remarks on kb entries, `NOW.md` current work.
- `ledger.tsv`: which inbox items (path + blob) each consolidation processed.
- `raw/` (inside each member worktree, not in git): mirrored agent transcripts without thinking/reasoning, secrets redacted.

Commands: `git ss help`. Protocol for agents: `AGENTS.md`.
