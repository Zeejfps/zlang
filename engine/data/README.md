# engine/data

IDs, text records, tables and deltas: the generic machinery of [PLAN.md](../PLAN.md)'s Data model and Saves. Namespace `data`. The game's components and codecs live in `slice/`. Imports `world` (positions) and `math` (vectors, quaternions); nothing else of the engine.

Proof: `kotor/tools/ctxc test engine/trials/data_demo` (the tests here) and `kotor/tools/ctxc run engine/trials/data_demo` (load, play, save, load, dump).

## IDs
- **`data::Id`** = `distinct u64`. `data::NONE` (0) is "none".
- **Authored**: top bit 0, written in records, never change. **Runtime**: top bit 1, `make_runtime_id{ &counter }`; the counter is the number handed out, and the save stores it.
- Text form: `#` + lowercase hex, no leading zeros: `#1001`, `#8000000000000002`. `format_id`, `parse_id` (any case, leading zeros fine). IDs print in this form wherever `@fmt` writes one.
- `is_runtime`, `is_authored`, `make_authored_id{ n } -> ?Id`.

Why distinct u64: free to copy, hash and order (`map` key, `<` for sorting), and never mixed with a plain integer by accident. A struct would add nothing but field access.

## Record grammar
```
file    := record*
record  := kind [ '#'hex | '@'name ] [ name ] '{' ( field [','] )* '}'
field   := name '=' value                         each field once per block
value   := integer | float | string | true | false | '#'hex | '@'name
         | '(' number, ... ')'                    tuple: numbers only (pos, vec3, quat)
         | '[' value, ... ']'                     list: any values, trailing ',' allowed
         | '{' field ... '}'                      block: nested fields (dialogue nodes, volume properties)
integer := ['-'] digits                           fits in i64
float   := ['-'] digits '.' digits [e[+-]digits] | ['-'] digits e[+-]digits | ['-']inf | nan
string  := "..." on one line, UTF-8; escapes \\ \" \n \t \r \0 \u{hex}
name    := [A-Za-z_][A-Za-z0-9_]*
comment := // to the end of the line
```
- **Comments are `//`.** `#` always starts an ID.
- Extension: `.rec`.
- Typed values a codec reads: `pos = (cx, cy, x, y, z)` (two integers, three numbers), `vec3 = (x, y, z)`, `quat = (w, x, y, z)` (scalar first, as `math::Quat`).
- `@name` resolves to the ID of the record with that name, over the whole record set. In a record's ID slot `@name` is for hand-written deltas only.

Why `//`: `#` is taken by IDs, and `;` reads as a separator.
Why tuples apart from lists: a tuple is a fixed-size vector of numbers, checked at read; a list holds anything.

## Errors
Errors are values, never panics, and name where:
- `syntax{ file, line, column, expected, found }`: lines and columns from 1, columns in bytes.
- `duplicate_id{ file, line, id, first_file, first_line }`, `duplicate_name{ ... }`, `missing_id{ file, line, kind }`, `unknown_name{ file, line, column, name }`.
- `missing_field{ id, name, field }`, `wrong_type{ id, name, field, expected }`: the record's ID and name.
- `bad_delta{ file, line, what }`, `unwritable{ what, text }`.
- Payloads point into the arena the records live in: **report an error before releasing that arena** (see the demo's `main`).

## Memory
- Records live in an **`arena::Arena`**: `data::reserve_arena{ &mem, size }` (address space, committed as it fills), `release_arena{ &mem, &a }`. A record set, a delta, a builder take `heap: *mut arena::Arena`.
- Records point into the file text (names, strings without escapes) and into the arena: both live as long as the records. `load_records` and `load_delta` read files into the arena itself.
- Tables are generic over the allocator: `Table(T, S)`; the game uses std's `heap`.

Why an arena for records: thousands of small pieces with one lifetime (a load, a save). Why not for tables: rows live for the game and change size.

## Define a component
A component is declared once: a struct and an attribute. A build-time generator (`engine/data_gen`) writes everything else.
```
namespace demo {
    const SCHEMA: i64 = 1                          // the version deltas carry

    #data::component{ kind = "item_state" }        // its name in records, saves and dumps
    #data::table{ name = "items" }                 // optional: the State's field; default kind + "s"
    struct ItemState { owner: data::Id = data::NONE, count: i32 = 1 }

    #data::component{ kind = "quest_state" }
    #data::row_for{ record = "quest" }             // optional: every `quest` record gets QuestState{ .. }
    struct QuestState { stage: i32 = 0 }
}
```
The program's build.ctx runs the generator after its last `add_sources`:
```
#build::sources{ dir = "../../data_gen" }
fn build { mut b: Build, mut fs: Fs, mut mem: Mem } -> i32 {
    let exe = build::exe{ &b, name = "data_demo", root = "." }
    build::add_sources{ &b, exe, dir = "../../data" }
    ...
    if not data_gen::generate{ &b, &fs, &mem, exe } { return 1 }
    return 0
}
```
Working example: `engine/trials/data_demo` (`components.ctx`, `build.ctx`). The game: `engine/slice/game/schema.ctx`.

**The attributes** (`marks.ctx`):
- `#data::component{ kind }` on a struct: its codec is generated.
- `#data::component{ kind }` on `fn read_KIND { rec: data::Record } -> !T`: a hand-written codec for row type `T`, with `fn write_KIND { row: T, mut b: data::Builder } -> !` beside it. For rows the field rules can't express (lists, blocks: the slice's `world::Volume`). Its table and every State function are still generated.
- `#data::table{ name }`: the table's field name, where kind + `s` is wrong (`bodies`, `dormant`).
- `#data::row_for{ record }`: every authored record of that kind gets the component's row of defaults on its ID (`fill_record_rows`, which the program calls when records load). Every field needs a default.
- `#data::migration{ kind }` on `fn NAME { mut delta: data::Delta, saved: data::Layout } -> !`: replaces the generated migration stub (Layouts, below).

**Field rules** (generated codecs):
- The field's name is its name in records and saves. Fields are written in the struct's order.
- A field **with a default** (`count: i32 = 1`) may be left out of a record: it reads as the default. A field **without** one is required: a record without it is `missing_field`.
- Types, by what they resolve to (`build::Type`), however written (a path, a `use`, a `type` alias): `bool`, `i32`, `i64`, `u64`, `f32`, `f64`, `data::Id`, `world::Pos`, `math::Vec3`, `math::Quat`, and an enum declared anywhere (written as its variant's name; an unknown name is `wrong_type` listing the variants). A layout names a type by what it is, so an alias or a `use` doesn't change it. A default is copied into the generated file as written, so it can't lean on its file's `use`s, but for an enum variant written through the field's type.
- Any other type is a build error naming the component, the field and the type: hand-write that codec.
- A struct without fields is a tag: its table keeps IDs only.
- Components hold numbers, IDs and enums: `==` decides "changed" for saves.

**What is generated** (one file per executable, `components.ctx`, in the components' namespace):
- per component: `read_KIND`, `write_KIND`, `make_KIND_codec` (a `data::Codec(T)`); per enum field: `name_`, `find_` and `get_` fns;
- `struct State { one data::Table(T, heap::Heap) per component, tombstones, runtime_ids }`;
- `new_state`, `free_state`, `copy_all_rows`, `equal_states`, `destroy_entity`, `diff_state`, `apply_state`, `dump_state`, `fill_record_rows`;
- `LAYOUTS`, a migration stub per component, `migrate_layouts`.

**Order.** Tables are in declaration order: files as `build::declarations` lists them (the executable's root, then each `add_sources` directory in call order, files sorted by name), then position in the file. A save's and a dump's changes follow it (after ID). Moving a declaration reorders them; any save still loads.

**Where the generated code is.** ctxc writes it in its build directory, never in the source tree (spec §19, rule 13). To read it:
```
kotor/tools/ctxc gen engine/slice      # prints `slice components PATH`: the generated file
```
It is ordinary ctxlang, with a header listing every component and its source line. Compile errors in it name that path. Fix the struct, not the file.

**Build errors.** Reported as ctxc reports its own (`build::report_error`), `FILE:LINE:COL: error: MESSAGE` or JSON with `--json`, and nothing is built: an unmappable field type; two components of one kind or one table; components in two namespaces; `row_for` with a field lacking a default; a hand codec without `write_KIND`; a `#data::migration` for an unknown kind; no `SCHEMA`; a name the generated file declares that the program declares too (a leftover hand-written `read_quest`). Cases: `engine/trials/data_gen_cases`.

**Not marked = not a component.** An unmarked struct has no table: code naming `state.NAME` doesn't compile, and a delta's change of that kind is counted by `count_unused` (`engine/trials/component_probe_control`).

Why attributes and a generator: ctxlang has no reflection. Hand-listing each component in about 12 places dropped one from saves when a line was missed (slice FRICTION 8).
Why the struct's default decides "optional": one place says what a missing field means, for literals (`ItemState{ .. }`) and records alike.

### Layouts: a field rename is visible
- A generated codec's **layout** is its fields as `name: type`, sorted by name: `count: i32, owner: data::Id`. Its **hash** is `data::hash_layout{ fields }` (FNV-1a 64, shifted right by 1).
- A save carries one line per kind it sets, after the header: `layout item_state { hash = 123 fields = "count: i32, owner: data::Id" }`. A line whose hash isn't its fields' is `bad_delta`.
- On load, `apply_state` first compares each saved layout with the code's. Equal: nothing. Different: the kind's migration runs.
- **The default migration is a generated stub that refuses the save**: `data::layout_changed{ component, field, saved, current }` names the component and the first field that differs (`saved` and `current` are that field's types, `""` where absent). The world is left as it was.
- To load such saves, write the migration and mark it. It rewrites the delta's `set ... KIND` records to the current fields, as a schema migration does:
```
#data::migration{ kind = "probe" }
fn migrate_probe_m_to_n { mut delta: data::Delta, saved: data::Layout } -> ! { ... }
```
  Example: `engine/trials/component_probe/probe/migration.ctx`.
- Changes the layout: renaming, retyping, adding or removing a field. Doesn't: reordering fields, a new default.
- **A state file without a layout line for a kind is read as the current layout**: hand-written deltas, dumps (`dump_state` adds no layouts) and saves from before layouts existed. Reason: marking them would change the header, and so every dump.
- **Hand-written codecs have no layout.** Reason: the generator can't see what they read. A change to one raises `SCHEMA` and adds a schema migration.
- **An enum's variants are not in the layout.** Reason: adding a variant must not refuse old saves. A renamed or removed variant fails the load with `wrong_type`, naming the record and the field.
- The header and `SCHEMA` did not change for layouts: every earlier save and delta loads as before.

### Hand-written codecs and accessors
```
#data::component{ kind = "volume" }
fn read_volume { rec: data::Record } -> !world::Volume { ... }
fn write_volume { row: world::Volume, mut b: data::Builder } -> ! { ... }
```
The library is usable without the generator too (`delta_test.ctx` does): a codec is `data::Codec{ kind, read, write }`.
- One read fn serves authored records and delta records: both name fields the same.
- Accessors: `get_int`, `get_i32`, `get_u64` (negative is `wrong_type`), `get_f64`, `get_f32`, `get_bool`, `get_string`, `get_id` (`#id` or resolved `@name`), `get_pos`, `get_vec3`, `get_quat`, `get_list` (`[]mut Value`), `get_block` (a `Record` view: errors still name the owner). Each has `_or{ default }`: default when missing, error when the wrong type.
- On a `Value`: `unpack_int`, `unpack_f64`, `unpack_bool`, `unpack_string`, `unpack_id`, `unpack_pos`, `unpack_vec3`, `unpack_quat`, `unpack_block` (`?T`); `find_field`, `has_field`.
- Builders: `new_builder{ heap }`, `put_int`, `put_i32`, `put_u64`, `put_f64`, `put_f32`, `put_bool`, `put_string` (copied), `put_id`, `put_pos`, `put_vec3`, `put_quat`, `put_list`, `put_block` (+ `take_fields` of a nested builder), `put_value`, `finish_record`.
- A `[]u8` in a component compares by contents but points into record memory: keep text in records and name them by ID.

## Load authored data
```
let mut recs = try data::reserve_arena{ &mem, size = 1 << 30 }
let set = try data::load_records{ &fs, heap = &recs, dir = "content" }
let mut at: usize = 0
while true {
    let rec = data::next_of_kind{ set, kind = "placement", &at } ifnull { break }
    let t = try read_transform{ rec }
    try data::put_row{ table = &w.transforms, id = rec.id, row = t }
}
```
- `load_records` reads every `*.rec` under `dir`, at any depth, in path byte order; records in file order. Then resolves every `@name`.
- Pieces: `new_record_set`, `add_text{ &set, file, text }`, `add_records`, `resolve_names`, `resolve_record`.
- Lookups: `find_record{ set, id }`, `find_named{ set, name }`, `find_id_of{ set, name }`, `has_record`, `count_records`, `all_records` (file order), `next_of_kind`.
- A record set requires an ID on every record; IDs and names are unique across the set.
- Reading text alone: `read_records{ heap, file, text } -> ![]mut Record`; writing: `write_record`, `write_records` into a `utf8::Builder`. `equal_records` ignores positions and notes.

## Tables
- `new_table(T){ realloc, heap }`, `free_table`, `put_row{ &t, id, row }` (insert or replace), `remove_row -> bool`, `get_row -> ?T` (copy), `find_row -> ?*mut T` (until the next put/remove), `has_row`, `count_rows`, `clear_rows`.
- Iteration: `view_ids`, `view_rows` (same order), `each_row{ &t, f }`, `read_each_row{ t, f }`, `join_rows{ a = &t1, b = t2, f }` (walks the smaller). The callback must not put or remove in the walked table.
- `sort_ids` (+ `free_ids`), `copy_table` (keep a baseline), `copy_rows{ &dst, src }` (dst gets src's rows, in order), `equal_tables` (same IDs, `==` rows, any order).
- No pointers between rows: references are IDs.

Why dense rows + `map` index: systems walk arrays; lookups are one hash. Order = order of operations (put appends, remove moves the last row into the hole): never hashing, so deterministic on every run. Saves and dumps sort by ID and don't depend on it.

## Save (diff)
The generated `diff_state{ state, base, heap }` is this, with a line per component:
```
let mut d = data::new_delta{ heap = &scratch, schema = SCHEMA, runtime_ids = w.runtime_ids }
try data::diff_tombstones{ delta = &d, tombstones = w.tombstones }
try data::diff_table{ delta = &d, codec = make_transform_codec{}, current = w.transforms, baseline = base.transforms, tombstones = w.tombstones }
...                                                        // one line per table
try data::add_set_layouts{ delta = &d, layouts = LAYOUTS[..] }   // the layouts of the kinds it set
data::name_changes{ delta = &d, authored = set }           // optional: `// name` comments
try data::save_delta{ &fs, path, delta = &d }
```
- Destroying an authored entity: remove its rows from every table, then `mark_destroyed{ &tombstones, id }` (runtime IDs leave no tombstone).

The delta file:
```
header { schema = 1 runtime_ids = 1 }
layout transform { hash = 1127476827798195844 fields = "pos: world::Pos, rot: math::Quat" }
layout item_state { hash = 983430917344710654 fields = "count: i32, owner: data::Id" }
set #2101 transform { pos = (0, 0, 64.5, 70.5, 13.2) rot = (1.0, 0.0, 0.0, 0.0) }  // lantern_in_mine
remove #2102 dormant {}  // mine_sentinel
tombstone #2103 {}  // mine_crate
set #8000000000000001 item_state { owner = #0 count = 1 }
```
- **set**: a component differs from baseline (`!=`) or is new (runtime entity, or an authored one that gained it). Whole component.
- **remove**: baseline had it, now gone (skipped for tombstoned entities).
- **tombstone**: a destroyed authored entity.
- **layout**: the fields of a kind this delta sets, and their hash (Define a component, Layouts). After the header, in table order. Optional: a file without them reads as before.
- Sorted by ID, then in the order the game diffed its tables. A short record is one line.
- Unchanged world = header only.

Why `set #id kind` and not `set kind #id`: the delta is then plain `kind id name { }` records, one grammar and one reader for everything.

## Load (apply)
The generated `apply_state{ &state, &delta }` is the part from `apply_tombstones` on, after `migrate_layouts`:
```
// w holds the baseline, rebuilt from authored records
let mut d = try data::load_delta{ &fs, heap = &scratch, path }
if d.schema != SCHEMA { ... migrate d's records, or fail ... }
try data::resolve_delta{ delta = &d, authored = set }      // drops changes to vanished authored entities
try migrate_layouts{ delta = &d }                          // a saved layout that differs: its kind's migration
try data::apply_tombstones{ tombstones = &w.tombstones, delta = &d }
try data::apply_table{ table = &w.transforms, delta = &d, codec = make_transform_codec{} }
...
w.runtime_ids = d.runtime_ids
```
- **Stale entries**: a change to an authored ID the records no longer have is dropped; its ID is in `d.dropped`. The load goes on (PLAN.md, Versioning).
- `count_unused{ delta }`: changes no table took (a component kind the game no longer has). Log them.
- A tombstone wins over a `set` of the same entity.
- Applying a delta, then diffing again, gives the same delta (tested, and checked by the demo).
- **Playtest start state:** a hand-written delta, same reader. It may use `@name` for IDs (`set @hero health { hp = 2 }`); an unknown name there is an error, not a drop.
- Pieces: `read_delta{ heap, file, text }`, `write_delta{ &b, &d }`, `count_changes`.

## Dump
The generated `dump_state{ state, heap }`:
```
let mut d = data::new_delta{ heap = &scratch, schema = SCHEMA, runtime_ids = w.runtime_ids }
try data::diff_tombstones{ delta = &d, tombstones = w.tombstones }
try data::dump_table{ delta = &d, codec = make_transform_codec{}, table = w.transforms }
...
try data::save_delta{ &fs, path, delta = &d }
```
- Every row as a `set`, sorted by ID: a dump is itself a valid state file.
- No `layout` lines: a dump is the determinism oracle, compared byte for byte between runs and builds.

## Decisions
- **Floats are f64 in a `Value`;** `put_f32` stores the f64 of the f32's shortest text. Why: saves read `0.8`, not `0.800000011920929`, and round trips stay exact.
- **`@name` keeps its name after resolving** (`Value::ref{ name, id }`). Why: a written record reads as it was authored.
- **A `Record` has a `note`**, written as `// note` after its first line, never read back. Why: saves and dumps name entities by ID and name (PLAN.md, LLM access) without a second field to keep in sync.
- **Codecs are fn values in a `Codec(T)` struct**, made by a fn. Why: ctxlang has no reflection, and consts can't hold fn values.
- **Components are declared once; `engine/data_gen` lists the tables** in new, free, copy, equal, destroy, diff, apply and dump. Why: no reflection, and a hand-kept list dropped a component from saves when a line was missed (slice FRICTION 8). The functions it writes call this package as a person would, so the library stays usable by hand.
- **A save carries the layouts of the kinds it sets, not a new schema number.** Why: a field rename is then visible per component, with a migration to write, and the header, every dump and every earlier save stay as they were.

## Out of scope
- **Binary encoding** (PLAN.md, One schema, two encodings). Reason: time. The `Value`/`Record` layer holds no text: no positions are needed (they default to 0), floats are values, names are bytes. A binary reader makes the same `Record`s and every codec works unchanged.
- **Schema migrations** are the game's: `delta.schema` is read and handed to it, and its migration edits the delta's records after `resolve_delta`, before applying (the slice migrates schema 1 to 2: slice/game/README.md, Decisions). Layout migrations (Define a component, Layouts) are the game's too: `data` carries the layouts and refuses by default.
- **Checking IDs inside components** (`owner = #2009` when #2009 is gone). Reason: `data` doesn't know which fields are references; a codec checks its own (friction/data.md, 11).
