# Friction: world_levels (simulation levels and activation)

Entry form: **Area** · what happened · fix or workaround · suggested real fix.

## 1. A shell heredoc turned `\\n` into a newline inside a ctxlang string
- **Area:** toolchain.
- **What happened:** an edit made by a Python script fed through a quoted bash heredoc wrote a real newline where the ctxlang source needed `\n` (`"... from the eye\n"`): `\\n` in the heredoc reached Python as `\n`. ctxc then reported "unterminated literal" in app/script.ctx; another heredoc with an apostrophe failed with "unexpected EOF" (world_streaming.md 1, again).
- **Fix or workaround:** edit specs written by the Write tool and applied by a small replace script (`rp.py`: search, replace, refuse a missing or ambiguous search); `chr(92)` where a backslash must survive.
- **Suggested real fix:** none in the language; a multi-edit tool taking literal text.

## 2. Box3D's sleep state is hidden state: loads and promotions disagreed with the run that went on
- **Area:** Box3D / plan.
- **What happened:** coarse props are put to sleep as soon as they are slow (levels.ctx), and props made from Data start asleep (a stack made body by body must not fall apart). A save doesn't hold "asleep": after a load the slept apple was made awake and slid 3.4 mm (`saveload.script`, limit 1 mm). Making every still prop asleep at every build broke `bark_after_load.script` instead (0.43 m/s off): the first build's authored props had always started awake and settled.
- **Fix or workaround:** "asleep" became data: a coarse sleep zeroes the prop's Motion as well; a body made from data (a promotion, or a load's rebuild, not the first build) with zero Motion starts asleep (app/sync.ctx, sleep_if_still). Both scripts pass again.
- **Suggested real fix / Plan change proposed:** PLAN.md, Physics and data, could say "a body at rest is asleep, and rest is data: zero velocity in the Motion row; a body made from data with zero velocity starts asleep". Reason: otherwise every load wakes the world and every promotion of a stack collapses it.

## 3. Box3D's height field triangles aren't the terrain's bilinear surface
- **Area:** Box3D / plan.
- **What happened:** promoted walkers snapped to `terrain::sample_ground` (bilinear) stood up to 9 mm off the collision surface on the crossroads' slope (the ray check, limit 2 cm). Box3D splits each sample square into two triangles; which diagonal, in our axes after phys's Y-up swap, isn't documented.
- **Fix or workaround:** app/sync.ctx `sample_collision_ground` interpolates the held field's two triangles along the (i, j)-(i + 1, j + 1) diagonal, found by measuring (the other diagonal gave 33 mm, this one 0.0 mm). Walkers at Full and Coarse follow it too.
- **Suggested real fix:** engine/world could own "the collision surface's height" beside the bilinear sampler, with phys's height field build as its other user, so the two can't drift.

## 4. Components hold no lists: routes are records
- **Area:** plan.
- **What happened:** a Route's way points are a list; components hold numbers, IDs and enums only (engine/data/README.md).
- **Fix or workaround:** a `route` record holds the points; the Route component names it and holds the leg, the distance along it, the speed and its tick. Routes planned at run time (the navigation stage's) are excluded here: nothing plans at run time in this stage. They need a table of way-point rows (`Waypoint { route, index, pos }`) or derived route records.
- **Suggested real fix:** none needed now; the living-world stage decides between the two.

## 5. phys had no way to put a body to sleep
- **Area:** plan (seams).
- **What happened:** the coarse prop (asleep unless touched) needs `b3Body_SetAwake(false)`; only the sync may talk to phys, and phys had `wake_body` only.
- **Fix or workaround:** `phys::sleep_body` added to engine/phys/phys.ctx (5 lines), outside this brief's files: reported.
- **Suggested real fix:** none.

## 6. A pin can't hold a body outside the physics ring
- **Area:** plan.
- **What happened:** PLAN.md, Pins: "a running scripted sequence stays Full until it ends". A body exists only where collision is resident (the 3 x 3-cell ring around the physics origin); a talk whose player is teleported 300 m away would ask for a Full body with no ground under it.
- **Fix or workaround:** the ring rule clips any level above data_high outside the ring to data_high (game/levels.ctx, pick_actor_level); the pins test carries the talking player 120 m, inside the ring.
- **Plan change proposed:** PLAN.md, Simulation levels, Pins: "a pin holds within the physics ring; outside it the floor is Data high". Reason: PLAN's own Physics and data rule (a body only where collision is resident) wins.

## 7. "Waits" and "longest tick" don't time the levels: a segment's sums were needed
- **Area:** plan (tests).
- **What happened:** the stream's per-tick numbers say nothing about where a tick's time goes among levels, actors, physics and reactions.
- **Fix or workaround:** run_tick times each part; `levels mark` .. `levels` prints the means since the mark (app/script.ctx, LevelStats in sync.ctx).
- **Suggested real fix:** none.

## 8. Other agents' files broke the build mid-work
- **Area:** toolchain (shared checkout).
- **What happened:** engine/slice/view/builder.ctx (the view-streaming agent's, in progress) failed `ctxc check` while this work needed a build; run.sh then ran the previous exe.
- **Fix or workaround:** waited and rebuilt (COMMON.md).
- **Suggested real fix:** per-agent worktrees for the shared game as well as per-agent exes.
