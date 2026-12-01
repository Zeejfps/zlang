# Generators: what the slice's component generator ran into

engine/data_gen writes the slice's components from `#data::component` declarations with
`build::declarations` and `build::gen_file` (spec §19). Writing it found these gaps
(engine/slice/FRICTION.md, entries 292 to 301, cited as S#292). Each is a fix to ctxc or std, not
to the generator. The larger generator work (types resolved, std's declarations, errors a
generator reports) is [metaprogramming.md](metaprogramming.md).

*Done when:* item 4 holds, with its spec text and suite case, and the data_gen_cases trials are
one build program with an executable per case.

## Items, and how each is built

Built in this order, each its own commit, with the suite's affected groups run (CtxcDriver,
BuildPrograms) and the slice's generator trials after 4. Done: 1, positions on fields, variants,
attributes and attribute fields; 2, `Decl.source`, a file's path as build.ctx names it, which
data_gen's comments use; 3, `ctxc gen PATH`, which prints each generated file's path, as the
engine's READMEs and run_all.sh now find it.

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
