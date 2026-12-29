# No races by what a task may receive, and memory checked in debug runs

Status: agreed on 2026-12-28, built and merged on 2026-12-29. **State** at the end says what was built and checked. Decisions the user hasn't seen are marked **[new]**.

## Why

ctxc works out, for every function of a program, what it keeps of its arguments, and from that what a local's address
may reach and what a task borrows. That costs a lot and misses the common mistakes.

- About half of the time of `ctxc check` on KOTOR is that work: 1.0 s of 2.0 s, on Linux. The walk over tasks itself
  takes under 8 ms.
- 529 of the 1,832 compiler errors in agentbench's 300 ctxlang changes were a contract that didn't match its body. 14 were
  about a local's address.
- It doesn't see a block used after it was freed, nor an arena's after a `reset`.
- It doesn't look through pointers (spec §15, Tasks, rule 9). Two tasks adding to one counter through a `*mut` pass `ctxc
  check`, and gave 197,599 instead of 400,001.
- Of the 11 places in engine, kotor and serve that start a task outside tests, 10 pass such a pointer.
- Nothing in lowering uses the results: ctxc's own C is the same, byte for byte, without them.

ctxlang has no state at top level, so a task reaches only what its start gives it. That is the one place to look.

## 1. What enters a task

1. A **sent** type is one of:
   - a type without pointers: numbers, enums, and arrays, optionals, structs and unions of sent types
   - a capability that isn't thread-bound
   - a `#shared` type (section 2), whatever it holds
   - `[]T`, `strlit` and `cstr`, read-only, with `T` sent
   - `&thread fn`, whose bind was checked the same way

   So `*T`, `*mut T`, `[]mut T` and `&fn` aren't sent, nor is anything that holds one.
2. Every field that a `&thread fn`'s bind gives has a sent type. A `mut` field is given a capability or nothing: the
   place of a local can't be lent to a task. The error is at the bind, names the field and the pointer in it, and says
   what to write.
3. **What is sent is copied.** `@record_copy` copies the bytes of the read-only slices too, as deep as they go, and the
   records of the `&thread fn`s among the fields, into the memory the backend gave. The starter may then change or free
   its own.
4. **What a task returns** holds no read-only slice or pointer **[new]**: it could point into the task's copy, which is gone. A
   `[]mut T` is fine: whoever holds one owns it. The text in an error it fails with, `[]u8` or `cstr`, is copied and kept for as
   long as the program runs, equal texts once.

This is a check of types at one expression. It needs nothing of any function's body.

## 2. Shared state is a handle

1. `#shared` on a struct says that its values may be sent though they hold pointers, and that its module's functions make that
   right, whatever tasks call them at once. It is an unchecked declaration, as now. Such a value is copied like any other.
2. Rules 12 to 18 of spec §15, Tasks, go: built in place, never copied, `alone`, shared loans.
3. `sync::Guarded(T)` and `sync::Atomic(T)` become handles, a pointer to a block of std's and the block's generation:

```text
let hub = try sync::make(Hub){ &threads, value = Hub{ .. } }
defer sync::free{ guarded = hub }
task::start{ &threads, task = &t, run = work{ hub, _ } }
sync::with{ guarded = hub, run = add{ n = 1, _ } }
```

4. Blocks are never given back to the system, and a block's lock and generation stay where they are when it is used again.
   Each operation takes the lock, then compares generations. A handle whose value was freed **panics**.
   An `Atomic` has no lock: one freed at the very moment another thread uses it can touch another atomic's value. Its
   blocks hold atomics only, so nothing else can be hit.
5. `make` fails with `alloc::out_of_memory`, as everything in std that allocates does **[new]**.
6. `R` of `sync::with` and `sync::when` must be sent. It is a constraint on a type parameter, `R: sent`, beside
   `E: error`.

## 3. Handing memory over [new]

Engine's reader gets a buffer to read into, and its builder a job to fill, through a queue under a lock. 13 functions of
zultree copy text out of the hub into the caller's heap and return it as `[]mut u8`. Both are right, and neither is sent.

`sync::own{ value }` gives a `sync::Owned(T)`, a `#shared` struct, and `sync::take{ owned }` gives the value back. Whoever
writes `own` says that nobody else uses the memory from then on. It is the one unchecked way to pass a writable pointer, it is in §13's
table, and `grep` finds it.

## 4. Splitting work

```text
fn each(T, E: error) { mut threads: Threads, items: []mut T, run: &parallel fn{ mut item: T } -> E! } -> E!
```

1. Runs `run` on every item, on as many threads as there are processors, the caller's among them, and returns when all have
   ended. The first failure cancels the others and is returned.
2. `&parallel fn` **[new]** is a function value that several threads may call at once while the one that lent it waits. Its bind
   may hold capabilities, shared types, and whatever only reads: `[]T` and `*T` of the caller's memory, uncopied. It may not hold a
   way to write: no `*mut`, `[]mut` or `mut` place.
3. A task writes through its item only. That two items hold slices of the same memory isn't checked.

## 5. Memory, checked in debug runs

`ctxc run`, `test` and `exe` take `--check-memory`. Without it nothing changes and nothing is paid.

1. **Heap.** A freed block's address isn't given out again, and its pages can't be read or written. An access stops the
   program with where it was, where the block was made and where it was freed. A second free, and a free of what no heap gave out, panic.
   What is still live at the end is listed.
2. **Arena.** `reset` and `restore` do the same to what they free, so later allocations are at new addresses.
3. **Stack.** Locals whose address is taken live in memory of their own, whose addresses aren't used again. A pointer to one
   whose function has returned stops the program.

Pages are 4 KB. What shares a page with something live is filled with 0xDD instead, and reading it gives that.

## 6. What goes

- Contracts: `from`, `into`, `&into`, `fresh`, `captures`, `ends`, and `alone`.
- Inferring what functions keep, following locals' parts, and what tasks borrow. `#loan_holder` stays, for the handle's
  rules about where it may be and for its scope's end, which waits for its tasks.
- A summary's use in split borrows and argument order stays: they say what a call means, not what outlives what.

What stays of the escape check is within one function, and needs nothing of any other: `return` of `&x`, of `x[..]`, of an array
literal on the stack, of a literal or a branch that holds one of these, or of a local that was last given one, where `x` is a local
or a read-only field (spec §14, Addresses of locals).

The parser knows the old words, and says that a signature doesn't say what a function keeps; `ctxc check --fix` removes them.

## What can still go wrong

- A pointer kept from inside a `Guarded`: by whoever filled it, by a `run` that stores it in what it captured, or by one that returns a
  `[]u8` of the value's own memory rather than of a copy. `R: sent` lets a read-only slice through, since most that are returned are copies.
- Items of `task::each` that hold slices of the same memory.
- `sync::own` of memory that somebody still uses.
- C code and `@cast`.
- A local's address stored where it outlives the local: found by `--check-memory`, if the code runs.
- Deadlocks.

## Order

New rules first, then the programs, then the old checks, so that tasks are never unchecked. Each step passes the whole
suite before the next.

- [x] 1. The language: `R: sent`, the rule for `&thread fn` (behind a switch until step 4), `&parallel fn`, the copy of what is sent.
- [x] 2. std: `Guarded` and `Atomic` as handles, `Owned`, `task::each`, `websocket`.
- [x] 3. The programs: ctxc, engine, kotor, serve, ui, zultree, zultree2.
- [x] 4. The rule is on for every program.
- [x] 5. `--check-memory`: heap, arena, stack.
- [x] 6. The old checks go, and their syntax, spec sections and test cases.
- [x] 7. spec.md, quickref, internals.md, sharing.md and simplify.md say what is so now. Check times measured again.

## State

- **Step 1** is built: ctxc/check_sent.ctx is the rule, and the copying is in lower.ctx (`carry_*`), emit_c.ctx (`carry_record`) and
  ctxrt.c (`ctx_carry_*`). The suite passed with it: 2,938 cases, as before it.
- **Step 2** is built: std/task/sync.ctx, `task::each` in task.ctx, std/websocket (a receiver is a handle too, and two tasks that
  receive from one at once panic; `websocket::free` ends a socket's two sides). `tls::ClientConfig` and `ServerConfig` are `#shared`. std's
  own tests pass: 34 of sync and websocket, 2 skipped.
- **Step 3**: every program in the repository is converted, and their tests give what main's give: engine/slice 146 passed, nav_tool
  81, stream_demo 17, kotor 13, mixtest 49, and all of zultree's and zultree2's (1,300 or so). serve is as fast as before.
- **Step 4**: `SENT_RULE` is on. With it on, the walk over what tasks borrow is off: it took a task to read the caller's memory, and
  a task has a copy now.
- **What the text of an error is made of** changed from the plan: an error that a task fails with may hold `[]u8` and `cstr`. The text is copied and
  kept for good, the same text once (ctxrt.c, `keep`), since errors with a `why: []u8` are everywhere. A success still can't.
- `&parallel fn` may hold a pointer to a struct of capabilities alone (`*mut heap::Heap`), and may itself be given to a task by
  whoever waits for that task, as `task::each` does.
- **Step 5** is built: ctxc/rt/ctxcheck.c, std/checked.ctx with std/os/checked/on.ctx in its place in a checked program, `check_memory` in
  drive.ctx, and `checked` in emit_c.ctx (every function has a frame, a pointer's use notes where it is, and a local whose address is taken is
  `(*lNp)`, in memory of its own). std's, engine's, kotor's and zultree's tests pass under it, with nothing found. It costs little: nav_tool's tests take 1.8 s with it,
  and ctxc checks kotor in 6.7 s. 
- **Step 6** is done. check_safety_escape.ctx, check_safety_parts.ctx, check_safety_tasks.ctx and check_shared.ctx are gone, and the
  contracts' syntax: about 10,400 lines of ctxc less, 1,100 more. What a call's `mut` arguments and bound functions hold (spec §3.1)
  is in check_holds.ctx, and `points_at` in check_statements.ctx is what is left of the escape check. Every source in the
  repository was converted with `ctxc check --fix`; files that a build program reads first (`build::declarations`) had to be
  edited by hand, since its errors have no fixes.
- **The test cases** of the old rules are deleted: BorrowContracts, most of SharedTypes and TaskLanguage, and the
  cases of an escape through a call or a store. New ones are in Sent, CheckMemory, Fixes/gone_contracts and Safety/returned_addresses.
- **Found on the way**, and in main too: `ctxc build` stopped at a generic function whose `!T` had a `T` that was itself a result. Fixed
  (lower.ctx, `coerce`; the case Errors/a_result_in_a_result).
- **Step 7** is done: spec.md, quickref, internals.md, and the notes in docs/todo that rested on the old rules.
- **The whole suite passes**: 2,782 cases, 2,776 passed, 6 skipped, on Windows; Net/tls_shared_stream failed once and passed when run again:
  its reader can see the peer's close before its own side's, in main too, about 1 run in 50 when the machine is busy.
- **Check times**, best of 4 on Windows: KOTOR 0.87 s (main 2.3 s), engine/slice 0.89 s (2.0 s), ctxc's own source 0.39 s (3.3 s).
- **`--check-memory` on Linux** gives the same reports as on Windows, and std's tests pass under it: 95 passed, 6 skipped.

## Left

- `--check-memory` on macOS: written, not tried.
- The branches zultree3 and zultree3-term use the old `sync`, `websocket` and contracts, and need the same conversion when they
  are merged.
- `#loan_holder` is named for loans, which are gone. `#task_handle` would say what it is. Not changed.
