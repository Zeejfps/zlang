# git

A repository read and changed through the `git` program. Namespace `git`; it needs git 2.36 or newer. No UI, no
tasks, and nothing kept between calls. It takes only std.

## Files

- `core/`: the package. `run.ctx` runs git; the top of each file says what it has.
  - Reads: status, refs, history in pages and its graph's lanes, commits, diffs, blobs, the operation in progress,
    conflicts, stashes, worktrees, submodules, identity. `folders.ctx`: folders as they are on disk, with what is ignored.
  - Parts of a file: `part.ctx` stages, unstages and discards hunks and lines of the diff from the last commit to the disk,
    whatever of it is staged already, exactly; `uncommitted.ctx` has each changed file once, with what of it is staged.
  - Actions: stage, commit, branch, merge, rebase, reset, stash, tag, fetch, pull, push, clone, worktrees, submodules,
    GitHub accounts (through Git Credential Manager).
  - `settle.ctx` and `leftover.ctx`: what a stopped call, or a crash, leaves half made, and what proves that it is ours.
- `core/scene_test.ctx`: small repositories for tests, a program's too.
- `fakegcm/`: a credential manager for tests, which never run the user's; `fake` in `core/account_test.ctx` sets it up.

## In a program

```
build::add_sources{ &b, exe, dir = "../git/core" }
```

```
const NAMES: git::Names = git::Names{ name = "app", short = "app", manager = "APP_GCM" }

let mut said = git::make_said{ heap = &h, names = NAMES }
defer git::free_said{ said = &said }
defer git::settle{ &proc, &fs, &threads, said = &said }      // after a call that may have been stopped
```

`git::Names` is what the program calls its own, on disk and in the environment:

| Field | Is in |
|---|---|
| `name` | `NAME-git-0.tmp` in the temporary folder; a call's token, `NAME-1a2b-3c4d`, in the file `owner` of a folder of ours and as the reason a new worktree is locked |
| `short` | `.SHORT-1a2b3c`, the folder a clone or a worktree is made in, beside its place; `SHORT-index` in a repository |
| `manager` | the environment variable that names another credential manager, or none |

There is no default. A program keeps its names: under others it doesn't find what it left behind before.

## Tests

```
kotor/tools/ctxc test git             # all
kotor/tools/ctxc test git lanes       # those whose names contain a word
```

They need `git` on PATH and skip without it. They work in the temporary folder, and never read the user's git
settings, repositories, credential manager or network. A program's tests that use `scene::start` or `fake::set_up` give
its own `names`, so that its own variable is the one that is set.
