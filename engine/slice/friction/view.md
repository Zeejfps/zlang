# Friction: view (engine/slice/view, engine/trials/view_demo)

Entry form: **Area** · what happened · fix or workaround · suggested real fix.

## 1. `try` in main with a local heap: "an error that may hold the address of local `h`"
- **Area:** ctxlang (escape check).
- **What happened:** the first stub main did `try game::load_world{ heap = &h, ... }` in `main`; rejected, as game.md #4 describes.
- **Fix:** main reserves the arenas and the heap, then calls `run{ &h, ... } iferr` (the game_logic trial's shape).
- **Suggested real fix:** game.md #4 (per-argument `from` for errors).

## 2. `@trunc` on a `data::Id`
- **Area:** ctxlang.
- **What happened:** hashing an ID for a flicker phase, `@trunc(u32, id *% K >> 40)` is "@trunc converts integers only": `Id` is `distinct u64`.
- **Fix:** `@trunc(u32, (@as(u64, id) *% K) >> 40)`.
- **Suggested real fix:** none; the error could add "a distinct type: `@as(u64, x)` first".

## 3. `utf8::view` gives a `utf8::String`, not `[]u8`
- **Area:** std.
- **What happened:** building a PNG path with `@fmt` into a builder, `utf8::view{ b }` didn't fit `save_screenshot`'s `path: []u8`.
- **Fix:** `try list::take{ list = &b.bytes }` (the game package's idiom).
- **Suggested real fix:** a `utf8::view_bytes` (or quickref naming the idiom for "builder → []u8").

## 4. `Instance.emissive` is per instance, mesh parts' emissive per part
- **Area:** plan (render seam vs content).
- **What happened:** GAME.md's mesh parts each have an `emissive`; the seam has one per instance, and `terrain::build_def_mesh` merges all parts into one mesh.
- **Fix:** the view builds its own meshes from `game::MeshDef`: one lit mesh and one per distinct emissive level (7 glow meshes for the slice).
- **Suggested real fix:** emissive as a vertex attribute (the vertex colour's alpha is unused by the shaders), so one mesh per definition carries it.

## 5. The interior factor is per frame: a tunnel seen from outside is lit like a hallway
- **Area:** plan / render.
- **What happened:** `Frame.interior` fades sky light by the eye's position only. From the mine's mouth, the corridor's walls got the full hemisphere sky ambient (the sun was shadowed by the roof), so the mine read as a lit grey hallway.
- **Fix:** the view bakes a sky-light factor into the vertex colours of static meshes inside an Interior (a second mesh, used while the eye is outside) and tints moving ones by it. Boxes are cut into 1 m cells for the bake.
- **Suggested real fix:** a per-vertex sky-visibility (AO) channel the shader applies to ambient only (vertex alpha is free), filled at load by the same rule or by derived data. PLAN's probe volumes per Interior replace it once GI exists.

## 6. Volumes have no portals: which face is a mine's mouth?
- **Area:** plan.
- **What happened:** the brief asks for the interior factor to blend "across the last ~2.5 m before the mouth", but a `world::Volume` is a box with no opening; the mine's box hugs its walls, so blending over every face dims the light at every wall.
- **Fix:** convention: an Interior opens on its local +X face (the entity frame's forward; the mine kit's mouth).
- **Suggested real fix:** PLAN's Portal as data (a rectangle on a volume face, open/closed), which the view and audio read.

## 7. Interior ambient: sRGB or linear?
- **Area:** plan (content) / render.
- **What happened:** game/README says an Interior's `ambient` is sRGB 0..1; the mine's 0.07 decodes to 0.006 linear, which the tonemap's ACES toe (≈ 0.21·x for small x) turns black even at exposure 10.
- **Fix:** the view takes it as linear light and raises exposure to 3.2 inside; the mouth gets a daylight point light.
- **Suggested real fix:** document light values (ambient, light colours × intensity) as linear in the record docs; or the renderer gains eye adaptation (average luminance → exposure).

## 8. HUD text has a fixed 1.25 line height
- **Area:** render (seam).
- **What happened:** wrapped dialogue lines at the 8x8 font's 2 px gap per scale read cramped.
- **Fix:** `put_lines` draws each line as its own item at 1.5 × the size.
- **Suggested real fix:** a `leading` field (default the current) on `HudItem::text`/`text_shadow`.

## 9. Point lights pass through walls
- **Area:** render.
- **What happened:** the lantern and sentinel lights reach through the chamber's 1 m walls (no light occlusion); the renderer keeps the 8 nearest lights with no visibility test.
- **Fix:** none needed in the slice's shots (radii 6–7 m, walls in rock); noted.
- **Suggested real fix:** PLAN's clustered lights + per-Interior light lists, or a cheap "same Interior as the camera" filter in the seam.

## 10. Content z-fighting and hidden parts found by looking
- **Area:** plan (content).
- **What happened:** the mine kit's floors had their tops exactly on the terrain pad (z-fighting patches all over the chamber floor); the campfire's inner flame cone was entirely inside the outer one; the lantern's handle floated 1 cm above its cap.
- **Fix:** meshes.rec: floors 3 cm proud, the inner flame taller and thinner, the handle lowered (listed in the report).
- **Suggested real fix:** a mesh-record check in the game tests (parts fully inside another part; parts touching nothing; parts coplanar with z = 0 on a static placed on the ground).

## 11. Bash heredocs in the agent's shell collapse `\\`
- **Area:** toolchain.
- **What happened:** a Python edit script fed through a quoted heredoc turned `"\\n"` into a real newline inside a ctxlang string, giving "unterminated literal".
- **Fix:** edits with backslashes go through a script file or the Edit tool.
- **Suggested real fix:** none in the repo; a note for agents.

## 12. The tonemap's bloom bleeds bright-surface colour into dark details
- **Area:** render.
- **What happened:** Mara's eyes rendered bright red (178, 16, 9) whatever their colour, with no lights at all. The bloom adds every neighbour's `c − 1` within 21 px; sunlit skin is over 1 in red (albedo × sun 3 × exposure), so any small dark detail on a bright surface turns red.
- **Fix:** content: the eyes a mid blue-grey (the added red makes them read dark neutral), no brows. Light colours are now linear (that changed nothing here; it was the bloom).
- **Suggested real fix:** bloom from a threshold well above sunlit albedo (or energy-conserving bloom on a downsampled chain), so only emitters and the sun glow.

## 13. Visual parts with no collision on the walkable pad
- **Area:** plan (content).
- **What happened:** dressing the mine (ore cart, flank rocks out to x = 1.3 m in front of the face, rail ties) adds mesh parts that `col_mine_kit` doesn't have: the player could walk through the cart.
- **Fix:** kept clear of the way in (|y| ≥ 2 beside the mouth); ties and rails 4–8 cm high, walked over. Collision records are another agent's and in use.
- **Suggested real fix:** a mesh-vs-collision check that lists parts taller than a step with no collision shape near them.
