# Types and numbers

Conversions, overflow, slices and pointers, equality and hashing, rounding, literals, unchecked operations. Part of the [quick reference](../quickref.md); §
numbers are sections of [spec.md](../spec.md).

`i8..i64 u8..u64 usize f32 f64 bool`, `*T`/`*mut T` (never null), `?T` (optional; `?*T` is a
nullable pointer), `[N]T` arrays (values, bounds-checked), `[]T`/`[]mut T` slices (`s.len`,
`s.ptr`, `s[a..b]`), `!T` (value or error), `strlit`, `intlit` and `floatlit` (below),
`fn{C} -> R`, `&fn{C} -> R` (bound
function: can't be stored in a struct or returned), `extern fn{C} -> R` (C function pointer),
`enum E: u8 { ... }` (always with its integer type), `type Meters = distinct f64` (§12, Distinct
types). Through a pointer, `p.x` is the field and `p.*` the value: no `->`, no `*p`.

- Integer `+ - * <<` panic on overflow (`a << n` is `a * 2^n`); use `+%`, `-%`, `*%` and
  `<<%` for hashes, CRCs and RNGs (`x ^ (x <<% 13)`: the bits shifted out are dropped; a count
  at or above the width still panics). `/` by zero panics (§11, Overflow).
- `~x` flips an integer's bits: `flags & ~VISIBLE` clears a flag.
- `e ifoverflow x` gives `x` where the integer arithmetic and `@as` or `@round` to an integer
  written in `e` overflow, for counts from a file: `count * 16 ifoverflow { return truncated }`.
  A call's arguments in `e` aren't covered.
- No implicit int→float or signed↔unsigned (§11, Widening): `@as(u32, n)` (to an integer:
  panics if the value doesn't fit), `@as(f32, x)` (to a float: never panics, rounds, and an
  `f64` too big for `f32` gives `inf`), `@trunc(u8, n)` (low bits), `@cast(*T, p)` for
  pointers. `@as(_, x)` takes the type from the context. A `bool` isn't a number, but
  `@as(u32, b)` is 0 or 1 (to an integer type only), so a count is `n + @as(usize, x > lo)`.
- Two integers of any types compare by value (§11, Expressions, rule 1): `i < xs.len` for an
  `i64` `i` needs no `@as`, and is true where `i` is -1, as an `i64` -1 is below every `u64`.
  Arithmetic on them still needs one type, which `@as` chooses. A literal takes the other
  operand's type, and a const's name converts as one, so `n < -1` for a `u64` `n` is an error,
  and so is `k == gl::LINEAR` for an `i8` `k` and a `u32` 9729.
- A `mut` drops, and a `cstr` becomes a `*u8`, at any level whose outer levels are all
  read-only (§11, Widening, rule 2): `[]mut []mut u8` passes as `[][]u8` or `[][]mut u8`,
  `![]mut u8` as `![]u8` (so `return list::take{ ... }` in a fn returning `![]u8`), `[]cstr` as
  `[]*u8`, and `&rows` of a `[2][]mut u8` as `[][]u8`. Under a level that stays writable it is
  an error that names the fix: `[]mut []mut u8` is no `[]mut []u8`. A `mut` field's argument
  matches exactly.
- An index is any integer type (§12, Arrays): `a[i]` and `s[lo..hi]` take an `i32`, a `u8` or
  an `i64` as it is, and panic below 0 as past the end (`index -1 out of bounds for length 3`).
  Don't write `a[@as(usize, i)]`. An enum or a distinct type still converts with `@as`.
- A const's name converts to another integer type where its value fits (§11, Widening, rule 7):
  `param = gl::LINEAR` for an `i32` field, with `LINEAR` a `u32`. Not an expression of consts,
  and not a local.
- Only arrays and slices are indexed, and `[i]` is always bounds-checked. `q[i]` on a pointer is
  an error: the element without a check is `(q + i).*` (`(q + i).f` for a field), and
  `(s.ptr + i).*` skips a slice's check. Keep these to hot loops whose bounds are checked once.
- The **unchecked operations** (§13, Unchecked operations) are `@cast`, `@slice`, pointer
  arithmetic (`q + n`, so `(q + i).*` too), and declaring an
  `extern fn`, an `extern union`, a C variable, a `#c_callback` or `#c_export` fn, or a
  `#shared` type. A build
  can make them errors outside the directories it names (`build::deny_unchecked`, §19); the
  error names the checked form: `s[i]` and `a[lo..hi]`, `alloc::free` for one object from
  `alloc::new`, std's `math` for libm. A `cstr` from a `*u8` is a `@cast`; a string literal
  is one without it.
- `==` and `!=` compare structs, unions, arrays, slices (by contents: two `[]u8` with the same
  bytes are equal) and optionals of these, part by part, with nothing written; `@hash(x)` is a
  `u64` that equal values share (§13, Hashing). Not for a type with a pointer, a function or an
  extern union inside (the error names the field), and no `@hash` of a float.
  `map::make(K, V){ realloc, &heap }` keys a map by any type that has both; `map::new` takes
  `hash` and `eq`.
- `@min(a, b)`, `@max(a, b)` and `@clamp(x, lo, hi)` for integers and floats of one type after
  widening (a literal takes the other's type): never `if a < b { a } else { b }` by hand (§13,
  Smallest, largest and clamped). A NaN operand gives NaN; `@clamp` panics if `lo > hi`. For a
  type of your own, `cmp::min_by{ a, b, less }` and `max_by` take the order as a fn.
- Float to integer (§13, Rounding and saturating conversions): `@as(T, x)` rounds toward zero
  and panics out of range; `@round(T, x)` rounds to nearest (a half to even) and panics out of
  range; `@saturate(T, x)` and `@round_saturate(T, x)` clamp to `T`'s range instead (NaN is 0),
  for pixels and samples: `@round_saturate(i16, s * 32768.0)`. `@saturate` clamps an integer
  too: `@saturate(u8, v)`.
- Same bits, other type: `@trunc` between integers of one size (`@trunc(u32, -1)` is
  `0xFFFFFFFF`, where `@as` panics); `math::f32_from_bits`, `f32_to_bits` and the `f64` pair for
  floats.
- Integer literals take their type from use; float literals default to `f64` (§11, Literals).
  Hex `0x1F`, binary `0b101`, and `_` between digits (`1_000_000`). A float literal too big for
  its type is an error (`let y: f32 = 1e300`); infinities and NaNs are `math::INF`,
  `math::NAN`, `math::INF_F32` and `math::NAN_F32`.
- Structs, unions and arrays are values: assignment copies (§14, rule 5). `let x: T` and
  `let mut x: T` zero-initialise if every field has a zero value, and without `mut` it stays
  zero; field defaults don't apply there, only in literals. Everything has one but pointers,
  functions and capabilities (so not a `list::List` or a `map::Map`, which hold pointers): an
  enum's is its variant 0, a union's its first variant
  (§11, Initialization).
