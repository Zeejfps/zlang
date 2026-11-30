# Friction: polish and playability (stage 6, topic `polish`)

## 1. No time-of-day condition for dialogue
- **Area:** plan
- **What happened:** the brief asks for greetings that vary by the hour "through the existing condition functions if one exists"; `game::Cond` (defs.ctx) tests quest stage and held items only.
- **Fix or workaround:** one greeting per person; the outpost's two and the guard vary by the lantern quest's stage instead (content/dialogue/people.rec).
- **Suggested real fix:** `hour_min`/`hour_below` on `Cond`, read from `Clock.tick` (deterministic: game time is data).

## 2. Dialogue lives on the definition, not the placement
- **Area:** plan
- **What happened:** every Redbrook resident and the outpost's two shared `npc_villager`, so one dialogue for all; a placement can't name its own.
- **Fix or workaround:** one `npc` definition per named person (living.rec #3108..#310d), each with its title ("Baker Nell") and dialogue; `npc_villager` keeps a generic one.
- **Suggested real fix:** none needed for the slice; a placement-level `dialogue` override would save a definition per person in a bigger world.

## 3. `frames` segments had no median or over-1.5x count
- **Area:** plan
- **What happened:** the run's frame-time line (median, worst, frames over 1.5x) existed only for the whole run (run.ctx); a script's `frames` segment printed mean and max only, so per-segment limits could not be stated.
- **Fix or workaround:** app/frames.ctx: each segment keeps its raw frame times and prints `frames NAME: frame time median .. worst .. over 1.5x ..; trace frames A..B` (the frame trace's numbering, so a spike maps to its trace row).
- **Suggested real fix:** done (app/frames.ctx, run.ctx's `report_segment` call takes the heap).

## 4. `goto` a fast walker ends metres away
- **Area:** toolchain (script)
- **What happened:** `goto courier 1.0` (the courier runs at 4 m/s) finished with the courier 3 to 5 m off, out of interact range; walking, the player can't catch it, running it decelerates after the goto ends.
- **Fix or workaround:** polish.sh slows route walkers with `pace NAME 0.3` before talking to them, runs (`hold shift`) the goto and presses E on the next tick.
- **Suggested real fix:** a `goto` that stops within DIST of a moving target and holds it (match its velocity) until the next command.

## 5. A Data-level actor isn't interactable until promoted
- **Area:** plan
- **What happened:** `near ranger 1.6` then E at once: no talk; the ranger is promoted a few ticks later and keeps walking.
- **Fix or workaround:** `near NAME 3`, `step 30`, then the goto.
- **Suggested real fix:** none: it is the levels' rule (interaction reads Transforms).

## 6. Talking doesn't stop a walker
- **Area:** plan
- **What happened:** on the tour Oswin keeps walking while he sells the apple (he passes the waystone mid-talk); a player sees the trader walk off.
- **Fix or workaround:** left: living.sh's interception line requires the caravan to arrive on the same tick as undisturbed after the talk.
- **Suggested real fix:** **Plan change proposed:** a talk pauses the speaker's route and the timetable absorbs the pause (the arrival check then allows the talk's length). Why: people who walk away mid-sentence read as a bug.

## 7. Headless `shot_now` draws streamed models not yet resident
- **Area:** plan
- **What happened:** the tour's headless `shot_now` at Redbrook shows its people and no buildings, stall or well: a headless run draws only at its shots, so the view's model streaming starts at the shot (one frame, unsettled).
- **Fix or workaround:** the windowed run's shots are the ones to look at; `shot` (settled) waits.
- **Suggested real fix:** for the view's owners: headless `shot_now` could wait for model residency (not GI or TAA) so it shows what a player would.

## 8. Mara's first line says "tonight" at 06:00
- **Area:** assets (text)
- **What happened:** the tour starts at 06:00 and Mara says "Road's quiet tonight"; the brief keeps her dialogue as it is.
- **Fix or workaround:** left.
- **Suggested real fix:** "Road's quiet this morning", or a time-of-day condition (1).

## 9. Windowed tour spikes outside every measured part of the frame
- **Area:** plan
- **What happened:** the tour at 1280x720 (median 6.5 to 6.7 ms, 144 Hz): road_out worst 13.47 ms (2.04x), road_back 22.72 ms, mine 23.00 ms; at those frames ticks 0.08 to 0.15 ms, build 0.26 to 0.36 ms, draw_frame 0.6 to 3.9 ms, GPU about 1 ms: 15 to 18 ms are outside ticks, build and draw (the loop's top: events, pacing). Other agents' GPU runs (view2, gi_det2) ran at the same time.
- **Fix or workaround:** the frame trace now has `build_ms draw_ms` columns (app/frames.ctx) so a spike names its part; polish.sh prints it.
- **Suggested real fix:** for `hitch`: time the loop's top (SDL events, pace_delta) in the trace too; rerun on a quiet machine.

## 10. The game segfaults silently about one run in four
- **Area:** plan
- **What happened:** headless runs (the art scene with validation, anim_view's bench, the crossroads bench) died with SIGSEGV and an empty log (stdout buffered); the same command passed on rerun. Seen with an exe built before this topic's bench change too, so not it.
- **Fix or workaround:** reran; the bench loop retries.
- **Suggested real fix:** flush stdout per line (or a crash handler printing the last event); find it under gdb (msys2 has no gdb installed here).

## 11. A dead exe kept its file locked
- **Area:** toolchain
- **What happened:** after art.sh's "off" run died on a shader that another agent's shader build had removed (`shader_unreadable vis/gi_probe_select.comp.spv`), its process stayed with HasExited true and the linker couldn't replace engine/slice/out/polish/slice.exe (FRICTION 237).
- **Fix or workaround:** renamed it to slice_stale_1.exe and rebuilt.
- **Suggested real fix:** per-agent SPIR-V directories, as per-agent exes.
