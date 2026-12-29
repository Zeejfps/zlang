# Plugins: code a running program reloads

A **plugin** is ctxlang code built as a shared library (`.dll`, `.so`, `.dylib`) that a ctxlang
**host**, built by the same build program, loads, calls, and replaces while it runs. It is what the
engine's hot reload of game logic needs (engine/PLAN.md, Scripting): the host is the engine and owns
the World's memory, and the plugin is the game's logic. Edit, rebuild the plugin, reload, and the
game goes on with the new code in about a second.

"Module" is spec §10's already (a folder with an `api.ctx`), so this is a plugin. Loading C
libraries at run time, and building one that C calls, is [dylibs.md](dylibs.md); plugins are built
on its loader.

**To settle first:** rules 10 and 11 rest on loans and on what the escape check followed, which the language no
longer has ([task-rule.md](task-rule.md)): a value that comes from a plugin isn't tied to its handle now, so a
reload needs another way to find what still points into the old plugin.

*Done when:* a test host loads a plugin, calls it, has its source edited, rebuilds and reloads it
while running, and calls the new code with its state intact; a stale plugin, a changed host and a
plugin that fails to compile each give an error that names the cause and the old code goes on
running; a plugin edit that declares an error of its own reloads, and so does one that makes the
logic reach one more of the host's errors; and keeping a function value, or a string, of the
plugin's past a reload is a compile error, from the host's side and from the plugin's.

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
   take an `Exe`; a setting not made for the plugin is its host's. ctxc checks the host's and its
   plugins' files as one program, so they have one set of types, errors, consts and capability
   statics, then writes the executable and one shared library per plugin, beside it.
2. **A plugin calls the host's code directly.** Every function the host has is exported to its
   plugins; a plugin compiles only its own files, and instances of generic functions it uses that
   the host doesn't. So a reload compiles little C. A function of the host's files that the host
   never calls, and the plugin does, is compiled into the plugin. The other way is closed: the
   host's files don't name the plugin's declarations, its types, errors, consts or functions, and
   reach its code only through its entry (rule 8). The error says so: ``rules::step is the plugin
   `logic`'s, which a reload replaces: reach it through the plugin's entry``. What the host names
   and the plugin uses is the host's, so a split moves it back: the slice's `Input`, `Hud` and
   `find_tick` stay in game/ when the tick's logic moves out. A generator that writes the host's
   types, as engine/data_gen writes the World's components, refuses their declarations in a
   plugin's files: they would change the host.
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
    step: fn{ mut world: World, input: Input } -> plugin::HostError!,
    react: fn{ mut world: World } -> plugin::HostError!,
    describe_hud: fn{ world: World, heap: *mut arena::Arena } -> plugin::HostError!Hud from world,
}

// plugin: its one entry
#plugin_entry
fn entry {} -> Logic { return Logic{ step = step_logic, react = react_to_physics, describe_hud } }

// host
fn run { mut io: Io, mut proc: Proc, mut plugins: Plugins, mut world: World } -> ! {
    let mut logic = try plugin::load(Logic){ &plugins, name = "logic" }    // a plugin::Plugin(Logic)
    loop {
        let input = read_input{}
        plugin::call(Logic){ &logic }.step{ &world, input } iferr err{ error } {
            try report{ &io, error }        // here, where the handle lives: its payload may be the plugin's (rule 10)
            return
        }
        // When to reload is the host's to say: here a key (F6) the player presses after an edit.
        if input.reload { try rebuild{ &io, &proc, &plugins, &logic } }
    }
}

// Builds the plugin anew (rule 13) and reloads it. A build that fails, or a reload that fails,
// leaves the old code running.
fn rebuild { mut io: Io, mut proc: Proc, mut plugins: Plugins, mut logic: plugin::Plugin(Logic) } -> ! {
    let argv = plugin::rebuild_command{ plugins, name = "logic" }          // rule 14
    let code = try proc::run{ &proc, argv, env = proc::environment{ &proc } }
    if code != 0 { return }                 // ctxc printed the errors
    plugin::reload{ &plugins, &logic } iferr err{ error } { try report{ &io, error } }    // stale, missing, not loading
}
```

7. **What crosses is ctxlang's, not C's.** The entry gives a struct of function values, so
   results that fail with the host's errors (rule 8), slices, optionals, unions and errors cross
   as they do between any two functions of a program: both sides are one program, compiled by
   one ctxc. `#c_export`'s limits (C types only) don't apply.
8. **Checked while compiling.** A plugin has exactly one `#plugin_entry` fn, with no fields and no
   generic parameters, and the `T` of a host's `plugin::load(T)` for that plugin must be its
   result type. In an executable without plugins, as a trial that takes a plugin's files as its
   own sources, `#plugin_entry` is an ordinary fn.
   Every error type that crosses, in the entry's result and in every type rule 9's fingerprint
   walks, is the host's errors, `plugin::HostError`, or a set the host declares (spec §8, Errors,
   rule 14): no `error`, and no `!T` that declares none. Any error is a union of every error of
   the program, numbered in the order they are declared and sized for the largest payload (spec
   §8, Errors, rule 13), so a plugin that declares an error changes it. `plugin::HostError` is
   every error the host's files declare, numbered in their order and sized for their largest
   payload: neither changes unless the host's files do, which is a restart (rule 9). It is the
   boundary's `!`: the logic may reach any of the host's errors, and an edit that makes it reach
   one more reloads. A match on one needs `else` or `err`, as on `error` (spec §8, Errors, rule
   10). A declared set of the host's is as stable, and gives exhaustive matches, but an edit that
   reaches an error it lacks restarts; the slice's host only passes these errors up, so its
   contract takes `plugin::HostError`. The error is at the type: ``a plugin's `!` may be any error
   of the program, which changes when the plugin declares one: write `plugin::HostError!`, or a
   set the host declares``. A World that crosses holds no `!T` or `error` either. An error the
   plugin declares can't cross: ``the errors of `game::step_logic` include `game::bad_effect`,
   which is the plugin's: declare it in the host, or return one of the host's``. Moving it is a
   host change.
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
    old module's fn values (codecs)" is then what the compiler requires. It rests on dylibs.md's
    change to the escape check (its rule 4): today a function value that binds nothing holds no
    pointer, so it is derived from nothing, and a `Logic` stored in the World would pass.

    What a call through them returns is derived from the handle too, besides what its `from`
    says, when its type holds a pointer: the slice's `describe_hud` returns `""` and
    `"something"`, literals of the plugin's, in the `Hud` the host gets. The host uses a Hud in
    its frame, so that costs nothing; one kept across frames is copied first, as the slice's UI
    does. An error whose payload holds a pointer is derived from the handle the same way, so it
    is reported where the handle lives (the example's `run`), not passed up past it to a `main`
    that prints it once the library is unloaded. `plugin::HostError` holds such payloads (the
    slice's `bad_field` has `[]u8`s); a declared set without them passes up freely.

    From the plugin's side, its literals, its consts' storage and its function values live as
    long as the library, which is shorter than anything a parameter reaches. A function value made
    in the plugin's code is the plugin's whatever it names: a thunk (spec §8, Errors, rule 13), a
    bind, or an instance of a generic function is compiled into the library. So storing one
    through a parameter is an error at the store: ``"Saved" is in plugin `logic`'s library, which
    a reload unloads: copy it into memory the World owns``. Passing one in a call, as
    `realloc = heap::alloc`, is not a store.
11. **Nothing of the plugin's runs while it is replaced.** `plugin::load(T)` gives a
    `plugin::Plugin(T)`. A task that runs plugin code borrows it, so a reload while one may run is
    a compile error; a reload is made where the handle is held `mut` and nothing lent from it
    lives. The handle may be a field of a struct the host passes, as the slice's `Sync`, so that a
    host doesn't thread it through each function as a field of its own.
12. **A reload replaces, then frees.** `plugin::reload` loads the new library under a name of its
    own (Windows locks a loaded DLL), checks it (rule 9), takes its entry, and only then unloads the
    old one. Any failure, a missing file, a stale fingerprint or the library not loading, returns
    its error and leaves the old plugin loaded and the handle as it was.

### Why an entry, not calls by name

The plugin's folder could be a module (spec §10) whose `api.ctx` is its contract, called by name
(`logic::step{ ... }`) through a table a reload swaps. It would save the contract struct and the
entry, and a linked build would make direct calls. But a plain call would change what it runs at a
reload, which nothing at the call says, and rules 10 and 11 would lose what they rest on: with no
handle, a function value taken from `logic::step` borrows nothing, so storing it past a reload
needs a rule of its own, and "no reload while plugin code runs" can't be checked by loans at all.
The swap table would be a static of the host's that the language changes behind its back. Making
calls by name safe means adding a handle, which is the entry again.

## Rebuilding and reporting

13. `ctxc plugin DIR NAME [--json]` builds one plugin of the program at DIR against the host
    already built: the plugin's files are checked against the host's saved state (How it is
    built, Check time), the host's C isn't compiled, and the plugin's library is written where
    `plugin::load` looks for it. It exits 0 when it wrote one and 1 with the errors
    otherwise, as `ctxc check` reports them (spec §21): the same `--json`, so a running game, a tool
    and a model read the same records.
14. A host that rebuilds its plugins runs that command through `Proc` and shows its errors; std
    gives the command line (`plugin::rebuild_command`), so no host spells ctxc's arguments.
15. A test may reload: a test host's script edits a plugin's file, rebuilds and reloads it, and
    checks the state across the reload, so the path the editor uses is the path the suite checks.
16. `ctxc test` links a program's plugins into its test executable, as release does (rule 5). A
    test in a plugin's files calls its functions directly; a test in the host's files reaches
    them through `plugin::load`, as the host does, since rule 2 holds in tests too. The slice's
    save_test.ctx and fixture_test.ctx, which step the World, do that.

## How it is built

- **Exports from the executable.** On Windows the executable is linked with an import library of
  the functions it exports (`-Wl,--out-implib`), and each plugin links against it; on Linux with
  `-rdynamic`; on macOS each plugin with `-bundle_loader` the executable. The plugin then calls the
  host's functions and reaches its statics by name, with no table passed at load.
- **The runtime's state.** `ctxrt` is linked into the executable only; a plugin's C declares its
  functions and globals `extern`, and its file table is registered with the host's at load
  (`ctx_plugin_files`), and removed at unload.
- **Identity.** Each error, type, union tag and symbol that crosses the boundary must be the same
  in the executable and in a plugin built later. Errors are numbered in the order the program
  declares them (spec §8, Errors, rule 13), which a plugin's own errors would shift in any error;
  rule 8 keeps any error off the boundary, and `plugin::HostError` and a declared set of the
  host's errors keep their order whatever the plugin declares. `plugin::HostError` is the host's
  errors in a build with its plugins linked (rule 5) too, so a release build has the layout a
  development build has. Types and unions that cross are the host's (rule 2), and
  their layouts are in the fingerprint. C names are not stable today: emit_c's `prepare` gives a
  second function of one mangled name `_1`, then `_2`, in the order the program lists them, so a
  plugin's function can move which host function is `_1`. A name that clashes takes a hash of its
  full name instead of a count, as `mangle` already does for a name it cuts, and the fingerprint
  (rule 9) covers what is left, so that a shift is refused, never misread.
- **Check time.** A reload checks the plugin's files against the host's. `ctxc check
  engine/slice` takes 1.1 s warm (2026-11-30: slice, data and render, about 28,000 lines, with
  std), before any C is compiled, so a reload doesn't re-check the host. Building the host writes
  its checked state to the build directory: its declarations, as an `api.ctx` gives them (spec
  §10, Modules), and each function's inferred error set (spec §8, Errors, rule 5), which a direct
  call takes from the body and not the signature, with any other fact a caller's check takes from
  a body. `ctxc plugin` (rule 13) checks the plugin against that state, and refuses with the
  stale error when the host's files are newer than it. Measure where the 1.1 s goes, std, engine
  or logic, before building it, so the state saved is the part that costs. The saved state holds
  the host's errors too, which `plugin::HostError` is.

## The slice's first cut

A paper test of these rules on engine/slice (2026-12-01) moved game/logic.ctx, rules.ctx and
hud.ctx: step_logic, react_to_physics, describe_hud, and find_target and is_interactable, which
the fuzzer aims with. Their errors today are std's `out_of_memory` and game/world.ctx's
`missing_def`, `no_player` and `no_session`, all the host's. levels, actors, schedules, paths and
anim stay in the host until each is split, as app/ and view/ call 40-odd of their queries.

A host may have several plugins: nothing above depends on there being one.
