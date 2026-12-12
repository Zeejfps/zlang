### The windows sample's words (ui/samples/windows): the build makes strings.ctx of this file and
### its translations (l10n/build/generate.ctx says how).

# The windows' titles.
main-title = Windows: the main window
second-title = Windows: the second window
tools-title = Tools

## The two lists of cards.
main-heading = Cards in the main window
second-heading = Cards in the second window
# How many cards a list has.
# @arg count: i64
card-count = { $count ->
    [one] One card
   *[other] { $count } cards
}
hint = Drag a card into the other window. Let it go anywhere else and it stays where it was.
# Over the list a dragged card would go to.
drop-here = Let go to move it here
second-window = The second window
tools-window = The tools window
translucent = A translucent preview
# This window's zoom on its monitor's scale (--scale, times --second-zoom for the second window), in per cent.
# @arg percent: i64
zoom = Zoom { $percent } %

## The cards.
card-red = Red
card-green = Green
card-blue = Blue
card-amber = Amber
card-violet = Violet
card-teal = Teal

## The tools window, which the main window owns.
tools-text = Owned by the main window: always above it, and never in its way.
tools-press = Press
# @arg count: i64
tools-pressed = { $count ->
    [one] Pressed once
   *[other] Pressed { $count } times
}

## Floating dock windows (--dock, dock.ctx).
dock-main-title = Windows: docking
dock-float-title = Windows: a floating window
# A group kept when its last tab has gone.
dock-empty = Nothing open here: drag a tab in.
dock-hint = Drag a tab out of every window to open it in a window of its own, or into another window. Drag a floating window by its title bar over the main one to dock its tabs; close it to send them back.
# A button whose count goes with its tab into any window.
# @arg count: i64
dock-pressed = { $count ->
    [0] Press me
    [one] Pressed once
   *[other] Pressed { $count } times
}
dock-reset = Put every tab back
tab-files = Files
tab-search = Search
tab-outline = Outline
tab-output = Output
tab-problems = Problems
