# `use`, and std as a namespace

std's namespaces are top-level names today, in a scope of their own, and a program's namespace
of the same name hides std's whole namespace (spec §10, rule 4; §17, rule 2). This proposal makes
std an ordinary namespace, `std`, and adds `use`, which gives a file a short name for a
declaration anywhere in the program. Nothing about std stays special: `std::math::sqrtf` is
named exactly as `png::decode` is.

*Done when:* every std file declares `namespace std`, every program reaches std through `std::`
or a `use`, the compiler has no scope of std's own, and KOTOR's and the engine's `math` reach
libm through `std::math` and no longer declare it again.

## Why

A program's `math` hides std's `math` entirely, so code that has its own namespace of a std
namespace's name loses all of std's:

- KOTOR's and the engine's `math` (vectors, matrices) declare libm's functions and the float-bits
  fns again (`kotor/lib/base/math.ctx`, `engine/base/math.ctx`: 24 extern fns each), because
  `math::sqrtf` can't reach std's. friction.md entry 6, hit by 5 areas.
- A library is captured by the program it is built into. ui's code calling `math::floorf` gets
  KOTOR's `math` inside KOTOR, so ui has a rule never to call `math::` (ui/AGENTS.md, rule 2) and
  declares its own libm functions in `ui/core/num.ctx`.
- std can't add a name without risk: a std namespace added later hides nothing, but a program's
  namespace of that name now silently hides the new one, and code written against std's breaks
  in that program only.
- Moving shared helpers into std (`lerp`, `radians`, `degrees`) doesn't help the programs that
  need them most, because their own `math` hides std's.

Each of these is the same rule, a namespace hiding another of its name, and an agent meets it as
a "not found" error far from its cause.

## The design

### std is a namespace

1. Every file of std (`std/*.ctx`, the platform layer, `std/build/`) declares its declarations
   inside `namespace std { ... }`. Its namespaces are `std::math`, `std::io`, `std::alloc` and so
   on, and its top-level declarations are `std::Io`, `std::Fs`, `std::Mem`, `std::Args` and the
   other capabilities.
2. Inside std, its namespaces reach each other unqualified, as any namespace's items do (§10,
   rule 2; Name lookup, rule 3): `capability Io { ..io::State }` is unchanged.
3. Only std's files may declare `std`. Any other `namespace std`, at the top level or nested, is
   an error, so `std::` always means std (a nested one would otherwise be found first by lookup
   inside its parent).
4. std has no scope of its own: its declarations are in the program's top level, under `std`.
   The compiler's own references to std (`Build`, `Test`, `test::check`, `io::Stderr`, the
   `fmt` pieces: std-independence.md) look under `std`.

### `use`

```ctx
use std::Io                     // a path: `Io`
use std::math                   // a namespace: `math::sqrtf`
use std::math::sqrtf            // a value: `sqrtf{ x }`
use std::alloc::out_of_memory   // an error, for error sets and matches
use std::math as libm           // renamed: `libm::sqrtf`
use png::Image                  // any namespace's, not only std's
use std::{Io, io, alloc::Fn}    // several from one namespace: `Io`, `io::println`, `Fn(S)`
use std::{math as libm, Fs}     // `as` inside a group too
```

1. `use PATH` gives the file the last name of PATH for what PATH names; `use PATH as NAME` gives
   it NAME. PATH is a full path from the top level, so it doesn't depend on where the `use` is.
2. A `use` applies to its own file only. Namespaces join across files (§10, rule 4), so a `use`
   that applied to a namespace would reach files that never wrote it; per file, the top of a file
   says where every short name in it comes from.
3. `use` statements come first in a file, before any declaration, at the top level: never inside
   a namespace or a fn.
4. A `use` declares nothing. Another file doesn't see it, and a `use` in an `api.ctx` doesn't
   add to the module's api.
5. PATH may name a namespace, a struct, union, enum, type alias, capability or error (paths),
   or a fn or const (values). Where PATH names both a path and a value (§10, Name lookup,
   rule 4), the `use` gives both. A variant isn't a `use`'s target.
6. PATH must be visible from the file: a name a module hides is an error to `use` from outside it,
   as it is to name (§10, Modules).
7. No glob: no `use std::math::*`. A glob would take in every name std adds later, which is the
   hiding this proposal removes.
8. A group, `use PATH::{A, B::C, D as E}`, is one `use` of each of its entries under PATH, in one
   line: `use std::{Io, io}` is `use std::Io` and `use std::io`. An entry is a path below PATH,
   with or without `as`; a group holds no group, and isn't empty. Each entry is checked as its
   own `use` (collisions, an unused one), and `--fix` removes an unused entry from its group.
   Capabilities and their namespaces share a name but for case (`Io` and `io`, `Fs` and `fs`,
   `Test` and `test`), and a file often wants both: a group keeps that to one line.

### Names that collide are errors

1. A `use`'s name may not be the name of another `use` in the file, or of a declaration of the
   same kind (path or value) at the top level or in any namespace the file declares into. The
   error names both and suggests `as`:
   `math.ctx:1:5: error: use std::math gives the name math, which namespace math (math.ctx:3:11) has; rename it: use std::math as libm`.
2. Nothing hides anything: a short name means one thing in a file, and it is the one its `use`
   says. Locals and context fields still shadow as they do (§10, Name lookup, rule 5): they are
   values in an inner scope, not names a file brings in.
3. A `use` that nothing in the file names is an error, as an unused import is in Go: a file's
   `use`s are then exactly what it depends on. `ctxc check --fix` removes one.

### Build programs

A build program's std includes ctxc's lexer and parser (`ctxc/source.ctx` to `ctxc/parser.ctx`,
spec §19, rule 16), which declare `source`, `lexer`, `syntax` and `parser` at their top level;
the compiler compiles them as its own files too, so they can't declare `namespace std`. They stop
being std's files and are ordinary files of every build program, at its top level, as they are in
the compiler. With no scope of std's own this needs nothing new: std/build's code inside
`namespace std` finds `syntax::` by lookup going outward to the top level (§10, Name lookup,
rule 3). A build program that declares its own `syntax` gets a collision error naming the
parser's file.

### The keyword

`use`, not `import`. What a program contains is decided by its `build.ctx` (`add_sources`); a
`use` brings no code in, and only gives a name in the program a short spelling in one file.
`import` says "load this" in most languages, and would suggest that a `use` of a package can
replace its `add_sources` line. Rust's `use` is the same split: modules and Cargo bring code in,
`use` names it.

`use` becomes a keyword (§1, rule 4). The checker's `fn use` (check.ctx) is renamed.

## What changes

- **Spec.** §1 (the keyword), §10 (std's namespace and `use`: the rules above, and rule 4's last
  sentence goes), §17 rules 1 and 2 (std is `namespace std`; nothing is visible as if at the top
  level), and every example in the spec and the quickref: they are compiled, so each gets the
  `use`s it needs.
- **Compiler.** The `STD` scope goes: std's files are collected into `ROOT` under `std`, and
  `std_decl_top`, `std_decl` and `std_fn` look under it. A file's `use`s are a scope between its
  enclosing namespaces and the top level in lookup (§10, Name lookup, rule 3), checked for the
  collisions above. The parser reads `use` at the top of a file.
- **Messages.** Errors name std's declarations with their path, `std::alloc::out_of_memory`;
  the test cases' expected output changes with them.
- **Tools.** `ctxc where` says when a name is reached through a `use`; `ctxc api` writes the
  `use`s an `api.ctx` needs; `ctxc check --fix` adds a missing `use` for a name std declares
  (an unknown `io` becomes `use std::io` at the top of the file) and removes an unused one.
- **Bootstrap.** The compiler is ctxlang and uses std, and the bootstrap C (`bootstrap/ctxc.*.c`)
  is an old compiler that has to compile the new one. The change lands in three steps, all of
  this proposal: (1) the compiler accepts `use` and std as `namespace std`, and still accepts
  std's names unqualified while files are moved over, and the bootstrap is regenerated; (2) every
  file is moved over; (3) unqualified std names stop resolving, and the bootstrap is
  regenerated again.
- **Moving files over.** `ctxc check --fix` does it, so no script reads ctxlang: in each file it
  adds one grouped `use` of the std names the file reaches unqualified
  (`use std::{Io, io, alloc}`). Call sites don't change; files gain a line at the top. About 25,000 references to std's
  namespaces are reached this way: ctxc about 6,300, std 1,700, the engine 4,500, KOTOR 10,900,
  ui and serve 1,200 (counted by name, so a program's own `math::` is among them). It touches
  every package at once, so it lands when no other work is uncommitted.
- **Afterwards.** KOTOR's and the engine's `math` delete their libm and float-bits declarations
  and their files `use std::math as libm`, or name `std::math::sqrtf`; ui deletes its rule 2 and
  `ui/core/num.ctx`'s libm externs; friction.md entry 6 is closed; and the comments that say a
  `math` hides std's (kotor/AGENTS.md, engine/slice/DESIGN.md, quickref.md) go.

## Decided

- **The capabilities take a `use` like any name.** A file that takes `mut io: Io` has `Io` in its
  `use`, a build program `use std::{Build, build}`, and a test file `use std::{Test, test}`: one
  line at the top of most files. No names stay visible everywhere, so std isn't special.
- **Build programs' parser files** are ordinary files of the build program (Build programs,
  above).
- **An unused `use` is an error** (Names that collide, rule 3).
- **The grouped form** (`use`, rule 8).
