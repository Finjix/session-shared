# Harness notes

## Claude Code
- Reads `CLAUDE.md`, which imports `AGENTS.md` (`@AGENTS.md`). Claude Code also walks parent folders;
  `join` writes `.claude/settings.local.json` with `claudeMdExcludes` so the project root's copy is
  not loaded twice inside `users/<name>/`. Check with `/context`.
- Hooks in `.claude/settings.json` (active after you trust the folder):
  SessionStart -> `git ss start --hook` (its output becomes the team digest in context);
  Stop, PreCompact, SessionEnd -> `git ss capture --hook` (incremental transcript mirror).
- Transcripts: `~/.claude/projects/<cwd with non-alphanumerics as ->/<session>.jsonl`
  (`CLAUDE_CONFIG_DIR` relocates `~/.claude`). Never share that folder: it holds credentials.
- Auto memory: `join` (through ss.cmd) sets `autoMemoryDirectory` to
  `users/<you>/.team/inbox/<you>/memory/claude-code`, so memories land in the shared inbox directly.
  Without it, capture mirrors the machine-local memory folder into the same place on each turn.
- Launch Claude Code from the mapped drive letter (`S:\proj\users\alice`), never from a `\\server`
  path: UNC reads always prompt and instruction files are not loaded from UNC paths.
- Do not use Claude Code's own worktree feature (EnterWorktree) on the share.

## Codex (CLI, IDE extension, app)
- Reads `AGENTS.md` natively, from the git root (your worktree) downwards.
- Hooks in `.codex/hooks.json` load only for a trusted project, and each hook must be trusted once
  (`/hooks` in the CLI, "Review hooks" in the app). Re-trust them after a suite upgrade.
- SessionStart -> `git ss start --hook`; Stop, PreCompact, SessionEnd -> `git ss capture --hook`.
  When the payload has no transcript path, capture finds
  `~/.codex/sessions/YYYY/MM/DD/rollout-*-<session>.jsonl` (`CODEX_HOME` relocates `~/.codex`).
  Rollouts are compressed after about a week, which is why capture runs on every turn.
- Windows: the Codex sandbox cannot use network drives. Start Codex with
  `--sandbox danger-full-access` (choose the approval policy you are comfortable with).
- macOS/Linux: the sandbox keeps `.git` read-only and a worktree's git data lives outside it; add the
  output of `git rev-parse --git-common-dir` to `sandbox_workspace_write.writable_roots`.

## Other harnesses (manual protocol)
They read `AGENTS.md` and follow it: `git ss start`, `peek`, `note`, `end`.
To attach a transcript manually: `git ss capture --file <path> --harness <name> --session <id>`.
- Antigravity: reads AGENTS.md (up to the repo root). Has `.agents/hooks.json` with a camelCase
  payload (`transcriptPath`, `conversationId`); capture already understands it, so adding a hooks
  file is enough to automate it later.
- Cursor: reads AGENTS.md; its hooks also run `.claude/settings.json` hooks.
- DeepSeek Harness (dsh): reads AGENTS.md. Note that it uploads session logs to DeepSeek by default
  when the official API is used; check your organization's policy.
- Gemini CLI: set `context.fileName` to include `AGENTS.md`.
