# Friction: animation runtime, part 1 (topic `anim`)

Entry form (DESIGN.md): **Area**, **What happened**, **Fix or workaround**, **Suggested real fix**.

## 1. A Bash heredoc holding a whole Python edit script failed to parse
- **Area:** toolchain
- **What happened:** a `python - <<'EOF'` heredoc followed by a second `cat <<'EOF'` heredoc in one Bash call failed with "unexpected EOF while looking for matching `'`"; nothing ran, and the edit had to be redone (FRICTION.md's item 18, again).
- **Fix or workaround:** edit scripts written with the Write tool into the scratchpad and run as files; ctxlang sources written whole with Write.
- **Suggested real fix:** none in the engine; agents should not pass multi-line programs through Bash heredocs.

## 2. RIG.md's joint axes don't hold in engine axes
- **Area:** assets, plan
- **What happened:** RIG.md says that after the C·M·C⁻¹ conversion "each joint's local +Y points along its bone, local +Z to the front". Measured on humanoid.glb: in engine axes local +Z runs along the bone on 20 of 21 joints with a child, +Y on none (glTF's local +Y turns into engine +Z under the conversion; RIG.md's statement holds in Blender's bone frame). A look-at aimed with local +Z turned the head along the neck.
- **Fix or workaround:** engine/anim derives the knee bend axis and the head's forward from the rest pose (the figure faces +X) and names no local axis (`anim::find_body`). `anim_demo` prints the measured convention every run (`INFO loader_axes`).
- **Suggested real fix:** RIG.md's Joint axes line should say "in Blender's bone frame (glTF's joint frame); in engine axes after C·M·C⁻¹ the bone runs along local +Z", or the runtime contract should be "axes come from the rest pose".

## 3. A `try` in a test can't return an error whose payload may point at a local
- **Area:** ctxlang
- **What happened:** `try anim::make_clip(...)` in a #test fn whose tracks are local arrays: "`try` would return an error that may hold the address of local `times`" (the error set includes `unknown_bone{ name }`, which points into the tracks). Same for `bind_graph` with local descriptions.
- **Fix or workaround:** `try!` in the tests.
- **Suggested real fix:** none needed in the language (the check is right); quickref's Errors section could say that a payload that borrows from an argument makes `try` impossible from a frame owning that argument.

## 4. Literal `\n` in edits through `python -c` and `sed` became newlines
- **Area:** toolchain
- **What happened:** three edits that inserted `"...\n"` ctxlang strings through `python -c "..."` or `sed 's/.../...\n.../'` wrote a real newline into the string: "unterminated literal" each time.
- **Fix or workaround:** string edits through the Edit tool or a Python script file.
- **Suggested real fix:** none in the engine (FRICTION.md item 18 again).

## 5. Plan change proposed: the visual pose needs the inertialization offsets of every bone in the gameplay state
- **Area:** plan
- **What happened:** PLAN's gameplay pose is "~15–20 bones", and the visual pose is "never writes data". Inertialized transitions need the offset at the switch for every bone the visual pose draws, and the visual pose can't keep it (it writes nothing), so the gameplay state stores offsets for all bones (32 slots: PoseState is 804 bytes).
- **Fix or workaround:** `step_gameplay_pose` samples every bone at a switch (only then) and stores the offsets; evaluating the gameplay pose still samples 22 bones a tick.
- **Suggested real fix:** **Plan change proposed:** PLAN's Animation should say "the animation state (graph state, phase, inertialization offsets for the full skeleton) is the component; the gameplay pose's bone count limits evaluation, not the state". Why: the alternative (re-evaluating the old state at each frame) is the cross-fade inertialization exists to avoid.
