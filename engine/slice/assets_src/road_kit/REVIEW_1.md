# Review 1: road kit (art director)

- **Approved, do not change:** `signpost`, `cairn` (records moved to `content/defs/art_*.rec` and `engine/trials/asset_check/assets.rec`; `records.rec` here keeps only `waystone`'s). They must rebuild byte-identical (`cmp` against `engine/slice/content/models/<name>.glb`).
- **`waystone`: sent back.** It reads as a made thing: two boxes stacked on a narrow neck, like a tombstone or a robot, not a raised stone. Notes:
  1. **One stone, not two blocks.** A single tall monolith from ground to top: start from `lib.faceted_rock` (as `../rocks.py`'s rock_c does) stretched to 2.6 m, then cut by 6 to 8 planes so the front (+X) and back are two broad, slightly convex facets and the sides narrower; the outline tapers gently and irregularly toward a rounded, slanted top. No straight vertical edges longer than 0.6 m; no right angles.
  2. **The band is carved into the stone**, not a waist between blocks: a shallow recess 3 to 4 cm deep and 25 cm high around the stone at 1.6 m, following the stone's surface; the silhouette must not pinch there by more than 4 cm.
  3. Keep the ring-and-cross mark (good), but lower it to 1.1 to 1.3 m (eye level of a person reading it) below the band.
  4. Colour: `rock_warm` with lichen patches (a muted grey-green (0.45, 0.47, 0.38), irregular, up-facing and on the weather side) rather than flat bright moss; packing stones half-buried at the foot as now.
  5. Footprint 0.9 m wide (y) × 0.55 m deep (x) as briefed (now 1.04 × 0.87): keep the `size` and the collision box matching the model.
- Check: `bash engine/slice/assets_src/build_assets.sh --check engine/slice/assets_src/road_kit` must end `CHECK OK road_kit`.
