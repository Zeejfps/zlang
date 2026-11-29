"""Convert native Arcform modelling output; never author geometry, colours or UVs.

Blender only decodes FBX, bakes its coordinate transform, triangulates, joins,
maps shared materials, validates and renders using the exact v1 cameras.
"""
import json
import math
from pathlib import Path
import sys
from types import SimpleNamespace
import bpy
from mathutils import Vector

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import lib as L

def require(ok, message):
    if not ok:
        raise RuntimeError(message)

def main():
    args = sys.argv[sys.argv.index('--') + 1:]
    fbx, dest = [Path(p).resolve() for p in args[:2]]
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)
    bpy.ops.import_scene.fbx(filepath=str(fbx), colors_type='LINEAR',
                            use_custom_normals=True, use_anim=False, global_scale=1.0)
    meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
    require(meshes, 'No FBX meshes')
    allowed = {'wood', 'wood_dark', 'iron', 'rock', 'brass'}
    original_material_names = {m: m.name for m in bpy.data.materials}
    for m in bpy.data.materials:
        m.name = 'fbx_' + m.name
    report = dict(parts=len(meshes), colors_imported_as='LINEAR',
                  axis_mapping='Arcform (x,y,z) -> engine (x,-z,y), FBX metadata',
                  authoring='Arcform primitives and native mesh edits; no generated mesh arrays',
                  materials=[], mesh_parts=[])
    used = set()
    for obj in meshes:
        me = obj.data
        require(len(me.color_attributes) == 1, f'{obj.name}: expected one colour set')
        ca = me.color_attributes[0]
        require(ca.domain == 'CORNER', f'{obj.name}: expected corner colours')
        require(len(me.uv_layers) == 1, f'{obj.name}: expected one UV set')
        require(all(math.isfinite(v) and 0 <= v <= 1.00001 for d in ca.data for v in d.color),
                f'{obj.name}: invalid linear colour')
        require(all(math.isfinite(v) for d in me.uv_layers[0].data for v in d.uv),
                f'{obj.name}: non-finite UV')
        names = [original_material_names[m] for m in me.materials]
        for p in me.polygons:
            require(p.material_index < len(names) and names[p.material_index] in allowed,
                    f'{obj.name}: unsupported material slot {p.material_index}: {names}')
        used.update(names[p.material_index] for p in me.polygons)
        matrix = obj.matrix_world.copy()
        obj.parent = None
        obj.matrix_world.identity()
        me.transform(matrix)
        ca.name = L.COLOR_ATTR
        me.color_attributes.active_color = ca
        me.color_attributes.render_color_index = 0
        for i, name in enumerate(names):
            require(name in allowed, f'{obj.name}: unrecognized material {name}')
            me.materials[i] = L.material(name)
        bpy.context.view_layer.objects.active = obj
        mod = obj.modifiers.new('Export triangles', 'TRIANGULATE')
        bpy.ops.object.modifier_apply(modifier=mod.name)
        volume = sum(me.vertices[p.vertices[0]].co.dot(
            me.vertices[p.vertices[1]].co.cross(me.vertices[p.vertices[2]].co)) / 6
            for p in me.polygons)
        require(volume > 0, f'{obj.name}: inward winding or zero volume ({volume})')
        report['mesh_parts'].append(dict(name=obj.name, triangles=len(me.polygons)))
    lo, hi = L.model_bounds(meshes)
    report.update(bounds_min=list(lo), bounds_max=list(hi), dimensions=list(hi-lo),
                  materials=sorted(used), wheel_centres_y=[-.55, .55],
                  tread_contact_z=0, flange_min_z=-.016138062)
    require(1.35 < hi.x-lo.x < 1.6 and 1.2 < hi.y-lo.y < 1.3 and 1.0 < hi.z < 1.1,
            f'Unexpected metre scale or axes: {lo}, {hi}')
    require(abs(lo.z + .016138062) < .00001, 'Flange bottom/axis mismatch')
    for obj in list(bpy.context.scene.objects):
        if obj.type != 'MESH':
            bpy.data.objects.remove(obj, do_unlink=True)
    bpy.ops.object.select_all(action='DESELECT')
    for obj in meshes:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.join()
    root = bpy.context.object
    root.name = 'mine_cart'
    root.data.name = 'mine_cart'
    model = SimpleNamespace(nodes=[SimpleNamespace(obj=root)], root=SimpleNamespace(obj=root))
    result = L.export(model, str(dest))
    inspection = L.inspect_glb(str(dest))
    require(not result['problems'] and not inspection['problems'], str(inspection))
    require(result['tris'] <= 4000, f"Triangle budget: {result['tris']}")
    require(result['tris'] == sum(p['triangles'] for p in report['mesh_parts']), 'Triangle drift')
    report['glb'] = result
    (dest.parent/'validation.json').write_text(json.dumps(report, indent=2))
    print('CART_VALIDATION ' + json.dumps({k:v for k,v in report.items() if k != 'mesh_parts'}))
    if '--no-render' in args:
        return
    L.setup_preview_scene(ground=True, ground_z=-.016)
    stem = dest.with_suffix('')
    # v1's actual bounds, so even the bounds-derived camera is identical.
    old_lo = Vector((-.7490000128746033, -.6269999742507935, -.016000039875507355))
    old_hi = Vector((.7490000128746033, .6269999742507935, 1.0836927890777588))
    eye, target = L.three_quarter(old_lo, old_hi, direction=(1, -1.25, .65))
    L.render(str(stem)+'.png', eye, target, res=(1100,1000))
    L.render(str(stem)+'_front.png', (3.4,0,.62), (0,0,.54), lens=55, res=(1000,900))
    L.render(str(stem)+'_side.png', (0,-3.6,.65), (0,0,.54), lens=55, res=(1100,850))
    L.render(str(stem)+'_wheel.png', (1.10,-1.70,.59), (.43,-.52,.235), lens=58, res=(1000,900))

if __name__ == '__main__':
    main()
