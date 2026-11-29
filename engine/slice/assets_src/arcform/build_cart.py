"""Author deterministic polygon parts as Arcform commands; no Blender modeling.

Reads the shared palette/functions directly from lib.py's AST so this command
generator runs with ordinary Python without importing bpy. Geometry is created,
validated, saved and exported by Arcform (MCP run_batch or the JSONL CLI).
"""
import ast
import itertools as it
import json
import math
from pathlib import Path
import random
from types import SimpleNamespace as V

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[1] / 'out/assets/arcform'
OUT.mkdir(parents=True, exist_ok=True)
tree = ast.parse((HERE.parent / 'lib.py').read_text())
needed = {'PALETTE', 'MATERIALS', 'lin', 'col', 'mix', 'shade', 'part_uv'}
nodes = [n for n in tree.body if
         isinstance(n, ast.FunctionDef) and n.name in needed or
         isinstance(n, ast.Assign) and any(isinstance(t, ast.Name) and t.id in needed for t in n.targets)]
L = {}
exec(compile(ast.Module(body=nodes, type_ignores=[]), str(HERE.parent / 'lib.py'), 'exec'), L)
rng = random.Random(713)
steps = []
manifest = []

def cmd(command, **args):
    steps.append(dict(command=command, args=args))

def sub(a, b): return [x-y for x, y in zip(a, b)]
def cross(a, b): return [a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0]]
def dot(a, b): return sum(x*y for x,y in zip(a,b))
def norm(a):
    d = math.sqrt(dot(a,a))
    return [x/d for x in a]
def arc(p): return [p[0], p[2], -p[1]]

def mesh(name, ps, fs, mat, tone, worn=None, bevel_faces=(), orient=True):
    center = [sum(p[i] for p in ps)/len(ps) for i in range(3)]
    uv, colors, attrs, normals = [], [], [], []
    dims = [max(p[i] for p in ps)-min(p[i] for p in ps) for i in range(3)]
    upright = dims[2] > max(dims[:2])
    for k, face in enumerate(fs):
        n = norm(cross(sub(ps[face[1]],ps[face[0]]),sub(ps[face[2]],ps[face[0]])))
        if orient and dot(n, sub(ps[face[0]],center)) < 0:
            face.reverse()
            n = [-v for v in n]
        normals.append(n)
        indices=[]
        for vi in face:
            p=ps[vi]
            c = worn if k in bevel_faces and worn else tone
            # Material wear, never directional light or AO.
            if mat.startswith('wood'):
                c=L['shade'](c, .88+.12*min(1,max(0,(p[2]-.30)/.50)))
            indices.append(len(uv))
            uv.append(L['part_uv'](V(x=p[0],y=p[1],z=p[2]), V(x=n[0],y=n[1],z=n[2]), upright))
            colors.append([*L['lin'](c),1])
        attrs.append(indices)
    edges={tuple(sorted((f[i], f[(i+1)%len(f)]))) for f in fs for i in range(len(f))}
    cmd('object.create_mesh', name=name, parent='mine_cart', positions=[arc(p) for p in ps], faces=fs,
        hard=sorted(edges), uv_sets=[dict(name='uv',values=uv,faces=attrs)],
        color_sets=[dict(name='col',values=colors,faces=attrs)])
    cmd('material.assign', material=mat, kind='object', objects=[name])
    manifest.append(dict(name=name,material=mat,triangles=sum(len(f)-2 for f in fs),
                         positions=ps,faces=fs,uv=uv,colors=colors))

def box(name, size, at, mat='wood', tone=None, bevel=.008, skew=(0,0), jitter=0):
    a=[s/2 for s in size]; ps=[]; fs=[]; lookup={}
    def index(p):
        key=tuple(round(x,8) for x in p)
        if key not in lookup: lookup[key]=len(ps); ps.append(list(p))
        return lookup[key]
    # 6 planar faces, 12 chamfers, 8 triangular corner caps.
    for axis in range(3):
        other=[i for i in range(3) if i!=axis]
        for s in (-1,1):
            face=[]
            for u,v in [(-1,-1),(-1,1),(1,1),(1,-1)]:
                p=[0.,0.,0.]; p[axis]=s*a[axis]
                p[other[0]]=u*(a[other[0]]-bevel); p[other[1]]=v*(a[other[1]]-bevel)
                face.append(index(p))
            fs.append(face)
    for axis1,axis2 in it.combinations(range(3),2):
        axis3=3-axis1-axis2
        for s,t in it.product((-1,1),repeat=2):
            face=[]
            for q,e in [(-1,0),(1,0),(1,1),(-1,1)]:
                p=[0.,0.,0.]; p[axis3]=q*(a[axis3]-bevel)
                p[axis1]=s*(a[axis1]-(bevel if e else 0))
                p[axis2]=t*(a[axis2]-(0 if e else bevel))
                face.append(index(p))
            fs.append(face)
    for signs in it.product((-1,1),repeat=3):
        fs.append([index([signs[i]*(a[i]-(0 if i==axis else bevel)) for i in range(3)]) for axis in range(3)])
    # Coherent corner offsets keep the chamfers attached; small uneven ends.
    offsets={s:[rng.uniform(-jitter,jitter) for _ in range(3)] for s in it.product((-1,1),repeat=3)}
    for p in ps:
        off=offsets[tuple(1 if x>0 else -1 for x in p)]
        p[0]+=skew[0]*p[2]; p[1]+=skew[1]*p[2]
        for i in range(3): p[i]+=at[i]+off[i]
    tone=tone or L['PALETTE'][mat]
    worn=L['mix'](tone,'wood_light',.34) if mat.startswith('wood') else L['mix'](tone,'white',.08)
    mesh(name,ps,fs,mat,tone,worn,range(6,len(fs)))

def lathe(name, profile, at, mat='iron', tone=None, axis='y', segs=12, flip=1):
    ps=[]; rings=[]; fs=[]
    for radius, height in profile:
        ring=[]
        for k in range(segs if radius else 1):
            ang=2*math.pi*k/segs
            p=[radius*math.cos(ang),height*flip,radius*math.sin(ang)]
            if axis=='x': p=[p[1],p[0],p[2]]
            if axis=='z': p=[p[0],p[2],p[1]]
            ring.append(len(ps)); ps.append([p[i]+at[i] for i in range(3)])
        rings.append(ring)
    for a,b in zip(rings,rings[1:]):
        for k in range(segs):
            j=(k+1)%segs
            if len(a)==1: fs.append([a[0],b[k],b[j]])
            elif len(b)==1: fs.append([a[k],b[0],a[j]])
            else: fs.append([a[k],b[k],b[j],a[j]])
    # The profile is traversed from inner/back to outer/front. Ensure consistent
    # winding, including concave dish faces (centroid flipping is unsuitable).
    if (flip==-1) != (axis in ('x','z')): fs=[list(reversed(f)) for f in fs]
    mesh(name,ps,fs,mat,tone or L['PALETTE'][mat],orient=False)

def bolt(name,at,axis='y',flip=1):
    lathe(name,[(0,0),(.016,0),(.014,.012),(0,.012)],at,
          tone=L['mix']('iron','white',.17),axis=axis,flip=flip,segs=6)

def rock(name, at, size, brass=False):
    n=5; ps=[]
    for z,rad,phase in [(-.45,.65,0),(-.05,1,.12),(.36,.66,.32)]:
        for k in range(n):
            ang=2*math.pi*k/n+phase
            rr=rad*rng.uniform(.83,1.1)
            ps.append([at[0]+size[0]*.5*rr*math.cos(ang), at[1]+size[1]*.5*rr*math.sin(ang),
                       at[2]+size[2]*(z+rng.uniform(-.10,.10))])
    fs=[list(reversed(range(n))), list(range(2*n,3*n))]
    for row in range(2):
        for k in range(n):
            a=row*n+k;b=row*n+(k+1)%n;c=b+n;d=a+n
            fs.extend([[a,b,c],[a,c,d]])
    mesh(name,ps,fs,'brass' if brass else 'rock',
         L['shade']('brass' if brass else 'rock_dark',rng.uniform(.78,1.12)))

cmd('object.create_group',name='mine_cart')
for mat in ['wood','wood_dark','iron','rock','brass']:
    spec=L['MATERIALS'][mat]
    cmd('artifact.create',kind='material',name=mat,props=dict(base_color=[1,1,1],roughness=spec['rough'],metallic=spec['metal']))

# The sills, floor and bearing blocks leave the wheels readable beneath the tub.
for sy in (-1,1):
    box(f'sill_{sy}',(1.20,.115,.125),(0,sy*.32,.305),'wood_dark',bevel=.012,jitter=.002)
for k in range(2):
    box(f'floor_{k}',(1.10,.385,.065),(0,(k-.5)*.39,.397),'wood_dark',bevel=.006)
for x in (-.43,.43):
    lathe(f'axle_{x}',[(0,-.595),(.034,-.595),(.034,.595),(0,.595)],(x,0,.20),segs=8)
    for sy in (-1,1):
        box(f'bearing_{x}_{sy}',(.15,.15,.11),(x,sy*.34,.222),'iron',bevel=.012)
        # r=.20 tread at z=0, inner r=.216 flange at z=-.016.
        profile=[(0,-.066),(.205,-.066),(.216,-.055),(.216,-.038),(.20,-.026),
                 (.20,.038),(.172,.047),(.09,.018),(.055,.060),(0,.060)]
        lathe(f'wheel_{x}_{sy}',profile,(x,sy*.55,.20),flip=sy,segs=12)
        bolt(f'axle_pin_{x}_{sy}',(x,sy*.615,.20),flip=sy)

# Four rows of individually worn horizontal boards. Upper footprint 1.32 x 1.02.
for row in range(4):
    z=.469+row*.114
    hx=.553+(z-.41)*.20; hy=.411+(z-.41)*.18
    for sy in (-1,1):
        tone=L['shade'](L['mix']('wood','wood_dark',.22),rng.uniform(.91,1.09))
        box(f'side_plank_{sy}_{row}',(2*hx+.09,.062,.108),(0,sy*(hy+(.009 if row==2 and sy==-1 else 0)),z),
            tone=tone,bevel=.006,skew=(0,sy*.18),jitter=.0028)
    for sx in (-1,1):
        box(f'end_plank_{sx}_{row}',(.065,2*hy-.025,.108),(sx*(hx+.015),0,z+.0015*sx),
            tone=L['shade']('wood',rng.uniform(.76,.91)),bevel=.006,skew=(sx*.20,0),jitter=.002)

# Riveted L corner straps, open top band and lower end braces.
for sx,sy in it.product((-1,1),repeat=2):
    box(f'corner_side_{sx}_{sy}',(.09,.022,.449),(sx*.626,sy*.493,.643),'iron',bevel=.003,skew=(sx*.20,sy*.18))
    box(f'corner_end_{sx}_{sy}',(.022,.09,.449),(sx*.657,sy*.46,.643),'iron',bevel=.003,skew=(sx*.20,sy*.18))
    for row in (0,2,3):
        z=.469+row*.114
        bolt(f'rivet_side_{sx}_{sy}_{row}',(sx*(.626+(z-.643)*.20),sy*(.505+(z-.643)*.18),z),flip=sy)
        bolt(f'rivet_end_{sx}_{sy}_{row}',(sx*(.669+(z-.643)*.20),sy*(.46+(z-.643)*.18),z),axis='x',flip=sx)
for sy in (-1,1):
    box(f'rim_side_{sy}',(1.445,.047,.042),(0,sy*.529,.858),'iron',bevel=.004)
for sx in (-1,1):
    box(f'rim_end_{sx}',(.047,1.02,.042),(sx*.699,0,.858),'iron',bevel=.004)
    # Forged U push handle at both ends, keeps overall length near 1.5 m.
    for sy in (-1,1):
        box(f'handle_stem_{sx}_{sy}',(.12,.032,.035),(sx*.663,sy*.20,.53),'iron',bevel=.004)
    lathe(f'handle_grip_{sx}',[(0,-.22),(.024,-.22),(.024,.22),(0,.22)],(sx*.725,0,.53),segs=8)
# Off-centre gate latch: chunky diagonal keeper and brass pivot.
box('gate_latch',(.03,.15,.055),(.666,.09,.684),'iron',bevel=.005)
lathe('latch_pivot',[(0,0),(.023,0),(.023,.015),(0,.015)],(.684,.04,.684),'brass',axis='x',segs=6)

# Interlocking angular chunks, irregular staggered layers; no single smooth heap.
for row in range(3):
    for k in range(4):
        rock(f'ore_lower_{row}_{k}',(-.42+k*.28+rng.uniform(-.035,.035),-.27+row*.27+rng.uniform(-.025,.025),.845+rng.uniform(-.02,.025)),(.37,.34,.27))
for k,(x,y,z) in enumerate([(-.24,-.12,.955),(.07,.06,.967),(.31,-.08,.94),(-.16,.20,.93)]):
    rock(f'ore_crown_{k}',(x,y,z),(.37,.31,.28))
def load_surface_z(x,y):
    """Seat ore inclusions in the actual authored rock facets, not in midair."""
    hits=[]
    for part in manifest:
        if part['material']!='rock': continue
        for f in part['faces']:
            for j in range(1,len(f)-1):
                a,b,c=[part['positions'][i] for i in (f[0],f[j],f[j+1])]
                den=(b[1]-c[1])*(a[0]-c[0])+(c[0]-b[0])*(a[1]-c[1])
                if abs(den)<1e-12: continue
                u=((b[1]-c[1])*(x-c[0])+(c[0]-b[0])*(y-c[1]))/den
                v=((c[1]-a[1])*(x-c[0])+(a[0]-c[0])*(y-c[1]))/den
                if u>=0 and v>=0 and u+v<=1: hits.append(u*a[2]+v*b[2]+(1-u-v)*c[2])
    assert hits,(x,y)
    return max(hits)

for k,(x,y) in enumerate([(-.37,-.24),(.17,-.23),(.36,.13),(-.08,.09),(-.33,.22)]):
    rock(f'brassy_ore_{k}',(x,y,load_surface_z(x,y)-.012),(.102,.085,.085),True)

cmd('select.objects',objects=[])
triangles=sum(p['triangles'] for p in manifest)
assert triangles<=4000,triangles
batch=dict(label='Build timber mine cart',steps=steps)
(HERE/'mine_cart.batch.json').write_text(json.dumps(batch,separators=(',',':')))
(HERE/'mine_cart.manifest.json').write_text(json.dumps(manifest,separators=(',',':')))
lines=[dict(command='doc.new',args=dict(discard=True))]+steps+[
    dict(query='doc.validate',args={}),
    dict(command='doc.save_as',args=dict(path=str(HERE/'mine_cart.arcform'),overwrite=True)),
    dict(command='file.export_fbx',args=dict(path=str(OUT/'mine_cart.fbx'),objects=['mine_cart'],units='meters',animation=False,overwrite=True))]
(HERE/'mine_cart.jsonl').write_text('\n'.join(json.dumps(x,separators=(',',':')) for x in lines)+'\n')
print(json.dumps(dict(parts=len(manifest),triangles=triangles,commands=len(steps))))
