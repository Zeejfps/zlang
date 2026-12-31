# The Agents panel

Claude Code and Codex run in terminals. This panel lists them all: which works on what, in which worktree, and which needs you.

## What it does

- Repos and their checkouts look and are named as in Repos (`app/checkouts.ctx`).
- Every agent is a row under its repo and worktree: its state, its task, how long it has been so, and a line on what it does or asks.
- **Where it works** counts, not where it was started. One started in `main` that edits another worktree is listed under that one.
- A click goes to its terminal, wherever that is in the dock, and makes the worktree it works in the active repo, so that Changes,
  History and Branches show it. A click on the terminal's own tab doesn't. Rows stay in their place.
- The same mark is at the end of the repo's row. The terminal's tab has a dot when its agent needs you, finished or failed. The status bar says how many need you.
- While no window of the app is in use, an agent that comes to need you is a notification of the system. A click goes to it.
- **New agent** asks which program, and in which repo or worktree of the list; then it opens a terminal there and types `claude` or `codex` in it. One started by hand is listed all the same.
  Ctrl+Shift+N opens it from anywhere, a terminal too.
- The heading of a repo or a worktree has a **+** while the pointer is on it: a menu of the programs, and the one picked starts there, without the
  dialog. Its own menu has that, a terminal there, and its changes. The menus of Repos start one too.
- An agent that ran when the app was closed is listed as not running. A click resumes its session.

| State | |
|---|---|
| Needs you | it asks for permission, or has a question |
| Working | |
| Finished | done, and you haven't looked at its tab since |
| Failed | it says it couldn't go on |
| Idle | waits for a prompt |
| Not running | from before the app was closed |

## Where it is known from

No setting of Claude Code or Codex is changed, and no hook is installed.

| What | From |
|---|---|
| state, and the line | the program itself, in its terminal: the Program Status Protocol, OSC 7501 (`term/session/core/status.ctx`) |
| Claude Code's state, name and id | `~/.claude/sessions/PID.json`; the terminal is the one that process is on (`pty::has_process`) |
| Codex's name | its title; its id by that name in `~/.codex/session_index.jsonl` |
| where it works | the paths in what it did last, in its session's file (`agents/places.ctx`) |

The files are the programs' own and may change with any version. Then a row has less, and nothing else breaks: without them the state is still the
program's own word.

## Known

- Claude Code asks whether the terminal knows the protocol, and on Windows ConPTY makes the answer late about half the time. The row then has
  the state, and our words in place of its own.
- Where an agent works is known from its first command or edit that has a whole path in it.
- Two Codex sessions of the same name: the one named last is the one resumed.
