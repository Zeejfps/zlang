"""Preview-only flat silhouettes. Does not change or generate asset geometry."""
import bpy
from pathlib import Path
from mathutils import Vector

VIEWS={
 'fireplace_front':((1.2,1.3,1.8),(-2.5,1.3,1.8),3.6),
 'fireplace_side':((-2.45,-3,1.8),(-2.45,1.3,1.8),3.6),
 'chimney_front':((1,1.3,4.18),(-2.51,1.3,4.18),2.05),
 'chimney_side':((-2.51,-2,4.18),(-2.51,1.3,4.18),2.05),
 'chimney_three_quarter':((-5.5,4.3,4.6),(-2.51,1.3,4.18),2.05),
}

def render(stem):
    sc=bpy.context.scene
    sc.render.engine='CYCLES';sc.cycles.samples=16;sc.cycles.transparent_max_bounces=128
    if sc.world is None:sc.world=bpy.data.worlds.new('silhouette_world')
    sc.world.use_nodes=True
    if bpy.data.objects.get('preview_ground'):
        bpy.data.objects['preview_ground'].hide_render=True
    for m in list(bpy.data.materials):
        if not m.node_tree: continue
        nt=m.node_tree;nt.nodes.clear()
        out=nt.nodes.new('ShaderNodeOutputMaterial')
        # Isolate masonry from the room without editing the single asset mesh.
        if m.name in ('stone','stone_plain','rock'):
            node=nt.nodes.new('ShaderNodeEmission');node.inputs['Color'].default_value=(0,0,0,1)
        elif m.name in ('wood_dark','iron'):
            # Keep the lintel, mantel and firebox contents in the isolated outline.
            # A preview shader mask removes the surrounding room, never mesh faces.
            geo=nt.nodes.new('ShaderNodeNewGeometry');xyz=nt.nodes.new('ShaderNodeSeparateXYZ')
            nt.links.new(geo.outputs['Position'],xyz.inputs[0]);mask=None
            for axis,low,high in [('X',-2.78,-1.95),('Y',.35,2.25),('Z',.94,1.44)]:
                for op,value in [('GREATER_THAN',low),('LESS_THAN',high)]:
                    test=nt.nodes.new('ShaderNodeMath');test.operation=op;test.inputs[1].default_value=value
                    nt.links.new(xyz.outputs[axis],test.inputs[0])
                    if mask is None:mask=test.outputs[0]
                    else:
                        mul=nt.nodes.new('ShaderNodeMath');mul.operation='MULTIPLY'
                        nt.links.new(mask,mul.inputs[0]);nt.links.new(test.outputs[0],mul.inputs[1]);mask=mul.outputs[0]
            clear=nt.nodes.new('ShaderNodeBsdfTransparent');black=nt.nodes.new('ShaderNodeEmission');black.inputs['Color'].default_value=(0,0,0,1)
            node=nt.nodes.new('ShaderNodeMixShader');nt.links.new(mask,node.inputs[0]);nt.links.new(clear.outputs[0],node.inputs[1]);nt.links.new(black.outputs[0],node.inputs[2])
            m.surface_render_method='BLENDED'
        else:
            node=nt.nodes.new('ShaderNodeBsdfTransparent')
            m.surface_render_method='BLENDED'
        nt.links.new(node.outputs[0],out.inputs['Surface'])
    bg=sc.world.node_tree.nodes.get('Background');bg.inputs['Color'].default_value=(1,1,1,1);bg.inputs['Strength'].default_value=1
    sc.view_settings.view_transform='Standard';sc.view_settings.look='None';sc.view_settings.exposure=0;sc.view_settings.gamma=1
    sc.render.film_transparent=False
    for name,(eye,target,scale) in VIEWS.items():
        cd=bpy.data.cameras.new('silhouette_camera');cd.type='ORTHO';cd.ortho_scale=scale;cd.clip_start=.01;cd.clip_end=30
        cam=bpy.data.objects.new('silhouette_camera',cd);sc.collection.objects.link(cam);cam.location=eye
        cam.rotation_euler=(Vector(target)-cam.location).to_track_quat('-Z','Y').to_euler();sc.camera=cam
        sc.render.resolution_x=900;sc.render.resolution_y=900;sc.render.resolution_percentage=100
        sc.render.image_settings.file_format='PNG';sc.render.filepath=str(stem)+'_sil_'+name+'.png'
        bpy.ops.render.render(write_still=True);bpy.data.objects.remove(cam)
