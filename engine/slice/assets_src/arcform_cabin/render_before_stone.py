"""Render the new chimney camera from the preserved pre-stone GLB only."""
import sys
sys.dont_write_bytecode=True
from pathlib import Path
import bpy
sys.path.insert(0,str(Path(__file__).resolve().parent))
from fbx_to_glb import L, baseline
out=Path(__file__).resolve().parents[2]/'out/assets/arcform_cabin/before_stone'
lo,hi=baseline()
bpy.ops.import_scene.gltf(filepath=str(out/'cabin.glb'))
L.setup_preview_scene(ground=True,ground_z=min(0.,lo.z))
L.render(str(out/'cabin_chimney.png'),(-5.5,4.3,4.6),(-2.51,1.3,4.18),52)
