"""Render-only 0.85-pixel triangle overlay, following the v3 approach."""
import hashlib, json, sys
from pathlib import Path
sys.dont_write_bytecode=True
import bpy
sys.path.insert(0,str(Path(__file__).resolve().parent))
from fbx_to_glb import L, baseline, render_views

def main():
    source,stem=(Path(x).resolve() for x in sys.argv[sys.argv.index('--')+1:][:2])
    before=hashlib.sha256(source.read_bytes()).hexdigest()
    old_lo,old_hi=baseline()
    inspection=L.inspect_glb(str(source))
    if inspection['problems']:
        raise RuntimeError(inspection)
    bpy.ops.import_scene.gltf(filepath=str(source))
    meshes=[o for o in bpy.context.scene.objects if o.type=='MESH']
    for mat in {m for o in meshes for m in o.data.materials if m}:
        nt=mat.node_tree
        bsdf=next(n for n in nt.nodes if n.type=='BSDF_PRINCIPLED')
        for link in list(bsdf.inputs['Base Color'].links):
            nt.links.remove(link)
        col=nt.nodes.new('ShaderNodeVertexColor')
        col.layer_name=''
        wire=nt.nodes.new('ShaderNodeWireframe')
        wire.use_pixel_size=True
        wire.inputs['Size'].default_value=.85
        mix=nt.nodes.new('ShaderNodeMixRGB')
        mix.blend_type='MIX'
        mix.inputs[2].default_value=(.006,.009,.012,1)
        nt.links.new(wire.outputs['Fac'],mix.inputs[0])
        nt.links.new(col.outputs['Color'],mix.inputs[1])
        nt.links.new(mix.outputs['Color'],bsdf.inputs['Base Color'])
    render_views(stem,old_lo,old_hi)
    report=dict(source=str(source),sha256=before,inspection=inspection,overlay='ShaderNodeWireframe 0.85 pixels; preview materials only',source_unchanged=before==hashlib.sha256(source.read_bytes()).hexdigest())
    assert report['source_unchanged']
    stem.with_suffix('.json').write_text(json.dumps(report,indent=2))
    print(json.dumps(report))
if __name__=='__main__':
    main()
