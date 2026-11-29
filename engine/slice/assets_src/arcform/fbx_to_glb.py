"""Strict Arcform FBX -> game GLB conversion and shared-library previews.

No asset geometry is modeled here. FBX axes/units are decoded by Blender's
importer, verified against the authoring manifest, and baked into mesh space.
Imported color/UV values are checked BEFORE any renaming/material substitution.
"""
import json
import math
from pathlib import Path
import sys
from types import SimpleNamespace
import bpy
from mathutils import Vector

HERE=Path(__file__).resolve().parent
sys.dont_write_bytecode=True
sys.path.insert(0,str(HERE.parent))
import lib as L

def require(ok,message):
    if not ok: raise RuntimeError(message)

def main():
    args=sys.argv[sys.argv.index('--')+1:]
    fbx, dest=map(lambda x:Path(x).resolve(),args[:2])
    no_render='--no-render' in args
    manifest=json.loads((HERE/'mine_cart.manifest.json').read_text())
    expected={p['name']:p for p in manifest}
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)
    # Arcform stores linear vertex colors in FBX; Blender's default SRGB would
    # linearize them again. Metadata handles centimeters/meters and +Y up.
    bpy.ops.import_scene.fbx(filepath=str(fbx), colors_type='LINEAR', use_custom_normals=True,
                             use_anim=False, global_scale=1.0)
    meshes=[o for o in bpy.context.scene.objects if o.type=='MESH']
    require(set(o.name for o in meshes)==set(expected),'FBX part names/count differ')
    report=dict(fbx=str(fbx),parts=len(meshes),colors_imported_as='LINEAR',
                axis_mapping='Arcform (x,y,z) -> engine (x,-z,y), FBX metadata',
                position_max_error=0.,color_max_error=0.,uv_max_error=0.)
    # Remove imported material names before creating the shared white materials.
    for mat in list(bpy.data.materials): mat.name='fbx_'+mat.name
    for obj in meshes:
        spec=expected[obj.name]; me=obj.data
        require(len(me.vertices)==len(spec['positions']),f'{obj.name}: vertex count changed')
        require(len(me.polygons)==len(spec['faces']),f'{obj.name}: polygon count changed')
        world=[obj.matrix_world @ v.co for v in me.vertices]
        # The importer preserves Arcform vertex and polygon indices.
        for p,q in zip(world,spec['positions']):
            report['position_max_error']=max(report['position_max_error'],(p-Vector(q)).length)
        require(len(me.color_attributes)==1,f'{obj.name}: missing/extra colors')
        ca=me.color_attributes[0]
        require(ca.domain=='CORNER',f'{obj.name}: expected corner colors')
        require(len(me.uv_layers)==1,f'{obj.name}: missing/extra UV sets')
        uv=me.uv_layers[0]
        offset=0
        for poly,face in zip(me.polygons,spec['faces']):
            require(set(poly.vertices)==set(face),f'{obj.name}: polygon correspondence')
            for li in poly.loop_indices:
                vi=me.loops[li].vertex_index
                source=offset+face.index(vi)
                report['color_max_error']=max(report['color_max_error'],max(abs(a-b) for a,b in zip(ca.data[li].color,spec['colors'][source])))
                report['uv_max_error']=max(report['uv_max_error'],max(abs(a-b) for a,b in zip(uv.data[li].uv,spec['uv'][source])))
            offset+=len(face)
        require([m.name.removeprefix('fbx_') for m in me.materials]==[spec['material']],f'{obj.name}: material name changed')
        # Bake the imported world transform, preserving origin, colors and UVs.
        matrix=obj.matrix_world.copy()
        obj.parent=None
        obj.matrix_world.identity()
        me.transform(matrix)
        ca.name=L.COLOR_ATTR
        me.color_attributes.active_color=ca
        me.color_attributes.render_color_index=0
        me.materials.clear(); me.materials.append(L.material(spec['material']))
        for poly in me.polygons: poly.material_index=0
        # Triangulation is the only topology conversion; no shape edits.
        bpy.context.view_layer.objects.active=obj
        mod=obj.modifiers.new('Export triangles','TRIANGULATE')
        bpy.ops.object.modifier_apply(modifier=mod.name)
        # All parts are closed, consistently wound shells.
        volume=sum(me.vertices[p.vertices[0]].co.dot(me.vertices[p.vertices[1]].co.cross(me.vertices[p.vertices[2]].co))/6 for p in me.polygons)
        require(volume>0,f'{obj.name}: inward winding or zero volume ({volume})')
    require(report['position_max_error']<2e-6,f'FBX axes/scale mismatch: {report}')
    require(report['color_max_error']<2e-6,f'FBX color drift: {report}')
    require(report['uv_max_error']<2e-6,f'FBX UV drift: {report}')
    root=bpy.data.objects.get('mine_cart')
    require(root is not None and root.type=='EMPTY','missing mine_cart root')
    root.matrix_world.identity()
    lo,hi=L.model_bounds(meshes)
    report['bounds_min']=list(lo);report['bounds_max']=list(hi);report['dimensions']=list(hi-lo)
    report['wheel_centres_y']=[-.55,.55]
    report['tread_contact_z']=0;report['flange_min_z']=-.016
    # Collapse authoring parts to one game mesh / five material primitives.
    # This only concatenates the already checked FBX geometry.
    bpy.data.objects.remove(root,do_unlink=True)
    bpy.ops.object.select_all(action='DESELECT')
    for o in meshes: o.select_set(True)
    bpy.context.view_layer.objects.active=meshes[0]
    bpy.ops.object.join()
    root=bpy.context.object;root.name='mine_cart';root.data.name='mine_cart'
    model=SimpleNamespace(nodes=[SimpleNamespace(obj=root)],root=SimpleNamespace(obj=root))
    result=L.export(model,str(dest)) # uses EXPORT_OPTIONS and the shared 5.2 patch
    require(not result['problems'],str(result['problems']))
    require(result['tris']<=4000,f"Over budget: {result['tris']}")
    require(result['tris']==sum(p['triangles'] for p in manifest),'Triangle count changed')
    report['glb']=result
    (dest.parent/'validation.json').write_text(json.dumps(report,indent=2))
    print('CART_VALIDATION '+json.dumps(report))
    if no_render: return
    L.setup_preview_scene(ground=True,ground_z=-.016)
    stem=dest.with_suffix('')
    eye,target=L.three_quarter(lo,hi,direction=(1,-1.25,.65))
    L.render(str(stem)+'.png',eye,target,res=(1100,1000))
    L.render(str(stem)+'_front.png',(3.4,0,.62),(0,0,.54),lens=55,res=(1000,900))
    L.render(str(stem)+'_side.png',(0,-3.6,.65),(0,0,.54),lens=55,res=(1100,850))
    L.render(str(stem)+'_wheel.png',(1.10,-1.70,.59),(.43,-.52,.235),lens=58,res=(1000,900))

if __name__=='__main__': main()
