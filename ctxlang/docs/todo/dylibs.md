# Dynamic libraries: loading C's, building ones C calls

Two directions over the same files: a ctxlang program that loads a C library while it runs, and a
ctxlang library built as a `.dll`, `.so` or `.dylib` that C (or any language with a C FFI) loads.
Plugins, ctxlang loaded by ctxlang, are [plugins.md](plugins.md), and use the loader below.

*Done when:* the bindings that call `LoadLibrary` or `dlopen` themselves (ui/sdl/sdl.ctx and
host.ctx, kotor/lib/platform/sdl.ctx, kotor/lib/render_gl/gl.ctx, examples/glfw/src/glfw.ctx,
engine/trials/stream_demo/bench.ctx) use std's `dylib` instead; and a C program loads a ctxlang
library built by `build::library`, calls its exported fns, and links nothing else of ctxlang's.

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
2. **`dylib::open{ &libs, name }`** loads a library by its platform name (`vulkan-1.dll`,
   `libvulkan.so.1`), or by a bare name that std completes for the platform (`vulkan-1` is
   `vulkan-1.dll` on Windows, `libvulkan-1.so` on Linux, `libvulkan-1.dylib` on macOS), and
   gives a `dylib::Library`. **`dylib::open_path{ &libs, path }`** loads one file. Both fail with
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
   the library starts its runtime itself, once, on the first call of any export (or from the
   platform's load hook, `DllMain` or a constructor), as std's start does for `main`: the records
   for function values, the platform, and each calling thread's stack limit at its first call. A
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
    Its records and stack-limit slots go with it; nothing of it outlives the unload.

## How it is built

- The loader is std/os's, per platform: `LoadLibraryW` (the name as UTF-16), `GetProcAddress` and
  `FreeLibrary` on Windows; `dlopen(RTLD_NOW | RTLD_LOCAL)`, `dlsym` and `dlclose` on Linux and
  macOS, with `-ldl` on older glibc.
- A library is linked `-shared` (`-dynamiclib` on macOS) with `-fPIC`, its runtime included,
  exporting its `#c_export` symbols only (`-fvisibility=hidden` with the exports marked visible, a
  `.def` on Windows).
- Plugins (plugins.md) share this linker work but not rules 7 to 9: a plugin uses its host's
  runtime and capabilities, and exports to ctxlang, not to C.
