### zultree2's words (the desktop app): the build makes strings.ctx of this file and its
### translations (l10n/build/generate.ctx says how).

# The main window's title: the program's name.
window-title = zultree2

## The menus.
menu-file = File
menu-view = View
menu-quit = Quit
menu-add-repo = Add repo…

## The panels' tabs.
tab-units = Units
tab-changes = Changes

## Units: the repos and their units.
units-filter = Filter units
# The two groups: repos with activity in the last 7 days, and every repo.
units-recent = Recent
units-all = All
# Recent with no repo active in the last 7 days.
units-recent-none = Nothing in the last 7 days
units-no-repos = No repos yet
# A repo with no unit.
units-no-units = No units yet
units-no-match = No unit matches
# The row in place of the done children a unit's switch (or a repo's) leaves out, and its tooltip:
# a click shows them again.
# @arg count: i64
units-done-hidden = { $count } done hidden
units-done-hidden-tip = Show them again
# A repo's count of open units, in its row's tooltip.
# @arg count: i64
units-open-count = { $count ->
    [one] one open unit
   *[other] { $count } open units
}
# A parent's children done of all of them, in its row ("2/4").
# @arg done: i64
# @arg count: i64
unit-children-done = { $done }/{ $count }
# After a unit's branch on its row: how many files its worktree changed against its base, as the
# Changes tab last listed them.
# @arg count: i64
unit-changed-files = · { $count ->
    [one] { $count } file
   *[other] { $count } files
}
# After a unit's branch on its row, and on its tab: where its work is. A slot of its repo's pool
# ("pool/2"); its own worktree (made before pools); none, its changes kept (parked); or none.
# @arg n: i64
unit-slot = pool/{ $n }
unit-legacy-worktree = own worktree
unit-parked = Parked
# The foot's button, and a repo row's + and its tooltip.
units-add-repo = Add repo…
# @arg name: []u8
units-new-unit-tip = New unit in { $name }
# A repo's context menu.
repo-menu-new-unit = New unit…
repo-menu-rename = Rename…
repo-menu-settings = Repo settings…
# A repo's row, when a slot of its pool is broken: the mark's tooltip.
repo-broken-slot = A slot of its pool is broken: Repo settings says why
# A check item: the repo's done units at the top left out.
repo-menu-hide-done = Hide done units
repo-menu-remove = Remove…
# A unit's menu: its row's context menu, and its tab's "…".
unit-menu-new-child = New child unit…
unit-menu-rename = Rename…
unit-menu-park = Park
unit-menu-delete = Delete…
# A check item in a unit's row's context menu: its done children left out.
unit-menu-hide-done = Hide done children
# A unit's title shown when it has none.
unit-untitled = Untitled

## The unit group with no tab.
group-no-unit = No unit open
group-no-unit-hint = Pick a unit in Units

## A unit's tab.
unit-description = Description
unit-description-hint = What the work is…
unit-mark-done = Mark done
unit-mark-open = Mark open
# The tab's "…" button's tooltip.
unit-more = More
unit-edit-base = Change the base branch
unit-children = Children
# @arg done: i64
# @arg count: i64
unit-children-count = { $done } of { $count } done
unit-no-children = No child units
# The switch beside Children, and its tooltip.
unit-hide-done = Hide done
unit-hide-done-tip = Leave out the children that are done
unit-new-child = New child unit…
# The unit is no longer in the store.
unit-gone = This unit was deleted
# The unit's branch and worktree: the buttons beside its folder, and what shows when it has none
# (an open unit offers to get one from its repo's pool).
unit-open-folder = Open folder
unit-open-terminal = Open terminal
unit-no-worktree = No worktree
unit-get-worktree = Get worktree
unit-park = Park
unit-park-tip = Keep its changes not committed at a hidden ref, and give its slot back to the pool
# A done unit's branch, which stays when its worktree is removed.
# @arg branch: []u8
unit-branch-kept = Its branch { $branch } stays.
# A parked unit's changes not committed, kept at its hidden ref until it gets a worktree again:
# its line (the ref), and its tooltip.
# @arg ref: []u8
unit-parked-ref = at { $ref }
# @arg ref: []u8
unit-parked-at = Its changes not committed are kept at { $ref }, and come back when it gets a worktree.

## The dialogs' buttons.
button-cancel = Cancel
button-add = Add
button-create = Create
button-save = Save
button-delete = Delete
button-remove = Remove
button-get-worktree = Get worktree
button-park-it = Park it
button-one-more = One more slot
button-remove-anyway = Remove anyway
button-delete-anyway = Delete anyway
button-forget = Forget it

## git's work, in a dialog's status line.
work-working = Working…
# What git said when it failed.
# @arg said: []u8
work-git-said = git: { $said }
work-no-git = git was not found. Install it, or put it on PATH, and try again.
# After a store's error, when what git did was taken back.
work-taken-back = What git did was taken back
# A unit's folder that git lists as no worktree of the repo on the unit's branch.
# @arg path: []u8
work-not-worktree = { $path } is not this unit's worktree (or it is on another branch): nothing was removed. Forget it to drop the folder from the unit and keep its files.

## Add repo.
add-repo-title = Add a repo
add-repo-folder = Folder
add-repo-folder-hint = C:/src/my-repo, /home/me/my-repo…
add-repo-browse = Browse…
add-repo-browse-title = Choose the repo's folder
add-repo-name = Name
add-repo-text = A repo is a folder git keeps, with a .git in it. Its name is the folder's unless you type another.
add-repo-not-absolute = Give the folder's whole path, from its drive or from /.
# @arg path: []u8
add-repo-not-found = There is no folder at { $path }.
# @arg path: []u8
add-repo-not-folder = { $path } is a file, not a folder.
# @arg path: []u8
add-repo-not-git = { $path } is not a git repo: it has no .git.
# @arg name: []u8
add-repo-there = That folder is added already, as { $name }.
add-repo-no-name = A repo needs a name.
# @arg name: []u8
# @arg path: []u8
add-repo-ready = Adds { $name }, the repo at { $path }.

## New unit.
new-unit-title = New unit
new-child-title = New child unit
new-unit-name = Title
new-unit-name-hint = What the work is, in a few words
new-unit-base = Base branch
# @arg repo: []u8
new-unit-repo-text = A unit of { $repo }. Its work starts from the base branch.
# @arg parent: []u8
new-unit-child-text = A child of “{ $parent }”. Its work starts from the base branch.
new-unit-no-title = A unit needs a title.
new-unit-no-base = A unit needs a base branch.
# The branch a new unit takes, and where its work will be, each a label and its value.
new-unit-branch = Branch
new-unit-folder = Folder
new-unit-worktree = Worktree
# Where a new unit's work will be: no folder yet.
# @arg repo: []u8
new-unit-worktree-pool = A slot of { $repo }'s pool, when work starts in it

## Mark done and Park, for a unit with a worktree.
mark-done-title = Mark done
park-title = Park
# A unit in a slot of the pool.
# @arg title: []u8
# @arg branch: []u8
# @arg ref: []u8
mark-done-slot-text = Marking “{ $title }” done parks it: its changes not committed are kept at { $ref }, and its slot goes back to the pool. Its branch { $branch } stays.
# @arg title: []u8
# @arg ref: []u8
park-slot-text = Parking “{ $title }” keeps its changes not committed at { $ref }, and gives its slot back to the pool. Get worktree brings them back.
# A unit in its own worktree, made before pools.
# @arg title: []u8
# @arg branch: []u8
mark-done-text = Marking “{ $title }” done removes its worktree. Its branch { $branch } stays.
# @arg title: []u8
# @arg branch: []u8
park-legacy-text = Parking “{ $title }” removes its own worktree, made before pools. Its branch { $branch } stays, and it takes a slot of the pool from then on.
# The worktree has changes not committed: the question.
# @arg count: i64
mark-done-changes = { $count ->
    [one] One file in the worktree has changes not committed. Remove it anyway? They are lost.
   *[other] { $count } files in the worktree have changes not committed. Remove it anyway? They are lost.
}

## Rename, and a unit's base branch.
rename-unit-title = Rename unit
rename-unit-label = Title
rename-unit-hint = The title the unit is listed by.
rename-unit-empty = A unit needs a title.
rename-repo-title = Rename repo
rename-repo-label = Name
rename-repo-hint = The name the repo is listed by. Its folder stays as it is.
rename-repo-empty = A repo needs a name.
base-title = Change the base branch
base-label = Base branch
base-hint = The branch the unit's work starts from and is compared with.
base-empty = A unit needs a base branch.

## Delete a unit, remove a repo.
delete-unit-title = Delete unit
# @arg title: []u8
# @arg count: i64
delete-unit-text = { $count ->
    [0] Delete “{ $title }”? This can't be undone.
    [one] Delete “{ $title }” and the unit under it? This can't be undone.
   *[other] Delete “{ $title }” and the { $count } units under it? This can't be undone.
}
# After delete-unit-text, when the units deleted have worktrees of their own (made before pools).
# @arg count: i64
delete-unit-worktrees = { $count ->
    [one] Its worktree is removed too; its branch stays.
   *[other] Their { $count } worktrees are removed too; their branches stay.
}
# After delete-unit-text, when the units deleted hold slots of the pool (`ref`: the hidden ref of
# the one, when there is one).
# @arg count: i64
# @arg ref: []u8
delete-unit-slots = { $count ->
    [one] Its slot goes back to the pool; its changes not committed are kept at { $ref }, and its branch stays.
   *[other] Their { $count } slots go back to the pool; their changes not committed are kept at their hidden refs, refs/unit-stash/…, and their branches stay.
}
# The worktrees have changes not committed: the question.
# @arg count: i64
delete-unit-changes = { $count ->
    [one] One file in its worktrees has changes not committed. Delete anyway? They are lost.
   *[other] { $count } files in its worktrees have changes not committed. Delete anyway? They are lost.
}
remove-repo-title = Remove repo
# @arg name: []u8
# @arg count: i64
remove-repo-text = { $count ->
    [0] Remove { $name } from zultree? Its folder and files are not touched.
    [one] Remove { $name } and its unit from zultree? Its folder and files are not touched.
   *[other] Remove { $name } and its { $count } units from zultree? Its folder and files are not touched.
}

## Get worktree: a slot of the repo's pool for a unit.
get-title = Get worktree
# @arg title: []u8
# @arg repo: []u8
get-text = “{ $title }” takes a slot of { $repo }'s pool: its branch is checked out there, and its saved changes put back.
# Open folder or Open terminal of a unit with no worktree.
# @arg title: []u8
# @arg repo: []u8
get-open-text = “{ $title }” has no worktree. To open its folder, it takes a slot of { $repo }'s pool first.
# The pool has its most slots, none free.
# @arg repo: []u8
# @arg most: i64
# @arg other: []u8
get-full = { $repo }'s pool has its most slots ({ $most }), and none is free. Park “{ $other }”, the unit that used its slot longest ago, to take its slot; or make one more slot past the most.
# @arg repo: []u8
# @arg most: i64
get-full-none = { $repo }'s pool has its most slots ({ $most }), and none is free or can be parked. Make one more slot past the most?
# The worktree is ready, but its saved changes did not go back as they were.
# @arg files: []u8
# @arg ref: []u8
get-conflict = The worktree is ready, but its saved changes conflict with its branch, in { $files }. They stay at { $ref }.
# @arg ref: []u8
get-moved = The worktree is ready. Its branch moved since it was parked, so its saved changes went back unstaged; as they were saved, they stay at { $ref }.

# Why a slot is broken: its folder was gone when its unit was parked.
slot-folder-gone = its folder is gone
# No number is left for a new slot (they go to 1000).
slot-none-left = The pool has no number left for a new slot: remove some in Repo settings.

## Repo settings: its pool.
# @arg name: []u8
repo-settings-title = Repo settings: { $name }
repo-settings-ready = Free slots kept ready
repo-settings-most = Most slots
repo-settings-slots = Slots
repo-settings-no-slots = No slots yet
repo-settings-free = Free
# @arg title: []u8
repo-settings-held = Held by “{ $title }”
# @arg why: []u8
repo-settings-broken = Broken: { $why }
# The removal of a slot, in its row's tooltip.
repo-settings-remove-tip = Remove this slot's worktree
# @arg repo: []u8
repo-settings-text = Slots are worktrees beside { $repo }, in its .pool folder, made ahead of need one at a time while fewer than the ready ones are free. A broken slot is never handed out, and none are made while one is there: remove it.
repo-settings-bad-numbers = Give whole numbers: at least 1 slot at most, at most 1000, and no more kept ready than that.
# @arg slot: []u8
# @arg count: i64
repo-settings-changes = { $count ->
    [one] { $slot } has one file with changes not committed. Remove it anyway? It is lost.
   *[other] { $slot } has { $count } files with changes not committed. Remove it anyway? They are lost.
}

## What went wrong, in the bar under the menus.
problem-store = Couldn't save the units
problem-settings = Couldn't save the settings
problem-git-busy = git is still working on another unit: try again when it is done
problem-open-folder = Couldn't open the folder
problem-open-terminal = Couldn't open a terminal
problem-dismiss = Dismiss

## Changes: the followed unit's worktree against its base.
changes-no-unit = No unit open
changes-no-worktree = No worktree
changes-parked = Parked: get a worktree to see changes
# What the files are against: the unit's base branch.
# @arg base: []u8
changes-against = Against { $base }
# @arg base: []u8
changes-none = No changes against { $base }
# @arg count: i64
changes-count = { $count ->
    [one] { $count } file
   *[other] { $count } files
}
changes-refresh-tip = List the changes again
changes-view-list-tip = The files as a list, each with its folder
changes-view-tree-tip = The files as a tree of their folders
changes-pick-file = Pick a file above.
changes-diff-reading = Reading the diff…
changes-added = A new file.
changes-deleted = The file was deleted.
changes-binary = A binary file: there are no lines to show.
changes-no-lines = No lines changed.
# A list or a diff refused: the unit's folder is no worktree of its repo on its branch.
changes-not-worktree = This folder isn't this unit's worktree (git lists none there on its branch), so nothing of it is shown.
# After a file's name, for a file git does not keep (yet); and in its diff's head.
changes-untracked = untracked
slot-on = This slot is on { $branch }
slot-on-detached = This slot's HEAD is detached, on no branch
# @arg n: i64
slot-on-unit = (unit { $n }'s branch)
slot-on-short = on { $branch }
# @arg n: i64
slot-on-short-unit = on unit { $n }'s branch
slot-on-short-detached = HEAD detached
slot-on-tip = It isn't on this unit's branch, { $branch }: something switched it. Changes lists its changes against { $base } all the same.
slot-give = Give this slot to “{ $title }”
slot-give-tip = “{ $title }” takes this slot as it is, its files untouched; this unit is left with no slot. Idle agents of the two are closed first.
problem-give-pending = The slot can't change hands now: one of the two units is being parked, marked done, deleted or started
changes-untracked-note = A new file git does not keep yet.
problem-agent = Couldn't keep the unit's agent

# @arg actions: []u8
approval-actions = Codex reads it as:
    { $actions }
approval-allow-always = Allow for this agent
approval-allow-once = Allow once
# Allow once where the answer also lets Codex write anywhere under a folder from then on.
# @arg root: []u8
approval-allow-once-root-tip = Allow this edit, and let Codex write anywhere under { $root } from now on, without asking
approval-allow-once-tip = Allow it this one time
# What allowing for this agent allows, exactly ($kind: command, command_exact, file_edit, or
# tool), with the tool's name; its patterns follow, a line each.
# @arg kind: []u8
# @arg tool: []u8
approval-always-head = { $kind ->
    [command] From now on, this agent in this unit runs { $tool } commands that start with these words without asking, when they are plain words only (letters, digits, spaces and . _ / : @ + = -); any other command is asked about again:
    [command_exact] From now on, this agent in this unit runs this exact { $tool } command without asking, written exactly so (it isn't plain words, so only itself):
    [file_edit] From now on, this agent in this unit edits files like these without asking, with any edit tool, inside its slot:
   *[tool] From now on, this agent in this unit uses this tool without asking, with any input:
}
# Why Allow for this agent can't be given ($why: plan, sub_agent, network, command_input, root,
# or other): it is asked every time.
# @arg why: []u8
approval-always-never = { $why ->
    [plan] A plan is approved one at a time.
    [sub_agent] A sub-agent's request is asked about every time.
    [network] Reaching a network host is asked about every time.
    [command_input] Typing into a running command is asked about every time.
    [root] Leave to write anywhere under a folder is asked about every time.
   *[other] The app makes no rule of this request: it is asked about every time.
}
# How it was answered ($answer: once, always, deny, rule, cancelled).
approval-answered = { $answer ->
    [once] Allowed once
    [always] Allowed for this agent
    [deny] Denied
    [rule] Allowed without asking: an earlier "Allow for this agent" covers it
    [cancelled] Cancelled: the turn or the agent ended before an answer
   *[other] Answered
}
# Who asks ($who: the agent, as entry-agent names it) and what for ($kind: command, file_edit,
# mcp, plan, other, network, command_input), with the tool.
# @arg who: []u8
# @arg kind: []u8
# @arg tool: []u8
approval-asks = { $kind ->
    [command] { $who } wants to run a command
    [file_edit] { $who } wants to edit files
    [mcp] { $who } wants to use { $tool }
    [plan] { $who }'s plan is ready
    [network] { $who } wants to reach a network host
    [command_input] { $who } wants to type into a running command
   *[other] { $who } wants to use { $tool }
}
# The bar over the composer while an approval waits and its card is out of view: what the oldest
# asks for, how many more wait, and the button that brings it into view with the keys.
# @arg what: []u8
# @arg more: i64
approval-bar-more = { $what } · { $more } more waiting
approval-bar-show = Show
approval-bar-show-tip = Scroll to the waiting approval and give it the keys
# Allowed by the agent's run because the agent's mode ($name) doesn't ask for it.
# @arg name: []u8
approval-by-mode = Allowed without asking: the agent's mode, { $name }, doesn't ask for this
# Why it was cancelled ($cancel: stop, turn_ended, process_ended, closed, withdrawn, or
# other).
# @arg cancel: []u8
approval-cancelled = { $cancel ->
    [stop] Cancelled: the turn was stopped
    [turn_ended] Cancelled: the agent's turn ended before an answer
    [process_ended] Cancelled: the agent's process ended before an answer
    [closed] Cancelled: the agent was closed before an answer
    [withdrawn] Withdrawn: the agent took its request back
   *[other] Cancelled: the turn or the agent ended before an answer
}
approval-close = Cancel
# What Allow for this agent would allow from then on, said on a waiting card over its buttons
# ($kind as approval-always-head's); the patterns follow, a line each.
# @arg kind: []u8
# @arg tool: []u8
approval-covers = { $kind ->
    [command] Allow for this agent would also cover { $tool } commands that start with these words and are plain words only (letters, digits, spaces and . _ / : @ + = -); one with quotes, a pipe or anything else is asked about again:
    [command_exact] Allow for this agent would cover this exact command only, written exactly so (it isn't plain words):
    [file_edit] Allow for this agent would also cover edits of files like these, inside the slot:
   *[tool] Allow for this agent would cover this tool with any input:
}
# Where a Codex command runs, and how Codex itself reads it (a command a line).
# @arg cwd: []u8
approval-cwd = In { $cwd }
# @arg message: []u8
approval-denied-with = Denied: { $message }
approval-deny = Deny…
approval-deny-hint = Why, for the agent (optional)
approval-deny-hint-codex = Codex isn't told why: it takes no message with a refusal
# Codex's deny field: what is typed is kept in the unit's log, not sent.
approval-deny-hint-log = A note for the unit's log (optional)
approval-deny-send = Deny
approval-deny-tip = Deny, with a message for the agent if you like
# A button's key, on a line of its own in its tooltip.
# @arg keys: []u8
approval-keys = Key: { $keys }
approval-not-told = (Codex takes no message with a refusal: it wasn't told why.)
# A plan's card: approved, the agent goes on in the mode picked from the menu; or not.
approval-plan-approve = Approve…
approval-plan-approve-tip = Approve the plan; the agent goes on in the mode you pick
# @arg name: []u8
approval-plan-approved = Approved; the agent goes on in { $name }
# @arg name: []u8
approval-plan-in = Approve, then { $name }
approval-plan-keep = Keep planning…
approval-plan-keep-send = Keep planning
approval-plan-keep-tip = Keep the agent planning, with what to change if you like
approval-plan-kept = Kept planning
# @arg message: []u8
approval-plan-kept-with = Kept planning: { $message }
# What allowing a request with a folder (Codex's grantRoot) also does, always shown on its card.
# @arg root: []u8
approval-root = Allowing this also lets Codex write anywhere under { $root } from now on, without asking.
# How it was answered in a few words, on an answered card's line ($answer: once, always, rule,
# mode and plan_approved with the mode's $name, deny, plan_kept, stop, turn_ended, process_ended,
# closed, withdrawn, cancelled).
# @arg answer: []u8
# @arg name: []u8
approval-short = { $answer ->
    [once] Allowed once
    [always] Allowed for this agent
    [rule] Allowed by an earlier allow
    [mode] Allowed by { $name } mode
    [deny] Denied
    [plan_approved] Approved, then { $name }
    [plan_kept] Kept planning
    [stop] Cancelled by a Stop
    [turn_ended] Cancelled: the turn ended
    [process_ended] Cancelled: the agent's process ended
    [closed] Cancelled: the agent was closed
    [withdrawn] Withdrawn
   *[cancelled] Cancelled
}
# The link from a card to the tool call it asks about, and its tooltip.
approval-show-call = Show the call
approval-show-call-tip = Open the tool call this approval is for
# A sub-agent of the agent asks, not the agent itself.
# @arg who: []u8
approval-sub-agent = { $who }'s sub-agent
# Why the agent asks, in its own words.
# @arg why: []u8
approval-why = It says: { $why }
# @arg hours: i64
# @arg minutes: []u8
duration-hours = { $hours }h { $minutes }m
# @arg minutes: i64
# @arg seconds: []u8
duration-minutes = { $minutes }m { $seconds }s
# How long a turn took, short ($seconds and $minutes after the first unit: two digits).
# @arg seconds: i64
duration-seconds = { $seconds }s
# An agent's text: the unit's agent ($agent: claude or codex).
entry-agent = { $agent ->
    [codex] Codex
   *[claude] Claude
}
# An agent's mode in a unit of several: what it is, and whose ($who: the agent, as entry-agent or
# entry-agent-number names it, or its name).
# @arg what: []u8
# @arg who: []u8
entry-by = { $what } · { $who }
# A transcript's line where the agent's mode is set: as the agent starts, and when it changes.
# @arg name: []u8
# @arg tip: []u8
entry-mode-text = Mode: { $name }. { $tip }.
# A thinking's row: its words once whole, and while they come.
entry-reasoning = Reasoning summary
entry-reasoning-running = Thinking…
# Your message, under it: while it waits for the agent's turn, with the button that takes it
# out; and once it was taken out (or dropped) without running.
entry-waiting = Waiting for the agent
entry-you = You
# How the turn stands, right of the heading ($state: running, interrupted, failed).
group-state = { $state ->
    [running] Running
    [interrupted] Interrupted
   *[failed] Failed
}
# A mode's name ($mode: ask, auto_edit, full, plan).
mode-name = { $mode ->
    [ask] Ask
    [auto_edit] Auto-edit
    [full] Full
    [plan] Plan
   *[other] Unknown
}
# What a mode asks before.
mode-tip = { $mode ->
    [ask] Asks before every edit and command
    [auto_edit] Asks before commands only
    [full] Asks before nothing
    [plan] Only reads, and writes a plan to approve
   *[other] A mode this app doesn't know
}
# @arg count: i64
steps-agents = { $count ->
    [one] ran { $count } sub-agent
   *[other] ran { $count } sub-agents
}
# @arg count: i64
steps-agents-first = { $count ->
    [one] Ran { $count } sub-agent
   *[other] Ran { $count } sub-agents
}
# @arg count: i64
steps-answers = { $count ->
    [one] answered { $count } approval
   *[other] answered { $count } approvals
}
# @arg count: i64
steps-answers-first = { $count ->
    [one] Answered { $count } approval
   *[other] Answered { $count } approvals
}
# @arg count: i64
steps-commands = { $count ->
    [one] ran { $count } command
   *[other] ran { $count } commands
}
# @arg count: i64
steps-commands-first = { $count ->
    [one] Ran { $count } command
   *[other] Ran { $count } commands
}
# @arg count: i64
steps-denied = { $count } denied
# @arg count: i64
steps-edits = { $count ->
    [one] edited { $count } file
   *[other] edited { $count } files
}
# @arg count: i64
steps-edits-first = { $count ->
    [one] Edited { $count } file
   *[other] Edited { $count } files
}
# How many steps failed, and how many were denied, after the line, in their colours.
# @arg count: i64
steps-failed = { $count } failed
# Two phrases joined.
# @arg said: []u8
# @arg more: []u8
steps-join = { $said }, { $more }
# @arg count: i64
steps-reads = { $count ->
    [one] read { $count } file
   *[other] read { $count } files
}
# @arg count: i64
steps-reads-first = { $count ->
    [one] Read { $count } file
   *[other] Read { $count } files
}
# The step in progress while the turn runs, in place of the line: what it does and what to
# ($kind: command, file_read, file_edit, search, web, sub_agent, thinking, asking; any other tool
# by its $title).
# @arg kind: []u8
# @arg title: []u8
# @arg summary: []u8
steps-running = { $kind ->
    [command] Running { $summary }…
    [file_read] Reading { $summary }…
    [file_edit] Editing { $summary }…
    [search] Searching { $summary }…
    [web] Fetching { $summary }…
    [sub_agent] Running a sub-agent: { $summary }…
    [thinking] Thinking…
    [asking] Waiting for your approval: { $summary }
   *[other] Using { $title }…
}
# @arg count: i64
steps-searches = { $count ->
    [one] searched once
   *[other] searched { $count } times
}
# @arg count: i64
steps-searches-first = { $count ->
    [one] Searched once
   *[other] Searched { $count } times
}
steps-thought-first = Thought
# The foldout's tooltip.
steps-tip = Show or hide each step
# @arg count: i64
steps-tools = { $count ->
    [one] used { $count } tool
   *[other] used { $count } tools
}
# @arg count: i64
steps-tools-first = { $count ->
    [one] Used { $count } tool
   *[other] Used { $count } tools
}
# @arg count: i64
steps-web = { $count ->
    [one] fetched { $count } page
   *[other] fetched { $count } pages
}
# @arg count: i64
steps-web-first = { $count ->
    [one] Fetched { $count } page
   *[other] Fetched { $count } pages
}
# A long output cut short: how many of its lines show.
# @arg shown: i64
# @arg lines: i64
tool-clipped = Showing { $shown } of { $lines } lines
# A long output cut inside a line: how many of its bytes show.
# @arg shown: i64
# @arg bytes: i64
tool-clipped-bytes = Showing { $shown } of { $bytes } bytes
# A command that failed, with its exit code.
# @arg code: i64
tool-exit = Failed, exit code { $code }
# The heading as one line, for a copy and for the accessibility tree.
# @arg title: []u8
# @arg summary: []u8
# @arg state: []u8
tool-head = { $title } { $summary } ({ $state })
tool-input = Input
# $kind: command, file_edit, file_read, search, web, sub_agent; any other is named by its tool.
tool-kind = { $kind ->
    [command] Command
    [file_edit] Edit
    [file_read] Read
    [search] Search
    [web] Web
    [sub_agent] Sub-agent
   *[other] Tool
}
tool-no-output = No output.
tool-no-output-yet = No output yet.
# How a tool call came out, on the right of its row ($state: as tool-state's).
tool-outcome = { $state ->
    [running] running
    [done] done
    [failed] failed
    [denied] denied
    [interrupted] interrupted
    [asking] waiting for you
   *[other] ended
}
# A command's exit code.
# @arg code: i64
tool-outcome-exit = exit { $code }
# How many lines a search found.
# @arg hits: i64
tool-outcome-hits = { $hits ->
    [one] { $hits } hit
   *[other] { $hits } hits
}
# How many lines a read gave back.
# @arg lines: i64
tool-outcome-lines = { $lines ->
    [one] { $lines } line
   *[other] { $lines } lines
}
tool-output = Output
tool-show-all = Show all
tool-show-less = Show less
# How it stands ($state: running, done, failed, denied, interrupted: its turn ended first).
tool-state = { $state ->
    [running] Running
    [done] Done
    [failed] Failed
    [denied] Denied
    [interrupted] Interrupted
    [asking] Waiting for your approval
   *[other] Ended
}
# The tool's name as the agent gave it, in the heading's tooltip.
# @arg name: []u8
tool-tip = { $name }: show its input and output
transcript-empty = Nothing yet.
# The button over the transcript's bottom while it is scrolled up.
transcript-latest = Latest
transcript-latest-tip = Go to the end of the transcript and follow it again
# An interrupted turn's button: a message to its agent ($who) that it goes on.
# @arg who: []u8
turn-continue = Continue with { $who }
# The message Continue sends.
turn-continue-message = Continue where you stopped.
turn-continue-tip = Send the agent a message to go on where it stopped
# What a turn cost, in US dollars.
# @arg cost: f64
turn-cost = ${ NUMBER($cost, minimumFractionDigits: 2, maximumFractionDigits: 2) }
# When a turn started, on another day than today: its month ($month: jan to dec), its day and its
# time ($time: "10:42").
# @arg day: i64
# @arg time: []u8
turn-date = { $month ->
    [jan] Jan
    [feb] Feb
    [mar] Mar
    [apr] Apr
    [may] May
    [jun] Jun
    [jul] Jul
    [aug] Aug
    [sep] Sep
    [oct] Oct
    [nov] Nov
   *[dec] Dec
} { $day }, { $time }
# A turn's start: its number, small, over your message.
# @arg turn: i64
turn-label = Turn { $turn }
# A turn's divider before its checkpoint is in: its number and how it ended.
# @arg turn: i64
turn-line = Turn { $turn }{ $end ->
    [done] {""}
    [interrupted] {" "}interrupted
    [failed] {" "}failed
   *[other] {" "}ended
}
turn-pick-model = Pick a model
turn-pick-model-tip = Open the agent's model menu in the composer
turn-reuse = Reuse the message
turn-reuse-tip = Put the message that started this turn back in the composer
# A turn's tokens, short ("72k", "1.2k").
# @arg input: []u8
# @arg output: []u8
turn-tokens = { $input } in, { $output } out
composer-close-tip = Close agent: its process ends (its turn stopped first). Its transcript stays, and your next message starts it again, in the same session.
composer-resume-hint = No process runs: your next message starts one, in the agent's session
composer-setting-running = Changes once the turn has ended

button-set = Set
composer-effort-own = Default effort
composer-effort-tooltip = How hard the agent thinks. A change applies from its next turn.
# The composer's hint: the agent the message goes to, as the transcript names it.
# @arg who: []u8
composer-hint = Message { $who }
# The agent's mode (DESIGN.md §4.9): the composer's picker, and its menu.
composer-mode-tooltip = What the agent asks before it does something. A change applies at once, to approvals waiting too; Codex made stricter takes it from its next turn.
composer-model-own = Default model
# The agent's model and effort: their pickers and menus.
composer-model-tooltip = The agent's model. A change applies from its next turn.
# Send while the agent picked works: the message waits for its next turn.
composer-queue = Queue
composer-queue-hint = Enter queues for the next turn
# @arg who: []u8
composer-queue-tooltip = { $who } is working: the message waits for its next turn
# @arg turn: i64
composer-running = { $turn ->
    [0] running
    [one] running turn { $turn }
   *[other] running turn { $turn }
}
composer-send = Send
composer-stop = Stop
# @arg who: []u8
composer-stop-tip = Stop { $who }'s turn
composer-tooltip = Enter sends it, Shift+Enter starts a new line, Up recalls an earlier message, @ completes a file's path
# A session the agent couldn't resume (the session gone, or the agent changed), and why.
# @arg why: []u8
entry-session-lost-text = The agent's earlier session couldn't be resumed ({ $why }). It started a new one, and your next message to it says so, with what happened in this unit so far.
model-back = Back to the list of models
model-bad = A model is at most 100 letters, digits and . _ : / [ ] -
model-default = Default
# @arg model: []u8
model-default-is = Default · { $model }
model-hint = opus, gpt-6.2-sol…
# @arg name: []u8
# @arg id: []u8
model-named = { $name } ({ $id })
model-other = Other…
model-text = The model's name as its program takes it: letters, digits and . _ : / [ ] -, at most 100 of them. Empty is the program's own.
model-title = Model

## Start agent, in the tab of a unit with no agent.
start-title = Start an agent on this unit
start-text = The agent works in the unit's worktree. Nothing runs until you send it a message.
start-text-worktree = The unit has no worktree: Start agent gets it one first. Nothing runs until you send the agent a message.
start-program = Agent
start-model = Model
start-model-tip = The model the agent runs; Default is the program's own
start-effort = Effort
start-mode = Mode
start-default = Default
start-go = Start agent

## Park, Mark done or Delete while an agent's turn runs.
busy-title = The agent is working
# @arg title: []u8
busy-text = The agent of “{ $title }” is in the middle of a turn. Stop it, or wait for it to end, then try again.
# @arg title: []u8
busy-stopped = The agent of “{ $title }” isn't working any more: try again.
busy-stop = Stop the turn

## The Needs you tab: every approval and question an agent waits on.
tab-needs = Needs you
needs-none = Nothing needs you
needs-open = Open
needs-open-tip = The unit's tab, its card in view
needs-approve = Approve
needs-approve-tip = Approve the plan: the agent goes on in Auto-edit
needs-deny = Deny
# How many approvals wait, in the menu bar.
# @arg count: i64
needs-count = { $count ->
    [one] { $count } needs you
   *[other] { $count } need you
}
needs-count-tip = The Needs you tab
problem-unit-start = A unit's agent couldn't start, as its parent's agent asked: it got no worktree, and its first message waits in its composer
problem-pool-full = the pool is full
problem-agent-releasing = The unit is being parked, marked done, deleted or removed: its agent takes no message until that is done or cancelled
get-other-busy = The agent of the unit to park is in the middle of a turn: stop it, or wait for it to end, then try again
composer-log-failed = Couldn't write the agent's log
composer-log-failed-tip = The agent's events show here but aren't in its log yet: they are written again with the next ones
repo-settings-rule = Done rule
repo-settings-rule-hint = E.g. a commit, a push and a PR against develop; done when it's merged.
repo-settings-rule-tip = Every agent of the repo is told this rule, and marks its unit done when it holds (or when you say so)

## Splitting (milestone 5).
unit-split-tip = Split…: asks the unit's agent to split it into child units, one PR each (an agent with Start agent's defaults is started where it has none)
split-message = Look at this unit and split it into child units, one PR each. Use unit_split_first for parts not done yet, or unit_split_branch for branches you carve out of work already done here. Say which you made, and why.
unit-source-only-tip = Its work was split into its children's branches: it is never merged itself
unit-source-only-row = source only
unit-start-agent-tip = Start an agent on this child (Claude, its own model and effort, Auto-edit)
unit-menu-start-agent = Start agent
unit-reopen = Reopen
unit-done-button = Done
unit-details-fold = Fold the details: the description, the children and the folder
unit-details-unfold = Show the details: the description, the children and the folder
unit-new-child-short = New child
unit-open-tab = Open
