# Friction: the world's terrain (living-world build)

Entry form: **Area** · what happened · fix or workaround · suggested real fix.

## 1. engine/base/ktx2.ctx can't write R16 or an orientation
- **Area:** KTX2.
- **What happened:** the world's heights are 16-bit; `ktx2::Format` has no `r16_unorm`, and `ktx2::write` writes only the `KTXwriter` key, so the tiles can't say their rows run from the south (`KTXorientation = "ru"`). `ktx2::parse` reads such files (as `Format::other`, skipping the size check).
- **Fix or workaround:** a second, small KTX2 writer in `engine/trials/terrain_tool/tiles.ctx` (one uncompressed level: R16, R8, RG8, RGBA8 sRGB; orientation and writer keys). `ktx validate` passes on all four kinds (tests/world/terrain.sh).
- **Suggested real fix:** `ktx2::Format::r16_unorm` (vk 70, typeSize 2), and a `keys: []KeyValue` field on `write`; then the tool's writer goes.

## 2. `[]mut []mut T` doesn't pass as `[][]T`
- **Area:** ctxlang.
- **What happened:** the roads' centrelines are a `[]mut []mut valley::V2` (allocated, then filled); a read-only parameter `lines: [][]valley::V2` refuses it ("expected [][]valley::V2, got [][]mut valley::V2"). The outer level converts, the inner doesn't.
- **Fix or workaround:** the parameters say `[][]mut valley::V2` though they only read.
- **Suggested real fix:** let a `[]mut T` convert to `[]T` at any depth of slices for a read-only parameter (the callee can't write through either level).

## 3. Python heredoc edits turned `\n` in ctxlang strings into newlines
- **Area:** toolchain.
- **What happened:** three times a scripted edit (Python in a quoted bash heredoc) wrote a real line break where a ctxlang string had `\n`: "unterminated literal". Same as FRICTION.md 18.
- **Fix or workaround:** the Edit tool for any line holding an escape.
- **Suggested real fix:** none in the tools; the habit: never script edits of lines with escapes.

## 4. Value noise on an unturned lattice shows at map scale
- **Area:** plan (look).
- **What happened:** the valley's value noise (quintic, lattice on the map's axes) made square forest groves and straight creases in the first world overview: invisible at 128 m, obvious at 2 km.
- **Fix or workaround:** the world's own noise (`land::noise`): gradient noise, each octave's lattice turned by one of eight fixed angles; integer hashing, the same bits everywhere. The valley keeps its value noise (its committed tiles must not change).
- **Suggested real fix:** none needed; worth a line in terrain/README's decisions for whoever writes the next generator.

## 5. Plan change proposed: terrain storage
- **Area:** plan.
- **What happened:** PLAN.md, Terrain: "Storage: the cell's terrain record is text and references 16-bit PNGs". The world's terrain is derived data (WORLD_DESIGN.md): its source is the tool's commands and roads.rec, and its tiles are KTX2 node tiles (R16 heights, R8 materials, RG8 blend, RGBA8 far colour) read by byte range.
- **Plan change proposed:** "Storage: the edit layer (records + generator commands) is the source; the derived cache holds quadtree node tiles as uncompressed KTX2 (rows from the south), indexed by a record file. Hand-authored cells may still reference 16-bit PNGs." Why: no decode on stream-in; 256 cells of PNG would be source files nobody edits.

## 6. Scatter `spacing` and streaming
- **Area:** plan.
- **What happened:** `world::expand_scatter` keeps `spacing` clear of every earlier rule's instances, and engine/slice/terrain/load.ctx passes all of them, across cells, in record order. With cells streamed in any order, a cell's instances would depend on which cells were loaded before it.
- **Fix or workaround:** the world's rules are per cell (one file each); the checks expand each cell with only its own earlier rules' instances (`placed`), which is order-free.
- **Suggested real fix:** the streaming loader passes only the same cell's earlier instances (spacing across a cell border is then not kept: at most one pine's spacing at the border). WORLD_DESIGN.md, Streaming, could say so.

## 7. GAME.md's "the player cannot leave" is no longer true
- **Area:** plan.
- **What happened:** GAME.md, World layout: the valley's rim is "too steep to climb (> 50°). The player cannot leave." The pass opens it; the ring of mountains at the world's edge is now what keeps the player in (tested: from Redbrook a walker on up to 52 degrees reaches 75.5 % of the world, the outpost included, and none of the outer 8 m).
- **Fix or workaround:** reported for the manager (GAME.md is not mine).
- **Suggested real fix:** GAME.md's World layout as in the report.

## 8. The valley's preserved region needs a corridor around the new road
- **Area:** plan.
- **What happened:** the brief's "within 1 cm inside the rim's foot except near the new pass": the road from the outpost climbs the rim's foot toward the pass, and its cut banks reach 13 to 16 m from the centreline there (a 12 m corridor left 37 samples over, up to 0.81 m).
- **Fix or workaround:** the check leaves out samples within 16 m of a road's centreline (6,505 of 121,790); the rest match within 3.4 mm.
- **Suggested real fix:** none: the corridor is the road; the brief's "near the pass" read as "near the road through the pass".
