# Friction: Box3D binding and trial

Entries: **Area** · what happened · fix or workaround · suggested real fix.

## 1. Box3D's height field is Y up, our world is Z up
- **Area:** Box3D, plan.
- **What happened:** `b3HeightFieldDef` is a grid in local x/z with heights along local y; there is no axis option. Box3D itself has no up vector (gravity is a free vector), so only the height field cares.
- **Fix:** the field's static body is rotated +90° about X (local y → world z, local z → world −y) and placed at the cell's north edge; phys reverses the row order when it copies our heights (row j = y = j × 0.5 m, south to north) into Box3D's. One proper rotation, so triangle winding stays as Box3D wants it.
- **Suggested real fix:** none needed in Box3D; PLAN.md's Terrain section should say the physics field is rotated, so tools that read Box3D's data directly aren't surprised.

## 2. Height-field materials and holes are per grid cell, not per sample
- **Area:** Box3D, plan.
- **What happened:** PLAN.md (Terrain) has a material index map and a 1-bit hole map, not saying per sample or per cell. Box3D takes one `uint8_t` per grid cell (256² for a 257² field) and reserves 0xFF for a hole; there is no separate hole map and only 255 materials.
- **Fix:** `phys::HeightField` takes `materials` and `holes` per cell (256²) and merges them into Box3D's one array.
- **Suggested real fix:** PLAN.md: "material and hole maps are per grid cell (256² per cell); at most 255 physics materials per field".

## 3. Bodies bump where two height fields meet
- **Area:** Box3D, plan.
- **What happened:** PLAN.md (Terrain) puts one Box3D height field per cell. Box3D's ghost-collision handling finds an edge's neighbour from the field's own heights; a border edge has none and counts as a cliff. A 0.3 m sphere rolling at 6 m/s across the shared edge of two flat fields jumps 6.5 cm; a sliding box doesn't. Overlapping the fields by one or two sample columns changes nothing (the second field's border edge kicks on its own). Marking the border edges flat in the blob's per-triangle flags changes nothing either: the contact code no longer reads those flags (it reads neighbour normals).
- **Fix:** see BOX3D_TRIAL.md, Height fields (phys filters border-edge contacts in a pre-solve callback).
- **Suggested real fix:** upstream: let a height field take its neighbours' edge rows (or a "border continues" flag) so border edges get neighbour normals. PLAN.md: say whether physics fields are per cell or per resident block.
