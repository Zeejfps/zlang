# Capabilities and C

How effects reach a function, C functions and libraries, callbacks, watching a folder, a program on a terminal. Part of the [quick reference](../quickref.md); §
numbers are sections of [spec.md](../spec.md).

`main { mut io: Io, mut fs: Fs, mut mem: Mem, args: Args } -> i32` receives the capabilities;
pass them down to what needs them (`&fs`): a function that prints takes `mut io: Io`. Code
without capabilities is pure. C functions are `extern fn name { ... } -> R` with
`#c_symbol{ name = "..." }`. Each takes a capability field for what it touches, or is `#pure`
(it touches only its arguments and what they point to), or it is an error. std's `math` has
libm's functions, `#pure`; they are the only extern fns a const may call
(`const T: [8]f32 = make_table{}` with `math::cos` in `make_table`), and the const has the bits
the same call gives at run time. A file names it through `use std::math`, or `use std::math as
libm` where the program has a `math` of its own, or as `std::math::cos` (§10, `use`).
C calls a fn through a pointer if it is `#c_callback`, and by name too if it is
`#c_export{ name = "symbol" }`, one or the other (§18, Callbacks).
`#c_link{ lib = "ws2_32" }` on a capability links that library into a program that calls one
of the capability's extern fns, and into no other; `archive = true` links `libLIB.a` by its
path, found in `CTX_LIB_PATH`, the C compiler's paths or `dirs = ["..."]`, and
`framework = true` a macOS framework (§18, Extern functions, rule 11).

## Watching a folder

<!-- context:
use std::{Fs, watch}
fn refresh { path: []u8 } {}
fn follow { mut fs: Fs, path: []u8 } -> ! {
    ...
}
fn main {} {}
-->
```ctx
let w = try watch::open{ &fs, path, options = watch::Options{ below = true, .. } }   // skip_paths, skip_names: folders left out
defer watch::close{ &fs, watch = w }
while true {
    for change in try watch::read{ &fs, watch = w } {          // waits; a cancel or a deadline stops it
        match change {
            made{ path } | changed{ path } | removed{ path } | renamed{ path } => { refresh{ path } }
            lost => { refresh{ path } }                         // too much happened: look at everything again
        }
    }
}
```

It fails with `fs::not_found` once the folder is gone. What each system tells of differs
([std/watch.ctx](../../std/watch.ctx)), so look at what is at the path. `watch::read`'s changes live until the
next read.

## A program on a terminal

`proc::spawn` gives a program pipes; `pty::spawn` gives it a terminal, as a window that shows a shell does.

<!-- context:
use std::{Proc, pty}
fn show { bytes: []u8 } {}
fn run_shell { mut proc: Proc, folder: []u8 } -> !i32 {
    ...
}
fn main {} {}
-->
```ctx
let env: [1][]u8 = ["TERM=xterm-256color"]
let options = pty::Options{ env = env[..], dir = folder, size = pty::Size{ columns = 120, rows = 40, .. }, .. }
let pty = try pty::spawn{ &proc, argv = ["bash"], options }
defer pty::close{ &proc, pty }                              // ends all that still runs on it
_ = try pty::write{ &proc, pty, bytes = "make test\r" }     // as typed: Enter is \r, Ctrl-C is \x03
try pty::resize{ &proc, pty, size = pty::Size{ columns = 80, rows = 24, .. } }
let mut buf: [16384]u8
while true {
    let n = try pty::read{ &proc, pty, into = buf[..] }     // waits; a cancel or a deadline stops it, losing nothing
    if n == 0 { break }                                     // nobody holds the terminal any more
    show{ bytes = buf[..n] }
}
return try pty::wait{ &proc, pty }                          // the exit code
```

Several tasks may use one `Pty` at once, one in `read` and another in `write`, but `close` comes after every other call
has returned. A program that isn't read waits, and may never end. What each system does differently is in
[std/pty.ctx](../../std/pty.ctx).
