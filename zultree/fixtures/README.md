# Recorded agent sessions

Real sessions with Claude Code 2.1.333 and codex-cli 0.170.0 on Windows, recorded 2026-12-01.

Each file has one row per line: `{"t": ms since start, "dir": ..., "line": ...}`.

- `dir` is `in` (sent to the agent), `out` (from the agent), `err` (its stderr) or `meta`
  (the command line, and the exit code at the end).
- `line` is the exact text of the line.

Paths were changed to `C:\work\...` (`proj` is the repo, `proj-pool\1` and `proj-pool\2` are
worktree slots), the user name to `user`, and the account email to `user@example.com`. In
streamed tool input (`input_json_delta`), the whole input is in a block's first piece and the
other pieces are empty.

| File | What happens |
|---|---|
| `claude_approve.jsonl` | Write asks and is allowed; a read-only command runs without asking; a turn is interrupted; two messages sent at once run as two turns |
| `claude_resume.jsonl` | The session above resumed in a new process |
| `claude_deny.jsonl` | A command is denied with a message; one is allowed with Claude's suggested rules (which wrote `settings.local.json`) |
| `claude_mcp.jsonl` | A role brief (`--append-system-prompt`) and a call to an HTTP MCP server with a token |
| `claude_mcp_allowed.jsonl` | The same MCP tool, allowed up front with `--allowedTools mcp__zultree` |
| `claude_plan.jsonl` | In plan mode, ExitPlanMode asks with the plan; allowed, then the mode set to `acceptEdits` (`set_permission_mode`), Claude writes the file without asking. Recorded 2026-12-13 with Claude Code 2.1.346, whole messages only (no `--include-partial-messages`), its `system/init` cut to the session, folder, model and mode |
| `claude_initialize.jsonl` | The `initialize` control request: models, effort levels, account |
| `claude_err_model.jsonl` | An unknown model |
| `claude_err_resume.jsonl` | Resuming a session that doesn't exist |
| `claude_slot_plain.jsonl` | A session in a worktree slot |
| `claude_slot_resume.jsonl` | A session from the repo folder resumed in a slot |
| `claude_slot_a.jsonl`, `claude_slot_b.jsonl` | A session started in slot 1 and resumed in slot 2 |
| `codex_main.jsonl` | `initialize`, model list, rate limits, a thread with a role brief and an MCP server, a file change allowed, a command declined, a turn interrupted, an unknown model |
| `codex_mcp.jsonl` | The MCP tool approved in config, then approved by answering the request |
| `codex_resume.jsonl` | The thread resumed in another slot |
| `mcp_client_requests.jsonl` | The HTTP requests both agents made to the MCP server (`dir` is `http`) |
