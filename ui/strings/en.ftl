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
