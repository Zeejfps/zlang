### zultree3's words: the build makes strings.ctx of this file and its translations
### (l10n/build/generate.ctx says how).

# The main window's title: the program's name.
window-title = zultree

## The menus and the commands.
menu-file = File
menu-repo = Repository
menu-view = View
command-open = Open repository…
command-new = New repository…
command-new-group = New group
command-settings = Settings…
command-quit = Quit
command-fetch = Fetch
command-pull = Pull
command-push = Push
command-refresh = Refresh
command-reveal = Open folder
command-terminal = Open terminal
command-web = Open in browser
command-copy-path = Copy path
command-rename = Rename
command-remove = Remove from the list…
command-reset-layout = Reset layout
# The keys that go to a repository, by their number.
# @arg slot: i64
command-go = Go to repository { $slot }

## Why a command can't be used, in its button's tooltip.
hindered-no-repo = No repository is open
hindered-not-there = The repository can't be reached
hindered-no-remote = The repository has no remote
hindered-detached = HEAD isn't on a branch
hindered-no-upstream = The branch follows none on a remote
hindered-nothing-to-push = Nothing to push
hindered-diverged = The remote's branch has new commits: pull first

## The tabs.
tab-repos = Repos
tab-branches = Branches
tab-history = History
tab-changes = Changes
tab-commit = Commit
tab-diff = Diff
dock-empty = Every tab is closed
dock-empty-hint = Bring them back from the View menu.

## What a panel says when it has nothing to show.
note-no-repo = No repository is open
note-no-repo-hint = Pick one in Repos.
note-missing = The folder isn't there
note-not-repository = This folder is no Git repository
note-failed = Git couldn't read this

## Repos.
repos-filter = Filter
repos-add-tip = Add a repository or a group
repos-no-match = Nothing matches
# The heading of the repositories that are in no group.
repos-loose = Not in a group
repo-open = Open
repo-move = Move to group
repo-hotkey = Hotkey
group-new = New group
group-fold = Fold
group-unfold = Unfold
group-remove = Remove the group
# After a submodule's path in its tooltip.
inside-not-set-up = , not initialised
# After a worktree's path in its tooltip.
inside-gone = , its folder is gone
# Where a detached HEAD is.
# @arg commit: []u8
head-at = at { $commit }

## Welcome.
welcome-title = No repositories yet
welcome-hint = Open one from your computer or make a new one. You can also drop a folder here.

## The status bar.
status-detached-tip = HEAD is on a commit, not on a branch
status-unborn-tip = This branch has no commit yet
status-not-watching = Not watching
status-not-watching-tip = Changes on disk aren't seen as they happen. They are looked for when the window gets the focus.
status-out-of-watches = The system has no more watches to give, so changes on disk aren't seen as they happen. They are looked for when the window gets the focus.
status-fetch-failed = The last fetch in the background failed
status-stop = Stop
status-no-identity = No identity
status-no-identity-tip = Git has no name to commit as
operation-merge = Merging
operation-rebase = Rebasing
operation-am = Applying patches
operation-cherry-pick = Cherry-picking
operation-revert = Reverting
operation-bisect = Bisecting
operation-conflicts = Conflicts
# @arg count: i64
operation-left = { $count ->
    [one] one conflict
   *[other] { $count } conflicts
}
doing-fetch = Fetching
doing-pull = Pulling
doing-push = Pushing
doing-clone = Cloning
doing-other = Working

## Notices.
notice-dismiss = Dismiss
notice-details = Show details
notice-remove-lock = Remove lock
notice-remove-lock-sure = Remove it anyway
done-fetch = Fetched
done-pull = Pulled
done-pull-nothing = Already up to date
done-push = Pushed
done-push-nothing = Nothing to push
done-lock = The lock is removed: try again
failed-fetch = Fetch failed
failed-pull = Pull failed
failed-push = Push failed
failed-init = The repository couldn't be made
failed-lock = The lock wasn't removed
failed-web = No page to open
failed-web-line = The remote has no address on the web.
failed-not-folder = Not a folder
failed-other = That didn't work
fault-locked = Another Git is at work here, or one stopped and left its lock behind.
fault-no-git = Git isn't installed, or isn't on the PATH.
fault-bad-name = Git can't take a name like that.
fault-no-password = The remote wants you to sign in, and no password is stored. Fetch once in a terminal to sign in.
fault-refused = The remote refused the name or the password, or you may not do this there.
fault-key = The remote takes none of your SSH keys.
fault-host = SSH doesn't know this server yet. Fetch once in a terminal to accept its key.
pull-conflicts = It was merged with conflicts, which are to be resolved.
pull-stash-conflicts = Your changes conflict with what came.
pull-would-overwrite = Files you have changed would be overwritten. Commit or stash them first.
pull-busy = Another operation is in progress.
pull-diverged = Both sides have new commits: they have to be merged or rebased.
pull-gone = The branch it follows isn't on the remote any more.
push-moved = The remote's branch has commits you don't have: pull first.
push-refused = The remote didn't take it.
lock-not-one = That file is no lock of this repository.
lock-held = A program still has the lock open.
lock-git-runs = Git is running on this computer, maybe in this repository. Remove the lock only if you know it isn't.

## The dialogs.
button-cancel = Cancel
button-close = Close
button-remove = Remove
button-init = Create repository
button-copy-all = Copy all
dialog-stopping = Stopping
remove-title = Remove from the list
# @arg name: []u8
remove-body = Take “{ $name }” off the list?
remove-note = Its files stay on disk.
init-title = Not a repository
init-body = This folder is no Git repository. Make one here?
init-note = The files in it stay as they are.
init-busy = Making the repository

## Settings.
settings-title = Settings
settings-looks = Appearance
settings-repos = Repositories
settings-diffs = Diffs
settings-theme = Theme
settings-theme-note = System follows the computer's own.
settings-theme-system = System
settings-theme-dark = Dark
settings-theme-light = Light
settings-scale = Scale
settings-scale-note = Of the monitor's own.
settings-language = Language
settings-language-system = System
settings-fetch = Fetch in the background
settings-fetch-note = All repositories in the list, one after another.
settings-fetch-never = Never
# @arg count: i64
settings-fetch-every = { $count ->
    [one] Every minute
   *[other] Every { $count } minutes
}
settings-tree = Show changed files as a tree
settings-diff-view = View
settings-diff-one = One column
settings-diff-split = Side by side
settings-context = Context
settings-context-note = Lines shown around a change.
# @arg count: i64
settings-context-lines = { $count ->
    [one] One line
   *[other] { $count } lines
}
settings-blanks = Blanks
settings-blanks-exact = Show every change
settings-blanks-amount = Ignore their amount
settings-blanks-all = Ignore them
settings-wrap = Wrap long lines
settings-whole = Show the whole file

## Branches, History, Changes, Commit and Diff.
branches-none = No branches yet
branches-none-hint = The first commit makes one.
history-none = No commits yet
history-none-hint = They appear here as they are made.
changes-none = Nothing has changed
changes-none-hint = Changes appear here as files are saved.
# @arg count: i64
changes-conflicts = { $count ->
    [one] One conflict
   *[other] { $count } conflicts
}
# @arg count: i64
changes-staged = Staged ({ $count })
# @arg count: i64
changes-unstaged = Not staged ({ $count })
# @arg count: i64
commit-files = { $count ->
    [one] One file
   *[other] { $count } files
}
diff-none = No file is picked
diff-none-hint = Pick one in Changes or Commit.
# @arg count: i64
diff-lines = { $count ->
    [one] One line
   *[other] { $count } lines
}

## The titles of the system's folder picker.
pick-open = Open a repository
pick-new = Where the new repository goes
# A folder or a page the system couldn't open.
failed-open = It couldn't be opened

## The app's own list and settings, on disk.
store-title = Your list and settings
store-left-out = Some entries were wrong and are left out. The file as it was is kept beside the new one, as store.json.old.
store-newer = They are from a later version of zultree. They are left as they are, and nothing you change now is kept.
store-unreadable = The file can't be read. It is left as it is, and nothing you change now is kept.
failed-keep = Your list and settings can't be written
