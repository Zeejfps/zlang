# Friction: texture memory pool, the view's update spike, the tombstone line (topic texpool)

### 1. One vkAllocateMemory per texture on the frame thread
- **Area:** Vulkan.
- **What happened:** `render::queue_texture` stalled the frame 20 to 34 ms once a road run (world_view_stream.md 15): material.ctx's `create_texture_image` made a dedicated allocation per texture.
- **Fix or workaround:** a texture pool in material.ctx (64 MiB DEVICE_LOCAL blocks, two at start-up, first-fit free list by size and alignment, ranges given back in stream.ctx `release_item` after the frames in flight). `MemoryStats` gains `texture_pool_bytes`, `texture_pool_grown` and the slowest image creation / placement / view in ms (render.ctx, a seam addition outside the brief's file list: the brief asks the pool's bytes be reported apart from the resident textures').
- **Suggested real fix:** one device allocator for buffers, images and BLASes (the BLAS pool in rt.ctx and this pool are two copies of the same free list).

### 2. ctxlang: no `catch e` spelling
- **Area:** ctxlang.
- **What happened:** wrote `f{} catch e { cleanup; return e }`; the language spells it `f{} iferr err{ error } { ... return error }`.
- **Fix or workaround:** `iferr err{ error }`.
- **Suggested real fix:** none; the quickref names `iferr` but not its binding form (`err{ error }`): one example line there.

### 3. The view's 42.9 ms "terrain update" was the same texture allocation
- **Area:** plan (measuring).
- **What happened:** `update_ms` holds the renderer calls applying finished jobs, so a `queue_texture` stall read as the view's own update. Per-step CPU timers (`slow_step`, the view trace's last column; "slowest update step" in the end line) on three windowed road runs with the pool: update at most 1.89 / 2.10 / 2.05 ms, 7 to 15 of about 26 700 frames over 1 ms (6 of them in the first 100 frames). Past start-up the >1 ms frames are all `harvest`, and in them `near_confirm` 1.0 to 1.8 ms: `stream::confirm_resident` growing a near cell past what was accounted calls `make_room`, which collects and sorts every evictable asset (manager.ctx, once per update) near the budget. `account_view_nodes` (re-measured every frame near the budget), the kept-near-cell drop and `update_cell_groups` stay under 0.7 ms.
- **Fix or workaround:** none in the view: the cost is in engine/stream, not this agent's file.
- **Suggested real fix:** manager.ctx `make_room`: keep the victim order across updates (re-sorted only when values changed), or select the few victims needed with a partial selection instead of sorting all.

### 4. The tombstone line's subject left the game's content
- **Area:** assets.
- **What happened:** its house (#9407) moved with the art review scene to tests/world/art_review.rec.
- **Fix or workaround:** Redbrook's house D (#3133, living.rec), seen from (5, 5, 108, 84) at the old relative pose; the far corner is now cell (-1, -1). Residues 3.9 % (streamed in again) and 4.9 % (`--state`) are villagers walking; the control (house seen) 15.2 %.
- **Suggested real fix:** none.
