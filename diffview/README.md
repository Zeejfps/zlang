# diffview

A diff and a list of changed files, for a program on `ui/`. Namespace `diffview`. It draws what it is given: no git, no files.

## Files

- `core/`: the package. `diff.ctx` reads a unified diff; `view.ctx` shows it, in one column or side by side; `patch.ctx`
  writes the patch of the lines picked; `change_tree.ctx` and `files_view.ctx` are the list of files; `refresh.ctx` keeps
  places and picks when a diff changes.
- `core/strings/en.ftl`: its words (Fluent). `core/strings.ctx` is made from them and checked in. After an edit:

  ```
  kotor/tools/ctxc run l10n/tools/strings -- diffview/core/strings diffview/core/strings.ctx diffview::tr
  ```

- `sample/`: both in a window of their own; how to run it is at the top of its `main.ctx`.

## In a program

`build.ctx` adds `diffview/core`, and what it is over: `ui/core`, `ui/widgets`, `ui/code`, `l10n/runtime`, `syntax/core`.
It writes nothing on disk and has no name to be given.

## Tests

```
kotor/tools/ctxc test diffview
```

`zultree/diffview` is an older one, which zultree and zultree2 use.
