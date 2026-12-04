# Language friction

Where ctxlang got in the way: while writing ctxc, and while porting KOTOR (kotor/). Each entry is
evidence for a spec or std change: what was wanted, what was written instead, and how often.
Resolved entries are removed, saying which commit fixed them; git history has them.

Entries are ranked by how often they are hit: first by how many of the 17 write-ups this file
merges hit them, then by how many sites they cost. The write-ups are ctxc's own list and the
KOTOR port's, by subsystem: **ctxc**, **glspike** (the platform and GL spike), **engine** (world,
routines, scene, saves), **data** (resources and formats), **audio**, **dialog**, **gui**, **hud**
(HUD and in-game menus), **chargen**, **minigames**, **models**, **render**, **rules**,
**screens**, **script** (NCS and the VM), **video** (Bink) and **walk** (walkmeshes). Counts are
as the write-ups gave them.

## Ranked

1. **Punning `&x` needs the callee's field name.** `next{ &fs, &movie }` for a field `m` is "has
   no field `movie`", and `deal_hand{ &g.rng, &g.player, deck }` for a field `side` the same for
   `player`. Written `m = &movie`, `side = &g.player`. A library whose fns take `mut p: Panels`
   makes callers name their value `p`. *Partly:* a place's last name puns (`&g.rng` fills `rng`,
   `w.d` fills `d`: spec §3, rule 6), which was most of it, and the error says what to write
   ("`next` has no field `movie`: write `m = &movie`", from the fields nothing supplies), and
   `ctxc check --fix` applies it (80510973), so each fix is mechanical. A scan of the `field = x`
   items left (about 68,000) split them: about 25% are utility fns' slot names,
   about 50% role names, written out by design (`id = who`, `got = ...`, `src`/`dst`), and about
   25% one type with two names in one package (`panel = p`, `heap = h`). The quick reference's
   convention, one name per type in a package, and KOTOR's renames (a panel is `panel`, a routine
   `routine`, `Ingame`'s Gui `g`, rulescheck's defender `def`, the tools' heap `heap`) cut that
   last part, and so did the engine's and ui's after the UI transition (the Ui is `ui`, the Vk
   `vk`, a heap `heap`, a Pos `pos`). Left: the role names, which `--fix` writes; ctxc's `t = ty`,
   `e = x` and `d = decl` (about 850), which are roles or settled field names (`Expr.ty` fed to
   `t` params, `neg{ e = x }` beside an outer `e`), not one type with two names; and fns that hold
   two of a type, as KOTOR's tools with an arena named `heap` beside the heap `h`. *Hit by 12:* ctxc
   (about 30, and
   `mutex::lock{ &shared.lock }`), engine (about 40), data (about 40), dialog (about 36), gui
   (about 25), hud (about 40), chargen (4), minigames (about 46), rules (about 40), screens (about
   15), script (8), video (8).

5. **Sources come by directory, and a directory is one flat namespace.** `build::add_sources`
    takes a directory and `build::exe` one without its subdirectories, so a tool can't pick one
    file (the dialog panels and lip sync moved to directories of their own), and one half-written
    file breaks every build that adds its directory (each rules agent built from a private copy).
    A directory's files share one namespace with no file-private names, so two agents writing
    `put_*` helpers coordinate names by message; a file can't keep private state either, so every
    cache goes in `World`, the file every agent needs. *Partly:* a namespace may now span files
    (spec §10, rule 4; 2540d389), so a big one such as `mdl` can be split; and a folder with an
    `api.ctx` is a module (spec §10, Modules), whose hidden helpers are its own, so two agents'
    `put_*` don't clash, and whose state is in a capability whose statics only it reaches.
    Choosing single files remains. *Hit by 5:* engine (2), dialog (2), models, rules, script.

7. **Signed and unsigned integers don't mix in arithmetic.** Game data is signed (-1 for none,
    modifiers) and lengths and counts are `usize`, and neither widens to the other: a `usize`
    going into an `i64` payload is `@as(i64, f)`. That stays by design: a sum or a stored value
    needs one type, every choice of one loses values, and `@as` says which. *Partly:* an index
    takes any integer type with its bounds check (spec §12, Arrays, rule 1), a const's name
    converts where its value fits (§11, Widening, rule 7), two integers of any types compare by
    value (§11, Expressions, rule 1: 464 `@as(usize, i) < xs.len` casts, which panic on -1, can
    go), and `@as(T, b)` gives a `bool`'s 0 or 1 (§13: 192 `if b { 1 } else { 0 }` can). Left:
    pointer offsets (about 9 sites) and `@abs` (about 14), too few to change the language for.
    *Hit by 4:* glspike (11), rules (about 150, and about 60 bools), walk (84), video.



10. **Enums only compare for equality, and their count isn't a constant.** Sorting by an enum is
    `@as(u8, a.class) >= @as(u8, b.class)`; `@as(usize, Class::last) + 1` isn't folded, so a
    tally array's length is a hand-kept `const CLASS_COUNT: usize = 56`, checked against the enum
    at run time. `@as(Kind, n)` lowers to one compare per variant, which the C backend emits as a
    chain (62 for `tok::Kind`; the lexer now indexes const tables instead); a contiguous enum
    could be one range check. *Hit by 3:* ctxc, data (1), walk (1).


13. **A `&fn` can't be a struct field.** A bound function travels as a context field of its own,
    or is bound again where it is used: the engine's functions bind the script VM's engine at
    each run (`engine = routines::call{ &w, _ }`), and the scene binds `mdl_cache::get` once per
    (model, animation). *Hit by 2:* engine, script.

14. **Changing a shared fn's signature breaks callers nobody on the task owns.** No default
    arguments, so a helper that gains an input edits every call site, in other owners' files; no
    visibility, so callers show up only as build errors; a fn that starts returning a pointer into
    `w` needs `mut w`, which spreads to every caller up to the routine. *Partly:* a module's
    hidden fns have their callers inside it, and its contract changes only in its `api.ctx`
    (spec §10, Modules); default arguments and `mut` spreading remain. *Hit by 2:* engine (2),
    hud.


19. **A GL function is written three times:** a capability field with its C type, then `name =
    @cast(_, try proc{ get_proc, name = "glName" })` in the loader, the C name the field's in
    another case. An attribute on the field (`#c_symbol{ name = "glClear" }`; fields carry
    attributes since `304f48d`) and a generator over `build::declarations` would make a binding
    one line per function. *Hit by 1:* glspike (132 loader lines).

22. **An inferred slice type is too mutable.** `let mut bs = list::items{ list = xs }` gives `bs`
    `[]mut T`, so a later `bs = f{}` with a `[]T` result is an error; the same for
    `slice::empty(T){}`. Inferring the type from every assignment, as literals are, would fix it.
    The same mutability stops a comparison: what `fs::read_all` returns, an `alloc::Bytes`, is
    a `[]mut u8`, and `back == "hello"` is "a string literal is read-only; it cannot be a
    []mut u8" until it is copied to a `let got: []u8 = back`. *Hit by 2:* ctxc (about 30), a
    test of std's (1).

23. **No scoped lock.** Every public fn of the mixer starts with `mutex::lock{ mutex = &m.lock }`
    and `defer mutex::unlock{ mutex = &m.lock }`, naming the lock twice. A block form (`with`-like)
    would do without destructors. *Hit by 1:* audio (21 pairs, kotor/lib/audio/mix.ctx).

25. **A slice that will be freed stays `[]mut`.** Freeing hands the memory back to the allocator
    as `[]mut u8`, and a `[]T` can't become a `[]mut T` again, so a slice or a field that is only
    read after it is filled is still `[]mut` from its allocation to its free. (The rest of this
    entry, from the models, walk and data write-ups, is fixed: allocators hand out zeros, and std
    has `alloc::make`, `list::take`, `fs::list_free` and an arena mark.) *Hit by 1:* data (8
    fields).

27. **A `mut` argument can't be a temporary.** `f{ x = g{} }` for a `mut x` has no place to point
    to, so it is `let mut tmp = g{}` first. *Hit by 1:* rules (4).

28. **Locking a structure needs `mut`.** A query that only reads a shared structure
    (`mix::is_playing`, `played`, `feed_room`) must lock its mutex, which takes `mut mutex`, so it
    takes `mut m: Mixer` and its signature no longer says it changes nothing. A read-only `*T`
    that may still lock its mutex field would say it. *Hit by 1:* audio (4 fns).

29. **No tuples.** `let (a, b) = if two { (x, y) } else { (z, w) }` is two `let`s on the same
    condition, and an `(item, index)` result a small struct with every field named (`ItemSpell`,
    `Pick`, `Swap`). *Hit by 1:* engine (2 entries).

31. **A `mut` struct field is a pointer, and the C is built with `-fno-strict-aliasing`,** so gcc
    reloads the bit reader's fields after every store through any pointer: about 10% of the Bink
    audio decoder, worked around with a local copy (`let mut rd = r`, `defer r = rd`).
    Restrict-qualifying `mut` context fields (§3.1 already forbids two overlapping ones) would let
    gcc keep them in registers. *Hit by 1:* video.

33. **No pointer from an integer.** GL takes buffer offsets as `const void *`; the binding
    declares them `offset: usize`, which works only because 64-bit ABIs pass the two alike.
    *Hit by 1:* glspike.

35. **`null` can't name a variant,** so `types::Type`'s is `nil`, and std's `json::Token` has
    `null_`. Cosmetic. *Hit by 2:* ctxc, std's json.

36. **The mutex isn't fair, and std doesn't say so.** Windows' slim locks let a thread that
    unlocks and locks again keep the lock: mixtest let the other thread in 97 times in 3,000
    blocks, and about 1,000 once it yielded between blocks. Worth a line in std's `mutex` comment.
    *Hit by 1:* audio.

37. **An array length or enum value can't use every folded const.** §14 says they can use any
    folded const, but ctxc's early folder for them (`const_int`, check_types.ctx) works in untyped i64
    and knows only literals, consts, unary `-` and the plain binary operators. So `const N: usize =
    @size_of(u32)` or `const N: u8 = 255 +% 2`, both folded, is "an array length must be a
    compile-time integer constant" in `[N]u8`. Folding them with the typed folder, or the spec
    narrowing what they may use, would fix it. *Hit by 0:* found reviewing the wrapping operators.

38. **No clock without `Threads`.** `os::now` and `thread::sleep` take a `Threads`, and taking
    one makes a program threaded (§15, Entry point, rule 8). std's test runner only waits for
    processes, so it has none, and counts a test's time limit in its own 20 ms waits
    (std/test.ctx, `SLICE`): a limit is at least what it says, and nothing can print how long
    a test took. A monotonic clock under a capability that doesn't start threads would fix it.
    *Partly:* std's `clock` (spec §17) reads the monotonic and the wall clock under `Clock`,
    which starts no thread (added for serve, whose log needs both); the test runner still
    counts its own waits until it takes one. *Hit by 2:* std's test runner, serve.

39. **Storing through a read-only slice of `mut` elements needs the slice `mut` too.** http's head
    parsers fill the caller's `[]mut Header` with slices of a buffer the caller owns. Written
    `headers: []mut Header`, the escape check (§14, Escape check, rule 3) can't tell where the
    stored slices go and refuses a buffer that is a local array, so the field is `mut headers`
    and every caller writes `let mut headers = fields[..]` and passes `&headers`, though the
    callee never changes which elements the slice names. Following stores through a read-only
    slice's elements, as through a `mut` field, would drop the extra local. *Hit by 1:* http
    (`parse_request_head`, `parse_response_head`, and the connection and server fns over them).

41. **A callback that any thread calls can't reach its own namespace's statics.** std's stop
    handler (a console control handler on Windows, a signal handler on Linux and macOS) only sets
    the layer's atomics and signals its object, all `os::Stop` statics, which are global anyway;
    but a `#c_callback{ any_thread = true }` takes no capability (§18, Callbacks, rule 6), and
    neither Windows' handler nor a signal handler gets a user pointer to pass one through. Written:
    `let none: u8 = 0` and `let mut stop = @cast(*Stop, &none).*`, a capability forged from a
    local's address (§15, rule 4), as `task::begin` forges `Threads` from its start pointer. Letting
    such a callback take a capability without fields that isn't `#thread_bound`, on the
    binding's word that what it reaches is safe from any thread, would say what is meant without
    a cast. *Hit by 1:* std (stop's
    handler on every layer, and task's and thread's thread entries).

44. **A task's standard output is its thread's own buffer.** What a task prints comes out when
    its worker's 64 KiB fills or its thread ends (10 seconds after its last task), so lines from
    many tasks come out late and in any order. Flushing after each line makes each one a write
    of the system's, which threads queue for: serve's access log to a file cut it from 25,600
    to 4,000 requests a second. Written: a journal of the program's own, a shared buffer under
    a mutex that one writer task writes out (serve/src/access.ctx, about 90 lines). A std
    writer that tasks share, written out by line, would say it. *Hit by 1:* serve.

46. **An error doesn't become a `?error` in one step.** `failure = error`, for an inferred
    set's error and a `failure: ?error`, and `failure = net::reset`, are errors: a set converts
    to `error` and a T to `?T`, but not both at once. Written: `let any: error = error`, then
    `failure = any`. *Hit by 1:* serve (site.ctx, and its tests).

47. **std has no sort.** fs sorts a listing's names with a sort of its own, private; serve's
    load generator wrote a heap sort to take percentiles of latencies
    (serve/tools/load/main.ctx, `sort_u64`). A generic `slice::sort(T)` taking a `less` would
    serve both. *Hit by 1:* serve.

48. **`condition::wait` can't be cancelled.** A task that waits on a condition ends only when
    what it waits for comes, so its handle's scope end waits for that too. Written: serve's
    log writer waits with `condition::wait_for` and wakes every 100 ms to ask
    `task::check_cancelled`. A wait that also waits on the task's cancel object, as
    `thread::sleep` does, would say it, and would stop at a deadline (task::run_within) as the
    other waits do. *Hit by 1:* serve.

50. **`ctxc exe -o` into a directory that isn't there fails in the linker.** `ctxc exe serve -o
    serve/out/serve.exe` before serve/out existed gave ld's "cannot open output file ...: No
    such file or directory" and "the C compiler failed", not ctxc's own word that the directory
    is missing, nor the directory made. *Hit by 1:* serve.

51. **A function value can't be started as many tasks.** A start's `run` is a bind written in
    the call (spec §15, Tasks, rule 3), so a library can't start a task per connection around a
    handler its caller passed as a value: what the value holds can't be seen. This is what
    keeps `http::serve` out of std (docs/todo/http.md, Decision 7; serve/PLAN.md, Findings).
    Written: the accept loop and the connection's task in the program (serve/src/run.ctx,
    `accept_into` and `connection`, about 45 lines with the program's own counting and
    logging). *Hit by 1:* serve.

52. **A test's expected panic pins std's line numbers.** A case that checks a panic's call path
    names the line of std it panicked on (`std/task.ctx:71:41`, `std/http.ctx:657:46`), so a
    comment added to std above it breaks the case: deadlines (task::run_within) moved four of
    them, and a comment in http.ctx was rewrapped to as many lines as before to keep nine more.
    Written: the numbers updated by hand. A path whose std frames match by function name alone
    would say the same. *Hit by 1:* deadlines.

53. **A local passed to a `mut` field that only writes it must have a value first.** A
    function that gives its caller two results (`first` and `then`, each a `!`) through `mut`
    fields needs the caller's locals assigned before the call (`may be read before it is
    assigned` otherwise), and a `!` has no zero value, so none fits: written
    `let mut first: ! = task::out_of_resources`, an error that means nothing there. A field
    marked as written before it is read, as `let x: T` is checked (spec §11, Initialization),
    would say it. *Hit by 1:* deadlines' tests.

55. **std has no `api.ctx`, so a std namespace's internals are everyone's.** `json::Reader`'s
    working fields (`at`, `offset`, `depth`, `expect`, `objects`) can be set in a literal, and
    json reaches utf8's `seq_len` (the length of the valid sequence at a position), which sits in
    utf8's internals section, because nothing stops it. With no parameter defaults either, a
    reader's option is a field with a default in that same literal:
    `json::Reader{ input, depth_limit = 32, .. }`. A module boundary for std's namespaces
    (spec §10, Modules) would hide the working fields, and `seq_len` would become public on
    purpose or stay utf8's. websocket likewise writes its handshake with http's `put`, `put_field`
    and `is_tchar` and moves bytes with `send_to`, `receive_from`, `drain` and `finish_sending`,
    which are http's workings, not its api. *Hit by 2:* std's json, std's websocket.
    *Begun:* a folder in std that holds an api.ctx is now a module, its files found at any
    depth (spec §17, rule 1; ctxc's driver, the suite, the fixpoint and toolchain.py list them
    alike), so std's namespaces can draw the boundary. The first is `std/task/` (sharing.md,
    section 3): task, thread, mutex, condition and sync behind one `api.ctx`, which the rest of std
    and the platform layers go through too; its table, workers, records and monitors' wait lists
    are no longer anyone else's. json, utf8, http and websocket are still open.

56. **No "undo on error".** A json write that could fail partway would have to restore the
    writer by hand so that a failed write leaves it unchanged (`let kept = writer.len`, then
    `writer.len = kept` in an `iferr`), as its first version did. It now finds a write's size
    first, running the same escaping code with a put that only counts (`put_quoted`,
    `put_compact`), grows the writer, and then writes with a put that can't fail, so nothing
    is undone, at the cost of a second pass over a string that doesn't fit what the writer
    holds. An `errdefer`-like statement, run only when the function returns an error, would
    have said the restore once. *Hit by 1:* std's json (every writer fn, until it grew first).

57. **No `@assert` outside tests.** The suite's std cases print booleans and match the output,
    since only a `#test` fn can check a condition with its line. *Hit by 1:* std's json (its
    suite cases).

58. **Float to text and back can't run while compiling.** `ascii::f64_digits` and
    `ascii::f64_parse` are the runtime's C (extern fns), and no extern fn runs while compiling
    (spec §18, Comptime fns, rule 3), so `json::write_f64` and `json::decode_f64` are the only
    parts of json a `#comptime` fn can't call; the rest is pure. Shortest round-trip printing
    and correctly rounded parsing written in ctxlang would lift it. *Hit by 1:* std's json.

59. **A `let ... else` pattern can't name its variant by path, and the error misleads.**
    `let json::Token::key{ text, escaped } = token else { ... }` is "`let json` needs a type or
    an initializer": the parser takes `json` for the name being declared. Written without the
    path, `let key{ text, escaped } = token else { ... }`, as `is` patterns are. A pattern with a
    path, or an error that says to drop it, would fix it. *Hit by 1:* examples/json.

60. **An enum doesn't print where an integer would.** A `#comptime` fn's error is printed with
    only its number and `bool` fields spelled out (ctxc/comptime.ctx, `field_text`), so a bad
    `json::from_literal` says `malformed{ at = 6, reason = _ }`, not which reason; and
    `@fmt("{}")` doesn't take an enum or a `?Enum` (it wants `{:?}`), though an error's payload
    prints the enum's name by itself. Printing an enum's variant name in both would say it.
    *Hit by 1:* std's json.

62. **Keeping memory in a static means keeping its allocator there too, and only the
    namespace reaches it.** What `declarations` keeps from std must be in memory a static owns:
    allocated from a local arena, its address can't be stored in the static ("cannot store the
    address of local"), even through `@cast`, so the arena itself is a static (`Kept.heap`).
    And a capability's statics are reached only from its own namespace, so `build::reflect`'s
    helpers can't take part, and the handling stays inline in `build::declarations`.
    *Hit by 1:* build::declarations.

63. **`io::print_fmt` takes only `@fmt`, not plain text.** Printing a fixed line through it is
    `io::print_fmt{ &io, text = @fmt("...\n") }`, so a test's printer of generated code writes
    every `{` and `}` doubled (as friction 8 of metaprogramming.md says of generators), or
    switches between `print_fmt` and `write` by whether a line has a value in it. A form that
    takes a string literal too would say it. *Hit by 1:* build::declarations' resolved-types test.

64. **An error set can't be narrowed.** `build::declarations` takes its memory from its own
    reservation, so it never runs out of memory but when `mem::reserve` fails; yet the
    std fns it calls (`fs::read_all`, `fs::list`, `fs::make_absolute`) allocate, their sets
    hold `alloc::out_of_memory`, and nothing removes it: a `match` that lists
    `out_of_memory` and then has `err{ error }` still can't return `error` into an
    `fs::Error!T`. So `out_of_memory` stays in its declared errors, meaning only the failed
    reservation. Narrowing the bound error to the set minus the variants matched before it
    would say it. *Hit by 1:* build::declarations.

65. **A capability's api half must list every include its inside has.** ctxc/build's api.ctx
    says `capability Build { ..Io }`, and an inside `capability Build { ..Io, ..State }`, State
    holding only statics, is "the capabilities it includes differ". So the only way to hide a
    statics-only capability is to inline its statics into the inside's `Build` (done), or to
    make its name public. Letting the inside add a hidden include without fields, as it may add
    statics and externs (spec §10, Modules, rule 3), would say it. *Hit by 1:* ctxc/build as a
    module.

66. **`#thread_bound` can't be on a capability's api half.** Only `#comptime` may be on a half,
    but `#thread_bound` is part of how callers may use `Build` (no task takes it), so api.ctx
    says it in a comment instead. Allowing the attributes that are a contract for callers on the
    api half would say it. *Hit by 1:* ctxc/build as a module.

67. **A public struct holding an opaque value can be rebuilt from its parts.** With no private
    fields, `build::Declarations{ decls = found.decls[..0], ..., index = found.index }` compiles,
    so a generator can pair one call's index with other data; and `let mut e: build::Exe` makes
    a zero opaque `Exe` that no `exe` call gave. Private fields, or a struct whose literal only
    its module may write, would say it. *Hit by 1:* ctxc/build as a module.

69. **A generated generic fn's parameter can capture a program's type.** json_gen's
    `fn read_x(S) { ... }` makes a user type named `S` mean the parameter inside, so the
    generator refuses a type named `S`; no spelling of a generic parameter is safe from
    capture. A parameter spelling no declaration can take would say it. *Hit by 1:* json_gen.

70. **A generator can't ask whether a name is taken in a namespace.** json_gen's file writes
    `use std::{alloc, json, list}` and names `json_gen::`, which a program declaration in a
    namespace the file declares into would capture; it checks by hand with `find_decl` and
    `Declarations.namespaces`. A `build` query for "what does NAME mean from namespace N" would
    say it. *Hit by 1:* json_gen.

71. **Attributes are matched as written.** After `use json_gen::codec`, `#codec` names the same
    struct, but generators compare `Attr.name` to `"json_gen::codec"`, so it isn't seen (data_gen
    the same). Attributes resolved as types are (`Attr` with its declaration's full path) would
    say it. *Hit by 2:* json_gen, data_gen.

72. **An error payload holding a slice makes every error set count as holding a pointer.**
    json_gen's `missing_field{ at, name: []u8 }` puts a `[]u8` into the read errors, so the
    escape check treats each `!T` that can carry them as able to point somewhere, a cost for
    every program using json_gen. *Hit by 1:* json_gen.

73. **std's json reader can't give the next token's offset without a copy of the reader.**
    json_gen's `next_item`, `read_null` and `read_type` copy the whole `Reader` to peek. A
    `json::peek_offset{ reader }` (or the offset on `peek_token`'s result) would say it.
    *Hit by 1:* json_gen.

77. **What tasks share is unchecked.** A value a task and its starter both use while it runs is
    reached through a pointer taken before the start, `let s: *mut Shared = &shared`, since
    places through a pointer aren't checked (spec §15, Tasks, rule 9); the error for writing
    what a running task reads says so in a note. But then nothing checks that the shared value
    is only touched under its mutex: a WebSocket's reader task, its writer and the handler that
    started them all reach one socket through `s`, correct by the socket's own locking alone.
    A way to say "shared between tasks, guarded by this lock" that the compiler checks would
    say it. *Hit by 1:* std's websocket tests (each test's socket, Seen and Report); every
    zultree connection, with a reading and a sending task, will be written this way. Designed
    in sharing.md: `#shared` types and std's `sync`. *Mostly fixed:* `#shared` types (spec §15,
    Tasks, rules 12 to 18) and std's `sync::Guarded(T)` and `sync::Atomic(T)` (§17) share a
    value checked, with no pointer; std's sync tests do. websocket's tests still reach their
    socket, Seen and Report through pointers, until its Receiver and Sender split (sharing.md,
    section 4).

78. **ctxc can't say why a fn's summary keeps a field.** An error at a call, `` `back` keeps `r`
    in `c` ``, names the keep but not the store in the callee's body, or the callee of the
    callee, that made it; when the summary is wider than the code (a value read through a
    pointer holds all its pointee holds, a store of one type into a field merges with another's),
    the only way to find the store was to build ctxc with a temporary dump of the summaries, or
    to write wrong contracts on each callee and read their "by its body" errors. A note under
    the error naming the store and the calls that lead to it, as split borrows' errors name the
    access (spec §3.1, rule 8), would say it. *Hit by 1:* contracts that follow `mut` fields
    (sharing.md, step 1), finding why ctxc's comptime, drive and recover, kotor's scene and the
    ui samples keep what they keep.

79. **A struct read through a slice holds all its fields hold.** A value read through a pointer
    or a slice has no parts (spec §14, Escape check, rule 2), so `t.gens` of a `Target` read from
    `ts[i]` holds what all of `t` holds: the arena's address its other lists keep. Once contracts
    followed `mut` fields, a call that keeps `gens` where `heap` points made `heap` hold its own
    address, and a later `exes[k] = compile{ ... }` was a store of `heap`'s address through a
    pointer; ctxc's drive.ctx now pushes onto a local list instead. Parts read through a pointer
    to memory no local is, as through one to a local, would say it. *Hit by 1:* ctxc's
    drive.ctx (`test`).

80. **What a heap-allocated value points back to can't be a local.** Once contracts followed
    `mut` fields, a local whose address ends up in memory reached through a pointer (an arena's,
    a heap block's) is an error, since the check can't show the local outlives that memory: the
    world, allocated from the heap, keeps the heap's, the arenas' and the resource manager's
    addresses, the scene's emitters keep its materials', a preview's parts its arena's. Each
    became a heap block of its own, made with `alloc::new` and passed as a pointer, which the
    check doesn't follow: `let h = alloc::new(heap::Heap, heap::Heap){ ..., heap = &boot, value
    = heap::new{ &mem } }`. A way to say a local outlives what it is kept in, or to build such a
    value in place, would say it. *Hit by 9:* kotor's game (main, play), chargen's previews and
    chargenview, dlgsweep, enginetest, savetest, engine/slice and view_demo.

81. **A generic set isn't inferred from a `!T` value.** `fn same(F: error) { r: F!u64 } -> F!u64`
    called as `same{ r = da{} }` says "expected !u64 failing with _, got one failing with
    error(a)" and "cannot infer type parameter `F`": a set parameter is inferred from a function
    value's `E!T` or from the result expected, but a `!T` argument goes through the conversion
    that joins sets (check::flows), which takes a set only into a known one. Unifying a set
    parameter's variable with the argument's set there, as a function value's result does,
    would say it. *Hit by 1:* the cases of `error(E, a)` (spec §9, rule 5), where a generic
    taking a set that names E as its own F had to be written `same(error(E, cancelled))`.

82. **A generic fn's keeps are judged on its `T`, not on the instance.** `fn store(T) { p: *mut
    T, v: T } { p.* = v }` keeps `v` where `p` points, since a `T` may be a pointer, and so does
    `@atomic_store(p, v)` once atomics' stores were kept (spec §13, Atomics, rule 3). Named as a
    value with `T = Point`, which holds no pointer, `let f = store(Point)` says "`store`: it keeps
    `v` in `p` … give it one that says so, fn{ p: *mut Point, v: Point into p }", and that type is
    refused: "`into p`: `p` is read-only, of type *mut Point, which reaches no `*mut` or `[]mut`
    that can hold a pointer, so nothing can be kept in it". No type the fn value can have is
    accepted. Judging keeps per instance, or dropping those whose types can't hold a pointer for
    an instance, would say it. *Hit by 1:* the case Threads/atomic_errors/14, which now expects
    both errors.
