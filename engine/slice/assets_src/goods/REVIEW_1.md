# Review 1: goods (art director)

- **Approved, do not change:** `chest`, `crate_bundle`, `sack_a`. Their records have moved to `content/defs/art_*.rec` and `engine/trials/asset_check/assets.rec`; `records.rec` here keeps only `sack_pile`'s. Leave `chest`, `crate_bundle` and `sack_a` geometry as it is (your script may keep building them).
- **`sack_pile`: sent back.** Notes:
  1. The sacks read as eggs or gourds, not filled sacks. A grain sack lying down is a **pillow**: a flattened rounded box, about 0.62 × 0.40 × 0.26 m lying, its long sides slightly bulging, its corners pinched into small "ears", its tied neck at one end. Make the lying sacks that shape; flatten each where it rests on the ground or on another sack (a contact flat, not an egg touching at a point).
  2. The heap is loose: the right-hand sack lies apart. Make it one heap: three lying side by side touching along their long sides, two on top nestled into the grooves between them (sunk 4 to 6 cm into the hollow), one of the top ones turned 20 to 30 degrees. Footprint about 1.3 × 1.0 m, height 0.6 to 0.7 m.
  3. The sewn patch on the brown sack stands off the surface as a flat plane with stick-like stitches. A patch is a thin panel following the sack's curve, 0.5 to 1 cm proud everywhere, its edge stitches as small bumps on the patch, or no stitches. Same fix is welcome on `sack_a`'s patch only if you can do it without changing its size (optional).
  4. Keep the brown hessian sack and the tone spread; keep it under 4 000 triangles.
- Check: `bash engine/slice/assets_src/build_assets.sh --check engine/slice/assets_src/goods` must end `CHECK OK goods`; update `sack_pile`'s collision and asset `size` in `records.rec` to the new bounds.
