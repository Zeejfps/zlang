# zultree: plan

What is still to do. How zultree works, as built, is DESIGN.md, which the code cites by section
(§); the milestones done are its §9.

Each step is one piece of work. It is checked, then committed when the owner says so, before the
next one starts. A step's box is ticked when it is committed, and a milestone's when all its steps
are and its "Done when" holds.

---

## 1. Waiting on the owner

The steps of these are built and committed; each waits on a check only the owner can make.

- [ ] M3: a real prompt to real Claude shows its reply in the desktop app.
- [ ] M8: every frame of the desktop wireframes ("zultree desktop wireframes",
  https://claude.ai/artifact/LrScqoFRdGfZPtqH7QeRUp) and the app agree, in dark and light, and the
  owner is happy with how it looks.
- [ ] M9: a device connects without a tunnel, a wrong certificate is refused, and a code typed by
  hand through a machine in the middle pairs nothing. macOS's TLS is compiled, never run (no Mac
  here).

---

## 2. M10: the Android app

### 2.1 Design (draft)

A draft for the owner: the parts marked **Open** are the owner's to decide before M10 starts. The
wireframes are the artifact "zultree Android wireframes"
(https://claude.ai/artifact/8d62HMpi44FPCdgiSArmke): three directions for the screens, and pairing
and servers, which are the same in all three.

**What the phone does.** It checks on threads, unblocks agents and gives the next message. It has:
threads on every server, with each one's status; a thread's transcript, live, with older history
on demand; the composer (an agent to send to, pictures from the system's photo picker, queued
messages, Stop); approvals, all of them, plans with their mode; a turn's or a thread's changes,
read only; the project's todo list; new threads (project, agent, role, model, mode, first message);
servers and devices (pair, retry, revoke). It leaves to the desktop: adding projects, project
settings and setup scripts, reverts, archive management, editing roles, docking.

**The screens: a project workspace** (the owner's pick of the artifact's three directions: page
C; A and B stay there as the ones not taken).
- A project is picked at the top (its server under its name); the picker lists each server's
  projects with how many threads are active and running and how many wait on the owner, and a
  server that is away greyed. Projects are added on the desktop.
- Four tabs at the bottom: **Threads** (the project's active and archived threads as cards, the
  ones waiting first, and New), **Todos** (the project's list, its groups folding, a todo opened
  to Start a thread, Edit or Delete, a todo's thread linked from it), **Changes** (a thread and a
  turn picked, its files, a file's diff read only, long lines wrapped), **Activity** (what waits on
  every project, oldest first, a command answerable in place, a plan or an edit opened on its own
  screen; then what happened lately). Activity's badge and the bell at the top count what waits
  on every project, whatever project is picked.
- **A thread** is a chat, as Claude's own Android app lays one out: round buttons in its header
  (back; then, together, the agents' state, which spins while one works and opens the agents
  sheet, the thread's changes, and more: its todo, its slot, archive), the title and its project
  and turn under it. The transcript is plain text across the screen, not bubbles, larger than the
  desktop's (17 dp); each agent's turn starts with a small label in its colour, its name and model.
  The owner's messages are rounded and on the right, with who they went to. An agent's steps are
  one quiet line, "6 steps +12 −3 ›", that opens in place: each step a line on the tree's guide
  (Read, Searched, Edited, Ran, Agent), an edit opening to its diff in a rounded card. A turn ends
  in a quiet line with what it changed (to Changes) and how long it took. A waiting command is a
  rounded card like an attachment: what it is, the command, then Deny, Allow once and ⋯. Scrolled
  up, a round button above the composer goes back to the latest.
- **The composer** is one rounded card at the bottom: the text on top, growing with it, pictures
  above the text with ✕, `@` completing a path in the slot in a list above the card; under the
  text a row of round controls: a picture (the photo picker), who it goes to (the agent's colour,
  name and model: the agents sheet), the mode (a shield, its colour by how much it may do), and at
  the right Send (white when there is something to send), or Stop while the agent works and the
  text is empty. While the agent works, Send queues, and a line in the card says so and counts
  what is queued. With the keyboard up the transcript shrinks and the card sits on the keyboard.
- **The agents sheet**: each agent with its state, model, effort and mode (a change applies from
  the next turn), Stop for one that runs, Write to for one that doesn't, Take out of the thread; Add
  an agent by role, or without one.
- **A plan** is its own screen: the plan, the files it means to touch, what the agent may do once
  it is approved (ask before each edit and command, or edit on its own), Keep planning… and Approve
  plan. **An edit** is its own screen too: why, a tab for each file, its diff, Deny and Allow once,
  and Allow edits for the agent and Deny with a note….
- **New thread** (from Threads, or from a todo, which it is then linked to): who starts, by role
  (each with its model and mode), model, effort and mode to change, No role…, the first message,
  and Start with the role's name.
- Everywhere: Allow once and Deny are the big buttons; Allow for this agent shows what it would
  cover first. An approval answered on another device shows who answered it. Answers are off
  while the app is disconnected or catching up. Touch targets are at least 48 dp.

**Pairing** (the artifact's last page): Add a server opens the camera on the QR code that
`zultree-server pair` and the desktop's Pair a device show; Paste a link, and Type the code with
the address and port, are below it. A link or QR code shows the address and the certificate
before Pair; the steps (connecting, checking the certificate, proving the code, saving) are shown
in one place of fixed size. DESIGN.md §5.4 holds as it is: a link's pin is checked before anything is sent,
a typed code's certificate is pinned only once both proofs pass. A `zultree://` link opened from
another app fills the same screen. A server's row says the states the desktop's do (certificate
changed, refused, retrying) with Pair again….

**While the app is away.** **Open:** the phone is connected while the app is open and connects
again when it comes back (the server keeps agents running and their approvals waiting), or it can
also stay connected in the background with a notification that says so, which Android limits.
Notifications that wake the phone need Google's push service and a relay, which zultree has none
of.

**How it is built.**
- The app is `zultree/android/`: the ctxlang program as a shared library (`libmain.so`), and a
  small Java part, SDL's activity and helpers for what only Java reaches (the photo picker,
  the camera, insets, the files folder). **Open:** the APK is made by Gradle (with the Android
  Gradle Plugin, its wrapper pinned), or by the repository's own tool calling `aapt2`, `d8`,
  `zipalign` and `apksigner`.
- Android 9 (API 28) and later; 64-bit only: `arm64-v8a` for phones, `x86_64` for the emulator.
  NDK 27.1. Libraries are aligned for 16 KB pages.
- ctxc separates the machine it runs on from the one it builds for: the NDK's clang for each ABI,
  a shared library as an output, the C compiler's target in its cache keys.
- std has `std/os/android/` beside `posix/`: Bionic's errno, structures and constants; no
  `pthread_cancel` (cancellation stays the layers' own); `getentropy`; stdout, stderr and panics to
  the system log; the app's files and cache folders from the host; smaller thread stacks; no
  process management (`proc` says it is unsupported).
- OpenSSL 3 is built from its source for `android-arm64` and `android-x86_64` (in WSL), static,
  its version and checksums written down. `Trust::system` is unsupported on Android for now;
  zultree uses only pinned and deferred trust.
- The host: **Open:** SDL3 for Android (a new binding beside the desktop's SDL2; SDL3 has better
  text input and a camera API) or SDL2 for Android too (the binding the desktop has), or moving the
  desktop to SDL3 with it. OpenGL ES 3.0, the shaders written out again for GLSL ES 3.00. When
  Android takes the GL context away, the renderer makes its textures, buffers and glyph atlases
  again from what it kept.
- `ui/` gains touch: a tap acts on release, a drag past a small distance scrolls the list under it
  and cancels the tap, a fling keeps scrolling and slows, a long press opens a menu or selects
  text; one finger for widgets, two only in the picture viewer. And the keyboard: the editor shows
  text being composed (`TEXT_EDITING`) before it is committed, and asks for the keyboard and says
  where the text is. Insets (status bar, cutout, gesture bar, keyboard) keep content in the safe
  area; one logical unit is one Android dp; touch targets are at least 48 dp; Back closes the
  keyboard, then a sheet, then a screen.
- Tokens and drafts are in the app's private files, left out of backups. QR codes are read by
  **Open:** ZXing over CameraX (a Java library, works without Google), or Google's code scanner
  (no camera permission, needs Google Play services). Targeting API 37 asks for the local-network
  permission before pairing with a server on the LAN.

**Testing.** The phone's screens run on Windows too, as a headless program with scripts as the
desktop's (`--headless --script`), with touch (down, move, up, fling, long press), the keyboard's
composing, insets and phone sizes (360×800 and 412×915) added. The emulator (headless, x86_64,
API 28, 35 and 37) runs the APK against a real `zultree-server` with `fakeagent` on the host, at a
non-loopback address so the encrypted path is the one tested. A real phone is needed for the
camera, real keyboards (Gboard's corrections, CJK), the GPU and sleep.

### 2.2 Steps

- [ ] 1. ctxlang builds for Android: ctxc's host and target apart, the NDK's clang for `arm64-v8a`
  and `x86_64`, a shared library as an output, the APK made and signed with the debug key. Done:
  a ctxlang program that writes to the system log runs on the emulator.
- [ ] 2. std's system layer for Android, and OpenSSL built for it. Done: files, threads,
  cancellation, randomness, sockets and pinned and deferred TLS pass their cases on the emulator,
  and a program without a UI pairs with a server on the host.
- [ ] 3. The Android host: SDL, OpenGL ES 3.0 and its shaders, the app paused and resumed and its
  context lost, insets, density, Back; and in `ui/`, touch (tap, drag, fling, long press) and the
  keyboard's composing. Done: a sample shows text and pictures, scrolls by touch, takes composed
  text, and survives rotation, pause and a lost context.
- [ ] 4. The Android app (the design above): its screens on `proto/` and `core/`, pairing by QR code, link and
  typed code, approvals; its headless build with scripts on Windows.

**Done when:** a real phone pairs with a server, follows a thread, sends a message and answers an
approval, and an approval answered on another device while the phone was away shows as answered.

### 2.3 Open

The owner's to decide before M10 starts (each marked **Open** above):

1. While the app is away: connected only while it is open, or also in the background with a
   notification that says so.
2. The host: SDL3 for Android beside the desktop's SDL2, SDL2 for Android too, or both on SDL3.
3. The APK: Gradle, or the repository's own tool calling Android's build tools.
4. QR codes: ZXing over CameraX, or Google's code scanner.
