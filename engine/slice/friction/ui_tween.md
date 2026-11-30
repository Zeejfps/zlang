# Friction: tweens and transforms in ui/ (UI transition, tweens)

Entry form: **Area** · what happened · workaround · suggested real fix.

## 1. `Capacity` cannot grow a field
- **Area:** ui library (tests' literals).
- **What happened:** the kept tweens want a table of their own size, the natural place being `Capacity.tweens`. But every test package writes `ui::Capacity{ elements = ..., shaped = 16 }` with every field named and no `..`, so a new field, even with a default, is a compile error in each of them (a literal without `..` names every field).
- **Workaround:** the tween table takes `Capacity.states` entries (kept tweens are per-id state, so the same bound reads naturally), and no literal changed.
- **Suggested real fix:** the tests' `Capacity` literals end in `..` (they mean "these, and the defaults"), so a subsystem can add its own room.

## 2. An element grows by its transform
- **Area:** ui library (tree).
- **What happened:** `Box.transform` reaches emit through `tree::Element`, which grows by a `?TransformPixels` (about 30 bytes) for every element, as it grew by `?NinePixels` for the 9-slice; the layout and emit copy elements by value.
- **Workaround:** none needed at the gallery's and the HUD's sizes.
- **Suggested real fix:** the same as the 9-slice's entry 3: a per-frame table of decorations indexed from the element, if element size ever shows in a profile.

## 3. `if let` is not an expression
- **Area:** language.
- **What happened:** turning a `?f32` into a `?[4]f32` (`from` of `animate_f32` into the tween's channels) wanted `let start = if let f = from { [f, 0, 0, 0] } else { null }`, which is not accepted.
- **Workaround:** `let mut start: ?[4]f32 = null` then `if let f = from { start = ... }`.
- **Suggested real fix:** `if let` as an expression like `if`, or a map on optionals (`from ifsome f => [f, 0, 0, 0]`).

## 4. A script cannot see an element that is not a node
- **Area:** ui test scripts.
- **What happened:** the tour wanted `expect "quest banner"` to check the motion page's banner is there mid-flight, but `expect` finds nodes, and a plain identified element (`begin_element` with an id) is a hit region, not a node, unless something calls `describe`.
- **Workaround:** the tour takes its two shots without the check; the tween package checks the same thing on the draw list.
- **Suggested real fix:** `expect` (and `click`) fall back to the last frame's hit region of the id made from the path, so any identified element can be addressed.

## 5. Running the tests from a helper process finds the wrong bash
- **Area:** tools (Windows).
- **What happened:** a Python helper that broke the code once per property and ran `ctxc test` through `subprocess.run(['bash', ...])` got WSL's bash, which cannot see `/g/...`; every run failed to start.
- **Workaround:** the helper names Git Bash by its path (`C:/Program Files/Git/usr/bin/bash.exe`).
- **Suggested real fix:** `ui/AGENTS.md` names the bash to use from a script as well as from the shell, or `kotor/tools/ctxc` has a `.cmd` beside it that a process can start without a shell.

## 6. A multi-line heredoc of Python with triple quotes fails in the agent's shell
- **Area:** tools (the agent's Bash tool).
- **What happened:** one long `python - <<'EOF' ... EOF` script of exact replacements, with `'''` strings holding ctxlang, failed with "unexpected EOF while looking for matching `''" before Python ran, and changed nothing.
- **Workaround:** the same edits through the editor tool one by one.
- **Suggested real fix:** none in the repository; noted so the next agent goes to the editor tool at once for edits that hold quotes.
