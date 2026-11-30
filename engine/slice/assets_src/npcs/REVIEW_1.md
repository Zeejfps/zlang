# Review 1: the NPCs (art director)

Strong work: the skeleton, the weights and the walk read cleanly; the faces match Mara's style. I ran the rig check for you (your sandbox can't write `ctxlang/build`): `asset_check` on the three GLBs: three `PASS rig` lines, 0 errors. You do not need to run asset_check; I do.

- **`npc_villager`, `npc_trader`: approved**, copied to `engine/slice/content/rigs/`. Do not change them: they must rebuild byte-identical (or at least geometry-identical) to `content/rigs/npc_villager.glb` and `npc_trader.glb`.
- **`npc_guard`: sent back.** In silhouette at 20 m he reads as a villager in a green shirt and a bowler hat, not a guard. Notes:
  1. **Gambeson:** a padded coat to mid-thigh (hem at about 0.62 m), flaring 4 to 6 cm off the body below the belt, split at the front and back so the legs walk; vertical quilting ridges every 7 to 9 cm (geometry: each ridge 1.5 cm proud, smooth), a high padded collar. Dull green as briefed (0.30, 0.36, 0.25). Skin the skirt to `pelvis` and the thighs as you did the trader's coat.
  2. **Kettle hat:** `iron`, a rounded crown and a **wide flat brim sloping down** (brim 0.42 to 0.46 m across, 6 to 10 degrees down all round), a riveted band; it must not read as a felt hat: no hat band in cloth, the iron colour (0.30, 0.29, 0.28) with lighter worn rim.
  3. **Sword:** a scabbard 0.75 m long, 6 cm wide, hanging from the belt on the left hip angled 15 to 20 degrees back, with a crossguard hilt (`iron`, a 16 cm guard) at the belt: visible in the side and 3/4 views. Weight it to `pelvis` with a little `thigh_l` as briefed.
  4. **Shoulders:** padded shoulder rolls (4 cm) so the figure is broader than the villager's at the shoulders.
  5. Leather bracers and belt as now; boots as now.
- Write outputs to `engine/slice/assets_src/npcs/out/` as before (I move them). Report triangles, vertices, bytes and the Blender check line.
