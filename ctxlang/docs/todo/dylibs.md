# Dynamic libraries: loading C's, building ones C calls

Two directions over the same files: a ctxlang program that loads a C library while it runs, and a
ctxlang library built as a `.dll`, `.so` or `.dylib` that C (or any language with a C FFI) loads.
Plugins, ctxlang loaded by ctxlang, are [plugins.md](plugins.md), and use the loader below.

**To settle first:** rule 4 rests on what the escape check followed, which the language no longer has
([task-rule.md](task-rule.md)): nothing ties what `find` gives to its library, and using it after the library is
closed is using memory that is gone.

*Done when:* engine/trials/stream_demo/bench.ctx, the one binding that finds symbols itself
(`GetModuleHandleW` and `GetProcAddress` on kernelbase), uses std's `dylib` instead; a std test
opens a system library (kernel32.dll, libc.so.6, libSystem.B.dylib), finds a function and calls
it, and gets `dylib::not_found` and `dylib::load_failed` where it should; storing a capability
made from a found address past its `Library` is a compile error (rule 4); and a C program loads a
ctxlang library built by `build::library`, calls its exported fns, and links nothing else of
ctxlang's. The GL bindings (ui/sdl, kotor/lib/platform/sdl.ctx and render_gl, examples/glfw) keep
`SDL_GL_GetProcAddress` and `glfwGetProcAddress`: a GL function past 1.1 comes from the context's
loader, not from the library's symbols (on Windows, opengl32.dll exports GL 1.1 alone).

## Loading a C library

```ctx
namespace vk {
    capability Loader { get_instance_proc_addr: extern fn{ instance: ?*u8, name: cstr } -> ?*u8 }
    error missing{ name: []u8 }

    fn load { mut libs: Libraries, lib: dylib::Library } -> !Loader {
        let p = dylib::find{ &libs, lib, name = "vkGetInstanceProcAddr" } ifnull { return missing{ name = "vkGetInstanceProcAddr" } }
        return Loader{ get_instance_proc_addr = @cast(_, p) }
    }
}
```

1. **`Libraries`** is a capability without fields that `main` receives (spec §15, rule 3): loading
   code into the process is an effect, as reading a file is. It is std's, beside `Fs` and `Proc`.
2. **`dylib::open{ &libs, name }`** loads a library by its file name as the platform has it
   (`vulkan-1.dll`, `libvulkan.so.1`, `libvulkan.1.dylib`), which the binding picks for the
   platform it runs on, and gives a `dylib::Library`. std completes no bare name: on Linux a
   library is installed under its versioned name (`libvulkan.so.1`), and the unversioned
   `libvulkan.so` that a completion would give is there only with the development package. **`dylib::open_path{ &libs, path }`** loads one file. Both fail with
   `dylib::not_found{ name }` or `dylib::load_failed{ name, reason }`, `reason` being the
   platform's text (`dlerror`, `FormatMessage`).
3. **`dylib::find{ &libs, lib, name }`** gives the symbol's address as a `?*u8`. Turning it into a
   function is `@cast` into a capability with fields (spec §15, rule 5), as GL's loader does today:
   an unchecked operation, so it stays in the binding's namespace and `deny_unchecked` keeps it
   there (spec §19, rule 17). std can't check a C symbol's type; the binding states it once.
4. **What `find` gives borrows the library.** Its result is derived from `lib` (spec §14, Escape
   check): `dylib::close{ &libs, lib }` ends it, and a capability made from a found address can't
   outlive the `Library` it came from. A library a program keeps for its whole run is simply never
   closed.

   This needs a change to the escape check (spec §14, Escape check, rule 2): today only a value
   whose type holds a pointer carries what it is derived from, and a function value that binds
   nothing (`fn{ ... }`) or a C function pointer (`extern fn{ ... }`) holds none (ctxc's
   `holds_ptr`), so the capability `@cast` makes from a found address is derived from nothing and
   may be stored anywhere. So both carry it: a named function, as `realloc = heap::alloc`, is
   derived from nothing, as a string literal is, and a function value made by `@cast` from a
   value derived from `L`, or read from one, is derived from `L`. Plugins' rule 10 rests on the
   same change (plugins.md). It may surface escape errors in code that passes function values
   through read-only fields and keeps them: measure that on ctxlang's tests, std's and the slice
   first, and fix what it finds as part of the change.
5. **`ctxc interp`** loads nothing (spec §18, rule 11): `open` fails with `dylib::load_failed`,
   and `reason` says the interpreter loads no library.

## Building a library C calls

```ctx
fn build { mut b: Build } {
    let lib = build::library{ &b, name = "lantern", root = "src" }   // lantern.dll, liblantern.so, liblantern.dylib
}

// src/api.ctx
#c_export{ name = "lantern_count" }
fn count { text: []u8 } -> u32 { ... }
```

6. **`build::library{ &b, name, root }`** names a shared library built from `root`'s files, and
   returns a `build::Library` that `add_sources`, `optimize`, `link`, `trace_calls` and
   `deny_unchecked` take as they take an `Exe`. It has no `main`: its exports are its `#c_export`
   fns (spec §18, Callbacks, rule 8), and it exports nothing else. One with none is an error at
   `build::library` that says so.
7. **Each export is a whole program's entry.** C may call one before any other and from any thread
   (as `#c_export{ any_thread = true }`, which a library's export is whether written or not). So
   the library starts its runtime itself, as std's start does for `main`: the records for
   function values and the platform, once, on the first call of any export, behind a one-time
   guard (`InitOnceExecuteOnce`, `pthread_once`), so that two threads calling first start it
   once. Not from the platform's load hook: `DllMain` runs under the loader lock, where loading a
   library or waiting on a thread may deadlock. A thread that calls an export gets the runtime's
   state for the call, on the export's frame, until it returns, as a callback that C calls on a
   thread without one does today (ctxrt.h, `ctx_thread_enter`): nothing of a thread's outlives
   its call, so the library keeps no per-thread state to clean up at thread exit or unload
   (rule 11). The stack limit is the calling thread's, read at entry
   (`GetCurrentThreadStackLimits`, `pthread_getattr_np`, `pthread_get_stackaddr_np` and
   `pthread_get_stacksize_np`), so the stack check is on, where a callback's is off today. A
   library is threaded (spec §15, Entry point, rule 8).
8. **Capabilities.** An export receives the capabilities without fields it declares, as a callback
   does (spec §18, Callbacks, rule 4); there is no caller holding them, so the library's own word
   is that it may use them. `Libraries` and `Build` aren't among them.
9. **Panics.** A panic inside an export runs the panic fn, as in a program, and stops the process:
   C has no way to receive a ctxlang panic. An export that must not stop its host returns an error
   code instead, as C's own libraries do.
10. **Its header.** `ctxc header DIR NAME -o FILE.h` writes the C declarations of a library's
    exports, the C types spec §18, Extern functions, rule 4 names, with each slice as a struct of
    `ptr` and `len`. So the C side isn't written by hand, which spec §18, rule 8 otherwise leaves
    to C (a wrong declaration is undefined behaviour).
11. **Unloading.** A library that C unloads must have no thread inside it, as for any C library.
    Its records go with it, and it frees its thread-local slots (`TlsFree`; `pthread_key_delete`
    where a platform's runtime keeps a key): nothing of it outlives the unload, and no callback
    of it is left for a thread's exit to call into freed code.

## How it is built

- The loader is std/os's, per platform: `LoadLibraryW` (the name as UTF-16), `GetProcAddress` and
  `FreeLibrary` on Windows; `dlopen(RTLD_NOW | RTLD_LOCAL)`, `dlsym` and `dlclose` on Linux and
  macOS, with `-ldl` on older glibc.
- A library is linked `-shared` (`-dynamiclib` on macOS) with `-fPIC`, its runtime included,
  exporting its `#c_export` symbols only (`-fvisibility=hidden` with the exports marked visible, a
  `.def` on Windows).
- **Thread-local slots on Windows.** ctxthread.c takes three `TlsAlloc` slots and reads them
  through the TEB, which holds only the first 64, and traps on a slot past them. In an executable
  it allocates first, so that holds; in a library loaded into a C host, the host and its other
  DLLs may have taken the 64 already, and each ctxlang library takes three more. So a library's
  runtime reads a slot past 63 through `TlsGetValue` instead of trapping, the TEB read staying
  for the slots within it, and frees its slots at unload (rule 11).
- Plugins (plugins.md) share this linker work but not rules 7 to 9: a plugin uses its host's
  runtime and capabilities, and exports to ctxlang, not to C.

## Open: the escape-check change rule 4 needs

Rule 4, and plugins.md's rule 10, need function values to carry what they are derived from. Three
prototypes of that change were measured on 2026-12-01; none is built, and which way to go is
still to be decided. The patches were left in a session's scratch directory and are not kept:
these numbers are the record.

**As rule 4 words it, alone.** An unbound `fn`, an `extern fn` and a capability with fields hold
what they are derived from (`holds_ptr` in ctxc/check_safety_escape.ctx says they hold nothing today), and a
call through a function value is derived from what the value holds (spec §14, Escape check,
rule 2, unchanged). It costs about 1% of check time and gives 51 new error sites over ctxlang's
suite, std/tests, ctxc, engine/slice, kotor, serve, every engine/trials program and the examples.
Almost all are false: the escape check tracks a struct whole (internals.md, Borrow inference;
spec §14, rule 2's summaries), so reading `list.realloc` from a `List` that holds `heap = &a`
gives a value derived from the local `a`, and every allocation through it, and every error
payload above it, is derived from `a`. In engine/slice, 39 of its 42 are `try` in `*_test.ctx`
over a local arena.

**(b) A call through an unbound value doesn't return what the value holds.** Only a bound
(`&fn`) value's captures flow into its call's result. Zero new errors anywhere, the suite
passing, and rule 4's store check still catches a capability made from a found address and kept
past its `Library`. But a call's result is then never tied to the library or the plugin: a
pointer a C function returns into its library's data isn't, and neither are plugins.md's rule 10
results (`describe_hud`'s literals). Getting those back means marking `dylib::Library` and
`plugin::Plugin(T)` as types that hold loaded code, whose derived function values pass them on to
their calls' results. That special kind of type was not wanted.

**(c) Track origins per field path.** A field read gives an origin of its own (field i at path
p, interned); structs carry what each field path holds up to a depth cap; summaries map a
parameter's path to what the argument holds there; written contracts, keeps and `into` stay
whole-field. Tracking every field and tracking only the paths that lead to a function value (any
other field read gives its whole struct, as today) find the same errors, at very different cost:

| check time, best of 7 warm | ctxc wall | ctxc borrow inference | slice wall | slice inference | ctxc arena |
|---|---|---|---|---|---|
| HEAD                       | 1176 ms | 607 ms  | 1073 ms | 172 ms | 815 MB  |
| rule 4 alone               | 1188    | 620     | 1067    | 179    | 816     |
| every field, depth 3       | 1678    | 1050    | 1274    | 294    | 1040    |
| fn paths, depth 2          | 1347    | 757     | 1162    | 227    | 895     |
| fn paths, depth 3          | 1362    | 769     | 1186    | 240    | 900     |
| fn paths, depth 4          | 1366    | 776     | 1223    | 261    | 900     |

The cost of every field is mostly the origin sets' size (one `c` becomes dozens of `c.field`)
in sets that are unsorted arrays searched linearly; summaries are as many (2753 for ctxc, 3902
for the slice). Fn paths cost about 16% of ctxc's own check and 11 to 14% of the slice's; closer
to HEAD needs another set representation (sorted, or small inline sets), a change to the whole
borrow inference.

New error sites, fn paths: 35 at depth 2, 25 at depth 3, 10 at depth 4. No error HEAD reports
went missing. What depth 4 leaves:

1. **Real, in any version (7):** a function that calls its `realloc` parameter returns what it
   gives, so its written contract says `from realloc`: png/api.ctx:21, 22, 41;
   kotor/lib/video/api.ctx:68, 94, 133; the fn type in kotor/lib/render/contract.ctx:12.
2. **Deeper than the cap:** `world.now.<table>.<map>.hash` is depth 4
   (engine/slice/game/save_test.ctx:11), and any fixed cap is passed by a deeper World later.
   Depth 3 to 4 cost almost nothing, so no cap along fn paths, cut only where a type recurs,
   is the next thing to measure.
3. **The rule's wording (3 sites):** a store into memory a function value returned counts as a
   store into where the value points (engine/slice/terrain/terrain_test.ctx:583,
   kotor/lib/save/module.ctx:31, the suite's TaskLanguage/errors/39). Proposed: memory a
   function value returns is not where the value points, for keeps.
4. **A shape not followed (1):** a value from `try f{} ifnull { return }` counts whole
   (engine/slice/terrain/terrain_test.ctx:474).

Production would also need paths through a pointer (`p.realloc` for `p: *List`), path-precise
`into`, the `if`, `match` and optional forms on the body side, and spec §14's text.

**Not unloading at all** needs no checker change: `dylib` has no `close` (a library loaded once
is the program's, which rule 4 already calls the common case), and `plugin::reload` loads the new
library and keeps the old one loaded. Nothing found or kept can dangle, so rule 4 and plugins.md's
rule 10 aren't needed for safety. But a function value kept past a reload then runs the old code
without a word, the silent wrong answer plugins.md set out to catch while compiling, and each
reload keeps a library's memory until the process ends (development only: release links the
plugin, plugins.md rule 5).
