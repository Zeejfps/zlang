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
# A server's state, in the tooltip of its icon in Threads.
server-tip-connected = Connected
server-tip-connecting = Connecting…
server-tip-down = Offline · trying again
server-tip-refused = Refused
# The same, with why ($why: the connection's words).
server-tip-why = { $state }: { $why }
threads-no-projects = No projects yet. Add a git repo with Add project… below.
threads-no-threads = No threads.
threads-no-match = No thread matches.
# A project's button that starts a thread in it, and its menu's items: which agent.
threads-new-in = New thread in { $project }
threads-new-with-claude = New thread with Claude
threads-new-with-codex = New thread with Codex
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
# A thread whose agent waits for an approval.
thread-approval = approval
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
# The composer's hint: the thread's agent ($agent: claude or codex).
composer-hint = Message { $agent ->
    [codex] Codex
   *[claude] Claude
}
composer-tooltip = Enter sends it, Shift+Enter starts a new line
composer-send = Send
## The composer's pictures (attach.ctx): a picture's tooltip (what is sent: its name, its kind,
## its size in pixels, its bytes), its remove button, and why one was not added.
# @arg name: []u8
# @arg kind: []u8
# @arg width: i64
# @arg height: i64
# @arg kilobytes: i64
attach-info = { $name }: { $kind }, { $width } × { $height }, { $kilobytes } KB as sent
attach-remove = Remove the picture
# The name a pasted picture is shown by.
attach-pasted = Pasted picture
# @arg most: i64
attach-too-many = At most { $most } pictures go with a message.
# @arg name: []u8
attach-not-picture = { $name } is not a picture zultree reads (PNG, JPEG, GIF, BMP, WebP).
# @arg name: []u8
attach-too-large = { $name } is too large to send.
# @arg name: []u8
attach-unreadable = { $name } could not be read.
transcript-empty = Nothing yet.

## A transcript entry's heading: who wrote it.
entry-you = You
# An agent's text: the thread's agent ($agent: claude or codex).
entry-agent = { $agent ->
    [codex] Codex
   *[claude] Claude
}
entry-thinking = Thinking
entry-tool = Tool
entry-tool-failed = Tool (failed)
entry-error = Error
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

## Changes and Todos: the thread they follow.
follow-label = Follows the focused thread tab:
follow-none = No thread tab focused yet.
changes-empty = This thread's changes will show here.
todos-empty = This project's todo lists will show here.

## The thread group with no tab open. $keys is the shortcut, as Ctrl+N.
group-no-thread = No thread open
group-new-thread = New thread · { $keys }

## The status bar.
status-running = { $count ->
    [0] No agents running
    [one] { $count } agent running
   *[other] { $count } agents running
}
# The layout shown; a button that opens the layouts' menu.
status-layout = Layout: { $name }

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
add-project-hint = Path to a git repo
add-project-server = Server
# The server picked is one this app has no connection to, so the project can't be added there.
add-project-no-link = This app has no connection to { $server }.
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
