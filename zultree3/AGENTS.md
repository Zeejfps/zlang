# Working on zultree3

[PLAN.md](PLAN.md) says what is built, the rules it keeps and the steps. This file is how to work.

## Read first

1. `ctxlang/docs/quickref.md`: the language, with a page a topic in `quickref/`, opened when a change is about it.
   `ctxlang/docs/spec.md` for what it leaves out.
2. `kotor/AGENTS.md`: the building and style rules.
3. `ui/AGENTS.md`, for anything that draws. Its rules hold here: units, verbs for function names,
   words as messages, no parsing of ctxlang outside the compiler.
4. The package you change, and zultree2's version of it where there is one. `git/`, `term/`, `diffview/` and `trash/`
   are at the top of the repository, for any program: each has a README.md, and none may name anything of zultree3.

GitBench (`G:/Dev/C#/GitBench`) is the reference for behaviour: `zdev/Zdev.Git/` is its git code,
`GitBench/Features/` its screens, `GitBench/Localization/Strings/en.json` its words. Its comments
record bugs that were hit: read them and keep the fix. Its structure is C#'s; do not copy that.

A screen shows what GitBench's same screen shows, and no more. Read its file before you build one. An
idea of your own goes in your report, not in the app.

A panel's toolbar that has a title at its left has its buttons at the right; one without a title has them at the left,
lined up with what is below them.

## Where

- Work only in the worktree `G:/Dev/zlang-zultree3`. `G:/Dev/zlang` is the owner's checkout: never
  write there.
- Change only the folders your step names. Never change `zultree/`, `zultree2/` or GitBench. Code
  taken from them is copied.
- A bug in the compiler or std: write the smallest program that shows it in your scratch folder,
  work around it, and report it.
- Do not commit, switch branches, stash or reset in this repository. Other agents may be working in
  the same tree: leave files you did not make alone. The coordinator commits.

## Commands

In Git Bash, from the worktree's root:

```
kotor/tools/ctxc check git                     # every error, nothing built: use it while writing
kotor/tools/ctxc check --os linux git          # the same for another system: linux, macos or windows
kotor/tools/ctxc test git                      # a package's tests
kotor/tools/ctxc test git lanes                # the tests whose names contain a word
```

- Search with `git grep`, never `grep -r` from the root: the tree holds very large untracked files.
- Run independent slow commands side by side. Any one test should finish in seconds.
- Test what you changed. Do not run other packages' suites unless your change can break them.

## The one file

The app is one executable with nothing beside it: SDL, FreeType, HarfBuzz and the terminal's library are linked into it,
and the icons' font and the licences are in it (`app/build.ctx`). Its text is in the system's fonts, and it runs the
`git` on PATH. Two scripts get the libraries, once, checked by their checksums:

```
bash term/vt/get_library.sh                                          # the terminal's
bash ui/native/get_libraries.sh                                      # SDL, FreeType and HarfBuzz: about a minute
kotor/tools/ctxc exe zultree3/app -o ui/out/zultree3-one/zultree3.exe    # Windows; elsewhere without .exe
```

- Windows: it needs only Windows' own DLLs (`objdump -p FILE | grep "DLL Name"` lists them). It opens no console. Started
  from a terminal it prints there until its window opens, and the terminal doesn't wait for it.
- Linux: it needs SDL's shared library too, `libSDL2-2.0.so.0`, the system's (`apt install libsdl2-2.0-0`): built without
  the headers of X11, Wayland and the sound servers, SDL would lack them.
- macOS: [MAC.md](MAC.md).
- [LICENSES.txt](LICENSES.txt) has the licences of what is in it, and `zultree3 --licenses` prints them. Whoever changes a
  version in one of the scripts, or adds a library or a font, changes it too.

## On Linux

The Mac's page is [MAC.md](MAC.md). On Ubuntu, from the repository's root:

```
sudo apt install gcc g++ git curl xz-utils libsdl2-2.0-0 xdg-utils
bash term/vt/get_library.sh                    # the terminal's library, built from its source: some minutes, once
bash ui/native/get_libraries.sh                # FreeType and HarfBuzz, built from theirs, once
bash kotor/tools/ctxc test git                 # the tests, as above
bash kotor/tools/ctxc run zultree3/app         # the app
```

- Links open through `xdg-open`, and the folder picker through the desktop's portal or `zenity`.
- Chinese, Japanese and Korean need a font that has them (`fonts-noto-cjk`): without one they are boxes.
- In WSL, work in a copy in Linux's own file system: `/mnt` is slow. `GALLIUM_DRIVER=d3d12` draws on the graphics card,
  and the app's tests need that: drawn by the processor, many windows at once run out of time.

## Tests

- Tests that need a repository make a small one in a temporary folder, with its own name, email and
  dates, and never read or write the user's git settings. They never use a real repository for
  anything that writes, and never the network: a remote is a bare repository in a folder.
- A test never runs the user's Git Credential Manager, not even to list: its accounts are theirs. The
  repositories of `scene` and `demo` have none (`ZULTREE3_GCM=none`). `scene::start` sets the variable of the
  `names` it is given, so here they are always `store::GIT_NAMES`. `fake::start` and `fake::set_up`
  (`git/core/account_test.ctx`) give them the tests' own, `git/fakegcm/`.
- A test skips, and says why, when `git` is not there.
- A terminal in a test runs `term/session/fake`, never the user's shell or profile. A script waits for its screen with
  `await "terminal 1" TEXT` (`app/tour/terminal_test.ctx`).
- What can be clicked is clicked in a script at least once, each part of a row that does something of its own by
  itself (`click "repos/#4/fold"`), not only reached by its keys.
- What draws is tested by script and golden as `ui/tests` does, and by looking at a picture at scale
  1 and 1.5, dark and light.

## Writing

- Solve a problem or leave it out and say why. No "for now" or "later" in code or comments.
- Raise a bound that is in the way rather than squeezing under it. Text and lists that depend on the
  repository (paths, messages, file counts, commits) have no fixed most: they are on the heap.
- A task gets copies and handles (`ctxlang/docs/quickref/tasks.md`). `sync::own` and `#shared` say in a comment who
  owns the memory, and why nobody else uses it meanwhile.
- A state that can't happen can't be written down: an `enum` with fields, not a bag of optionals.
- Git's output is read once, where it comes in, into a type. Nothing after that parses text.

## Reporting

End with: what was built (the public functions, briefly), what was tested with the test command's
last line, anything in the step not done and why, and any language, std or `ui/` problem met.
