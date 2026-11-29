# Friction: the GLB models, materials and detail textures in the game (render step 3b-view)

Entries: **Area** · what happened · fix or workaround · suggested real fix.

## 1. The rock texture set's occlusion channel is all zero
- **Area:** assets (texture_tool).
- **What happened:** the mine's rock face drew pitch black in the shade on the visibility path, its albedo and normals right. The lighting multiplies the ambient by the ORM's red (occlusion); `rock_orm.ktx2`'s averages 0.0 (its 1 x 1 level; wood 0.96, bark 0.87). `paint_rock` (engine/trials/texture_tool/materials.ctx) sets height and roughness but never `c.orm.data[at + AO] = 1.0`, as every other painter does, so the canvas's zero stays and the finish multiplies it.
- **Fix or workaround:** the view reads each set's mean occlusion from its ORM's smallest level; under 0.25 it leaves that set's ORM texture off (the record's roughness alone) and prints one `view: warning:` naming the file.
- **Suggested real fix:** `paint_rock` sets AO to 1 before its finish, its recipe's `version` bumped (texture_tool/README.md, Cache); a test that every set's mean occlusion is above, say, 0.5.

## 2. A detail texture darkens what it multiplies
- **Area:** plan (materials).
- **What happened:** the seam's base colour is factor x texture x vertex colour (render/README.md); the detail sets are "near-neutral grey-brown" (wood_planks' mean linear 0.37, 0.31, 0.25). As written, every textured surface drew at a third of its vertex colour. texture_tool's README says "a shader that wants them to average 1 divides by the mean", but nothing carries the mean: not the KTX2, not the record.
- **Fix or workaround:** the view decodes the colour texture's 1 x 1 level (a full mip chain's last level is the mean, filtered in linear light) with `bcn::decode_bc7_block` and divides the material's base colour by it; the ORM's green likewise divides the record's roughness.
- **Suggested real fix:** PLAN.md (Materials) should say what a detail map is: a multiplier averaging 1. texture_tool could write the detail sets so (or put the mean in a KTX2 key/value), and the view would drop the division.

## 3. World-space triplanar swims on moving props
- **Area:** plan (materials).
- **What happened:** `materials.rec` had wood triplanar. The renderer's triplanar projects the world position (PIPELINE.md); crates and barrels are dynamic bodies, so their grain would slide over them as they tumble.
- **Fix or workaround:** wood takes the models' UVs (box projection in model space, 1 UV unit = 1 m), which the generator writes per part (entry 5). Triplanar stays on what never moves (bark, rock, grass, gravel).
- **Suggested real fix:** a material flag or instance flag for object-space triplanar (the instance's inverse transform is in the shader already), so a material can be triplanar on statics and movers alike.

## 4. A tiling detail set reads as masonry at the scale the records gave
- **Area:** assets, plan.
- **What happened:** rock at 2 m a tile: its six strata and vertical joints became 33 cm courses, and the mine's corridor, the boulders and the hill's grass looked like stacked blocks; the strata also crossed floors and ceilings as wavy planks. Wood planks at 1 m: posts and modelled boards showed the set's plank joints as bricks.
- **Fix or workaround:** rock at its own 4 m; the mine's floors on a new `gravel` material and the hill's up-facing faces on `grass` (mine_kit.py); wood at 2.5 m, and upright parts' UVs turned so the grain runs along them (lib.py `part_uv`).
- **Suggested real fix:** PLAN.md: a detail set says what scale and orientation it was painted for (texture_tool's `meters`), and the record's scale defaults to it.

## 5. The generators' UVs were one box projection over a merged node
- **Area:** Blender, assets.
- **What happened:** `lib.finalize` projected every face of a node by its normal after all parts were merged, so u ran level everywhere: a post's grain went across it.
- **Fix or workaround:** `Model.add` writes each part's UVs as it adds them; a part taller than wide gets u up Z on its side faces. Every model rebuilt (triangles unchanged except cabin's).
- **Suggested real fix:** none beyond this: UVs belong to the part, which knows its own axis.

## 6. The cabin's chimney hung inside the attic
- **Area:** assets.
- **What happened:** the stone stack began at z 2.85, under the roof's underside (3.24 to 3.53 there), so from inside the cabin a block of stones floated below the roof. The preview's interior view didn't frame it.
- **Fix or workaround:** cabin.py starts the stack on the roof deck: a first course of two stones split across the slope, each from the deck's underside at its uphill edge.
- **Suggested real fix:** a fit check in lib that nothing but walls, floor and roof lies inside the record's room box.

## 7. The mine kit's grass had pale patches and rock strata
- **Area:** assets.
- **What happened:** the hill's paint skipped grass where a noise was low, showing its light rock colour as patches (in the game they read as snow), and the whole hill was the `rock` material, so the grass took the rock detail's strata.
- **Fix or workaround:** every up-facing face (normal z > 0.72) is grass, with its own `grass` material (the grass texture set as detail); the rest is rock.
- **Suggested real fix:** none: the hill needed its own material.

## 8. Two agents share engine/slice/out/slice.exe
- **Area:** toolchain.
- **What happened:** `kotor/tools/ctxc exe engine/slice -o engine/slice/out/slice.exe` failed with `ld: cannot open output file engine/slice/out/slice.exe: Permission denied` (at first only `collect2.exe: error: ld returned 1 exit status` showed): the renderer agent's test run had the exe open. A run of mine then used its older build, and run_all.sh stopped at "build".
- **Fix or workaround:** wait for the other run to end and build again; check the exe's time before trusting a run.
- **Suggested real fix:** run.sh and run_all.sh build to a path per checkout or per agent (`SLICE_OUT`), or link to a temporary name and rename over the old exe (Windows allows renaming a running exe).

## 9. perl one-liners turn `\\n` into a newline inside ctxlang strings
- **Area:** toolchain (my editing).
- **What happened:** substitutions that wrote `"...\\n"` into a `.ctx` file through perl put a real newline into the string literal; ctxc read a string spanning two lines.
- **Fix or workaround:** the Edit tool for any line with an escape.
- **Suggested real fix:** none (a habit).

## 10. PLAN.md and the records left a model's face turn underspecified
- **Area:** plan.
- **What happened:** `face` turns a node toward the viewer "within face_limit degrees"; the view also turned the whole NPC toward the viewer. Head only: in a dialogue at 1.5 m Mara looked over her shoulder, body in profile.
- **Fix or workaround:** the head leads, the body follows: body turn = bearing x t^2, head = bearing x min(2t, 1) less the body's, within face_limit (t: 0 at 6 m, 1 at 4 m). At dialogue distance she faces the viewer.
- **Suggested real fix:** PLAN.md (Animation): look-at poses split between a head and a body, by the record.
