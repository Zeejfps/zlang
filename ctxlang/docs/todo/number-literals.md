# Number literals for `#comptime` fns: `intlit` and `floatlit`

Status: **design**, not built. Follows `strlit` (spec §12; §18, Comptime fns). Replaces the
`intlit` line of `comptime.md`. Lands on `game_engine`.

## Why

A library's own types can be written from a string literal: `utf8::from_literal{ "hello" }` is a
`utf8::String`, checked while compiling. A number can't be: an integer literal is at most a `u64`
and a float literal an `f64`, so a 256-bit integer, a 128-bit hash or an exact decimal has no
literal. `u256::from_literal{ 115792089237316195423570985008687907853269984665640564039457584007913129639935 }`
is an error today, and `decimal::from_literal{ 19.99 }` gets 19.99 rounded through an `f64`.

## The design

Two more compiler types, as `strlit` is, each only the type of a `#comptime` fn's field:

```
#comptime
fn from_literal { n: intlit } -> !U256 { ... n.digits ... n.negative ... }

#comptime
fn from_literal { x: floatlit } -> !Decimal { ... x.digits ... x.exponent ... x.negative ... }
```

- **`intlit`**: `digits: []u8`, the value's magnitude in ASCII decimal, normalized: no leading
  zeros, `"0"` for zero; and `negative: bool`. `0xFF_00` arrives as `"65280"`: a fn never parses
  a base or `_`.
- **`floatlit`**: `digits: []u8`, the significand's ASCII decimal digits without the point;
  `exponent: i32`, so the value is `digits × 10^exponent`; and `negative: bool`. `19.99` is
  `"1999"`, -2; `2e3` is `"2"`, 3; `1.50` is `"150"`, -2. Leading zeros go, trailing ones stay:
  how many places were written is the author's, and a decimal type may want them. The value is
  exact: it never passes through an `f64`.
- **The sign folds in.** A unary `-` directly on the literal makes it `negative`: `from_literal{
  -5 }`. A fn for an unsigned type refuses it with an error of its own.
- **What fills one.** An `intlit` field takes an integer literal (decimal, hex, binary, `_`) or a
  character literal, optionally behind one `-`. A `floatlit` field takes a float literal or an
  integer literal (`decimal::from_literal{ 20 }` is `"20"`, 0). Nothing else does: not a const's
  name, not an expression, as only a string literal fills a `strlit` field (§18, rule 2). The
  error says so.
- **No range check.** A literal for an `intlit` or `floatlit` field is never fitted to a numeric
  type: its size is the fn's to judge. Literal inference (§11, Literals, rules 1 and 2) leaves it
  out, and `1e999` is fine there.
- **Fields of `#comptime` fns only.** A `let`, a struct field, a non-`#comptime` fn's field, a
  result, a generic argument or a const of type `intlit` or `floatlit` is an error. They never
  exist while the program runs, so they have no C type; inside a `#comptime` fn's body, which
  runs in the interpreter, each is a record of its fields.
- **What a result may keep.** A result may hold `n.digits`, a view of static bytes, as one may
  hold a `strlit`'s `bytes` (§14, rule 1).
- **A literal where a library type is expected** is the error it is today, and names the
  `#comptime` fns of one `intlit` or `floatlit` field that give that type, each call its fix, as
  §11, Literals, rule 6 does for strings: `let x: U256 = 5` says to write `u256::from_literal{ 5 }`.
  `--fix` makes it when there is one.
- **Names.** `intlit` and `floatlit` join the reserved compiler types (§10, Name lookup, rule 8).

## Work

1. **Spec:** §11 Literals (rules 1, 2 and 6: what fills each, no range check, the error's fix),
   §12 (the two types beside `strlit`, and the zero-value table: none), §18 Comptime fns (rules 1
   and 2), §10 Name lookup rule 8. `quickref.md`. Drop the `intlit` line from `comptime.md`; leave `arraylit`.
2. **Lexer:** keep an integer or float token's text, so a literal that doesn't fit a `u64` or an
   `f64` reaches the checker. The checker reports the size error, only where a numeric type is
   expected.
3. **Checker:** the types and their names; field access (`digits`, `negative`, `exponent`); the
   field-type check at the declaration; the argument rule at the call (literal, optional `-`);
   leaving these literals out of inference; the error with its fix.
4. **Lowering and `comptime.ctx`:** the record each is inside a `#comptime` fn. Generalize
   `on_strings` into one fast path for calls whose arguments are all literals, keyed on each
   argument's kind and bytes, so number literals are run once per distinct value too; register the
   normalized digits as literal bytes (`eval::literal`) so a result may keep them.
5. **Tests** (`tests/cases/`): a `#comptime` `u256`-style type built from a literal past `u64`
   (decimal, hex, binary, `_`, a negative refused by an unsigned fn); a decimal from `19.99`,
   `1.50`, `2e3`, `20` and `-0.5`, exactly; a result keeping `digits`; each misuse as an error
   (a const's name, an expression, `- -5`, `let x: intlit`, a struct field, a non-`#comptime`
   fn's field); a literal where a library type is expected getting its fix, and `--fix` writing it.
6. **Bootstraps:** refresh with `tools/fixpoint.ctx -- --update`.
