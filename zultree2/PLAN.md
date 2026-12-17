# zultree 2

A way to track and run units of work across repos, built top down, adding only what is needed.

## The unit of work

Everything hangs off one thing: the unit of work.

| Field | What it is |
|---|---|
| repo | the repo it comes from |
| branch and worktree | where its work lives: one unit, one branch, one worktree |
| description | what the work is |
| done | whether it is finished |
| parent and children | a unit can split into smaller units |

The tree is repo, then unit, then child units, then their children. A child unit is a unit with a parent. A child is usually one PR.

## The workflow

Work almost always starts as one large unit. The large unit is split into smaller units, and the smaller units are done.

The agent does the splitting. How the agent does a unit (testing, building, anything else) is up to the agent and is not tracked.

## Done

What done means is up to the user. zultree only knows whether a unit is done, not why.

The user or the agent marks a unit done. The user tells the agent when to do it. For example: done means the unit's PR is merged, and the agent marks the unit done when the user says the PR is merged or when the agent sees it merged.

## Splitting a unit

The agent splits a unit in one of two ways.

1. Split first. The agent splits the unit into children before any work. Each child gets its own branch and worktree.
2. Build, then split. The agent does the work on one branch, then carves it into smaller branches. Each new branch is a child unit that already holds its work. The parent's branch is then only a source and is never merged itself.

Both give the same tree.

## The screen

One tree per repo, one row per unit:

```
zlang
 ├─ ● Threading: general loans          2/4 done   agent: working
 │   ├─ ✓ loan checker                  done
 │   ├─ ✓ &thread fn values             done
 │   ├─ ● std tasks                                agent: working
 │   └─ ○ safe thread::spawn                       no agent
 └─ ○ heap: arena reset                            no agent
kotor
 └─ ● dialog parser                                agent: waiting on you
```

Each row shows:

- whether it is done
- whether an agent is on it now, and whether it needs you
- for a parent, how many of its children are done

## Decisions

These answer the open questions. Each is a proposal until the owner signs it off.

1. One app, no server. The app runs the agents itself. A server can be split out of it later; nothing in the app assumes one.
2. Unit state lives in one store in the app's data folder, not in the worktrees.
3. What done means is a text per repo, the repo's done rule. The agent of every unit in that repo is given it.
4. Nobody marks a parent done but you or its agent. Its row shows when all its children are done.
5. Every unit has a base branch. Split first: each child's base is the parent's base. Build, then split: the agent picks each child's base, so children can be stacked or separate.
6. One agent per unit. The agent is Claude or Codex, picked when the agent is started.
7. The agent splits its unit when you ask it to, with no step for you to accept. The children show up in the tree as it makes them.
8. A unit's branch is `unit/<name>`. Its work is done in a slot of its repo's pool: a worktree in
   `<repo>.pool/<N>`, a folder beside the repo. Slots are kept and reused, so a unit costs no
   checkout and its build output stays.
9. A new unit takes no slot. It takes one when work starts in it (Get worktree, Open folder, Open
   terminal, its agent) and keeps it until it is done or parked. A parked or done unit's changes
   not committed are kept at a hidden ref and come back when it takes a slot again. Nothing parks
   a unit on a timer.
10. No scripts run in slots.

## Programs and packages

```
zultree2/
  PLAN.md
  app/        zultree2, the desktop app
  store/      repos, units and their agents' logs, on disk; no UI
  git/        worktrees, branches and diffs, run through the git program
  slot/       a pool slot's git work: reset, saved changes, safe removal (copied from zultree/server)
  agents/     runs Claude and Codex, turns their output into events (copied from zultree/server)
```

From zultree, used as they are: `ui/` (docking, theme, splitter, several windows), `l10n/`,
`json_gen/`, `md/`, `syntax/`, `image/`, `fakeagent/` for tests.

zultree itself is never changed or tested for zultree2. What zultree2 takes from it is copied into
zultree2/ (zultree/diffview, the diff view and change tree, was moved before this rule and is used
as it is):

- `agents/`: claude.ctx, codex.ctx, approval.ctx, codex_models.ctx and the event types they make
  (from proto/). Without the server's hub: they take output lines and give events.
- The desktop's transcript, composer and approval cards, without `core::client`: each reads what
  it shows from zultree2's store.
- mcp.ctx's MCP handling, without the server's tools.

## MVP

The MVP is milestones 1 to 5. Each step has its own tests and is committed when the owner says so.

### 1. A tracker

1. `store/`: repos (a name and a path), units (title, description, repo, parent, base branch,
   done) and the done rule of each repo, kept in one JSON file and saved on every change.
2. The app window on `ui/desk`: the Units tab and empty unit tabs, docked as in the Focus board.
3. Units tab: Recent (repos with activity in the last 7 days) and All (every repo, folded), a
   tree of units under each repo, two lines a row, done shown by a tick. Done units show by
   default; each unit has its own Hide done children, and each repo one for its units at the top.
4. Add repo (pick a folder that is a git repo), New unit (in a repo, or under a unit), Rename,
   Mark done and Mark open, Delete (asks first).
5. The unit tab: title, description (editable), base branch, and its children with how many are
   done. No transcript yet.
6. The layout and open tabs are saved and opened again.

### 2. Worktrees

1. `git/`: make a branch and worktree from a base, remove a worktree, list changed files and the
   diff against the base, through the git program. (Done: 6ab27bad.)
2. A new unit makes `unit/<name>` from its base and its worktree. The unit tab shows the branch
   and the worktree's path, with Open folder and Open terminal. (Done: 6ab27bad; step 5 replaces
   how the worktree is made.)
3. Mark done removes the worktree and keeps the branch. A worktree with changes not committed
   asks first. (Done: 6ab27bad; step 5 replaces it.)
4. The Changes tab: the change tree and diff view of the focused unit against its base. (Done:
   59de7f5d.)
5. The pool:
   - zultree's slot routines copied into `zultree2/slot/`: reset a slot to a branch keeping
     ignored files (`reset --hard`, `clean -fd`), save a slot's changes to a hidden ref through a
     temporary index and put them back (staged files staged), check that a folder is the repo's
     worktree, remove a slot (links git doesn't track removed first, never `--force` on a slot
     with changes without asking).
   - Each repo has a pool: slots `<repo>.pool/1`, `/2`, ..., how many free slots to keep ready
     (default 1) and the most (default 4), set in a Repo settings dialog. Free slots are made
     ahead of need, one at a time.
   - Get worktree takes a free slot, makes or switches to the unit's branch, and puts back its
     saved changes. No free slot: make one, or, at the most, the dialog offers to park the idle
     unit used longest ago, or make one more.
   - Mark done and Park save the changes to `refs/unit-stash/<name>`, reset the slot, detach it
     and give it back. No question about changes: nothing is lost.
   - The unit tab and its row show the slot, or "Parked" / "No worktree".
   - Worktrees made by step 2 stay where they are and work as before; done or parked, they are
     removed the safe way (links first) and the unit takes pool slots from then on.

### 3. One agent in a unit

1. `agents/` copied from zultree/server, with its tests.
2. Transcript, composer and approval cards copied from zultree/desktop.
3. Start an agent on a unit: Claude or Codex, model, effort and mode, run in the unit's worktree.
   Each process has a task that reads its output and wakes the window, as zultree's do.
4. The agent's events are kept in the unit's log in the store. Closing and opening the app
   resumes the agent's session.
5. The row and the tab show the agent's state: working, needs you (an approval or a question),
   idle, or no agent.
6. The Needs you tab: every approval and question waiting, across repos. Each opens its unit.
7. Stop, and close the agent.

### 4. zultree tools for the agent

1. The app serves MCP on 127.0.0.1 only, on a port it picks, with a token for each agent. Each
   agent is started with it, as zultree's agents are.
2. Tools: `unit_get` (its own unit, its parent and children, its repo's done rule),
   `unit_list` (the repo's units), `unit_done` (marks its own unit or one of its children done).
3. The repo's done rule is editable in a Repo tab, and goes in every agent's brief.

### 5. Splitting

1. `unit_split_first`: makes children under the agent's unit, each from the unit's base, each
   with its branch and worktree.
2. `unit_split_branch`: makes a child from a branch the agent has already made, with its base.
   The child's worktree is made on that branch. The parent is shown as "source only".
3. A Split… button on the unit tab, which sends the agent a message asking it to split.
4. A child can be started with its own agent from the parent's tab or the tree, or by the parent's
   agent (`unit_start`), in the child's own slot.

## After the MVP

- The wide Units tab: the second line of each row becomes columns.
- Pin a repo to Recent.
- Each added line in a parent's diff shows which child got it.
- A server split out of the app, for working from other machines.
