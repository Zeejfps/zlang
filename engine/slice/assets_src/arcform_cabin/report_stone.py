"""Stage 09 metadata and report; reads native bounds, no geometry authoring or probes."""
import collections, hashlib, json, sys
from pathlib import Path
sys.dont_write_bytecode=True
src=Path(__file__).resolve().parent
out=src.parents[1]/'out/assets/arcform_cabin'
def read(n): return json.loads((out/n).read_text(encoding='utf-8'))
def write(n,v): (out/n).write_text(json.dumps(v,indent=2)+'\n',encoding='utf-8')
v=read('validation.json');a=read('arcform_audit.json');r=read('rebuild_verification.json')
assert v['glb']['tris']==21012 and not v['glb']['problems']
assert len(v['fit_checks'])==22 and all(c['ok'] for c in v['fit_checks'])
assert r['byte_identical'] and r['matches_mcp']
checks=[]
for p in a:
    n=p['name']
    if not n.startswith(('s9_jamb','s9_lintel','s9_hearth','s9_breast')): continue
    b=p['world_bounds'];upper=n.startswith('s9_breast')
    lo=[-2.8,1.32,-1.77] if upper else [-2.8,.1,-2.08]
    hi=[-2.2,2.6,-.83] if upper else [-2.1,1.32,-.52]
    over=max(0,*[q for i in (0,2) for q in (lo[i]-b['min'][i],b['max'][i]-hi[i])])
    checks.append(dict(name=n,engine_min=[b['min'][0],-b['max'][2],b['min'][1]],engine_max=[b['max'][0],-b['min'][2],b['max'][1]],horizontal_overhang=over,ok=over<=.03001))
assert all(c['ok'] for c in checks)
envelope=dict(boxes=[dict(size=[.70,1.56,1.22],centre=[-2.45,1.30,.71]),dict(size=[.60,.94,1.28],centre=[-2.50,1.30,1.96])],checks=checks,max_horizontal_overhang=max(c['horizontal_overhang'] for c in checks),all_ok=True,note='Horizontal envelope at each applicable height. Breast continues above the 2.6 m collision cap; hearth starts at 0.1 m. Collision remains a solid gameplay proxy across the non-enterable firebox cavity.')
write('stone_envelope_checks.json',envelope)
opened=[p['name'] for p in a if not p['mesh']['closed_manifold']]
assert len(opened)==288 and all(n.startswith('shingle') for n in opened)
assert not any(p['mesh']['non_manifold_edges'] for p in a)
counts=collections.Counter()
def count(c):
    if c.get('command')=='edit.batch':
        for s in c['args']['steps']: count(s)
    elif 'command' in c: counts[c['command']]+=1
for line in (src/'cabin.jsonl').read_text().splitlines():
    if line.strip(): count(json.loads(line))
assert not counts['object.create_mesh']
write('command_counts.json',dict(counts))
groups=read('before_stone/part_groups.json')
stone=[p for p in a if p['name'].startswith(('s9_','fp_','p8_ash','chimney'))]
groups['Chimney and fireplace']=dict(parts=len(stone),triangles=sum(p['mesh']['triangulated'] for p in stone))
assert sum(g['triangles'] for g in groups.values())==21012
write('part_groups.json',groups)
sha={p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in [src/'cabin.arcform',out/'cabin.fbx',out/'cabin.glb']}
assert all(sha[n]==h for n,h in r['runs'][0]['sha256'].items())
write('stone_validation.json',dict(triangles=21012,budget=24000,parts=len(a),glb=v['glb'],native_intersection_probes=0,collision_fit_runs=1,fit_checks=v['fit_checks'],closed_parts=len(a)-len(opened),intentional_open_shingle_undersides=len(opened),sha256=sha,byte_identical=True))
notes=(out/'NOTES.md').read_text(encoding='utf-8')
start=notes.index('## 09 ')
reference=notes[start:]
if '\n### Tools and iterations' in reference: reference=reference.split('\n### Tools and iterations')[0]
reference=reference.replace('\u00e2\u20ac\u201d','\u2014').replace('\u00e2\u20ac\u201c','\u2013').replace('\u00e2\u20ac\u2122','\u2019')
historical=(out/'before_stone/NOTES.md').read_text(encoding='utf-8')
intro='''# Outpost cabin - stonework rebuilt from references

**21,012 / 24,000 triangles**, 563 authoring meshes. All 22 final fit checks pass. Two fresh native replays are byte-identical and match the MCP-authored source and FBX. Stage 09 ran zero intersection probes.

Review: [before | after](compare_stone.png), [reference | render](ref_compare.png), [fireplace](cabin_fireplace.png), [firebox](cabin_firebox.png), [chimney](cabin_chimney.png), [GLB](cabin.glb). **Section 09 is authoritative for this revision.** Previous claims and metrics below are historical; stage 08 was rejected by the reviewer.

---

'''
section='''
### Tools and iterations

Made eight native stone templates, then duplicated, scaled, rotated and coloured 99 solid pieces: 12 jamb/return stones, four lintels, 18 breast stones, nine shoulder stones, 32 stack corner stones, two through-binders, three hearth slabs, three cap slabs and 16 wedges. The study library is preserved separately in `stages/09_stone_library.arcform`; it is excluded from the final source/export.

First tested three approaches on individual stones and captured them before assembly: (1) a skewed cube with a one-segment bevel, (2) Catmull-Clark subdivision, seeded native sculpt noise and reduction, (3) uniform remeshing followed by reduction. [Shaded tool study](stages/09_stone_tools.png), [wire](stages/09_stone_tools_wire.png), [eight-shape library](stages/09_stone_library.png). Direct subdivision/noise/reduce preserved stronger asymmetric facets than remeshing. Bevel-only shapes were efficient for slabs but too square for the principal masonry. The final revision rounds those angular anchors with native Smooth, restores their measured object bounds, adds restrained noise, reduces to about 80-92 triangles and uses angle-based softened edges. Clay/sculpt commands were inspected; clay strokes were not needed or used. There is no claim that a clay workflow was tested.

Native tools used: primitive.cube, select.where, mesh.translate_components, mesh.scale_components, mesh.bevel, mesh.subdivide, mesh.sculpt_deform (noise/smooth), mesh.uniform_remesh, mesh.reduce, mesh.soften_edges, object.duplicate/parent/rename/transform/pivot tools, color.add_set/apply/paint, material.assign and uv.project. UVs use box/object space, fit:false, scale:1 after the final shape operations. Seeded native deformation supplies repeatable variation; the command log contains all seeds, placements and material/colour operations. No external mesh, colour or UV authoring and no object.create_mesh.

**Iteration 2:** recessed the overly exposed backing, expanded stones toward their neighbours while holding outer edges, and added a continuous bed below the three hearth slabs. Compared to iteration 1, the wall now reads as solid stones packed together. Against Peavy, however, the angular anchors still looked squared off, and small chinks sat too far forward. [Reference comparison](ref_compare_stone_iter2.png).

**Iteration 3 and final refinement:** rounded/deformed 33 angular stones, kept slab/wedge shapes distinct, moved chinks 4.5 cm deeper into joints, and repainted warm grey/tan/brown variation. Soot is native vertex paint around the lintel and up the lower breast; the mantel's existing soot, logs, ash and iron supports remain. A further restrained native Smooth pass removed remaining cuboid corners while keeping facets. Close-up inspection found small return-stone slivers in the firebox: moved the jambs 1.2 cm outward, then corrected one base edge by 3 mm to stay within the collision allowance. The final close-up has no visible slivers. No intersection tests were used. [Iteration 3 comparison](ref_compare_stone_iter3.png), [final reference comparison](ref_compare.png).

**Art critique after fixes:** the structure now has solid corner stones, varied facets, recessed narrow joints, a rough outline, a full-width three-stone hearth and a continuous stepped/tapered breast meeting the stack through the roof. It is intentionally simpler than the photos: fewer, larger stones; no photographic grain, moss, decor or aged microcracks. The fixed upper collision box produces a narrower breast than Cypress/Jasper, and the stepped shoulders occur above the 2.6 m collision height. The unlit interior also renders cooler and darker than the warmly lit Jasper photograph under the unchanged baseline lighting; the native albedo is warm, not blue. This is a compact stylised interpretation, not an exact architectural copy or a claim of reviewer approval. Hidden overlaps are intentional packing. Major stone bodies have real depth; the deeply buried core is support, not a visible facade plane.

| Iteration | Fireplace | Firebox | Roof junction | Stack |
|---|---|---|---|---|
'''
for name in ('iter1','iter2','iter3','final'):
    section+='| '+name+' | '+' | '.join(f'[shaded](stages/09_{name}_{view}.png) / [wire](stages/09_{name}_{view}_wire.png)' for view in ('fireplace','firebox','junction','stack'))+' |\n'
section+='''
### Collision envelope, fit and budget

The two collision boxes are unchanged (engine coordinates, size then centre):

```
box (0.70, 1.56, 1.22) (-2.45, 1.30, 0.71)
box (0.60, 0.94, 1.28) (-2.50, 1.30, 1.96)
```

The lower proxy spans Z=0.1..1.32; upper spans Z=1.32..2.6. The breast continues above that height. The boxes remain solid gameplay proxies, including the non-enterable firebox cavity. Read-only native world bounds of every applicable solid stone verify the horizontal envelope; maximum extension is **%.4f cm**, within 3 cm. [Per-piece bounds](stone_envelope_checks.json). No record or collision file was edited. The clear doorway, centre route and 1.2 m centre radius retain their previous layout.

The original 22 collision fit rays were run **once, after the final model**, at 2 cm tolerance. All intermediate conversions used --preview-only and skipped the rays. There were **zero intersection probes** in this stage.

| Probe | Expected | Measured | OK |
|---|---:|---:|---|
'''%(envelope['max_horizontal_overhang']*100)
for c in v['fit_checks']:
    fmt=lambda x: 'clear' if x is None else f'{x:.6f}'
    section+=f"| {c['name']} | {fmt(c['expected'])} | {fmt(c['measured'])} | yes |\n"
section+='\n| Part group | Triangles |\n|---|---:|\n'+''.join(f"| {n} | {g['triangles']} |\n" for n,g in groups.items())
section+='''
Total **21,012**, leaving **2,988** triangles. 563 mesh parts: 275 closed solids and the existing 288 shingles with buried underside faces removed in stage 08. No new simplification outside the stonework. No non-manifold edges. Shared materials: wood, wood_dark, rock, glass, iron. White base factors, linear vertex-colour albedo, no new emission or textures. Native and converted triangle totals agree; lib.inspect_glb reports no problems. Full report: [stone_validation.json](stone_validation.json).

'''
section+='Engine bounds: '+str(v['bounds_min'])+' to '+str(v['bounds_max'])+'.\n\n'
section+='''
### Arcform findings and exact rebuild

Native noise with explicit seeds and reduction made a useful reusable stone library quickly. Smoothing a bevelled shape once was still too square; the second restrained Smooth pass made the anchors read as stone. Packing and recessing the backing mattered more than noise. Native component selection needs care: select.all_components selects all on its object but does not clear selections on other meshes. An attempted bounds-preserving batch therefore affected earlier stones too; restored the iteration-2 checkpoint, discarded that batch from the successful replay and used select.where replacement for every subsequent object. This was caught before export and is not in the final geometry.

Failed attempts and fixes: select.where without a spatial/other filter is refused; used an explicit encompassing box. mesh.scale_components with space:'world' is refused (`unknown argument space`; its pivot and axes are already world space); removed that argument. doc.save_as/file.export_fbx on existing paths require overwrite:true; added it to every final/checkpoint write in the replay. PowerShell Set-Content UTF8 added a BOM and Arcform run reported `invalid JSON: unexpected character at byte 0`; rewrote JSONL as UTF-8 without BOM. Windows explicit subprocess pipes remain necessary. View captures also show selected component wires even with overlays:false; clear vertex/face selections and switch to object mode for clean shaded captures. Blender prints `Unable to delete file` at shutdown despite successful exit, valid export and saved renders; no asset validation failure accompanied it.

The final two fresh CLI processes match byte for byte and match the authored source/FBX. Rebuild proof: [rebuild_verification.json](rebuild_verification.json). Historical stage captures remain preserved. The before_stone folder was populated before modelling; only its new chimney close-up was rendered later from the preserved old GLB with the same camera and lighting. compare_stone has five before/after rows. ref_compare uses cropped, unretouched supplied photos beside unchanged-lighting renders.

~~~powershell
python engine/slice/assets_src/arcform_cabin/assemble_stone_replay.py
python engine/slice/assets_src/arcform_cabin/rebuild.py
python engine/slice/assets_src/arcform_cabin/run_cli.py engine/slice/assets_src/arcform_cabin/capture_09_final.jsonl
& 'C:/Program Files/Blender Foundation/Blender 5.2/blender.exe' --background --factory-startup --python-exit-code 1 --python engine/slice/assets_src/arcform_cabin/fbx_to_glb.py -- engine/slice/out/assets/arcform_cabin/cabin.fbx engine/slice/out/assets/arcform_cabin/cabin.glb
& 'C:/Program Files/Blender Foundation/Blender 5.2/blender.exe' --background --factory-startup --python-exit-code 1 --python engine/slice/assets_src/arcform_cabin/render_wire.py -- engine/slice/out/assets/arcform_cabin/cabin.glb engine/slice/out/assets/arcform_cabin/cabin_wire
& 'C:/Program Files/Blender Foundation/Blender 5.2/blender.exe' --background --factory-startup --python-exit-code 1 --python engine/slice/assets_src/arcform_cabin/render_before_stone.py
& engine/slice/assets_src/arcform_cabin/compare_stone.ps1
python engine/slice/assets_src/arcform_cabin/report_stone.py
~~~

'''
section+=''.join('- '+n+' SHA-256: '+h+'\n' for n,h in sha.items())
section+='\nOnly the two authorized cabin folders were written. Records, content/models and WORKFLOW.md were not changed; no commit or asset-wide build was run.\n'
(out/'NOTES.md').write_text(intro+historical+'\n\n'+reference+section,encoding='utf-8')
print(json.dumps(dict(triangles=21012,parts=len(a),fit22='pass',byte_identical=True,max_overhang_cm=envelope['max_horizontal_overhang']*100)))
