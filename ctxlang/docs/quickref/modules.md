# Modules

Folders with an `api.ctx`: what they show and hide. Names and `use` in full. Part of the [quick reference](../quickref.md); §
numbers are sections of [spec.md](../spec.md).

A folder with an `api.ctx` is a **module**: code outside it names only what `api.ctx` declares,
and code inside sees everything. Without one, a folder hides nothing. `api.ctx` is the contract:
fns without bodies, `type Name` for an opaque type, and what is complete without a body
(structs, enums, errors, consts) declared there alone. The module's files define each fn and
opaque type with exactly the api's signature.

<!-- context:
// file: gff/read.ctx
namespace gff {
    struct Gff { size: usize }
    fn read { bytes: []u8 } -> error(bad_magic, truncated)!Gff {
        if bytes.len < 2 { return truncated{ at = bytes.len } }
        if bytes[0] != 'G' { return bad_magic }
        return Gff{ size = bytes.len }
    }
    fn size { g: Gff } -> usize { return g.size }
    fn reads { mut cache: Cache } -> u32 {
        cache.count = cache.count + 1
        return cache.count
    }
}
// file: gff/cache.ctx
namespace gff { capability Cache { static count: u32 } }
// file: gff/main.ctx
fn main {} {}
// file: gff/api.ctx
...
-->
```ctx
// gff/api.ctx
namespace gff {
    type Gff                                            // opaque: held and passed, not looked into
    error bad_magic
    error truncated{ at: usize }
    capability Cache                                    // the module's state: its static is inside
    fn read { bytes: []u8 } -> error(bad_magic, truncated)!Gff   // the errors, written out
    fn size { g: Gff } -> usize
    fn reads { mut cache: Cache } -> u32
}
```

- Every type an api's declaration names is in the api too, in full or as `type Name`.
- A fn that reads files fails with an open set, and its contract says so:
  `-> error(fs::Error, bad_magic)!Gff`. A caller's match on it has an `else`.
- Hidden names are the module's own: two modules may each have a hidden `gff::put_row`.
- A test inside the module's folder tests its internals; one outside sees its api only.
- A parent folder's `api.ctx` re-exports a nested module's names by restating them, or all of
  them with `expose "gff"`; restating a struct as `type Gff` makes it opaque past the parent.
- `ctxc where DIR gff::read` says where a name is declared and where it is visible;
  `ctxc api DIR lib/gff` writes a first `api.ctx` for a folder from what the rest of the
  program uses of it.

## Names and `use`

- **std is the namespace `std`** (§10, std's namespace): `std::io::println`, `std::Io`. A file
  gives itself short names with `use` at its top, before any declaration: `use std::{Io, io}`,
  then `io::println{ &io, s }`. `use std::math as libm` renames, `use std::math::sqrtf` takes a
  fn, `use std::{Io, alloc::Fn}` groups; there is no glob, and a variant isn't a target (its type
  is). A `use` applies to its own file only and declares nothing, in an `api.ctx` too. Its name
  may not be another `use`'s of the file, or a declaration's at the top level or in a namespace
  the file declares into: the error names both and says `as`. A `use` nothing names is an
  error, which `ctxc check --fix` removes. A std name written alone without its `use` is
  unknown, and `ctxc check --fix` adds the `use`, the error's fix.
- A namespace may span files (§10).
