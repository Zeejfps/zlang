# LLM-first checklist

What ctxlang still needs so that a model writes correct code on the first or second try. Work
through the items in order, one at a time; remove an item when its *Done when* holds, naming it
in the commit's message.

The guiding rules, in order of weight:

1. **No silent wrong answers.** A compile error costs a model one retry; a wrong result costs a
   debugging session, or ships.
2. **The safe form must be the easy form,** or code drifts to the unchecked one.
3. **What a model writes by default compiles,** or fails with an error that states the fix.
4. **Feedback is fast, complete and machine-readable.**

Evidence comes from [friction.md](friction.md) (17 agent write-ups from ctxc and the KOTOR port;
entries are cited by number, e.g. F#24) and [kotor/docs/tooling-gaps.md](../../../kotor/docs/tooling-gaps.md).

## Items

- **1. Choosing files.**
  A build adds directories, not files, so one half-written file breaks every build that adds its
  directory, and a tool can't take one file of a library.
  - Details: F#5; [spec §19](../spec.md#19-build-programs).
  - *Done when:* a build can add one file.

- **2. A formatter.**
  `ctxc fmt`: one canonical layout, so a model's edits (exact-string matching) and diffs stay
  reliable.
  - *Done when:* `ctxc fmt` is idempotent over std, ctxc and kotor.

- **3. `ctxc api` for a library several programs share.**
  `ctxc api PATH FOLDER` writes a folder's first api.ctx from what one program's first executable
  uses of it. lib/video is added by eight programs, and what binkcheck calls (`bink::split`, the
  decoders' `new` and `decode`) was added by hand, found by checking each program.
  - Details: [spec §19](../spec.md#19-build-programs), rule 10; kotor/lib/video (74c5dff9).
  - *Done when:* `ctxc api` writes what every program it is given uses of the folder, and
    `ctxc check` of each then has no error from the boundary.

- **4. Remaining friction.** Enum ordering and counts (F#10), `&fn` as a struct field
  (F#13), slices staying `[]mut` until freed (F#22, F#25), a `mut` argument that is a temporary
  (F#27), locking through a read-only pointer (F#28), tuples (F#29), scoped lock (F#23), array
  lengths from any folded const (F#37). Take them as they come up; each has its entry in
  friction.md.

- **5. Source files a model can read whole.**
  Keep a source file under about 3,000 lines, split by topic, so an agent reads a topic in one
  piece, its exact-string edits stay unambiguous, and two changes to different topics don't touch
  one file. A namespace can span files (spec §10, rule 4), so a split is a pure move: the checker
  is check.ctx and a check_*.ctx for each of its topics.
  - *Done when:* no ctxc source file is over about 3,000 lines. Still over: lower.ctx (5,144),
    emit_c.ctx (4,487), parser.ctx (3,120); drive.ctx (2,982) and eval.ctx (2,675) are close.

## Not adding

Methods, macros, traits, implicit conversions and default arguments, for brevity's sake. The
explicitness is why the semantics work for a model: make the explicit forms cheap to write (puns,
`for`, indexes of any integer type) rather than hiding them.
