# Friction: the gameplay pose in the game (topic anim_game)

## 1. A Coarse pose stepped "every N ticks with dt = N" lost ticks at a level change
- **Area:** plan
- **What happened:** stepping Coarse with dt = COARSE_PERIOD at its due ticks lost the ticks between its last step and a promotion to Full (2 ticks: the walker's phase sat 0.039 cycles behind its ground for good), and would count ticks twice on a demotion.
- **Fix or workaround:** the Anim row carries `tick` (the tick its pose is at), as Route does; a step covers `now - tick`; more than 8 behind restarts from data (no catch-up).
- **Suggested real fix:** PLAN's level table should say a reduced-rate state carries its own tick ("state + phase, one clip, low rate" reads as a rate, not as a state as of a tick).

## 2. The shell builds the World with `build_world`, which has no file system
- **Area:** plan
- **What happened:** rigs are files; `load_world` (tests, trials) could load them, but the game's shell (app/run.ctx) calls `build_world` over records it read itself, so the rigs never loaded in the game.
- **Fix or workaround:** `game::start_animation{ &fs, &w, content_dir, recs }` after build_world in app/run.ctx (one call; run.ctx isn't in this brief's list) and inside load_world.
- **Suggested real fix:** one way to build a World from content, taking `fs`.

## 3. `ctxc test` ran out of memory naming a missing library
- **Area:** toolchain
- **What happened:** engine/gltf needs engine/png; game_logic's build lacked it, and `ctxc test` (not `check`) died in the lexer (`try! failed: out_of_memory`) while searching the whole tree, `engine/slice/out` included, for the namespace to suggest.
- **Fix or workaround:** `ctxc check` on the trial gave the real message (add `../../../png`).
- **Suggested real fix:** the "add its directory" search should skip build output and stop at a byte budget.

## 4. Heredoc edits broke again (FRICTION 18)
- **Area:** toolchain
- **What happened:** a Python edit in a quoted heredoc failed in Git Bash ("unexpected EOF while looking for matching `''") and another turned `\n` in a ctxlang string into a newline.
- **Fix or workaround:** edit scripts written to files with the Write tool; the Edit tool for ctxlang strings.
- **Suggested real fix:** none new: FRICTION 18.

## 5. Stand-in meshes for people fail the asset checks
- **Area:** assets
- **What happened:** the rig is a mesh record's field, so villagers, the trader and the guard need their own mesh records; drawn with mara.glb until the view draws rigs, each failed asset_check (no asset record, prop budget, Mara's known defects, no collision record naming it).
- **Fix or workaround:** asset records `asset_villager_stand_in` etc. in engine/trials/asset_check/assets.rec: class character, Mara's known defects, a `collision` exception (col_walker names mesh_mara, the same model).
- **Suggested real fix:** when the view draws the rigs, the stand-ins' `model` goes and the records point at the skinned meshes' own asset records.

## 6. ctxlang has no `@abs` and no error value type to pass around
- **Area:** ctxlang
- **What happened:** `@abs` is not a builtin; a helper mapping engine/anim's errors to the game's `bad_rig` couldn't take "an error" as a parameter (no `anyerror`), so each call site repeats the `is` tests.
- **Fix or workaround:** `x <= t and x >= -t`; the mapping inline at its three sites.
- **Suggested real fix:** `@abs`; an error-set parameter type for adapters.
