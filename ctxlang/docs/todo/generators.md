# Generators: what the slice's component generator ran into

engine/data_gen writes the slice's components from `#data::component` declarations with
`build::declarations` and `build::gen_file` (spec §19). Writing it found these gaps
(engine/slice/FRICTION.md, entries 292 to 301, cited as S#292). Each is a fix to ctxc or std, not
to the generator. The larger generator work (types resolved, std's declarations, errors a
generator reports) is [metaprogramming.md](metaprogramming.md).

*Done when:* items 1 to 4 hold, each with its spec text and suite case, and engine/data_gen and
the slice use them: data_gen's messages point at the field or attribute, its generated text is the
same from any working directory, the READMEs and run_all.sh find the generated file with
`ctxc gen`, and the data_gen_cases trials are one build program with an executable per case.

## Items, and how each is built

Built in this order, each its own commit, with the suite's affected groups run (CtxcDriver,
BuildPrograms) and the slice's generator trials after 1, 2 and 4.

- **1. Fields, variants and attributes have positions.** (S#292; metaprogramming.md's item 4.)
  A `build::Decl`'s position is its keyword's; `build::Field`, `build::Variant`, `build::Attr` and
  `build::AttrField` have none, so every generator error about one points at the `struct`
  keyword.
  - *std/build/declarations.ctx:* `line` and `col` on each of the four, where its name starts (an
    attribute's at its `#`), from `source::position` over the syntax node's span, as `add` does
    for a `Decl`. `context` and `field_list` make fields, the variant walk makes variants,
    `attrs` makes attributes and their fields.
  - *Spec* §19, rule 14: say each has its position.
  - *Suite:* the dump in CtxcDriver/declarations_field_attributes prints each one's `@ line:col`,
    and its expected output gains them.
  - *engine/data_gen/model.ctx:* the errors about a field or an attribute report at its position.
- **2. A declaration's file by its path from build.ctx.** (S#293.) `Decl.file` is the path from
  the directory ctxc runs in, so text a generator writes with it (the slice's comments name each
  component's `file:line`) differs with that directory, and the generated unit compiles again.
  - *std/build/declarations.ctx:* `Decl.source`, the file's path as build.ctx names it (spec §19,
    rule 8): the directory as `add_sources` was given it, `../data`, then the file's path below
    it, `../data/record.ctx`; the root's files as `root` was given. The walk keeps, for each
    directory it adds, the text it was given beside the place it found, so each path it finds
    has both. `file` stays the path from the working directory, which errors use.
  - *Spec* §19, rule 14.
  - *Suite:* a case whose build program adds `../lib` and prints `source` and `file` for its
    declarations.
  - *engine/data_gen/text.ctx:* the comments write `source`, so `ctxc exe engine/slice` from the
    root and from `engine/` generate the same text.
- **3. `ctxc gen`, a fixed way to find a generated file.** (S#294.) A generated file is under
  `build/run/<program>-<hash of its absolute path>/gen/<exe>/`, which no document can give; today
  `ctxc where engine/slice game::State` is the way, which needs a name the file declares.
  - *ctxc:* `ctxc gen PATH` runs the program's build program as `run` does, writing its
    generated files where they are compiled from, and prints a line per generated file,
    `EXE NAME PATH`, PATH being that file. Nothing is copied: the path printed is the file every
    error in generated code names, so there is one copy to read. `--json` gives a record per
    file. drive.ctx, `gen`, beside `graph`, over `describe`; main.ctx's dispatch and usage.
  - *Spec* §19, rule 10.
  - *Suite:* a CtxcDriver case: a build program that generates two files for one executable,
    and `ctxc gen` prints both paths.
  - *engine:* data/README.md, slice/game/README.md and CONFORMANCE.md give `ctxc gen engine/slice`;
    run_all.sh's "tables listed once" check finds the file with it.
- **4. Choosing the executable.** (S#301.) `ctxc run`, `exe` and `test` take a program's first
  executable only, so the generator's eight trial cases are eight directories, each with the same
  ten-line build.ctx.
  - *ctxc:* `--exe NAME` on `run`, `exe` and `test` picks the executable by name; a name the
    build program doesn't describe is an error that lists those it does. And `ctxc test` without
    `--exe` tests **every** executable, one after another, each as `test` does today, its exit
    code the first that isn't 0, so a program's second executable is never untested without a
    word. (`check` already checks every executable.) drive.ctx: `command` and `test`, which take
    `targets[0]` today (lines 325 and 692).
  - *Spec* §19, rule 10, and §20.
  - *Suite:* a case with two executables: `--exe` runs the second; `ctxc test` runs both; an
    unknown name lists the two.
  - *engine/trials/data_gen_cases:* one build.ctx with an executable per case, and
    `run_cases.sh` runs each by `--exe`.

## Found with these, and not here

- **A function type whose result may point into any field** (S#298): not needed. The checker's
  error already gives the fix, ``write `from saved` in the type``, and with
  `type Migrate = fn{ mut delta: Delta, saved: Layout } -> ! from saved` an array holding a
  migration that keeps nothing, one whose error points into `saved` and one whose error points
  into the delta's records all check: a fn converts to a function type whose `from` names more
  than it keeps (spec §14, Escape check, rule 7), and what a `mut` field points to isn't
  followed (rule 4). The generator calls each migration by name instead, which is fine.
- **Arguments to a build program** (S#301's other half): not added. `--exe` is what the trials
  needed, and a build program whose executables depend on the command line would describe
  another program to `check`, `gen` and `where` than to `run`, unless each is given the same
  arguments.
- **`![]mut T` didn't narrow to `![]T`** (engine/slice/friction/components.md, item 9): it does now
  (spec §11, Widening, rule 2); `return list::take{ ... }` from a fn returning `![]u8` checks
  clean.
- **Every build program must call the generator itself** (S#291): metaprogramming.md's item 7, a
  generator library that adds its own directories, is the same need, and is solved there.
- **`declarations` parses the whole executable** (S#297): 0.12 s for the slice's 117 files, which
  costs nothing worth a narrower `declarations`.
- **`test::dir` is the test file's directory** (S#300): std's `test`, not generators.
