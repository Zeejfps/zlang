# diffview

A list of changed files, and all files of a change under each other, for a program on `ui/`. Namespace `diffview`. It draws what it is given: no git, no files.

## Files

- `core/`: the package. `diff.ctx` reads a unified diff; `view.ctx` draws its rows, in one column or side by side;
  `change_tree.ctx` and `files_view.ctx` are the list of files; `refresh.ctx` keeps places and selections when a diff
  changes; `stack.ctx` is all files of a change in one scroll, each a header over its diff, and what the program calls.
- `core/strings/en.ftl`: its words (Fluent). `core/strings.ctx` is made from them and checked in. After an edit:

  ```
  kotor/tools/ctxc run l10n/tools/strings -- diffview/core/strings diffview/core/strings.ctx diffview::tr
  ```

- `sample/`: all of it in a window of its own, with a made-up change; how to run it is at the top of its `main.ctx`.

## In a program

`build.ctx` adds `diffview/core`, and what it is over: `ui/core`, `ui/widgets`, `ui/code`, `l10n/runtime`, `syntax/core`.
It writes nothing on disk and has no name to be given.

The files of a change (`stack.ctx`, whose top has the loop):

- The view asks for what it is short of: after a frame `list_wanted` has the files whose diffs are wanted, the nearest
  first. `put_file_diff` gives one, `put_file_other` a height for a file that isn't lines, which the program draws.
- It starts no tasks. A diff is read and made ready away from the window's thread: `make_diff_doc`, `read_diff_text` or
  `set_diff_hunks`, `set_new_text` where the file's text was asked for, then `prepare_diff`, all on a DiffDoc that the task
  hands over whole.
- A file by itself, with nothing changed in it: `set_plain_text` in the place of a diff, and `FILE_LOOK` for a view of one
  file without a header.
- What the program draws over all files, and over one file's lines, scrolls with them (`StackOpts.head`, `FileLook.lead`).
- `set_file_look` also says whether parts of a file can be acted on, and why not, which is shown where the buttons would be.
- Give the files in the order of the tree beside it, if there is one.
- `set_diff_marks` says which hunks and lines are on (staged); actions go by it (`DiffAction.of`). `ChangeFile.check` says it
  of a file: a sign at its header's right end with the program's word (`StackOpts.check_label`), and with `FilesOpts.marks` a
  check at the end of its row in the list.

## Tests

```
kotor/tools/ctxc test diffview
```

`zultree/diffview` is an older one, which zultree and zultree2 use.
