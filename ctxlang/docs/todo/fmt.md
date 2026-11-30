# `@fmt` makes text, and a sink is a function

`@fmt(&b, "{} items", n)` writes each value through a `#write` fn that the compiler finds by the
sink's type and the value's type, anywhere in the program (§13, Formatting, rules 4 and 5). The
code that calls `@fmt` never names those fns. Because the search covers the whole program, std's
code needs the last part of a rule of its own (§10, std's namespace, rule 4: std's code sees
std's writers alone), and a program's writer replaces std's through "the program's writers
first". `#comptime` (§18, Comptime fns) removed the same kind of search for literals; this proposal removes it for
`@fmt`.

`@fmt` keeps only the part that needs the compiler: it turns a format and its arguments into
text, a `fmt::Writer`. A **sink** is any ordinary fn that takes that writer and gives it
somewhere to put the bytes. Nothing is found by type, and nothing is declared with an attribute.

*Builds on `#comptime` (§18, Comptime fns), which left rule 4 with writers alone.

*Done when:*
- `#write` and the writer search are gone, and rule 4 is gone with them;
- std, ctxc, kotor, ui, serve, png and the engine write through sink fns and named writers;
- every program's output is unchanged;
- an `@fmt` passed straight to a sink fn costs no more than today's `@fmt(&b, ...)`, measured on
  ctxc's own build and KOTOR's tools.

## Why

- **Hidden calls.** `@fmt(&io, "{} at {}", id, n)` runs whichever `#write` fns match `(Io, Id)`
  and `(Io, u32)`, from anywhere in the program. A reader, or a model, has to know the search to
  know what runs.
- **A program reaches into a library's code.** A program's writer for `(Io, u32)` replaces std's
  in the program's code. A clash between a program's writer and a library's is an error inside
  the library's code, so rule 4 shields std and leaves ui and every other library exposed.
- **One writer per sink and type.**
  - std declares 42 writers in `io.ctx` and 21 in `utf8.ctx`.
  - ui, ui_rec and nwvm declare about 10 each, and a sink of a program's own needs five more
    writers just to have specs (std/fmt.ctx's header).
  - The engine's `data::Id` has three writers, one each for `Io`, `Stderr` and `Builder`.
  
  Each copy says the same "turn a `u32` into text", and differs only in where the bytes go.
- **Two jobs fused.** Turning a value into text depends only on the value. Putting bytes
  somewhere depends only on the destination. `#write` keys one fn on the pair, so the copies
  multiply and the pair has to be searched for.

## The design

### `@fmt` makes a writer

1. std declares the two types:

   ```ctx
   // std/fmt.ctx, in namespace std { namespace fmt { ... } }
   type Put(E: error) = &fn{ bytes: []u8 } -> E!          // where bytes go
   type Writer(E: error) = &fn{ put: Put(E) } -> E!        // text, waiting for a put
   ```

   E is the error set of the put the writer is given: `alloc::out_of_memory` for a Builder's, and
   the empty set for a sink that records failure itself, as `Io` does. If §8 has no way to spell
   the empty set, this proposal adds one.
2. `@fmt("format", args...)` is a `fmt::Writer(E)`: called with a put, it writes the text through
   it.
   - Its E is the expected type's, as a sink-less `@fmt`'s type is the expected type now
     (rule 1). Without an expected type it is an error, as now.
   - The format is a string literal of valid UTF-8, with holes and specs as now (rules 2 and 8).
   - The arguments are evaluated once, at the `@fmt`, and the writer holds what they hold, as a
     bind does (rule 3), so it can't outlive them.
3. `@fmt(put, "format", args...)`, with a `fmt::Put(E)` first, writes through `put` at once and is
   that call's result, an `E!`. It is the writer made and called in one step, as `@fmt(b, ...)`
   is now. A format is always a string literal and a put never is, so the first argument says
   which form a call is.
4. Calling the writer passes each piece's bytes to the put, in order, and stops at the first
   failure. The result is `ok`, or that failure, after which the put has had the pieces before
   it.

### What writes each piece

There is no search. Each piece is written in exactly one of three ways, decided by what it is:

5. **Text and the compiler's types** are written by the language:
   - the format's text, and a `strlit`, `[]u8` or `[]mut u8`, as their bytes;
   - a `cstr`, as its bytes;
   - an integer, in decimal or by its spec;
   - an `f32` or `f64`, by rule 9's float text or its precision;
   - a `bool`, as `true` or `false`;
   - an error, as its full name and payload (rule 5's last item);
   - a distinct type over one of these, as its base.
   
   A spec lays out any of these, for every sink, with nothing for the sink to declare. The digits
   come from std's `fmt` functions, which the compiler calls by path, as it calls `test::check`.
   `fmt::Int`, `fmt::Uint`, `fmt::F64`, `fmt::F32` and `fmt::Text` stop being a protocol that
   sinks implement.
6. **A writer** is called with the same put. A writer is a `fmt::Writer(E)` value: a nested
   `@fmt(...)`, or a fn bound with everything but its put, such as `data::write_id{ id, _ }`. This
   is how anything that isn't the compiler's is written, and the writer is named at the hole.
7. **Anything else** in a `{}` is an error that says what to write:
   - for a struct whose one field rule 5 writes, that field, as a safe fix: `name.bytes` for a
     `utf8::String`;
   - otherwise a writer, naming any fn in the program whose context is a put and that type. The
     compiler names such fns in the message, but never picks one.

### A sink is a function

8. A sink is an ordinary fn that takes a `fmt::Writer(E)` and calls it with a put of its own:

   ```ctx
   // std::io
   fn print_fmt { mut io: Io, text: fmt::Writer(...) } { _ = text{ put = write_out{ &io, _ } } }
   fn eprint_fmt { mut io: Io, text: fmt::Writer(...) } { _ = text{ put = write_err{ &io, _ } } }
   // std::utf8
   fn push_fmt(S) { mut b: Builder(S), text: fmt::Writer(alloc::Error) } -> alloc::Error! {
       return text{ put = push_bytes{ &b, _ } }
   }
   ```

   ```ctx
   io::print_fmt{ &io, text = @fmt("{} items in {}\n", n, path) }
   try utf8::push_fmt{ &b, text = @fmt("{}:{}: {}", line, col, msg) }
   ui::label_fmt{ &ui, text = @fmt("HP {}/{}", hp, most) }
   log::info{ &log, text = @fmt("loaded {}", path) }       // any fn of a program's own too
   ```

   - The destination is the fn named at the call. A type offers as many as it has destinations:
     `Io`'s stdout and stderr are two fns, not two types.
   - Nothing marks a sink. Any fn that takes a writer is one, so a program's logger, a test's
     capture and ui's label are written the same way as std's.

### Writers of a program's own types

9. A writer of a type is a fn whose context is the put and the value, generic over the put's
   error set:

   ```ctx
   fn write_id(E: error) { put: fmt::Put(E), id: Id } -> E! {
       return @fmt(put, "{}#{}", kind_name{ id.kind }, id.n)
   }

   io::print_fmt{ &io, text = @fmt("spawned {}\n", data::write_id{ id, _ }) }
   ```

   It is written once and serves every sink, because every sink gives a put of the same type. The
   engine's three `data::Id` writers become this one.

### What goes

10. `#write` goes (§18, Attributes, rule 4). So do:
    - the writer search, and "the program's writers first, std's after";
    - the two-writers error;
    - rule 4's last half, and with it rule 4;
    - a distinct type's "unless it has a writer of its own" (§12, Distinct types, rule 6);
    - the spec's mention of `utf8::String` among the strings a spec applies to (rule 8);
    - the five writers a sink of a program's own needed for specs.
11. Where the compiler writes a value itself (an error's payload, an entry point's or a test's
    error, an `@expect`'s sides), it writes the compiler's types by rule 5 and any other type as
    derived text (rule 10), now without looking for a writer.

## What this guarantees

- At every `{}`, what writes the value is the language (fixed rules) or a writer named at the
  hole. Wherever text goes, the sink is a fn named at the call. Nothing runs that the code doesn't
  name.
- A library's `@fmt` means the same in every program, because no declaration elsewhere can change
  what writes its pieces. std has no rule of its own.

## Alternatives considered

- **One `#sink` fn per sink type**, found through the sink's type, with `@fmt(&io, ...)` kept. The
  coupling to the type is real, but a type has one sink fn only by a rule on top of an attribute
  that could be written twice. The fn is still found, not named, and a type with two
  destinations needs two types.
- **`#write` scoped by ownership**, seen everywhere when declared next to its types and through
  `use` otherwise, with coherence errors. It keeps the search and adds rules to learn.
- **One `#format` fn per type** (Go's `String()`, Rust's `Display`), so `{}` of an `Id` calls it.
  It is shorter, but every `{}` again hides which fn runs, and it grows into traits: how does a
  `List(Id)` write its elements?
- **Varargs, with `fmt` as an ordinary fn.** Varargs alone don't make `fmt` a library fn. It would
  also need something that picks a fn by each argument's type (traits, overloading, reflection, or
  an implicit wrap into a union, which is an implicit conversion), and a way to check the format
  against the arguments' types while compiling (Zig's per-parameter `comptime`). Without the
  second, a format error waits until the program runs. Varargs would also be the one positional
  call in a language of named fields. What they would add is covered already:
  - any fn can take formatted text, a `fmt::Writer` (rule 8);
  - same-type varargs are an array literal: `math::max{ xs = [a, b, c] }`.
  
  The compiler stays special only in parsing the format and writing its own types, as it is
  special for string literals.
- **`@fmt` returning bytes or a `utf8::String`.** Bytes have to live somewhere, and ctxlang
  allocates only through what a call is given. Every `@fmt` would need a buffer
  (`@fmt(buf[..], ...)`, sized up front, failing or cut when the text is longer) or an allocator
  (`@fmt(&heap, ...)`: an allocation, an out-of-memory error and a free at every print). A writer
  holds only its arguments and the code that writes them, so its bytes go straight to their
  destination: no copy, no allocation, no length limit. A `String` is one destination among
  others, through `utf8::push_fmt` and `utf8::view`. A writer can't outlive its arguments (rule 2),
  and calling it twice writes twice; text to keep goes into a Builder.
- **Format checking as library code** (Zig's `std.fmt`, with compile-time reflection). It needs
  reflection in the language, which ctxlang keeps in build programs.
- **Derived text for `{}`.** That is a silent wrong answer (llm-first.md, rule 1): `{}` of an `Id`
  would print `data::Id{ kind = 2, n = 3 }` where its author meant `player#3`.

## Limits

- **Writers take the put as a field, not a sink.** A writer can't read back what it wrote or ask
  where it goes. A destination that needs that, such as a column count for alignment, is a sink
  fn's own state behind its put.

## What changes

- **Spec.**
  - §13, Formatting, is rewritten as rules 1 to 11, and its examples with it.
  - §10's rule 4 goes.
  - §12, Distinct types, rule 6.
  - §17's `fmt`, `io` and `utf8` tables.
  - §18, Attributes, rule 4: `write` goes.
  - §21: the new fixes.
  - Every example.
- **Compiler.**
  - `writers_of`, `writers_in`, `has_writer`, `reaches` and the `#write` checks go.
  - `@fmt` lowers to calls of std's `fmt` digit functions and the put, and to writer calls for
    writer pieces.
  - An `@fmt` passed straight to a sink fn, and `@fmt(put, ...)`, compile to direct calls where
    the callee is known, so they cost what `@fmt(&b, ...)` costs now.
- **Fixes.** `ctxc check --fix` rewrites:
  - `@fmt(&io, ...)` into `io::print_fmt{ &io, text = @fmt(...) }`, and each other sink type's
    `@fmt(&b, ...)` into its sink fn's call;
  - a `{}` of a type with a `#write` writer today into that writer as a piece;
  - a `{}` of a `String` into `name.bytes`.
  
  The change lands in the same three steps as `#comptime` and `use` did: both forms first, then
  every file moved over, then the old form removed.
- **std.**
  - `io`'s and `utf8`'s writers become `print_fmt`, `eprint_fmt` and `push_fmt` over `write_out`,
    `write_err` and `push_bytes`.
  - `utf8::Fmt(S)` becomes `fmt::Writer(alloc::Error)`, so ctxc's `errorf{ msg = @fmt(...) }`
    pattern keeps its shape.
  - `url::push_url` and `push_target` become writers.
- **The rest.**
  - ui's `Ui`, ui_rec's `Sink` and nwvm's `Text` get one sink fn each in place of their writers.
  - The engine's `data::Id` gets one generic writer.
  - KOTOR tools' `out` writers, game's `kotor_out`, chargentest's `mt_out` and animcheck's
    `bytes_fmt` go: they only copy std's.
  - fmtcheck's `put_copy` becomes a writer.

## Open questions

- **Sink fn names.** `io::print` and `io::println` already take a `utf8::String`. The proposal
  names the writer-taking ones `print_fmt`, `eprint_fmt` and `push_fmt`. Is `_fmt` right, or should
  `print` take a writer and plain text go through `@fmt("{}", s.bytes)`?
- **`{:?}`.** Should it write a value's derived text (rule 10's form) on request? Plain `{}` of a
  struct stays an error either way.
- **A `utf8::String` in a hole** is `name.bytes` here (rule 7). The alternative is the spec naming
  std's type, as rule 8 does now.

## Decided

- **`@fmt` makes a writer**, and a sink is an ordinary fn that takes one (rules 1 to 4 and 8).
- **No `#write`, no `#sink`, no search** (rules 5 to 7 and 10).
- **No varargs** (Alternatives).
