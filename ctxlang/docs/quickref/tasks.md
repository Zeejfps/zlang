# Tasks and shared state

Running work on other threads, groups, values under a lock, atomics (§15, Tasks). Part of the [quick reference](../quickref.md); §
numbers are sections of [spec.md](../spec.md).

<!-- context:
use std::{Fs, Threads, fs, sync, task}
struct Totals { files: u32, bytes: u64 }
struct Row { sum: u64 }
fn tasks { mut fs: Fs, mut threads: Threads, rows: []mut Row, source: []u8 } -> ! {
    ...
}
fn add { mut value: Totals, bytes: u64 } {
    value.files = value.files + 1
    value.bytes = value.bytes + bytes
}
fn measure { mut fs: Fs, path: []u8, totals: sync::Guarded(Totals) } -> !u64 {
    let size = try fs::size{ &fs, path }
    sync::with{ guarded = totals, run = add{ bytes = size, _ } }
    return size
}
fn note { mut fs: Fs, path: []u8, totals: sync::Guarded(Totals) } -> ! { _ = try measure{ &fs, path, totals } }
fn fill { mut item: Row, source: []u8 } -> ! { item.sum = @as(u64, source.len) }
fn main {} {}
-->
```ctx
// One task, and its result.
let zero: Totals
let totals = try sync::make{ &threads, value = zero }             // a value under a lock
defer sync::free{ guarded = totals }
let mut t: task::Task(!u64)
task::start{ &threads, task = &t, run = measure{ &fs, path = "a.txt", totals, _ } }
let size = try task::wait{ &threads, task = &t }

// Tasks that end together: the first failure cancels the others.
let mut g = task::Group{ .. }
for path in ["b.txt", "c.txt"] { task::start_in{ &threads, group = &g, run = note{ &fs, path, totals, _ } } }
try task::wait_all{ &threads, group = &g }

// Every item of a slice, on all processors.
try task::each{ &threads, items = rows, run = fill{ source, _ } }

let all = sync::get{ guarded = totals }                          // a copy, under the lock
```

- **A task has a copy of what it is given** (§15, Tasks, rules 3 and 7): numbers, structs, `[]u8` and
  other read-only slices with their bytes, capabilities (`&fs`, shared), named functions,
  `&thread fn`s, and the handles below. The starter may change or free its own at once.
- **It can't be given** a `mut` field, a `*T`, a `*mut T` or a `[]mut T`: two tasks could write the
  same memory. The error is at the bind and names the field. Instead:

  | You want | Write |
  |---|---|
  | a result back | return it: `task::Task(!Stats)`, `task::wait` |
  | several tasks to add to one value | `sync::Guarded(T)`, or `sync::Atomic(u64)` for a number |
  | to fill parts of one array | `task::each`, an item for each part |
  | to hand memory over for good | return a `[]mut T`, or give it with `sync::own` |

- **What a task returns** may not hold a `[]T` or a `*T` (rule 8): return a `[]mut T` that the caller
  frees, or a value without pointers. The text in an error is fine: it is kept.
- **`sync::Guarded(T)`** is a handle: pass it by value, `totals`, and copy it as you like. `sync::with`
  runs a function on the value, `mut value: T`, under the lock and gives what it returns;
  `sync::when{ &threads, guarded, ready = is_done{ _ }, run = take{ _ } }` first waits until `ready`
  holds of the value, and fails with `task::cancelled` or `task::deadline_passed`; `sync::get` copies
  the value out and `sync::swap` puts another in. Free it once, with `sync::free`, after the tasks end; using it later
  panics. Callbacks are short, never wait and never use the same `Guarded`.
- **`sync::Atomic(T)`**, a number, `bool` or enum: `let n = try sync::atomic(u64){ &threads, value = 0 }`,
  `sync::add{ atomic = n, value = 1 }`, `load`, `store`, `exchange`, `compare_exchange`, and their
  `_relaxed`, `_acquire` and `_release` forms; `sync::free_atomic`.
- **`sync::own{ value = buffer }`** hands memory over unchecked: the task takes it with
  `sync::take{ owned }`, and whoever gave it leaves it alone, or everybody only reads it. Use it for a
  big buffer that a copy would cost too much of, and say in a comment who owns it.
- **`task::each`** waits, so `run` may read the caller's memory uncopied. Its items must not hold
  slices of the same memory.
- **A handle**, `task::Task(R)` or `task::Group` (rule 4), is a `let mut` declared without a value, or with
  its literal, `task::Group{ failures = task::Failures::keep, .. }`. It is never assigned, copied,
  returned or kept in a struct, only passed to a `mut` field, `task = &t`. Where its scope ends, a task
  still running is cancelled and waited for.
- A keep group (`failures = task::Failures::keep`) cancels nothing at a failure, and holds at most `kept` of them (0 for 64), for
  `task::wait_failure{ &threads, group = &g }` (the oldest, or null once the group is empty) and
  `task::wait_all_failures(S){ &threads, group = &g, realloc, &heap }` (all of them, in a slice the
  caller frees); `task::count_dropped` counts those past the bound.
- **A shared type of your own** (rule 10): `#shared` on a struct in a module, whose functions you make
  right for many threads at once. It may hold any pointer, and nothing checks it. Rarely needed: a
  struct that holds a `sync::Guarded` may be given to tasks as it is.
