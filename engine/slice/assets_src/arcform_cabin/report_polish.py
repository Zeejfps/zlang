"""Stage 08 metadata report. No modelling and no collision/intersection probes."""
import collections, hashlib, json, sys
from pathlib import Path
sys.dont_write_bytecode=True
src=Path(__file__).resolve().parent
out=src.parents[1]/'out/assets/arcform_cabin'
def read(n): return json.loads((out/n).read_text(encoding='utf-8'))
def write(n,v): (out/n).write_text(json.dumps(v,indent=2)+'\n',encoding='utf-8')
v=read('validation.json'); a=read('arcform_audit.json'); r=read('rebuild_verification.json')
assert v['glb']['tris']==16280 and not v['glb']['problems']
assert len(v['fit_checks'])==22 and all(c['ok'] for c in v['fit_checks'])
assert r['byte_identical'] and r['matches_mcp']
assert all(c['ok'] for c in read('polish_envelope_checks.json')['checks'])
opened=[p['name'] for p in a if not p['mesh']['closed_manifold']]
assert len(opened)==288 and all(n.startswith('shingle') for n in opened)
counts=collections.Counter()
def count(c):
    if c.get('command')=='edit.batch':
        for s in c['args']['steps']: count(s)
    elif 'command' in c: counts[c['command']]+=1
for line in (src/'cabin.jsonl').read_text().splitlines():
    if line.strip(): count(json.loads(line))
assert not counts['object.create_mesh']
write('command_counts.json',dict(counts))
groups=read('part_groups.json')
groups.pop('Interior fireplace',None)
groups.pop('Chimney',None)
groups['Roof decks shingles trim']={'parts':297,'triangles':3212}
groups['Chimney and fireplace']={'parts':126,'triangles':3040}
assert sum(g['triangles'] for g in groups.values())==16280
write('part_groups.json',groups)
sha={p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in [src/'cabin.arcform',out/'cabin.fbx',out/'cabin.glb']}
assert all(sha[n]==h for n,h in r['runs'][0]['sha256'].items())
report=dict(triangles=16280,budget=16500,parts=len(a),glb=v['glb'],native_intersection_probes=0,collision_fit_runs=1,fit_checks=v['fit_checks'],closed_parts=len(a)-len(opened),intentional_open_shingle_undersides=len(opened),sha256=sha,byte_identical=True)
write('polish_validation.json',report)
old=(out/'before_polish/NOTES.md').read_text(encoding='utf-8')
intro="""# Outpost cabin — current fieldstone polish

**16,280 / 16,500 triangles**, 565 authoring parts, 1,610,536-byte GLB. All 22 final fit checks pass; two fresh native replays match byte for byte. No intersection probes were run in stage 08.

Review: [before polish | after polish](compare_polish.png), [fireplace](cabin_fireplace.png), [firebox close-up](cabin_firebox.png), [GLB](cabin.glb). **Section 08 below is authoritative for the current revision.** Earlier sections and their metrics record the historical stages; pre-polish artifacts are preserved in [before_polish](before_polish/).

---

"""
section="""

## 08 — Fireplace polish

Replaced the regular rectangular courses with **98 shaped fieldstones**: eight larger chamfered anchor stones, mixed medium stones and eleven small chinking pieces. Native spheres with six sides were flattened, locally deformed, tilted and softened into slightly bulging irregular stones. Larger anchors came from skewed, bevelled cubes. The breast and exterior stack use the same six warm grey-brown linear colours, varying from (.115,.090,.068) to (.214,.140,.085), within the channel range of the shared rock palette. Recessed brown-grey mortar fills the joints.

Replaced the continuous wedge taper with **two stepped stone shoulders** above Z=2.6, narrowing to a straight flue column. The column continues into the existing stack location on the same roof slope. Mantel and hearth geometry, location, footprint and the two previously proposed collision boxes are unchanged. Only the mantel underside colour received soot.

The firebox remains unlit. Its back grades from near-black at the top to dark grey at the base. Lightened the ash bed, added eight loose ash fragments, and coloured log ends and upper edges ash-grey. Iron supports are visible against the charred logs. Native colour painting adds a focused soot streak above the mouth, fading up the breast, and darkens the mantel underside.

**Tools:** native primitives, object transforms, select.where, mesh.translate_components, mesh.bevel, mesh.soften_edges, color.add_set/apply/paint, material.assign and metre-scale object-space uv.project. All geometry, colour and UV authoring stayed in Arcform. Python/JavaScript only sent/logged commands, inspected metadata, converted and rendered.

**Visual QA and revisions.** Reviewed shaded and wire captures of the fireplace, inside roof junction and outside stack, plus a firebox close-up. The first pass buried most jamb stones behind the mortar: moved their faces forward within the existing envelope. Tightened oversized mortar gaps and softened/deformed the smaller stones to avoid a regular hexagonal pattern. Warmer albedo reduced the blue cast under the unchanged preview lighting. Corrected the soot brush's object-space lateral direction so the deposit follows the opening centre; strengthened the back-to-floor fade and seated loose ash fragments on the hearth. Final captures show no unwanted visible breakthrough. Hidden overlaps remain intentional.

| View | Shaded | Wire |
|---|---|---|
| Fireplace | [image](stages/08_polish_fireplace.png) | [wire](stages/08_polish_fireplace_wire.png) |
| Firebox | [image](stages/08_polish_firebox.png) | [wire](stages/08_polish_firebox_wire.png) |
| Roof junction inside | [image](stages/08_polish_junction.png) | [wire](stages/08_polish_junction_wire.png) |
| Stack outside | [image](stages/08_polish_stack.png) | [wire](stages/08_polish_stack_wire.png) |

**No intersection probes were run.** Read native bounds only after changing the stone relief: every affected part remains within **1.166 cm** of the unchanged boxes, below the allowed 3 cm. See [envelope measurements](polish_envelope_checks.json). Existing backing still fills the recessed joints. The original 22 exported-geometry fit probes were run **once at the end**, all passing at the original 2 cm tolerance; intermediate visual conversions used --preview-only and skipped that ray set. [Final results](polish_validation.json).

**Budget:** 16,280 triangles, 220 spare. Removed only the 288 buried shingle underside faces (**576 triangles**), preserving visible stone. The roof decks still close the interior. These shingles are intentionally open meshes; the remaining **277 parts are closed**, with no non-manifold edges. Five existing shared materials, no emission additions, no textures or unsupported GLB extensions. Bounds are unchanged: (-3.430000,-2.960961,-0.00000024) to (3.460000,2.960962,5.010000).

Current groups: floor/step 948; backing 188; roof/shingles/trim 3,212; gables 528; logs 7,590; door/windows 680; exterior details 94; chimney/fireplace **3,040**. Total **16,280**.

**Outputs:** source, full replay, FBX, GLB, five shaded previews and wire overlays updated. [compare_polish.png](compare_polish.png) shows before/after fireplace, new firebox close-up, original interior toward the door and exterior 3/4. The before close-up was rendered from the preserved old GLB using the same camera and lighting; all other before PNGs were copied before changes. The close-up camera is engine (-.55,.55,1.0) toward (-2.45,1.3,.68), 48 mm. Native checkpoint: [08_polish.arcform](stages/08_polish.arcform).

**Rebuild:** successful native operations are in polish_edits.jsonl, appended to the preserved full log by assemble_polish_replay.py. Two fresh CLI processes validated cleanly and matched both each other and the MCP source/FBX. The historical stage-06 isolated capture script initially referenced deleted old stone names in the final source; it now opens the saved stage-06 checkpoint. The complete replay-and-capture command then passed.
"""
section+='\n'+''.join('- '+n+' SHA-256: '+h+'\n' for n,h in sha.items())
section+="""

~~~powershell
python engine/slice/assets_src/arcform_cabin/rebuild.py --captures
& 'C:/Program Files/Blender Foundation/Blender 5.2/blender.exe' --background --factory-startup --python-exit-code 1 --python engine/slice/assets_src/arcform_cabin/fbx_to_glb.py -- engine/slice/out/assets/arcform_cabin/cabin.fbx engine/slice/out/assets/arcform_cabin/cabin.glb
& 'C:/Program Files/Blender Foundation/Blender 5.2/blender.exe' --background --factory-startup --python-exit-code 1 --python engine/slice/assets_src/arcform_cabin/render_wire.py -- engine/slice/out/assets/arcform_cabin/cabin.glb engine/slice/out/assets/arcform_cabin/cabin_wire
& 'C:/Program Files/Blender Foundation/Blender 5.2/blender.exe' --background --factory-startup --python-exit-code 1 --python engine/slice/assets_src/arcform_cabin/render_before_polish.py
& engine/slice/assets_src/arcform_cabin/compare_polish.ps1
python engine/slice/assets_src/arcform_cabin/report_polish.py
~~~

**Arcform findings:** atomic batch rollback recovered cleanly from a bevel wider than the thinnest dimension; sizing bevels from stone depth solved it. Applying an identity transform is rejected rather than treated as a no-op. Low-sided spheres plus geometric vertex selection make inexpensive fieldstones; soft-edge angles must be judged under the final lighting. Exact failed commands/errors are in [polish_authoring_errors.json](polish_authoring_errors.json). No native crashes occurred. The Windows CLI pipe workaround remains necessary.

Only the two authorized folders were written. Records, content/models and WORKFLOW.md were not changed; no commit or asset-wide build was run.
"""
(out/'NOTES.md').write_text(intro+old+section,encoding='utf-8')
print(json.dumps(dict(tris=16280,parts=len(a),fit22='pass',byte_identical=True)))

