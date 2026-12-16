# zultree: design

How zultree works, as built. What is still to do is in PLAN.md.

zultree runs Claude Code and Codex agents for you. A server on your machine starts the agents,
keeps their history, and gives them copies of the repo to work in. A desktop app connects to the
server, locally or from another machine, and shows everything the agents do.

zultree gives you building blocks, not a workflow. It doesn't decide who works on what, when work
is finished, or how it reaches your main branch. You decide that, by how you use the blocks and
what you tell the agents.

It is also a test bed. Building it should improve ctxlang's std (JSON, WebSocket, processes), the
`ui/` framework, and the language itself. Problems found along the way get fixed where they belong,
not worked around in zultree.

---

## 1. Words used here

| Word | Meaning |
|---|---|
| **Server** | `zultree-server`. Runs on the machine that has the repos. Starts agents and stores everything. |
| **Client** | Any program that connects to a server. First the desktop app `zultree`; later an Android app. |
| **Project** | A git repo on the server's machine. |
| **Thread** | A conversation inside a project, with one or more agents, working in one worktree. |
| **Agent** | One Claude or Codex taking part in a thread, with its own model, effort and permission mode, numbered in its thread (1, 2, 3...). |
| **Turn** | One message to an agent and everything that agent does in reply. |
| **Slot** | A git worktree in the project's pool. Every thread works in a slot, never in the project folder. |
| **Todo list** | A project's one checklist of tasks, some in named groups (groups can hold groups), that you and agents can both read and change. |
| **Role** | A saved brief for an agent: how to do a kind of job. Written by agents, reusable. |
| **zultree tools** | Tools the server offers to agents (through MCP) so they can use zultree themselves. |
| **Event** | One thing that happened in a thread: text from an agent, a command it ran, an approval it asked for. |
| **Log** | The list of a thread's events, in order, each with a number (1, 2, 3...). |

---

## 2. The building blocks

1. **Threads.** A thread has one or more agents and works in one slot. You can add an agent to a
   thread at any time, send a message to any agent in it, and change an agent's model or switch it
   between Claude and Codex.
2. **Todo lists.** Each project has one todo list: tasks, each open, done or dropped, with
   optional notes and links to the threads working on it, at the top of the list or in a named
   group. A group can hold other groups, up to three levels. You and agents can both edit it.
3. **zultree tools.** Agents can read and edit the todo list, start threads, send messages to other
   threads, wait for them, and read their transcripts. "Do items 3 and 4 and have Codex review
   it" is something you say to an agent, and it uses these tools to do it.
4. **Roles.** When you add an agent you can pick a saved role or describe one in a sentence. A new
   role starts with the agent researching the job and saving a brief, which it then works from.
   Roles are optional.
5. **Worktrees.** Every thread gets a worktree from the project's pool, so new threads start at
   once. What happens in git after that is up to you and the agents. zultree never commits, merges
   or pushes.

**Also in:**

- A live transcript: each agent's text, reasoning summaries, and every tool call with its input and
  result, labelled with the agent that did it.
- Approvals: allow or deny what an agent wants to do.
- Stop a running turn. Pick a thread up again after the server restarts.
- A diff view: all of a thread's changes, or one turn's changes. Revert to an earlier turn.
- Desktop notifications when a turn finishes or an agent needs an approval.

**Out:**

- Rules or pipelines that move work between agents on their own.
- Built-in roles.
- Buttons for committing, merging, pushing or opening pull requests.
- A built-in terminal.
- A file browser or editor.
- More than one user. There is one owner, with several devices.
- Running slash commands like `/compact` inside an agent.
- SQLite or any other database.

---

## 3. The programs and libraries

```
zultree/
  PLAN.md
  proto/       the messages server and clients send each other, declared once
  server/      zultree-server
  core/        the client's data and connections; no UI (shared by desktop and Android)
  desktop/     zultree, the desktop app
  fakeagent/   pretends to be Claude or Codex, for tests
  fixtures/    recorded sessions of the real Claude and Codex
  tests/       end-to-end and connection tests
md/            reads markdown into a tree (no UI)
syntax/        colours code: small lexers for common languages
qr/            QR codes, and one drawn in a terminal (for pairing)
l10n/          translations: Fluent files compiled into typed functions, CLDR plurals and numbers
json_gen/      writes JSON readers and writers for marked types at build time
  codec/       the #json_gen::codec attribute and what the generated code calls, which programs
               add to their sources
```

Added to ctxlang std: a JSON reader and writer, SHA-1, base64, the system's random source,
WebSocket (client and server), starting a process that outlives its parent.

Added to `ui/`: more theme colours and following the system's dark or light setting,
localization, a splitter, docked tabs, several windows with floating dock windows, a multi-line text editor, selectable text, a list that only draws what is on
screen and handles rows of any height, markdown display, coloured code, images from the
clipboard, desktop notifications, a way for another thread to wake the window, a completion list
under a field, and menu items marked by a coloured dot.

Everything is built on `main`. Nothing is committed until the owner says so.

---

## 4. How the server works

### 4.1 Agents

- The server runs the real `claude` and `codex` programs and talks to them through their standard
  input and output, in JSON.
  - Claude: `claude -p --input-format stream-json --output-format stream-json --verbose
    --include-partial-messages --permission-prompt-tool stdio --allow-dangerously-skip-permissions
    --permission-mode <mode>`, plus
    `--model`, `--effort`, `--resume <session>`, `--append-system-prompt-file <role brief's file>`,
    `--mcp-config <zultree tools>` and `--allowedTools mcp__zultree` (§4.5).
  - Codex: `codex app-server`. Each process first sends `initialize`, `initialized`,
    `model/list` and `account/rateLimits/read`. The thread is started with `thread/start` (or
    `thread/resume` of the saved Codex thread, with `excludeTurns`) with `cwd`, `model`,
    `approvalPolicy`, `sandbox`, `developerInstructions` (the role brief, §4.3) and
    `config.mcp_servers.zultree` (`url`, `http_headers`, `default_tools_approval_mode = "approve"`,
    `tool_timeout_sec`; §4.5).
    Each message is a `turn/start`, sent once no turn runs. A request's id is its method, with a
    number after a colon for those sent more than once (`turn/start:3`); an answer to an id that
    isn't awaited is dropped. If the resume fails, the thread says so and a new Codex thread
    starts; if that fails, the process ends. Notifications of another Codex thread (a sub-agent's)
    are dropped.
- The permission mode is always passed. Without it Claude uses the user's own default, which may
  be `auto`.
- **Your message's pictures** (§6.3) go with it. Claude gets an image block after the message's
  text, its bytes in base64 (`{"type":"image","source":{"type":"base64","media_type":...,"data":...}}`),
  read from the thread's folder by the task that writes to Claude, not while the server's lock is
  held. Codex gets a `localImage` item after the text in `turn/start`, the picture's file's path. A
  message of pictures alone has no text item. A picture whose file can't be read goes without it,
  and the message says so. Another agent's catch-up says how many pictures your message had, without
  them.
- They use your own logins, so your subscriptions pay for them.
- They use your normal setup: `CLAUDE.md`, `AGENTS.md`, settings, hooks, MCP servers, Codex's
  `config.toml`. zultree only sets the folder, model, effort, permission mode, resume id, role
  brief, and its own tools.
- Each project can add environment variables and point to a different `claude` or `codex`.
- **The models each agent offers**, for the model picker (§6.3), and the model it runs unless
  told:
  - Claude's: its aliases `opus`, `fable`, `sonnet` and `haiku`, each with the efforts `low` to
    `max`. What it runs unless told is the model a process started without `--model` names in its
    `system/init`, kept in memory: not known until such a process has run since the server
    started.
  - Codex's: its `model/list`, which every Codex process asks for, the models it doesn't hide,
    each with its efforts. What it runs unless told is the one it marks `isDefault`. As the server
    starts it asks too, in the background: it starts `codex app-server`, sends `initialize`,
    `initialized` and `model/list`, and ends it once that is answered, or after 30 seconds. A
    `codex` that isn't there, fails or doesn't answer gives nothing, and the list stays empty until
    a Codex process lists it. A list that comes after the 30 seconds is dropped, and a list a
    Codex process gave first stays.
  - What a Claude process runs unless told is learned only from one whose command line names no
    model (`--model`, the server's `--claude-arg`s among it).
- One process per agent in a thread. It starts when the agent gets a message and stays while
  there is work. After 10 minutes with nothing to do it is closed; the next message starts it again
  and resumes the session.
  - Nothing to do: no turn of the agent's runs or was asked, no message waits for it, no approval
    of its waits, its slot isn't being worked on and its last checkpoint is in. Another agent's
    turn doesn't count. The time is the server's `--idle SECONDS`.
  - Closing ends the agent's input, which ends Claude and Codex; one that still runs 5 seconds
    later is killed, with everything it started. A message that comes meanwhile waits and starts
    the next process. Clients see whether the process runs (the thread list's `process`).
  - The new process starts in the agent's mode, model and effort then (`--permission-mode`,
    `--model`, `--effort`; Codex's policy, sandbox and model on `thread/resume`, its model and
    effort on each `turn/start`).
  - A session that can't be resumed (Claude's `result` that fails before any `system/init`, as for
    a session that is gone; Codex's error answer to `thread/resume`) is a `session_lost` event with
    the agent's words. Claude's process is killed and your messages it had wait again; the next
    process starts a new session. Codex starts a new thread in the same process. The next message
    starts with a note that the earlier session couldn't be resumed, then the thread so far (a
    catch-up, §4.2).
- **Stop:** ask one agent to stop its turn. If the turn has not ended after 5 seconds, kill the
  agent and everything it started, and mark the turn as interrupted. Messages waiting for the agent stay,
  and none goes to it until the stopped turn has ended; a client can take one out before the
  agent has it (`remove_message`, a `message_removed` event).
- Stop's 5 seconds start when the Stop comes, whatever the agent is doing, and only the turn it
  was asked for is killed. Codex's stop is sent once Codex's id of that turn is known.
- A process that ends during a turn ends it: what streamed is kept whole, a running tool ends
  failed, and the turn ends failed (interrupted after a Stop). Messages it took that never started
  a turn, and an exit code other than 0, get an error. A process that ends before any turn starts
  while messages wait is started again after 1 second, then 2; after the third such end the
  messages are dropped with an error. A process whose output has ended is killed 5 seconds later.
- A thread or an agent of neither Claude nor Codex is refused when it is made or added.
- As the server stops (Ctrl-C, SIGTERM, Windows closing the console or shutting down), it starts
  no agent, gives none a message, asks each running turn to stop (cancelling its approvals) and
  closes the other processes; then it closes its connections and its listener. What still runs 5
  seconds later (2 when the system asks: Windows ends a program 5 seconds after it asks) is
  killed, with everything it started, and the turns end interrupted in their logs, written by the
  server itself for an agent that didn't finish within a second more. A second Ctrl-C ends the
  server at once. A Ctrl-C typed in the server's terminal or console doesn't reach an agent:
  it runs in a group of its own (a console process group of its own, with Ctrl-C off, on
  Windows). A server that dies writes
  nothing: loading a log whose turn was left open ends it interrupted, and says which messages
  didn't run (a `message_removed` event each). A script or git that runs as the server stops is
  killed. A message the agent's process took and never started a turn for, or that is dropped
  after failed starts, gets a `message_removed` event besides the `error`.
- An agent's process runs in a group of its own (a Job Object on Windows, a process group
  elsewhere) that is killed with it, and dies with the server. On Windows a server that dies takes
  the whole group with it. On Linux only the agent dies with it (`PR_SET_PDEATHSIG`), and on macOS
  nothing does. So the server lists each group it starts (an agent's, a script's) in the data
  folder's `groups` folder while it runs, and takes it off once it has ended. A server that
  starts ends what is left of each group listed there, if it is still that group and not one that
  took its number since, then empties the folder. It ends no other process. Before a process
  starts, the server checks that it can list its group (it makes the folder, writes a file there
  and removes it); where it can't, the process doesn't start, and its start fails (an agent's
  `error` event, a failed start that is tried again; a script's failure). One whose group can't be
  listed once it has started (the folder changed in between) is ended and waited for at once, and
  fails the same way. (std can't start a process held before it runs anything, which would close
  that gap: it would need `proc::Options` to start one suspended and a `proc::resume`, or the
  group's mark before the start.) A group is taken
  off the list only once its process has been waited for: one killed and not waited for (its task
  stopped as the server stops) stays listed, for the next server. A log line that can't be read is
  kept in `events.jsonl.bad` and replaced by an error event, so the log always loads; an
  approval of an agent the log no longer has (its `agent_added` was such a line) is cancelled in
  the log alone.
- Writing to an agent that has closed its input fails, and doesn't end the server.

### 4.2 Several agents in a thread

M5 step 1 built this (`server/src/hub.ctx`, `agent.ctx`, `transcript.ctx`).

- A thread has any number of agents. Each has a number in the thread (1, 2, 3... in the order they
  were added, never reused), a program (Claude or Codex), a model and an effort (empty: the
  program's own), a mode (§4.9), a name (empty: none; clients show its program and number,
  "Codex 2"), and a role (§4.3: none, a saved role's version, or a new role it researches).
- A new thread has agent 1, of the program, mode, model, effort and name the request gives. More
  are added at any time (`add_agent`), in the mode the request names, else the project's.
- All agents in a thread share its slot.
- Each message you send goes to one agent (`send`'s `agent`). The composer remembers the last one
  you picked for each thread (§6.3).
- Each agent has its own: messages waiting, process (started, closed when idle and resumed on its
  own), session, mode, Stop, approvals and allows for this agent, and files in the thread's folder
  (agent 1's `raw.jsonl` and `stderr.log`, agent N's `raw-N.jsonl` and `stderr-N.log`). Every event
  names its agent. The thread list gives each agent with its program, model, effort, mode, name,
  whether it is working, its approvals waiting and whether its process runs.
- A thread runs one turn at a time, whichever agent's. A message goes to its agent only when no
  other agent's turn runs or was asked and no other agent holds a message whose turn hasn't started
  (Claude takes several at once), and your messages go in the order you sent them, whichever
  agents they are for: a message waits while an older one to another agent waits. Turns and items
  are numbered in the thread.
- **Catching up:** when an agent gets a message after other agents have worked, it starts with a
  catch-up: the turns other agents ran since this agent's last turn started, oldest first, each
  with the agent's name, your message that started it, the agent's texts, a line for each tool it
  called (its kind and its command, file, pattern or query; a Codex file change's paths; how it
  failed, a command's exit code), its errors, and how it ended if it didn't end done. A text over
  4,000 bytes keeps its first 1,000 and its last 3,000 bytes. A text's lines after its first are
  indented, and a tag that would close one of zultree's frames is broken (`< /zultree-`), so no
  text passes for a line of the frame.
  - Its size is the project's catch-up size (16,000 tokens unless changed; 1,000 to 500,000, so its
    event fits in one message a client takes, 16 MiB, however its text is escaped), a token counted
    as 4 bytes of its whole text, its frame and notes included. Turns go in newest first while they
    fit; the newest goes in even alone, cut to the size, and counts only the messages and tool
    calls it keeps whole. The turns left out are named, and the `read_thread` tool (§4.5) reads
    them.
  - It goes after the notes of a revert or a session lost, before your message. It is written as a
    `caught_up` event as the message goes: what it held (turns, messages, tool calls, turns left out)
    and its text. Nothing to catch up on, no catch-up.
  - It is sent once: an agent has seen what came before its turn once that turn starts, and a
    process given it doesn't give it again with another message (Claude takes several before their
    turns start). A message that goes back unstarted to a new process (a process that ended, a
    session lost) carries a new catch-up, of what its session hasn't seen. A process resumed later
    is sent nothing again.
  - A new session (after a session lost, or another program) is caught up on the whole thread, the
    agent's own turns too ("you"), once, up to the size.
- **Taking an agent out** (`remove_agent`): refused while its turn runs, or your messages or its
  approvals wait for it, and for the thread's only agent not taken out (a thread keeps one). Its
  process is closed; it stays in the list, taken out, with its events, and takes no more messages;
  what its process still asks for approval is refused, with no event. A thread has at most
  4,294,967,295 agents in its life; past them, adding one is refused.
- An agent's model, effort and name, in every request, are held to §4.5's limits.
- **Changing an agent** (`change_agent`): its model, effort and name apply from its next turn.
  Claude's process, once it runs no turn, is closed, and the next starts with the new model and
  effort, resuming the same session (Claude keeps a session's conversation through another model:
  §10); Codex gets them on its next `turn/start`, in the same process. Neither needs a catch-up.
  Codex keeps a model or effort it was given, even through a resume (§10): one set back to the
  program's own stays as it was until the agent's next new session.
- **Switching program** (`change_agent`'s `kind`): refused while the agent's turn runs or something
  waits for it. Its session ends; its model and effort are the ones the request gives, else the
  program's own. Its process is closed once it holds no turn, whatever it hasn't answered (a
  process claimed before the switch doesn't start), and nothing that process says of a session
  after the switch counts, a switch back to the same program included. Its next message starts the
  program it is now in a new session, caught up on the whole thread.
- Turns in the catch-up name an agent by the program it was then. A client names each event by its
  own agent (the desktop's transcript and approval cards too).

### 4.3 Roles

M5 step 4 built this (`server/src/role.ctx`, `core/client.ctx`).

- A role is a brief for agents that do a kind of job: how to do it, what to check, which tools to
  use. zultree has no built-in roles.
- **Versions:** a role has versions, numbered from 1, and every version is kept. A version holds
  the role's name, its brief, and the program, model, effort and mode it suggests (each may be
  none), who saved it and when. What a role is now is its latest version.
- Each change adds a version:
  - **Save:** a new name, brief or suggestion. Saving under another name renames the role. A save
    that would make a version the same as the latest makes none. A client's save may name the
    version it was made from (`save_role`'s `base`, protocol 18): one whose role's latest is
    another is refused, so a save never goes over a version its sender didn't see.
  - **Restore** an old version: a new version, the same as the old one, that says which it
    restores.
  - **Delete:** a new version that says the role is deleted. A deleted role is out of the tools'
    lists and frees its name. Restoring any of its versions brings it back.
  - **Copy** to another project, under the role's name or another (`copy_role`'s `name`,
    protocol 18): a new version of that project's role of that name, or a new role there. It says where it came from. Only the version copied goes, not the history.
- Roles are numbered in their project from 1, and versions in their role from 1; neither number
  is ever given again, not even after a damaged file. The file keeps the next of each. Among a
  project's roles that aren't deleted, no two have one name, the case of ASCII letters aside:
  std has no Unicode case folding, so other letters count as written (`Éditeur` and `éditeur`
  are two names).
- Limits: a name is 1 to 100 bytes with no control characters, a brief 1 to 100,000 bytes of
  anything; a suggested model and effort are held to §4.5's limits. A project has at most 1,000
  roles, a role at most 10,000 versions, and its roles' file at most 64 MiB.
- **Stored** in `projects/<id>/roles.json`, every role with every version, written whole to a new
  file and renamed over the old after each change, before any client is sent it. A change whose
  file can't be written is undone and fails. One that can't be read, or is over 64 MiB, is kept as
  `roles.json.bad` (one too large renamed whole), and the project starts with no roles, its next
  number past every number in the file. A role or a version that doesn't fit (a number given
  twice, out of order or too large, a name or brief out of bounds, a suggestion the server won't
  use, a name a role before it has) is left out, its number used up, and the file kept as
  `roles.json.bad` too. The server says so as it starts, and
  starts.
- **Live:** every client is sent each project's roles (the latest version of each, deleted ones
  too) on connecting, and again after any change (`roles`). `read_role` gives a version's brief
  and every version's details. `save_role`, `restore_role`, `delete_role` and `copy_role` change
  them; their reply's `made` is the role. Who made each version is recorded: you, a device, or an
  agent.
- **Adding an agent** (`new_thread`, `add_agent`, the tools' `start_thread`):
  - **With a saved role:** the agent gets the role's latest version, and records the role and the
    version. What the request leaves out, the role's suggestions fill in: program, model, effort,
    mode. A model or an effort given empty is the program's own, never the role's (the app says
    them always, "" for Default). A request that names no program needs a role that suggests one. A deleted role is
    refused.
  - **With a new role,** a sentence of at most 1,000 bytes: the agent's first message starts with
    a note that tells it to research the job (a good approach, the tools there are, what the repo
    already has), save a brief with the `save_role` tool, and then do its task from that brief. The
    note goes until a turn of the agent's starts. The first role the agent saves is then its role,
    at the version it saved: the save and the taking go together, or the save fails and is undone
    (its numbers stay used up). A thread in no project has no roles, so a new role there is
    refused.
  - A request that names a saved role and a new one is refused.
  - **Plain:** no role.
- **The brief reaches the agent** as each of its processes starts, never on a command line:
  Claude's in a file of the thread's folder (`brief.md`, agent N's `brief-N.md`), written just
  before and named by `--append-system-prompt-file`; Codex's as `developerInstructions` in
  `thread/start` and `thread/resume`. An agent whose role's version is gone (a damaged
  `roles.json`) starts without it, and an error says so.
- An agent keeps the version it has while roles change: a resumed or new session of the same
  program gets the same brief. A switch of program (§4.2) starts it on the role's latest version,
  unless the role is deleted, in the switch's own event. A Claude started without a brief has no
  brief file: one an earlier process had is removed. A role is picked as an agent is added; `change_agent` doesn't change
  it.
- Rename and delete are for clients only: the tools save, read and list.

### 4.4 Todo lists

M5 step 2 built this (`server/src/todo.ctx`, `core/todos.ctx`); M8 step 5 made it one list a
project.

- **One list a project.** Every project has exactly one todo list. It is always there, so a task
  can be added at once, with nothing made first.
- **Tasks.** A task (an *item* in the protocol) has text, a state (open, done or dropped), notes
  (empty: none), the threads linked to it (in the order they were linked), and who made its last
  change, and when: you (a client with the server's local token), a paired device (its number), or
  an agent of a thread (the thread and the agent's number, with the zultree tools: §4.5).
- **Groups.** A group is an optional named section of the list. A task is either at the top level
  of the list or in one group. A group is either at the top level or in another group, at most
  three deep (`proto::GROUP_DEPTH_MOST`): a group at the top level is one deep, a group in it two.
  The top level's tasks come first, then its groups; each group shows its own tasks, then the
  groups in it. The groups in each place have an order, and so do the tasks of the top level and
  of each group (protocol 25).
- Whether a group is folded is not part of the list: each app keeps its own folds (§6.4).
- Groups and tasks are numbered in their project, each kind from 1. A number is never given again,
  a deleted one's neither. Numbers and versions go up to 2^53 - 1; a change past that is refused.
- A group's name is 1 to 1,000 bytes, a task's text 1 to 10,000, its notes at most 100,000. A task
  links at most 100 threads.
- **Changes**, each one request (`change_todos`):
  - tasks: add (at the top level, or in a group), edit its text or notes, set its state, link and
    unlink a thread, move (within the top level or a group, or between them), delete;
  - groups: add (at the top level, or in a group), rename, move (within its place, or into another
    group or the top level), delete. A group can't go into itself or a group in it, and a change
    that would put a group, or a group in it, more than three deep is refused.
  - Deleting a group says what happens to what it holds. Kept, its tasks move to the end of the
    tasks of the place it was in (the top level, or the group it was in), and its groups to the end
    of the groups there, in their order. Deleted, its tasks, the groups in it at any depth and
    their tasks all go.
  - An edit names the fields it changes, and the others stay: two edits of different fields of
    one task both stay; of one field, the later wins.
  - A place is a number from 0 among the tasks of the top level or of a group (for a group, among
    the groups in the place it goes to), without the one moved. None, or one past the end, is the
    end. A group's move that names no place to go to stays in its own.
  - The server makes changes one at a time. A change to a group or task that was deleted is
    refused, saying so ("item 7 was deleted"); one that never was, too ("the project has no item
    7"). A change that changes nothing (a name, text, notes or state as it was, a link that is
    there, an unlink of one that isn't, a move to where it is) works and is no change.
  - A link names a thread of the project; any other thread is refused. A link stays when its
    thread is archived or no longer listed; a client shows which from the thread list.
  - The reply to an add says what it made (`made`), and core keeps it by the request's number.
- **Versions:** each change is a record (`proto::TodoRecord`): its number, one past the last (the
  list's version), when, who, and the change with the ids and places the server gave it.
- **Live:** a client follows a project's list with `subscribe_todos{project, after}`. With `after`
  0, or a version the server can't go on from, it is sent the list whole first (`todos`, in pieces
  of about 1 MiB: the groups, each with the group it is in, then the tasks, each in its order), then every record as it is made
  (`todo_changes`), as is every other client that follows the project. The server keeps the
  records since it started, at most 16 MiB of them; a client that follows from a version among
  them is sent only the records after it. The project list doesn't carry the list.
- **core** follows every project the server lists and keeps its list (`client::ProjectTodos`),
  making each record as the server made it. On a new connection it follows them again from the
  version it has; a record that doesn't follow on from that version, it asks for the list whole
  again. `ask_change_todos` makes a change and gives its request's number; `take_made_todo` of that
  number is what an add made, and `take_todo_result` how it came out: made, or refused with the
  server's words (or that the connection dropped before the answer; an answer that came before
  the drop, still in the inbox, wins).
- **Stored** in `projects/<id>/todos.json` (format 3: each group names the group it is in; a file
  of format 2, whose groups name none, is read with every group at the top level): the list whole, its version and each kind's
  next number, written to a new file and renamed over the old after each change, before any client
  is sent it. Everything else a change needs is made first (the list as it will be, as a copy, the
  file's text, the record and room for it), so a change whose file can't be written leaves the
  list, its version and next numbers as they were, and one whose file is written is sent. A server
  that stops while it writes leaves the file as the change before left it.
  - A file is held to the limits a change is. One that can't be read (or of a format the server
    doesn't know) is kept as `todos.json.bad`, and the project's list starts empty, its numbers
    past every number written in it, and its version 2^32 past those. An entry that doesn't fit (a
    number given twice or past the most, a task of no group or of no state the server knows, a
    name, text or notes too long, more than 100 links, a group whose groups above it don't reach
    the top level within three levels: one in a group left out, groups in each other, one too deep,
    with what is in it) is left out, its number used up, the version
    one past the file's, and the file kept as `todos.json.bad` too. Either way every client is
    behind the version, and is sent the list whole. The server says so as it starts, and starts.
  - **Migration.** A file of format 1 (from before M8 step 5: several lists, each with groups) is
    made one list as the server starts:
    - Where the file had one list, its groups become groups at the top level, in their order.
    - Where it had more, each list becomes a group at the top level, named as the list, in their
      order, numbered after every group number written in the file; its groups go in it, in
      theirs. A list with no groups is an empty group.
    - Tasks keep their ids, groups, states, notes, links and authors; groups keep their ids.
    - The old file is kept as `todos.json.v1`, and the list is saved in format 3 at once, its
      version one past the old file's, so every client is sent it whole.
- The zultree tools (§4.5) make the same changes (`todo::change`, the caller as who) and read the
  same list (`todo::find_todos`).

### 4.5 zultree tools

M5 step 3 built this (`server/src/mcp.ctx`, `tools.ctx`).

- The server offers the tools over MCP, on its own port, at `/mcp`: MCP's Streamable HTTP, one
  JSON-RPC message a POST, each answered with plain JSON. It speaks protocol versions 2025-11-25,
  2025-06-18 and 2025-03-26; a client that asks for another gets 2025-11-25.
  - `initialize` makes a session. Its id comes back in `Mcp-Session-Id`, and every later request
    carries it and the same caller's token. A request without one gets 400; one with an id the
    server doesn't have gets 404, and the client starts again. A later `MCP-Protocol-Version` that
    isn't the session's gets 400. A DELETE ends a session. A caller keeps 8 sessions and the
    server 1,024, dropping the oldest; none last through a restart.
  - A caller has at most 16 requests under way (429 past them). A body comes within 30 seconds
    (408), and is at most 4 MiB.
  - Methods: `initialize`, `ping`, `tools/list`, `tools/call`. Any other request gets "method not
    found" (Claude's `server/discover` among them). A notification gets 202, with no body. A GET
    gets 405: the server sends nothing of its own.
  - A body that isn't JSON gets a parse error, one that isn't a JSON-RPC message an invalid
    request, both with 400: a batch, an id that is null or neither a string nor an integer, a
    message with neither a method nor an id and a result or an error. An `initialize` whose
    params don't name a protocol version gets "invalid params". A body over 4 MiB gets 413.
- **Who calls:** each request carries `Authorization: Bearer TOKEN`.
  - An agent's token: each agent's process gets a new one as it starts. It works until that
    process ends, the agent is taken out, or its thread is archived. Calls with it are by that
    thread's agent.
  - A paired device's token, for a Claude Code session outside zultree: calls are by that device.
    Once the device is revoked, it stops working at once.
  - The local token: calls are by you.
  - Anything else gets 401, after a fixed delay. A request whose `Host` doesn't name the server
    gets 403: an address it listens on (any port, as a tunnel's own may stand in front), and,
    where that is a loopback address, any loopback address and `localhost`. A server on a
    Tailscale address takes that address only: it can't know its MagicDNS name, so a device names
    the address. A server on every address of a family (`0.0.0.0`, `::`, which it can't list)
    takes any address of that family and `localhost`, and no other name. An `Origin`, where a
    request has one (Claude Code and Codex send none), is held to the same, but of a server on
    every address, only a loopback address of that family and `localhost`.
  - Tokens and session ids come from a generator the server seeds from the system's random source
    as it starts. A token is never written to a file, a log, an event or a command line: Claude
    gets it in its environment, `ZULTREE_TOOLS_TOKEN`, which its `--mcp-config` names
    (`Bearer ${ZULTREE_TOOLS_TOKEN}`); Codex in its `thread/start`. It is forgotten as the process
    ends, before anything else is done.
  - A call that changes something, or waits, goes on only while its token is still its caller's:
    a wait ends, and a thread a start would add isn't added, once the agent's process has ended,
    its thread is archived, the agent is taken out, or the device revoked.
- **Agents get the tools as they start** (§4.1, §10): Claude with `--mcp-config` (JSON on its
  command line, never a file, the token named, not written) and `--allowedTools mcp__zultree`; Codex with
  `config.mcp_servers.zultree` in `thread/start` and `thread/resume`: `url`, `http_headers`,
  `default_tools_approval_mode = "approve"` and `tool_timeout_sec` 3,660.
- **What a caller reaches:** an agent, its own thread's project only (a thread in no project,
  only itself). A device or you reach every project, and name one (`project`) where the server
  has several.
- **Model, effort and name** (here and in every request that takes them, §4.2): a model and an
  effort are at most 100 letters, digits and `. _ : / [ ] -`, as they go on the agent's command
  line; a name is at most 200 bytes, with no control characters.
- **The todo list** (§4.4), one a project:
  - `read_todos`: the list whole, the top level's tasks, then each group at the top level (its id,
    name and how many of the tasks in it at any depth are done) and its tasks, then the groups in
    it the same way (each saying the group it is in), each task with its id, state, text, notes,
    links and who changed it last.
  - `add_todo_item`: a task, at the top level, or in a group where `group` is given.
  - `edit_todo_item`, `set_todo_state`: a task's text or notes, its state.
  - `add_todo_group`: a group, at the top level or in the group `parent` names, whose id
    `add_todo_item` takes.
  - Each change is by the caller. Moving, renaming and deleting are left to clients.
- **Threads:**
  - `start_thread`: an agent of Claude or Codex, its first message, its mode, model, effort and
    name, a slot (`new`, the default, or `mine`), and for a new slot the branch to start from. The
    new thread's parent is the caller's thread. The thread and its first message are made as one:
    a start that fails leaves no thread, no folder, and no branch or base ref of it, and gives
    its slot back. A slot is never made past the project's most: the call says the pool is full
    instead.
  - `send_message`: to an agent of a thread (its first agent not taken out, unless named), as your
    message is, marked as the caller's. An agent's message reaches the other agent in a
    `<zultree-message from="thread N's agent M">` frame that says it isn't the user's, its text
    unable to close the frame.
  - `wait_for_turn`: waits until the thread has no turn running and no message waiting, then
    answers how its last turn ended (by the program its agent was then), its errors, and the
    agent's last text (`max_bytes` of it: 100,000 unless given; 1,000 to 1,000,000). Whether the
    thread has settled and what it answers are read at once. Where the last message to the thread
    didn't run (its agent couldn't start, or it was taken out), the call fails, with the errors
    that say why. It answers early when an agent of the thread waits for an approval, and at its
    timeout (300 seconds unless given; at most 3,600), saying so. A thread can't wait for itself,
    nor for a thread that waits, through the threads it waits for, for it.
  - `read_thread`: the thread's turns as a catch-up writes them (§4.2), with who sent each
    message, but each text whole up to 1,000,000 bytes, so it has whatever `wait_for_turn` gave.
    Without `from_turn`, its last turns that fit; with it, that turn and those after. At most
    `max_bytes` (30,000 unless given; 1,000 to 1,000,000); a first turn over it is cut. It names
    the turns left out, and the `from_turn` that reads on.
  - `list_threads`: each thread's id, title, whether it works or waits for an approval, its
    agents (number, name, program, mode, model), its parent, and the thread whose slot it works in.
    Archived threads only when asked.
- **A thread in the caller's slot** (`slot: mine`) works in that slot, as another agent of the
  caller's thread would, and holds no slot. Its `host` is the slot's own thread (a thread started
  in such a thread's slot gets the same host). It makes no branch and takes no checkpoints; its
  changes and revert are refused, as they are its host's. Archiving it closes its agents and
  touches no slot. Unarchiving it puts it back in its host's slot, and is refused while the host
  is archived. The host's archive is refused while such a thread is live or being archived, and
  its revert while such a thread has work; while the host's slot is reverted or archived, no
  agent of such a thread starts a turn. A server that stopped between a host's archive and such
  a thread's archives that thread too as it starts.
- **Modes:** the tools never ask for approval, in any mode (§4.9), as they act only through
  zultree. So an agent can't use them to do more than its own mode lets it do. A thread it starts
  runs in a mode no freer than its own (Plan, Ask, Auto-edit, Full, strictest first): its own,
  where it names none and the project's is freer. It can't send a message to an agent whose mode
  is freer than its own, nor to one the user allowed something for it alone ("allow for this
  agent", §4.9): that is the user's trust in that agent, not in another. A device or you may do
  both.
- A call that fails answers why in words, and changes nothing.
- **Roles** (§4.3): `list_roles` and `read_role` (any version, by name) see the roles that aren't
  deleted. `save_role` (name, brief, suggestions) saves a version of the role of that name, or a
  new role, by the caller. Any caller that reaches the project may save. A role an agent saves
  suggests no mode freer than its own.
- `start_thread` takes `role` (a saved role's name) or `new_role` (a sentence), as §4.3 says, and
  its `agent` may be left out where the role suggests a program. A role's suggested mode is held to
  the caller's, as the project's is; a mode the call names that is freer is refused. As the thread
  is added the caller's mode is checked again: one the user made stricter meanwhile refuses a
  freer thread.

### 4.6 Events

- The server turns everything Claude and Codex say into one shared set of events, so clients
  don't need to know which agent they are looking at. Every event names the agent it came from.
  - **Thread:** turn started, turn ended (with usage and cost), error, status changed, agent
    added (its program, model, effort, mode, name, role and version, or new role), role taken
    (an agent's role and version from its next process), agent changed (its program, model,
    effort and name now, whether its session ended, and its role's latest version after a switch
    of program), agent taken out, agent caught up
    (§4.2).
  - **Content:** a message (yours, or one sent with the zultree tools, which names who sent it, and
    the pictures sent with it: each one's name, kind and size), agent text (streamed in pieces,
    then whole), reasoning summary.
  - **Tools:** tool started, tool output (streamed), tool ended. The kinds are command, file edit,
    file read, search, web, MCP, sub-agent, zultree tool, other. A file edit carries its diff; a
    command carries its exit code.
  - **Diff:** the turn's diff, once at its end (Codex only).
  - **Checkpoints:** a turn's checkpoint, with the files it changed; the files reverted.
  - **Approvals:** approval asked (with the agent's id of the tool call it asks for, where the
    agent gives one: Claude's tool_use_id, Codex's item id; why the agent asks, in its words; and
    whether a sub-agent of the agent asks), approval answered (how, who answered, and why it was
    cancelled).
  - **Plan:** an agent's to-do list changed.
- A project's todo list has records of its own (§4.4), not a thread's events.
- Anything that doesn't fit becomes an "other" event with the original JSON, so nothing is lost.
- When a streamed item finishes, its final event holds the whole text. Loading old history can
  skip the pieces.

### 4.7 Storage

- The server's data folder is `%LOCALAPPDATA%\zultree\` or `~/.local/share/zultree/`, or set by a
  flag.
- Each thread has a folder:
  - `events.jsonl`: the log, one event per line. This is the only source of truth.
  - `raw.jsonl`: every line Claude or Codex sent, exactly as sent. Used to fix bugs and rebuild a
    log. Clients never see it. Agent 1's; agent N's is `raw-N.jsonl`, and its standard error
    `stderr-N.log` (agent 1's `stderr.log`).
  - `pictures/`: the pictures sent with your messages, each a file named by the SHA-1 of its bytes
    and its kind's extension, written whole (to a file of its connection's own, then renamed)
    before the message's event names it; a picture sent twice is one file, and a file of its name
    holding other bytes is written over. A message the server would refuse (to an archived thread,
    to an agent taken out, too long) is refused before any picture is kept.
  - `meta.json`: the project, agent 1's program and the mode it starts in, where the thread
    works, the thread whose agent started it, the thread whose slot it works in (§4.5), and the
    branch its branch was made from (its commit where it was made from none; none for a thread
    from before M7 step 5, or one in another's slot). Its agents, and any change of agent 1, are the log's: a thread from before several
    agents loads as one with agent 1, its log unchanged.
- Each project has a folder, `projects/<id>`, for its settings (`settings.json`), todo list
  (`todos.json`, §4.4) and roles (`roles.json`, §4.3). A thread's folder holds the brief file each
  Claude agent with a role is started with.
- The project list and the slots of each project's pool live in `state.json`.
- Scripts' output goes to `server.log`; a server started on its own (§5.1) writes its output to
  `start.log`.
- Files that are replaced whole are written to a new file, then renamed. std can't flush a file to
  the disk (no fsync), so none is: a power cut can lose what the system hadn't written out yet.
- Each event is written to disk before it is sent to anyone.
- On start, a half-written last line is cut off.
- Only one server may use a data folder (a lock file). A second one ends at once, with exit code 3.

### 4.8 Worktree pool

- Each project has a pool of slots: `<repo>-pool\1`, `\2`, and so on (the folder can be changed;
  a relative one is in the repo's folder; slots already made stay where they are). A new slot takes
  the lowest number whose folder isn't there and that no project's slot has (projects may share a
  pool folder).
- Project settings: the pool's folder, how many free slots to keep ready (at least 1; default 1),
  the most slots (default 4), the three scripts, environment variables, other `claude` and `codex`
  programs, the branch new threads start from, the mode new threads' agents start in (§4.9;
  default Auto-edit), and the catch-up size (§4.2; default 16,000 tokens). They are changed in the
  desktop's Project settings dialog (the project's context menu; §6.1, M8 step 7).
- The server makes slots ahead of need, one at a time, while a project has fewer free slots than
  it keeps ready and fewer slots than its most. When all slots are busy and the pool is full,
  zultree asks before making another (the desktop in the new-thread tab's card, §6.1);
  while a slot is being made ahead of need, a new thread waits for it instead.
- **A project's setup script** runs once when a slot is made (for example, to create junctions or
  build tools). **A teardown script** runs before a slot is removed. **An optional script** runs
  each time a slot is handed to a thread.
- Scripts run in the slot, with the project's variables and `ZULTREE_REPO`, `ZULTREE_SLOT` and
  `ZULTREE_THREAD`: on Windows as a batch file (`cmd /d /c`, echo off, which first changes to the
  slot), elsewhere with `sh`. Their output goes to `server.log`; a failure shows its exit code and
  the end of its output. A script running over 30 minutes is stopped.
- zultree checks that a slot's folder is a worktree of the project's repo before it changes it,
  its own: its git folder is one of the repo's worktrees', whose `gitdir` names the slot's `.git`
  back.
  A slot is reset only after its work is saved, or when the user agreed to throw it away; a slot
  that couldn't be given back clean is broken, its changes kept.
- A slot whose setup fails is broken: it is never handed out, the error is shown, and no more
  slots are made ahead of need until it is removed.
- **New thread:** take a free slot, create the branch `agent/<thread-name>` from the project's
  current branch (or the settings' branch, or one the request names), reset the slot, then run the
  optional script. If that script fails, the branch is deleted and the slot is free again.
- **Reset:** `git reset --hard` and `git clean -fd`. Ignored files, such as build output, are kept,
  so builds stay fast. Setup fails if it leaves anything git doesn't ignore (its junctions too).
- **Archive a thread:** only when its agent has no work. Its agent's process (and what it
  started) is closed and waited for, the branch or commit it is on is kept, any uncommitted work
  (changed, new, deleted and staged files) is saved to a hidden ref,
  `refs/agent-stash/<thread-name>` (as git's stash makes it, through a temporary index; a ref
  already there is moved to `refs/agent-stash/<thread-name>-<k>`), the slot is reset and detached.
  The thread's archive is written to its log, then the slot is given back to the pool. An
  archived thread takes no messages.
- **Unarchive:** take a slot (its old one if free, else as a new thread does), switch to the branch
  or commit the thread was on, put the saved work back as it was, staged files staged, then run the
  optional script. The hidden ref is deleted only once the thread is live again. A branch that
  moved meanwhile gets the work unstaged and keeps the ref; a conflict is shown as an error, the
  thread comes back without the work, and the hidden ref is kept.
- On start, the server puts right what a stop part way left: a busy slot whose thread is archived
  or was never made is free; a slot is held by one live thread at most, a thread in another's slot
  (§4.5) holding none. Threads that shared the
  one slot of a project from before the pool are archived, without work, but the newest.
- **Checkpoints:** at the end of every turn (done, interrupted or failed), save the slot's files
  (tracked and untracked, not the ignored ones) as a commit on the thread's HEAD at
  `refs/agent-ckpt/<thread-name>/<turn>`, without touching the slot's index, HEAD or stash, and
  log the files the turn changed since the checkpoint before: path, added, changed, deleted or
  renamed, lines added and removed, and the modes before and after (the first 1000 files). The commit's message names the thread,
  the turn and when it ended; when nothing changed it has the same tree, so no file is stored
  again. The thread's start is checkpoint 0, saved when it gets its slot. No message goes to the
  agent until the turn's checkpoint is logged, so a thread in a slot runs one turn at a time (and
  any thread, across its agents: §4.2). A
  checkpoint that fails says why and the messages go on; a log entry that can't be written is
  tried three times, then the turn goes on without it. A link in the slot that git doesn't ignore
  fails a checkpoint. The server finds the links by listing the slot's folders; a folder gone
  before it is listed (an agent's build or test may delete it meanwhile: its folder, listed
  again, hasn't its name), or a file now, is passed over, and a folder that can't be listed
  otherwise (a name ending in `.` or a space, a path past 259 bytes, one its folder still lists)
  fails the checkpoint, named (from the slot) with why.
  If the server stops between a checkpoint's ref and its log entry, the ref is used when the log
  loads, if its message names that turn. Archive and revert wait for a checkpoint that is due.
- **Revert to turn N:** refused while a turn runs or messages wait; the client asks first. The
  agent's process is ended and waited for, as for archive. The files to change are worked out from
  the files now and N's: the files now, and any ignored file N would write over, are saved to
  `refs/agent-ckpt/<thread-name>/before-revert-<k>`; then N's files are written and the files N
  hasn't are removed, only among those saved. Ignored files are left alone. A nested repository
  the revert would change refuses it. The branch stays where it is and nothing is staged. A revert
  the server's stop left part way is finished when the server starts again. The agent's session is
  not rewound: its next message starts with a note that the files were reverted.
  - A revert sent sure goes in steps, each told to the client that sent it as it begins
    (`progress`): the agents' processes closing (only where one runs), the files saved, the
    checkpoint's files written. Then its `reverted` event and its reply.
- **Undo a revert:** a revert's request may name a `reverted` event of the thread's log
  (`undo`): the files go back to the commit that revert saved, as a revert to it does (checked,
  refused and done the same way, in the same steps): what is there now is saved first, at the next
  `before-revert-<k>`, so an undo can be undone too. Its `reverted` event names the revert it
  undid, and the agent's next message starts with a note that a revert was undone. Only the
  thread's last move can be undone: the revert is its last, and no turn has started since,
  checked as the revert is claimed.
- A revert's slot, once claimed, is let go however the revert ends: every message to its client
  is written before the claim, and one that can't be sent (the client gone) doesn't stop it.
- A revert's marker names what it saved (its second parent, and the ref in its message), so a
  revert a stop left part way, finished as the server starts, says it saved that: its undo puts
  back the files as they were before the first try (what the files were at the finish is saved at
  a ref of its own too).
- Checkpoints are hidden refs, in no branch list. All of them are kept, through archive and
  unarchive; zultree deletes none.
- Removing a slot (a free or broken one, from Project settings) never uses `--force`; if it has
  changes, zultree says what they are and asks before throwing them away (only those: changes that
  came since are asked about again). Its teardown script runs, then every link in it that git
  doesn't track is removed (`rmdir`; one gone meanwhile passed over, one that is no link now
  left, and the removal fails), then its changes thrown away where asked, then
  `git worktree remove`. A slot whose removal fails after
  its teardown is broken. Deleting a branch uses `git branch -d`, never `-D`.

### 4.9 Approvals

Every agent has a mode, and the mode can change at any time:

| Mode | What asks | Claude | Codex |
|---|---|---|---|
| **Ask** | every edit and command | `manual` | `untrusted` + `workspace-write` |
| **Auto-edit** | commands only | `acceptEdits` | `on-request` + `workspace-write` |
| **Full** | nothing | `bypassPermissions` | `never` + `danger-full-access` |
| **Plan** | read only, writes a plan | `plan` | `never` + `read-only` |

- The mode is each agent's, kept in its log (its `agent_added` event, then `mode` events; a
  thread from before several agents has its `mode` event first). A new thread's agent, and an
  agent added, starts in the mode the request names, else the project's setting (Auto-edit
  unless changed). A thread from before modes ran in Full and stays so until changed.
- A change of mode applies at once, in a running turn too:
  - Claude is asked for it at once (its control request `set_permission_mode`, which it takes
    while it runs; it is started with `--allow-dangerously-skip-permissions`, without which it
    refuses a change to `bypassPermissions`), and your next message waits for its answer; if it
    refuses, its process ends and starts again in the new mode.
  - Codex gets the mode's policy and sandbox on every `turn/start` (`approvalPolicy`,
    `sandboxPolicy`), and keeps a turn's to its end.
  - What the new mode doesn't ask for, the server allows (`mode`, protocol 23): the agent's
    approvals waiting when the mode changes, and any that come later, each decided as its files
    are then. Full doesn't ask for any; Auto-edit for a file edit whose every file (a rename's
    both) is inside the thread's slot, as an allow for this agent takes them (below); Ask and Plan
    for none. So a running Codex turn made Full or Auto-edit asks no more for what that mode
    allows.
  - No mode allows: an ask that names a root (Codex's `grantRoot`, which outlives the mode); an
    edit of the programs' own settings or git's (a part of the path, as written or as the part
    that is there really is, `.git`, `.claude`, `.codex` or `.mcp.json`, case and trailing dots
    and spaces aside); a Claude edit that names two files (`file_path` and `notebook_path`;
    Claude's file is its tool's key's: NotebookEdit's `notebook_path`, the others' `file_path`).
    Auto-edit doesn't allow a Claude edit asked while Claude runs `acceptEdits`: its own rules
    asked for it.
  - A stricter mode: Claude takes it at once; Codex from its next turn.
  - A new thread's mode is in its `meta.json` too, for a stop before its log says it.
- What asks: Claude's `can_use_tool` control requests; Codex's
  `item/commandExecution/requestApproval`, `item/fileChange/requestApproval` (the files are the
  fileChange item's, from its `item/started`) and an MCP server's form that asks for nothing
  (`mcpServer/elicitation/request`). Each is an `approval` event: what it is for (command, file
  edit, MCP tool, plan, network host, input to a running command, other), the tool, a summary
  (the command, the paths, the question, the plan, the host), the tool's input (Codex's command:
  its line, its folder and Codex's own reading of it), why the agent asks in its words (`why`:
  what Claude says a command is for, Codex's `reason`), whether a sub-agent asks (`sub_agent`:
  Claude's `agent_id`, another Codex thread), a folder allowing it would let the agent write
  anywhere under from then on (`root`: Codex's `grantRoot`), and what allowing it for this agent
  allows. A sub-agent's file change has its files, from that Codex thread's `item/started`, and
  its request taken back (`serverRequest/resolved`) is withdrawn, as the thread's own are. A
  thread lists how many wait, and the number of its latest approval (`asked`). A form that needs
  input is declined with an error; other Codex requests get an error answer.
- Answers: **allow once**, **allow for this agent**, **deny** (with an optional message). Allow
  for this agent allows, for the same agent of the thread, from then on: a command of the same
  tool whose first words are the approved command's first two (`git status --short` allows
  `git status -s`, not `git push`), but only a plain one, of letters, digits, spaces and
  `. _ / : @ + = -`, whose first word is no `NAME=value` nor an option (any other allows only
  itself; Codex's is its shell's whole line); an edit, by any edit tool, whose every file (a
  rename's both) is in an approved file's folder with its extension (`DIR/*.EXT`, or `DIR/*`),
  and only for files inside the thread's slot with no `.`, `..` or empty part and no part ending
  in `.` or a space, of any length (`\` a separator on Windows only, case ignored there); an MCP
  or other tool, by its name. These are once only:
  a plan, a sub-agent's request (Claude's `agent_id`, another Codex thread or turn), an MCP form
  that names no tool, Codex's input to a running command, its `humanCommand`, a network host, and
  a file change asking for a root. The server answers what a rule allows itself (`rule`). The
  rules come from the log, so they last through a restart; setting a stricter mode for the agent
  (Plan, Ask, Auto-edit, Full, in that order) drops its rules. A file a link leads out of the slot isn't inside
  it: a file in a folder that is a link to one outside the slot, or a file that is itself such a
  link. The server follows the links in the part of the path that is there.
- A deny's message goes to Claude with its deny. Codex's `decline` takes no message: the event
  says it wasn't told.
- **Plan:** Claude's `ExitPlanMode` asks as a plan, whose card shows it. Approve, which names the
  mode (Auto-edit, Ask or Full), allows it and asks Claude for that mode at once, after an answer
  to a mode it was asked for before: the agent goes on in it in the same turn.
  Keep planning denies it, with the message. Codex has no plan to approve: its plan is its text,
  and the mode picker moves it on.
- zultree never sends back Claude's suggested permission rules or Codex's "for session" answers.
  Claude's suggestions write rules into the slot's `.claude/settings.local.json` and can change
  the mode.
- Claude doesn't ask before read-only commands, even in `manual` mode.
- An approval waits until someone answers. Any connected client can answer; the first answer counts
  and the others are told it was already answered. Its `approval_answered` event says who answered
  (`by`: you, with the local token, or a paired device; none for the server's own answer, a
  rule's, a mode's or a cancel's). One the mode allowed names the mode.
- A Stop cancels the approvals waiting: the agent is answered no, then stopped; one that comes
  while the Stop waits is refused. A turn or an agent's process that ends cancels them too, and an
  agent that takes back its request (Codex's `serverRequest/resolved`, Claude's
  `control_cancel_request`) or uses its id again withdraws it. The event says which (`cancel`:
  `stop`, `turn_ended`, `process_ended`, `server_stopped`, `withdrawn`; one that comes as the
  server stops, `server_stopped`). An answer's event is written before the answer goes to the
  agent.
- If the server restarts while an approval waits, the approval is cancelled (`server_stopped`) and
  the turn is marked interrupted. Continuing resumes the session and the agent asks again.
- The zultree tools never ask, in any mode: Claude has `--allowedTools mcp__zultree`, Codex
  `default_tools_approval_mode = "approve"`. What they may do is held to the caller's mode
  instead (§4.5).

### 4.10 Inside the server

- One task per running agent reads its output, turns it into events, writes them to the log, and
  wakes anyone waiting.
- Each client connection has two tasks: one reads the client's messages, the other sends events.
- The sending task remembers, for each thread, the number of the last event it sent. It sleeps until
  a thread has newer events, then sends them. A client that reconnects just starts from the number
  it already has.
- State shared between tasks is guarded by a mutex and a condition variable. No message queues.

---

## 5. How clients connect

### 5.1 Starting the server

- `zultree-server` runs without a window. Closing the desktop app never stops it.
- `zultree-server service install | uninstall | status` makes it start when you log in (Task
  Scheduler on Windows, a systemd user service on Linux, a LaunchAgent on macOS), as you, without
  admin rights. M4 step 6 built it (`server/src/service.ctx`):
  - Windows: the task `zultree-server-DOMAIN-USER`, your own, with a logon trigger for you, made
    by `schtasks /create /xml` from a definition written as UTF-16 into the data folder and removed
    after; `schtasks /run` starts it. It runs `zultree-serverw` (below). Task Scheduler expands
    `%NAME%`, so a program or data folder with a `%` in its path is refused. Linux: `zultree.service` in `$XDG_CONFIG_HOME/systemd/user`
    (`~/.config/systemd/user` without it), `systemctl --user daemon-reload`, `enable`, `restart`;
    it is started again 5 seconds after it fails, but not after exit code 3 (another server has
    the data folder). macOS:
    `~/Library/LaunchAgents/zlang.zultree.server.plist`, `launchctl load -w` (it starts at once and
    at each login; its output goes to `start.log`).
  - It runs the program that installed it, where it is (on Windows `zultree-serverw` beside it):
    nothing is copied. A new build in the same place is the one that runs; a program moved is
    installed again. It is given the data folder and
    the port (`--data`, `--port`) and the addresses it listens on where install was given them, and on Linux and macOS the `PATH` of the shell that installed it,
    where `claude` and `codex` are found.
  - Install again replaces it, each file written to a new file and renamed; a step that fails puts
    back the files written before it. Install makes the data folder, and starts the server unless
    that folder's server answers on the port (then it neither stops nor starts it). Uninstall first
    asks the service's own server (the data folder and port its definition gives) to stop and waits
    until it has ended, and removes the definition only once the service manager has let the
    service go. Status says whether it is installed, what it runs and what answers on its port: the
    data folder's server (it welcomes the folder's token), something else, or nothing. `--dry-run`
    says what install or uninstall would do, and does nothing.
- `zultree-server start` starts a server that runs on its own, and ends once it welcomes the data
  folder's token; it starts nothing where that server runs already, another server holds the
  folder, or something else answers on the port. `zultree-server stop` asks the one on the data
  folder and port to stop (with the local token: a paired device may not), and waits until it has
  ended and let go of the folder.
- A data folder is made a full path first: on Windows `\x` gets the working drive, and `C:x` that
  drive's working folder.
- If the desktop app finds no local server, it offers to start one. The server then runs on its
  own, not as a child of the app. M4 step 6 built it (`desktop/start.ctx`, `core/launch.ctx`): This
  machine, the server on this machine (any loopback address, without `--token`), is reached with
  the local token, read before each connection. On 127.0.0.1, where a server listens, the first
  time nothing answers, while the app has no other server, a dialog offers "Start server", with
  "Start it when I log in" (the service), or "Not now"; the status bar then has "Start…". With
  other servers the app opens without asking, and This machine's row in Threads says "no server"
  with Start…. The program is `--server-exe`, else `zultree-server` beside the app, else
  `zultree-server` on `PATH`. The app runs its `start` (or `service install`) and waits for it to
  end: `start` starts the server on its own, with its output in `start.log`, and lets go of it
  once it answers (15 seconds); the app never holds the server. A start that failed says the last
  line of what `start` wrote.
- A server that `start` starts runs on its own. On Windows it has a console of its own without a
  window, so it shows none, and neither its starter's Ctrl-C nor the closing of its starter's
  console reaches it; it leaves a Job Object of its starter's where that job lets it. On Linux
  and macOS it runs in a session of its own, apart from its starter's terminal.
- On Windows `zultree-server` is a console program, so run by hand in a terminal it shows its
  output there. The login task runs `zultree-serverw` instead, which goes beside `zultree-server`:
  a program without a console that runs the server with no console window (the program that
  installed the task, whatever its name, which the task names to it), the server's output in
  `start.log`, and ends the server when the task ends. Build it with `kotor/tools/ctxc exe
  zultree/server --exe zultree-serverw -o DIR/zultree-serverw.exe`; install refuses to make the
  task without it.
- The server listens on 127.0.0.1 unless it is given `--bind ADDR`: an IP address without a port,
  an IPv6 one in brackets (`--bind 100.64.0.7`, `--bind [fd7a:115c:a1e0::7]`). `--bind` may be
  given up to 8 times, such as loopback for the desktop app and the Tailscale address for
  devices; the server listens on each, on the same port (with `--port 0`, the one the system
  picks for the first). Its first line names every address it listens on (`ws://` for a
  loopback one, `wss://` for the others); the next says its certificate's fingerprint (§5.4).
  - Any address may be bound, `0.0.0.0` and `::` among them: a connection that comes to an
    address that isn't loopback is encrypted (§5.4). A server given no loopback address (nor
    `0.0.0.0` or `::`) listens on 127.0.0.1 too, on the same port, for the desktop app on its
    machine, the commands and the agents' tools. `--insecure-bind`, which binding
    beyond loopback and Tailscale needed before M9, is still taken, so a service installed with it
    keeps starting, and does nothing; the server says so as it starts.
  - An address no interface of this machine has fails the listen, with the system's error, and
    the server ends.
  - The zultree tools take a request only where its `Host` names an address the server listens on
    (§4.5): a Tailscale address by its IP, not its MagicDNS name. Agents are given the tools at a
    loopback address the server listens on (the loopback address of `0.0.0.0` or `::`).
  - `start`, `stop`, `pair`, `devices` and `revoke` take the same `--bind`s, and reach the server
    through the same address the agents do, with the local token, which the server takes on
    loopback only. The local token is sent only to a loopback address; to any other, the command
    refuses before it connects.
  - `start` finds the folder's server running only where it answers on every address asked;
    where it answers on some only, `start` refuses, and says to stop it first. It asks at the
    loopback addresses; at another, which is encrypted, a connection taken is its answer.
  - `pair`'s link names the first address that isn't loopback (or every address), else the
    address the commands reach the server through, unless `--host` is given. The link carries the
    server's certificate's fingerprint (§5.4).
  - `service install` gives the service's server the `--bind`s it was given, and never
    `--insecure-bind`.
    It looks for the folder's server where the new service will listen and where the installed
    one does, and leaves one it finds running. `service status` and `uninstall` reach the server
    through the `--bind`s its definition gives.
  - A connection that hasn't shown a token yet (a hello taken, or a zultree tools' request with a
    caller's token) is counted: past 256 of peers that aren't loopback, or 16 of one such peer
    (an IPv6 peer by its /64), the server closes it at once; loopback peers, this machine's own
    programs, are counted apart (64), so others can't take their room. It has 20 seconds from
    its accept to show a token, whatever it is doing (a handshake, a request, a send the peer
    doesn't read), and is then closed; any answer to it (a 404, the zultree tools' refusals)
    closes it too. Its first message is read into a small buffer, and the buffers for a
    client's messages are made only once its hello is taken.
  - The zultree tools and the local token are taken on loopback only: on an encrypted
    connection, from another machine, a request to the tools is answered 404 and a hello with the
    local token is refused as a wrong token. Agents and the commands use loopback.
- Remote access needs no tunnel: a connection to an address that isn't loopback is encrypted
  (§5.4). A tunnel (Tailscale, WireGuard, `ssh -L`) still works.

### 5.2 Pairing a device

- `zultree-server pair` shows a one-time code, as a link
  (`zultree://HOST:PORT/pair?code=CODE&pin=PIN`, PIN the server's certificate's fingerprint, §5.4)
  and a QR code, valid for 10 minutes.
- A device sends a proof of the code (not the code itself, §5.4) and its name (`pair`); the server
  answers `paired`: the device's own token, its number, the server's machine's name, and the
  server's own proof of the code. A wrong, used or old code is refused (`wrong_code`) after a fixed
  delay. The server keeps a list of devices.
- `zultree-server devices` lists them; `zultree-server revoke <device>` removes one. A device is
  named by what it sent with the code (`device N` where it sent nothing), and its last hello is
  kept (`devices.json`, a file only its owner may open, as the local token's `token` is: a server
  that finds either open to others writes it again so as it starts). Both commands go through the running server, with the local token, or
  work on the data folder itself where none runs; `<device>` is its number or its name. A revoked
  device's token stops working at once, for the zultree tools too (§4.5), and its open
  connections are told so (`refused`, the reason `revoked`) and closed; the client doesn't try
  again. A revoke takes effect only once `devices.json` is saved without the device. A device's
  number is never given again (the next one is saved too). Any client may list and revoke devices
  (one owner, several devices); revoking its own device, the server asks first (a revoke sent
  `sure` is the yes given already: the desktop app asks in its Devices dialog).
- A code is made only for the local token (`new_pair_code`, protocol 19): a paired device's ask is
  refused, so no device but the server's own machine lets another in. The answer carries the
  server's certificate's fingerprint (`pin`, protocol 20), which the link carries. The answer says where a
  device reaches the server (`reach`, `host`): at the first address it listens on that is neither
  loopback nor every address; on loopback alone, at its loopback address (this machine, or a
  device through a tunnel to the port, ssh -L); or, listening on every address, at one it can't
  name (std lists no machine's addresses), so no link is made and the answer says why.
  `zultree-server pair`'s link names `--host` where given, else the address the server's answer
  names (not the binds the command was given), and without one shows the code and why there is
  no link. The desktop app on that machine shows the code, its link and its QR code (Devices…,
  Pair a device…, §6.1). A code keeps its limits however it is asked for: 10 minutes, used once,
  at most 16 live.
- The server sends a connection the devices once it is welcomed, and again whenever they change
  (one paired, revoked or saying hello): `devices` of request 0, unasked (protocol 19). Each list
  carries the hub's `version` of the devices, a count that grows with each change: a client keeps
  a connection's newest (an answer made before a change may come after the change's list) and
  takes any list of a new connection (a server started again counts again), so a client that
  connects again has the list as it is. Device names are cleaned as every name shown (§6.1).
- The desktop app pairs with Add a server… (the Threads panel, the File menu; a server's Pair
  again…): the link or the code, the address (filled in from a link), and a name. Connect runs
  the pairing on a link of the app's (§6.6): connect, send the proof of the code, get this
  device's token, each step shown. The device's name is this machine's (`COMPUTERNAME` on Windows;
  else `HOSTNAME`, `/etc/hostname`, `/proc/sys/kernel/hostname`). A code is ten letters and
  digits, an address an IP address and a port other than 0, a link's `pin` 43 characters of
  URL-safe base64; a link to an address that isn't loopback must have one: anything else is said
  so before Connect. A pairing's steps and its end are tied to its job: a cancelled one's late
  answer changes nothing. A code turned down, no answer within 10 seconds, another protocol
  version, a certificate the link's pin doesn't name, and a server that didn't prove it knows the
  code each say so (that last, after a code typed, to pair with the link instead; after a link,
  to make a new one). Paired, the server is added, named as typed, else by its machine's name, else
  by its address, and remembered with its pin (§6.1); paired again, its new token and pin take the
  old ones' place.
- The desktop app on the same machine reads its token from the data folder; no pairing needed. It
  reaches that server on loopback only (This machine), and sends the local token nowhere else;
  `zultree-server`'s commands (`pair`, `devices`, `revoke`) the same.
- The token is sent in the first message after connecting, never in the URL.
- A wrong token closes the connection after a fixed delay.
- The server's welcome and its `paired` name its machine (protocol 16): the name a client shows.

### 5.3 The connection

- WebSocket, with JSON messages. A client links to each of its servers apart: a connection each,
  its own messages, requests and state (§6.6).
- The first message says which protocol version the client speaks. A mismatch gives a clear error,
  with the server's version. The welcome says which device the connection is (0: the local
  token's), so a client tells its own answers from another device's (protocol 14), and the
  server's machine's name (protocol 16).
- A connection that fails or ends is tried again after 1 second, then twice as long each time, up
  to 30 seconds; from 1 second again once one is welcomed. Retry tries at once. A refusal (a
  token revoked or unknown, another version) isn't tried again until the user asks.
- To follow a thread live: `subscribe{thread, after}`, which sends every event after that number,
  then keeps sending new ones.
- To read older history: `history{thread, before_turn, count}`, which sends whole turns, with
  finished items only (no streamed pieces).
- On connect, the client gets the thread list with title, status, agents, last activity, any
  waiting approval, the thread that started it and the thread whose slot it works in (§4.5,
  protocol 10), and the models each agent offers with the model it runs unless told, where the
  server knows it (`models`, §4.1, protocol 22): Claude's at once, Codex's once the server's own
  ask or a Codex process has listed them (an empty list before then, so a client that connects
  again keeps nothing of another server's), and each again when it changes. It follows each project's todo list (`subscribe_todos`, §4.4), and is sent each
  project's roles (§4.3, protocol 11).
- Messages that change things (new thread, add, change or take out an agent, send message, answer
  approval, stop, archive, rename a thread, revert, change mode, change a todo list, change a role) get a reply saying whether they
  worked. A message to an agent, its Stop and its mode name it by its number.
- A reply can carry a question (a pool that is full, a slot with changes to throw away, a revert).
  The client asks the user, and sends the request again with the answer.
- Diffs: `changes{thread, turn, first}` lists the files a turn changed (turn 0: everything the
  thread changed, its start against its files now, and the branch it began from), 1000 at a time,
  each with its modes; `file_diff{thread, from, to, path, at}` sends a page of one file's diff from
  byte `at`, at most 1 MiB, cut where a line ends (inside a longer line, where a character
  starts), with where the next page starts and the size (as far as read: past 64 MiB, git's
  output isn't read, and git is ended), and says when a file is binary; no page goes past 64 MiB.
  The server makes the diff once, for its first page, and keeps it (four files' diffs) for the
  pages after; its states are commits and trees, named by their contents. The client asks for
  each next page as the one before comes (protocol 15).
- `stop` may name the turn it means (`turn`): the server stops it only if the agent still runs
  that turn (protocol 15).
- A sure `revert` (or its `undo`) is answered by `progress` messages, a step each, then its reply
  (protocol 15).
- Pictures go as binary WebSocket messages (protocol 13). A binary message is a picture: a head on
  its first line (JSON: `request`, `index`, `media`, and from the server `thread` and `name`), a
  line feed, then the picture's bytes. A client sends a message's pictures just before its `send`,
  which counts them (`pictures`); the server keeps those of the connection until the next text
  message, and a `send` takes those of its request. At most 20 pictures wait at once and 20 MiB of
  them; past either, the oldest go. A picture over 5 MB, or whose bytes aren't the kind its head
  names (PNG, JPEG, GIF or WebP, by their signatures), refuses its send, which says which picture
  and why, as it does when one didn't come. A text message is at most 4 MiB, a binary one 8 MiB;
  a longer text message is refused by its `request` (read alone), and the client refuses to send
  one in the first place.
- A connection that drops drops the client's pictures not yet sent; a send still queued goes on
  the next connection (and is refused for want of them), and every request that went out on the
  dropped one and has no answer is answered by the client itself, with the error that the
  connection dropped. Pictures and the slot's files still asked for are asked for again.
- `picture{thread, name}` asks for a picture of the thread's (one a `user_text` event names) and is
  answered by a binary message whose head names it; a name that isn't one the server gives (40
  lower-case hex digits and a kind's extension) is refused.
- `list_files{thread}` lists the thread's slot's files (`files`): git's tracked ones and the
  untracked ones it doesn't ignore (`git ls-files -z --cached --others --exclude-standard`), sorted
  by their bytes, at most 4 MiB of their paths (`cut`: more were left out). An archived thread's
  are refused.
- Unknown fields are ignored. Unknown event kinds are kept as "unknown", not treated as errors.

### 5.4 Encryption

M9 builds this (steps 2 to 4), on std's TLS (ctxlang/docs/todo/net.md, TLS).

- **The server's certificate.** The server makes one the first time it starts without one, in
  the data folder (`tls/certificate.pem`, `tls/key.pem`): a P-256 key of its own and a
  certificate signed by that key, valid for 100 years, naming no host (a device checks the
  certificate itself, not a name; its name is `zultree`). The key is written so only its owner
  may read it, and each file is written to a new name and then renamed. A certificate or key
  that is there but can't be read or used, or one without the other, or a key that others than
  its owner may open (on Windows, a file whose DACL allows anyone but its owner), stops the
  server, which says why and makes no new one over it. Its **fingerprint** is the SHA-256 of the certificate,
  written as 43 characters of URL-safe base64 without padding; the server says it as it starts,
  after the line of its addresses.
- `zultree-server new-certificate [--data DIR]` makes a new certificate and key, and refuses
  while the data folder's server runs (another program holds the folder's lock). It says the new
  fingerprint, and that every paired device must pair again.
- **Which connections are encrypted.** The server decides by the address a connection came to:
  one that came to a loopback address is plain WebSocket (`ws://`), as before M9; one that came
  to any other address is TLS (`wss://`), TLS 1.2 or 1.3. So a server on `0.0.0.0` is plain on
  127.0.0.1 and encrypted on every other address. The zultree tools follow the same rule; agents
  are given them at loopback (§5.1). The handshake comes first, within 10 seconds, while the
  connection counts as one that hasn't shown a token (§5.1); a connection to an encrypted
  address whose handshake fails or doesn't end in time is closed. HTTP and WebSocket then run
  over TLS unchanged (std's `http::Stream` has a `secure` kind beside the plain socket).
- **A client** connects with `ws://` to a loopback address (This machine, and a device through
  `ssh -L`) and with `wss://` to any other, by the address it connects to (an IP address, never a
  name). Over `wss://` it takes only the certificate whose fingerprint it pinned when it paired
  (std's `Trust::pinned`): any other fails the handshake before anything is sent, the connection
  isn't tried again until the user asks (Retry, Reconnect now, Pair again…), and the server's row
  says "The server's certificate changed: pair again". The TLS handshake names the server by its
  address and has 10 seconds. A server's pin is kept in `settings.json` with its address (§6.1).
  The local token goes to a loopback address only: This machine is reached on loopback, and a
  local link given another address connects to nothing.
- **Pairing pins the certificate.** With a link, the device's handshake takes only the
  certificate the link's `pin` names (`Trust::pinned`), so another stops it before anything is
  sent. With a code typed by hand, the handshake takes the certificate it is shown (std's
  `Trust::deferred`, which leaves the check to the program), the proofs below are made over that
  certificate's fingerprint, and the device keeps it as the pin only once the server's proof has
  passed. Over `ws://` (loopback) there is no certificate, the proofs are made with an empty
  fingerprint, and no pin is kept.
- **The proofs** (protocols 20 and 21), for every pairing, link or typed code:
  - The code (its ten letters and digits, without the dash, in capitals) is made into a key
    with PBKDF2-HMAC-SHA256, the salt `zultree pair`, 200,000 rounds: once by the server when it
    makes the code (outside the lock others wait on; it keeps the key, not the code), once by
    the device (`proto/proof.ctx`).
  - Each pairing has a nonce of its own: 16 random bytes the device draws, sent in `pair` (its
    `nonce`) as 22 characters of URL-safe base64 without padding (protocol 21). So no table made
    once can turn a proof seen back into its code.
  - The device's proof, sent in `pair` (its `proof`) instead of the code, is HMAC-SHA256 of that
    key over the bytes `device `, the fingerprint's 43 characters of text (none over a plain
    connection), `/`, and the nonce's 22 characters: `device A9Zt…DLXI/AAECAwQF…ODw`, or
    `device /AAECAwQF…ODw` over a plain connection. It is written as 43 characters of URL-safe
    base64 without padding. The server makes each live code's proof with its own certificate's
    fingerprint on an encrypted connection (with none on a plain one) and the nonce sent, and
    compares each in constant time; the code that matches is used, and none is `wrong_code`,
    after the fixed delay, as before. A nonce that isn't 22 such characters (16 bytes) is
    `wrong_code` the same way.
  - `paired` carries the server's proof (its `proof`): the same, over `server `, the
    fingerprint, `/` and the nonce. The device checks it before it keeps the token or the pin; a wrong one keeps
    nothing, and the device says that the server didn't prove it knows the code.
  - So a machine in the middle, with a certificate of its own, sees neither the code nor a proof
    it can pass on: the device's proof names the middle's certificate, which the server doesn't
    take, and the middle can't make the server's proof.
- **Devices paired before M9** have no pin. One whose server is at an address that isn't loopback
  isn't connected to; its row says "This server now encrypts its connections: pair again", with
  Pair again…. One at a loopback address connects as before.

---

## 6. The desktop app

### 6.1 Layout

- A desktop app, designed for a mouse and keyboard: hover, tooltips, context menus, shortcuts.
- The design is the artifact "zultree desktop wireframes" (boards Main and Docking).
- The native title bar, with a menu bar under it: File, Edit, View, Window, Help.
- Every panel is a tab: **Threads**, **Changes**, **Todos**, **Roles**, and one tab for each open
  thread.
  Tabs live in groups: a tab strip with the shown tab's panel under it.
- Tabs drag: within a strip, into another group, to split a group, to the window's edge, or out
  of the window into a window of their own. Floating windows dock back the same way.
- The default layout: Threads on the left; thread tabs in the middle; Changes above Todos on the
  right.
- **Threads:** a tree: servers, then their projects, then their threads, newest first, with a
  filter field. Each level hangs under the one above on a guide line; a thread an agent started
  hangs under the thread that started it. With one server its row is not shown and projects are
  the top level (the status bar shows the connection); with several, each server is a labelled
  root. Each project's row has a new-thread button ("New thread in zlang", a new-thread tab on
  it), so it is clear which project a thread is made in. "Add project…" (a git repo's path on
  the server's machine; with several servers it asks which) and Add a server (§5.2) are at the
  panel's bottom. Clicking a
  thread brings its tab to the front wherever it is, a floating window raised; without one, its
  tab opens in the thread group focused last. Ctrl+N opens a new-thread tab on the project of the
  thread focused last.
- **Servers** (`desktop/servers.ctx`, M7 step 6): the app is linked to several at once, each with
  its own client's data and link. Ids are each server's: everything the app names of a server's
  (a thread, a project, a draft, a tab, a notification's tag, a todo panel's pick, Changes, an
  approval's answer) names its server too.
  - This machine is there when the app has a data folder (the local token); the servers paired
    with are remembered in `settings.json` (address, name, whether the name was typed; at most 30,
    so they, This machine and a `--server`'s fit in a run's 32), their tokens in `tokens.json`
    beside it, apart from the settings, each with the pin of its server's certificate (§5.4;
    empty for one paired on loopback), so a settings file can be shared and never joins a token
    to another's pin. `tokens.json` (version 2; version 1's have no pins) is a file only its owner
    may open, as the server's token is; one found open to others is written so again at the run's
    first write. A run writes only the tokens and pins it changed (a pairing, a pairing again, a
    server removed): the file read again as it is then, the changes put in, written whole and
    renamed over, so two runs keep each other's; a write that fails is tried again until it
    works. A `tokens.json` that is there but can't be read is kept as it is, said so, and not
    written that run; a pin in it that isn't a fingerprint's text is none, its server unpinned,
    the rest read. Nothing of a server's data is kept on disk but drafts (§6.3); a server
    removed takes its drafts and their pictures out of the file too.
  - A name shown (a server's as typed, its machine's, a device's) has no control or invisible
    characters and at most 64 characters.
  - `--server HOST:PORT` adds a server for the run: a loopback one without `--token` is This
    machine at that port; one with `--token` at This machine's address takes its place, with that
    token; another is the server the app remembers at that address, `--token` giving its token for
    the run alone, or, unremembered, the run's own with `--token`. Neither the server nor the
    token is remembered. `--pin PIN` gives the pin of a `--server` with `--token` the app doesn't
    remember, for the run.
  - A server's row: a plug in the colour of how it stands (connected; connecting; reconnecting in
    N s, after it was connected; offline, never reached this run; no server, for This machine;
    token refused; another protocol version; certificate changed; encrypted now, with no pin
    kept), its name, a word saying so, Retry, Start… or Pair again… where they help (Pair again…
    for a token refused, a certificate changed and no pin) (Retry and Reconnect now give its link its job again: whatever it was
    doing ends, and it connects at once), and a line under it for what more there is to say (lost at 10:42,
    showing what arrived before; not reached since the app started; the versions; "The server's
    certificate changed: pair again"; "This server now encrypts its connections: pair again";
    why). A server
    that drops keeps its projects and threads, greyed.
  - The root is hidden for This machine alone; a sole server of another machine keeps it, and its
    menu.
  - Its menu: Reconnect now (Start server on This machine when nothing answers there), Pair
    again…, Rename…, Devices… (of that server), Add a project…, Remove from this app… (asks first;
    forgets it here alone: its link, tabs, drafts in the app and token), then the folds. This
    machine isn't paired, renamed or removed.
  - A thread tab of a server that can't be reached has a one-line bar under the tab strip ("build
    box can't be reached · reconnecting in 4 s · what you see may be behind", Retry); its approvals
    can't be answered meanwhile, and its composer says the connection is lost. What is open in the
    UI holds its server with its ids (a dialog's question, a todo menu, a drag), and nothing is sent
    to a server the app lost.
- Servers and projects fold, by the chevron or the name; Left and Right on a focused row too.
  A folded project shows its thread count and what is happening in it ("1 running", "1
  approval"), so nothing is hidden. Folds are kept with the settings. The filter shows matches
  inside folded projects; "Show in Threads" and a new thread unfold their project. The context
  menu has Fold all, Unfold all and Fold others.
- **A thread tab:** a header, the thread's transcript, with the composer at the bottom, whose
  draft is the thread's own. Its dot shows the thread's state: blue running, amber waiting for an
  approval, grey idle. The header (`desktop/head.ctx`) is two rows: the title (bold, a size up),
  the branch and slot in a mono chip ("agent/9 · zlang-pool/1", the slot's folder in its
  tooltip; shown where the header is 520 units wide or more, so a narrow tab keeps its title), and
  Stop (outlined in red) while an agent works, which stops every agent working in the thread (a
  thread an older server lists without its agents: its first agent); then
  a chip for each agent in its colour ("● Claude 1 · opus · Auto-edit": its name, its program
  where it has a name of its own, its role, model and mode) and "+ Add agent". A click on a chip
  picks that agent in the composer, which takes the keys; the picked one is outlined in its
  colour; its tooltip says whether it works, its process is open between turns, or closed. Its
  menu: Write to it, Rename… and Take out of the thread… (dialogs of a fixed size, their words
  clipped to a fixed area; not the last agent). The server takes out only an idle agent, so Take
  out… says what holds it while it works (with Stop), an approval of its waits, or your messages
  wait for it, and its Take out is off until the agent is idle. The chips share the row alike,
  their words cut with dots past their share; "+ Add agent" is a "+" alone when that leaves too
  little, and then the chips that still don't fit go in an "N more ▾" chip's menu (the picked one
  stays in the row): nothing is cut off. An archived thread's Add agent is off (the server takes
  no agent into one). A thread listed without its agents (an older server) has one chip, of its
  agent as the list gives it. The transcript and the composer are a
  column 860 units wide at most, in the middle of the tab, the room beside it empty.
- **Changes** and **Todos** follow the thread tab focused last, with no line of their own saying
  which (the owner's, 2026-12-15).
- Threads, Changes, Todos and Roles exist once each. Closing one hides it (it stays in the layout with its
  place: ui's hidden dock tabs); Ctrl+1 to 4, or its check in the View menu, show it and focus it,
  wherever it is, or where it was when hidden. The thread group is kept when its
  last tab goes ("No thread open", "New thread · Ctrl+N"), unless another group of the main window
  holds a thread tab, which is the thread group then: the last one never closes.
- Ctrl+N opens a new-thread tab (below) on the project of the thread tab focused last (a
  new-thread tab's own project), else the project a thread was last made in, else the first.
- A status bar, 24 units high, of the chrome (the tab strips' colour), ruled along its top, its
  words small and muted: the connection (with one server a dot in the colour of how it stands and
  its name, the word only while it isn't connected; with several, the worst one's dot and how many
  are connected, each one's state in its tooltip), agents running and approvals waiting over every
  server (in amber, a flat button to the next thread with one waiting, §6.2), and at the end the
  layout's name with a chevron (a flat button with the layouts' menu).
- View menu: the four panels, named layouts (radio items), "Save layout as…", "Reset this layout". A layout
  holds where the groups and windows are and which panels are hidden, not which threads are open:
  switching layouts carries the open thread tabs into the new one's thread group, and a group or
  floating window that held only thread tabs is kept for them, empty. Each layout
  changes as you use it; "Reset this layout" puts it back as it was saved (Default: the default
  layout).
- Settings (Edit, Settings…): theme (dark, light, system) and language (the system's, or one
  picked). They, the layouts and the servers remembered are `settings.json` (version 4) in the
  app's folder, `desktop` beside the server's data (`%LOCALAPPDATA%\zultree\desktop`), written
  when what it holds changed (never over a later version's file).
- A thread tab whose thread the server no longer lists closes.
- All text comes from `desktop/strings/*.ftl` (English, and the test language `en-XA`).
- **The main window's look** (M8 step 1, after the wireframes' Main board; ui/PLAN.md §12.1,
  §12.3, §12.4): the dock 4 units in from the window's edges; the groups that share (the thread
  group between the side panels) keep 45% of a split's room at least (`CENTRE_SHARE`,
  `DockLeast.share`), so as the window narrows Threads and the right column give room up in
  proportion to their widths (272 and 440 at 1440 wide; about 207 and 334 at 1000), their sizes
  in the layout kept as they were set and given back as the window grows, a user's dragged sizes
  too; each group a card (the surface,
  framed, corners of 6), 4 units apart, no rule in the gaps, every group framed alike (M8 step 2
  took out step 1's focused frame, tinted towards the focus ring, at the owner's word: it looked
  odd round the main areas; the tab shown's line, the accent in the focused group and grey in the
  others, tells the focused group apart). A strip is 34 units high in the chrome (`#17191e` in dark), ruled along
  its foot; tabs are flat, the shown one's label bright with a 2-unit line along its foot (the
  accent in the focused group, grey in the others), the others muted; a thread tab has its dot
  before its title; × (12 in a 20-unit square) on the shown tab and under the pointer. The thread
  group's strip has + right after its tabs (a tab stop; a new-thread tab on the project of the
  thread tab it shows, or of its first thread tab while it shows a panel, on that thread's server,
  as the + was drawn when it was pressed, opened in that group at once); ▾ (every tab) and ⋮ (the group's menu) at the strip's end. Threads: the
  filter behind a search icon; projects' names in bold, their folder icon purple; thread rows a
  dot, the title and a muted status on the right, the selected one on the selection's fill;
  guides; Add project… at the foot. Where it departs from the board, for the better: the native
  title bar (the owner's: custom title bars come later); ▾ only while a strip's tabs overflow it,
  so it says some are hidden; "+ Add agent" outlined, not dashed (ui draws no dashed border; the
  muted words and + set it apart); an agent chip's menu has no model, effort or mode, which stay
  the composer's (a click picks the agent there, and the composer shows its own); the composer
  is held to the transcript's reading column too, under it; the status bar's connection says
  "connected" only by its dot; Changes has no heading of its own (its tab names it); the branch
  and slot give way to the title in a narrow tab, and the chips share their row. Threads' foot:
  Add project… and the add-server button share one row inside its padding, the same height, top
  and bottom, the button square with its icon in its middle (M8 step 2: a button's padding had
  pushed the icon past the square, cut by the panel's edge; `tree_test.ctx`'s
  `lines_up_the_foots_buttons_at_scale_*`). `desktop/main.txt` makes the pictures (`ui/out/zultree-main-*.png`): the default
  layout with thread 9 in front (two agents, Claude 1 working), an approval waiting in another
  tab, Changes and Todos; then the side panels closed, the column in the middle.
- **Docking** (M8 step 2, after the wireframes' Docking board; ui/PLAN.md §12.4, §12.6): what
  the board asks and the app does. A tab drags after 6 units (`config.drag_start`) and Escape puts
  it back; over a group's middle it joins, in its outer quarter the group splits in half, within 24
  units of the window's edge it docks along the whole side a third deep; a drop that would make a
  group smaller than 200 by 120 is refused, with no preview and the not-allowed pointer. The
  preview is StickMotion's, the owner's word over the board's: a ghost tab in the strip where the
  tab lands (tinted, frameless, no line along its foot, no insert line between tabs), or the area
  the new group takes veiled in the accent and titled by the tab, with what letting go does, all
  drawn before anything moves or closes. Let go outside every window, a tab opens in a window of
  its own there, the size of the group it left (the group closes if empty); a floating window has
  the native title bar and the same strips, stays above the main window, and closing it sends each
  tab back to where it was last docked; dragged by its title bar over a window it docks as a tab
  does, all its tabs together. The tab menu: Close, Close others in this group, Close tabs to the
  right, Split right, Split down, Open in a new window, Dock back (in a floating window), then the
  app's Show in Threads, Rename… and Archive… (thread tabs only). The group's ⋮: Close every tab in this
  group, Split right and Split down (of the tab shown), and Open in a new window and Dock back for
  the group as a whole (ui's `float_dock_group`, `return_dock_group`). The View menu: Threads,
  Changes and Todos as checks with Ctrl+1 to 3 (Roles, with Ctrl+4, since M8 step 7), then the
  layouts as radio items ("Layout:
  Default", "Layout: Review", ui's `add_menu_radio`), Save layout as… and Reset this layout; the
  demo has a saved Review (Threads and Todos hidden, Changes 640 wide) and, since M8 step 3, Side
  by side (the board MainDiff's layout, §6.5). The thread group closes
  only while another group of the main window holds a thread tab, which is the thread group from
  then on (`settle_thread_groups`, after a dock's change and after the host's: a window docked by
  its title bar, closed or moved): the last group there that can hold threads never closes, and
  shows "No thread open" and "New thread · Ctrl+N", whose new-thread tab opens in that group. The thread
  group is the main window's group with ui's mark `THREAD_MARK` (a layout read from a file has
  none, and its first kept group is marked), never the first kept group by its index, so a
  placeholder kept for threads before it is not taken for it. What keeps a group across frames or
  requests keeps its serial (ui's `DockNode.serial`), never its index, which a group made later
  may take: the focused thread group (`Focus.serial`), and in ui
  the dock's focused group and its strips' state. Dock back for a group's or a closed window's
  tabs keeps their order (the review of this step). Where it
  departs from the board, for the better: no insert line, and the ghost tab where the tab lands
  (the owner's); a strip too narrow scrolls its tabs with faded ends, the tab shown always whole
  in view, and ▾ lists every tab only while they overflow (M8 step 1); Close shows no Ctrl+W in
  the tab menu, since a menu item's shortcut works with its menu closed and would close the tab
  whose menu took it, not the focused group's (Ctrl+W still closes the focused group's tab); the
  group menu has no Close others or Close to the right (a group as a whole has no others to its
  right) and no Show in Threads (a tab's); the focused group is told by its tab's line, not its
  frame (above). `desktop/dock.txt` makes the pictures (`ui/out/zultree-dock-*.png`, each in
  dark, light and en-XA): a split's preview, an edge's, a thread tab's menu, the View menu, the
  empty thread group, and a floating window with two tabs; the tour (`desktop/tour.txt`) switches
  to Review and back by the View menu.
- **New thread** is a tab, not a dialog (the owner's, 2026-12-15; `desktop/new_thread.ctx`). A
  project's + in Threads, Ctrl+N, a strip's +, an empty thread group's New thread and the File
  menu open a new-thread tab at once, focused, its editor with the keys: in the group asked for
  (a strip's, an empty group's), else the thread group focused last. With no project, Add
  project's dialog instead. It looks like a thread tab with nothing in it yet:
  - Its label "New thread". Its header: "New thread", then Project (a menu of the projects of every
    server not removed, under each server's name while the app has several, each by its server
    and id, the one picked checked) and Branch from (empty: the project settings' branch, else
    the one its folder has checked out), as high as a thread's header.
  - Where the transcript would be: one quiet line, "Your first message starts the thread. Its
    first line is the thread's title." Sent, the message shows there as yours (its text and
    pictures, on the right) with "Starting the thread in zlang: taking a slot and making its
    branch…" under it. Every slot busy and the pool at its most, the server's question is a card
    there ("All 4 of zlang's slots are in use…", Not now and Make a slot; Make a slot off while
    the server can't be reached; a yes asks again with `more`, the agent's settings kept). A
    refusal is a card there too ("The thread wasn't started" and the server's words), the message
    back in the editor (before what was typed since), which has the keys; Send tries again. Each
    card is one height, with its room below the message, which scrolls where it is long.
  - The composer, a thread's (§6.3; its frame, rows and height): its chip ("To: ● Reviewer ▾")
    picks who starts the thread, the project's saved roles not deleted (each "Reviewer · Codex ·
    gpt-5.1-codex · high · Plan"), then plain Claude and Codex; a role picked fills the program,
    model, effort and mode with its suggestions, a program picked keeps the mode and its own model
    and effort; the editor has the keys again after a pick. An effort the model doesn't take (a
    role's suggestion, a project's last, a model list that came since) is Default: what the picker
    shows is what is sent and remembered. Then the model ▾ (the model picker's
    items; Other… the Other model dialog, for the tab), effort ▾ (Default, then those the model
    takes) and mode ▾ (Default mode, the role's or the project's, then the four), in one settings
    menu where the row is short. The editor and its pictures are any thread's; its hint "Message
    Reviewer to start the thread". `@` has no list before the thread has its slot (the server lists
    a thread's slot's files): the status row says "@ lists files once the thread has started".
    While the server can't be reached the status row says so first and Send is off; Send is off
    too with nothing written, without a project, and while the request waits.
  - A new tab's project: the one asked for, else the focused thread tab's, else the project a
    thread was last made in, else the first. Its agent: the last that started a thread of that
    project in this run (role or program, with model, effort and mode), else plain Claude with
    Default. Another project picked: its agent, the branch emptied; the tab's text stays.
  - Send (Enter) asks `new_thread` with the program, the role, the model and effort (Default said
    as "", never left for the server to fill from the role), the mode and the branch; the message
    and its pictures leave the editor (Ctrl+Z brings the text back) and wait in the tab. Each
    request's outcome is its own (`client::take_result`, the thread made in its `made`), so tabs
    start threads side by side. Made, the tab is the thread's tab in place (`ThreadTabs`'
    `set_tab_thread`: the same tab, in the same group, wherever it was moved since; the thread
    listed and its tab opened from Threads before the reply, that tab closes into this one, which
    shows in its place, and its draft joins this one's: one tab and one draft), the thread
    followed and shown in Threads, and the message goes to its agent 1 as the composer sends one
    (a Sending, every picture or none, the text copied whole before the editor empties; refused, it
    comes back to the thread's composer before what was typed since, saying why); until the
    transcript has it, the transcript shows it as the tab did, "Sending…" under it. What was typed
    meanwhile is the thread's draft.
  - The tab's text and pictures are a draft (§6.3), the project's new-thread draft: closed with
    something in it, it is kept for the project (joined to one kept already where the two make one
    message within its limits, else kept apart: a project may keep several), and the project's
    next new-thread tab starts with one; closed empty, it goes. A server removed takes its
    new-thread tabs, their requests and their drafts with it: what was written for one server never
    goes to another's project by itself (a project that went is replaced only by another of the
    same server's). Escape in an empty tab closes it.
    Closed while its request waits, the request goes on: a question it asks is the question
    dialog's (pool.ctx), whose answer the tab's record follows; made, the thread gets the message
    (its tab not opened again; Threads shows it); refused, the message goes to the project's
    draft.
  - `desktop/newtab.txt` makes the pictures (`ui/out/zultree-newtab-*.png`): the tab opened, the
    agent menu, a role picked and a message typed, starting, the pool's question, the thread made
    in the tab and its agent at work; the demo answers the requests itself (`demo.ctx`'s
    `answer_demo_dialogs`: the first try asks, the yes makes the thread, its first message is
    taken and its agent starts). `desktop/new_tab_test.ctx` checks the states.
- **Add project, Add agent** (M8 step 6, after the wireframes' AddProject and AddAgent boards;
  `desktop/add_project.ctx`, `add_agent.ctx`, what they share in `form.ctx`). Each is one size
  in every state: fields with their labels above them; a status line of fixed lines on a tinted
  ground that holds the hint, the progress (info) or what is wrong (danger), its whole text in
  its tooltip; Cancel and the main
  action (ui's primary button), each as wide as its widest label in the language shown, so nothing
  moves. The first field has the keys as a dialog opens, Tab goes top to bottom, Enter works the
  main action (from a field, the sentence or a role; a combo's Enter opens it), and
  Escape is Cancel. Every dialog fits a window of 760 by 480. The main window has no least
  size (the owner's, 2026-12-15): made smaller, it cuts what doesn't fit.
  - **Add project:** the server (while the app has several), then the path, which has the keys;
    the line says what a project is, then, as a path is typed, where its slots go
    ("…-pool/1, /2…"); no server, no connection to the one picked, or a project there already at
    that path in red, Add off: the path compared as the words resolve it (separators alike, `.`
    and `..` taken, no slash at its end, and a Windows path's case aside). The server refuses one
    too, by git's top folder of the path (`hub::add_new_project`: separators and a slash at its end
    aside, and on Windows the case of its letters), so a path the app can't tell (a link, a folder
    inside the repo) never makes a second project of one repo. Add (Enter) asks the server and the
    dialog stays ("Asking git on This machine…", Adding…), then closes once the project is added,
    or says why it was refused, the path with the keys again.
  - Where they depart from the boards, for the better or by the owner's word: the native title
    bar and no tinted frame round a focused group (the owner's); the agent's kind is segments and
    a box, with effort beside model and mode; the segments' order is the AddAgent board's, a saved
    role picked first only where the project has one; Add project closes on success with no notice
    and shows no Open it for a project there already (Threads lists it); the git error is the
    server's words in the line, not a second mono line; the role list has no line of each brief
    (the role list carries only its size; the Roles panel, M8 step 7, reads briefs).
    `desktop/dialogs.txt` makes the pictures (`ui/out/zultree-dialogs-*.png`, each in dark, light
    and en-XA): each dialog's states, its errors, and Add agent and Add project in the least
    window; the demo answers their requests itself (`demo.ctx`'s `answer_demo_dialogs`).
- **Roles, archive and a project's settings** (M8 step 7, after the wireframes' Roles, Archive
  and ProjectSettings boards; `desktop/roles.ctx`, `pool.ctx`, `form.ctx`'s pieces).
  - **Roles** is a panel like Todos: once in the app (Ctrl+4, the View menu, a project's menu in
    Threads), hidden in the thread group as the app starts (where a brief has the room; a layout
    from before it gets it there, hidden), on the project of the thread followed unless another
    is picked (a combo, with several). Its list: each role's name and its version and suggestions
    ("v3 · Codex · gpt-5.1-codex · high · Plan"), then a Deleted fold with the deleted ones, muted,
    and a note that a role is made by adding an agent with a new role. A panel too narrow for the
    list beside the details (660 units) has a combo of the roles over them instead. The role
    picked: its name, its version now and who saved it when ("v3, saved by Codex 2, in “std: json
    reader” · 12:41"), Rename…, Copy to project… and Delete… as icons with their names in
    tooltips; its suggestions as fields (agent, model, effort, mode, the model the model picker
    (§6.3) and twice as wide as the others in a row; two rows of two where narrow; another agent
    puts the model and effort back to none); its brief as markdown, Edit making it the multi-line editor; its versions as a table,
    newest first: the number, who saved it and what it did ("You, restoring v1", "Codex 2, in
    “std: json reader”", "You, copying kotor's v2"), when, and Compare and Restore as icons (the
    current one says so). Compare reads the old version (read_role with its number) and shows its
    brief against the current one as a line diff, in the Changes tab's view and colours. A
    deleted role shows read-only, its versions with Restore. The bar at the panel's foot, one
    height: how many changes wait and the version Save makes, Saving…, Restoring v2…, a refusal
    in red; Revert and Save (ui's primary button). While a change waits another role isn't picked
    (the panel keeps its project too), and Restore is off. The panel keeps its own copies of the
    latest brief and the compared one, so a read of another version never takes the brief away
    (core's RoleRead now says the version asked, `asked`).
  - **A draft is never lost without a word** (the review of this step): its changes are counted
    against the version it began from, kept with it; while it holds any, another role isn't picked,
    the project stays, Rename and Delete are off (Copy copies the version saved and leaves the
    draft), and Quit (its key, the File menu, the main window's close, the system's quit: ui's
    `Desk.ask_quit`) asks first ("Keep editing", "Quit anyway"). The role moving on under it
    (another client's save, restore or delete) keeps it, and the bar says so ("Your changes began
    from v3; Device 2 saved v4 since…"): Save is Save over, which names the latest as its base,
    Copy brief copies the text, Revert takes the latest. Every request the panel follows (a read,
    a save, a restore, a dialog's) is kept with its server, project, role and version and matched
    by its request on that server (core's `take_result`, a result a request, never its kind's
    last answer); a read for a role left is taken and the next asked; Copy sends the version its
    dialog said. The details are a row list (the suggestions, the brief, the versions' head, a
    row a version, the note), so a role of 10,000 versions records only the rows in view; Compare
    tells a last line feed added or taken away (git's "\ No newline at end of file").
  - **Rename…, Copy to project…, Delete…** are dialogs of form.ctx's kind, one size each. Rename
    refuses an empty name, one past 100 bytes or one another role has (the case of ASCII letters
    aside, as the server) before it sends, and saves a version with the brief and suggestions as
    they are. Copy picks a project of the same server and a name there (the role's own at first):
    a name the project has already says so in a warning ("kotor has a Reviewer (v5). Pick another
    name, or add this as v6 of that one.") and the button says "Add as v6"; the copy is sent
    with its name only when it differs (`copy_role`'s `name`, protocol 18, which the server
    checks as a save's). Delete says what it does, its button the danger's.
  - **Archive** (a thread's menu in Threads and on its tab, its item's id `archive item`): its
    slot, its branch and the transcript, and in the status line where the uncommitted work goes;
    an agent working ("Claude is working. Stop it first, or wait for its turn to end; an approval
    waiting counts as working."), Archive being Stop turn, outlined in the danger's colour and
    without Enter: every listed agent that works (else the thread's first), each stop naming the
    turn its agent runs (from the thread's transcript, which the dialog follows; "Reading which
    turn runs…" until it has it), so a Stop never stops the next turn; Stopping the turn… until
    that turn ends; a stop refused says why and Stop is on again; Archiving… with its steps in
    words; a refusal.
    One size in every state; Archive is Enter.
  - **Rename…** (a thread's menu in Threads and on its tab, above Archive…, its item's id
    `rename item`; `desktop/rename.ctx`): the title in a field with the keys, no control
    characters, at most 120 bytes; the status line says the title is kept on the server, so
    every device shows it ("A thread needs a title." while empty); Cancel and Save (Enter), Save
    off while the title is empty or the server can't be reached. One size in every state.
  - **An archived thread's tab:** where the composer was, a foot of one height: "Archived at Dec 3,
    14:29. The branch agent/2 and the transcript stay; 3 uncommitted files are kept in
    refs/agent-stash/2. Unarchive to send messages: it takes C:/dev/zlang-pool/3 again if that
    slot is free." (from its transcript's last archive, else without the time, the files and the
    slot), and Unarchive. Unarchiving…, then a full pool's question in the same foot (Not now,
    Make a slot) while the thread's tab is shown, which the question dialog then leaves to it, or
    the refusal. Unarchive from Threads (a row's button, a menu's item) brings the tab forward
    too. Each unarchive is kept by its thread (server and id) and its request, apart from any
    other's; Not now ends it. Back without its saved work (only where the server said so: its
    reply refused and the thread's transcript's last unarchive saying the work didn't go back),
    the foot says so where the composer would be, with Copy ref name (the hidden ref; the line then says how to put the
    work back by hand) and Continue without it (the composer, with the keys).
  - **Project settings** (a project's menu: New thread, Todos, Roles, Project settings…, Copy
    path): the project's folder and server under the title, then in an area that scrolls (248
    units at the least window, up to 520 in a taller one, one height for a window's size) its
    sections, each field's label above it: Slots (the slot folder, the free slots kept ready, the
    most; the pool's slots as a table, each its number, its state as a dot and a word, the thread
    it is busy with and its branch, Remove… for a free or a broken one, a broken one's why under
    it), New threads (base branch, mode, catch-up size), Scripts (when a slot is made, before one
    is removed, each time a thread gets one), Agent programs (claude, codex), Environment
    variables (a line each). The status line counts the settings changed ("1 unsaved change: it
    applies to slots made and agents started after saving"), or says what is wrong: a count that
    isn't one, most under the slots in use (refused before it is sent), a setting too long, a
    refusal; Save is off with nothing changed. Remove… asks in its row (Remove, filled in the
    danger's colour, and Keep) and in the status line, which says what the teardown does; a slot
    removed elsewhere meanwhile ends the question.
  - Where they depart from the boards, for the better or by the owner's word: the native title
    bar and no tinted frame round a focused group (the owner's); Roles is one panel that follows
    the thread focused (as Todos), not a tab a project, and Project settings is a dialog of a
    fixed size (the owner's brief for this step), not a tab; the versions' Compare and Restore
    and the role's actions are icons with tooltips, so the table and the head keep their room in
    every language; the archive dialog's and the unarchive's steps are words in the status line,
    with no progress bar (the server says no step of either until its reply, as a new thread);
    an archived thread's transcript isn't dimmed (it reads as it was); the variables are a
    multi-line editor, a line each, not a table with Remove and Add variable; a slot's state
    shows no setup's output and no script's last run (the server keeps them in its log, and
    sends neither); a copy goes to a project of the same server only: the server records where a
    copy came from, which a save on another server couldn't; Threads' archived rows show how long
    ago, as the others do, not a date.
  - `desktop/manage.txt` makes the pictures (`ui/out/zultree-manage-*.png`, each in dark, light
    and en-XA): the Roles panel, a brief edited and saved, Compare, Copy (a name taken, another),
    Rename refused, Delete, a deleted role restored; a project's menu and its settings (Remove…
    asked, most under the slots in use, a change counted); Archive and Archiving…, a running
    thread's Stop turn; an archived thread's tab, Unarchiving…, the pool's question in its foot,
    the conflict and the composer back; the least window's Roles, Copy and settings. The demo
    answers their requests itself (`demo_manage.ctx`): roles with their versions and briefs,
    kotor's Reviewer of five versions, an archived thread's transcript, zlang's settings. The
    tour (`desktop/tour.txt`) ends on Roles (Compare, Copy) and zlang's settings.
- **Servers and devices** (M8 step 8, after the wireframes' Servers and Devices boards;
  `desktop/servers.ctx`, `add_server.ctx`, `start.ctx`, `devices.ctx`, `form.ctx`).
  - **The servers' dialogs** are form.ctx's: each one size in every state, labels over fields, a
    status line of fixed lines, Cancel and the main action (ui's primary button, Enter), each as
    wide as its widest label in the language shown. **Add a server** and **Pair again**: the link
    or code has the keys as it opens; the line is the hint (Pair again's names its server and
    says the new token and certificate take the old ones' place, its address held; for a server
    whose certificate is pinned, that a link is the safer way: a code alone takes any
    certificate, and one that changed can mean someone is in between), the steps
    with a bar under them inside the line's lines (form.ctx's `add_form_progress`, so the dialog
    keeps its height), a code turned down, no answer, another version, a certificate the link's
    pin doesn't name or a server that didn't prove the code in red, or what is wrong with what was
    typed (a link to an address that isn't loopback without its pin among it); Connect
    (Connecting…, Retry after no answer). **Rename…**: the name, with the keys,
    under its label; the line says what an empty name does, else that the name is this app's
    own; Save (Enter). **Remove from this app…**: its title names the server, the question in
    the line (a warning), Cancel and Remove (the danger's, not Enter). **Start server** (§5.1):
    the line says where it will listen and keep its data, the wait, or why the start failed
    ("Can't start it: the server stopped as it started (exit code 1): …"); Not now (Close once
    asked) and Start server (Enter; Starting…, Retry).
  - **Devices…** (a server's menu, File): "Devices of build box", 560 units wide, a table of a
    fixed height (a row list): its head (Device, Last seen) on the chrome, then each device newest
    first (any number: the rows are keyed by device, and a row list records those in view), its
    name (cleaned as every name shown: no control or invisible characters, 64 at most) over when
    it paired ("this device · paired Dec 3, 15:11" for the app's own),
    when it last said hello ("10m", "never"; the app's own "now"), and Revoke…. On This machine
    the app itself is the first row, "This app", this machine's own token, nothing to revoke. The
    list follows the devices the server sends as they change (§5.2), so a device that pairs or
    says hello shows at once. Revoke… asks in the dialog: the row on the danger's surface marked
    "revoking", the question in the status line (the app's own device: that the app loses the
    server and must pair anew), Cancel and Revoke (the danger's); the app's own goes `sure`, its
    yes given here. Revoking… waits for the reply on the connection it went out on; then "phone
    was revoked." (the name kept as it was sent, the list without it may come first), or the
    refusal in red. **Pair a device…** (This machine only, once the list has come; on another
    server it is off, its tooltip saying to run `zultree-server pair` there) shows, in the same
    place and size, the code's QR code (dark on white in both palettes, its quiet zone, each
    module whole device pixels), the code in the monospace face, the link
    (`zultree://HOST:PORT/pair?code=…&pin=…`, HOST the server's `host`, else the address the app
    reaches it at, the pin its certificate's fingerprint, §5.4) and Copy link ("Link copied"); the status line, three lines in both views, counts down
    ("Waiting for a device to use it · works once · 9:41 left", a tick a second, and one at its
    end, so a code run out is shown so at once), and beside the count down says that a server on
    loopback alone is reached here or through a tunnel, that one on every address can't name an
    address (no link or QR code then: the code works with the address typed); once the code ran
    out it says
    so with New code. A device newer than every device of the list the dialog had when the code
    was asked takes the dialog back to the list, the new device at its top on the success
    surface ("tablet paired: it is at the top of the list."). Back returns to the list.
  - Where they depart from the boards, for the better or by the owner's word: the native title
    bar and no tinted frame round a focused group (the owner's); only This machine shows a code
    (the server makes one for the local token alone, so a paired device can't let another in),
    not every server as the board's "Pair a device with build box"; the board's "tools only"
    devices aren't listed (the zultree tools' agents aren't devices: §4.5); the board's "paired 3
    Dec" is the app's date and time, its "Copy link" a button with Lucide's copy icon; the code
    view has New code and Back where the board has Cancel; a device isn't renamed from the app (a
    device is named by what it sent as it paired, and the server has no request to rename one:
    the name a device gives is its own machine's); the start dialog has no "Connect to it" (This
    machine's link connects by itself, at its next try, to whatever server answers there) and no
    seconds counted while it waits (the link says no step of a start, only its end); Add a server's field in
    error isn't outlined in red (ui's text field has no such state: the line says which field is
    wrong); Revoke in the confirm is as wide as its label (the danger button of a dialog's width
    left no room beside Pair a device… in en-XA).
  - `desktop/devices.txt` makes the Devices pictures (`ui/out/zultree-devices-*.png`, each in
    dark, light and en-XA): This machine's menu, the list, Revoke… asked, Revoking…, revoked, the
    code, a tablet paired, and the least window's list and code. `desktop/servers.txt` remakes
    `ui/out/zultree-servers-*.png` and adds Pair again. The demo answers the dialog itself
    (`demo.ctx`'s `answer_demo_devices`, each list with its version): This machine's laptop,
    phone and build box, a revoke
    after a few frames, a code for 100.64.0.7 with 9:41 left, and a tablet that pairs with it 40
    frames later. The tour opens Devices… from the File menu, then its code.
- M6 step 7 built this; M7 step 1 the transcript (§6.2), M7 step 2 the composer (§6.3), M7 step 4
  the todo lists (§6.4), M7 step 5 the diff view (§6.5), M7 step 6 several servers, M7 step 7 the
  transcript's and the composer's look, M8 step 1 the main window's look, M8 step 2 docking, M8
  step 6 the Add project and Add agent dialogs, M8 step 7 Roles, archive and project settings, M8
  step 8 the servers' dialogs and Devices; after M9, the new-thread tab in place of the New thread
  dialog.
- The Threads tree hangs a thread under the thread that started it (core's `Thread`'s `parent`,
  which the thread list carries since M5 step 3). `--demo N` shows made-up data on N servers (1
  to 5: This machine; a laptop that dropped, with a project 1 and a thread 1 of its own; a build
  box never reached; an old desktop whose token was refused; a VM of another protocol version;
  `desktop/demo.ctx`, which the tests use too). Folds are `folds` in `settings.json`: a server by
  the FNV hash of its address, a project by that and its id, at most 256.
- The tour (`desktop/tour.txt`, `--demo 3`) ends on the servers; `desktop/servers.txt` makes M7
  step 6's pictures (`ui/out/zultree-servers-*.png`): the tree of five servers, a thread tab's bar,
  a server's menu, Rename and Remove, Pair again (M8 step 8), and Add a server in each state, a
  link without its pin, a pin the certificate isn't and a server unproven among them (M9 step 4;
  the demo answers its pairings itself); `desktop/devices.txt` the Devices dialog's (M8 step 8).
- The Android app is a separate app with its own design, built in M10. Both share `proto/` and
  `core/`.

### 6.2 Transcript

M7 step 1 built this (`desktop/panels.ctx`, `desktop/transcript.ctx`, `core/client.ctx`); M7 step 3
the approval cards (`desktop/approvals.ctx`); M7 step 7 the look below; after M8, an agent's steps
as one foldout.

- **Agents told apart.** An agent is named by its name, else by its program ("Claude", "Codex"),
  with its number when the thread has had more than one agent ("Codex 2"). Its colour is the
  theme's mark of its number: agent 1 the first mark (orange), agent 2 the second (teal), and so
  on through the eight, then round again, in the dark and the light palette.
- **An agent's turn is a group.** An agent's text, thinking, tool calls, approvals and errors of
  one turn are one group under one heading: a round avatar of the agent's colour with the first
  letter of its name, its name in the bold face, then muted its program (where it has a name of
  its own), model and effort as the turn began ("Codex · gpt-5.5 · high"), and on the right how
  the turn stands: "● Running" in the info colour, "Interrupted" in the warning colour, "Failed"
  in the danger colour, nothing once done. Every piece of the group is in the text column, past
  the avatar. A group ends where another agent's piece, a message or a line of the thread comes
  between, and goes on under a new heading after it; the first row loaded has its group's heading.
  The heading names the agent as the turn began (its name, else its program). Pieces of a group are 6 units apart, groups
  and everything else 14; the transcript has 20 units of padding.
- **A thread with no events yet.** "Nothing yet."; but a thread just made from a new-thread tab
  (§6.1), whose first message is on its way: that message as the tab showed it (yours, on the
  right, its pictures under it, scrolled where it is long) with "Sending…", until the transcript
  has a message of yours, whatever comes before it (its agent joining, the send's reply).
- **Work a frame.** What waits (approvals, your messages) and the loaded rows' versions are
  looked at again only when the transcript changed (`Transcript.changes`); else a frame does only
  what is in view.
- **The core keeps the turns.** Each event's time is its entry's (`Entry.time`). A turn's start
  is an entry (`Kind::turn_start`): its turn, your message it started, the agent as the
  transcript last said it was (program, model, effort, name), and how the turn ended once it has.
  An agent's piece says the turn its agent was running (`Entry.turn`), a turn's end how long the
  turn took (`Entry.took`).
- **Text.** An agent's text is markdown (`ui/markdown` over `md/`, `ui/PLAN.md` §12.14): code
  blocks in the monospace face with a copy button, scrolled across when too wide, coloured by their
  language (`syntax/`, §12.15); a line feed shows as a line break; a link clicked opens in the OS's
  browser (web and mail addresses only). Inline code stays plain. While the turn runs and the
  text still comes, a caret block shows under it.
- **Steps as one foldout.** An agent's steps are its thinking, its tool calls and its approvals
  once answered. Steps that come one after another in a turn are one foldout. The agent's text, an
  error, a waiting approval or anything else ends the run, so the transcript stays in order: the
  agent's words show between its foldouts. One foldout per run, not one per turn, by the owner's
  word: a turn's single foldout would have to move steps away from the words about them, or hide
  the words.
  - Folded at first. Its line: a chevron, a list icon, what the steps did ("Thought, ran 3
    commands, read 2 files, edited 1 file", then searches, pages fetched, sub-agents, other tools
    and approvals answered), muted and cut with dots; on the right how many failed in the danger
    colour ("1 failed") and were denied in the warning colour ("1 denied"), so a failure is never
    hidden, and how long they took, from the first step's time to the time of what came after.
    Files are counted by the files the steps touch, each once (a change of two files is two, two
    edits of one file one). Each denial counts once: a call denied by its approval counts as that
    approval, a call Codex declined after an approval that named no call pairs with it, and a
    plan sent back with Keep planning is no denial.
  - While a step runs, the line says that step instead ("Running ctxc test zultree/server…",
    "Reading json.ctx…", "Thinking…", "Waiting for your approval: rm x"), with a spinner in the
    info colour and how long so far, which goes on each second; it stays folded unless opened.
  - Open, each step is a row on a guide line that runs down from the foldout's chevron, the rows
    touching: no frames, one indent, one spacing. The line is the Threads tree's (ui's
    `TreeGuides`: its colour, stroke, elbow and stub), with a short branch into each row and an
    elbow into the last; a row opened to its details keeps its branch at its heading, the line
    passing down beside the details to the next row and ending at the last row's elbow, above its
    details. Each row draws its own piece of the line, so it stays whole as rows load and leave
    the view. Every step's row looks alike: a chevron, the
    icon of its kind, what kind it is, what it acts on (muted, in the monospace face for a tool),
    and on the right how it came out. Each row opens to its details as before.
  - A waiting approval is never in a fold: its card shows in the open after the foldout its call
    is in (the call's row may be inside). Once answered it becomes a step, and the runs on either
    side of it join. An error that ends a turn shows in the open too.
  - A click on the foldout's line, or Enter or Space while it has the focus (it is a tab stop),
    opens and closes it, its line held under the pointer. Whether it is open is kept while the
    app runs, per foldout (its first entry's). Two runs that join are open if either was, and a
    foldout heading that had the focus keeps it where the joined heading is drawn. Show the call
    opens the foldout its call is in, again in each frame until the call shows.
  - The runs are an index the view keeps, made again only when the transcript's entries change
    or a foldout opens or closes, in time linear in the entries; a frame looks nothing up by
    scanning. A folded run is one row of the transcript's list, so a run of any length costs one
    row; an open run is a row a step.
- **Thinking** is a step's row: a brain icon, "Reasoning summary" ("Thinking…" while it comes) and
  its first line, closed at first; open, its text, muted and small.
- **Your message** is a bubble on the right, of the info surface, rounded, as wide as its text up
  to 520 units, with a small label over the text in the info colour ("You", or "You → Codex 2" in
  a thread of several agents; a message sent with the zultree tools by who sent it, "Thread 3's
  agent 1", "Device 2"). The text is as you typed it, plain; its pictures are thumbnails under it,
  each fetched from the server once (`picture`), a click showing one whole. Under the bubble, on
  the right: "Waiting for the agent" with Remove while it waits for its turn, or "Removed: it
  won't run".
- **A turn's start** is a small muted line, "Turn 7" on the left and the local time it started on
  the right ("10:42"; its month and day before it on another day). It leads the row of your
  message that started the turn, over the bubble; a turn no message of yours just before it
  started has the line alone. A time is local by the OS's offset from UTC at that time
  (`ui_sdl::read_utc_offset`, `ui/PLAN.md` §12.19): each quarter hour a time is shown in is asked
  once (`App.zones`), now's offset standing in until it comes.
- **Tool calls** are steps' rows, closed at first: a chevron, an icon of its kind (a terminal, a
  file with a pen, a file, a search, a globe, a bot, a wrench), what kind of tool it is (command,
  edit, read, search, web, sub-agent; an MCP or zultree tool by its server and name, "zultree:
  todo_add"), what it acts on, muted, in the monospace face and cut with dots, and on the right how
  it came out:
  "running", "waiting for you" while its approval waits, "exit 0" (success colour) or "exit 1"
  (danger) for a command, "45 lines" for a read, "3 hits" for a search (its output's lines that
  aren't empty), "+1 −1" in the diff colours for an edit, "failed", "denied", "interrupted",
  "done". Its tooltip has the tool's name as the agent gave it. A click on the row, or Enter or
  Space while it has the focus, opens and closes it.
  - Open, its body is under it, past its chevron, an inset of the field's colour with no frame:
    an edit's lines on the diff fills, a line
    taken out on `diff_removed` and one put in on `diff_added` (`ui::add_selectable_diff_text`,
    `ui/PLAN.md` §12.11), where the client has them (Claude's Edit, MultiEdit and Write; Codex's
    file changes: an update's unified diff, its headers before the first hunk left out, an added
    file's content as lines put in, a deleted one's as lines taken out; `Tool.diff`, `added`,
    `removed`); else its input, a field a line
    (`name: value`, a value of several lines indented under its name); then its output, all in the
    monospace face. Codex's command output shows as it comes.
  - A command's summary is the command inside Codex's shell wrapper, for three shapes only:
    `powershell[.exe] [-NoProfile|-NoLogo|-NonInteractive …] -Command ARG` with one argument
    after it (single quotes with `''`, double quotes with backtick escapes and `""`); `cmd[.exe]
    /c REST` (two quotes at its ends taken off, else a caret outside quotes escaping the next
    character); `bash|sh -c|-lc WORD` with one word after it (single-quoted, double-quoted and
    bare pieces side by side, by bash's rules). The program may be a path, quoted. Any other
    line is shown as it is (`client::unwrap_command`). Its input keeps the whole line.
  - An output of more than 30 lines or 6,000 bytes shows its start, "Showing 30 of 412 lines" (cut
    inside a line, "Showing 6,000 of 7,000 bytes") and Show all; shown whole, Show less. A line cut
    at its break shows no carriage return.
  - A call is denied when the last approval that asked for it was answered no, or when Codex says
    it was declined. An approval asks for the running call whose id it names; one that names none
    (Codex's MCP form) asks for its agent's one running call of that tool, and for none where the
    agent has several.
  - A turn's end ends its agent's calls still running, interrupted (as when the server died during
    a command).
  - Claude's and Codex's calls look the same: the client keeps each call's name, kind, summary,
    input, edit lines, whole output, exit code and state (`client::Tool`).
- **Errors** are a red inset (the theme's `danger_surface`, its text in the danger colour, an
  alert icon), in their agent's group, or across the row for the thread's own.
- **A turn's end** is a divider: rules either side of small muted words, "Turn 7 changed 4 files"
  once its checkpoint is in (a link that opens the turn's changes in Changes), else "Turn 7",
  "Turn 7 interrupted" or "Turn 7 failed"; then how long the turn took, its tokens ("72k in, 1.2k
  out") and its cost ("$0.31"), joined by middle dots. Its turn's message stays its start's though
  the thread was listed idle before a reconnect's events came: a list stops messages waiting only
  once the client has the events up to its last. Revert to the end of this turn… (the revert
  dialog, §6.5) is a small button at the end of the words that shows while the pointer is over the divider or the link or the button
  has the focus; it is a tab stop, so the keyboard reaches it. A checkpoint that failed says why
  under the divider, in the danger colour.
  - Under an interrupted turn's group, while its agent is in the thread: Continue with its agent ("Continue with Codex 2"), which
    sends it "Continue where you stopped."
  - Under a failed turn's group: Pick a model, where an error of the turn names a model and its
    agent is in the thread (it opens the composer's model menu of that agent), and Reuse the
    message, where your message started the turn (it puts that message back in the composer, the
    editor focused, its agent picked while it is in the thread).
- **Small events** are one quiet line each, muted and small with an icon: an agent added, changed,
  given its role or taken out ("Codex 2 joined the thread"; a chevron opens it to what the agent is
  now: its program, model or the program's own, effort, name, mode and role, or the new role it
  researches; a change says whether its session ended); what an agent was caught up on ("Codex 2
  was caught up on 3 messages", opening to what it held and the text it was given); the agent's
  mode where it is set ("Mode: Ask. …"); a session the agent couldn't resume, and why; an
  archive, an unarchive and a revert (the last one with Undo while no turn has started since,
  §6.5). Not shown: the agent's session id, Codex's turn diff (the
  turn's divider covers it), and an `other` event (kept in the server's log for fixing bugs).
- **The Latest button.** While the transcript is scrolled up from its end, a round button in a
  band under the transcript (always there, so the transcript's height never changes, and the
  button covers none of it), in the middle, says Latest (with a dot once an event came since the view left the end);
  a click, Enter or Space takes the view to the end, which it follows again.
- **Approval cards** (M4 step 4, M7 step 3, M8 step 4, `desktop/approvals.ctx`) are pieces of
  their agent's group. A waiting card is on the warning surface, framed in the warning colour
  halfway to that surface, rounded 8.
  - Its heading: an icon of what it asks for in the warning colour (a terminal, a file with a pen,
    a plug, a clipboard for a plan, a globe, a keyboard, a wrench), then in the bold face who asks
    ("Claude 1", or "Claude 1's sub-agent") and for what: a command, an edit of files, an MCP
    tool, a plan ("Claude 1's plan is ready"), a network host, input to type into a running
    command, another tool. On the right, Show the call, a quiet button. Under it: why the agent asks, in its words ("It says: …"); a folder the answer would let
    the agent write anywhere under from then on (Codex's), in the warning colour, whole, never
    cut short; the command, the files, the host or the question, in the monospace face in an
    inset of the field's colour framed in a warm line; a Codex command's folder and Codex's own reading of it; what an edit
    would write, or a tool's input a field a line. A plan is shown as markdown, whole. A command or
    text over 30 lines or 6,000 bytes shows its start, "Showing 30 of 412 lines" and Show all, then
    Show less. The card's Show the call opens the tool call it asks about and brings it into view;
    that call's row says "waiting for you" while it waits.
  - Over the buttons, what Allow for this agent would allow from then on, small and muted, as the
    server matches it: for a command of plain words, "commands that start with these words and
    are plain words only (letters, digits, spaces and . _ / : @ + = -); one with quotes, a pipe or
    anything else is asked about again"; for one that isn't plain words, "this exact command only,
    written exactly so"; the patterns under it in the monospace face, cut at 30 lines or 6,000
    bytes with a Show all of their own (an exact command's pattern is the whole of it); or why it
    can't be given ("A sub-agent's request is asked about every time."); a plan says neither.
    Allow for this agent's tooltip says the same of a plain command's start.
  - Buttons: Allow once, the primary one (on the accent, `ui::add_primary_button`), Allow for
    this agent and Deny…, side by side, or one under another, Allow once first, each as wide as
    the card, its label cut with dots where even that is short, where the card is too narrow for
    them in a row (a narrow thread tab, a longer language): no button reaches past its card. Allow for this agent's tooltip says
    exactly what it allows from then on, the patterns a line each: commands of that tool starting
    with those words, or that exact command when it isn't plain words; edits of files like those,
    with any edit tool, inside the slot; the tool with any input. Where it can't be given (a plan, a
    sub-agent's request, a network host, input to a running command, leave to write under a
    folder, anything else the server makes no rule of) it is disabled, and its tooltip says why;
    with a folder, Allow once's tooltip says it lets the agent write under it too. Deny… opens a
    field for the agent's message on a line of its own under the buttons, Deny and Cancel under it
    (one under another where they don't fit side by side), which Enter sends, Deny in the danger fill; for Codex the field is a note for the thread's
    log, and a line under it says Codex isn't told why. A plan's card has Approve…, the primary
    one (a menu of the mode the agent goes on in: Auto-edit, Ask, Full), and Keep planning… (a
    field for what to change).
  - Keys: Alt+A allows the thread's oldest waiting approval once (a plan's opens Approve…),
    Alt+Shift+A allows it for this agent, Alt+D opens its Deny… (a plan's Keep planning…), in the
    thread tab focused last. A key acts only on the approval whose card was drawn with its buttons
    whole in view, and the very button it presses whole in view by its own rectangle, across and
    down, in the frame the key went down and the frame after, still waiting and not
    already answered from this app; any other press (a card out of view, not drawn yet, or
    answered meanwhile) brings the oldest waiting into view with the keys and answers nothing. A
    key's repeat (held down) does nothing, nor does a key while a menu, a popup or a dialog is up.
    The tooltips of the card the keys act on name its keys. A card newly waiting takes the keys
    (its first button) once a frame drew its buttons in view in the thread tab focused last,
    unless a text field, a dialog or a menu holds them; the Enter or Space of the frames before
    the focus showed presses nothing. One that came while the transcript was scrolled up doesn't
    move the view.
  - Several waiting: each is a card, in the order they were asked. While the oldest's card is out
    of view, a bar over the composer, as wide as the composer and framed as a waiting card, says
    with a bell what it asks for and how many more wait ("Claude wants to run a command · 1 more
    waiting"), with Show, which brings it into view with the keys.
  - Once answered, the card is a step: one line in its agent's foldout, a row as a tool's, opened
    the same way (a click, Enter or Space): its answer's mark (a check in the success colour for allowed, a ban in the
    danger colour for denied, a pencil for a plan kept planning, a slashed circle for cancelled),
    its answer in a few words ("Allowed once", "Allowed by an earlier allow", "Allowed by Full
    mode", "Denied", "Approved, then Auto-edit", "Cancelled by a Stop", "Withdrawn", with where it
    came from), then the first line of what it asked as it is, muted (a plan's first markdown heading, else its first
    words). Its tooltip says the answer whole. Opened, under it with no frame, the card as it
    waited without its buttons, then its answer whole. A copy has the line, and the card's parts while
    it is open, each only as much as shows (a long command's, preview's or patterns' start until
    its Show all). The answer, whole, says how: allowed once, for this agent, or without asking by an earlier
    allow for this agent or by the agent's mode; denied, with the message, and that Codex wasn't told it; a plan approved
    into its mode, or kept planning; cancelled, and why (the turn was stopped, the agent's turn or
    process ended, the server stopped); or withdrawn, the agent having taken its request back. An
    answer from elsewhere says where: "(on Device 2)", "(on the server's computer)", "(in another
    window)" for one that came live while this app had sent none, or "(another answer came first)"
    when this app's came too late. This app's answer waits for its event though the reply came
    first, and one sent on a connection that dropped is still this app's.
  - Across threads: the Threads tree's amber dot and a folded project's "1 approval" go by the
    thread list's count; the status bar's "N approvals waiting", after a bell in the warning colour, is a button that shows the next
    thread with one waiting after the thread followed, its oldest card brought into view with the
    keys. A desktop notification comes when a thread's count rises or it asks a new approval (its
    latest approval's number grew while one waits), and is taken back from the OS's list once none
    of that thread's approvals waits, unless a turn's end of the thread replaced it.
  - Where M8 step 4 departs from the Approvals board, for the better or by the owner's word: the
    native title bar and no tinted frame round the focused group (the owner's, M8 steps 1 and 2);
    Deny… and Keep planning… are a field on the card, not a dialog, so the card stays in view
    beside what it asks, and Enter sends; a plan waiting is on the warning surface as every
    waiting card is (amber says it waits for you), and its mode is picked from Approve…'s menu,
    one choice approving it into that mode, not a select beside Approve and start; an answered
    line has its answer's mark, not a dot, no time (the turn's start says when), and a deny's
    message in its tooltip and the opened card, not behind a Message link; a cancel says why on
    its line, and Continue stays under the interrupted turn's group, not on the card; what Allow
    for this agent would allow is muted with its patterns in the monospace face, not in the
    warning colour, and a card that can't be allowed for the agent says why there too; the buttons
    one under another on a narrow card, the bar framed as a card, the bell before the status
    bar's count and the cards' icons are not on the board. Not built, and why: the status bar's
    count opens no list across servers (it shows each thread waiting in turn, its oldest card in
    view with the keys, and a list would be a second way to the same cards, where answering isn't
    allowed); the thread tab shows no count of approvals beside its amber dot (the strip is the
    dock's, shared by every tab, and the Threads row and the status bar say how many); the panel
    of what Allow for this agent has allowed, with Remove, opens from the agent's chip popover,
    the AddAgent board's (M8 step 6), and the server has no request that takes one rule back (a
    stricter mode drops them all, §4.9).
- **Selecting and copying.** Text can be selected and copied anywhere in the transcript, entries
  scrolled out of view too, in reading order. Each entry's texts are numbered as they read: what
  leads its row (its group's agent name, once a group; a turn's "Turn 7"), a foldout's line while
  it is folded, its own heading (your
  message's label, a tool's row, an approval's who asks for what, a quiet line), its text, and
  what more it has (a tool's output, a catch-up's text, an approval's parts in the order its card
  shows them, a checkpoint's failure). A copy has one agent name a group, not one a piece. A tool's
  row is copied as one line as it shows (its kind, what it acts on, its outcome), and its edit lines or
  input and its output while it is open, as much of the output as shows; a turn's divider as its
  words and its usage. A folded foldout is copied as its line, with its failures, denials and
  time; an open one as its steps' rows, not its line. A click on a row that opens opens or closes it; it doesn't select.
- **Scrolling.** The transcript stays at the bottom while agents write, whichever agents; it stays
  put if you have scrolled up. Opening or closing a block or a foldout keeps its row where it was, and what is
  below it moves, at the bottom too; a block that gets shorter with its row above the view (Show
  less at the end of a long output) has its row at the view's top. Scrolled back to the bottom, or
  by Latest, the transcript follows again.
- **Older turns.** The transcript starts with the last 40 entries and adds 40 older ones above as
  the view nears its top. The client still receives the whole transcript from the server. An
  event the client can't take (no memory) is asked for again, with those after it. Which
  blocks and foldouts are open, and which outputs are shown whole, is kept while the app runs,
  and stays as older entries load. A folded run is one row, its first entry's; an open run's line
  is on its first row loaded, moving up to its first entry as older rows load. Select all and a
  copy have every row, those not loaded too, a folded run as its line.
- `--demo 1 --thread 9` shows a thread of Claude 1 and Codex 2 with all of this, its events at
  their times over the last forty minutes: Claude 1 thinks, reads a file, answers with code, runs
  the tests and edits a file; Codex 2 is added, caught up, runs the tests in Codex's PowerShell
  wrapper (a long output that fails) and is denied an edit; Codex 2's next turn is interrupted, the
  one after fails for a model that doesn't exist; Claude 1's last turn runs, its text still
  coming, two messages of yours waiting for its next. With `--demo-notice S` its text goes on S
  seconds in (the Latest button's dot). `--demo 1 --thread 13` shows approval cards: an edit
  allowed on Device 2, a command withdrawn, a command waiting with its call, and a sub-agent's
  command waiting after it. With `--demo-approvals`, `--thread 14` shows "approvals: every kind"
  (M8 step 4): Claude 1 and Codex 2, in Ask mode, have asked every kind of approval, answered
  every way (allowed once, for this agent on Device 2, by an earlier allow; denied with a message,
  and Codex's not told; an MCP tool cancelled by a Stop; a plan kept planning, then approved into
  Auto-edit; cancelled as a turn ended, as a process ended, as the server stopped) and waiting
  (Codex 2's command with its folder and reading, a file change that would let it write under a
  folder, a network host, input to a running command, an MCP tool, another tool, its sub-agent's
  command; Claude 1's plan). The tour (`desktop/tour.txt`) opens the blocks and walks the turns,
  the cards' keys, Deny… and the bar; `desktop/uipass.txt` makes the step's pictures at 910 by 1050
  units (`ui/out/zultree-uipass-*.png`), `desktop/approvals.txt` the approvals' in dark, light and
  en-XA (`ui/out/zultree-approvals-*.png`). With `--demo-long`, threads 15 and 16 are each titled
  with a paragraph: a thread tab is no wider than the dock's most (220 units, ui/PLAN.md §12.4),
  its title cut with dots and whole in its tooltip, and every line of the chrome that shows a
  title cuts it rather than grows (the header, the Threads rows, the ▾ list; the windows' titles and the Window menu take its first 80 and 60 characters
  and "…"); `desktop/long.txt` makes `ui/out/zultree-tabs-long*.png`, and `desktop/titles_test.ctx`
  checks it. Thread 12's Claude 1 has read a file and searched, and runs the server's tests, its
  foldout saying so live. `desktop/steps.txt` (thread 9) and `desktop/steps-running.txt` (thread
  12) make the foldouts' pictures, folded, open, with a failure and running, in dark, light and
  en-XA (`ui/out/zultree-steps-*.png`); `desktop/steps_test.ctx` checks them.

### 6.3 Composer

M7 step 2 built this (`desktop/composer.ctx`, `add_agent.ctx`, `drafts.ctx`, `attach.ctx`; the
server's `picture.ctx`; `ui/PLAN.md` §12.18); M7 step 7 its look.

- **One frame of three rows**, rounded, on the surface, with a strong border, as high in every
  state: the top row and the status row each a control's height, the editor four lines between.
  A new-thread tab's composer (§6.1) is the same frame, its top row who starts the thread and its
  model, effort and mode.
- **The top row.** "To: ● Builder ▾": the agent the message goes to, by its dot and name as the
  transcript shows them, on its mark's fill; its menu lists the thread's agents not taken out,
  each by its dot and name, the one picked checked, and Add agent…. Then + Agent. On the right the
  picked agent's model ▾, effort ▾ and mode ▾. While the picked agent's turn runs, "● running turn
  10" in the info colour and Stop (outlined in the danger colour), which stops that agent's turn,
  come before them. The row never cuts anything off (M8 step 1, `composer.ctx`'s fit_top_row,
  from the words each part shows): where it is too short for the three pickers they go in one
  settings menu (a sliders icon; Model: opus ▸, Effort: high ▸, Mode: Auto-edit ▸, each its
  picker's items, for the agent picked when it opened: another picked closes it; a failed turn's
  Pick a model opens it); shorter still, + Agent is its icon alone
  and the agent's name is cut with dots; the running turn's words take what is left. Stop and the
  agent picker always show.
- **The text.** A multi-line editor of the thread's own draft, four lines high, scrolled past them:
  Enter sends, Shift+Enter starts a new line, Tab moves on. Once the message is on its way the
  draft is empty (Ctrl+Z brings the text back). Its hint names the agent it goes to.
- **The status row**, left to right, with Send on the right (Queue while the picked agent's turn
  runs: the message waits for its next turn):
  - While the client isn't connected, what stands on the warning surface ("Connection lost ·
    reconnecting in 4 s · draft kept", "Connecting · draft kept", "The server refused this app ·
    draft kept", …), why in its tooltip. The link tries again by itself.
  - The draft's pictures as chips: a small picture, its name and ✕; a click, Enter or Space shows
    it whole, Delete or Backspace while it has the focus removes it, its tooltip says what is sent.
    Past three, the first two are chips and a "+N" button's menu has the others, an item removing
    each.
  - A note of what went wrong (a picture not added, a message not sent and why), the last one cut
    with dots, every one in its tooltip.
  - "2 queued ▾" while your messages wait for their agents' next turns: its menu lists them, each
    by its agent's dot and name and its first line (its first 200 bytes), an item taking it out
    before the agent has it (`remove_message`); the menu closes when what waits changes while it is
    open. The transcript says the same under each message.
  - "applies next turn" after a model or effort was changed (by its menu or Other…), or Codex's
    mode made stricter, while the agent's turn ran, until that turn is no longer the one running;
    each thread its own; its tooltip says whose.
  - "Enter queues for the next turn" while the picked agent works and nothing else shows.
- **Who gets it.** The pick is the thread's draft's, kept with it; with none picked, or one taken
  out since, the message goes to the thread's first agent not taken out. A failed turn's Reuse
  the message picks that turn's agent.
- **Adding an agent** (`desktop/add_agent.ctx`; its look M8 step 6, §6.1's dialogs). + Agent,
  the picker's Add agent… and the header's "+ Add agent" open a dialog: segments say what the
  agent is (Saved role, New role, Plain agent; a saved role first while the project has one, else
  plain), and a box of one height under them changes with it: the project's roles not deleted as
  a list (each its name, its version and what it suggests: "Codex · gpt-5.1-codex · high · Plan"),
  the job's sentence (at most 1,000 bytes; it takes the keys when picked by the pointer), or what a
  plain agent starts with. Then its name in this thread, and its program, model, effort and mode
  in one row, the model (the model picker, below) twice as wide as the others. Picking a saved
  role fills in its suggested program, model, effort and mode, which can be changed; picking
  another kind puts them back to the defaults, and another program its model and effort. The
  model and effort are always asked for, "" for Default. The status
  line says what the pick means, what is missing (a sentence, a role where there is none) or wrong
  (a model the server won't take, a name with control characters, a sentence too long, in red),
  that the agent is being added, or why the server refused; Cancel and Add (Add and research for a
  new role, Adding… while it waits), which Enter works, in the sentence and on a role too. Add is
  off while the app has no connection to the thread's server. The dialog keeps its size and its
  buttons stay put. Once the server has added the agent the dialog closes and the picker picks it;
  closed and opened again for the same thread meanwhile, it still waits for that answer.
- **The model picker** (`desktop/model_picker.ctx`), wherever a model is chosen: the agent's
  fields of Add agent, the Roles panel's suggestions and the composers' model menus (a thread's and
  a new-thread tab's).
  Its items: Default, the program's own model, with what that is where the server knows it
  ("Default · gpt-6.2-sol", §4.1); the program's models as the server lists them, each by its
  name, its id after it where the two differ ("GPT-6.2-Sol Mini (gpt-6.2-sol-mini)"); a model set
  that isn't listed (a role's, an agent's), as itself; then Other…. The model chosen is checked.
  Every listed model is offered, but one whose id is longer than a model may be (100 bytes),
  which no request could name. In a dialog or the Roles panel it is a combo, and Other… turns it,
  in place and at its size, into a field for a model by its name, with a button back to the list
  beside it (the model typed then shows in the list as itself). The list open while what it shows
  changes (a list that came) closes, so the keys never pick another item than the one lit. In the
  composer it is a menu, and Other… is a dialog with that field. A model by its name is one the
  server takes: at most 100 letters, digits and `. _ : / [ ] -`; one that isn't is said in red
  (in the Roles panel's bar), and the main action (Start, Add, Save) is off.
- **Default is the program's own.** A saved role's suggested model and effort are filled in, and
  show chosen (a model the list hasn't as itself); Default, picked or put back by another
  program, is asked for as "", never left out for the server to fill from the role. The effort
  is kept by its name: one the model doesn't take goes back to Default.
- **The agent's model, effort and mode.** Their menus are for the picked agent: its model (the
  model picker); its effort (the program's own, then the efforts its model takes, the program's
  own model's for Default, else `low` to `max`); its mode (§4.9). A change of model or effort
  applies from the agent's next turn; of mode at once, approvals waiting included, but Codex made
  stricter from its next turn (the mode's tooltip says so). A failed turn's Pick a model opens
  the model menu of that turn's agent.
- **Pictures.** Ctrl+V pastes the clipboard's picture before its text (Ctrl+Shift+V the text), and
  files dropped anywhere on the thread's tab are read; each shows as a chip in the status row. A
  picture is kept in the form it is sent in: a PNG, JPEG, GIF
  or WebP of at most 5 MB, 2576 pixels a side and 4784 tiles of 28 pixels goes as it is; any other
  is scaled to that size and written as a PNG (a JPEG when the PNG is over 5 MB), and a message
  takes at most 20 pictures. A message's
  pictures are at most 20 MiB in all; one past it is refused with a note. A file that is no
  picture is refused with a note. Send sends the pictures with the text,
  as binary messages just before it (§5.3); the server keeps them in the thread's folder and gives
  them to the agent (§4.1). A message of pictures alone may go without text. Once on its way, the
  message's text and pictures leave the draft, and the app keeps them until the server answers:
  taken, they go (and the drafts on disk are written again without them); refused, or the
  connection dropped before the answer, they come back into the draft, the text before what was
  typed since and the pictures before those added since, with a note that says why. A message longer than the server takes (4 MiB) isn't sent, and says so.
- **`@` paths.** An `@` at the start of a word, and what follows it up to the caret, offers the
  thread's slot's files in a list that floats above the text (§5.3's `list_files`, asked for again
  at each new `@`; the paths it had stay until the answer comes): those whose file name starts
  with what was typed first, then those whose path does, then those that hold it, letters of
  either case alike, at most 50; until they come, a line says they are being listed. A new `@`
  asks for them again only where those the app has are another thread's or older than 30 seconds.
  A path with a control character, or one that isn't UTF-8, isn't offered. Up and Down pick (round
  from one end to the other), Enter, Tab or a click puts `@PATH ` in place of the word (`@"PATH" `
  where the path has a space or a quote, its quotes and backslashes after a backslash), Escape
  closes the list until the text changes. The editor keeps the keyboard throughout.
- **Up** on the first line recalls your earlier prompts in this thread, newest first (not messages
  agents sent with the zultree tools); Down on the last line goes back toward the draft you had,
  which comes back after the newest. Editing a recalled prompt makes it the draft.
- **Drafts on disk.** Each thread's draft (its text, the agent picked and its pictures) is kept in
  the app's folder, beside `settings.json` (`%LOCALAPPDATA%\zultree\desktop`,
  `~/.local/share/zultree/desktop`, or `--app-data`): `drafts.json` lists them by server and thread,
  and `drafts/` holds their pictures as they are sent, each a file named by its bytes' SHA-1; a
  project's new-thread draft (§6.1) by server and project, thread 0: each kept draft, an open
  new-thread tab's, and apart from it the message a tab sent while its thread is being made (its
  tab open or closed). Read back, one project's drafts are joined where they make one message
  within a message's limits (20 pictures, 20 MiB of them, its text), else kept apart; a picture
  that can't come back (its file gone, past those limits) is said under its draft's pictures. A
  message on its way is still its draft's until the server takes it (its text before what was
  typed since); one taken is not written. Each write reads the file
  first and keeps other servers' drafts as they are (another run of the app has them). The file is
  written whole to `drafts.json.TAG.new` (TAG the run's own) and renamed over the old, at most once
  a second while drafts change and as the app ends; a picture's file too (`NAME.TAG.part`), unless
  a file of its name holds its bytes. Then the pictures that run read or wrote that no draft of
  any server names are removed, no other. The app's own drafts hold at most 64 MiB of text and
  pictures; a draft that would take them past is left out whole. A draft with no text, picture or
  agent picked isn't written. A file of a later version is read as none and never written over.
  As the app starts it reads the drafts of its servers, each to the server at its address; a draft whose thread the server no longer
  lists goes when the thread list comes. A demo reads and writes none.
- Everything takes the keyboard (the picker, the menus, the chips, the queued menu, Stop, the
  dialogs) and shows in the dark and light palettes and in `en-XA`. `--demo 1 --thread 9` shows a
  message's picture, the slot's files for `@`, two saved roles, Claude 1 working (running turn 5,
  Stop, Queue) and two messages waiting; thread 13 a message waiting. `--demo-link down` shows the
  connection lost. The tour (`desktop/tour.txt`) opens the picker, the model menu, Add agent, the
  `@` list, the queued menu and a change that applies next turn.

### 6.4 Todo lists

M7 step 4 built this (`desktop/todo_panel.ctx`; `core/client.ctx`'s `take_todo_result`); M8 step 5
made it one list a project.

- **Which list.** The Todos panel shows the list of the project of the thread tab focused last,
  and says which thread that is. Where the app has several projects, a project menu is at its top,
  and a thread of another project focused shows that project. Until the list is whole (it comes in
  pieces, the first time and when it is sent whole again) it says it is being read.
- **The top.** "Add a task…" is always there, ready to type in: Enter adds the task at the end of
  the top level, and the field stays for the next; Escape empties it. New group, a small button
  beside it, opens a field at the end of the list for the group's name.
- **The list.** The top level's tasks come first, then each group: its heading, its tasks, then
  the groups in it the same way. An empty list says how to begin. The rows are a list that draws
  only those in view (ui's row list), so a list of any length shows.
- **Levels.** A group's tasks and the groups in it are set in under its heading, a level each (18
  units), with guide lines as in Threads and Changes: a line down each level that goes on, turning
  into the last row of a level.
- **A group** is a heading across the list: a chevron, its name, how many of the tasks in it, the
  groups in it included, are done of those not dropped ("2/5"), Add task, and its menu (Rename,
  Add task, New group inside, Fold or Unfold, Move up, Move down, Move to, Delete group…). New
  group inside opens a field at the end of what the group holds; a group three deep has it off,
  saying groups go at most three deep.
  - A click on the heading folds or unfolds it; so do Space, and Left and Right, on the focused
    heading; Left on a folded heading goes to the group it is in. A folded group shows its heading
    and count only, and hides the groups in it, whose own folds stay as they were.
  - Folds are this app's, not the server's: kept in the app's settings (`todo_folds`, by the
    server's address, the project and the group), so they are as they were when the app starts
    again.
  - Add task opens a field at the end of the group's tasks (a folded group unfolds); it stays for
    the next, and goes when it is left empty.
- **A task** is a row: a tick box, its text, the threads linked to it, a notes button, a dot of
  who changed it last, and its menu. The tick box is empty while open, ticked while done, a cross
  while dropped; a click makes it done or open again, Shift+click dropped or open again. A done
  task's text is muted, a dropped one's in the disabled colour with "dropped" under it.
- **Editing in place.** A double click, Enter or F2 opens a task's text (or a group's name) in a
  field, all of it selected: Enter saves, Escape leaves it as it was, and leaving the field saves
  it. A new group, once the server made it, gets the field of its first task. Opening another
  field, of any project, saves the one open first, to its own project. A field shows only in its
  own project. Nothing is sent for an empty text, nor for a field left untouched or with its text
  as it was when it opened, so a change made elsewhere meanwhile stays. A field whose row isn't
  drawn (scrolled away, the list being read again) isn't left by losing the focus.
- **Notes** fold out under the task (its notes button, Right; Left folds them in): a multi-line
  editor, Save notes (Ctrl+Enter) while they differ from the server's and no save of them waits
  for its answer, and Revert. Notes changed elsewhere come in while yours are as they were; once
  you wrote in them, a line says they changed elsewhere and Save puts yours in their place. Folded
  in unsaved, they are kept to fold out again.
- **Deleting.** A task's menu, or Delete on its row, deletes it. Delete group… (or Delete on a
  heading) asks first, in a dialog of a fixed size: the group's name, how many tasks it has (and,
  where it holds groups, how many, and the tasks in all of them), and where what it holds goes:
  up to the place it is in, the top level or the group by name (picked first, so nothing is lost
  by default), or deleted with it. A group that holds nothing offers no choice.
- **Moving.** A task is dragged by its row (a grip shows while the row is hovered): its ghost is
  the dock's card, its row is dimmed, and a line in the accent colour shows where it would land:
  above a task in the task's upper half, below it in its lower half; on a group's heading, its
  upper half the end of the tasks just above it (of the top level, the group before, or the group
  it is in; where those are in a folded group, the end of that group's own), its lower half the
  group's first place. The list scrolls while the pointer is near its top or bottom. A drop is sent
  only for a task still in the list, next to a target still there, and not in a frame whose rows
  changed. Alt+Up and Alt+Down move the focused task one place, and past the end of its tasks
  into the next shown in the list (a group's first task up goes to the end of the tasks above
  its heading); a folded group a task moves into unfolds, with the groups it is in. The menu has
  Move up, Move down and Move to: the top level (for a task in a group), then every other group,
  as the list has them, by its path ("Combat › Feats").
- **Moving a group.** Alt+Up and Alt+Down on its heading, or its menu's Move up and Move down, move
  it among the groups beside it. Its Move to puts it at the end of the top level (for a group in a
  group) or of a group, among those it may go in: not itself or a group in it, not the one it is
  in, and none that would take it or a group in it past three deep. Its heading drags too (its
  ghost the dock's card): on another heading's upper half it goes before that group, beside it;
  on its lower half, first in it, a line under it a level in. Where it can't go, no line shows and
  nothing is sent.
- **Links.** Each linked thread shows by its title ("… (archived)" for an archived one, "Thread 7"
  for one the server no longer lists, which can't be opened); a click opens its tab. Links past
  the row's width are cut off; the menu opens and unlinks each ("Open “…”", "Unlink “…”"), and has
  Link to “…”, the thread followed, enabled where it is of this project and not linked yet.
- **Who changed it.** The dot is the agent's colour (as in the transcript) for an agent's change,
  muted for another device's or the server's computer's, a ring for yours. Its tooltip says who
  and when: "Last changed by Codex 2 in “std: json reader”, 3h ago", "… by Device 2, …", "… by
  you, just now"; an agent the app doesn't list by its number ("agent 2 in “Thread 41”").
  Every change, an agent's too, shows as the server sends it.
- **Races.** The panel keeps every project, group, task and thread by its id, never by a row's
  place: a menu, a press on a link and a drag act on the ids they began on. A place a change sends
  (a move, a drop) is found as it sends, in the rows made from the list as it is, its task and
  target checked to be there. A change the server refuses (a task deleted meanwhile) shows under
  the top: what it was, the server's words ("A task's new text didn't go through: item 8 was
  deleted"), what you wrote with Copy, and Dismiss. A field or notes whose project, group or task
  goes while you write in them close, and what you wrote shows the same way; this is judged only
  once the project's list is whole.
- **Keys.** The rows are one tab stop, the row focused last, or the first in view where that one
  isn't drawn. A focused row that goes gives the focus to the row now in its place. Up and Down
  go from row to row, Space ticks (on a heading, folds), Shift+Space drops, Enter and F2 edit,
  Insert adds a task to the row's group (on a top-level task: focuses "Add a task…"), Delete
  deletes, Right and Left fold a task's notes out and in (a group: unfold, fold), Alt+Up and
  Alt+Down move, and the Menu key or a right click opens the row's menu. Left on a folded heading
  goes to the group it is in.
- **Looks.** Words on a heading, and on a row or a link hovered or held, keep a text's contrast
  (4.5) in both palettes. Everything shows in the dark and light palettes and in `en-XA`.
- `--demo 1` has zlang's list (two tasks at the top level; Transcript, folded, Todos and Diff view,
  with tasks open, done and dropped, notes, links, and changes by you, Device 2, the server's
  computer, Claude 1 and Codex 2) and kotor's (Combat, and Feats in it); with `--demo-notice` an agent of thread 12
  ticks a task. The tour (`desktop/tour.txt`) unfolds a group, folds a task's notes out, opens its
  menu, and drags a task to the top level; `desktop/todos.txt` photographs the list, "Add a task…",
  a group unfolded, a group's menu, Delete group, Move to and New group (`ui/out/zultree-todos-*.png`).

### 6.5 Diff view

M7 step 5 built this (`desktop/changes.ctx`, `revert.ctx`; `diffview/diff.ctx`; `core/client.ctx`;
the server's `ckpt.ctx`; `ui/PLAN.md` §12.11's diff view). The diff reader and the change tree are
the package `zultree/diffview`, which zultree2 builds too. M8 step 3 went over it against the boards
MainDiff and DiffStates; what it changed is said below, and where it departs from them is listed
at the end.

- **The Changes tab** follows the thread tab focused last. A thread it hasn't shown asks for all
  its changes once.
- **The pick**, a segmented control: All changes, or Turn N ▾, a menu of the thread's turns that
  changed files, newest first, each with its file count ("Turn 7 · 2 files").
  - After it, while all the changes are stale (a checkpoint or a revert came since): "Changed
    since" and Refresh.
  - For a turn: Revert…. All changes have none: a revert goes to the end of one turn.
  - A line under it, of one height: for all changes, "Against main at 3f2a1c0, where the thread
    began · 6 files" (the branch the thread's branch was made from, without it where none is
    known); for a turn, who ran it, your message that started it and the file count. Where the
    line is too long it is cut before "· 6 files", which stays whole.
  - "Changed since" is cut first where the row is short, so Refresh and Revert… keep their room.
  - At the row's end, the files' view: a list or a tree, two icons in a segmented control, kept
    in `settings.json` (`changes_view`; the tree unless set).
- **The files**, on the left, a row list (`diffview/change_tree.ctx`): each its status's icon,
  its name, and +N −M in the diff colours, a count of none left out (a deleted file shows only
  −M, a mode change alone neither; a binary file's icon instead). The picked one is on the
  selection's fill, rounded, as a thread's row in Threads. A list longer than a page (1000 files)
  asks for the next page as it nears its end.
  - As a list: the files in the server's order, each with its folder muted after its name.
  - As a tree: the files under their folders, Threads' guide lines between the levels; at each
    level the folders first, then the files, each by name (case counted last). A folder that
    holds one folder and nothing else is one row with it ("ctxlang/std"), so a chain of folders
    takes one level. A folder's row: its chevron, its folder icon, its name, its path in a
    tooltip; a click folds or unfolds it. The folds are kept by folder path while the app runs,
    for every thread. The tree's first file is picked as the changes come; a file picked under a
    folded folder (the view switched back) unfolds its folders.
- **Narrow, stacked.** A panel under 640 units wide (where the default layout docks Changes, 440
  wide) has the files above the diff (150 units high at first, its splitter dragged as the side
  one is), so the diff has the panel's whole width; wider, the files are beside it (300 at
  first). Both are one split by its id, so a resize across 640 keeps the diff's focus, its
  offset across and its selection.
- **The diff**, on the right, a row list of the file's head and its text:
  - The head: the file's path and +N −M; under it what is to say of it: a new file, deleted,
    renamed (from where; "its lines unchanged" when they are), its mode changed ("from 100644 to
    100755"; "Only its mode changed"), binary, its pages coming ("Reading the diff: 2,097,152 of
    3,145,728 bytes…"), too large to show whole (only its first 64 MiB shown), or failed, with
    why.
  - The text: each line on its fill (taken out red, put in green, the same on none), a hunk's
    header (`@@ -140,6 +140,9 @@ fn send`) on a dim inset, a note (`\ No newline at end of
    file`) muted; old and new line numbers in a gutter on each line's first row, the gutter on a
    fill of its own (the chrome's, a step darker than the code's ground) where a line is the
    same on both sides, 8 units before the code (a changed line's fill runs across it, so a
    change reads from edge to edge; ui's `DiffLook.gutter_fill` and `gap`); coloured by the
    file's language (`syntax/`, by its extension), each side read from its own state (a line both
    have by both), afresh at each hunk; in the monospace face; tabs as spaces to the next stop of
    four. Lines never wrap (M8 step 1): a long one scrolls across, by Shift and the wheel, the
    wheel across, Left and Right while the diff has the focus, or the bar along the bottom of the
    view, the gutter staying where it is. Only the lines and the columns in view are drawn
    (`ui/PLAN.md` §12.11's unwrapped diff view), so a diff of 50,000 lines or a minified line of
    a megabyte costs a frame what shows, wherever it is scrolled. Selectable and copyable: a copy is the head's path and the code, no numbers.
  - The client reads each page once as it comes (`diffview::DiffDoc`): its lines, numbers, spans and
    hunks; a line longer than what came is looked through once.
- **Keys.** The file list is one tab stop (the folder row it was left on, else the picked file's
  row, else the first in view). Up and Down go to the row before or after, picking a file; Left
  folds an open folder, else goes to the folder above; Right unfolds a folded one, else goes to
  its first row; Enter (and a folder's Space) folds or unfolds a folder, and gives a file's diff
  the keys. With either focused, n and p, or
  Alt+Down and Alt+Up, bring the next or the previous hunk to the view's top. The diff takes the
  row list's keys and Ctrl+C.
- **"Turn 7 changed 2 files"** in the transcript brings Changes to the front at that turn,
  wherever it is docked or floating, and shows it again where it was if it was closed.
- **Revert.** The turn's end's Revert to the end of this turn… and Changes' Revert… open a dialog
  of one fixed size: "Revert to the end of turn 7?"
  - "The slot zlang-pool/1 goes back to how it was when turn 7 ended. Turns 8 and 9 stay in the
    transcript."
  - A status area of a fixed height, tinted by what it says. At first, on an inset of the
    background, what the server does first: "What is there now is saved first, at
    refs/agent-ckpt/9/before-revert-…, so this can be undone. Ignored files stay as they are, the
    branch stays where it is, and nothing is staged."
  - While an agent's turn runs in the slot, in amber on the warning's surface: "Builder is running
    turn 10 in this slot. Stop it first, or wait for it to end.", and in Revert's place "Stop turn
    10", a button of its own, outlined in red (a press on it that ends over Revert, the turn
    having ended, presses neither). Its Stop names turn 10: the server stops it only if that turn
    still runs.
  - While the server works, on the info's surface, its steps ("2 of 2 · restoring the
    checkpoint") over a bar of the steps done (the step under way counted half), the buttons
    disabled. A refusal: the server's words, in red on the danger's surface.
  - Cancel and Revert, filled red (ui's `danger_fill`: the wireframes' `#b9443d` in the dark
    palette, white on it; the danger colour itself is a light red for text there; darker hovered
    and held, so white keeps a text's contrast). Revert and
    Stop turn N are 15 text heights wide, room for Stop turn 10 in en-XA, so neither moves
    Cancel. A reply lost with the connection ends the wait, and says the
    transcript tells whether the files were reverted. Done: the dialog closes, Changes shows all
    the changes, and the
    transcript has "Reverted to the end of turn 7. What was there is kept at
    refs/agent-ckpt/9/before-revert-1. · Undo".
- **Undo**, on the last revert's line while no turn has started since, opens the same dialog to
  undo it: the files go back to how they were just before the revert (§4.8). Its line says "Undid
  the revert to the end of turn 7". The server checks again as it takes the undo that the revert
  is still the thread's last move.
- Everything shows in the dark and light palettes and in `en-XA`.
- **Side by side**, the board MainDiff's layout, is a layout of its own (`make_side_by_side_layout`,
  layouts.ctx), saved in the demo beside Default and Review (each added unless a layout of its
  name is there, whatever else the settings have saved: a saved layout's name is its id, and the
  layouts' menu items are named by it, "Side by side/layout", Default's "default layout", which is
  how the scripts pick them): Threads on the left, the thread group
  and a group kept for threads side by side (the second shows "No thread open" until a thread's tab
  is put in it, or one is opened while it is focused), and Changes and Todos in one group across
  the bottom under both, Changes shown, 330 units high, so a diff has the width of both.
- **Where it departs from the boards**, for the better or by the owner's word: the native title bar
  and no tinted frame round the focused group (the owner's, M8 steps 1 and 2); no head names the
  thread (the owner's), and the strip says nothing of the changes on its right (a strip is the
  dock's, shared by every tab); the pick's chosen segment is filled as a control, not outlined in the
  accent; a hunk's header keeps its `@@` in the code's column on a blue-tinted inset, not in the
  gutter; the working dialog shows no spinner (ui's transforms have no rotation) but an hourglass
  and a bar of the steps; Side by side keeps Todos with Changes at the bottom and Threads alone on
  the left (the board has Todos in both groups, and a panel exists once); and the stacked files
  of a narrow panel, the gutter's own fill and the file count kept whole are not on the boards.
- `--demo 1` answers Changes itself (`desk::answer_demo_asks`): thread 9's changes (json.ctx in
  three hunks, its new test, a JSON file of 50,000 lines, a PNG, a rename, a mode change, a file
  deleted, a minified script of one line of a megabyte), each diff in pages; turns 1 and 2's; a
  stop of its running turn; and a revert, a step at a time. The tour (`desktop/tour.txt`) opens
  Changes from a turn's divider, the revert dialog, All changes and the long diff;
  `desktop/diffview.txt` makes the step's pictures with Changes docked at the bottom
  (`ui/out/zultree-diff-*.png`), and since M8 step 3 Changes where the default layout has it
  (`zultree-diff-narrow.png`) and the layout Side by side (`zultree-diff-side-by-side.png`).

### 6.6 Inside the app

- `core/` keeps the client's copy of each server's data. It has no UI code.
- For each server, one task reads from the connection and one sends. The app runs a task a link
  (`client::run_slot`, 32 of them, `client::LINKS_MOST`; a server takes the link of its place,
  for the run), each running the job the app gives it: This machine with the local token
  (`run_local`), a paired server with its token (`run_link`), or a pairing (`run_pair`). A new
  job cancels the one before. The mailbox holds every link's messages under one lock.
- The reading task adds incoming messages to an inbox and wakes the window, only if the inbox was
  empty. A change of the connection's state wakes it the same way: only if nothing else was
  waiting. The window takes the whole inbox at the start of the next frame and applies it.
- The wake is a function the task is given (`ui_sdl::wake`, `ui/PLAN.md` §12.10); core knows no
  UI.
- Only the window's thread changes the client's data.
- The window only redraws when something changed. Idle, it waits with no end and uses no CPU.
- The app stores on disk only: drafts (§6.3), the layouts and their windows, the settings and the
  servers remembered (`settings.json`), and those servers' tokens and pins (`tokens.json`).

### 6.7 What `ui/` gains

- Each new piece is a stage in `ui/PLAN.md` with its own tests, and its line in the non-goals table
  is updated.
- Per-frame buffers stay fixed. Big content (transcripts, diffs) lives in the app. The list only
  draws what is visible, and a single tall item (a long code block) only draws its visible lines.
- The list keeps a cache of row heights that the app owns, and a long text's line breaks are the
  app's too. A row that changes only redoes itself: an entry's version tells the list and its
  text's breaks, and text that only grew is broken again from its last line.
- The multi-line editor's text can grow, using memory the app gives it.

---

## 7. JSON

- std gets a JSON reader that walks a buffer piece by piece without copying or allocating, and a
  writer.
- Strings are decoded only when asked, into a buffer the caller gives.
- The reader can skip a whole value it doesn't care about.
- A "raw JSON" type keeps a checked piece of JSON as text, for tool inputs and unknown events.
- std has no JSON tree type.
- `json_gen` runs at build time. It reads structs, unions and enums marked `#json_gen::codec` and
  writes `read_X` and `write_X` for each, in the executable's `json_codecs.ctx`. All protocol
  messages in `proto/` are made this way.
  - The attribute, the read errors and what the generated code calls are in `json_gen/codec/`,
    which a program adds to its sources. The generator itself is only compiled into build
    programs (`#build::sources`).
  - A field's name is its JSON name.
  - Unknown fields are skipped. A field given twice is an error.
  - Reading takes an allocator, for decoded strings and arrays.
  - A field with a default may be missing; a `?T` field without one reads as null; any other
    field is required.
  - A union is written as `{"type": "<variant>", ...}`. An unknown variant reads as the variant
    `unknown`, if the union has one; otherwise it is an error. Enums the same.
- The code that reads Claude's and Codex's output declares the fields it reads as
  `#json_gen::codec` types too.

---

## 8. Testing

1. **Recorded sessions.** Real Claude and Codex sessions are saved as files. Tests feed them to the
   event conversion and check the events that come out.
2. **fakeagent.** A program that acts as Claude or Codex by replaying a recorded session. The
   server is pointed at it, so full server tests run through real processes with no subscription.
3. **Connection tests.** A test client with no window connects to a server running fakeagent. It
   checks pairing, history, reconnecting at every point, two clients answering one approval, two
   writers on one todo list, and a server restart while connected.
4. **UI tests.** `ui/`'s recorder and golden files, fed with made-up client data.
5. **Live tests.** One short prompt to the real Claude and Codex. Only run when asked (a flag), for
   example after a CLI update.

Tests 1, 2 and 4 run by default and take seconds. Test 3 runs by default when the server or the
connection changes. Test 5 never runs by default.

---

## 9. Milestones

How zultree was built, step by step; what is still to do is in PLAN.md. Each step was checked,
then committed when the owner said so, before the next one started. M3, M8 and M9 wait only on
their "Done when", which is the owner's to check (PLAN.md).

- [x] M0: Find out how the agents behave
- [x] M1: JSON
- [x] M2: WebSocket
- [ ] M3: First working version, end to end
- [x] M4: Full server
- [x] M5: Building blocks
- [x] M6: `ui/` pieces
- [x] M7: Full desktop app
- [ ] M8: UI pass
- [ ] M9: Encryption (TLS)

### M0: Find out how the agents behave

Done 2026-12-01. What was found is in section 10; the recorded sessions are in `zultree/fixtures/`.

### M1: JSON

Done 2026-12-03. The messages are in `zultree/proto/proto.ctx`; `ctxc test zultree/proto` runs
their tests.

- [x] 1. std's JSON reader and writer and the raw JSON type.
- [x] 2. `json_gen`.
- [x] 3. `proto/` with the first message, the version check, and a few events.

**Done when:** reader and writer tests pass, including bad input; a `proto` type goes to JSON and
back unchanged; an unknown field and an unknown variant are handled as section 5.3 says.

### M2: WebSocket

Done 2026-12-11. std's `sha1`, `base64`, `random`, `websocket`, and `http::take_over`. What was
left out, and why, is in `ctxlang/docs/todo/http.md` (WebSocket, Built). The two tests against
`websocat` run with `kotor/tools/ctxc test ctxlang/std/tests websocat -- PATH_TO_WEBSOCAT` and skip
without it.

- [x] 1. SHA-1 and base64 in std.
- [x] 2. http: after a `101 Switching Protocols`, the handler takes over the connection.
- [x] 3. WebSocket messages: framing, masking, messages split across frames, ping and pong, closing.
- [x] 4. A WebSocket server connection and a client connection.

**Done when:** tests pass against the examples in the WebSocket spec (RFC 6455), and the client and
server talk to each other and to `websocat`.

### M3: First working version, end to end

- [x] 1. Server: Claude only, one agent per thread, a pool of one slot, the log, the sending task,
  pairing.
- [x] 2. fakeagent, with one recorded Claude session.
- [x] 3. Desktop: thread list, plain-text transcript, one-line composer, using `ui/`'s existing widgets.
- [x] 4. End-to-end test: the desktop's `core/` sends a prompt to a server running fakeagent and gets
  every event back.

**Done when:** a real prompt to real Claude shows its reply in the desktop app, and the end-to-end
test passes.

### M4: Full server

- [x] 1. Codex.
- [x] 2. The full pool: settings, setup and teardown scripts, archive and unarchive.
- [x] 3. Checkpoints and revert.
- [x] 4. Approvals and modes.
- [x] 5. Closing idle agents, resume, stopping turns.
- [x] 6. `service install`, starting a detached server, devices and revoking.

**Done when:** each item has fakeagent tests that pass, and both real agents work through it.

The live tests: `kotor/tools/ctxc test zultree/server live_claude -- claude` and
`kotor/tools/ctxc test zultree/server live_codex -- codex`.

### M5: Building blocks

Done 2026-12-13. A real Claude (haiku), told to have Codex review a file, started a Codex thread
with the zultree tools, waited for it and read its answer.

- [x] 1. Several agents in a thread, catching an agent up, switching model or provider.
- [x] 2. Todo lists.
- [x] 3. The zultree tools over MCP, with thread tokens and device tokens.
- [x] 4. Roles: saving, versions, copying, and the research step for a new role; the role tools
  (list, read, save) and `start_thread`'s role (§4.5).

**Done when:** each item has fakeagent tests that pass, and a real Claude, told to "have Codex
review this", starts a Codex thread with the tools and reads its result.

### M6: `ui/` pieces

One stage each, in this order. Steps 1 to 6 are `ui/PLAN.md` section 12.

- [x] 1. Theme: new colours, zultree's dark and light palettes, following the system's setting.
- [x] 2. Localization: `l10n/`, English and the test language `en-XA`.
- [x] 3. Splitter.
- [x] 4. Docked tabs in one window, saved layouts.
- [x] 5. Several windows in the host.
- [x] 6. Floating dock windows.
- [x] 7. The desktop app on docked tabs (section 6.1): Threads, thread tabs, Changes and Todos
  (empty), the status bar, the View menu, settings; its text from `strings/`.
- [x] 8. Waking the window from another thread (`ui/PLAN.md` §12.10).
- [x] 9. The list that only draws what is visible, with its height cache and pinned scrolling
  (`ui/PLAN.md` §12.11).
- [x] 10. Selectable text (`ui/PLAN.md` §12.12).
- [x] 11. The multi-line editor (`ui/PLAN.md` §12.13).
- [x] 12. `md/` and markdown display (`ui/PLAN.md` §12.14).
- [x] 13. `syntax/` and coloured code (`ui/PLAN.md` §12.15).
- [x] 14. Images from the clipboard and dropped files (`ui/PLAN.md` §12.16).
- [x] 15. Desktop notifications (`ui/PLAN.md` §12.17).

**Done when:** each stage's tests pass and the gallery shows it.

### M7: Full desktop app

- [x] 1. The real transcript (section 6.2).
- [x] 2. The composer (section 6.3).
- [x] 3. Approval cards (section 6.2).
- [x] 4. Todo lists (section 6.4).
- [x] 5. The diff view (section 6.5).
- [x] 6. Several servers at once.
- [x] 7. A UI pass over the transcript and composer, with the wireframes' Transcript frame as the
  guide (M8 does the other frames). Done before step 5.

**Done when:** you use it for daily work on zlang.

Step 2's live test, a red picture to the real Claude (haiku) and Codex, each asked its colour, on a
server of its own in DIR: `kotor/tools/ctxc test zultree/server live_pictures -- claude codex DIR`.
Run 2026-12-13 (Claude Code 2.1.346, codex-cli 0.177.1): both said red.

Step 6's pairing test, the real server paired with by a link's task as Add a server runs it, then
linked with the token it gave: `kotor/tools/ctxc test zultree/server --exe e2e pairs_and_connects`.
Checked 2026-12-14 by hand too: two servers on scratch ports, the app on one as This machine,
paired with the other through the dialog; each had a project 1 and a thread 1, shown under their
own roots and opened in tabs of their own.

Step 3's live test, the real Claude (haiku) in Ask mode on a server of its own in DIR, asking
before a file edit and a command, each allowed once through core's client:
`kotor/tools/ctxc test zultree/server live_approvals -- claude DIR`. Run 2026-12-13: the Write of
`note.txt` and `git add note.txt` each asked, were allowed once, `by` you and this client's own,
and both ran. (Claude asks nothing before a read-only command such as `git status`, §4.9.)

### M8: UI pass

A pass over how the desktop app looks and feels, frame by frame, with the wireframes artifact
("zultree desktop wireframes", https://claude.ai/artifact/LrScqoFRdGfZPtqH7QeRUp) as the guide,
not a spec: where a better look or layout is found, the app takes it and the frame is updated to
match. The transcript and composer had their pass during M7. Each step compares one frame with the
app, lists what differs, and changes the app (and `ui/` where it needs to).

- [x] 1. The main window: title area, Threads panel, tabs, status bar (Main).
- [x] 2. Docking: panels, tabs, drag and drop, floating windows (Docking).
- [x] 3. The diff view and its states (MainDiff, DiffStates).
- [x] 4. Approvals (Approvals).
- [x] 5. Todo lists (Todos): one list a project, groups optional and foldable.
- [x] 6. New thread, add project, add agent (NewThread, AddProject, AddAgent).
- [x] 7. Archive, roles, project settings (Archive, Roles, ProjectSettings).
- [x] 8. Servers and devices (Servers, Devices).

**Done when:** every frame and the app agree, in dark and light, and the owner is happy with how
it looks.

### M9: Encryption (TLS)

- [x] 1. net.md steps 9 to 11: OpenSSL on Windows, Linux and macOS (macOS compiled, not run).
- [x] 2. std for §5.4: a trust that takes one certificate by its fingerprint, whatever names it
  has; making a P-256 key and a certificate signed by it, as PEM; SHA-256, HMAC-SHA256 and PBKDF2
  (written in ctxlang, as std's SHA-1 is). Designed in net.md first.
- [x] 3. The server (§5.4): its certificate and `new-certificate`, encryption by the address a
  connection came to, 127.0.0.1 always listened on, `--insecure-bind` taken and ignored, the
  proofs, protocol 20.
- [x] 4. The clients (§5.4): `core/`'s link over `wss://` with the pin, pairing with the proofs,
  the pin in the link, the QR code and `settings.json`, devices paired before M9 told to pair
  again, and the desktop app's Add a server, server rows and Devices dialog.

**Done when:** a device connects without a tunnel, a wrong certificate is refused, and a code
typed by hand through a machine in the middle pairs nothing.

---

## 10. What M0 found

Checked on 2026-12-01 with Claude Code 2.1.333 and codex-cli 0.170.0 on Windows. The sessions are
in `zultree/fixtures/`.

### Claude

- **Messages out:** `system/init` at the start of every turn (session id, cwd, model, mode, tools,
  MCP servers, memory folder), `system/status`, `stream_event` (text and tool input in pieces),
  `assistant` (whole message blocks: text, thinking, tool use), `user` (tool results),
  `rate_limit_event`, and `result` at the end of every turn.
- **Messages in:** `user` messages, and `control_request` / `control_response`.
- **Approvals:** a `control_request` with subtype `can_use_tool` (tool name, input, tool use id,
  suggested rules). Answer with `{"behavior": "allow", "updatedInput": ...}` or
  `{"behavior": "deny", "message": ...}`. A denied tool shows up as a tool result with
  `is_error: true`.
- **Mode while it runs** (checked 2026-12-13, Claude Code 2.1.346): a `control_request` with
  subtype `set_permission_mode` and `mode` changes it at once, in a turn too; `manual` comes back
  as `default`. `bypassPermissions` is refused (`bypass_not_launched`) unless Claude was started
  with `--allow-dangerously-skip-permissions`.
- **Plan mode:** the plan is `ExitPlanMode`'s `can_use_tool` (input `plan`, no suggestions).
  Allowed, then `set_permission_mode` to `acceptEdits`, Claude wrote the plan's file without asking
  (`claude_plan.jsonl`).
- **Stop:** send a `control_request` with subtype `interrupt`. The turn ends at once with a
  `result` whose `stop_reason` is null, after a user message `[Request interrupted by user]`.
- **Queued messages:** messages sent while a turn runs are run as separate turns, in order.
- **Resume:** `--resume <session>` in a new process keeps the conversation.
- **Errors:** an unknown model gives a made-up assistant message (model `<synthetic>`) and a
  `result` with `terminal_reason: "api_error"`. An unknown session gives a `result` with subtype
  `error_during_execution`.
- **Models:** the `initialize` control request returns the models (`default`, `opus`, `fable`,
  `sonnet`, `haiku`, ...) with the effort levels each supports, and the account.
- **Usage:** each `result` has the cost in USD and token counts. `rate_limit_event` has the
  subscription limit: type (for example weekly), percent used, and reset time.

### Codex

- **Protocol:** JSON-RPC over stdio. Send `initialize`, then the `initialized` notification.
  `codex app-server generate-json-schema` writes the full schema.
- **Threads and turns:** `thread/start`, `thread/resume`, `turn/start`, `turn/interrupt`. Events
  come as notifications: `turn/started`, `item/started`, `item/completed`,
  `item/agentMessage/delta`, `turn/diff/updated` (the turn's diff), `thread/tokenUsage/updated`,
  `turn/completed`, `error`.
- **Approvals:** requests from Codex: `item/fileChange/requestApproval` and
  `item/commandExecution/requestApproval` (answer `{"decision": "accept"}` or `"decline"`), and
  `mcpServer/elicitation/request` for MCP tools (answer `{"action": "accept", "content": {}}` or
  `"decline"`). A command's request has `commandActions`, the command as Codex read it (`git add
  c.txt`), besides the shell's command line; a file change's has only the item's id. A decline
  carries no message.
- **Mode per turn** (codex-cli 0.177.1's schema): `turn/start` takes `approvalPolicy` and
  `sandboxPolicy` (`{"type": "workspaceWrite"}`, `"readOnly"`, `"dangerFullAccess"`), kept for
  later turns.
- **Stop:** `turn/interrupt` with the thread and turn id. The turn completes with status
  `interrupted`.
- **Model changes stick:** a `model` given on `turn/start` stays for later turns, including after
  resume.
- **Errors:** an unknown model gives an `error` notification (`modelNotFound`) and the turn
  completes with status `failed`.
- **Models:** `model/list` returns the models with the effort levels each supports.
- **Usage:** `account/rateLimits/read` and `account/rateLimits/updated` give percent used and reset
  time. `thread/tokenUsage/updated` gives tokens. There is no cost (subscription).
- **Tokens:** `thread/tokenUsage/updated` gives the thread's totals; a resumed process sends them
  first, so a turn's tokens are the totals at its end less those before it.
- **Interrupted:** the turn's unfinished `agentMessage` gets no `item/completed`.
- **Checked again** on 2026-12-12 with codex-cli 0.177.1 (M4 step 1's live test): string request
  ids are accepted, and `thread/resume` in a new process keeps the conversation.

### Both

1. **Role brief:** Claude takes `--append-system-prompt`; Codex takes `developerInstructions` on
   `thread/start`. Both followed it. Checked again 2026-12-13 (Claude Code 2.1.346, codex-cli
   0.177.1), M5 step 4: Claude takes `--append-system-prompt-file PATH`, and followed a brief
   with `%`, `&`, `<`, `|`, quotes and line breaks read from it; Codex's `thread/resume` takes
   `developerInstructions` too.
2. **zultree tools:** both connect to an MCP server over HTTP with a bearer token header (Claude:
   `--mcp-config` with `type: "http"` and `headers`; Codex: `config.mcp_servers.<name>` with `url`
   and `http_headers`). Both use streamable HTTP: `initialize`, `notifications/initialized`, a `GET`
   for server events (`405` is fine), `tools/list`, `tools/call`. Claude also sends
   `server/discover` first. A plain JSON reply to each `POST` is enough.
   Checked again 2026-12-13 (Claude Code 2.1.346, codex-cli 0.177.1), M5 step 3:
   - Claude's first POST is `server/discover` (id `server-discover-probe-1`, header
     `mcp-protocol-version: 2026-07-28`, no session); answered "method not found", it sends
     `initialize` at `2025-11-25`. Its later requests carry `mcp-session-id` and
     `mcp-protocol-version` (lower case), then a GET with `Accept: text/event-stream`.
   - `--mcp-config` takes the JSON itself on the command line, so no file is needed, and
     `--allowedTools` takes several values: a value after it, a prompt too, is read as a tool
     ("was read as a value of --allowedTools"), so it is followed by another option.
   - A tool call that took 22 seconds came back whole (a `wait_for_turn`); Claude's own MCP
     timeout wasn't reached.
   - `--mcp-config` puts an environment variable's value in place of `${NAME}` in a header, so
     the token goes in the process's environment, not on its command line.
   - Codex sends `initialize` at `2025-06-18`, `mcp-protocol-version` after it, and a DELETE of its
     session as its process ends. `thread/start`'s `config.mcp_servers.zultree` takes
     `default_tools_approval_mode` and `tool_timeout_sec` (an MCP tool's 60 seconds unless given):
     with them, its zultree tool ran without asking, in `on-request`. The token didn't show in its
     output or its session file.
3. **No approval for zultree tools:** Claude with `--allowedTools mcp__zultree`; Codex with
   `default_tools_approval_mode = "approve"`.
4. **Memory in slots:** in a worktree slot Claude uses the main repo's memory folder, so memory is
   shared. `.claude/settings.local.json` is a separate file in each slot.
9. **Pictures** (checked 2026-12-13, Claude Code 2.1.346, haiku): a user message's `image` block
   of a 4.5 MB PNG of noise, 6.0 MB as base64, went through `--input-format stream-json` and the
   turn was done ("ok"), with no error: Claude Code takes a picture over 5 MB of base64, so the
   limit zultree holds a picture to is 5 MB of its bytes, as the Messages API's documentation
   says. With M7 step 2's live test, Claude (haiku) and Codex each named a red picture's colour
   (§4.1: Claude's base64 block, Codex's `localImage`).
8. **Another model on resume** (checked 2026-12-13, Claude Code 2.1.346): `--resume` with another
   `--model` and `--effort` keeps the session and its conversation, the turn on the new model.
5. **Trust:** neither agent asked to trust a new slot folder.
6. **Resume across slots:** works for both. A Claude session from slot 1 resumed in slot 2, and a
   Codex thread resumed with a new `cwd`.
7. **Both load the user's own MCP servers** as well as zultree's. One that fails to start (for
   example, needs a new login) is reported and the agent carries on.

---

## 11. Defaults

- A thread's title is the first line of its first message. It can be renamed (`rename_thread`,
  protocol 24): one line of 1 to 120 bytes with no control characters, kept as the thread's
  `renamed` event, so it holds through a restart and a first message after it doesn't change it.
- Notifications only appear when none of the app's windows is focused.
- Stopping the server stops running turns and marks them interrupted, within 5 seconds (2 when the
  system asks) and the time to read what the agents wrote.
- An agent's process with nothing to do is closed after 10 minutes.
- The server listens on 127.0.0.1, port 7421 (§5.1: `--bind`, `--port`).
- The server writes its own log file in the data folder.
- Claude and Codex are found on `PATH` unless a project says otherwise.
- A project's pool keeps 1 free slot ready and has at most 4 slots.
- The size limit for catching an agent up is 16,000 tokens (a token counted as 4 bytes), set per
  project (`catch_up` in its settings; the Project settings dialog's "Catch-up size").
- `wait_for_turn` waits 300 seconds unless told; `read_thread` gives 30,000 bytes unless told
  (§4.5).
