# Building and checking

Build programs, `ctxc check` and its fixes, JSON output, panics and call paths. Part of the [quick reference](../quickref.md); §
numbers are sections of [spec.md](../spec.md).

`ctxc run DIR -- ARGS` builds DIR's `build.ctx` program (or DIR's `.ctx` files, if it has none)
and runs it; `ctxc exe DIR -o OUT.exe` only builds. Big programs compile as parallel C units;
unchanged units are cached. A build program names its sources:

<!-- context:
// file: gffdump/build.ctx
use build::Build
...
// file: gffdump/main.ctx
fn main {} { _ = lib::answer{} }
// file: gffdump/logo.png
(a picture)
// file: lib/lib.ctx
namespace lib { fn answer {} -> i32 { return 42 } }
-->
```ctx
fn build { mut b: Build } {
    let exe = build::exe{ &b, name = "gffdump", root = "." }   // this directory's own .ctx files
    build::add_sources{ &b, exe, dir = "../lib" }             // a directory and all below it
    build::link{ &b, exe, lib = "SDL2" }                      // a C library
    build::embed_file{ &b, exe, name = "LOGO", path = "logo.png" }   // its bytes, as `const LOGO: []u8`
    build::optimize{ &b, exe, level = 2 }                     // optional: -O2
}
```

**Check before you build.** `ctxc check DIR` reports every compile error, of each executable
and its `#test` fns, and builds nothing (§21). Its last line is `check: no errors` or
`check: N errors` (`in M places`, where one message has several, which are listed under it once), with the checks those errors still hold back: fix, and check until it says
`no errors`. An error about two places has the other as a note indented under it (where the
local is declared, the other argument). `--json` on `check`, `run`, `exe` and `test` writes each
error as a JSON object on a line of standard error (`file`, `line`, `column`, `end_line`,
`end_column`, `message`, `notes`), then a `summary` (§21, rules 8 to 11; §20, rule 15).
`ctxc check --os windows DIR` (or `macos`, `linux`) checks it for another system, with that
system's layer of std and `build::os`, from any machine (§21, rule 14).

`ctxc check --fix DIR` makes the edits an error spells out exactly (`m = &movie` for a pun,
`_ = ` for an unused result, `..` for missing fields, `(q + i).*`, a missing `,`, `0..n`: §21,
rule 12), prints each, and checks again; `--fix --dry-run` only prints them. Errors with more
than one way out carry the choices in `--json`'s `fixes` (`"safe":false`), which `--fix` leaves.

A panic prints `file:line:col: panic: message`, and under it its call path, innermost first,
`  at wav::u16_at (wav.ctx:41:17)`, up to `main` or the test fn (§15, Call paths). Builds at
`-O0` and `-O1` and every `ctxc test` build keep the path; at `build::optimize{ level = 2 }` it
needs `build::trace_calls{ &b, exe, on = true }` (a few percent slower).
