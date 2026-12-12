### Tasks' words (ui/samples/tasks): the build makes strings.ctx of this file and its
### translations (l10n/build/generate.ctx says how).

-app = Tasks

# The window's title.
window-title = { -app }

## The tasks a new list starts with.
seed-plants = Water the plants
seed-budget = Reply to Ada about the budget
seed-dentist = Book the dentist for Tuesday
# 抹茶 is matcha, in Japanese: the fallback face draws it.
seed-matcha = Order 抹茶 (matcha) for the office
seed-backup = Back up the laptop

## The menu bar.
menu-file = File
menu-new-task = New task
# Clears the completed tasks, how many there are.
# @arg count: i64
menu-clear-done = Clear { $count } completed
menu-quit = Quit
menu-edit = Edit
menu-undo-delete = Undo delete
menu-cut = Cut
menu-copy = Copy
menu-paste = Paste
    .tooltip = Each line a task
menu-preferences = Preferences...
menu-view = View
menu-hide-done = Hide completed
menu-dark-theme = Dark theme
menu-zoom-in = Zoom in
menu-zoom-out = Zoom out
menu-actual-size = Actual size
menu-help = Help
menu-about = About { -app }

## What acts on the selected task: the Edit menu and a task's own menu.
menu-mark-done = Mark done
menu-mark-not-done = Mark not done
menu-rename = Rename...
menu-move-up = Move up
menu-move-down = Move down
menu-delete = Delete

## The list.
header-title = { -app }
# How many tasks are done, of how many.
# @arg done: i64
# @arg count: i64
header-done = { $done } of { $count } done
entry-hint = What needs doing?
entry-tooltip = Enter adds it
entry-add = Add
empty-nothing = Nothing to do.
empty-type = Type a task above and press Enter.
empty-all-done = Every task is done.
empty-show-again = View > Hide completed shows them again.
task-done-tooltip = Done
task-delete-tooltip = Delete this task

## The status bar: what was done last, the zoom, and the counts.
status-pasted = Pasted { $count ->
    [one] { $count } task
   *[other] { $count } tasks
}
# @arg percent: i64
status-zoom = Zoom { $percent } %
# @arg done: i64
status-counts = { $count ->
    [one] { $count } task
   *[other] { $count } tasks
}, { $done } done
note-ready = Enter adds a task. In the list: Space marks it done, Delete deletes it, Enter renames it.
note-added = Added a task.
note-deleted = Deleted a task. Ctrl+Z brings it back.
note-restored = Brought the task back.
note-copied = Copied the task to the clipboard.
note-pasted = Pasted tasks.
note-nothing-pasted = The clipboard held no text to make a task of.
note-renamed = Renamed the task.
note-moved = Moved the task.
note-cleared = Cleared the completed tasks.
note-full = The list is full.

## The dialogs.
rename-title = Rename task
rename-hint = The task
button-cancel = Cancel
button-save = Save
button-close = Close
button-ok = OK
prefs-title = Preferences
prefs-theme = Theme
prefs-dark = Dark
prefs-light = Light
prefs-zoom = Zoom
    .tooltip = On top of the display's own scale
# A zoom, in percent.
# @arg percent: i64
prefs-zoom-percent = { $percent } %
prefs-hide-done = Hide completed tasks
about-title = About { -app }
about-what = A to-do list written on ui, an immediate-mode interface library in ctxlang.
about-how = It draws with OpenGL through SDL, and only when something happens.
