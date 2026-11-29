"""Render the added close-up from the preserved pre-polish GLB; read only."""
import sys
sys.dont_write_bytecode=True
from pathlib import Path
import bpy
sys.path.insert(0,str(Path(__file__).resolve().parent))
from fbx_to_glb import L, baseline
out=Path(__file__).resolve().parents[2]/'out/assets/arcform_cabin/before_polish'
lo,hi=baseline()
bpy.ops.import_scene.gltf(filepath=str(out/'cabin.glb'))
L.setup_preview_scene(ground=True,ground_z=min(0.,lo.z))
L.render(str(out/'cabin_firebox.png'),(-.55,.55,1.0),(-2.45,1.3,.68),48)
