# Printing and text

Format specs, builders, string and number literals, `#comptime` functions. Part of the [quick reference](../quickref.md); §
numbers are sections of [spec.md](../spec.md).

`io::println{ &io, s = utf8::from_literal{ "text" } }`, `io::print_i64{ &io, n }`.
`@fmt("x = {} y = {}\n", x, y)` (§13, Formatting) makes text, a `fmt::Writer`, which a sink fn
takes: `io::print_fmt{ &io, text = @fmt("x = {} y = {}\n", x, y) }` prints it,
`io::println_fmt` with a line break, and `io::eprint_fmt` and `io::eprintln_fmt` go to
standard error. Into a `utf8::Builder` (`utf8::builder{ realloc, &heap }`):
`try utf8::push_fmt{ &b, text = @fmt(...) }`, then `utf8::view{ b }`. The language writes
integers, floats, `bool`, errors and text (`strlit`, `[]u8`, `cstr`); a `utf8::String` is
`name.bytes`. Strings don't concatenate with `+`: build them so. A hole takes a spec after a
colon, `{:[<>^][0][width][.precision][x|X|b|o]}`: `{:<16}` and `{:>8}` pad a string or a number
to a width, `{:08x}` is hex with zeros, `{:.3}` a float with three digits after the point, for
every sink. Floats print plainly where short (`100.0`, not `1e+02`). `{:?}` writes any value's
derived text, `Point{ x = 1, y = 2 }`; anything else is written by a writer named at the hole,
a fn of a put and the value, written once for every sink:
`fn write_id(E: error) { put: fmt::Put(E), id: Id } -> E! { return @fmt(put, "#{}", id.n) }`,
then `@fmt("spawned {}", write_id{ id, _ })`. A sink of a program's own is any fn that takes a
`fmt::Writer(E)` and calls it with a put, `text{ put = my_put{ &log, _ } }`
([std/fmt.ctx](../../std/fmt.ctx)).

A string literal is a `[]u8`, a `strlit`, a `[N]u8` or a `cstr` (checked to hold no `\0`), as
the context expects, and nothing else; a literal is read-only, so it is no `[]mut u8` (compare
a `[]mut u8` with one after `let s: []u8 = bytes`). Any other type is a call that names it, of
a `#comptime` fn, computed while compiling, whose one field the call gives without its name:
`io::println{ &io, s = utf8::from_literal{ "hello" } }`, `net::from_literal{ "127.0.0.1:80" }`
(§11, Literals, rule 6; §18, Comptime fns). A literal where a `utf8::String` is expected is an
error whose fix is that call, which `ctxc check --fix` writes, `use` and all. A literal holds
any UTF-8 text, `"café"` (a character literal stays one ASCII byte); a character that can't be
seen or looks like a space (a bidi control, a zero-width space, U+00A0) is an error in a literal
or a comment, and `\u{202E}` writes one; `\u{20AC}` is `€`, `\xNN` any byte (§11, Literals,
rules 8, 10 and 11). A number literal is exact, whatever its size, where a `#comptime` fn's
field is an `intlit` (`n.digits`, decimal, and `n.negative`; `0xFF` is `"255"`) or a `floatlit`
(`x.digits` × 10^`x.exponent`, and `x.negative`; `19.99` is `"1999"`, -2), with one `-` at most
and nothing but a literal: `u256::from_literal{ 115792089237316195423570985008687907853269984665640564039457584007913129639935 }`.
They are the only places those two types go (§11, Literals, rules 1 and 2; §12). A multi-line
literal (GLSL) is lines that each start with `\\`, raw, joined with `\n` (§11, Literals, rule 9):

<!-- context:
fn main {} {}
-->
```ctx
const MESH_VS: cstr =
    \\#version 410 core
    \\void main() { gl_Position = vec4(0.0); }
```

A fn marked `#comptime` is computed at every call while compiling: its arguments are literals,
consts and other `#comptime` calls (a local is an error: ``units::from_ms is #comptime, so its
fields are known while compiling; `delay` is a local``), its value is a `T` even for a `!T`
fn, whose error is a compile error at the call, and it is never a value. Write a run-time
version beside it, as `utf8::from` is beside `utf8::from_literal`:

<!-- context:
use std::utf8
...
fn main {} {
    let wait = units::from_ms{ 250 }
    let hi = utf8::from_literal{ "hi" }
    _ = wait.ns + hi.bytes.len
}
-->
```ctx
namespace units {
    struct Duration { ns: usize }
    error too_long
    #comptime
    fn from_ms { ms: usize } -> !Duration {
        if ms > 60000 { return too_long }
        return Duration{ ns = ms * 1000000 }
    }
}
```

The compiler's types (`u8` ... `cstr`, `strlit`, `intlit`, `floatlit`, `error`) are reserved: no namespace, struct or
other path declaration takes their names, and no struct takes an attribute's (`struct test` is
an error; `namespace test` isn't). A fn, const or local still may (§10, Name lookup, rules 8
and 9).
