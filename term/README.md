# term

A terminal for a program on `ui/`, on Windows, Linux and macOS: any program that works in a good terminal works in it.
Three packages, each over the one before.

| Folder | Namespace | What it is |
|---|---|---|
| `vt/` | `vt` | the emulator, libghostty-vt from ctxlang: bytes in; out come a frame's rows and cells, the cursor, the title, replies, selection, and what keys, mouse and paste are as bytes. No tasks, no UI |
| `session/` | `term` | sessions: a shell on a pseudo-terminal, its emulator and its tasks; the frame the window draws. No UI |
| `view/` | `termview` | a session shown and worked with `ui/`: drawing, scrolling, keyboard, mouse, links |

```
the shell  <->  std's pty  <->  session/ (a task)  ->  vt/  ->  a frame  ->  view/ draws it
                                      ^                                          |
                                      +------------ keys, mouse, paste ----------+
```

## The library

The emulator is libghostty-vt 1.1 (MIT), a release checked by its checksum. Its files aren't in the repository: get them once.

```
bash term/vt/get_library.sh      # in Git Bash on Windows
```

Windows and macOS use the project's own builds; Linux builds its source, some minutes. They go to `term/vt/library/SYSTEM/`,
which git ignores. A program that doesn't use the terminal doesn't need them.

## In a program

```
#build::sources{ dir = "../term/vt/build" }
...
for dir in ["../term/session/core", "../term/view/core"] { build::add_sources{ &b, exe, dir } }
if not vt_build::add{ &b, &fs, &mem, exe, dir = "../term/vt" } { return 1 }
```

`view/` also needs `ui/core`, `ui/widgets` and `l10n/runtime`. `vt/` and `session/` work without it. The calls are in
`vt/core/api.ctx`, `session/core/api.ctx` and `view/core/view.ctx`.

The program names itself in `term::Options`:

| Field | What it is |
|---|---|
| `name` | `TERM_PROGRAM` in the shell's environment; there is no default |
| `version` | `TERM_PROGRAM_VERSION` |
| `own_env` | the program's own variables that a shell doesn't get, `["APP_*"]` |

What else a shell gets and doesn't get is at the top of `session/core/shell.ctx`.

## How a session works

- Its task reads the shell and feeds the emulator. The window takes the newest frame, under a lock held only for that,
  and draws it. A shell that writes without end slows itself down, not the window.
- `term::Session` is a handle (`#shared`): a pointer to what the session's tasks and the window share, each part under
  one of its two locks or one task's own (`session/core/session.ctx` says which). Its keeper, the task that has it from
  its start, frees it, once the window has closed it and its other tasks have ended.
- The tasks wake the window through one task, which has a copy of `wake`.
- A frame is taken only when something changed; an idle terminal draws nothing.
- What a program says of its own state (OSC 7501, which Claude Code and Codex send) is told as `status` (`session/core/status.ctx`).
- What a program draws between "begin" and "end" of an update is shown whole, or after 150 ms.

## Tests

```
kotor/tools/ctxc test term/vt
kotor/tools/ctxc test term/session
kotor/tools/ctxc test term/view
```

- `vt/tests/recordings`: recorded sessions (Claude Code, vim, less, git log), played into the emulator; `vt/tests/screens`
  are the screens they give, checked by hand.
- `session/fake`: a small program that writes what the test says. Only `runs_the_users_shell` starts the user's own.
- `vt/bench` and `session/bench` measure; `vt/sample` draws a recorded screen. How to run each is in its `build.ctx` or
  `main.ctx`.

## Known

- On Windows, git without a pager (`git --no-pager log`, `git add -p`) shows accented letters wrongly. It writes
  UTF-8 to a console whose code page isn't, 437 for one. That is git's and the console's. `chcp 65001` in the shell puts
  it right. With a pager they are right.
- On Windows, a resize while a program runs may cut a row that is wider, and fill its end with its last colour: the
  console host sends it so.
- Git Bash and Python's prompt lose emoji that are typed. PowerShell, cmd and Node have them.
