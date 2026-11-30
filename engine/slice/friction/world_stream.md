# Friction: world_stream (engine/stream, engine/trials/stream_demo, tests/world/stream.sh)

Entry form: **Area** · what happened · fix or workaround · suggested real fix.

## 1. A capability reached through a struct lends the whole struct to a task
- **Area:** ctxlang (tasks).
- **What happened:** `stream::start_worker{ &threads, &reader, task = &worker }` bound `run_worker{ fs = &reader.fs, &threads, shared = s, _ }`. Every later use of `reader` in the caller was "`reader` is lent into `worker` at 7:25, and held until `worker` is ended": the owner couldn't submit or poll while its own worker ran. Spec §15, Tasks, rule 7 sets capabilities aside, but only `&fs`, not a capability that is a struct's field. A pointer read out of the same struct (`shared = reader.shared`) lends nothing.
- **Fix or workaround:** start_worker takes `mut fs: Fs` itself and binds `&fs` (engine/stream/reader.ctx).
- **Suggested real fix:** treat `&x.f` where `f` is a capability without fields as rule 7's capability: it has no state to lend.
- Minimal repro: `struct R { fs: Fs, n: u64 }`, `fn w { mut fs: Fs } -> ! {}`, `fn s { mut threads: Threads, mut r: R, mut task: task::Task(!) } { task::start{ &threads, &task, run = w{ fs = &r.fs, _ } } }`, then in the caller `s{ &threads, &r, task = &t }` and `r.n = 1`.

## 2. A long-lived worker's handle can't belong to what it serves
- **Area:** ctxlang (tasks).
- **What happened:** a task handle is a local, a local array's element or a `mut` field, never a struct's field (§15, Tasks, rule 4). The reader's I/O worker lives as long as the reader, but the reader can't hold its handle: the owner declares `let mut worker: task::Task(!)` in the scope around the game loop and calls `start_worker` / `stop_worker` with it. Two more lines for the integrator, and a Threads to pass down.
- **Fix or workaround:** the API takes the handle (`start_worker{ &fs, &threads, &reader, task = &worker }`); the worker also ends when its task is cancelled, so the handle's scope end never hangs if stop_worker is forgotten (it waits on its condition with a 20 ms timeout and checks `task::check_cancelled`).
- **Suggested real fix:** a handle that borrows nothing (its bind takes only capabilities and plain values) may be a struct's field; or std's planned safe `thread::spawn` for a service thread whose shared state is a checked type.

## 3. Two fns with the same `!T` don't make one `if`
- **Area:** ctxlang (errors).
- **What happened:** `let t = if urgent { submit_urgent_read{ .. } } else { submit_read{ .. } }`, both declared `-> !Ticket`, is "branches have different types: !stream::Ticket and !stream::Ticket". Their inferred error sets differ; the message prints them the same.
- **Fix or workaround:** one internal fn with an `urgent` field (`submit_any`).
- **Suggested real fix:** an `if`/`match` of two inferred `!T` joins their error sets; at least the message names the sets.

## 4. A struct with a `!T` field has no zero value
- **Area:** ctxlang.
- **What happened:** `let mut done: [32]stream::Completion` (Completion has `result: ReadError!usize`) is "`done` may be read before it is assigned": no zero value, so no fixed array of completions on the stack.
- **Fix or workaround:** `alloc::make(stream::Completion, heap::Heap)`, which zeroes the memory anyway.
- **Suggested real fix:** `!T` whose `T` has a zero value has one: ok of T's zero.

## 5. An `is` pattern can't compare a payload field
- **Area:** ctxlang.
- **What happened:** `@expect(&t, r is stream::leaked_references{ count = 1 })` is "expected a name, found '1'": patterns bind, never compare.
- **Fix or workaround:** `if r is stream::leaked_references{ count } { leaked = count }`, then compare.
- **Suggested real fix:** literal sub-patterns in `is` and `match` arms.

## 6. IoRing from mingw links statically to KERNEL32.dll
- **Area:** toolchain (Win32).
- **What happened:** msys2's libkernel32.a has `CreateIoRing`, `SubmitIoRing` and the rest as KERNEL32.dll imports (forwarders to api-ms-win-core-ioring-l1-1-*), so a program calling them directly doesn't start on a Windows without IoRing.
- **Fix or workaround:** the bench looks them up with `GetProcAddress` from kernelbase.dll into a capability with fields (spec §15, rule 5), null when absent (engine/trials/stream_demo/bench.ctx). Struct arguments by value (`IORING_HANDLE_REF`, `IORING_BUFFER_REF`, 16 bytes) and HRESULT results work as declared.
- **Suggested real fix:** none needed in the language; noted for whoever adds an IoRing backend.

## 7. IoRing's buffered reads run on the submitting thread when cached
- **Area:** plan.
- **What happened:** PLAN: "Async reads behind one seam: IoRing (Windows)". Measured (bench, 64 x 1 MiB on a buffered overlapped handle): warm, `SubmitIoRing` took 8.7–10.9 ms, the whole copy, as long as a synchronous read; only cache misses (and unbuffered handles) go asynchronous. A worker task's submit took 4–8 µs warm and cold. Unbuffered IoRing needs 4 KiB-aligned offsets, lengths and buffers, and gives up the system cache.
- **Fix or workaround:** the seam's Windows backend is a worker task (engine/stream/README.md, Why).
- **Plan change proposed:** "Async reads behind one seam: worker tasks doing blocking reads, on every platform. IoRing / io_uring / dispatch_io only with unbuffered reads of an archive laid out on 4 KiB boundaries." Reason: the measurement above.

## 8. No cold-cache open in std
- **Area:** std.
- **What happened:** `fs::open` opens with FILE_ATTRIBUTE_NORMAL only: no unbuffered or write-through open, so a cold read can't be measured with std alone.
- **Fix or workaround:** the bench rewrites its file with its own `CreateFileW(FILE_FLAG_NO_BUFFERING | FILE_FLAG_WRITE_THROUGH)` and `WriteFile` externs, which leaves no page of it in the cache (bench.ctx, `make_cold`).
- **Suggested real fix:** `fs::open` options (`unbuffered`, `write_through`), the same on POSIX (`O_DIRECT`, `posix_fadvise(DONTNEED)`).

## 9. No sort in std
- **Area:** std.
- **What happened:** the manager orders its queue and victims, the manifest its entries, the policy its cells: std has no sort.
- **Fix or workaround:** a heap sort, `stream::sort_by(T)` (engine/stream/sort.ctx). engine/data has its own sort.ctx too.
- **Suggested real fix:** `slice::sort_by(T){ items, before }` in std.

## 10. Eviction ping-pong found by the walk
- **Area:** plan.
- **What happened:** the first walk at 48 MiB read 2.7 GiB for a 1.5 km walk: 14 035 loads, 13 965 evictions (434 loads at 64 MiB: a cliff). Two causes: a wish evicted another wish that was only slightly farther, and movement flipped the order every few ticks; and `make_room` evicted part of what a wish needed before finding the next victim too valuable, so the freed room went to another wish and the next update evicted again (two 100 KiB tiles swapping every other update). PLAN's "evicts unused, prioritizes by distance and visibility" says nothing about wishes against wishes.
- **Fix or workaround:** eviction for a read is all or nothing, and a wish evicts another wish only `prefetch_margin` (32 m) farther away (engine/stream/manager.ctx). The same walk: 830 loads, 343 MiB read; the collision manager at 4 MiB went from 3 721 loads to 72.
- **Suggested real fix:** PLAN's Assets names the rule: "a prefetch never evicts another prefetch nearer than a margin; eviction for a read frees all it needs or nothing".

## 11. Backslashes in heredoc edits
- **Area:** toolchain.
- **What happened:** Python heredocs run through the shell tool turned `\n` inside ctxlang string literals into real line breaks ("unterminated literal"), three times. The slice's top friction 18, again.
- **Fix or workaround:** the Edit tool for any text with a backslash; a script file that builds `chr(92)`.
- **Suggested real fix:** none in the language.

## 12. SLICE_EXE means nothing to a trial's topic
- **Area:** plan.
- **What happened:** WORLD_DESIGN.md's Tests: each topic honours SLICE_EXE and SLICE_LOGS. stream.sh never runs the game; its program is stream_demo.
- **Fix or workaround:** as terrain.sh: the demo builds to `$SLICE_LOGS/stream/stream_demo.exe`, logs beside it; SLICE_EXE is named as not run.
- **Suggested real fix:** WORLD_DESIGN.md says a topic that runs no game builds its tool under `$SLICE_LOGS/<topic>`.
