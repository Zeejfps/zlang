# ctxlang quick reference

What most changes to a ctxlang program need. Write, run `ctxc check DIR`, and do what its errors say: they name the
fix, and `ctxc check --fix DIR` makes many of them. Open a page below only when your change is about it. (In this repository ctxc is `kotor/tools/ctxc`.)

| Read | For |
|---|---|
| [calls](quickref/calls.md) | passing a function with some arguments filled in, two arguments that touch one place |
| [types](quickref/types.md) | number conversions, overflow, rounding, equality and hashing, pointers |
| [control](quickref/control.md) | loops, `match`, errors in full; tables of functions |
| [memory](quickref/memory.md) | another allocator or one of your own, freeing all at once, finding memory used after it is gone |
| [text](quickref/text.md) | format specs, builders, Unicode text, literals |
| [modules](quickref/modules.md) | a folder with an `api.ctx` |
| [build](quickref/build.md) | build programs, `ctxc check` in full, optimizing, call paths of panics |
| [tests](quickref/tests.md) | writing `#test` functions |
| [tasks](quickref/tasks.md) | threads, what a task may be given, shared values, atomics |
| [capabilities](quickref/capabilities.md) | effects, C functions and libraries |
| [watch](quickref/watch.md) | being told of what changes in a folder |
| [pty](quickref/pty.md) | running a program on a terminal, as a shell's window does |
| [mistakes](quickref/mistakes.md) | what is written in other languages, and what to write here |
| [spec.md](spec.md) | the exact rule: search it, don't read it whole |

## A program

```ctx
use std::{Args, Fs, Io, Mem, alloc, fs, heap, io, list, map, utf8}    // the std names this file uses, no others

namespace words {
    error too_long{ line: usize, len: usize }                  // an error may have fields

    struct Options { longest: usize = 40, skip: []u8 = "#" }   // fields may have defaults
    union Token { word{ text: []u8 }, number{ value: u64 }, end }   // one of these at a time
    enum Order: u8 { by_name, by_count }                       // with its integer type
    struct Count { word: []u8, n: u32 }

    // A function's input is named fields, read-only unless `mut`. `!T` is a T or an error.
    fn next { text: []u8, mut at: usize, line: usize, options: Options } -> !Token {
        while at < text.len and text[at] == ' ' { at = at + 1 }
        if at == text.len { return Token::end }
        let start = at
        while at < text.len and text[at] != ' ' { at = at + 1 }
        let word = text[start..at]
        if word.len > options.longest { return too_long{ line, len = word.len } }
        let value = utf8::parse_u64{ s = utf8::of{ chars = word } } ifnull { return Token::word{ text = word } }
        return Token::number{ value }
    }

    // It allocates, so its caller gives it an allocator: a function, and its state of any type S.
    fn count(S) { realloc: alloc::Fn(S), mut heap: S, text: []u8, options: Options } -> ![]mut Count {
        let mut seen = map::make([]u8, usize){ realloc, &heap }
        defer map::free{ m = &seen }                           // runs when the block ends
        let mut counts = list::new(Count){ realloc, &heap }
        let mut at: usize = 0
        while true {
            match try next{ text, &at, line = 1, options } {   // `try` passes an error up
                word{ text } => {                              // binds the variant's field
                    let i = map::get{ m = seen, key = text } ifnull {
                        try map::put{ m = &seen, key = text, value = counts.len }
                        try list::push{ list = &counts, item = Count{ word = text, n = 0 } }
                        counts.len - 1                         // a block's last expression is its value
                    }
                    let place = list::at{ list = counts, i }   // a pointer to the item
                    place.n = place.n + 1
                }
                number{} => {}
                end => return try list::take{ list = &counts }
            }
        }
    }
}

fn main { mut io: Io, mut fs: Fs, mut mem: Mem, args: Args } -> i32 {   // what a program may touch comes in here
    if args.len != 1 { io::eprintln_fmt{ &io, text = @fmt("usage: words FILE") }; return 2 }
    let mut heap = heap::new{ &mem }                           // only main picks the allocator
    let text = fs::read_all{ &fs, &heap, realloc = heap::alloc, path = args[0] } iferr {
        io::eprintln_fmt{ &io, text = @fmt("cannot read {}", args[0]) }
        return 1
    }
    let counts = words::count{ realloc = heap::alloc, &heap, text, options = words::Options{ longest = 20, .. } } iferr err{ error } {
        match error {
            words::too_long{ line, len } => io::eprintln_fmt{ &io, text = @fmt("line {}: {} letters", line, len) }
            else => io::eprintln_fmt{ &io, text = @fmt("{}", error) }
        }
        return 1
    }
    for c at i in counts { io::println_fmt{ &io, text = @fmt("{:>3} {:<12} {}", i + 1, c.word, c.n) } }
    return 0
}
```

## Rules

- **Calls name every field:** `next{ text, &at, line = 1 }`. `x` is short for `x = x`, `&x` for `x = &x`, and `w.heap` for
  `heap = w.heap`. If the names differ, write both: `m = &seen`. A `mut` field takes `&place`, and the local is a
  `let mut`. A last `..` takes the fields left out from locals of the same names.
- **Struct literals name every field,** `Options{ longest = 20, .. }`: `..` takes the rest from their defaults, and is needed
  for that. Give a field you add a default, or change every literal.
- **No methods, globals, `+=`, `++`, `? :`, `&&`, `||` or `!x`.** Write `list::push{ list = &xs, item }`, pass state down from
  `main`, `x = x + 1`, `if a { b } else { c }`, `and`, `or`, `not x`.
- **Every file has its own `use` lines** for std, at the top. A missing one and an unused one are errors, and `--fix` writes
  both. The program's own names need none: `words::count` works in every file.
- **Only `main` names an allocator.** What allocates takes `realloc: alloc::Fn(S), mut heap: S` and passes `realloc, &heap` on. A
  struct that holds a list or a map is generic too, `struct Script(S) { names: list::List([]u8, S) }`, and so are the
  functions that take one: `fn show(S) { script: Script(S) }`. No signature says `heap::Heap`.
- **Generics:** `fn first(T) { xs: []T } -> ?T`. A call finds `T` by itself, or says it: `first(u8){ xs }`.
- **Results are used,** or dropped with `_ = f{}`.
- **Numbers don't mix:** `@as(u32, n)` converts and panics if the value doesn't fit, `@trunc(u8, n)` keeps the low bits.
  Comparing two integer types, and indexing with any, needs no conversion. `+ - *` panic on overflow; `+% -% *%`
  wrap, for hashes.
- **Pointers:** `p.x` is a field, `p.*` the whole value. `*T` is never null; `?*T` may be.
- **`data: []mut u8` lets a function write the elements.** `mut data: []mut u8` is for replacing the slice itself.
- **Text is `[]u8`.** A literal is one: `let s: []u8 = "hi"`. `==` compares contents. Print with `@fmt`, as above: `{}` takes numbers, bools,
  text and errors, `{:?}` anything.
- **A local's address must not outlive its function.** `return` of one is an error; storing one isn't checked. Allocate
  what lives on. `ctxc test --check-memory PATH` stops where memory is used after it is gone ([memory](quickref/memory.md)).
- **A task gets copies:** give it values, `[]u8` and handles (`sync::Guarded(T)`), never a pointer, a `[]mut` or a `mut`
  field ([tasks](quickref/tasks.md)).
- Keywords can't be names: `kind`, not `type`; `found`, not `match`.
- A folder with an `api.ctx` shows the rest of the program only what that file declares. A function you add or change
  there changes in both places, and its errors are written out: `-> error(bad_magic)!Gff`.

## Control flow

<!-- context:
enum Kind: u8 { byte, char, word }
union Value { int{ v: i64 }, text{ s: []u8 }, none }
error bad{ at: usize }
error empty
fn parse { s: []u8 } -> !i64 { if s.len == 0 { return empty }
    if s[0] == '-' { return bad{ at = 0 } }
    return 1 }
fn find { s: []u8 } -> ?i64 { return if s.len > 0 { 1 } else { null } }
fn use_it { v: i64 } {}
fn sample { n: usize, xs: []mut i64, value: Value, kind: Kind, s: []u8 } -> !?i64 {
    ...
    let total: i64 = v + a + b + c
    return total + d
}
fn main {} {}
-->
```ctx
for i in 0..n { use_it{ v = xs[i] } }                    // 0 to n - 1
for x in xs { use_it{ v = x } }                          // for &x in xs: a place to change
for x at i in xs { xs[i] = x + 1 }                       // with the index
match value { int{ v } => { use_it{ v } } text{} => {} none => {} }     // every variant, or `else`
let name = match kind { byte => "byte", char | word => "other" }
match n { 0 => {} 1..=9 => {} else => {} }
if value is int{ v } { use_it{ v } }
let int{ v } = value else { return null }                // or leave
let a = find{ s } ifnull 0                               // ?T: a value or null
let b = find{ s } ifnull { return null }
let c = parse{ s } iferr { return null }                 // !T: a value or an error
let d = parse{ s } iferr err{ error } {                  // `err{ error }` binds it as `error`
    return match error { bad{ at } => @as(i64, at), empty => 0 }
}
_ = parse{ s } iferr {}                                  // drop both
if (find{ s } ifnull 0) > 3 or name.len > 4 { return null }   // in a condition, in parentheses
```

## std

The source is [std/](../std), one file a namespace; programs to imitate are in [examples/](../examples).
This is inside a function `f(S)` that was given `realloc` and `heap`.

<!-- context:
use std::{Fs, Io, Mem, alloc, arena, fs, io, list, map, math, mem, slice, utf8}
struct P { x: i32, y: i32 }
fn sample(S) { mut io: Io, mut fs: Fs, mut mem: Mem, realloc: alloc::Fn(S), mut heap: S, s: []u8, n: usize, path: []u8, f: f64, p: P } -> !?i64 {
    ...
    _ = last.len + whole.len + @as(usize, one)
    _ = number + down
    return null
}
fn main {} {}
-->
```ctx
let mut words = list::new([]u8){ realloc, &heap }       // list::List([]u8, S)
try list::push{ list = &words, item = s }                             // it fails only for want of memory
for word in list::items{ list = words } { _ = word }                  // words.len is the count
let last = list::pop{ list = &words } ifnull { "" }
let all = try list::take{ list = &words }                             // []mut []u8, the list's memory

let mut ids = map::make([]u8, u32){ realloc, &heap }    // map::Map([]u8, u32, S)
try map::put{ m = &ids, key = "one", value = 1 }                      // also map::has, remove, len
let one = map::get{ m = ids, key = "one" } ifnull 0
let mut cursor: usize = 0
while true { let e = map::next{ m = ids, &cursor } ifnull { break }; _ = e.key.len + e.value }

let bytes = try alloc::make(u8, S){ realloc, &heap, count = 64 }      // zeroed
_ = try alloc::resize{ realloc, &heap, mem = bytes, count = 0 }                // frees it
let node = try alloc::new(P, S){ realloc, &heap, value = p }          // *mut P
alloc::free{ realloc, &heap, p = node }
let none = slice::empty(P){}                                          // []mut P
if none.len == 0 and bytes.len > 1 { slice::copy(u8){ dst = bytes[..2], src = "ab" } }

let mut b = utf8::builder{ realloc, &heap }             // text in pieces
try utf8::push_fmt{ &b, text = @fmt("{} {:>8} {:08x} {:.2} {:?}", s, n, n, f, p) }
let text: []u8 = utf8::view{ b }.bytes
let number = utf8::parse_i64{ s = utf8::of{ chars = text } } ifnull 0      // also parse_u64, parse_f64

let whole = fs::read_all{ &fs, &heap, realloc, path } iferr err{ error } {
    match error { fs::not_found => return null, else => return error }
}
_ = try fs::write_all{ &fs, path, bytes = whole }
io::write{ &io, to = io::Stream::out, bytes = text }                  // bytes as they are
let down = @as(i64, math::floor{ x = f })                             // math has libm's functions

let pages = mem::pages{ &mem, size = 1 << 20 } ifnull { return null }      // an arena: freed all at once
let mut scratch = arena::new{ buf = pages }
let mut nums = list::new(u32){ realloc = arena::alloc, heap = &scratch }
try list::push{ list = &nums, item = @as(u32, all.len) }
arena::reset{ heap = &scratch }
```

## Commands

- `ctxc check DIR` finds every compile error and builds nothing. It is done at `check: no errors`: some checks wait until
  the others pass.
- `ctxc run DIR -- ARGS` builds and runs; `ctxc exe DIR -o OUT` builds; `ctxc test DIR [NAME]` runs the `#test` functions.
- `ctxc where DIR words::count` says where a name is declared.
- An error shown with `and at N more places:` is one message at all of them. One change may mend them all, as a default for a
  new field does.
