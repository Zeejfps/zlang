# Review 1: wagon (art director)

**Approved and in the game** (records in `content/defs/art_*.rec`, `engine/trials/asset_check/assets.rec`; `records.rec` here is a pointer). One small polish round on the canvas only; nothing else changes (wheels, bed, bench, tongue, keg, load, nodes, socket, bounds and collision stay as they are).

1. **The hoops don't show on the outside**, so the cover reads as one smooth tube. Where each of the four hoops runs under the canvas, raise the canvas into a soft rib (2 to 3 cm proud, 8 to 10 cm wide, rounded), and between ribs let the canvas sag 4 to 6 cm as briefed, so from the side the top edge is a gentle scallop and from 3/4 the ribs catch the light.
2. **The sunlit canvas is at the top of the value range** (it reads near-white in the game's sun). Bring the linen down a step: base (0.72, 0.65, 0.50), the patch (0.62, 0.55, 0.42), weathering a little darker toward the bottom edge (STYLE.md: darker bases).
- Bounds may grow by the ribs' 2 to 3 cm at most; report the new `size` if any axis changes by more than 2 cm (do not edit content records). Budget stays under 8 000.
- Check: `bash engine/slice/assets_src/build_assets.sh --check engine/slice/assets_src/wagon` must end `CHECK OK wagon`.
