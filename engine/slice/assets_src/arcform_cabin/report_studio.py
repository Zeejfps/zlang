"""Write the short stage 11 art notes from the export receipt, no model checks."""
import json,sys
from pathlib import Path
sys.dont_write_bytecode=True
src=Path(__file__).resolve().parent
out=src.parents[1]/'out/assets/arcform_cabin'
receipt=json.loads((out/'studio_export.json').read_text())
old=(out/'before_studio/NOTES.md').read_text(encoding='utf-8')
tri=receipt['tris']
intro=f'''# Outpost cabin - current studio revision

**{tri:,} triangles; one mesh object named `cabin` in the Arcform document and FBX.** The GLB also contains `cabin`, with the shared `stone` material. Section 11 is the current revision; earlier fit reports, part counts and claims below are historical and were not rerun.

[Packed stone | studio, both textured](compare_studio.png) · [References | final renders](ref_compare.png) · [GLB](cabin.glb)

---

'''
section='''

## 11 — Studio approach

Combined the cabin early with `object.combine`, then removed the old packed masonry through a named face set on that combined mesh. Added broad, bevelled masonry masses with linear subdivision and small native noise: two heavy piers, a single lintel, a broad breast, two shoulder setbacks and a tapering stack. Five modelled hearth flags project beyond the recessed piers. Sixteen embedded corner/shoulder/top stones break the outline; the lintel, cap and individual flags use natural `rock`, while the continuous masonry uses `stone`. Kept the timber mantel, logs, ash and fire-dogs. Native vertex colours carry the warm average tone, base wear and soot. New pieces were combined in; all subsequent edits use face sets/components of the single cabin mesh.

The `fieldstone` texture arrived before round 1, so **all four rounds use it**. Texture carries the wall bond, small stones, colour variation and recessed mortar. Geometry carries the opening, lintel, shoulders, hearth projection, taper and silhouette. Preview shaders use **vertex colour × (detail colour / linear mean colour)**: wood/wood_dark = wood_planks on UVs, 2.5 m; stone = fieldstone, world box/triplanar, 1.5 m; rock = rock, world box/triplanar, 4 m. Bark support is UV at 1.2 m. Wood uses the supplied normal map. World-projected materials use their supplied height maps for orientation-correct bump relief rather than treating a tangent normal as world space. This is a Blender preview approximation of the game's normal shading; scale and albedo blending follow the requested contract. Preview textures are attached only after GLB export, so the GLB keeps the engine's shared-material format without embedded images. No texture files or lib.py were changed.

| Round | Blunt critique | Fix made for the next render |
|---|---|---|
| [1](stages/11_round1_ref_compare.png) | Better mass, but square edge knobs, a tiled lintel, a barely projecting hearth and a wood-coloured slit inside the opening. | Recessed pier fronts, gave the lintel/cap/edge stones natural-rock material, widened the stack foot, added a soot-dark inner ceiling. |
| [2](stages/11_round2_ref_compare.png) | Lintel and hearth read properly; edge pieces still look attached, and the firebox floor covers the ash like a tray. | Rounded only the sixteen silhouette shells, lowered/recessed the floor, restored grey ash, warmed the hearth and cap. |
| [3](stages/11_round3_ref_compare.png) | Edge stones are less sharp but still share conspicuously aligned axes. | Rotated and recessed each isolated stone shell on the combined mesh; adjusted ash after soot. |
| [4](stages/11_round4_ref_compare.png) | The broad mass, lintel, hearth and stepped taper read as one structure. Retained this version. | Final export. Remaining simplifications: lintel rather than Cypress's arch, restrained silhouette relief rather than Peavy's fully modelled rubble, and cooler unlit baseline lighting rather than Jasper's lamps. The supplied tile determines small-stone shape and mortar width. |

Each round includes fireplace, firebox, chimney close-up and exterior 3/4 renders, with reference sheets and a short critique in `stages/11_round<N>_*`. The packed-stone comparison was re-rendered from its preserved GLB using the same textured preview shader and cameras. Original PNGs and comparisons were copied to `before_studio/` before modelling.

'''
section+=f'''Final: **{tri:,} / 24,000 triangles**, compared with 21,012 before. **One mesh object `cabin`**, as reported by native save/export. One fresh CLI replay completed. No collision probes, intersection probes, object.info sweeps, per-part audits or byte comparisons were run. The requested GLB-format inspection reports `{receipt['problems']}`. QA decisions came only from rendered images.

'''
section+='''Native tools: object.combine, named selection sets, component scale/rotate/translate, primitive.cube, bevel, subdivide, sculpt noise, softened edges, colour apply/paint, material assignment and box UV projection. No object.create_mesh or external geometry/colour/UV authoring. The full successful command history remains in cabin.jsonl; studio_edits.jsonl is the new portion.

~~~powershell
python engine/slice/assets_src/arcform_cabin/assemble_studio_replay.py
python engine/slice/assets_src/arcform_cabin/rebuild.py
& 'C:/Program Files/Blender Foundation/Blender 5.2/blender.exe' --background --factory-startup --python-exit-code 1 --python engine/slice/assets_src/arcform_cabin/fbx_to_glb.py -- engine/slice/out/assets/arcform_cabin/cabin.fbx engine/slice/out/assets/arcform_cabin/cabin.glb
& 'C:/Program Files/Blender Foundation/Blender 5.2/blender.exe' --background --factory-startup --python-exit-code 1 --python engine/slice/assets_src/arcform_cabin/studio_preview.py -- engine/slice/out/assets/arcform_cabin/before_studio/cabin.glb engine/slice/out/assets/arcform_cabin/before_studio/textured
& engine/slice/assets_src/arcform_cabin/compare_studio.ps1
python engine/slice/assets_src/arcform_cabin/report_studio.py
~~~

Only the two authorized cabin folders were written. Records, content/models, lib.py, textures and WORKFLOW.md were untouched. No commit.
'''
(out/'NOTES.md').write_text(intro+old+section,encoding='utf-8')
print(f'Stage 11 notes: {tri} triangles, one mesh, four visual rounds.')
