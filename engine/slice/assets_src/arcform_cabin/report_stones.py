"""Write the art-pass record from the export receipt; no model audits."""
import json
from pathlib import Path
src=Path(__file__).resolve().parent
out=src.parents[1]/'out/assets/arcform_cabin'
receipt=json.loads((out/'studio_export.json').read_text())
rounds=[
 ('Mortar no longer crosses the modelled stones, but subdivision of the old bevelled boxes still looks like padded cubes.','Replaced corner shells with native noise-deformed quad spheres; combined lower pairs into larger anchors and made upper cobbles smaller.'),
 ('Rounded stones read as beads, pale/cool pieces contrast too strongly with the textured mass, and the lower stack bulges into the interior view.','Varied ovals and flatter pieces with inward component scaling; muted the palette, split the two interior-facing throat anchors, restored hearth variation and soot.'),
 ('The bond and colour are more consistent, but the close-up shows overly uniform stone faces.','Added native subdivision/reduction, masked shallow noise and small vertex-colour mineral patches.'),
 ('Surface relief is improved; the side silhouette shows shoulder tips and lower anchors reaching too far.','Recessed the shoulder pieces by 3.5 cm and adjusted anchors by 2 cm against the approved silhouette renders.'),
 ('The major outline, setbacks and ragged crown remain; the individual stones now have rounded faces without texture mortar crossing them. Plain stones remain smoother than the photographic rubble.','Retained this version. The intended simplification is faceted game stone with vertex-colour variation, not photographic grain.')
]
for i,(critique,fix) in enumerate(rounds,1):
 (out/f'stages/13_round{i}_critique.md').write_text(f'# Round {i}\n\n{critique}\n\n{fix}\n',encoding='utf-8')
section='''

## 13 — Stones

Backed up all current previews and compare_silhouette.png, plus the source, FBX, GLB and notes, to `before_stones/` before editing. Kept the broad mass placement, shoulder setbacks, crown height and hearth footprint. Each round compares against references 02/06/07/10 and the approved stage-12 silhouettes; also reread the slab construction in reference 08. Outline decisions were visual only, including the final small shoulder/anchor corrections.

Every separate modelled masonry stone now uses **stone_plain**: corner/jamb/return/shoulder stones, crown stones, cap and hearth flags. Only the mass faces between them keep **stone** and its fieldstone tile. The converter maps both through `lib.material`; stone_plain has white base colour, roughness 0.88 and vertex albedo only, with no detail-colour, normal or height texture nodes.

Native rounded cobbles replace the boxy accents. Lower paired stones became fewer 33–44 cm anchors; mid stones use varied oval/slab proportions, with roughly 20 cm cobbles toward the upper breast and stack. Native component edits extend selected stones inward to retain their outer reach. The five hearth flags remain distinct. Colour comes from the seven `paint_fieldstone` sRGB entries in materials.ctx: (152,144,132), (164,146,118), (130,130,128), (126,108,90), (178,170,156), (144,116,90), (104,98,92), converted with the standard sRGB transfer function before sending constant colour arguments to Arcform. Per-stone native colour edits mute contrast, darken the base, add restrained mineral variation and restore soot near the opening. No lighting was baked into the asset.

| Round | Critique | Fix |
|---|---|---|
'''
for i,(critique,fix) in enumerate(rounds,1):
 section+=f'| [{i}](stages/13_round{i}_ref_compare.png) | {critique} | {fix} |\n'
section+=f'''
All five rounds include textured fireplace straight-on, firebox close-up, chimney 3/4, the new tighter chimney close-up, whole-cabin views and five silhouette cameras. `compare_stones.png` has the six requested before/after rows. The before GLB was re-rendered with the same cameras and lighting; original backed-up PNGs remain intact. Silhouettes isolate masonry and fireplace timber from the room, as in stage 12.

Final: **{receipt['tris']:,} / 24,000 triangles**, **one mesh object `cabin`** in the native save and FBX. One fresh replay returned exit 0. Requested GLB-format inspection: **{receipt['problems']}**. No collision/fit/intersection probes, object.info sweeps or per-part audits were run. No numerical fit or silhouette-distance measurement was made.

Tools: native named selections, delete_faces, quad spheres, component/object transforms, subdivide, reduce, softened edges, masked sculpt noise, colour apply/paint, box UV projection and object.combine. First rounding approach (old cube shells plus subdivision) was dropped after round 1. Arcform sculpt face sets are distinct from named selection sets: `mesh.sculpt_mask` initially returned “`cabin` has no face sets to mask by (Face Sets makes them).” The batch rolled back; `mesh.face_sets_from {{from:"selection"}}` before masking resolved it. All successful edits are in stones_edits.jsonl and the full cabin.jsonl.

~~~powershell
python engine/slice/assets_src/arcform_cabin/assemble_stones_replay.py
python engine/slice/assets_src/arcform_cabin/rebuild.py
& 'C:/Program Files/Blender Foundation/Blender 5.2/blender.exe' --background --factory-startup --python-exit-code 1 --python engine/slice/assets_src/arcform_cabin/studio_preview.py -- engine/slice/out/assets/arcform_cabin/cabin.fbx engine/slice/out/assets/arcform_cabin/cabin --export --silhouettes
& engine/slice/assets_src/arcform_cabin/compare_stones.ps1
python engine/slice/assets_src/arcform_cabin/report_stones.py
~~~

Only the two authorized cabin folders were written. Records, content/models, lib.py and textures were untouched. No commit.
'''
(out/'NOTES.md').write_text((out/'before_stones/NOTES.md').read_text(encoding='utf-8')+section,encoding='utf-8')
