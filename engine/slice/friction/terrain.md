# Friction: terrain (engine/world/terrain.ctx, engine/slice/terrain, terrain_tool, terrain_view, png reader)

Entry form: **Area** · what happened · fix or workaround · suggested real fix.

## 1. ID ranges disagree between the brief and the content
- **Area:** plan.
- **What happened:** `content/world.rec` says "game content uses #1-#9fff; content/terrain uses #a000 and up"; the terrain brief says #7000–#7fff (inside the game's stated range).
- **Fix:** followed the brief (#7001–#7117); loaded together with the current game content there are no clashes (`terrain_view --content engine/slice/content`).
- **Suggested real fix:** one table of ID ranges per author in DESIGN.md, and world.rec's comment pointing at it.

## 2. GAME.md's path length doesn't fit its coordinates
- **Area:** plan.
- **What happened:** "Path: outpost → mine mouth, about 100 m". From the outpost pad's west edge (cell (0,0) local (22, 30)) to the mine pad's east edge (cell (-1,0) local (80, 44)) is 71 m straight.
- **Fix:** a gently winding path, 79 m.
- **Suggested real fix:** GAME.md says "about 80 m", or moves a pad.

## 3. GAME.md's scatter record is underspecified
- **Area:** plan.
- **What happened:** `scatter`: "def, cell, count, seed, min_slope/max_slope, exclusion discs". Keeping trees 3 m off a winding path and 4 m off a rectangular pad with discs needs dozens of discs per rule; "denser toward the rim" has no field; two rules can drop trees on the same spot.
- **Fix:** added `avoid = [ { material, margin } ]` (keep off painted path and gravel), `densities = [ { material, density } ]` + `other_density` (groves on a painted forest floor, material 4), `density_low/z0/z1` (by height), `spacing` (also against earlier rules' instances, so rule order is data), `min_z/max_z`, `min_scale/max_scale`, `attempts`. README lists them.
- **Suggested real fix:** GAME.md links to engine/slice/terrain/README.md for the record shape.

## 4. "Steeper than 50°" is easy to test wrongly
- **Area:** plan (and a note for the physics agent).
- **What happened:** my first can't-climb-out test let a walker take any step between neighbours whose rise was under tan 50°. It escaped: walking along a steep face (across the slope) where the face's position wobbles climbs it gently. A character controller limits the surface's slope (its normal), not the step's direction.
- **Fix:** the test's walker stands only on samples whose normal is within 52° of up and steps at most 0.6 m. It never reaches the outer 8 m; it still can't at 60°.
- **Suggested real fix:** none; the slice's character controller must test the contact normal, and GAME.md could say "a surface over 50° can't be stood on".

## 5. Material map per sample (PLAN) vs per square (phys)
- **Area:** plan.
- **What happened:** PLAN.md: "a material index map" per heightfield; `phys::HeightField.materials` is 256 x 256 per square; the render wants per-vertex.
- **Fix:** the PNG and `world::Heightfield.materials` are per sample (257 x 257); README says physics takes square (i, j) from sample (i, j).
- **Suggested real fix:** PLAN.md names the resolution.

## 6. Freeing a `[]T` field needs a `[]mut T`
- **Area:** ctxlang / std.
- **What happened:** `world::Heightfield.heights` started as `[]u16` (read-only data); the loader, which allocated it, can't hand it to `alloc::resize` (it takes `[]mut T`) without `@cast`. Same for a `ScatterRule`'s lists.
- **Fix:** Heightfield's arrays are `[]mut` (edit commands will want that anyway); the loader keeps the rule lists' `[]mut` slices in an `OwnedRule` beside the rule.
- **Suggested real fix:** none needed in the language; a note in quickref's Memory section ("keep the `[]mut` you allocated; a read-only view can't free").

## 7. Two allocations in one struct literal
- **Area:** ctxlang.
- **What happened:** `Field{ heights = try alloc::make(...){ &heap }, materials = try alloc::make(...){ &heap } }` is an error (both change `heap`; the order of fields would decide). The message said exactly what to do.
- **Fix:** a `let` each, then the literal.
- **Suggested real fix:** none; maybe evaluate literal fields in written order and allow it.

## 8. No cone in render's shapes; no shared part-mesh builder
- **Area:** plan / render.
- **What happened:** GAME.md mesh parts include `cone`; `render/shapes.ctx` has box, sphere, capsule, cylinder, grids. Building a definition's mesh from its parts (size convention, rotation, sRGB colour) is something the shell needs for every entity, but nobody owns it.
- **Fix:** `terrain::make_cone` and `terrain::build_def_mesh` in engine/slice/terrain/parts.ctx (handles all five shapes).
- **Suggested real fix:** move `make_cone` to render/shapes.ctx and the part builder to a shared slice package the shell and terrain both use.

## 9. render::make_heightfield seams at cell borders
- **Area:** render.
- **What happened:** its normals use one-sided differences at the grid's edges and its colours span each cell's own min..max height, so two neighbouring cells shade and colour differently along their border.
- **Fix:** own builder (`terrain::build_cell_mesh`): normals and colours read the global sample grid across borders; tested equal on the shared edge.
- **Suggested real fix:** make_heightfield takes the one-sample border ring (259 x 259 heights) or a normals array.

## 10. A 2-integer tuple has no typed accessor
- **Area:** data.
- **What happened:** `cell = (cx, cy)` (GAME.md's terrain record) has no `get_*`: there are `get_pos` (5), `get_vec3` (3), `get_quat` (4).
- **Fix:** `get_value` + `unpack_tuple{ count = 2 }` + `unpack_int`, with a `bad_record` error.
- **Suggested real fix:** `data::get_cell` (two i32s) if more records name cells (the worldspace's `cells` list does).

## 11. Box3D's triangulation vs the render mesh
- **Area:** Box3D / plan.
- **What happened:** the render mesh splits each square along the diagonal that follows the surface (keeps ridges and cutting walls from zigzagging); Box3D's height field always splits one way.
- **Fix:** none; at 0.5 m spacing the difference is a few cm, worst on the cutting walls nobody stands on.
- **Suggested real fix:** if feet visibly float, the render mesh uses Box3D's diagonal everywhere.

## 12. Bash heredocs in the agent's shell
- **Area:** toolchain (agent environment, not the repo).
- **What happened:** `cat <<'EOF'` bodies with backticks or `\\x` sometimes failed ("unexpected EOF while looking for matching `''") or lost backslashes.
- **Fix:** wrote files with the editor tool instead.
- **Suggested real fix:** none in the repo.
