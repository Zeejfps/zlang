# Metaprogramming: what is left

Code generation and build logic written in ctxlang, without macros and without making types
compile-time values. Generated files, build programs of several files, `deny_unchecked`,
`build::declarations`, attributes on fields, std's declarations in `declarations` (what was
gap 2: `decls[own..]`, of the std the executable is compiled with), errors a generator
reports (what was gap 5: `build::report_error`, which ctxc reports as its own, and then builds
nothing), and types resolved (what was gap 1, "types are text": beside each type's text, a
`build::Type` whose names are looked up as spec §10 says, a `named` one by its full path, its
arguments and its index in `decls`, and `unknown` for a name nothing declares, as one a
generator writes, with why; `build::strip_aliases` follows an alias, `strip_all_aliases` every
one in a type, `is_same_type` compares two through their aliases, `find_decl` finds a
declaration by its full path, and `name_type` spells a type for generated code in a namespace,
without the `use`s of the file it was written in, or says it has no spelling there) are done
(spec §19).

*Done when:* zultree's `proto/` is built with `json_gen`. `json_gen` itself is done: a top-level
library (zultree/DESIGN.md §7, json_gen/generate.ctx) that derives `read_X` and `write_X` functions
for the structs, unions and enums marked `#json_gen::codec`, over std's `json` reader and writer
(tests/cases/JsonGen).

## What a generator needs

Found while asking whether a build program could derive JSON serialization. For JSON, 6 and 7
are small, and 3 only matters for renaming enum values.
The generated code calls std's `json` (std/json.ctx): its reader, its writer and `json::Raw`.

- **3. Variants have no attributes.** An enum's or a union's variants can't carry one, so
  a generator has nowhere to put per-variant data, such as a variant's JSON name. *Build:*
  attributes on variants in the parser and the checker, and `attrs` on `build::Variant`.
- **6. A generator can't live inside its library.** `add_sources` takes every
  subdirectory, so a generator below a directory that executables add would be compiled into each
  of them, and those can't build it. `json_gen` turns it around: the generator is `json_gen/` and
  its attribute and what its code calls are in `json_gen/codec/`, the only part executables add,
  so a build program that takes `json_gen` with `#build::sources` compiles the codec too
  (harmless). *Build:* `add_sources{ ..., deep = false }`, or a rule that a directory a build
  program takes with `#build::sources` is no executable's.
- **7. A generator can't add the library its code calls.** Only build.ctx's `fn build` names
  directories, with paths relative to build.ctx, so every build.ctx must add `json_gen/codec`
  itself beside the generator. *Build:* a way for a generator library to add its own directories
  to an executable, by paths relative to the library.
- **8. `@fmt` doubles every brace.** Generated ctxlang is full of `{` and `}`, so formats
  that write it are full of `{{` and `}}`: lib/ecs_gen has 58 in 24 of its 40 formats. *Build:* a
  string literal or format that writes code without doubling them. Convenience, not a blocker.

## Reflection and cross-compiling

- **Cross-compiling.** `build::os` is the host's: building for another platform needs std's layer
  for it, its C compiler, and a build program run on the host but describing the target.
- **Reflection: the checked program.** `build::declarations` gives declarations as the parser
  sees them, with the names in its types resolved by lookup (spec §10). What it can't give is
  what only the checker knows: types as types (a const's value as an array's length, an
  inferred error set), layouts, and attributes' values folded, the `Analysis`. *Direction:* ctxc's checker answers,
  either over a two-way channel between ctxc and the running build program, or by running build
  programs in ctxc's interpreter (eval.ctx), where its calls can reach the checker directly.
  Either avoids a second copy of the front end in every build program.

## Smaller gaps in `declarations`

- Not in the model: a capability's inclusions (`..Base`), whether its field is a C variable or a
  static, which generic parameters are error sets (`E: error`), a fn's own contract, `from` and
  its fields' `into` and `ends` (§14, Escape check; a fn type's are in its `build::Type`), and
  a fn's body.
- **Values are text.** Only types are resolved: a field's default, a const's value, an
  attribute's value and an array's length are their tokens as written, and a name in them means
  what it means in their file, through its `use`s. A generator that copies one into its own
  file, as data_gen copies a default, writes code that may name something else there, or
  nothing: `use data::{Id, NONE}` and `struct Probe { a: Id = NONE }` give a default `NONE`,
  which the generated file, without the `use`, doesn't have. data_gen renames only an enum's
  variant written through the field's type (`Mood::calm`), and an array length that is a
  const's name compares by text in `is_same_type`. *Build:* values resolved as types are, an
  expression's names looked up as values (spec §10, Name lookup, rule 2), and spelt for a
  namespace as `name_type` spells a type; or the checker's answers (above).
- **It accepts what the checker rejects.** Nothing is checked, so `declarations` gives a program
  the checker will refuse as it is, and a generator may write code for it: a name a module hides
  resolves as any other (spec §10, Modules), as does one that a `use` and a declaration both give
  a file (§10, `use`, rule 9); a name two declarations have is the first's; a type that names a
  value is `unknown`, not an error. The build then fails at the checker's error, in the
  program's file, as long as the generated code doesn't fail first in its own.
- A declaration with a syntax error in it is there as far as it parsed, beside the error.
- The ctxc front end is in every build program, used or not (about 50 ms a run): the driver could
  add it only to build programs whose tokens name `declarations`.
- std remembers at most 64 KiB of roots and directories (`build::Known`); a build that gives more
  panics at `declarations`, not before.

## Smaller gaps in build programs

- The driver reads `#build::sources` as written: a `dir` from a const isn't one, and a namespace
  `build` of the program's own, which the checker then takes `build::sources` to be in,
  doesn't change what the driver reads.
- Windows device names (`CON`, `NUL` and the like) aren't refused as executables' names.
- `build_project`'s generated files under build/cbackend/gen are never removed, as the rest of
  that cache isn't.
