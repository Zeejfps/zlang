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
