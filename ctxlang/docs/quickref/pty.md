# A program on a terminal

`proc::spawn` gives a program pipes; `pty::spawn` gives it a terminal, as a window that shows a shell does. Part of the
[quick reference](../quickref.md); the rest of `pty`, and what each system does differently, is in
[std/pty.ctx](../../std/pty.ctx).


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
defer pty::close{ &proc, pty }                              // as closing its window: ends what is on it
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
has returned. A program that isn't read waits, and may never end.
`close` leaves what isn't on the terminal running: an editor opened from the shell, or what `nohup` started.
