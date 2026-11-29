"""Document the render-led bridge pass; does not inspect geometry."""
import json
from pathlib import Path

src = Path(__file__).resolve().parent
out = src.parents[1] / 'out/assets/arcform_cabin'
receipt = json.loads((out / 'studio_export.json').read_text())
rounds = [
    ('The broad polygon mortar discs look like collars, and the new face stones are almost black. This is worse than recessed mortar.', 'Tighten the discs and repaint the transition stones after combining, using masks and points in cabin object space.'),
    ('The corrected colours help, but dark angular slivers and button outlines are still visible around the stones.', 'Sink and shrink the collars; round the shallow transition stones further.'),
    ('Recessing the discs does not solve their false outlines. The beds still look like separate accessories.', 'Drop every disc. Subdivide the mass faces and paint mortar contacts directly on them; retain dark rolled stone edges.'),
    ('The collar artifacts are gone and shallow stones bridge the faces, but modelled stones still have softer contrast than adjacent textured stones.', 'Increase lower-edge falloff and add a restrained upper-left lift with native vertex-colour edits.'),
    ('The outline remains stable, but too many modelled stones read grey against the tan textured masonry.', 'Glaze selected stone cores with the fieldstone tan, rust and brown palette, preserving dark contacts.'),
    ('The face-to-edge transition is less abrupt and tones are closer. Close views still reveal smoother modelled stones and a more regular underlying column than Peavy 06; they are not indistinguishable from the texture.', 'Retain the approved silhouette and this result. Do not claim photographic matching or reviewer approval.'),
]
rows = []
for number, (critique, fix) in enumerate(rounds, 1):
    stem = f'14_round{number}'
    (out / 'stages' / f'{stem}_critique.md').write_text(
        f'# Round {number}\n\n{critique}\n\n{fix}\n\n'
        f'[Four views beside Peavy 06]({stem}_ref_compare.png) · '
        f'[Approved/current silhouettes]({stem}_outline_compare.png)\n', encoding='utf-8')
    rows.append(f'| [{number}](stages/{stem}_ref_compare.png) | {critique} | {fix} |')

section = '''

## 14 — Bridge

Preserved the current previews, compare_stones.png, native source, replay, FBX, GLB and notes in `before_bridge/` before editing. Six render-led rounds use identical cameras and lighting, with all four requested textured views beside Peavy 06. Each round includes the five silhouette cameras and a separate blunt critique. Final before/after: [compare_bridge.png](compare_bridge.png); reference comparison: [ref_compare.png](ref_compare.png).

The final mortar treatment is painted contact recesses on the textured mass plus dark rolled edges on the modelled stones. The separate polygon mortar-bed experiment was removed completely: it made visible collars and slivers. Native linear subdivision provides colour resolution on the mass without moving its surface. Mortar constants are linear RGB (0.068478, 0.054480, 0.042311) through (0.031896, 0.025187, 0.019382), converted from the requested sRGB endpoints. Existing modelled stones retain stone_plain; the mass retains stone and its fieldstone tile.

Added 30 shallow stone_plain transition stones, distributed across the four stack faces and fireplace front/returns. Native quad spheres, subdivision, component transforms and reduction make them rounded and half-sunk, nominally about 2 cm proud. New pieces were combined into cabin. Native colour apply/paint uses individual shell masks: warmer varied cores, dark edge falloff, mottling, base/soot darkening and a restrained upper-left lift. That last directional colour treatment is explicitly requested in this brief and supersedes the older no-baked-lighting description. No external program authored asset vertices, faces, colours or UVs.

| Round | Blunt critique | Fix / decision |
|---|---|---|
''' + '\n'.join(rows) + f'''

The silhouette sheets visually preserve the approved stepped shoulders, ragged crown and overall lumpiness. No numerical distance claim is made. Hearth, lintel, timber mantel and firebox contents retain their geometry; masonry tone adjustments include the hearth and cap. Plain stone still lacks the texture's fine grain in the closest view; this is a remaining visual limitation, not a claim of an exact match.

Final export: **{receipt['tris']:,} / 26,000 triangles**, **one mesh object `cabin`** in the native save and FBX. Seven shared materials: wood, wood_dark, rock, glass, iron, stone, stone_plain. One fresh Arcform CLI replay completed with exit 0 using explicit subprocess pipes. Requested `lib.inspect_glb` result: **{receipt['problems']}**. Texture previews retain the game detail/mean-colour modulation; stone_plain has no detail map.

No collision/fit/intersection probes, object.info sweeps or per-part audits were run. Selection operations only drove edits. The only format inspection was the requested GLB export inspection. Native tools used: select.where/shell and named face sets, colour apply/paint, quad sphere/disc primitives, subdivision, reduction, component transforms, face deletion, softened normals, material assignment and object.combine. All successful edits, including the discarded mortar-bed experiment, are replayable in bridge_edits.jsonl and the full cabin.jsonl. One practical finding: brush positions must be in the combined mesh's object space; pre-combine world-space dabs did not colour the new stones as intended, corrected in round 2.

### Fireplace collision boxes (authoring-envelope proposal)

These two conservative boxes cover the authored hearth, firebox and breast envelope up to z = 2.6, including the irregular stone allowance. They are inferred from existing primitive dimensions/placements, **not measured or probed against final vertices**. They are solid gameplay proxies, so the firebox recess is filled. The existing floor covers below z = 0.1. No record was edited.

```text
{{ shape = "box", size = (0.92, 1.90, 1.85), at = (-2.46, 1.30, 1.025) }},
{{ shape = "box", size = (0.78, 1.50, 0.65), at = (-2.53, 1.30, 2.275) }},
```

Engine axes, metres. Lower bounds: x [-2.92, -2.00], y [0.35, 2.25], z [0.10, 1.95]. Upper bounds: x [-2.92, -2.14], y [0.55, 2.05], z [1.95, 2.60]. These conservative proposals do not assert the older 3 cm collision tightness requirement.

```powershell
python engine/slice/assets_src/arcform_cabin/assemble_bridge_replay.py
python engine/slice/assets_src/arcform_cabin/rebuild.py
& 'C:/Program Files/Blender Foundation/Blender 5.2/blender.exe' --background --factory-startup --python-exit-code 1 --python engine/slice/assets_src/arcform_cabin/studio_preview.py -- engine/slice/out/assets/arcform_cabin/cabin.fbx engine/slice/out/assets/arcform_cabin/cabin --export --silhouettes
& engine/slice/assets_src/arcform_cabin/compare_bridge.ps1
python engine/slice/assets_src/arcform_cabin/report_bridge.py
```

Only the two authorized cabin folders were written. Records, content/models, lib.py, textures and WORKFLOW.md were untouched. No commit.
'''
(out / 'NOTES.md').write_text((out / 'before_bridge/NOTES.md').read_text(encoding='utf-8') + section, encoding='utf-8')
