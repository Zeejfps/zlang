"""Record the silhouette art pass; reads export receipt, performs no model checks."""
import json
from pathlib import Path
src=Path(__file__).resolve().parent
out=src.parents[1]/'out/assets/arcform_cabin'
receipt=json.loads((out/'studio_export.json').read_text())
rounds=[
 ('Straight sides are gone, but the quoin rhythm repeats and the cap remains level. Shoulder ledges are too abrupt.','Varied individual corner-shell heights, rotations and offsets; raised/lowered cap corners; added sloping shoulder stones.'),
 ('Stack variation is better. The natural-rock lintel still reads as a smooth grey slab, rear returns are straight, and the crown needs more height variation.','Rebuilt the lintel as rough timber; added embedded return stones and three unequal crown stones.'),
 ('Broken edges now read in front and side views; the crown, projecting hearth and shoulder setbacks survive flat-black rendering. Stones remain more angular and the corner bond more emphatic than Peavy, consistent with the faceted cabin.','Retained the geometry. Corrected the silhouette isolation shader so the timber lintel/mantel remain visible and transparent room layers do not create false black artifacts; regenerated every comparison consistently.')
]
for i,(critique,fix) in enumerate(rounds,1):
 (out/f'stages/12_round{i}_critique.md').write_text(f'# Round {i}\n\n{critique}\n\n{fix}\n',encoding='utf-8')
section='''

## 12 — Silhouette

Preserved the current previews, compare_studio.png, source, FBX and GLB in `before_silhouette/` before modelling. Rendered the baseline as black silhouettes first. Peavy 06/07 show a continually broken outline, varied stone heights and a ragged crown; Jasper 10 supplies the heavy opening and full-width hearth. Hand-traced reference silhouettes and orange trace overlays are in `stages/12_ref*` (not automatic segmentation or exact geometric measurements).

Removed the sixteen old square accents. Rebuilt the breast as three masses with two 12 cm depth setbacks and approximately 14 cm side setbacks, dressed with sloped shoulder stones. Added solid, bevelled, noise-deformed corner stones around jambs, breast, flue, exterior stack and returns, alternating long/short pieces and varying their native component transforms. Designed sizes are roughly 10–35 cm and relief roughly 3–10 cm; these are authoring dimensions, not measured fit claims. Five unequal, rotated flagstones make the projecting hearth. The cap has displaced corners, uneven thickness and an unequal crown. A rough `wood_dark` lintel replaces the smooth grey slab; the original timber mantel and firebox contents remain. Edge stones use `stone` with per-piece warm linear colour and the fieldstone detail shader.

| Round | Blunt critique | Fix |
|---|---|---|
'''
for i,(critique,fix) in enumerate(rounds,1):
 section+=f'| [{i}](stages/12_round{i}_ref_compare.png) | {critique} | {fix} |\n'
section+=f'''
Each round has textured fireplace, firebox, chimney, whole-cabin and straight-on fireplace images, plus five flat-black silhouette views (`stages/12_round<N>_*`). Silhouettes isolate the fireplace/stack from the enclosing room using preview shaders; no asset geometry is removed. The firebox back is black too, so its opening is best read in the adjacent textured image. Peavy front/oblique photographs are outline references, not matched orthographic side views. `compare_silhouette.png` contains the six requested before/after rows; `ref_compare.png` places the final renders beside the photos/traces.

Final: **{receipt['tris']:,} / 24,000 triangles**. Native save and FBX export report **one mesh object, `cabin`**. One fresh `arcform run` replay completed with exit 0. Requested `lib.inspect_glb` result: **{receipt['problems']}**. No collision/fit/intersection probes, object.info calls or per-part audits were run; modelling decisions came from renders.

Arcform tools: named face selections and delete_faces on the combined cabin; primitive.cube, bevel, linear subdivision, native sculpt noise, softened edges, component scale/rotate/translate, colour apply/paint, material assignment, UV box projection, and object.combine after each addition. Native noise plus a one-segment bevel makes useful solid corner stones cheaply; individual shell edits avoid the repeated-row look. Material face assignment uses `kind:"faces"`, not `"face"`; the rejected batch rolled back and was rerun with the correct enum. No external asset geometry, colours or UVs were authored.

Rebuild:

~~~powershell
python engine/slice/assets_src/arcform_cabin/assemble_silhouette_replay.py
python engine/slice/assets_src/arcform_cabin/rebuild.py
& 'C:/Program Files/Blender Foundation/Blender 5.2/blender.exe' --background --factory-startup --python-exit-code 1 --python engine/slice/assets_src/arcform_cabin/studio_preview.py -- engine/slice/out/assets/arcform_cabin/cabin.fbx engine/slice/out/assets/arcform_cabin/cabin --export --silhouettes
& engine/slice/assets_src/arcform_cabin/compare_silhouette.ps1
python engine/slice/assets_src/arcform_cabin/report_silhouette.py
~~~

Only the two authorized cabin folders were written. Records, content/models, lib.py, textures and WORKFLOW.md were untouched. No commit.
'''
base=(out/'before_silhouette/NOTES.md').read_text(encoding='utf-8')
(out/'NOTES.md').write_text(base+section,encoding='utf-8')
