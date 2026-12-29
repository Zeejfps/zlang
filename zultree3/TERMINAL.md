# The terminal

A terminal as a tab in zultree3, on Windows, Linux and macOS. Any program that works in a good
terminal works in it: shells, vim, less, Claude Code, Codex.

## What it does

As GitBench's terminal, with every terminal a tab of the dock.

- **New terminal** starts a shell in the active repo's folder, or in the worktree or folder it was
  asked for from. Each terminal is a tab of its own, so two can stand side by side or float.
- A terminal stays on its repo. Its label is the title its program gives, or the program's name; the
  repo's name is added when it isn't the active one. Its tab's menu has Rename, and Use automatic name once it is
  renamed; a blank name does the same.
- Colours from our theme, dark and light; 256 and 24-bit colours; bold, italic, underlines, links.
- Scrollback, kept through a resize, which wraps lines again. Typing goes back to the bottom.
- Selection by letter, word and line, copy, paste. Pasting several lines into a shell that would run
  them at once asks first: run every line, or paste as one.
- Keyboard and mouse as programs expect, with their newer protocols. While a terminal has the
  keyboard, the app's own shortcuts give way, but for a few that can't be meant for the program.
- Links are underlined under the pointer and open with Ctrl+click: those a program marks as links (OSC 8), to a page
  (http, https) or to a file or folder of this machine. A file that opening would run goes to a text editor. An
  address in plain text is no link.
- Settings, for all terminals at once: the font's size (10 to 24, 13 at first), the lines of scrollback (1,000 to
  100,000, 5,000 at first), and the shell: a command, blank for the user's own shell. Size and scrollback hold for
  terminals that run; the shell for new ones.
- When the shell ends the tab says so and offers a new one. Closing a tab, a repo or the app with a
  shell running asks first. So does removing a worktree or a submodule with a shell inside; the shell ends before
  the folder goes.
- Open in Terminal on a file or a repo opens it here. The system's own terminal stays in the
  Repository menu.
- Terminals aren't started again when the app is; their tabs go with it.

Not part of this: splitting inside a tab (the dock does it), profiles for several shells, sending
text to a terminal from elsewhere in the app, and anything about agents.

## How it is made

```
the shell  <->  std's pty  <->  term/ (a task)  ->  the emulator  ->  a frame  ->  app/ draws it
                                      ^                                                 |
                                      +------------------ keys, mouse, paste -----------+
```

| Part | What it is |
|---|---|
| `ctxlang/std` `pty` | a program on a pseudo-terminal: start, read, write, resize, end. ConPTY on Windows, a pty on Linux and macOS |
| `zultree3/vt/` | libghostty-vt from ctxlang: bytes in; out come a frame's rows and cells, the cursor, the title, replies, selection, and what keys, mouse and paste are as bytes. No tasks, no UI |
| `zultree3/term/` | a session: a shell, its emulator and its task; the frame the window draws. No UI |
| `ui/` | text on a grid of cells: every cell whole pixels, boxes and blocks drawn as shapes so that they join |
| `zultree3/termview/` | a session shown and worked: drawing, scrolling, keyboard, mouse, links. It knows nothing of the app |
| `zultree3/app/` | the tab, its commands, menus and dialogs |

- A session's task reads the shell and feeds the emulator. The window takes the newest frame, under a
  lock held only for that, and draws it. A shell that writes without end slows itself down, not the
  window.
- `term::Session` is a handle (`#shared`): a pointer to what the session's tasks and the window share, each part under
  one of its two locks or one task's own (`term/core/session.ctx` says which). Its keeper, the task that has it from its
  start, frees it, once the window has closed it and its other tasks have ended.
- The tasks wake the window through one task, which has a copy of `wake`.
- A frame is taken only when something changed; an idle terminal draws nothing.
- What a program draws between "begin" and "end" of an update is shown whole, or after 150 ms.
- The emulator is libghostty-vt 1.1 (MIT), a release checked by its checksum. Windows and macOS use the
  project's own builds; Linux builds its source. Its files aren't in the repository: a script gets
  them, once. A program that doesn't use the terminal doesn't need them.

## Its keys

All keys are the program's but these, which the commands table has (`zultree3/app/commands.ctx`):

| Keys | |
|---|---|
| Ctrl+Shift+C, V, A | copy, paste, select all; Ctrl+C and Ctrl+V are the program's |
| Shift+Page Up, Page Down | scroll by a page |
| Ctrl+Shift+Up, Down, Home, End | scroll by a line, to the top, to the bottom |
| Ctrl+Shift+T, W | a new terminal, close this one |
| Ctrl+Tab, Ctrl+Shift+Tab | the next and the previous tab (the dock's) |
| Ctrl+` | out, to the strip of tabs |

With Shift the mouse and the wheel are ours where a program has asked for them; Alt selects a box; Ctrl+click opens a
link.

## Tests

- GitBench's recorded sessions (Claude Code, vim, less, git log) are played into the emulator and the
  screens compared with the ones checked by hand there. Differences are looked at one by one.
- The pty: echo, exit codes, resize, a program that writes without end, one that ends while it is
  written to, cancel at any point, no process or handle left behind.
- The tab: scripted, over a small program of ours that writes what the test says. A headless run opens nothing
  outside itself: it says what it would have opened (`outside`).

## Steps

- [x] T1. The trial: `vt/`, the recorded sessions, a picture of them, and a measure of its speed. Then
      libghostty-vt stays, or an emulator of our own in ctxlang takes its place behind the same calls.
- [x] T2. `pty` in std, for the three systems.
- [x] T3. The cell grid in `ui/`.
- [x] T4. `term/`: sessions.
- [x] T5. The tab: starting, drawing, keyboard, mouse, selection, paste, scrolling.
- [x] T6. The rest: titles, renaming, links, the dialogs, the menus' items, settings (font size, lines
      of scrollback, the shell), and a pass with real programs.
- [x] T7. Linux, and what can be checked for the Mac from here.

## Known

- On Windows, git without a pager (`git --no-pager log`, `git add -p`) shows accented letters wrongly. It writes
  UTF-8 to a console whose code page isn't, 437 for one. That is git's and the console's; GitBench
  does nothing about it either. `chcp 65001` in the shell puts it right. With a pager they are right.
- On Windows, a resize while a program runs may cut a row that is wider, and fill its end with its last colour: the
  console host sends it so.
- Git Bash and Python's prompt lose emoji that are typed. PowerShell, cmd and Node have them.

## Open

- `terminal_mouse.txt` once failed as the wheel's three reports never came to the program, after all of the
  buttons' had. 1 of about 15 runs of `works_shells_in_tabs`, with 40 programs running; none of 640 runs of the
  same script by itself. Not explained. ConPTY lost none of 12000 such writes of three reports.
  A headless run would have taken what the system sent its hidden window of the user's mouse and keys, a pointer that
  leaves among them, which loses a turn of the wheel. It was never seen to get any; it takes none since T6.
