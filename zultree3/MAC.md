# zultree3 on a Mac

Nothing of zultree3 has ever run on a Mac: not the app, its window, its tests nor its terminal. It was
checked from Windows only (`ctxc check --os macos`, no errors). The compiler and std's own test suite have run on one, but
whether std's `pty` and `watch` were part of that isn't recorded. Of `ui/`, the folder picker, notifications, the clipboard's
pictures, owned windows and following the system's dark or light have never run there either.

## Get what it needs

```
xcode-select --install
brew install sdl2 freetype harfbuzz
```

The first gives the C compiler and git. Then, from the repository's root:

```
bash term/vt/get_library.sh
```

This gets the terminal's library, checks its checksum and puts it in `term/vt/library/macos`. Then:

```
bash ui/native/get_libraries.sh
```

This gets the sources of SDL, FreeType and HarfBuzz, checks them, builds them with Xcode's tools and puts the static
libraries in `ui/native/library/macos`. The app is linked with these; the tests of `ui/` use Homebrew's. Once is enough
for each script.

## Run the tests

From the repository's root. The first command also builds the compiler.

```
bash kotor/tools/ctxc test ctxlang/std/tests pty watch
bash kotor/tools/ctxc test git
bash kotor/tools/ctxc test trash
bash kotor/tools/ctxc test zultree3/store
bash kotor/tools/ctxc test zultree3/work
bash kotor/tools/ctxc test --check-memory zultree3/work quits_in_the_middle
bash kotor/tools/ctxc test diffview
bash kotor/tools/ctxc test term/vt
bash kotor/tools/ctxc test term/session
bash kotor/tools/ctxc test term/view
bash kotor/tools/ctxc test ui/tests/cells
bash kotor/tools/ctxc test ui/tests/input
bash kotor/tools/ctxc test ui/tests/sdl
bash kotor/tools/ctxc test ui/tests/desk
bash kotor/tools/ctxc test ui/tests/shots
bash kotor/tools/ctxc test zultree3/app
```

Look at the line `tests: ... 0 failed`. A line `0 run: the program has no #test fn` comes from a helper program: that is
fine, though the command then ends with exit code 1.

The tests make their own repositories in the temporary folder. They don't use your repositories, git settings or accounts.
The pictures they take are in `ui/out/`.

The app's own tests (`ctxc test zultree3/app`) leave a small file, `c zultree3-discard-….txt`, in your Trash each time:
macOS lets a program delete from there only with Full Disk Access.

## Start the app

On demonstration repositories, with data of its own:

```
bash kotor/tools/ctxc run zultree3/demo -- ui/out/zultree3-demo
bash kotor/tools/ctxc run zultree3/app -- --app-data ui/out/zultree3-demo/app
```

As a program, on your own repositories (it keeps its data in `~/.local/share/zultree3`):

```
bash kotor/tools/ctxc exe zultree3/app -o ui/out/zultree3-mac
ui/out/zultree3-mac
```

That is one file with nothing beside it: it can be copied anywhere and started from any folder. To see that it needs only
macOS' own libraries: `otool -L ui/out/zultree3-mac` should name nothing outside `/usr/lib` and `/System`. If the linking
fails, `link_static` in `ui/native/build/libraries.ctx` has the list of the frameworks SDL needs: it was written from SDL's own
configure script and has never been tried. `zultree3-mac --licenses` prints the licences of what is in it.

## Look at by hand

- The window opens, is sharp on a Retina screen, resizes, and follows the system's dark and light.
- Drag a tab out of the window: it gets a window of its own. Close that one: the tab comes back.
- Ctrl+Shift+T opens a terminal. Type accents and use an input method. The shortcuts are Ctrl, not Command.
  The left Option is Alt there (Option+B goes a word back); the right one types (`@` and `[` on a German keyboard).
- In the terminal: `vim`, `less`, `git log -p`, `git add -p`, `top`. Resize while they run. Ctrl+C, Ctrl+Z and `fg`.
- Copy and paste, inside the app and with another app. Paste several lines.
- Close a terminal, and the app, while a shell runs: it asks. Then look with `ps` that nothing is left.
- `exit` in a shell: the tab says that it ended, with the last words still there.
- Change a file in another program: the app shows it within a second or so.
- Discard an untracked file: macOS asks once whether the app may control Finder, and the file is in the Trash. Say no
  once as well: the file must stay.
- Open from Folder: the folder picker comes as a sheet, and both choosing and Cancel work.
- Ctrl+click a link in a terminal, Open in Terminal, and opening a file and a folder.

If something fails, keep the whole output of the command, and the versions from `sw_vers` and `uname -m`.
