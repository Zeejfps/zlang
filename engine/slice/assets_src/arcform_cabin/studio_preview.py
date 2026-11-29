"""FBX/GLB conversion and textured visual previews. No modelling or fit probes.

Geometry, vertex colours and UVs are authored only in Arcform. Preview shader
nodes implement vertex albedo * detail / mean; they are installed AFTER export.
"""
import json,sys
from pathlib import Path
from types import SimpleNamespace
sys.dont_write_bytecode=True
import bpy
import numpy as np
HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
from fbx_to_glb import L,baseline,render_views
TEX=HERE.parents[1]/'out/derived/textures'

def load_image(path,colour=True):
    image=bpy.data.images.load(str(path),check_existing=True)
    image.colorspace_settings.name='sRGB' if colour else 'Non-Color'
    return image

def detail_preview():
    stone='fieldstone' if (TEX/'fieldstone_color.png').exists() else 'stone_wall'
    specs={'wood':('wood_planks',2.5,False),'wood_dark':('wood_planks',2.5,False),
           'rock':('rock',4.,True),'bark':('bark',1.2,False),'stone':(stone,1.5,True)}
    # stone_plain intentionally retains lib.material's vertex-colour-only shader.
    used={'stone_plain':dict(detail=None,projection='vertex colour only')}
    for material in list(bpy.data.materials):
        if material.name not in specs: continue
        name,tile,box=specs[material.name]
        nt=material.node_tree;nodes=nt.nodes;links=nt.links
        bsdf=next(n for n in nodes if n.type=='BSDF_PRINCIPLED')
        attr=next(n for n in nodes if n.type=='VERTEX_COLOR')
        image=load_image(TEX/(name+'_color.png'))
        # PNG image pixels expose encoded RGB; shader sampling decodes to linear.
        pixels=np.empty(len(image.pixels),dtype=np.float32);image.pixels.foreach_get(pixels)
        rgb=pixels.reshape(-1,4)[:,:3]
        lin=np.where(rgb<=.04045,rgb/12.92,((rgb+.055)/1.055)**2.4)
        mean=lin.mean(axis=0).tolist()
        coord=nodes.new('ShaderNodeNewGeometry' if box else 'ShaderNodeTexCoord')
        scale=nodes.new('ShaderNodeVectorMath');scale.operation='SCALE';scale.inputs['Scale'].default_value=1/tile
        links.new(coord.outputs['Position' if box else 'UV'],scale.inputs[0])
        def sample(suffix,colour=True):
            t=nodes.new('ShaderNodeTexImage');t.image=load_image(TEX/(name+suffix+'.png'),colour)
            t.extension='REPEAT';t.interpolation='Linear';t.projection='BOX' if box else 'FLAT'
            if box:t.projection_blend=.18
            links.new(scale.outputs['Vector'],t.inputs['Vector']);return t
        color=sample('_color')
        div=nodes.new('ShaderNodeVectorMath');div.operation='DIVIDE';div.inputs[1].default_value=mean
        links.new(color.outputs['Color'],div.inputs[0])
        mul=nodes.new('ShaderNodeVectorMath');mul.operation='MULTIPLY'
        links.new(attr.outputs['Color'],mul.inputs[0]);links.new(div.outputs['Vector'],mul.inputs[1])
        links.new(mul.outputs['Vector'],bsdf.inputs['Base Color'])
        if not box and (TEX/(name+'_normal.png')).exists():
            normal=sample('_normal',False);nm=nodes.new('ShaderNodeNormalMap');nm.inputs['Strength'].default_value=.65
            links.new(normal.outputs['Color'],nm.inputs['Color']);links.new(nm.outputs['Normal'],bsdf.inputs['Normal'])
        elif (TEX/(name+'_height.png')).exists():
            height=sample('_height',False);bump=nodes.new('ShaderNodeBump')
            bump.inputs['Strength'].default_value=.65;bump.inputs['Distance'].default_value=.055 if material.name=='stone' else .025
            links.new(height.outputs['Color'],bump.inputs['Height']);links.new(bump.outputs['Normal'],bsdf.inputs['Normal'])
        used[material.name]=dict(detail=name,tile_m=tile,projection='world box/triplanar' if box else 'UV',mean_linear=mean)
    return used

def main():
    args=sys.argv[sys.argv.index('--')+1:]
    source=Path(args[0]).resolve();stem=Path(args[1]).resolve()
    lo,hi=baseline()
    if source.suffix.lower()=='.fbx':
        bpy.ops.import_scene.fbx(filepath=str(source),colors_type='LINEAR',use_custom_normals=True,use_anim=False,global_scale=1.)
        meshes=[o for o in bpy.context.scene.objects if o.type=='MESH']
        originals={m:m.name for m in bpy.data.materials}
        for m in bpy.data.materials:m.name='fbx_'+m.name
        for obj in meshes:
            me=obj.data;names=[originals[m] for m in me.materials]
            matrix=obj.matrix_world.copy();obj.parent=None;obj.matrix_world.identity();me.transform(matrix)
            ca=me.color_attributes[0];ca.name=L.COLOR_ATTR;me.color_attributes.active_color=ca;me.color_attributes.render_color_index=0
            for i,n in enumerate(names):me.materials[i]=L.material(n)
            bpy.context.view_layer.objects.active=obj
            mod=obj.modifiers.new('Export triangles','TRIANGULATE');bpy.ops.object.modifier_apply(modifier=mod.name)
        if '--export' in args:
            root=meshes[0];root.name='cabin';root.data.name='cabin'
            result=L.export(SimpleNamespace(nodes=[SimpleNamespace(obj=root)],root=SimpleNamespace(obj=root)),str(stem.with_suffix('.glb')))
            (stem.parent/'studio_export.json').write_text(json.dumps(result,indent=2))
            print('EXPORT '+json.dumps(result))
    else:
        bpy.ops.import_scene.gltf(filepath=str(source))
        # Replace imported materials with the contract shader before detail preview.
        mats={m:m.name for m in bpy.data.materials}
        for m in bpy.data.materials:m.name='import_'+m.name
        for obj in [o for o in bpy.context.scene.objects if o.type=='MESH']:
            if obj.data.color_attributes:
                obj.data.color_attributes[0].name=L.COLOR_ATTR
            for i,m in enumerate(list(obj.data.materials)):obj.data.materials[i]=L.material(mats[m])
    used=detail_preview()
    if '--wire' in args:
        for material in list(bpy.data.materials):
            if not material.use_nodes or not material.node_tree: continue
            nt=material.node_tree
            bsdf=next((n for n in nt.nodes if n.type=='BSDF_PRINCIPLED'),None)
            if bsdf is None or not bsdf.inputs['Base Color'].links: continue
            previous=bsdf.inputs['Base Color'].links[0].from_socket
            wire=nt.nodes.new('ShaderNodeWireframe');wire.use_pixel_size=True;wire.inputs['Size'].default_value=.75
            mix=nt.nodes.new('ShaderNodeMixRGB');mix.blend_type='MIX';mix.inputs[2].default_value=(.012,.009,.006,1)
            nt.links.new(wire.outputs['Fac'],mix.inputs[0]);nt.links.new(previous,mix.inputs[1]);nt.links.new(mix.outputs[0],bsdf.inputs['Base Color'])
    (stem.parent/(stem.name+'_textures.json')).write_text(json.dumps(used,indent=2))
    if '--silhouettes-only' not in args:
        render_views(stem,lo,hi)
        L.render(str(stem)+'_chimney_close.png',(-4.15,2.75,4.75),(-2.51,1.3,4.40),58)
    if '--silhouettes' in args:
        if '--silhouettes-only' not in args:L.render(str(stem)+'_fireplace_front.png',(1.2,1.3,1.8),(-2.5,1.3,1.8),32)
        from silhouette_views import render as render_silhouettes
        render_silhouettes(stem)
    if stem.name.startswith(('11_round','12_round','13_round','14_round')):
        Path(str(stem)+'_exterior.png').write_bytes(Path(str(stem)+'.png').read_bytes())
    print('DETAILS '+json.dumps(used))

if __name__=='__main__':main()
