# Friction: Box3D binding and trial

Entries: **Area** · what happened · fix or workaround · suggested real fix.
## 1. Box3D's height field is Y up, our world is Z up
- **Area:** Box3D, plan.
- **What happened:** `b3HeightFieldDef` is a grid in local x/z with heights along local y; there is no axis option. Box3D itself has no up vector (gravity is a free vector), so only the height field cares. First try: turn the field's static body +90° about X. A float quaternion can't hold that rotation exactly (sqrt(0.5)), and the error made vertical rays that lie exactly on a grid row line miss the field 127 times in 200 (rays on column lines, and every ray in Box3D's own unrotated frame, never missed). The character's ground probe stood on such lines all the time and flickered between grounded and airborne every tick.
- **Fix:** phys runs Box3D in Box3D's own Y-up frame and converts at the seam with an exact axis permutation: ours (x, y, z) is Box3D's (x, z, −y), quaternion vectors the same. No field rotation, no rounding.
- **Suggested real fix:** PLAN.md (Physics): "phys runs Box3D Y up; the seam permutes axes". Upstream: an up-axis option on height fields would remove the permutation, and rays on edges of a rotated field should not miss (the triangle test isn't watertight).

## 2. Height-field materials and holes are per grid cell, not per sample
- **Area:** Box3D, plan.
- **What happened:** PLAN.md (Terrain) has a material index map and a 1-bit hole map, not saying per sample or per cell. Box3D takes one `uint8_t` per grid cell (256² for a 257² field) and reserves 0xFF for a hole; there is no separate hole map and only 255 materials.
- **Fix:** `phys::HeightField` takes `materials` and `holes` per cell (256²) and merges them into Box3D's one array.
- **Suggested real fix:** PLAN.md: "material and hole maps are per grid cell (256² per cell); at most 255 physics materials per field".

## 3. Bodies bump where two height fields meet
- **Area:** Box3D, plan.
- **What happened:** PLAN.md (Terrain) puts one Box3D height field per cell. Box3D's ghost-collision handling takes an edge's neighbour from the field's own heights; a border edge has none and is a cliff, and a border vertex's fan holds only the triangles inside the field. A 0.3 m sphere rolling at 6 m/s across the shared edge of two flat fields jumps 6.7 cm (a sliding box doesn't). Tried and failed, each measured: overlapping the fields by one or two sample columns (the second field's border still kicks); marking border edges flat in the blob's per-triangle flags (the contact code no longer reads them); dropping border contacts in a pre-solve callback (Box3D never calls pre-solve for mesh or height-field contacts, entry 5).
- **Fix:** a 20-line opt-in patch to Box3D (`engine/phys/patches/box3d-seamless-fields.patch`): a field flagged in `b3HeightFieldData.padding[0]` reports a missing border neighbour as its border triangle's own plane, and mirrors a border vertex's fan. phys sets the flag and clears the border vertices' convex bits (`seams.ctx`). Flat seams: 0.1 mm. Hills: worst one-tick vertical-speed change at the seam 0.16 m/s (unpatched 0.32; an interior grid line 0.09), since the patch assumes the ground goes on flat past the border.
- **Suggested real fix:** upstream: let a height field take its neighbours' border rows (exact neighbour normals) or a "continues" flag. PLAN.md: decide per-cell fields (needs this) or per-resident-block fields (rebuilt on origin shift, about 9 ms a cell).

## 4. ctxc doesn't relink when only a linked archive changed
- **Area:** toolchain.
- **What happened:** after `build_box3d.sh` rebuilt `libbox3d.a`, `ctxc run` reused the cached exe (older than the archive) because no ctxlang source changed; a fix to the C library looked like it did nothing. Caught by comparing timestamps.
- **Fix:** delete the program's exe under `ctxlang/build/run/<program>-*/` (or touch a source) after rebuilding the archive.
- **Suggested real fix:** ctxc's build cache should key the link step on the size and mtime (or hash) of every `#c_link` archive it links.

## 5. Box3D's pre-solve callback skips mesh and height-field contacts
- **Area:** Box3D.
- **What happened:** `b3World_SetPreSolveCallback` and `enablePreSolveEvents` are documented generally, but `b3UpdateContact` calls the callback only on the convex-vs-convex path; terrain contacts never reach it. Not documented.
- **Fix:** none needed after entry 3's patch.
- **Suggested real fix:** upstream: call pre-solve for mesh/height-field manifolds too, or document the limit on `b3PreSolveFcn`.

## 6. Box3D truncates when it quantizes height-field heights
- **Area:** Box3D.
- **What happened:** `b3CreateHeightField` turns float heights back into `uint16_t` with a cast (truncation). Our heights are already 16-bit over the same range, and the float round trip lands a hair under the value about half the time: one step (7.6 mm over 500 m) low.
- **Fix:** phys passes each height at `value + 0.5` steps; rays now land on the sample within 0.02 mm.
- **Suggested real fix:** upstream: round instead of truncate (`+ 0.5f`), or take 16-bit heights directly.

## 7. Reading Box3D through a capability counts as a change in literals
- **Area:** ctxlang.
- **What happened:** every extern fn takes `mut box3d: Box3d`, so two getter calls in one struct literal (`linear_velocity = b3Body_GetLinearVelocity{ &w.physics, ... }, angular_velocity = ...`) are an error: "both change `w.physics` in one literal". Getters change nothing.
- **Fix:** a `let` per getter before the literal (phys.ctx, read_state and collect_moved).
- **Suggested real fix:** a read-only capability field (`box3d: Box3d` without `mut`) for extern fns that only read; or exempt fieldless capabilities from the literal-order check.

## 8. A void* context needs a cast at both ends
- **Area:** ctxlang.
- **What happened:** Box3D's callbacks hand back a `void *context`. The callback type is shared by every caller, so it can't name one caller's struct: b3 types it `?*mut u8`, the caller passes `@cast(*mut u8, &gather)` and the callback casts back. Works, unchecked both ways.
- **Fix:** as described (character.ctx, phys.ctx overlap).
- **Suggested real fix:** a generic callback type (`extern fn(T){ ..., context: *mut T }`) checked at the registration call, or a documented idiom in spec §18.

## 9. A resting body reports −0.12 m/s vertical velocity
- **Area:** Box3D.
- **What happened:** a sphere resting on flat ground keeps a constant `vz` of about −0.12 m/s (gravity's step minus the soft contact's push, as the solver leaves it), with z exactly constant. A seam test that looked at `vz` saw no difference between resting and bumping.
- **Fix:** the trial measures height, not vertical speed. The game: don't treat a small negative `vz` as falling; use `Character.grounded` or contacts.
- **Suggested real fix:** none (it is the solver's state); worth a line in phys's README.

## 10. No non-ASCII in string literals
- **Area:** ctxlang.
- **What happened:** an error message `"heights must be 257 × 257"` is a compile error ("non-ASCII character '×' in literal; use a \x escape"), while comments take UTF-8.
- **Fix:** wrote `x`. **Fixed** in ctxlang (UTF-8 string literals): a literal holds any UTF-8 text, `"257 × 257"` included, and `\u{...}` writes a character by code point; only invisible characters are refused.
- **Suggested real fix:** allow UTF-8 in literals of type `[]u8`/`strlit` (they are bytes either way), or say so in quickref's Printing and text.
