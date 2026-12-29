# Making ctxlang simpler for agents

What to take out of ctxlang, and what to change, so that an agent makes a change in a large program for less.
Items 1 and 4 are done, and 2, but for what it names. So is `alone` of item 10. The rest is a proposal: none of it is decided or built.

## What it rests on

The size test ([agentbench/LARGE.md](../../../agentbench/LARGE.md)): the same ten changes made by Haiku 5.5 and
Sonnet 5.6 in matching C and ctxlang programs of 5,000, 9,500 and 14,000 lines. Changes succeed about as
often in both. In ctxlang they cost more: 1.13 to 1.34 times as much for Sonnet, 1.6 to 2.7 for Haiku. The logs of 348
ctxlang runs (300 changes, and the growing of the programs) say where the trouble is:

- **About half of the extra cost is reading the docs.** An agent reads 32,000 to 48,000 characters of ctxlang's docs and
  std for each change, and none for C. That is 44 to 62% of Sonnet's extra cost at the first and third sizes, and most or all of
  it at the second; 40 to 81% of Haiku's. (An estimate, at 3 to 4 characters a token.)
- **144 of the 348 runs got a compiler error,** 2,781 in all. Only 893 are different from the others of their run: two of three
  are repeats.
- **The extra text in programs is small.** `heap` arguments, `io`, `realloc`, `use` lines and contracts are each under
  1.5% of the characters. Shorter code is not the reason to remove a thing. Fewer rules to read and get wrong is.

Each item says how sure it is:

- **Measured:** it cost agents something in these runs.
- **Unused:** almost no program uses it, and the docs explain it to every agent.
- **Judgement:** no evidence from the runs either way.

"Runs" are of the 348, unless the item says otherwise. The refactor `each`, which has agents write an allocator, is 30 of them.

## Summary

| | Change | Evidence |
|---|---|---|
| 1 | A core reference of 12,000 characters instead of 46,650 | measured, the largest |
| 2 | One compiler error for each cause | measured |
| 3 | No `use` for std, and an unused `use` is no error | measured, the most common error |
| 4 | Remove contracts: `from`, `into`, `&into`, `fresh`, `captures` (done) | measured |
| 5 | One allocator type, `Heap` | measured |
| 6 | A field with a default can be left out, with no `..` | measured |
| 7 | Fields of functions can have defaults too | judgement |
| 8 | `iferr error { }` instead of `iferr err{ error } { }` | measured, weakly: 4 runs |
| 9 | `pub` instead of `api.ctx` | measured, weakly |
| 10 | Remove `alone`, `intlit`, `floatlit` and `#comptime` fns; `#shared` for std only | unused |
| 11 | Text is `[]u8`: remove `utf8::String` | judgement |
| 12 | State that belongs to a module | test before deciding |

## Without changing the language

### 1. A short core reference (done)

[quickref.md](../quickref.md) is the core now, and [quickref/](../quickref) has the topics. Whether it lowers the cost is
still to be measured.

*Before.* quickref.md was 46,650 characters, and explained tasks, shared types, C bindings, literals and test options
to an agent that is fixing a comparison. The agents read or searched it 867 times.

*Change.* A core of at most 12,000 characters: the shape of a program, calls, types, control flow, errors, lists, maps and memory, how
to check and test. All else goes to pages by topic (tasks, C, text and formatting, build programs, tests), each with
one line in the core that says when to read it.

The "Common mistakes" tables (5,151 characters) are a page of their own. Habits from other languages caused hardly any errors:
`+=`, `&&` and `? :` none, and no other habit more than three runs. But the agents had read the tables, so the core
keeps the commonest in one line.

*What it gives.* If agents then read a third of what they do now, Sonnet's 1.20 at 14,000 lines would be about 1.13. That is
arithmetic, not a result.

*What it costs.* An agent that needs a topic reads one more file.

### 2. One error for each cause (done, but for the allocator's)

An error is shown once now, with all its places on the line under it (spec §21, rule 7), and the 100 errors that `ctxc run` shows are
100 different ones.

*Before.* An allocator with a wrong signature was an error at every use, up to 69 times, and one build gave 129 errors for one
mistake. 65% of all errors repeated a message of the same build word for word.

*What it gives.* The 1,832 errors that agents were shown in 300 changes would have been 556. Hiding what follows from a syntax
error, or from another error on the line, which this guide first proposed, would have removed 14 more, and could hide a real
mistake: not done. The errors are about 1,200 characters a change, so this saves little by itself. It shows what is wrong.

*Left.* The allocator's error is still at a use, not at the allocator.

### 3. No `use` for std

*Today.* A file must say `use std::{Io, list}` before it writes `list::push`, and a `use` that nothing names is an error. Missing or
unused `use` lines are the most common error: 43 of the 318 runs besides `each`, and 13 of its 30.

*Change.* std's names are there in every file: `list::push`, `Io`. If the program declares its own `list`, that one
is meant, and std's is `std::list`. `use` stays for the program's own long names, and an unused one is a
warning.

*What it costs.* A file's first lines no longer say which parts of std it uses. A program's own `list` hides std's without a
word.

## Removing from the language

### 4. Contracts (done)

*Now.* No signature says what a function keeps, and the compiler doesn't work it out ([task-rule.md](task-rule.md)): it
reports a `return` of a local's address where the function itself shows it, and `--check-memory` finds the rest where
it runs (spec §14). That goes further than the change below, which kept the working out.

*Before.* A signature could say what the function keeps and what its result points into: `-> Script from &heap and source`,
`item: T into list`, `mut x: T &into y`, `fresh from heap and mem`, `captures into v`, `v: V into captures`. In an `api.ctx` and in a
function type it must be exactly right.

*Why.*
- 31 of the 318 runs besides `each` had this error, and 24 of the 30 of `each`.
- The compiler works the contract out from the body, says what it should be, and `--fix` writes it. The agent copies down what
  the compiler knows.
- When a body changes, the contract changes, and so do those of its callers.
- An allocator that remembers its blocks can't have a right contract at all: a slice kept in its state is "it keeps `mem` in
  `heap`", which no `alloc::Fn` may do. `--fix` writes that contract into an `api.ctx`, and the allocator is then no
  allocator. The agents who got through kept addresses as integers, in 60 to 120 lines of unchecked casts. A rule that is meant to
  make memory safe made them write that. ([memory.md](../quickref/memory.md) now has a short way.)
- The escape check's section of the spec is 27,800 characters, the longest about the language itself.
- Programs hardly write them: kotor, engine, ui and serve have about 30, on 14,000 functions.

*Change.* The syntax goes, everywhere. The compiler goes on working contracts out for functions it can see, in other modules
too, and reports what matters: `return a[..]` of a local array is still an error, and so is keeping a local's address in
something that outlives it.

For a function *value*, whose body can't be seen, the rule is fixed: its result may point into any of its arguments, and it
keeps nothing.

*What it costs.* A function that does keep an argument, called through a value, is no longer caught. That is a real hole, in a place
where today the compiler demands an annotation. An error about a callee's body can now come up in another module, so it has to name
the line in the body that keeps the value (friction 78 asks for that already).

### 5. One allocator type

*Today.* An allocator is a function and a state, passed side by side, and the state's type is part of every type that
allocates: `realloc = heap::alloc, &heap`, `list::List(Token, heap::Heap)`, `fn f(S) { realloc: alloc::Fn(S), mut heap: S }`.

*Why.*
- Another allocator should be one line in `main`. In one of the test programs `heap::Heap` is in 93 of 192 files, and
  four of five runs that swapped it at 14,000 lines changed about 109 files.
- Writing an allocator went wrong more than anything else: 730 of the errors of `each` are the contract in its type.
- The type parameter `S` can fail to be inferred: 98 errors in 8 runs.

*Change.* std has one type `Heap`: a function and a pointer to its state. Every allocator gives one. Whatever allocates takes one, and
lists and maps lose their last type parameter.

```text
// today
fn read_names { mut heap: heap::Heap, source: []u8 } -> !list::List([]u8, heap::Heap) {
    let mut names = list::new([]u8){ realloc = heap::alloc, &heap }

// then
fn read_names { mut heap: Heap, source: []u8 } -> !list::List([]u8) {
    let mut names = list::new([]u8){ &heap }

// in main, the only place that knows which allocator it is
let mut memory = heap::new{ &mem }
let mut heap = counting::over{ heap = &memory }        // take this line out, and nothing is counted
```

This keeps the aim that nobody pays for what they don't use: counting, or any other extra work, is only in the allocator that
does it.

*What it costs.* A call through a pointer for each allocation, where the C compiler can now sometimes inline the allocator. It
matters most for arenas, whose allocation is a few instructions. Measure it with the small-allocation kernel in
agentbench/speed first. If it is too slow there, arenas also get `arena::push`, called directly, for hot loops.

### 6. Defaults without `..`

*Today.* `struct Format { rate: u32, bits: u16 = 16 }` has a default for `bits`, but a literal must still end in `..` to use it.
Add a field with a default, and every literal without `..` breaks: 223 errors in 14 runs.

*Change.* A field left out takes its default. A field without one must be given, as today. The `..` at the end of a
literal goes.

The `..` at the end of a *call*, which fills fields from locals of the same name, stays. ui and engine use it about 2,400
times, and then `..` has one meaning.

*What it costs.* Someone who adds a field with a default isn't shown the literals. Someone who wants to be shown them leaves
the default out.

### 7. Defaults for the fields of functions

This adds something, but takes away a difference: a function's input is a list of named fields like a struct's, and only a struct's can
have defaults.

*Why.* A function that gains an input breaks all its callers (friction 14). 8 runs had a call that lacked an argument,
but the logs don't say how many of those a default would have spared.

*Change.* `fn finish { mut c: Compiler, required: usize = 0 }`, with the rule of item 6.

*What it costs.* A caller that should have passed the new value isn't pointed out. [llm-first.md](llm-first.md) lists default
arguments under "Not adding"; this would reverse that.

### 8. The name of an error

*Today.* `f{} iferr err{ error } { ... }`: `err` is the variant and `error` the name. 4 runs wrote `iferr err { ... }` and
got errors about a name `err` that doesn't exist.

*Change.* `f{} iferr error { ... }`, with any name. `iferr { ... }` stays for a block that doesn't need it.

*What it costs.* Nothing known.

### 9. `pub` instead of `api.ctx`

*Today.* A module's public functions are written twice, in the module and in `api.ctx`, and must agree to the letter: signature, errors
and contract. This is C's header again.

*Why.* 10 runs had an error because the two didn't agree, besides those about contracts. One test program keeps 30,000 characters
of `api.ctx`. Agents didn't read less of the program for it: 0.94 to 1.08 of what they read in C.

*Change.* `pub` before what other folders may use, and `pub opaque` for a type that they may hold but not look into. A folder with a
`pub` in it is a module. `ctxc api FOLDER` prints what `api.ctx` holds today, so an outline is there to read and is never out
of date. A public function's errors are inferred and shown there.

*What it costs.* The contract is no longer one file whose changes stand out in a review. If that is what you value most in modules, keep
`api.ctx`: the evidence against it is thin.

### 10. What almost nobody uses

| What | Uses in kotor, engine, ui and serve | Change |
|---|---|---|
| `intlit`, `floatlit` | 0 | remove |
| `#comptime` fns | 0; std has 3 | remove: a `const` already runs any pure function while compiling |
| `#shared` types | 0; std has 9 | for std only, and out of the docs. Programs use `sync::make` and `sync::atomic` |

*What it costs.* A checked literal inside an expression, such as `net::from_literal{ "127.0.0.1:80" }`, has to be a `const` with a
name. A program can't make shared types of its own.

### 11. Text is `[]u8`

*Today.* Text is a `[]u8`, a `strlit`, a `cstr`, a `utf8::String` or a `utf8::Builder`, and printing a line is
`io::println{ &io, s = utf8::from_literal{ "hi" } }`.

*Why.* The two test programs use `utf8::String` 14 times between them, in 1.3 million characters; agents keep to `[]u8`. Where one did
convert, `utf8::of` checked the whole text again at each step and made `split` and `replace` quadratic
(agentbench/SPEED.md).

*Change.* `utf8::String` goes. Functions on text take `[]u8`, and those that need code points say what they do with bytes that
aren't UTF-8. `io::println{ &io, s = "hi" }` works.

*What it costs.* The type no longer says that a text was checked. ctxc and kotor use it, ctxc a lot.

## To test before deciding

### 12. State that belongs to a module

*Today.* There is no state at top level. What many functions need is passed through all of them.

*Why.* The change `files` lets a script have several files. The ctxlang programs passed the list of files through every command's
functions. A C program kept it in one table with a function to ask it. For Haiku this change cost 3.3 times as much
in ctxlang at 14,000 lines, the worst growth of the ten.

*Change, to try.* A module may have `static` variables that only its own functions reach, with no capability passed. `ctxc where`
says which functions reach them.

*Why not just do it.* It goes against the idea that all dependencies are in the signature. The runs show what that
idea costs and haven't shown what it gives, but they couldn't: hidden state hurts through bugs that come later, and here each
change started from a clean program. So it needs a test of its own, with several changes in a row on one program.

## Looked at, and kept

- **Passing capabilities (`&io`, `&fs`).** It is 0.3 to 0.6% of the programs' text, and hardly ever the cause of an error.
- **Naming the fields in calls.** It is the largest part of the extra text, 8 to 9%, and 37 runs had a wrong name. But the errors are cheap, the
  compiler says what to write, and a name at the call catches swapped arguments. Not settled by the runs.
- **The rules about two uses of one place.** 2 runs had such an error.
- **The spelling of the language** (`fn main {}`, `not`, `x = x + 1`). Agents learn it at once.
- **Generics, unions with a `match` that covers every case, errors as values, `try` and `defer`, checks of bounds and overflow, code
  made at build time, tests beside the code.** Nothing in the runs speaks against them.

## In which order, and how to know

One step at a time, each measured before the next, so that it is known which one helped:

1. **The docs and the errors** (1 and 2). No program has to change.
2. **`use` and the small ones** (3, 6, 7, 8).
3. **Contracts and the allocator** (4 and 5) together, since most contracts that agents write are allocators'.
4. **`pub`, the unused parts and text** (9, 10, 11).
5. **The test of module state** (12).

After each, the same ten changes on the same two ctxlang programs at 14,000 lines, converted to the new form. C's runs are there
already. That is 100 runs, about 2% of a week's usage: all 200 of the last size took about 4%.

The numbers to beat are $0.718 a change for Sonnet and $0.295 for Haiku, against C's $0.598 and $0.162. A step counts as a gain if
the interval of its cost against the step before leaves out 1. The first step should show the most; if it shows
nothing, the estimate at the top is wrong, and the rest should be thought through again before any of it is built.

One limit holds for all of it: two programs, two models, and changes of one kind of program. The scripts behind the numbers are in
agentbench/build: `groups.py`, `habits.py`, `weight.py`, `doccost.py` and `three.py`.
