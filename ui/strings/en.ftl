### ui's own words: what the stock widgets write. ui/core/strings.ctx is made from this file and
### its translations, and checked in:
###   kotor/tools/ctxc run l10n/tools/strings -- ui/strings ui/core/strings.ctx ui::tr

## The modifier keys, as a shortcut names them.
-ctrl = Ctrl
-alt = Alt
-shift = Shift

## The keys whose names are words, as a menu writes them in a shortcut (`Ctrl+Enter`). A letter,
## a digit, a function key and a mark are written as they are.
key-tab = Tab
key-enter = Enter
# The Escape key.
key-escape = Esc
key-backspace = Backspace
# The Delete key.
key-delete = Del
key-left = Left
key-right = Right
key-up = Up
key-down = Down
key-home = Home
key-end = End
key-page-up = Page Up
key-page-down = Page Down
key-space = Space
# The context menu key.
key-menu = Menu
# The Insert key.
key-insert = Ins
# The Alt key pressed alone.
key-alt = Alt

## A shortcut with its modifiers, as a menu writes it beside its item: the key's name after the
## modifiers'.
shortcut-ctrl = { -ctrl }+{ $key }
shortcut-alt = { -alt }+{ $key }
shortcut-shift = { -shift }+{ $key }
shortcut-ctrl-alt = { -ctrl }+{ -alt }+{ $key }
shortcut-ctrl-shift = { -ctrl }+{ -shift }+{ $key }
shortcut-alt-shift = { -alt }+{ -shift }+{ $key }
shortcut-ctrl-alt-shift = { -ctrl }+{ -alt }+{ -shift }+{ $key }

## A colour edit's channels, a letter each beside its slider.
color-red = R
color-green = G
color-blue = B
# Alpha: how opaque the colour is.
color-alpha = A

## The dock (ui/widgets/dock.ctx). A tab's menu, opened by a right click on the tab.
dock-close = Close
dock-close-others = Close others in this group
dock-close-right = Close tabs to the right
dock-split-right = Split right
dock-split-down = Split down
# The tab into a window of its own (a floating window), near where it is.
dock-open-window = Open in a new window
# In a floating window: the tab back to where it was last docked in the main window.
dock-back = Dock back
## A group's menu, opened by the button at its strip's end.
dock-close-all = Close every tab in this group
## The tips of the buttons at a strip's end.
# The button that lists the tabs the strip has no room for.
dock-all-tabs = All tabs
dock-group-menu = Group menu
## A drop's preview while a tab is dragged over a dock: what letting it go there does.
# Into a group, among its tabs.
dock-drop-tab = Release to add as tab
# Beside a group, which splits in two, the tab taking that side of it.
dock-drop-split-left = Release to split left
dock-drop-split-up = Release to split up
dock-drop-split-right = Release to split right
dock-drop-split-down = Release to split down
# Along a whole side of the dock, in a group of its own.
dock-drop-edge-left = Release to dock at the left edge
dock-drop-edge-top = Release to dock at the top edge
dock-drop-edge-right = Release to dock at the right edge
dock-drop-edge-bottom = Release to dock at the bottom edge

## A selection's context menu (ui/widgets/selection.ctx), opened by a right click on selectable
## text.
# The selected text to the clipboard.
select-copy = Copy
# Every text of the transcript, the list or the page selected.
select-all = Select all

## The multi-line editor's context menu (ui/widgets/editor.ctx), opened by a right click on it or
## the Menu key.
# Takes the last change back.
edit-undo = Undo
# Makes the change taken back again.
edit-redo = Redo
# The selected text to the clipboard, and out of the text.
edit-cut = Cut
# The selected text to the clipboard.
edit-copy = Copy
# The clipboard's text in place of the selection.
edit-paste = Paste
# The selected text out of the text.
edit-delete = Delete
# All of the editor's text selected.
edit-select-all = Select all

## Markdown (ui/markdown/show.ctx): a code block's button that copies its code.
# The tooltip of the button.
markdown-copy-code = Copy code
# The tooltip for a moment after it copied.
markdown-copied = Copied

# A picture's view over the window (ui/picture, plan section 12.16): its close button's tooltip.
picture-close = Close the picture (Esc)
