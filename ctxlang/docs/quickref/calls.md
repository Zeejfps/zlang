# Calls

Puns, binding a function to some of its arguments, two arguments that touch one place, and generic functions. Part of the [quick reference](../quickref.md); §
numbers are sections of [spec.md](../spec.md).

- **Calls name every field,** in any order: `wav::u16_at{ b = bytes, at = 22 }`. `x` alone means
  `x = x`; `&x` passes `x` to a `mut` field. A place's last name puns too: `&g.rng` is
  `rng = &g.rng` and `w.heap` is `heap = w.heap`, in calls, binds and literals (§3, rule 6).
  What doesn't end in a field's name (`xs[i]`, `p.*`, `f{}`, `a.n + 1`, `gl::LINEAR`) needs
  `name =`. A trailing `..` fills the rest from same-named locals (§3, rule 7).
- **One name per type, so calls pun.** Within a package a value of a type has one name, as a
  field and as the locals that feed it: the type's own (`heap`, `panel`, `routine`), unless the
  package has settled on another (KOTOR's Gui is `g`). Then `gui::set_visible{ &g, panel, tag,
  visible }` needs no `name =`. Two of a type are named by their roles, as is a field that names
  one (`src`/`dst`, `id = target`): those are written out, by design.
- **Struct literals name every field** (§7), but a field may declare a default, and a literal
  ending in `..` takes the fields it leaves out from theirs: `Stats{ str = 10, .. }` for
  `struct Stats { str: i32, speed: f32 = 1.0, target: ?*T = null }`. Without `..` every field is
  named, defaults or not. A default is a const: numbers, bools, `null`, enum values, unions,
  strings, empty slices (`slice::empty(T){}`), consts, compile-time calls, and structs and
  arrays of those; not a pointer or a function. Give a new field a default where one makes
  sense, so the literals that end in `..` keep compiling. Attributes take `..` too.
- **`mut` fields** are pointers to the caller's place; inside, use them as values (§2, rule 6).
  Pass `&local` (needs `let mut local`). Two `&` of overlapping places in one call are allowed
  where the callee uses them apart (§3.1, rule 8): `free{ &w, d = &w.conversation.d }` is fine if
  `free` doesn't touch `w.conversation.d` through `w`. So pass a part as a `mut` field, not as a
  `*mut` pointer. The callee must be a named function with a body (not a function value or an
  extern fn), and the error says which access of the callee's, where, uses the part both ways.
- **Binding:** `f{ a = 1, _ }` is a bound function (`&fn`) of the fields left (§4, §6). A bound
  function beside a `&` of what it holds is an error (`tick{ &w, engine }` with `engine` bound to
  `&w`): bind where the function is called, in a call that isn't given the place,
  `run{ &vm, engine = call{ &w, _ } }`. A bind beside a `&` of what it doesn't hold is fine, if
  the callee leaves what it holds alone.
- **Argument order:** no argument may change a place that another argument of the same call
  reads or changes (§3, rule 10): `show{ n = s.n, z = bump{ &s } }` is an error. Compute one in a `let` first.
- **Big read-only arguments are passed by reference** (§14, rule 6): a struct, union or array
  over 32 bytes isn't copied, unless a `&` of the same local, or a later argument that calls a
  function, is in the same call. So a big read-only field is cheap.
- **Results must be used** (§11, rule 6): `_ = f{}` to discard. A bare call statement must
  return nothing.
- **No methods,** operator overloading or traits: `list::push{ list = &xs, item }`, not
  `xs.push`. A generic fn may use `==`, `@hash` and `<` (`<=`, `>`, `>=`) on values of its `T`,
  and every use of the fn must then give a type that has them (§9, rule 6): only numbers have
  an order. For another type the fn takes functions (`hash`, `eq`, `less`). Every `@atomic_*`
  works on a generic `T` the same way: each use gives an integer, bool, enum or pointer (an
  integer for `@atomic_add` and `@atomic_subtract`), or the use is the error (§13, Atomics).
- **A keyword can't be a name** (§1, rule 4), and the error says which word it is: name the
  field `kind`, not `type`, and the local `found`, not `match`. `is`, `in`, `at`, `error`,
  `distinct` and `static` are keywords only in their own place, and names everywhere else.
