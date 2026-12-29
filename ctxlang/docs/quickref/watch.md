# Watching a folder

What changes in a folder, as it does. Part of the [quick reference](../quickref.md); the rest of `watch` is in
[std/watch/watch.ctx](../../std/watch/watch.ctx).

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

It fails with `fs::not_found` once the folder is gone. What each system tells of differs, so look at what is at
the path. `watch::read`'s changes live until the next read.

A `watch::Watch` is a handle: give it to a task as it is, `run = follow{ &fs, watch = w, _ }`. One task reads it at a
time, and whoever opened it closes it once that task has ended: a read after the close, or a close during a
read, panics.
