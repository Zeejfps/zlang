# Control flow and errors

Loops, `match`, `is`, taking optionals and errors apart, error sets, tables of functions. Part of the [quick reference](../quickref.md); §
numbers are sections of [spec.md](../spec.md).

<!-- context:
use std::{arena, list, map}
union Value { int{ v: i64 }, text{ s: []u8 }, none }
union Shape { circle{ r: f64 }, rect{ w: f64, h: f64 } }
enum Kind: u8 { byte, char, word }
struct P { x: i32 }
error bad
fn parse { s: []u8 } -> !P {
    if s.len == 0 { return bad }
    return P{ x = 1 }
}
fn keep { v: i64 } {}
fn load { s: []u8 } -> i64 { return 1 }
fn f {} {}
fn sample { a: bool, c: bool, n: usize, xs: []mut i32, value: Value, kind: Kind, r: Value, shape: Shape, m: map::Map(u32, i32, arena::Arena), key: u32, s: []u8, mut words: list::List(u32, arena::Arena) } -> !?i32 {
    let mut i: usize = 0
    ...
    return v
}
fn main {} {}
-->
```ctx
let v = if a { 1 } else { 2 }                     // if/match are expressions too
for i in 0..n {}                                  // i = 0 .. n - 1, of n's type; lo..hi leaves hi out
for x in xs {}                                    // each element of a slice or an array, copied
for &x in xs { x = 0 }                            // each element's place: changes it, copies nothing
for x at i in xs {}                               // with its index (usize); `for &x at i` too
while i < n { i = i + 1 }                         // any other loop (`while true` for ever); `label:`, break/continue on both
match value { int{ v } => {} text{ s } => {} none => {} }      // exhaustive
match kind { byte | char => {} else => {} }                     // enums too
let name = match kind { byte => "byte", char => "char", else => return null }   // arms without braces
if r is int{ v } { keep{ v } }                    // test one variant and bind (§8, Is)
if r is int{ v == 0 } {}                          // and compare a field: `is` or let-else, not match
let rect{ w } = shape else { return null }        // a pattern binds the fields it names, any of them
let k = map::get{ m, key } ifnull { return null } // ?T: default or leave
let p = parse{ s } iferr err{ error } { return 1 }     // !T: handle the error
defer list::free{ list = &words }                 // runs at block exit
defer if c { f{} }                                // any statement but let/return/break/continue
{ let tmp = load{ s }; keep{ v = tmp } }          // a block of its own: a scope, with its defers
let x = try parse{ s }.x                          // (try parse{ s }).x
```

- **Write a `for`, not a counter** (§11, For): a `while` that forgets `i = i + 1` hangs. The
  range's bounds and the slice are read once, before the loop. `i`, `x` and the index can't be
  assigned. A range never counts down (`5..2` is empty), `lo..=hi` is an error (`lo..hi + 1`),
  and two names are spelled `for x at i in xs`, never `for i, x`. Go over a list with
  `for x in list::items{ list = xs }`; if the body grows the list, count instead:
  `for i in 0..xs.len`. `for _ in 0..n` repeats.
- `match` takes integers (§8, Match on integers): literals, folded consts (`gl::TRIANGLES`) and
  ranges `'a'..='z'` (both ends included), joined with `|`; `else` is required. `c is '0'..='9'`
  tests one.
- Optionals narrow (§8, Optional): after `if p == null { return }`, `p` is the payload type
  (`let` locals only; copy a `let mut` first).
- Handlers (§11, Expressions, rule 7): `let v = f{} iferr { return } ifnull { return }` takes a
  `!?T` apart, its error first. Beside `==`, `<`, `is`, `and` or `or`, put the handler in
  parentheses, `x == (f{} ifnull y)` and `(m ifnull 0) > 3`, and after arithmetic too:
  `a + (f{} ifnull 0)`. The compiler's error shows the spelling.
- A long condition, like any expression, goes on to a next line that starts with `and`, `or`,
  a comparison, `is`, a handler, `.` or a binary operator: `if a{ x }` then `or b {`. Not
  with `-` or `&`, which could begin a statement: end the line before with those (§11, rule 3).
- Statements end at a newline or a `;`. Logic is `and`, `or`, `not`; there is no `? :`
  (an `if` is an expression), no `+=` or `++`, and no `loop`.

## Errors (§8, Errors)

`error name{ field: T }` declares one. A function returning `!T` infers its error set from
what it returns and `try`s; `try` needs a function that returns `!T` itself. `try! e` panics on
error (for out-of-memory and invariants).
`match r { ok{ value } => {} wav::truncated{ at } => {} err{ error } => {} }`. Short forms:
`_ = f{} iferr err{ error } { log{ error } }` (drop the value, handle the error, any `!T`),
`if f{} is ok`, `r is fs::not_found | fs::exists` (test, payloads bind as in a match), and
`return try f{}` in a function returning a bare `!`. Parsers return errors on bad data, never
panic. A set may name a generic set: `fn run_checked(T, E: error) { run: &fn{} -> E!T } ->
error(E, task::cancelled)!T` fails with the callback's errors and `task::cancelled`, which a
caller matches without `else`; inside, a match on it needs `else` (§9, rule 5).

A fallible function is a value of a function type whose `!T` has the same T (§5):
`let run: fn{ s: []u8 } -> !u64 = parse_number`, in a struct field, an array, a `?fn`, or an
argument; its type says what it keeps (`-> !T from s`, §14), or it keeps nothing. Calling
through it fails with any error, so a `match` on the error needs `else`; its
errors keep their payloads (`parse::bad_digit{ at } => ...`). A local inferred from a function
(`let f = parse_number`) keeps the function's own set and takes no other function. A table of
them replaces a chain of calls:

<!-- context:
struct State { n: i32 }
namespace core { fn run { mut st: State, op: u16 } -> !bool { return op == 1 } }
namespace vars { fn run { mut st: State, op: u16 } -> !bool { return op == 2 } }
namespace bits { fn run { mut st: State, op: u16 } -> !bool { return op == 3 } }
fn main {} {}
-->
```ctx
type Step = fn{ mut st: State, op: u16 } -> !bool

fn dispatch { mut st: State, op: u16 } -> ! {
    let steps: [3]Step = [core::run, vars::run, bits::run]
    for step in steps { if try step{ &st, op } { return } }
}
```

`main` (and a build program's `build`) may return `!` or `!i32` and `try` its way out: an error
ends the program with exit code 1 after `error: wav::truncated{ at = 12 }` on standard error
(§15, Entry point, rule 4). An error in an `@fmt` hole prints the same way; a payload field
the language doesn't write (a struct, a union, an enum, an optional, an array) prints from its
parts, `Point{ x = 1, y = 2 }`, `Kind::char`, `null`, `[1, 2]` (§13, Formatting, rules 10 and 11).
