"""Aggregate existing native QA and export metadata; never modify model geometry."""
import collections, hashlib, json, sys
from pathlib import Path
sys.dont_write_bytecode=True
HERE=Path(__file__).resolve().parent
OUT=HERE.parents[1]/'out/assets/arcform_cabin'
def read(n): return json.loads((OUT/n).read_text(encoding='utf-8'))
def save(n,d): (OUT/n).write_text(json.dumps(d,indent=2)+'\n',encoding='utf-8')
v=read('validation.json')
audit=read('arcform_audit.json')
fit=read('fireplace_collision_fit.json')
probes=read('fireplace_intersection_probes.json')
r=read('rebuild_verification.json')
fp=[p for p in audit if p['name'].startswith('fp_')]
assert len(fp)==38 and len(audit)==491
assert all(p['mesh']['closed_manifold'] for p in audit)
assert all(p['mesh'][k]==0 for p in audit for k in ['boundary_edges','non_manifold_edges','loose_edges','loose_verts','inconsistent_winding_edges'])
assert len(v['fit_checks'])==22 and all(c['ok'] for c in v['fit_checks'])
assert all(p['ok'] for p in fit['probes'])
assert r['byte_identical'] and r['matches_mcp']
assert v['glb']['tris']==15764 and not v['glb']['problems']
assert all(not p['name'].startswith('QA_') for p in audit)
groups=read('part_groups.json')
groups['Interior fireplace']={'parts':len(fp),'triangles':sum(p['mesh']['triangulated'] for p in fp)}
assert sum(g['triangles'] for g in groups.values())==15764
save('part_groups.json',groups)
counts=collections.Counter()
def count(c):
    if c.get('command')=='edit.batch':
        for s in c['args']['steps']: count(s)
    elif 'command' in c: counts[c['command']]+=1
for l in (HERE/'cabin.jsonl').read_text().splitlines():
    if l.strip(): count(json.loads(l))
assert 'object.create_mesh' not in counts
save('command_counts.json',dict(counts))
summary={}
for p in probes:
    s=summary.setdefault(p['label'],dict(tests=0,positive=0,empty=0))
    s['tests']+=1
    if p['intersection']: s['positive']+=1
    else:
        assert p['result']['error']['message']=='The result would be empty',p
        s['empty']+=1
# Inspect native bounds only. No vertex positions or geometry are constructed.
coverage=[]
boxes=[([-2.8,.52,.1],[-2.1,2.08,1.32]),([-2.8,.83,1.32],[-2.2,1.77,2.6])]
for p in fp:
    b=p['world_bounds']
    lo=[b['min'][0],-b['max'][2],b['min'][1]]
    hi=[b['max'][0],-b['min'][2],b['max'][1]]
    for i,(bl,bh) in enumerate(boxes):
        if min(hi[2],bh[2])-max(lo[2],bl[2])<=1e-6: continue
        ok=all(lo[j]>=bl[j]-2e-6 and hi[j]<=bh[j]+2e-6 for j in [0,1])
        coverage.append(dict(part=p['name'],box=i+1,bounds_engine=[lo,hi],ok=ok))
assert all(c['ok'] for c in coverage),[c for c in coverage if not c['ok']]
fit['coverage_from_native_bounds']=coverage
fit['note']='Bounds split at z=1.32 and capped at z=2.6 prove coverage. Native section probes measure surface offsets. The lower box intentionally closes the non-enterable firebox cavity.'
save('fireplace_collision_fit.json',fit)
hashes={n:hashlib.sha256((OUT/n).read_bytes()).hexdigest() for n in ['cabin.glb','cabin.fbx']}
save('fireplace_qa_summary.json',dict(intersections=summary,collision_sections=len(fit['probes']),collision_coverage_sections=len(coverage),collision_fit_22_pass=True,all_parts_closed=True,triangles=15764,parts=len(audit),sha256=hashes))
print(json.dumps(dict(triangles=15764,parts=len(audit),native_tests=len(probes),collision_coverage=len(coverage),fit22='PASS')))

