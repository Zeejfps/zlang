# Sharing between tasks: design

Status: **replaced** by [task-rule.md](task-rule.md), and kept for its reasons. What it built was
places shared in the caller's frame, checked by following what every task borrows: `alone`, shared loans,
contracts on `mut` fields. Tasks are given copies and handles now, and none of that is in the language
(spec §15, Tasks). Its section numbers are the old spec's.

## Why

ctxlang checks what a task borrows (spec §15, Tasks, rules 7 to 11): a place a task takes through
a `mut` field is its alone while it runs, and a local it reads can't be written meanwhile. That
covers "a task has this alone" and "tasks read this together", not **mutable state that several
running tasks and their starter use at once, under a lock**: a counter, a queue, a WebSocket's
sending side, zultree's server state (zultree/DESIGN.md §4.10). Today that is written through a
pointer taken before the start, which nothing checks (spec §15, Tasks, rule 9): a data race
through it is undefined behaviour that no one operation marks (§13, rule 3).

Goals:

- Such state is reached only through its type's synchronised operations, checked, with no pointer
  in the program.
- It outlives every task that uses it (the existing loan rules).
- The compiler names no std declaration (std-independence.md): the language gives general pieces,
  std builds the lock, as loan holders let std build tasks.
- Pointers stay the unchecked way, and the only way a data race comes about.
- Not goals: deadlock freedom (a deadlock is a bug, not undefined behaviour), lock-free structures
  in user code, destructors.

## What other languages learned

- **Rust**: `Mutex<T>` owns its data and `lock()` gives a guard; the type system marks what may be
  shared (`Sync`), and the library's `unsafe impl Sync` is the trusted part.
- **Clang's thread-safety analysis**: `GUARDED_BY(mu)` on fields, checked at each access; escapes
  through pointers aren't followed.
- **Ada's protected objects**: the state's own operations run under its lock, and entries wait on
  a barrier, a condition of the state re-evaluated after every operation, so there is no condition
  variable to misuse.

ctxlang takes Rust's split (the language says what may be shared, a trusted module says how) and
Ada's interface (operations run under the lock; waiting is on a condition of the state).

## 1. Contracts follow `mut` fields (§14, general)

Today a function may store a `mut` field's address, or what it holds, in another field's place
without its contract saying so (§14, Escape check, rule 4), one of §13 rule 3's sources of
undefined behaviour. That exemption goes.

1. What a function keeps of a `mut` field is part of its contract, in two parts:
   `mut x: T into y` (it may store what x holds in y's place or where y points: the caller checks
   the origins of what its argument holds) and `mut x: T &into y` (it may store x's place or a
   place in it: the caller checks that its place outlives what y reaches). Storing x's place in x
   itself is the reflexive `&into x`, an effect like any other: the caller's origins for the
   place it passed then include that place. A store through a pointer that merely starts from x
   (`x.p.q = &x.n`, where `x.p` points elsewhere) stores into another place: it is never
   reflexive, so `&into x` can't let a short-lived address into memory x doesn't own.
2. Inferred through the calls a body makes; a written contract is held to exactly.
3. Lending is a keep: `into h` / `&into h` for a loan holder field h is a loan (§15, Tasks, rules
   7 and 10). These effects survive a function's conversion to a value and a partial bind: a
   function type must write them, and a fn whose summary has them isn't a value of a type that
   doesn't. §15, Tasks, rule 7's written `into` and `ends` (std's starts and waits) stay what they
   are: unchecked declarations, never used as values; an ordinary wrapper that calls one has an
   inferred summary, checked as any.
4. A function type says where a value of it may keep what it captures, among its own `mut`
   fields: `&fn{ mut value: T } -> R captures into value`. For a bind, by where a store's source
   and destination are:

   | Source | Destination | Rule |
   |---|---|---|
   | unbound | unbound | the type's own field contracts |
   | unbound | captured | the type must write `mut x: T into captures` (else an error) |
   | captured | unbound | the type must write `captures into y` |
   | captured | captured | checked at each call of the value, as today |

   A bind whose fn lends a captured field into a captured handle is an error; a start's own
   `run`, lent into the start's handle field, isn't such a bind.

   `into captures` (added after step 1's review) says the function may keep what its argument
   for that field holds in what the value captures. A call through such a value is checked
   against the actual captured destinations, known where the bind was made; a fn that receives
   such a value and calls it carries the effect in its own contract (what it passes is kept into
   its fn-valued field's captures), so its callers check it against the bind they gave. It
   survives conversion and rebinding. Captured handles stay refused: a loan into a captured
   handle has no destination a type can name.

## 2. `#shared` types (§15, Tasks, new rules)

1. `#shared` on a struct makes a **shared type**. Only a place whose type is a shared type is ever
   shared; a struct holding one isn't, and its shared field may be shared on its own.
2. A shared type is declared in a module (§10); one its `api.ctx` exports is restated opaque
   there, keeping the attribute, and one it doesn't export is the module's own. Its module's
   functions are its only operations and are trusted to be race-free as public operations:
   declaring one is an unchecked declaration (§13, a new row), which `build::deny_unchecked`
   denies outside the directories it names.
3. Outside its module, a value of a shared type, or of a type holding one, is never read whole,
   assigned, compared, passed to a read-only field, or returned. It comes into being as a call of
   its module's (a constructor) that initializes the place the call is written for: a `let mut`'s
   initializer; a field of a struct literal or an element of an array literal that is itself such
   an initializer, nested to any depth; and, inside the module, `return` of a literal of it or of
   another constructor's call (forwarding). A constructor's `E!T` is the one union whose payload
   may be one: its success goes to its place through `try` (`let mut s = try websocket::connect{
   ... }`), and is never held as a union. On its way there the value may be moved (a result, a
   `try`'s success, a literal's field are copied into the place as any value is): the module
   makes its representation valid to move until it is first used, as `mutex::make` already
   does, part of the trusted declaration. Once it is in its place and used, nothing moves it.
   (Decided at step 2's review, instead of construction in the caller's place in lowering.) It has no zero value outside its module and isn't an optional's or union's
   payload or a pointer's target there. It may be a generic
   argument where the instantiated body neither copies nor moves it.
4. **Access modes**, part of signatures and so of function types, binds, generic substitution, api
   restatements and summaries: a `mut` field of a shared type is a **shared access**; `alone`
   after its type is an **exclusive access**. An owner gives its place to an exclusive access
   while no loan of it lasts; an exclusive parameter passes its access on; a shared one never
   upgrades. A `mut` field of a type holding a shared type is exclusive over all of it.
5. **Shared loans.** In a lent bind, `&p` given to a shared access is a shared borrow. Shared
   borrows coexist across tasks. While any lasts, the lender may give `&p` only to shared
   accesses (calls and more starts). A hold and a shared borrow of overlapping places conflict.
   Rule 10's summaries keep the kind. The handle can't outlive p (rule 8).
6. **No destruction.** The language destroys no shared value: its memory goes with its place. A
   failure partway through building a value abandons what was built (a leak of what it owns, never
   unsound); a constructor that acquires something and then fails releases it itself. A shared
   type that owns a resource offers an exclusive release, which its owner calls once its tasks
   end, and which its module makes safe to call once and harmless to follow.
7. Errors name no std declaration. Friction 77's note becomes: give it a `#shared` type (§15,
   Tasks), or take a pointer before the start (unchecked).

## 3. std: one concurrency module, and `sync`

std's concurrency code becomes one module, `std/task/` (task, thread, mutex, condition and the
new sync), with one `api.ctx`: std's first module boundary, friction 55's way for the rest. The
wait list and the task-table access it needs are inside it and not in the api. Its api's `sync`:

```ctx
namespace sync {
    #shared
    type Guarded(T)

    type Action(T, R) = &fn{ mut value: T &into value } -> R captures into value

    fn make(T) { mut threads: Threads, value: T } -> Guarded(T) from value
    fn with(T, R) { mut guarded: Guarded(T) &into guarded, run: Action(T, R) into guarded } -> R from run
    fn when(T, R, E: error) { mut threads: Threads, mut guarded: Guarded(T) &into guarded, ready: &fn{ value: T } -> bool, run: &fn{ mut value: T &into value } -> E!R captures into value into guarded } -> error(E, task::cancelled, task::deadline_passed)!R from run
    fn get(T) { mut guarded: Guarded(T) } -> T from guarded
    fn swap(T) { mut guarded: Guarded(T), next: T into guarded } -> T from guarded and next

    #shared
    type Atomic(T)        // T an integer, bool, enum or pointer, as the builtins take

    fn atomic(T) { value: T } -> Atomic(T) from value
    fn load(T) { mut atomic: Atomic(T) } -> T from atomic
    fn store(T) { mut atomic: Atomic(T), value: T into atomic }
    fn exchange(T) { mut atomic: Atomic(T), value: T into atomic } -> T from atomic and value
    fn compare_exchange(T) { mut atomic: Atomic(T), expected: T, desired: T into atomic } -> ?T from atomic and desired
    fn add(T) { mut atomic: Atomic(T), value: T } -> T from &atomic and value
    fn subtract(T) { mut atomic: Atomic(T), value: T } -> T from &atomic and value
    // each also _relaxed, _acquire, _release, _acquire_release where the builtin has it
}
```

`Atomic(T)` takes a pointer too (decided at step 3, once step 3d made the escape check follow
the atomics): what a store keeps is checked as `into atomic` says, and what a load gives holds
what the atomic holds. The atomic access guards the pointer itself, not what it points to.

These are the contracts std/task/api.ctx has, which an api is held to exactly (§14, rule 6):
some say more than the operation needs, because the body's inferred contract does. `swap`'s,
`exchange`'s and `compare_exchange`'s results may come from what was stored (`and next`, `and
value`, `and desired`), and `add`'s and `subtract`'s, integers only, from the atomic's place
(`from &atomic`). Each is sound, only wider than a hand-written one would be.

- `Guarded(T)` guards T's own bytes. What T reaches through a pointer or slice is shared as any
  pointer's target, unchecked; `get` and `swap` copy T. A T whose parts point at each other (a
  list over an arena in T) is set up in place after `make`, inside `with`.
- `with` runs `run` under the lock, then wakes the waiters, on every path, failures included
  (nothing rolled back). `when`, on every round, its first and each after a wake, checks
  cancellation and the deadline first, then `ready`; it waits until `ready` holds, then runs as
  `with`. `ready` must depend only on the value. Taking the lock isn't cancellable; callbacks are
  to be short and never wait.

**Inside the module** (not in its api):

- `Monitor`, a `#shared` type of the module: `{ lock: mutex::Mutex, first: u32, generation: u32,
  changed: condition::Condition, waking: task::Waking }`, the wait list bound to its own lock.
  `Guarded(T)` is `{ monitor: Monitor, value: T }`. The table work (linking slots, signalling
  their cancel objects) is in task's namespace, whose capability statics it reads; Monitor's
  functions call it.
- The list chains task slots by id and generation through a **dedicated** link field of each slot
  (not the group's `next`/`prev`, not `waiting`).
- `wait`, under the lock: reset the task's cancel object; acquire-read its flag: if set, signal
  the object again, fail `cancelled`; check the deadline: if past, fail `deadline_passed`; link
  the slot; unlock; wait on the cancel object (time left); lock; then the exit: **unlink, reset,
  acquire-read the flag, if set signal again and fail `cancelled`**; return (a possibly spurious
  wake: the caller checks `ready` again). Every return holds the lock and has unlinked. Outside a
  task it waits on `changed` with the time left before the deadline.
- `wake_all`, under the lock: signals each linked slot's cancel object and broadcasts `changed`;
  keeps no slot reference past the lock. A slot can't end while linked (its task must lock to
  unlink), so a generation that doesn't match is an invariant failure: a panic.
- `task::Waking`, a capability `Threads` includes: what `wake_all` needs, `task::State` (the
  table) and `os::Events` (the layers' `event_signal`/`event_reset` take that narrower one).
  `make` stores a copy in the monitor, so `with` and `swap` take no capability.
- `Guarded` and `Atomic` need no destruction on std's backends: Windows' slim lock and condition
  variable need none; glibc's and macOS's pthread mutexes and conditions, initialised statically,
  hold nothing out of line. A backend whose primitives need it gives `Guarded` an exclusive
  release.

## 4. websocket and zultree

- A connection is `struct Socket { receiver: Receiver, sender: Sender }`, built in place by
  `accept`/`connect` (`let mut s = try websocket::connect{ ... }`). `Receiver` is ordinary, held
  by the one receiving task: "one task receives" is checked. `Sender` is a `#shared` type of the
  websocket module, built on the public `sync::Guarded`: `{ state: sync::Guarded(SendState),
  stream: http::Stream }`; a send claims the stream with `sync::when{ ready = is_free{ _ }, run =
  claim{ _ } }`, writes the frame outside the lock, and releases it with `sync::with`; the
  websocket module is trusted for that protocol (2.2). `receive{ &net, &threads, receiver =
  &s.receiver, sender = &s.sender, into }`. (Built at step 4: `std/websocket/` with its api.ctx;
  sockets take `mut threads: Threads`, as `sync::make` and `sync::when` do; the stream is read
  through the sender, so `Receiver` holds none; `Receiver` is ordinary but uncopyable: it holds a
  private shared marker, `ReceiverMark`, which only `accept` and `connect` make, so a copy or a
  hand-built one can't be a second receiver; the marker holds the socket's stream, which
  `receive` checks against the sender's, panicking for another socket's; nothing needs
  freeing.)
- zultree's server: per connection the reading task holds `&socket.receiver`; the sending task and
  any task pushing events share `&socket.sender`; every connection task shares `&server`, a
  `sync::Guarded(State)`; the sending task waits with `sync::when`.

## Order of work

Each step is built, reviewed, committed and the bootstraps refreshed before the next.

1. **Contracts follow `mut` fields** (section 1): spec §14 and §5, ctxc's inference and checks,
   capture effects for binds, the cases. Done when every rule of section 1 has a case, the
   suite passes, and the code that relied on rule 4's exemption is fixed or says its contract.
2. **`#shared` types** (section 2): spec §15, §13, §10; ctxc's attribute, `alone`, construction in
   place, the no-copy rule, shared borrows in the loan walk, errors; friction 77's note. Done when
   each rule has a case, with a shared type of a test module's own.
3. **std's concurrency module and `sync`** (section 3), in three parts, since each needs the
   bootstraps to know what the next uses: 3a, std's folders with an `api.ctx` are modules (done);
   3c, two compiler prerequisites `sync` needs, an error set that names a generic error parameter
   (`error(E, task::cancelled)!R`, for `when`) and `@atomic_*` on a generic `T`, checked at each
   instantiation as `==` is (for `Atomic(T)`); 3b, the module itself: `std/task/` with its api; Monitor, Guarded,
   Atomic; task's Waking and slot link; os::Events. Done when its tests cover `with`, `when`
   (cancelled, deadline, a wake), `get`, `swap` and `Atomic` across tasks, and std's tests that
   shared through pointers use `sync`.
4. **websocket's Receiver and Sender** (section 4). Done when websocket's tests pass with a reader
   and writer task each, written without a pointer.

## Testing

Each rule's case is in tests/cases, as the language's are (a compile error at its place, or a
program's output); `sync`'s and websocket's tests are std/tests'. The monitor's wait gets tests
that race a wake against a cancel and a deadline, many times over, and check that a stop is never
lost (a later blocking call still sees it).
