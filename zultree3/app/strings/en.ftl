### zultree3's words: the build makes strings.ctx of this file and its translations
### (l10n/build/generate.ctx says how).

# The main window's title: the program's name.
window-title = zultree

## The menus and the commands.
menu-file = File
menu-repo = Repository
menu-view = View
command-open = Open from Folder…
command-new = New Repository…
command-new-group = New group
command-settings = Settings…
command-quit = Quit
command-fetch = Fetch
command-pull = Pull
command-push = Push
# The same with how many commits, in the button's tooltip.
# @arg count: i64
sync-pull = { $count ->
    [one] Pull one commit
   *[other] Pull { $count } commits
}
# @arg count: i64
sync-push = { $count ->
    [one] Push one commit
   *[other] Push { $count } commits
}
command-refresh = Refresh
command-reveal = Open folder
command-terminal = Open terminal
command-web = Open in browser
command-copy-path = Copy Path
command-rename = Rename repo
command-remove = Remove repo
command-back = Back
command-forward = Forward
command-reset-layout = Reset layout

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
repos-add = Add Repository
# The heading of the repositories that are in no group.
repos-loose = Not in a group
repo-switch-worktree = Switch to worktree
repo-switch-submodule = Switch to submodule
repo-rename-worktree = Rename worktree
group-new = New group
group-rename = Rename group
group-remove = Delete group
# @arg name: []u8
group-remove-body = Delete the group “{ $name }”?
group-remove-note = Its repositories stay in the list, in no group.
expand-all = Expand All
collapse-all = Collapse All
# Where a detached HEAD is.
# @arg commit: []u8
head-at = at { $commit }

## Welcome.
welcome-title = No repositories yet
welcome-hint = Open one from your computer or make a new one. You can also drop a folder here.

## The status bar.
status-stop = Stop
status-no-identity = No identity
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
done-copy-path = Path copied
done-copy-full = Full path copied
done-copy-name = File name copied
done-commit = Commit created
done-discard = Changes discarded
done-lock = The lock is removed: try again
failed-fetch = Fetch failed
failed-pull = Pull failed
failed-push = Push failed
failed-stage = Stage failed
failed-unstage = Unstage failed
failed-discard = Discard failed
failed-commit = Commit failed
failed-amend = The last commit couldn't be read
failed-continue = Continue failed
failed-skip = Skip failed
failed-abort = Abort failed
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
button-delete = Delete
button-discard = Discard
button-continue = Continue
button-skip = Skip
button-abort = Abort
button-reset = Reset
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

## How long ago something was.
ago-now = just now
# @arg count: i64
ago-minutes = { $count }m ago
# @arg count: i64
ago-hours = { $count }h ago
# @arg count: i64
ago-days = { $count }d ago
# @arg count: i64
ago-weeks = { $count }w ago
# @arg count: i64
ago-months = { $count }mo ago
# @arg count: i64
ago-years = { $count }y ago

## Branches.
# Before the branch's name: `on main`.
branch-on = on
# Before what follows, in place of a branch's name: `at (detached HEAD)`.
branch-at = at
branch-detached = (detached HEAD)
branches-local = Local
branches-remote = Remote
branches-stashes = Stashes

## History.
history-commit = Commit
history-author = Author
history-hash = Hash
history-date = Date
history-filter = Filter commits…
filter-clear = Clear filter
history-hide-remote = Hide remote-only branches
history-show-remote = Show remote-only branches
history-none = No commits.
# While a commit is looked for, further and further back.
# @arg commit: []u8
# @arg count: i64
goal-looking = Looking for { $commit }: { $count } commits read
# @arg commit: []u8
goal-missing = { $commit } isn't in the history shown

## Commit.
commit-none = Select a commit to view details.
commit-gone = The commit isn't there
# The heading of the files the commit changed.
# @arg count: i64
commit-files = Changes ({ $count })
commit-no-files = No files changed
files-toggle = Toggle list / tree view
# Before the commit's whole hash.
commit-hash = Commit:
# Before its parents' hashes.
commit-parents = Parents:
commit-no-parents = (none)

## Changes.
# @arg count: i64
changes-unstaged = Unstaged ({ $count })
# @arg count: i64
changes-staged = Staged ({ $count })
changes-none = Working tree clean
changes-none-hint = Changes you make will appear here.
changes-none-staged = Nothing staged yet
changes-none-staged-hint = Stage changes to include them in your commit.
changes-bare = A bare repository has no files to change
changes-retry = Retry
changes-stage = Stage
changes-unstage = Unstage
changes-stage-selected = Stage selected
changes-unstage-selected = Unstage selected
changes-discard-selected = Discard selected changes
changes-stage-all = Stage All
changes-unstage-all = Unstage All
changes-discard-all = Discard All…
changes-view = View in Diff
# The keys' own names for what they do to the files selected.
command-move-files = Stage or unstage the selected files
command-discard-files = Discard the selected files
command-commit = Commit
# @arg count: i64
files-stage = { $count ->
    [one] Stage
   *[other] Stage { $count } Files
}
# @arg count: i64
files-unstage = { $count ->
    [one] Unstage
   *[other] Unstage { $count } Files
}
# @arg count: i64
files-discard = { $count ->
    [one] Discard…
   *[other] Discard { $count } Files…
}
files-copy-full = Copy Full Path
files-copy-name = Copy File Name
files-open-folder = Open Containing Folder
files-open-terminal = Open in Terminal

## The commit box.
commit-title-hint = Commit title
commit-body-hint = Commit description
commit-amend = Amend
commit-none-to-amend = There is no commit to amend yet
commit-busy = Committing
commit-merge = Commit merge
commit-merge-busy = Committing merge
commit-empty = The commit would have no changes left.
commit-no-identity = Git doesn't know who you are. Set a name and an email first.
hindered-no-changes = There is nothing to discard
hindered-no-title = Write a title first
hindered-nothing-staged = Nothing is staged
hindered-conflicts = Resolve the conflicts first

## The operation in progress.
operation-merge = Merge in progress
operation-rebase = Rebase in progress
operation-am = Applying patches
operation-cherry-pick = Cherry-pick in progress
operation-revert = Revert in progress
operation-bisect = Bisect in progress
operation-unmerged = Unresolved conflicts
# @arg count: i64
operation-in-conflict = { $count ->
    [one] One file is in conflict
   *[other] { $count } files are in conflict
}
operation-resolved = All conflicts resolved
# @arg name: []u8
operation-commit = Commit: “{ $name }”
# @arg step: i64
# @arg total: i64
operation-step = Step { $step } of { $total }
operation-skip-tip = Leave this commit out, and go on
operation-none = Nothing is in progress any more.
operation-conflicts = Files are in conflict. Resolve and stage them, then continue.
operation-stopped = It stopped at this commit without a conflict. It may have nothing left to bring: skip it then.
abort-merge-title = Abort merge?
abort-merge-body = The files go back to how they were before the merge. All conflicts you have resolved are lost.
abort-rebase-title = Abort rebase?
abort-rebase-body = The branch goes back to where it was before the rebase. All conflicts you have resolved are lost.
abort-cherry-pick-title = Abort cherry-pick?
abort-cherry-pick-body = The files and the branch go back to how they were before the cherry-pick. All conflicts you have resolved are lost.
abort-revert-title = Abort revert?
abort-revert-body = The files and the branch go back to how they were before the revert. All conflicts you have resolved are lost.
abort-am-title = Abort applying patches?
abort-am-body = The branch goes back to where it was before the first patch, and the patches that are left aren't applied.
abort-bisect-title = Reset bisect?
abort-bisect-body = The bisect ends, and HEAD goes back to where it was when it began.
abort-unmerged-title = Reset the conflicts?
abort-unmerged-body = Files in conflict go back to the last commit, and everything staged is dropped with them: neither can be brought back. Changes that are only in your files stay.
abort-stuck = Git couldn't undo it. It can be made to forget the operation: the files stay as they are now.
abort-force = Force clear
abort-busy = Going back

## Discarding.
discard-title = Discard changes
discard-body = Discarded changes can't be brought back. Files Git doesn't have yet go to the trash.
discard-body-windows = Discarded changes can't be brought back. Files Git doesn't have yet go to the Recycle Bin.
# @arg count: i64
# @arg total: i64
discard-files = Files ({ $count }/{ $total })
discard-busy = Discarding
discard-hunk-title = Discard hunk
# @arg path: []u8
discard-hunk-body = Discard this hunk in { $path }? This can't be undone.
discard-lines-title = Discard lines
# @arg path: []u8
discard-lines-body = Discard the picked lines in { $path }? This can't be undone.
discard-changed = The file has changed since. Look at the diff again first.
# @arg path: []u8
discard-in-the-way = Something else is where { $path } goes, so that file was left. The others are discarded.
# @arg path: []u8
discard-not-thrown = { $path } couldn't be moved to the trash, so nothing after it was discarded.

## Diff.
diff-none = Select a file to view diff.
diff-failed = Git couldn't read this diff
diff-preview = Toggle preview
diff-open-tab = Open in its own tab
diff-lfs = Git LFS
diff-find = Find
diff-blanks = Ignore whitespace
# @arg old: []u8
# @arg new: []u8
diff-renamed = Renamed: { $old } → { $new }
# @arg old: []u8
# @arg new: []u8
diff-mode = Mode: { $old } → { $new }
diff-stage-lines = Stage lines
diff-unstage-lines = Unstage lines
diff-discard-lines = Discard lines
diff-no-patch = This file can't be staged by hunk
diff-no-patch-blanks = The diff leaves whitespace out. Turn Ignore whitespace off first.
patch-no-match = The file has changed since this diff was read, so nothing was done. The diff is read again.
diff-nothing = No textual changes
diff-binary = Binary file not shown
diff-lfs-title = Kept in Git LFS
diff-large = This diff is very long
diff-show-large = Show it anyway
diff-too-large = It is too long to show.
picture-before = Previous version
picture-after = Current version
picture-unreadable = This picture can't be read
picture-large = This picture is too large to show
picture-not-fetched = Git LFS hasn't fetched this picture
# @arg new: []u8
module-added = The submodule is added at { $new }
# @arg old: []u8
module-removed = The submodule is removed, from { $old }
# @arg old: []u8
# @arg new: []u8
module-moved = The submodule moves from { $old } to { $new }
module-changed = It has changes of its own that aren't committed.
module-unknown = Its commits aren't here to list: fetch in the submodule first.
# @arg count: i64
module-more = { $count ->
    [one] and one more
   *[other] and { $count } more
}
# Which diff of a file a tab shows, in its tooltip.
diff-of-unstaged = not staged
diff-of-staged = staged
diff-of-conflict = in conflict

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
