# trash

Moves a file or a folder to the system's trash, or fails and leaves it as it was. Namespace `trash`; it takes only std.

```
try trash::throw_away{ &proc, &fs, heap = &h, path }      // a full path; trash::refused where it can't
try trash::throw_all{ &proc, &fs, heap = &h, paths, tell = note_gone{ _ } }    // many, far sooner than one by one: null, or the place of one it couldn't
```

- Of many, a folder with nothing else in it goes as one, and is one in the trash. On Windows, where the shell takes 0.1 ms
  for each file, one with very many is several, and is gone by and by.
- `tell` is given the places in `paths` of those that are gone, about once a second (`trash::tell_no_one{ _ }`).
- Windows: the shell's recycle bin. What the bin can't take is refused, never deleted.
- Linux: the freedesktop.org trash, in the user's folder or at the top of the file's own file system.
- macOS: Finder is asked. The system asks the user once whether it may.

`core/` has it all but the few calls of Windows that are linked, which are in `windows/`; `posix/` has their names for the
other systems.

## In a program

```
#build::sources{ dir = "../trash/build" }
...
trash_build::add_sources{ &b, exe, dir = "../trash" }
```

## Tests

```
kotor/tools/ctxc test trash
kotor/tools/ctxc test trash throws -- trash      # also puts a file in your own trash
```
