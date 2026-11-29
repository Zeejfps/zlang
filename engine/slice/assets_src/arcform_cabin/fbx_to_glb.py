"""Decode Arcform FBX, validate, export and preview. No asset modelling or painting.

Based on the v3 converter: preserve native UV/colour data, bake only the FBX
coordinate transform, triangulate, join, and map the shared material contract.
"""
import json, math, sys
from pathlib import Path
from types import SimpleNamespace
sys.dont_write_bytecode = True
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import lib as L

def require(ok, message):
    if not ok:
        raise RuntimeError(message)

def baseline():
    L.reset_scene()
    old = HERE.parents[1] / 'content/models/cabin.glb'
    bpy.ops.import_scene.gltf(filepath=str(old))
    lo, hi = L.model_bounds([o for o in bpy.context.scene.objects if o.type == 'MESH'])
    L.reset_scene()
    return lo, hi

def render_views(stem, old_lo, old_hi):
    L.setup_preview_scene(ground=True, ground_z=min(0.0, old_lo.z) if old_lo.z > -.3 else old_lo.z)
    eye, target = L.three_quarter(old_lo, old_hi)
    L.render(str(stem)+'.png', eye, target, clip_end=max(100., (old_hi-old_lo).length*6))
    L.render(str(stem)+'_door.png', (7.,2.5,1.8), (2.9,0.,1.2), 35)
    L.render(str(stem)+'_interior.png', (-2.3,-1.7,1.6), (2.9,.6,1.1), 22)
    L.render(str(stem)+'_fireplace.png', (1.9,-.55,1.6), (-2.48,1.3,1.65), 38)
    L.render(str(stem)+'_firebox.png', (-.55,.55,1.0), (-2.45,1.3,.68), 48)
    L.render(str(stem)+'_chimney.png', (-5.5,4.3,4.6), (-2.51,1.3,4.18), 52)

def fit(root):
    # Read-only ray inspection, the same world-space rays as cabin.py.
    mesh = root.data
    tree = BVHTree.FromPolygons([v.co for v in mesh.vertices], [p.vertices[:] for p in mesh.polygons], all_triangles=True)
    checks=[]
    def probe(name, origin, direction, expected, axis, limit=100.):
        hit, normal, face, distance = tree.ray_cast(Vector(origin), Vector(direction), limit)
        measured = hit[axis] if hit is not None else None
        ok = measured is None if expected is None else measured is not None and abs(measured-expected) <= .02
        checks.append(dict(name=name, expected=expected, measured=measured, ok=ok, tolerance=.02))
    for p in ((0.,.1),(-2.,1.38),(2.,-1.8),(2.5,.12)):
        probe('floor '+str(p), (*p,1.), (0,0,-1), .1, 2)
    probe('back inner', (0,-1,1.3), (-1,0,0), -2.8, 0)
    probe('+Y inner', (-1.5,0,1.43), (0,1,0), 2.3, 1)
    probe('-Y inner', (-1.5,0,1.43), (0,-1,0), -2.3, 1)
    probe('front inner', (0,-1.5,1.3), (1,0,0), 2.8, 0)
    for y,z in ((0,1),(.5,2),(-.5,2),(.55,.2),(-.55,.2),(0,2.099),(.599,1),(-.599,1)):
        probe(f'door y={y} z={z}', (2.,y,z), (1,0,0), None, 0)
    for y in (-2.2,-1.4,-.5,.5,1.4,2.2):
        expected=3.41-math.tan(math.pi/6)*(abs(y)-1.4)-.075/math.cos(math.pi/6)
        probe('roof underside y='+str(y), (0,y,2), (0,0,1), expected, 2)
    require(all(c['ok'] for c in checks), str(checks))
    return checks

def main():
    args=sys.argv[sys.argv.index('--')+1:]
    source,dest=[Path(x).resolve() for x in args[:2]]
    old_lo,old_hi=baseline()
    bpy.ops.import_scene.fbx(filepath=str(source), colors_type='LINEAR', use_custom_normals=True, use_anim=False, global_scale=1.0)
    meshes=[o for o in bpy.context.scene.objects if o.type=='MESH']
    require(meshes, 'Empty FBX')
    allowed={'wood','wood_dark','rock','glass','iron'}
    originals={m:m.name for m in bpy.data.materials}
    for m in bpy.data.materials:
        m.name='fbx_'+m.name
    report=dict(source=str(source), axis_mapping='Arcform (x,y,z) -> engine (x,-z,y), FBX metadata', colors_imported_as='LINEAR', mesh_parts=[])
    for obj in meshes:
        me=obj.data
        require(len(me.color_attributes)==1 and me.color_attributes[0].domain=='CORNER', obj.name+': colour set')
        require(len(me.uv_layers)==1, obj.name+': UV set')
        require(all(math.isfinite(v) and 0 <= v <= 1.00001 for d in me.color_attributes[0].data for v in d.color), obj.name+': colour range')
        require(all(math.isfinite(v) for d in me.uv_layers[0].data for v in d.uv), obj.name+': UV finite')
        names=[originals[m] for m in me.materials]
        require(all(n in allowed for n in names), str(names))
        matrix=obj.matrix_world.copy()
        obj.parent=None
        obj.matrix_world.identity()
        me.transform(matrix)
        ca=me.color_attributes[0]
        ca.name=L.COLOR_ATTR
        me.color_attributes.active_color=ca
        me.color_attributes.render_color_index=0
        for i,n in enumerate(names):
            me.materials[i]=L.material(n)
        bpy.context.view_layer.objects.active=obj
        mod=obj.modifiers.new('Export triangles','TRIANGULATE')
        bpy.ops.object.modifier_apply(modifier=mod.name)
        volume=sum(me.vertices[p.vertices[0]].co.dot(me.vertices[p.vertices[1]].co.cross(me.vertices[p.vertices[2]].co))/6 for p in me.polygons)
        require(volume>0, obj.name+': winding or zero volume')
        report['mesh_parts'].append(dict(name=obj.name, triangles=len(me.polygons), volume=volume))
    lo,hi=L.model_bounds(meshes)
    require(6.7 < hi.x-lo.x < 7.1 and 5.5 < hi.y-lo.y < 6.5 and 4.9 < hi.z < 5.1, f'Unexpected axes/metres: {lo}, {hi}')
    report.update(bounds_min=list(lo),bounds_max=list(hi),old_bounds_min=list(old_lo),old_bounds_max=list(old_hi))
    for obj in list(bpy.context.scene.objects):
        if obj.type!='MESH':
            bpy.data.objects.remove(obj,do_unlink=True)
    bpy.ops.object.select_all(action='DESELECT')
    for obj in meshes:
        obj.select_set(True)
    bpy.context.view_layer.objects.active=meshes[0]
    bpy.ops.object.join()
    root=bpy.context.object
    root.name='cabin'
    root.data.name='cabin'
    if '--preview-only' in args:
        render_views(dest.with_suffix(''),old_lo,old_hi)
        return
    report['fit_checks']=fit(root)
    model=SimpleNamespace(nodes=[SimpleNamespace(obj=root)],root=SimpleNamespace(obj=root))
    result=L.export(model,str(dest))
    require(not result['problems'],str(result))
    require(result['tris']<=24000,str(result))
    require(result['tris']==sum(p['triangles'] for p in report['mesh_parts']),'Triangle drift')
    report['glb']=result
    (dest.parent/'validation.json').write_text(json.dumps(report,indent=2))
    print('CABIN_VALIDATION '+json.dumps({k:v for k,v in report.items() if k not in ('mesh_parts','fit_checks')}))
    if '--no-render' not in args:
        render_views(dest.with_suffix(''),old_lo,old_hi)

if __name__=='__main__':
    # Stage 11 supersedes the historical fit/audit pipeline above.
    # Keep camera helpers importable; the current converter performs no probes.
    sys.path.insert(0,str(HERE))
    from studio_preview import main as studio_main
    at=sys.argv.index('--')+1
    sys.argv[at+1]=str(Path(sys.argv[at+1]).with_suffix(''))
    if '--preview-only' not in sys.argv:
        sys.argv.append('--export')
    studio_main()
