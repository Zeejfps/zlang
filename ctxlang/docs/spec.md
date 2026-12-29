# ctxlang: spec draft

Examples: [examples/list.ctx](../examples/list.ctx) (lists, allocators, bound functions), [examples/wordcount.ctx](../examples/wordcount.ctx) (files, arguments, maps), [examples/json](../examples/json) (a JSON pretty-printer on std's reader, `std::json`, as a program of several files: `ctxc run examples/json -- FILE [PATH]`), [examples/glfw](../examples/glfw) (a build program, §19, and a binding of a C library, §18: `ctxc run examples/glfw`), [examples/sdl](../examples/sdl) (SDL2's events through an extern union, §12), [examples/gen](../examples/gen) (a build program that generates part of its executable with a library of its own, from the executable's own declarations too, §19: `ctxc run examples/gen`).

## 1. Top level

1. A program is a sequence of declarations: `fn`, `extern fn` (§18), `struct`, `union`, `enum`, `type`, `const`, `capability` (§15), `error` (§8, Errors), `namespace`. Any declaration may have attributes (§18).
2. There is no mutable state at top level. Top-level names may be referenced from anywhere.
3. All effects (IO, memory, OS) reach a function only through its context.
4. Source files are UTF-8. Names are ASCII: a letter or `_`, then letters, digits and `_`, and not a keyword: `fn` `struct` `union` `enum` `type` `const` `namespace` `let` `mut` `if` `else` `while` `for` `break` `continue` `match` `return` `defer` `and` `or` `not` `true` `false` `null` `extern` `capability` `ifnull` `iferr` `ifoverflow` `try` `use`. A keyword where a name belongs is an error that says so: ``expected a name, found 'for': `for` is a keyword and can't be a name; use another, such as `for_` ``. Other characters may appear only in comments, which are `// to the end of the line` and `/* ... */` (not nested), and in string literals, which hold any UTF-8 text; character literals stay ASCII (§11, Literals, rule 8). A character that can't be seen, or that looks like a space, is an error in a comment as in a literal (§11, Literals, rule 10): "Trojan Source" hides code in comments, behind bidi controls.

   Some words are keywords in one place only, and names everywhere else, so a field may be `at` and a fn `from`. This is every one of them, and no rule elsewhere adds one:

   | Word | A keyword only | |
   |---|---|---|
   | `is` | after an expression | §8, Is, rule 9 |
   | `distinct` | after `type Name =` | §12, Distinct types |
   | `in`, `at` | in a `for`'s head | §11, For |
   | `error` | where a declaration begins, before a name; as a type, it is the compiler's (§10, Name lookup, rule 8) | §8, Errors, rule 1 |
   | `expose` | before a string where a declaration begins at the top of an `api.ctx` | §10, Re-exports, rule 2 |
   | `as` | after a `use`'s path | §10, `use` |
   | `static` | before a capability's field | §15, rule 13 |
   | `thread` | between `&` and `fn` in a type | §5, rule 5 |
   | `fresh`, `from` | after a result's type: `-> R fresh from a` | §14, Escape check, rule 5 |
   | `into` | after a context field's type, and `&into` after a `mut` one's | §14, Escape check, rules 4 and 5 |
   | `captures` | before `into` after a function type's result, or its fields where it has none; after `into`, unless a field is named `captures` | §5, rule 4 |
   | `alone` | after a context field's type, a `mut` one's | §5, rule 6; §15, Tasks, rule 16 |
   | `ends` | after a context field's type, a loan holder's | §15, Tasks, rule 7 |

## 2. Functions and contexts

```text
fn name(Generics) { field: T, mut field: T, ... } -> R { body }
```

1. The `{ ... }` after the name is the **context**. It is the function's only input.
2. A context field is read-only unless marked `mut`.
3. A function can't assign to a read-only field or any field or element of it. Memory reached through a pointer inside it is not part of it (§12, Pointers).
4. `-> R` may be omitted. The function then returns no value.
5. Two fields in one context can't share a name.
6. A `mut x: T` field holds a `*mut T`. Inside the function, `x` is the place of type `T` it points to, and `&x` gives the `*mut T`.
7. A context field may have attributes, on the lines before it (§18).
8. A call names every field it gives, but the one field of a `#comptime` fn of one field (§3, rule 11).

## 3. Calls

```text
f{ a = expr, b = &place, c, &d, &g.e, g.h, .. }
```

1. A call is an expression of function type followed by `{ ... }`.
2. Every context field of the callee must be supplied exactly once. Order doesn't matter.
3. A read-only field of type `T` takes an expression of type `T`.
4. A `mut` field of type `T` takes an expression of type `*mut T`. If the argument has the form `&p`, `p` must be a mutable place and §3.1 applies. Any other `*mut T` expression is accepted unchecked. For a capability `T`, a pointer to one that includes it is accepted too (§15, rule 10).
5. Places and mutable places are defined in §11.
6. Punning: `c` means `c = c`, and `&d` means `d = &d`. A place (§11) that ends in a field's name is a pun of that name: `&g.e` means `e = &g.e`, and `g.h` means `h = g.h`. The place starts at a name, and may go through fields, indexes and derefs on the way (`&ws[i].g.rng`, `&q.*.rng`); only its last step counts, so `s.len` supplies `len`. Anything else without `name =` names no field, and is an error that says to write the name, but for a `#comptime` fn's argument (rule 11): an item that ends in an index (`&g.xs[i]`), a deref (`g.p.*`) or a range, a call or a literal (`g.make{}`, `make{}.h`), a `::` path (`gl::LINEAR`), or an operator's expression (`g.h + 1`). A pun whose name is no field of the callee is an error that says what to write, from the fields nothing supplies yet, or lists the fields if all are supplied. A pun is checked as the item it means (rule 10, §3.1).
7. Forwarding: a trailing `..` supplies each remaining field `F` from the local or context field named `F`. In a struct's literal it takes fields from their defaults instead (§7, rule 4). Namespace and top-level names are not considered. It supplies `F = F` for a read-only field and `F = &F` for a `mut` field. It is an error if `F` isn't in scope, or if `F` is `mut` and the name isn't a mutable place.
8. `..`, when present, must be the last item.
9. A call's result is discarded only with `_ = f{ ... }` (§11, rule 6): a call statement must return nothing.
10. **Argument order.** The items of one call or literal may be written in any order (rule 2) and are evaluated in the order they are written, so no item may change a place that another item reads or changes while they are evaluated: the result would depend on the order the fields are written in. That is a compile error, which names both items and the place. Computing one of them in a `let` before the call says which comes first.
    - An item **changes** a place `p` if, while it is evaluated, it calls a function that is given `&p`, or `&` of a place within `p`, for a `mut` field and changes that part; calls a bound function that holds `p` (§3.1), or a function it gives one to; assigns `p` in a block; or gives `&p`, or a view of an array `p`, to a function that writes through a pointer or a slice.
    - It **reads** `p` if its value depends on `p`'s: it uses `p`, or gives it read-only to a function that reads it. The call's own callee reads what it is given read-only in the same way.
    - What a function reads and changes of its fields is what its body does, through the functions it calls. A function value, an extern fn or a capability's field may read and change all of what it is given.
    - Places are compared field by field, as §3.1 compares them: changing `s.n` doesn't conflict with reading `s.m`. Places through a pointer or a slice aren't checked (§3.1, rule 6).
    - A `&p` the call itself takes for a `mut` field is neither a read nor a change: the callee gets the place, as it is when the callee runs. Nor is a bound function the call is given: it runs only when it is called.
11. **An argument without its name.** A call of a `#comptime` fn whose context is one field (§18, Comptime fns) may give that field without its name, as the call's only item: `utf8::from_literal{ "hello" }`, `units::from_ms{ TICK }`. These are the only calls that take an argument without one, and the bare argument says the call is computed while compiling. The item may be any expression, a name that isn't the field's included: a pun of the field's own name is a pun as ever. Anywhere else an item without a name is an error: for a fn that isn't `#comptime` it says so, with `NAME = ` before the item as its fix where the fn has one field (``an argument without its name is a #comptime fn's of one field, and show isn't #comptime: write `s = "hi"` ``); for a `#comptime` fn of several fields, that each is named; and in a literal, rule 6's.

<!-- context:
struct S { n: i32, m: i32 }
struct Vec3 { x: f64, y: f64, z: f64 }
fn bump { mut s: S } -> i32 {
    s.n = s.n + 1
    return s.n
}
fn show { n: i32, z: i32 } { _ = n + z }
fn rand { mut rng: u64 } -> f64 {
    rng = rng + 1
    return 0.5
}
fn main {} {
    let mut s = S{ n = 0, m = 0 }
    let mut rng: u64 = 1
    let mut v = Vec3{ x = 0.0, y = 0.0, z = 0.0 }
    ...
}
-->
```ctx
show{ n = s.n, z = bump{ &s } }     // error: `n` reads `s.n`, which `z` changes, in one call: ...
let z = bump{ &s }                  // the change first,
show{ n = s.n, z }                  // then the read: n sees it
show{ n = s.m, z = bump{ &s } }     // fine: bump changes only s.n
v = Vec3{ x = rand{ &rng }, y = rand{ &rng }, z = 0.0 }   // error: `x` and `y` both change `rng` in one literal: ...
```

### 3.1 Exclusivity

1. Only places (§11) that don't go through a deref are checked. Their root is a local, context field or match binding.
2. Two places **overlap** if one's steps are a prefix of the other's, with the same root. Any two `[index]` steps count as equal, and two different fields of one extern union overlap, with everything in them (§12, Untagged unions, rule 6).
3. A call's **mut references** are each place `p` supplied as `&p` to a `mut` field, each place `p` held as `&p` by a bound-function argument, and each place held by the bound function that is called.
   - A bind holds every place it takes as `&p`, plus every place held by its `&fn` arguments, and by the bound function it binds further.
   - A `&fn` local holds every place held by any bind assigned to it.
   - A `&fn` context field holds no checked places.
4. Two mut references of one call must not overlap, except as rule 8 allows. A violation is a compile error. The places one bound function holds are checked where it is bound, not again where it is passed.
5. If a read-only field's argument is a place that overlaps a mut reference of the same call, it is passed by copy.
6. Pointers that don't come from `&p` in the call itself are not checked, and neither are places that go through a deref, a capability's static among them (§15, rule 13), nor capabilities, which never change (§15, rule 8): `os::pipe_read{ &proc, cancel = &proc, ... }` passes one twice.
7. A task's bind holds its places past the call that starts it, until the task is waited on (§15, Tasks, rules 7 to 9).
8. **Split borrows.** A call or a bind of a function declared with a body may be given mut references that overlap, where the function uses them apart: what it does through one of the two fields must not overlap what it changes through the other. So a function may be given a struct and one of its parts, `f{ &e, xs = &e.list }`, if it leaves `e.list` alone through `e`, or only reads it through both.
   - What a function **does through a field** is what its body does with the field's place, and what the functions it calls do with what it gives them of it, as for argument order (§3, rule 10): it reads a place, changes it, or gives out its address. Places are compared as rule 2 compares them, from the place the call gives for the field: with `xs = &e.list`, the function's `xs.len` is `e.list.len`. ctxc keeps three steps of each path a function uses: a deeper place counts as the one three steps down, `e.a.b.c.d` as `e.a.b.c`, here and for argument order.
   - An address is **given out** when the function returns `&p` or a view of an array `p`, stores it, or gives it to a function that doesn't use it at once. What holds it may use it later, so it counts as reading `p`, and, for a `*mut` or a `[]mut`, as changing it.
   - A function value, an extern fn or a capability's field may read and change all of what the function gives it (§3, rule 10).
   - A place a bound-function argument holds counts as changed, all of it, whenever the callee runs. A bound function beside a `&p` is allowed where the callee does nothing through the `&p`'s field that overlaps what the bound function holds: `step{ &w, note = log{ l = &w.log, _ } }`, if `step` leaves `w.log` alone. Two bound functions that hold overlapping places are an error.
   - The callee must be the function itself, named: a call through a function value, a `&fn` or a capability's field, and a call of an extern fn, have no body to look at, and must not be given overlapping references.
   - The error names the two accesses that meet: the function, what it does to which place, through which of its fields, and where: the access itself, or the call in the function's body that leads to it, with the function that makes the access. A call's being allowed depends here on the callee's body and those of the functions it calls, so a change there can make the call an error: the message points at the access that did.
   - Not allowed: a bound function beside a `&p` of a place it holds, which the callee uses too, as in `tick{ &world, engine }` with `engine` bound to `&world`. The bound function may run whenever the callee calls it, whatever the callee holds of `p` by then, such as a slice of a list that the bound function goes on to grow, and pointers aren't followed (rule 6). Bind where the function is called instead, in a call that isn't given the place: `run{ &vm, engine = call{ &world, _ } }`.
   - Not compared: memory reached through a pointer or a slice that the places hold (rule 6; §2, rule 3). Two references whose places hold the same slice both reach its elements, as two copies of a slice always do; what is compared is the slice itself, so a function that grows a list through one field and reads its items through the other is an error.

<!-- context:
struct List { len: usize }
fn push { mut list: List } { list.len = list.len + 1 }
fn main {} {
    let mut e = E{ n = 0, list = List{ len = 0 } }
    grow{ &e }
}
-->
```ctx
struct E { n: i32, list: List }
fn add { mut e: E, mut xs: List } {
    e.n = e.n + 1                   // through e: e.n
    push{ list = &xs }              // through xs: e.list
}
fn reset { mut e: E, mut xs: List } {
    e.list.len = 0                  // through e: e.list.len
    push{ list = &xs }
}

fn grow { mut e: E } {
    add{ &e, xs = &e.list }         // fine: add uses e.list through xs only
    reset{ &e, xs = &e.list }       // error: two mut references to `e` in one call: `reset` changes `e.list.len` through its field `e` ...
}
```

## 4. Binding

```text
f{ a = expr, _ }
```

1. A trailing `_` makes the call a **bind**. It produces a function value whose context is the callee's context minus the supplied fields.
2. `_` and `..` can't appear in the same call.
3. The result is a **bound function** of type `&fn{C} -> R` (see §6).
4. A read-only argument is evaluated and copied when the bind executes. A `mut` argument stores its pointer. §3.1 applies to a bind as to a call.
5. What a call of the bind keeps of the arguments it gives, in the fields it leaves, its type says with `captures into` (§5); of the fields it leaves, in those it gives, with `into captures`; and of the fields it leaves, in each other, its type's fields' contract says, as a function type's does (§14, Escape check, rule 7). What it keeps of the arguments it gives in each other is checked where the bind is made and at each call of the value.

## 5. Function types

```text
fn{ field: T, mut field: T, ... } -> R      // unbound: a plain function
&fn{ field: T, mut field: T, ... } -> R     // bound: may hold addresses of places (§6)
&thread fn{ field: T, ... } -> R            // bound, and may run on another thread (§15, Tasks)
fn{ a: T, b: U into m, mut m: M } -> R from a   // with a contract: what it keeps (§14)
fn{ mut m: M } -> R from m and &m               // into what m's place holds, or at the place
fn{ mut a: A into b, mut b: B }                 // what a's place holds, kept in b
fn{ mut a: A &into b and a, mut b: B }          // a's place itself, kept in b and in a
&fn{ mut v: V } -> R captures into v            // what a value of it captures, kept in v
&fn{ mut v: V into captures } -> R              // what v's place holds, kept in what it captures
fn{ mut s: S alone }                            // an exclusive access to shared type S's place
```

1. A top-level `fn` has type `fn{C} -> R`. A bind (§4) has type `&fn{C} -> R`.
2. A value of type `fn{C} -> R` converts implicitly to `&fn{C} -> R`. There is no conversion the other way.
3. Both types are called the same way.
4. A function type's contract, what its result points into (`from`, `&` for a `mut` field's place), where it keeps a field (`into`, and `&into` for a `mut` field's place) and where a value of it keeps what it captures (`captures into`, after its result, or its fields where it has none, naming its own `mut` fields), and where it keeps a field in what it captures (`into captures`, unless a field is named `captures`), is part of the type (§14, Escape check, rule 7): unwritten, the function keeps nothing.
5. `&thread fn{C} -> R` is a `&fn{C} -> R` that may run on another thread: what it holds is no thread-bound capability (§15, Tasks, rule 1). It converts implicitly to `&fn{C} -> R`; only a bind written where one is expected becomes one, since what a `&fn` value holds can't be seen.
6. A field's access mode, `alone` after the type of a `mut` field of a shared type (§15, Tasks, rule 16), is part of the type: `fn{ mut s: S }` and `fn{ mut s: S alone }` are two types, and a bind of a fn keeps its fields' modes. A value of the first converts to the second (below), not the other way.

A function `g` of type `fn{Cg} -> Rg` (or `&fn`) is accepted where `fn{Cs} -> Rs` (or `&fn`, per rule 2) is expected iff:

1. `Rg` is identical to `Rs`, or `Rg` is a `!T` that fails with an error set (a function's, §8, Errors, rules 5 and 14) and `Rs` is a `!T` of an identical `T` that may fail with any error, or that declares a set holding `Rg`'s errors (§8, Errors, rule 14), and
2. for every field `n: T` in `Cg`, `Cs` has a field `n` with an identical type `T`, and
3. if the field `n` is `mut` in `Cg`, it is `mut` in `Cs`, and
4. if the field `n` is `alone` in `Cg`, it is `alone` in `Cs`: a function that needs a place alone is no value of a type that gives it shared, and one that needs it shared is a value of a type that gives it alone (§15, Tasks, rule 16), and
5. every part of `g`'s contract is in the expected type's: it keeps no more than that type says (§14, Escape check, rule 7).

`Cs` may have fields that `Cg` lacks. Those fields are dropped when the value is called. A field read-only in `Cg` may be `mut` in `Cs`: a call through the converted value passes a `*mut T` for it (§2, rule 6), and the value reads the field through that pointer when it is called and passes `g` the value it read, as any read-only argument is passed (§14, rule 6): `g` sees that value, whatever the call's other arguments point to. A result of the second kind in rule 1 is **widened**: when `g` fails, the value's error is the same error, with its payload, in the numbering of `Rs`'s set: any error's, or the declared set's (§8, Errors, rule 13). All of these happen in one step: calling the converted value calls `g` once with the fields it takes, read through their pointers where they are `mut` in `Cs`, and widens what it returns. It is implicit wherever widening is (§11, Widening, rule 1), the `T` of an implicit `T` to `?T` conversion included.

<!-- context:
namespace parse {
    error empty
    error bad_digit{ at: usize }
}
fn main {} {
    _ = run{ s = "12" }
}
...
-->
```ctx
fn number { s: []u8 } -> !u64 {                  // fails with number's set, inferred
    if s.len == 0 { return parse::empty }
    let mut n: u64 = 0
    for c at i in s {
        if c < '0' or c > '9' { return parse::bad_digit{ at = i } }
        n = n * 10 + @as(u64, c - '0')
    }
    return n
}
fn word { s: []u8 } -> !u64 { return @as(u64, s.len) }

// Each converts to the table's type, whose `!T` may fail with any error.
fn parse_with { table: []fn{ s: []u8 } -> !u64, kind: u8, s: []u8 } -> !u64 {
    return table[kind]{ s }
}

fn run { s: []u8 } -> u64 {
    let parsers: [2]fn{ s: []u8 } -> !u64 = [number, word]
    match parse_with{ table = parsers[..], kind = 0, s } {
        ok{ value } => { return value }
        err{ error } => {
            match error {
                parse::bad_digit{ at } => { return at }     // number's error, with its payload
                else => { return 0 }                       // any error: `else` is needed (§8, Errors, rule 10)
            }
        }
    }
}
```

A function that only reads a field is accepted where the field is `mut`:

<!-- context:
use std::{Io, io}
fn main {} {}
-->
```ctx
fn show { mut io: Io, a: i64 } { io::print_fmt{ &io, text = @fmt("{} ", a) } }
fn each { mut a: i64, f: &fn{ mut a: i64 } } { f{ &a } }

fn show_x { mut io: Io, mut x: i64 } {
    each{ a = &x, f = show{ &io, _ } }      // show only reads `a`: it gets the i64 `&x` points to
}
```

## 6. Bound functions

1. `&fn{C} -> R` may only be the type of a local or of a read-only context field. It can't be a return type, a struct field type, a union payload type, an array element type, the `T` of `?T` or `*T`, or the type of a `mut` context field. A value whose inferred type holds one is an error as well: `&f`, `[f]`, or an `if` whose branches give `f` and `null`.
2. A bound function can't be assigned to a local declared in a scope outside that of any place it holds (§3.1.3, including places held through nested binds).
3. A bound function may be stored in a local and passed as a call argument. Its capture record lives until the invocation that creates it returns, after its deferred statements, on both normal returns and `try` returns. A later execution of the same bind never changes what an earlier one's value, if it can still be called, calls with: in a loop, each keeps what it captured. Whether two executions share memory can't be seen, so the compiler reuses a record's memory where no earlier value can still be called. A never-returning invocation that keeps records it can still call keeps their memory; records are not reclaimed at their last use.
4. Code that only calls a function value should take `&fn`, which accepts both kinds. Code that stores one must take `fn`, which rejects bound functions.

## 7. Structs

```text
struct Name(Generics) { field: T, field: T = e, ... }
Name{ field = expr, field, ... }
Name{ field = expr, .. }
```

1. A struct literal supplies every field exactly once, except those its `..` takes from their defaults (rule 4). Punning works as in calls.
2. A field may have type `fn{C} -> R` but not `&fn{C} -> R` (§6).
3. A field may have attributes, on the lines before it (§18), as a variant's payload's and an error's may.
4. A field may have a **default**, `field: T = e`: a const (§14) of type `T`, computed while compiling, whose names resolve in the struct's namespace, as a const declared beside it would; it can't name the struct's other fields. A literal ending in `..` takes each field it doesn't supply from its default; it must still supply every field without one, and without `..` it supplies every field, defaults or not. `..` in the literal of a struct without defaults is an error, except a loan holder's, whose `..` leaves the fields it doesn't give zero (§15, Tasks, rule 4). A field whose type names one of the struct's generic parameters can't have a default, nor can a field of an extern union, a union variant's payload or an error.
5. Defaults are for literals only: a struct's zero value (§11, Initialization), which a `let` without an initializer, a static and allocated memory start as, is every field zero, defaults or not.

## 8. Unions

```text
union Name(Generics) {
    variant{ field: T, ... },
    variant,
}
```

1. Unions are tagged. A value holds exactly one variant.
2. A variant has a payload (a list of named fields) or no payload.
3. Construction: `Name::variant{ field = expr, ... }` or `Name::variant`. Every payload field must be supplied exactly once. Punning works as in calls.

### Match

```text
match e {
    variant{ f, g }           => { ... }
    variant                   => { ... }
    a{ x = n } | b{ y = n }   => { ... }
    else                      => { ... }
}
let name = match k { a => "A", b => "B" }       // arms without braces
```

1. The scrutinee is a union, a `?T`, an enum (§12, Enums) or an integer (below). The arms must be exhaustive. `else` matches every variant not listed, and must come last. `else` is an error if every variant is already listed.
2. Each variant appears in at most one arm, and at most once in it.
3. An arm may list several patterns separated by `|`; its body runs for any of them. Every pattern must bind the same names, and each name must have the same type and be bound the same way (with or without `&`) in all of them. `else` can't be combined with other patterns.
4. A pattern `variant{ f }` binds payload field `f` as a read-only local. `variant{ f = x }` binds it under the name `x` instead. A pattern may bind a subset of the fields. `variant{ f == x }` compares the field instead, in an `is` test only (§8, Is, rule 10).
5. If the scrutinee has type `*U` or `*mut U` for a union `U`, the match goes through the pointer. In its arms, `&f` binds payload field `f` as a place, and `&f = x` binds it as `x`. The place is mutable only through a `*mut U`.
6. `&f` in a pattern is an error unless the scrutinee is a pointer.
7. If the scrutinee is `&p`, no place that overlaps `p` (§3.1) may be accessed inside an arm except through that arm's bindings, and no function value that holds one (§3.1, rule 3) may be called or passed there: it may make `p` another variant while a binding points into the one it was. For other pointer scrutinees this isn't checked.
8. `match` is a statement, and can also be an expression (§11, If and match expressions).
9. To take one variant apart and leave on any other, use `let` with a pattern (§11, Let-else). To test for one, use `is` (§8, Is).
10. A union's zero value is its first variant, with every payload field zero, if those fields all have zero values (§11, Initialization).
11. An arm's body is a block, or one statement without braces, which is a block of that statement alone: an expression, the arm's value (`a => "A"`), or a call, an assignment, a `return`, `break` or `continue`, an `if`, or any other statement but a `let` and a `defer`, which would do nothing there and need the block. An arm without braces ends where its statement does, at the end of its line, or at a `,` or the match's `}`; a `,` may follow any arm. Its expression goes on to the next line as any does (§11, rule 3), except to a line that starts with `-` and an integer literal before `=>`, `|` or `..=`: that is the next arm's pattern, as in `0 => "zero"` followed by `-1 => "minus one"`.

### Match on integers

<!-- context:
const OP_ADD: u8 = 1
const OP_SUB: u8 = 2
namespace gl { const TRIANGLES: u32 = 4 }
fn main {} {
    let op: i32 = 0
    let c: u8 = '7'
    ...
}
-->
```ctx
match op {
    0 => {}
    OP_ADD | OP_SUB => {}               // folded consts (§14)
    gl::TRIANGLES => {}
    'a'..='z' | '_' => {}               // a range includes both ends
    -8..=-1 => {}
    else => {}
}
if c is '0'..='9' {}
```

1. A scrutinee of an integer type (`i8`..`i64`, `u8`..`u64`, `usize`) is matched by value. Its patterns are integer literals (a character literal is one), with a `-` or not; names of consts, with their path, whose values are folded (§14, rule 1); and ranges `lo..=hi` of these, which include `lo` and `hi`. `lo..hi` is a syntax error.
2. Each value must convert to the scrutinee's type as an argument would (§11, Widening and Literals): `300` doesn't fit a `u8`, and neither does an `i32` const whose value is 300, while one whose value is 3 converts (§11, Widening, rule 7).
3. No value may be matched by two patterns, in one arm or two, and a range's `lo` can't be above its `hi`.
4. `else` is required, even if the patterns cover every value. Patterns have no bindings.
5. A pointer to an integer is an error: match on `p.*`.
6. `e is P | Q` tests an integer the same way (§8, Is), and binds nothing.

### Optional

1. `?T` is a built-in union with variants `null` and `some{ value: T }`.
2. `null` is a value of every `?T`. An expression of type `T` converts implicitly to `?T` as `some{ value = expr }`.
3. Narrowing: where an `x` of type `?T` is known not to be null, it has type `T`. `x` must be a `let` local or a read-only context field, or a path of struct fields from one, such as `v.a.b` (not through a pointer, `.*` or an index). A mutable one doesn't narrow, since a write between the test and a use could make it null. Unwrap it into a new local instead, which holds the value the test saw: `if let v = x { ... }` (§11, If let), `let v = x ifnull { return }` (rule 7), or `x is some{ value = v }` (§8, Is) in a condition that combines tests. Where one of these places is used as its `T`, the error says so, as it does where a narrowed `x` is tested as an optional (`ifnull`, `if let`, `is some`), though it has a value there.
4. A condition narrows some `x`s when it is true and some when it is false:
   - `x != null` narrows `x` when true; `x == null` narrows `x` when false.
   - `x == v`, for a `v` whose type isn't optional, narrows `x` when true, and `x != v` narrows `x` when false (§11, Expressions, rule 5). So does `v == x`.
   - `x is P` narrows `x` when true, unless `P` lists `null`: then it narrows `x` when false, as `x == null` does (§8, Is).
   - `not c` swaps what `c` narrows when true and when false.
   - `a and b` narrows, when true, what `a` or `b` narrows when true; when false, what both narrow when false.
   - `a or b` narrows, when true, what both narrow when true; when false, what `a` or `b` narrows when false.
   - Any other condition narrows nothing.
5. Where narrowing holds:
   - In `a and b`, what `a` narrows when true holds in `b`. In `a or b`, what `a` narrows when false holds in `b`.
   - In `if c { B1 } else { B2 }`, what `c` narrows when true holds in `B1`, and when false in `B2`. In `while c { B }`, what `c` narrows when true holds in `B`.
   - After an `if` statement: if one branch always leaves (it ends a path, §11.7, 8, 9), the other branch's narrowing holds from after the `if` to the end of the enclosing block. Without an `else`, that is what `c` narrows when false, if the `{ }` leaves. A `let x` in that same block is an error if `x` was declared there, and shadows it otherwise.
   - After a `@require(t, c)` statement (§13, Checks, rule 7): what `c` narrows when true holds from after it to the end of the enclosing block, as after `if not c { return }`, since a test doesn't go on from a `@require` that doesn't hold.
6. Representation: `?*T` and `?*mut T` are a pointer, the size of one, with `null` the address 0. A pointer is never null (§12), so no tag is needed, and the layout is C's nullable pointer, which is what lets one cross into C (§18). So are `?extern fn{C} -> R` (§12) and `?cstr` (§12), whose pointer is never null either. Every other `?T`, `??*T` included, holds a tag and its payload.
7. `e ifnull x`, for `e` of type `?T`, is `e`'s value if it has one, and otherwise `x`, which is evaluated only then. `x` is an expression, or a block that gives a value or leaves, as a branch of an `if` expression does (§11, If and match expressions): `f{} ifnull { return 1 }`. It is the expression `match e { some{ value } => { value } null => { x } }`, and its type is that match's: `T` when `x` converts to `T`, and `?T` when `x` is a `?T` (or `null`). An `x` that is an expression takes every handler after it, so `a ifnull b ifnull 0` tries `a`, then `b` (§11, Expressions, rule 7). It is an error if `e` isn't an optional; a narrowed `x` (rule 3) isn't one.

<!-- context:
use std::{arena, map, utf8}
struct Obj { name: ?utf8::String }
fn hex_digit { c: u8 } -> ?u32 {
    if c >= '0' and c <= '9' { return @as(u32, c - '0') }
    return null
}
fn print { s: utf8::String } {}
fn value { c: u8, o: ?Obj, s: utf8::String, m: map::Map(u32, u32, arena::Arena), key: u32 } -> ?u32 {
    let mut v: u32 = 0
    ...
    return v
}
fn main {} {}
-->
```ctx
let d = hex_digit{ c }            // ?u32
if d == null { return null }
v = v * 16 + d                    // d: u32

if o == null or o.name == null { return null }
print{ s = o.name }               // o: Obj, o.name: utf8::String

let n = utf8::parse_i64{ s } ifnull 0              // i64
let e = map::get{ m, key } ifnull { return null }   // leaves when the key is missing
```

### Is

<!-- context:
use std::{Fs, arena, fs, map}
union Ref { local{ var: u32 }, constant, variant, enumval }
union Cut { some{ to: usize }, slice{ to: usize }, none }
enum Kind: u8 { field, method }
fn keep { var: u32 } {}
fn take { r: Ref } {}
fn test { mut fs: Fs, path: []u8, mode: fs::Mode, r: ?Ref, c: Cut, m: map::Map(u32, Kind, arena::Arena), key: u32 } {
    ...
}
fn main {} {}
-->
```ctx
if r is local{ var } { keep{ var } }            // r: ?Ref, for a union Ref
if fs::remove{ &fs, path } is ok {}             // a !T: ok, err or errors
if fs::open{ &fs, path, mode } is fs::not_found | fs::is_directory {}
if r is constant | variant | enumval {}
if c is some{ to } | slice{ to } { _ = to }     // both bind `to`, of one type
if r is local { take{ r } }                     // r: Ref here
let found = map::get{ m, key } is field         // ?Kind for an enum Kind: null doesn't match
if not (r is local{ var }) { return }           // var is bound from here to the end of the block
keep{ var }
if r is local{ var == 0 } {}                    // compares the field: `(r is local{ var = H }) and H == 0`
```

1. `e is P` is a `bool`: true when `e` holds `P`'s variant. `P` is a pattern as in a match arm (§8, Match), its variant named alone, or several separated by `|`: then it is true for any of them, and each must bind the same names, each with the same type, as an arm's patterns do (§8, Match, rule 3). A binding is read-only: `&f` is an error.
2. `e` is a union, an enum, a `?T`, an integer (§8, Match on integers), a `!T` or an error. A pointer is an error.
3. On a `!T`, `P` is `ok`, `err` (each with its binding or not, `ok{ value = v }`) or errors, and on an error, errors. An error is named as in a match arm, with its path (`fs::not_found`), and binds its payload's fields. `P` can't list `ok` or `err` with errors. Each error listed must be one `e` can be, which is checked once the sets are inferred, as for a match (§8, Errors, rule 10), but unlike a match's they needn't be all of them. `e`'s error isn't passed up: it is tested, and dropped.
4. On a `?U` for a union or enum `U`, a pattern may name a variant of `U`, which null doesn't match. `null` and `some` still name the optional's own variants. `match` doesn't do this: it lists exactly its scrutinee's variants.
5. Its bindings are bound where the test is known true. `e is P` binds them when true, and `not`, `and` and `or` combine what conditions bind as they combine what they narrow (§8, Optional, rule 4). A name that would be bound twice, as in `a is x{ v } and b is y{ v }`, isn't bound, and neither is one that only one side of an `or` binds.
6. They are in scope where narrowing would hold (§8, Optional, rule 5): in `b` of `a and b`, in the first branch of `if c` and the body of `while c`, and after an `if` whose branch leaves when `c` is false, or a `@require` of `c` (§13, Checks, rule 7). After either, they are declared in the enclosing block: a later `let` of the same name in that block is an error.
7. `x is P`, for an `x` of type `?T` that can narrow (§8, Optional, rule 3), narrows `x` to `T` where it is known true, for a `P` that doesn't list `null`: `if r is local { take{ r } }`. A `P` that lists `null`, as `x is null` does, narrows `x` where the test is known false, as `x == null` does. This is the narrowing of §8, Optional, so it combines with `and`, `or` and `not` and holds where any narrowing would. A `let mut` local or a mutable field doesn't narrow, but its pattern's bindings still bind: `w.tlk is some{ value = t }` gives a `t` of type `T` either way. Alone in an `if`, that is `if let t = w.tlk` (§11, If let).
8. `is` binds at the level of `==` and doesn't chain with comparisons (§11, Expressions). `not e is P` is `not (e is P)`, and `a is x and b is y` needs no parentheses.
9. `is` is the operator only after an expression, and a name anywhere else: `let is = f{}`, `fn is{ a, b }` and a field `is` are allowed, and `u is is` tests for a variant `is`. After an expression on its line it is always the operator, since no name can follow an expression there. At the start of a line it is the operator when a pattern follows it on that line (a name, `null`, or an integer literal, with a `-` or not), as a test that goes on from the line before does (§11, rule 3); before anything else it is a name that begins a statement, as `is = 1`, `is{ ... }` and `is.x = 1` do.
10. A test's pattern may compare a field instead of binding it: `e is v{ f == x }` is true when `e` holds `v` and its field `f` equals `x` by `==` (§11, Expressions). It is `(e is v{ f = H }) and H == x`, for a local `H` that no name can spell, so `x` is evaluated only when `e` holds `v`, and several comparisons go in the order written, each only if those before it held. `x` is an operand of `==`, an expression of the level of `|` and tighter: `at == n + 1`, `text == "id"`, `code == http::NOT_FOUND`. Other fields may be bound beside it, `t is key{ text == "id", escaped }`, and an error's fields are compared as a variant's, `r is json::no_value{ at == 1 }`. A compared field isn't bound, so `&f == x` is an error, as is a comparison in a test of several patterns (`a{ f == 1 } | b`): test each with its own `is`. A match arm's pattern can't compare (`==` there is an error): it takes its whole variant, and an arm that compared wouldn't cover it, so bind the field there and compare it after.

### Errors

<!-- context:
fn report { e: error } {}
fn main {} {
    _ = sum{ a = "1", b = "2" }
}
-->
```ctx
namespace parse {
    error empty
    error bad_digit{ at: usize }                 // an error with a payload
}

fn number { s: []u8 } -> !u64 {                  // a u64, or one of the errors its body returns
    if s.len == 0 { return parse::empty }
    let mut n: u64 = 0
    for c at i in s {
        if c < '0' or c > '9' { return parse::bad_digit{ at = i } }
        n = n * 10 + @as(u64, c - '0')
    }
    return n
}

fn pair { a: []u8, b: []u8 } -> !u64 {
    let x = try number{ s = a }                  // number's error is returned: pair's set gains number's
    let y = number{ s = b } iferr 0              // or a default
    return x + y
}

fn sum { a: []u8, b: []u8 } -> usize {
    match pair{ a, b } {
        ok{ value }  => { return @as(usize, value) }
        err{ error } => {
            report{ e = error }                  // code every error shares, once
            match error {                        // then by kind, exhaustive over pair's set
                parse::empty        => { return 0 }
                parse::bad_digit{ at } => { return at }
            }
        }
    }
}
```

1. `error name` or `error name{ field: T, ... }`, at the top level or in a namespace, declares an error: a value, named as a function is (`parse::empty`, or `empty` inside `parse`). `name` is the error, and an error with a payload is `name{ field = e, ... }`, every field supplied once, as in a literal (§7). An error has no generic parameters and can't be named `ok` or `err`.
2. A payload holds any type but a `!T` or an error, pointers and views included: `error missing{ name: cstr }`. An error is passed up past frames that end, so the escape check (§14) treats it as it does any value: returning an error derived from a local, or passing one up with `try`, is an error. Whether a function's error type holds a pointer depends on its set (rule 5), so those errors are checked once the sets are inferred.
3. An error value has an **error type**: a set of errors. `error` is the type of any error, and every error type converts to it. A set is written `error(A, B, ...)`, of errors and other sets (rule 14), and may be open (rule 15); `error()` is the empty set, of a result that never fails, as the put of a sink that records failure itself (§13, Formatting, rule 1); the others come from a function's result (rule 5) or from one error alone.
4. `!T` is a T or an error. `!` alone is `!T` without a value: a function returning it returns nothing or fails. In such a function, `return` without a value and reaching the end of the body return its `ok`.
5. A function's result `!T` fails with its **error set**, inferred: the errors its body returns, plus the sets of the calls whose errors it returns or passes up with `try`, repeated through recursion until no set grows. ctxc compiles the whole program, so every direct call has a body to infer from. `!T` written anywhere else, as a function type's result, a field or a local's type, may hold any error. A function, or a function type, may declare its set instead (rule 14).
6. A T converts implicitly to `!T`, as its value (§11, Widening). An error, or a `!U` whose `U` narrows to `T` (§11, Widening, rule 2) or is `T`, converts to an error type, or a `!T`, that holds its errors: the result of the function being checked, whose set gains them, or any error. A set never takes another function's errors: `r = g{}` for a local `r` of `f{}`'s type is an error.
7. `try e`, for `e` of type `!T` in a function that returns `!U`: `e`'s value, or, if `e` is an error, `return e` (deferred bodies run first). The function's set gains `e`'s errors. It is a prefix operator, at the level of `not`, and its operand ends at the `}` of its first call: `try f{}.x` is `(try f{}).x`, the field of `f{}`'s value, and `try a.b{ ... }` tries the call of `a.b`. An operand without a call is the whole postfix expression, as `try r.x` is for a field `x` that is a `!T`; for a `!T` that a call's result holds, write `try (f{}.x)`, which the error says where `f{}` isn't a `!T`. `try` is an error in a `defer`, and as a statement its operand must be a call. `try! e` is `e`'s value, or, if `e` is an error, a panic, as `@panic` (§13), at the `try!` whose reason names the error without its payload: for an error the function can't handle, such as running out of memory where that is fatal. It needs no `!U` result, adds nothing to the function's set, and is allowed in a `defer`; as a statement its operand must be a call, as with `try`.
8. `e iferr x`, for `e` of type `!T`, is `e`'s value if it isn't an error, and otherwise `x`, as `ifnull` is for `?T` (§8, Optional, rule 7): `x` is an expression, or a block that gives a value or leaves. `e iferr err{ error } { ... }` binds the error in the block, as `let ... else` does. For a bare `!` it has no value, and is a statement: `close{ &fs, file } iferr { return 1 }`. A discard's `x` may give no value, whatever `T` is (§11, rule 6): `_ = f{} iferr { log{} }`. A handler after a block's `}` takes the whole expression before it, so a `!?T` is taken apart in one expression, its error first: `let v = f{} iferr { return } ifnull { return }` (§11, Expressions, rule 7).
9. A `match` on a `!T` has the arms `ok{ value }` (`ok` for a bare `!`) and `err{ error }`, where `error` has the `!T`'s error type. `let ok{ value } = e else { ... }` takes one apart (§11, Let-else). The arms may instead list errors next to `ok`: then `ok` must be listed, and a last `err{ error }`, or `else`, takes the errors not listed. A `match` on an error lists errors, with `else` for the rest. An arm doesn't mix `ok` or `err` with errors.
10. A listed error must be one the value can be, and without `else` or `err` every one it can be must be listed: adding an error to a function breaks the matches that listed all of its errors. With `else` or `err`, at least one must be left for it. These are checked once the sets are inferred. A set whose errors aren't all known where the match is written needs `else` or `err`, even when the match lists every error the set names, and that arm is never unreachable. Those sets are: `error`, and a function type's `!T` that declares no set, which may be any error of the program (rule 12); an open set, or a set one joined (rule 15); and, in a generic function, its set parameter `E`, or a set that names it (§9, rule 5).
11. An error type or a `!T` isn't a C type (§18) and can't be held by a const (§14). Neither has a zero value. `match` doesn't go through a pointer to one.
12. A function whose result's set is inferred, or declared, is a value of a function type whose `!T`, of the same `T`, may be any error (§5), or fails with a declared set that holds its errors (rule 14): its error is widened into that set's numbering. A bind of it (§4), and a generic one's instance, convert the same way. A value called through that type fails with its set: any error, so a match on its result needs `else` or `err` (rule 10) and lists the function's errors to get them back with their payloads, or the declared set. Any error takes every set, so that conversion is allowed while the sets are still inferred, in a function that converts itself included; one into a declared set is checked once they are. A call through the value is a call (§14, Escape check): its error may hold what the arguments its type's contract names are derived from, what a `mut` field's place holds, or the place itself where the contract says `&`, if any error of the program has a payload that holds a pointer. No written type names a function's inferred set: a local inferred from the function (`let g = f`) has it, as `f{}`'s result does, and takes no other function's (rule 6). Neither changes for an `extern fn`, which can't return a `!T` (§18), nor for consts, which hold no function value (§14).
13. Representation: `!T` is a tagged union of `ok{ value: T }` and `err{ error: E }`. An error type is a tagged union of its set's errors, in the order they are declared in the program, sized for the largest payload; passing an error into a larger set renumbers it. Two error types with the same errors, both open or both not, are the same type. A function value widened by §5 is a thunk the compiler writes, which calls the function and renumbers its error, copying the payload; so is one that takes a field read-only where its type has it `mut` (§5), whose thunk reads the field through its pointer, and one value that needs both gets one thunk: for a named function, or a bind of one, it calls the function directly and is no more a record than the function or the bind was; any other value it holds in a record of its own, made when the value converts. A function whose set is already every error needs no renumbering, and so no thunk unless a field it takes read-only is `mut` in the type.
14. `E!T`, or `E!` without a value, is a `!T` whose errors are set E's: `error(A, B, ...)`, whose errors are those of each of A, B, ..., each an error, a set or a generic set parameter (§9, rule 5); an alias of one (`type ParseError = error(empty, bad_digit)`); one error alone (`parse::empty!u64`); or `error`, any error. A function's result written so **declares** its set: its body may fail only with E's errors, which is checked once the sets are inferred, and every caller sees E, whatever the body returns, so a match on its result lists E's errors (rule 10). E may hold errors the body never returns: a declared set is what the function may fail with, a contract that holds however its body changes, and that several functions can share, as std's platform layers do (§17). A declared set converts to a larger one or to any error, as an inferred one does, and an inferred one joins a declared one only if each of its errors is in it. A function type may declare one too, `fn{ ... } -> E!T`: a function value converts to it if its errors are in E (an inferred set's checked once it is), its error renumbered as rule 12's are, and a call through it fails with E.
15. `error(A, B, ..)`, with `..` last, is an **open** set: it may gain errors, as one whose errors come from the platform does (§17), so a match on one, or on a set it joined, needs `else` or `err` (rule 10). A set that holds an open one, `error(Open, c)`, is open, and so is a function's inferred set once an open set joins it: through `try`, a return or a writer (§13, Formatting). An open set joins only an open set, or any error: a closed set promises its errors are all there are, which an open one can't.

## 9. Generics

1. Generic parameters are types, listed in `( )` directly after a declaration's name.
2. `( )` after a name or `::` path, on the same line, is generic application: `list::new(i32)` and `list::new (i32)` mean the same. Everywhere else, `( )` groups an expression. This is unambiguous because calls use `{ }` and nothing else can follow a name with `(`. Builtins are the exception (§13).
3. At a call, struct literal or union construction, explicit arguments bind parameters left to right. The remaining parameters are inferred from the supplied fields or the expected type. A parameter that can't be inferred is an error.
4. In a literal, a generic struct or union may be named without arguments (`Slice{ ... }`), and then every parameter is inferred.
5. A function's parameter may be an **error set** instead, `E: error`: its argument is a set (§8, Errors), given (`retry(u64, net::Error)`) or inferred, as from a function value's `E!T` result. `E!T` in its signature then fails with the argument's errors, so a function that forwards a callback's `!T` gives its callers the callback's own set: `fn retry(T, E: error) { f: &fn{} -> E!T, times: u32 } -> E!T`. Its body may pass E's errors up only into E, into a set that names E (below), or into any error; a set it infers itself, which serves every instance, then may be any error. E holds no error of its own, and a match on one needs `else` or `err` (§8, Errors, rule 10).
   A set may name E beside other errors and sets, `error(E, task::cancelled)`, wherever a set is written: a result, a function type's, an alias's, or an api.ctx's (§10, Modules, rule 5). Each instance's set is the argument's errors and the named ones, open if the argument is, so `fn run_checked(T, E: error) { run: &fn{} -> E!T } -> error(E, task::cancelled)!T` gives its callers their callback's set and `task::cancelled`, which they match without `else` where the callback's set is closed. In the function E's errors aren't known: a match on the set needs `else` or `err` (§8, Errors, rule 10), and lists only the errors it names. E's errors join it, by `try`, a return or a function value of E's set, and so do the errors it names; it joins any error, a set that names E and holds its other errors, or the function's own inferred set, never E itself, nor a set without E. An open set joins it only if it is open by itself, with `..` or another open set in it, for E's argument may be closed. E isn't inferred from a set that names it, which an expected set could split more than one way: from a function value's `E!T`, or given.
6. A function's body may compare, hash and order values of its parameters' types (and compare and hash values of types with one in them, as two `[]T`s): `==` and `!=` (§11, Expressions, rule 5), `@hash` (§13, Hashing), and `<`, `<=`, `>` and `>=` (§11, Expressions, rule 1). It may apply the atomics to them too (§13, Atomics, rule 1), the type of each use then being one the atomic takes. Each one it uses is then required of the type every use of the function gives that parameter, also where the use is in another generic function and gives one of its own parameters. Nothing is written for it in the signature: the error is where the function is named, and says which function needs what, and which part of the type lacks it. Arithmetic and `@as` don't apply to a value of a parameter's type.

## 10. Namespaces

```text
namespace name { declarations }
name::item
```

1. A namespace holds only top-level declaration kinds (§1). Namespaces may nest.
2. Inside a namespace, its own items are referenced unqualified.
3. `::` resolves namespace members and union and enum variants. `.` resolves struct fields.
4. Two `namespace` declarations of one name in one scope, in one file or in several, declare one namespace: each adds its declarations to it, and inside either, the other's items are referenced unqualified. A name still can't be declared twice in it, from one file or two. A namespace nested in one of them joins the one of its name nested in the other, as `gff::inner` does below.

<!-- context:
namespace gff {
    struct Gff { size: usize }
    error truncated
}
fn main {} {}
-->
```ctx
// gff/read.ctx
namespace gff {
    fn read { bytes: []u8 } -> !Gff {
        try check{ bytes }
        return Gff{ size = bytes.len }
    }
    namespace inner { fn base {} -> i64 { return 1 } }
}

// gff/write.ctx
namespace gff {
    fn check { bytes: []u8 } -> ! {             // gff::check, which read calls unqualified
        if bytes.len < 4 { return truncated }
    }
    namespace inner { fn more {} -> i64 { return base{} + 1 } }
}
```

### Name lookup

1. Names are in one of two kinds:
   - **paths:** namespaces, structs, unions, enums, type aliases
   - **values:** locals, context fields, functions, consts
2. A name is looked up only among names of the kind its position requires:
   - the name before `::` is a path
   - a name in a type is a path
   - a name in an expression is a value
3. Lookup goes from the innermost scope outward: block locals, then context fields, then enclosing namespaces, then the file's `use`s (`use`, below), then top level. The first match of the required kind wins.
4. A path and a value may share a name in the same scope. Two paths or two values may not, except two namespaces, which are one (§10, rule 4).
5. A value in an inner scope shadows a value of the same name in an outer scope.
6. In a call or literal `f{ ... }`, a local or context field `f` that doesn't hold a function doesn't hide an outer name: lookup goes on outward for a function value, then for a path. `let binders = binders{}` calls the function `binders`. If nothing else matches, the local is the callee, and the call is an error.
7. A declaration a module hides from the code doing the lookup isn't a match (Modules, rule 2): lookup goes on to one it sees. If it sees none, naming the hidden one is an error (Modules, rule 11).
8. **The compiler's types are reserved.** No declaration takes the name of a type the compiler declares: `i8` to `i64`, `u8` to `u64`, `f32`, `f64`, `usize`, `bool`, `strlit`, `intlit`, `floatlit`, `cstr` and `error`. This covers every path kind, namespaces included, at any depth, a generic parameter and the name a `use` gives a path too: ``namespace cstr: cstr is the compiler's type, so a declaration can't take its name; rename it``. A value (a fn, const, local or field) still may, since paths and values are looked up apart (rule 2). A reserved declaration is reported once, and named nowhere, so that nothing finds it in place of the compiler's type.
9. **The compiler's attributes are reserved for structs.** No struct takes the name of an attribute the compiler declares (§18, Attributes, rule 4): ``struct comptime: comptime is the compiler's attribute, so a struct can't take its name; rename it``. An attribute names a struct, so the lookup of `#name` passes over every other kind: std's namespace `test`, a namespace `comptime`, an `error write` and an `enum setting` are legal, and leave the attributes alone. With rule 8, the compiler's names mean the same in every file: adding a type or an attribute to the compiler breaks a program that already uses the name, as adding a keyword does, with an error at that program's declaration, never a change of meaning.

### std's namespace

1. Every file of std (§17) declares its declarations inside `namespace std { ... }`. Its namespaces are `std::math`, `std::io`, `std::alloc` and the rest, and its top-level declarations are `std::Io`, `std::Fs`, `std::Mem`, `std::Args` and the other capabilities. A program names them as it names any namespace's, by path or through a `use` (below): `std::math::sqrtf` is named exactly as `png::decode` is. std has no scope of its own: its declarations are in the program's top level, under `std`, and no rule of the language is std's alone.
2. Inside std, its namespaces reach each other unqualified, as any namespace's items do (rule 2): `capability Io { ..io::State }`.
3. Only std's files declare a namespace `std`. Any other `namespace std`, at the top level or nested, is an error, so `std::` always names std: a nested one would otherwise be found first by lookup inside its parent.
4. Outside std, a file names std's declarations by their paths or through its `use`s: `Io` alone in a file without `use std::Io` is unknown, as a name nothing declares is, and the error says what std's is and has the `use` as its fix (§21).

### `use`

```text
use PATH
use PATH as NAME
use PATH::{ENTRY, ...}
```

<!-- context:
...
fn main { mut io: Io } {
    let l = libm::floorf{ x = sqrtf{ x = 2.0 } }
    io::println_f32{ &io, n = l }
}
-->
```ctx
use std::{Io, io}                 // a path and a namespace: `Io`, `io::println`
use std::math::sqrtf              // a value: `sqrtf{ x }`
use std::math as libm             // renamed: `libm::floorf`
```

1. `use PATH` gives its file the last name of PATH for what PATH names; `use PATH as NAME` gives it NAME. PATH is a full path from the top level, `std::math` or `png::Image`, so it doesn't depend on where the `use` is.
2. A `use` applies to its own file only. Namespaces join across files (rule 4), so a `use` that applied to a namespace would reach files that never wrote it; per file, the top of a file says where every short name in it comes from. In lookup, a file's `use`s are a scope between its enclosing namespaces and the top level (Name lookup, rule 3).
3. `use`s come first in a file, before any declaration, at the top level: never inside a namespace or a fn.
4. A `use` declares nothing. Another file doesn't see it, and a `use` in an `api.ctx` doesn't add to the module's api (Modules).
5. PATH may name a namespace, a struct, union, enum, type alias, capability or error (paths), or a fn or const (values). Where PATH names both a path and a value (Name lookup, rule 4), the `use` gives both. A variant isn't a `use`'s target: its type is, `use std::io::Stream`, and the variant is `Stream::err`.
6. PATH must be visible from the file: a name a module hides is an error to `use` from outside it, as it is to name (Modules, rule 11).
7. No glob: `use std::math::*` is an error. A glob would take in every name the namespace gains later, which is the hiding `use` removes.
8. A group, `use PATH::{A, B::C, D as E}`, is one `use` of each of its entries under PATH, on one line: `use std::{Io, io}` is `use std::Io` and `use std::io`. An entry is a path below PATH, with or without `as`; a group holds no group, and isn't empty. Each entry is checked as its own `use` (rules 9 and 11), and `ctxc check --fix` removes an unused entry from its group. Capabilities and their namespaces share a name but for case (`Io` and `io`, `Fs` and `fs`, `Test` and `test`), and a file often wants both: a group keeps that to one line.
9. A `use`'s name may not be the name of another `use` of its file, or of a declaration of the same kind (path or value) at the top level or in any namespace the file declares into. The error names both and gives `as` another name to choose: ``use std::math gives the name math, which namespace math (math.ctx:3:11) has; rename it: use std::math as std_math``.
10. Nothing hides anything: a short name means one thing in a file, and it is the one its `use` says. Locals and context fields still shadow as they do (Name lookup, rule 5): they are values in an inner scope, not names a file brings in.
11. A `use` that nothing in its file names is an error, as an unused import is in Go: a file's `use`s are then exactly what it depends on. It is reported once its file has no other error, and `ctxc check --fix` removes it.
12. `use`, not `import`: what a program contains is its `build.ctx`'s to say (§19, `add_sources`), and a `use` brings no code in. It only gives a name the program has a short spelling in one file.

### Modules

A folder that holds a file named `api.ctx` is a **module**: code outside it names only what that file declares. Every name is public until a module hides it, so a helper one file has is there for others to call; a module draws a boundary where a contract is wanted. ctxc compiles the whole program at once, so `api.ctx` exists only as the contract, which the compiler checks both ways, as OCaml checks a `.mli`.

<!-- context:
// file: gff/read.ctx
use std::slice
namespace gff {
    struct Gff { header: Header, fields: []Field }
    struct Header { count: u32 }
    fn read { bytes: []u8 } -> error(bad_magic, truncated)!Gff {
        let header = try parse_header{ bytes }
        return Gff{ header, fields = slice::empty(Field){} }
    }
    fn field { g: *Gff, label: []u8 } -> ?Field { return null }
    fn parse_header { bytes: []u8 } -> !Header {
        if bytes.len < 4 { return truncated{ at = bytes.len } }
        if bytes[0] != 'G' { return bad_magic }
        return Header{ count = 0 }
    }
}
// file: gff/main.ctx
fn main {} {}
// file: gff/api.ctx
...
-->
```ctx
// lib/formats/gff/api.ctx: this folder is a module
namespace gff {
    type Gff                                         // opaque: held and passed, never looked into
    struct Field { label: []u8, kind: Kind }
    enum Kind: u8 { byte, word, dword, string }

    error bad_magic
    error truncated{ at: usize }

    fn read { bytes: []u8 } -> error(bad_magic, truncated)!Gff
    fn field { g: *Gff, label: []u8 } -> ?Field
}
```

`read.ctx` beside it defines `struct Gff`, `read` and `field` with those signatures, and `parse_header`, which isn't in the api: only the module's files call it.

1. A folder that holds a file named `api.ctx` is a module, wherever it is on disk. Its **inside** is every source file in the folder and in its subfolders, at any depth; everything else is **outside**, sibling and parent folders included. A file's place on disk decides which modules it is inside, not the build that adds it (§19, rule 5), and a module whose `api.ctx` isn't one of the program's files is an error at the first of its files that is. A file a build program generates is in its executable's root (§19, rule 13). A program of one file (`ctxc run file.ctx`) is in no module.
2. Code inside a module sees every declaration in it. Code outside sees only what its `api.ctx` declares, and what that file re-exports of the modules nested in it (Re-exports). A module nested in another is inside it: what its api declares is visible inside its parent module, or everywhere if it is in none. Namespaces are never hidden, only what they hold.
3. `api.ctx` is ctxlang: namespace blocks and declarations, and the one file where a fn has no body and a type may have no `= T`. No keyword marks it: its name does. A declaration that is complete without a body is declared in `api.ctx` alone, and the inside uses it: an `error`, an `enum`, a `struct` with its fields, a `union`, a `const`, a `type` alias, an `extern fn`, and a `capability` with function fields only. Three have a second half in the module's files, with the same name in the same namespace:
   - `fn name(G) { ... } -> R` without a body declares a fn that the inside defines with exactly that signature: its generic parameters, its context fields in their order with their `mut`, and its result. The definition may write `!T` where the api writes `E!T`, if the errors its body fails with are E's.
   - `type Name(G)` without `= T` declares an **opaque** type that the inside defines as a struct, a union or an enum. Outside, it is held, copied, passed, returned, compared with `==` and given its zero value (§11, Initialization), but not made with a literal or `@as`, and its fields and variants aren't named, matched on or tested with `is`. ctxc compiles the whole program, so its size is known, and it is passed by value as any type is. A shared type (§15, Tasks, rule 13) is declared only so, `#shared type Name(G)`, with its attribute, and outside it is none of held whole, copied, returned, compared or zeroed (§15, Tasks, rule 14).
   - `capability Name`, or one with its function fields alone, declares a capability whose `static` and `extern` fields (§15, rules 12 and 13) the inside adds, in a declaration of the capability that repeats every field the api's has.

   Each half without the other is an error, and so is a definition that doesn't match: its error says how. A fn in `api.ctx` with a body is one error, and the rest is checked as if it had none; one without a body, or `type Name`, anywhere else is one error.
4. **Nothing leaks through a signature.** A type or an error that a declaration in `api.ctx` names, in a fn's signature, a struct's fields, a union's payloads, an alias or a set, is in the api too, in full or opaque: an error names each one that isn't.
5. **A fn in `api.ctx` says which errors it fails with.** Its result is `E!T` (§8, Errors, rule 14), never `!T`, so every caller reads what it fails with, and the inside can't add an error without changing the contract. Inside the module, results are inferred as before. A body whose errors an open set joined has an open set (§8, Errors, rule 15), and so does its contract, which names the set that made it so: a fn that reads a file says `error(fs::Error, bad_magic)!Gff`, and a caller's match on its errors has an `else`. A contract matches its body when both are open or both closed, with the same errors. The error writes the set the body is inferred to fail with, in the fewest names: each set alias the module sees whose errors are all in it, std's or the api's own (`type ReadError = error(fs::Error, bad_magic)`), stands for them, and one alias that is the whole set is written alone, `ReadError!Gff`; `ctxc check --fix` writes it. A writer of a program's own type is generic over its put's set, `E!` (§13, Formatting, rule 9), which says its errors.
6. A half carries the attribute that tells callers how it is used, `#comptime` on a fn and `#shared` on an opaque type (§15, Tasks, rule 13), and its definition has the same; the definition has the rest. No `#test` fn is in `api.ctx`. A fn half's access modes, `alone` after a field's type (§15, Tasks, rule 16), are part of its signature, which its definition matches.
7. A `#test` fn sees what any code in its file sees (§20). One inside the module, in a subfolder kept for tests included, tests it as a white box; one outside tests it through its api. A test that needs a hidden name shows that the name is part of the contract, and goes in `api.ctx`, or is a module of its own nested inside, with an api the tests use.
8. **A module's state is in a capability whose statics only it reaches.** A static or a C variable is reached, and a capability with fields is made with a literal, only in the capability's home, the functions declared directly in its namespace and inside the module that declares it (§15, rule 6), so another module that adds to the namespace doesn't reach it. The api declares the capability without its statics, and the inside with them; a capability whose fields are statics alone is one without fields (§15, rule 1), which `main` receives and passes down as it passes an `Io`.
9. **A hidden name is in its module's scope, not its namespace's.** Two declarations of a name clash only where both are visible: a hidden `gff::put_row` in one module and a hidden `gff::put_row` in another are two functions, and code inside either sees its own. One that clashes with a declaration visible where it is declared is an error, as two declarations of a name are (§10, rule 4).
10. Namespaces and folders are separate. A module may declare several namespaces in `api.ctx`, and several modules may add to one namespace. `ctxc where` says which module and file declare a name (§19, rule 10).
11. Naming what a module hides is an error that names the boundary: ``gff::parse_header` is inside module `lib/formats/gff`, whose api.ctx doesn't declare it``.
12. Privacy is of names, not values. A function value the inside hands out (§5) is called by whoever holds it.
13. **A fn in `api.ctx` says what it keeps**: its contract, `from` after its result and `into` after a field's type (§14, Escape check, rules 5 and 6), where nothing written says it keeps nothing. It is held to exactly what its body keeps, so a caller can go by it, and the inside can't keep more without changing the contract; its definition writes none.

<!-- context:
// file: build.ctx
use build::Build
fn build { mut b: Build } {
    let exe = build::exe{ &b, name = "tool", root = "." }
    build::add_sources{ &b, exe, dir = "gff" }
}
// file: gff/api.ctx
namespace gff {
    type Gff
    error bad_magic
    fn read { bytes: []u8 } -> error(bad_magic)!Gff
}
// file: gff/read.ctx
namespace gff {
    struct Gff { size: usize }
    fn read { bytes: []u8 } -> error(bad_magic)!Gff {
        if bytes.len == 0 { return bad_magic }
        return Gff{ size = bytes.len }
    }
    fn parse_header { bytes: []u8 } -> usize { return bytes.len }
}
// file: main.ctx
...
-->
```ctx
fn main {} -> i32 {
    let g = gff::read{ bytes = "GFF" } iferr { return 1 }
    let n = g.size                                   // error: gff::Gff is opaque outside module ...
    return @as(i32, gff::parse_header{ bytes = "x" }) // error: `gff::parse_header` is inside module ...
}
```

### Re-exports

A re-export makes a name that a nested module's api declares visible past its parent's boundary. It never makes a new name: `gff::read` is `gff::read` at every level, so a name always means one thing.

```text
lib/formats/
    api.ctx              // formats is a module, for internals gff and tpc share
    shared.ctx           // inside formats: gff and tpc see it, nothing outside does
    gff/
        api.ctx
    tpc/
        api.ctx
```

1. **Restating** a declaration re-exports it. A declaration in `api.ctx` whose name a nested module's api makes visible inside this module is that declaration, not a new one. A shared type's restatement keeps `#shared` (§15, Tasks, rule 13). A restatement may hide a type's inside, never change a declaration: a struct, union or enum the nested api declares in full may be restated as an opaque `type Gff`, which is then opaque past this boundary and in full inside it; any other restatement matches exactly. So a name means one thing, with one type, at every level it reaches, and the outer api has the whole contract, signatures and all, in one file. A restatement can't show some of a struct's fields (code outside couldn't make one, since a literal supplies every field), hide some of an enum's or a union's variants (code outside would hold values it can't name), widen or narrow a fn's errors, or change anything else of a signature: each would give one name two meanings.
2. **`expose "path"`** re-exports all of a nested module's api, as that api declares it. The path is a string, relative to the folder of this `api.ctx`, so that a folder no ctxlang name can name (`2da`) is reached too. It names a module whose folder is in this one, directly or through folders that aren't modules.
3. **One boundary at a time.** An `api.ctx` re-exports only what code inside its module sees: a nested module's api, with what that api re-exports in turn. A name in `formats/gff/chunks/` crosses `formats` only if `gff/api.ctx` re-exports it first.
4. A module is either restated from or exposed, not both.
5. The leak rule (Modules, rule 4) holds for restatements.
6. A folder without an `api.ctx` is no boundary: modules nested in a folder that is only a folder are visible to everyone through their own apis.

There is no list of names (`export gff::{ read, Gff }`), which would show names without their signatures and couldn't narrow a type; no renaming, which gives one function two names to learn and search for; no way for a nested module to make itself visible past its parent, whose surface is its own to decide; and no `expose` with exceptions, since restating exposes part of a module. The word is `expose`, not `export`: `export` brings TypeScript's forms with it (`export fn`, `export { a as b }`), each an error here, and in a language this close to C it means making a symbol visible to the linker, which `#c_export` does.

<!-- context:
// file: formats/build.ctx
use build::Build
fn build { mut b: Build } {
    let exe = build::exe{ &b, name = "viewer", root = "." }
    build::add_sources{ &b, exe, dir = "gff" }
    build::add_sources{ &b, exe, dir = "tpc" }
}
// file: formats/shared.ctx
namespace shared { fn twice { n: usize } -> usize { return n * 2 } }
// file: formats/gff/api.ctx
namespace gff {
    struct Gff { size: usize }
    error bad_magic
    fn read { bytes: []u8 } -> error(bad_magic)!Gff
}
// file: formats/gff/read.ctx
namespace gff {
    fn read { bytes: []u8 } -> error(bad_magic)!Gff {
        if bytes.len == 0 { return bad_magic }
        return Gff{ size = shared::twice{ n = bytes.len } }
    }
}
// file: formats/tpc/api.ctx
namespace tpc { fn decode { n: u32 } -> u32 }
// file: formats/tpc/decode.ctx
namespace tpc { fn decode { n: u32 } -> u32 { return n + 1 } }
// file: formats/main.ctx
fn main {} -> i32 {
    let g = gff::read{ bytes = "abc" } iferr { return 1 }
    return @as(i32, tpc::decode{ n = 1 })
}
// file: formats/api.ctx
...
-->
```ctx
// lib/formats/api.ctx
namespace gff {
    type Gff                                     // narrowed: opaque past this boundary
    error bad_magic
    fn read { bytes: []u8 } -> error(bad_magic)!Gff
}
expose "tpc"
```

## 11. Statements and control flow

```text
let x = e      let mut x = e      let x: T = e      let x: T      let mut x: T
let variant{ f, g = y } = e else { }
x = e
_ = e
if e { } else if e { } else { }
while e { }
for i in lo..hi { }      for x in e { }      for &x in e { }      for x at i in e { }
label: while e { }       label: for x in e { }
break      break label
continue   continue label
match e { ... }
return e
return
defer f{ ... }      defer x = e      defer if e { }      defer { }
f{ ... }
{ ... }
```

1. Conditions and match scrutinees need no parentheses: the block's `{` ends them. Parentheses are allowed, as around any expression.
2. `{` after `else` or `=>` begins a block. In a condition or scrutinee, outside any brackets, a `{` after an expression begins a call or literal only if the expression goes on after its matching `}`: with a token on the same line that isn't `else`, `;`, `,`, `}`, `)` or `]`, or on the next line as rule 3 has it. Otherwise it begins the block: in `if ok{ r } { }` the first `{` is a call and the second the block, and in `if done { }` the `{` is the block. Everywhere else, `{` after an expression begins a call or literal. In a let-else, `{` after the `else`'s variant holds its pattern if another `{` follows its `}`, and is the block otherwise.
3. Statements are separated by newlines or `;`. An expression goes on to the next line where that line starts with a token that continues an expression and begins none: a binary operator other than `-` and `&`, `and`, `or`, `is`, a handler (`ifnull`, `iferr`, `ifoverflow`), or the `.` of a field or a `.*`. That is so in a condition, a `let`'s or an assignment's value, an argument and a `return`'s value alike, and after a call's `}` as after anything else:

   <!-- context:
   use std::slice
   struct World { open: bool }
   namespace door { fn open { w: World, d: u32 } -> bool { return w.open and d > 0 } }
   namespace inventory { fn has { w: World, key: u32 } -> bool { return key > 1 } }
   fn price { item: u32 } -> i64 { return 3 }
   fn decide { w: World, d: u32, key: ?u32, item: u32, count: i64, a: []u8, b: []u8 } -> bool {
       ...
   }
   fn main {} {}
   -->
   ```ctx
   if door::open{ w, d }
      or key != null and inventory::has{ w, key } { return true }
   let total = price{ item }
       * count
   return a.len == b.len
       and slice::eq_bytes{ a, b }
   ```

   `-` and `&` begin an expression too (`-1`, `&x`). A line that starts with one goes on with the expression before it, as the binary operator (`a`, then `- b`, is `a - b`), but for one place: after a `}` in a condition, which may have ended the condition's block, it begins a statement, as it did before lines continued: `if c { f{} }` with `-1` on the next line is an `if` and its block's value. There the `{` begins the block (rule 2), and if the condition was meant to go on, the error is at that line's `-`: ``a condition can't go on with a line that starts with `-`, which may begin a statement: end the line before with the `-`, or put the condition in parentheses``. It is the error where the line isn't a statement or the braces aren't a block of statements, and also where both readings parse, the braces as a call's items and the line ending in braces that could be the block (`if f{ n }`, then `- 1 > 0 { i = 1 }`), which only the types would tell apart: a value of its own there goes in parentheses, `(-g{ n })`. Braces that hold a match's arms are never a call's, so an operator on the line after a `match` expression applies to its value. A postfix `{`, `[` or `(` must be on the same line as the expression before it, and a `return`'s value begins on its line.
4. Every block is a scope. A `let` is visible from its declaration to the end of its block. A block may stand as a statement of its own, `{ ... }`: a scope whose locals end, and whose deferred bodies run (§11, Defer), at its `}`. It gives no value, so a branch can't end in one for its value. Its `{` begins the statement: a `{` on an expression's line is that expression's call or literal (rule 3).
5. In `x = e`, `x` must be a mutable place.
6. An expression statement must be a call or a builtin call that returns nothing, `try` of such a call, or `iferr` on a bare `!` (§8, Errors). A call that returns a value is an error as a statement, a `!T` or `!` included: use the value, or discard it explicitly with `_ = e`. `_ = e` evaluates any expression `e` that has a value, and drops it; `_` is not a name and can't be declared. In `_ = e ifnull x` and `_ = e iferr x`, `x` may also give no value, since the value is dropped either way: a block that ends without one, a trailing `if` or `match` among them, or a call that returns nothing. It runs for its effects (`_ = f{} iferr { log{} }`), and the `ifnull` or `iferr` then has no value, as one on a bare `!` has none. An `x` that is itself an `ifnull` or `iferr` may end so too. So `_ = f{} iferr { ... }` is right whatever `f` returns. The exception is the last statement of a branch of an `if` or `match` expression, which gives the branch its value (below).
7. `return` without a value is only allowed in a function with no `-> R`. In a function with `-> R`, every path must end in `return e` or `@panic()`. In a function with no `-> R`, or whose result is a bare `!` (§8, Errors, rule 4), `return e` may also take an `e` without a value: a call that returns nothing, `try` of one that returns a bare `!`, or an `iferr` on one. It is `e`, then `return`: `return try close{ &fs, file }`.
8. `break` leaves the innermost enclosing loop, a `while` or a `for`. `continue` skips the rest of its body and goes to its next condition check, or to a `for`'s next element or number. Both are errors outside a loop, and both end a path.
9. `while true` without a `break` that leaves it ends a path, like `return`.
10. Labels: `name:` before a `while` or a `for`, on the same line or the line above, labels it. Only a loop can be labeled. `break name` and `continue name` act on the enclosing loop labeled `name` instead of the innermost one, leaving any loops in between. It is an error if no enclosing loop has that label, or if a loop is labeled with a name an enclosing loop already uses. A jump in a `defer` body sees only the loops inside that body (§11, Defer). Deferred bodies run for every block the jump leaves, innermost first.

<!-- context:
fn find { grid: [3][3]i32, want: i32 } -> usize {
    let n: usize = 3
    let mut r: usize = 0
    ...
    return r
}
fn main {} {}
-->
```ctx
rows:
while r < n {
    let mut c = 0
    while c < n {
        if grid[r][c] == want { break rows }
        c = c + 1
    }
    r = r + 1
}
```

### For

<!-- context:
fn find { xs: []mut i32, grid: [3][3]i32, want: i32 } -> usize {
    let n: usize = 3
    let mut total: i32 = 0
    ...
    return 0
}
fn main {} {}
-->
```ctx
for i in 0..n { total = total + xs[i] }             // i has n's type: 0, 1, ... n - 1
for x in xs { total = total + x }                   // each element, copied
for &x in xs { x = x * 2 }                          // each element's place: xs is a []mut T or a mutable array
for x at i in xs { if x == want { return i } }      // the element and its index, a usize
rows:
for r in 0..n {
    for c in 0..n { if grid[r][c] == want { break rows } }
}
```

1. `for i in lo..hi { B }` runs `B` with `i` set to `lo`, `lo + 1` and so on up to `hi - 1`: `hi` is left out, and where `lo >= hi` the body doesn't run at all, so a range never counts down. `lo` and `hi` are evaluated once, `lo` first, before the first turn: what the body does to the places they read doesn't change the range. They are integers of one type after widening, as the operands of `<` are (Expressions, rule 1), and `i` has that type: in `for i in 0..n` it is `n`'s, and between two literals `i32`, unless a use says otherwise (Literals, rule 1). Counting never overflows. `lo..=hi` is an error: write `lo..hi + 1`.
2. `for x in e { B }` runs `B` once for each element of `e`, in order, with `x` a copy of the element. `e` is a slice; or an array place, a pointer to an array or a const array, gone over as its view `e[..]` (§12, Slices, rule 4); or an array literal, which is a view where a slice is expected (Literals, rule 4). An array that isn't a place, as a call's result, is an error: keep it in a `let` first. Anything else is an error that says what to go over: for a number `n`, `0..n`; for a list, `list::items{ list = xs }`.
3. `for &x in e { B }` binds `x` as the element's place instead, as `&f` binds a field in a pattern (§8, Match, rule 5). Nothing is copied. `x` is mutable where `e` is a `[]mut T` or a mutable array place, and read-only otherwise. `&x` is the element's address, derived from what `e` is derived from (§14, Escape check).
4. `for x at i in e`, and `for &x at i in e`, also set `i`, a `usize`, to the element's index. Two names with a comma, `for a, b in e`, are an error that says to write `at`: which of the two is the index would be easy to get wrong. A range has no `&` and no `at`.
5. The names are the body's own, set anew each turn: `i`, an `x` without `&` and the index are read-only locals, so assigning one is an error (change a `let mut` copy), and a bind made in the body holds that turn's value. `_` for a name declares nothing: `for _ in 0..n`.
6. What is gone over is evaluated once, before the first turn, and the loop holds that slice as a `let` holds one: its length is fixed then, and each turn reads its element as it is at that turn, so a later turn sees what an earlier one changed. Nothing tracks what a held slice points to (§12, Pointers, rule 7). So a body that frees or moves the memory, as growing a list while going over its items may, leaves the loop with a slice of memory that is gone, as it would leave any slice held across that call (§13, Unchecked operations, rule 3): go over the indexes instead, `for i in 0..xs.len`, whose `xs.len` is read once, and index the list in the body.
7. `break`, `continue` and labels act on a `for` as on a `while` (rules 8 and 10). A `for` never ends a path (rule 9): it may run no turn.
8. A `for` can't go over tasks' handles (§15, Tasks, rule 4), which are never copied: count the indexes.

### Let-else

<!-- context:
error odd
union Ref { decl{ i: u32 }, other }
const NONE: u32 = 0
fn half { n: u32 } -> !u32 {
    if n % 2 == 1 { return odd }
    return n / 2
}
fn peek { p: []u8 } -> ?u8 {
    if p.len == 0 { return null }
    return p[0]
}
fn first { n: u32, p: []u8, cached: ?u32, found: ?Ref } -> !?u32 {
    ...
    return h + @as(u32, c) + i
}
fn main {} {}
-->
```ctx
let ok{ value = h } = half{ n } else { return 0 }
let some{ value = c } = peek{ p } else { return null }
let null = cached else { @panic() }
let decl{ i } = found else { return NONE }        // found: ?Ref; null takes the else too
let 0 = n % 4 else { return 1 }                   // any test `is` takes
```

1. `let P = e else { B }` is `if not (e is P) { B }` (§8, Is): `P` is any pattern `is` takes, on any value it tests, and its bindings are bound after the statement, to the end of the enclosing block, as after any `if` whose branch leaves (§8, Is, rule 6). `B` must leave: it ends a path (§11.7, 8, 9). To take the other variant apart in `B`, as the error of a `!T`, use `match`, or `try` or `iferr` (§8, Errors).

### If let

<!-- context:
use std::{arena, map}
struct Tlk { n: i32 }
struct W { tlk: ?Tlk }
fn show { n: i32 } {}
fn bump { mut t: Tlk } { t.n = t.n + 1 }
fn talk { mut w: W, m: map::Map(u32, i32, arena::Arena), key: u32 } -> i32 {
    ...
    return n
}
fn main {} {}
-->
```ctx
if let t = w.tlk { show{ n = t.n } } else { show{ n = 0 } }
let n = if let v = map::get{ m, key } { v } else { 0 }
if let &t = &w.tlk { bump{ &t } }               // t is the place inside w.tlk
```

1. `if let x = e { A } else { B }` takes an optional apart: if `e` holds a value, `A` runs with `x` a read-only local holding it; if `e` is null, `B` runs. It is `match e { some{ value = x } => { A } null => { B } }` (§8, Match), and is checked and runs as that match does.
2. `e` must have a `?T` type, or be a pointer to one. Unlike narrowing (§8, Optional, rule 3), `e` may be any expression, a mutable place or a call included: it is evaluated once, and `x` holds the value it had.
3. `x` is in scope in `A` only: not in `B`, and not after the statement, even when `B` leaves.
4. `if let &x = e`, for `e` a pointer to a `?T` (`&w.tlk`), binds `x` as the place inside the optional, as `some{ &value = x }` does (§8, Match, rule 5). It is mutable only through a `*mut`. As in a match on `&p`, nothing in `A` may reach `p` except through `x` (§8, Match, rule 7). Without a pointer, `&x` is an error.
5. As a statement, `else { B }` may be left out, and `B` is then empty. `else if` and `else if let` chain, as after an `if`. As an expression (§11, If and match expressions), `else` is required, and the value is the match's.
6. `if let` tests one optional, and doesn't combine with `and`, `or` or `not`: for that, use `is` (§8, Is), as in `if a > 0 and x is some{ value = v }`.

### Defer

<!-- context:
use std::{arena, list}
fn fill { mut heap: arena::Arena } -> ! {
    ...
    try list::push{ list = &xs, item = 1 }
}
fn main {} {}
-->
```ctx
let mut xs = list::new(i32){ realloc = arena::alloc, &heap }
defer list::free{ list = &xs }
```

1. `defer` takes a statement that can run later by itself: a call, an assignment, a discard (`_ = e`), an `if` or `if let`, a `match`, a `while` or a `for`, or a block. `defer s` is `defer { s }`, so `defer if c { f{} }` tests `c` when it runs. A `let` isn't one, since nothing could use its local: put it in a block with what does. Neither is a `return`, `break` or `continue` (rule 7), nor another `defer`. Its body runs when the enclosing block exits: at its end, or through `return`, `break`, `continue`, or a branch of an `if` or `match` expression leaving (§11, If and match expressions).
2. A block's deferred bodies run in reverse order of their `defer` statements. Only `defer` statements that were reached run.
3. The body is evaluated when it runs, not at the `defer`: `defer say{ n = i }` sees the value `i` has at exit. A `return e` evaluates `e` before deferred bodies run.
4. A `defer` inside a loop body runs at the end of each iteration that reached it.
5. Deferred bodies don't run when the program stops through `@panic()`, or when a test ends at a `@require` that doesn't hold (§13, Checks, rule 7).
6. The body is checked where it appears. It can read only variables that are assigned there (§11, Initialization), and it can't assign a `let x: T` declared outside it.
7. The body can't leave: `return` is an error in it, and `break` and `continue` in it must be inside a loop that is also in it.

### If and match expressions

<!-- context:
error bad
fn parse { s: []u8 } -> !i32 {
    if s.len == 0 { return bad }
    return 1
}
fn signed { n: i32, s: []u8 } -> !i32 {
    ...
    return v * sign
}
fn main {} {}
-->
```ctx
let sign = if n < 0 { -1 } else if n == 0 { 0 } else { 1 }
let v = match parse{ s } {
    ok{ value }  => { value }
    err{ error } => { return error }
}
```

1. `if` and `match` are statements at the start of a statement, and expressions everywhere else.
2. An `if` expression must have an `else`.
3. Each branch is a block whose last statement is an expression: the branch's value. `{ let y = f{}; y + 1 }` has the value `y + 1`. A match arm without braces is the block of its one statement (§8, Match, rule 11): `a => "A"` has the value `"A"`.
4. Instead of ending in a value, a branch may leave: it ends a path (§11.7, 8, 9) through `return`, `break`, `continue` or `@panic()`. At least one branch must produce a value.
5. A branch whose last statement is an `if` or `if let` with an `else`, or a `match`, takes that statement's value, unless every one of its branches leaves.
6. Type: if the expression has an expected type (§11, Widening, rule 1) that every branch value converts to, that type. Otherwise the first branch type that every other branch value converts to, where `null` among the branches makes it `?T`. It is an error if there is none.
7. Narrowing (§8, Optional) applies in the branches as in an `if` statement.
8. A branch value must not hold the address of, or a bound function holding, a local declared in that branch (§6, §14).
9. An `if` or `match` expression takes no postfix operators. To apply one, put the expression in parentheses.

### Expressions

Precedence, tightest first:

| Level | Operators | Notes |
|---|---|---|
| postfix | `.f` `.*` `[i]` `[lo..hi]` `{ ... }` `::x` `(G)` | left to right |
| prefix | `&` `-` `~` `not` `try` | `try`: §8, Errors; `not e is P` is `not (e is P)` |
| multiplicative | `*` `/` `%` `*%` | left to right |
| additive | `+` `-` `+%` `-%` | left to right |
| shift | `<<` `>>` `<<%` | left to right |
| bitwise and | `&` | left to right |
| bitwise xor | `^` | left to right |
| bitwise or | `\|` | left to right |
| handler | `ifnull` `iferr` `ifoverflow` | rule 7; the right side may be a block (§8, Optional, Errors; Overflow, below) |
| comparison | `==` `!=` `<` `<=` `>` `>=` `is` | don't chain: `a < b < c` is an error; `is`: §8, Is |
| and | `and` | short-circuit |
| or | `or` | short-circuit |

1. Arithmetic and comparison apply to two operands of the same numeric type, after widening (below). If the operand types differ, the one that widens to the other is converted. If neither widens to the other, it is an error, unless one is a const's name whose value fits the other's type (Widening, rule 7). Use `@as` or `@trunc` (§13).
   - **Two integers compare by their values,** whatever their types: `<`, `<=`, `>`, `>=`, `==` and `!=` on two of the primitives `i8` to `u64` and `usize`, neither of which widens to the other, convert neither and never panic. So `i < xs.len` for an `i64` `i` is true where `i` is -1, and an `i32` -1 doesn't equal a `u32` 4294967295. A comparison gives a `bool`, so no type has to hold both operands' values, as none holds an `i64`'s and a `u64`'s; arithmetic gives a value, which needs that type, and every choice of one loses values, so `@as` says which. It applies where neither operand is a literal or a folded const's name: a literal takes the other operand's type (Literals, rule 1), and a const's name converts as a literal of its value would, or is the error that it doesn't fit (Widening, rule 7), so `k == gl::LINEAR` for an `i8` `k` and a `u32` 9729 is an error, as `k == 9729` is, and not a comparison that is never true. Not for a distinct type (§12), an enum, a float, or an integer beside a float.
   <!-- context:
   fn main {} {
   ...
   }
   -->
   ```ctx
   let i: i64 = -1
   let xs: [3]u8 = [7, 8, 9]
   let inside = i >= 0 and i < xs.len          // false, with no @as to panic on -1
   let top: u64 = 18446744073709551615
   let below = i < top                         // true: -1 is below every unsigned value
   let sum = i + xs.len                        // error: operands of `+` have incompatible types: i64 and usize; convert one with @as
   ```
   - `<`, `<=`, `>` and `>=` order numbers and nothing else: integers, floats, and two values of one distinct type whose base is a number (§12). A `bool`, an enum (§12, Enums) and a pointer have no order, and none is derived for a struct, a union, an array or a slice as `==` is (rule 5): the order of its fields would set it without a word. With a NaN operand all four are false.
   - In a generic function two values of a parameter's type may be ordered, `a < b` for two `T`s, which requires an order of the type each use gives the parameter (§9, rule 6). The error says `<` for all four: ``` `largest` uses `<` on its `T`, and Point has no `<`: it is a struct, and only numbers have an order: order two of them by a number of their own, or call a function that takes the order as a `less` function ```. Both operands have the parameter's type itself: a literal, a value of another type, or of a type with the parameter in it (`[]T`, `?T`) is an error in the function. For a type without an order a function takes the order as a function instead, as std's `cmp::min_by` takes `less` (§17).
2. Integer `+ - *` panic on overflow, unless an `ifoverflow` covers them (Overflow, below). `/` and `%` panic on a zero divisor. `+%`, `-%` and `*%` are the same arithmetic modulo 2^N, for an N-bit type: they wrap instead of overflowing, as a hash, a random number generator or a format's C does (`state *% 214013 +% 2531011`), and cost no check where nothing can overflow. They apply to two operands of the same integer type, after widening as in rule 1.
3. `&`, `|` and `^` apply to two operands of the same integer type, after widening as in rule 1, and `~` to one integer, whose bits it flips: `flags & ~SELECTED` clears a flag. They act on the two's complement bits and never panic.
4. `a << n` and `a >> n` shift integer `a` by `n` bits. The result has `a`'s type. `n` may have any integer type and doesn't widen to or from `a`'s. A count below 0, or at or above `a`'s width in bits, panics. `a << n` is `a * 2^n` and panics where that overflows, as `*` does (rule 2). `a <<% n` drops the bits shifted out instead, as `*%` wraps: it is `a *% 2^n`, with `<<`'s operands, result type and place in the table above, and never overflows (`h <<% 5`, `1 <<% 31` for an `i32`'s sign bit). Its count is checked as `<<`'s is: one below 0, or at or above `a`'s width, still panics. `>>` is arithmetic for signed types (it copies the sign bit) and logical for unsigned ones.
5. `==` and `!=` compare two values of one type, or two integers of any types (rule 1). Each operand is evaluated once, left to right.
   - Numbers, `bool`, and two values of one enum (§12, Enums) compare by value, and pointers by address.
   - A **value type** compares by its parts, each with its own `==`: a struct field by field; a union by its variant, and then that variant's fields; an array element by element; a slice, `[]T` or `[]mut T`, by its length and then its elements, so two `[]u8` are equal when they hold the same bytes, wherever those are; a `strlit` as its bytes; a distinct type as its base (§12). `p == q` on two `Point`s, `a.name == b.name` on two `utf8::String`s and `key == "fn"` on a `[]u8` are these. Nothing is written for it, and a field added later is compared too. The comparison stops at the first part that differs and never reads padding. A slice is compared by contents because it is how ctxlang holds a string and a list: by address, two equal names would differ, without a word.
   - Each part of a value type is a number, a `bool`, an enum or a value type. A type with another part has no `==`, and the error names the part and says why: ``Node has no `==`: its `next` is a *Node, a pointer, which a value's `==` neither follows nor compares: compare the fields by hand, the pointer by its address or by what it points to``. A pointer inside a value is refused rather than compared by address, which is rarely what makes two values equal, or followed, which may never end. A function, a capability, an `extern union` (which field holds its value isn't known), an error and a `!T` have none either, at the top or inside.
   - Floats compare as IEEE 754 has it, alone or inside a value: `-0.0 == 0.0`, and a NaN equals nothing, so a value that holds one isn't equal to itself. That is why `@hash` refuses them (§13, Hashing).
   - A `?T`, for a `T` with `==`, compares with `null`, with a `T` and with another `?T`: a null equals only a null, and two values compare as their `T`s do, after widening as in rule 1, one type widening to the other: a `?u32` and an `i32` don't compare. So `x == 3` is false and `x != 3` true where `x` is null. `x == v` narrows `x` (§8, Optional, rule 4). A `??T` compares only with `null`.
   - In a generic function a value whose type has a parameter in it may be compared, `v == x` for two `T`s or two `[]T`, which requires `==` of the type each use gives the parameter (§9, rule 6): ``` `index_of` uses `==` on its `T`, and Node has no `==`: its `next` is ... ```.
   - A derived `==` is code that runs, not folded: a const that uses one is run (§14, rule 1).
6. `and`, `or` and `not` take and give `bool`. Conditions must be `bool`.
7. The **handlers** are `ifnull`, `iferr` and `ifoverflow`, and one rule places all three: a handler has the operators of the levels above it on each side, and never sits beside one of the levels below it.
   - Its left side is the operand before it, with the arithmetic and bitwise operators there: all `ifoverflow` covers in `a * b + c ifoverflow x`, and the call an `ifnull` or an `iferr` handles.
   - Its right side is a block, or an expression. An expression goes as far as the left side would, and takes every handler after it: `a ifnull n + 1` is `a ifnull (n + 1)`, and `a ifnull b ifnull 0` is `a ifnull (b ifnull 0)`, which tries `a`, then `b`. A block ends at its `}`, so a handler after a block takes the whole expression before it, on the same line or the next: `f{} iferr { return } ifnull { return }` is `(f{} iferr { return }) ifnull { return }`, a `!?T`'s value, or leaving.
   - Handlers of both kinds go in the order of the type, outside in: the error of a `!?T` first, the null of a `?!T` first. The other order is an error that says so (``handle its error first, as `f{} iferr { ... } ifnull { ... }` ``), and so is a second handler of one kind after a block, which has nothing left to handle.
   - Beside a comparison, `is`, `and` or `or`, a handler is written in parentheses, its own or ones that take the other operator in. `x == f{} ifnull y` is an error that shows both: ``write `x == (f{} ifnull y)` or `(x == f{}) ifnull y` ``. So are `f{} ifnull a == b`, `c and f{} ifnull d` and `a + b ifoverflow 0 < n`. Other languages put their `??` below comparison, where a handler here would be above it, so neither reading is left to a guess. A handler on the left whose right side is a block reads one way and needs none: `f{} ifnull { return } == y`.
   - An `ifnull` or an `iferr` after an operator's expression would take all of it, and an operator's result is never an optional or a `!T`: `a + f{} ifnull 0` is an error that says to write `a + (f{} ifnull 0)`, and `not f{} ifnull false` to write `not (f{} ifnull false)`. A left side in parentheses, `(a + b) ifnull 0`, is taken as written.

### Overflow

`e ifoverflow x` is `e`'s value, unless an operation `e` covers overflows. Then `e` stops there, and the value is `x`'s. `x` is an expression, or a block that gives a value or leaves, as after `ifnull` (§8, Optional, rule 7).

<!-- context:
error too_big{ count: u32 }
fn sizes { count: u32, len: usize, a: i32, b: i32, c: i32 } -> !u32 {
    ...
    return size + n + @as(u32, total)
}
fn main {} {}
-->
```ctx
let size = count * 16 ifoverflow { return too_big{ count } }
let n = @as(u32, len) ifoverflow 0
let total = a * b + c ifoverflow 0                  // covers the * and the +
```

1. `e` covers its own operation if it is an integer `+`, `-` or `*`, a signed integer `/`, a unary `-` of an integer, or an `@as` of a number or `@round` to an integer type (§13); and if it is one of these or another integer operator (an unsigned `/`, `%`, `&`, `|`, `^`, `~`, `<<`, `>>`, `<<%`, `+%`, `-%`, `*%`), what its operands cover, in turn. Nothing else is covered: not a call's arguments, an index, a comparison's operands, nor what a nested `ifoverflow` covers, which is its own. Parentheses change nothing.
2. An operation overflows when its result isn't a value of its type: `+`, `-`, `*` and unary `-` past the type's range, `/` of the type's minimum by -1, and an `@as` or `@round` to an integer type whose value isn't representable in it (a float's after rounding toward zero, or for `@round` to nearest; NaN and the infinities never are). `@saturate` and `@round_saturate` never overflow: they clamp (§13). An `@as` to a float type never overflows: it rounds, past `f32`'s range to an infinity (§13). A covered operation that overflows doesn't panic. A zero divisor, a shift count out of range, and an operation nothing covers still panic. `%` never overflows: `MIN % -1` is 0.
3. `e` is evaluated as it is without `ifoverflow`, left to right, up to the operation that overflows. What it evaluated stays done, and the rest of it isn't evaluated: in `f{} * g{} + h{} ifoverflow 0`, if the `*` overflows, `f` and `g` have run and `h` doesn't.
4. It is an error if `e` covers nothing, as in `x ifoverflow 0`, or `(a * b < n) ifoverflow false`, where a comparison's operands aren't covered (rule 1): write `a * b < n` with the handler on the arithmetic, `(a * b ifoverflow x) < n` (Expressions, rule 7).
5. The value's type is as for an `if` expression whose branches are `e` and `x` (If and match expressions): `e`'s, unless `x` gives a type `e`'s widens to. `e`'s arithmetic is in its own type either way.
6. `x` may run after any of `e`'s covered operations, so a local `e` assigns may be assigned there (Initialization).

### Widening

A value of numeric type `A` converts implicitly to numeric type `B` when every value of `A` is a value of `B`:

| From | Widens to |
|---|---|
| `iN` | `iM` for M > N |
| `uN` | `uM` and `iM` for M > N |
| `u8`, `u16`, `u32` | `usize` |
| `usize` | `u64` |
| `f32` | `f64` |

That table is one of the implicit conversions. This is all of them, each where rule 1 applies, and each defined where the last column says:

| From | Converts to | |
|---|---|---|
| a number | a number of a type that holds all its values (the table above) | rule 1 |
| a folded integer const's name | another integer type that holds its value | rule 7 |
| a type with `mut` at some level | the same type without it, where every level outside it is read-only | rule 2 |
| `*[N]T`, `*mut [N]T` | `[]T`, and `[]mut T` from a `*mut` | rule 3 |
| `cstr` | `*u8`, also inside another type by rule 2 | §12, Pointers, rule 9 |
| `T` | `?T`, as its value | §8, Optional, rule 2 |
| `T` | `!T`, as its value | §8, Errors, rule 6 |
| an error, a `!U` whose `U` is or narrows to `T` | an error type, or a `!T`, that holds its errors | §8, Errors, rules 6 and 14 |
| a capability | one it includes | rule 4; §15, rule 10 |
| `fn{C} -> R`, `&thread fn{C} -> R` | `&fn{C} -> R`; a function type with more fields, `mut` or `alone` ones, a larger contract or a wider error set | §5 |
| a named extern fn, `#c_callback` or `#c_export` fn | an `extern fn{C} -> R` of its type: its C function's address | §12, C function pointers, rule 4; §18, Callbacks, rule 2 |

A literal isn't converted: it is what the expected type says, a number of that type, a `strlit`, `cstr`, `[N]u8` or `[]u8`, or an array literal's view (§11, Literals).

1. Widening applies wherever an expression of type `B` is expected: a read-only call argument, a struct or union field, an assignment, a `let` with a type, a `return`, and the `T` of an implicit `T` to `?T` conversion. It also applies between the operands of a binary operator (rules 1 and 3 above), but not to a shift count, nor to two integers compared, which need none (Expressions, rule 1), but for a literal or a const's name (rule 7).
2. **Read-only narrowing.** A `mut` may be dropped at any level of a type, provided every level outside it is read-only after the conversion: `*mut T` converts implicitly to `*T`, `[]mut T` to `[]T`, `![]mut T` to `![]T`, and `[]mut []mut T` to `[][]T` or `[][]mut T`. It applies wherever rule 1 applies, and between the operands of `==` and `!=`.
   - The levels are pointers (`*`), slices (`[]`), optionals (`?`), results (`!`, the value side) and arrays by value (`[N]`). `?`, `!` and `[N]` are **value levels**: they hold values and can't be written through, so they count as read-only. A value level inside a writable level is written through that level.
   - A level that stays writable outside a dropped `mut` is an error: a read-only value could be stored through it where writable code reads it, as C++'s `char**` to `const char**` would allow. So `[]mut ?[]mut T` doesn't become `[]mut ?[]T`, nor `[]mut [4][]mut T` `[]mut [4][]T`; `[4][]mut T` becomes `[4][]T`, as a copy.
   <!-- context:
   fn main {} {
   ...
   }
   -->
   ```ctx
   let mut text: [5]u8 = "jello"
   let mut rows: [1][]mut u8 = [&text]
   let outer: []mut []mut u8 = &rows
   let view: []mut []u8 = outer    // error: `[]mut []mut u8` can't become `[]mut []u8`: the outer slice is still writable, ...
   view[0] = "hello"               // a read-only slice stored into a writable list
   outer[0][0] = 'J'               // would write into the string literal
   ```
   - A `cstr` is a `*u8` that promises a NUL after its bytes (§12, Pointers, rule 9), and becomes one by the same rule: `[]cstr` converts to `[]*u8` and `?cstr` to `?*u8`, but `[]mut cstr` doesn't become `[]mut *u8`, since a `*u8` with no zero could be stored where a `cstr` is read.
   - A result's errors convert by their own rule (§8, Errors, rule 6), and both may happen at once: a `!U` converts to a `!T` when `U` narrows to `T` and its errors fit.
   - Generic instances, function types, structs, unions and distinct types don't narrow. `Table([]mut u8)` is no `Table([]u8)`: the checker can't see what a struct does with its type arguments. A function type's conversions are §5's alone: a fn returning `![]mut u8` is no fn type returning `![]u8`.
   - It is free at runtime: both types have the same representation.

   | From | To | | Why |
   |---|---|---|---|
   | `[]mut T` | `[]T` | yes | |
   | `![]mut T` | `![]T` | yes | inside the result |
   | `?[]mut []mut T` | `?[][]T` | yes | read-only at every level |
   | `[]mut []mut T` | `[][]T` | yes | outer read-only: nothing can be stored |
   | `[]mut []mut T` | `[][]mut T` | yes | outer read-only; inner stays writable |
   | `*mut *mut T` | `**T` | yes | the same for pointers |
   | `*mut []mut T` | `*[]T` | yes | outer read-only |
   | `[4][]mut T` | `[4][]T` | yes | a copy: the array is a value level |
   | `[]cstr` | `[]*u8` | yes | outer read-only |
   | `*mut [2][]mut T` | `[][]T` | yes | the slice of the array (rule 3) is read-only |
   | `[]mut []mut T` | `[]mut []T` | no | outer writable |
   | `[]mut ?[]mut T` | `[]mut ?[]T` | no | `?` inside a writable level |
   | `[]mut [4][]mut T` | `[]mut [4][]T` | no | array inside a writable level |
   | `*mut *mut T` | `*mut *T` | no | the same |
   | `[]mut cstr` | `[]mut *u8` | no | a `*u8` with no zero could be stored |
   | `*mut [2][]mut T` | `[]mut []T` | no | the slice of the array is writable |
   | `Table([]mut u8)` | `Table([]u8)` | no | generic instances are invariant |
   | `fn -> ![]mut u8` | `fn -> ![]u8` | no | function types: §5's conversions only |
3. Wherever rule 1 applies, a `*[N]T` converts implicitly to a `[]T`, and a `*mut [N]T` to a `[]mut T` or `[]T`: the slice of the whole array. Its `T` narrows by rule 2, the slice being the level outside it: a `*mut [2][]mut u8` converts to `[][]u8` or `[][]mut u8`, but to a `[]mut` only as `[]mut []mut u8`. An array value doesn't, but an array literal there is a view of its array (Literals, rule 4).
4. Wherever rule 1 applies, a capability converts implicitly to one it includes (§15, rule 10).
5. Nothing converts implicitly but what the table above lists. In particular a distinct type (§12) converts to and from no other type, not even its base, and doesn't widen; integers don't widen to floats, `usize` doesn't widen to a signed type, two integers compared don't convert, but for a literal or a const's name (Expressions, rule 1), a `bool` becomes an integer only by `@as` (§13), `*T` doesn't convert to `*mut T` nor `[]T` to `[]mut T`, and `?A`, `*A` and `[N]A` don't convert to `?B`, `*B` and `[N]B`, except by read-only narrowing (rule 2). A `mut` field's argument is a `*mut` pointer, so its type must match exactly, without read-only narrowing, except that it may point to a capability that includes the field's (§15, rule 10).
6. `usize` is at least 32 and at most 64 bits wide on every target, which is what makes the `usize` rows lossless.
7. **A const's name converts where its value fits.** The name of a const, with its path (`gl::LINEAR`), whose type is an integer type and whose value is folded (§14, rule 1), converts implicitly to another integer type where its value is a value of that type, as an integer literal of that value would: wherever rule 1 applies, as a `match` pattern (§8, Match on integers), and as one operand of a binary operator whose other operand has that type, a comparison's too (Expressions, rule 1). So `tex_parameteri{ param = gl::LINEAR }` takes the `u32` const for an `i32` field, and `x == gl::LINEAR` compares it with an `i32`. Where the value doesn't fit, it is an error that gives the value: a `u32` const of 300 is no `u8`. The conversion is tried only where the types neither agree nor widen, so it changes no program that compiled without it. Only the name converts: not an expression of consts (`gl::A | gl::B` keeps their type; name it in a const), not a const whose value is computed by running code (§14), which isn't known while the bodies are checked, and not a local, a field or a call's result, whose values aren't known at all. Nor does a const of a distinct type or an enum convert, or any const convert to one (rule 5), or an integer const to a float type. Everywhere else the const has its own type: `let n = gl::LINEAR` is a `u32`.

### Literals

1. An integer literal is decimal (`42`), hexadecimal after `0x` (`0xFF`, `0x1f`), or binary after `0b` (`0b1010`); there is no octal. `_` among its digits is ignored: `1_000_000`, `0xFFFF_0000`. It has an integer type that is inferred from every use within the enclosing function body, including uses of locals it initializes. If no use fixes it, it is `i32`. A literal too large for that type is an error: ``literal 300 does not fit in u8``.
   - Where an `intlit` is expected (§12), the field of a `#comptime` fn (§18, Comptime fns), the literal is one: its exact value, whatever its size, as decimal digits. Inference leaves it out, and it is never fitted to a type, so `u256::from_literal{ 115792089237316195423570985008687907853269984665640564039457584007913129639935 }` is fine: its size is the fn's to judge. A character literal (rule 7) fills one too.
   - Where a `floatlit` is expected, an integer literal is one, with the power of ten 0: `decimal::from_literal{ 20 }`.
   - Where a struct or a union is expected, it is an error, unless `#comptime` fns of one `intlit` or `floatlit` field give that type, or a `!` of it: then the error names them, and the call of each is its fix, as for a string literal (rule 6): ``an integer literal is an integer, an intlit or a floatlit, not a u256::U256: write the `#comptime` call that makes one, `u256::from_literal{ ... }` ``.
2. A float literal (`1.5`, `2e3`) is inferred the same way among float types, and defaults to `f64`. It rounds to the nearest value of its type, a tiny one to zero, but a literal that would round to an infinity is an error, as `1e300` is for an `f32` and `1e999` for any type: the infinities are std's `math::INF` and `math::INF_F32` (§17), and the error says so. Where a `floatlit` is expected (§12), it is one instead: its exact value, which never passes through an `f64`, so `decimal::from_literal{ 19.99 }` is 1999 × 10^-2 and `1e999` is fine there. Where a struct or a union is expected, it is the error of rule 1, which names the `#comptime` fns of one `floatlit` field.
3. `true` and `false` are the `bool` values. `null` is described in §8.
4. `[a, b, c]` is a `[3]T` array. Every element has type `T`. Where a `[]T` is expected (Widening, rule 1, also inside `?` or as a `!T`'s value, and as the value of an `if` or `match` branch that has one), it is instead a **view** of that array, a `[]T`, with each element checked against `T`: so `[[1, 2], [3]]` where a `[][]u32` is expected is a view of two views, `[utf8::from_literal{ "a" }, utf8::from_literal{ "bb" }]` is a view of two `utf8::String`s where a `[]utf8::String` is, and `[]` is the empty view. The view is read-only: where a `[]mut T` is expected it is an error.
   - If every element is known while compiling (what folding computes, §14, a call of a `#comptime` fn, §18, Comptime fns, or a static view), the array is computed while compiling, as a folded const is (so what would panic is an error at the operation), and is in static read-only memory, as a const array's view's is (§12, Slices). The view is derived from nothing (§14, Escape check): it may be returned or stored anywhere, and be a const's value where the const is folded (§14), as `const WORDS: [][]u8 = ["fn", "let"]` is (with a `#comptime` call among the elements the const is run instead, and can't hold the view). In a generic function (§9) the array is always a local, as below, since it would be computed once for every instance.
   - Otherwise the array is a hidden read-only local of the innermost enclosing block, set each time the literal is evaluated (in a loop, on each iteration), and the view is derived from it (§14, Escape check): returning it, or storing it where it outlives the block, is an error, as it is for `&x[..]` of a local `x`. A branch's value leaves the branch, so a view in it (also nested in it, as `[[a], [b]]` or a struct literal's field) is a local of the block around the `if` or `match`, or around the outermost one whose branch value holds it: `let xs: []u32 = if c { [a, 2] } else { [3] }` is fine. One in a branch's statements is the branch's.
5. `[x; N]` is a `[N]T` array with every element a copy of `x`. `N` is a compile-time integer constant (§14). Where a `[]T` is expected it is a view of that array, as in rule 4.
6. A string literal `"..."` holds `N` bytes. It is one of the compiler's types, as the type expected where it appears says (also inside `?`), and nothing else:
   - `strlit` (§12): the literal itself. Its `bytes` are static and read-only, and live for the whole program.
   - `cstr` (§12): a pointer to its bytes, which the hidden zero ends, checked while compiling to hold no NUL itself (`\0`, or `\u{0}`), since C would end the string there: ``a cstr can't hold a NUL, and this literal has one at byte 1: C would end the string there``.
   - `[N]u8`, for the literal's `N`: an array value holding a copy of the bytes. Like any array it is a value, not a place: bind it to a `let mut` to write into it, as `let mut s: [3]u8 = "abc"`.
   - nothing: a `[]u8`, a **view** of those bytes. So `let pre = "gui_"` is a `[]u8`, and so is each element of `["a", "bb"]`. `[]mut u8` is an error.

   Any other type a literal becomes is a call that says so, of a `#comptime` fn (§18, Comptime fns), computed while compiling: `utf8::from_literal{ "hello" }` is a `utf8::String` (§17), whose bytes are checked to be valid UTF-8. A literal where another type is expected is an error, a `[]u8` that isn't that type, unless `#comptime` fns of one `strlit` field give that type, or a `!` of it: then the error names them, and the call of each is its fix, which `--fix` makes where there is one (§21, rule 12): ``a string literal is a strlit, a []u8 or a cstr, not a std::utf8::String: write the `#comptime` call that makes one, `utf8::from_literal{ ... }` ``. A number literal's error is the same, with the fns of one `intlit` or `floatlit` field (rules 1 and 2). Finding the fns by type is the message's alone: what a literal is never depends on them.

   A literal's static bytes are followed by a 0 byte that isn't one of them, the **hidden zero**: `"abc"` as a `[]u8` has `len` 3, and its `(ptr + 3).*` is 0, and `""`'s `ptr.*` is 0. So a pointer to a literal's bytes is a C string as it is, and nobody writes `"abc\0"` for C.

   In an `if` or `match` expression without an expected type, a branch that is a literal takes the type of another branch only if that type is one of these: a `strlit`, a `[]u8` or a `cstr` (or a `?` of one), or the type of another literal branch that became one because one was expected: `if c { name } else { "none" }` is a `cstr` when `name` is one. Otherwise, as in `let msg = match p { a => { "one" } b => { "three" } }`, each literal is a `[]u8`, and next to a `utf8::String` it is an error, as any two branches of different types are: write `utf8::from_literal{ "none" }`.
7. A character literal `'a'` is an integer literal whose value is the character's byte.
8. A string literal may hold any character its UTF-8 source file has, and its bytes are those characters' bytes: `"café"` is 5 bytes, `"€"` 3. This holds for a multi-line literal too (rule 9). Names stay ASCII (§1, rule 4): identifiers that look alike but differ, and names a model can't reliably type, are worse in a name than in text. A character literal stays ASCII, and `'a'` is a byte: `'é'` would have to choose between a code point and a byte sequence, and is an error that says to write it in a string literal.
9. A **multi-line literal** is a string literal written as lines that each start with `\\`, with only spaces and tabs before it on its line. Each line's text is what follows its `\\`, as it is: there are no escapes, and a `\r` that ends the line isn't part of it. The literal's bytes are those texts joined with `\n`, with none after the last; an empty `\\` line at the end adds one. It ends at the first line that doesn't start with `\\`, so a comment can't be among its lines. Otherwise it is a string literal like any other (rule 6), for GLSL or any other text, and a call's only argument may be one, written on lines of its own (§3, rule 11):
   <!-- context:
   fn main {} {}
   -->
   ```ctx
   const MESH_VS: cstr =
       \\#version 410 core
       \\layout(location = 0) in vec3 pos;
       \\void main() { gl_Position = vec4(pos, 1.0); }
   ```
10. **A character that can't be seen, or that looks like a space, is an error** in a string or character literal and in a comment (§1, rule 4): Unicode's Cc (controls; in a literal and a comment a tab stays as it is, and so does a `\r` in a comment, as a line's end has one), Cf (format characters: the bidi controls U+202A to U+202E and U+2066 to U+2069, the zero-width U+200B to U+200F, U+FEFF, U+00AD and the rest), Zl and Zp (the line and paragraph separators U+2028 and U+2029), and Zs but the space itself (U+00A0, U+3000 and the rest). In a quoted literal the error's fix writes the character as its escape, and `--fix` makes it: ``string literal holds U+202E, a character that can't be seen or that looks like a space: write it as `\u{202E}` ``. In a comment or a multi-line literal, which have no escapes, the error says to remove it. Lookalike text, as a precomposed `é` and an `e` with a combining accent, is left as its author wrote it: literals are their bytes, compared as bytes.
11. Escapes, except in a multi-line literal: `\n`, `\t`, `\r`, `\0`, `\\`, `\"`, `\'`, `\xNN` for any byte, and `\u{H}`, 1 to 6 hexadecimal digits, a Unicode scalar value written as its UTF-8 bytes: `"\u{20AC}"` is `"€"`. A surrogate (`\u{D800}` to `\u{DFFF}`) or a value past `10FFFF` is an error, as is a `\u{}` without its braces or with more than 6 digits; in a character literal, one past ASCII is (rule 8). A `\u{0}` is an error in a `cstr`, as `\0` is (rule 6).

### Places

```text
place := root step*
root  := local | context field | match binding | expr.*
step  := .field | [index]
```

1. For a pointer `q`, `q.f` is a place rooted at a deref (§12), and so is `q[i]` for a pointer to an array. So is `s[i]` for a slice `s`.
2. A place **goes through a deref** if its root is `expr.*`.
3. A place is **mutable** if its root is a `let mut` local, a `mut` context field, or a `&f` match binding through a `*mut` (§8), or if it goes through a deref of a `*mut` pointer or a `[]mut` slice: `q.*`, `q.f` or `(q + i).*` for `q: *mut T`, and `s[i]` for `s: []mut T`.
4. Every other place is read-only.

### Initialization

1. `let x: T` or `let mut x: T` without an initializer, where `T` has a zero value (rule 3): `x` starts as that value, `mut` or not; `mut` only says whether it may be assigned afterwards. So a read-only one is that zero wherever it is in scope: `let zero: [32]u8` is 32 zero bytes, and assigning it is an error, which says to give it its value where it is declared (`if` and `match` have values) or to declare it `let mut`.
2. Where `T` has no zero value (a pointer, a function, a capability), `x` must be assigned on every path before it is read: a `let x: T` exactly once, a `let mut x: T` any number of times. An assignment of a `let x: T` inside a loop is allowed only if no path leads from it back to the loop's next iteration, for example because a `break` follows it.
3. Zero values: a type has one exactly when its bytes all zero are a value of it, which is what memory a program hasn't written holds (a `let` without an initializer, a static, an allocation).

| Type | Zero value |
|---|---|
| integers, floats | `0` |
| `bool` | `false` |
| `?T` | `null` |
| `[N]T` | every element zero, if `T` has a zero value |
| `[]T`, `[]mut T` | the empty slice |
| struct | every field zero, if every field type has a zero value; field defaults don't apply (§7, rule 5) |
| enum | its variant whose value is 0 (the first, unless values are given), if it has one |
| union | its first variant, with every payload field zero, if they all have zero values |
| `*T`, `*mut T`, `strlit`, `intlit`, `floatlit`, `fn{C} -> R`, `&fn{C} -> R`, capability types | none: zero bytes are no value of these (a pointer is never null) |

4. Reading a variable before it is assigned is a compile error. There is no way to declare uninitialized memory.
5. Outside its module, a shared type, and a type holding one, has no zero value and is never assigned: a `let mut` of it has its initializer, a call of its module's that builds it in place (§15, Tasks, rule 14).

## 12. Types

| Syntax | Meaning |
|---|---|
| `i8..i64`, `u8..u64`, `usize`, `f32`, `f64`, `bool` | primitives |
| `*T` | read-only pointer to a `T`. Never null. |
| `*mut T` | pointer to a `T` that can be written through. Never null. |
| `[N]T` | fixed array. `N` is a compile-time integer constant (§14), or `_` in a `let`'s or a const's type (Arrays, rule 3). |
| `[]T` | read-only slice: a pointer to `T`s and a length. |
| `[]mut T` | slice whose elements can be written. |
| `?T` | optional (§8). `?*T` is a nullable pointer. |
| `!T`, `!` | a value or an error (§8, Errors). |
| `error` | any error (§8, Errors). |
| `cstr` | C's `const char *`: a `*u8` whose bytes a NUL ends (below). |
| `strlit` | a string literal (§11, Literals): `s.bytes` is its bytes, a `[]u8` followed by the hidden zero, and isn't a place. Only a literal makes one: it has no zero value, and nothing converts to it. A `#comptime` fn takes one, as `utf8::from_literal` does (§18, Comptime fns). |
| `intlit` | an integer literal's exact value (§11, Literals, rule 1), only as a `#comptime` fn's field's type (§18, Comptime fns): `n.digits`, a `[]u8`, is its magnitude in decimal, without leading zeros (`"0"` for zero), and `n.negative` a `bool`. `0xFF_00` is `"65280"`, so a fn never reads a base or a `_`. Only a literal makes one, which a `-` before it makes `negative` (but zero, which isn't): `from_literal{ -5 }`. |
| `floatlit` | a float or integer literal's exact value (§11, Literals, rule 2), only as a `#comptime` fn's field's type: `x.digits` × 10^`x.exponent`, where `digits` is a `[]u8` of decimal digits without the point or leading zeros, and `exponent` an `i32`; and `x.negative`, a `bool`. `19.99` is `"1999"` and -2, `2e3` `"2"` and 3, and `1.50` `"150"` and -2: trailing zeros stay, as written. A power of ten past an `i32` is an error. |
| `enum Name: T { ... }` | integer type with named values (below) |
| `fn{C} -> R` | unbound function type (§5) |
| `&fn{C} -> R` | bound function type (§5, §6) |
| `extern fn{C} -> R` | C function pointer (below, §18) |
| `extern union Name { f: T, ... }` | C's untagged union (below, §18) |
| `type Name(G) = T` | alias: another name for `T`, which mixes freely with it |
| `type Name(G) = distinct T` | a new type with `T`'s representation (below) |

### Pointers

1. `&p` is the address of place `p`. It is allowed on any place. Its type is `*mut T` if `p` is a mutable place (§11), and `*T` otherwise.
2. `q.*` is the place that pointer `q` points to.
3. If `q` is a `*S` for a struct `S`, `q.f` means `q.*.f`.
4. `q + n`, with `n: usize`, points `n` elements of `T` after `q`. It has `q`'s type.
5. A pointer can't be indexed: `q[i]` is an error, since `[i]` is bounds-checked and a pointer has no length to check against. The element `i` after `q` is written `(q + i).*`, which is not bounds-checked; the error spells it, with `@as(usize, i)` for an `i` of another integer type. `q[lo..hi]` is an error too: `@slice(q + lo, n)` makes the slice (§13).
6. Exception: if `q` is a `*[N]T`, `q[i]` means `q.*[i]` (bounds-checked) and `q.len` means `N`.
7. Pointers aren't tracked. Using a pointer to memory that no longer exists, or outside its allocation, is undefined behaviour. The operations that can make such a pointer are the unchecked operations (§13), which a build can deny outside the directories it names.
8. A place reached through a `*T` is read-only: assigning to it, or passing it as `&p` to a `mut` field, is an error. Through a `*mut T` it is mutable (§11).
9. A `cstr` is C's `const char *`: a `*u8` that promises a NUL ends the bytes it points to, which is what C reads up to. It is a `*u8` in every way, `s.*`, `s + n` and a `?cstr` that is null as 0 included, and it converts to a `*u8` where one is expected, also inside another type by read-only narrowing (§11, Widening, rule 2). A `*u8` doesn't convert to one: a literal is one (§11, Literals), as is what C returns as one (§18), and any other `*u8` becomes one only through `@cast(cstr, p)`, which is unchecked (§13, Unchecked operations) since nothing checks the NUL. std's `c` has `len`, `bytes` and `copy` for it (§17).

### Arrays

1. `a[i]` on an array is bounds-checked: an index below 0, or at or past the length, panics, with a message that gives the index and the length (`index -1 out of bounds for length 3`). `i` is an integer of any type, signed or not, but not a distinct type or an enum, which `@as` converts: game data's `i32` indexes a table as it is, and the check that it is in range is the index's own. The check costs the same for every type: a signed index is compared as its bits, which below 0 are past any length. An integer literal as an index is a `usize`, so `a[-1]` is an error while compiling.
2. `a.len` is `N`, of type `usize`.
3. A `let`'s or a const's type may be `[_]T`: the array's length is its initializer's, which must be an array or string literal, as in `const NAMES: [_][]u8 = ["fn", "let", "match"]`, a `[3][]u8`. Only the outermost length may be `_`; `[_]T` anywhere else is an error.

### Enums

<!-- context:
fn main {} {}
-->
```ctx
enum Kind: u8 {
    ident,                  // 0
    number,                 // 1
    lbrace = 40,
    rbrace,                 // 41
}

fn code {} -> usize {
    let k = Kind::lbrace
    if k == Kind::rbrace { return 0 }
    return @as(usize, k)    // 40
}
```

1. An enum is an integer type with named values. `T`, its base type, is one of `i8`..`i64`, `u8`..`u64` and `usize`. An enum has `T`'s size, alignment and representation.
2. Variants have no payload. The first variant's value is 0, and each later one's is one more than the variant before it, unless `= e` gives it a value. `e` is a compile-time integer constant (§14). It is an error if a value doesn't fit in `T`, or if two variants have the same value.
3. An enum can't have generic parameters.
4. `Name::v` is variant `v`'s value, of type `Name`. An enum converts implicitly to and from no other type (§11, Widening), and its zero value is its variant whose value is 0, if it has one (§11, Initialization).
5. `==` and `!=` compare two values of the same enum. No other operator applies to enums.
6. `match` takes an enum scrutinee as it takes a union one (§8, Match): arms list variants, the arms must be exhaustive, and patterns have no bindings. So does `is` (§8, Is): `k is lbrace | rbrace`. The scrutinee can't be a pointer to an enum: match on `p.*`.
7. `@as(U, x)` gives the value of enum `x` in integer type `U`, and panics if it doesn't fit. `@as(E, n)` gives the variant of enum `E` whose value is integer `n`, and panics if there is none (§13).
8. A const may hold enum values (§14).

An enum is for a closed set whose values matter: table indexes, file formats, a chosen size. A union whose variants have no payload is for a closed set whose values don't.

### Distinct types

<!-- context:
fn main {} {}
-->
```ctx
type Meters = distinct f64
type Seconds = distinct f64
type Id(T) = distinct u64              // Id(User) and Id(Order) are different types

fn speed { d: Meters, t: Seconds } -> f64 { return @as(f64, d) / @as(f64, t) }

fn run {} -> f64 {
    let d: Meters = 5.0
    let far = d + d * 2.0                  // a Meters
    _ = speed{ d = far, t = @as(Seconds, 2.0) }
    return speed{ d = 2.0, t = far }       // error: expected Seconds, got Meters
}
```

1. `type Name(G) = distinct T` declares a new type, `Name`, whose **base** is `T`, which may be any type. It has `T`'s size, alignment and representation, so C sees a `T` where an extern fn (§18) takes or returns one. Its generic parameters need not appear in `T`: `Id(User)` and `Id(Order)` are two types.
2. A distinct type converts implicitly to and from no other type, not even its base (§11, Widening). `@as(Name, x)` converts `x`, a `T`, to `Name`, and `@as(T, d)` converts `d`, a `Name`, to `T`: no other `@as` applies to it. Both cost nothing at run time.
3. An integer or float literal takes a distinct type whose base is a number as it would take the base (§11, Literals): `let d: Meters = 5.0`. A string literal doesn't: `@as(Name, "bob")` makes one of a `type Name = distinct []u8`.
4. If `T` is a number, the arithmetic (`+%`, `-%` and `*%` too), bitwise, shift (`<<%` too) and comparison operators and unary `-` and `~` apply to `Name`s as to `T`s, with `T`'s overflow and panics (which an `ifoverflow` covers as a `T`'s), and give a `Name` (a comparison a `bool`). Both operands are `Name`s, or one is a literal: a `T` or another distinct type is an error, which `@as` resolves. A shift count is an integer that isn't a distinct type, as for `T`. If `T` is an integer, `match` and `is` take a `Name` as they take a `T` (§8, Match on integers).
5. `==` and `!=` apply to a `Name` if they apply to a `T`. Nothing else applies to a distinct type: a distinct struct has no fields, and a distinct slice no `len` or index, until `@as` gives the `T`.
6. A distinct type has a zero value if `T` has (§11, Initialization), and a const may hold one if it may hold a `T` (§14). `@fmt` doesn't write it as a `T`: a hole names its writer, or gives its base with `@as(T, d)` (§13, Formatting, rule 7).

### C function pointers

<!-- context:
namespace lib {
    capability Lib
    fn lookup { mut lib: Lib, name: []u8 } -> ?*u8 { return null }
    #c_symbol{ name = "ctx_doc_sub" }
    #pure
    extern fn sub { a: i32, b: i32 } -> i32
}
fn main {} {}
-->
```ctx
type Op = extern fn{ a: i32, b: i32 } -> i32

fn call { mut lib: lib::Lib } -> i32 {
    let some{ value = p } = lib::lookup{ &lib, name = "add\0" } else { return 1 }
    let add = @cast(Op, p)                    // the address is a C function of this type
    let n = add{ a = 2, b = 3 }
    let sub: Op = lib::sub                    // a named extern fn: its C symbol's address
    return n + sub{ a = 3, b = 2 }
}
```

1. `extern fn{C} -> R` is a pointer to a C function, as C's `R (*)(...)`: 8 bytes, never null. Its fields are C's parameters in the order they are written, so two such types are the same only if they have the same fields, in the same order, with the same names, types and mutability, and the same result.
2. Its fields and result follow an extern fn's rules (§18): only types with C equivalents, a capability field isn't passed, and a `mut` field passes a pointer.
3. It is called like any function (§3), with every field supplied; it can't be bound (§4). As a capability's field, it can only be called, through the capability (§15, rule 7).
4. A value comes from `@cast(extern fn{C} -> R, p)`, for a pointer `p` (§13), from a named extern fn where that type is expected (the address of its C symbol), or from a named `#c_callback` fn there (a C function that calls it, §18 Callbacks). `@cast(*U, f)` gives the address back.
5. A ctxlang function value (`fn{C} -> R`) doesn't convert to an extern fn type, nor the other way. Only a callback's name does, as rule 4 says.
6. `?extern fn{C} -> R` is a C function pointer that may be `NULL`, as `?*T` is (§8, Optional, rule 6).
7. It holds no addresses of places: as a `fn` value, it may be stored and returned anywhere.

### Untagged unions

<!-- context:
struct Color { r: f32, g: f32, b: f32, a: f32 }
struct DepthStencil { depth: f32, stencil: u32 }
fn main {} {}
-->
```ctx
extern union ClearValue { color: Color, depth_stencil: DepthStencil }

fn depth_of {} -> f32 {
    let v = ClearValue{ color = Color{ r = 1.0, g = 0.0, b = 0.0, a = 1.0 } }
    return v.depth_stencil.depth          // the same bytes, read as another field
}
```

1. `extern union Name { field: T, ... }` declares C's union: every field starts at offset 0. Its size is its largest field's, rounded up to its largest alignment, and its alignment is its largest field alignment, as in C. It can't have generic parameters.
2. It has no tag, so it can't be matched (§8, Match) or taken apart with `let … else`. A field is read and written as a struct's is (`v.color`, `v.color = c`, `p.color` through a pointer), and is a place as a struct field is (§11). Which field holds a meaningful value is for the program to know, as in C: reading a field other than the one last written reads the same bytes as that field's type.
3. A literal sets exactly one field, and the rest of the bytes are zero.
4. Its zero value is every byte zero, if every field type has a zero value (§11, Initialization).
5. A const can't hold one (§14).
6. Two fields of one extern union are the same place for §3.1, and so is everything in them: both start at its first byte, so `&v.color` and `&v.depth_stencil`, or `&v.color.r` and `&v.depth_stencil.stencil`, given to `mut` fields of one call overlap, an error unless the callee uses them apart (§3.1, rule 8). Which bytes each covers isn't compared: that is the target's layout, where a pointer or a `usize` is 4 or 8 bytes, and a program checks the same on every target. Within one field, places compare as a struct's do: `&v.color.r` and `&v.color.g` don't overlap. A value read from a field is derived from whatever the union is (§14).
7. For a union of the language's own, which says which variant it holds, use `union` (§8).

### Slices

A slice is a view of `len` consecutive `T`s that it doesn't own. Slices are built in because they are a shape of memory, like arrays and pointers; what to do with memory (allocating, growing, hashing, text) is left to the standard library.

1. `s.len` is the number of elements, a `usize`. `s.ptr` is a `*T` for a `[]T` and a `*mut T` for a `[]mut T`, pointing to the first element. Neither is a place. The `ptr` of an empty slice is unspecified and must not be dereferenced, except a string literal's view, whose `ptr` points to its hidden zero (§11, Literals).
2. `s[i]` is the element at `i`, bounds-checked: an `i` below 0, or `i >= s.len`, panics. `i` is an integer of any type, as for an array (Arrays, rule 1). It is a place through a deref (§11), mutable only for a `[]mut T`. `(s.ptr + i).*` is the same element without the check; `s.ptr[i]` is an error (Pointers, rule 5).
3. `s[lo..hi]` is the slice of elements `lo` up to but not including `hi`, of `s`'s type. `lo` defaults to 0 and `hi` to `s.len`, so `s[..]` is `s`. `lo > hi` or `hi > s.len` panics, and so does a bound below 0 (`range -1..2 out of bounds for length 3`). `lo` and `hi` are integers of any type, each its own, as an index is (Arrays, rule 1).
4. `a[lo..hi]` on an array place `a` means `(&a)[lo..hi]`, and on a `*[N]T` or `*mut [N]T` it slices the array it points to. The result is `[]mut T` if the place is mutable (§11), `[]T` otherwise.
   - An array const, or an array reached by fields and array indexes from a const, may also be sliced. The result is always `[]T`, backed by immutable static storage (§14), with the same bounds checks. No array is copied to make the view. This does not make the const a place: `&C` and `&C[i]` remain errors.
   - An array literal where a `[]T` is expected is a view of its array, in static storage or in a hidden local (§11, Literals, rule 4).
5. `@slice(p, n)` makes the slice of `n` elements starting at pointer `p` (§13). It isn't checked: it is one of the unchecked operations (§13).
6. Two slices compare with `==` by their contents, their lengths and then their elements, where the element type has `==` (§11, Expressions, rule 5), and `@hash` hashes them the same way (§13, Hashing). Whether two slices are the same memory is a comparison of their `ptr`s and `len`s.

## 13. Builtins

1. A name starting with `@` is a compiler builtin. User code can't declare such names.
2. `@name(...)` is always a builtin call, never generic application (§9). The parentheses are required, even with no arguments.
3. Each builtin has the signature below. Type arguments always come before value arguments, so the builtin's name alone says whether each argument is parsed as a type or an expression. Only `@fmt` takes any number of arguments.
4. An unknown builtin, or a call with the wrong number of arguments, is a syntax error.
5. The type argument of `@as`, `@trunc`, `@cast`, `@round`, `@saturate` or `@round_saturate` may be `_`: the type expected where the call appears (§11 Literals), or its payload if that is optional. In `Gl1_1{ clear = @cast(_, p) }` it is the field's type, and in `let n: i32 = @as(_, big)` the local's. It is an error where nothing expects a type, as in `let n = @as(_, big)`. `_` is a type nowhere else.
6. What earns a builtin: it takes a type or a field's name as an argument (`@size_of(T)`, `@offset_of(T, f)`, `@as(T, x)`); or it needs what only the compiler knows, as a type's layout, the source's text or position, a format string checked while compiling, or a bound function's record (`@panic`, `@expect`, `@require`, `@fmt`, `@record_size`); or it is an unchecked primitive (`@cast`, `@slice`); or it is an arithmetic operation in call form whose operands widen as an operator's do (`@min`, `@max`, `@clamp`). An operation on two operands with an operator's rules is an operator instead (`<<%`, §11), and everything else is a function in std (§17).

| Signature | Result | Meaning |
|---|---|---|
| `@size_of(T)` | `usize` | The size of `T` in bytes. |
| `@align_of(T)` | `usize` | The required alignment of `T`. A power of two. |
| `@offset_of(T, f)` | `usize` | The offset in bytes of field `f` of struct `T` from its start, as C's `offsetof`: 0 for an extern union's. `f` is a field's name. |
| `@as(T, x)` | `T` | Converts number `x` to numeric type `T`. To an integer type it panics if the value isn't representable in `T`, unless an `ifoverflow` covers it (§11, Overflow): a float rounds toward zero first, and NaN and the infinities never are. To a float type it never panics, and no `ifoverflow` covers it: an integer and an `f64` round to the nearest value of `T`, an `f64` past `f32`'s range gives an infinity of its sign (`@as(f32, 1e300)` is `inf`), and NaN stays NaN; `math::is_finite` tells. Also converts between an enum and an integer type (§12, Enums), and between a distinct type and its base, at no cost (§12, Distinct types), and a `bool` to an integer type: `false` is 0 and `true` 1, so it never panics, and no `ifoverflow` covers it. Not a `bool` to a float type, nor an integer to a `bool`. |
| `@trunc(T, x)` | `T` | Converts integer `x` to integer type `T`, keeping the low bits. |
| `@cast(*U, q)`, `@cast(*mut U, q)`, `@cast(extern fn{C} -> R, q)` | the target | Reinterprets `q`, a pointer or a C function pointer (§12), as a pointer or a C function pointer. Unchecked, except that a `*T` can't be cast to a `*mut U`, and `q` can't be optional: check it for `null` first. |
| `@slice(p, n)` | `[]T`, or `[]mut T` for a `*mut T` | The slice of `n: usize` elements starting at pointer `p: *T`. Unchecked. |
| `@addr(q)` | `usize` | The address of pointer `q` as an integer. |
| `@hash(x)` | `u64` | A hash of `x` that equal values share, for any type with `==` that holds no float (Hashing, below). |
| `@min(a, b)`, `@max(a, b)` | the operands' one type | The smaller, or the larger, of two numbers (Smallest, largest and clamped, below). |
| `@clamp(x, lo, hi)` | the operands' one type | `x`, or `lo` if `x` is below it, or `hi` if `x` is above it. Panics unless `lo <= hi`. |
| `@round(T, x)` | `T` | Float `x` as integer type `T`, rounded to the nearest integer, a halfway case to the even one. Panics if that isn't representable in `T`, as `@as` does, unless an `ifoverflow` covers it (Rounding and saturating conversions, below). |
| `@saturate(T, x)` | `T` | Number `x` as integer type `T`, a float rounded toward zero as `@as` rounds it, but the nearest value of `T` where `@as` would panic: `T`'s minimum below its range, its maximum above, and 0 for NaN. Never panics. |
| `@round_saturate(T, x)` | `T` | Float `x` as integer type `T`, rounded as `@round` rounds and clamped as `@saturate` clamps. Never panics. |
| `@panic()`, `@panic("reason")` | none | Stops the program. Never returns. It ends a path for return and assignment checks. The reason must be a string literal. The program's `#panic` fn reports it with the panic's location (§15, Entry point), so no capability is needed. |
| `@fmt("format", args...)`, `@fmt(put, "format", args...)` | a `fmt::Writer(E)`; `E!` | Makes text, a writer, which a sink fn takes, or writes it through a put at once (below). |
| `@expect(t, c)` | `bool` | A test's check (Checks, below): `c`, a condition, after a failure is reported through `t`, a `*mut Test`, if it doesn't hold. |
| `@require(t, c)` | nothing | A check that a test can't go on without (Checks, rule 6): as `@expect(t, c)`, and the test ends there if `c` doesn't hold. A statement. |
| `@atomic_load(p)` | `T` | The `T` that `p: *T` (or `*mut T`) points to, read atomically (Atomics, below). Also `_relaxed` and `_acquire`. |
| `@atomic_store(p, value)` | none | Stores `value` through `p: *mut T` atomically. Also `_relaxed` and `_release`. |
| `@atomic_exchange(p, value)` | `T` | Stores `value` through `p: *mut T` and gives the value it replaced, in one step. Also `_relaxed`, `_acquire`, `_release` and `_acquire_release`, as the next three. |
| `@atomic_compare_exchange(p, expected, desired)` | `?T` | Stores `desired` through `p: *mut T` if it holds `expected`, in one step: `null` if it stored, else the value it found. |
| `@atomic_add(p, value)`, `@atomic_subtract(p, value)` | `T` | Adds `value` to, or subtracts it from, the integer `p: *mut T` points to, in one step, wrapping as `+%` does; gives the value before. |
| `@fence()` | none | Orders the memory accesses around it, without one of its own. Also `_acquire`, `_release` and `_acquire_release`. |
| `@record_size(run)` | `usize` | Only of a function value its fn lends: the size of its record (§15, Tasks, rule 5). |
| `@record_copy(run, into)` | `fn{ record: *mut u8, result: *mut u8 }` | Only of a function value its fn lends: copies its record into `into`, a `[]mut u8`, and gives the fn that runs the copy (§15, Tasks, rule 5). |

### Hashing

<!-- context:
use std::{arena, map}
fn main {} {}
-->
```ctx
struct Cell { x: i32, y: i32 }

fn slot_of { cell: Cell, buckets: []u32 } -> u64 {
    return @hash(cell) % buckets.len                               // equal cells, equal hashes
}
fn cells { mut heap: arena::Arena } {
    let mut seen = map::make(Cell, bool){ realloc = arena::alloc, &heap }   // std's map hashes its keys this way
}
```

1. `@hash(x)` is a `u64` for a value of any type that has `==` (§11, Expressions, rule 5) and holds no float. Two values that are `==` have the same hash: that is what it is for. It is derived as `==` is, from the parts `==` compares and no others, so it never reads padding, a slice is hashed by its length and its elements, and a pointer, which has `==` only at the top, by its address.
2. A float has no `@hash`, alone or inside a value: a NaN equals nothing, itself included, so a key that held one could never be found again, and `-0.0 == 0.0` though their bits differ. The error names the part and says to hash the bits, which `math::f32_to_bits` and `f64_to_bits` give: equal bits are equal, a NaN's too.
3. The hash depends only on the value: it is the same in a const (§14), under `ctxc interp` and in the compiled program, and in every run. It is not a format: another version of ctxc may compute another, so it isn't stored in a file. It is FNV-1a's step over the parts as 64-bit words, a slice's length before its elements and a union's variant before its fields, then stirred so that every bit depends on all of them; good for a table, not against an attacker who chooses the keys.
4. In a generic function `@hash` takes a value whose type has a parameter in it, as `==` does, which requires `@hash` of the type each use gives the parameter (§9, rule 6). So std's `map::make(K, V)` (§17) keys a map by any such `K` without a function written for it; `map::new` takes the caller's hash and equality instead.

### Smallest, largest and clamped

<!-- context:
struct Line { width: i32 }
fn sizes { want: usize, buf: []u8, at: usize, widest: i32, line: Line, level: i32, delta: i32, t: f64 } {
    ...
}
fn main {} {}
-->
```ctx
let n = @min(want, buf.len - at)                  // the smaller of two usizes
let widest = @max(widest, line.width)
let level = @clamp(level + delta, 0, 100)         // 0 if below, 100 if above
let t = @clamp(t, 0.0, 1.0)
```

1. `@min(a, b)` and `@max(a, b)` take two numbers, integers or floats, of one type after widening, as arithmetic's operands do (§11, Expressions, rule 1), since the result is one of them: an `i32` and a `u8` are compared as `i32`s, an integer literal takes the other operand's type, and a const's name converts where its value fits (§11, Widening, rule 7). Two types neither of which widens to the other, as `i32` and `u32` or an integer and a float, are an error: convert one with `@as`. The result has that one type, a distinct type's included (§12). Enums, pointers and `bool` have no order (§12, Enums).
2. Each operand is evaluated once, `a` first. Where the two are equal the result is `a`.
3. For floats, if either operand is NaN the result is NaN, so a NaN isn't lost in a chain of them; C's `fmin` and `fmax`, which give the other operand instead, are `math::fmin` and `math::fmax` (§17). `-0.0` and `0.0` are equal, so `@min(-0.0, 0.0)` is `-0.0`, the first, and `@max(-0.0, 0.0)` is too.
4. `@clamp(x, lo, hi)` takes three numbers: each of `lo` and `hi` pairs with `x` as rule 1's operands do, and all three are converted to the wider of the two types that gives, which is the result's. They are evaluated once, in that order. The result is `lo` if `x < lo`, `hi` if `x > hi`, and `x` otherwise, so a NaN `x` gives NaN and `@clamp(-0.0, 0.0, 1.0)` is `-0.0`.
5. `@clamp` panics unless `lo <= hi`, with `@clamp: the low bound is above the high bound`, and for floats, where a NaN bound fails that test too, `... or one of them is NaN`. Two integer literals out of order are an error while compiling, which says to swap them.
6. They are written with comparisons, so they cost what the `if` by hand costs, give the same value in a const (§14), and never call the C library.
7. They are builtins, though a generic function can order two values of its `T` (§9, rule 6), because their operands widen as an operator's do, either one to the other: the arguments of a generic function's `T` have the type of the first of them, and the rest must widen to it. As builtins they also report two literal bounds out of order while compiling, and a panic gives the line of the `@clamp`, not one in std. For a type without an order, std's `cmp::min_by` and `cmp::max_by` take the order as a function (§17).

### Rounding and saturating conversions

<!-- context:
fn convert { x: f64, r: i32, noise: i32, out: []mut i16, i: usize, sample: f64 } {
    ...
}
fn main {} {}
-->
```ctx
let step = @round(i32, x * 16.0)                  // nearest; panics past i32, as @as would
let px: u8 = @saturate(_, r + noise)              // an i32 clamped to 0..=255
out[i] = @round_saturate(i16, sample * 32768.0)   // rounded and clipped, never a panic
```

`@as(T, x)` to an integer type rounds a float toward zero and panics if the value isn't representable. These three round to the nearest integer, or give the nearest value of `T` instead of panicking, or both:

| | toward zero | to nearest, a half to even |
|---|---|---|
| panics, or `ifoverflow` | `@as(T, x)` | `@round(T, x)` |
| clamps to `T`'s range | `@saturate(T, x)` | `@round_saturate(T, x)` |

1. `T` is an integer type: not a float type, an enum or a distinct type. `x` is an `f32` or an `f64` for `@round` and `@round_saturate`, where an integer is an error that names `@as` and `@saturate`; `@saturate` takes an integer of any type as well.
2. **Rounding** is to the nearest integer, and a value halfway between two goes to the even one: 0.5 gives 0, 1.5 and 2.5 give 2, -0.5 gives 0, -2.5 gives -2. It is IEEE 754's default rounding, what a float operation itself does, and unlike `math::round`, C's, which takes halfway cases away from zero. An `f32` is rounded as the `f64` of the same value, so nothing is rounded twice.
3. `@round(T, x)` then converts as `@as` does: a result that isn't a value of `T` panics with `@as`'s message (`@as: 3000000000.0 is not representable in i32`, which shows the rounded value), and NaN and the infinities always do. An `ifoverflow` covers it as it covers `@as` (§11, Overflow).
4. **Saturating** gives the nearest value of `T`. For a float: 0 for NaN, `T`'s maximum for a value above it and for the infinity, `T`'s minimum for a value below it and for the negative infinity (0 for an unsigned `T`), and otherwise the value rounded toward zero by `@saturate`, as `@as` rounds, or to nearest by `@round_saturate`. For an integer: `T`'s minimum or maximum where `x` is outside its range, `x` otherwise. `@saturate(u8, 300)` is 255, `@saturate(u8, -3)` is 0, and `@saturate(i64, x)` of a `u64` above `i64`'s maximum is that maximum.
5. The saturating conversions never panic and overflow nothing, so an `ifoverflow` doesn't cover them and one over them alone is an error (§11, Overflow, rule 4).
6. All three give the same value while compiling (§14) and when the program runs, and call no C function: rounding is two float additions, which round as rule 2 says in every float operation.
7. They are builtins because no generic function (§9) could be written for them. Of its parameter `T` a function may ask only `==`, `@hash` and an order (§9, rule 6), and these need more: a conversion to `T`, where `@as(T, x)` takes a numeric type and a parameter isn't one; `T`'s smallest and largest values, which nothing names; and for `@round` an `ifoverflow` at the call, which covers operations written before it and never what a called function does (§11, Overflow, rule 1).

### Formatting

<!-- context:
use std::{Io, alloc, arena, fmt, io, utf8}
type Heap = arena::Arena
struct Span { at: u32 }
struct Checker { heap: *mut Heap, errors: u32 }
fn message { c: Checker } -> utf8::Builder(Heap) { return utf8::builder{ realloc = arena::alloc, heap = c.heap } }
fn error { mut c: Checker, at: Span, msg: utf8::String } { c.errors = c.errors + 1 }
namespace date {
    struct Date { year: u32, month: u32, day: u32 }
    fn write_iso(E: error) { put: fmt::Put(E), d: Date } -> E! { return @fmt(put, "{}-{:02}-{:02}", d.year, d.month, d.day) }
}
fn main {} {}

fn errorf { mut c: Checker, at: Span, msg: fmt::Writer(alloc::Error) } {
    let mut b = message{ c }
    try! utf8::push_fmt{ &b, text = msg }
    error{ &c, at, msg = utf8::view{ b } }
}
fn report { mut io: Io, mut c: Checker, mut b: utf8::Builder(Heap), at: Span, line: u32, col: u32, msg: []u8, name: []u8, kind: []u8, count: u32, flags: u32, ratio: f64, d: date::Date, mark: u32 } -> alloc::Error! {
    ...
}
-->
```ctx
try utf8::push_fmt{ &b, text = @fmt("{}:{}: error: {}", line, col, msg) }      // into a Builder
errorf{ &c, at, msg = @fmt("no variant `{}` in {}", name, kind) }               // a writer, passed on
io::print_fmt{ &io, text = @fmt("{:<16}{:>8}  {:08x}  {:.3}\n", name, count, flags, ratio) }  // specs (rule 12)
try utf8::push_fmt{ &b, text = @fmt("due {} at {}", date::write_iso{ d, _ }, utf8::write_char{ c = mark, _ }) }
```

`@fmt` turns a format and its arguments into text, a **writer**; a **sink** is an ordinary fn that takes a writer and gives it somewhere to put the bytes. A writer of a type of the program's own is a fn of a put and the value, written once for every sink:

<!-- context:
use std::{Io, fmt, io}
fn main {} {}
-->
```ctx
namespace geo {
    struct Point { x: i32, y: i32 }

    fn write_point(E: error) { put: fmt::Put(E), p: Point } -> E! {  // how a Point reads, to any sink
        return @fmt(put, "({}, {})", p.x, p.y)
    }
}

// A sink of the program's own: standard error, with a prefix.
fn warn_fmt { mut io: Io, text: fmt::Writer(error()) } {
    io::eprint_fmt{ &io, text = @fmt("warning: {}\n", text) }
}

fn show { mut io: Io, p: geo::Point } {
    io::println_fmt{ &io, text = @fmt("at {}", geo::write_point{ p, _ }) }
    warn_fmt{ &io, text = @fmt("{:?} is off the map", p) }       // derived text (rule 7a)
}
```

1. std declares two types (§17, `fmt`): a **put**, `fmt::Put(E)`, `&fn{ bytes: []u8 } -> E!`, where bytes go, and a **writer**, `fmt::Writer(E)`, `&fn{ put: Put(E) } -> E!`, text waiting for a put. `E` is the error set of the put the writer is given (§8, Errors): `alloc::Error` for a Builder's, and the empty set, `error()`, for a sink that records failure itself, as `Io`'s does.
2. `@fmt("format", args...)` is a `fmt::Writer(E)`: called with a put, it writes its text through it. Its type is the type expected where it appears (§11, Literals), which must be a `fmt::Writer(E)`, and its `E` is that type's; without one, as in `let w = @fmt(...)`, it is an error. The format must be a string literal of valid UTF-8. Its text is written as it is, except for holes, which take the remaining arguments in order; their numbers must match. A hole is `{}`, or `{:spec}` with a spec that says how its value is laid out (rule 12), or `{:?}` (rule 7a). `{{` and `}}` stand for `{` and `}`. The arguments are evaluated once, at the `@fmt`, in order. The writer copies them as a bind does (§4), and holds what they hold: the places their bound functions hold (§3.1), and what they are derived from (§14), so it can't outlive any of them.
3. `@fmt(put, "format", args...)`, with a `fmt::Put(E)` first, writes through `put` at once and is that call's result, an `E!`: the writer made and called in one step. A format is always a string literal and a put never is, so the first argument says which form a call is. The put and the places the arguments' bound functions hold are one call's mut references (§3.1): `@fmt(utf8::push_bytes{ &b, _ }, "{}", w{ &b, _ })` is an error. Like any call's result it must be used (§11.6), and `try @fmt(put, ...)` is a statement as `try` of a call is.
4. Calling a writer passes each piece's bytes to the put, in order, and stops at the first failure. The result is `ok`, or that failure, after which the put has had the pieces before it. A writer is short for the calls it stands for: an `@fmt` passed straight to a sink fn, and `@fmt(put, ...)`, cost the calls of the put and of the pieces' writers, and nothing more.
5. **The language writes text and the compiler's types,** for every sink, with nothing for a sink to declare:
   - the format's text, and a `strlit` (§12), a string literal, a `[]u8` or a `[]mut u8`, as their bytes;
   - a `cstr`, as its bytes;
   - an integer, in decimal, or as its spec says;
   - an `f32` or `f64`, as its float text (rule 13), or as its spec says;
   - a `bool`, as `true` or `false`;
   - an error (§8, Errors), as its full name and its payload, `{ field = value, ... }`, each value as rule 11 writes it: `parse::bad_digit{ at = 3 }`.

   The types are those the body settles, after integer literals take their defaults (§11, Literals). The digits come from std's `fmt` functions (§17, `fmt`), which the compiler calls by path, as it calls `test::check`.
6. **A writer** in a hole, a `fmt::Writer(E)` value, is called with the same put: a nested `@fmt(...)`, or a fn bound with everything but its put (§4), as `geo::write_point{ p, _ }`. This is how anything that isn't the compiler's is written, and the writer is named at the hole. A function in a hole that isn't a writer of the `@fmt`'s `E` is an error that says so.
7. **Anything else** in a `{}` is an error that says what to write:
   - for a struct whose one field rule 5 writes, that field, as a safe fix (§21): `name.bytes` for a struct whose one field is `bytes`;
   - for a distinct type (§12), with or without a spec, its writers, as for a struct, and `@as(T, d)` for its base `T`, which rule 5 then writes, each a suggestion. It isn't written as its base: a distinct type is named apart from its base, so that an id, a count or a unit doesn't read as a plain number, as `data::Id` read `8193` where `#2001` was meant;
   - otherwise a writer: the error names each fn of the program whose context is a put and a value of the type, as the writer piece to write at the hole (`geo::write_point{ p, _ }`), each a suggestion, and picks none;
   - or `{:?}` (rule 7a). An enum converts to an integer with `@as`, and an optional gives a value with `ifnull`, which the error says too.

   `{}` of a struct is never written in a form its author didn't ask for: what a value reads as is a writer's, or the language's, by name at the hole.

7a. **`{:?}` writes derived text** (rule 10) of any value: `geo::Point{ x = 1, y = 2 }`, `Shape::dot{}`, `Color::green`, each part by rule 5, or from its own parts. `?` is a spec of its own and takes no other part: `{:>8?}` is an error.
8. **A sink is an ordinary fn** that takes a `fmt::Writer(E)` and calls it with a put of its own. The destination is the fn named at the call, and a type offers as many as it has destinations: `Io`'s standard output and standard error are two fns, `io::print_fmt` and `io::eprint_fmt`, not two types. Nothing marks a sink: any fn that takes a writer is one, so a program's logger, a test's capture and a library's label are written as std's are (§17, `io` and `utf8`).
9. **A writer of a type** is a fn whose context is a put and the value, generic over the put's error set, as `geo::write_point` above. It is written once and serves every sink, because every sink gives a put of the same type.
10. **Derived text.** Where the compiler writes a value itself (rule 11) or a hole asks for it (rule 7a), a value is written from its parts, each by rule 5 if the language writes it, and otherwise from its own parts:

    | Type | Written | |
    |---|---|---|
    | a struct | `geo::Point{ x = 1, y = 2 }` | its name with its namespaces and without generic arguments, then its fields in order; `Empty{}` without fields |
    | a union | `Shape::circle{ r = 1.5 }`, `Shape::none` | its name, the variant's, and the variant's fields as a struct's; `Shape::dot{}` for an empty payload |
    | an enum | `Color::green` | its name and the variant's |
    | an optional | `null`, or its value | |
    | an array or a slice | `[1, 2, 3]`, `[]` | its elements in order; a `[]u8` is its bytes as text (rule 5) |
    | a distinct type | as its base | |
    | anything else | `_` | a pointer, which a value's text doesn't follow, a `?*T` that isn't null, a function, a capability and an extern union |

    The text is for a person or a model reading a failure, not a format to parse back: a string is its bytes without quotes. No writer is looked for: a value reads the same in every program.
11. **Where the compiler writes a value itself,** a field of an error's payload (rule 5), the error an entry point or a test returns (§15, Entry point, rule 4; §20), or a side of an `@expect`'s or a `@require`'s comparison (Checks, below), it writes the compiler's types by rule 5 and any other type as derived text (rule 10).
12. A **spec** lays out an integer, a float or text in a hole:

    ```text
    hole      := '{' '}' | '{' ':' spec '}' | '{' ':' '?' '}'
    spec      := [align] ['0'] [width] ['.' precision] [base]     // in this order, and not empty
    align     := '<' | '>' | '^'
    width     := 1 to 255, in decimal, without a leading 0
    precision := 0 to 30, in decimal
    base      := 'x' | 'X' | 'b' | 'o'
    ```

    | Spec | Value | Written |
    |---|---|---|
    | `{:>8}`, `{:8}` | 42 | `      42` |
    | `{:<8}`, `{:^8}` | 42 | `42      `, `   42   ` |
    | `{:<8}`, `{:8}`, `{:>8}` | `"abc"` | `abc     `, `abc     `, `     abc` |
    | `{:06}` | -42 | `-00042` |
    | `{:x}`, `{:X}`, `{:08x}`, `{:b}`, `{:o}` | 255 | `ff`, `FF`, `000000ff`, `11111111`, `377` |
    | `{:.3}`, `{:.0}`, `{:8.2}`, `{:08.2}` | 3.14159 | `3.142`, `3`, `    3.14`, `00003.14` |

    - `width` is the least number of characters the hole writes. A shorter value is padded with spaces, at its right for `<`, its left for `>`, both sides for `^` (the odd one at the right); without one of these a number is at the right and text at the left. A longer value is written whole. Text's characters are its bytes that don't continue a UTF-8 sequence, so valid text's code points.
    - `0` pads a number with zeros instead, between its sign and its digits. It needs a width, and takes no alignment. An infinity and a NaN are padded with spaces.
    - `.precision` writes a float with that many digits after the point and never in exponent form, rounded to the nearest such number, a value exactly halfway to the even digit: `{:.1}` of 0.25 is `0.2`, and of 0.35, which as a float is a little under, `0.3`. Without digits there is no point: `{:.0}` of 2.5 is `2`. The sign is the value's, so `{:.2}` of -0.001 is `-0.00`. An infinity and a NaN are `inf`, `-inf` and `nan`.
    - `x`, `X`, `b` and `o` write an integer in hexadecimal, with `a` to `f` or `A` to `F`, in binary or in octal, without a prefix. A negative integer is written as the bits of its type, so `{:x}` of an `i8`'s -1 is `ff` and of an `i32`'s `ffffffff`.
    - The argument is an integer, an `f32` or `f64`, or text: a string literal, a `strlit`, a `[]u8` or `[]mut u8`. A width and an alignment apply to all of them, `0` to the numbers, a precision to the floats and a base to the integers. Any other spec, and a spec on any other argument (a `bool`, an error, a writer, a distinct type: rule 7), is an error that says which part doesn't apply and what to write: ``` `{:.2}` has a precision, which is a float's digits after the point, and this argument is an i32: drop the precision, or convert the argument with `@as(f64, ...)` ```. A spec that isn't one is an error that gives the grammar; `{:0}` and `{:<08}` have errors of their own, and so has a `{x}`, which says a spec comes after a colon.
    - The language lays out a hole with a spec through std's `fmt` functions (§17, `fmt`), with the value in one of its structs of the value and its `fmt::Spec`: `fmt::Int` for a signed integer (its value as an `i64`), `fmt::Uint` for an unsigned one and for any integer in another base (as a `u64`), `fmt::F64`, `fmt::F32`, and `fmt::Text` for text (its bytes). Every sink has specs, a program's own as much as std's, with nothing to declare.
13. **A float's text**, as the language writes an `f32` or `f64` in a hole without a precision: the shortest decimal digits that read back as the same value of its type (`utf8::parse_f32` or `parse_f64`), so an `f32`'s 0.1 is `0.1`. A value from 1e-4 up to, not including, 1e16 in size is written plainly with a point, and a whole number ends in `.0`: `100.0`, `0.001`, `1234567.0`, `-2.5`. Outside that it is in exponent form, a digit, the others after a point if there are any, `e`, a sign and at least two digits: `1e+16`, `1.5e-05`, `3.4028235e+38`. Zero is `0.0` or `-0.0`, and the rest are `inf`, `-inf` and `nan`. It is Python's `repr` of a float, for an `f32` over its own digits. The text is one C function's (`ctxc/rt/ctxfloat.c`) in a compiled program and under `ctxc interp`, so the two agree; a const can't write a float (§14, rule 1).

### Checks

<!-- context:
use std::{Test, slice}
struct Row { name: []u8 }
namespace cfg_tests {
    #test
    fn reads { mut t: Test } {
        let text: []u8 = "seventeen letters"
        let name: []u8 = "x"
        let rows: []Row = []
        ...
    }
}
-->
```ctx
@expect(&t, text.len == 42)                       // cfg.ctx:9: fail: cfg_tests::reads: text.len == 42: 17 == 42
@expect(&t, slice::eq_bytes{ a = name, b = "x" }) // cfg.ctx:10: fail: cfg_tests::reads: slice::eq_bytes{ a = name, b = "x" }
@require(&t, rows.len > 0)                        // cfg.ctx:11: fail: cfg_tests::reads: required: rows.len > 0: 0 > 0
@expect(&t, rows[0].name == "bastila")            // not reached without a row: the test ended at line 11
```

1. `@expect(t, c)` is a test's check (§20): `t` is a `*mut Test`, as `&t` for a test's `mut t: Test`, and `c` a condition, a `bool`. Its value is `c`'s, which may be dropped: `@expect(&t, c)` is a statement too. It never panics and never returns from the function: a check that doesn't hold is noted and written, and the test goes on. A test whose next lines need what was checked uses `@require` (rule 6), not `if not @expect(&t, c) { return }`, which is easy to leave out.
2. If `c` doesn't hold, one line goes to standard error: `FILE:LINE: fail: NAME: TEXT`, where FILE and LINE are the `@expect`'s, NAME is the running test's, and TEXT is `c` as it is written, on one line. If `c` is a comparison, `a == b`, `!=`, `<`, `<=`, `>` or `>=`, the line goes on with `: `, the value of `a`, the operator and the value of `b`: `text.len == 42: 17 == 42`. Each side is evaluated once, the left one first, and the comparison is of those two values, as it would be without the `@expect`. Any other condition, `a and b`, a call, an `is`, has its text alone: to see a value, compare it.
3. A side's value is written as the language writes its type, or as its derived text (Formatting, rules 5, 10 and 11): `Point{ x = 1, y = 2 }`, `Kind::char`, `null`, `[1, 2]`. A side that is `null` is written `null`, and a string is its bytes without quotes. No writer is looked for, so a side reads the same in every program. In a generic fn, a side whose type has a parameter in it is written as its type in each instance says.
4. A check is counted through `t`, and one that didn't hold is noted there: a test that makes none fails (§20, rule 3), and the summary of a run says how many its tests made (§20, rule 9). Only code that holds a `Test` can check, so a build that isn't a test build never runs one.
5. It is a builtin because no function could be: the report is of where the check is, of its condition's text and of both sides of a comparison inside that condition, which only the compiler has, and a function is given values, with no position and no source. A function taking the two sides apart, `expect_equal{ &t, a, b }`, would still lack the position, and one for each operator and each shape of condition is the assertion library this replaces. Everything else is std's: the builtin calls `test::check{ &t, held, file, line, text }` (§17, `test`), which counts the check and starts the line, and writes the sides as Formatting, rule 11, says, through std's `io::write_err`.
6. `@require(t, c)` is the check a test can't go on without. It takes what `@expect` takes and checks as it does (rules 2 to 4): one that holds is a check the test made, and nothing more. If `c` doesn't hold, its line is an `@expect`'s with `required: ` before TEXT, `FILE:LINE: fail: NAME: required: TEXT`, with both sides after it for a comparison, and then **the test ends**: nothing after the `@require` runs, whether it is in the test or in a function the test passed its `Test` to. The lines of the test's earlier checks are already written, and it is counted once, as a failed test (§20, rule 3).
7. How a `@require` is used, and what follows it:
   - It is a statement and has no value: `let held = @require(&t, c)` and `if not @require(&t, c) { ... }` are errors. A value could be read and then ignored; `@expect` is the check that has one.
   - The test ends in every build and under every runner, so after the statement `c` held: what `c` narrows when true holds from there to the end of the enclosing block, and the bindings of an `is` in it are declared, as after `if not c { return }` (§8, Optional, rule 5; §8, Is, rule 6). `@require(&t, row != null)` makes a `let row: ?Row` its `Row` in the lines below. The checker knows nothing else from it: the code after a `@require(&t, false)` is checked as code that runs.
   - The test ends by its process ending: std's `test::stop` (§17, `test`) writes out what the thread holds for standard output, and exits with code 1. No `defer` runs, in the test or in its callers (§11, Defer, rule 5), and its tasks aren't waited for. What a test must undo outside its process, such as a file it made, it removes before the `@require`, or leaves for its next run to replace.
   - Under std's runner each test has a process of its own (§20, rule 7): the test ends alone, the runner prints its lines and counts it failed, and the other tests run. A `#test_main` fn that runs tests in its own process with `test::run_here` (§20, rule 11) ends with the test: the line is written, the exit code is 1, and the tests after it don't run.
8. `@require` is a builtin for `@expect`'s reason (rule 5): the same position, text and sides, which no function is given. The rest is std's here too: it calls `test::require{ &t, held, file, line, text }`, which is `test::check` with the word `required: `, writes the sides, and then calls `test::stop{ &t }`, with a `Test` that the compiler supplies as it does a panic fn's capabilities (§15, Entry point, rule 6). A `Test` may end its own test and nothing else: `test::stop` and `test::skip` (§20, rule 5) are the two functions that do.
9. **A check in a function the test called.** A check that doesn't hold says where it is, and that isn't which of the test's calls reached it. So under its line, a check in a function other than the test fn has the calls that led there (§15, Call paths), innermost first, up to the test fn, each as two spaces and `called from NAME (FILE:LINE:COL)`: the function that made the call, and where. A check in the test fn itself has none, and neither has one in a test build without call paths (§15, Call paths, rule 7). The lines follow the shapes of a panic's path: `called from NAME (FILE)` where the position isn't known, `called from C code (no position)`, `started from NAME (FILE:LINE:COL)` for a check in a task on a worker, and `... N more frames` in a long one. std writes them: after the failure's line the builtin calls `test::write_callers{ &t }` (§17, `test`), with a `Test` the compiler supplies, as for `test::stop`.

   ```text
   lib/formats/table_test.ctx:8: fail: twoda_tests::reads_rows: a.cells[i] == b.cells[i]: 3 == 4
     called from twoda_tests::same_row (lib/formats/table_test.ctx:15:9)
     called from twoda_tests::reads_rows (lib/formats/table_test.ctx:31:5)
   ```

### Atomics

<!-- context:
use std::{Threads, thread}
struct Shared { count: u32 }
struct Job { done: u32 }
struct Slot { state: u32 }
fn work { mut threads: Threads, mut shared: Shared, job: *mut Job, mut slot: Slot } {
    ...
}
fn main {} {}
-->
```ctx
let before = @atomic_add_relaxed(&shared.count, 1)
while @atomic_load_acquire(&job.done) == 0 { thread::yield_now{ &threads } }
match @atomic_compare_exchange_acquire_release(&slot.state, 0, 1) {
    null => {}                            // it was 0, and is 1 now
    some{ value } => {}                   // another thread got there first: value is what it found
}
```

1. An atomic reads or writes a `T` through a pointer in one step, which no other thread's access to it divides: an integer type, `bool`, an enum (as its base type), a pointer or a `?*T`. `@atomic_add` and `@atomic_subtract` take an integer type only. A generic function's parameter's type takes every atomic, and each use of the function must then give it a type the atomic takes (§9, rule 6); the error names the atomic as written and the type. Every other access to the same memory while threads share it must be atomic too, or the program has a data race, which is undefined behaviour, as C's.
2. The name gives the **order**, C11's memory orders: an atomic without a suffix is sequentially consistent, and one with `_relaxed`, `_acquire`, `_release` or `_acquire_release` after its name has that order, as `@atomic_load_acquire(p)`. The order is part of the operation, not a value, so only the ones it can have exist: a load can't release, nor a store acquire, so there is no `@atomic_load_release` or `@atomic_store_acquire`, and a fence is never relaxed. A failed compare and exchange orders as a load of the same order, without its release.
3. Values are checked as an assignment's: an integer literal takes `T`, and what `@atomic_store`, `@atomic_exchange` and `@atomic_compare_exchange` store can't hold a local's address (§14, Escape check), as a store through a pointer can't; and a function's contract says what it keeps that way, where its pointer points, as it does for `p.* = v`, so its caller is held to it. What `@atomic_load`, `@atomic_exchange` and `@atomic_compare_exchange` give holds what their pointer points to holds, as `p.*` does, for the escape check and a function's contract alike.
4. They compile to GCC's `__atomic` builtins, which every C compiler ctxc uses has. The interpreter runs one thread at a time (§17, `os`), where each is the plain read or write.

### Unchecked operations

An operation is checked, while compiling or by a panic when it runs, unless it is one of the **unchecked operations**. Each of those makes a pointer, a slice or a call that the compiler takes on the program's word, and a wrong one is undefined behaviour. This is the whole set; rule 3 lists what can end in undefined behaviour without any one operation being the unchecked one.

| Unchecked | What nothing checks | Checked instead |
|---|---|---|
| `@cast(T, q)` | That what `q` points to is a `T`, or the C function a function of that type. It can forge anything, a capability too (§15, rule 4). | |
| `@slice(p, n)` | That `n` elements follow `p`. | `a[lo..hi]` on an array or a slice (§12, Slices) |
| `q + n` on a pointer | That the result is inside `q`'s allocation, so `(q + i).*` isn't bounds-checked (§12, Pointers, rules 4 and 5). | `s[i]` on an array or a slice |
| `@record_copy(run, into)` | What the fn it gives is later called with: it runs whatever its `record` points to (§15, Tasks, rule 5). | std's `task::start` |
| Declaring an `extern fn`, a capability's C variable (`extern name: T`) or a `#c_callback` or `#c_export` fn | The declaration against C's, and what C does: its types, its `#pure` or capability, the thread it calls back on (§18). | |
| Writing `into` a loan holder field, or `ends` (§15, Tasks, rule 7) | That the fn lends, or ends the loans, as it says: its body hands the task to a thread, and nothing follows it there. | |
| Writing `fresh` after a result (§14, Escape check, rule 5) | That nothing else live reaches the memory the function returns, which the escape check takes to hold nothing of what that memory held before. | a fn whose contract isn't written, whose body shows it (§14, Escape check, rule 2) |
| Declaring an `extern union` | Which field holds a value: reading another reads its bytes as that type, a pointer too (§12, Untagged unions). | a `union`, which says which variant it holds (§8) |
| Declaring a `#shared` type (§15, Tasks, rule 13) | That its module's functions are race-free as public operations, whatever tasks call them at once, and that a value its constructors make is valid to move until it is first used. | |

1. A build program can make them errors in an executable's files, but for those in the directories it names: `build::deny_unchecked` (§19, rule 17). Code elsewhere then can't write one, and a review for memory safety reads only those directories. The error is at the operation, or at the declaration's name, and says which checked form to write, where there is one. An executable without that call, and a program without a build program, may use them anywhere. std's files always may: they are the language's own.
2. Only writing one is denied, not using what it made. Denied code may call an extern fn, call a fn that returns a `@slice`, read an extern union's field, and deref a pointer it was handed. The directory that declares or makes these answers for what its callers can do with them: a binding that hands on C's functions as they are hands on their dangers, so where that matters it keeps them behind checked functions.
3. These can also end in undefined behaviour, and are not in the set, because no one operation in the source is the unchecked one. A review looks for them wherever they are:
   - Using memory that is gone: freed through its allocator, or released with `mem::release` (§14, rule 3). The free and the later use are each checked operations.
   - A data race: memory two threads reach through a pointer or a slice, which must be locked or atomic (Atomics, rule 1; §15, Tasks, rule 9). A shared type's place is reached by tasks at once only through its module's functions, whose declaration is the unchecked one (§15, Tasks, rule 13).
   - An allocator of the program's own (§14, rule 3): std's typed allocation trusts it to return memory that nothing else has, aligned and zeroed, and the escape check trusts it to be fresh, holding nothing of what its memory held before. std's `arena`, `heap` and `fixed` are std's own (§17), so a program that allocates through them has no allocator of its own to review.
   - A `#start` fn of the program's own that sets no stack limit (§15, rule 13): running out of stack then isn't a panic.
4. `@addr(q)` isn't one: it gives the address as an integer, and nothing makes a pointer from an integer. Nor is `q.*`: a pointer's deref is as good as what made the pointer.

## 14. Memory

1. Static memory holds read-only string literal bytes, with the hidden zero after them (§11 Literals), the immutable backing storage of const array views (§12, Slices) and of array literals' static views (§11, Literals, rule 4), and capabilities' statics (§15, rule 13), the only static memory a program writes, reached only through their capabilities. `const NAME: T = e` declares a constant, whose value is computed while compiling. `e` may be any expression of type `T`, calls included. A const has no context, so it holds no capability (§15), and nothing it runs reaches outside the program. A const is a value, not a place, so `&C` is an error. Slicing an array in a const exposes read-only storage that lives until the program ends. The compiler may duplicate that storage; pointer identity between separately obtained const views is not guaranteed.
   - An `e` made of literals, folded consts, enum values, operators but `ifoverflow` and a value type's `==` and `!=` (§11, Expressions, rule 5), `@size_of`, `@align_of`, `@offset_of`, and struct, union and array literals of these is **folded** before the bodies are checked. What would panic at run time is an error at the operation.
   - Any other `e`, one that uses a const that isn't folded included, is **run** once every body is checked and the error sets are inferred, the first time its value is needed. What stops it is an error at the const: a panic, with its message and position; too many steps, or too deep a recursion; or calling an extern fn (§18), since none can run while compiling but the C library's math functions (§17, `math`). A call of a `#comptime` fn is computed the same way, wherever it is written (§18, Comptime fns): its value is its fn's for its arguments, which are known while compiling, and what stops it is an error at the call.
   - A const whose value needs its own, directly or through the functions it calls, is an error.
   - The value may hold no pointer, slice or function value, except a `[]u8`, a `strlit` or a `*u8` that points into a string literal's bytes (part of them is fine; a `*u8` is followed by the rest of them and the hidden zero), or into an `intlit`'s or a `floatlit`'s `digits` (§12), which are static as a string literal's bytes are, or a `cstr` into one, or a struct over one, such as `utf8::String`, or a static view of an array literal (§11, Literals, rule 4) that is folded, or an empty slice of any type, which points to nothing. Const array views may be consumed during compile-time evaluation, but cannot themselves be stored in a const's value: the evaluator does not preserve references to their backing storage in its result.
   - An array length (§12) or an enum's value can use only a folded const: they are needed before anything can run.
2. Locals and context fields live on the stack.
3. Memory not on the stack comes from `mem::pages`, which needs the `Mem` capability (§15), from std's heap (`heap::alloc`), the platform's general-purpose allocator, which needs it too, or from an allocator function over memory the caller provides. It is accessed only through pointers and slices.
   - Allocators are byte-level: `alloc::Fn(S) = fn{ mut heap: S, mem: Bytes, new: usize, align: usize } -> ?Bytes fresh from heap and mem`, whose result may be in what `heap` holds, as an arena's buffer, or in `mem`, and is fresh memory (§14, Escape check, rule 5). The result must be aligned to `align`, and its bytes past those it keeps from `mem` must be zero, as memory a program hasn't written is (§11, Initialization), even where the allocator handed them out before.
   - What an allocator returns is **fresh**: nothing else live reaches it, but through `mem`, whose block a resize takes over, so it holds nothing yet but the bytes it keeps from `mem`. Every allocator promises this, std's `arena`, `heap` and `fixed` and any function used as an `alloc::Fn`, one written by hand too, as it promises that a block it frees isn't used after, and the escape check takes it on its word: what is allocated holds nothing of what the allocator's memory held before. An allocator that breaks the promise, handing out memory that something still reaches, makes the escape check wrong, as a broken free makes a later use of the memory wrong (§13, Unchecked operations, rule 3).
   - Typed code calls the standard library's `alloc::resize(T, S)`, which passes `count * @size_of(T)` and `@align_of(T)` and casts the result, `alloc::make(T, S)` for `count` new `T`s, each its zero value, or `alloc::new(T, S)` for one initialized `T`. All fail with `alloc::out_of_memory` (§8, Errors) where the allocator returns null, as does everything in std that allocates.
   - Pages live until `mem::release` gives them back, or the program ends. It takes a whole region, the slice `mem::pages` or `mem::reserve` returned, as every platform frees one (Windows' `VirtualFree` frees only a whole reservation); an empty slice it takes by doing nothing. It panics for a slice that doesn't start at a page or whose length isn't a multiple of `mem::PAGE`, and on Windows where the system refuses the release. That the slice is one whole region isn't checked: releasing part of one, releasing one twice, or using its memory after, through an arena over it or anything else, is using memory that is gone (§13, Unchecked operations, rule 3). A heap's block lives until it is freed, by resizing it to 0 through any `heap::Heap`.
4. The size of every local is known at compile time.
5. Structs, unions and arrays are values. Assignment and `return` copy them.
6. A `mut` context field is passed as a pointer. A read-only context field is passed by copy or by reference, at the compiler's choice. Either way the callee sees the value the argument had when it was evaluated: §3.1 makes the choice unobservable for checked arguments. Only a change made during the call through a pointer §3.1 doesn't check (rule 6) may be seen by a callee given a reference. A bind always copies (§4).
   - ctxc passes a read-only struct, union or array of more than 32 bytes by reference, to any function but an extern fn (§18), which C passes it to by value. The reference is to the argument's place if it is one and nothing else in the call can change it: no argument after it may call a function or run statements, and no other argument, nor the function value called, holds a pointer that comes from the same local (`&x`, `x[..]`, a pointer `p` for `p.*`, or a bind holding `&x`; any `&fn` local counts). Otherwise it is to a copy made when the argument is evaluated.
7. Stack size is finite. Exceeding it panics where a stack limit is set (§15, rule 13): std's start sets one.

### Escape check

The compiler checks that the address of a local does not outlive it. A call goes by what its callee keeps of its arguments: a direct call by the callee's inferred summary, which a written contract holds it to (rule 6), and a call through a function value by its type's contract (rule 7). This checks stack-local origins, not allocator ownership, arena resets or explicit frees.

1. A **stack pointer** to `L` is `&p` where `p` doesn't go through a deref and its root is `L`, a local or a read-only context field. `&x` for a `mut` context field `x` is not a stack pointer, because it points into the caller.
2. A value is **derived from** `L` if it is a stack pointer to `L`, or is produced from a value derived from `L` by:
   - `let` or assignment
   - a struct, union or array literal, or an error with a payload (`name{ field = e }`)
   - pointer arithmetic, `@cast` or `@slice`
   - converting a `*[N]T` to a slice, slicing (`s[lo..hi]`), or `s.ptr`
   - a `for` (§11, For): the address of its `&x`, from what the loop goes over, as `&s[i]` is; and an element's copy `x`, from what the elements it goes over are: what the locals the array or slice points into hold, not those locals
   - a direct call, whose result is derived from the arguments that may flow into that output, by the callee's summary: a read-only argument itself, or what the locals it points to hold, if the callee reads through it (below); for a `mut` field, what the place given for it holds, as a read-only argument is, and the place itself where the result may point at it, as `&x` or `&x.f` of the callee's field `x` does: the place's root, a stack pointer to it if it is a local or a read-only context field (rule 1), but not a place of the caller's caller, given on through a `mut` context field. So `json::read_raw{ &reader }`, whose text is a slice of `reader.input`, is derived from what `reader` holds, and `arena::alloc{ &heap, ... }` from what `heap` holds, its buffer, not from `heap`. Where the summary says a result holds a part of an argument's struct value, `r.file` (below), the call maps it to what that part of the argument holds. Success and error outputs have separate summaries: `try` propagates only error origins and yields only success origins. A fresh copy or static error need not borrow an input that only controls its contents or selection.
   - a call through a function value, whose result is derived from the arguments its type's contract names with `from` (rule 7), as they are and through them, for a `mut` field what the place given for it holds, or with `&` the place itself, and from what the value holds (§6), the places it holds included: a bind (§4) copies all read-only arguments and the callee's captured origins, and is derived from what each place it takes for a `mut` field holds; the place itself it holds (§6), which a call through it may point at. For a handle (§15, Tasks, rule 4), what counts is not the handle but what its tasks return: a direct call's result, and a bind, is derived from what the tasks in a handle it is given return (rule 9), as far as the callee's summary says it returns them.
   - a call whose result is **fresh memory** (rule 5), an allocator's (§14, rule 3) or a fn's whose summary or contract says so: its result points into what the fields `from` names hold, as they are and not through them, and holds nothing of what that memory held before. A value read through it holds what the call put there, and what is stored in it after: by a contract, what the pointees of its read-only fields hold, which it may have copied, as a resize copies `mem`'s bytes; by a summary, what its body stored there. So what is allocated from an arena holds nothing of what the arena's memory held, the arena's own address that a value kept there holds among it, while it still points into the arena's buffer, and what is stored in it, it holds: `alloc::new{ realloc = arena::alloc, &heap, value = &x }` is derived from what `heap` holds and from `x`. A summary says its success value is fresh memory where each value it returns as it is fresh memory from a call in its body, its address and no other value, as `alloc::make`'s, `alloc::new`'s and `alloc::resize`'s are.

   Summaries tell a `mut` field's place apart from what it holds: `&x`, `&x.f` and a view of an array in `x` point at the place, and what is read out of `x`, `x.s` of a slice in it included, is what the place holds. They tell a struct value's **parts** apart too, a field's and, in it, its fields', to a depth of four, and a value read through a pointer at the deepest: `r.file` of a field or local `r` holds what `r`'s `file` holds, not what its other fields do, so a reader that holds an arena's address and the text it reads gives a name read out of it the text's origins alone. A local's parts hold what each was given, by a struct literal, an assignment to the part, or a value whose parts are known apart (a local's, or a call's whose callee's summary returns a struct whose parts it tells apart), and each also holds what the local was given whole; a call given a local, a part of one or a struct literal for a field whose part its result holds gives it what that part holds. A store into a part of a `mut` field's place, or where the part points, goes into that part of the place given for it, and a store that moves what the place holds within it, or into where it points, moves it within the local given for it. A value read through a pointer, or given whole to a place a pointer reaches, is one value, of no parts, but for one read through a pointer to a local, below. A value's own fields are told apart however many it has; when more than eight parts within one of them are told apart in one set, the two whose paths begin the same way for longest are that beginning instead, until no more than eight are, which holds what they do.

   A value read through a pointer or a slice, `p.*`, `p.f` or `s[i]`, holds what its pointees hold, not where they are. Of a local the pointer points to, that is what the local holds, and of a struct local whose parts are apart, read at a part, `p.f` or `p.*.f.g` of a pointer to the local, what that part holds; so a name read through `&doc`, a pointer to a local `Doc` whose bytes are on the heap, holds no address of `doc`, nor what `doc`'s other parts hold. A summary takes the address of one of its body's own locals as that local's, not as what the local holds: a value read through it holds what the local holds, of that part, and a store through it is a store into the local. A pointer read out of a static points to static memory: a store through it keeps what it stores in a static (rule 6). What a summary says a result holds of a parameter's pointees, a call maps to what the locals its argument points to hold, at any depth, not to those locals. A value's **pointees** may hold what no local is: memory a call kept a value in where the value points, as `list::push{ &l, item = &x }` keeps `&x` in what `l` points to. A value read through it holds what they hold, so `l.items[0]` holds the address of `x`, as `l` itself does; and a summary says what its result's pointees may hold, as it says what the result holds, which a `from` of a contract (rule 5) covers too: a call's result's pointees hold what those of the arguments it holds do, all an argument reaches that the result is read through, and an argument itself that its pointees may hold. A local given a copy of another's value, all of it or a part not read through a pointer, or a call's result that holds an argument as it is, by the callee's summary, **shares** its pointees, where the value's pointees can hold a pointer: what a call keeps where one points, the other's pointees hold too, whichever was made first, so `let l2 = l` then `list::push{ &l, item = &x }` makes `l2.items[0]` hold the address of `x`; and where the other is a field of the function, what it keeps there is kept where that field points (rules 3 and 5).

   A summary says which fields' places, or what they point to, each pointer-bearing store goes into: what the callee keeps (rule 5), which its caller checks and holds its own locals to, a store into a local given as `&v` being in what `v` holds. An output **may load** if it holds a value loaded from memory: read through a pointer or a slice, out of a `mut` field's place, or returned by a call whose result may load, or what a task returns. A store into a field's place or what it points to, or a static, can be read back only by a load, so only an output that may load holds what such a store put there, and the store's caller checks it where it goes (rule 3); an output that loads nothing holds only what the body made of its fields' values and its own locals, whose stores into them it follows. What a store moves within one field's place, or into where it points, from that place, needs no load: the caller holds the local given for the field to it. A store into memory no field reaches, which no caller sees, makes every pointer-bearing output hold what it stores, and so does a function value's store of what it holds where it points, for an output that may load. A bind of a named fn given for a field whose value the callee calls stores, where it is called, what a direct call of the fn with the bind's arguments would, by the fn's summary, rather than what it holds wherever it points: a bind keeps none of its fields in another it gives (rule 7). These carry on through calls, even if a call's result is discarded. Generic store types are substituted at direct calls, so copying bytes does not count as storing pointers. A call inside recursion sees what the summary of the fn it calls says so far; the summaries of a cycle of calls are made again until none of them says more. Only a declared top-level `!T` result has separate output channels; generic results and projections or aggregates containing errors conservatively merge their origins. A match, `iferr` or `let ... else` on a `!T` gives an `ok` pattern's binders what its success holds and an error's, or `err`'s, what its error holds; other local `!T` values may combine success and error origins.

   Only values whose type contains a pointer carry this. An error type (§8, Errors) contains one if an error of its set has a payload that does, and a `!T` if its `T` or its error type does. A `&fn` contains one; the places it holds follow §6. A string literal view, a view into const array storage, or an array literal's static view is derived from nothing. An array literal's other views are derived from its hidden local, and from what its elements are derived from (§11, Literals, rule 4).
3. It is a compile error to:
   - `return` a value derived from any local or read-only context field of the function
   - `try e` (§8, Errors) when the error output is derived from a local or read-only context field of the function: `try` may return the error
   - assign a value derived from `L` to a local declared in a scope outside `L`'s
   - assign a value derived from `L` to a `mut` context field or any part of one
   - assign a value derived from `L` to a place that goes through a deref
   - pass a value derived from `L` to a field that the callee keeps (rules 4 and 5) in a place that outlives `L`, as the rules above have it: the place given for a `mut` field that is a local declared in a scope outside `L`'s, a `mut` context field or part of one, or a place through a deref; the place a read-only field points to; or a static. A value derived from `L` is the argument of a read-only field, what the place given for a `mut` field holds, or that place itself where it is `L` or in it (`&into`). Kept in a local, the local is derived from `L` after the call.

   While the bodies are checked a function's error set isn't known yet, so a value of its error type is taken to contain a pointer if any error of the program has a payload that does. An error above that only such a set could cause is reported once the sets are inferred, and only if the set has an error whose payload contains a pointer.
4. What a function keeps of a `mut` field is part of its contract (rule 5), as what it keeps of a read-only field is, in two parts. `mut x: T into y` says it may store what the place given for `x` holds, or what that points to, in `y`'s place or where `y` points: the caller checks the origins of what its argument holds, as it checks a read-only argument's (rule 3). `mut x: T &into y` says it may store the place given for `x`, or a place in it (`&x`, `&x.f`), there: the caller checks that the place it passed outlives what `y` reaches. Storing `x`'s place in `x` itself is the reflexive `&into x`, an effect as any other: the caller's origins for the place it passed then include that place, so a local given for `x` holds its own address after the call, and can't be returned or kept where it outlives itself. A store through a pointer that merely starts from `x` (`x.p.q = &x.n`, where `x.p` points elsewhere) stores into another place: it is never reflexive, so `&into x` can't let a short-lived address into memory `x` doesn't own. It is an effect of its own, which no contract says, as a store into a static isn't (rule 6): a fn that makes it is held to no written contract, and is a value of no function type while a bind leaves `x` to the call (rule 7). A direct caller holds the place it passed to what `x` points to, memory through a pointer whose lifetime the check doesn't know: a local's place may outlive that memory, but the check can't show it, so a local is an error, and a place of the caller's caller, given on through a `mut` context field, or a place through a pointer, carries the effect on to its caller. What the place given for `x` holds, stored back in it or where it points, keeps nothing new. What a function returns of a `mut` field is checked, as any result is (rule 2).
5. What a function **keeps** of its fields is its **contract**: the fields its result may point into, as they are or through them, written `-> R from a and b` after its result; and for each read-only field, the fields whose places, or what they point to, it may store the field or what the field points to in, written `x: T into y and z` after the field's type. `from` names read-only fields and `mut` ones. For a `mut` field `x`, `from x` says the result may point into what the place given for `x` holds, as it is or through it, as `from` of a read-only field's argument does, and `from &x` that it may point at the place itself, as `&x` or `&x.f` does (rule 2): `alloc::Fn`'s `-> ?Bytes fresh from heap and mem` says every allocator's result is in what `heap` holds, an arena's buffer, or in `mem`, and never in the allocator's state. `&` names only a `mut` field: a read-only field's argument is the function's own copy, which no result can point at. `fresh` before `from`, or alone, `-> R fresh from a`, says the result is **fresh memory**: nothing else live reaches it when the call returns, so it holds nothing of what the memory it is in held before (rule 2); `alloc::Fn`'s says it of every allocator (§14, rule 3), and std's `arena::alloc`, `heap::alloc` and `fixed::alloc` write it, for a direct call too. It is a promise: what the result points into is held to the body as any `from` is (rule 6), but that it is fresh isn't, and is taken on its word, as an extern fn's contract is, so writing it is an unchecked declaration (§13). A function type that says it converts to one that doesn't, as one that keeps less does, and not the other way. A fn's `from` may also name a `mut` field of a loan holder type (§15, Tasks, rule 4): its result is derived from what the tasks in that handle return (rule 9), as `task::wait`'s is, `-> R from task`; a function type's or an extern fn's `from` can't name one. `into` follows any field, and names the fields where it keeps the field's argument, or for a `mut` field what the place given for it holds (rule 4); `&into` follows a `mut` field and names those where it keeps the place given for it, its own field among them. Each names a `mut` field, or a read-only one whose type reaches a `*mut` or `[]mut` that can hold a pointer; `into` never names its own field. A read-only `&fn` field's destinations are what the value given for it captures (§6): the places its bind gives for `mut` fields, and where the values its bind gives point; `x into f` says the function may keep x where a call of f keeps what it is given (`into captures`, rule 7). `mut x: T into y &into z` says both.
6. A fn's contract is inferred from its body, its summary, and isn't written. A contract is written only where nothing infers it: in an api.ctx (§10, Modules, rule 13), on a function type (rule 7), on an extern fn (rule 8), as `fresh` on an allocator whose body can't show it (rule 5; §13, Unchecked operations), and as a loan holder's `into` and `ends` (§15, Tasks, rule 7). On any other fn it tells a caller nothing the summary doesn't, and has to change whenever the body does. One that is written is held to exactly: what the body keeps, no more and no less, `from x` and `from &x` of a `mut` field apart, so that callers can go by it, as by a fn's errors in an api.ctx (§10, Modules, rule 5). `fresh` is apart (rule 5): unwritten, a fn's result is fresh memory where its summary says so; written, only where the contract says it, since callers go by that. So is a fn's in an api.ctx (§10, Modules, rule 13), where nothing written says it keeps nothing; its definition leaves it unwritten. `ctxc check --fix` writes what the body keeps, and `ctxc api` writes it in a first api.ctx, what it lends into a handle included (rule 9). A fn that stores a field in a static, or a `mut` field's place where the field points (rule 4), has no contract that says so, and is an error where it is held to one. What its body keeps of the `mut` fields it calls other fns with, and lends through them (rule 9), it keeps too: these are inferred through the calls a body makes.
7. A function type's contract is part of the type (§5): unwritten, the function keeps nothing. A call through a value of the type goes by it: `from x` of a `mut` field `x` is what the place given for `x` holds, and `from &x` the place, `x into y` and `x &into y` as a fn's (rule 4), and `fresh` gives fresh memory, for every fn of the type, as `alloc::Fn`'s does for every allocator. `captures into y` says where a value of the type may keep what it captures, what the value holds (§6), among the type's own `mut` fields: in the place given for `y` or where it points, which a call checks as it checks an argument kept there. `x into captures`, and `x &into captures` of a `mut` field, say that a value may keep what the call gives `x`, or its place, in what the value captures. Every call through a function value goes by its type's contract, whatever is known of the value; what is known only adds checks. A bound `&fn` value is never stored (§6, rule 1), so where a fn keeps a `&fn` field of its own (`run into guarded`, as `sync::with` says) is where the calls it makes of the value keep what they are given and what the value captures. A call that gives such a field a bind of a named fn, written in the call, whose fn keeps what the bind gives only in fields the bind gives, returns none of it, holds none of it for a function value to store and starts no task, keeps none of what the bind captures there: only what a direct call of the fn with the bind's arguments keeps, which the call checks. So `sync::with{ guarded = &g, run = add_len{ text, _ } }` keeps nothing of `text` in `g` when `add_len` only reads it. The values a local may be are those it is given anywhere in the body, through other locals and aliases, loops included; each that is a bind, or a named fn, is checked as a direct call of the fn with the bind's arguments and the call's. Where any value it may be isn't known, a caller's context field or another, its captured destinations aren't either: what the call gives `x` may then hold no local of this fn's, and what the caller gave is kept so, which this fn's contract says (`x into f` for its field `f`), at every call, one passing the value on with `..` included. A fn that is given such a value for a field and calls it keeps what it gives it in that field, which its callers check against the bind they give. A conversion keeps these effects, and a type that doesn't say them takes no value that has them. A fn named as a value, or a bind (§4), has the contract of the type it is to have, if it is to be a function type, and otherwise its own, and what its body keeps must be in it: these effects survive its conversion to a value and a partial bind. A fn that keeps a `mut` field's place where the field points is no value of any function type, whose `&into x` keeps it in `x` alone (rule 4). For a bind, by where a store's source and destination are, a field the bind gives (captured) or one it leaves to the call (unbound):

   | Source | Destination | Rule |
   |---|---|---|
   | unbound | unbound | the type's own fields' contract says it |
   | unbound | captured | the type must write `x into captures` (or `&into captures`) |
   | captured | unbound | the type must write `captures into` the destination |
   | captured | captured | checked where the bind is made, and at each call of the value: through a local that holds it, an alias of it, `..`, or a fn it is given to that calls it, as a direct call of the fn with the bind's arguments, of what the places it captured hold then |

   A rebind keeps what the value keeps: of a field it now gives, kept in what the value captures, a captured store, and what the value captures, kept in a field it now gives, too. A rebind of a value not known where it is made that gives either end of anything the value's type says it keeps, the source or the destination of `x into y`, `x &into y`, `captures into y`, `x into captures` or `x &into captures`, is an error, whether it gives one end or both, at once or in turn: what the value then keeps between what it captures no type of the rebind could say. A local of no value known there, as one given none, is not known, nor is one whose writable address is taken anywhere, `&f` for a `mut` field of a call or into a pointer: it may be given another value through it. One failure that a value's bind and its type's contract both find is one error, the bind's, with the type as a note. A bind whose fn lends a field it gives into a handle it gives is an error (rule 9), and so is a rebind that gives the handle a value lends what it captures into, or what a field it leaves: a loan is followed from the call that lends it, and a handle a bind holds is lent into by no call. A start's own `run`, lent into the start's handle field, isn't such a bind.
8. An extern fn's contract is taken on its word, as its C types are (§13, Unchecked operations): unwritten, it keeps nothing.
9. A task's handle is derived from what its task borrows, through `mut` fields too (§15, Tasks, rules 8 and 10). Lending is a keep: `into h` and `&into h`, where `h` is a `mut` field of a loan holder type, are a loan (§15, Tasks, rules 7 and 10) rather than a store a caller checks where it goes. A fn's contract says what it lends through its fields, inferred from its body as the rest is (rule 6): `&into h` for a `mut` field whose place the tasks it leaves in `h` hold, and `into h` for a field whose argument they read. These survive its conversion to a value and a partial bind (rule 7): a function type must write them, a fn whose contract has them isn't a value of a type that doesn't, and a call through a value of the type lends as the call of such a fn does. No type says what the tasks such a value starts return: they may return what it lends, the places, what they hold and what that reaches, or what the value captures, in their success and their error alike. A read-only field written `into` a handle, as std's starts write their `run`, and `ends` after a handle field's type, stay what §15, Tasks, rule 7 says: unchecked declarations, of fns never used as values; an ordinary wrapper that calls one has an inferred contract, checked as any. `ends` says the function ends the loans in the handle.
   - **What the tasks in a handle return** is apart from what they borrow: what a direct call of each value lent into the handle would return, success and error apart. For a bind of a fn, that is what the fn's summary says its success and its error are derived from, of the bind's arguments, as rule 2 has it for a direct call: an argument for a `mut` field that isn't a handle counts as it does there, the place given and what it holds, and an error that can't point into what the task read adds nothing, though the task borrows it. For a lent field passed on, it is what the value holds. A group's tasks return what any of them does. A fn that starts a task into a handle it got through a `mut` field says so in its summary, as it says what the task borrows (§15, Tasks, rule 10), so that its caller's handle returns it too; a wait at the top of a loop is for the tasks started by the loop's last time round.
   - A fn whose contract says `-> R from h`, for its `mut` loan holder field `h` (rule 5), returns what the tasks in the handle given for `h` return: when `R` is of their type, as `task::wait(R)`'s is of `Task(R)`'s and `wait_all`'s `!` is of a group's, its success is derived from their success and its error from their error, so that `try task::wait{ ... }` is judged as `try` of the direct call would be; otherwise both from both, as `wait_failure`'s `?error` holds their errors in its success. Such a `from` is an unchecked declaration (§13), taken on its word, as `into` a loan holder is: the body reads the handle's fields, where the tasks' results are, and only the starts say where those point. A fn that writes one is only called or bound, not named as a value. std's `wait`, `cancel`, `wait_all`, `wait_failure` and `wait_all_failures` write it; `wait_all_failures`' slice is the caller's allocator's memory, which its `mut` field `heap` gives, and its elements are the group's failures, so the slice is derived from what they point into and from `heap`: it writes `from group and heap`.
   - A fn whose body returns what the tasks in its `mut` handle field return, by a call or by reading the handle's fields, says so in its summary; no function type can, so a value of such a fn must bind the handle (a bind holds what calling it returns of them, rule 2), or it is an error.

<!-- context:
use std::{Threads, task}
fn main {} {}
-->
```ctx
error bad_path{ path: []u8 }

fn read_all { buf: []u8 } -> ! { if buf.len > 0 { return bad_path{ path = buf } } }

fn outer { mut threads: Threads } -> ! {
    let mut buf: [256]u8
    let mut t: task::Task(!)
    task::start{ &threads, task = &t, run = read_all{ buf = buf[..], _ } }
    task::wait{ &threads, task = &t } iferr {}       // handled while buf lives: fine
    // `try task::wait{ ... }` here is an error, as `try read_all{ buf = buf[..] }` is: the error
    // may point into buf, which the task read, and which ends with outer.
}
```

<!-- context:
struct Model { n: u32 }
-->
```ctx
// Each fn's contract is inferred, and not written (rule 6); its comment says what it is, as
// an api.ctx would write it.
// at: `-> ?*Model from m`. The result points into `m`, and nothing of `key`: a local key is fine.
fn at { m: []Model, key: []u8 } -> ?*Model {
    if key.len == 0 or m.len == 0 { return null }
    return &m[0]
}

// push: `item: []u8 into list`. A local's address can't go into a list that outlives it.
fn push { mut list: [4][]u8, item: []u8 } { list[0] = item }

// link: `mut b: [4]u8 &into r`. A caller's `b` must outlive what `r` reaches.
fn link { mut b: [4]u8, mut r: [1][]u8 } { r[0] = b[..] }

// A function type has no body to infer from, so it writes what its values keep (rule 7):
// `at` is a Find, and a fn whose result points into `key` isn't.
type Find = &fn{ m: []Model, key: []u8 } -> ?*Model from m

// A function type says what its values keep: lookup's result points into nothing passed in.
fn spawn { lookup: &fn{ name: []u8 } -> ?*Model } -> ?*Model {
    let mut buf: [8]u8
    return lookup{ name = buf[..] }
}

fn main {} {
    let models: [1]Model = [Model{ n = 1 }]
    let mut buf: [4]u8
    _ = at{ m = models[..], key = buf[..] }
    let find: Find = at
    _ = find{ m = models[..], key = buf[..] }
    let mut names: [4][]u8
    push{ list = &names, item = buf[..] }              // names is in buf's scope: fine
    let mut views: [1][]u8
    link{ b = &buf, r = &views }                       // views is in buf's scope: fine
}
```

## 15. Capabilities and the entry point

<!-- context:
use std::{Args, Fs, Io}
namespace gl {
    const COLOR_BUFFER_BIT: u32 = 16384
    fn load_2_0 { get_proc: &fn{ name: cstr } -> ?*u8 } -> ?Gl2_0 {
        let clear = get_proc{ name = "glClear" } ifnull { return null }
        let use_it = get_proc{ name = "glUseProgram" } ifnull { return null }
        return Gl2_0{ clear = @cast(_, clear), use_program = @cast(_, use_it) }
    }
}
namespace glfw {
    fn proc_address { mut glfw: Glfw, name: cstr } -> ?*u8 { return null }
}
...
-->
```ctx
capability Glfw                                   // permission to call a C library (§18)

namespace gl {
    capability Gl1_1 { clear: extern fn{ mask: u32 } }                    // permission to call OpenGL: its functions
    capability Gl2_0 { ..Gl1_1, use_program: extern fn{ program: u32 } }  // 1.1's, and those 2.0 added
}

namespace os { capability Proc { extern environ: *?cstr } }   // a C variable, read only in os

fn clear { mut gl: gl::Gl1_1 } { gl.clear{ mask = gl::COLOR_BUFFER_BIT } }  // a call through it

fn main { mut io: Io, mut fs: Fs, mut glfw: Glfw, args: Args } -> i32 {
    let mut gl = gl::load_2_0{ get_proc = glfw::proc_address{ &glfw, _ } } ifnull { return 1 }   // only gl's functions make one
    clear{ &gl }                                  // a Gl2_0 includes a Gl1_1
    return 0
}
```

1. `capability Name` declares a **capability type**: permission to have some effect (§1.3). It has no generic parameters and no zero value. Without fields it takes no space; with them (rule 5) it is a struct of C functions. C variables (rule 12) and statics (rule 13) take no space, and a capability whose only fields are these counts as one without fields.
2. Nothing can construct a capability without fields: `Name{}` is an error. The only ones are those `main` receives, which it passes down to the functions that need them, and those a callback receives when C calls it (§18 Callbacks), on the binding's word that C calls it only while they are held.
3. std declares `Io` (console, §17 `io`), `Fs` (files, §17 `fs`), `Mem` (memory beyond the stack, §17 `mem`), `Proc` (other programs and the environment, §17 `proc`), `Threads` (running tasks and waiting for them, §17 `task`), `Net` (the network, §17 `net`), `Stop` (taking over the console's and the system's requests to stop the program, Ctrl-C among them, §17 `stop`), `Clock` (reading the monotonic and the wall clock, §17 `clock`), `Random` (reading the system's random source, §17 `random`) and `Test` (a test's checks, §20). A build program has `build::Build` besides, which isn't std's (§19, rule 16). A binding of a C library declares its own, and its extern fns with effects take it (§18).
4. A capability is permission for code that follows the rules, not a sandbox: a pointer `@cast` (§13) can forge one, as it can corrupt any memory.
5. `capability Name { field: extern fn{C} -> R, ... }` declares one with **fields**: C functions it holds, such as a library's looked up at run time. Each field is a C function pointer (§12), never null; a `?extern fn` isn't allowed, since unwrapping it would read the field (rule 7). Its layout is a struct's.
6. A capability's **home** is the functions declared directly in the namespace that declares it, inside the module that declares it if one does (§10, Modules, rule 8). Its home alone writes its literal (below), reads its C variables (rule 12) and reaches its statics (rule 13). Only a function of its home whose context holds a capability or a bound function (`&fn`, §6) can construct one, with a literal (`Name{ field = f, ... }`, §7). Holding one means that function made it. These are how effects reach a function (§1.3): a bound function may hold a capability, as a loader bound to a library's does (`glfw::proc_address{ &glfw, _ }`), so a binding can take one without naming the library it comes from. Code that holds no capability has none to bind a loader to. A loader that holds none can't look a function up: short of a `@cast` (rule 4), it returns `null` or a named function of the type it returns, which is pure if that type takes no capability (§18).
7. Its fields can only be called: `x.f{ ... }` calls the function field `f` holds, and `x` must be a mutable place, as for passing it to a `mut` field (§3); through a `*mut` to one, `p.f{ ... }` calls it too. Holding `x` is the permission, so the field's type needs no capability field. Reading a field as a value (`let g = x.f`, passing, comparing, casting or taking its address) or assigning one is an error: it would reach code whose signature doesn't name the capability.
8. One may be a local, a function's field, a result or an optional's payload, and copies as a struct does, but is never replaced: assigning to a place that is or holds one, as a field, an element or a payload, is an error, except the one assignment of a `let x: T` (§11, Initialization). So the functions a capability holds never change, and a copy of it is the same as it (rule 10). Neither the runtime nor C can make one, so `main` can't take one (Entry point, rule 2), nor can a callback (§18 Callbacks, rule 4). An extern fn may take one as any capability: it isn't passed to C.
9. `..Name` among a capability's fields **includes** `Name`, a capability with fields: it has `Name`'s fields where `..Name` stands, so through `Name` it has those of what `Name` includes. Its own fields and any number of inclusions may come in any order: `capability MyGl { ..Gl3_3, ..ArbDebug }`. A field reaches a capability only once: one of its own that an included one has, or one that two included ones share, as with both `..Gl3_0` and `..Gl2_0` when `Gl3_0` includes `Gl2_0`, is an error. A static (rule 13) may be reached twice, as `capability App { ..Io, ..Fs }` reaches `task::Cancel`'s through both: it is one for the program already, so nothing is duplicated. So is including itself, directly or not. A capability with fields may include only capabilities with fields: its home makes it (rule 6), and could otherwise give away the permission of one that only `main` receives. One without fields may include any capability, as std's `Proc` includes its platform's `os::Proc` (§17).
10. A capability converts implicitly to one it includes, directly or not, wherever §11 Widening rule 1 applies: a copy of the functions they share, which rules 7 and 8 keep from changing. A `mut` field of the included type takes a pointer to the including one (§3, rule 4): `draw{ &gl }` for `draw { mut gl: Gl2_0 }` with `gl: Gl3_3`, which §3.1 treats as any `&gl`. If the included one's fields are the first of its own, as when `..Gl2_0` is the first item of `Gl3_3` or of its first inclusion, the callee gets that pointer; otherwise it gets the address of a copy of them, which no program can tell apart from it, since neither changes. Structs, other pointers and `?A` don't convert this way (§11, Widening, rule 5).
11. In a capability's literal, where rule 6 allows one, `..e` supplies from `e` the fields of `e`'s type, which must be a capability the literal's includes: `Gl3_3{ ..base, vertex_attrib_divisor = @cast(_, p), gen_samplers = @cast(_, q) }`. Every field is still supplied exactly once, by a spread or by name. `e` is evaluated before the other items. `..e` in any other braces is an error.
12. `extern name: T` among a capability's fields declares a **C variable**: the C global `name`, or the one `#c_symbol{ name }` on the line before gives (§18), of a type C stores: a number, `bool`, an enum, a pointer or `?*T`, a struct, an extern union or a C function pointer. The linker supplies it, not a literal, so it takes no space (rule 1). `x.name` reads it, through the capability, one that includes it, or a pointer to either, only in the capability's home (rule 6). That namespace wraps it for every other caller, as a platform layer wraps `environ` (§17). A read is the variable's value at that moment, which C may change. It isn't a place: it can't be assigned or have its address taken. An including capability has the variables of what it includes, and a name reaches a capability only once, as a field or a variable (rule 9).
13. `static name: T` among a capability's fields declares a **static**: storage for one `T` for the whole program, which starts as `T`'s zero value (§11, Initialization), so `T` must have one. There is one for the program, however many capabilities include it, and it takes no space in them (rule 1): a capability holds no state, since the runtime and C make fieldless ones from nothing (rule 2; §18 Callbacks), but it is the only way to reach some. `x.name`, through the capability, one that includes it, or a pointer to either, is a place, only in the capability's home (rule 6). It is mutable when `x` is: a `mut` field, a `let mut`, or through a `*mut`. A read-only capability reads it, and other capabilities that include it reach the same storage. It is a place through a deref (§3.1, rule 6; §14, Escape check): `&x.name` points to storage that outlives every frame, even when `x` is a local, and the escape check keeps a stack pointer from being stored in it. `#c_symbol` doesn't apply to it. An including capability has the statics of what it includes, and a name reaches a capability only once (rule 9).
    - `#stack_limit` on a `usize` static makes it the **stack limit**: on entry, every function compares its frame's address to it and panics with "stack overflow" below it, with the call path of its caller (Call paths, rule 5). 0, the static's start, checks nothing, and a panic sets it to 0 before the panic fn runs (Entry point, rule 6). Each thread has its own (as `#thread_local`, below): std's start sets the main thread's, and a task's worker sets its own from its stack (§17, `task`); on a thread the program didn't start, which calls a callback (§18, Callbacks, rule 6), it is 0. Its storage is the runtime's, which a program that isn't threaded (Entry point, rule 8) keeps in a plain global. std's `rt::Stack` has one, which std's start sets. A program may declare its own, which replaces std's, only if it has its own start fn too, since std's sets std's; a start fn of a program's own without one leaves std's at 0, so nothing is checked.
    - `#thread_local` on a static gives each thread its own, which starts as `T`'s zero value when the thread does: C11's `_Thread_local`, in a threaded program (Entry point, rule 8). In any other, the program's one thread has the one static, as without it. std's io `out`, standard output's buffer, is one (§17, `io`).

### Tasks

A **task** is a call, made by a bind written in a start's call that supplies every field, that may run concurrently with the code that started it. std's `task` (§17) starts and waits for tasks from two things the language has, which this section is: function values that may run on another thread (rule 1), and loans (rules 3 to 11), what a value holds until a call ends it. What several running tasks and their starter use at once is a shared type's place (rules 12 to 18), reached only through its module's functions. How the backend behaves, and the design's reasons, are in internals.md, Tasks. Cancellation and deadlines, which stop blocking calls, are std's, not the language's (§17, `task`; internals.md, Tasks, Cancellation): a cancel is a task's, and a deadline (`task::run_within`) the calling thread's, so code that starts no task has one too.

<!-- context:
use std::{Fs, Threads, fs, task}
struct Buffer { n: usize }
fn main {} {}
-->
```ctx
fn load { mut fs: Fs, path: []u8, into: *mut Buffer } -> !usize {
    let size = try fs::size{ &fs, path }
    into.n = @as(usize, size)
    return into.n
}

fn load_two { mut fs: Fs, mut threads: Threads, a: *mut Buffer, b: *mut Buffer } -> !usize {
    let mut ta: task::Task(!usize)
    let mut tb: task::Task(!usize)
    task::start{ &threads, task = &ta, run = load{ &fs, path = "a.txt", into = a, _ } }
    task::start{ &threads, task = &tb, run = load{ &fs, path = "b.txt", into = b, _ } }
    let na = try task::wait{ &threads, task = &ta }
    let nb = try task::wait{ &threads, task = &tb }
    return na + nb
}
```

1. **What may run on another thread.** A bind written where a `&thread fn` is expected (§5) is one: neither the fields it binds nor those its caller gives it may be a **thread-bound** capability, directly or through a pointer, an optional, a slice or an array, with a generic fn's arguments substituted: an error at the bind. std's starts take their task as one, `run: &thread fn{} -> R`.
2. `#thread_bound` on a capability declaration says its library may be used only on the thread that made it, or only on the main thread, as OpenGL's contexts and GLFW are. A capability that includes one is thread-bound. A binding marks what its library's documentation says; the compiler can't check the library. std's `Build` is one: its state isn't for two threads (§19).
3. **Lending a function value.** A fn that writes a bound function field `into` a loan holder (rule 7) lends it, as std's starts lend their task, `run: &thread fn{} -> R into task`. At a call of one, the argument must be a bind written in the call, supplying every field (`run = load{ &fs, path, into, _ }`), so that what it borrows is seen: not a function value, a `&fn` local or a bind of one; or the calling fn's own lent field, passed on. The call and the bind share the capabilities both take.
4. `#loan_holder` on a struct, std's `task::Task(R)` and `task::Group`, makes it a **loan holder**, or **handle**: a value that holds loans (rule 7) until a call ends them. A type that is or holds a handle may be the type of a local, of a local array's elements, or of a `mut` field, and nothing else: not a read-only field, a result, a struct's, union's or error's field, a pointer's target, an optional's payload, or a generic argument but a handle's own. A handle's local is declared without a value, which is its zero value, no task, whether or not the result type has a zero value, or with a literal of its type as the value of its `let mut`, which builds it there: `let mut g = task::Group{ .. }`. Either way it is never assigned or copied, so it doesn't move while its task writes its result into it. The literal is the `let mut`'s whole initializer, not part of another expression (a branch of an `if`, an array literal's element, an assignment's value), and it ends in `..`. It gives only the holder's **settings**, the fields written with `#setting`, and each field it doesn't give is zero, as in a handle declared without a value: no task. So a setting's default is its zero, and a loan holder's fields have no defaults (§7, rule 4): std's `task::Group` has two, `failures`, whose zero, `Failures::stop`, cancels the group at its first failure, and `kept`, whose zero means std's bound (§17, `task`). A setting is plain data: numbers, `bool`s and enums, and arrays, optionals, distinct types and structs of them, which hold no address, function, capability, error or handle, so that a handle borrows only what its tasks borrow (rule 7). An array of handles is declared without a value: an array literal copies its elements into it, and a handle's literal builds only the local it declares.
5. Inside a fn that lends a function field `f` (rule 3), `@record_size(f)` is the size of the record of the bind passed as `f`, a `usize`, and `@record_copy(f, into)` copies it into `into`, a `[]mut u8` at least that long and aligned for any record (shorter panics), and gives a `fn{ record: *mut u8, result: *mut u8 }` that runs the copy found at `record` and writes what it returns to `result`, a place of `R`. The loan keeps what the record borrows while the copy runs: this is what a backend keeps of a task while its starter goes on. Nothing else may use them.
6. **A handle's scope ends its tasks.** When the scope of a local that is or holds a handle ends, by any path (falling through, `return`, `try`, `break`, `continue`), each task it still has is cancelled and waited for, its result dropped, through its holder's **scope end**, as if `defer task::end{ &threads, task = &handle }` (or `task::cancel_all` for a group, each element for an array) followed its declaration: after the scope's later defers, before its earlier ones. `#scope_end` on a fn with a body makes it its holder's scope end: it has one field with `ends` (rule 7), the holder, whose generic arguments are the fn's own in order (`fn end(R) { mut threads: Threads, mut task: Task(R) ends }`), and otherwise capabilities without fields, which are made from nothing, as main's are (Entry point, rule 2); it returns nothing. Each loan holder has exactly one, std's `end` and `cancel_all`. Whether a handle holds a task isn't followed while compiling: std's `start` into one that holds a task, and its `wait`, `wait_for` or `cancel` of one that holds none, panic.
7. **What a task borrows.** A value a call keeps `into` a loan holder field (§14, Escape check, rule 5) is **lent** into the holder passed to that field, as a start's `run` is: the value holds each place a bind takes as `&p` for a `mut` field (§3.1), capabilities aside, and **reads** each local it is derived from (§14, Escape check). These are its **borrows**, its **loan**, which lasts until the holder is passed to a field written with `ends`, `mut task: Task(R) ends`, on every path (std's `task::wait`, `cancel`, `end`, `wait_all` and `cancel_all`), or the holder's scope ends. A fn that writes either, of a read-only field's `into`, is only called, not bound or used as a value, and each written one is an unchecked declaration (§13): its body, which hands its task to a thread, isn't checked against it. A handle that is an array's element is ended by its scope only: which element a wait names isn't known. What the tasks in a handle return, and so what a wait's result may point into, is apart from what they borrow: §14, Escape check, rule 9, where a wait's `-> R from task` says it returns it.
8. **The handle can't outlive them.** A local handle must be declared in a scope within each borrowed local's scope. A handle that is a `mut` field is the caller's: its task may borrow only what the caller passed, through `mut` fields.
9. **What a running task borrows is its own.** While a loan lasts, the function can't use a place it holds (read, write, take its address, or pass it), and can't write, or pass to a `mut` field, a local it reads. It may still read those. A function value that holds a place (§6) uses it where it is called, or passed on to what may call it, as giving `&p` there would. Capabilities are shared: two tasks may each hold `&fs`, and the starter may keep using `fs`. As elsewhere (§3.1, rule 6; §14, rule 4), places through a pointer or a slice aren't checked: memory reached that way is shared as threads share it, under a mutex or with atomics. So what a task and its starter both use while it runs is a shared type's place (rule 12), as std's `sync::Guarded(T)` and `sync::Atomic(T)` are (§17, `sync`), which tasks borrow shared (rule 17); or, unchecked, it is reached through a pointer, or for an array a slice, taken before the start, which both use: `let p: *mut Shared = &shared`, `run = bump{ shared = p, _ }`, then `mutex::lock{ mutex = &p.lock }`. Given `&shared` in the start instead, the task reads `shared`, and the starter's write of it is an error whose note says both ways.
10. **Through `mut` fields.** A function that lends into a handle it got through a `mut` field, or ends one, without writing so, says so in a summary its callers apply at each call: which of its fields the tasks it leaves in the handle hold and read, and whether it ends the handle on every path. A caller's loan then holds and reads what it passed to those fields, as if it had started the task itself, and rules 8 and 9 hold for it. So `audio::start{ &dev, &mixer }` holds the caller's `dev` until `audio::stop{ &mixer }`. What it lends is part of its contract (§14, Escape check, rule 9): `mut dev: Device &into mixer` for a place the tasks hold, `into` the handle for a field whose argument they read, which a written contract on a `mut` field is held to, as any is. A function type says the same, and a call through a value of it lends what it says: the places given for the fields it keeps `&into` a handle given, what the arguments of those it keeps `into` it read, for a `mut` field what its place holds as well, and of a function value given for one, the places it holds; and for its `captures into` the handle, the places the value holds and what it reads. Each value it may be whose bind the caller sees is walked as a call of its fn, from the state the call starts in, and so is its type's contract: what any of them lends is lent, and a handle is ended only where every one ends it. Arguments given with `..` count as written ones, and a fn that calls a value its field holds lends what the value captures, which its caller's loan holds of the bind it gives, given or passed on with `..`. A place lent `&into` a handle is held, and what it holds is read. What a task is given may have been read out of a `mut` field's place, through locals and calls: the fn's summary says what of its fields' places, or of a part of one, the values it lends hold (§14, Escape check, rule 2), its contract says `x into h` of each such field it doesn't hold, and its caller's loan reads what that holds of the place the caller gave, not the place. Capabilities are shared on every path (rule 9). A bind whose fn lends a field it gives into a handle it gives is an error (§14, Escape check, rule 7).
11. The compiler checks rules 7 to 10 and 17 once the bodies are checked, by a walk over each function that touches tasks in evaluation order; a loop is walked until what may reach its start stops growing. A defer's body is checked where it runs (§11, Defer): at each exit of its block that reaches it, with the loans live then, after the bodies deferred after it and the scope ends of the handles declared after it (rule 6).

#### Shared types

<!-- context:
// file: main.ctx
use std::{Io, Threads, io, task}
...
// file: lib/counter/api.ctx
namespace counter {
    #shared
    type Counter
    fn make { start: u64 } -> Counter
    fn add { mut counter: Counter, n: u64 }
    fn get { mut counter: Counter } -> u64
    fn reset { mut counter: Counter alone }
}
// file: lib/counter/counter.ctx
namespace counter {
    #shared
    struct Counter { n: u64 }
    fn make { start: u64 } -> Counter { return Counter{ n = start } }
    fn add { mut counter: Counter, n: u64 } { _ = @atomic_add(&counter.n, n) }
    fn get { mut counter: Counter } -> u64 { return @atomic_load(&counter.n) }
    fn reset { mut counter: Counter alone } { counter.n = 0 }
}
// file: build.ctx
use build::Build
fn build { mut b: Build } {
    let exe = build::exe{ &b, name = "count", root = "." }
    build::add_sources{ &b, exe, dir = "lib" }
}
-->
```ctx
fn bump { mut counter: counter::Counter, times: u64 } -> ! {   // a shared access
    for _ in 0..times { counter::add{ &counter, n = 1 } }
}

fn main { mut io: Io, mut threads: Threads } -> ! {
    let mut c = counter::make{ start = 0 }                     // built in place
    let mut a: task::Task(!)
    let mut b: task::Task(!)
    task::start{ &threads, task = &a, run = bump{ counter = &c, times = 1000, _ } }
    task::start{ &threads, task = &b, run = bump{ counter = &c, times = 1000, _ } }
    counter::add{ counter = &c, n = 5 }                        // meanwhile, shared too
    try task::wait{ &threads, task = &a }
    try task::wait{ &threads, task = &b }
    counter::reset{ counter = &c }                             // alone: no loan lasts
    io::println_fmt{ &io, text = @fmt("{}", counter::get{ counter = &c }) }
}
```

12. `#shared` on a struct makes a **shared type**. Only a place whose type is a shared type is ever shared; a struct holding one isn't, and its shared field may be shared on its own.
13. A shared type is declared in a module (§10, Modules); one its `api.ctx` exports is restated opaque there, keeping the attribute, `#shared type Counter`, as every restatement of it does (§10, Re-exports), and one it doesn't export is the module's own. Its module's functions are its only operations, and are trusted to be race-free as public operations: declaring one is an unchecked declaration (§13, Unchecked operations), which `build::deny_unchecked` denies outside the directories it names (§19, rule 17). A struct isn't both `#shared` and `#loan_holder`.
14. **Built in place, never copied.** Outside its module, a value of a shared type, or of a type holding one, is never read whole, assigned, compared, passed to a read-only field, or returned. It comes into being as a call of its module's (a **constructor**) that initializes the place the call is written for: a `let mut`'s initializer; a field of a struct literal or an element of an array literal that is itself such an initializer, nested to any depth; and, inside the module, `return` of a literal of it or of another constructor's call (forwarding). A constructor's `E!T` is the one union whose payload may be one: its success goes to its place through `try` or `try!` (`let mut s = try gate::open{ ... }`), and is never held as a union, handled with `iferr` or tested with `is`. On its way there the value may be moved (a result, a `try`'s success, a literal's field are copied into the place as any value is): the module makes its representation valid to move until it is first used, part of the trusted declaration (rule 13). Once it is in its place and used, nothing moves it. It has no zero value outside its module, so a `let mut` of it has its initializer, and isn't an optional's or a union's or an error's payload, a pointer's or a slice's target, a read-only field's type (a function type's too), a const's or a static's type there; a struct's field, an array's element and a distinct type's base may be one. A literal's `..` gives no field of it. `for x in` copies an element, `for &x in` names its place. A generic type given one as an argument is checked as its declaration places its parameter: `?T` for `T` = `Counter` is an optional's payload.
15. It may be a generic argument where the instantiated body neither copies nor moves it: a generic fn whose body copies, moves, points to or zeroes a value of its parameter, as rule 14 has it, directly or by giving it to a generic fn that does, or whose signature places it where rule 14 doesn't let a shared type be, takes no argument that is or holds a shared type outside whose module the fn is. A fn that only gives `&x` to `mut` fields takes one. The error is where the fn is named, with a note where it uses its parameter so.
16. **Access modes**, part of signatures and so of function types (§5), binds, generic substitution, api restatements (§10, Modules) and summaries (rule 10): a `mut` field of a shared type is a **shared access**; `alone` after its type, `mut counter: Counter alone`, is an **exclusive access**, and `alone` goes nowhere else. An owner gives its place to an exclusive access while no loan of it lasts (rule 17); an exclusive parameter passes its access on, as either; a shared one never upgrades: `&p` of a place in a shared-access field, given to an exclusive access directly, through a bind, `..` or a function value, or in a start, is an error. A `mut` field of a type holding a shared type is exclusive over all of it.
17. **Shared loans.** In a lent bind (rule 7), `&p` given to a shared access is a **shared borrow**. A place keeps the mode of the field it was given to, not its type's (`counter::reset{ counter = &c, _ }` holds `c`, `counter::add{ counter = &c, n = 1, _ }` borrows it shared), wherever a function value that holds it goes: a bind written in another, a local given one or an alias of it, the branches of an `if` or a `match`, `..`, a `captures into` a handle, a summary. A place is borrowed shared only where every value the function value may be is known and each that gives it gives it to shared accesses; otherwise it is held. A fn's summary says what a function value it lends may be, the read-only fields of its own a value may be through those same forms, and where one isn't known, each such field of its own, whose callers' loans hold what they gave; so does a lend through a summary or a function type's contract, of a value given in a bind to another helper, by `..`, or captured, at every level. Shared borrows coexist across tasks. While any lasts, the lender may give `&p` only to shared accesses (calls, binds' calls and more starts), which touch only the shared place, under its module's synchronisation: they aren't writes of what the loan reads. A hold and a shared borrow of overlapping places conflict. Rule 10's summaries keep the kind, and a field that is a shared access at the call, its generic arguments substituted, is only ever borrowed shared. The handle can't outlive p (rule 8).
18. **No destruction.** The language destroys no shared value: its memory goes with its place. A failure partway through building a value abandons what was built (a leak of what it owns, never unsound); a constructor that acquires something and then fails releases it itself. A shared type that owns a resource offers an exclusive release, which its owner calls once its tasks end, and which its module makes safe to call once and harmless to follow.

The compiler names no std declaration for these: an error that says how to share a place with a task names a `#shared` type, or a pointer taken before the start, unchecked. std's own are in `sync` (§17): `Guarded(T)`, a value under a lock that tasks can wait on a condition of, and `Atomic(T)`.

### Entry point

1. `fn main { ... }` is the entry point.
2. Every field of `main` must have a capability type without fields (C variables and statics don't count, §15 rules 12 and 13), except a read-only field `args`. The runtime supplies them. A program declares only the ones it uses.
3. `args: [][]u8` holds the command-line arguments that follow the program, as bytes. std's top-level alias `Args` (§17) is that type too.
4. `main` may return `i32`: the program's exit code. Without a return type it exits with 0. It may also return `!` or `!i32` (§8, Errors), so that a small program passes a failure up with `try`: `ok` exits with its value, or with 0 for a bare `!`; an error is written to standard error, after what standard output holds, as `error: ` and the error with its payload and a line break, and the program exits with 1:

   ```ctx
use std::{Args, Fs, fs}
   error empty{ path: []u8 }

   fn main { mut fs: Fs, args: Args } -> ! {
       let size = try fs::size{ &fs, path = args[0] }       // writes error: fs::not_found
       if size == 0 { return empty{ path = args[0] } }      // writes error: empty{ path = notes.txt }
   }
   ```

   The error is written as `io::eprintln_fmt{ &io, text = @fmt("error: {}", error) }` would write it (§17, `io`): its full name, and each field of its payload as the language writes its type, or as its derived text (§13, Formatting, rules 5, 10 and 11), without looking for a writer. It is ctxlang code that the compiler writes around `main`, so a compiled program and `ctxc interp` write the same, and `main` needn't take an `Io` for it. A program that reports with more than that, or chooses its exit codes, returns an `i32`. Any other result type is an error, as is a `!` in a program whose std has no `io::write_err`, the put it is written through.
5. `#start` on a fn makes it the program's **start**, which runs `main`: the runtime calls it first, and the program's exit code is its result, an `i32`. Its context is capabilities without fields, which the runtime supplies as `main`'s, and any of these read-only fields: `argc: i32` and `argv: *?*u8`, C's; and `main: &fn{ args: Args } -> i32`, which calls `main` with its capabilities and `args`, and gives its exit code: for a `main` that returns a `!`, rule 4's, 1 after the error is written, so a start fn of a program's own gets the same report without doing anything for it, and one that never calls `main` gets none. std's (§17, `rt`) gives the runtime memory for function values' records (`pages_set`, beyond the little the runtime keeps itself) and the fn that writes a thread's standard output out when it ends (`ends_set`), sets up the platform, sets the stack limit (§15, rule 13), gives `main` its `args`, and writes standard output's buffer out once `main` returns. A start fn of a program's own that doesn't call `rt::pages_set` has only the runtime's own: past it, a bind or conversion that needs a record panics.
6. `#panic` on a fn makes it the program's **panic fn**: every panic calls it, `@panic` and the checks that panic alike. Its context is capabilities without fields, supplied as for `#start`, and any of these read-only fields: `msg: []u8`, the message; `file: []u8`, `line: u32` and `col: u32`, the panic's position, with a line of 0 for a panic without one, whose file is the program's path. It returns nothing, and it shouldn't return at all: the program stops at once if it does, or if it panics. Its own frames aren't checked for stack overflow, so it can report one. A panic on any thread calls it once for the program: a panic on another thread meanwhile waits for the program to end, and one on the thread that reports traps. std's (§17, `rt`) writes standard output's buffer out, then `FILE:LINE:COL: panic: MSG` (or `PROGRAM: panic: MSG`) to standard error, with `panic in task NAME:` for a panic in a task that runs on a worker, NAME being its task fn's (a task run at once is part of its starter), then the panic's call path, a line for each function (Call paths, below), and exits with 134. A panic fn of a program's own reads the path, or writes it as std's does, with std's `rt` (Call paths, rule 9).
7. Each is a fn with a body and no generic parameters, and neither may take a `Build` (§19). std declares one of each. A program's own replaces std's, so a program for a target without an OS can supply both; one with neither has no start, and a panic stops it at once. Two in the program, or two in std, are an error.
8. A program is **threaded** if it has a callback that C may call from any thread (§18, Callbacks, rule 6), as std's thread entry is, so a program that can start a thread is one: only such a program can run ctxlang code on more than one thread. Its runtime keeps the stack limit and the records of function values for each thread, behind a lock where threads share them, and its `#thread_local` statics are per thread (§15, rule 13). Any other program pays nothing for threads: the stack limit and those statics are plain globals, nothing is locked, and no thread library is linked. Which it is depends on the source alone.

### Call paths

```text
lib/script/nwarg.ctx:41:17: panic: index 5 out of bounds for length 3
  at nwarg::param (lib/script/nwarg.ctx:41:17)
  at routines::get_tag (lib/engine/routines/core.ctx:210:9)
  at scripts::run_program (lib/engine/scripts.ctx:88:5)
  at main (main.ctx:30:5)
```

1. A panic's **call path** is the calls in progress on its thread when it happened: the function the panic is in, then the function that called it, and so on. std's panic fn (Entry point, rule 6) writes it to standard error under the panic's line, which is as it was, a line for each function, innermost first: two spaces, `at NAME (FILE:LINE:COL)`. `ctxc interp` writes the same lines.
2. NAME is the function's name with its namespaces, and for a generic fn's instance its arguments: `list::push(i32, arena::Arena)`. FILE is the file that declares it, as a compile error names it (§21, rule 2). The first line's position is the panic's own; every other line's is that of the call the function made, at the `{` of its context, where an error about the call is. So each line but the first reads: this function, at this place, called the one above.
3. **What is in a path.** Every function of the program and of std that a call went through, a recursive one as often as it is in progress. Code the compiler wrote isn't: the code of a bound function or a function value, a conversion between function types (§5), a derived `==`, `@hash` or text (§13), an `@fmt`'s own function. A call through one of these is a line for the function that made it and a line for the function it reached: `apply(i64)`, then the `pick` its `f` was bound to. A path ends at `main`, at a test's fn (§20) or at a task's fn (rule 6): what called those is the runtime's.
4. **A long path** is written as its first 16 lines and its last 8, with a line between them that counts the rest: `  ... 10898 more frames`. A recursion that overflowed the stack is such a path.
5. **Where less is known,** the line says so, and never guesses:
   - `  at NAME (FILE)`, without a position: the function is known and where in it is not. That is a call the compiler wrote into it, as the end of a task handle's scope (§15, Tasks, rule 6), and a call past line 1048575 or column 4095 of its file, which a frame doesn't hold.
   - `  at C code (no position)`: C called a callback here (§18, Callbacks). The line above it is the callback, and the line below it the function that called into C, as a library that sorts with the program's comparison; on a thread the program didn't start, it is the path's last line.
   - **A panic without a position** (`PROGRAM: panic: MSG`) has a path all the same. For std's own (`rt::fail`) and for a native's, its first line is the function that called it, at that call. For a stack overflow it is the function that made the call that didn't fit, at that call: the function called isn't in the path. Reporting it takes no stack below the limit: the path is read from the frames as they are (rule 8), and the panic fn's own frames aren't checked (Entry point, rule 6).
   - A panic of the runtime's own, for memory for function values (Entry point, rule 5) or an `@record_copy` into too few bytes (Tasks, rule 5), has no path: only its line.
6. **Threads and tasks.** Each thread has its own path. A task that runs on a worker (§17, `task`) has a path that starts in the fn its bind calls and ends with where it was started, `  started at NAME (FILE:LINE:COL)`: the function that called the start, and the start's position. What that function's own callers were isn't kept: the starter has gone on. A task run at once is called by its start, so its path goes on through `task::start` into its starter.
7. **Which builds keep their paths.** `ctxc run` and `ctxc exe` of an executable at optimization level 0 or 1, which is every program without a build program and every executable whose build program doesn't call `build::optimize` (§19, rule 6); and `ctxc test` of any executable, at any level, since a test's failures say which calls led to them (§13, Checks, rule 9). An executable at level 2 or 3 keeps none: it asked for speed, and the paths cost a few percent (rule 8). `build::trace_calls{ &b, exe, on }` says otherwise, either way, for `run`, `exe` and `test` alike: `on = true` for an optimized executable whose panics should say how they were reached, as a tool that tests an engine, and `on = false` for one that gives them up. Without its paths, a panic's path is its first line alone, the function the panic is in: that costs nothing while the program runs, and is in every build. A program's behaviour is the same either way but for those lines.
8. **What it costs** (internals.md, How ctxlang maps to C): every function takes its caller's frame as a hidden first parameter, a function that calls has a frame of three words, and each call stores its position in it, one store. Nothing is kept in memory that outlives a call and nothing is undone on return, so a function the C compiler inlines with all it calls pays nothing. Measured on Windows with gcc: 4% on ctxc checking itself, 4% on a game's script VM at `-O2`, whose instructions take about twenty cycles each, 8% on a video decoder at `-O2`; an executable is 9% to 33% larger, its functions' names and the stores.
9. **For a panic fn, and anywhere else.** std's `rt` (§17) gives the path as values: `rt::count_frames{ &stack }` is how many entries it has and `rt::get_frame{ &stack, index }` entry `index`, innermost first, an `rt::Frame`: `name`, `file` (empty if it has none), `line` and `col` (0 where the position isn't known) and `kind`, an `rt::FrameKind`: `call`, `c_code` or `start` (rule 6). Both take a `mut stack: rt::Stack`, which a panic fn may take as any capability. While a panic is reported they give the panic's path; at any other time the caller's own, whose entry 0 is the function that asks, at that call. `rt::write_path{ &io, &stack }` writes a panic's path as rule 1 has it, for a `#panic` fn of a program's own; one that calls none of these writes no path. They are functions, not builtins: the runtime keeps the frames, and reading them needs nothing only the compiler knows (§13, rule 6).
10. **Under `--json`** (§21, rule 11) a panic's lines are the program's own text on standard error, as without it: `ctxc run` doesn't read what the program writes. The lines have this one shape so that a reader takes them apart: a line that starts with two spaces and `at `, `started at ` or `... ` after a panic's line is of its path. A test's panic is given as values in its record (§20, rule 15).

## 16. Open questions

Settled questions are removed, and the rest keep their numbers.

- **1. Dangling pointers across calls:** what a call keeps and returns is checked, by its callee's summary or its function type's contract (§14, Escape check), what it returns of a `mut` field's place, or of what that place holds, included; what a function stores of a `mut` field in another field's place or pointees remains outside the check (rule 4).
- **3. Allocator instance mismatch:** `alloc::resize`, `new` and `free` take the allocator's state on each call, and passing a different `S` instance of the same type than the memory came from isn't caught. Brands would close this. Lists, maps and builders keep a pointer to their state, so they can't mix instances. std's heap can't be mismatched this way: every `heap::Heap` hands out blocks of the one platform heap, so any of them frees a block any other gave out.
- **5. File = namespace:** should each file implicitly be a namespace?
- **6. Imports:** some form of `use list::List` to shorten long paths?
- **7. Variant shorthand:** should `.variant{...}` be allowed when the expected type is known?
- **9. Large stack frames:** should the compiler error or warn above a size limit? (Page allocation is now the `Mem` capability, §15, and `mem::release` frees pages, §14, rule 3.)

## 17. Standard library

1. The standard library is ctxlang source (`std/*.ctx`, and, for each folder directly in `std` that holds an `api.ctx` and so is a module, §10, Modules, every file in it at any depth) and one platform layer: `std/os/windows`, or for Linux and macOS `std/os/posix`, which they share, with `std/os/linux` or `std/os/macos` beside it. Every file of it declares its declarations in `namespace std` (§10, std's namespace). It is part of every program, with the layer of the platform it is built for. A build program has more, which isn't std's: ctxc's `build` and its lexer and parser, files of the build program's top level (§19, rule 16). `ctxc interp` builds a program with the interpreter's layer, `std/os/interp`, instead, and the `target.ctx` of the platform it runs on; there, a `#start` fn's `argv` (§15, Entry point) is UTF-8 on every platform, where Windows' C gives the ANSI code page's bytes. Its extern fns (§18) are the operating system's and the C library's, except for a few that the runtime provides in C: panics without a position, memory for function values' records, and a thread's name, stack limit and end (`rt`), and floats as text and back (`ascii`), which a program links only if it uses them. Of std's capabilities only Windows' `os::Net` and `os::Random` name a library (§18, Extern functions, rule 11), `ws2_32` and `bcrypt`, so a program links Winsock only if it reaches a socket, and bcrypt only if it reads the system's random source; what std's other extern fns call is in the libraries every program links. Its state for the whole program is statics (§15, rule 13).
2. Nothing of it is visible as if declared at the top level: a program names it by its path, `std::math::sqrtf`, or through a `use` (§10, `use`), so a namespace of the program's named like one of std's, a `math` of its own, hides nothing and is hidden by nothing.
3. It allocates only through an allocator the caller passes in (§14), and does IO only through an `Io` or `Fs` the caller passes in (§15). Only `mem` and `heap` take memory from the system, through a `Mem` the caller passes in.
4. A platform layer declares namespace `os`: what the rest of std needs from the operating system, over extern fns to the OS's own C functions and, through its capability `os::Proc`, C variables (§15, rule 12). Every layer declares the same functions and an `os::Proc`, so std's other files are the same on every platform, and each function that can fail declares the same set (§8, Errors, rule 14), `fs::Error`, `proc::Error`, `net::Error` or `stop::Error`, whichever of it its OS gives, so a program checks the same on every platform. Linux's and macOS's share `os` and differ in namespace `sys`: the C library's numbers and layouts, and the functions it names differently. What the platform is, apart from how it is reached, is namespace `target`, in each platform's `target.ctx`: `OS`, `ENV_CASE`, `is_absolute` and `has_root`. The interpreter's layer, `std/os/interp`, is over extern fns that only `ctxc interp` provides (`ctx_interp_*`); what it can't do (standard input, files, other programs, the network, waiting for a request to stop that only the console could make) stops the run.

| Namespace | Contents |
|---|---|
| `slice` | Helpers for built-in slices (§12): `empty`, `cast`, `copy`, `fill`, `eq_bytes` |
| `c` | What calling C needs (§18) besides the language's: functions over `cstr` (§12), which a literal is itself (§11, Literals, rule 6): `len` (the bytes before the NUL), `bytes` (a view of them) and `copy` (bytes and a NUL from an allocator, for text made when the program runs; fails with `c::has_nul{ at }` or `alloc::out_of_memory`). |
| `Args` | Declared at the top level: `type Args = [][]u8`, the type of `main`'s `args` (§15). |
| `Os` | Declared at the top level, in `proc.ctx`: `enum Os: u32 { windows, macos, linux }`, an operating system a program is built for: the one this program runs on (`proc::os`, and the layer's `os::OS`), and the one a build is for (`build::os`, §19). |
| `Io`, `Fs`, `Mem`, `Proc`, `Threads`, `Net`, `Stop`, `Clock`, `Random`, `Test` | Declared at the top level: `capability Io` and so on (§15), in `io.ctx`, `fs.ctx`, `mem.ctx`, `proc.ctx`, `task/api.ctx`, `net.ctx`, `stop.ctx`, `clock.ctx`, `random.ctx` and `test.ctx`. `Test` includes `Io`, `test::State` (§20) and `rt::Stack`, for the calls that led to a check (§13, Checks, rule 9). `Proc` includes `Io`, since the programs it starts share the console. `Io`, `Fs`, `Threads`, `Net` and `Stop` include `task::Cancel`, `Net` includes the layer's `os::Net` and `os::Tls` (rule 4), `Stop` the layer's `os::Stop`, `Clock` the layer's `os::Clock`, `Random` the layer's `os::Random`, and `Threads` includes `os::Threads`, `Mem` (the task backend keeps its table in pages), `task::Waking` (`task::State`, the backend's table, and the layer's `os::Events`: what waking the tasks that wait on a `sync::Guarded` needs, §17, `sync`) and `task::Cancel`. Each includes its namespace's `State` too (`io::State`, `proc::State`): std's state for the whole program, as statics (§15, rule 13). The layers' capabilities that name C libraries (§18, Extern functions, rule 11), linked only by a program that reaches one of their extern fns: on Windows `os::Net` names `ws2_32`, `os::Random` `bcrypt`, and `os::Tls` the static archives `libssl.a` and `libcrypto.a` (OpenSSL 3, MSYS2's in the C compiler's path, or `CTX_LIB_PATH`'s), then `crypt32`, `ws2_32` and `bcrypt`; on Linux and macOS `os::Tls` includes `sys::Tls`, which names Linux's `:libssl.so.3` and `:libcrypto.so.3`, the distribution's by their files' names, and macOS's archives `libssl.a` and `libcrypto.a` (Homebrew's `openssl@3`, whose two prefixes are its `dirs`) and the frameworks `Security` and `CoreFoundation`. |
| `rt` | What starts a program and reports its panics (§15, Entry point): `start`, std's `#start` fn, and `report`, its `#panic` fn. `Stack`, a capability whose `#stack_limit` static `limit` is the stack limit (§15, rule 13), which `start` sets. `c_args` gives a layer the command line's arguments from C's `argv`. `pages_set` gives the runtime `record_pages` or another fn for memory for function values' records, and `ends_set` gives it `thread_ends`, which writes a thread's standard output out when the thread ends. `thread_begin` sets a new thread's stack limit and name, and `thread_name` is the calling thread's, empty on the main thread. `thread_runs` tells it the task a worker runs, for a path's last line. `fail` panics without a position, with a message that needn't be a literal; `Message`, `message`, `add`, `add_u64` and `fail_with` build one. Call paths (§15, Call paths): `Frame` (`name`, `file`, `line`, `col`, `kind`) and `FrameKind` (`call`, `c_code`, `start`), `count_frames` and `get_frame`, which take `mut stack: Stack`, `write_path` (a panic's path to standard error, as `report` writes it), and `write_frames` (the path from an entry on, with the words that start its lines: what `write_path` and `test::write_callers` are). |
| `thread` | `task`, `thread`, `mutex`, `condition` and `sync` are one module, `std/task/` (rule 1; §10, Modules), whose `api.ctx` is all that the rest of std, the platform layers and programs name of them; its table, workers and wait lists are inside. What a thread does to itself: `sleep` (at least `nanoseconds`; in a task asked to stop, until then: it waits on the task's cancel object; under a deadline, until the deadline if it comes first) and `yield_now`; `current_id`, a number unique to the calling thread while it runs. A thread of its own: `Handle(R)`, a loan holder (§15, Tasks, rule 4) that holds its result once joined; `spawn(R)` (`run: &thread fn{} -> R into handle`: a new thread runs it, with `task`'s stack size; fails with `out_of_resources`), `join(R)` (waits for it and gives its result; ends the handle's loan) and `end(R)`, its scope end, which joins one the handle still has. Each takes `mut threads: Threads`. `entry`, the platform layer's first call on a thread it started (`os::thread_create`): a task's worker, or a spawned thread, as its start's first field says. Tasks (`task`) run concurrently on workers the backend keeps; a thread that outlives every scope starts through the platform layer, which is unchecked. |
| `task` | Tasks (§15, Tasks; internals.md, Tasks), with the Threaded backend: each running task has a worker, a thread of the operating system, and a blocking call blocks it. `Task(R)`, a task's handle, which holds its result once it has ended, and `Group`, tasks that end together, both `#loan_holder`, whose scope ends are `end` and `cancel_all`; a `Group`'s settings, `failures`, a `Failures` (`stop`, the zero: its first failure cancels the others and is `wait_all`'s; or `keep`: a failure cancels nothing, and the group holds a copy of its error, in order of failure, in the backend's own memory), and `kept`, the most failures a keep group holds at once, 0 for 64: the oldest stay, and those past it, or without memory, are counted and dropped; the errors `cancelled` (what a blocking call fails with in a task asked to stop), `deadline_passed` (what one fails with past the deadline it runs under) and `out_of_resources`, and `Stopped`, the set of the first two; `start(R)` (maybe concurrently, maybe at once, on the caller's thread: no error; at once past the limit, without a thread or room in the table, and in the interpreter), `start_concurrent(R)` and `start_blocking(R)` (concurrently, or `out_of_resources`; the interpreter stops at them), and `start_in`, `start_concurrent_in` and `start_blocking_in` for a group, each lending its `run: &thread fn` into the handle; `wait(R)` (`-> R from task`, §14, Escape check, rule 9: the task's result; the handle is zero again), `wait_for(R)` (whether it ended within `nanoseconds`), `cancel(R)` (asks it to stop, waits, gives its result), `end(R)` (what a handle's scope ends with: `cancel` unless it is zero, the result dropped), `wait_all` (the first error of the group's tasks, which cancels the rest; success for a keep group, whose held failures stay readable until its scope ends), `wait_all_for` (whether the group had no task left within `nanoseconds`; 0 looks without waiting, and a waiter asked to stop stops the group and waits to the end) and `cancel_all` (which also drops a keep group's held failures unread and frees them) for a group; for a keep group, `wait_failure` (`-> Stopped!?error from group`: its oldest held failure, taken from it, waiting for one while it has tasks; null once it has none and holds none; a waiter asked to stop, or past its deadline, fails with `cancelled` or `deadline_passed` and leaves the group running, as a blocking read does, a held failure first), `wait_all_failures(S)` (`realloc: alloc::Fn(S)`, `mut heap: S`, `-> ![]mut error from group`: waits as `wait_all` does, then gives every held failure, oldest first, in a slice from the caller's allocator, which the caller frees, and holds none; `alloc::out_of_memory` leaves them held) and `count_dropped` (a `u64`, from the group's start or its last `cancel_all`); both waits panic on a stop group; `check_cancelled` (`cancelled`, or `deadline_passed`, for code that computes between blocking calls); `run_within(T, E: error)` (`mut cancel: Cancel`, `nanoseconds`, `run: &fn{} -> E!T`: runs `run` with a deadline that many nanoseconds from now on the calling thread's blocking calls, and gives its result; past the deadline each call that is waiting stops and fails with `deadline_passed`, and so does each made after it until `run` returns, when the deadline is gone; inside another the earlier holds, and the outer is back once `run` returns; outside a task too, on main's thread; a task `run` starts concurrently doesn't run under it, but a wait under it cancels what it waits for when it passes; a task run at once runs under it; a cancel wins over it); `set_limit` (busy workers past which `start` runs a task at once, 64 by default) and `set_stack` (workers' stacks, 8 MiB by default). Each but `run_within` takes `mut threads: Threads`. A worker waits 10 seconds for its next task, then ends. Cancelling a task asks it to stop: its blocking calls fail with `cancelled` (`io::read` returns 0, `thread::sleep` returns early), those that wait for long wait on its cancel object too (child pipes, child waits, standard input, sleep, the network, stop's waits), and `fs`'s are checked before they block; a task that waits for another and is asked to stop cancels it. A deadline stops the same calls the same way, with `deadline_passed`: their waits end at it. For std's blocking calls: `Cancel`, a capability whose `#thread_local` statics are the calling task and the calling thread's deadline (`Io`, `Fs`, `Net`, `Stop` and `Threads` include it), with `check` (`cancelled`, then `deadline_passed`), `get_stop_error` (which of the two a wait that stopped fails with), `can_stop` (whether a call's wait can be stopped: in a task, or under a deadline), `get_time_left` (until the deadline, `FOREVER` without one), `get_cancel_object`, `begin_synchronous` and `end_synchronous` (around a call only Windows' CancelSynchronousIo interrupts). `State`, the backend's table, and `Waking`, which includes it and the layer's `os::Events`: what waking the tasks that wait on a `sync::Guarded` needs, which `Threads` includes and a guarded value keeps. |
| `mutex` | `Mutex`, a lock one thread at a time holds, not recursive: Windows' slim reader/writer lock, or a `pthread_mutex_t`. `make`, `lock`, `try_lock` (without waiting: whether it locked), `unlock`, `free`. Each takes `mut mutex: Mutex` but `make`, and no capability: they only wait. |
| `condition` | `Condition`, which threads wait on with a mutex: Windows' condition variable, or a `pthread_cond_t`. `make`, `wait` (unlocks the mutex, waits for a signal and locks it again, and may wake without one), `wait_for` (as `wait`, giving up after `nanoseconds`: false if it did; it reads the clock, so it takes `mut threads: Threads`), `signal` (one waiting thread), `broadcast` (all of them), `free`. |
| `sync` | What several tasks and their starter use at once, checked (§15, Tasks, rules 12 to 18): two shared types of `std/task/`, reached only through these functions, which are race-free whatever tasks call them at once. `Guarded(T)`, a T under a lock: `make(T)` (`mut threads: Threads`, `value`: one built in place, `let mut g = sync::make(T){ &threads, value }`), `with(T, R)` (runs `run`, an `Action(T, R)`, which is `&fn{ mut value: T &into value } -> R captures into value`, on the value under the lock, then wakes the tasks waiting in `when`, on every path, failures included, and gives what `run` returned), `when(T, R, E: error)` (`mut threads: Threads`; waits until `ready`, a `&fn{ value: T } -> bool`, holds of the value, then runs `run` as `with` does; on every round, its first and each after a wake, it checks cancellation and the deadline first, then `ready`, and fails with `task::cancelled` or `task::deadline_passed` having run nothing: `-> error(E, task::cancelled, task::deadline_passed)!R from run`), `get(T)` (a copy of the value, under the lock) and `swap(T)` (puts `next` in its place, wakes the waiters, and gives the value it replaced). A `Guarded` guards T's own bytes: what T reaches through a pointer or a slice is shared as any pointer's target, unchecked, and `get` and `swap` copy T, pointers and all. A T whose parts point at each other (a list over an arena in T) is set up in place after `make`, inside `with`, whose `run` may keep the value's place in the value. `ready` must depend only on the value, and callbacks are to be short and never wait; taking the lock isn't cancellable. A task in `when` waits on its cancel object, which a wake signals as a stop does, and a thread outside a task on a condition (internals.md, Tasks, Waiting on a guarded value). `Atomic(T)`, a T that tasks read and write at once, each access atomic (§13, Atomics): an integer, a `bool`, an enum or a pointer (`?*T` too). The atomic access guards the value itself, a pointer's target not at all, and what its stores keep is checked as any store's (§14, Escape check): `store` and `exchange` say `value into atomic` and `compare_exchange` `desired into atomic`, so a local's address can't be kept in an atomic that outlives it, and what a load, an exchange or a compare and exchange gives holds what the atomic holds (`from atomic`), never what `expected` points to. `atomic(T)` builds one in place, and `load`, `store`, `exchange` (the value it replaced), `compare_exchange` (stores `desired` if the value is `expected`: null if it did, otherwise the value found), `add` and `subtract` (integers only: the value before, wrapping) work on it, each also with `_relaxed`, `_acquire`, `_release` and `_acquire_release` where §13, Atomics, has that order. Neither is destroyed (§15, Tasks, rule 18), and neither needs to be on std's platforms: Windows' slim reader/writer lock and condition variable need nothing, and glibc's and macOS's pthread mutexes and conditions, initialised statically (`mutex::make`, `condition::make`), hold nothing out of line. Only `make` and `when` take a capability: a `Guarded` keeps the `task::Waking` that `make` was given. |
| `proc` | `Proc` includes the layer's `os::Proc` (rule 4) and `Io`. The errors `not_found`, `permission_denied`, `broken_pipe` (a `write` to a child's input after the child closed it, on every platform: std's start ignores SIGPIPE on Linux and macOS, internals.md, Broken pipes), `bad_argument` (`spawn` and `run` given an argument that can't be passed as it is, and nothing started: one with a NUL byte, on every platform, or on Windows, for a batch file, one with a CR or an LF, or a command line longer than cmd.exe's 8191 characters) and `other{ code }`, and `Error`, the open set a layer's call may fail with: those, `task::cancelled` and `task::deadline_passed`, which `read`, `write`, `wait` and `wait_for` fail with in a task asked to stop and past a deadline, leaving a child as it was, and `run` too, having killed and waited for its child; `run` (starts a program found on PATH, with extra `KEY=VALUE` environment entries, sharing standard input, output and error, and returns its exit code, a `!i32`: 128 + N if signal N killed it), `spawn` (starts one without waiting for it, with `Options`, and returns a `!Child`), `wait` (waits for a `Child`, once, returns its exit code as `run` does, ends what is left of its group with `leftovers = kill`, and releases it: its handle, its Job Object, and its pipes still open, which it closes and sets to null), `wait_for` (as `wait`, giving up after `nanoseconds`, a `!?i32` that is null while the child runs; 0 looks without waiting, and a wait that gives up releases and ends nothing), `kill` (ends a child at once, with its group if it has one; its exit code is then 128 + 9 on every platform, and it must still be waited for), `release` (lets go of a child without waiting for it: it runs on, its pipes still open are closed, and what its options said stays; on Linux and macOS a child that has ended is reaped at once, and one still running once it has ended, when this program next spawns, waits for or releases a child, up to `RELEASED_MOST`, 4096, at once; on Windows its group's Job Object is held, spared, while anything runs in it, and closed at the same times after that), `count_released` (how many released children std still holds, a `u64`), `mark_group` (a `!GroupMark` of a child started with `group` or `detached`, not yet waited for: `group`, the group's id, `started`, when its first process started as the system counts it, and `boot`, which start of the system that was in, Linux's boot_id and macOS's kern.bootsessionuuid hashed, 0 on Windows: numbers to keep in a file and give back) and `end_group` (ends what is left of a marked group, at once, as `kill` does, from this program or another, and gives whether anything was: only where the system is in the mark's start and the group is the mark's, its first process running with the mark's start, or else every process with its id started after it, which a group that took the number since and lost its own first process would pass for, needing the system to give out every other id first; Linux's processes are read from /proc, macOS's from proc_listpids and proc_pidinfo, and SIGKILL ends the group; on Windows a group's Job Object is named `Local\ctx-group-ID-STARTED` and ended by name while a program holds it, the one that started it until it has waited for the child or ended, a released group's while anything runs in it, so what a group with `leftovers = keep`, or released, leaves after that program has ended isn't found), `read` (some of what a child writes to a pipe; 0 at its end), `write` (all of the bytes into a child's input) and `close` (a `?Pipe`, which it sets to null), `processors` (how many processors the program may run on), `env` (an environment variable, or null), `environment` (the environment's `KEY=VALUE` entries), `exe_path` (this program's executable), `os` (the operating system, an `Os`). `Options` has defaults (§7, rule 4): `env` (extra entries, `[]`), `unset_env` (names of this program's variables the program doesn't get, `[]`; one `env` gives too is as `env` says), `dir` (the working directory, `""` for this program's), `stdin`, `stdout` and `stderr`, each a `Stdio` (`inherit`, this program's own stream, the default; `ignore`, the null device; `pipe`, one this program holds the other end of; `file{ file }`, an open `fs::File`, of which the child gets its own copy), `group` (`false`; a process group on Linux and macOS, which a terminal's Ctrl-C doesn't reach, and on Windows a Job Object and a console process group of the child's own, `CREATE_NEW_PROCESS_GROUP`, with Ctrl-C off for it and what it starts, so that a Ctrl-C typed in a shared console doesn't reach them either; `kill` ends it whole), `leftovers` (a `Leftovers`, for a group: `kill`, the default, which `wait` ends what is left of the group with once the child has ended, killing the process group before the child is reaped so that its id can't be another group's, or closing a Job Object that ends what is in it; or `keep`, which leaves it running) and `die_with_parent` (`false`; the child ends when this program does: on Linux when the thread that started it does, `PR_SET_PDEATHSIG`, and on Windows through a Job Object that ends it when it is closed; once the child has ended, what it started is let go of unless `wait` ends it with `leftovers = kill`, on Windows by clearing the job's `JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE` before closing it; macOS has no such thing, and ignores it) and `detached` (`false`; the child runs on its own, in a group of its own as with `group`: on Linux and macOS in a session of its own, `setsid` (macOS's `POSIX_SPAWN_SETSID`), without a controlling terminal; on Windows in a console of its own that shows no window, `CREATE_NO_WINDOW`, a console process group of its own, and out of a Job Object this program is in, `CREATE_BREAKAWAY_FROM_JOB`, where the job lets it go, as std's do, `JOB_OBJECT_LIMIT_BREAKAWAY_OK`, and else in it) and `strict_batch_arguments` (`false`; on Windows a batch file's argument with a `"` fails with `bad_argument` too, below). On Windows a program without a console, one that hides it (§19, rule 7) among them, starts every child in a console of its own without a window. A `Child` has `id` (a process id, or a process handle on Windows), `group` (the group's id or Job Object's handle, 0 without one), `cleanup` (what `wait` does once the child has ended, for the platform's layer: the process group it kills, or on Windows the Job Object whose leftovers it lets go of; 0 for nothing), `dies_with_parent` (`false` by default: Options' `die_with_parent`, where the platform does it) and `stdin`, `stdout` and `stderr`, each a `?Pipe` (`id`, a file descriptor or a HANDLE). Starting a program on Linux forks, so that the child can ask to end with its parent; macOS starts one with `posix_spawnp`. On Windows argv[0] is found as Windows finds a program (without an extension it is NAME.exe, never found through PATHEXT), and the full, normal path found (`t.bat\.` is `t.bat`) is what is started. One whose path ends in `.bat` or `.cmd`, in any case, is a batch file, which cmd.exe reads its command line for, by rules of its own (`a&calc` would run calc): `spawn` runs it as `cmd.exe /e:ON /v:OFF /d /c ""SCRIPT" ARGS"`, cmd.exe from the system directory and SCRIPT that path. Each argument is quoted if it is empty, ends in `\`, or holds anything but ASCII letters, digits and `#$*+-./:?@\_`; a `"` in it is written `""` and the backslashes before a quote are doubled; a `%` is written `%%cd:~,%`, which cmd.exe reads back as `%`; and one with a line break, or a line longer than cmd.exe's 8191 characters, fails with `bad_argument`. So no argument runs a command or expands a variable in the line cmd.exe is given, and a batch file that hands `%*` straight on to a program that reads its command line by the UCRT's rules, as Node does, hands it each argument as it was. A batch file that parses its arguments again (`set A=%~1`, `call`, delayed expansion) can still run or expand what they hold, and a program that reads its command line with `CommandLineToArgvW` (std's `args`) or msvcrt.dll reads `""` inside quotes as a `"` that ends them, so one argument with a `"` splits there (`a" --x` is `a"` and `--x`): `strict_batch_arguments` refuses such arguments (internals.md, Batch files). A child has SIGPIPE's default action, unblocked, which this program's start turned off for itself. No function starts a thread. Every function takes `mut proc: Proc`. |
| `pty` | A program on a pseudo-terminal, as a terminal's window runs its shell. `spawn{ &proc, argv, options }` starts one, found and failing as `proc::spawn`'s, with the terminal as its controlling one, in a session of its own, and returns a `!Pty`; `Options` (each with a default): `env`, `unset_env`, `dir` and `strict_batch_arguments` as `proc::Options`', `size` and `grace`. `Size` is `columns` and `rows` in cells (80 and 24; below 1 is taken as 1, and past 32767 as that), and `width` and `height` in pixels (0, not known). `read` (some of what was written to the terminal, waiting for it; 0 once nobody holds the terminal and all was read), `write` (all of its bytes, as if typed, waiting while there is no room; `proc::broken_pipe` once the terminal has ended), `resize` (never waits), `wait` (the program's exit code, as `proc::wait`'s, any number of times) and `wait_for` (as `wait`, giving up after `nanoseconds`: null) are for any tasks at once; a cancel or a deadline stops them as `proc`'s, a `read` without losing anything. `close`, once, after every other call has returned, ends the terminal as closing its window does (SIGHUP, or CTRL_CLOSE_EVENT), gives what is on it `grace` nanoseconds (1 second) to end, then ends it, and lets go of what the Pty took: the program, and on Windows what it started that is attached to its console, on Linux and macOS what is in front or in the program's own process group and doesn't ignore SIGHUP. What isn't on the terminal goes on: a program with windows of its own, one that `nohup` or `setsid` started, a job in the background that the shell doesn't tell; it isn't stopped by a cancel or a deadline. `Error` is `proc::Error`. On Windows it is a pseudo console (ConPTY, Windows 10 1809), whose `read` gives what makes the same picture, not the bytes the program wrote; std/pty.ctx says how else the systems differ. |
| `fs` | `File`, `Mode` (`read`, an existing file; `read_write`, an existing file to read and write, keeping what it holds; `write`, which creates or empties it; `append`; `create`, a new file to read and write, failing with `exists`; `create_private`, the same, a file only its owner may open, for a secret: 0600 on POSIX, on Windows a protected DACL of one entry, its owner's), `Kind` (`file`, `directory`, `link`, a symbolic link or on Windows a junction, `other`), `Entry` (`name`, `kind`); the errors `not_found`, `permission_denied`, `is_directory`, `exists`, `not_directory`, `not_empty`, `bad_file`, `broken_pipe` (a write to a pipe, a FIFO or a Windows named pipe, whose reader has gone) and `other{ code }` (the OS's number), and `Error`, the open set a file call may fail with: those, `task::cancelled` and `task::deadline_passed`; `open`, `read`, `write`, `seek` (to an offset from the start), `read_at` (fills a buffer from an offset, short only at the end of the file, without the file's position: `pread`, or `ReadFile` at an offset on Windows, so tasks may read one open file at once; the position is unspecified after it), `make_sparse` (a write past the end leaves a hole, where the file system can, rather than writing the zeros: for NTFS, as Linux and macOS do so with any file), `set_size` (cuts the file, or lengthens it with zeros), `sync` (waits until what was written is on the disk), `close`, `size`, `remove`, `make_dir`, `remove_dir` (an empty directory; it fails with `not_empty` otherwise, so removing a tree is the caller's: its entries first), `rename` (replacing any file at the new path), and `read_all` (into memory from an allocator), `write_all`, `write_private` (a new private file, `create_private`'s, failing with `exists` if one is there, so that a file made otherwise is never written to), `is_private` (whether only its owner may open a file: on POSIX a regular file, not followed if a link, whose group and other permission bits are clear; on Windows one whose DACL, read as SDDL, allows nothing to any trustee but Owner Rights and the file's owner, and isn't null), `list` (a directory's entry names, sorted, in one allocation, which `list_free` frees), `list_entries` (a directory's `Entry`s, sorted by name, each with what it is, a link as a link, in one allocation, which `free_entries` frees), `get_kind` (what is at a path itself, not following a link: lstat's, statx's on Linux, a handle with `FILE_FLAG_OPEN_REPARSE_POINT` on Windows), `resolve` (a path in full with every link followed and `.` and `..` gone, as the system spells it, into memory from an allocator: realpath's, or `GetFinalPathNameByHandleW`'s with `/` for `\` on Windows, `C:/x` and `//host/share/x`; something must be there) and `make_absolute` (a path joined to the working directory unless it is absolute, into memory from an allocator; on Windows `\x` gets the working drive, and `C:x` that drive's working directory, as `GetFullPathNameW` of `C:` gives it); `is_absolute` (on Windows only a path from a drive's root, `C:\`, or with two separators, `\\host\share`) and `has_root` (whether a path starts from a root or a drive rather than from the directory it would be joined to: an absolute path, and on Windows `\x` and `C:x` too). Every function but `is_absolute` and `has_root` takes `mut fs: Fs` and returns a `!T`, or a bare `!` (`close`, `remove`, `make_dir`, `remove_dir`, `rename`), that fails with the errors its body can produce (§8, Errors), and `read_all`, `list`, `list_entries`, `resolve` and `make_absolute` with `alloc::out_of_memory`. A `File`'s `id` is the OS's handle: a file descriptor, or a Windows HANDLE. On Windows a path of any length up to Windows' 32767 units works, without a long-path-aware manifest or the LongPathsEnabled key: one whose full form (`GetFullPathNameW`'s: `/` as `\`, `.` and `..` gone, joined to its working directory, a part's trailing dots and spaces dropped) is 248 UTF-16 units or more goes to Win32 as the verbatim path of that full form, `\\?\C:\x` or `\\?\UNC\host\share\x`, which names what the plain path would; a shorter one goes as written, as does a long one whose full form is a device's (`NUL`), and one that starts with `\\?\`, `\\.\` or `\??\` is the caller's, left alone (internals.md, Long paths on Windows). `resolve`, `make_absolute` and `proc::exe_path` give paths without `\\?\`, unless the plain path would name something else (a part with a trailing dot or space, a device's name) or there is none (`\\?\Volume{...}\`), which keeps it, `\` and all; `make_absolute` joins such a working directory to a path with `\`, its `/`s made `\`s. A program `proc::spawn` is given by a verbatim path is started as spelled. The platform layer does the work (`os`, below). |
| `watch` | What changes in a folder, as it does: `open{ &fs, path, options }` watches one until `close{ &fs, watch }`, with `Options` (each with a default): `below` (everything below it too, `false`; links to folders aren't followed), `skip_paths` and `skip_names` (folders left out of that, by path from the folder and by name anywhere, both `[]`). `read{ &fs, watch }` waits for changes and returns them, a `[]Change` that lives until the next `read` or `close`: a union of `made{ path }`, `changed{ path }`, `removed{ path }`, `renamed{ from, path }` (a rename the system told of whole; any other is a `removed` and a `made`) and `lost` (alone in its batch: the system dropped changes, so look at everything again), with paths from the folder, `/` between their parts. A cancel or a deadline stops a read, and loses nothing. Once the folder is gone, `read` fails with `fs::not_found`, and so does every read after. `Error` is `fs::Error` and `out_of_watches` (Linux's limits on a user's inotify watches and instances). One task reads a watch at a time. On Windows it is ReadDirectoryChangesW, on Linux inotify with a watch for each folder, on macOS FSEvents, whose frameworks only a program that calls `open` links (`Fs` includes the layer's `os::Watches` for it); std/watch.ctx says how they differ. |
| `net` | TCP, UDP, name lookup and the host's interfaces (docs/todo/net.md), and addresses. Every function but the addresses' takes `mut net: Net`. `Socket { id }`, a connected socket's descriptor or Windows `SOCKET`, and `Listener { id, family }` (4 or 6), which the program closes once; `Shutdown` (`send`, `receive`, `both`). The errors `refused`, `reset`, `aborted` (a connection that ended before `accept` took it), `closed`, `unreachable`, `timed_out`, `address_in_use`, `address_unavailable`, `unsupported_address`, `permission_denied`, `too_many_open`, `message_too_large`, `not_found`, `lookup_failed` and `other{ code }` (the OS's number), and `Error`, the open set a layer's socket call may fail with: those, `bad_address`, `task::cancelled` and `task::deadline_passed`. `connect` (to an `Address`), `listen` (on an `Address`, port 0 for one the system picks, with a `backlog`, 0 for the system's most; `SO_REUSEADDR`, or `SO_EXCLUSIVEADDRUSE` on Windows, and a v6 listener IPv6-only), `accept`, `receive` (at most `into.len` bytes; 0 once the peer has finished sending), `send` (all of `bytes`), `shutdown`, `close`, `close_listener`, `local_address`, `listener_address`, `peer_address`, `lookup` (the addresses of a name from the system's resolver, or of an address's text, into the caller's slice: how many; `not_found`, or `lookup_failed` when the resolver couldn't say), `connect_host` (looks a name up and connects to its addresses in turn), UDP's `bind_datagram` (a `Datagram { id, family, interface }` on an `Address`), `bind_datagram_through` (sending through one interface, by its index, and no other), `send_to` (one datagram, all of it or none), `receive_from` (one datagram, as `Received { len, from, truncated }`), `set_broadcast`, `set_receive_buffer` (asks for room for datagrams not yet received, and gives what the system allows), `close_datagram` and `datagram_address`, `connect_from` (from a `Source`: `any`, `address{ ip }` of the host's, or `interface{ index }`, through that interface and no other; one that can't be had fails with `address_unavailable`, and never falls back), `list_interfaces` (the host's, each an `Interface { name, description, index, up, loopback, point_to_point, physical, addresses }`, `physical` null where the system doesn't say, in one allocation), `free_interfaces`, `set_no_delay` (TCP_NODELAY, which `connect` and `accept` set) and `set_keep_alive` (`idle_seconds`, 0 for off). `connect`, `accept`, `receive`, `send`, `send_to`, `receive_from` and `lookup` block, and in a task asked to stop fail with `task::cancelled`, and past a deadline (`task::run_within`) with `task::deadline_passed` (internals.md, Tasks, Cancellation), but a lookup on Linux and macOS, which is stopped only before it starts; a send never raises SIGPIPE, and sockets aren't inherited by programs `proc` starts. Addresses (docs/todo/net.md, Addresses): pure, with no capability, so they run in the interpreter and while compiling. `Ip`, a union of `v4{ octets: [4]u8 }` and `v6{ octets: [16]u8, scope: u32 }` (the interface index of a link-local address, `%N` in text, 0 for none); `Address { ip, port: u16 }`; `LOOPBACK_V4`, `LOOPBACK_V6`, `ANY_V4`, `ANY_V6`; the error `bad_address{ at }`, the offset of what is wrong. `parse_ip` reads inet_pton's text: v4 as four decimal numbers to 255 without leading zeros, v6 as RFC 4291 writes it, with one `::` and a dotted IPv4 tail, and a decimal scope (`fe80::1%3`, not an interface's name). `parse_address` reads an address and a port, which is required, a v6 address in brackets (`127.0.0.1:80`, `[::1]:443`); `from_literal` is the same as a `#comptime` fn (§18, Comptime fns), so `net::from_literal{ "127.0.0.1:8080" }` is parsed while compiling, and `parse_address` is its run-time version. Its writers (§13, Formatting, rule 9), to name in a hole as `net::push_ip{ ip, _ }` and `net::push_address{ address, _ }`, write RFC 5952's text: lower case, no leading zeros, the longest run of two or more zero groups, the first of equal ones, as `::`, and an IPv4-mapped address with its dotted tail (`::ffff:1.2.3.4`), which stays a v6 address. `is_loopback` (127.0.0.0/8, or `::1`) and `eq_ip` (the same version and bytes, and the same scope). |
| `tls` | TLS 1.2 and 1.3 over a connected `net::Socket` (docs/todo/net.md, TLS), as a client and as a server, with OpenSSL 3 as its engine on every platform; a module, `std/tls/` (rule 1; §10, Modules), whose `api.ctx` is all that code outside it names. Every function takes `mut net: Net`, whose `os::Tls` names OpenSSL's libraries, so a program that uses no TLS links none of them; the interpreter's layer stops the run at each (`os::TLS` false). `Trust`, a union of `system` (the operating system's trust: verified by Windows' `CertGetCertificateChain` and SSL policy, by macOS's Security.framework, and by OpenSSL with the distribution's roots on Linux, the layer's `os::tls_verify`), `roots{ pem }` (only those CA certificates) and `pinned{ fingerprint }` (only the certificate whose SHA-256 this is, whatever its signer, names and dates, checked by OpenSSL's verify callback alone on every platform, another being `untrusted`); `Identity`, a chain and its key, from `load_identity{ chain_pem, key_pem }` (PEM), freed with `free_identity`; `make_certificate{ &net, name, days, certificate, key }`, a new P-256 key and a certificate signed by it (SHA-256; `name` its CN; valid from now for `days`, 1 to `MOST_DAYS`; no extensions, so it names no host), as PEM into the caller's buffers of at least `MADE_CERTIFICATE` and `MADE_KEY` bytes, giving how many bytes of each (`MadeCertificate`); `compute_fingerprint{ der }`, a certificate's SHA-256, `compute_identity_fingerprint{ &net, identity }`, that of the certificate an identity serves, which a program pins, and `compute_fingerprint_pem{ pem }`, the first `CERTIFICATE` (or `X509 CERTIFICATE`) block's, pure, whose bytes must be one DER SEQUENCE with its length in the fewest bytes and nothing after it, as OpenSSL would serve them (`bad_pem` otherwise, or for none); the made key is written with `fs::write_private`; `ClientConfig` from `make_client_config{ options }`, `ClientOptions { trust = Trust::system, protocols = [] (ALPN names), identity = null (a client certificate) }`, and `ServerConfig` from `make_server_config{ options }`, `ServerOptions { identity, protocols = [], clients = null (a Trust that a client's certificate must reach; then no session is resumed) }`, each made once, shared by streams and tasks, and freed with `free_client_config` and `free_server_config`, safely while streams use it. `Stream`, a session over a socket it doesn't own, whose zero is none, with the caller's `buffer` of at least `BUFFER` (36864) bytes: `begin_client{ &net, &stream, socket, config, host, buffer }` (`host` sent as SNI and checked, or an address's text, checked against the certificate's IP addresses), `begin_server`, each freeing the session when it fails; `read` (at most `into.len` bytes of plaintext, 0 once the peer has sent close_notify), `write` (all of `bytes`, returning once they are sent), `finish` (close_notify, after which writes fail with `net::closed`), `close` (`finish`, then `free`) and `free` (the session freed without a word, after an error or a cancel), and `get_protocol` (ALPN's choice, empty for none), `get_version` (12 or 13) and `get_peer_certificate` (its DER, empty for none). One task may read a stream while another writes it, and either may free or close it while the other is inside, whose call then fails with `net::closed`, the last out freeing the session. Its calls block and cancel as `net`'s do: every wait is a `net::receive` or `net::send`, or the operating system's check of a server's chain, which runs on a thread of its own and is waited for as a socket is. A client's `host` is a name of letters, digits and hyphens in dot-separated labels, or an address's text; anything else is `wrong_host`. Encrypted PEM is `bad_pem`: no passphrase is asked for. The errors `untrusted` (also a certificate other than the pinned one, and a client that sent no certificate a server asked for), `wrong_host`, `expired`, `revoked`, `bad_certificate`, `incompatible` (no version, cipher suite, group or ALPN protocol in common), `alert{ code }` (the peer's), `protocol`, `truncated` (an end without close_notify), `bad_pem{ at }`, `key_mismatch` and `other{ code }`, and `Error`, the open set of those and `net::Error`. |
| `stop` | The console's and the system's requests to stop the program (internals.md, Asked to stop). Every function takes `mut stop: Stop` and returns a `stop::Error!T`. `Reason`, a union: `interrupt` (Ctrl-C or Ctrl-Break on Windows, SIGINT on Linux and macOS) or `terminate` (the console's window closing or the system shutting down on Windows, after which Windows ends the program within about 5 seconds; SIGTERM on Linux and macOS). The error `other{ code }` (the OS's number: the handler couldn't be installed, or a wait failed) and `Error`, the closed set `other`, `task::cancelled` and `task::deadline_passed`. `wait` (until the program is asked to stop, and who asked; `task::cancelled` in a task asked to stop, `task::deadline_passed` past a deadline), `wait_for` (as `wait`, giving up after `nanoseconds`: a `?Reason`, null if not asked by then; 0 looks without waiting) and `ask` (asks the program to stop as the console would, for a `reason`). The first call of any of them takes the requests over for the rest of the program's life, installing a handler that the system calls on a thread of its own, so a program that calls them is threaded (§15, Entry point, rule 8); until then, and in a program that takes no `Stop`, a request does what it does without std, and Ctrl-C ends the program. From then on the first request is kept and every wait returns it at once, and any later request ends the program at once, as it would without `stop`: Windows' own handler, with exit code 0xC000013A, or the signal's default action. A signal ignored when they are taken over stays ignored. `INTERRUPT`, `TERMINATE` and `FOREVER` are for the platform's layer. |
| `clock` | What time it is. `read_monotonic` (nanoseconds on a clock that never goes back and doesn't follow changes to the system's time, from a start that means nothing: the difference of two readings is how long passed; to the nanosecond or the counter's tick, 100 ns on most Windows machines) and `read_wall` (the system's time, an `i64` of nanoseconds since 1970-01-01T00:00:00Z without leap seconds, as Unix time counts them, negative before it; it may jump either way when the system's time is set) take `mut clock: Clock`, which starts no thread, so a program that reads a clock isn't threaded for it (§15, Entry point, rule 8). `Utc` (`year`, an `i64`; `month` 1 to 12, `day` 1 to 31, `hour`, `minute`, `second` 0 to 59, `nanosecond`, and `weekday`, 0 Sunday to 6 Saturday as C's `tm_wday`) and `to_utc`, pure, which splits Unix nanoseconds into a date on the proleptic Gregorian calendar and a time of day, in UTC, for every `i64` (the years 1677 to 2262). The interpreter has no clock: a reading stops the run, since a run there is the same each time; `to_utc` runs there. |
| `url` | URLs as RFC 3986 reads them (docs/todo/http.md, URLs): pure, with no capability, so they run in the interpreter and while compiling. `Url`, the parts of a URI-reference as slices of its text: `scheme` ("" in a relative reference; matched without case, kept as written), `user` (the user information before `@`), `host` (as written, no IDNA; an IPv6 address without its brackets), `zone` (an IPv6 host's zone after `%25`, RFC 6874, "" for none), `port` (a `?u16`; an empty port is none), `authority` (what a Host field takes: host and port as written, without the user information), `path`, `query`, `fragment`, and `target` (the path and query, "/" when both are empty). `user`, `authority`, `query` and `fragment` are `?[]u8`: null without their `@`, `//`, `?` or `#`, "" with one and nothing after it. The error `bad_url{ at }`, the offset of the first byte that can't be there, of a broken `%` escape, of a port past 65535, or the text's length when it ends too soon; a URL is ASCII, and a bracketed host is an IPv6 address as `net::parse_ip` reads it. `parse`; `resolve` (`reference` relative to `base`, RFC 3986 §5.2 with dot segments removed, written into `into` and parsed); `is_scheme` (a scheme against a lower-case name, without case) and `default_port` (80 for `http` and `ws`, 443 for `https` and `wss`, null for others); `decode_percent` (`%XX` escapes undone into `into`, `+` kept; `bad_url` at a broken escape) and `encode_percent` (every byte but the unreserved ones as `%XX`, upper case). `resolve`, `decode_percent` and `encode_percent` panic when `into` is too small: `text.len` bytes always suffice to decode, `3 * text.len` to encode, and the base's text plus the reference plus 2 to resolve. Its writers (§13, Formatting, rule 9), to name in a hole: `push_url{ u, _ }` writes a parsed URL as it was read, and `push_target{ u, _ }` a request line's target, "/" before an empty path. |
| `http` | HTTP/1.1 (docs/todo/http.md): a sans-IO core, and connections and a server over `net`. The core (The core) is pure, with no capability, so it runs in the interpreter and while compiling. `Header { name, value }`, byte slices; `find_header` (the first field of a name, without ASCII case, or null), `find_header_from` (the index of the next at or after `from`), `has_token` (whether a comma-separated value holds a token, each element whole, without case). `parse_request_head` and `parse_response_head` read a head at the start of `buffer` into a `RequestHead` (`method`, `target`, `version` 10 or 11, `headers`, `size`, `content_length`, `chunked`) or a `ResponseHead` (`version`, `status`, `reason`, ...), as slices of the buffer, its fields into `mut headers: []mut Header`, a slice local of the caller's whose length is the field limit; null while the head is incomplete, which is a line's end not yet arrived. CRLF or a bare LF ends a line; a later HTTP/1.x reads as 1.1. They refuse with `malformed{ at }` (the offset in the buffer) a broken start line or field line, obsolete folding, a bare CR, a control byte in a value, both `Content-Length` and `Transfer-Encoding`, lengths that differ or aren't digits in a `u64`, a coding after `chunked`, `Transfer-Encoding` in HTTP/1.0, and an HTTP/1.1 request without one `Host`; with `unsupported_coding` a coding but `chunked`, `unsupported_version` another major version, and `too_many_headers` a field past the array. `Framing` (`none`, `length{ n }`, `chunked`, `until_close`) and `Body` (`none`, `bytes{ bytes }`, `length{ n }`, `chunked`, what a connection sends); `frame_request` and `frame_response` (RFC 9112 §6.3: none for HEAD, 1xx, 204, 304 and a 2xx to CONNECT, `until_close` for a response without either field). `Chunked`, a chunked body's decoder (`Chunked{ .. }` starts one), and `decode` (`input`'s framing bytes consumed and one run of body bytes given as a slice of it, in a `Decoded { used, body, done }`; sizes up to 16 hex digits, extensions ignored, trailers checked and dropped, a size line past `CHUNK_LINE_MOST` or trailers past `TRAILERS_MOST` bytes malformed, at the offset in the body). `write_chunk_head` (a size line, panicking for 0 or an `into` shorter than `CHUNK_HEAD_MOST` that it doesn't fit), `CHUNK_END`, `LAST_CHUNK`. `write_request_head` and `write_response_head` write a head into `into` from a method, target, host or a status, the caller's fields, a `Framing` and `close`: `head_too_large` if it doesn't fit, `malformed{ at }` for a byte that can't be in a head or a field the writer writes itself, at the offset it would have had. Connections and the server (Connections, Serving) take `mut net: Net`, block, and in a task asked to stop fail with `task::cancelled`, and past a deadline with `task::deadline_passed`. `Stream` (`plain{ socket }`, a `net::Socket`; TLS joins it), `Connection` (a stream and the caller's `buffer`, which holds a head and what arrived past it, the next pipelined head included, and the state of the bodies being read and written), `open`; `read_body` (at most `into.len` bytes, de-chunked, 0 at the end), `discard_body`, `write_body` (a chunk each for a chunked body; `body_too_large` past a `length` one's length) and `finish_body` (the last chunk; `ended_early` for a `length` body not all written). A server's: `Incoming` (`method`, `target`, `version`, `headers`, `framing`, `keep_alive`, `expects_continue`), `read_request` (null when the peer finished sending between requests), `send_continue` (100 Continue, which `read_body` sends itself when it is due), `send_response` (a status, the caller's fields, a `Body` and `close`; Content-Length, chunks or, to HTTP/1.0, the body until the close, and `Connection: keep-alive` to a kept HTTP/1.0 client; the head goes into the buffer's free part); `Limits` (`head_ns`, 30 s, the next head's deadline; `requests`, 0 for no limit), `Exchange` (`conn`, a `*mut Connection`, and `request`), `Ending` (how a connection ended without failing: `peer_finished` between requests, `idle`, `closed` by a response, `refused{ status, why }`, a request it couldn't read, answered with `status`, and the error it read, and `upgraded`, a handler that answered 101 took the connection over and returned), `Upgrade` (`stream`, and `buffer`, the part of the connection's buffer the request's head doesn't hold, whose first `received` bytes arrived past the head) and `take_over` (gives a handler that answered 101 Switching Protocols the connection's `Upgrade`, for the protocol it switched to; `serve_connection` then does nothing more with the stream, and returns `upgraded` when the handler does), `serve_connection` (each request answered by `handle: &fn{ mut net: Net, exchange: Exchange } -> !`, run on the caller's thread, as everything it does is, until the connection ends, which it returns as an `Ending`; its errors are failures only: the stream's, a stalled head, a handler's, a body cut short, a caller's deadline or a cancel; each head is read under a deadline, `task::run_within`, past which it returns `idle` if no byte of the head arrived and fails with `timed_out` if some did; 400, 431, 501 and 505 for a request it can't read, returned as `refused`, 500 for a handler that sent nothing or failed having sent nothing, and a handler that failed ends the connection; an unread body discarded up to `DISCARD_MOST`, 64 KiB; a connection that ends after a response is shut for sending and drained for up to `LINGER_NS`, 2 s, under a deadline too, before the program closes it) and `respond` (a whole response with its Content-Length). The errors `ended_early` (the connection ended inside a message), `body_too_large` and `timed_out`. Misuse panics: a second response to a request, a body on a 1xx, 204 or 304, `write_body` with no body being written, `read_request` before the last body is read, `take_over` without a 101 sent, twice, or with the request's body unread. The client (`send_request`, `read_response`, `fetch`) isn't built; `websocket`'s client writes its handshake with the core. |
| `json` | JSON text (RFC 8259), pure, with no capability, so it runs in the interpreter, and while compiling where its allocator is pure (an arena or a `fixed` buffer over a local array; `write_f64` and `decode_f64` don't, their digits being an extern fn's); no tree type. `Reader`, a walk of one complete text in the caller's buffer, made with its literal, `json::Reader{ input, .. }`, whose `depth_limit` is `DEPTH_DEFAULT` (128) unless it gives one, at most `DEPTH_MOST` (1024). `read_token` gives a `Token`: `begin_object`, `end_object`, `begin_array`, `end_array`, `key{ text, escaped }` and `string{ text, escaped }` (the bytes between the quotes, escapes as written, `escaped` if there are any), `number{ text }`, `boolean{ value }`, `null_`, and `end` (after the value and the whitespace after it, and again past it); text is a slice of the input, nothing is copied, and `reader.at` is the token's offset. It reads RFC 8259 strictly (no trailing comma, leading zero, bad escape, control byte or invalid UTF-8 in a string, lone surrogate escape, byte order mark, or anything after the value) and fails with `malformed{ at, reason }`, the offset of the first byte that can't be there and a `Reason`, what is wrong with it (`expected_value`, `expected_key`, `expected_colon`, `expected_comma_or_bracket`, `expected_comma_or_brace`, `trailing_comma`, `expected_end`, `bad_literal`, `leading_zero`, `expected_digit`, `bad_escape`, `expected_hex_digit`, `unpaired_surrogate`, `control_character`, `invalid_utf8`, `unescaped_quote`), or the length and `ended` where the input ends too soon, or `too_deep{ at }`, a `{` or `[` past the limit, each leaving the reader as it was. `peek_token`; `read_raw`, the next value whole as a `Raw { text }`, a slice known to be one JSON value, and `skip_value`, which fail with `no_value{ at }` where no value begins; `from` and `from_literal` (`#comptime`) check that a text is one value. `decode_string` (a string's text, escapes and surrogate pairs undone, into `into`, as a `utf8::String`; `too_small` if it doesn't fit), `match_string` (whether a string's or a key's text, its escapes undone as it is compared, is given bytes, with no buffer), `decode_i64` and `decode_u64` (`not_integer` for a fraction or an exponent, `out_of_range` past the type) and `decode_f64` (the nearest double; `out_of_range` past its largest). `Writer(S)`, compact JSON with `,` and `:` placed for it, in memory it grows from an allocator it keeps as a list does (`bytes`, `len`, `realloc`, `heap`), made with `new_writer{ realloc, heap }`; a writer into a buffer of the caller's is one over `fixed::alloc`: `begin_object`, `end_object`, `begin_array`, `end_array`, `write_key`, `write_string` (escaped as `utf8::write_json` escapes), `write_i64`, `write_u64`, `write_f64` (the shortest text that reads back; `not_finite` for an infinity or a NaN), `write_bool`, `write_null`, `write_raw` (without the whitespace outside its strings), `end_line` (a line feed after a complete top-level value, after which the writer takes another: JSON Lines), `view` (the bytes written, until the next write), `is_done`, `clear` (empties it for another text, keeping its memory) and `free` (gives its memory back; it may write again). Each write grows the writer before it writes, by twice or by what it needs where the allocator can't give twice, so one that fails with `alloc::out_of_memory` leaves the writer as it was; one past `DEPTH_MOST` is `too_deep{ at }`; one that can't be JSON (a key in an array, a value where an object wants a key, an end of the other kind, a second top-level value without `end_line` between, `end_line` inside a value or with none) panics. |
| `alloc` | `Bytes` (`[]mut u8`), the allocator type `Fn(S)`, the error `out_of_memory`, typed `resize(T, S)`, `make(T, S)` for `count` new `T`s, each its zero value, and `new(T, S)` and `free(T, S)` for one `T`: `new` returns a `!*mut T` holding the given `value`, at an address of its own: a `T` without a size takes one byte. `resize`, `make` and `new` fail with `out_of_memory`; resizing to 0 frees and doesn't fail. |
| `mem` | `PAGE` (4096); `pages`: at least `size` bytes of zeroed, page-aligned memory (`size` rounded up to a multiple of `PAGE`), as a `?alloc::Bytes`, valid until `release` gives it back or the program ends, or null; `reserve`: the same for an arena's buffer, made usable as the arena reaches it, so a generous size costs address space rather than memory (on Windows, where `pages` commits all of it), and only an arena may use it; `release{ pages }`: gives back a whole region that `pages` or `reserve` returned, exactly that slice, and with it any arena over it (§14, rule 3): `VirtualFree` with `MEM_RELEASE` on Windows, `munmap` on Linux and macOS, where both are `mmap`'s, nothing in the interpreter. All three take `mut mem: Mem`. |
| `os` | The platform layer (rule 4): `OS`, the `Os` it is for; `write` (some of the bytes, which aren't empty, to an `io::Stream`; how many, 0 after an error), `read` (some of standard input; 0 at the end or after an error), `pages` (zeroed, page-aligned memory of a size that is a multiple of `mem::PAGE`, or null), `reserve` (the same for an arena, reserved), `commit` (makes an arena's memory usable as it reaches it) and `release_pages` (gives back a region `pages` or `reserve` made, at its address and of its size; false where the system refuses: `VirtualFree` on Windows, `munmap` on Linux and macOS, and in the interpreter nothing, which a run never gives back), `heap_allocate` (a zeroed block of the platform's general-purpose heap, aligned to 16, or null), `heap_resize` (a block resized, its bytes past those kept zero, or null with the block as it was), `heap_free` and `heap_live` (the bytes in use), for `heap`: the process heap on Windows (HeapAlloc, HeapReAlloc and HeapFree, with HEAP_ZERO_MEMORY), the C library's calloc, realloc and free on Linux and macOS, and in the interpreter its own memory, which a run never gives back, so freeing does nothing and growing copies, `env` (an environment variable, or null), `environment` (the environment's `KEY=VALUE` entries); for `rt`, `start` (what the platform needs before `main` runs; on Linux and macOS it ignores SIGPIPE), `args` (the command line's arguments) and `exit`; for `proc`, `spawn` (a `proc::Child`), `wait`, `wait_for`, `kill`, `release` and `mark_group` (of a `proc::Child`), `end_group` (of a `proc::GroupMark`), `count_released`, `pipe_read`, `pipe_write` and `pipe_close` (of a pipe's `id`), which fail with `proc`'s errors, `processors`, `exe_path` and `ENV_CASE` (whether the environment's keys are case-sensitive); for `pty`, `Terminal` (what a `Pty` holds of the system, in memory of its own), `pty_open`, `pty_read`, `pty_write`, `pty_resize`, `pty_wait_for` and `pty_close`, which fail with `proc`'s errors; and for `fs`, over paths that aren't empty: `file_open`, `file_read`, `file_write` (some of the bytes), `file_seek`, `file_close`, `file_size`, `file_kind` (an `fs::Kind`), `resolve` (a path as it really is, into a buffer: its length, written only where it fits), `remove`, `make_dir`, `remove_dir`, `rename`, and `Dir` with `dir_open`, `dir_next` (the next entry's name, or null at the end; an error where the system fails meanwhile, so that a listing cut short isn't taken for a whole one), `dir_kind` (what that entry is, a `?fs::Kind`, null where the system doesn't say) and `dir_close`, which fail with `fs`'s errors; for `watch`, `Watches`, a capability without fields that std's `Fs` includes, `Watching` (what a watch holds of the system), `watch_make`, `watch_start`, `watch_wait` (waits, and adds to a `watch::State` the changes the system tells of) and `watch_stop`, which fail with `watch`'s errors, over `fs_malloc` and `fs_free`; `working_dir` (the working directory's path, into a buffer), `Base` and `find_base` (the directory a path that isn't absolute is from, into a buffer, and how many of the path's bytes it stands for), `is_absolute` and `has_root`; for `task` and `thread`, `Threads`, a capability without fields that std's `Threads` includes, `CONCURRENT` (whether tasks may run concurrently: not in the interpreter, whose `concurrency_unsupported` stops the run), `thread_create` (a thread that runs `thread::entry`, which runs a task's worker or a spawned thread as its start says, with a stack of a size, or null), `thread_detach`, `thread_sleep`, `thread_yield`, `thread_id`, `thread_name` (the calling thread's, for debuggers), `thread_handle` and `cancel_synchronous` (Windows' CancelSynchronousIo; nothing elsewhere), `now` (a monotonic clock), `read_deadline_clock` (`mut cancel: task::Cancel`: the monotonic clock `task::run_within`'s deadlines are on, never 0; the interpreter's stands still at 1), a task's cancel object with `event_make`, `event_signal` and `event_reset` (which take `mut events: Events`, a capability without fields that `task::Waking` includes), `event_waitable` (what a wait waits on: an event's handle, an eventfd, a pipe's read end) and `event_wait` (sleep in a task), and `Mutex` and `Condition` with `mutex_make` and the rest, for `mutex` and `condition`; for `stop`, `Stop`, a capability without fields that std's `Stop` includes, whose statics hold the handler's state, `stop_wait` (installs the handler once, then waits for at most `nanoseconds`, `stop::FOREVER` for as long as it takes, and gives `stop::INTERRUPT` or `TERMINATE`, or 0 if not asked by then; it takes `mut cancel: task::Cancel` too) and `stop_ask`, which fail with `stop`'s errors: a console control handler on Windows, a SIGINT and SIGTERM handler on Linux and macOS, which signals an object as a task's cancel object is (`sys::stop_make`); the interpreter's installs none, returns what `ask` asked, and stops the run at a wait for as long as it takes that nothing asked; for `clock`, `Clock`, a capability without fields that std's `Clock` includes, `clock_monotonic` (nanoseconds: QueryPerformanceCounter over its frequency on Windows, CLOCK_MONOTONIC on Linux and macOS) and `clock_wall` (nanoseconds since 1970: GetSystemTimePreciseAsFileTime on Windows, CLOCK_REALTIME on Linux and macOS), which the interpreter's stop the run; for `random`, `Random`, a capability without fields that std's `Random` includes, and `random_fill` (fills a slice from the system's cryptographic generator: BCryptGenRandom with the system's preferred generator on Windows, linking bcrypt, and getentropy, 256 bytes a call, on Linux and macOS; it panics if the system fails, and the interpreter's stops the run); `wait`, `wait_for`, `pipe_read` and `pipe_write` take `mut cancel: task::Cancel` too, and wait on its object in a task (this program's ends of child pipes don't block on Linux and macOS, so they are polled), and `read` waits on it for standard input; each of these, the network's and `stop_wait` wait no longer than the calling thread's deadline, and fail with `task::deadline_passed` once it has passed. The interpreter's stops the run where one thread would wait for another: for a mutex another holds, or on a condition. `Proc`, a capability without fields that std's `Proc` includes: on posix it names C's `environ` (§15, rule 12), on Windows a static (§15, rule 13), the counter that names its pipes. `write` and `read` take `mut io: Io`; `pages`, `reserve`, `release_pages`, `heap_allocate`, `heap_resize`, `heap_free` and `args` (with `argc: i32` and `argv: *?*u8`) `mut mem: Mem`; `commit` (`first` and `last`, `*u8`s), `is_absolute`, `has_root`, `thread_id`, `thread_name` and the mutexes' and conditions' nothing; the other threads' `mut threads: Threads`; `start` `mut io: Io`, `mut proc: Proc` and `argv`; `env`, `exit`, `spawn`, `wait`, `wait_for`, `kill`, `release`, `mark_group`, `end_group`, `count_released`, `pipe_read`, `pipe_write`, `pipe_close`, `processors` and `exe_path` `mut proc: Proc`, the layer's own; `stop_wait` and `stop_ask` `mut stop: Stop`, the layer's own; `clock_monotonic` and `clock_wall` `mut clock: Clock`, the layer's own; `random_fill` `mut random: Random`, the layer's own; the rest `mut fs: Fs`. `io`, `mem`, `proc` and `fs` call them, so they are the same on every platform. |
| `arena` | `Arena`, a bump allocator: `new`, `alloc` (an `alloc::Fn(Arena)`, which makes memory from `mem::reserve` usable as it reaches it), `reset`, `mark` and `restore` (frees what was allocated after the mark), `remaining`. It hands out its buffer's bytes as they are the first time, and zeroes them when it hands them out again. It doesn't own its buffer: one over memory from `mem::pages` or `mem::reserve` is dropped whole by `mem::release` of that memory, after which neither it nor what it handed out is used |
| `fixed` | `Fixed`, a caller's buffer as an allocator of one block at a time, at the buffer's start: `new{ buf }` and `alloc`, an `alloc::Fn(Fixed)`, whose block grows and shrinks in place up to the buffer's length, for a growable value whose most the caller knows (a `json::Writer` into a buffer, a list), at run time or while compiling. `alloc` returns null past the buffer's length, for a new block while one is out, and where the buffer's address isn't a multiple of `align`. Like an arena, it hands out the buffer's bytes as they are the first time and zeroes those it hands out again, and doesn't own the buffer. |
| `heap` | `Heap { mem: Mem }`, the platform's general-purpose heap (`os::heap_allocate` and the rest), for memory whose lifetime is no one arena's: `new` (takes `mut mem: Mem`) and `alloc`, an `alloc::Fn(Heap)`. A `Heap` keeps nothing but its `Mem`, so any `Heap` frees or resizes a block any other gave out, and since the platform's heap is safe from any thread, each task or thread makes its own from its `Mem` and blocks move between them. What it hands out past the bytes a resize keeps is zero, where the platform's heap handed the memory out before too. A block's address is a multiple of `align`, any power of two: up to 16 the platform heap's own; above it in a block `align` bytes larger, with that block's address in the 8 bytes before the one handed out, and a resize of one allocates, copies and frees. A block is resized and freed with the `align` it was allocated with, as `alloc::resize` and std's lists and maps pass it. `alloc` returns null where the platform's heap has no room, for more than `MAX_SIZE` bytes (C's largest object, 2^63 - 1), and for an `align` that isn't a power of two or whose room doesn't fit in a `usize`. Taking and giving back counts nothing. `count_live{ mem }` (a read-only `Mem`, no `Heap`) asks the platform how many bytes of its heap are in use, a `usize`, for a program that watches its memory grow: `HeapSummary` of the process heap on Windows, the sizes asked for; glibc's `mallinfo2` on Linux (glibc 2.33 or later), with its headers, its rounding and the small freed blocks that it keeps at hand; `malloc_zone_statistics` of all zones on macOS. It is the whole heap's, other threads' blocks and a C library's from the same heap included, and may take as long as the heap has blocks. The interpreter has no such number, and stops the run. Whether some work gives back all it took is for `counting` over a `Heap`. |
| `counting` | `Counting(S)`, an allocator that counts what goes through it, over any other: `new{ realloc, &heap }`, which takes the other's function and its state, and must not outlive the state (§14), and `alloc(S)`, an `alloc::Fn(Counting(S))`. Its fields are the counts: `bytes` and `blocks`, live now, and `peak`, the most `bytes` has been, of the sizes asked for, not what the allocator below rounds them to. A request that one refuses is null and counts nothing. For a leak check around some work, or to see what a part of a program takes: only what is given one pays for the counting, and what others take from the same heap doesn't show. Like an arena, it is one thread's at a time. A block larger than all it has live, which it can't have given out, panics. |
| `list` | `List(T, S)`: `new`, `reserve`, `push`, `pop`, `get`, `set`, `at`, `items`, `take` (the items in an allocation of their number, which frees as one), `clear`, `each`, `free`. `new` takes the allocator's function and a pointer to its state, and the list keeps both, so it must not outlive the state (§14). `reserve` and `push` return a bare `!`, and `take` a `![]mut T`, that fails with `alloc::out_of_memory`, leaving the list as it was. |
| `map` | `Map(K, V, S)`, a hash map that holds its allocator as a list does, and its key type's hash and equality functions: `make`, which gives it `K`'s own `@hash` and `==` (§13, Hashing), so that a struct, a union, a string or any other type that has them is a key with nothing written for it, and a `K` without them is an error at the call; `new`, which takes a `hash` and an `eq` of the caller's instead; `hash_key` and `eq_keys`, `@hash` and `==` as functions of a key type; `len`, `has`, `get`, `at`, `put`, `remove`, `clear`, `free`, `next`, `each`. `put` returns a bare `!` that fails with `alloc::out_of_memory`, leaving the map as it was. `hash_*` and `eq_*` for `i32`, `i64`, `u32`, `u64`, `usize`; `hash_bytes` for byte slices, with `slice::eq_bytes`; `hash_string` for `utf8::String`, with `utf8::eq`. |
| `ascii` | Byte-level character tests and case for a `u8`: `is_digit`, `is_upper`, `is_lower`, `is_alpha`, `is_alnum`, `is_space`, `to_upper`, `to_lower`. Extern fns, used by `utf8`'s and `fmt`'s numbers, which the runtime provides in C (`ctxc/rt/ctxfloat.c`): `f64_digits`, `f32_digits` (a float's text, §13, Formatting, rule 13), `f64_fixed` (with a precision), `f64_parse`, `f32_parse`. |
| `crc32` | CRC-32 as ISO 3309 defines it and zlib, PNG, gzip and ZIP use it (the reflected polynomial `0xEDB88320`, the register inverted at the start and the end), pure, with no capability, so it runs in the interpreter and while compiling: `update{ crc, bytes }`, the CRC of what `crc` was the CRC of followed by `bytes`; the CRC of nothing is 0, so a whole CRC starts from `crc = 0`, and `"123456789"` gives `0xCBF43926`. |
| `sha1` | SHA-1 as FIPS 180-4 defines it, pure, with no capability, so it runs in the interpreter and while compiling: `SIZE` (20) and `BLOCK` (64); `Sha1`, a hash in progress, `new`, `update{ &sha, bytes }` and `finish{ sha }`, the `[20]u8` digest; `hash{ bytes }`, the digest of `bytes`. For what a protocol fixes it for, as WebSocket's handshake does; broken for signatures. `"abc"` gives `a9993e364706816aba3e25717850c26c9cd0d89d`. |
| `sha256` | SHA-256 as FIPS 180-4 defines it, HMAC-SHA256 (RFC 2104) and PBKDF2-HMAC-SHA256 (RFC 8018 §5.2), pure, with no capability, so they run in the interpreter and while compiling: `SIZE` (32) and `BLOCK` (64); `Sha256`, a hash in progress, `new`, `update{ &sha, bytes }` and `finish{ sha }`, the `[32]u8` digest; `hash{ bytes }`; `Hmac`, a MAC in progress, `new_hmac{ key }`, `update_hmac{ &hmac, bytes }` and `finish_hmac{ hmac }`; `compute_hmac{ key, bytes }`; `derive_pbkdf2{ password, salt, rounds, into }`, a key of `into.len` bytes, its salt read before `into` is written (`rounds` 0, or more than `MOST_DERIVED` bytes, 2^32 - 1 blocks, panics before writing); a hash given more than `MOST_BYTES` (2^61 - 1) panics; `equal_secret{ a, b }`, whether two byte strings are equal, every byte looked at, for a MAC an attacker sent. `"abc"` gives `ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad`. |
| `base64` | Base64 as RFC 4648 §4 and §5 define it, into the caller's buffers, pure, with no capability, so it runs in the interpreter and while compiling. `Alphabet` (`standard`, ending in `+` and `/`, or `url`, in `-` and `_`); `encode{ bytes, into, alphabet, pad }` (how many characters; `=`s after a short last group if `pad`), `decode{ text, into, alphabet }` (how many bytes, from text padded or not; `malformed{ at }` for a byte outside the alphabet, a misplaced or extra `=`, a length no encoding gives, or unused bits that aren't 0, so each text decodes from one encoding only); `count_encoded{ count, pad }` and `count_decoded{ count }` say how much `into` needs: a shorter one panics. |
| `random` | Bytes no one can predict. `Random`, the capability (§15), which starts no thread; `fill{ &random, into }`, from the system's cryptographic generator (the layer's `random_fill`, rule 4), which panics if the system fails. `Generator`, ChaCha20's keystream (RFC 8439) under a key: `seed{ &random }` (32 bytes from the system), `seed_from{ bytes }` (a `[32]u8` key of the program's), `generate{ &generator, into }` (its next bytes), and `compute_block{ key, counter, nonce }`, ChaCha20's block function, pure. The interpreter has no system source: `fill` and `seed` stop the run there, and a generator's draws run. |
| `websocket` | WebSocket (RFC 6455; docs/todo/http.md, WebSocket): a sans-IO core, pure, and sockets over `http`'s streams; a module, `std/websocket/` (rule 1; §10, Modules), whose `api.ctx` is all that code outside it names. The core: `Opcode` (`continuation`, `text`, `binary`, `close`, `ping`, `pong`), `FrameHead` (`fin`, `opcode`, `mask`, a `?[4]u8`, `length`, `size`), `parse_frame_head{ buffer, masked }` (null while incomplete; `protocol{ code = 1002 }` for reserved bits, an unknown opcode, masking other than `masked` says, a control frame fragmented or past 125 bytes, a 64-bit length's top bit), `write_frame_head` (the fewest length bytes; panics for a control frame that can't be, and `into` shorter than `FRAME_HEAD_MOST`, 14, that it doesn't fit), `apply_mask{ bytes, mask, offset }`, `compute_accept{ key }` (the `[28]u8` Sec-WebSocket-Accept), `Close` (`code`, `reason`), `parse_close` and `write_close`, `is_valid_code`, and the codes `NORMAL` to `INTERNAL_ERROR` and `NO_STATUS`. Sockets take `mut net: Net` and `mut threads: Threads` (`sync::make` and `sync::when` take it) and block. A `Socket` is two sides, apart: `receiver`, a `Receiver` (a buffer of the caller's and the reading side's state), which one task at a time holds, checked, as a `mut` field's place is, ordinary but uncopyable: it holds a `ReceiverMark`, an opaque shared type that only `accept` and `connect` make, so outside the module it is never copied, assigned, compared or built (§15, Tasks, rule 14), and a socket's one receiver is its place; the mark holds the socket's stream, and `receive` given another socket's sender panics before it reads anything; and `sender`, a `Sender`, a shared type of the module (§15, Tasks, rules 12 to 18), opaque: the stream, which it doesn't own, and what may be sent, a `sync::Guarded`, which any tasks share. A socket is built in place by `accept` or `connect` (`let mut s = try websocket::connect{ ... }`) and needs no freeing (§15, Tasks, rule 18). `is_handshake{ request }`, `accept{ &net, &threads, exchange, protocol }` (a server's handshake in a handler of `serve_connection`: 101 and `http::take_over`, or 400 or 426 and `handshake_refused{ status }`), `connect{ &net, &threads, &random, stream, buffer, host, target, protocols, headers }` (a client's: a key from `random::fill`, masking keys from a `Generator` it seeds; `handshake_refused{ status }` for a status but 101, `bad_handshake` for a 101 that doesn't complete it; the receiver's `protocol` is the index of the one the server chose), `receive{ &net, &threads, receiver = &s.receiver, sender = &s.sender, into }` (a `Message`: `text{ text }` checked UTF-8, `binary{ bytes }`, slices of `into`, or `close{ code, reason }`, the peer's Close, which ends the closing handshake; fragments joined, pings answered through the sender, pongs dropped), and `send_text`, `send_binary`, `send_fragment{ kind, bytes, last }`, `send_ping` and `close{ code, reason }`, each with `sender = &s.sender`, which any task may call while another receives. Each frame is written whole, one at a time: a send claims the stream in the sender's guarded state (`sync::when`, once no frame is being written; a client's masking key is drawn there), writes the frame outside the lock, and gives the stream back (`sync::with`), so a pong or a Close that `receive` sends never lands inside another's frame; a send waiting its turn fails with `task::cancelled` or `task::deadline_passed`, having sent nothing. The module is trusted to keep that protocol (§15, Tasks, rule 13). A message's fragments are one task's: `send_text` or `send_binary` while one is open panics. A frame that breaks the protocol fails the connection with a Close of its code, and `receive` with `protocol{ code }`, `invalid_text` (1007) or `message_too_large` (1009, past `into.len`); a send after this end's Close is `closed`. No extensions. |
| `fmt` | What an `@fmt` makes, and what it writes numbers with (§13, Formatting). `Put(E)`, `&fn{ bytes: []u8 } -> E!`, where an @fmt's bytes go, and `Writer(E)`, `&fn{ put: Put(E) } -> E!`, text waiting for a put (rule 1). `Spec`: `width` (0 without one), `precision` (-1 without one), `align` (an `Align`: `natural`, `left`, `right`, `center`), `zero`, `base` (10, 16, 2 or 8) and `upper`. The values a spec's hole is laid out from, each with its `spec`: `Int { n: i64 }`, `Uint { n: u64 }`, `F64 { x: f64 }`, `F32 { x: f32 }` and `Text { s: []u8 }`. The compiler calls its functions by path to write a hole (rules 5 and 12): `format_plain_i64`, `format_plain_u64`, `format_plain_f64` and `format_plain_f32` without a spec, in a buffer of `PLAIN` bytes, and `format_int`, `format_uint`, `format_f64` and `format_f32` with one, each the value's text as its spec says in a buffer of `LONGEST` bytes, and for a `Text` `pad_before` and `pad_after`, how many spaces go around it, with `spaces`, that many as static bytes; `count`, a string's characters. `WIDEST` (255) and `FINEST` (30) are the largest width and precision. |
| `utf8` | `String { bytes: []u8 }`, the text type: a non-owning view of valid UTF-8. Offsets are in bytes, and an offset inside a character panics; a character is a `u32` code point. `from` (checks the bytes, returning a `!String` that fails with `invalid{ at }`, the offset of the first bad byte), `from_literal` (`from` as a `#comptime` fn, §18, Comptime fns: `utf8::from_literal{ "hello" }` is a `String` checked while compiling, and `from` its run-time version), `of` (panics if invalid), `empty`, `len` (bytes), `count` (characters), `is_boundary`, `at`, `sub`, `eq`, `starts_with`, `ends_with`, `find`, `find_str`, `split_once`, `trim`, `trim_start`, `trim_end`, `encode`, `is_scalar`, `is_ascii`. Character tests and case (ASCII only). `parse_i64`, `parse_u64`, `parse_f64`, `parse_f32`, `fmt_i64`, `fmt_u64`, `fmt_f64`, `fmt_f32`. `Cursor`: a read position for lexers, by character: `cursor`, `done`, `rest`, `peek`, `peek_at`, `bump`, `eat`, `eat_str`, `take_while`, `skip_space`. `Builder(S)`: a growable string that owns its bytes and holds its allocator as a list does, with `push`, `push_literal`, `push_char`, `push_i64`, `push_u64`, `push_f64`, `push_f32`, `push_bool`, `push_bytes` (a byte that starts no valid UTF-8 sequence becomes U+FFFD), `view`, `clear`, `free`. Its sink fn (§13, Formatting, rule 8) is `push_fmt`, `try utf8::push_fmt{ &b, text = @fmt("{}:{}", line, col) }`, whose put is `push_bytes`, so a writer of `alloc::Error` writes into it. Writers to name in a hole (rule 6): `write_char{ c, _ }`, a character, `write_hex{ n, _ }`, lowercase hex, and `write_json{ s, _ }`, bytes as a JSON string, in its quotes, whatever they are: `"`, `\` and the bytes below 32 escaped, and a byte that starts no valid UTF-8 sequence as `\ufffd`; `push_json` pushes one. Padded to a width with spaces, or zeros after any `-`: `push_padded` (a `String`), `push_int`, `push_uint`, `push_hex`. Each push returns a bare `!` that fails with `alloc::out_of_memory`. `fmt_hex` writes an unsigned integer in hexadecimal into a buffer. |
| `test` | What runs a program's tests (§20). `main`, std's `#test_main` fn: the runner, which starts each test in a process of its own, and in that process the test (§20, rules 6 to 10). `Case`, a test as the compiler lists it: `name` (the fn's, with its namespaces), `file`, `line`, `dir` (the file's directory, as an absolute path), `panics` (whether it is a `#test{ panics = "text" }`) and `message` (the text), `skips` (whether it is a `#test{ skip = "why" }`) and `why` (the text). `check{ &t, held, file, line, text }`, what an `@expect` calls (§13, Checks): it counts the check, and for one that didn't hold notes that the test failed, starts the failure's line on standard error, `FILE:LINE: fail: NAME: TEXT`, and returns `held`. `require{ &t, held, file, line, text }`, what a `@require` calls: `check`, with `required: ` before TEXT. `write_callers{ &t }`, what either calls after the line of a check that didn't hold: the calls that led to the check's function, a line each (§13, Checks, rule 9). `stop{ &t }`, what a `@require` that didn't hold calls once its line is written: it writes out standard output's buffer and ends the process with exit code 1, so it never returns; the compiler supplies its `Test` (§13, Checks, rule 8). `skip{ &t, why }` ends the running test as skipped (§20, rule 5): it writes `FILE:LINE: skip: NAME: WHY` to standard error and ends the process as `stop` does, with exit code `SKIPPED`, 77; after a check that didn't hold it writes nothing and the code is 1. `dir{ &t }` is the directory of the running test's own source file, as an absolute path (§20, rule 12). `program{ &t, name }` is the path of the executable `name` that the test's executable needs (`build::tests_need`, §20, rule 6), a `?[]u8`, from the runner's `--program NAME=PATH`; null without one. `args{ &t }` is the arguments the run gives its tests, a `[][]u8`: what follows `--` in `ctxc test`'s (§20, rule 13). For a `#test_main` fn, `pass_args{ &t, args }` hands the tests those of its own `args` that follow the first `--`, and `own_args{ args }` is those before it. `end{ &t, code }` is what both end the process with, through C's `exit`, which std declares for a `Test` here: all that a `Test` may end. In a process std's runner started for one test it first writes the test's report, `FILE:LINE: checks: NAME: N` (§20, rule 7). `checks{ &t }` is how many checks the running test has made so far, a `u64`: after `run_here`, those of the test it ran. `run_here{ &t, c, index, run }`, for a `#test_main` fn: runs test `index`, whose `Case` is `c`, in this process through the compiler's `run`, with its name set for its failures' lines, and gives 0 if it passed, or 1 if it returned an error, a check didn't hold or it made none, each written by then; a test that must panic and returned gives 0, since only its runner sees that no panic came; a `#test{ skip = "why" }` isn't run, and gives `SKIPPED` after its skip's line is written; a `@require` in the test that doesn't hold, or a `skip`, ends the process, and `run_here` doesn't return. `State`, a capability that `Test` includes: the running test's name, file, line and directory, the tests' arguments, the runner's own (for `program`), how many checks it has made and whether one failed, as statics (§15, rule 13), set atomically, so a test's tasks may check through one `Test`. |
| `cmp` | The first or the last of two values by an order the program gives, for a type without one (§11, Expressions, rule 1): `min_by{ a, b, less }` and `max_by{ a, b, less }` take the order as a function, a `Less(T)`, which is `&fn{ a: T, b: T } -> bool`, whether `a` comes before `b`. They give the one that comes first, or last, by it, and `a` where neither comes before the other. Each argument is evaluated once, as a call's are. The smaller and the larger of two numbers and a number between two bounds are builtins: `@min`, `@max` and `@clamp` (§13, Smallest, largest and clamped). |
| `math` | The C library's math functions, with libm's names, `#pure` (§18): for `f64`, `sqrt`, `cbrt`, `hypot`, `pow`, `exp`, `exp2`, `log`, `log2`, `log10`, `sin`, `cos`, `tan`, `asin`, `acos`, `atan`, `atan2`, `sinh`, `cosh`, `tanh`, `floor`, `ceil`, `round` (halfway cases away from zero), `trunc`, `fabs`, `fmod`, `fmin`, `fmax`, `copysign`, and each with an `f` suffix for `f32` (`sqrtf`). They run while compiling too, the only extern fns that do (§14, rule 1), so a const may be `math::sin{ x = math::PI / 8.0 }` or a table a loop fills: ctxc, itself a program built with the C compiler it builds with, calls the same C function, and a program's call is never computed by its C compiler, so a const's call and the program's with the same arguments give the same bits, a NaN's sign and payload included. That holds where ctxc and the program use one C library, as they do on the machine that builds both; ctxc doesn't build for another machine. A program's own declaration of one of these functions, by C's name and with these types, runs while compiling as well. Between C libraries, `sqrt`, `floor`, `ceil`, `round`, `trunc`, `fabs`, `fmod`, `fmin`, `fmax` and `copysign` are exact and the same everywhere; the others may differ in the last bit. `PI`, `TAU`, `E`, `PI_F32`, `TAU_F32`; `INF` and `NAN`, and `INF_F32` and `NAN_F32`: the infinity (`-math::INF` is the negative one) and the quiet NaN with a clear sign and no payload, which no literal is (§11, Literals, rule 2); `is_nan`, `is_inf`, `is_finite` (an `f64`, which an `f32` widens to); `f32_from_bits`, `f32_to_bits`, `f64_from_bits`, `f64_to_bits`. |
| `io` | `Stream` (an enum: `out`, `err`); `print`, `println`, `eprint`, `eprintln` for `utf8::String`, `newline`, `put_char` (one character), `print_i64`, `print_u64`, `print_f64`, `print_f32`, `print_bool` and their `println_` forms (smaller number types widen to these), `read_line` (bytes that aren't valid UTF-8 become `?`), `write` and `read` (bytes), `flush`, `put` (bytes past the buffer, through `os::write`). Its sink fns (§13, Formatting, rule 8): `print_fmt` and `println_fmt` to standard output (`io::print_fmt{ &io, text = @fmt("{} files\n", n) }`), and `eprint_fmt` and `eprintln_fmt` to standard error, each taking a `fmt::Writer(error())`; their puts are `write_out` and `write_err`, which write bytes as they are. They don't fail, so their set is the empty one. Standard output is buffered: it is written out before anything goes to standard error or is read from standard input, and when the program ends or panics. On Linux and macOS a write to standard output or error that is a pipe or socket whose reader has gone ends the program as SIGPIPE does (internals.md, Broken pipes). The buffer is io's static (§15, rule 13), since a panic flushes it too: `State`, a capability that `Io` includes, whose `out` is an `Out`, `#thread_local`: each thread has its own, written out when the thread ends, so what threads print interleaves by line, not by byte. |

```ctx
use std::{Io, io, utf8}
fn main { mut io: Io } {
    io::println{ &io, s = utf8::from_literal{ "hello" } }      // a utf8::String viewing static bytes
    io::println_i64{ &io, n = 42 }
}
```

## 18. C functions and attributes

<!-- context:
capability Glfw
fn main {} {}
-->
```ctx
#c_symbol{ name = "labs" }
#pure
extern fn long_abs { n: i64 } -> i64

#pure
extern fn frexp { x: f64, mut exp: i32 } -> f64
extern fn glfwPollEvents { mut glfw: Glfw }      // a capability says who may call it
```

### Attributes

1. `#path` or `#path{ field = e, ... }`, on its own line before a declaration or a declaration's field, is an **attribute** of it: a field of a struct, an extern union, a union variant's payload, an error, a capability or a fn's or extern fn's context. Any of them may have several. A field's attributes are for build programs (§19, rule 14): except for a capability's (§15, rules 12 and 13) and a loan holder's `#setting` (§15, Tasks, rule 4), they change nothing the program compiles to. A function type's fields (`fn{ ... } -> R`, §5) declare nothing and can't have attributes, nor can a union's or an enum's variants themselves.

<!-- context:
namespace ecs {
    struct key {}
    struct cascade { depth: u32 }
    struct by { name: []u8 }
}
fn main {} {}
-->
```ctx
struct Pos {
    #ecs::key
    #ecs::cascade{ depth = 2 }
    x: f32,
    y: f32,
}

fn movement {
    #ecs::by{ name = "pos" }
    mut pos: Pos,
    dt: f32,
} { pos.x = pos.x + dt }
```

2. `path` names a struct, and the braces are a literal of it, checked as a const's initializer is and folded (§14): it can't call a function or use a const that isn't folded. `#path` alone means `#path{}`. A field of a number type or `bool` may be left out, and is then 0 or `false`: `#ecs::cascade` is `#ecs::cascade{ depth = 0 }`. A field with a default (§7, rule 4) isn't: `..` takes it from its default, as in any literal.
3. Attributes are data. The compiler acts on its own (rule 4) and ignores the rest; a build program reads them as written with `build::declarations` (§19, rule 14), and their checked values later (todo/metaprogramming.md). ctxc's driver reads std's `build::sources` on a build program's `fn build` before compiling it (§19, rule 12); to the checker it is data, as any other.
4. The compiler declares `comptime` (Comptime fns, below), `start` and `panic` (§15, Entry point), `stack_limit` and `thread_local` (§15, rule 13), `thread_bound`, `loan_holder`, `setting` (on a loan holder's field) and `scope_end` (§15, Tasks), `test` and `test_main` (§20), `pure` (Extern functions, rule 8), `c_symbol` (Extern functions, rule 2, and §15, rule 12), `c_link` (Extern functions, rule 11), and `c_callback` and `c_export` (Callbacks) itself. `test` takes fields (§20), `c_symbol`, `c_callback` and `c_export` theirs, `name = "..."` and `any_thread = true` or `false`, and `c_link` its own, each a literal; rules 2 and 3 aren't theirs, and the rest take no field. They have no namespace, and their names are reserved: no struct takes one, and the lookup of `#name` passes over every other kind, so `#test` is the compiler's beside std's namespace `test` (§10, Name lookup, rule 9). Each is an error anywhere it means nothing, a field that isn't a capability's included, but `setting` on a loan holder's.

### Extern functions

1. `extern fn name { context } -> R` declares a function that C provides. It has no body and no generic parameters.
2. It calls the C symbol `name`, or the one `#c_symbol{ name = "..." }` gives. The symbol must be a C identifier.
3. Its context fields are C's parameters in the order they are declared. A field with a capability type (§15) isn't passed: it only says who may call the function. A `mut` field of type `T` is passed as a `T*`.
4. A field or result may have a numeric type, `bool`, an enum (as its base type), a pointer (as a C pointer), a `?*T` or `?*mut T` (as a C pointer, with `null` as `NULL`: §8, Optional, rule 6), a C function pointer `extern fn{C} -> R` or its `?` (§12), a `cstr` or `?cstr` (as a `const char *`, §12), a slice (as a struct of `ptr` and `len`), a struct (as a C struct of the same layout) or an extern union (as a C union, §12). Other types are an error, other optionals included.
   A literal where a `cstr` is expected is one: a pointer to its bytes, which the hidden zero ends (§11, Literals, rule 6).
5. Every call goes through a declaration of the symbol made for that function, so it can't clash with the declaration of the same symbol in a C header. Nothing checks the declaration against C's: a wrong one is undefined behaviour.
6. An extern fn is called like any function and is a value of type `fn{C} -> R`; where an `extern fn{C} -> R` is expected, it is its C symbol's address instead (§12, C function pointers).
7. Every program is linked with the C library and the math library, and with the libraries its capabilities name (rule 11).

8. §1.3 holds by declaration: every extern fn has a capability field, for the IO, OS or memory outside its pointer arguments it reaches, or `#pure`, which says it has no effect beyond the memory its pointer arguments reach and its result depends only on its arguments and that memory, as `sqrt`'s. One with neither, or with both, is an error, as is `#pure` on any other declaration. The compiler can't check the C side.

9. C's global variables have no declaration of their own: a capability names them, `extern name: T` among its fields, and only its namespace reads them (§15, rule 12). Reading one is as much an effect as calling an extern fn that takes the capability.

10. An extern fn's borrowing contract, `from` after its result and `into` after a field's type (§14, Escape check, rule 8), is taken on its word, as its C types are: one that keeps a pointer it is given, as a C library that holds on to a buffer does, says so with `into`, and one whose result points into an argument says so with `from`. Unwritten, it keeps nothing.

11. `#c_link{ lib = "...", archive = false, framework = false, dirs = [] }` on a capability's declaration names a C library that its extern fns need. A capability may have several, in the order they are linked, so a library's own dependencies are listed after it on the same declaration. A program links the libraries of each capability that an extern fn it calls takes, or one of whose C variables it reads (rule 9), and of each capability such a one includes (§15), and no others: a program that never reaches a capability's extern fns links nothing for it. They are passed to the linker after the program's objects, each capability's in the order it lists them and the capabilities in the order the program first reaches them, each once; a library that two capabilities name is linked for each.
    - `lib` is the library's name as `-l` takes it, `-lLIB`, or `:` and the name of its file, which GNU ld looks for as it is (`lib = ":libssl.so.3"`). It isn't empty, and has no `-` first, space, control character, `/` or `\`.
    - `framework = true` makes it a macOS framework, `-framework LIB`. Building a program that reaches one for another platform fails, naming it. The platform a program is built for is its layer's (§17, rule 1): `ctxc build OUT.c STD... -- FILE...` given another platform's layer links for that one, from any machine.
    - `archive = true` links the static archive `libLIB.a`, or the file named after `:`, by its path. It is looked for in the directories of the environment variable `CTX_LIB_PATH`, separated as `PATH`'s are, then where the C compiler finds it (`-print-file-name`), for a program for the platform ctxc runs on, then in `dirs`, a relative one being from the directory of the file that declares the capability. There being none fails the build, naming the archive and where it was looked for. `dirs` goes with `archive = true` alone, and a library is an archive or a framework, not both.
    - Each field is a literal; `dirs` is an array of string literals. A declaration that isn't a capability's, or a field, can't have one.
    - `ctxc interp` links nothing: it runs only the extern fns it provides itself (§17, rule 1).

<!-- context:
fn main {} {}
-->
```ctx
namespace ssl {
    // The static archives, and what they need of the system after them.
    #c_link{ lib = "ssl", archive = true, dirs = ["/opt/homebrew/opt/openssl@3/lib"] }
    #c_link{ lib = "crypto", archive = true, dirs = ["/opt/homebrew/opt/openssl@3/lib"] }
    #c_link{ lib = "Security", framework = true }
    capability Tls

    extern fn OPENSSL_init_ssl { mut tls: Tls, opts: u64, settings: ?*u8 } -> i32
}
```

### Comptime fns

```ctx
use std::{Io, io, utf8}
// std's utf8 has `#comptime fn from_literal { s: strlit } -> !String`
namespace regex {                                // a program's own type
    struct Regex { source: []u8 }
    error empty

    fn compile { bytes: []u8 } -> !Regex {      // the run-time version
        if bytes.len == 0 { return empty }
        return Regex{ source = bytes }
    }

    #comptime
    fn from_literal { s: strlit } -> !Regex { return compile{ s.bytes } }
}

namespace units {
    struct Duration { ns: u64 }
    error too_long{ ms: u64 }

    #comptime
    fn from_ms { ms: u64 } -> !Duration {
        if ms > 60000 { return too_long{ ms } }
        return Duration{ ns = ms * 1000000 }
    }
}

const WORD: regex::Regex = regex::from_literal{ "[a-z]+" }      // a bad pattern is a compile error
const TICK: u64 = 250

fn main { mut io: Io } {
    io::println{ &io, s = utf8::from_literal{ "hello" } }      // checked while compiling
    let wait = units::from_ms{ TICK }                           // a units::Duration, not a !
    let src = utf8::from_literal{
        \\#version 450
        \\void main() {}
    }
    _ = WORD.source.len + src.bytes.len + @as(usize, wait.ns)
}
```

1. `#comptime` on a fn means that every call of it is computed while compiling. The fn has a body, and may be generic. A field of it may be an `intlit` or a `floatlit` (§12), which nothing else may be, not even a part of one: a `let`, a struct field, another fn's field, a result, a generic argument or a const of such a type is an error, ``intlit is only the type of a `#comptime` fn's field, which a number literal fills while compiling: nothing holds one when the program runs``. In the fn's body, which runs while compiling, each is a struct of its fields. Its context holds no capability (§15), nor a pointer to one, since nothing that reaches outside the program runs while compiling, and no `mut` field, whose argument would be a place, which exists only when the program runs. Its result is a type a const may hold (§14, rule 1), or a `!T` of one: not a function value. Each is an error at the declaration, as is `#comptime` on anything but a fn with a body. Nothing finds a `#comptime` fn by type: it runs only where it is called.
2. **The arguments are known while compiling.** At a call, each argument must be: a string literal for a `strlit` field; an integer or character literal for an `intlit` field, and a float or integer literal for a `floatlit` field, either with one `-` before it at most; or anything a const's initializer may be (§14, rule 1), calls of other `#comptime` fns included. Nothing else fills a literal's field, not a const's name nor an expression: ``` `n` is an intlit, which only an integer or character literal fills, written in the call with one `-` at most: `N` is not one ```. A local, a context field, what `..` supplies (§3, rule 7), or a `try` or a `return`, which leave the function, exist only when the program runs, and are an error that says the fn is computed while compiling: ``units::from_ms is #comptime, so its fields are known while compiling; `delay` is a local``. Inside a `#comptime` fn's body, which runs while compiling, a call of one is an ordinary call: it may pass the body's own fields on, and gives what the fn returns, a `!T` included.
3. **The call is computed once every body is checked**, as a const that is run is (§14, rule 1), wherever it is written, a function's body, a const or a struct field's default:
   - Its value is a `T`, even where the fn returns a `!T`: an error result is a compile error at the call, printed as `@fmt` writes an error (§13), with each field a number or a `bool`, or `_` for any other type: ``std::utf8::from_literal` failed while compiling: std::utf8::invalid{ at = 3 }`.
   - A panic, too many steps, too deep a recursion or an extern fn is an error at the call too, as at a const.
   - The value is static, and may hold only what a const's value may (§14, rule 1).
   - A call is computed once for every place it is written, so in a generic function (§9) it can't depend on the function's generic parameters, whose instances would each have their own value: that is an error at the call.
   - An array length, an enum's value and an attribute still take only folded consts (§14), so they can't hold a call. A const that holds one is run, not folded.
4. A call of one whose context is one field may give it without its name, `utf8::from_literal{ "hello" }`, which says the call is computed while compiling (§3, rule 11).
5. **A `#comptime` fn is only ever computed while compiling.** A call can't pass a value that is known only when the program runs (rule 2), and the fn isn't a value: naming it without calling it, or binding it with `_` (§4), is an error, since the value or the bind could be called when the program runs. A run-time version is a fn of its own, as std's `utf8::from` is beside `utf8::from_literal`. One fn then has one meaning, and its author knows every call of it was checked by the build.
6. An array of `#comptime` calls, `[utf8::from_literal{ "a" }, utf8::from_literal{ "bb" }]`, is known while compiling (§11, Literals, rule 4), and a const holding one is run, not folded.

### Callbacks

<!-- context:
capability Glfw
struct Window { id: u32 }
fn main {} {}
-->
```ctx
type KeyFn = extern fn{ mut glfw: Glfw, window: *mut Window, key: i32, scancode: i32, action: i32, mods: i32 }
extern fn glfwSetKeyCallback { mut glfw: Glfw, window: *mut Window, cb: ?KeyFn } -> ?KeyFn

#c_callback
fn on_key { window: *mut Window, key: i32, action: i32 } {}

fn listen { mut glfw: Glfw, window: *mut Window } {
    _ = glfwSetKeyCallback{ &glfw, window, cb = on_key }
}
```

1. `#c_callback` on a fn lets C call it. The fn has a body and no generic parameters, and its fields and result follow an extern fn's rules (rule 4 above).
2. Where an extern fn type `extern fn{Cs} -> Rs` is expected (or its `?`), the callback's name is a C function of that type, which calls it. The callback must be accepted where `fn{Cs} -> Rs` is (§5), but with no field read through a pointer: each of its fields is one of `Cs`, with the same type and the same mutability, since a `mut` field's pointer is C's, and its result is `Rs`. Fields of `Cs` it doesn't take are dropped, and the order of its own fields doesn't matter.
3. Only the name converts. A function value, a bind or a callback stored in a local doesn't (§12, C function pointers, rule 5).
4. C doesn't pass capability fields (rule 3 above), so the callback receives them without C passing them. Declaring a capability in a callback type is the binding's promise that C calls it only while that capability is held: for GLFW, within the call that polls events. The compiler can't check it. A capability with fields (§15, rule 5) can't be one of them, in the callback's fields or in the type its name converts to: nothing could supply it.
5. State reaches a callback through C: a pointer the library hands back (a `void *` user pointer, typed as the binding chooses), or a `mut` field, which is C's pointer.
6. C must call a callback on the thread that called into C, unless it has `#c_callback{ any_thread = true }`: then C may call it from any thread, such as a library's own (SDL's audio callback), which holds no capability, so the callback takes none. On a thread the program didn't start, it runs with the stack check off (§15, rule 13), since that thread's stack is unknown, and with the runtime's state for the thread until it returns. Calling any other callback from another thread is undefined behaviour. A program with one is threaded (§15, Entry point, rule 8).
7. A callback is still a fn: ctxlang code may call it, and use it as a `fn` value.
8. `#c_export{ name = "..." }` on a fn makes it a callback that C may also call by name: the program defines a C function with the public symbol `name`, so C linked into it calls the fn without being handed a pointer. Its parameters are the fn's fields in the order they are declared, without the capabilities, and its result the fn's, as for an extern fn (rule 4 above): `fn tick { mut io: Io, frame: u64 } -> i32` is C's `int32_t name(uint64_t frame)`. Rules 1 to 7 hold for it, with `#c_export{ name, any_thread = true }` for rule 6, and its own fields are the type rule 4's promise is made by. A fn has `#c_callback` or `#c_export`, not both. Where its own fields' extern fn type is expected, its name is that same C function. `name` is a C identifier, and not one the program's C has already: `main`, a name starting with `ctx_` or `CTX_` (the runtime's), or a lowercase letter followed by a digit or `_` (the compiler's own). Two exported fns can't share a symbol, nor can an exported fn and an extern fn or a C variable (§15, rule 12), which would then be the export. C's declaration of the function is C's to write, and nothing checks it against the fn: a wrong one is undefined behaviour.

## 19. Build programs

<!-- context:
// file: tools/viewer/build.ctx
use std::arena
use build::Build
...
// file: tools/viewer/main.ctx
fn main {} { _ = format::Format::png }
// file: lib/derive/derive.ctx
use std::{arena, utf8}
namespace derive {
    fn enum_source { mut heap: arena::Arena, name: []u8, variants: [][]u8 } -> []u8 {
        let mut b = utf8::builder{ realloc = arena::alloc, &heap }
        _ = utf8::push_fmt{ &b, text = @fmt("namespace format {{ enum {}: u8 {{", name) }
        for v in variants { _ = utf8::push_fmt{ &b, text = @fmt(" {},", v) } }
        _ = utf8::push_fmt{ &b, text = @fmt(" }} }}") }
        return utf8::view{ b }.bytes
    }
}
// file: lib/formats/formats.ctx
namespace formats { fn count {} -> u32 { return 3 } }
// file: lib/platform/platform.ctx
namespace platform { fn word { p: *u8 } -> *u32 { return @cast(*u32, p) } }
-->
```ctx
// tools/viewer/build.ctx: a tool, made of its own directory and of libraries other programs share
#build::sources{ dir = "../../lib/derive" }            // a generator, which the build program uses
fn build { mut b: Build } {
    let exe = build::exe{ &b, name = "viewer", root = "." }
    build::add_sources{ &b, exe, dir = "../../lib/formats" }
    build::add_sources{ &b, exe, dir = "../../lib/platform" }
    build::deny_unchecked{ &b, exe, except = ["../../lib/platform"] }   // only the binding may write `@cast` and the like
    build::optimize{ &b, exe, level = 2 }
    build::link{ &b, exe, lib = "SDL2" }
    match build::os{ &b } {
        macos   => { build::lib_path{ &b, exe, path = "/opt/homebrew/lib" } }
        windows => { build::link{ &b, exe, lib = "gdi32" } }
        linux   => {}
    }
    let mut buf: [65536]u8
    let mut heap = arena::new{ buf = buf[..] }
    let names: [3][]u8 = ["png", "tga", "dds"]
    // format.ctx, one of the viewer's files: `enum Format: u8 { png, tga, dds }` and its names
    build::gen_file{ &b, exe, name = "format", text = derive::enum_source{ &heap, name = "Format", variants = names[..] } }
}
```

1. A program that is a directory may have a `build.ctx` at its top: its **build program**, compiled and run before anything else is built. It describes the executables to build, which files each is made of, and how each is compiled and linked. Platform choices are ordinary code.
2. A build program is a program whose entry point is `fn build` instead of `fn main`: §15's rules for `main` apply to it. So `build` may return `!` or `!i32` (§15, Entry point, rule 4), and pass up with `try` what reading a directory or checking a source fails with: the error is written to standard error as `main`'s is, the build program exits with 1, and nothing is built. A program with a `main` has no other entry point, and a `fn build` in it is an ordinary function.
3. `Build` is `build::Build` (rule 19), which only a build program has (rule 16), and only `build` takes one: no `#start`, `#panic` or `#test` fn may.
4. `build::exe{ &b, name, root }` names an executable built from the `.ctx` files of directory `root`, not of its subdirectories, which may have none if the executable has generated files (rule 13), and returns a `build::Exe` for the calls that add to it. Two executables of one build can't have the same name, nor on Windows names that differ only in case. `build::os` is the operating system the build is for, an `Os` (§17): the one ctxc runs on, or the one `ctxc check --os` checks for (§21, rule 14).
5. `build::add_sources{ &b, exe, dir }` adds the `.ctx` files under directory `dir`: those in it and in its subdirectories, at any depth. So libraries can live in directories of their own, which several programs add. A file that two directories reach, or one directory twice, is compiled once.
6. `build::optimize{ &b, exe, level }` compiles the executable's C at optimization level 0 to 3 (`-O0` to `-O3`) instead of 1. The other flags stay (internals.md, How ctxlang maps to C). `build::trace_calls{ &b, exe, on }` says whether the executable keeps its call paths (§15, Call paths, rule 7). Unsaid, it keeps them at levels 0 and 1 and not at 2 and 3, where they would cost a few percent of the speed the level was chosen for, and its test build (§20) keeps them at every level. The last call for an executable decides, for its test build too.
7. `link` adds a library (`-l`), `framework` a macOS framework, and `lib_path` a directory to find libraries in (`-L`). `build::hide_console{ &b, exe, on }` says whether the executable hides its console: on Windows, whether it is linked as a GUI-subsystem program (`-Wl,--subsystem,windows`), to which Windows gives no console, so that started from a desktop, a Task Scheduler task or another program it opens no console window; started from a terminal it doesn't share the terminal's, which doesn't wait for it, and its standard streams go nowhere unless the program that starts it gives it some. `main` runs as ever, and what it starts gets a console of its own without a window (§17, `proc`). Its test build is a console program whatever it says. Unsaid, an executable has its console; on Linux and macOS, where a program has no console of its own, it does nothing.
8. Paths are relative to the directory `build.ctx` is in, and may leave it through `..`. Errors name an executable's files by their paths from the working directory, without `.` or `..` (`lib/formats/gff.ctx`). A file named `build.ctx` is never one of an executable's files.
9. Names, roots, directories, libraries and paths can't be empty or hold a tab or a line break, a name is ASCII letters, digits, `_`, `-` and `.` and doesn't end in `.`, so that names Windows takes for one another differ only in ASCII's case, a generated file's name (rule 13) is ASCII letters, digits, `_` and `-` and isn't `build` or `api` in any case, and a level is 0 to 3: the build panics.
10. `ctxc run PATH [-- ARGS...]` builds the first executable of the program at PATH (a `.ctx` file, or a directory, with or without a `build.ctx`) and runs it; `ctxc exe PATH -o OUT` builds that executable and writes it to OUT; `ctxc test PATH [ARGS...]` builds the program to run its tests instead (§20); `--exe NAME`, before any `--`, makes each of the three take the executable of that name instead, and build it alone: a name the build program doesn't describe is an error that lists those it does. `run` and `exe` build only the executable they take, since another may be a program to test, with no `main` (§20, rule 6); `ctxc check PATH` reports its errors and builds nothing (§21). Only ctxc and a C compiler are needed (internals.md, "Working on ctxc"). `ctxc graph DIR GEN LIST` runs the build program as `run` does and writes what it describes to LIST, and the files it generates to GEN, for tools that build the executables themselves (ctxc/drive.ctx). `ctxc gen PATH` runs the build program as `run` does and prints a line for each file it generates, `EXE NAME PATH`, PATH being the file the executable is compiled from (rule 13), which errors in it name: the one way a person or a tool finds a generated file, since the build directory's name is a hash; `--json` makes each a record. `ctxc where PATH NAME` says where the program at PATH declares NAME, `a::b::f` or a name in any namespace, with its module and where it is visible; `ctxc api PATH FOLDER` writes FOLDER/api.ctx, a first contract for a folder from what the rest of the program names of its files: each fn's signature with the errors it is inferred to fail with and what it keeps (§14, Escape check, rule 6), and what is complete without a body moved from the files (§10, Modules, rule 3), a starting point rather than one kept up to date.
11. A build writes only under ctxc's home, in `build/run`, in a directory of the program's own, which its absolute path names: ctxcs building different programs at once don't meet. A big program's C is several units, grouped by the files that declare their functions, which are compiled at once; a unit whose C, runtime, C compiler and flags are the same as when it was last built isn't compiled again, so an edit recompiles only the units of the files it touched, and those that call a small function it changed, which each hold a copy of it for C to inline (ctxc/drive.ctx, ctxc/emit_c.ctx).
12. `#build::sources{ dir }` on the build program's `fn build` makes the `.ctx` files under directory `dir` its files too, besides build.ctx, found as rule 5 finds an executable's, with paths as rule 8 says. So a code generator can be a library of its own, which build programs share. `fn build` may have several. They are the build program's files only, not its executables'. ctxc reads the attribute (`build::sources`, rule 19) from build.ctx before it compiles the build program, so `dir` must be a string literal; one that names no directory, or one without `.ctx` files, and the attribute on anything else in build.ctx, are errors at their positions.
13. `build::gen_file{ &b, exe, name, text }` gives the executable a file of ctxlang source, `NAME.ctx`, that holds `text`, as if it were in one of its directories: for modules (§10, Modules, rule 1), in its executable's root. ctxc writes it in the program's build directory (rule 11), as `gen/EXE/NAME.ctx`, never in the source tree, and errors in it name that path; the executable is compiled from ctxc's own copy of the text, so another ctxc building the same program at once can't change what it compiles. It is written only when its text changed; the other `.ctx` files in its executable's directory are removed, and the directory of an executable that generates none, once it is empty. One executable can't have two files of one name, nor on Windows names that differ only in case. The build program never sees the files it generates: they are only its executables'. A `Build` writes no file itself: the text goes to ctxc with the build's description (ctxc/build/describe.ctx), and ctxc writes it.
14. `build::declarations{ &b, &fs, &mem, exe }` gives the declarations of exe's files as they are at the call: its root's, and those of the directories `add_sources` gave it before, found as rule 5 finds them, with paths as rule 8 says; never its generated files, so a generator never sees its own output. It parses them and checks nothing, so it gives a program the checker would reject as it is: a `build::Decl` is a struct, union, extern union, enum, fn, extern fn, const, type, capability or error (its `kind`), with its name, the namespaces around it (`path`, as `game::world`), its generic parameters' names, its attributes, its fields (a fn's context fields, with `mut`), each with its attributes and a struct's with its default, its variants, its types and values as text, each type resolved beside its text (below) and each value as written, its names unresolved, meaning what they mean in its file, through its `use`s, and its file and position, the file both by its path from the working directory, as errors name it, and as build.ctx names it (`source`: the directory as `exe` or `add_sources` was given it, then the file below it, the same from any working directory), and each field's, variant's, attribute's and attribute field's position (a field's and a variant's where its name is, an attribute's at its `#`). A type is spelled one way (`*mut T`, `list::List(T, S)`, `&fn{ a: T } -> R`), and anything else written, an attribute's field too, is its tokens as written, with one space between two that anything came between, so a string literal, multi-line or not, keeps its text; a string, integer, character or bool literal's value is there as well. Nothing is checked, but each type is resolved too, a `build::Type`: each name in it is looked up as §10's Name lookup says, from the declaration it is in, among the declarations `declarations` gives: the declaration's generic parameters; its namespace and those around it, innermost first, across files (§10, rule 4); its file's `use`s; the top level. Only a declaration of a path's kind matches (Name lookup, rule 1), and the first match wins; the compiler's types are reserved (rule 8). A name a module hides still resolves (Modules), a name two declarations have is the first's, and one an `api.ctx` and a file of its module both declare is the file's. A name that names no type, as one the build program has yet to generate, or std's in a build program run by hand, is `unknown`, with its text and why. A type's `decl` indexes all of `decls`, std's part too, not `decls[..own]` alone. After the executable's declarations come std's, of the std the executable is compiled with (§17, rule 1), for its platform: `decls[..own]` are the executable's, which a generator goes through, and `decls[own..]` std's, whose `source` is `std/` and the file's path below std's directory (`std/utf8.ctx`), there for looking up what a name of the executable's names. The driver lists std's files in a file, one path a line, which `CTX_BUILD_STD` names, written as `CTX_BUILD_DIR` is; a build program run without it, as by hand (rule 16), sees no std, and `own` is all of `decls`. For each file read, the executable's (`units[..files.len]`, in `files`' order) and then std's, a `build::Unit` gives its `use`s (§10, `use`), each with a group's base, and each entry's path, its full path from the top level and its `as` name, and the namespaces the file declares, by their paths, nested ones too; `namespaces` is every namespace any of them declares, each once, since a namespace spans files (§10, rule 4).
15. A syntax error doesn't stop it: the declarations around it are there, and the errors are in `diags`, by file, line and column. It fails with `fs`'s errors for a directory or file it can't read, and with `alloc::out_of_memory` only where the system refuses it the address space it reserves. It takes no allocator: a build program runs once and frees nothing it found, so its result, and what the functions over it (rule 19) give, is in memory of its own, from `mem::reserve`, never freed, and valid until the build program ends, whatever calls come after: a call that finds too little room left in the region it reserved last reserves another, and the earlier calls' results stay where they are. Memory that runs out once reserved is a panic. std's files are parsed once a run, at the first call, into that memory, and every later call gives the same. Parsing takes memory of its own too, from `mem::reserve`, which it keeps for its next call; the executable's files are read again at each call.
16. A build program has `build` (rule 19), and what `declarations` needs: ctxc/build's files, which declare `namespace build`, and ctxc's lexer and parser (ctxc/source.ctx, diag.ctx, lexer.ctx, syntax.ctx and parser.ctx) are files of it, at its top level, as the lexer and parser are in the compiler; no other program has them, so `build` isn't std's, and in a program with a `main` it names nothing. ctxc/build is a module (§10, Modules), as any folder with an `api.ctx` is, and its `api.ctx` declares what rule 19 lists, no more: a build program names nothing else of `build`, so its workings (the graph it writes for ctxc, `Build`'s statics, and how `declarations` reads and resolves) are ctxc's to change. ctxc's lexer and parser are in no module. Any program whose entry is `fn build` (rule 2) is one, however ctxc builds it: `ctxc run build.ctx` runs one as a program of its own, whose graph goes to standard output and whose paths are from the working directory. Its code finds `syntax::` by lookup going outward from `build` to the top level (§10, Name lookup, rule 3). A namespace of the program's named like one of ctxc's (`build`, `parser`, `syntax`, `lexer`, `tok`, `source`, `diag`) joins it (§10, rule 4), and a name it declares that ctxc's has is an error that names ctxc's file.
17. `build::deny_unchecked{ &b, exe, except }` makes the unchecked operations (§13) errors in the executable's files, those of directories added after the call too, but for the files under each directory of `except`, a `[][]u8`, at any depth. `except = []` denies them in every file. Each directory is named as `add_sources` names one (rule 8) and must hold at least one of the executable's files: one that holds none, misspelt or since removed, stops the build, which names it, so the list never excepts more than a reader of it sees. A file the build program generates (rule 13) is under no directory of the program's, so it is always denied: unchecked code is written in a directory, where review finds it, and generated code calls it. std's files are never denied. With several calls for one executable, a file is excepted if any of them excepts it. An executable without a call may use the operations anywhere, as every program did before there was one; the build program's own files (rule 12) are no executable's, and are never denied.
18. `build::report_error{ &b, file, line, col, message }` reports an error in the program's code, as a generator does that finds a mistake in what `declarations` gave it, such as an attribute it can't take: `file`, `line` and `col` are a `Decl`'s `file` and the `line` and `col` of a `Decl`, `Field`, `Variant`, `Attr` or `AttrField`, so it names the file as ctxc's own errors do (rule 8). The generator goes on and returns as ever, so one run reports every mistake it finds. When the build program ends, ctxc reports each error it reported as it reports its own (§21): `FILE:LINE:COL: error: MESSAGE`, or a JSON record with `--json`, counted in the summary, under the same cap, and each once; then the build has errors: nothing is built or generated, and every command that runs the build program (`run`, `exe`, `test`, `check`, `gen`, `graph`) exits with 1, as for an error of ctxc's. `check` reports them with the rest it found, and `--fix` fixes none. A build program that reports errors and then exits with another code than 0, or panics, has both said: the errors it reported in whole records are reported, and the command exits with the build program's code, as it does without them. A file is bytes without a tab, a line break or a zero, a line and a column count from 1, and a message is any text but none, tabs and line breaks included: else the build panics.
19. What `build` declares (ctxc/build/api.ctx): `Build`, a capability that includes `Io`, where a build's graph goes without `CTX_BUILD_OUT`, and is `#thread_bound`, whose statics are build's own; `Exe`, opaque (§10, Modules, rule 3), which only `exe` makes; `exe`, `add_sources`, `gen_file`, `optimize`, `trace_calls`, `hide_console`, `link`, `framework`, `lib_path`, `deny_unchecked`, `tests_need` (§20, rule 6), `report_error` (rule 18), `os` (an `Os`, §17); the attribute `sources { dir: []u8 }`, for the build program's own files (rule 12). Every function takes `mut b: Build`. `declarations` (rules 14 and 15) takes `mut fs: Fs` and `mut mem: Mem` too, and returns a `!Declarations`: `decls`, `own` (`decls[..own]` are the executable's, `decls[own..]` std's), `diags`, `files`, `units`, `namespaces`, and `index`, a `build::Index`, opaque: build's own, the tables names are looked up in and where to take memory from, which the functions below use, and which a generator holds and passes back but can't look into. A `Decl` has `kind` (a `Kind`: `structure`, `tagged_union`, `extern_union`, `enumeration`, `function`, `extern_function`, `constant`, `alias` (`type A = T`), `capability_type`, `error`, `opaque_type` (`type A`), `distinct_type` (`type A = distinct T`)), `name`, `path`, `generics`, `attrs`, `fields`, `variants`, `ty` (a const's type), `underlying` (what an alias names, or a distinct type is made from), `base` (an enum's base type), `value` (a const's), `result` (a fn's), each type with its `resolved_` beside it (`resolved_ty`, `resolved_underlying`, `resolved_base`, `resolved_result`), a `?Type` null exactly where the kind has no such type, or a fn no `-> R`, and the text is empty; `file`, `source`, `line` and `col`; and `api`, whether it is an `api.ctx`'s. A `Field` has `name`, `ty` and `resolved_ty` (a `Type`), `mutable`, `attrs`, `value` (a struct field's default, §7, rule 4; empty without one) and `alone` (a fn's `mut` field written `alone` after its type, which `ty` doesn't hold); a shared type's `Decl` has `shared` among its `attrs`, as its api.ctx's opaque one has (§15, Tasks, rule 13); a `Type` is `named{ path, args, decl }` (a declaration, by its full path from the top level, `std::utf8::String`, with its generic arguments, and its index in `decls`, the whole of it), `builtin{ name }`, `generic{ name }`, `pointer{ mutable, elem }`, `optional{ elem }`, `slice{ mutable, elem }`, `array{ len, elem }` (`len` as written), `function{ bound, thread, external, params, result, from, captures }` (each param a `ContextField`: `name`, `mutable`, `ty`, `into`, `place_into`, `alone` (written after its type, an exclusive access, §15, Tasks, rule 16), which `is_same_type` compares and `name_type` spells; `from`, `into`, `place_into` (`&into`) and `captures` (`captures into`) the contract's names, §14, Escape check, `into captures` being `captures` among `into`), `failable{ set, elem }` (`E!T`; either may be null), `error_set{ members, open }` (`error(A, B, ..)`) or `unknown{ text, reason }`, its `reason` an `Unresolved`: `not_found`, `no_std` (std's, in a build program run by hand), `names_namespace`, `names_value` (a fn or a const), `generic_with_arguments`, `builtin_with_arguments`, `alias_cycle`, `not_parsed` or `malformed` (arguments on a name before a path's last). Over a `found: Declarations`, none of which fails, each giving what it makes in `declarations`' memory, kept as its result is (rule 15): `strip_aliases{ found, ty }` (a `Type`) follows the `type` alias ty names, if it does, to what it names, its arguments in place of its parameters, but not a distinct or opaque type, and not the types inside it, giving `unknown`, `alias_cycle`, for an alias that names itself; `strip_all_aliases{ found, ty }` (a `Type`) follows every alias in ty, at every depth; `is_same_type{ found, a, b }` (a `bool`) says whether two types are one, seen through their aliases at every depth but never through a distinct type, an array's lengths being one where their texts are or both are integer literals of one value, any other compared as written; `name_type{ found, ty, from }` (a `?[]u8`) spells ty for code in namespace `from` (`game`, or empty for the top level) that has no `use`s, as a generator's file has none of the files it reads: each declaration in it the shortest end of its full path that §10's Name lookup from `from` leads to it, with every other part as a type's text is, a compiler's type and a generic parameter by name, and an unknown type as written; null where a declaration in it has no such spelling, as the top level's `Pos` from a namespace that declares its own, since no path starts from the top level; `name_decl{ found, decl, from }` (a `?[]u8`) spells a declaration so, a value by value lookup; and `find_decl{ found, path }` (a `?usize`) finds a declaration of any kind by its full path. a `Variant` `name`, `fields`, `payload` (it has braces) and `value` (an enum's `= e`); an `Attr` `name` and `fields`, `AttrField`s, each with `name`, `value` (its text) and `literal` (a `Literal`: `string{ bytes }`, `integer{ negative, value }`, `boolean{ value }` or `other`); a `Diagnostic` `file`, `line`, `col` and `message`; a `Unit` (a file read) `file`, `source`, `uses` and `namespaces`; a `Use` `base` (a group's path, empty for one that isn't a group), `entries`, `line` and `col`; a `UseEntry` `path` (below `base`), `full`, `alias` (empty without `as`), `line` and `col`.

<!-- context:
// file: build.ctx
use std::{Fs, Mem, arena, mem}
use build::Build
...
// file: tools/describe.ctx
use std::{arena, utf8}
namespace describe {
    fn generate { mut heap: arena::Arena, decls: []build::Decl } -> []u8 {
        let mut b = utf8::builder{ realloc = arena::alloc, &heap }
        _ = utf8::push_fmt{ &b, text = @fmt("namespace fields {{") }
        for d in decls {
            if d.kind == build::Kind::structure { _ = utf8::push_fmt{ &b, text = @fmt(" fn {} {{}} -> usize {{ return {} }}", d.name, d.fields.len) } }
        }
        _ = utf8::push_fmt{ &b, text = @fmt(" }}") }
        return utf8::view{ b }.bytes
    }
}
// file: src/main.ctx
struct describe {}
struct Color { r: u8 }
#describe
struct Paint { color: Color, coats: u32 }
fn main {} { _ = fields::Paint{} }
-->
```ctx
// examples/gen/build.ctx: describe::generate, a library of the build program's, writes a fn for
// each struct of src's marked #describe that prints its fields
#build::sources{ dir = "tools" }
fn build { mut b: Build, mut fs: Fs, mut mem: Mem } {
    let exe = build::exe{ &b, name = "colors", root = "src" }
    let pages = mem::reserve{ &mem, size = 1073741824 } ifnull { @panic("out of memory") }
    let mut heap = arena::new{ buf = pages }    // the generator's own memory
    // For `#describe struct Paint { color: Color, coats: u32 }` in src/main.ctx: a Decl of kind
    // structure named "Paint", with an Attr named "describe" and fields "color", of type
    // "Color", and "coats", of "u32", each resolved beside it (`resolved_ty`): a named type,
    // `Color` at decls' index of Color's Decl, and a builtin one, `u32`. A type the build
    // program has yet to generate needn't exist: it is `unknown`, `not_found`. Code generated
    // into a namespace of its own, without src's `use`s, spells such a type as
    // `build::name_type{ found, ty = f.resolved_ty, from = "fields" }` does.
    // Its result is in declarations' own memory, valid until the build program ends.
    let found = try! build::declarations{ &b, &fs, &mem, exe }
    build::gen_file{ &b, exe, name = "fields", text = describe::generate{ &heap, decls = found.decls[..found.own] } }
}
```

## 20. Tests

<!-- context:
use std::Test
namespace cfg {
    struct Entry { key: []u8, value: u32 }
    error no_equals{ at: usize }
    fn parse_line { line: []u8 } -> !Entry {
        for c at i in line {
            if c == '=' { return Entry{ key = line[0..i - 1], value = 12 } }
        }
        return no_equals{ at = line.len }
    }
    fn field { line: []u8, index: usize } -> []u8 { return line[index..index + 1] }
}
...
-->
```ctx
// cfg/cfg_test.ctx, beside cfg/cfg.ctx
namespace cfg_tests {
    #test
    fn reads_a_key_and_its_value { mut t: Test } -> ! {
        let entry = try cfg::parse_line{ line = "depth = 12" }
        @expect(&t, entry.key == "depth")
        @expect(&t, entry.value == 13)
    }

    #test
    fn a_line_without_a_value { mut t: Test } -> ! {
        let entry = try cfg::parse_line{ line = "depth" }
        @expect(&t, entry.value == 0)
    }

    #test{ panics = "out of bounds" }
    fn a_field_past_the_end_panics {} { _ = cfg::field{ line = "a b", index = 2 } }
}
```

```text
$ ctxc test cfg
cfg/cfg_test.ctx:6: fail: cfg_tests::reads_a_key_and_its_value: entry.value == 13: 12 == 13
cfg/cfg_test.ctx:10: fail: cfg_tests::a_line_without_a_value: error: cfg::no_equals{ at = 5 }
tests: 3 run, 1 passed, 2 failed, 0 skipped, 0 not selected, 2 checks
```

1. `#test` on a fn makes it a **test**: a fn with a body and no generic parameters. Its context is capabilities without fields (§15), which are supplied as `main`'s are, so a test declares what it touches: one that takes no `Fs` can't reach a file. One of them is a `Test` (rule 2), which its checks report to. Its result is nothing, or a bare `!` for the errors it passes up with `try`. Anything else in its context or as its result is an error at the fn. A test is a fn like any other: it is checked in every build, other code may call it, and a build that isn't a test build never reaches it from `main`, so it is not in the executable.
2. `Test` is std's capability for a test's checks (§17, `test`). Only a test and the `#test_main` fn (rule 11) receive one; `main`, `build`, a `#start` fn and a `#panic` fn can't take it. A test passes it down to the functions that check for it, as any capability: `fn same_table { mut t: Test, a: Table, b: Table }`. It includes an `Io` (§15, rule 9), where a failure is written as it happens.
3. A test checks with `@expect(&t, c)` and `@require(&t, c)` (§13, Checks). A test **passes** if it returns without an error, having made at least one check, with every check it made holding. It **fails** if
   - an `@expect` didn't hold: the test goes on, so one run shows every check that fails;
   - a `@require` didn't hold: the test ends there, with the failures before it shown too. It is for a check that the next lines need, as `@require(&t, table.rows.len > 0)` before `table.rows[0]`, which would otherwise panic and hide what was wrong;
   - it returns an error, which is written as `main`'s is (§15, Entry point, rule 4);
   - it panics, or its process ends in any other way, or it runs past the time limit (rule 8). A test that exits by itself with code 0 failed too: a test passes by returning;
   - it made no check. A test passes by what it checked: one that only runs code says so with a check of what the code gave, and one that forgot its checks is not reported as passing. A `@require` that held is a check.
4. `#test{ panics = "text" }` is a test that passes by panicking: with a message that contains `text`, a string literal. It fails if it returns, or panics with another message, or ends at a `@require` that doesn't hold, with that `@require`'s line. It needn't take a `Test`.
5. A **skipped** test is neither passed nor failed: it lacks something it needs, and says what. It has one line, `FILE:LINE: skip: NAME: WHY`, at the test fn's name, and is counted in the summary (rule 9), so a run never has fewer tests without saying so.
   - `test::skip{ &t, why = "no game install" }` (§17, `test`) skips the running test from inside, once it has found what it lacks. **The test ends there,** as at a `@require` that doesn't hold (§13, Checks, rule 7): by its process ending, from whatever function calls it, and no `defer` runs. `skip` is a function, so the checker doesn't know that it never returns: where a path must end, as in an `ifnull` block, a `return` follows the call.
   - What the test did before a skip doesn't decide it: the checks that held are not a pass, though the summary counts them among the checks made (rule 9), it needs no check, and what it wrote is dropped. A check that didn't hold does decide it: the test has failed, and a skip after that leaves it failed, with its failures' lines and no skip's line.
   - `#test{ skip = "why" }` skips the test where it is declared: it isn't run, and has no process. `why` is a string literal, and not empty. The fn is checked as any test, and takes a `Test`. With `panics` too, `#test{ skip = "why", panics = "text" }`, it is skipped: `panics` says how it passes once it runs again. A test that must panic and calls `test::skip` before its panic is skipped as well.
   - A skip is not a failure. The exit code is 0 if no test failed, also if every selected test was skipped: the skips' lines and `0 passed` in the summary say so. `--no-skips` makes it 1 if a test was skipped, for a run that must lack nothing, as on a machine that is known to have the game.
   - Under a `#test_main` fn that runs tests in its own process (rule 11), `test::run_here` writes the line of a `#test{ skip = "why" }` to standard error and gives `test::SKIPPED`, 77, the code other runners (automake, meson) read as skipped. `test::skip` ends that process with the same code, so the tests after it don't run, as after a `@require` that doesn't hold, and the run is not taken for a pass.
6. `ctxc test PATH [ARGS...]` builds the program at PATH, a `.ctx` file or a directory with or without a `build.ctx`, as `ctxc run` does (§19, rule 10), but as a **test build**, and runs it with ARGS. In a test build the program's entry point is the `#test_main` fn (rule 11), std's `test::main`, in place of `main`, which needn't exist: a directory of a library's files and its tests is a program to test. The tests are the `#test` fns of an executable's files (§19), in the order of its files and, in a file, of their declarations. Each executable the build program describes is tested, each built first and then each run in turn with ARGS, so that none goes untested without a word; with more than one, a line before each runner's output names it, `test: NAME`, or under `--json` a record, `{"type":"executable","name":"NAME"}`, and the exit code is the first that isn't 0. `--exe NAME` among ARGS, before any `--`, tests that executable alone (§19, rule 10). std's files are never among them: std's own tests are a program of their own, `std/tests`. The test build is kept beside the program's own build, under another name, and doesn't replace it. `build::tests_need{ &b, exe, program }` says that exe's tests start `program`, another executable of the build, as a server's tests start a stand-in for a program it runs: `ctxc test` builds `program` as `ctxc exe` builds it, once however many executables need it, and gives exe's runner `--program NAME=PATH` for it, one of the runner's options, which the runner hands to each test's process, and a test reads with `test::program{ &t, name }` (§17, `test`): the path, or null where the run wasn't given one, as for a test executable run by hand. `program`'s own tests are run as every executable's are. An executable can't need itself: the build panics.
7. **Each test runs in a process of its own**: the test build's executable, started again for that test alone. So a panic ends one test and fails it, with its message, and the others run; a test never sees what another left in a capability's static (§15, rule 13), the only state that outlives a call; and the tests run at once, as many as the machine has processors, or `--jobs N`. The test's standard input is empty. Its standard output and standard error go to one file beside the executable, in the order they were written, which the runner reads when the test ends and then removes: a passing test's output is dropped, a failing test's is printed, and of a skipped test's only its skip's line. The last line a test's process writes is its report to the runner, `FILE:LINE: checks: NAME: N`, the number of checks it made, which the runner takes off the output and adds up (rule 9).
8. A test that runs longer than 60 seconds, or `--timeout SECONDS`, is ended and fails; `--timeout 0` sets no limit. The time is counted in the runner's own waits, so a test is given at least that long.
9. **Output.** The runner writes to standard output, one line for each failure and for each skipped test, in the tests' order whatever order they ended in, and then one summary line. A model or a tool reads it by line:

   ```text
   FILE:LINE: fail: NAME: TEXT: LEFT OP RIGHT            a comparison that didn't hold
   FILE:LINE: fail: NAME: TEXT                           any other condition that didn't hold
   FILE:LINE: fail: NAME: required: TEXT: LEFT OP RIGHT  a `@require`'s comparison that didn't hold: the test ended there
   FILE:LINE: fail: NAME: required: TEXT                 any other condition of a `@require`
   FILE:LINE: fail: NAME: error: ERROR                   the test returned an error
   FILE:LINE:COL: fail: NAME: panic: MESSAGE             the test panicked
     at FUNCTION (FILE:LINE:COL)                         under a panic's line: its call path, up to the test fn
     called from FUNCTION (FILE:LINE:COL)                under a check's line: the calls that led to its function
   FILE:LINE: fail: NAME: no check ran: a test passes by the `@expect`s it makes
   FILE:LINE: fail: NAME: timed out after N s
   FILE:LINE: fail: NAME: its process ended with exit code N
   FILE:LINE: fail: NAME: its process didn't start: ERROR
   FILE:LINE: fail: NAME: it didn't panic: a panic with `text` was expected
   FILE:LINE: fail: NAME: its panic's message doesn't contain `text`
   FILE:LINE: skip: NAME: WHY                            the test was skipped (rule 5)
   tests: N run, P passed, F failed, K skipped, S not selected, C checks
   ```

   - NAME is the test fn's name with its namespaces, `twoda_tests::a_short_row_takes_the_default`. FILE is the file as an error of the compiler's names it (§19, rule 8).
   - A check's FILE:LINE is the `@expect`'s or the `@require`'s, and TEXT is its condition as written, on one line. LEFT and RIGHT are the values of the comparison's two sides (§13, Checks). A panic's position is the panic's own, as std's report gives it (§15, Entry point, rule 6). Every other line is at the test fn's name, a skip's too, wherever `test::skip` was called.
   - Every failure's line has `: fail: NAME: ` in it, and no other line the runner writes does. A failing test's other output, what it printed itself, follows its process's order among those lines, as it was written.
   - **Call paths.** A test build keeps its call paths, at any optimization level, unless its build program turns them off (§15, Call paths, rule 7). Under a panic's line is the panic's path, as the test's process wrote it, which ends at the test fn: what runs the test isn't in it. Under the line of a check that didn't hold in a function the test called are the calls that led there, `called from` lines, up to the test fn (§13, Checks, rule 9); a check in the test fn has none. These lines start with two spaces, so no failure's line is one.
   - A skipped test has its one line, the only kind with `: skip: NAME: ` in it. The words are the suite's runner's for a case it skips (ctxlang/tests/README.md).
   - With `-v`, each passing test has a line too: `FILE:LINE: pass: NAME`.
   - The summary is the last line: of the N tests the arguments selected, P passed, F failed and K were skipped, so N is P + F + K, a skipped test counting among those run as in the suite's summary; and S of the program's tests were not selected.
   - C, at the summary's end, is how many checks those tests made: every `@expect` and `@require` that was evaluated, held or not, in the test or in a function it passed its `Test` to, each as often as it ran. It is what a program that counted for itself printed as `49 checks`, and the line before it reads as it did without it. The word is `checks` for every number.
   - A test reports its checks as it ends: by returning, at a `@require` that doesn't hold, or at a `test::skip`. A test whose process ends in another way reports nothing, and none of its checks are in C: one that panicked, also one that must panic, one that was ended at the time limit, and one that exited by itself. Each of those but a test that must panic has a failure's line, so C is every check of a run without such lines and without tests that must panic, and at least C were made otherwise.
10. **Arguments and exit code.** `ctxc test PATH [OPTION...] [FILTER...] [-- ARGS...]`: what follows the first `--` is the tests' own (rule 13), and the rest is the runner's. Every argument of the runner's that doesn't start with `-` is a filter: a test is run if its NAME contains one of them, and every test is run without one. `--list` writes `FILE:LINE: NAME` for each test that is selected, and runs none. The exit code is 0 if no selected test failed, and at least one was selected; 1 if a test failed, or with `--no-skips` if one was skipped (rule 5), and also if none was selected, with a last line that says why, so that a mistyped filter or a program without tests is not taken for a pass: ``tests: 0 run: no test's name contains `twoda_x`, of 12`` or ``tests: 0 run: the program has no `#test` fn``; and 2 for an option the runner doesn't know. A failure of the build is ctxc's own, with its errors (exit code 1) and no summary line.
11. `#test_main` on a fn makes it what a test build runs in place of `main`: a fn with a body and no generic parameters that returns the exit code, an `i32`. Its context is capabilities without fields, a `Test` among them if it wants, and any of these read-only fields, which the compiler supplies: `args: Args`, as `main`'s, every argument after PATH; `count: usize`, the number of tests; `case: &fn{ index: usize } -> test::Case`, test `index`'s name, file and line, its file's directory (rule 12), whether it must panic and with what, and whether it is skipped and why (§17, `test`); and `run: &fn{ index: usize } -> i32`, which calls test `index` with its capabilities and gives 0, or 1 after writing the error it returned, as `main`'s is written after `FILE:LINE: fail: NAME: `. `run` only calls the test: whether it passed is what std's `test::run_here{ &t, c, index, run }` gives (§17, `test`), which sets the test's name for its failures' lines and its directory, runs it, and looks at what it checked: `test::checks{ &t }` is then how many checks it made, for a runner that adds them up. std declares one `#test_main` fn, `test::main`, which is rules 7 to 10; a program's own replaces it, as its `#start` fn replaces std's (§15, Entry point, rule 7), for a runner of another kind, such as one that runs every test in one process with `run_here`, which the first `@require` that doesn't hold ends (§13, Checks, rule 7), or the first `test::skip` (rule 5). Two in the program are an error.
12. **A test's own directory.** `test::dir{ &t }` (§17, `test`) is the directory of the source file that the running test's `#test` fn is in, a `[]u8`: where a test finds a file kept beside it, wherever `ctxc test` was run from.

    <!-- context:
    use std::{Fs, Mem, Test, alloc, arena, fs, mem, test, utf8}
    #test
    fn reads_rows { mut t: Test, mut fs: Fs, mut mem: Mem } -> ! {
        let pages = mem::pages{ &mem, size = 65536 } ifnull { return alloc::out_of_memory }
        let mut heap = arena::new{ buf = pages }
        ...
        @expect(&t, data.len > 0)
    }
    -->
    ```ctx
    // lib/formats/twoda_test.ctx reads lib/formats/rows.2da
    let mut path = utf8::builder{ realloc = arena::alloc, &heap }
    try utf8::push_fmt{ b = &path, text = @fmt("{}/rows.2da", test::dir{ &t }) }
    let data = try fs::read_all{ &fs, &heap, realloc = arena::alloc, path = utf8::view{ b = path }.bytes }
    ```

    - It is an absolute path, with `/` between its parts on every platform and none at its end, so a file in it is `DIR/NAME`. It is made of the working directory of `ctxc test` and the file's name as the compiler was given it, the FILE of the test's lines (rule 9), without looking at the file system: a link in it is not followed.
    - It is the directory of the test's file, whichever function asks: a helper in another file, which the test passed its `Test` to, gets the test's directory and not its own. Each file of the program has its own directory, also one that `build::add_sources` adds from elsewhere (§19).
    - A test in a file that `build::gen_file` generates (§19) is given the directory ctxc wrote that file in, under the program's build directory, where it has no other file. A generator whose tests read a file writes that file's path into the text it generates.
    - It is fixed when the test build is made: a string in the executable. `ctxc test` builds before it runs, so the path is that of the checkout it runs in, and after a checkout is moved its next `ctxc test` builds again.
    - The working directory is not changed, and stays that of whoever ran `ctxc test`: a test executable has tests from many directories, and a relative path in an argument (rule 13) means what its writer meant. Only a test's own file is the same on every machine and in every run.
    - A `#test_main` fn reads it as `test::Case`'s `dir`, and `test::run_here` sets it for the test it runs.
13. **Arguments for the tests.** `ctxc test PATH [OPTION...] [FILTER...] -- ARGS...` gives ARGS to every test, which reads them with `test::args{ &t }` (§17, `test`): a `[][]u8`, as `main`'s `args` (§15, Entry point). They are for what a run names and the source can't know, as where a game is installed:

    ```ctx
use std::{Fs, Mem, Test, alloc, arena, fs, mem, test, utf8}
    #test
    fn the_install_has_its_key_file { mut t: Test, mut fs: Fs, mut mem: Mem } -> ! {
        let args = test::args{ &t }
        if args.len == 0 { test::skip{ &t, why = "no game install: give its directory after `--`" } }
        let pages = mem::pages{ &mem, size = 65536 } ifnull { return alloc::out_of_memory }
        let mut heap = arena::new{ buf = pages }
        let mut path = utf8::builder{ realloc = arena::alloc, &heap }
        try utf8::push_fmt{ b = &path, text = @fmt("{}/chitin.key", args[0]) }
        let key: []u8 = try fs::read_all{ &fs, &heap, realloc = arena::alloc, path = utf8::view{ b = path }.bytes }
        @require(&t, key.len >= 8)
        @expect(&t, key[..8] == "KEY V1  ")
    }
    ```

    ```text
    $ ctxc test formats
    formats/key_test.ctx:2: skip: the_install_has_its_key_file: no game install: give its directory after `--`
    tests: 6 run, 5 passed, 0 failed, 1 skipped, 0 not selected, 14 checks
    $ ctxc test formats key_file -- F:/Games/swkotor
    tests: 1 run, 1 passed, 0 failed, 0 skipped, 5 not selected, 2 checks
    ```

    - Everything after the first `--` is ARGS, whatever it looks like: an option, a test's name, an empty word, a second `--`. The runner's options and the filters come before it. Without a `--`, or with nothing after it, `test::args` is empty.
    - Every test of the run is given the same ARGS, each in its own process; none are for one test alone. A test that finds an argument missing skips (rule 5) or fails, as it says: nothing is a pass for lack of one. A relative path among them is relative to the working directory, which is that of whoever ran `ctxc test` (rule 12).
    - A `#test_main` fn (rule 11) has every argument after PATH in its `args`, the `--` too. `test::own_args{ args }` is those before the first `--`, and `test::pass_args{ &t, args }` hands the tests those after it: until it is called, they have none.
    - The environment is not a second way the runner gives: it reaches a test as it reaches any program, through a `Proc`, with `proc::env{ &proc, name }` (§17, `proc`), and a test's process has the environment `ctxc test` was run with. An argument is in the command, where a log shows it and a typing mistake is seen; a variable suits what a machine sets once for every run.
14. Not supplied, each for its reason:
    - **A temporary directory.** A test that writes files takes an `Fs`, and makes and removes its own directory. A runner's would have to be removed as a tree when a test that crashed left files in it, and std's `fs` removes one empty directory at a time on purpose (§17, `fs`).
    - **A leak check.** std's one allocator is the arena (§17, `arena`), which frees everything at once, so there is nothing for a counting allocator to wrap. A program with a heap of its own checks it as any value: `@expect(&t, heap.live == 0)`.
    - **Tests over a table of cases,** one fn that the runner calls once for each row. A test loops over its table, and an `@expect` in the loop names the case in its condition's values.

15. **Results as JSON.** `ctxc test PATH --json`, `--json` being one of the runner's options (or before PATH, as for `ctxc run`), writes the results as JSON on standard output, in place of rule 9's lines: an object on a line for each test, in the tests' order, passed ones too, and one for the run. The build's diagnostics are JSON as well, on standard error (§21, rules 9 to 11).

    ```text
    {"type":"test","name":"cfg_tests::reads","file":"cfg/cfg_test.ctx","line":4,"outcome":"fail","checks":2,"failures":[{"file":"cfg/cfg_test.ctx","line":9,"message":"text.len == 42: 17 == 42"}],"output":[]}
    {"type":"test","name":"cfg_tests::finds_the_game","file":"cfg/cfg_test.ctx","line":14,"outcome":"skip","checks":0,"reason":"no game install"}
    {"type":"tests","run":2,"passed":0,"failed":1,"skipped":1,"not_selected":0,"checks":2}
    ```

    - **A test's record** has `type`, `"test"`; `name`, `file` and `line`, the test fn's; `outcome`, `"pass"`, `"fail"` or `"skip"`; and `checks`, how many it reported (rule 9). A skipped one has `reason`, what its line says after its name. A failed one has `failures`, an array with an object for each of its failure lines, `file`, `line` and `message`, the line's text after `: fail: NAME: `, and so `panic: index 4 out of bounds for length 2`, `timed out after 60 s` or `no check ran: ...` for a failure that isn't a check's; and `output`, an array of the other lines it wrote, as strings, in order.
    - **A failure's call path** is in its object, where the text form has lines under the failure's: `path` for a panic, the whole path from the function the panic is in, and `called_from` for a check, the calls that led to its function; neither where there are no such lines. Each is an array, innermost first, of objects with `kind`: `"call"`, with `function`, `file`, `line` and `column`, the last two 0 where the position isn't known; `"start"`, the same for where a task was started; `"c_code"`, C code that called a callback; and `"omitted"`, with `count`, for the middle of a long path. The lines aren't in `output`.

      ```text
      "failures":[{"file":"t.ctx","line":3,"message":"a == b: 3 == 2","called_from":[{"kind":"call","function":"helpers::all_twos","file":"t.ctx","line":7,"column":27},{"kind":"call","function":"in_helpers","file":"t.ctx","line":19,"column":22}]}]
      ```
    - **The run's record** has `type`, `"tests"`, and `run`, `passed`, `failed`, `skipped`, `not_selected` and `checks`, the numbers of rule 9's summary. When no test ran (rule 10) they are 0 and `reason` says why, as the line does.
    - **With `--list`,** each test that is selected has a record with `type`, `name`, `file` and `line`, and no outcome.
    - **A check's two sides are in `message`,** not in fields of their own: `text.len == 42: 17 == 42` is the condition as written and then the values, each written as the language writes it, or as its derived text (§13, Checks, rule 3), into the one line, and either may hold the `: ` or the operator that would separate them. A test that needs a value read by a machine compares it in a condition of its own.
    - The exit codes are rule 10's.

## 21. Checking and diagnostics

```text
$ ctxc check tools/viewer
tools/viewer/main.ctx:14:17: error: literal 300 does not fit in u8
lib/formats/gff.ctx:212:9: error: unknown name `read_feild`
check: 2 errors; not checked until the program has no other error: the order of a call's fields, what tasks borrow, consts computed by running code
```

1. `ctxc check PATH` checks the program at PATH and reports its errors, and builds nothing: the front end runs, and neither the C backend nor a C compiler. PATH is what `ctxc run` takes (§19, rule 10): a `.ctx` file, or a directory with or without a `build.ctx`. The exit code is 0 for a program without errors, 1 for one with an error or one that can't be read, and 2 for a command that isn't `ctxc check PATH`.
2. **A diagnostic** is a line on standard error, `PATH:LINE:COL: error: MESSAGE`, the same from every command: PATH as the file was named to the compiler, which for a directory is from the working directory; LINE and COL from 1, COL counted in characters. An error about the whole program, as a missing `main`, is at `1:1` of its first file. Some have notes under them (rule 8), or the other places of the same error (rule 7), and `--json` writes the same as JSON (rule 9).
3. **With a build program,** it is checked first, as a program of its own, so that `--fix` fixes its files too; then it is compiled and run, as `ctxc run` does it, since only running it says which executables there are and of which files (§19): this is the one thing `check` builds, and it is built again only when build.ctx or a file it is made of changes. Then **every** executable it describes is checked, where `run` and `exe` stop at the first that has an error: each with the files generated for it, which are written to the build directory as for `run` so that an error in one names a file to open (§19, rule 13), and with the unchecked operations denied where its build program denies them (§13). An error in a file that several executables share is reported once. An error in the build program itself is all that is reported: nothing says what the executables are, and it isn't run. Without a `build.ctx`, `check` writes no file and makes no directory.
4. **As `run` and as `test` build it.** `check` reports what `ctxc run` and `ctxc test` (§20) would each report, in one pass: a `#test` fn is checked in every build, and for `check` so is what only a test build has, the `#test_main` fn as the entry point and the writing of the error a test returns. A program with `#test` fns and no `main` is a program to test, and has no error for that; one with neither has `no `fn main` entry point`.
5. **Every error.** The compiler doesn't stop at an error, in any command. A file that doesn't parse is parsed on from its next statement or declaration, and the other files are checked with what it declares; every declaration is checked, and every function's body, to its end. `run`, `exe` and `test` show the first 100 different ones (rule 7), each with all its places, and then say so, `ctxc: more than 100 errors: these are the first 100, and `ctxc check` reports every one`; `check` shows every one. The errors come in the order the compiler finds them: syntax errors first, file by file, then declarations, then bodies, then what is checked over whole functions. What is held back, so that one mistake isn't reported several times over or as something it is not:
    - **What follows from another error** isn't reported: an expression whose type couldn't be found is used without further errors, the same error at the same place is reported once, and rule 7's causes have one error each.
    - **In a body that has an error,** what is checked along its paths is left out: a local read before it is assigned or assigned twice (§11, Initialization), an address that escapes (§14), and a call's places that overlap (§3.1). They are reported once the body's other errors are gone.
    - **Three checks wait for a program without errors,** because they read every function the program reaches: the order of a call's fields and the places a call may be given together (§3, §3.1), what a task borrows (§15, Tasks), and the consts and literals computed by running code (§14). An error from one of the first two still holds back the last.
6. **The last line** of `check` counts what it reported, on standard error: `check: no errors`, or `check: N errors`, or, where one of them has several places (rule 7), `check: N errors in M places`, followed, if any of rule 5's three checks didn't run, by which: `; not checked until the program has no other error: the order of a call's fields, what tasks borrow, consts computed by running code`. So a program can take three runs of `check` to be shown clean, and the line says when another is due. If some of the errors have a fix that `--fix` applies (rule 13), the line ends with how many: ``; 2 of them have a fix that `ctxc check --fix` applies``.
7. **One cause, one error.** Where one mistake would be reported at every place it shows, the error is at the cause, or at the first place with a count:
    - **One message at several places** is one error, at the first of them, with the others on a line under it, indented by two spaces: `  and at 3 more places: a.ctx:17:58; b.ctx:2:16, 3:43`. Every place is there, in the order the errors come, with a file named once before those in it that follow each other. Two mistakes can have one message, so each place is worth a look. An error with notes (rule 8) stands alone, since its notes are about its own place. With `--json` each place has its own object (rule 9).
    - **A namespace no file declares.** A name before a `::` that nothing declares, `mini` in `mini::start{}`, is one error at its first use, however many uses there are: ``unknown type or namespace `mini`, used here and at 5 more places``. The usual cause is a build.ctx that doesn't add a library's directory, so the driver looks for a file that declares `namespace mini` at its top and isn't one of the program's, and the error goes on: ``: `lib/mini/mini.ctx` declares `namespace mini`, and isn't one of this executable's files: add its directory in build.ctx, with `build::add_sources{ &b, exe, dir = "../lib/mini" }` ``, `dir` being from build.ctx's directory (§19, rule 8). It looks under build.ctx's directory and under the directory that each of the executable's directories is in, in at most 2000 directories, none of them named with a `.` first, and names the first file it finds. For a directory without a build.ctx it looks below the directory, and for a program of one file beside it, and says that the file isn't part of such a program. A name alone, `Queue`, is reported at each use: each may be a different slip.
    - **A merge conflict.** A line that starts with `<<<<<<<`, with its `=======` and `>>>>>>>` lines after it, is one error at that line, ``unresolved merge conflict, to the `>>>>>>>` at line 6: keep one side and delete the marker lines (the first side was checked, and the rest skipped)``: the first side is read as the file's text, so the rest of the file is still checked, and the lines from the `=======` (or the `|||||||` of a merge that shows the common ancestor) to the `>>>>>>>` aren't read. Any other line that starts with seven of `<`, `=`, `>` or `|` and then a space or the line's end is ``a merge conflict's marker was left here: delete the line``, and is skipped. No program has such a line.
    - **Syntax that hides what follows.** A block comment that doesn't end is one error, without one for each `}` it hid. A `(` or `[` that isn't closed before its block's `}` is one error, and the `}` still closes the block. Fields a line each without commas, of a struct or of a function's context, are one error for each missing comma, ``expected ',' before the next field, `y` ``, and stay fields. A body with a syntax error isn't also reported as not returning on every path, nor a program whose file has one as having no `main`. A type argument that didn't parse, as the `3` of `f(3)`, isn't also counted against how many `f` takes.
    - **`&p` where `p` is the pointer wanted:** ``take{ &heap }`` for a `mut heap: Heap`, with `heap` a `*mut Heap`, is ``` `heap` is a *mut Heap already, which is what `mut heap` takes: pass it as it is, without the `&` ```, in place of two errors, that `heap` isn't a mutable place and that a pointer to a pointer isn't a pointer.
    - **A form of another language** is one error that says what to write in ctxlang, and the rest is checked as if that were written, so none follows from it:

      | Written | Is | Error |
      |---|---|---|
      | `f(a, b)`, `f()` | a call | ``a call names its fields, in braces: write `add{ a = 1, b = 2 }` ``, with f's fields in their order, `&` before an argument whose field is `mut` |
      | `Point(1, 2)` | a struct's literal | the same, ``a struct's literal names its fields, in braces: ...`` |
      | `println("hi")`, `print`, `puts`, `printf`, where no function has the name | printing | ``there is no `println`: write `io::println{ &io, s = utf8::from_literal{ "hi" } }`, with `mut io: Io` among the function's fields`` |
      | `x.f(...)` | a method call | ``there are no methods in ctxlang: call a function with `x` as one of its fields, ...``; `s.len()` is ``` `len` is a field, not a method: write `s.len`, without `()` ``` |
      | `!b`, `a && b`, `a \|\| b` | `not b`, `a and b`, `a or b` | ``` `&&` is the word `and` in ctxlang: write `a and b` ```; `&&` and `\|\|` bind as `and` and `or` do |
      | `x += n` and every binary operator's, `x++`, `x--` | `x = x + n`, `x = x + 1` | ``there is no `+=` in ctxlang: write `x = x + n` `` |
      | `x as T`, `(T)x` for a primitive type T | `@as(T, x)` | ``a conversion is the builtin `@as` in ctxlang: write `@as(T, x)`, not `x as T` `` |
      | `c ? a : b` | `if c { a } else { b }` | ``there is no `? :` in ctxlang, since `if` has a value: ...`` |
      | `p->x`, `*p` | `p.x`, `p.*` | ``a field through a pointer is `p.x` in ctxlang, as on a value: ...`` |
      | `fn f(a: i32)`, `fn f()` | `fn f { a: i32 }`, `fn f {}` | ``a function's fields are in braces in ctxlang: write `fn f { a: i32 }` ``; a generic error set, `fn f(E: error)`, named in upper case, is still one |
      | `fn f -> T` | `fn f {} -> T` | ``a function without fields still has its braces in ctxlang: ...`` |
      | `enum K { a, b }` | `enum K: u8 { a, b }` or `union K { a, b }` | ``an enum is an integer type, and names which: ...``, checked on as a `u8` |
      | `var x = 0`, `loop { }` | `let mut x = 0`, `while true { }` | ``a local that changes is `let mut` in ctxlang: ...`` |
      | `io` as a value in a function without that field, where `Io` is a capability | the field | ``` `io` is a namespace here: the capability is a field, so add `mut io: Io` to `hello`'s fields, and pass it in, `hello{ &io }` ``` |
      | `P{ x: 1 }`, `f{ a: 1 }` | `P{ x = 1 }` | ``a field is given with `=` in ctxlang: write `x = 1`, not `x: 1` `` |
      | `K.a`, `io.println` | `K::a`, `io::println` | ``a variant is reached with `::` in ctxlang: write `K::a` ``; for a namespace's member, the same, and where a local has the namespace's name and lacks the field, the error says the local is one |
      | `"a" + b` | the parts written into a `utf8::Builder` | ``text doesn't join with `+` in ctxlang: write the parts into a `utf8::Builder`, `try utf8::push_fmt{ &b, text = @fmt("{}{}", a, b) }` ``, for a `[]u8`, a string literal or a `utf8::String` |
      | `string`, `str`, `String`, `int`, `uint`, `long`, `short`, `char`, `byte`, `float`, `double`, `boolean`, `size_t`, `void` as a type | ctxlang's type | ``there is no `int` in ctxlang: write `i32`, or another of ...`` |
      | `v{ f, .. }` in a pattern | `v{ f }` | ``` `..` isn't ctxlang in a pattern: a pattern binds only the fields it names, so leave it out ```, since it binds any of them (§8, Match, rule 4) |
      | `let` or `var` where declarations go | a local of `main`, or a `const` | ``there is no state at top level in ctxlang: ...``, each one |

      `f(a, b)` with names alone parses as generic arguments (§9, rule 2); for a function without generic parameters it is the same error as `f(1, 2)`.

8. **Notes.** An error about two places has the other one as a **note**: a place and a message, under the error, indented by two spaces, in the order given here.

    ```text
    lib/a.ctx:4:5: error: returned value holds the address of local `v`
      lib/a.ctx:3:5: note: `v` is declared here
    ```

    - **An address that escapes** (§14): where the local is declared, ``` `v` is declared here ``` (for a context field, ``` `v` is a context field, declared here ```; for an array literal's hidden array, `the array literal is here`), and for a store into a local or a caller's place that outlives it, where that one is declared, after it. So have a bound function stored in a local that outlives a place it holds (§6), and a branch's value that holds the address of one of the branch's locals.
    - **A call's places that overlap** (§3.1): where the call is given each of the two, ``` `e.list` is given here, for `xs` ```, or for one a bound function holds, ``` `f`, which holds `e.list`, is given here, for `f` ```. Where the callee has a body and the error says what it does with each place, the notes are at those two accesses in the callee instead: ``` `f` changes `e.list.len` here, through `xs` ```, with ``(the access is in `push`)`` after it if the access is in a function that one calls.
    - **The order of a call's fields** (§3, rule 10): where each of the two fields reads or changes the place, ``` `n` reads `s.n` here ``` and ``` `z` changes `s.n` here ```, in the order the message names them.
    - **A place inside a `match &p`'s arms that overlaps `p`** (§8, Match): `the match's scrutinee is here`.
    - **A name declared twice** in one scope: ``` the earlier `x` is declared here ```; and **an integer pattern that an earlier one covers** (§8, Match on integers): `the earlier pattern is here`.
9. **`--json`** on `check`, `run`, `exe` and `test`, before PATH or after it but before any `--`, writes the diagnostics as JSON instead: one object on a line of standard error for each, with what the text form has, and a summary after them.

    ```text
    {"type":"diagnostic","severity":"error","file":"lib/a.ctx","line":4,"column":5,"end_line":4,"end_column":14,"message":"returned value holds the address of local `v`","notes":[{"file":"lib/a.ctx","line":3,"column":5,"end_line":3,"end_column":19,"message":"`v` is declared here"}],"fixes":[]}
    {"type":"summary","errors":1,"more":false,"waiting":["order","tasks","consts"]}
    ```

    - **A diagnostic** has `type`, `"diagnostic"`; `severity`, `"error"`, the one there is; `file`, `line` and `column`, the text form's PATH, LINE and COL; `end_line` and `end_column`, where what it is about ends, the place after its last character, so that the two are equal to `line` and `column` for an error at a point; `message`; `notes`, an array, empty for most, of objects with `file`, `line`, `column`, `end_line`, `end_column` and `message`; and `fixes`, an array, empty for most, of what to write (rule 12).
    - **The summary** has `type`, `"summary"`; `errors`, how many diagnostics came before it, one for each place; `more`, whether there were more different errors than the 100 that `run`, `exe` and `test` show (rule 5); and `waiting`, which of rule 5's three checks didn't run, as `"order"`, `"tasks"` and `"consts"`. `check`'s last line (rule 6) isn't written: the summary has what it says.
    - **The fields keep their names and meanings,** and a later version may add others: a reader takes the fields it knows. There is no code for each kind of error: the message is the one name a kind has, the tests compare it whole (tests/README.md), and a number beside it would be a second name to keep true at each of the checker's five hundred errors.
    - **The strings** are JSON's: `"`, `\` and the characters below U+0020 are escaped, and a byte that is not UTF-8, as a file's name may have, is written as `\ufffd`. Everything else is as the text form has it.
    - **Standard error, not standard output,** in both forms: the diagnostics are in one place whichever form they have, and standard output stays the program's under `run` and the tests' results under `test`.
10. **What is not a record.** A line of standard error that doesn't start with `{` is the driver's own failure, as text: a file it can't read, a directory without `.ctx` files, a build program that fails, the C compiler's output. No summary follows one: a run that ends without a summary failed for a reason its lines give. An error of the driver's that is at a place in build.ctx (§19, rule 12) is a diagnostic like any other.
11. **Under `run --json`,** a compile error and the program's own output are told apart by the summary: the compiler writes its diagnostics and the summary, and only if `errors` is 0 starts the program, whose standard error is everything after that line; a panic is the program's, lines of text there, its own and its call path's (§15, Call paths, rule 10), not a diagnostic. With errors the exit code is 1 and nothing after the summary. `test --json` is the same, with the tests' results on standard output (§20, rule 15).
12. **Fixes.** An error whose message says what to write carries that as a **fix**: edits, each a place in a file and the text that goes there, with a message that says what they do. In JSON they are the diagnostic's `fixes`; the text form has no line for them, since the message says the same, and `check`'s last line counts those that `--fix` would apply.

    ```text
    "fixes":[{"safe":true,"message":"discard the result","edits":[{"file":"a.ctx","line":6,"column":5,"end_line":6,"end_column":5,"text":"_ = "}]}]
    ```

    - **An edit** has `file`, `line`, `column`, `end_line` and `end_column`, as a diagnostic's, and `text`: what is from the start up to the end becomes `text`. Start and end equal is an insertion there, and an empty `text` a deletion. The edits of one fix go together, none without the others, and their places are in the file as it was checked.
    - **A fix is safe** (`"safe":true`) if it is what the message says to write and writing it decides nothing that the message leaves open. These are: a pun that names no field, where one field can be meant (`m = &movie`); `_ = ` before a call's result or an `iferr`'s value that is unused; `@as(T, X)` for a const computed by running code where another integer type is wanted; `..` at the end of a call that lacks fields which locals of those names and types supply (§3, rule 7), and of a literal that lacks only fields with defaults (§7); the element of a pointer, `(q + i).*` (§12, Pointers); `@clamp`'s two literal bounds the other way round; no braces after an enum value, a variant without a payload or an error without one; the variant alone after `is`; `&` before the optional of an `if let &x`; `.*` after the pointer a `match` goes through; no `&` before a pointer that is what a `mut` field takes (rule 7); a `,` between fields written without one (rule 7); `{} ` for a function without its context; no braces after a capability without fields; for a `for`, `0..n` for a number or for `range(n)`, `lo..hi` for `range(lo, hi)`, `lo..hi + 1` for `lo..=hi`, and no `&` before a range's name; the `use` of std's names a file writes alone without one (§10, std's namespace, rule 4), all of the file's in one edit, unless a namespace the file declares into has the name too; the call of the one `#comptime` fn of a `strlit` field that makes a literal the type expected of it, `utf8::from_literal{ "hi" }`, or of an `intlit` or `floatlit` field for a number literal, as the shortest path that names it there, with the file's `use` of std's namespace added where that is how it is named (§11, Literals, rule 6); `NAME = ` before an argument without its name, for a fn of one field that isn't `#comptime` (§3, rule 11); the escape, `\u{202E}`, of a character in a literal that can't be seen (§11, Literals, rule 10); for an `@fmt` with a sink first, the old form, the call of the one fn that takes the sink's type and a writer, `utf8::push_fmt{ &b, text = @fmt(...) }`, with `_ = ` dropped where the fn returns nothing (§13, Formatting, rule 8); the one field the language writes of a hole's struct, `name.bytes` (§13, Formatting, rule 7); and each form of another language of rule 7 but a call or a literal with parentheses and an enum without its type: `not`, `and`, `or`, `x = x + n` (with parentheses around an operand that has an operator), `x = x + 1`, `@as(T, x)`, the `if`, `.`, `.*`, braces for a function's fields, `let mut`, `while true`, `s.len`, `x = 1` for `x: 1`, `::` for `.`, no `..` in a pattern, and `u8`, `f64`, `bool` and `usize` for `byte`, `double`, `boolean` and `size_t`.
    - **A suggestion** (`"safe":false`) is one of several ways to go on, each a fix of its own in `fixes`, or a guess: the two places for the parentheses of a handler beside a comparison (§11, Expressions, rule 7); each field a pun could name, where there are several; either operand converted to the other's type, for operands of two types; `for x at i` for `for i, x`, which takes the first name for the index; another name for a keyword used as one, which every use needs too; the braces of a call or a literal written with parentheses, which take the arguments for the fields in their order; the call of each `#comptime` fn that makes a literal the type expected of it, where several do; each writer piece of a fn whose context is a put and a hole's type, `geo::write_point{ p, _ }` (§13, Formatting, rule 7); for an enum without its type, `: u8` or a union; and for `string`, `str`, `String`, `int`, `uint`, `long`, `short`, `char` and `float`, the ctxlang type of the size most like it. A person or a model picks; `--fix` applies none.
    - Most errors have neither: what would mend them isn't known from the error. `"fixes":[]`.
13. **`ctxc check --fix PATH`** applies the safe fixes to the files and checks again, until a check finds none to apply, or ten checks are done; then it reports what the last check found, as `check` does, and exits with 0 only if that is nothing.
    - **Each fix is said** on standard error as it is made: `PATH:LINE:COL: fixed: MESSAGE` at its first edit, then the lines it changes, as they were after `- ` and as they are after `+ `. With `--json` it is a record, `{"type":"fix","applied":true,"message":"...","edits":[...]}`, the edits as in rule 12.
    - **Only the program's own files are written:** those of its directories. A fix in one of std's files, or in a file its build program generates (§19, rule 13), which the next build writes again, is not made, and is said after the last check: `PATH:LINE:COL: not fixed: MESSAGE: the file is std's or one the build program generates, not the program's own` (`"applied":false`, with `reason`). So is no fix in a build program's own files: its errors stop `check` before the executables are looked at (rule 3).
    - **Edits that meet aren't made together.** A fix is applied whole or not at all, and not if one of its edits overlaps one already taken from the same check, or inserts where that one inserts: it waits for the next check, which reads the file as the first left it. That is why `--fix` checks more than once.
    - **Nothing else in a file changes.** Every byte outside the edits stays: the line ends as they are, CRLF or LF, a missing line end at the file's end, tabs. A line break in an edit's text is written as the file's first one is. A file is written once for each check, through a file beside it that is renamed into place.
    - **A file that isn't what was checked isn't written:** if its size, or the bytes an edit replaces, are no longer what the compiler read, `PATH: changed since it was checked: not fixed`.
    - **Text spelled in escapes is written as itself.** In the program's own files, `--fix` also writes each run of `\xNN` escapes in a quoted literal that spells, in UTF-8, a character past ASCII that can be seen (§11, Literals, rules 8 and 10) as that character: `"na\xc3\xafve"` becomes `"naïve"`, and the literal's bytes stay the same. Under `--fix` each such literal is an error, `this literal spells characters past ASCII in `\xNN` escapes, and a literal holds UTF-8: write the characters`, with the characters as its fix, so it is said and made as any fix is; `check` without `--fix` reports none, since a literal may spell any bytes it likes. A run that spells invalid UTF-8, or a character that can't be seen, stays as it is.
    - **`--fix --dry-run`** says the fixes of one check as `would fix`, with the same lines (`"applied":false`, `"reason":"a dry run"`), writes nothing, and reports that check's errors. `--dry-run` without `--fix` is a wrong command.
14. **`ctxc check --os SYSTEM PATH`** checks the program for another system than the one ctxc runs on: `windows`, `macos` or `linux`. std has that system's layer (§17, rule 1), so `target::OS` and what only its layer declares are that system's, and `build::os` gives it to the build program (§19, rule 4), which is still built and run for the system ctxc runs on, as are the paths compared as that system compares them. Nothing is built for SYSTEM, so neither its C compiler nor its libraries are needed: a program for three systems is checked for each from any one. Without `--os` the system is the one ctxc runs on. A name after `--os` that isn't one of the three, or none, is said, with exit code 2.
