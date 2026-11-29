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

## Define a component and its codec
```
struct ItemState { owner: data::Id, count: i32 }

fn read_item_state { rec: data::Record } -> !ItemState {
    return ItemState{
        owner = try data::get_id_or{ rec, field = "owner", default = data::NONE },
        count = try data::get_i32_or{ rec, field = "count", default = 1 },
    }
}
fn write_item_state { row: ItemState, mut b: data::Builder } -> ! {
    try data::put_id{ &b, field = "owner", v = row.owner }
    try data::put_i32{ &b, field = "count", v = row.count }
}
fn make_item_state_codec {} -> data::Codec(ItemState) {
    return data::Codec{ kind = "item_state", read = read_item_state, write = write_item_state }
}
```
- One read fn serves authored records and delta records: both name fields the same.
- Accessors: `get_int`, `get_i32`, `get_f64`, `get_f32`, `get_bool`, `get_string`, `get_id` (`#id` or resolved `@name`), `get_pos`, `get_vec3`, `get_quat`, `get_list` (`[]mut Value`), `get_block` (a `Record` view: errors still name the owner). Each has `_or{ default }`: default when missing, error when the wrong type.
- On a `Value`: `unpack_int`, `unpack_f64`, `unpack_bool`, `unpack_string`, `unpack_id`, `unpack_pos`, `unpack_vec3`, `unpack_quat`, `unpack_block` (`?T`); `find_field`, `has_field`.
- Builders: `new_builder{ heap }`, `put_int`, `put_i32`, `put_f64`, `put_f32`, `put_bool`, `put_string` (copied), `put_id`, `put_pos`, `put_vec3`, `put_quat`, `put_list`, `put_block` (+ `take_fields` of a nested builder), `put_value`, `finish_record`.
- Components should hold numbers, IDs and fixed arrays: `==` decides "changed" for saves. A `[]u8` compares by contents but points into record memory.
- A tag (`struct Dormant {}`) is a component too: its table keeps IDs only (std lists can't hold size 0).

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
- `sort_ids` (+ `free_ids`), `copy_table` (keep a baseline), `equal_tables` (same IDs, `==` rows, any order).
- No pointers between rows: references are IDs.

Why dense rows + `map` index: systems walk arrays; lookups are one hash. Order = order of operations (put appends, remove moves the last row into the hole): never hashing, so deterministic on every run. Saves and dumps sort by ID and don't depend on it.

## Save (diff)
```
let mut d = data::new_delta{ heap = &scratch, schema = SCHEMA, runtime_ids = w.runtime_ids }
try data::diff_tombstones{ delta = &d, tombstones = w.tombstones }
try data::diff_table{ delta = &d, codec = make_transform_codec{}, current = w.transforms, baseline = base.transforms, tombstones = w.tombstones }
...                                                        // one line per table
data::name_changes{ delta = &d, authored = set }           // optional: `// name` comments
try data::save_delta{ &fs, path, delta = &d }
```
- Destroying an authored entity: remove its rows from every table, then `mark_destroyed{ &tombstones, id }` (runtime IDs leave no tombstone).

The delta file:
```
header { schema = 1 runtime_ids = 1 }
set #2101 transform { pos = (0, 0, 64.5, 70.5, 13.2) rot = (1.0, 0.0, 0.0, 0.0) }  // lantern_in_mine
remove #2102 dormant {}  // mine_sentinel
tombstone #2103 {}  // mine_crate
set #8000000000000001 item_state { owner = #0 count = 1 }
```
- **set**: a component differs from baseline (`!=`) or is new (runtime entity, or an authored one that gained it). Whole component.
- **remove**: baseline had it, now gone (skipped for tombstoned entities).
- **tombstone**: a destroyed authored entity.
- Sorted by ID, then in the order the game diffed its tables. A short record is one line.
- Unchanged world = header only.

Why `set #id kind` and not `set kind #id`: the delta is then plain `kind id name { }` records, one grammar and one reader for everything.

## Load (apply)
```
// w holds the baseline, rebuilt from authored records
let mut d = try data::load_delta{ &fs, heap = &scratch, path }
if d.schema != SCHEMA { ... migrate d's records, or fail ... }
try data::resolve_delta{ delta = &d, authored = set }      // drops changes to vanished authored entities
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
```
let mut d = data::new_delta{ heap = &scratch, schema = SCHEMA, runtime_ids = w.runtime_ids }
try data::diff_tombstones{ delta = &d, tombstones = w.tombstones }
try data::dump_table{ delta = &d, codec = make_transform_codec{}, table = w.transforms }
...
try data::save_delta{ &fs, path, delta = &d }
```
- Every row as a `set`, sorted by ID: a dump is itself a valid state file.

## Decisions
- **Floats are f64 in a `Value`;** `put_f32` stores the f64 of the f32's shortest text. Why: saves read `0.8`, not `0.800000011920929`, and round trips stay exact.
- **`@name` keeps its name after resolving** (`Value::ref{ name, id }`). Why: a written record reads as it was authored.
- **A `Record` has a `note`**, written as `// note` after its first line, never read back. Why: saves and dumps name entities by ID and name (PLAN.md, LLM access) without a second field to keep in sync.
- **Codecs are fn values in a `Codec(T)` struct**, made by a fn. Why: ctxlang has no reflection, and consts can't hold fn values.
- **The game lists its tables** in diff, apply and dump. Why: no reflection; a generator would write these lines (friction/data.md, 7).

## Out of scope
- **Binary encoding** (PLAN.md, One schema, two encodings). Reason: time. The `Value`/`Record` layer holds no text: no positions are needed (they default to 0), floats are values, names are bytes. A binary reader makes the same `Record`s and every codec works unchanged.
- **Schema migrations** are the game's: `delta.schema` is read and handed to it, and its migration edits the delta's records after `resolve_delta`, before applying (the slice migrates schema 1 to 2: slice/game/README.md, Decisions).
- **Checking IDs inside components** (`owner = #2009` when #2009 is gone). Reason: `data` doesn't know which fields are references; a codec checks its own (friction/data.md, 11).
- **A code generator for codecs and table lists.** Reason: the brief excludes it; the hand-written pattern is 10–15 lines a component.
