# engine/stream

The streaming core (PLAN.md, Assets; WORLD_DESIGN.md, Streaming): the async read seam, the residency manager, cell manifests and the prefetch policy, and the derived cache's keys. Namespace `stream`. Imports std only: no physics, render, game or data.
Proof: `engine/trials/stream_demo` on a synthetic 16 × 16-cell world; checks in `engine/slice/tests/world/stream.sh`.

## Files
- `reader.ctx`: the read seam. Backends `worker`, `sync`, `scrambled`.
- `manager.ctx`: the residency manager.
- `manifest.ctx`: cell manifests, the prefetch policy.
- `cache.ctx`: XXH64, cache keys, entry paths, stamps.
- `sort.ctx`: a heap sort (std has none).
- Tests: `cache_test.ctx`, `manifest_test.ctx`, `manager_test.ctx` (17 tests; `kotor/tools/ctxc test engine/trials/stream_demo`).

## API
Read seam:
```
open_reader{ &fs, heap, config = ReaderConfig{ backend, seed, most_delay, depth } } -> !Reader
start_worker{ &fs, &threads, &reader, task = &handle } -> !   stop_worker{ &threads, &reader, task = &handle }
open_file{ &reader, path } -> !FileId                        get_file_size{ reader, file } -> !u64
submit_read{ &reader, file, offset, into, user } -> !Ticket  (past the end: past_end, nothing read)
submit_urgent_read{ .. }                                     (may use the RESERVED slots: for a read about to be waited on)
poll{ &reader, into: []mut Completion } -> usize             (never blocks)
take{ &reader, ticket } -> !Status                           (one ticket, never blocks)
wait{ &reader, ticket } -> ReadError!usize                   (blocks)
cancel{ &reader, ticket }                                    (after it returns, nothing writes the buffer)
pump{ &reader }   count_outstanding   count_free   close_reader
```
Residency manager:
```
new_manager{ heap, config = ManagerConfig{ budget, issue_bytes, issue_count, handover_bytes, handover_count, in_flight_most, evict, prefetch_margin, trace, name } }
declare{ &m, key = AssetKey{ kind, detail, id }, source = Source{ file, offset, length }, class } -> !AssetId
acquire / release{ &m, id }          pin / unpin{ &m, id }
prefetch{ &m, id, distance, visible } (a wish for the next update)     set_priority{ &m, id, distance, visible }
update{ &m, &reader } -> !            next_event{ &m } -> ?Event: loaded{ id, key, bytes } | evict{ id, key } | over_budget{ .. } | failed{ .. }
confirm_resident{ &m, id, resident_bytes, keep_bytes }
require{ &m, &reader, id } -> ![]u8  (simulation: blocks)     peek{ m, id } -> ?[]u8 (never for simulation)
find_best_detail{ m, kind, id } -> ?u8     get_state / get_refs / get_key / get_resident / get_stats / get_trace
count_leaks{ m }    close_manager{ &m, &reader } -> ! (leaked_references)
```
Manifests and prefetch:
```
new_manifest{ heap }  add_entry{ &manifest, cell = CellId{ cx, cy }, entry = Entry{ key, source, class } }  finish_manifest
get_cell_entries{ manifest, cell }   pick_entries{ manifest, cell, detail, into }   free_manifest
plan_cells{ policy = Policy{ cell_size, rings, hysteresis, lead_seconds, lead_most, min_cell, max_cell }, place = Place{ cx, cy, x, y }, velocity_x, velocity_y, previous, into }
```
Cache:
```
hash_bytes{ bytes, seed } -> u64 (XXH64)   start_key{ tool, version }  add_bytes{ key, bytes }  add_u64{ key, value }
make_entry_path(S){ realloc, heap, root, kind, key, ext }   is_entry_present{ &fs, path }   publish_entry{ &fs, path, bytes }
is_stamp_fresh{ &fs, stamp, output, key }   write_stamp{ &fs, stamp, key }   format_key
```

## The read seam
- **One request, one ticket.** A ticket is a slot and its generation: a spent or cancelled ticket is `bad_ticket`, never another request's.
- **The buffer is lent until the ticket is reported or cancelled.** The caller keeps it alive and unread until then; `cancel` of a read a worker has started waits for it.
- **Past the end is an error at submit:** `past_end{ offset, length, size }`, nothing read. A file that shrinks under a read gives `short_read`.
- **Backends:**
  - `worker`: tasks doing blocking `fs::read_at`, oldest request first. Several workers give the device several reads at once. With no worker running, `pump` reads in place.
  - `sync`: `submit_read` reads; `poll` reports in submit order.
  - `scrambled` (tests): each completion is held 0..`most_delay` pumps by a seeded xorshift and released in shuffled order; the read happens at release. `wait` reads at once.
- **Why the worker, not IoRing** (bench, 64 × 1 MiB, `stream.sh` numbers line):
  - Warm (in the system cache): worker submit 4–8 µs on the frame thread; IoRing on a buffered overlapped handle 8.7–10.9 ms inside `SubmitIoRing`, the whole copy, the same as a synchronous read (9.0–9.5 ms). Throughput the same (6.7–7.4 GiB/s).
  - Cold (this machine's G: is a WD10EZEX hard disk): all disk-bound, 68–147 MiB/s over runs; worker submit 10–20 µs, IoRing 0.74–0.94 ms, synchronous 0.7–0.8 s on the caller.
  - So IoRing is asynchronous only for cache misses, or with unbuffered handles: 4 KiB-aligned offsets, lengths and buffers, and no system cache.
  - The worker is std only: the loans are checked, the same code runs on Linux and macOS. IoRing needs externs looked up with `GetProcAddress`, `@cast`s, and the kernel writing a buffer past the call, which no contract tracks.
  - Its cost: a task handle can't be a struct's field (spec §15, Tasks, rule 4), so the owner keeps the worker's handle in its loop's scope and passes Threads (friction 2).
  - Why: on warm data IoRing costs the frame what a synchronous read does; the worker costs microseconds either way.
- **What IoRing would add:** many reads in flight from one thread with no worker threads (an NVMe queue depth a few workers don't reach), and with unbuffered handles DMA into our buffers, no copy through the cache. It needs archives laid out on 4 KiB boundaries (the demo's assets start on them; their lengths would need padding too).
- **Excluded:** IoRing, Linux io_uring, macOS dispatch_io as backends. Reason: the measurement above (IoRing's gain needs the aligned unbuffered layout and a fast disk to show), and this build runs on Windows only. The seam holds them: a backend is one more arm in `submit_any`, `pump`, `take` and `wait`.
- **Excluded:** decompression. Reason: the slice stores assets raw; a codec runs in the owner on `loaded`, on its own thread if it is slow.

## The residency manager
- **The unit is an asset at a detail level.** `AssetKey{ kind, detail, id }`; detail 0 is full, larger is coarser, to `MOST_DETAIL` (7).
- **States:** absent → reading → loaded (bytes handed to the owner) → resident (owner confirmed) → evicting (evict event not drained) → absent.
- **Who holds what:**
  - `acquire` / `release`: a reference. A referenced asset is never evicted.
  - `pin`: always loaded (PLAN: "always-needed assets stay loaded").
  - `prefetch`: a wish for the next update, at a distance and visibility. Renewed before every update it is still wanted; one not renewed is plain cache.
- **The budget counts every byte the manager holds:** reads in flight, loaded bytes, and the owner's resident size once it reports one (`confirm_resident`: a GPU mesh isn't its file's size).
- **Eviction:** unreferenced, unpinned assets whose `loaded` event is drained; least valuable first: not wanted, then not visible, then far, then least recently used.
  - All or nothing: a read evicts what it needs or nothing. Why: a partial eviction freed room another read took, and the next update evicted again (friction 10: 9 500 loads instead of 830).
  - A wish evicts another wish only `prefetch_margin` (32 m) farther. Why: with wishes past the budget, movement otherwise flips the order every few ticks.
- **Held past the budget:** the read starts anyway, `over_budget` is counted and sent as an event; the owner drops detail. Never refused, never a stall.
- **Bounded work per update:** at most `issue_bytes` / `issue_count` reads started, `in_flight_most` in flight, `handover_bytes` / `handover_count` handed over (at least one asset, so one bigger than the bound still comes). Why: stream-in never spikes a frame.
- **Payload-agnostic:** the owner drains events after every update. `loaded{ bytes }` stays valid while the owner holds a reference, or until `evict`; `confirm_resident{ keep_bytes = false }` frees them at once.
- **Two classes** (WORLD_DESIGN.md, Streaming):
  - render: `loaded` and `evict` events; arrives when it arrives; `find_best_detail` gives the finest in memory, so the view draws d + 1 while d loads.
  - simulation: never an event. `require` acquires and, when the bytes aren't in memory, starts or finds the read and blocks (a stream wait, counted). What the simulation sees depends only on what it required and released. Prefetching one only warms it; `peek` is for tests and tools.
  - Why: the determinism check runs the same walk under sync, three scrambled seeds and the worker, and gets one hash; the control (ticks that peek and go on) gets another.
- **Several managers:** each has its budget; several share one reader (the demo: `sim` 4 MiB, `view` 48 MiB). Tickets are per manager (`take`), so nothing routes completions.
- **Stats and trace:** peak, loads, evictions, waits, over-budget, most handed over and started in one update; one line per update when `trace` is on (`NAME update N resident R peak P budget B reading … handed … issued … loads … evictions … waits … over …`).
- **Leak check:** `close_manager` fails with `leaked_references{ count, key, refs }`, naming one asset still held.
- **Excluded:** a manager used from two threads. Reason: the owner (physics sync, the view) runs on one thread; the reader is the only shared part, and it locks.

## Manifests and prefetch
- **A manifest is the in-memory form only:** cell → entries (asset key, source, class). Reading cell records into it is the integrator's (`add_entry` per asset level, `finish_manifest`).
- **`pick_entries` at detail d:** each asset's finest level at or coarser than d. An asset with no level that coarse isn't wanted there: a far cell never loads full detail.
- **`plan_cells`:** detail d within `rings[d]` metres (128 / 256 / 384) of the player or of the lead point (velocity × `lead_seconds`, at most `lead_most` metres ahead), clipped to the world's cells.
  - Hysteresis: a cell keeps detail d until `hysteresis` (32 m) past ring d. Why: walking along a border doesn't thrash.
  - Sorted by detail, distance, cell: the same plan from the same input.
- `Place` mirrors `world::Pos`'s horizontal part (std only); distances take the cell difference first (DESIGN.md, Conventions).

## The derived cache's keys
- **XXH64** (`hash_bytes`), the reference's vectors in `cache_test.ctx`. Why: 8 bytes a step; texture_tool's FNV-1a goes a byte a step, too slow for megabytes of input.
- **A key** folds in the tool's name and version, then every input's bytes and numbers, in order. The code isn't hashed: bump the version when the output changes (texture_tool's rule).
- **Content-addressed entries** (`ROOT/KIND/KEY.EXT`): an entry that exists is fresh. **Named outputs** get a stamp file holding the key: fresh when it holds the current key and the output exists. Both publish through a temporary file and a rename.
- texture_tool keeps its own manifest.txt; moving it onto these helpers is texture_tool's change, not this package's.
- **Excluded:** building entries in the background, on demand. Reason: building is each tool's (terrain_tool, texture_tool); these are the keys and the freshness test they share.

## Measured
`bash engine/slice/tests/world/stream.sh` (Windows 11, 32 threads, G: a hard disk), the demo at -O2:
- Walk, 1.5 m/s, 1.56 km, 62 461 ticks: view peak 47.99 of 48 MiB, collision 4 194 296 of 4 194 304 B; about 840 loads and 770 evictions, 343 MiB read; 8 stream waits (the first tick's ring); about 0.7 s.
- Vehicle, 25 m/s, 7.2 km: peak under 48 MiB, 1 313 loads, 4–6 waits.
- Controls: no eviction peaks at 159 MiB; a 24 MiB budget (below the held ring) at 68 MiB with 59 over-budget reports.
- Most handed over in one update: 6 248 616 B of a 6 291 456 B bound; without bounds 36 752 088 B.
- One `update` with 5 000 declared assets: 2–8 µs steady (300 held, 300 wishes renewed, 0.9 µs for the 300 `prefetch` calls); 5.9–6.2 µs mean with churn (5 released and 5 held each update, a 2 MiB budget), 114–152 µs at most (the victims' order over all 5 000 rebuilt).
- Reads: 600 at seeded offsets and lengths, through worker and scrambled, all equal to `fs::read_all`'s bytes; the 77 spanning the end fail with past_end.

## How to integrate
- **Build:** `build::add_sources{ &b, exe, dir = "../stream" }` (std only; the slice's build.ctx).
- **Start:** one reader (`Backend::worker`), its worker's handle a local of the game loop's scope (`let mut io_worker: task::Task(!)`, `try start_worker`: a worker always gets a thread of its own, or the start fails and the reader reads in `pump`), `open_file` for each archive or loose file, a manifest from the cell records, two managers: CPU (simulation: collision, scatter, navmesh tiles) and GPU (render: meshes, textures, BLAS). Pin the always-needed assets.
- **Physics sync, each tick, before the step:**
  - `plan_cells` with a one-ring policy (`rings = [128, 0, 0, 0]`, `lead_seconds = 0`): cells by position alone.
  - For each wanted cell's simulation entries not yet held: `require` (blocks: a stream wait, logged); build the height field or bodies from the bytes. For each held cell no longer wanted: destroy its bodies, `release`.
  - `prefetch` the ring ahead (a policy with a lead) to keep waits rare; `update{ &cpu, &reader }`; drain (only `over_budget` and `failed` come).
  - Never `peek`, never read the render manager.
- **View, each frame:**
  - `plan_cells` with the view policy (rings, lead from the camera's velocity); `pick_entries` per cell at its detail.
  - `acquire` what it draws within the near ring, `release` what left it; `prefetch` the rest with distance and visibility (frustum or occlusion results: render only).
  - `update{ &gpu, &reader }`; drain: `loaded` → upload, `confirm_resident{ resident_bytes = GPU size, keep_bytes = false }`; `evict` → free the GPU resource once no frame in flight uses it; `over_budget` → lower the rings' detail.
  - Draw each asset at `find_best_detail`.
- **Trace:** `ManagerConfig.trace = true` and write `get_trace` to `--stream-trace FILE` at exit (the demo's `walk --trace`).
- **Shut down:** release and unpin everything, `close_manager` (a leak fails it, naming the asset), `stop_worker`, `close_reader`.

## Tests
- `kotor/tools/ctxc test engine/trials/stream_demo`: XXH64 vectors, keys, stamps, manifests, rings, hysteresis, lead, sort, over-budget reports, best detail, require, handover bound, leak, past-end, cancel, owner-reported size.
- `bash engine/slice/tests/world/stream.sh`: unit, cache, budget, bounded, refcounts, async_equals_sync, determinism, numbers; each with its control.
