# Friction: UI art (topic `ui_art`)

Entries: **Area** · what happened · workaround · suggested real fix.

## U1. No HUD-free screenshots to preview on
- **Area:** tooling.
- **What happened:** the previews must sit on the game's screenshots, but every before-shot carries the old HUD, and a translucent new panel lets old text show through it. Shots 02 to 05 share one camera, so their HUD rectangles could fill each other. The location line is in every shot, and the start shot (01) has no partner.
- **Workaround:** `preview.py` builds a clean plate from 02 to 05, each filling the others' HUD rectangles. What none of them shows clean is filled by mirroring the rows above and below. In the valley preview (01) the old toast's band is reconstructed that way and shows mirrored hills beside the new toast: that strip is not the art's fault.
- **Suggested real fix:** a shell switch that hides the HUD (`--no-hud`) for the comparison shots, so every shot can be taken twice, with and without the HUD.

## U2. Pillow's resize is not the GPU's sampler
- **Area:** tooling.
- **What happened:** `Image.resize(BILINEAR)` widens its filter when it shrinks, so a 9-slice minified to 1080 would look softer and cleaner in a preview than on the GPU (plain linear filtering, no mips).
- **Workaround:** `preview.py` samples each piece itself: linear filtering at pixel centres, read from the whole picture across the cuts and clamped at its edge, in straight alpha, as `ui::draw::add_nine` and the shaders do.
- **Suggested real fix:** none; every preview tool of UI art keeps the GPU's sampling.
