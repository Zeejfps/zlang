# Compile-time consts and `#comptime` calls: what is left

- **Consts and `#comptime` calls in a program with errors.** Both run only in a program without
  errors, so their errors come after the others', and the language server would miss them.
  - *Tried:* marking the declaration that holds each error, and having lowering refuse to enter a
    marked one. Not enough: the checker stays quiet about anything that involves the error type,
    so a declaration with no error of its own can still hold types without a layout from another's
    signature. A const that only calls a clean fn crashed lowering (`lower: a type that isn't
    concrete`, `a struct without a layout`), and lowering has about 45 panics that assume checked
    code.
  - *Direction:* the checker decides, so lowering only ever sees clean code. While it checks a
    declaration, it records what that declaration depends on: each name use, each recorded type,
    inferred error sets, the `#comptime` fns it calls, and the writers its `@fmt`s use. A
    declaration is blocked if it holds an error, if a type it records contains the error type, or
    if something it depends on is blocked. At `evaluate`, a const or `#comptime` call whose root
    or fn is blocked is skipped, with no error of its own. `lower::alone` keeps a cheap check
    that treats meeting a blocked declaration as a bug.
  - *The risk* is completeness: the dependencies must cover everything lowering can reach, or the
    crashes come back. It needs its own design pass, with the recovery test running consts in
    damaged programs.
- Array lengths, enum values and attributes take only folded consts, since they are needed while
  declarations are resolved. Checking bodies on demand would lift this; nothing has needed it yet.
  For the same reason an attribute can't hold a `#comptime` call.
- No extern fn runs while compiling but the C library's math functions (eval.ctx, `libm`). Float
  formatting and parsing are ctxc's own runtime's, so ctxc could call its copies too.
- A `#comptime` result can't keep a view of an array literal it was given: `keep{ [7, 8] }`
  returning its `xs` is "can't hold a pointer into const storage". Reading a pointer into the
  argument's array back as a `Val::view` (as `literal_rest` does for a string's bytes) would
  allow it; nothing needs it yet.
- **Not planned: `arraylit`, and results that keep memory they allocated.** A `[]T` field already
  takes an array literal (§11, Literals, rule 4), so a `#comptime` fn can check or compute from
  one; a type of its own would add nothing. A table computed from one (sorted, hashed, indexed)
  is a generator's (§19, `build::gen_file`): it writes the table as a const, which is folded into
  static data, and it can read data files and every declaration, which `#comptime` can't. Two
  ways to the same table is one too many.
- Each `#comptime` call runs in a fresh interpreter, but for the calls of literals that repeat
  one already made (comptime.ctx, `on_literals`): ctxc's own source makes about a thousand calls
  of `utf8::from_literal`. A machine kept per fn, between runs, would save most of what is left.
