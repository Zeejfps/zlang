# Friction: 9-slice pictures in ui/ (UI transition step 2)

Entry form: **Area** · what happened · workaround · suggested real fix.

## 1. A bulk drop count can make a later `+ 1` panic
- **Area:** ui library (draw list).
- **What happened:** `ui::draw::add_*` count a dropped shape with `list.dropped = list.dropped + 1`, which panics at `u32` max. A tiled nine that does not fit counts every tile it could not add in one sum (it must not loop over 10^16 tiles to count them), so a huge count followed by any later drop could reach the panic.
- **Workaround:** `add_nine` holds its contribution so `dropped` never passes 2^31 - 1 (`ui::hold_drops`), leaving room for the `+ 1`s. `draw.ctx` was not touched (another branch changes its text calls).
- **Suggested real fix:** every drop count in `ui/core/draw.ctx` goes through `ui::add_count` (saturating), as emit's `put_shape` already does.

## 2. The gallery's signature is pinned by a tool outside ui/
- **Area:** repository layout.
- **What happened:** the frames page needs a picture that the program makes on its backend, the natural place being `gallery::make_gallery{ picture, frame }`. But `kotor/tools/uispike` calls `make_gallery{ picture }`, and this work may not edit `kotor/`.
- **Workaround:** the page's picture is a field the program assigns (`g.frames.frame = frame`); with none, the page shows a note.
- **Suggested real fix:** `make_gallery` takes a `gallery::Pictures` struct with defaults, so a new page's picture is a new field and callers ending in `..` keep compiling.

## 3. An element carries its nine by value
- **Area:** ui library (tree).
- **What happened:** `Box.nine` reaches emit through `tree::Element`, which grows by a `?NinePixels` (about 90 bytes) for every element, framed or not; the layout and emit copy elements by value.
- **Workaround:** none needed at the gallery's sizes (55 elements) and the HUD's; measured nothing.
- **Suggested real fix:** if element size shows in a profile, a per-frame table of decorations indexed from the element (`nine: u32`), filled by `make_element`.

## 4. A script cannot hover a widget by its path
- **Area:** ui test scripts.
- **What happened:** to see the framed button's hover frame in demo_gl, a script needs the pointer over a node; `move` takes pixels only, and `click PATH` leaves the pointer there as a side effect.
- **Workaround:** `click Framed` twice, then the shot shows it hovered.
- **Suggested real fix:** `hover PATH` in `ui/test/script.ctx` (move to the node's centre, a frame).
