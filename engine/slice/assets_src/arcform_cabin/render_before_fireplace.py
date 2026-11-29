"""Read-only new camera on the preserved pre-fireplace GLB."""
import sys
sys.dont_write_bytecode=True
from pathlib import Path
import bpy
sys.path.insert(0,str(Path(__file__).resolve().parent))
from fbx_to_glb import L, baseline
out=Path(__file__).resolve().parents[2]/'out/assets/arcform_cabin/before_fireplace'
lo,hi=baseline()
bpy.ops.import_scene.gltf(filepath=str(out/'cabin.glb'))
L.setup_preview_scene(ground=True,ground_z=min(0.,lo.z))
L.render(str(out/'cabin_fireplace.png'),(1.9,-.55,1.6),(-2.48,1.3,1.65),38)
