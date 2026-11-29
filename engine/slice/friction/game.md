# Friction: game logic (engine/slice/game, engine/world/volume.ctx, content)

Entry form: **Area** · what happened · fix or workaround · suggested real fix.

## 1. GAME.md's record shapes use bare words the grammar can't read
- **Area:** plan.
- **What happened:** GAME.md writes `shape = box|sphere|...` and `body = static|dynamic|kinematic`; engine/data's grammar has no bare identifiers (a value is a number, string, bool, `#id`, `@name`, tuple, list or block).
- **Fix:** strings: `shape = "box"`, `body = "static"`. README documents it.
- **Suggested real fix:** GAME.md writes strings; or the grammar gains bare words as enum values (`Value::word`), which codecs check against a list.

## 2. A character controller isn't a body kind in GAME.md
- **Area:** plan.
- **What happened:** collision `body = static|dynamic|kinematic` leaves the player's capsule without a kind; the sync must know which body is the character.
- **Fix:** `body = "character"` (`game::BodyKind::character`); the player has a Mover row.
- **Suggested real fix:** GAME.md lists `character` with the others.

## 3. Puns need the field's name: locals named `w` everywhere
- **Area:** ctxlang.
- **What happened:** `walk_to{ &w, ... }` for a field `world` is an error (`write world = &w`): 28 errors in main, 79 in the tests on the first check. All fixable by `ctxc check --fix`.
- **Fix:** named every World local `world` (a sed); the calls then pun.
- **Suggested real fix:** none in the language; the habit is "name locals after the fields they feed". Worth a line in quickref's Common mistakes (it has the rule, not the habit).

## 4. `try` of a fn holding a heap pointer is "an error that may hold the address of local `h`"
- **Area:** ctxlang (escape check).
- **What happened:** in a `#test` fn with `let mut h = heap::new{ &mem }`, `try load_test_world{ heap = &h, ... }` is rejected: the inferred error set of `load_world` may point into its arguments (data's errors point into the records arena), and the check can't tell `recs` from `heap`.
- **Fix:** the test fixture returns `game::World` with `try!` (a load failure panics, failing the test). `main` passes `h` down as a `mut` field, as data_demo does, so it never hits this.
- **Suggested real fix:** track `from` per argument for errors as for results (`-> !T from recs`), so an error pointing into `recs` doesn't count against `heap`.

## 5. "Enters a trigger" needs remembered occupancy, which PLAN doesn't name
- **Area:** plan.
- **What happened:** PLAN's Activation says "player enters a Trigger volume", and Saves says no hidden state; together they need the last occupancy as a component. Without it a load inside a trigger re-fires the wake, or a wake fires every tick inside.
- **Fix:** `Occupant { interior, trigger, territory }` on the player: the innermost volume per kind at the last react; entry = `trigger` changes to a volume. Tested (`standing_in_the_trigger_since_before_is_no_entry`).
- **Suggested real fix:** PLAN's Volumes or Activation: "occupancy per property kind is state; enter/leave events are its changes".

## 6. Toast text can't live in a component
- **Area:** plan, data.
- **What happened:** components compare with `==` for saves and must not point into record memory (data README), so "Picked up: Old coin x3" can't be a `[]u8` field.
- **Fix:** `Toast { kind, subject, count, since, until }` refers to a message record or an item definition; `describe_hud` formats the text. One toast slot, ranked (quest messages over item toasts of the same tick).
- **Suggested real fix:** none; PLAN could say "components hold IDs, numbers and enums; text is in records".

## 7. GAME.md leaves dialogue identity and node selection open
- **Area:** plan.
- **What happened:** "Node: speaker line, optional condition, choices" doesn't say how a node is named (for `next`), nor how the greeting is chosen, nor what a node's condition means after a `next`.
- **Fix:** nodes have `name`; `next = "name"` (resolved to an index at load, an unknown name is an error); talking starts at the first `greeting = true` node whose `when` holds; `next` jumps without checking the node's `when`. Talk stores the index.
- **Suggested real fix:** GAME.md states these three rules.

## 8. A follower slower than the player can't "follow at about 3 m"
- **Area:** plan.
- **What happened:** with the sentinel at 4 m/s it fell 10 m behind on the 100 m walk back (walk is 4.5 m/s).
- **Fix:** `follow.speed = 6.0` (between walk and run); hover 2.2 m above the player's feet, so it passes over the player's head in the 3 m corridor and never traps them.
- **Suggested real fix:** GAME.md gives the sentinel's speed and hover height.

## 9. The outpost volume and the player's start touch
- **Area:** plan.
- **What happened:** "box over the pad" (disc radius 18 at (40, 30)) as an 18 m half-extent box reaches y = 12, the player's start row: the game would begin "in" the outpost on its edge.
- **Fix:** half extents 16 m; the start is outside, and the HUD says "The Valley" until the pad.
- **Suggested real fix:** GAME.md gives volume extents in numbers.

## 10. The content directory is shared with the shell's terrain records
- **Area:** plan.
- **What happened:** `load_records` reads every `.rec` under `content/`, `content/terrain` included: one record set, so IDs and names must be unique across agents' files, and the game's tests load whatever terrain records exist.
- **Fix:** ID ranges in README (game `#1`-`#9fff`, terrain `#a000`+); `read_defs` ignores kinds it doesn't know (`terrain`, `scatter`).
- **Suggested real fix:** ID ranges per content directory in DESIGN.md, and a check tool that names collisions before a load does.

## 11. No character set for the HUD's text
- **Area:** plan.
- **What happened:** dialogue wants em dashes and curly quotes; nothing says what the HUD font draws.
- **Fix:** all content text is ASCII (README, Conventions).
- **Suggested real fix:** DESIGN.md's render seam states the HUD text's character set (ASCII, or Latin-1).

## 12. The brief's pedestal vs GAME.md's "lantern on a crate"
- **Area:** plan.
- **What happened:** the brief lists a pedestal among the meshes; GAME.md puts the lantern on a crate.
- **Fix:** the lantern sits on a chamber crate (GAME.md); the pedestal holds the dormant sentinel.
- **Suggested real fix:** none.

## 13. A load reports dropped IDs from memory it gives back
- **Area:** data.
- **What happened:** `load_state` resets its scratch arena on success, which holds `delta.dropped`; the report would point into freed memory.
- **Fix:** `LoadReport` copies the count and the first 8 IDs.
- **Suggested real fix:** none needed; a caller wanting all of them uses `apply_delta_text` with its own arena.
