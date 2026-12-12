### zultree's words (the desktop app): the build makes strings.ctx of this file and its
### translations (l10n/build/generate.ctx says how).

-agent = Claude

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

## Threads: the server, its projects, their threads.
threads-filter = Filter threads
# A server on this machine.
server-local = This machine
server-connecting = connecting
server-connected = connected
server-down = offline
server-refused = refused
threads-no-projects = No projects yet. Add a git repo with the Project button below.
threads-no-threads = No threads.
threads-no-match = No thread matches.
threads-new = New thread
    .tooltip = Start a thread in the project of the thread you follow, or the one you picked
threads-add-project = Project
    .tooltip = Add a git repo on the server's machine
thread-running = running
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
composer-hint = Message { -agent }
composer-tooltip = Enter sends it
composer-send = Send
# Above a transcript too long to show whole: how many of its first entries are left out.
transcript-earlier = { $count ->
    [one] { $count } earlier entry not shown
   *[other] { $count } earlier entries not shown
}
transcript-empty = Nothing yet.

## A transcript entry's heading: who wrote it.
entry-you = You
entry-agent = { -agent }
entry-thinking = Thinking
entry-tool = Tool
entry-tool-failed = Tool (failed)
entry-error = Error
# How a turn ended: its number, how ($end: done, interrupted, failed, or other), the tokens it
# took in and gave out.
# @arg turn: i64
# @arg input: i64
# @arg output: i64
entry-turn = Turn { $turn } { $end ->
    [done] done
    [interrupted] interrupted
    [failed] failed
   *[other] ended
}: { $input } tokens in, { $output } out
# The same, with what it cost in US dollars.
# @arg turn: i64
# @arg input: i64
# @arg output: i64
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
about-title = About zultree
about-what = zultree runs Claude Code and Codex agents for you, on a server that starts them and keeps their history.
about-how = This app connects to the server and shows what the agents do.
