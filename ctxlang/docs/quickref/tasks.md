# Tasks and shared state

Running work on other threads, groups, values under a lock, atomics (§15, Tasks). Part of the [quick reference](../quickref.md); §
numbers are sections of [spec.md](../spec.md).

A task's handle, `task::Task(R)` or `task::Group` (§15, Tasks, rule 4), is a `let mut` declared
without a value, `let mut t: task::Task(!u64)`, or with its literal, which gives its `#setting`
fields and leaves the rest zero, `let mut g = task::Group{ .. }`. It is never assigned, copied,
returned or kept in a struct, only passed to a `mut` field, `task = &t`.
`task::start{ &threads, task = &t, run = load{ &fs, path, _ } }` lends what the bind borrows
until `task::wait` ends it, or the handle's scope does, which cancels and waits.
What several tasks and their starter use at once is a **shared type**'s place (§15, Tasks,
rules 12 to 18): a struct with `#shared`, declared in a module whose api.ctx says
`#shared type Counter`, and reached only through its module's fns, which are trusted to be
race-free (an unchecked declaration). Outside its module it is built in place,
`let mut c = counter::make{ ... }` (`try` for a `E!T`), and never copied, assigned, compared,
returned, passed read-only, zeroed or pointed to. A `mut` field of it is a shared access, and
`mut c: Counter alone` an exclusive one; `&c` given to shared accesses in starts is borrowed
shared, so the starter and other tasks keep giving `&c` to shared accesses until the waits, and
an exclusive access takes it once no loan lasts; a shared access never becomes exclusive. std's
are `sync`'s (§17): `let mut count = sync::make(u64){ &threads, value = 0 }`, a value under a
lock, reached by `sync::with{ guarded = &count, run = add_one{ _ } }` (`run` gets
`mut value: T` under the lock, then the waiters wake), `sync::when{ &threads, guarded = &count,
ready = is_done{ _ }, run = take{ _ } }` (waits until `ready` holds of the value; fails with
`task::cancelled` or `task::deadline_passed`), `sync::get` and `sync::swap` (copies); and
`let mut n = sync::atomic(u64){ value = 0 }` with `sync::add(u64){ atomic = &n, value = 1 }`,
`load`, `store`, `exchange`, `compare_exchange`, and their `_relaxed`, `_acquire` and `_release`
forms. Callbacks are short and never wait. The
unchecked way is a pointer taken before the start, `let p: *mut Shared = &shared`, which both
use under a mutex or with atomics (`run = bump{ shared = p, _ }`); an array through a slice of
it. Places through a pointer or a slice aren't checked (§15, Tasks, rule 9).
A group's first failure cancels the others; `let mut g = task::Group{ failures =
task::Failures::keep, .. }` keeps them instead, at most `kept` at once (0 for 64),
for `task::wait_failure{ &threads, group = &g }` (the oldest, or null once the group is empty) and
`task::wait_all_failures(S){ &threads, group = &g, realloc, &heap }` (all of them, in a slice the
caller frees); `task::count_dropped` counts those past the bound.
