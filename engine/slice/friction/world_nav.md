# Friction: navigation (topic `nav`)

## 1. A library file named `build.ctx` is silently left out
- **Area:** toolchain.
- **What happened:** `engine/nav/build.ctx` (the generator) was skipped by `build::add_sources`: every name it declared was "unknown" in the other files of the namespace, with no word that the file wasn't compiled.
- **Fix or workaround:** renamed to `generate.ctx`.
- **Suggested real fix:** `add_sources` warns when it skips a `build.ctx` below the program's root (or only skips the root's own).

## 2. A struct copy shares its slices: two copies of a TileSet broke A*'s generation marks
- **Area:** ctxlang.
- **What happened:** the proofs took `let mut set = ck.set` to pass `&set` to a query. The copy shares the A* scratch arrays (slices) but has its own `gen` counter, so a later search on the original could see a copy's marks as its own (stale "seen" nodes). Nothing warned; it was found by reading.
- **Fix or workaround:** never copy a `TileSet`: callers pass `set = &ck.set` (engine/trials/nav_tool/proofs.ctx).
- **Suggested real fix:** a way to mark a struct as not copyable (as task handles are: "never assigned, copied, returned"), for owners of heap arrays.

## 3. A task per array element lends the whole array
- **Area:** ctxlang.
- **What happened:** eight workers in a loop, `task::start{ task = &ts[o], run = build_share{ heap = &heaps[o], .. } }`, is "`heaps[_]` is lent into `ts[_]`": the checker can't tell element o from o + 1.
- **Fix or workaround:** eight named heaps, clocks and handles, started in eight written-out lines (engine/trials/nav_tool/cache.ctx, build_tiles).
- **Suggested real fix:** per-index loans when the index is the loop's own variable and the task array is indexed by it too; or `task::start_each` over parallel arrays.

## 4. `try` in a fn with a local heap, again
- **Area:** ctxlang.
- **What happened:** `let b = try load_world{ heap = &h, .. }` in `run_build`: "`try` would return an error that may hold the address of local `h`" (FRICTION 19).
- **Fix or workaround:** `iferr err{ error } { print it; return 1 }` in each command's entry.
- **Suggested real fix:** as FRICTION 19.

## 5. Shell edits of ctxlang through the Bash tool
- **Area:** toolchain.
- **What happened:** a heredoc holding an apostrophe ("the outpost's") ended the Bash tool's command ("unexpected EOF while looking for matching `'`"); a `\n` inside a Python string written through a heredoc arrived as a real newline and split a ctxlang string literal (FRICTION 18).
- **Fix or workaround:** edit scripts written with the Write tool to the scratchpad, then run them.
- **Suggested real fix:** as FRICTION 18.

## 6. World::Heightfield turned read-only under me
- **Area:** plan.
- **What happened:** another agent changed `world::Heightfield.heights` and `materials` from `[]mut` to `[]` while this tool owned its arrays through them; freeing them stopped compiling.
- **Fix or workaround:** the tool keeps its own `[]mut` handles to free (inputs.ctx, `owned_h`, `owned_m`).
- **Suggested real fix:** none needed; noted because a field's mutability is part of a shared type's contract and changed without a note.

## 7. Plan change proposed: PLAN's open question "Navmesh generation" is decided
- **Area:** plan.
- **Plan change proposed:** remove the open question; PLAN, Navigation: "Navmesh: our own span generator over the heightfield and the static collision shapes (exact shape spans, exact clearance per column square, rectangles of whole 0.125 m columns); no Recast. Moving bodies aren't carved." Why: engine/nav/README.md, Decision (exact clearance and heights, a tenth of Recast's size, the world is a heightfield plus box kits).

## 8. Plan change proposed: what a navmesh carves
- **Area:** plan.
- **What happened:** PLAN's Navigation says "built from collision" without saying which: the outpost's crates and barrels are dynamic bodies standing in the cabin's yard.
- **Plan change proposed:** "Navmesh tiles carve static collision only; dynamic bodies are avoided at Full by steering." Why: a knocked crate would leave a hole in a baked navmesh, and every crate push would rebuild a tile.
