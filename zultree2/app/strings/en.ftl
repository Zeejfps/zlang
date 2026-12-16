### zultree2's words (the desktop app): the build makes strings.ctx of this file and its
### translations (l10n/build/generate.ctx says how).

# The main window's title: the program's name.
window-title = zultree2

## The menus.
menu-file = File
menu-view = View
menu-quit = Quit
menu-add-repo = Add repo…

## The panels' tabs.
tab-units = Units
tab-changes = Changes

## Units: the repos and their units.
units-filter = Filter units
# The two groups: repos with activity in the last 7 days, and every repo.
units-recent = Recent
units-all = All
# Recent with no repo active in the last 7 days.
units-recent-none = Nothing in the last 7 days
units-no-repos = No repos yet
# A repo with no unit.
units-no-units = No units yet
units-no-match = No unit matches
# The row in place of the done children a unit's switch (or a repo's) leaves out, and its tooltip:
# a click shows them again.
# @arg count: i64
units-done-hidden = { $count } done hidden
units-done-hidden-tip = Show them again
# A repo's count of open units, in its row's tooltip.
# @arg count: i64
units-open-count = { $count ->
    [one] one open unit
   *[other] { $count } open units
}
# A parent's children done of all of them, in its row ("2/4").
# @arg done: i64
# @arg count: i64
unit-children-done = { $done }/{ $count }
# After a unit's branch on its row: how many files its worktree changed against its base, as the
# Changes tab last listed them.
# @arg count: i64
unit-changed-files = · { $count ->
    [one] { $count } file
   *[other] { $count } files
}
# The foot's button, and a repo row's + and its tooltip.
units-add-repo = Add repo…
# @arg name: []u8
units-new-unit-tip = New unit in { $name }
# A repo's context menu.
repo-menu-new-unit = New unit…
repo-menu-rename = Rename…
# A check item: the repo's done units at the top left out.
repo-menu-hide-done = Hide done units
repo-menu-remove = Remove…
# A unit's menu: its row's context menu, and its tab's "…".
unit-menu-new-child = New child unit…
unit-menu-rename = Rename…
unit-menu-delete = Delete…
# A check item in a unit's row's context menu: its done children left out.
unit-menu-hide-done = Hide done children
# A unit's title shown when it has none.
unit-untitled = Untitled

## The unit group with no tab.
group-no-unit = No unit open
group-no-unit-hint = Pick a unit in Units

## A unit's tab.
unit-done = Done
unit-open = Open
unit-description = Description
unit-description-hint = What the work is…
unit-mark-done = Mark done
unit-mark-open = Mark open
# The tab's "…" button's tooltip.
unit-more = More
unit-edit-base = Change the base branch
unit-children = Children
# @arg done: i64
# @arg count: i64
unit-children-count = { $done } of { $count } done
unit-no-children = No child units
# The switch beside Children, and its tooltip.
unit-hide-done = Hide done
unit-hide-done-tip = Leave out the children that are done
unit-new-child = New child unit…
# The unit is no longer in the store.
unit-gone = This unit was deleted
# The unit's branch and worktree: its line's label, the buttons beside its folder, and what
# shows when it has none (an open unit offers to make one).
unit-worktree = Worktree
unit-open-folder = Open folder
unit-open-terminal = Open terminal
unit-no-worktree = No worktree
unit-make-worktree = Make worktree…
# A done unit's branch, which stays when its worktree is removed.
# @arg branch: []u8
unit-branch-kept = Its branch { $branch } stays.

## The dialogs' buttons.
button-cancel = Cancel
button-add = Add
button-create = Create
button-save = Save
button-delete = Delete
button-remove = Remove
button-make = Make
button-remove-anyway = Remove anyway
button-delete-anyway = Delete anyway
button-forget = Forget it

## git's work, in a dialog's status line.
work-working = Working…
# What git said when it failed.
# @arg said: []u8
work-git-said = git: { $said }
work-no-git = git was not found. Install it, or put it on PATH, and try again.
# After a store's error, when git's new worktree and branch were removed again.
work-taken-back = The branch and the worktree git made were removed again
# A unit's folder that git lists as no worktree of the repo on the unit's branch.
# @arg path: []u8
work-not-worktree = { $path } is not this unit's worktree (or it is on another branch): nothing was removed. Forget it to drop the folder from the unit and keep its files.

## Add repo.
add-repo-title = Add a repo
add-repo-folder = Folder
add-repo-folder-hint = C:/src/my-repo, /home/me/my-repo…
add-repo-browse = Browse…
add-repo-browse-title = Choose the repo's folder
add-repo-name = Name
add-repo-text = A repo is a folder git keeps, with a .git in it. Its name is the folder's unless you type another.
add-repo-not-absolute = Give the folder's whole path, from its drive or from /.
# @arg path: []u8
add-repo-not-found = There is no folder at { $path }.
# @arg path: []u8
add-repo-not-folder = { $path } is a file, not a folder.
# @arg path: []u8
add-repo-not-git = { $path } is not a git repo: it has no .git.
# @arg name: []u8
add-repo-there = That folder is added already, as { $name }.
add-repo-no-name = A repo needs a name.
# @arg name: []u8
# @arg path: []u8
add-repo-ready = Adds { $name }, the repo at { $path }.

## New unit.
new-unit-title = New unit
new-child-title = New child unit
new-unit-name = Title
new-unit-name-hint = What the work is, in a few words
new-unit-base = Base branch
# @arg repo: []u8
new-unit-repo-text = A unit of { $repo }. Its work starts from the base branch.
# @arg parent: []u8
new-unit-child-text = A child of “{ $parent }”. Its work starts from the base branch.
new-unit-no-title = A unit needs a title.
new-unit-no-base = A unit needs a base branch.
# The branch and the folder a new unit (or Make worktree) makes, each a label and its value.
new-unit-branch = Branch
new-unit-folder = Folder

## Make worktree, for a unit that has none.
make-worktree-title = Make worktree
# @arg branch: []u8
# @arg base: []u8
make-worktree-new = Makes the branch { $branch } from { $base }, and its worktree.
# @arg branch: []u8
make-worktree-existing = Makes a worktree on the unit's branch { $branch }, which is there.

## Mark done, for a unit with a worktree.
mark-done-title = Mark done
# @arg title: []u8
# @arg branch: []u8
mark-done-text = Marking “{ $title }” done removes its worktree. Its branch { $branch } stays.
# The worktree has changes not committed: the question.
# @arg count: i64
mark-done-changes = { $count ->
    [one] One file in the worktree has changes not committed. Remove it anyway? They are lost.
   *[other] { $count } files in the worktree have changes not committed. Remove it anyway? They are lost.
}

## Rename, and a unit's base branch.
rename-unit-title = Rename unit
rename-unit-label = Title
rename-unit-hint = The title the unit is listed by.
rename-unit-empty = A unit needs a title.
rename-repo-title = Rename repo
rename-repo-label = Name
rename-repo-hint = The name the repo is listed by. Its folder stays as it is.
rename-repo-empty = A repo needs a name.
base-title = Change the base branch
base-label = Base branch
base-hint = The branch the unit's work starts from and is compared with.
base-empty = A unit needs a base branch.

## Delete a unit, remove a repo.
delete-unit-title = Delete unit
# @arg title: []u8
# @arg count: i64
delete-unit-text = { $count ->
    [0] Delete “{ $title }”? This can't be undone.
    [one] Delete “{ $title }” and the unit under it? This can't be undone.
   *[other] Delete “{ $title }” and the { $count } units under it? This can't be undone.
}
# After delete-unit-text, when the units deleted have worktrees.
# @arg count: i64
delete-unit-worktrees = { $count ->
    [one] Its worktree is removed too; its branch stays.
   *[other] Their { $count } worktrees are removed too; their branches stay.
}
# The worktrees have changes not committed: the question.
# @arg count: i64
delete-unit-changes = { $count ->
    [one] One file in its worktrees has changes not committed. Delete anyway? They are lost.
   *[other] { $count } files in its worktrees have changes not committed. Delete anyway? They are lost.
}
remove-repo-title = Remove repo
# @arg name: []u8
# @arg count: i64
remove-repo-text = { $count ->
    [0] Remove { $name } from zultree? Its folder and files are not touched.
    [one] Remove { $name } and its unit from zultree? Its folder and files are not touched.
   *[other] Remove { $name } and its { $count } units from zultree? Its folder and files are not touched.
}

## What went wrong, in the bar under the menus.
problem-store = Couldn't save the units
problem-settings = Couldn't save the settings
problem-git-busy = git is still working on another unit: try again when it is done
problem-open-folder = Couldn't open the folder
problem-open-terminal = Couldn't open a terminal
problem-dismiss = Dismiss

## Changes: the followed unit's worktree against its base.
changes-no-unit = No unit open
changes-no-worktree = No worktree
# What the files are against: the unit's base branch.
# @arg base: []u8
changes-against = Against { $base }
# @arg base: []u8
changes-none = No changes against { $base }
# @arg count: i64
changes-count = { $count ->
    [one] { $count } file
   *[other] { $count } files
}
changes-refresh-tip = List the changes again
changes-view-list-tip = The files as a list, each with its folder
changes-view-tree-tip = The files as a tree of their folders
changes-pick-file = Pick a file above.
changes-diff-reading = Reading the diff…
changes-added = A new file.
changes-deleted = The file was deleted.
changes-binary = A binary file: there are no lines to show.
changes-no-lines = No lines changed.
# A list or a diff refused: the unit's folder is no worktree of its repo on its branch.
changes-not-worktree = This folder isn't this unit's worktree (git lists none there on its branch), so nothing of it is shown.
# After a file's name, for a file git does not keep (yet); and in its diff's head.
changes-untracked = untracked
changes-untracked-note = A new file git does not keep yet.
