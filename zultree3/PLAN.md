# zultree 3

A desktop Git client in ctxlang on `ui/`. It replaces GitBench (`G:/Dev/C#/GitBench`), starting with
its Git part. Everything is a tab, in groups the user moves, splits and floats.

## The look

Each screen shows what GitBench's same screen shows: its rows, buttons and menus, and no more. What is
different: everything is a movable tab, and a panel has its own toolbar. Anything else GitBench
doesn't have goes in a menu, or is asked of the owner first.

## The window

```
┌ menu ─────────────────────────────────────────────────────────────┐
├───────────────────────────────────────────────────────────────────┤
│ Repos    │ Branches │ History | Changes | (opened)                 │
│          │ | Files  │                                              │
│          │ | Todo   │                                              │
│          │          │                                              │
├ status bar: repo, branch, operation, identity ─────────────────────┤
```

There is no main toolbar: a panel has its own at its top. The middle is one dock. The picture is the default layout; the user changes it freely and it is
saved. View > Reset layout puts it back.

### Panels

Every tab has an icon before its name, in the strip and wherever else it is named (`get_tab_icon`).

On Windows 11 the title bar is the app's own: its icon, the menus and the window's buttons in one
row, which the window is moved by (`show_menu_bar`). On macOS it is too, with the system's own buttons
at its left and no icon. Elsewhere the menus are a row under the system's title bar. The icon is `icon/`: a fir that is a Z.
Each panel exists once, hides when closed, and comes back from the View menu or its key.

| Tab | Shows |
|---|---|
| Repos | groups of repos; one with worktrees is a heading over all its checkouts, which a click on goes to the last used of them and which only its arrow folds, its own folder the first of them, each by its branch, with its folder beside it where that says something else; without, one row, its branch beside its name; submodules under the checkout they are in; one mark a row: working, or an error; and at its end a terminal's icon while a shell runs in it, or how its agent is, which a click goes to |
| Branches | its toolbar: Fetch, Pull, Push, New branch; the branch you are on; Local, Remote and Stashes as trees, folders by `/`, ahead and behind counts |
| History | the commit graph, refs, subject, author, hash, date; search; and beside it, or in a narrow or tall tab under it, the commit picked |
| Files | its toolbar: find a file, show ignored and hidden files; the working tree as it is on disk, a folder at a time |
| Agents | its toolbar: New agent, Show only agents that need you; Claude Code and Codex in the terminals, under the repo and the worktree each works in: how it is, its task, and what it does (AGENTS_PANEL.md) |
| Todo | a field and a button that add one; what is to be done in the repo, checked off by its box, changed in its place and dragged to order; those that are done under a heading that folds, with Clear done |
| Changes | its toolbar: Stash, Discard all; submodules that need something; the files' tree and beside it the files with their diffs; and the commit box, or in its place the operation in progress |

### The files of a change

Changes and a commit are made of the same view (`app/files_pane.ctx`): every file under the other in one scroll, each
a header (arrow, status, path, lines added and removed; in Changes whether it is staged) over its diff. The header of the file being read stays at the
top. A diff is read when it comes near, off the window's thread, and only what is seen is drawn. A file without lines
(a picture, a binary file, a submodule) draws what it is in its place. Over the view are small buttons: fold or unfold
all, and the whole of each file; the rest of how diffs are shown is in the code's menu, the settings and the keys.

- **Changes**: the tree is at the left, its width kept, with GitBench's buttons, which stage what is
  selected, as Enter, Space and the menus do; a file that is staged whole is dimmed there, with a small check at the end
  of its row. In a narrow tab it isn't there. A file is compared with the last commit, whatever is staged; the sign
  "Staged" at the right end of its header says whether nothing, part or all of it is, and a click there stages it or
  takes it back. One that is staged whole folds. "N of M files staged" is by the commit box. Hunks and picked lines are staged, unstaged and
  discarded by small buttons over them; where no part of a file can be moved that is said in their place. A file in
  conflict has its two sides and its conflicts there, and no such sign. While the last commit is amended its own files are in
  the list too, and the signs are what the commit will have.
- **A commit**: its message, author, date, hash (copied by a button) and parents (gone to by a click) are over its files and
  scroll away with them. Its files are folded at first, so that they are the list of files. The commits above and below
  the one picked are read ahead, so that the arrow keys don't wait.

### Tabs you open

- A commit (double click in History) opens in its own tab: the same view, with the files' tree at the left when it is
  wide enough.
- A file (from Files) opens in its own tab, to be read: its lines with numbers and colours, found in with Ctrl+F; a
  markdown file as what it says, or its lines; a picture. It is read again when it changes on disk. A file's diff has no
  tab of its own.

A click on a file, or the arrow keys, shows it in one tab that the next file takes over, its name in italics. A double
click, or Enter, opens it in one that stays.

An opened tab stays on its repo and its commit. Its label says the repo when it is not the active
one. Opened tabs are saved with the layout, and go where the user last had one, or beside History. A single click on a
commit never makes a tab. A layout saved with the Commit and Diff panels there once were, or with a file's tab, opens without them.

### The active repo

There is one active repo. The panels and the status bar show it. Picking a repo shows
what was last known of it at once, then refreshes it. Each repo keeps its own selection, folds,
search, scroll places and unfinished commit message.

## What it does

**Repos**: open a folder, clone with progress and cancel, make a new repo, groups, drag to order and
to group, rename, choose an icon or a color, remove from the list, copy path, open folder, open in browser.

**Branches and remotes**: checkout, checkout from a remote, create, rename, delete (local, remote,
both), clean up many, publish, fast-forward, move to a commit; add, edit and remove remotes; a
detached HEAD is shown with what can be done about it.

**Sync**: fetch, pull (merge, rebase or fast-forward only when they have diverged), push, what to do
after a rejected push, force push with lease, a fetch in the background on a timer the user sets.

**History**: the graph, search by message, author, hash and file, hide remote-only branches, create
branch and tag here, reset (soft, mixed, hard), cherry-pick, revert, copy hash.

**Changes**: list or tree, stage, unstage and discard by file, hunk or picked lines, many files at
once, commit, amend.

**Diffs**: code colours, changed words within a line, one column or side by side, wrap, the whole
file, hidden lines opened in place, next and previous change, pictures before and after, renames,
modes, binary files, LFS files.

**Merge, rebase, conflicts**: merge and rebase with a preview of what will happen, continue, skip,
abort, and a view for a conflicted file: take ours, theirs or both for each conflict or for the
file, then mark it resolved.

**Stashes and tags**: create (untracked files, keep the index, picked files), apply, rename, drop;
create, push and delete tags.

**Files**: browse the working tree, ignored and hidden files dimmed or left out; find a file by its name, a part of its
path, a pattern, or with a letter wrong (Ctrl+P); make a file or a folder, move one to the trash; open in the default
app, show in the file manager, open a terminal there, copy the path. A folder that is ignored is not watched: what is new
in it shows with the next change elsewhere, or by Refresh.

**Worktrees and submodules**: list, add, remove, prune, unlock; add, update, deinit; a submodule's
changed commit in a diff.

**Todos**: a list for each repo, which its worktrees share and a submodule has its own of; kept in the app's store, so nothing of it is
in the repository. Alt+7 goes to the field for a new one.

**Identity profiles**: named profiles (name, email, SSH key, an account a server), matched by the remote's
host and owner or pinned to a repo; the status bar shows the one in use. Several GitHub accounts are
signed in at once, through Git Credential Manager, which keeps the tokens; a profile has a name alone.

**The rest**: dark and light, UI scale, a shortcuts dialog where keys are changed, settings.

Not part of this: editing files, language servers, and the updater. For want of a parser, Files doesn't show the
declarations in a file, as GitBench's tree and path bar do. A file in UTF-16 counts as binary, as it does in a diff.

GitBench's AI and review features stay out for good: review and walkthroughs, marking files as viewed,
generated commit messages, the assistant and agent chat, pairing. The agents that run in the terminals are only listed.

## A base to extend

This is a plain Git client that new panels are added to. A new panel is a tab, its own file and its
commands; nothing else changes. The terminal, the Agents panel and Todo came so.

## Rules

- Git is run through the `git` program, never on the window's thread.
- No service's API is called, GitHub's or any other. Everything goes through git and its helpers.
- Reads run side by side, the active repo's first. Actions on one repo run one at a time, in order.
  An action never waits for a read.
- A result for something no longer asked for is dropped.
- Nothing polls. A change on disk refreshes the repo it is in.
- Every action that loses work asks first and says what is lost. Force push is always with lease.
- What git said is always there to read when it fails.
- Lists keep their place, selection and folds through a refresh.
- Dialogs keep one size in every state.
- Every word is a message in `strings/en.ftl`.
- zultree, zultree2 and GitBench are never changed. What is taken from them is copied.

## Packages

```
zultree3/
  store/      repos, groups, profiles and settings on disk, and what zultree3 calls its own there; no UI
  work/       runs git's work on tasks, holds what is known of each repo, watches for changes; no UI
  agents/     what Claude Code and Codex leave on disk of their sessions, watched and read; no UI
  app/        the desktop app
  demo/       makes the demonstration repositories
```

At the top of the repository, for any program, each with a README.md:

```
git/          reads and actions through the git program; the graph's lanes; no UI, no state
  fakegcm/    a credential manager for the tests, which never run the user's
diffview/     the diff view and the file tree, over ui/code
term/         the terminal: the emulator, the sessions and the view
trash/        moving a file to the system's trash
```

They name nothing of zultree3, which gives them its names: `store::GIT_NAMES` for git, `term::Options` for a terminal.

`work/` starts all tasks of git's, and `agents/` those that watch the agents' folders. `app/` never calls `git/` itself: it asks `work/` and
draws what `work/` holds.

Changes outside `zultree3/`:

- `ctxlang/std`: watching a folder for changes (Windows, Linux, macOS).
- `ui/widgets/table.ctx`: columns the user resizes, and rows with several selected.
- `ui/`: whatever else a step finds missing, made for any program, with its own test.

## Steps

Each step ends with its tests passing and one local commit on the branch `zultree3`.

- [x] 1. `git/` reads: status, refs, history in pages, lanes, commit details, diffs, the operation in
      progress, conflicts, stashes, remotes, worktrees, submodules, identity.
- [x] 2. `ui/` table: resized columns, several rows selected. `diffview/`: hunk and line picking,
      changed words, side by side, hidden lines, the patch of what is picked.
- [x] 3. `git/` actions: everything under "What it does".
- [x] 4. Folder watching in std.
- [x] 5. `store/` and `work/`.
- [x] 6. The app: window, dock, menu, status bar, settings, the Repos tab.
- [x] 7. Branches, History, Commit and Diff tabs, and opened tabs.
- [x] 8. The Changes tab: staging, discarding, committing, amending.
- [x] 9. Clone, fetch, pull, push; branch, remote, tag and stash dialogs.
- [x] 10. Merge, rebase, cherry-pick, revert, reset and conflicts.
- [x] 11. Worktrees, submodules, identity profiles and repo icons.
- [x] 11b. GitHub accounts: sign in with the browser, several at once, through Git Credential Manager,
      which keeps the tokens; a profile names its accounts, one a server, and fetch, pull, push and clone use it.
- [x] The terminal (TERMINAL.md).
- [x] `main` merged in, with its new rules for tasks (`ctxlang/docs/todo/task-rule.md`): a task gets copies and
      handles, no pointers, and contracts are gone. `work/`, `term/`, `git/`, `app/`, and `watch` and `pty` in std
      are converted, and every suite runs once with `--check-memory`.
- [x] Packages for any program, at the top of the repository: `term/` (the emulator, the sessions, the view), `git/`,
      `diffview/` and `trash/`. What named zultree3 in them is a setting. `work/`, `store/` and `app/` stay here.
      zultree and zultree2 stay as they are.
- [x] The app as one file: SDL, FreeType and HarfBuzz linked in, the icon font in the program. The text fonts are
      the system's.
- [x] Changes and History, each whole in its own tab, made of one view of the files of a change; the Commit and Diff
      panels are gone.
- [x] The Files tab, and files in tabs of their own.
- [x] The Agents panel (AGENTS_PANEL.md).
- [ ] 12. Shortcuts dialog, and a pass over the whole app on real repos: looks, speed, keyboard.
- [ ] 13. Linux: the tests and the window. Then the Mac: how to build and run it there, for the owner to
      try, and what that finds.
