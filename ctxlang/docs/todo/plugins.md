# Plugins: code a running program reloads

A **plugin** is ctxlang code built as a shared library (`.dll`, `.so`, `.dylib`) that a ctxlang
**host**, built by the same build program, loads, calls, and replaces while it runs. It is what the
engine's hot reload of game logic needs (engine/PLAN.md, Scripting): the host is the engine and owns
the World's memory, and the plugin is the game's logic. Edit, rebuild the plugin, reload, and the
game goes on with the new code in about a second.

"Module" is spec §10's already (a folder with an `api.ctx`), so this is a plugin. Loading C
libraries at run time, and building one that C calls, is [dylibs.md](dylibs.md); plugins are built
on its loader.

*Done when:* a test host loads a plugin, calls it, has its source edited, rebuilds and reloads it
while running, and calls the new code with its state intact; a stale plugin, a changed host and a
plugin that fails to compile each give an error that names the cause and the old code goes on
running; and keeping a function value of the plugin's past a reload is a compile error.

The slice's game logic moves into a plugin as a task of its own, after this one.

## Why not "load a library and find a symbol"

A symbol found by name is cast to a function type nothing checks: a signature that differs between
host and plugin, after one side changed, is undefined behaviour that shows as a crash or wrong state
much later. That is a silent wrong answer (llm-first.md, rule 1), and hot reload is where it happens
most, since the two sides are rebuilt at different times. So the plugin boundary is a ctxlang
contract that the compiler checks while building and the loader checks while loading.

## The build

```ctx
fn build { mut b: Build } {
    let host = build::exe{ &b, name = "slice", root = "." }
    build::add_sources{ &b, host, dir = "../data" }                  // engine, data, render: the host's
    let logic = build::plugin{ &b, host, name = "logic", root = "logic" }
    build::add_sources{ &b, logic, dir = "rules" }                    // game logic: reloadable
}
```

1. **A plugin belongs to one host.** `build::plugin{ &b, host, name, root }` returns a
   `build::Plugin` that `add_sources`, `optimize`, `trace_calls` and `deny_unchecked` take as they
   take an `Exe`. ctxc checks the host's and its plugins' files as one program, so they have one
   set of types, errors, consts and capability statics, then writes the executable and one shared
   library per plugin, beside it.
2. **A plugin calls the host's code directly.** Every function the host has is exported to its
   plugins; a plugin compiles only its own files, and instances of generic functions it uses that
   the host doesn't. So a reload compiles little C. A function of the host's files that the host
   never calls, and the plugin does, is compiled into the plugin.
3. **There is one runtime and one std: the host's.** The plugin's code uses the host's capability
   statics (std's heap, standard output's buffer, `task::Cancel`), its stack limit, its records
   for function values, its panic fn and its table of files for call paths, which the plugin's
   files are added to at load. A plugin with a std of its own would have a second heap and a
   second output buffer, and memory one frees that the other gave out.
4. **A plugin declares no capability static.** Its state would be lost at each reload without a
   word. The error says so and gives the fix: ``a plugin's static is lost when it reloads: keep it
   in the host's state and pass it in``. It may use the host's statics, through the capabilities
   the host passes it, as any code does. This is engine/PLAN.md's "no globals, no statics" made a
   rule.
5. **Release links the plugin into the executable.** `build::link_plugins{ &b, host }` compiles
   each plugin's files into the host: the host's code doesn't change, its `plugin::load` gives the
   linked entry, and `plugin::reload` returns `plugin::linked`.
6. **Threaded** (spec §15, Entry point, rule 8): a host and its plugins are one program, so the
   host is threaded if either is, and a plugin that becomes threaded when the host isn't is
   refused at load as a changed host (rule 9).

## The contract

```ctx
// host: the plugin's API, as a struct of ordinary fn values
struct Logic {
    step: fn{ mut world: World, input: Input } -> !,
    react: fn{ mut world: World } -> !,
}

// plugin: its one entry
#plugin_entry
fn entry {} -> Logic { return Logic{ step = step_logic, react = react_to_physics } }

// host
fn run { mut plugins: Plugins, mut world: World } -> ! {
    let mut logic = try plugin::load(Logic){ &plugins, name = "logic" }
    loop {
        try plugin::call(Logic){ &logic }.step{ &world, input = read_input{} }
        if changed { try plugin::reload{ &plugins, &logic } }    // the old code goes on if this fails
    }
}
```

7. **What crosses is ctxlang's, not C's.** The entry gives a struct of function values, so `!`
   results, slices, optionals, unions and errors cross as they do between any two functions of a
   program: both sides are one program, compiled by one ctxc. `#c_export`'s limits (C types only)
   don't apply.
8. **Checked while compiling.** A plugin has exactly one `#plugin_entry` fn, with no fields and no
   generic parameters, and the `T` of a host's `plugin::load(T)` for that plugin must be its
   result type.
9. **Checked while loading.** The plugin carries a fingerprint of the host build it was compiled
   against and of the layout of each type that crosses: the entry's result and every type its
   functions take or return, through pointers, slices, optionals and results. A plugin whose
   fingerprint isn't the running host's is refused with `plugin::stale{ path, reason }`, where
   `reason` names the first type that differs, or says the host was rebuilt. Never a call into it.
   A host whose own code changed restarts; engine/PLAN.md's hot restart (save a delta, restart,
   load it) is that path.
10. **What comes from the plugin borrows it.** A function value, a static record, a const's
    storage and a string literal of the plugin's are in its library, which a reload unloads. So
    what `plugin::call` gives is derived from the handle (spec §14, Escape check), as a wait's
    result is from its task: storing it in the World, or anywhere that outlives the handle's loan,
    is an error at the store, and so is using it after `plugin::reload` or `plugin::unload`, which
    end the loan (spec §15, Tasks, rule 7). This is the crash hot reload is known for, a pointer
    into the old library, caught while compiling. engine/PLAN.md's "rebuild anything that held the
    old module's fn values (codecs)" is then what the compiler requires.
11. **Nothing of the plugin's runs while it is replaced.** A task that runs plugin code borrows the
    handle, so a reload while one may run is a compile error; a reload is made where the handle is
    held `mut` and nothing lent from it lives.
12. **A reload replaces, then frees.** `plugin::reload` loads the new library under a name of its
    own (Windows locks a loaded DLL), checks it (rule 9), takes its entry, and only then unloads the
    old one. Any failure, a missing file, a stale fingerprint or the library not loading, returns
    its error and leaves the old plugin loaded and the handle as it was.

## Rebuilding and reporting

13. `ctxc plugin DIR NAME [--json]` builds one plugin of the program at DIR against the host
    already built: the host's files are checked, its C isn't compiled, and the plugin's library is
    written where `plugin::load` looks for it. It exits 0 when it wrote one and 1 with the errors
    otherwise, as `ctxc check` reports them (spec §21): the same `--json`, so a running game, a tool
    and a model read the same records.
14. A host that rebuilds its plugins runs that command through `Proc` and shows its errors; std
    gives the command line (`plugin::rebuild_command`), so no host spells ctxc's arguments.
15. A test may reload: a test host's script edits a plugin's file, rebuilds and reloads it, and
    checks the state across the reload, so the path the editor uses is the path the suite checks.

## How it is built

- **Exports from the executable.** On Windows the executable is linked with an import library of
  the functions it exports (`-Wl,--out-implib`), and each plugin links against it; on Linux with
  `-rdynamic`; on macOS each plugin with `-bundle_loader` the executable. The plugin then calls the
  host's functions and reaches its statics by name, with no table passed at load.
- **The runtime's state.** `ctxrt` is linked into the executable only; a plugin's C declares its
  functions and globals `extern`, and its file table is registered with the host's at load
  (`ctx_plugin_files`), and removed at unload.
- **Identity.** Each error, type and union tag that crosses the boundary must have the same
  number in the executable and in a plugin built later. Check how ctxc numbers them today; if a
  number depends on what else the program declares, number them by a hash of their full names, as
  files are for call paths, or count them in the fingerprint (rule 9) so that a shift is refused,
  never misread.
- **Check time.** A reload checks the host's files and the plugin's. Measure it on the slice
  (about 30,000 lines) first. If it keeps a reload over a second, check the plugin against the
  host's declarations as an `api.ctx` gives them (spec §10, Modules) and keep the host's checked
  state in the build directory.

## Open questions

- **Calls by name instead of an entry struct.** A plugin's folder could be a module (spec §10)
  whose `api.ctx` is its contract, and the host could call `logic::step{ ... }` by name, through a
  table that a reload swaps. Call sites wouldn't change between a plugin and a linked build, but a
  reload would change what a plain call does, which no code in the host says: the entry struct
  keeps the swap visible at `plugin::call`. Which?

A host may have several plugins: nothing above depends on there being one.
