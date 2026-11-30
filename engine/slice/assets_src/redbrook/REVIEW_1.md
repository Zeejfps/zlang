# Review 1: Redbrook (art director)

Both buildings are **approved** and in the game (their records moved to `content/defs/art_*.rec` and `engine/trials/asset_check/assets.rec`; `records.rec` here is a pointer). The kit look works: red board and batten, white trim, fieldstone footing, the barn's shingle rows and big Z-braced doors are exactly right. **Do not change `redbrook_barn`** (it must rebuild byte-identical) **or the house's footprint, walls, door, windows, bench and firewood.**

One polish round on `redbrook_house`, the roof and chimney only:
1. **The thatch reads as a thin flat sheet**, not thatch. Thatch is thick and soft: make the roof's edge show 0.28 to 0.32 m of thickness all round (STYLE.md, Redbrook), with a **rounded roll at the eaves** (the bottom edge a fat rounded lip, not a sharp board edge) and a rounded roll along each gable verge. Break the slope into 3 or 4 overlapping courses (each a step of 3 to 4 cm, its lower edge wavy by 3 to 5 cm), darker toward the eaves as briefed; keep the ridge roll.
2. **The chimney reads as regular bricks.** Make it fieldstone: `stone` (the fieldstone detail does the stones) with a few big `stone_plain` corner stones jutting 2 to 3 cm, the top a `stone_plain` cap slab overhanging 5 cm; slightly tapered (0.80 m at the base to 0.70 m at the top).
3. Budget stays under 30 000. Keep the collision boxes valid: if the roof's bounds grow by more than 2 cm, say so in your report with the new numbers (do not edit content records).
- Check: `bash engine/slice/assets_src/build_assets.sh --check engine/slice/assets_src/redbrook` must end `CHECK OK redbrook`, and `redbrook_barn.glb` must be byte-identical to `engine/slice/content/models/redbrook_barn.glb` (`cmp`).
