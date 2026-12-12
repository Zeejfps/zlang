### zultree's words (the desktop app): the build makes strings.ctx of this file and its
### translations (l10n/build/generate.ctx says how).

-agent = Claude

# The window's title: the program's name.
window-title = zultree

## The side panel: the projects and their threads.
side-projects = Projects
side-no-projects = No projects yet. Add a git repo below by its path on the server's machine.
side-path-hint = Path to a git repo
side-add = Add
    .tooltip = Add the repo as a project
thread-new = New thread
    .tooltip = Start a thread in this project's slot
side-no-threads = No threads.
# A thread's title before it has one.
thread-untitled = New thread

## The thread: its transcript and the composer.
thread-pick = Pick a thread, or start one with New thread.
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

## The status bar: how the connection stands. $server is HOST:PORT; $why is the server's or the
## network's own words.
status-connecting = Connecting to { $server }...
status-connected = Connected to { $server }
status-down = Not connected to { $server }: { $why }. Trying again.
status-refused = { $server } refused the connection: { $why }
