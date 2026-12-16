### zultree's words (the desktop app): the build makes strings.ctx of this file and its
### translations (l10n/build/generate.ctx says how).

# The main window's title: the program's name.
window-title = zultree
# The main window's title while a thread is followed: its title and its project's folder.
window-title-thread = { $thread } · { $project }
# A floating window's title: the tab it shows.
window-title-float = zultree · { $tab }

## The menus.
menu-file = File
menu-edit = Edit
menu-view = View
menu-window = Window
menu-help = Help
menu-new-thread = New thread
menu-add-project = Add project…
menu-add-server = Add a server…
menu-quit = Quit
menu-settings = Settings…
# A named layout in the View menu; $name is the layout's name.
menu-layout = Layout: { $name }
menu-save-layout = Save layout as…
menu-reset-layout = Reset this layout
menu-dock-all = Dock every window back
# The Window menu with no thread tab open.
menu-no-threads = No thread tabs open
menu-about = About zultree

## The panels' tabs.
tab-threads = Threads
tab-changes = Changes
tab-todos = Todos
tab-roles = Roles
# A thread tab's menu: shows the thread in Threads.
tab-show-in-threads = Show in Threads

## Threads: the servers, their projects, their threads.
threads-filter = Filter threads
# A server on this machine.
server-local = This machine
server-connecting = connecting
server-connected = connected
server-down = offline
server-refused = refused
# Nothing answers on this machine; a server being started there; one that didn't start.
server-absent = no server
server-starting = starting
server-start-failed = didn't start
# A server's state, in the tooltip of its icon in Threads.
server-tip-connected = Connected
server-tip-connecting = Connecting…
server-tip-down = Offline · trying again
server-tip-refused = Refused
server-tip-absent = No server answers on this machine
server-tip-starting = Starting a server on this machine…
server-tip-start-failed = The server didn't start
# The same, with why ($why: the connection's words).
server-tip-why = { $state }: { $why }
# Down after it was connected this run: its next try in $seconds.
# @arg seconds: i64
server-reconnecting = reconnecting in { $seconds } s
# Refused for its token (revoked, or one it doesn't know), or for the protocol's version.
server-revoked = token refused
server-mismatch = other version
# Its certificate isn't the one pinned when the app paired; or it encrypts and no pin was kept.
server-changed = certificate changed
server-unpinned = encrypted now
# A line under a server's row in Threads: more of how it stands. $time: when it was lost, as
# 10:42.
server-more-lost = Lost at { $time } · showing what arrived before
# Never reached this run: what it does meanwhile.
# @arg seconds: i64
server-more-offline = Not reached since the app started · trying again every { $seconds } s
server-more-revoked = This device's token was revoked or is unknown: pair again
server-more-changed = The server's certificate changed: pair again
server-more-unpinned = This server now encrypts its connections: pair again
# @arg server: i64
# @arg app: i64
server-more-mismatch = The server speaks protocol { $server }; this app speaks { $app }. Update one of them.
# Buttons on a server's row and in a thread tab's bar.
server-retry = Retry
server-retry-tip = Try to connect now
server-start = Start…
server-pair-again = Pair again…
server-pair-again-tip = Pair this app with the server again, with a new code from zultree-server pair
# A server's menu in Threads.
server-menu-reconnect = Reconnect now
server-menu-pair = Pair again…
server-menu-rename = Rename…
server-menu-add-project = Add a project…
server-menu-remove = Remove from this app…
server-menu-local-tip = This machine is always here, reached with its own token
# The bar over a thread tab whose server can't be reached ($state: how it stands, as
# "reconnecting in 4 s").
link-bar = { $server } can't be reached · { $state } · what you see may be behind
# Threads with no server at all.
threads-no-servers = No servers yet.
threads-add-server = Add a server…
    .tooltip = Pair this app with a server on another machine
threads-no-projects = No projects yet. Add a git repo with Add project… below.
threads-no-threads = No threads.
threads-no-match = No thread matches.
# A project's button that opens a new-thread tab on it.
threads-new-in = New thread in { $project }
threads-add-project = Add project…
    .tooltip = Add a git repo on a server's machine
# What a folded project's threads are doing.
project-running = { $count ->
    [one] { $count } running
   *[other] { $count } running
}
project-approvals = { $count ->
    [one] { $count } approval
   *[other] { $count } approvals
}
# The menu of a server's or a project's row.
tree-fold-all = Fold all
tree-unfold-all = Unfold all
tree-fold-others = Fold others
thread-running = running
# A thread's agent between turns: its process still runs, or it was closed after the server's
# idle time (the next message starts it again, resuming its session).
thread-open = agent open
thread-closed = agent closed
# A thread whose agent waits for an approval.
thread-approval = approval

## A thread tab's header: the thread's branch and slot, Stop, a chip for each agent.
# The thread's branch and its slot, the last two folders of the slot's path ("zlang-pool/1").
# @arg branch: []u8
# @arg slot: []u8
head-place = { $branch } · { $slot }
# @arg path: []u8
head-place-tooltip = Its branch, checked out in { $path }
head-stop = Stop
head-stop-tooltip = Stop every agent working in this thread
# An agent's chip: how it stands (working, thread-open or thread-closed), and what a click does.
head-agent-working = working
# @arg state: []u8
# @arg who: []u8
head-agent-tooltip = { $who }, { $state }. Click to write to it; right-click for more.
# The chip's menu.
# @arg who: []u8
head-agent-write = Write to { $who }
head-agent-rename = Rename…
head-agent-remove = Take out of the thread…
head-add-agent = Add agent
# The agents the header's row has no room for: a chip with a menu of them.
# @arg count: i64
head-more-agents = { $count } more
# A thread's title before it has one.
thread-untitled = New thread
# How long ago a thread last did something: under a minute, minutes, hours, days.
age-now = now
# @arg n: i64
age-minutes = { $n }m
# @arg n: i64
age-hours = { $n }h
# @arg n: i64
age-days = { $n }d

## A thread's tab: its transcript and the composer.
# The composer's hint: the agent the message goes to, as the transcript names it.
# @arg who: []u8
composer-hint = Message { $who }
composer-tooltip = Enter sends it, Shift+Enter starts a new line, Up recalls an earlier message, @ completes a file's path
composer-send = Send
# Send while the agent picked works: the message waits for its next turn.
composer-queue = Queue
# @arg who: []u8
composer-queue-tooltip = { $who } is working: the message waits for its next turn
# The agent's mode (DESIGN.md §4.9): the composer's picker, and its menu.
composer-mode-tooltip = What the agent asks before it does something. A change applies at once, to approvals waiting too; Codex made stricter takes it from its next turn.
# The agent picker, and adding an agent.
composer-agent-tooltip = Who gets the message
composer-add-agent = Add agent…
composer-add-agent-tooltip = Add an agent to the thread: of a saved role, of a new role, or plain
# The agent's model and effort: their pickers and menus.
composer-model-tooltip = The agent's model. A change applies from its next turn.
composer-effort-tooltip = How hard the agent thinks. A change applies from its next turn.
# The settings menu, where the composer's top row is too short for the three pickers: its
# tooltip, and its submenus, each named with what it is now.
composer-settings-tooltip = The agent's model, effort and mode
# @arg model: []u8
composer-model-menu = Model: { $model }
# @arg effort: []u8
composer-effort-menu = Effort: { $effort }
# @arg mode: []u8
composer-mode-menu = Mode: { $mode }
composer-model-own = Default model
composer-effort-own = Default effort
# The composer's top row: before the agent picked, + Agent, the turn the agent runs, Stop.
composer-to = To:
composer-add-agent-short = Agent
# @arg turn: i64
composer-running = { $turn ->
    [0] running
    [one] running turn { $turn }
   *[other] running turn { $turn }
}
composer-stop = Stop
# @arg who: []u8
composer-stop-tip = Stop { $who }'s turn
# The status row: your messages waiting for their agents' next turns, a menu of them, each by
# its agent ($who, as the transcript names it) and its first line.
# @arg count: i64
composer-queued-count = { $count } queued
composer-queued-tip = Your messages that wait for their agents' next turns
# @arg who: []u8
# @arg text: []u8
composer-queued-item = { $who }: { $text }
composer-queued-remove-tooltip = Take the message out before the agent has it
# A model or effort changed while the agent's turn runs, or Codex's mode made stricter.
composer-applies = applies next turn
# @arg who: []u8
composer-applies-tip = { $who }'s new model or effort, or Codex's stricter mode, applies from its next turn
composer-queue-hint = Enter queues for the next turn
# The connection's trouble ($state: connecting, down, refused, absent, starting, start_failed;
# $seconds: down, until the next try).
# @arg seconds: i64
composer-link = { $state ->
    [connecting] Connecting · draft kept
    [down] Connection lost · reconnecting in { $seconds } s · draft kept
    [refused] The server refused this app · draft kept
    [absent] No server on this computer · draft kept
    [starting] Starting the server…
    [start_failed] The server didn't start · draft kept
   *[other] Not connected · draft kept
}
# The @ list's lines that are no path.
composer-files-listing = Listing the slot's files…
composer-files-failed = The slot's files can't be listed.
composer-files-none = No file matches.
# A message that didn't go: why (the server's words, or that the connection dropped); its
# pictures and text are back in the draft.
# @arg why: []u8
composer-not-sent = Not sent: { $why }
composer-not-sent-memory = there was no memory to send it
# A picture of your message in the transcript: its kind and size, or why it doesn't show.
# @arg kind: []u8
# @arg kilobytes: i64
sent-picture-info = { $kind }, { $kilobytes } KB
sent-picture-loading = Fetching the picture…
sent-picture-failed = The server has no such picture.

## The model picker (model_picker.ctx): its first item, Default, with what the program's own
## model is where the server knows it; a listed model by its name and id where they differ;
## Other…, a model by its name; the button from the name back to the list.
model-default = Default
# @arg model: []u8
model-default-is = Default · { $model }
# @arg name: []u8
# @arg id: []u8
model-named = { $name } ({ $id })
model-other = Other…
model-back = Back to the list of models

## The Other model dialog: a model by its name.
model-title = Model
model-text = The model's name as its program takes it: letters, digits and . _ : / [ ] -, at most 100 of them. Empty is the program's own.
model-hint = opus, gpt-6.2-sol…
model-bad = A model is at most 100 letters, digits and . _ : / [ ] -
button-set = Set

## The Add agent dialog (DESIGN.md §4.3, M8 step 6): what the agent is (segments), the box under
## them, the name, program, model, effort and mode, the status line's words, and the buttons.
add-agent-title = Add an agent
add-agent-kind-saved = Saved role
add-agent-kind-new = New role
add-agent-kind-plain = Plain agent
# The status line, while Saved role is picked and the project has none.
add-agent-no-roles = No saved roles in this project yet: describe a new role, or add a plain agent.
# The box, while Saved role is picked and the project has none.
add-agent-no-roles-box = This project has no saved roles yet. An agent of a new role saves one as it starts, and it is listed here from then on.
# A role's version in the list of roles.
# @arg version: i64
add-agent-role-version = v{ $version }
# A role in the list that suggests no program, model, effort or mode.
add-agent-role-no-suggestion = no suggestion
add-agent-sentence-hint = The job, in a sentence: review the parser's changes for error paths that leak…
add-agent-need-sentence = Describe the job in a sentence: the agent researches it and saves a brief first.
add-agent-long-sentence = The job's sentence is longer than 1,000 bytes: say it shorter.
add-agent-plain-box = A plain agent has no brief: it starts with the thread so far, up to the project's catch-up size, and your next message.
add-agent-program = Program
add-agent-model = Model
add-agent-effort = Effort
add-agent-mode = Mode
# A model, an effort or a mode left to the role's suggestion, the project or the program.
add-agent-default = Default
add-agent-model-tip = A saved role's suggestion is filled in. Default: the program's own model. Other…: any model by its name, as its program takes it.
add-agent-mode-tip = Default: the role's suggestion, else the mode the project's settings give new agents.
add-agent-name = Name in this thread
add-agent-name-hint = None: shown by its program and number
add-agent-bad-name = A name has no control characters.
add-agent-hint-saved = Its program, model, effort and mode come from the role; change any. It works from the role's brief.
add-agent-hint-new = It first researches the job and saves a brief for the role, then does what you ask.
add-agent-hint-plain = It joins with the thread so far; change its model, effort and mode later in the composer.
add-agent-adding = Adding the agent…
add-agent-research = Add and research
add-agent-adding-button = Adding…

## The new-thread tab (DESIGN.md §6.1): its header, where the transcript would be, its composer.
new-tab-project = Project
new-tab-no-project = No project
new-tab-branch = Branch from
new-tab-branch-hint = The project's branch
new-tab-branch-tip = The branch the thread's own branch starts from. Empty: the project settings' branch, else the one its folder has checked out.
new-tab-empty = Your first message starts the thread. Its first line is the thread's title.
# Under your first message, while the server makes the thread.
new-tab-starting = Starting the thread in { $project }: taking a slot and making its branch…
# Under a just-made thread's first message, until its transcript has it.
new-tab-sending = Sending…
new-tab-refused = The thread wasn't started
# The editor's hint: $who is the role or the program that starts the thread.
new-tab-hint = Message { $who } to start the thread
new-tab-tooltip = Enter starts the thread, Shift+Enter starts a new line. Its first line is the thread's title.
new-tab-no-files = @ lists files once the thread has started
new-tab-no-files-tip = The server lists the files of a thread's slot, which the thread takes as it starts.
new-tab-send-tip = Starts the thread with this message
new-tab-agent-tooltip = Who starts the thread: a saved role of the project, or Claude or Codex with no role
# A saved role in the agent menu: its name, then what it suggests.
# @arg role: []u8
# @arg says: []u8
new-tab-role-item = { $role } · { $says }
new-tab-model-tooltip = The agent's model
new-tab-effort-tooltip = How hard the agent thinks
new-tab-mode-tooltip = What the agent asks before it does something
new-tab-mode-default = Default mode
new-tab-mode-default-tip = The role's suggestion, else the mode the project's settings give new agents
## The composer's pictures (attach.ctx): a picture's tooltip (what is sent: its name, its kind,
## its size in pixels, its bytes), its remove button, and why one was not added.
# @arg name: []u8
# @arg kind: []u8
# @arg width: i64
# @arg height: i64
# @arg kilobytes: i64
attach-info = { $name }: { $kind }, { $width } × { $height }, { $kilobytes } KB as sent
attach-remove = Remove the picture
# The status row's last chip, past the first pictures: a menu of the others, each removed by its
# item.
# @arg count: i64
attach-more-tip = { $count ->
    [one] { $count } more picture
   *[other] { $count } more pictures
}
# @arg name: []u8
attach-remove-named = Remove { $name }
# The name a pasted picture is shown by.
attach-pasted = Pasted picture
# @arg most: i64
attach-too-many = At most { $most } pictures go with a message.
# @arg megabytes: i64
attach-too-much = A message's pictures are at most { $megabytes } MB in all.
# @arg name: []u8
attach-not-picture = { $name } is not a picture zultree reads (PNG, JPEG, GIF, BMP, WebP).
# @arg name: []u8
attach-too-large = { $name } is too large to send.
# @arg name: []u8
attach-unreadable = { $name } could not be read.
transcript-empty = Nothing yet.

## A transcript entry's heading: who wrote it.
entry-you = You
# A message another thread's agent sent with the zultree tools: its thread and its number there.
# @arg thread: i64
# @arg agent: i64
entry-from-agent = Thread { $thread }'s agent { $agent }
# A message a paired device sent with the zultree tools.
# @arg device: i64
entry-from-device = Device { $device }
# An agent's text: the thread's agent ($agent: claude or codex).
entry-agent = { $agent ->
    [codex] Codex
   *[claude] Claude
}
# An agent in a thread of several: its program and its number there.
# @arg number: i64
entry-agent-number = { $agent ->
    [codex] Codex { $number }
   *[claude] Claude { $number }
}
# An agent's mode in a thread of several: what it is, and whose ($who: the agent, as entry-agent or
# entry-agent-number names it, or its name).
# @arg what: []u8
# @arg who: []u8
entry-by = { $what } · { $who }
# Your message in a thread of several agents ($from: who sent it, as entry-you or
# entry-from-agent say), and the agent it went to.
# @arg from: []u8
# @arg who: []u8
entry-to = { $from } → { $who }
# A session the agent couldn't resume (the session gone, or the agent changed), and why.
# @arg why: []u8
entry-session-lost-text = The agent's earlier session couldn't be resumed ({ $why }). It started a new one, and your next message to it says so, with what happened in this thread so far.
# What an agent ($who) was told of other agents' turns before your message: its heading, which
# opens to show what it held and the text it was given.
# @arg who: []u8
# @arg messages: i64
entry-caught-up = { $messages ->
    [one] { $who } was caught up on { $messages } message
   *[other] { $who } was caught up on { $messages } messages
}
# @arg turns: i64
entry-caught-up-turns = { $turns ->
    [one] From { $turns } turn
   *[other] From { $turns } turns
}
# @arg tools: i64
entry-caught-up-tools = { $tools ->
    [0] no tool calls
    [one] { $tools } tool call
   *[other] { $tools } tool calls
}
# What a catch-up held: its turns ($turns, entry-caught-up-turns) and tool calls ($tools,
# entry-caught-up-tools).
# @arg turns: []u8
# @arg tools: []u8
entry-caught-up-held = { $turns }, with { $tools }.
# @arg left: i64
entry-caught-up-left = { $left ->
    [one] { $left } older turn was left out for size; the agent can read it.
   *[other] { $left } older turns were left out for size; the agent can read them.
}
entry-caught-up-fresh = A new session: the whole thread so far, the agent's own turns too.
entry-caught-up-tip = Show what the agent was given

## An agent added, changed, given its role or taken out ($who: the agent).
# @arg who: []u8
entry-agent-added = { $who } joined the thread
# @arg who: []u8
entry-agent-changed = { $who } changed
# @arg who: []u8
entry-agent-removed = { $who } was taken out of the thread
# @arg who: []u8
entry-role-taken = { $who } took its role
# An agent's program ($program: claude or codex), model, effort, name, mode and role, put
# together with commas (entry-agent-is, entry-agent-now).
entry-agent-program = { $program ->
    [codex] Codex
   *[claude] Claude
}
# @arg model: []u8
entry-agent-model = model { $model }
entry-agent-own-model = the program's own model
# @arg effort: []u8
entry-agent-effort = effort { $effort }
# @arg name: []u8
entry-agent-name = named { $name }
# @arg name: []u8
entry-agent-mode = mode { $name }
# @arg role: []u8
# @arg version: i64
entry-agent-role = role { $role }, version { $version }
# @arg role: []u8
entry-agent-new-role = researching a new role: { $role }
# What an agent added is ($what: the pieces above), and what an agent changed is now.
# @arg what: []u8
entry-agent-is = { $what }.
# @arg what: []u8
entry-agent-now = Now { $what }.
entry-agent-fresh = Its session ended: its next message starts a new one, caught up on the thread.
# @arg role: []u8
# @arg version: i64
entry-role-taken-text = { $role }, version { $version }, from its next process on.

## A tool call's block in the transcript: its heading (what kind of tool, what it acts on, how it
## stands), which opens to show its input and output.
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
# A command that failed, with its exit code.
# @arg code: i64
tool-exit = Failed, exit code { $code }
# The heading as one line, for a copy and for the accessibility tree.
# @arg title: []u8
# @arg summary: []u8
# @arg state: []u8
tool-head = { $title } { $summary } ({ $state })
# The tool's name as the agent gave it, in the heading's tooltip.
# @arg name: []u8
tool-tip = { $name }: show its input and output
tool-input = Input
tool-output = Output
tool-no-output = No output.
tool-no-output-yet = No output yet.
# A long output cut short: how many of its lines show.
# @arg shown: i64
# @arg lines: i64
tool-clipped = Showing { $shown } of { $lines } lines
# A long output cut inside a line: how many of its bytes show.
# @arg shown: i64
# @arg bytes: i64
tool-clipped-bytes = Showing { $shown } of { $bytes } bytes
tool-show-all = Show all
tool-show-less = Show less
# Your message, under it: while it waits for the agent's turn, with the button that takes it
# out; and once it was taken out (or dropped) without running.
entry-waiting = Waiting for the agent
entry-remove = Remove
entry-removed = Removed: it won't run.
# How a turn ended: its number, how ($end: done, interrupted, failed, or other), the tokens it
# took in and gave out.
# @arg turn: i64
# @arg input: u64
# @arg output: u64
entry-turn = Turn { $turn } { $end ->
    [done] done
    [interrupted] interrupted
    [failed] failed
   *[other] ended
}: { $input } tokens in, { $output } out
# The same, with what it cost in US dollars.
# @arg turn: i64
# @arg input: u64
# @arg output: u64
# @arg cost: f64
entry-turn-cost = Turn { $turn } { $end ->
    [done] done
    [interrupted] interrupted
    [failed] failed
   *[other] ended
}: { $input } tokens in, { $output } out, ${ NUMBER($cost, minimumFractionDigits: 4, maximumFractionDigits: 4) }

## A turn's checkpoint, below its end in the transcript: how many files it changed, and what
## can be done with them.
# @arg turn: i64
# @arg files: i64
entry-turn-changed = Turn { $turn } changed { $files ->
    [0] no files
    [one] { $files } file
   *[other] { $files } files
}
# A turn whose checkpoint failed, and why.
# @arg turn: i64
entry-turn-unsaved = Turn { $turn }'s files couldn't be saved as a checkpoint: { $why }
entry-show-changes-tip = Show this turn's changes in Changes
entry-revert = Revert to the end of this turn…
# The transcript's line of a revert: the turn the files went back to (0: the thread's start),
# and the hidden ref what they were before is kept at.
# @arg turn: i64
entry-reverted-text = { $turn ->
    [0] Reverted to the thread's start.
    [one] Reverted to the end of turn { $turn }.
   *[other] Reverted to the end of turn { $turn }.
} What was there is kept at { $ref }.
# An undo of a revert: the turn of the revert it undid.
# @arg turn: i64
entry-undone-text = { $turn ->
    [0] Undid the revert to the thread's start.
    [one] Undid the revert to the end of turn { $turn }.
   *[other] Undid the revert to the end of turn { $turn }.
} What was there is kept at { $ref }.
entry-undo = Undo
entry-undo-tip = Put the files back as they were before this revert…

## The revert dialog (DESIGN.md §6.5): of one fixed size, its status saying what happens.
# @arg turn: i64
revert-title = { $turn ->
    [0] Revert to the thread's start?
    [one] Revert to the end of turn { $turn }?
   *[other] Revert to the end of turn { $turn }?
}
# @arg turn: i64
undo-title = { $turn ->
    [0] Undo the revert to the thread's start?
    [one] Undo the revert to the end of turn { $turn }?
   *[other] Undo the revert to the end of turn { $turn }?
}
# What a revert does: the slot, the turn, and the turns after it that stay ($after: how many,
# $from and $to the first and last of them).
# @arg turn: i64
# @arg after: i64
# @arg from: i64
# @arg to: i64
revert-text = { $turn ->
    [0] The slot { $slot } goes back to how it was when the thread started.
    [one] The slot { $slot } goes back to how it was when turn { $turn } ended.
   *[other] The slot { $slot } goes back to how it was when turn { $turn } ended.
} { $after ->
    [0] The transcript stays as it is.
    [one] Turn { $from } stays in the transcript.
    [2] Turns { $from } and { $to } stay in the transcript.
   *[other] Turns { $from } to { $to } stay in the transcript.
}
undo-text = The slot { $slot } goes back to how it was just before the revert. The transcript stays as it is.
revert-saved = What is there now is saved first, at { $ref }, so this can be undone. Ignored files stay as they are, the branch stays where it is, and nothing is staged.
# A step of a revert under way: its number, of how many, and what it does.
# @arg step: i64
# @arg steps: i64
revert-step = { $step } of { $steps } · { $doing }
revert-closing = closing the agents' processes
revert-saving = saving what is there now
revert-restoring = restoring the checkpoint
undo-restoring = putting the files back
revert-starting = Reverting…
# An agent runs a turn in the slot: who, and which turn.
# @arg turn: i64
revert-running = { $who } is running turn { $turn } in this slot. Stop it first, or wait for it to end.
revert-busy = Something runs in this slot. Wait for it to end.
# @arg turn: i64
revert-stop = Stop turn { $turn }
revert-yes = Revert
undo-yes = Undo

## The transcript's groups (DESIGN.md §6.2): an agent's turn under one heading.
# How the turn stands, right of the heading ($state: running, interrupted, failed).
group-state = { $state ->
    [running] Running
    [interrupted] Interrupted
   *[failed] Failed
}
# A turn's start: its number, small, over your message.
# @arg turn: i64
turn-label = Turn { $turn }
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
# A turn's divider before its checkpoint is in: its number and how it ended.
# @arg turn: i64
turn-line = Turn { $turn }{ $end ->
    [done] {""}
    [interrupted] {" "}interrupted
    [failed] {" "}failed
   *[other] {" "}ended
}
# How long a turn took, short ($seconds and $minutes after the first unit: two digits).
# @arg seconds: i64
duration-seconds = { $seconds }s
# @arg minutes: i64
# @arg seconds: []u8
duration-minutes = { $minutes }m { $seconds }s
# @arg hours: i64
# @arg minutes: []u8
duration-hours = { $hours }h { $minutes }m
# A turn's tokens, short ("72k", "1.2k").
# @arg input: []u8
# @arg output: []u8
turn-tokens = { $input } in, { $output } out
# What a turn cost, in US dollars.
# @arg cost: f64
turn-cost = ${ NUMBER($cost, minimumFractionDigits: 2, maximumFractionDigits: 2) }
# An interrupted turn's button: a message to its agent ($who) that it goes on.
# @arg who: []u8
turn-continue = Continue with { $who }
turn-continue-tip = Send the agent a message to go on where it stopped
# The message Continue sends.
turn-continue-message = Continue where you stopped.
turn-pick-model = Pick a model
turn-pick-model-tip = Open the agent's model menu in the composer
turn-reuse = Reuse the message
turn-reuse-tip = Put the message that started this turn back in the composer
# A thinking's row: its words once whole, and while they come.
entry-reasoning = Reasoning summary
entry-reasoning-running = Thinking…
# The button over the transcript's bottom while it is scrolled up.
transcript-latest = Latest
transcript-latest-tip = Go to the end of the transcript and follow it again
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
# How many lines a read gave back.
# @arg lines: i64
tool-outcome-lines = { $lines ->
    [one] { $lines } line
   *[other] { $lines } lines
}
# How many lines a search found.
# @arg hits: i64
tool-outcome-hits = { $hits ->
    [one] { $hits } hit
   *[other] { $hits } hits
}
## An agent's steps (its thinking and tool calls one after another) as one foldout: its line
## says what they did, each kind of step a phrase, joined by commas; the first phrase is the
## `-first` message, with a capital.
steps-thought-first = Thought
steps-thought = thought
# @arg count: i64
steps-commands-first = { $count ->
    [one] Ran { $count } command
   *[other] Ran { $count } commands
}
# @arg count: i64
steps-commands = { $count ->
    [one] ran { $count } command
   *[other] ran { $count } commands
}
# @arg count: i64
steps-reads-first = { $count ->
    [one] Read { $count } file
   *[other] Read { $count } files
}
# @arg count: i64
steps-reads = { $count ->
    [one] read { $count } file
   *[other] read { $count } files
}
# @arg count: i64
steps-edits-first = { $count ->
    [one] Edited { $count } file
   *[other] Edited { $count } files
}
# @arg count: i64
steps-edits = { $count ->
    [one] edited { $count } file
   *[other] edited { $count } files
}
# @arg count: i64
steps-web-first = { $count ->
    [one] Fetched { $count } page
   *[other] Fetched { $count } pages
}
# @arg count: i64
steps-web = { $count ->
    [one] fetched { $count } page
   *[other] fetched { $count } pages
}
# @arg count: i64
steps-agents-first = { $count ->
    [one] Ran { $count } sub-agent
   *[other] Ran { $count } sub-agents
}
# @arg count: i64
steps-agents = { $count ->
    [one] ran { $count } sub-agent
   *[other] ran { $count } sub-agents
}
# @arg count: i64
steps-tools-first = { $count ->
    [one] Used { $count } tool
   *[other] Used { $count } tools
}
# @arg count: i64
steps-tools = { $count ->
    [one] used { $count } tool
   *[other] used { $count } tools
}
# @arg count: i64
steps-answers-first = { $count ->
    [one] Answered { $count } approval
   *[other] Answered { $count } approvals
}
# @arg count: i64
steps-answers = { $count ->
    [one] answered { $count } approval
   *[other] answered { $count } approvals
}
# @arg count: i64
steps-searches-first = { $count ->
    [one] Searched once
   *[other] Searched { $count } times
}
# @arg count: i64
steps-searches = { $count ->
    [one] searched once
   *[other] searched { $count } times
}
# Two phrases joined.
# @arg said: []u8
# @arg more: []u8
steps-join = { $said }, { $more }
# How many steps failed, and how many were denied, after the line, in their colours.
# @arg count: i64
steps-failed = { $count } failed
# @arg count: i64
steps-denied = { $count } denied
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
# The foldout's tooltip.
steps-tip = Show or hide each step

## Changes (DESIGN.md §6.5): what the followed thread changed, all of it or a turn's, file by file.
changes-no-thread = No thread tab focused yet: Changes shows the changes of the thread tab focused last.
changes-pick-all = All changes
changes-pick-all-tip = Everything the thread changed, against where it began
# @arg turn: i64
changes-pick-turn = Turn { $turn }
changes-pick-turn-none = Turn
changes-pick-turn-tip = One turn's changes: pick the turn
# A turn in the pick's menu: its number and how many files it changed.
# @arg turn: i64
# @arg count: i64
changes-turn-item = Turn { $turn } · { $count ->
    [one] { $count } file
   *[other] { $count } files
}
changes-no-turns = No turn has changed files yet
# The line under the pick for all changes: the branch the thread began from (or none known)
# and the commit; changes-count follows it, kept whole where the line is cut.
changes-against = Against { $branch } at { $commit }, where the thread began
changes-against-commit = Against { $commit }, where the thread began
# The line under the pick for a turn: who ran it and your message that started it (with no
# message, who ran it alone); changes-count follows it.
changes-turn-line = { $who }: “{ $message }”
# How many files changed, after the line under the pick.
# @arg count: i64
changes-count = · { $count ->
    [one] { $count } file
   *[other] { $count } files
}
changes-stale = Changed since
changes-refresh = Refresh
changes-refresh-tip = Ask for the changes again
changes-revert = Revert…
# @arg turn: i64
changes-revert-tip = Revert the files to the end of turn { $turn }…
changes-loading = Reading the changes…
# The followed thread's server can't be reached, and its changes never came.
changes-offline = Its server can't be reached: the changes come once it is back.
changes-none = No files changed.
# @arg count: i64
changes-more-files = { $count ->
    [one] { $count } more file…
   *[other] { $count } more files…
}
changes-more-failed = The rest of the files couldn't be listed.
changes-pick-file = Pick a file on the left.
changes-diff-loading = Reading the diff…
# @arg got: u64
# @arg size: u64
changes-diff-pages = Reading the diff: { $got } of { $size } bytes…
changes-binary = A binary file: there are no lines to show.
changes-added = A new file.
changes-deleted = The file was deleted.
changes-view-list-tip = The files as a list, each with its folder
changes-view-tree-tip = The files as a tree of their folders
changes-renamed = Renamed from { $old }.
changes-renamed-only = Renamed from { $old }, its lines unchanged.
changes-mode = Its mode went from { $old } to { $new }.
changes-mode-only = Only its mode changed, from { $old } to { $new }.
changes-no-lines = No lines changed.
# @arg shown: u64
changes-cut = Too large to show whole: only the first { $shown } bytes of its diff are shown.
changes-diff-failed = The diff couldn't be read: { $why }
## Todos (DESIGN.md §6.4): a project's one todo list: tasks at its top level, and groups of tasks.
todos-loading = Reading the todo list…
todos-offline = Its server can't be reached: the list comes once it is back.
todos-no-project = No project yet: add one in Threads.
todos-empty = No tasks yet. Type one above and press Enter. New group adds a section to sort tasks into.
# A project in the Todos bar's menu, with several servers: its server's name, then its own.
# @arg server: []u8
# @arg project: []u8
todos-project-of = { $server } · { $project }
todos-project-tip = The project whose tasks show
todos-add-hint = Add a task…
todos-new-group = New group
todos-new-group-tip = Add a group: a named section to sort tasks into
todos-add-group-hint = The new group's name: Enter adds it, Escape closes
todos-add-item = Add task
todos-add-item-tip = Add a task to this group (Insert)
todos-add-item-hint = A new task: Enter adds it, Escape closes
todos-edit-hint = Enter saves, Escape leaves it as it was
# A group's count: its tasks done, of those not dropped.
# @arg done: i64
# @arg count: i64
todos-group-count = { $done }/{ $count }
todos-group-menu-tip = The group's actions
todos-fold = Fold
todos-unfold = Unfold
todos-item-menu-tip = The task's actions
todos-rename = Rename
todos-edit-text = Edit text
todos-move-up = Move up
todos-move-down = Move down
# The keys that move a task or a group, in the menu item's tooltip.
todos-move-up-tip = Alt+Up
todos-move-down-tip = Alt+Down
todos-move-to = Move to
# Move to's first choice: out of its group, to the top of the list.
todos-move-to-top = Top level
# A group in a Move to menu, after the groups it is in: "Server › Pairing".
todos-group-path = { $parent } › { $group }
todos-new-group-in = New group inside
todos-new-group-in-none-tip = Groups go at most three deep
todos-delete-group = Delete group…
todos-delete-item = Delete
todos-notes = Notes
todos-notes-tip = Show or hide the notes (Right, Left)
todos-notes-hint = Notes, as long as you like, on several lines. Ctrl+Enter saves.
todos-notes-save = Save notes
todos-notes-revert = Revert
todos-notes-changed = These notes changed elsewhere since you began: Save puts yours in their place, Revert takes theirs.
# A task's state: the menu's items and the tick box's tooltip.
todos-state-open = Open
todos-state-done = Done
todos-state-dropped = Dropped
todos-mark-tip = Done or not (Space); Shift+click or Shift+Space: dropped
todos-dropped = dropped
# Linking the task to the thread followed ($thread: its title), and the threads linked to it.
# @arg thread: []u8
todos-link = Link to “{ $thread }”
todos-link-none = Link to the thread followed
todos-link-none-tip = Focus a thread tab of this project first
# @arg thread: []u8
todos-unlink = Unlink “{ $thread }”
# @arg thread: []u8
todos-open-thread = Open “{ $thread }”
# A linked thread the server no longer lists.
# @arg thread: u64
todos-thread-unlisted = Thread { $thread }
# @arg title: []u8
todos-thread-archived = { $title } (archived)
todos-thread-tip = Open the thread
# Who changed a task last ($who), and how long ago ($age, as Threads says it).
todos-by-you = you
todos-by-server = the server's computer
# @arg device: i64
todos-by-device = Device { $device }
# @arg who: []u8
# @arg thread: []u8
todos-by-agent = { $who } in “{ $thread }”
todos-by-unknown = someone unknown
# An agent the app doesn't list, by its number in its thread.
# @arg agent: i64
todos-agent-number = agent { $agent }
# @arg who: []u8
# @arg age: []u8
todos-changed = Last changed by { $who }, { $age } ago
# @arg who: []u8
todos-changed-now = Last changed by { $who }, just now
# A change that didn't go through ($what: what it was), why, and what you typed, kept.
# @arg why: []u8
todos-refused = { $what ->
    [new_group] A new group
    [rename_group] Renaming a group
    [delete_group] Deleting a group
    [new_item] A new task
    [edit_text] A task's new text
    [edit_notes] A task's notes
   *[other] A change
} didn't go through: { $why }
todos-gone = it was deleted while you were writing
# A change made while its server can't be reached: it never went.
todos-not-sent = its server can't be reached, so it wasn't sent
# @arg text: []u8
todos-kept = What you wrote: { $text }
todos-copy = Copy
todos-copy-tip = Copy what you wrote
todos-dismiss-tip = Dismiss
# The dialog that deletes a group: its name is on a line of its own above the text.
todos-waiting = Waiting for the server…
todos-delete-group-title = Delete the group?
# @arg items: i64
todos-delete-group-text = { $items ->
    [0] It has no tasks.
    [one] It has { $items } task. Where should it go?
   *[other] It has { $items } tasks. Where should they go?
}
# The group holds other groups: the tasks are counted in all of them.
# @arg items: i64
todos-delete-group-held = { $groups ->
    [one] It holds a group, and { $items } tasks in all. Where should they go?
   *[other] It holds { $groups } groups, and { $items } tasks in all. Where should they go?
}
todos-delete-group-keep = Move what it holds to the top level
todos-delete-group-keep-in = Move what it holds into “{ $group }”
todos-delete-group-all = Delete what it holds too
todos-delete-group-go = Delete group
button-delete = Delete

## The thread group with no tab open. $keys is the shortcut, as Ctrl+N.
group-no-thread = No thread open
group-new-thread = New thread · { $keys }

## The status bar.
status-running = { $count ->
    [0] No agents running
    [one] { $count } agent running
   *[other] { $count } agents running
}
# Approvals waiting in the threads of the server: a button to the next thread waiting.
status-approvals = { $count ->
    [one] { $count } approval waiting
   *[other] { $count } approvals waiting
}
status-approvals-tip = Show the next thread waiting for an approval
# With several servers: how many are connected; the tooltip has each one's state, a line.
# @arg connected: i64
# @arg count: i64
status-servers = { $connected } of { $count } servers connected
status-server-line = { $server }: { $state }
# The layout shown; a button that opens the layouts' menu.
status-layout = Layout: { $name }
# While no server answers on this machine: opens the dialog that starts one.
status-start = Start…
    .tooltip = Start a server on this machine

## Layouts.
layout-default = Default

## Dialogs.
button-add = Add
button-cancel = Cancel
button-save = Save
button-close = Close
button-ok = OK
add-project-title = Add a project
add-project-text = A project is a git repo on the server's machine, added by its path there.
add-project-path = Path to a git repo on that machine
add-project-hint = C:/src/my-repo, /home/me/my-repo…
add-project-server = Server
add-project-adding = Asking git on { $server }…
add-project-adding-button = Adding…
# A path that is a project of that server's already.
add-project-there = { $project } is a project on { $server } already.
# Where a project's slots go by default: beside its folder ($pool is its path).
add-project-slots = Its threads will work in slots beside it: { $pool }-pool/1, /2…
# The server picked is one this app has no connection to, so the project can't be added there.
add-project-no-link = This app has no connection to { $server }.
add-project-no-server = This app has no server yet: add one first.
# Beside the path: opens this machine's own folder picker, which fills the path in.
add-project-browse = Browse…
# Browse…'s tooltip when the server picked is another machine: the picker shows this machine's folders.
add-project-browse-remote = The folder is on the other machine: type its path.
# The title of the system's folder picker that Browse… opens.
add-project-browse-title = Choose the project's folder

## A server's dialogs: Add a server (pairing), Pair again, Rename, Remove.
add-server-title = Add a server
pair-again-title = Pair again
add-server-code = Pairing link or code
add-server-code-hint = zultree://100.64.0.7:7421/pair?code=…
add-server-address = Address
add-server-address-hint = 100.64.0.7:7421
add-server-name = Name
add-server-name-hint = The server's machine's name
add-server-hint = On that machine run zultree-server pair and paste the link it shows. The code works once, for 10 minutes.
# Pair again: the hint, $server the server paired again.
# @arg server: []u8
add-server-again-hint = On { $server }'s machine run zultree-server pair and paste the link it shows. The new token and certificate take the old ones' place; until then this app keeps the old ones.
# Pair again, of a server whose certificate this app pinned: a link is the safer way.
# @arg server: []u8
add-server-again-pinned-hint = Paste the link zultree-server pair shows on { $server }'s machine: a code alone takes any certificate, and one that changed can mean someone is in between.
add-server-bad-code = That isn't a pairing code: ten letters and digits, as ABCDE-FGHJK.
add-server-bad-address = The address is an IP address and a port, as 100.64.0.7:7421.
add-server-no-pin = This link has no pin=, the server's certificate. Copy the whole link zultree-server pair shows, or type the code alone.
add-server-bad-pin = This link's pin= isn't a certificate's fingerprint. Copy the whole link zultree-server pair shows.
# @arg server: []u8
add-server-have = This app has { $server } at that address already.
add-server-full = This app has as many servers as it takes.
add-server-connect = Connect
add-server-connecting = Connecting…
# A pairing's steps: $step of 3, and what it does.
# @arg step: i64
add-server-step = { $step } of 3 · { $doing }
add-server-step-connect = connecting
add-server-step-code = proving the code
add-server-step-token = getting this device's token
add-server-turned-down = The server turned the code down. It may be used or over 10 minutes old. Run zultree-server pair again for a new one.
add-server-no-answer = No answer from { $address } in 10 s. Is the server running there, and listening on that address (--bind)? Through a tunnel, is the tunnel up?
# @arg server: i64
# @arg app: i64
add-server-version = The server speaks protocol { $server }; this app speaks { $app }. Update one of them.
add-server-failed = Can't pair: { $why }
add-server-pin-mismatch = The server's certificate isn't the one the link names, so nothing was sent. Run zultree-server pair there again and paste its link.
add-server-unproven = The server didn't prove it knows the code: nothing was kept. Pair with the link instead; someone may be posing as the server.
# The same, after a link: its certificate was the one it names, but the code wasn't proven.
add-server-unproven-link = The server didn't prove it knows the code: nothing was kept. Run zultree-server pair there again and paste its new link.
rename-server-title = Rename server
rename-server-empty = Empty: the server is named by its machine's name, else its address.
rename-server-hint = The name this app shows for it, kept in this app's settings; the server keeps its own.
# @arg server: []u8
remove-server-title-of = Remove { $server } from this app
remove-server-text = Forget { $server } here? Its threads go on running on it; this app stops connecting to it and forgets its token. Pairing again brings it back.
remove-server-go = Remove
rename-thread-title = Rename thread
rename-thread-label = Title
rename-thread-hint = The title the thread is listed by, kept on its server, so every device shows it.
rename-thread-empty = A thread needs a title.
rename-agent-title = Rename agent
rename-agent-empty = Empty: the agent is named by its program and its number.
remove-agent-title = Take out of the thread
# @arg who: []u8
remove-agent-text = Take { $who } out of this thread? What it did stays in the transcript.
# Why it can't be taken out yet: the server takes out only an agent that is idle.
# @arg who: []u8
remove-agent-working = { $who } is working. Stop its turn, and take it out once it is idle.
# @arg who: []u8
remove-agent-asking = An approval of { $who } waits. Answer it, and take it out once nothing waits for it.
# @arg who: []u8
remove-agent-waiting = Your messages wait for { $who }. Take them out (the composer's queued menu), then take it out.
remove-agent-go = Take out
save-layout-title = Save layout as
save-layout-hint = Layout name
save-layout-replaces = A layout of this name is there: saving replaces it.
save-layout-default = Default is the app's own layout: give this one another name.
save-layout-full = There is room for no more layouts: give the name of one to replace.
settings-title = Settings
settings-theme = Theme
settings-dark = Dark
settings-light = Light
settings-system = System
settings-language = Language
settings-language-system = The system's
settings-notifications = Notifications
# Desktop notifications of these, on or off; the tooltip says when they are shown.
settings-notify = Turns done and approvals
settings-notify-tip = Shown while no window of the app has the focus
menu-devices = Devices…

## Starting a server on this machine (DESIGN.md §5.1), when none answers there.
start-title = No server on this machine
start-text = Start one? It runs on its own, and keeps running after you close zultree.
start-service = Start it when I log in
    .tooltip = Installs its service, as zultree-server service install does
# Where it listens ($address: HOST:PORT) and its data folder ($data).
start-where = Listens on this machine only, { $address }. Its data goes in { $data }.
start-waiting = Waiting for the server to answer…
# Why a start failed ($why: the server stopped as it started, and the end of what it wrote).
# @arg why: []u8
start-failed = Can't start it: { $why }
start-not-now = Not now
start-start = Start server
start-starting = Starting…
start-retry = Retry

## The paired devices (DESIGN.md §5.2): File, Devices…, and a server's menu.
devices-title = Devices
devices-title-of = Devices of { $server }
# The table's heads: the device, when it last said hello.
devices-device = Device
devices-seen = Last seen
devices-asking = Asking the server…
devices-none = No devices are paired yet.
# The row of This machine's own app, which has the local token: no pairing, nothing to revoke.
devices-local = This app
devices-local-more = this machine's own token · needs no pairing
devices-local-mark = this app
# Under a device's name: when it paired ($time: 15:11, or Dec 3, 15:11).
# @arg time: []u8
devices-paired = paired { $time }
# @arg time: []u8
devices-paired-you = this device · paired { $time }
devices-you-mark = this device
devices-never = never
devices-revoke = Revoke…
    .tooltip = Its token stops working, and its connections close at once
devices-revoking-mark = revoking
devices-hint = A device's token is what lets it in. Revoking one closes its connections at once; it can come back only by pairing again.
# @arg name: []u8
devices-confirm = Revoke { $name }? Its token stops working and its connections close at once. What it did stays; it must pair again to come back.
# @arg name: []u8
# @arg server: []u8
devices-confirm-you = Revoke { $name }, this device? This app loses { $server } at once, and reaches it again only by pairing anew.
devices-revoke-go = Revoke
# @arg name: []u8
devices-revoking = Revoking { $name }…
# @arg name: []u8
devices-revoked = { $name } was revoked.
# @arg name: []u8
devices-paired-now = { $name } paired: it is at the top of the list.
devices-pair = Pair a device…
    .tooltip = A code another device pairs with, as zultree-server pair shows it
# @arg server: []u8
devices-pair-remote = Only { $server }'s own machine makes pairing codes: run zultree-server pair there, or open zultree there.
# The pairing view: a code and its link, as zultree-server pair shows them.
# @arg server: []u8
devices-pair-title = Pair a device with { $server }
devices-code = Code
devices-link = Link
devices-copy-link = Copy link
devices-link-copied = Link copied
devices-new-code = New code
devices-back = Back
devices-asking-code = Asking the server for a code…
# How long the code still works ($left: 9:41).
# @arg left: []u8
devices-waiting = Waiting for a device to use it · works once · { $left } left
devices-expired = The code ran out. New code makes another.
# The server listens on this machine alone: no other device reaches it.
devices-loopback = The server listens on this machine only: the link works here, or on a device through a tunnel to this port (ssh -L). For another device, start it with --bind and this machine's Tailscale address.
# The server listens on every address: it can't name the one another device reaches.
devices-every = No link: the server listens on every address and can't tell which one another device reaches. Add the server there with the code and this machine's address, or start it with --bind and that address.
# Where the code shows without a link (the line says why).
devices-no-link = No link or QR code for this server: see why below. The code works with this machine's address typed.
# The count down, and a warning beside it.
# @arg waiting: []u8
# @arg warning: []u8
devices-waiting-warned = { $waiting }. { $warning }

about-title = About zultree
about-what = zultree runs Claude Code and Codex agents for you, on a server that starts them and keeps their history.
about-how = This app connects to the server and shows what the agents do.

## Desktop notifications (ui/PLAN.md §12.17). A notification's title is its thread's; a turn's end
## says what the transcript says of it (entry-turn).
# Approvals waiting in the thread.
# @arg count: i64
notice-approval = { $count ->
    [one] An agent is waiting for your approval
   *[other] { $count } approvals are waiting for you
}

## Archive and unarchive (DESIGN.md §4.8).
# A thread's menu, in Threads and on its tab.
thread-menu-rename = Rename…
thread-menu-archive = Archive…
thread-menu-unarchive = Unarchive
# A project's archived threads, at the bottom of its threads in Threads.
threads-archived = Archived
# The archive dialog: the thread's title, its slot, its branch and its hidden ref.
archive-title = Archive { $title }?
archive-slot = Its slot { $slot } goes back to the pool. The branch { $branch } and the transcript stay.
archive-no-slot = It holds no slot. The branch { $branch } and the transcript stay.
archive-stash = Uncommitted files are saved to { $stash } and come back when you unarchive.
# While an agent of the thread works ($agent: its name, as the thread's chips say).
archive-running-one = { $agent } is working. Stop it first, or wait for its turn to end; an approval waiting counts as working.
# @arg count: i64
archive-running-many = { $count } agents are working. Stop them first, or wait for their turns to end; an approval waiting counts as working.
archive-stopping = Stopping the turn…
# The turn an agent runs not read yet: Stop names it, so it waits for the thread's transcript.
archive-reading-turn = Reading which turn runs, so that Stop stops that turn and never the next…
archive-busy = Archiving: saving the work, resetting the slot, giving it back…
archive-no-link = { $server } can't be reached: the thread is archived once it is connected again.
archive-button = Archive
archive-archiving-button = Archiving…
archive-stop = Stop turn
archive-stop-many = Stop them
# An archived thread's tab, where the composer was: when it was archived ($when: "10:42", or
# "Dec 2, 10:42" on another day), its branch, how many uncommitted files it saved and where, and
# the slot it had.
# @arg files: i64
archived-box-text = { $files ->
    [0] Archived at { $when }. The branch { $branch } and the transcript stay; it had no uncommitted files. Unarchive to send messages: it takes { $slot } again if that slot is free.
    [one] Archived at { $when }. The branch { $branch } and the transcript stay; { $files } uncommitted file is kept in { $stash }. Unarchive to send messages: it takes { $slot } again if that slot is free.
   *[other] Archived at { $when }. The branch { $branch } and the transcript stay; { $files } uncommitted files are kept in { $stash }. Unarchive to send messages: it takes { $slot } again if that slot is free.
}
# The same, where the archive's own line hasn't been read (an older transcript).
archived-box = Archived. The branch { $branch } and the transcript stay; uncommitted files are kept in { $stash }. Unarchive to send messages.
archived-box-no-link = Archived. { $server } can't be reached: the thread can be unarchived once it is connected again.
unarchive-button = Unarchive
unarchive-unarchiving-button = Unarchiving…
unarchive-busy = Unarchiving: taking a slot, switching to the branch, putting the saved work back…
# An unarchive whose saved work didn't go back ($why: the server's words): the thread is live
# again without it.
unarchive-conflict = The thread is back without its saved work: { $why }
unarchive-copy-ref = Copy ref name
unarchive-go-on = Continue without it
unarchive-copied = { $ref } is copied: `git stash apply { $ref }` in the slot puts the work back by hand.
# The transcript's lines of an archive and an unarchive.
# @arg files: i64
entry-archived-text = { $files ->
    [0] Its slot { $slot } went back to the pool. It had no uncommitted files.
    [one] Its slot { $slot } went back to the pool. { $files } uncommitted file was saved.
   *[other] Its slot { $slot } went back to the pool. { $files } uncommitted files were saved.
}
entry-unarchived-text = { $restored ->
    [yes] It took the slot { $slot }, and its saved work went back.
   *[no] It took the slot { $slot }.
}

## The questions a server asks before it goes on.
question-pool-title = Every slot busy
# @arg slots: i64
# @arg most: i64
question-pool-full = All { $slots } of { $project }'s slots are in use, and { $most } is its most. Make one more slot?
question-not-now = Not now
question-make-slot = Make a slot
question-discard-title = The slot has changes
question-discard = Git won't remove the slot: { $why } Throw its changes away?
question-keep = Keep them
question-throw = Throw away
question-revert-title = Revert the files
# @arg turn: i64
question-revert = { $turn ->
    [0] Put the files back as they were when the thread started?
    [one] Put the files back as they were after turn { $turn }?
   *[other] Put the files back as they were after turn { $turn }?
} What they are now is saved first, at a hidden ref, and the agent is told with your next message.
question-revert-yes = Revert
# Revoking the device this app is.
question-revoke-title = Revoke this device?
question-revoke = This is the device you are using. Once revoked it is disconnected, and connects again only after it pairs anew.
question-revoke-yes = Revoke

## A project's settings.
menu-project-settings = Project settings…
project-settings-title = Settings of { $project }
# Under the title: the project's folder and its server.
project-settings-where = { $path } · { $server }
project-settings-loading = Reading the settings…
# The dialog's sections.
project-settings-slots = Slots
project-settings-new-threads = New threads
project-settings-scripts = Scripts
project-settings-programs = Agent programs
project-settings-env = Environment variables
project-settings-pool = Slot folder
project-settings-pool-hint = { $repo }-pool
project-settings-ready = Free slots kept ready
project-settings-most = Most slots
project-settings-branch = Base branch
project-settings-branch-hint = The branch the project's folder has checked out
project-settings-mode = Mode
project-settings-mode-tip = The mode a new thread's agent starts in: what it asks before
project-settings-catch-up = Catch-up size, in tokens
project-settings-claude = claude
project-settings-codex = codex
project-settings-program-hint = The server's, from PATH
project-settings-env-hint = NAME=VALUE, one a line
project-settings-setup = When a slot is made
project-settings-setup-hint = Runs once in a new slot
project-settings-teardown = Before a slot is removed
project-settings-teardown-hint = Runs in the slot before it goes
project-settings-handout = Each time a thread gets a slot (optional)
project-settings-handout-hint = None
project-settings-scripts-note = Run in the slot by the server: a batch file run by cmd on Windows, a script run by sh elsewhere, with the variables below and ZULTREE_REPO, ZULTREE_SLOT and ZULTREE_THREAD. A failed setup leaves the slot out of the pool.
project-settings-no-slots = No slots yet: the pool makes them as threads need them.
project-settings-slots-note = A slot in use can't be removed: archive its thread first.
project-settings-bad-number = Free slots kept ready, most slots and the catch-up size are whole numbers, at least 1, and most is no fewer than ready.
# @arg busy: i64
project-settings-most-busy = Most slots can't be fewer than the { $busy } slots in use: archive a thread first.
project-settings-saving = Saving…
project-settings-too-long = A setting is longer than this dialog takes: it can't be saved from here.
project-settings-unchanged = No changes. Changes apply to slots made and agents started after saving.
# @arg count: i64
project-settings-changed = { $count ->
    [one] 1 unsaved change: it applies to slots made and agents started after saving.
   *[other] { $count } unsaved changes: they apply to slots made and agents started after saving.
}
# The slots' table.
slot-column-slot = Slot
slot-column-state = State
slot-column-thread = Thread
slot-column-branch = Branch
# A slot's state in Project settings.
slot-state = { $state ->
    [making] setting up
    [free] ready
    [busy] in use
    [broken] broken
    [removing] being removed
   *[other] unknown
}
slot-none = none
slot-remove = Remove…
slot-remove-yes = Remove
slot-remove-keep = Keep
# @arg n: i64
# @arg ready: i64
slot-remove-ask = Remove slot { $n }? Its teardown script runs, then { $path } leaves git's worktrees and its folder is deleted. The pool makes a new slot later if fewer than { $ready } are ready.
# @arg n: i64
slot-removing = Removing slot { $n }…

## A project's menu in Threads.
project-menu-new-thread = New thread
project-menu-copy-path = Copy path

## Modes (DESIGN.md §4.9): what an agent asks before it does something.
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
# A transcript's line where the agent's mode is set: as the thread starts, and when it changes.
# @arg name: []u8
# @arg tip: []u8
entry-mode-text = Mode: { $name }. { $tip }.

## Approvals (DESIGN.md §4.9): a card in the transcript while an agent waits, and its answer after.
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
# A sub-agent of the agent asks, not the agent itself.
# @arg who: []u8
approval-sub-agent = { $who }'s sub-agent
# Why the agent asks, in its own words.
# @arg why: []u8
approval-why = It says: { $why }
# Where a Codex command runs, and how Codex itself reads it (a command a line).
# @arg cwd: []u8
approval-cwd = In { $cwd }
# @arg actions: []u8
approval-actions = Codex reads it as:
    { $actions }
# The link from a card to the tool call it asks about, and its tooltip.
approval-show-call = Show the call
approval-show-call-tip = Open the tool call this approval is for
approval-allow-once = Allow once
approval-allow-once-tip = Allow it this one time
# Allow once where the answer also lets Codex write anywhere under a folder from then on.
# @arg root: []u8
approval-allow-once-root-tip = Allow this edit, and let Codex write anywhere under { $root } from now on, without asking
# What allowing a request with a folder (Codex's grantRoot) also does, always shown on its card.
# @arg root: []u8
approval-root = Allowing this also lets Codex write anywhere under { $root } from now on, without asking.
approval-allow-always = Allow for this agent
# What allowing for this agent allows, exactly ($kind: command, command_exact, file_edit, or
# tool), with the tool's name; its patterns follow, a line each.
# @arg kind: []u8
# @arg tool: []u8
approval-always-head = { $kind ->
    [command] From now on, this agent in this thread runs { $tool } commands that start with these words without asking, when they are plain words only (letters, digits, spaces and . _ / : @ + = -); any other command is asked about again:
    [command_exact] From now on, this agent in this thread runs this exact { $tool } command without asking, written exactly so (it isn't plain words, so only itself):
    [file_edit] From now on, this agent in this thread edits files like these without asking, with any edit tool, inside its slot:
   *[tool] From now on, this agent in this thread uses this tool without asking, with any input:
}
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
# Why Allow for this agent can't be given ($why: plan, sub_agent, network, command_input, root,
# or other): it is asked every time.
# @arg why: []u8
approval-always-never = { $why ->
    [plan] A plan is approved one at a time.
    [sub_agent] A sub-agent's request is asked about every time.
    [network] Reaching a network host is asked about every time.
    [command_input] Typing into a running command is asked about every time.
    [root] Leave to write anywhere under a folder is asked about every time.
   *[other] The server makes no rule of this request: it is asked about every time.
}
# A button's key, on a line of its own in its tooltip.
# @arg keys: []u8
approval-keys = Key: { $keys }
approval-deny = Deny…
approval-deny-tip = Deny, with a message for the agent if you like
approval-deny-hint = Why, for the agent (optional)
approval-deny-hint-codex = Codex isn't told why: it takes no message with a refusal
# Codex's deny field: what is typed is kept in the thread's log, not sent.
approval-deny-hint-log = A note for the thread's log (optional)
approval-deny-send = Deny
approval-close = Cancel
# A plan's card: approved, the agent goes on in the mode picked from the menu; or not.
approval-plan-approve = Approve…
approval-plan-approve-tip = Approve the plan; the agent goes on in the mode you pick
# @arg name: []u8
approval-plan-in = Approve, then { $name }
approval-plan-keep = Keep planning…
approval-plan-keep-tip = Keep the agent planning, with what to change if you like
approval-plan-keep-send = Keep planning
# Why it was cancelled ($cancel: stop, turn_ended, process_ended, server_stopped, withdrawn, or
# other).
# @arg cancel: []u8
approval-cancelled = { $cancel ->
    [stop] Cancelled: the turn was stopped
    [turn_ended] Cancelled: the agent's turn ended before an answer
    [process_ended] Cancelled: the agent's process ended before an answer
    [server_stopped] Cancelled: the server stopped before an answer
    [withdrawn] Withdrawn: the agent took its request back
   *[other] Cancelled: the turn or the agent ended before an answer
}
# Where another answer than this app's came from: a paired device, the server's computer (its
# local token), or another window of the same; and that it came before this app's.
# @arg device: i64
approval-on-device = on Device { $device }
approval-on-server = on the server's computer
approval-elsewhere = in another window
approval-came-first = another answer came first
# An answer and where it came from.
# @arg said: []u8
# @arg where: []u8
approval-answered-where = { $said } ({ $where })
# The bar over the composer while an approval waits and its card is out of view: what the oldest
# asks for, how many more wait, and the button that brings it into view with the keys.
# @arg what: []u8
# @arg more: i64
approval-bar-more = { $what } · { $more } more waiting
approval-bar-show = Show
approval-bar-show-tip = Scroll to the waiting approval and give it the keys
# How it was answered ($answer: once, always, deny, rule, cancelled).
approval-answered = { $answer ->
    [once] Allowed once
    [always] Allowed for this agent
    [deny] Denied
    [rule] Allowed without asking: an earlier "Allow for this agent" covers it
    [cancelled] Cancelled: the turn or the agent ended before an answer
   *[other] Answered
}
# Allowed by the server because the agent's mode ($name) doesn't ask for it.
# @arg name: []u8
approval-by-mode = Allowed without asking: the agent's mode, { $name }, doesn't ask for this
# How it was answered in a few words, on an answered card's line ($answer: once, always, rule,
# mode and plan_approved with the mode's $name, deny, plan_kept, stop, turn_ended, process_ended,
# server_stopped, withdrawn, cancelled).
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
    [server_stopped] Cancelled: the server stopped
    [withdrawn] Withdrawn
   *[cancelled] Cancelled
}
# @arg message: []u8
approval-denied-with = Denied: { $message }
approval-not-told = (Codex takes no message with a refusal: it wasn't told why.)
# @arg name: []u8
approval-plan-approved = Approved; the agent goes on in { $name }
approval-plan-kept = Kept planning
# @arg message: []u8
approval-plan-kept-with = Kept planning: { $message }

## The Roles panel (DESIGN.md §4.3, §6.1): a project's roles, their briefs and versions.
roles-project-tip = The project whose roles show
roles-no-project = No project yet: add one in Threads.
roles-loading = Reading the roles…
roles-offline = Its server can't be reached: its roles come once it is back.
roles-empty = No saved roles in { $project } yet. An agent added with a new role researches the job and saves one; it is listed here from then on.
roles-new-note = New roles are made by adding an agent with a new role, so each starts with its research.
# A project's deleted roles, under the others: a fold.
roles-deleted = Deleted
# A role's version, and what it suggests, in the list.
# @arg version: i64
roles-version = v{ $version }
roles-no-suggestion = no suggestion
roles-pick = Pick a role to read its brief and versions.
roles-reading = Reading the brief…
roles-read-failed = The brief couldn't be read: { $why }
# Under a role's name: its version now, who saved it and when.
# @arg version: i64
roles-saved-line = v{ $version }, saved by { $who } · { $when }
# @arg version: i64
roles-deleted-line = Deleted in v{ $version } by { $who } · { $when }. Restore any version to bring it back.
roles-rename = Rename…
roles-copy = Copy to project…
roles-delete = Delete…
roles-suggested-agent = Suggested agent
roles-model = Model
roles-effort = Effort
roles-mode = Mode
roles-none = None
roles-brief = Brief
roles-edit = Edit
roles-editing = Editing: Save keeps it as a new version
roles-versions = Versions
roles-column-version = Version
roles-column-by = Saved by
roles-column-when = When
roles-current = current
roles-compare = Compare
roles-restore = Restore
# @arg next: i64
roles-versions-note = Restore saves an old version as v{ $next }, so nothing is lost. Compare shows its brief against the current one, in the Changes tab's colours. Agents already using the role keep their brief until their next session starts.
# Who saved a version.
roles-by-you = You
roles-by-server = The server's computer
roles-by-unknown = Someone unknown
# @arg device: i64
roles-by-device = Device { $device }
roles-by-agent = { $who }, in “{ $thread }”
# An agent the thread list no longer names: its number.
# @arg agent: i64
roles-by-agent-number = Agent { $agent }
# What a version did, after who saved it.
# @arg version: i64
roles-by-restored = { $who }, restoring v{ $version }
roles-by-deleted = { $who }, deleting it
# @arg version: i64
roles-by-copied = { $who }, copying { $project }'s v{ $version }
# The bar at the panel's foot.
# @arg next: i64
roles-unchanged = Saved. A change to the suggestions or the brief saves as v{ $next }.
# @arg count: i64
# @arg next: i64
roles-changed = { $count ->
    [one] 1 unsaved change: Save makes it v{ $next }.
   *[other] { $count } unsaved changes: Save makes them v{ $next }.
}
# Another role picked while changes wait: they stay, and the pick waits for them.
# @arg count: i64
# @arg next: i64
roles-held = { $count ->
    [one] 1 unsaved change: Save it as v{ $next }, or Revert it, before picking another role.
   *[other] { $count } unsaved changes: Save them as v{ $next }, or Revert them, before picking another role.
}
# The role moved on under a draft with changes ($who: who saved its latest).
# @arg base: i64
# @arg latest: i64
roles-moved = Your changes began from v{ $base }; { $who } saved v{ $latest } since. Save over it, copy your brief, or Revert to its v{ $latest }.
# @arg base: i64
roles-moved-deleted = Your changes began from v{ $base }; the role was deleted since. Save over brings it back with them, or Revert.
roles-save-over = Save over
roles-copy-brief = Copy brief
roles-deleted-bar = Deleted: restore a version to bring it back.
roles-saving = Saving…
# @arg version: i64
roles-restoring = Restoring v{ $version }…
roles-brief-empty = A brief can't be empty.
roles-revert = Revert
# Compare: an old version's brief against the current one's.
# @arg old: i64
# @arg new: i64
roles-comparing = v{ $old } against v{ $new }, the current one
# @arg version: i64
roles-compare-reading = Reading v{ $version }…
roles-compare-same = The two briefs are the same; their names or suggestions differ.
roles-compare-close = Close
# Rename.
roles-rename-title = Rename { $role }
roles-name = Name
# @arg next: i64
roles-rename-hint = The new name is saved as v{ $next }; the versions before keep the old one.
roles-name-taken = { $project } has a role named { $name } already.
roles-name-empty = A role's name can't be empty.
roles-name-long = A role's name is at most 100 bytes.
roles-rename-button = Rename
roles-renaming = Renaming…
# Delete.
roles-delete-title = Delete { $role }?
roles-delete-text = It leaves this project's list of roles, and its name is free again. Every version is kept: restoring any brings it back. Agents already using it keep their brief.
roles-deleting = Deleting…
# @arg next: i64
roles-delete-hint = Delete saves v{ $next }, which says the role is deleted; Restore on any version brings it back.
# Copy to another project of the same server.
roles-copy-title = Copy { $role }
roles-copy-to = To
roles-copy-name = Name there
# @arg version: i64
roles-copy-text = Copies v{ $version }, the current version, to that project. The history stays here; the copy says where it came from.
roles-copy-hint = A project of the same server takes it.
roles-copy-none = { $server } has no other project to copy it to.
# @arg version: i64
# @arg next: i64
roles-copy-taken = { $project } has a { $name } (v{ $version }). Pick another name, or add this as v{ $next } of that one.
roles-copy-button = Copy
# @arg next: i64
roles-copy-onto = Add as v{ $next }
roles-copying = Copying…

## Quit while a role's draft holds changes.
quit-title = Quit with unsaved changes?
# @arg count: i64
quit-text = { $count ->
    [one] The Roles panel has 1 unsaved change to { $role }. It is kept nowhere but here: quitting loses it.
   *[other] The Roles panel has { $count } unsaved changes to { $role }. They are kept nowhere but here: quitting loses them.
}
quit-keep = Keep editing
quit-anyway = Quit anyway
