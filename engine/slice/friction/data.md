# Friction: data model (engine/data)

Entry form: **Area** · what happened · fix or workaround · suggested real fix.

## 1. std lists can't hold a size-0 type (tags)
- **Area:** std.
- **What happened:** `list::push` of a `struct Tag {}` panics with "division by zero" in `slice::cast` (via `alloc::resize`); `list::free` of an empty one panics the same way. A tag component is the natural form of Dormant, Tombstone, Player. Same as the ecs branch's FRICTION 27.
- **Fix:** `data::Table` checks `@size_of(T) == 0`: a tag table keeps IDs and the index only, never touches its row list, and keeps the last row put in a `tag: ?T` field to return from `get_row`. `find_row` panics for a tag table.
- **Suggested real fix:** std `alloc::resize`/`list` treat a size-0 element as "no memory, any length" (no `@slice` trick needed in user code).

## 2. No zero value of a generic T
- **Area:** ctxlang.
- **What happened:** `let mut z: T` in a generic fn is "`z` may be read before it is assigned", even where every instance has a zero value. A tag table couldn't make the T it returns.
- **Fix:** keep a copy of the last row put (see 1).
- **Suggested real fix:** allow `let mut z: T` in generic code, checked per instance (an error at the use that gives T without a zero value).

## 3. `utf8::push_bytes` replaces part of a UTF-8 sequence
- **Area:** std.
- **What happened:** the string unescaper copied plain bytes one at a time with `push_bytes`; each byte of `é` alone is an invalid sequence, so it became two U+FFFD. Round-trip test caught it.
- **Fix:** `utf8::push{ &b, s = utf8::String{ bytes = ... } }`, which copies as is.
- **Suggested real fix:** document on `push_bytes` that it validates per call; or a `utf8::push_raw` named for copying.

## 4. Error payloads that point into an arena outlive it
- **Area:** ctxlang.
- **What happened:** `main` returning `!i32` with an error whose `[]u8` payload pointed into a record arena printed empty fields: the `defer` releasing the arena ran before the runtime wrote the error. The escape check covers locals, not allocator lifetimes (spec §14 says so).
- **Fix:** the demo's `main` keeps the arenas and calls `run_demo`, writing its error to stderr before the defers run. README says: report a data error before freeing its arena.
- **Suggested real fix:** none in the language short of region types; the runtime could write a `main` error before running main's defers, which would make the common case right.

## 5. A codec's fn type needs `from rec`
- **Area:** ctxlang (escape check).
- **What happened:** `read: fn{ rec: Record } -> !T` rejected every codec: its errors (`missing_field{ name = rec.name, ... }`) point into the record. The message said exactly what to write.
- **Fix:** `read: fn{ rec: Record } -> !T from rec`. Correct anyway: a row may hold a string of its record.
- **Suggested real fix:** none; the error was good.

## 6. A `#write` fn per sink
- **Area:** ctxlang.
- **What happened:** for IDs to print as `#1001` everywhere (stdout, stderr, builders, error payloads) `data` needs three `#write` fns, one per sink type (`utf8::Builder(S)`, `Io`, `io::Stderr`). A writer for a type isn't shared across sinks.
- **Fix:** the three fns, each one line over `format_id`.
- **Suggested real fix:** a writer form that writes to any sink through one generic text-sink interface (a `#write` fn over a `fmt::Sink` capability std's sinks all accept).

## 7. Every component is listed in six places (no reflection)
- **Area:** ctxlang (no reflection), plan.
- **What happened:** each component needs a codec (read fn, write fn, codec fn: 10–15 lines) and a line in the world's `new`, `free`, `destroy_entity`, `diff_world`, `apply_world`, `dump_world`, `equal_worlds`. A missing line in `diff_world` silently drops that component from saves; in `destroy_entity` it leaves orphan rows. Consts can't hold fn values, so a codec is a fn returning a `Codec` struct, not a const.
- **Fix:** written by hand in the demo; the slice will do the same.
- **Suggested real fix:** a generator (`build::gen_file` + `build::declarations`, on other branches) that reads the component structs and writes the codecs (field name = struct field name, type → `get_*`/`put_*`) and the per-world table list once. Field renames then need a migration hook, which the generator could also stub.

## 8. No "is this a directory" in std fs
- **Area:** std.
- **What happened:** walking a tree for `*.rec` files needs to tell a directory from a file; std `fs` has `list`, `size`, `open`, nothing that says which.
- **Fix:** any name not ending in `.rec` is listed with `fs::list`; `fs::not_directory` means "a file of another kind, skip".
- **Suggested real fix:** `fs::kind{ &fs, path } -> !Kind { file, directory, other }`, or `fs::list` returning entries with their kind.

## 9. Bash tool heredocs collapse `\\`
- **Area:** toolchain (agent shell).
- **What happened:** Python edit scripts in a quoted heredoc lost one level of backslashes, so `"\\n"` in a ctxlang string became a real newline in the file.
- **Fix:** write such scripts with the file tool, then run them.
- **Suggested real fix:** none for the language; a note for agents.

## 10. PLAN/DESIGN underspecified the record grammar
- **Area:** plan.
- **What happened:** DESIGN gives `kind id name { field = value }` but not: whether ID and name are optional, the comment syntax (the obvious `#` collides with `#id`), separators, string escapes, how a tuple differs from a list, nor the delta's record shapes. The brief suggested `set <kind> #id`, which breaks `kind id name`.
- **Fix:** decided and documented in engine/data/README.md: `//` comments; ID and name optional in the grammar, ID required in a record set; deltas are `set #id kind {}` / `remove #id kind {}` / `tombstone #id {}` under a `header { schema runtime_ids }`, so one grammar reads everything.
- **Suggested real fix:** fold the README's grammar into PLAN.md's Data model section.

## 11. PLAN's "drops a removed record" covers entities, not references
- **Area:** plan.
- **What happened:** PLAN (Versioning) says a save that references a removed record drops it and logs its ID. A delta change's own entity is checked (`resolve_delta` drops it and lists the ID). But an ID *inside* a component (`owner = #2009`) that authored data lost isn't something `data` can see: it doesn't know which fields are references.
- **Fix:** none in `data`; a codec can check its references against the record set.
- **Suggested real fix:** mark reference fields in the schema (with the generator of 7) so the loader checks them generically.

## 12. Floats: f32 components through an f64 value
- **Area:** plan.
- **What happened:** records hold one float type (f64), components are f32. Writing `@as(f64, 0.8f32)` gives `0.800000011920929` in saves.
- **Fix:** `put_f32` stores the f64 of the f32's shortest text (`0.8`), checked to read back to the same f32; widened exactly otherwise. Saves read `0.8`, and round trips are exact.
- **Suggested real fix:** none needed; noted for the binary encoding, which should store f32 as f32.
