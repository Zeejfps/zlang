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
│ Repos    │ Branches │ History | Changes        │ Commit            │
│          │          │                          ├───────────────────┤
│          │          │                          │ Diff | (opened)   │
├ status bar: repo, branch, operation, identity ─────────────────────┤
```

There is no main toolbar: a panel has its own at its top. The middle is one dock. The picture is the default layout; the user changes it freely and it is
saved. View > Reset layout puts it back.

### Panels

Every tab has an icon before its name, in the strip and wherever else it is named (`get_tab_icon`).
Each panel exists once, hides when closed, and comes back from the View menu or its key.

| Tab | Shows |
|---|---|
| Repos | groups of repos; under a repo its worktrees and submodules; one mark a row: working, an error, or changes; and a terminal's icon while a shell runs in it |
| Branches | its toolbar: Fetch, Pull, Push, New branch; the branch you are on; Local, Remote and Stashes as trees, folders by `/`, ahead and behind counts |
| History | the commit graph, refs, subject, author, hash, date; search |
| Changes | its toolbar: Stash, Discard; submodules that need something, unstaged and staged files, and the commit box, or in its place the operation in progress |
| Commit | the commit picked in History: message, author, parents, files |
| Diff | the file picked last in Changes or Commit |

### Tabs you open

- A commit (double click in History) opens in its own tab.
- A file's diff (double click in Changes or Commit) opens in its own tab.

An opened tab stays on its repo and its commit. Its label says the repo when it is not the active
one. Opened tabs are saved with the layout. A single click never makes a tab.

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

**Worktrees and submodules**: list, add, remove, prune, unlock; add, update, deinit; a submodule's
changed commit in a diff.

**Identity profiles**: named profiles (name, email, SSH key, GitHub account), matched by the remote's
host and owner or pinned to a repo; the status bar shows the one in use. Several GitHub accounts are
signed in at once, through Git Credential Manager, which keeps the tokens; a profile has a name alone.

**The rest**: dark and light, UI scale, a shortcuts dialog where keys are changed, settings.

Not part of this: the file browser and editor, language servers, the terminal, and the updater.

GitBench's AI and review features stay out for good: review and walkthroughs, marking files as viewed,
generated commit messages, the assistant and agent chat, pairing.

## A base to extend

This is a plain Git client that new panels are added to. A new panel is a tab, its own file and its
commands; nothing else changes. The terminal is the likely next one, then perhaps better ways of
working with agents.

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

`work/` is the only one that starts tasks. `app/` never calls `git/` itself: it asks `work/` and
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
      which keeps the tokens; a profile names its account, and fetch, pull, push and clone use it.
- [x] The terminal (TERMINAL.md).
- [x] `main` merged in, with its new rules for tasks (`ctxlang/docs/todo/task-rule.md`): a task gets copies and
      handles, no pointers, and contracts are gone. `work/`, `term/`, `git/`, `app/`, and `watch` and `pty` in std
      are converted, and every suite runs once with `--check-memory`.
- [x] Packages for any program, at the top of the repository: `term/` (the emulator, the sessions, the view), `git/`,
      `diffview/` and `trash/`. What named zultree3 in them is a setting. `work/`, `store/` and `app/` stay here.
      zultree and zultree2 stay as they are.
- [ ] The app as one file: SDL, FreeType and HarfBuzz linked in, the icon font in the program. The text fonts are
      the system's.
- [ ] Changes and History, each whole in its own tab; the Commit and Diff panels go.
      One view for both, `the files of a change`: every file under the other in one scroll, each with a header
      (arrow, status, path, lines added and removed) over its diff; the header of the file being read stays at
      the top; a diff is read when it comes near, off the window's thread, and only what is seen is drawn.
      - Changes, as GitBench's Diff layout: the file tree at the left, the files' diffs beside it, the commit
        box or the operation in progress below. A file is compared with the last commit, whatever is staged;
        its checkbox is what is staged of it: nothing, part or all. "N of M files staged" beside the box.
        A file in conflict has its conflict view in its place.
      - History: the commit picked is at the right, its message, author, hash and parents on top, its files
        below, folded, so that they are the list of files; the arrow of one opens its diff there.
      - A commit opened in a tab of its own is the same view, with the file tree when it is wide enough.
      - Single hunks and picked lines are staged, unstaged and discarded by small buttons over them.
      - A file has no tab of its own.
- [ ] 12. Shortcuts dialog, and a pass over the whole app on real repos: looks, speed, keyboard.
- [ ] 13. Linux: the tests and the window. Then the Mac: how to build and run it there, for the owner to
      try, and what that finds.
