"""Inspect final GLBs: render-only shader wire overlay, no asset edits or exports."""
import hashlib
import json
from pathlib import Path
import sys
sys.dont_write_bytecode = True
import bpy
from mathutils import Vector
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import lib as L

def main():
    args = sys.argv[sys.argv.index('--')+1:]
    source, stem = (Path(x).resolve() for x in args[:2])
    digest = hashlib.sha256(source.read_bytes()).hexdigest()
    inspection = L.inspect_glb(str(source))
    if inspection['problems']:
        raise RuntimeError(inspection)
    L.reset_scene()
    bpy.ops.import_scene.gltf(filepath=str(source))
    meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
    lo, hi = L.model_bounds(meshes)
    materials = set()
    for obj in meshes:
        if not obj.data.color_attributes:
            raise RuntimeError('Missing imported colour attribute')
        materials.update(m for m in obj.data.materials if m)
    for mat in materials:
        nt = mat.node_tree
        bsdf = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
        for link in list(bsdf.inputs['Base Color'].links):
            nt.links.remove(link)
        col = nt.nodes.new('ShaderNodeVertexColor')
        col.layer_name = ''  # Imported active COLOR_0, as in contact_sheet.py.
        wire = nt.nodes.new('ShaderNodeWireframe')
        wire.use_pixel_size = True
        wire.inputs['Size'].default_value = 0.85
        mix = nt.nodes.new('ShaderNodeMixRGB')
        mix.blend_type = 'MIX'
        mix.inputs[2].default_value = (0.006, 0.009, 0.012, 1)
        nt.links.new(wire.outputs['Fac'], mix.inputs[0])
        nt.links.new(col.outputs['Color'], mix.inputs[1])
        nt.links.new(mix.outputs['Color'], bsdf.inputs['Base Color'])
    L.setup_preview_scene(ground=True, ground_z=-.016)
    old_lo = Vector((-.7490000128746033, -.6269999742507935, -.016000039875507355))
    old_hi = Vector((.7490000128746033, .6269999742507935, 1.0836927890777588))
    eye, target = L.three_quarter(old_lo, old_hi, direction=(1,-1.25,.65))
    L.render(str(stem)+'.png', eye, target, res=(1100,1000))
    L.render(str(stem)+'_front.png', (3.4,0,.62), (0,0,.54), lens=55, res=(1000,900))
    L.render(str(stem)+'_side.png', (0,-3.6,.65), (0,0,.54), lens=55, res=(1100,850))
    L.render(str(stem)+'_wheel.png', (1.10,-1.70,.59), (.43,-.52,.235), lens=58, res=(1000,900))
    report = dict(source=str(source), sha256=digest, inspection=inspection,
                  bounds_min=list(lo), bounds_max=list(hi),
                  overlay='ShaderNodeWireframe, 0.85 pixels; render-only material nodes; no geometry edits',
                  source_unchanged=digest==hashlib.sha256(source.read_bytes()).hexdigest())
    if not report['source_unchanged']:
        raise RuntimeError('Source changed during read-only rendering')
    stem.with_suffix('.json').write_text(json.dumps(report, indent=2))
    print(json.dumps(report))

if __name__ == '__main__':
    main()

