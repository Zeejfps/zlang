# Friction: NPCs walk and idle visibly (topic `anim_view`)

### 1. No way for a test to switch the view's behaviour or read its measures
- **Area:** plan
- **What happened:** the brief's controls (IK off, look-at off, rig off) and measures (ankle gaps, head angle, foot positions) live in the view, but the view has no Io, no Proc (no environment variables) and no option or script command reaches it; `script.ctx` and `options.ctx` aren't this topic's files.
- **Fix or workaround:** the probe: `view::ask_skin_probe` before a shot's `build_frame` and `view::print_skin_probe` after it (two calls in each of `app/run.ctx`'s `take_shot` and `take_shot_now`) print an `anim_view:` line per skinned actor. The IK-off and look-off controls are the same pose evaluated again without them in the same frame; rig off is a content copy whose trader mesh record lacks `rig` (anim_game.sh's content-copy pattern).
- **Suggested real fix:** a `view` script command family (like `anim`) dispatched to a view-side function that holds switches in `Assets`; shells pass it the Gfx.

### 2. A silhouette metric needs the background removed, and image_diff has no binary mask
- **Area:** toolchain
- **What happened:** "pixels differing a quarter stride later inside its screen box" counts the moving background inside a box that follows the walker; the `instances` debug view colours instances by their index in the frame, which changes between frames (the stream's instances), so it isn't a stable mask either.
- **Fix or workaround:** the frame less a plate (the same camera after the caravan has gone, `image_diff --diff`), cropped at the probe's projected feet, compared with `--threshold 128`. A settled `shot` first, so the frames and the plate see the same resident texture detail (unsettled frames right after a teleport stream in mips: the whole ground differed from a later plate). Rigid control 3.7 to 4.3 % (the diff image's colours inside the figure vary with what is behind it), skinned 17.7 to 20.7 %.
- **Suggested real fix:** `image_diff --mask-from A.png PLATE.png T` writing a 0/255 mask, and a stable per-entity id debug view (Instance.id hashed, not the row index).

### 3. A far walker can't be checked in pixels
- **Area:** plan
- **What happened:** the brief asks for the silhouette metric "at a zoomed camera"; the game's FOV is fixed (63 degrees) and has no zoom. At 148 m a person is 10 px tall at 1080, 20 px at 2160; three vantage points were occluded by the near hills, trees or the road's crest hid the legs.
- **Fix or workaround:** the probe's measure instead: the far walker's ankle spacing over a quarter stride (0.40 m) against idle Data-level people's (0.000 m). The shots `far/far_*.png` show him.
- **Suggested real fix:** a `zoom DEGREES` script command (Frame.camera.fov_y) for tests and a photo mode.

### 4. Every rigged actor of the world is skinned when within the cap
- **Area:** plan
- **What happened:** the cap is a count (the 64 nearest); the slice has 20 rigged actors, so people a kilometre away are posed and skinned each frame and hold a BLAS each (0.58 MB). Measured cost is small (130 us of CPU, skin 0.02 to 0.03 ms, skin_blas 0.15 to 0.25 ms on the GPU at Redbrook).
- **Fix or workaround:** none needed at this population.
- **Plan change proposed:** a distance limit beside the count (no skeleton beyond the far clip of a person, about 300 m: 4 px tall), when populations grow. Why: CPU and BLAS memory then scale with what can be seen, not with the world.
