# ctxc internals

`ctxc` is a self-hosting compiler written in ctxlang that emits C. A fresh checkout builds it from
its platform's bootstrap, `bootstrap/ctxc.linux.c`, `ctxc.macos.c` or `ctxc.windows.c`, with
nothing but a C compiler.

This file is the reference: how to work on ctxc, how ctxlang maps to C, how it is tested, and the
design decisions behind them. What is left to do is in [todo/](todo), a file per area. The old plan, with the
history of finished stages, is `PLAN.md` in git history (its last version is at the commit that
removed it; the stages 0–12 version is at `f53a93f`). ctxi, the Python interpreter ctxc replaced,
is at `8436f4d`.

## Working on ctxc

```
cc -std=gnu11 -O1 -w -fwrapv -fno-optimize-sibling-calls -Ictxc/rt bootstrap/ctxc.linux.c ctxc/rt/ctxrt.c ctxc/rt/ctxfloat.c ctxc/rt/ctxthread.c -lm -lpthread -o ctxc0
./ctxc0 run examples/wordcount.ctx -- docs/spec.md       # a file
./ctxc0 run examples/json -- examples/json/sample.json   # a directory
./ctxc0 run examples/glfw                                # a directory with a build program
./ctxc0 exe examples/list.ctx -o list
./ctxc0 interp examples/list.ctx                         # main in the interpreter, no C compiler
```

- On macOS the bootstrap is `bootstrap/ctxc.macos.c`, and on Windows `bootstrap/ctxc.windows.c`. ctxc finds std/ and ctxc/rt/ through
  CTX_HOME, or above its executable or the working directory, and builds in HOME/build/run, in a
  directory for each program. A big program's C is several units, compiled at once, and a unit
  whose C, runtime, compiler and flags haven't changed isn't compiled again: `ctxc run` of an
  unchanged small program takes about 40 ms, the front end included (drive.ctx). `ctxc build`
  writes one file, as the bootstraps are.
- ctxc takes `Threads`: the front end lexes and parses a program's files on tasks, in chunks of
  about equal bytes with an arena each, and adds each file's diagnostics in the files' order
  (main.ctx, `parse_files`). The rest of a compile runs on one thread.
- ctxc0 is the bootstrap's. `./ctxc0 exe ctxc -o ctxc1` builds the current source's with it
  (about 3 s), for `./ctxc1 run`. The suite's runner builds its own for the cases, into
  `build/suite/ctxc` (cached after the first time).
- `ctxc0 run tools/suite` runs every case through ctxc for the current source
  ([tests/README.md](../tests/README.md)).
- Python is left in `tools/recover.py` alone, with the part of `tools/toolchain.py` that builds
  ctxc for it. Moving it to ctxlang is in [todo/tools.md](todo/tools.md).
- Friction found while writing ctxc, and the KOTOR port, is logged in [friction.md](todo/friction.md).

### Changing the language

ctxc's source may use only what the bootstrap's ctxc understands. A new feature lands in two
steps:

1. Add it to ctxc, without ctxc using it. The bootstrap compiles that source, and the result
   understands the feature.
2. Run `./ctxc0 run tools/fixpoint.ctx -- --update` to refresh the bootstraps
   (`bootstrap/ctxc.*.c`, one per platform layer, all written from any machine). ctxc's source
   may now use it.

Removing a feature goes the other way round: stop using it, refresh the bootstraps, then remove
it. Refresh them whenever a change to ctxc lands, so a fresh checkout builds the current compiler
in one step; the fixpoint says when one is out of date.

## How ctxlang maps to C

C11 with GNU extensions (overflow builtins, empty structs, statement expressions), built with gcc
(MinGW on Windows), Apple clang on macOS, or `zig cc` (`CTX_CC=zig`). Flags: `-std=gnu11 -O1 -w
-fwrapv -fno-optimize-sibling-calls -fno-strict-aliasing`, with another `-O` level where a build
program asks for one (spec §19).

| ctxlang | C | Notes |
|---|---|---|
| `i8`…`u64`, `bool` | `int8_t`…`uint64_t`, `_Bool` | `usize` is fixed at 64 bits for now. |
| `+ - *` on integers | `__builtin_*_overflow` | Panics with `integer overflow`. |
| `/ %` on integers | guarded C `/ %` | Zero divisor panics. `MIN / -1` panics. `MIN % -1` is 0. Both round toward zero. |
| `f32` arithmetic | `float` | Needs `FLT_EVAL_METHOD == 0` (SSE). |
| `@as`, `@trunc`, `+%` `-%` `*%` | range check then cast; unsigned arithmetic then cast | Float-to-integer `@as` checks are inline in ctxrt.h; only a failed conversion calls the runtime for its diagnostic. |
| `[N]T` | `struct { T a[N]; }` | Wrapped so arrays copy, assign and return as values. |
| `[]T`, `s[i]`, `s[lo..hi]` | `struct { T *m_ptr; uint64_t m_len; }`; `ctx_idx`, `ctx_range` | Bounds checks panic. The runtime's C functions see it as `ctx_slice`. |
| `strlit` | its bytes' `[]u8` | A literal's view points to a C string literal, whose NUL is the hidden zero. |
| `intlit`, `floatlit` | a struct of their fields | Only a `#comptime` fn's field, so only the interpreter sees one. |
| struct | C struct, same field order | Checked with `_Static_assert` on `sizeof` and `offsetof`. |
| union, `?T` | `struct { uint32_t tag; union { … } p; }` | Tag at 0, payload at `align_up(4, payload align)`. `null` is tag 0. |
| `?*T`, `?*mut T` | `T*` | `null` is 0. IR type `nptr`. |
| `cstr`, `?cstr` | `uint8_t *` | A pointer: types::Type's `ptr` with `c_string`, so IR and C see a `*u8`, and `?cstr` is null as 0. A literal's is `((uint8_t *)"...")`, whose NUL is the hidden zero. |
| `extern union` | C `union` | Every field at offset 0. IR `(cunion ...)`. A literal zeroes the other bytes with `memset`. |
| `extern fn{C} -> R`, and its `?` | `R (*)(P...)`, capabilities dropped | IR type `cfn`, params in order; `null` is 0. A named extern fn as a value is `xN`; a `#c_callback` fn is `kK`, a C function calling `fN`. A `#c_export` fn's `kK` is never static and has the exported symbol as its assembler name. |
| enum | its base integer type | `match` becomes an if-else chain on the value (IR `switch`), as a `match` on an integer does: a case lists values and ranges, `lo <= v && v <= hi`. |
| `Io`, `Fs`, `Mem` | empty struct | Size 0 with GNU C. |
| `#c_link` on a capability (spec §18, Extern functions, rule 11) | linker flags after the objects | Lowering lists each reached capability's libraries in the IR's `(link "LIB" ARCHIVE FRAMEWORK ["DIR" ...])` (lower.ctx, `reach_links`): when it first queues an extern fn that takes the capability, or meets one of its C variables, and those of the capabilities it includes. The driver turns them into `-lLIB`, `-framework LIB` or an archive's absolute path (drive.ctx, `library_flags`), placed before the build program's flags. `ctxc build OUT.c` starts its C with a line `// link: FLAG` for each, which the suite's runner passes to the C compiler as it links. |
| `capability Gl { f: extern fn{C} -> R, ... }` | struct of function pointers | `x.f{ ... }` calls the pointer; dropped from extern and `cfn` params, as other capabilities are. |
| `*T`, `q + n`, `(q + i).*` | `T*`, pointer arithmetic | Not checked. §12.7 calls a bad pointer UB. |
| `a[i]` on arrays | index with a bounds check | Panics, as the spec requires. |
| `fn{C} -> R` | pointer to a record whose first member is the code | Called with the record and the fields in name order. Conversion to a type with more fields wraps the value in an adapter. Conversion to one whose `!T` may fail with any error, or that has `mut` a field the value takes read-only (spec §5), is a widening thunk that lowering writes as a function (lower.ctx, `widen_fn`), which reads such a field through its pointer: a named function's is its static record, a bind's binds the thunk instead, and any other value is held by a bind of a thunk calling it. |
| read-only param of a struct, union or array over 32 bytes | `T *`, used as `(*lN)` | Spec §14.6: the caller passes its place, or a copy where another argument or the callee could change it (emit_c.ctx, `pass`). Not to extern fns. A 300 KB struct passed 20,000 times: 0.89 s to 0.06 s; `ctxc build` of ctxc, 451 ms to 317 ms. |
| `&fn{C} -> R` | a record in a frame slot, or borrowed from the runtime's record stack | emit_c.ctx, Records. A slot when no earlier record of the bind can still be called when it runs again: no loop around it, or it is only passed to a call or called, or only held by a confined local (one `let`, only called or passed). Otherwise `ctx_rec_alloc`, released when the function returns (`CTX_RECORDS`, after defers, including early `try` returns). An adapter of a `&fn` goes where a bind's record would; one of a `fn` is static for a named function and otherwise one per pair (`ctx_adapt`), as are widening thunks of `fn` values. A bind of nothing has a static record. A loop of 20M binds passed to a call: 1.5 GB and 2.0 s before, 6 MB and 0.19 s after. |
| `defer` | copied to each exit | Innermost first. `return e` evaluates `e` into a temporary first. |
| const of array, struct or union type | `static const qvN = VALUE;` | The checker folds the value to literals; `[x; N]` is a GNU range designator. A scalar const is its value at each use. Const array slices borrow this static storage read-only, without copying; each C unit may have its own copy. |
| `if`/`match` expressions | GNU statement expressions | A branch that leaves uses `return`, `break` or `continue`. |
| argument order | temporaries | C leaves argument evaluation order unspecified; ctxlang evaluates left to right. |
| `@panic`, runtime panics | `ctx_panic(line, col, &w_NAME, CTX_UPV, msg)`, and `ctx_panic_index` and the rest for the checks | The runtime finds the file and calls the `#panic` fn (`ctx_on_panic`, which C's main gives it), once, with the stack check off; std's writes `file:line:col: panic: msg`, then the call path, and exits with 134. `w_NAME` is the function's `ctx_where`, static, before it: its name, its file and how a path shows it. The file is FNV-1a of its name with the top bit set, which the runtime finds in main's file table, so a unit's C doesn't depend on the program's other files. |
| call paths (spec §15) | `CTX_UP` first in every function's parameters, and in a function value's code's; `CTX_FRAME(&w_NAME);` in a function that calls; `(CTX_AT(LINE, COL), f_NAME(CTX_ME args))` | ctxrt.h, call paths. A frame is its caller's frame, the function's `ctx_where` and the position of its last call, line and column in one 32-bit store (20 and 12 bits; a call past them stores 0, "not known"). A call's arguments go into temporaries first if one of them may call, so that the position noted is the one in force during the call. A function that calls nothing has no frame; a panic passes its own `ctx_where` and its caller's frame (`CTX_UPV`), so a frame is used only by the functions it is passed to, and one whose callees C inlines away is dead stores that C removes. Nothing is linked through a global and nothing is undone on return. The frame that last called C is noted for the thread (`CTX_OUT`, in an extern fn's `eN` and before a call of a C function pointer), where a callback's C function takes it up (`CTX_C_FRAME`) and a native's panic finds its path. With `-DCTX_NO_PATH` (an executable without call paths, `build::trace_calls`) every one of these macros is empty: no parameter, no frame, and the C is otherwise the same. An earlier form linked the frames through a per-thread global, pushed on entry and popped on return: 15% on the script VM, and two stores for a call's position instead of one cost 13% more than one. Now, against the C before call paths: ctxc checking its own source, 2.18 s to 2.26 s (4%); ncsrun's VM at `-O2` (`--repeat 20`), 2.50 s to 2.59 s (4%), and 2.34 s without paths; binkcheck's decode at `-O2`, 25.7 s to 27.8 s (8%), and 26.2 s without paths; sndcheck's MP3 decode the same within its noise (65 to 68 s either way). Executables are 9% (mixtest, 543 KB to 592 KB) to 33% (ctxc, 2.57 MB to 3.41 MB) larger with paths, and 3% to 5% without them, the functions' names, which a build without paths has too. |
| `fn main`, `#start`, `#panic` | IR functions that lowering writes (lower.ctx, `entry_fns`): `<entry>` calls the start fn with its capabilities, the `argc` and `argv` it takes and `<main value>`, a function value that calls main; without a start fn, main itself. `<on panic>` zeroes the stack limit and calls the panic fn. A capability from nothing is IR `capref`, `(void *)cap` in C. | C's `main` only calls `ctx_start` and `<entry>`, and `ctx_on_panic` `<on panic>`, with C's values by name (emit_c.ctx, `entry`); the interpreter calls the same functions (eval.ctx, `main`). |
| fn | `f_NAME`, after its qualified name | Global across units, `static` in a program of one; a name that isn't an identifier, or a long one, is cut and gets a hash. Types, consts and the rest are numbered within each unit (emit_c.ctx, "Units"). |
| capability static (`static name: T`) | `s_` and its qualified name, a zeroed C global | emit_c.ctx: `static` in a program of one unit; with several, main's unit defines every one and the others declare those they use `extern`. A use is `(*(&s_NAME))`: IR `(deref (saddr N))`, so it is a place through a pointer, as the checker treats it (`Access::stat`). A `#thread_local` one is `_Thread_local` too, in a threaded program only (spec §15, Entry point, rule 8; IR `(threaded)`, whose C defines `CTX_THREADS`). |
| `@atomic_load` and the rest, `@fence` | GCC's `__atomic_*_n`, `__atomic_fetch_add` and `_sub`, `__atomic_thread_fence` | IR `(atomic T OP ORDER [ARGS])`; operands in temporaries, in order. A compare and exchange gives the value found, and lowering makes it `null` or `some` (lower.ctx, `atomic`). |
| `@fmt` (spec §13, Formatting) | calls of the put, one per piece, each until one fails | `@fmt(put, ...)` evaluates the put and the holes once, in order, then writes each piece through the put: the format's text as static bytes, a number's digits from std's `fmt` functions, called by path, into a buffer on the stack, a writer piece by calling it with the same put. A put that is a bind of a named fn, `write_out{ &io, _ }`, is called directly. An `@fmt` without a put is a writer: a bind of its holes to a hidden fn of the declaration it is in, which does the same with the put it is called with (lower.ctx, `fmt`). An `@fmt` given straight to a fn's writer field, `io::print_fmt{ &io, text = @fmt(...) }`, calls an instance of that fn for the `@fmt`, with the holes in the writer's place: in it, a call of the writer is the pieces through the put, and the writer passed on to another fn's writer field is that fn's instance for the same `@fmt` (`special_call`), so a sink fn costs what writing the pieces costs, as `@fmt(put, ...)` does. |
| a start's `run` (spec §15, Tasks) | a bind's record with its size and the name of the fn it calls after the code, `ctx_task_rec` | IR `(tbind ...)` (lower.ctx, `task_record`); `@record_size` reads the size, `@record_copy` copies the record (`ctx_rec_copy`) and gives an entry thunk per result type (lower.ctx, `entering`), and `rt::task_name` names the task for a panic's report. |
| stack overflow | check in each function prologue | `CTX_STACK_CHECK()`, before the function's frame of the call path, so that the panic's path is its caller's, without a `#stack_limit` static none: compares the frame address to the `#stack_limit` static, whose storage is the runtime's (`CTX_STACK_LIMIT`: a global, or in a threaded program the calling thread's TLS slot), which std's start sets (16 MB below its frame, or `CTX_STACK`) and `ctx_on_panic` sets to 0 before the panic fn runs; 0 checks nothing. Linked with a 256 MB stack on Windows and macOS; on Linux, std raises `RLIMIT_STACK` to 256 MB and runs itself again (std/os/linux). No sibling calls, so every call takes a frame. |

## Testing

- **The suite.** `ctxc run tools/suite` runs every case under `tests/cases` through ctxc for the
  current source and cc, and checks all it states: output, exit code, panic, every error
  ([tests/README.md](../tests/README.md)).
- **`#test` fns** (spec §20). `ctxc test std/tests` runs std's own, which are a program beside
  std, and `ctxc test DIR` any program's; the suite's `TestFns` cases check the runner's lines.
- **The interpreter.** The suite also runs each program with `ctxc interp` and requires the same
  stdout, stderr and exit code (a trap is 132 for both). One that calls an extern fn the
  interpreter doesn't emulate, does what std/os/interp can't, or recurses too deep, says
  `//# interp: cannot run`, and the interpreter must then refuse it; the summary counts the
  programs that were the same, refused and left out, and `-v` the refusals by reason.
- **Errors.** A case states every error ctxc reports, with its position and whole message, so
  message text is part of the interface, and so is how many errors a mistake gives.
- **Fixpoint** (`tools/fixpoint.ctx`, `ctxc run tools/fixpoint.ctx`). ctxc built by itself must
  write the same C twice, and the bootstraps must be current.
- **Corpus.** `ctxc run tools/suite -- --corpus build/corpus` writes every program of the cases,
  and `examples/`, each once, for the recovery test, which adds `std/` and `ctxc/` itself.
- **C's undefined behaviour.** `invalid memory access` is undefined behaviour in C, not a panic.
- **Recovery** (`tools/recover.py`). Damage every file in the corpus: cut it at each token
  boundary, and delete or duplicate single tokens. Run the front end on every result, inside
  ctxc (`ctxc recover`), in parallel chunks. The parser must not panic, must keep under the
  diagnostic cap, and must build a well-formed tree: ids used once, and every span inside its
  parent's. A cut inside a declaration that ends in `}` must report an error, and a cut must
  still produce symbols for the declarations before it. Other damage can leave valid code, so it
  needn't report anything. Then each copy is checked in its program (the corpus case's files,
  std, or ctxc), and the checker must not panic; it has no cap of its own, since a cut can
  remove declarations the rest of the program uses, and each use is an error. ctxc's files are
  checked at every 50th copy: each check takes as long as checking ctxc. std's 131K copies take
  about 4 minutes on 24 processors, and ctxc's 951K about 54. This is the test that guards
  editor use.
- **Editor queries** (the language server, [todo/lsp.md](todo/lsp.md); not built yet). Fixture files mark positions (`/*^def*/`, `/*^hover*/`) and state
  the expected answer, which covers the semantic model without a client.
- **Float text.** `f64_digits` must copy Python's `repr` exactly: shortest round-trip digits,
  exponent form below `1e-4` and from `1e16`, and a `.0` suffix; `f32_digits` is the same over
  an f32's own digits (spec §13, Formatting, rule 9).

## Tasks: the Threaded backend

The language's side is spec §15, Tasks; the API is std/task/task.ctx. What isn't built (the Evented
backend, and open questions) is in [threads.md](todo/threads.md). This section is how the built backend
behaves, and why.

### Capabilities

`Io`, `Fs`, `Proc` (through `Io`) and `Threads` include `task::Cancel`, whose `#thread_local` statics
are `current`, the running task's slot, and `deadline`, the calling thread's deadline (Deadlines,
below), and so do `Net` (net.md) and `Stop`. `Threads` is
`{ ..os::Threads, ..Mem, ..task::Waking, ..task::Cancel }`: permission to run tasks, with the
backend's state (`task::Waking` is `{ ..task::State, ..os::Events }`, what waking a guarded
value's waiters needs, below), and `Mem` because the table lives in pages. Each is a capability without fields, so
`main` receives them. Everything a capability std hands out reaches is safe from many threads at
once: per-thread (`io`'s output buffer), behind a lock, or atomic. Only namespace `task` reads
`current` and `deadline`; the platform's layers call `task::check`, `get_stop_error`, `can_stop`,
`get_time_left`, `get_cancel_object`, `begin_synchronous` and `end_synchronous`, passing the
capability they hold, and give `task` its clock, `os::read_deadline_clock`. `proc`'s layer functions take `os::Proc`, which
doesn't include `Io`, so `os::pipe_read`, `pipe_write`, `wait` and `wait_for` take a
`mut cancel: task::Cancel`, passed as `cancel = &proc`; `net`'s blocking layer functions take
`os::Net` and one too, passed as `cancel = &net`, and `os::stop_wait` takes `os::Stop` and one, passed
as `cancel = &stop`.

### Cancellation

Each task has a flag and a cancel object, made with its slot and reset when the slot
is reused. `cancel`, `cancel_all` and a handle's scope ending set the flag and signal the object. A
task that is cancelled isn't stopped: its blocking calls fail, so the code it runs returns through its
usual error paths, `defer`s and all. `cancel` then waits for the task to end, which a call that can't
be interrupted (below) delays: a deadline is a request to stop at that time, not a bound on when the
task has stopped.

**Every blocking call of std's checks the flag before it blocks** (`task::check`) and fails with
`task::cancelled`; `thread::sleep` returns early instead, and `io::read`, which has no error, returns
0 as at the end of its input. Calls that may block for long also wait on the cancel object while
they block:

| Call | Windows | Linux | macOS |
|---|---|---|---|
| `proc::read`, `write` (std's child pipes) | overlapped: `WaitForMultipleObjects` on the operation's event and the cancel event; cancelled, `CancelIoEx(handle, &its_overlapped)` cancels this operation only, then waits for it to complete before its buffer is let go | `poll` on the pipe and the eventfd; this program's ends of child pipes are `O_NONBLOCK` | as Linux, with the cancel pipe |
| `proc::wait`, `wait_for` | `WaitForMultipleObjects` on the child's handle and the cancel event | `poll` on a `pidfd_open` descriptor (Linux 5.3) and the eventfd, then `waitpid` | `kevent` with `EVFILT_PROC`/`NOTE_EXIT` and the cancel pipe, then `waitpid` |
| `pty::read`, `write` | as `proc`'s pipes, which a pseudo console's are | `poll` on the terminal's master and the eventfd | `write` as Linux; `read` polls the pipe that std's reading thread writes to |
| `pty::wait`, `wait_for` | as `proc::wait` | as `proc::wait`, then `waitid` with `WNOWAIT`, which leaves the program to `close` | as Linux, after `kevent` |
| `io::read` (standard input) | a console: wait on the input handle and the cancel event, then `PeekConsoleInputW`; events that aren't key presses are read and dropped and the wait goes on; on a key press the read begins, and waits for its line uninterruptibly. An inherited pipe: `begin_synchronous`, `_read`, `end_synchronous` (below). A file: checked before only | `poll` on fd 0 and the eventfd, then `read` (fd 0 stays blocking: it is shared with other programs) | as Linux |
| `thread::sleep` | `WaitForSingleObject` on the cancel event, with the time | `poll` on the eventfd, with the time | as Linux |
| `net`'s | overlapped, as pipes | `poll`, as pipes | as Linux |
| `stop::wait`, `wait_for` | `WaitForMultipleObjects` on stop's event and the cancel event | `poll` on stop's eventfd and the task's | `poll` on stop's pipe and the task's |
| `watch::read` | `WaitForMultipleObjects` on the event of the watch's ReadDirectoryChangesW and the cancel event; stopped, the operation stays under way, for the next read | `poll` on the inotify descriptor and the eventfd | `poll` on the pipe that FSEvents' callback writes to and the cancel pipe |

**Checked before only**, by decision, each with its reason, for a deadline too: `fs`'s calls (regular files, and
metadata: `open`, `list`, `remove`, renames) and `watch::open`, since disk IO can't be waited on with poll or kqueue
and Windows doesn't promise to cancel file system calls (`MoveFileEx` among them), and they finish
in disk time; reading standard input that is a file, for the same reason; name lookup on POSIX, since
`getaddrinfo` has no cancellation and `getaddrinfo_a` is glibc's alone (net.md); `mutex::lock`,
`condition::wait` and calls into C, which aren't IO and wait on what the program itself holds.

**Windows' synchronous reads** (standard input from an inherited anonymous pipe, which can't be
overlapped): `begin_synchronous` checks the flag and marks the slot "in a synchronous call", under the
slot's lock; `end_synchronous` clears it, under the lock. `cancel`, holding the lock, calls
`CancelSynchronousIo` on the worker's thread while the mark is set, and again every millisecond until
it is cleared. A call not yet entered gets `ERROR_NOT_FOUND`, and the next try reaches it; the worker
can't clear the mark and start another call while `cancel` holds the lock, so a late cancel can't
reach a later call.

**An operation that completes returns its result**, even when its task was cancelled meanwhile; the
next blocking call sees the flag. A `write` cancelled after some of its bytes went fails with
`cancelled`, and how many went is unknown: the stream's state is unknown, so the program closes it.

**Cancellation follows the scopes down.** A task that waits (`wait`, `wait_for`, `wait_all`) when it
is cancelled, or is cancelled while it waits, cancels what it waits for, then still waits for it to
end; `wait_for` then waits to the end and returns true. (`wait_failure`, a read of a group's
failures, fails instead, and its scope's end cancels the group: Groups' failures, below.) A cancelled task that returns ends its own
handles' scopes, which cancel their tasks (spec §15, Tasks, rule 6). So cancelling a task reaches every task
it started, and a task never ends before the tasks it started. How a waiting task is woken: a waiter
records in its own slot what it waits on, under the table's mutex; `cancel` sets the flag under the
same mutex and broadcasts the condition the waiter waits on. The waiter checks the flag and the end
under that mutex before every wait, so neither can be missed.

`check_cancelled` is for loops that compute without blocking.

### Deadlines

A deadline is cancellation at a time: the calls a function makes stop when it passes, as a
cancel stops them, without a second task.

```
let response = task::run_within{ cancel = &net, nanoseconds = 5000000000, run = fetch{ &net, request = &request, _ } }
```

**What it is.** `run_within` sets the calling thread's `deadline` (`Cancel`'s second
`#thread_local` static, a time on `os::read_deadline_clock`'s monotonic clock, 0 for none) to
`nanoseconds` from now, or keeps the outer one if that is earlier, runs `run`, and puts the outer
one back when `run` returns, by a `defer`. It is the calling thread's, not a task's: main's calls
have one as a task's do, and a program without `Threads` can bound a connect or a receive. A
worker's is 0 when it begins a task, so a task `run` starts concurrently doesn't run under its
starter's; a task run at once is part of its starter (spec §17, `task`), and does.

**What it stops.** Every call that a cancel stops, the same way, failing with
`task::deadline_passed` instead of `cancelled`, `io::read` returning 0 and `thread::sleep`
returning at the deadline: `check` fails with `cancelled` if the task was asked to stop and
otherwise with `deadline_passed` once the deadline has passed, so a call made after it fails at
once, before it blocks, and each wait that the table above has on the cancel object waits no
longer than the deadline. `fs`'s calls and the other calls checked before only are checked
before only for a deadline too, for the same reasons, and so are Windows' synchronous reads of an
inherited pipe: a cancel interrupts one from the thread that cancels, and a deadline has no
other thread there when it passes. A wait for a task (`wait`, `wait_for`, `wait_all`,
`wait_all_for`, `wait_all_failures`) that is still waiting when its waiter's deadline passes cancels what it waits
for and waits to the end, as a waiter asked to stop does: its result is the task's, usually
`cancelled`, since those waits have no error of their own.

| Wait | Windows | Linux | macOS |
|---|---|---|---|
| the clock | QueryPerformanceCounter over its frequency, as std's clock reads it | `clock_gettime(CLOCK_MONOTONIC)`, plus 1 so it is never 0 | as Linux |
| a call's wait | `await_handle`: `WaitForMultipleObjects` on the operation's handle and, in a task, the cancel event, for the time left in milliseconds, rounded up (INFINITE without a deadline); a wait that times out asks `check`, and waits again if Windows woke it early | `poll` with the time left in milliseconds, rounded up (-1 without one); a poll that ends with nothing asks `check` | as Linux |
| a child's wait | `await_handle` on the child's handle | `sys::await_exit` (pidfd and `poll`) for the time left, again until `check` fails | `sys::await_exit` (`kevent`) for the time left |
| `thread::sleep` | the cancel event, or `Sleep`, for the lesser of its time and the time left | `poll` on the eventfd, or `nanosleep`, for the lesser | as Linux |
| a task's wait | `condition::wait_for` until the deadline, then the waiter asks the task to stop | the same | the same |

**Stopped mid-operation.** A call that stopped waits as a cancelled one does: on Windows it
cancels its operation alone (CancelIoEx) and waits for it to finish before its buffer is let go,
and an operation that completed meanwhile returns its result. The error is `get_stop_error`'s:
`cancelled` if the task was asked to stop, else `deadline_passed`.

**A cancel and a deadline at once.** The cancel wins: the flag is checked first, so a task that
was asked to stop fails with `cancelled` whether or not its deadline has passed, and the program
leaves through the task's usual error paths.

**It sticks while it is set, and only then.** A deadline that has passed fails every call under
it at once, as a cancel's flag does, so a loop of calls ends at the first that sees it. Once
`run_within` returns, nothing of it is left: the outer deadline, or none, holds again.

**The interpreter** has no clock (std's clock stops the run there), and its `thread::sleep`
returns at once: its deadlines' clock stands still at 1, so a deadline of 0 has passed and any
other never passes, which is the same each run.

**What it costs.** Without a deadline, `check` reads `deadline` and branches: one load, beside
the flag's. Under one, each blocking call reads the clock (QueryPerformanceCounter, or
`clock_gettime` through the vDSO) once to check and once for the time left.

### How std's IO takes part

| Capability | Calls that block | With the Threaded backend |
|---|---|---|
| `Fs` | `open`, `read`, `write`, `read_all`, `list`, ... | block the worker; checked before (Cancellation) |
| `Io` | `read` (standard input), `flush` and writes that fill the buffer | block the worker. Each worker has its own output buffer (it is `#thread_local`), which it writes out when a task ends and before the end is published, ignoring the flag, so a cancelled task's output isn't lost; output that can't be written blocks it, as it would block the program without tasks. A task run at once shares its starter's buffer |
| `Proc` | `read`, `write` (pipes), `wait`, `wait_for`, `run`, and `pty`'s | block the worker. A cancelled `wait` or `wait_for` leaves the `Child` as it was: not released, its pipes open, to be waited on or killed. A cancelled `run`, which owns its child, kills it, waits for it uninterruptibly (a killed child ends at once), and fails with `cancelled`. `pty::close` goes on to its end in a cancelled task |
| `Threads` | `sleep` | waits on the cancel object, and no longer than a deadline |
| `Net` | connect, accept, send, receive, name lookup | block the worker |
| `Stop` | `wait`, `wait_for` | block the worker, and wait on the cancel object (Asked to stop, below) |

`Net` and HTTP are designed in their own documents (net.md, http.md), with TLS: they are a protocol
and a library, not concurrency. What this design fixes for them: blocking calls, `..task::Cancel` in
`Net`, `cancelled` and `deadline_passed` among their errors, and the table's row above. Every
blocking call in the table that a cancel stops, a deadline stops (Deadlines).

std's arena is one thread's at a time: tasks that allocate from arenas each have their own, from
pages of their own or from a buffer their starter gives them, or share one behind a mutex. std's
heap is the platform's, which any thread may use: each task makes a `heap::Heap` of its own from
its `Mem`, and a block one task's Heap gave out may be freed through another's. It counts nothing:
`heap::count_live` asks the platform how many bytes are in use.

### The backend

What `task::State` holds and does, all of it std over the platform layer's threads:

What `task::State` holds and does, all of it std over the platform layer's threads:

- **The table.** Slots in pages from `mem::pages`, which grow as tasks start and are reused once their
  task has ended and been waited on, under one mutex. A slot holds the task's entry and record, the
  address of its result (its `Task`'s) or its group, the flag and the cancel object, what the task
  blocks on or waits on, its worker, and its state: running, ended. A slot's generation guards
  against a handle that names a reused slot.
- **The record.** A start copies the bind's record into memory the slot owns (spec §15, Tasks, rule 5),
  from free lists by size under the table's mutex, and frees it when the task ends. The bind's own
  record, in the starter's frame, is dead once the start returns, so a loop that starts a task per
  iteration (a server) keeps no record per task in its frame.
- **Workers.** Threads that run one task at a time. `start` takes an idle worker, or starts one while
  fewer than the limit are busy; otherwise, or when the operating system refuses a thread or the
  table can't grow, it runs the task at once. `start_concurrent` and `start_blocking` take an idle
  worker or start one whatever the limit, and fail with `out_of_resources` only when the operating
  system refuses a thread or the table can't grow. A worker idle for 10 seconds ends.
- **The limit** is soft and applies to `start` only: 64 busy workers, since tasks that do IO spend
  their time blocked and the processors' count would be too few. `set_limit` takes the table's mutex
  and applies to the next `start`; lowering it stops no worker. 0 makes `start` always run at once.
- **No queue.** A task either has a worker or has run. Nothing waits for a free worker.
- **Stacks.** Workers have 8 MiB by default, reserved and committed as used, with headroom past it for
  the stack check to land in (a quarter of it, at least 1 MiB).
  `set_stack` applies to workers started after it; an idle worker whose stack is smaller than
  the setting ends instead of taking a task. (Stack bounds per task fn, which would size a worker to its task, are part of the Evented
  backend: threads.md.)
- **A panic** in a task ends the program, as on any thread, reported as `panic in task NAME:`, NAME
  being the task fn's.

### Groups' failures

A `Group`'s `failures` setting says what a failing task does to the others (spec §17, `task`).
`Failures::stop`, the zero, is the first design: the first failure is kept in the group's `error`,
asks the others to stop (`stop_group`), and is `wait_all`'s result. `Failures::keep` is for a
group whose tasks fail alone, as a server's connections do:

- **What is held.** A failing task's error is copied, under the table's mutex, into a ring that
  the group owns (`held`, `oldest`, `count`), in a record from the same free lists as the binds'
  records, so `task` takes nothing from any heap. It starts empty, grows from 4 by
  doubling up to the bound, `kept` or `KEPT` (64) for 0, and keeps its order when it grows. A
  task run at once fails into it the same way, and broadcasts `t.groups`, which a worker's end
  broadcasts too, so a waiting reader wakes either way.
- **Past the bound, the oldest stay.** A failure past it, or one there is no memory for, is
  counted in `dropped` and dropped. What is held is then the first failures, in order, which are
  the likeliest to say what went wrong, and holding never overwrites what a reader hasn't seen;
  a ring that dropped the oldest would keep the latest instead, and lose the cause. The count is
  a `u64`, since a server's group lives as long as the server.
- **Reading.** `wait_failure` takes the oldest; `wait_all_failures` waits as `wait_all` does,
  then copies every held one into a slice from the caller's allocator, called outside the
  table's mutex since it is the caller's code (the group then has no task, and only its holder
  starts one), and frees the ring. If the caller's allocator fails, the failures stay held, so
  nothing is lost to a retry or to `wait_failure`.
- **Who frees the ring.** The group: `wait_all_failures` once it has copied them, and
  `cancel_all`, the scope's end, which drops what is unread and starts `dropped` again at 0.
  `wait_all` leaves them held, so a program reads them after it, before the scope ends. The
  program never frees it.
- **A reader asked to stop**, or past its deadline, fails with `cancelled` or
  `deadline_passed` and leaves the group as it was. `wait_all` stops the group instead, as
  every wait for tasks does: it ends the group, and has no error of its own to fail with, so a
  stop can only be passed down. `wait_failure` ends nothing and has one: it is a read of the
  group's failures, as `net::receive` is of a socket, and fails as std's blocking reads do. The
  stop still reaches the group's tasks, through the reader's scope, whose end cancels the group
  (spec §15, Tasks, rule 6), and a deadline is then a bound on one read, not the group's end:
  `run_within` of 0 around `wait_failure` looks without waiting, which a loop that does other
  work between reads needs. A held failure is returned before the stop is looked at, as an
  operation that completed returns its result. `wait_all_failures`, which ends the group, stops
  it as `wait_all` does.
- **A stop group's** held failures are none: `wait_failure` and `wait_all_failures` panic on one,
  and `count_dropped` is 0.
- **Errors are values.** A held failure is a copy of the task's error, as a stop group's `error`
  and a `Task`'s result are: its payload's pointers point where the task's did. The checker treats
  them the same way: `wait_failure` and `wait_all_failures` say `from group`, as `wait` and
  `wait_all` say `from task` and `from group`, so what they give may point into what the group's
  tasks read, and can't outlive it (spec §14, Escape check, rule 9); keeping several adds no
  case of its own.

### Waiting on a guarded value

`sync::Guarded(T)` (spec §17, `sync`) is `{ monitor: Monitor, value: T }`, and its `Monitor`, a
shared type of the module that the api doesn't export, is `{ lock, first, generation, changed,
waking }`: the lock, the head of a wait list, a condition, and the `task::Waking` that
`sync::make` was given, kept so that `with` and `swap` take no capability.

- **One wait for a wake and a stop.** A task in `when` waits on its cancel object, which a stop
  already signals (Cancellation), so a wake signals it too: the task sleeps in one wait that
  either ends. A thread outside a task has no cancel object and waits on `changed`, with the
  time left before its deadline.
- **The list** chains the waiting tasks' slots by id and generation through a field of each
  slot of its own, `wait_link` (not the group's `next` and `prev`, nor `waiting`), and only the
  monitor's lock guards it. Each task links itself and unlinks itself before its wait returns,
  so a listed slot's task is waiting and its slot can't end or be reused; `wake_waiters` panics
  on a listed slot whose generation isn't the list's. A slot is in one list at a time, since
  its task waits on one monitor at a time. Nothing takes the table's mutex: a listed slot's page
  was made before its task began, and its cancel object with it, so the monitor's lock and the
  table's are never held together by the monitor, and a stop (`ask_stop`, under the table's
  mutex) takes no monitor's lock.
- **The wait**, under the lock: clear the cancel object, then read the flag (acquire), and if it
  is set signal the object again and fail `cancelled` (`task::settle`); fail `deadline_passed`
  past the deadline; link the slot; unlock; wait on the object for the time left; lock; then
  unlink, clear, read the flag, and if it is set signal again and fail `cancelled`. A stop sets
  the flag before it signals, so a stop that came before a clear is seen by the read after it,
  and one that comes after the read leaves the object signalled: no later blocking call misses
  it. A wake can't come between the caller's look at the value and the link, which the lock
  keeps together; one after the link finds the slot listed. The second clear drops a wake that
  came late, so a later `thread::sleep` on the object doesn't end early for it.
- **`when`** checks cancellation and the deadline (`task::check`) on every round before `ready`,
  so a wait that ended for the deadline, or for nothing, fails there or looks again.
- **`wake_all`**, under the lock, signals each listed slot's cancel object and broadcasts
  `changed`, and keeps no slot past the lock.
- **No destruction.** The lock and condition are `mutex::make`'s and `condition::make`'s static
  initial values, valid to move until first used; nothing destroys them (spec §15, Tasks, rule
  18), and on std's platforms nothing needs to.

std's tests (std/tests/sync.ctx) race bursts of wakes against stops and deadlines hundreds of
times: a lost stop hangs a round, and a wake of a reused slot panics.

### The interpreter

`ctxc interp` runs `start`'s tasks at once, which `start` allows, and `wait` and its kin return at
once. `start_concurrent`, `start_blocking` and their `_in` forms stop the run as not supported by
interp: it runs one thread, so it can't keep their promise. Files, standard input, other programs and the
network are already not supported there, so what the interpreter runs of tasks is code that computes and
prints; it detects no deadlock beyond what it already stops on (a mutex another thread holds).

### What a program without tasks pays

A program that doesn't take `Threads` starts no worker and links nothing of the backend. Its blocking
calls check `task::Cancel`'s `current` and `deadline`, which stay 0 unless it puts a deadline on
them: plain globals in a program that isn't threaded (spec §15, Entry point, rule 8),
thread-locals in one that is. Two loads and a branch per blocking call. A function with a task handle pays for its scope's end only where the handle might
still hold a task.

### Decisions

1. **A task's inputs are a bind's.** The bind is ctxlang's deferred call: it copies read-only
   arguments and holds `mut` places when it runs (spec §4), and the escape check already knows what it
   points into. A task gets its data, capabilities included, as any call does, checked the same way.
   Considered and rejected: a `*mut T` (unchecked); a work queue as a capability (a capability is
   permission, not data; it holds no state of its own; it goes one way, and a one-shot task becomes a
   queue of one); a generated id per `#task` fn with an argument literal typed by it (the fn's name is
   already its static id and the bind already its typed arguments; it would need a type that depends
   on a value).
2. **Granular capabilities**, not one `Io` for everything as Zig has: `Threads` is permission to run
   concurrently, and `Fs`, `Io`, `Proc` and `Net` stay permissions for what they touch. They share the
   backend's state by including `task::Cancel`, which costs no space and changes no public signature.
3. **No keywords, no colour.** `start` and `wait` are std functions taking `Threads`; a function that
   blocks is the same function in a task or not.
4. **Structured, with no detach.** Every task ends within its handle's scope, which is what lets it
   borrow its starter's locals; leaving a scope without waiting cancels, as Swift's `async let` does,
   so the only implicit thing is cleanup and a scope that wants a result says `wait`. Considered and
   rejected: linear handles that must be waited on exactly once, which fight early returns and need
   the same implicit end anyway, and add a kind of type generics, arrays and control flow must learn.
5. **The handle holds the result**, in the starter's frame, so the backend's table needs no room for
   results of every type. It is never copied, so it doesn't move while the task writes into it.
6. **Capabilities are shared, data is exclusive.** Tasks may share capabilities, which are permission;
   std makes what they reach safe from many threads. Places follow exclusivity over the task's life.
   What a library can't do from another thread is the capability's to declare (`#thread_bound`).
7. **The type marks what may run elsewhere, not the fn.** A task is a bind written into a
   `&thread fn` (spec §5), checked there for thread-bound capabilities, so any fn can be a task's
   entry and a library fn needs no task fn of the program's around it. The entries are still a closed
   set, each start's bind names its fn, so stack bounds per task stay possible. This was `#task` on
   the fn, and `#starts_task` on std's starts, until loans and lent function values were general
   (spec §15, Tasks).
8. **`start` returns no error**, and runs the task at once when it can't run it concurrently; only
   `start_concurrent` and `start_blocking` promise concurrency, and may fail. So most code runs on any
   backend and in the interpreter, and code that needs concurrency says so.
9. **Cancellation fails blocking calls** rather than stopping a task, so a task always leaves through
   its own error paths; a cancelled wait cancels what it waits for and a task's ending scopes cancel
   what it started, so cancellation follows tasks down. Calls that can't be interrupted are listed,
   each with its reason, rather than promised.
10. **The backend is picked per executable when it is built**, as the platform's layer is. `Threads`
   must stay a capability without fields, since `main` receives it, so it can't hold the function
   fields a choice at run time would need; and the blocking calls that would dispatch take `Fs`,
   `Io` and `Proc`, not `Threads`. A test build may pick a backend that simulates IO and time.
11. **No signals for cancellation on POSIX.** A cancel object per slot, waited on with the operation,
   interrupts every call that can be waited on; a signal would add a reserved signal, an
   async-signal-safe handler, and a re-send protocol for no call that the cancel object doesn't
   already reach.
12. **A deadline is the calling thread's, set for a call's extent** (`task::run_within`), and every
   call a cancel stops observes it: their waits are bounded by it as they already wait on the
   cancel object, so a deadline is cancellation at a time, as Decision 9 has it, without a task.
   It was a task cancelled at the time (`start_concurrent`, `wait_for`, `cancel`), which held a
   second thread for every waiting call: two threads per idle kept-alive connection in a server,
   and 25 to 50 µs per request (serve/PLAN.md, Findings 2). Considered and rejected: a deadline
   per socket or a timeout per call (net.md, Timeouts), which covers one kind of call and not the
   others; a deadline that `set` and `clear` change, which a missed `clear` leaves on calls it
   wasn't meant for, where a call's extent restores it on every path; a deadline per task, which
   main's thread wouldn't have, and which a concurrent task would inherit, though structured
   tasks already end with their starter's waits.
13. **A deadline fails calls with its own error, `deadline_passed`**, not `cancelled`: a caller
   tells its own deadline from a request to stop (a server's head deadline closes a connection,
   a stop cancels the server), and neither is the system's `net::timed_out`. A cancel wins when
   both hold, since it stops the whole task while a deadline bounds a part of it. Rejected: a
   passed deadline that sets the task's flag, which would make it stick past the call it was for.

### Decisions made building it

What the Threaded backend's build settled, where this document left room:

1. **`task::Cancel`'s `current` is the running task's slot**, `?*mut Slot`, not a number: slots live
   in pages `task` never releases (`mem::release`), so the pointer stays valid, and `check` is one
   load of its flag.
2. **Capabilities never conflict in a call** (spec §3.1, rule 6), not only at a start: one never
   changes (spec §15, rule 8), so `os::pipe_read{ &proc, cancel = &proc, ... }` passes one twice.
3. **The namespace that declares a handle type implements it**: std's `task` keeps pointers to
   groups and copies results, so the handle rules (spec §15, Tasks, rule 4) don't apply inside it.
4. **A handle that is an array's element ends its loan only with its scope**: which element a wait
   names isn't known to the compiler. Waiting on `loads[i]` doesn't free what that task borrowed;
   the array's scope does.
5. **A wait or cancel on a handle zero on every path, and a start into one that holds a task on
   every path, are compile errors**; on some paths only, they panic at run time. A loop forgets
   what it knows of a handle declared before it.
6. **A defer's body is checked against the loans live where it is written**: it may run at an early
   exit while they still are.
7. **A bind written as a start's `run` has its size and the name of the fn it calls in its record**, after
   its code: `@record_size` reads the size, and a worker names the task in a panic's report
   (`panic in task NAME:`) from the copy (`rt::task_name`).
8. **The interpreter refuses `start_concurrent`** through the platform layer: `os::CONCURRENT` is
   false there, and `os::concurrency_unsupported` stops the run.
9. **On Linux a child started with `die_with_parent` from a task ends with the worker's thread**
   (`PR_SET_PDEATHSIG`), which may end 10 seconds after the task, when the worker has waited for
   another in vain.
10. **KOTOR's mixer shares its device through a pointer** (spec §3.1, rule 6), as the thread did: the game
   reads `pumping` and `underruns` while it runs, so the device can't be the task's alone.

## Asked to stop: std's stop

The API is spec §17, `stop`, and std/stop.ctx; the layers' halves are std/os/windows/os.ctx,
std/os/posix/os.ctx with std/os/linux/sys.ctx and std/os/macos/sys.ctx, and std/os/interp/os.ctx.
This section is how the console's and the system's requests reach a program, and why it is built so.

### How it works

The layer keeps three things in `os::Stop`'s statics: a once-guard, what the program was asked (0
until then, then `stop::INTERRUPT` or `TERMINATE`, set once with a compare and exchange), and an
object that is signalled once it has been asked and stays signalled. The first `stop::wait`,
`wait_for` or `ask` makes the object and installs a handler, behind the guard as Winsock's start is.
The handler and `ask` both record: the first to swap 0 for a reason signals the object; any later
request isn't recorded, and ends the program. A wait waits on the object and, in a task, on the
task's cancel object (Cancellation, above), and returns the recorded reason. Nothing ever reads or
resets the object, so every wait after the first request returns at once.

| | Windows | Linux | macOS |
|---|---|---|---|
| handler | `SetConsoleCtrlHandler`: Ctrl-C and Ctrl-Break `interrupt`, the window closing and shutdown `terminate` | `sigaction` for SIGINT (`interrupt`) and SIGTERM (`terminate`), `SA_RESTART`, both blocked while it runs | as Linux, with macOS's `struct sigaction` |
| object | a manual-reset event, `SetEvent` | an eventfd, written | a pipe, its write end non-blocking, written |
| a later request | the handler returns FALSE: Windows' own handler ends the program, exit code 0xC000013A | the first request put both signals back to `SIG_DFL`, so the signal's default action ends it; one that reaches the handler meanwhile puts them back itself and raises its signal again, which the handler's mask holds until it returns | as Linux |
| waits | `WaitForMultipleObjects` on the event and the cancel event | `poll` on the eventfd and the cancel eventfd, again after `EINTR` | `poll` on the pipe's read end and the cancel pipe |

**What the handler may do.** On Windows it runs on a thread Windows starts for the event: it sets an
atomic and an event, which any thread may. On Linux and macOS it runs on whichever thread the
signal lands on, between any two instructions: it uses only atomics and async-signal-safe calls
(`sigaction`, `write`, `raise`) and keeps `errno` around them. Either way it is a
`#c_callback{ any_thread = true }` (spec §18, Callbacks, rule 6): only the install reaches it, so only
a program that calls `stop`'s functions is threaded by it (spec §15, Entry point, rule 8), and one
that doesn't installs nothing, links nothing more, and has Ctrl-C end it as before. The callback
holds no capability, and makes the `os::Stop` it needs from nothing, as `task::begin` does: a
capability without fields is no bytes (friction.md, 41).

**The console's window closing.** For `CTRL_CLOSE_EVENT` and `CTRL_SHUTDOWN_EVENT`, Windows ends the
process as soon as the handler returns, whatever it returns, or about 5 seconds after the event if
it doesn't. So the handler records `terminate` and then sleeps until the process ends: the program
has those seconds for its graceful stop, and ends when `main` returns or when Windows ends it. That
is why `Reason` tells `terminate` from `interrupt`: a program picks a grace period that fits.

**The interpreter** installs no handler: Ctrl-C ends `ctxc interp`, and the run with it, as it ends a
program without `stop`. Its `Stop` keeps only what `ask` asked, which its waits return; a wait with
a time returns at once, as its `thread::sleep` does, and a wait for as long as it takes that nothing
asked would wait for a request that can't come, so it stops the run, as not supported by interp.

### Decisions

1. **A wait a task can be cancelled out of, and a wait with a time**, as proc's `wait` and
   `wait_for` are, rather than a flag to read or a callback of the program's. The program's shape
   is "serve until asked, then stop gracefully" (http.md, Stopping): a task or `main` waits, and
   cancelling it is how the program stops for another reason. `wait_for` with 0 is the look a
   loop that computes makes between items. A callback of the program's would run on the handler's
   thread, where a signal handler can do nearly nothing.
2. **`Stop`, a capability of its own**, not `Io` or `Proc`. Taking the requests over changes how the
   whole process ends: a library given `Proc` to run a compiler, or `Io` to print, shouldn't be able
   to swallow Ctrl-C. SIGTERM and the system's shutdown aren't the console's, and `Proc` is starting
   programs and reading the environment. With its own capability, `main`'s fields say whether a
   program takes Ctrl-C over, as they say whether it reaches the network.
3. **Installed by the first call, not by a call of its own.** A separate install would be one more
   call that must come first, with a misuse to define (a wait before it). The first wait is when a
   program starts caring; one that wants Ctrl-C taken over sooner, before a long start, looks with
   `wait_for{ nanoseconds = 0 }` then. Until then, Ctrl-C ends the program as it always did, which
   is what a program that isn't ready to stop gracefully wants. It is never uninstalled: a program
   is asked to stop once.
4. **The first request is kept for good.** A request isn't an event to consume: a program asked to
   stop stays asked, so every wait after it returns at once, and a wait that was cancelled leaves
   nothing behind that a later wait could find stale. Nothing is reset, so the object needs no
   reading in the handler, and two waiters, in two tasks, both return.
5. **A second request ends the program at once**, as it would without `stop`, which is common
   practice: a graceful stop that hangs (a connection that won't close, a grace period too long)
   leaves a person a way out, Ctrl-C again, without a second terminal and `kill -9`. The program
   ends as Windows or the signal ends any program, so its exit code says it was ended by the
   request. A request after `ask` counts as the second: the program was already stopping.
6. **`ask`**, so that a program stops itself through the same waits: an administrative request, a
   task that found the program can't go on, a test. It takes a `Reason`, so a program passes on
   what a supervisor told it.
7. **Ignored stays ignored.** A shell starts a background job with SIGINT ignored, and a Windows
   process may inherit Ctrl-C ignored (`SetConsoleCtrlHandler(NULL, TRUE)`): `stop` takes over only
   what would have ended the program, and doesn't turn back on what its parent turned off.
8. **Not handled, each with its reason:** SIGHUP, which servers use for "reload your configuration",
   a meaning a program gives it, not std; SIGQUIT, Ctrl-\, which asks for a core dump; and Windows'
   `CTRL_LOGOFF_EVENT`, which only services see, for any user's logoff, and which doesn't mean this
   program ends.
9. **A handler and an object, not `signalfd` or a thread in `sigwait`.** `signalfd` and `sigwait`
   need the signals blocked in every thread, those started before the install and those a C
   library starts included, or a signal lands on a thread that doesn't block it and takes its
   default action. A handler works on whichever thread the signal lands on, and the object is
   waited on as a task's cancel object already is, with the same `poll`.

## Broken pipes: SIGPIPE

On Linux and macOS a write to a pipe or socket whose reader has gone raises SIGPIPE, whose default
action ends the process, before the write can fail with EPIPE. So std's start (`os::start`,
std/os/posix/os.ctx) sets SIGPIPE to `SIG_IGN` with `signal`, once, before `main`, and every write
fails instead: proc's `write` with `broken_pipe`, net's `send` with `closed`, fs's `write` to a
FIFO with fs's `broken_pipe`. No program declares or calls anything for it. Windows has no
SIGPIPE: the same writes fail with the same errors there (`ERROR_BROKEN_PIPE` and `ERROR_NO_DATA`
are proc's and fs's `broken_pipe`; Winsock's are `net`'s). The interpreter runs inside ctxc, whose start ignores the
signal too, and starts no programs.

- **Children get the default back.** exec keeps an ignored signal ignored, and a program such as
  `yes`, or a shell pipeline, relies on SIGPIPE to end it. So every program `proc` starts has
  SIGPIPE's default action, and SIGPIPE unblocked whatever the starting thread blocks (exec keeps
  the blocked signals too): on Linux the child calls `signal` and `sigprocmask` between fork and
  exec (both async-signal-safe), on macOS `posix_spawnattr_setsigdefault` and
  `posix_spawnattr_setsigmask` (the thread's blocked signals but SIGPIPE) with
  `POSIX_SPAWN_SETSIGDEF` and `POSIX_SPAWN_SETSIGMASK`. A
  program that C code starts on its own (`system`, `popen`) inherits the ignore, as in Rust.
- **Standard output and error.** io's writes have no error to give, and a program that went on
  writing to no one (`program | head`, once head has ended) might never end. So `os::write`, on
  EPIPE from descriptor 1 or 2 when it is a pipe, FIFO or socket (`lseek` fails with ESPIPE),
  puts SIGPIPE's default back, unblocks it on the thread and raises it: the program ends as it
  did before std ignored the signal, and a shell sees 128 + 13, as Go's runtime does. A stream
  that is a file only fails, whatever error its file system gives. Windows'
  console writes stay as they were: an error is 0 bytes written, and the program goes on.
- **Sockets.** net needs no ignore of its own: Linux sends with `MSG_NOSIGNAL` and macOS sets
  `SO_NOSIGPIPE` on each socket (todo/net.md, Signals), which stays right in a library whose
  host program set SIGPIPE back.

Decisions: **an ignore, not a handler that does nothing** (Go's way). A handler's signal is reset
for exec, so children would need nothing, but it is a handler on every thread for the life of the
program, and a SIGPIPE sent from outside would interrupt whichever call it lands in with EINTR. The
ignore costs one call at start and one per spawn. **Process-wide, at start, not a call of the
program's**: the program can't forget it, and the only thing ignoring it changes for a program is
that a write fails rather than kills it.

## Batch files: proc on Windows

`CreateProcessW` starts a `.bat` or `.cmd` file as `cmd.exe /c` with the command line it was
given, and cmd.exe reads that line by its own rules, not `CommandLineToArgvW`'s: `&`, `|`, `<`,
`>`, `(`, `)` and `^` outside quotes, `%NAME%` anywhere, every `"` turning quoting on or off, and a
line break ending the command. An argument quoted only for `CommandLineToArgvW` can then run
another command: `a&calc` runs calc ("BatBadBut", Rust's CVE-2024-24576). npm installs its
programs as such shims (`claude.cmd`), and their arguments can come from anyone. So
`os::spawn` (std/os/windows/os.ctx) never lets `CreateProcessW` run a batch file itself:

1. **The program's full path**, for every program, found where `CreateProcessW` would look
   (`find_program`): a name with `\`, `/` or `:` from the working directory; any other in the
   executable's directory, the working directory (unless `NoDefaultCurrentDirectoryInExePath` is
   set), the system directory, the 16-bit system directory, the Windows directory and PATH,
   through `SearchPathW` with that list. A name whose last part has no `.` is NAME.exe (as a
   path, NAME.exe if there is one, else NAME); `CreateProcessW` doesn't read PATHEXT, so a bare
   `claude` never finds `claude.cmd` (name it `claude.cmd` to start it). `GetFullPathNameW` makes
   the path full and normal, and it is what `CreateProcessW` is given to start
   (lpApplicationName), so the file checked is the file that runs. No such file is `not_found`, a
   directory `permission_denied`.
2. **Which programs are batch files**: those whose full path ends in `.bat` or `.cmd`, in any
   case, after the dots and spaces at its end (`is_batch_path`). `CreateProcessW` decides on the
   path it resolved, not on the command line's text: `t.bat\.`, `t.bat/.`, `C:\dir\t.bat\.` and
   `t.bat\x\..` are all `t.bat` to it, and were run through cmd.exe with arguments quoted only for
   `CommandLineToArgvW` while the first version of this checked argv[0]'s text, as a review found.
   The full path also keeps cmd.exe from searching again, by its own rules, from the child's
   working directory.
3. **cmd.exe, run by std**: the system directory's `cmd.exe` (never COMSPEC's), as the
   application, with the line `cmd.exe /e:ON /v:OFF /d /c ""SCRIPT" ARGS"`. /e:ON turns command
   extensions on, which the escape of `%` needs; /v:OFF turns delayed expansion (`!NAME!`) off;
   /d skips the registry's AutoRun commands. A line with more than two quotes loses its first and
   last to /c, which leaves `"SCRIPT" ARGS`.
4. **Each argument** (`batch_arg_into`), as Rust's std passes it (`make_bat_command_line`):
   - quoted if it is empty, ends in `\`, or holds anything but ASCII letters and digits,
     `#$*+-./:?@\_` and non-control characters past ASCII; so every character cmd.exe reads
     outside quotes is inside them;
   - a `"` written `""`, which leaves cmd.exe's quoting as it was, with the backslashes before it,
     and before the closing quote, doubled;
   - a `%` written `%%cd:~,%`: cmd.exe keeps the first `%`, and `%cd:~,%`, the empty substring of
     the working directory's variable, stands between it and what follows, so no `%NAME%` in the
     argument is expanded, and its text arrives as it was. A `%` in SCRIPT's path is written the
     same way, and a path with a `"` or ending in `\`, which no file's has, is refused;
   - **refused** with `proc::bad_argument` if it holds a CR or an LF, which would end cmd.exe's
     command; nothing is started. A NUL is refused before that on every platform (`proc::spawn`):
     no command line can hold one, and a C string ends at it.
5. **The whole line**, `cmd.exe` and its switches included, is refused with `proc::bad_argument`
   if it is longer than 8191 characters, the most cmd.exe takes: cmd.exe would refuse it itself
   ("The command line is too long.", exit code 1), but only once it had started.

Steps 4 and 5 make the line cmd.exe is given safe: no argument runs a command or expands a
variable there. What the batch file does next is its own. It sees its arguments as cmd.exe split
them, with their quotes (`%~1` drops them), and one that hands them straight on with `%*` gives the
program it runs a command line that, read by the UCRT's rules (`""` inside quotes is a `"`, as
Node, Python's own builds and Rust read it), holds each argument exactly as it was
(cases/Proc/batch_file_arguments_node). One that parses them again can still be made to run or
expand them: `set A=%~1` with `a&echo x>f` runs `echo`, `call` expands `%cd%` and doubles `^`, and
a script that turns delayed expansion on expands `!NAME!`. `CommandLineToArgvW`, which std's own
`args` uses, and msvcrt.dll (MinGW's C runtime) read `""` inside quotes as a `"` that also ends
them, so a single argument with a `"` reaches such a program in pieces: `a" --inject` is `a"`
and `--inject`, a flag of its own (cases/Proc/batch_file_arguments). Options'
`strict_batch_arguments` refuses an argument with a `"` with `bad_argument`, for a caller that
forwards text from elsewhere to a shim around such a program.

An argument too long for any line cmd.exe takes (a third of its bytes is already more than 8191
units with the rest of the line) is refused before the line's room is allocated, so that a large
argument from elsewhere can't make `spawn` ask for many times its size.

Decisions: **escape, and refuse only what can't be escaped**, as Rust does, over refusing batch
files with arguments (Node's fix): npm's shims are how many tools are installed on Windows, and
their arguments are ordinary text. **`""` for a quote**, not `\"`: cmd.exe has no escape for a
quote inside quotes, and `\"` would end its quoting there while the program's reader stays
inside, exposing what follows to cmd.exe. No encoding of a quote keeps both cmd.exe's quoting and
`CommandLineToArgvW`'s, so the one that keeps cmd.exe's, and the UCRT's, wins.

## Pseudo-terminals: std's pty

`std::pty` (std/pty.ctx) runs a program on a pseudo-terminal: `os::pty_open` and the rest, in
std/os/windows/pty.ctx, and std/os/posix/pty.ctx with a part for Linux and one for macOS. The program is
started by the layer's own start of a program (`os::start_program`, which `os::spawn` calls without a
terminal), so that it is found, its arguments quoted and its errors told as `proc::spawn`'s are.

- **Windows.** `CreatePseudoConsole` with two of proc's pipes, whose ends here are overlapped, so that a
  cancel stops a read or a write, and `PROC_THREAD_ATTRIBUTE_PSEUDOCONSOLE`. The program gets
  STARTF_USESTDHANDLES with no handles, or it would get this program's where those are redirected, and
  no console process group of its own, which would have Ctrl-C off. "Ctrl-C ignored" is inherited
  otherwise too, from this program's own flag, which only `SetConsoleCtrlHandler(NULL, FALSE)` in this
  program clears. The flags are 0: the others but one (inheriting the cursor) aren't documented.
- **Windows' end.** From 11 24H2, `ReleasePseudoConsole` has the console host end with its last client,
  and the output's pipe with it: the end `read` tells of. It is looked up as the program runs, since a
  program that imports it doesn't start on an older Windows. There the pool waits for the program
  (RegisterWaitForSingleObject) and then calls `ClosePseudoConsole`, on its own thread, as that waits
  until the output has been read. `close` closes this program's end of the output first, so that no
  version of `ClosePseudoConsole` can wait for a reader.
- **Linux and macOS.** `posix_openpt`, then the line (the program's side) is opened here too, to set its
  size, which macOS refuses before, and IUTF8. Linux's child takes it by `TIOCSCTTY` after `setsid`, in
  the branch between fork and exec; macOS's by opening it as its first file action after
  POSIX_SPAWN_SETSID. Every signal's action is made the default again, and none is blocked: a shell that
  ignores SIGINT or SIGHUP as its starter did has no Ctrl-C.
- **The end there.** Linux's `read` fails with EIO once nobody holds the line, which is the end. It takes
  writes to such a line until its buffer is full, and then says neither that there is room nor an
  error, only POLLHUP: so `write` polls before each write.
- **macOS drops what nobody has read** when the line's last holder closes it. Holding the line open here
  keeps the program from ending. So a thread reads the master from the start into a ring of 1 MiB, and
  `read` takes from it. This was measured on a Mac by another program (GitBench's terminal), whose
  answer it is too. std's has been compiled for macOS, and not run there.
- **`close` on Linux and macOS** closes the master, for which the system sends SIGHUP to the session's
  leader and, once that has ended, to its foreground group (`tcgetpgrp`, asked before), which is told here
  too. After the leader has ended, or `grace`, it ends (SIGKILL) what is left of those two groups in the
  session, as /proc or `getsid` tell of them, but for what ignores SIGHUP (SigIgn, or `p_sigignore`),
  since that is what `nohup` does. Jobs in the background are left to the shell, as when a window is
  closed. The leader is reaped last, so that its id, the session's, can't be another's meanwhile; that is
  also why `wait` leaves it unreaped.
- **`close` on Windows** ends what is on the console. No call tells which processes are, but from inside
  the console, so the program's Job Object, which limits nothing, gives those it started, and
  `NtQueryInformationProcess` (class 49, ProcessConsoleHostProcess, not documented, there since Windows 7)
  the console host of each: the one that is a child of this program, and not its own console's, is the
  terminal's. Without that call only the program itself would be ended here; the host still tells the
  others, and Windows ends each that hasn't gone 5 seconds later. That is also what happens when this
  program ends without `close`.

Its tests (std/tests/pty.ctx) run the test program itself on the terminals, as std/tests/pty_child.ctx
says, whose `#test_main` leaves all else to std's runner.

## Long paths on Windows

Win32 refuses a path of MAX_PATH (260) units or more, and a directory to create of 248 or more,
unless the program is long-path aware: a manifest that says so, and the machine's
`LongPathsEnabled` key. std counts on neither. A verbatim path (`\\?\C:\x`,
`\\?\UNC\host\share\x`) reaches 32767 units from any program, but Win32 hands it to the kernel
as it is, unnormalized. So `wide_path` (std/os/windows/os.ctx), which turns every path std gives
Win32 into UTF-16, does what Win32 would have done first:

1. **Left alone**: a path that starts with `\\?\`, `\\.\` (either separator) or `\??\`, the
   caller's own device or verbatim path; and an absolute path (`C:\`, `\\host`) shorter than 248
   units, which nothing Win32 does to it can make longer. These go as written, as they always
   have.
2. **Made full** otherwise, by `GetFullPathNameW`, the function Win32 itself makes a path full
   with before the kernel sees it: `/` becomes `\`, `.` and `..` go, separators collapse, a
   relative or drive-relative path is joined to its working directory, a part's trailing dots and
   spaces are dropped (`f.txt.` is `f.txt`), and a device's name is a device (`\\.\NUL`) where
   Win32 takes it for one. It takes input of any length.
3. **The threshold**: a full form of 248 units or more goes as the verbatim path of that full
   form, `\\?\` before a drive's and `\\?\UNC\` in place of a share's `\\`. 248 is
   CreateDirectoryW's limit and leaves `dir_open`'s `\*` under MAX_PATH, so one threshold serves
   every call. Shorter, the path goes as the caller wrote it, unless only its written form was
   long (a `..` that shortened it), which then goes as its full form, plain.
4. **A folder's listing** (`dir_open`) makes the whole search full, the path with `\*` after
   it (`wide_search`), not the path alone: Win32 drops a trailing space only from a path's last
   part, so `x\bar \*` lists `bar `, where `bar ` made full and `\*` put after would list `bar`.
   (A trailing dot it drops from any part: `bar.\*` lists `bar`, long or short.)
5. **What keeps today's behaviour**: anything short; and a long path whose full form is a
   device's (`...\NUL`), which goes as written and fails as it always has rather than reach the
   device. Since the verbatim path is Win32's own full form, a trailing dot or space or a device
   name never makes it name another file than the plain path would.

Paths std gives back don't gain a prefix the caller didn't give: `resolve`
(`GetFinalPathNameByHandleW`), `working_dir` (a working directory a parent set as `\\?\C:\x`)
and `exe_path` (`GetModuleFileNameW` of a program started by its verbatim path) leave the prefix
out (`plain_of`), but only where `GetFullPathNameW` makes the plain path itself, so that it names
the same file; a file named `dot.`, which only a verbatim path can make, keeps it, and `resolve`
then gives it as Windows does, `\` and all, since `//?/` isn't a verbatim path. So does a prefix that
can't go at all (`\\?\Volume{...}\`, `\\?\GLOBALROOT\`). `make_absolute` from a working
directory kept verbatim joins with `\`, and makes the path's `/`s `\`s, since a verbatim path
takes no `/` (it doesn't remove `.` and `..`, here or anywhere).

`proc::spawn` starts a program whose full path is long by its verbatim path (lpApplicationName),
which `CreateProcessW` takes. A program the caller names by a verbatim or device path is found as
spelled, not made full, so `\\?\C:\x\t.exe.` is never `t.exe`: that file's attributes are asked,
and it is what runs (its own GetModuleFileNameW then says `t.exe`: Windows' doing). A program
by a volume's path (`\\?\Volume{...}\`) `CreateProcessW` refuses (ERROR_INVALID_PARAMETER); a
working directory by one it takes. A batch file's long path isn't: cmd.exe runs it, and cmd.exe isn't
long-path aware. A working directory (`Options.dir`) of MAX_PATH or more can't be had at all:
Windows keeps a process's working directory under MAX_PATH unless the process is long-path
aware, verbatim or not (`ERROR_DIRECTORY`); std passes it as given and reports that error.

Tests: std/tests/long_paths.ctx (lengths either side of 248 and 260 and past 300, a junction
below a long path, `/`, `\`, `.` and `..`, trailing dots and spaces, `NUL`, a share through
`//localhost/C$`), cases/Fs/long_paths (the caller's own verbatim paths) and
cases/Fs/long_paths_relative (a relative path a working directory makes long, a program started
from a long path, a verbatim working directory, `t.exe.` beside `t.exe`, a volume's working
directory) and cases/Proc/exe_path_keeps_a_verbatim_prefix (exe_path of paths no program can be
started by).

## Modules

The language's side is spec §10, Modules and Re-exports. This section is how ctxc builds them,
and why they are as they are.

### How it is built

- **Which files are inside which module** is the driver's (ctxc/modules.ctx, `find`), before
  the checker runs, for every command that checks a program. For each of the program's own
  files it walks up from its folder to the root of the file system, asking each folder once
  whether it holds an `api.ctx`; each that does is a module, the next one up its parent. A file a
  build program generates counts as in its executable's root: `analyze` takes a place for each
  file, which `ctxc build` takes as `--place DIR` before a file and `ctxc graph` writes as a
  `place` record after the generated file's. A module's folder is shown as its `api.ctx` is
  named, so messages name it as they name its files. `expose` paths are resolved there too,
  against the folders' keys (`Module.exposes`).
- **Names.** A namespace's table still maps a name to one entry; the other declarations of the
  name are chained from it (`Decl.next`). Each declaration has a `scope`: the outermost module
  whose inside sees it, or none for everywhere; a struct, union or enum has an `open` scope too,
  where its fields or variants are seen. Every lookup goes through `lookup` or `member`, given
  the module the code is in (`Scope.from`, or the name's file): it returns the first
  declaration that code sees, or failing that the first it doesn't, so a hidden name resolves
  and its one error comes from `record_ref` (`hidden_use`), not from every place that resolves names.
  Two declarations of a name clash when their scopes nest (`overlaps`): for a program without
  modules every scope is the same, and `add_name` reports exactly what it did before.
- **api.ctx files.** `collect` declares an api.ctx's declarations without naming them
  (`api_decls`). `settle_modules`, before any type is resolved, takes the modules deepest first:
  each api declaration pairs with the definition of its name in the module's own files (a fn's
  or an opaque type's signature, a capability's fields), restates a declaration a nested api made
  visible inside the module, or is complete and named itself. Pairing and restating widen what
  they declare (`widen`): its scope becomes the module's parent, its `open` scope too unless an
  opaque `type` narrows it, and a clash this makes is reported once (`reclash`). A half has no
  name in any table: uses name the definition, so a fn has one identity at every level and
  lowering never sees a half.
- **Checking the contract** waits for the bodies' inferred error sets (`check_apis`, after
  `infer_sets` and the replay of the bodies' escape checks): a half is resolved with its definition's generic parameters, so their
  types are the same ids, and compared field by field (`compare_half`); a fn's `!T` gets the
  error that writes its set (`result_set`); and the names in each api declaration's types are
  looked up in the side table of uses for any that is hidden where the declaration is visible
  (`leaks`). Opaque types are checked where code looks inside one (`opaque_here`): a field, a
  literal, a variant, a match or `is`, `@as` on an enum. What a fn keeps (spec §14, Escape
  check) is its half's `from` and `into`, which `resolve_sig` gives the definition as its
  contract before the bodies are checked, and `check_contracts` compares with the summary once
  it is inferred.
- **After the checker** nothing changes: the IR names functions by declaration, and C names are
  made unique already (emit_c.ctx, `unique`), so two hidden `gff::put_row` are two functions.
- **Tooling.** `ctxc where` lists a name's declarations with their modules and scopes
  (modules.ctx, `where`). `ctxc api` takes what files outside the folder name of it, from the
  side table of uses, and what those declarations' types name in turn, then writes fns'
  signatures with their inferred sets and contracts (`kept_of`) and moves what is complete without a body out of its file
  (`first_api`), since such a declaration is the api's alone.

### Decisions

1. **Why modules.** Every name was visible everywhere and a namespace open to any file, so
   nothing told a function callers depend on from one file's helper: a changed signature broke
   code anywhere (friction.md #14); a library had no contract to read, and `!T`'s inferred sets
   made what it fails with known to the compiler alone; a subsystem's state went in `World`;
   and parallel agents agreed on helper names by message (#5). Private declarations one at a
   time (an attribute, a private namespace, file-private names) answer the last two but give no
   contract and hide helpers others could reuse. Public by default stays: an agent that finds a
   helper calls it rather than writes it again. A boundary is drawn on purpose, where a contract
   is wanted.
2. **The contract is a file, checked both ways.** C has headers because it compiles files
   separately, and checks them against nothing but the link; Ada's spec and body can't drift,
   but every package needs both; Go's capitals and Rust's `pub` spread the contract through the
   implementation; Go's ban on import cycles comes from compiling packages separately. ctxc
   compiles the whole program, so a contract file isn't needed to build anything: as OCaml's
   `.mli`, it is optional and exists only as the contract, and an opaque type in it is still
   passed by value, its size known.
3. **A file's place decides** which modules it is inside, not the build that adds it, and a
   module whose `api.ctx` isn't in the program is an error: otherwise a build that added a
   module's subfolder alone would make its files public. Folders are asked up to the root of the
   file system, once each.
4. **A generated file is in its executable's root**, as §19 says it is "in one of its
   directories": a generator writing code for a module's internals, as one for an ECS would,
   needs to see them. It can't be named `api`: an `api.ctx` is written by hand.
5. **An opaque type has its zero value outside**, and `==`, `@hash` and an order where it has
   them: a zero value is a property of its bytes (§11, Initialization), which every allocation,
   static and struct holding one already has, and comparing names nothing inside it. `@as` on an
   opaque enum does name its values, and is an error.
6. **Attributes**: a fn's half has `#comptime`, which changes how callers use it, and its
   definition the same; the rest are the definition's.
7. **An `extern fn` may be declared in `api.ctx`**: it is complete without a body. A
   capability with fields is made only inside its module, as statics are reached only there:
   otherwise a module adding to the namespace could make one.
8. **A definition matches its api exactly**: its context fields in the api's order, names and
   `mut`. It may write `!T` for the api's `E!T` when its body is inferred to fail with E's
   errors, so a set is written once, in the contract, and still checked.
9. **A contract's open set is open, and names what made it so.** std's file and process sets
   are open, since an OS can fail in new ways, so a body that reads a file has an open set.
   Its contract is open too, with the same errors, and names the sets: `error(fs::Error,
   bad_magic)`, written by `--fix` in the fewest names (`written_set`: the largest alias first,
   std's or the api's own). Considered and rejected: closing std's sets, which would promise
   what the OS doesn't; letting a contract say `!T`, which would leave its errors to the
   body; and an open contract as "at least these errors", which would let the module's files
   add errors of their own without the contract changing. `fs::Error` lists `task::cancelled`,
   as `proc::Error` does: every file call checks for it before it blocks.
10. **Tests get no exception.** A `#test` fn sees what its file sees: one inside the module tests
   its internals, kept where the agent changing them works; one outside tests the contract.
   Considered and rejected: a `#test` fn that sees past every boundary (a test is a fn other
   code may call, and could hand a hidden function on), and a list in `api.ctx` of outside
   folders that may see inside (a module's guarantee would depend on files it doesn't own).
11. **Re-exports never rename and never widen** (spec §10, Re-exports): a name means one thing,
    with one type, at every level it reaches, so `let f = gff::read` has one type wherever it
    is written. The directive is `expose`, not `export`, which brings TypeScript's forms with it
    and, this close to C, means the linker's symbols.

## `use`, and std as a namespace

The language's side is spec §10, std's namespace and `use`. This is how ctxc does it.

- **One top level.** Every file, std's included, is collected into `ROOT` (check.ctx,
  `declarations`); std's files declare `namespace std`, whose space is `Checker.std_ns`, and only
  files before `std_files` may (`collect`). `std_decl_top`, `std_decl` and `std_fn` look under it.
  Messages name std's declarations by their `qual`, `std::alloc::out_of_memory`, as call paths
  and an error's text at run time do.
- **A file's `use`s** are resolved once every declaration is named and the modules' scopes are
  settled (`resolve_uses`, after `settle_modules`): each entry of each top-level `using`
  declaration (syntax.ctx) becomes a `UseName`, its path walked from `ROOT` with `member`, and a
  map per file from the name it gives to it (`use_maps`, `use_at`). The collisions are checked
  there (`use_collision`), against the file's other `use`s and the tables of `ROOT` and of each
  namespace the file declares into (`declared_into`). `lookup` takes the file and looks in its
  `use`s when the walk outward reaches `ROOT`, before `ROOT`'s own table.
- **What a name reached through.** `record_ref`, where every name's referent is recorded, asks
  `trace_use` whether a name written alone (not after `::`, `after_colons`) is its file's `use`
  of what it names: that `use` is then used, and the place is added to `traces`, which `ctxc api`
  reads to write an api.ctx's `use`s (modules.ctx, `uses_for`). `unused_uses`, after every other
  check, reports a `use` nothing named, in a file with no other error, with its removal as the
  fix (`use_removal`).
- **std has no rule of its own.** Lookup treats std's code as the program's: the compiler's
  names are reserved (`reserved`, at each path declaration and each `use`), so nothing the
  program declares can take one from std's code, and `compiler_attr` takes a one-name attribute
  that is the universe's as the compiler's wherever it is written. Nothing is found by type:
  an `@fmt`'s pieces are written by the language or by a writer named at the hole (spec §13,
  Formatting), so a library's `@fmt` means the same in every program.
- **Build programs.** ctxc/build's files, `build::` and `Build`, and ctxc's lexer and parser
  (drive.ctx, `build_extras` and `FRONT`) are files of the build program at its top level,
  numbered after std's files and before the program's own: `std_files` ends before them and
  `Checker.own_from`, where the program's own files start, after them (main.ctx, `analyze`), so
  they are neither std's nor the program's to fix. They are in modules by their folders as any
  file is (modules.ctx, `find`, from `std_files`): ctxc/build is one, whose api.ctx is what build
  programs and generators name, and ctxc's lexer and parser are in none. Only a build program
  has `build::Build`, which the checker finds among them (check.ctx, `build_cap`).
- **std's names without a `use`.** A name of std's top level (a namespace, a capability,
  `Args`) that a file outside std writes alone, with no `use` of it, is unknown, as any name
  nothing declares. Where the error is reported (`unknown`, and `resolve_segs` for a value),
  `note_std_miss` notes it; `offer_std_uses`, after every other check, adds to each such error
  what std's is and a safe fix, one edit for the file with all its missed names
  (`std_use_edit`): added to the file's `use std::{...}`, or its `use std::NAME` made a group,
  or a line before its first `use`, or before its first declaration and the comment above it
  (after the comment above a namespace). Every error of the file has the same edit, which
  `ctxc check --fix` makes once. A name a namespace the file declares into has too would
  collide with the `use`: its error says to write the whole path, and has no fix. `ctxc check`
  checks a project's build program first (drive.ctx, `check_once`), so its files are fixed too,
  and a program in std's directory may have std's files fixed (`in_std`).

## `#comptime` calls and literals

The language's side is spec §18, Comptime fns, and §11, Literals. This is how ctxc does it.

- **The fns.** `comptime_attr` checks a `#comptime` fn's declaration once the signatures are
  resolved (`compiler_attributes`) and puts it in `Checker.comptimes`, and in `ct_fns` in order.
- **A call** of one (`call_args`) outside a `#comptime` fn's own body is *computed*: its
  arguments are checked to be known while compiling (`check_comptime_args`, which walks each
  argument for a local or context field declared outside it, a `..`, a `try` or a `return`,
  `runtime_part`), it is put in `ct_calls` and `ct_list`, and its type is the fn's result's
  `T`, even for a `!T`. A bind of one is an error there, and naming one as a value in
  `path_expr`. The one argument without its name is a parser's `syntax::Item.bare`, the only
  item of braces after a path that isn't a pun, which the parser leaves to the checker
  (`long_pun`); `bare_arg` takes it, or a pun of another name, for the field of a `#comptime` fn
  of one field, in `bare_args`, and `item_name` is what every field-matching walk asks for an
  item's field; `not_bare` reports one that isn't.
- **Computing** (`comptime_value`) waits for a program without errors, as consts that are run
  do (`evaluate`, after the consts), or for the first lowering or folding that needs the value,
  and keeps it in `ct_values`. `comptime::call` runs, for a fn that isn't generic and whose
  every field is a `strlit`, an `intlit` or a `floatlit` given a literal, the fn's own program
  (`lower::alone`, kept in `ct_progs`) on the literals (`on_literals`: a string's bytes, or a
  number's exact digits, sign and power of ten from `check::number_literal`), with the value
  cached by fn and literals (`ct_cache`), since ctxc's own source makes a thousand such calls;
  for any other call, the call as a program of
  its own (`lower::alone_call`: a main that makes the call, `computing`, where every other
  `#comptime` call is the value it was computed to). The result is read back by the fn's
  result's type; a `!T`'s error is a compile error at the call (`unwrapped`). A call whose type
  arguments hold a generic parameter of the function it is in is an error there: it is computed
  once. Lowering writes each computed call as its value (`braced`), and folding and an array
  literal's static view take it as known (`fold_node`, `is_known`); its derived set is empty.
- **Literals** (`str_lit`) are a `strlit`, a `[N]u8`, a `cstr` (checked for a NUL; lowered as
  `Val::cstr`) or a `[]u8`. Where another type is expected, `named_literal` finds the
  `#comptime` fns of one `strlit` field that give it (or of an `intlit` or `floatlit` field, for
  a number literal where a struct or union is expected), for the error's message and fixes alone,
  and names each as the file can (`call_name`: the shortest end of its path that names it there,
  or for std's, its namespace with the file's `use` added by `std_use_edit`); a multi-line
  literal goes on lines of its own (`wrap_literal`).
- **`--fix`** checks in `Mode::fix` (main.ctx), which sets `Checker.fixing`: a quoted literal
  of a file of the program's own (`own_file`) whose `\xNN` runs spell characters
  (`lexer::spelled`) is an error with the characters as its fix (`spelled_fix`), joined with the
  call where a literal gets both.
- **The lexer** reads a literal's UTF-8 (`char_at`; a character literal stays one ASCII byte),
  `\u{H}` (`unicode_at`; `str_value` writes its bytes), and reports each character that can't be
  seen (`invisible`, Unicode's Cc, Cf, Zl, Zp and Zs but the space, Cf as `FORMAT`'s ranges): in
  a quoted literal with its escape as the safe fix (`unseen_in_literal`), and in a multi-line
  literal or a comment as one to remove (`raw_lines`, `comment_char`). A literal with one is
  still a str token, so nothing else follows from it. Columns stay in characters
  (`source::position`), so an error after `"café"` is where it reads.

## Decisions made

- **Panic call paths** (spec §15, Call paths; How ctxlang maps to C, call paths): frames the
  compiler keeps, passed from caller to callee, on at optimization levels 0 and 1 and in every
  test build, off at 2 and 3 unless `build::trace_calls` says so; every build names the function
  a panic is in. Walking the native stack was the other way: it costs nothing until a panic, but
  a return address names a ctxlang line only through the C compiler's debug information, which
  isn't in the executable on macOS, is in two formats on Windows (DWARF from MinGW, CodeView from
  `zig cc`), and has no frame for a function the C compiler inlined; and a table of return
  addresses can't be written in C. The frames are exact, the same from the interpreter, and need
  nothing at run time. What they cost decided when they are on: 4% on ctxc at `-O1`, and at
  `-O2` 4% on KOTOR's script VM and 8% on its Bink decoder.
- **Bind storage** (How ctxlang maps to C, `&fn`): frame slots where an earlier record can't
  still be called, a stack of records released on return otherwise, and static or one-per-pair
  records for `fn` values. The interpreter keeps its own representation, a fresh record for each
  bind, so the tests compare the C against it.
- **Several C units, with small functions copied.** A big program's C is units of about 256 KiB,
  grouped by the files that declare their functions, compiled in parallel and cached by hash
  (emit_c.ctx, "Units"; drive.ctx): 99K lines took 63 s at -O1 as one file and 8.4 s as 61 units
  on 24 processors. C inlines only within a unit, so a function no other unit names is static,
  and one of fewer than 32 statements and expressions that another unit calls is copied into it,
  static (emit_c.ctx, `share`): ctxc runs within 1.5% of one file, for 16 to 46% more C. A limit
  of 48 gained nothing; gcc's `-flto` was as fast at run time but made every link of KOTOR take
  54 s, and `-flto=auto` runs its jobs one after another on Windows.
- **Direct borrowing summaries.** A checked-AST pass infers whole-parameter success/error
  origins plus pointer-store effects, then the bodies' escape checks run with them. A body is
  checked once: what its check does that a summary changes (`Late`: what each local is derived
  from, the escape checks, a call's keeps and its parts' order, and the flow errors, which are
  reported only in a body without other errors since its start) is recorded in order as it
  is checked, and done again in that order once the summaries are made (`replay_bodies`), with
  the body's derived sets made again and its errors counted from its start. Checking every body
  a second time did the same, and was a fifth of checking KOTOR. Each store
  says which fields' places, or what they point to, it goes into, and a call keeps what its
  callee's stores say (`check_keeps`): the `into` of a contract. An origin is a field as it
  is, or what its pointees hold (`PRIME`), so a value read through `&doc` holds what `doc`
  holds, not `doc`; a local's origins put there by a call that stores through `&local` are
  marked `DEEP`, what its pointees hold, so that they don't say where a store through it goes.
  A call whose callee's summary or contract says its result is fresh memory (spec §14, Escape
  check, rule 5) gives the result a site (`fresh_site`), a local of the body summarized,
  numbered down from `LOCAL_MOST` past the program's locals: the result is its address, a store
  through it goes into it, and what leaves the body holds where its memory is (`site_region`)
  and what it holds (`expand_locals`), not what that memory held. A body whose success values
  are sites' addresses alone is fresh itself (`fresh_sites`). In a body's escape check a local
  given fresh memory points only where that memory is (`fresh_points`), which is where a
  call's store through it goes (`move_parts`), not into the locals what it holds reaches.
  Locals that hold copies of one value share its pointees: a store where one points goes where
  the others do (`spread_deep` over `BorrowBody.copies` in a summary, a field's pointees
  among them; `add_local_deep` over `copy_links` in a body's check). What a call maps of a
  summary's parts is found once for each version of the summary (`summary_subs`), and a
  local's part once for each change of its sets (`local_part`, `BorrowBody.vers`).
  What the tasks in a handle return (spec §14, Escape check, rule 9) is kept apart from what
  they borrow, which the task walk follows. In a summary, origin `k | TASK_OK` is what the
  tasks in `mut` handle field k return when they succeed and `k | TASK_ERR` what they fail
  with; a call maps them, as it maps a field's, to what the starts into the handle it passes
  there found (`borrow_map_args`), and a summary's `results` say what the tasks a fn starts into
  its handle fields return, which its caller adds to its own handle's (`put_results` in the
  summary, `check_keeps` in the body). A start adds what a direct call of the bind it lends
  would return (`borrow_lent`, `lend_results`, the `lend` Late), and a fn written `-> R from
  task` returns them, success and error apart when R is the tasks' result type
  (`returns_tasks_result`). In a body, each handle has two derived sets, its tasks' success and
  error; each local's derived set has a plain twin, what it holds by any other way, so that an
  escape that only a task's result makes says so (`describe_task_escape`). A body that starts
  a task is replayed twice, the first time quietly (`replay_bodies`), so that a wait at a loop's
  top sees the task the loop's last time round started.
  Cycles of calls are found as the summaries are made, Tarjan's way (`borrow_fn`): a call
  into a cycle still being made sees what it has, empty at first, and when the walk is back at
  the cycle's first fn the fns that saw too little are made again, and those calling one that
  grew, from where their locals' origins ended, until none grows (`borrow_settle`). Then no fn
  outside the cycle has seen it yet. Checking ctxc's ~2,700 fns makes about 3,400 summaries;
  the inference takes about three times what it did before contracts (about 400 ms of 2.8 s),
  most of it the cycles of the parser and checker and the `mut` fields' origins. Calls through function values go by their
  types' contracts, which `check_fn_values` holds each fn made a value to. Effects carry
  stored types through generic substitution so byte-copy helpers stay precise. Outputs
  conservatively include possible stored origins; this does not model memory aliases,
  allocation lifetimes or struct fields apart: a list that holds a pointer to a local arena is
  derived from it whole.
- **Not planned: generating declarations inside the running compile** (Zig's `inline for` over
  fields with types as values, or Jai's `#insert`). It needs lazy analysis or a fixed-point loop
  in the checker, and generics would become compile-time values. Generated code is written out
  as real `.ctx` files and compiled in a later step, so errors point at files a person can open
  and a generator can't observe its own output. Revisit only if reflection and compile-time
  consts fall short on real code.
- **No checking in a child process for the language server:** every buffer and every answer
  would cross a pipe on each edit. A panic ends the server and the client restarts it; the
  recovery test keeps that rare.
