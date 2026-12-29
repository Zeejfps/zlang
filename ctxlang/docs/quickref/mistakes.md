# Common mistakes

What a first draft gets wrong, and what to write. ctxc says the same in its errors. Part of the [quick reference](../quickref.md); §
numbers are sections of [spec.md](../spec.md).

What a first draft gets wrong, from the agents' write-ups ([friction.md](../todo/friction.md)) and from
habits of other languages.

From other languages. ctxc says what to write for each, in one error (§21, rule 7), and
`ctxc check --fix` writes the first thirteen; the rest need a choice it leaves to you:

| Written | Write |
|---|---|
| `!b`, `a && b`, `a \|\| b` | `not b`, `a and b`, `a or b` |
| `x += 1`, `x++` | `x = x + 1` |
| `c ? a : b` | `if c { a } else { b }` |
| `x as i32`, `(i32)x` | `@as(i32, x)` (§13) |
| `p->x`, `*p` | `p.x`, `p.*` (§12, Pointers) |
| `s.len()` | `s.len`, a field |
| `fn main()`, `fn add(a: i32)`, `fn two -> i32` | `fn main {}`, `fn add { a: i32 }`, `fn two {} -> i32` (§2) |
| `var x = 0`, `loop { }` | `let mut x = 0`, `while true { }` |
| `P{ x: 1, y: 2 }` | `P{ x = 1, y = 2 }` |
| `K.a`, `io.println` | `K::a`, `io::println` (§10) |
| `pub fn`, `export struct` | `fn`, `struct`: a name is public unless a module's `api.ctx` leaves it out (§10, Modules) |
| `double`, `boolean`, `byte`, `size_t` | `f64`, `bool`, `u8`, `usize` |
| `let rect{ w, .. } = s` | `let rect{ w } = s`: a pattern binds the fields it names (§8, Match) |
| `add(1, 2)`, `two()` | `add{ a = 1, b = 2 }`, `two{}`: a call names its fields (§3) |
| `Point(1, 2)` | `Point{ x = 1, y = 2 }` (§7) |
| `enum K { a, b }` | `enum K: u8 { a, b }`, or `union K { a, b }` if the values don't matter (§12, Enums) |
| `println("hi")` | `io::println{ &io, s = utf8::from_literal{ "hi" } }`, with `mut io: Io` among the fn's fields (§15) |
| `xs.push(7)` | `list::push{ list = &xs, item = 7 }`: there are no methods |
| `io::println{ &io, ... }` where the fn has no `io` | add `mut io: Io` to the fn's fields and pass `&io` down (§15) |
| `string`, `int`, `float`, `char` | `[]u8` or `utf8::String`, `i32`, `f32` or `f64`, `u8` |
| `"a" + b` | `utf8::push_fmt{ &b, text = @fmt(...) }` into a `utf8::Builder` |
| `let mut x` at top level | a local of `main`, passed down: no globals (§1, rule 2) |

ctxlang's own rules (the error says what to write, and `ctxc check --fix` writes the
first six):

| Written | Write |
|---|---|
| `bump{ &count }` for a field `n` | `bump{ n = &count }`: a pun needs the field's name (§3, rule 6) |
| `two{}` as a statement | `_ = two{}` (§11, rule 6) |
| `@fmt(&io, ...)`, `@fmt(&b, ...)` | `io::print_fmt{ &io, text = @fmt(...) }`, `utf8::push_fmt{ &b, text = @fmt(...) }`: a sink is a fn (§13, Formatting, rule 8) |
| `for i in range(n)`, `for i in 0..=n` | `for i in 0..n`, `for i in 0..n + 1` (§11, For) |
| `q[i]` on a pointer | `(q + i).*`, unchecked; better, keep a slice (§12, Pointers) |
| `fn read { bytes: []u8 } -> !Gff` in an `api.ctx` | `-> error(bad_magic)!Gff`: an api states its errors (§10, Modules, rule 5) |
| `x == f{} ifnull 0` | `x == (f{} ifnull 0)` (§11, Expressions, rule 7) |
| `for i, x in xs` | `for x at i in xs` |
| a field or local named `type`, `match`, `fn` | `kind`, `found`, `f` (§1, rule 4) |
| `match c { 0 => ..., 1 => ... }` on an integer | add `else => ...` (§8, Match on integers) |
| `try f{}` in a fn that returns `i32` | return `!i32`, or `f{} iferr { ... }` (§8, Errors) |
| a hidden fn called from outside its module | declare it in the module's `api.ctx`, or call one the api has (§10, Modules) |
| `g.size` outside the module of an opaque `type Gff` | a fn of the api that gives it (§10, Modules, rule 3) |

Type errors, where the fix is a choice:

| Written | ctxc says | Write |
|---|---|---|
| `a + b` with a `u32` and an `i32`, `n * 2.0` with an `i32` | incompatible types: u32 and i32 | `@as(i32, a) + b`, `@as(f64, n) * 2.0` (§11, Widening) |
| `@as(f32, flag)` with a `bool` | @as converts a bool to an integer type, 0 or 1, not to f32 | `@as(f32, @as(i32, flag))` |
| `let x = f{}` then `x + 1`, `f` returning `!i32` or `?i32` | incompatible types: !i32 and {integer} | `try f{}`, `f{} iferr { ... }`, `f{} ifnull 0` (§8) |
| `next: *Node = null` | expected *Node, got null | `next: ?*Node` (§12) |
| `let n = 0` then `n = 1` or `&n` | cannot assign to `n`: it is read-only | `let mut n = 0` |
| `bump{ n = g{} }`, `bump{ n }` for a `mut n` | expected *mut i32, got i32 | `let mut v = g{}` then `bump{ n = &v }` (F#27) |
| `fill{ data = &buf }`, `fill{ data = buf }` for a `mut data: []mut u8` | `data` is a `mut` parameter: the caller passes `&buf`, and `fill` may replace the slice ... | `fn fill { data: []mut u8 }`: a `[]mut` already lets it write the elements |
| `let mut bs = list::items{ list = xs }` then `bs = view` | expected []mut u8, got []u8 | `let mut bs: []u8 = ...`: say the read-only type (F#22) |
| `got == "hello"` with `got` a `[]mut u8` | a string literal is read-only | `let s: []u8 = got`, then `s == "hello"` (F#22) |
| `return a[..]` with `a` a local array | returned value holds the address of local `a` | allocate it (`alloc::make`) or have the caller pass the buffer (§14, Addresses of locals) |
| `run = count{ &total, _ }` in a `task::start` | this bind runs on another thread, and its `total` is a place of this one ... | return it from the task, or share a `sync::Guarded` ([tasks](tasks.md)) |
| `-> T from a`, `item: T into list` in a signature | a signature doesn't say what memory a function keeps | leave it out; say it in a comment (§14, Addresses of locals) |
| `h = h * 16777619` in a hash | (compiles, then panics: integer overflow) | `h = h *% 16777619`: wrapping operators (§11, Overflow) |
| `while i < xs.len { ... }` without `i = i + 1` | (compiles, then hangs) | `for x in xs { ... }` (§11, For) |
