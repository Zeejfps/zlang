# Read-only narrowing at every level

Status: **design**, not built. From the engine slice's friction log (`engine/slice/FRICTION.md`,
entries 157, 158, 161, 299). Lands on `game_engine`, where the current compiler is (the `@fmt` and
`use` work is there, not on `main`), with the engine cleanup in the same change.

## Why

A writable view handed to code that only reads gives away less power, so it is always safe. The spec
allows it (§11, Widening, rule 2), but only for four shapes at the top level: `*mut T` → `*T`,
`[]mut T` → `[]T`, `?*mut T` → `?*T`, `?[]mut T` → `?[]T`. One level deeper, nothing narrows.

Three agents hit it in the slice. One worked around it with an **unchecked cast**: a missing safe
conversion pushed code into unsafe territory.

## The cases

**1. Inside a result** (161, 299)
```
fn make_path { ... } -> ![]u8 {
    return list::take{ list = &b.bytes }      // list::take gives ![]mut u8
}
// error: expected ![]u8, got ![]mut u8
```
Workaround: `let path: []u8 = try list::take{ ... }` then `return path`. In
`engine/slice/game/looks.ctx`, `looks_test.ctx`, `save_test.ctx`, `world.ctx`.

**2. Nested slices** (157)
```
levels: []mut []mut u8              // generated mip levels, owned and written
TextureData{ levels = levels }      // the field is [][]u8: read-only all the way down
// error: expected [][]u8
```
Workaround: `@slice(@cast(*[]u8, levels.data.ptr), levels.count)` in
`engine/trials/render_demo/textures.ctx`: unchecked.

**3. `mut` on a `[]mut` parameter** (158)
```
fn fill { mut data: []mut u8 } { data[0] = 1 }
fill{ data = &buf }
// "`data` is not a mutable place"; "expected *mut []mut u8, got *[]mut u8"
```
`[]mut` lets the callee write the **elements**; `mut` on the parameter lets it replace **the slice**,
so the caller passes `&buf`. The agent wanted only the first. 19 errors, none saying so.

## The unsafe case

Not every nested narrowing is safe:
```
let outer: []mut []mut u8 = ...
let view: []mut []u8 = outer        // suppose this were allowed
view[0] = "hello".bytes             // a read-only slice stored into a writable list
outer[0][0] = 'J'                   // writes into the string literal
```
Dropping an inner `mut` while an outer level stays writable lets a read-only value be stored where
writable code finds it. C++'s `char**` → `const char**` is the same hole.

## The rule

**A `mut` may be dropped at any level, provided every level outside it is read-only after the
conversion.**

- Levels are pointers (`*`), slices (`[]`), optionals (`?`) and results (`!`, the value side).
- `?`, `!` and arrays by value (`[N]`) are **value levels**: they hold values and can't be written
  through, so they count as read-only. A value level inside a writable level is written through that
  level, so `[]mut ?[]mut u8` → `[]mut ?[]u8` and `[]mut [4][]mut u8` → `[]mut [4][]u8` are the
  unsafe case; `[4][]mut u8` → `[4][]u8` is a copy, and fine.
- Error sets keep their own conversion (§8, Errors, rule 6); this rule touches only the value type.
  Both may happen at once: a `!U` converts to a `!T` when `U` narrows to `T` and its errors fit, so
  rule 6's "a `!U` of the same `T`" becomes "of a `T` it narrows to".
- Generic instances stay invariant: `Table([]mut u8)` does not become `Table([]u8)`. The checker
  can't see what a struct does with its type arguments.
- Function types are invariant here too: a fn returning `![]mut u8` is no fn type returning `![]u8`.
  Their conversions are §5's alone (an error set that widens, a field taken read-only), each
  written by a thunk; narrowing would be a second, separate set of rules for fn types.
- Structs, unions and distinct types are nominal: no change.

| From | To | | Why |
|---|---|---|---|
| `[]mut T` | `[]T` | yes | rule 2 today |
| `![]mut T` | `![]T` | **new** | narrow inside the result |
| `?[]mut []mut T` | `?[][]T` | **new** | read-only at every level |
| `[]mut []mut T` | `[][]T` | **new** | outer read-only: nothing can be stored |
| `[]mut []mut T` | `[][]mut T` | **new** | outer read-only; inner stays writable |
| `*mut *mut T` | `**T` | **new** | same rule for pointers |
| `*mut []mut T` | `*[]T` | **new** | outer read-only |
| `[4][]mut T` | `[4][]T` | **new** | a copy: the array is a value level |
| `[]mut []mut T` | `[]mut []T` | **no** | outer writable: the unsafe case |
| `[]mut ?[]mut T` | `[]mut ?[]T` | **no** | `?` inside a writable level |
| `[]mut [4][]mut T` | `[]mut [4][]T` | **no** | array inside a writable level |
| `*mut *mut T` | `*mut *T` | **no** | same |
| `Table([]mut u8)` | `Table([]u8)` | **no** | generic instances are invariant |
| `fn -> ![]mut u8` | `fn -> ![]u8` | **no** | function types: §5's conversions only |

It applies wherever rule 2 applies today: read-only call arguments, struct and union fields,
assignments, a `let` with a type, `return`, the `T` of an implicit `T` to `?T`, and between the
operands of `==` and `!=`.

Free at runtime: the same bytes and layout, only the type changes. (Lowering already erases `mut`
from slice and pointer types, `lower::norm`, so both sides are one IR type.)

## Messages

- **The unsafe case:** "`[]mut []mut u8` can't become `[]mut []u8`: the outer slice is still
  writable, so a read-only `[]u8` could be stored where writable code reads it. Make the outer slice
  read-only too (`[][]u8`)."
- **`mut` on a `[]mut` parameter, at the call site:** "`data` is a `mut` parameter: the caller passes
  `&buf`, and `fill` may replace the slice. To write only its elements, drop `mut`: a `[]mut u8`
  already lets `fill` write them."

## Work

1. **Spec:** rewrite §11 Widening, rule 2, as the rule above, with the unsafe example and the table.
   Rule 5's list ("`?A`, `*A` and `[N]A` don't convert to `?B`, `*B` and `[N]B`") gains "except by
   read-only narrowing (rule 2)". §8, Errors, rule 6: "of the same `T`" becomes "of a `T` it narrows
   to". Literals, rule 4's "read-only view" text needs no change.
2. **Checker:** one recursive function, `can_narrow{ from, to, outer_read_only }`. Rule 2's four
   special cases become calls to it. The unsafe case gets its own error.
3. **The parameter hint:** at a call whose argument for a `mut` field of `[]mut` type isn't a
   `*mut` to one: a plain slice, or `&x` of a place that isn't mutable (the friction case: the caller
   wrote `&data`, got "not a mutable place" and "expected *mut []mut u8, got *[]mut u8"). One error
   with the hint, not two.
4. **Interpreter and C backend:** no change expected (same representation); confirm with the tests.
5. **Tests** (`tests/cases/`):
   - every "yes" row compiles and runs, in a call argument, a field, a `return` and a `let`;
   - every "no" row is an error with its message;
   - the parameter case gives the hint;
   - a negative control: the unsafe case, if it compiled, would write into a literal; the test
     pins that it doesn't compile.
6. **Clean up the engine** (same branch, same change): remove the unchecked cast in
   `engine/trials/render_demo/textures.ctx` and the `let`-then-`return` workarounds listed in case 1.
   Mark FRICTION 157, 161 and 299 fixed, and 158's message.
