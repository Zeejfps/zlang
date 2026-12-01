# Generators: what the slice's component generator ran into

engine/data_gen writes the slice's components from `#data::component` declarations with
`build::declarations` and `build::gen_file` (spec §19). Writing it found these gaps
(engine/slice/FRICTION.md, entries 292 to 301, cited as S#292). Each is small, and each is a fix to
ctxc or std, not to the generator. The larger generator work (types resolved, std's declarations,
errors a generator reports) is [metaprogramming.md](metaprogramming.md).

*Done when:* each item below holds, and engine/data_gen uses 1 to 3 (its messages point at the
field or attribute, its generated text is the same from any directory, and its READMEs name the
generated file by a fixed path), its migrations are an array of fn values (4), and the
data_gen_cases trials are one build program with an executable per case (5).

## Items

- **1. Fields and attributes have positions.** A `build::Decl`'s position is its keyword's;
  `build::Field`, `build::Attr` and `build::AttrField` have none, so every generator error about a
  field or an attribute points at the `struct` keyword. *Build:* `line` and `col` on each, where
  its name starts. (S#292; metaprogramming.md's item 4 was this, and moves here.)
- **2. A declaration's file by its path from build.ctx.** `Decl.file` is the path from the
  directory ctxc runs in, so text a generator writes with it (the slice's comments name each
  component's `file:line`) differs with the directory, and the generated unit compiles again.
  *Build:* `Decl.source`, the path from the directory build.ctx is in, as spec §19, rule 8 names
  paths, beside `file`, which errors keep using. (S#293)
- **3. A fixed path to a generated file.** A generated file is under
  `build/run/<program>-<hash of its absolute path>/gen/<exe>/`, which no document can give, and
  `ctxc graph` names its copies by a hash of their text. *Build:* `ctxc gen DIR OUT` runs the
  build program and writes each generated file as `OUT/EXE/NAME.ctx`, only when its text changed,
  and removes the others under `OUT/EXE`. Errors in generated code still name ctxc's copy, which is
  what was compiled. (S#294)
- **4. A function type whose result may point into any of its fields.** A function type's
  contract names, with `from`, the fields its result may point into (spec §14, Escape check,
  rule 5). An array of migrations, `fn{ mut delta: data::Delta, saved: data::Layout } -> !`, held
  functions whose errors point into `saved`, and others into the delta's records: no one `from`
  fits them all, and without one each entry is an error. *Build:* `from ..` after a function
  type's result: it may point into each of its read-only fields. A caller treats a call through it
  as derived from every read-only argument, which is what the checker must assume anyway, and any
  fn converts to it whose contract names a subset. Only in function types: a fn's own contract is
  exact (rule 6). (S#298)
- **5. Choosing the executable, and arguments to a build program.** `ctxc test` builds and runs
  the first executable only, and a build program takes no arguments, so each case of the
  generator's trials is a directory with its own ten-line build.ctx. *Build:* `--exe NAME` on
  `ctxc run`, `exe`, `test` and `check`, which picks the executable by name (an unknown one is an
  error that lists the names); and `ctxc check DIR -- ARGS`, the same on `run`, `exe`, `test` and
  `graph`, which gives the build program `args` (spec §15, Entry point, rule 3). (S#301)

## Found with these, and not here

- **`![]mut T` didn't narrow to `![]T`** (engine/slice/friction/components.md, item 9): it does now
  (spec §11, Widening, rule 2); `return list::take{ ... }` from a fn returning `![]u8` checks
  clean.
- **Every build program must call the generator itself** (S#291): metaprogramming.md's item 7, a
  generator library that adds its own directories, is the same need, and is solved there.
- **`declarations` parses the whole executable** (S#297): 0.12 s for the slice's 117 files, which
  doesn't matter; a `declarations` that takes the directories to parse is the fix if it does.
- **`test::dir` is the test file's directory** (S#300): std's `test`, not generators: a
  `test::program_dir` belongs with tests.
