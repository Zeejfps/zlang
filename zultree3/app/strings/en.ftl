### zultree3's words: the build makes strings.ctx of this file and its translations
### (l10n/build/generate.ctx says how).

# The main window's title: the program's name.
window-title = zultree

## The menus and the commands.
menu-file = File
menu-repo = Repository
menu-view = View
command-open = Open from Folder…
command-clone = Clone Repository…
command-new = New Repository…
command-new-group = New group
command-settings = Settings…
command-quit = Quit
command-fetch = Fetch
command-pull = Pull
command-push = Push
command-new-branch = New branch
command-stash = Stash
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
command-new-terminal = New Terminal
command-new-agent = New Agent…
command-terminal = Open System Terminal
command-web = Open in browser
command-copy-path = Copy Path
command-rename = Rename repo
command-remove = Remove repo
command-back = Back
command-forward = Forward
command-reset-layout = Reset layout
command-find-file = Find file

## Why a command can't be used, in its button's tooltip.
hindered-no-repo = No repository is open
hindered-not-there = The repository can't be reached
hindered-no-remote = The repository has no remote
hindered-detached = HEAD isn't on a branch
hindered-no-upstream = The branch follows none on a remote
hindered-nothing-to-push = Nothing to push
hindered-nothing-to-pull = Nothing to pull
hindered-moving = Another branch is being checked out

## The tabs.
tab-repos = Repos
tab-branches = Branches
tab-history = History
tab-changes = Changes
tab-files = Files
tab-agents = Agents
tab-todos = Todo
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
# The name of the first group, until the user gives it another.
repos-ungrouped = Ungrouped
repo-switch-worktree = Switch to worktree
repo-switch-submodule = Switch to submodule
repo-rename-worktree = Rename worktree
repo-reset-name = Reset name to folder
repo-customize = Customize Icon…
repo-new-worktree = New worktree…
repo-prune = Prune worktrees
repo-add-module = Add submodule…
repo-update-modules = Update all submodules…
worktree-remove = Remove worktree…
module-update = Update submodule…
module-deinit = Deinit submodule…
group-new = New group
group-rename = Rename group
group-remove = Delete group
# @arg name: []u8
group-remove-body = Delete the group “{ $name }”?
group-remove-note = Its repositories stay in the list, and move to another group.
expand-all = Expand All
collapse-all = Collapse All
# Where a detached HEAD is.
# @arg commit: []u8
head-at = at { $commit }

## Welcome.
welcome-title = No repositories yet
welcome-hint = Open one from your computer, clone one, or make a new one. You can also drop a folder here.

## The status bar.
status-stop = Stop
status-no-identity = No identity
identity-auto = Auto-detect by remote
# In the menu, where the repo is under no profile: why.
identity-no-match = No profile matches this repo’s remote
identity-own = This repo’s git config has its own name
identity-write = Pin to repo (write git config)
identity-manage = Manage profiles…
# The profile that the address matches, in place of a choice.
# @arg name: []u8
identity-matched = { $name } (auto)
identity-field = Identity
doing-fetch = Fetching
doing-pull = Pulling
doing-push = Pushing
doing-clone = Cloning
doing-modules = Updating submodules
doing-other = Working

## Notices.
notice-dismiss = Dismiss
notice-details = Show details
notice-sign-in = Sign in…
notice-remove-lock = Remove lock
notice-remove-lock-sure = Remove it anyway
notice-make-branch = Create branch
notice-show-stash = Show stash
notice-keep-aside = Put in a stash
notice-drop-aside = Move it away
notice-clear = Clear away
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
done-trash = Moved to the trash
done-copy-hash = Hash copied
done-stash = Changes stashed
done-apply = Stash applied
done-tag = Tag created
done-delete-tag = Tag deleted
done-delete = Branch deleted
done-delete-many = Branches deleted
done-delete-some = Some branches are deleted
done-switch = Checked out
done-modules = Submodules updated
done-leftovers = Cleared away
done-lock = The lock is removed: try again
done-merge = Merged
done-squash = The merge is staged as one change
done-rebase = Rebased
stopped-merge = Merged, with conflicts
stopped-rebase = The rebase stopped at a commit
stopped-cherry-pick = The cherry-pick stopped
stopped-revert = The revert stopped
stopped-again = It stopped at the next commit
failed-fetch = Fetch failed
failed-pull = Pull failed
failed-push = Push failed
failed-stage = Stage failed
failed-unstage = Unstage failed
failed-discard = Discard failed
failed-make = It couldn't be created
failed-trash = It couldn't be moved to the trash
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
failed-clone = Clone failed
failed-checkout = Checkout failed
failed-create-branch = The branch wasn't created
failed-move-branch = The branch wasn't reset
failed-forward = Fast-forward failed
failed-delete = Delete failed
failed-stash = Stash failed
failed-apply = Stash apply failed
failed-merge = Merge failed
failed-rebase = Rebase failed
failed-cherry-pick = Cherry-pick failed
failed-revert = Revert failed
failed-reset = Reset failed
failed-resolve = Resolve conflict failed
failed-aside = The changes weren't put in a stash
failed-worktree = The worktree wasn't created
failed-remove-worktree = The worktree wasn't removed
failed-prune = Prune failed
failed-unlock = The worktree wasn't unlocked
failed-module = The submodule wasn't added
failed-modules = Submodule update failed
failed-remove-module = The submodule wasn't removed
failed-identity = The identity wasn't written
failed-leftovers = It wasn't cleared away
failed-other = That didn't work
fault-locked = Another Git is at work here, or one stopped and left its lock behind.
fault-no-git = Git isn't installed, or isn't on the PATH.
fault-bad-name = Git can't take a name like that.
fault-no-password = The remote wants you to sign in, and no password is stored. Fetch once in a terminal to sign in.
fault-refused = The remote refused the name or the password, or you may not do this there.
fault-key = The remote takes none of your SSH keys.
fault-host = SSH doesn't know this server yet. Fetch once in a terminal to accept its key.
fault-account = GitHub wants you to sign in for this.
fault-account-refused = GitHub refused the account, or it may not do this there.
fault-clone-no-password = The remote wants you to sign in, and no password is stored. Clone it once in a terminal to sign in.
fault-clone-host = SSH doesn't know this server yet. Connect to it once in a terminal to accept its key.
pull-stopped = Pulled, with conflicts
pull-conflicts = Files are in conflict. Resolve them in Changes, or abort there.
pull-modules-left = The branch has moved, but its submodules couldn't be moved with it.
aside-title = Your changes are in a stash
aside-kept = Git had put them aside and couldn't bring them back. Nothing of them is lost: apply the stash when you are ready.
aside-left-title = Changes of yours are put aside
aside-left = Git put your changes aside for a merge that didn't finish, and only it knows where they are. If no merge is running, put them in the stashes: nothing is lost by it, and until then nothing can be merged.
aside-none = Nothing is put aside any more.
aside-broken-title = Git's note of changes put aside is broken
aside-broken = It names no changes that are still there, and until it is out of the way Git merges nothing. It can be moved away: a copy of it stays in the repository's Git folder.
aside-bad-title = Git's note of changes put aside was broken
aside-bad = It named no changes that are still there, so it was moved out of the way. Merges work again.
left-over-title = Something was left behind
left-over = It had begun to make this, which isn't sure to be its own, or can't be deleted. The details name it.
left-over-folder = The folder stays
left-over-clone = The clone is stopped, but not all it had begun could be deleted: something else has been saved there, or another program has it open. Look into it, and delete it yourself.
left-over-worktree = The worktree wasn't made, but not all of it could be deleted again: something else has been saved there, or another program has it open. Look into it, and delete it yourself.
left-over-module = The submodule wasn't added, but not all of it could be deleted again: something else has been saved there, or another program has it open. The details name it.
# What a crash of the program left on the disk.
leftovers-title = Something is left of a crash
leftovers = A clone or a new worktree was being made here when zultree was ended. An unfinished folder is deleted; a worktree that is in its place stays, and is only unlocked. The details name them.
leftover-gone = It is gone already, or another program is at work on it.
aside-conflicts = Your changes that were put aside are in conflict with it. They are in the files, and in a stash too.
operation-over = Done
warned-after = It is done, but something after it failed. The details say what.
pull-would-overwrite = Files you have changed would be overwritten. Commit or stash them first.
pull-busy = Another operation is in progress.
merge-hindered = Another operation is in progress, files are in conflict, or changes that Git put aside are still waiting to be kept.
merge-conflicts = Files are in conflict. Resolve them in Changes, or abort there.
merge-stopped = It stopped without a conflict. Changes says where it is.
squash-conflicts = Files are in conflict. Resolve them in Changes, and commit.
merge-parent = It is a merge commit. Git would have to be told which of its parents to go by, which can't be done here.
pull-diverged = Both sides have new commits: they have to be merged or rebased.
pull-gone = The branch it follows isn't on the remote any more.
push-moved = The remote's branch has commits you don't have: pull first.
push-refused = The remote didn't take it.
publish-moved = The remote has a branch of that name already, with other commits.
force-moved = The remote's branch has moved since, so nothing was overwritten. Fetch, and look again.
branch-exists = There is a branch of that name already.
branch-gone = There is no branch of that name any more.
# @arg path: []u8
branch-elsewhere = The branch is checked out in another worktree, at { $path }.
attach-diverged = The branch has commits that HEAD doesn't have.
forward-diverged = The branch has commits of its own, so it can't be fast-forwarded.
# @arg commit: []u8
switch-left = Commit { $commit }, which you were on, is on no branch now. Make one there to keep it.
delete-moved = Someone has pushed to it since the last fetch. Fetch, and look again.
delete-not-merged = No other branch or tag has all of its commits.
delete-checked-out = A worktree has it checked out.
# @arg count: i64
delete-left = { $count ->
    [one] One of them stays
   *[other] { $count } of them stay
}
tag-exists = There is a tag of that name already.
tag-other = There is another tag of that name there.
# @arg why: []u8
tag-not-pushed = It isn't pushed everywhere. { $why }
# @arg why: []u8
tag-not-deleted = It isn't deleted everywhere. { $why }
remote-exists = There is a remote of that name already.
remote-several-urls = This remote has more than one URL, which one can't take the place of. Change them in the repository's config.
stash-nothing = There is nothing to stash.
stash-gone = The stash isn't in the list any more.
stash-not-cleared = The stash has all of it, but some files couldn't be put back, as another program has them open. The details say which.
apply-conflicts = Files are in conflict with it. Resolve them in Changes. The stash is still in the list.
apply-would-overwrite = Files you have changed, or that Git doesn't know, are in the way. The details list them.
apply-index = What it had staged doesn't fit what is staged now.
apply-not-dropped = The stash couldn't be dropped, so it is still in the list.
resolve-over = The file isn't in conflict any more.
resolve-no-text = The two sides can't be put together: one of them is no text.
# @arg path: []u8
resolve-in-the-way = Something else is where { $path } goes.
folder-not-empty = There is something in that folder already.
folder-changed = Files in it are changed or new, and would be lost.
worktree-added = Worktree added
worktree-removed = Worktree removed
worktree-not-one = There is no worktree there any more.
worktree-locked = The worktree is locked. Unlock it to remove it.
worktree-has-submodules = It has submodules, so Git wants to be told to remove it all the same.
# @arg reason: []u8
worktree-locked-why = The worktree is locked: { $reason }. Unlock it to remove it.
# @arg path: []u8
worktree-left = { $path } couldn't be deleted, as another program has it open. Git has forgotten the worktree.
module-list-changed = .gitmodules has changes that aren't staged. Stage them or take them back first.
modules-stopped = Submodules updated, with conflicts
modules-conflicts = A submodule stopped in the middle of its merge or rebase. Switch to it to resolve that, or to abort it.
modules-overwrite = Files changed in a submodule would be overwritten. Commit or stash them there first.
clone-warned = Cloned, with warnings
abort-over = The operation is over
abort-moved = HEAD had been moved since it began, so Git took nothing back: commits and files are as they were left.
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
button-create = Create
button-create-push = Create and Push
button-checkout = Checkout
button-rename = Rename
button-add = Add
button-save = Save
button-clone = Clone
button-sign-out = Sign out
button-browse = Browse…
button-publish = Publish
button-force = Force push
button-pull-push = Pull and push
button-move = Reset branch
button-delete-tag = Delete Tag
button-drop = Drop
button-keep = Keep
button-anyway = Go on anyway
button-update = Update
button-deinit = Deinit
dialog-stopping = Stopping
remove-title = Remove from the list
# @arg name: []u8
remove-body = Take “{ $name }” off the list?
remove-note = Its files stay on disk.
remove-terminal = A shell is still running here. Removing the repository ends it.
# Said after the above, or alone; of a submodule that is removed too.
# @arg count: i64
remove-todos = { $count ->
    [one] A todo that isn't done goes with it.
   *[other] { $count } todos that aren't done go with it.
}
init-title = Not a repository
init-body = This folder is no Git repository. Make one here?
init-note = The files in it stay as they are.
init-busy = Making the repository

## The fields of the dialogs.
form-url = Repository URL
form-message = Message
form-optional = optional
form-strategy = Strategy
form-branch = Branch:
form-to = To:
form-tag = Tag:
# @arg name: []u8
renaming = Renaming '{ $name }'
rename-busy = Renaming
delete-busy = Deleting

## What is wrong with a name.
name-space = A name can't have a space in it.
name-control = A name can't have a control character in it.
name-sign = A name can't have any of ~ ^ : ? * [ \ in it.
name-double-dot = A name can't have “..” in it.
name-at-brace = A name can't have “@{"{"}” in it.
name-empty-part = A name can't start with “/”, or have two together.
name-dash = A name can't start with “-”.
name-part-dot = A name can't start with “.”, nor what follows a “/”.
name-end-dot = A name can't end with “.”.
name-lock = A name can't end with “.lock”.
name-reserved = Git has that name for itself.
name-ambiguous = A branch and a tag are both called that. Write refs/heads/ or refs/tags/ before it.

## What an action would lose.
losing-title = This would be lost
losing-switch = Git would delete or write over these to check out the other branch, and it has no copy of them.
losing-pull = Git would delete or write over these to bring in what came, and it has no copy of them.
losing-stash = Git would delete these to put your changes aside, and the stash wouldn't have them.
losing-apply = Git would write over these to apply the stash, and it has no copy of them.
losing-tag = Only this tag keeps what is listed. Without it nothing shows those commits any more, and Git deletes them in time.
losing-remote = Only the remote's branch keeps what is listed, as last fetched. Without it nothing shows those commits any more.
# After a commit that is named: how many before it would be lost with it.
# @arg count: i64
losing-more = { $count ->
    [one] and one before it
   *[other] and { $count } before it
}
losing-other = Git would delete or write over these, and it has no copy of them.
losing-worktree = Only this worktree keeps what is listed. Without it nothing shows those commits any more, and Git deletes them in time.
losing-module = Only this submodule's folder keeps what is listed. Without it nothing shows those commits any more.
losing-modules = Git would move these submodules to other commits or write over their files, and nothing else keeps what is listed.
losing-files = Files that would be gone
losing-folders = Folders that would be gone, with all in them
losing-links = Links that would be deleted: what they point to stays
losing-commits = Commits that no branch or tag would have
losing-submodules = Submodules at a commit that no branch has
losing-note = Nothing has been done yet. What is listed can't be brought back.

## Clone.
clone-title = Clone repository
clone-into = Clone into
clone-into-note = Parent folder. The repository is cloned into a new subfolder here.
clone-name = Folder name
clone-not-whole = Give the parent folder's whole path.
clone-bad-name = A folder can't have that name.
phase-prepare = The remote prepares
phase-receive = Receiving
phase-resolve = Putting it together
phase-files = Writing the files

## Worktrees.
worktree-title = New worktree
worktree-into = Create in
worktree-into-note = Parent folder. The worktree is created in a new subfolder here.
worktree-start-note = Branch, tag, or commit SHA.
worktree-branch = New branch (optional)
worktree-branch-note = Leave blank to check out the start point as it is.
worktree-force = Force (a branch checked out elsewhere, or a path Git still knows)
worktree-init = Initialize submodules
worktree-recurse = Recurse into nested submodules
worktree-busy = Creating the worktree
worktree-remove-title = Remove worktree
# @arg name: []u8
worktree-remove-body = Remove worktree '{ $name }'? Its branch stays.
worktree-remove-force = Remove even if dirty
worktree-remove-note = Git refuses if the worktree has uncommitted changes. Tick the box to remove it anyway.
worktree-remove-terminal = A shell is still running here. Removing the worktree ends it.
worktree-remove-busy = Removing the worktree
worktree-unlock = Unlock worktree
# In a row's tooltip, under its path.
worktree-missing = The folder isn't there
worktree-is-locked = locked
# What git ignores in a folder that is about to be deleted.
# @arg count: i64
ignored-files = { $count ->
    [one] One ignored file goes with it, which Git has no copy of:
   *[other] { $count } ignored files and folders go with it, which Git has no copy of:
}
ignored-none = There are no ignored files in it.
ignored-looking = Looking for ignored files
ignored-unknown = Git couldn't say whether there are ignored files in it.

## Submodules.
module-add-title = Add submodule
module-path = Path inside parent
module-path-note = Where to clone the submodule, relative to the parent root.
module-branch = Track branch (optional)
module-branch-note = Leave blank to pin to the upstream HEAD at clone time.
module-force = Force (allow paths previously used)
module-add-busy = Adding the submodule
module-update-all = Update all submodules
module-update-one = Update submodule
# @arg name: []u8
module-update-all-body = Bring every submodule of '{ $name }' to the commit it records.
# @arg name: []u8
module-update-one-body = Bring '{ $name }' to the commit the repository records.
module-init = Initialize missing submodules
module-by-checkout = Checkout: reset to the recorded commit
module-update-note = Merge or rebase may stop on conflicts inside the submodule. Switch to it then: its Changes will offer Abort.
module-update-busy = Updating submodules
module-remove-title = Deinit submodule
# @arg name: []u8
module-remove-body = Deinit and remove submodule '{ $name }'?
module-remove-note = Its files go, and its removal is staged for your next commit.
module-remove-force = Deinit even if dirty
module-remove-terminal = A shell is still running here. Removing the submodule ends it.
module-remove-busy = Removing the submodule
# @arg count: i64
modules-head = Submodules ({ $count })
# @arg count: i64
modules-moved = { $count ->
    [one] One isn't at the commit recorded here
   *[other] { $count } aren't at the commits recorded here
}
modules-update = Update submodules
module-initialise = Initialize submodule
module-not-initialised = not initialized
module-conflicted = in conflict
module-out-of-date = not at the commit recorded

## Identity profiles.
profiles-title = Manage profiles
profiles-list = Profiles
profiles-add = Add profile
profiles-new = New Profile
profiles-delete = Delete profile
# @arg name: []u8
profiles-delete-body = Delete “{ $name }”?
profiles-delete-note = This profile will be permanently removed.
profile-name = Profile name
profile-name-hint = Work
# In an empty field: what could be in it.
# @arg example: []u8
profile-example = e.g. { $example }
# In an empty field: git's own setting is in effect.
profile-gits = Git default
profile-author = Commit author
profile-email = Commit email
profile-key = SSH key
profile-accounts = Accounts
profile-accounts-tip = Accounts used for HTTPS remotes.
# The list is empty.
account-none = Use Git’s default credentials.
# @arg name: []u8
# @arg host: []u8
account-on = { $name } on { $host }
# Beside an account of the profile's that isn't signed in any more.
account-out = Signed out
account-remove = Remove from profile
account-add = Add account…
account-other = Other server…
account-new = Add account
account-user = Username
account-bad-user = A username has no spaces, slashes or colons.
account-password = Git will ask for a password or token when needed.
# There is one account a server.
# @arg name: []u8
# @arg host: []u8
account-replaces = This replaces { $name } on { $host }.
# Another is the profile's now.
# @arg name: []u8
# @arg host: []u8
# @arg old: []u8
account-replaced = Now { $name } on { $host }, in place of { $old }.
account-sign-in = Sign in to GitHub…
# Beside what says that it is missing.
account-get-it = Get it…
account-get = Get Git Credential Manager…
account-no-manager = GitHub sign-in requires Git Credential Manager.
account-old-manager = Update Git Credential Manager to use GitHub accounts.
account-waiting = Finish signing in to GitHub in your browser.
account-leaving = Signing out…
# @arg name: []u8
account-signed-in = Signed in as { $name }.
account-again = That account was signed in already. Choose it from the list.
account-stopped = Sign-in cancelled.
account-refused = The sign-in was refused in the browser.
account-late = GitHub sign-in timed out.
account-sign-out = Sign out
account-sign-out-here = Sign out on this computer
# @arg name: []u8
# @arg host: []u8
account-sign-out-body = Sign out of { $name } on { $host }?
account-sign-out-note = Other applications using Git Credential Manager will lose access too.
profile-repos = Use automatically for
profile-host = Host
profile-owner = Owner
profile-whole = All repositories on this host
# In the place of an owner.
profile-every-repo = All repositories
profile-add-owner = Add owner…
profile-new-owner = Add owner
profile-has-owner = Already included in this profile.
# Of an owner that is one of the profile's accounts, and has a lock in the place of a cross.
# @arg name: []u8
# @arg host: []u8
profile-tied = Comes with the account { $name } on { $host }. Remove the account to remove it.
profile-for-none = Add an owner, or choose this profile in the status bar.
# @arg name: []u8
profile-no-name = A profile needs a name. Kept “{ $name }”.
profile-bad-host = Enter a host name without a protocol or path.
profile-bad-owner = Enter a username or organization name.
profile-saved = Saved.
profile-none = Create a profile to choose how you commit and connect to repositories.
# In the place of a profile, where a remote refused and none was used.
# @arg host: []u8
help-refused = Access to { $host } was refused.
help-choose = Choose account…
help-repo = Choose an account. A profile named after it will be created and pinned to this repository.
help-repo-pick = Or select an existing profile on the left to use it for this repository.
help-clone = Choose an account. A profile named after it will be created and used for this clone.
help-clone-pick = Or select an existing profile on the left to use it for this clone.
# @arg name: []u8
help-repo-done = Profile “{ $name }” pinned to this repository.
# @arg name: []u8
help-clone-done = Profile “{ $name }” selected for this clone.

## A repo's icon.
icon-title = Customize Icon
icon-choose = Choose image…
icon-replace = Replace image…
icon-color = Folder color
icon-default = Use default
icon-hue = Hue
icon-hex = Hex
icon-bad = Choose a valid PNG, JPEG, or ICO image no larger than 24 MB.
icon-bad-hex = Give a color as six hex digits, like #6195E8.
icon-not-kept = The icon couldn't be saved. Is the app's data folder writable?

## HEAD on no branch.
detached-at-risk = Your latest commits aren't on any branch.
detached-tip = Create a branch here so these commits aren't lost
# @arg name: []u8
detached-on-tip = This is the tip of '{ $name }'.
# @arg name: []u8
detached-switch = Switch to { $name }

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
settings-terminals = Terminal
settings-terminal-size = Font size
settings-terminal-size-note = Apart from the rest of the app.
settings-terminal-lines = Scrollback
settings-terminal-lines-note = Lines kept above the screen.
# @arg count: i64
settings-terminal-line-count = { $count ->
    [one] { $count } line
   *[other] { $count } lines
}
settings-terminal-shell = Shell
# In the field while it is blank.
settings-terminal-shell-own = Your system's shell
settings-terminal-shell-note = What new terminals run: a program, with its arguments after it.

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
# Before the branch's name, while it is being checked out.
branch-switching = switching to
branch-new = New branch…
branch-clean = Clean…
# @arg remote: []u8
# @arg branch: []u8
branch-forward = Fast-forward to '{ $remote }/{ $branch }'
branch-rename = Rename…
branch-delete = Delete…
branch-delete-remote = Delete remote branch…
# @arg source: []u8
# @arg target: []u8
branch-merge = Merge { $source } into { $target }…
# @arg source: []u8
# @arg target: []u8
branch-rebase = Rebase { $source } onto { $target }…
stash-apply = Apply
remote-add = Add remote…
# @arg name: []u8
remote-edit = Edit { $name }…
create-branch-title = Create branch
create-branch-name = Branch name
create-branch-start = Starting point
create-branch-start-hint = Branch, tag, or commit SHA. Leave blank for HEAD.
create-branch-checkout = Check out after create
create-branch-busy = Creating the branch
checkout-title = Checkout branch
# @arg remote: []u8
# @arg branch: []u8
checkout-body = Create a local branch from { $remote }/{ $branch }
checkout-name = Local branch name
checkout-track = Track this remote branch
checkout-busy = Checking out
rename-branch-title = Rename branch
rename-branch-name = New name
delete-branch-title = Delete branch
# @arg name: []u8
delete-branch-body = Delete local branch '{ $name }'?
delete-branch-force = Delete even if not merged
delete-branch-force-note = Unticked, it stays if no other branch or tag has all of its commits.
# @arg remote: []u8
# @arg branch: []u8
delete-branch-remote = Also delete '{ $branch }' on '{ $remote }'
delete-remote-title = Delete remote branch
# @arg remote: []u8
# @arg branch: []u8
delete-remote-body = Delete '{ $branch }' from remote '{ $remote }'?
delete-remote-note = It is deleted for everyone who uses the remote. Your local branches are not affected.
clean-title = Clean up branches
clean-body = Delete local branches you no longer need. Review the list below: deleting a branch can't be undone.
# @arg folder: []u8
clean-scope = Only branches under { $folder } are listed.
# @arg count: i64
clean-gone = Disconnected: upstream branch was deleted ({ $count })
# @arg count: i64
clean-never = Never pushed: no upstream set ({ $count })
clean-force = Delete even if not fully merged
clean-force-note = When off, branches with commits that no other branch or tag has are skipped instead of deleted.
# @arg count: i64
clean-count = { $count ->
    [one] One branch will be deleted
   *[other] { $count } branches will be deleted
}
clean-none = No branches selected.
move-title = Reset branch to revision
# @arg name: []u8
move-body = Reset '{ $name }' to the selected revision and check it out
# @arg name: []u8
move-note = '{ $name }' has these commits, which aren't in that revision. No other branch may have them:
move-busy = Resetting the branch

## Pull, push and remotes.
reconcile-title = Reconcile divergent branches
# @arg name: []u8
reconcile-body = '{ $name }' and its upstream have both moved on. Choose how to reconcile them, then pull.
reconcile-note = Merge or rebase may stop on conflicts: Changes will offer Abort. Fast-forward only refuses unless your branch hasn't moved.
strategy-merge = Merge
strategy-rebase = Rebase
strategy-forward = Fast-forward only
rejected-title = Push rejected
# @arg name: []u8
rejected-body = The upstream of '{ $name }' has commits you don't have yet: someone pushed since your last fetch. Pull them in, then push again.
rejected-note = Rebase replays your commits on top of theirs; merge adds a merge commit. Either may stop on conflicts: Changes will offer Abort, and you can push once they're resolved.
force-title = Force push?
# @arg name: []u8
# @arg ahead: i64
# @arg behind: i64
force-body = '{ $name }' has diverged from its upstream: { $ahead } ahead, { $behind } behind. A regular push will be rejected. A force push writes your history over the remote's.
force-list = Commits on the remote that would be overwritten:
force-note = It is refused if the remote's branch has moved since your last fetch.
publish-title = Publish branch
publish-body = First push: choose a remote and set the upstream.
publish-track = Track this remote branch (set upstream)
publish-none = (no remotes)
publish-no-remotes = The repository has no remote yet. Add one first: right-click Remote in Branches.
remote-add-title = Add Remote
remote-edit-title = Remote
remote-add-body = Add a new remote repository
remote-edit-body = Edit URL of the remote repository
remote-name = Remote
remote-busy = Saving

## Merge, rebase and reset.
merge-title = Merge branch
merge-source = Merge:
merge-target = Into:
merge-option = Merge option:
merge-default = Default: fast-forward if possible
merge-commit = Always create a merge commit
merge-forward = Fast-forward only, or fail
merge-squash = Squash: stage the changes for a new commit
merge-busy = Merging
button-merge = Merge
rebase-title = Rebase
rebase-body = Copy commits from one branch to another
rebase-source = Rebase:
rebase-target = On:
rebase-autostash = Stash and reapply local changes
rebase-busy = Rebasing
button-rebase = Rebase
# What a merge or a rebase would come to, asked before it is done.
preview-wait = Looking ahead
preview-merge-clean = Merge can be done without conflicts
preview-rebase-clean = Rebase can be done without conflicts
# @arg count: i64
preview-merge-conflicts = { $count ->
    [one] Merge will produce conflicts in one file
   *[other] Merge will produce conflicts in { $count } files
}
# @arg count: i64
preview-rebase-conflicts = { $count ->
    [one] Rebase will produce conflicts in one file
   *[other] Rebase will produce conflicts in { $count } files
}
preview-rebase-steps = The commits were looked at as one. Replayed one by one they can still meet others.
# @arg name: []u8
preview-merge-done = '{ $name }' has nothing new: there is nothing to merge
# @arg name: []u8
preview-rebase-done = It is on '{ $name }' already: there is nothing to rebase
preview-forward = No conflicts: the branch only moves forward
preview-not-forward = Both sides have new commits, so it can't be fast-forwarded
preview-unrelated = The two have no commit in common, and Git won't merge them
preview-unknown = This Git can't look ahead: that takes version 2.38
preview-failed = Git couldn't look ahead
# @arg name: []u8
commit-reset-branch = Reset { $name } to here
commit-reset-detached = Reset to this commit
commit-cherry-pick = Cherry-pick
commit-revert = Revert
reset-title = Reset to revision
# @arg name: []u8
reset-body = Move the '{ $name }' branch HEAD to the selected revision
reset-body-detached = Move HEAD to the selected revision
reset-to = Move to:
reset-mode = Reset type:
reset-soft = Soft: keep all changes, stage differences
reset-mixed = Mixed: keep all changes, unstage differences
reset-hard = Hard: discard all local changes
# What becomes of the changes there are now.
# @arg staged: i64
# @arg unstaged: i64
reset-soft-note = Staged now: { $staged }. Not staged: { $unstaged }. Both stay as they are, and what the commits left behind did is staged with them.
# @arg staged: i64
# @arg unstaged: i64
reset-mixed-note = Staged now: { $staged }. Not staged: { $unstaged }. All of them stay in the files, and nothing is staged any more.
# @arg staged: i64
# @arg unstaged: i64
reset-hard-note = Staged now: { $staged }. Not staged: { $unstaged }. All of them are lost, and can't be brought back. Files Git doesn't have stay.
reset-hard-none = There are no changes to lose. Files Git doesn't have stay.
# The heading of a list of commits.
reset-left = Commits this leaves behind:
reset-left-none = It leaves no commit behind.
reset-busy = Resetting

## Tags.
tag-title = Create tag
tag-at = Create tag at:
tag-name = Tag name
tag-push = Push to all remotes
tag-busy = Creating the tag
delete-tag-title = Delete tag
delete-tag-body = Delete tag from your repository
delete-tag-remotes = Delete tag from remote repositories

## Stashes.
stash-title = Stash changes
stash-keep = Keep staged changes in index
stash-needs-message = Give it a message, to know it by.
stash-busy = Stashing
drop-title = Drop the stash?
# @arg name: []u8
drop-applied = Applied: { $name }
drop-note = Drop this stash now? This can't be undone.
delete-stash-title = Delete stash?
delete-stash-note = This stash will be permanently deleted. This can't be undone.
rename-stash-title = Rename stash
rename-stash-label = Description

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
commit-create-branch = Create branch here…
commit-create-tag = Create Tag…
commit-delete-tag = Delete Tag…
commit-move-branch = Reset branch to here
commit-copy-hash = Copy hash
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
files-toggle = Toggle list / tree view
# Beside the sign of a file, whether it is or not.
files-staged = Staged
files-fold = Fold all files
files-unfold = Unfold all files
# Before the commit's whole hash.
commit-hash = Commit:
# Before its parents' hashes.
commit-parents = Parents:
commit-no-parents = (none)
commit-go-parent = Go to this commit

## Changes.
changes-none = Working tree clean
changes-none-hint = Changes you make will appear here.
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
# @arg count: i64
files-stash = { $count ->
    [one] Stash
   *[other] Stash { $count } Files
}
files-copy-full = Copy Full Path
files-copy-name = Copy File Name
# @arg count: i64
files-choose-mine = { $count ->
    [one] Choose Mine
   *[other] Choose Mine for { $count } Files
}
# @arg count: i64
files-choose-theirs = { $count ->
    [one] Choose Theirs
   *[other] Choose Theirs for { $count } Files
}
# @arg count: i64
files-mark-resolved = { $count ->
    [one] Mark as Resolved
   *[other] Mark { $count } as Resolved
}
files-open-folder = Open Containing Folder
files-open-terminal = Open in Terminal

## The commit box.
# @arg count: i64
# @arg total: i64
staged-some = { $total ->
    [one] { $count } of one file staged
   *[other] { $count } of { $total } files staged
}
staged-all = All files staged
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
operation-busy = Working…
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
diff-failed = Git couldn't read this diff
diff-preview = Toggle preview
diff-lfs = Git LFS
diff-find = Find
diff-blanks = Ignore whitespace
# Of the two modes in a file's header, in its tooltip.
diff-mode = The file's mode has changed
diff-stage-lines = Stage lines
diff-unstage-lines = Unstage lines
diff-discard-lines = Discard lines
diff-no-patch = This file can't be staged by hunk
part-taken-out = Its deletion is staged, and it is there all the same: stage or unstage the whole file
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

## A file in conflict.
conflict-mine = mine
conflict-theirs = theirs
conflict-stashed = the stash
# The side a revert brings back: the commit's parent.
# @arg commit: []u8
conflict-before = before { $commit }
conflict-added = added
conflict-deleted = deleted
conflict-modified = modified
# @arg number: i64
# @arg count: i64
conflict-number = Conflict { $number } of { $count }
# The same, once a side is taken.
# @arg number: i64
# @arg count: i64
# @arg name: []u8
conflict-taken = Conflict { $number } of { $count }: { $name }
# @arg name: []u8
conflict-take = Take { $name }
conflict-both = Take both
conflict-both-taken = both
conflict-undo = Undo
conflict-tangled = It can't be told where one side ends here. Take one side's whole file, or edit it.
# @arg name: []u8
conflict-choose = Choose { $name }
conflict-merge-both = Merge both
conflict-mark = Mark as resolved
conflict-previous = Previous conflict
conflict-next = Next conflict
conflict-editor = Merge in editor
# @arg count: i64
conflict-open = { $count ->
    [one] One conflict is open
   *[other] { $count } conflicts are open
}
conflict-decided = Every conflict has its lines
conflict-no-markers = There are no conflicts left in the file
conflict-whole = The whole file, without what the other side changed elsewhere
# @arg first: []u8
conflict-union = Both sides' lines in every conflict, { $first } first
conflict-removes = The file is deleted
conflict-pick-side = Pick a side
conflict-pick-any = Pick a side, or both
conflict-busy = Resolving
conflict-over = The conflict is over
conflict-changed-title = Nothing was written
conflict-changed = The file has changed since it was shown. It is read again: look at it once more.
conflict-large = This file is too long to show
# @arg mine: []u8
# @arg theirs: []u8
conflict-module = The submodule is at { $mine } or at { $theirs }
conflict-link = A link, to one place or the other


## The titles of the system's folder picker.
pick-open = Open a repository
pick-new = Where the new repository goes
pick-clone = Choose where to clone
pick-worktree = Select worktree location
pick-key = Choose SSH key
pick-icon = Choose a repository icon
# A folder or a page the system couldn't open.
failed-open = It couldn't be opened

## The app's own list and settings, on disk.
store-title = Your list and settings
store-left-out = Some entries were wrong and are left out. The file as it was is kept beside the new one, as store.json.old.
store-newer = They are from a later version of zultree. They are left as they are, and nothing you change now is kept.
store-unreadable = The file can't be read. It is left as it is, and nothing you change now is kept.
failed-keep = Your list and settings can't be written

## Terminals.
# The icon on a repository's row, which goes to the terminal.
repo-has-shell = Show terminal
# A terminal's tab before its program says its name.
terminal-name = Terminal
terminal-starting = Starting shell…
terminal-ended = The shell exited.
# @arg code: i64
terminal-ended-code = The shell exited with code { $code }.
terminal-no-folder = The folder isn't there anymore.
# @arg why: []u8
terminal-failed = The shell couldn't be started: { $why }
terminal-no-font = No monospace font was found
terminal-restart = Start New Session
terminal-copy = Copy
terminal-paste = Paste
terminal-select-all = Select All
terminal-page-up = Scroll up a page
terminal-page-down = Scroll down a page
terminal-line-up = Scroll up a line
terminal-line-down = Scroll down a line
terminal-top = Scroll to the top
terminal-bottom = Scroll to the bottom
terminal-close = Close terminal
terminal-leave = Leave the terminal
terminal-rename = Rename…
terminal-reset-name = Use automatic name
terminal-rename-title = Rename terminal
terminal-rename-label = Name
terminal-rename-note = Leave blank to follow whatever is running in it.
# Asked before shells that run are ended: by closing their tabs, or the app.
# @arg count: i64
terminal-end-title = { $count ->
    [one] Terminate the running session?
   *[other] Terminate { $count } running sessions?
}
# @arg count: i64
terminal-end-close = { $count ->
    [one] A shell is still running in this terminal. Closing the tab ends it, along with whatever it is in the middle of.
   *[other] Shells are still running in these terminals. Closing the tabs ends them, along with whatever they are in the middle of.
}
# @arg count: i64
terminal-end-quit = { $count ->
    [one] A shell is still running. Closing now ends it, along with whatever it is in the middle of.
   *[other] Shells are still running. Closing now ends them, along with whatever they are in the middle of.
}
terminal-end-go = Close and Terminate
terminal-end-stay = Keep Working
# @arg count: i64
paste-title = { $count ->
    [one] Paste one line?
   *[other] Paste { $count } lines?
}
paste-body = This shell has not asked for bracketed paste, so it will run every line as a command the moment it arrives.
# @arg line: []u8
paste-first = First line: { $line }
paste-run = Run Every Line
paste-flatten = Paste as One Line

## The Agents tab: Claude Code and Codex in the terminals.
agent-new = New agent
agent-program = Agent
agent-start-in = Start in
agent-start = Start
agent-new-here = New agent in this folder
agent-only-needing = Show only agents that need you
agent-none = No agents are running
agent-none-hint = Start one with the button above, or run claude or codex in a terminal.
agent-none-needing = No agent needs you
# How an agent is.
agent-needs = Needs you
agent-working = Working
agent-finished = Finished
agent-failed = Failed
agent-idle = Idle
agent-left = Not running
# What it waits for, where it doesn't say it itself.
agent-asks-permission = Waiting for your permission
agent-asks-question = Has a question for you
agent-asks-sign-in = Needs you to sign in
agent-waits = Waiting for a prompt
# It works in another worktree than the one it was started in.
# @arg place: []u8
agent-elsewhere = Started in { $place }, editing here
# One that ran when the app was closed last: under its name, and in its menu.
agent-resume = Click to resume
agent-resume-item = Resume
agent-forget = Remove from list
agent-show-changes = Show its changes
# In the menu of a repo or a worktree.
agent-folder-changes = Show changes
# The system's notification.
# @arg name: []u8
agent-alert = { $name } needs you
# In the status bar.
# @arg count: i64
agent-count-needing = { $count ->
    [one] 1 agent needs you
   *[other] { $count } agents need you
}

## The Todo tab: what is to be done in a repo.
todo-new = Add a todo
todo-add = Add
todo-none = Nothing to do
todo-none-hint = Write one above and press Enter.
todo-done = Mark as done
todo-not-done = Mark as not done
todo-edit = Edit
todo-up = Move up
todo-down = Move down
todo-delete = Delete
todo-clear = Clear done
# @arg count: i64
todo-done-count = Done ({ $count })

## The Files tab: the working tree as it is on disk, its menu and its dialogs.
disk-show-ignored = Show ignored and hidden files
disk-none-found = No results
disk-close-finder = Close find
disk-open = Open
disk-open-outside = Open in default app
disk-show-outside = Reveal in file manager
disk-copy-relative = Copy relative path
disk-new-file = New file…
disk-new-folder = New folder…
disk-new-file-title = New file
disk-new-folder-title = New folder
disk-name = Name
# @arg path: []u8
disk-name-note = Created in { $path }. A name with / in it makes the folders above it too.
disk-name-sign = A name cannot contain : * ? " < > | \ or a line break.
disk-name-step = A name cannot step out of the folder with . or ..
disk-name-rooted = Type a name, not a full path.
disk-name-taken = There is already something with that name here.
disk-making = Creating…
disk-trash-file-title = Move file to the trash?
disk-trash-folder-title = Move folder to the trash?
# @arg name: []u8
disk-trash-file = "{ $name }" is moved to the trash, and you can put it back from there.
# @arg name: []u8
disk-trash-folder = "{ $name }" and everything inside it are moved to the trash, and you can put them back from there.
disk-trash-go = Move to Trash
disk-trashing = Moving to the trash…

## A file in a tab of its own.
disk-empty = This file is empty.
disk-binary = This file is binary, so there is nothing to read here.
disk-large = This file is too large to show.
disk-missing = This file is no longer on disk.
disk-unreadable = This file could not be read.
