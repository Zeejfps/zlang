# Build one model: blender --background --factory-startup --python build.py -- <module> <model> [--no-render] [--out DIR]
# Builds the model from <module>.MODELS[<model>], runs its fit checks, exports
# content/models/<model>.glb, prints a summary line and renders its previews to out/assets/.
# Exits non-zero when a check fails or the GLB leaves the loader's subset.
import sys
import os
import importlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import lib

def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    module, name = argv[0], argv[1]
    render = "--no-render" not in argv
    out_dir = lib.MODELS_DIR
    if "--out" in argv:
        out_dir = os.path.abspath(argv[argv.index("--out") + 1])
    lib.reset_scene()
    mod = importlib.import_module(module)
    model = mod.MODELS[name](lib)
    lib.finalize(model)
    ok = lib.run_checks(model)
    path = os.path.join(out_dir, name + ".glb")
    info = lib.export(model, path)
    print(f"MODEL {name}: {info['tris']} triangles, {info['size']} bytes, nodes {info['nodes']}, "
          f"materials {info['materials']}, extensions {info['extensions']}")
    for p in info["problems"]:
        print(f"SUBSET FAIL {name}: {p}")
        ok = False
    if render:
        lo, hi = lib.model_bounds([n.obj for n in model.nodes])
        lib.setup_preview_scene(ground=True, ground_z=min(0.0, lo.z) if lo.z > -0.3 else lo.z)
        cam, tgt = lib.three_quarter(lo, hi)
        prev = os.path.join(lib.PREVIEW_DIR, name + ".png") if out_dir == lib.MODELS_DIR else os.path.join(out_dir, name + ".png")
        lib.render(prev, cam, tgt, clip_end=max(100.0, (hi - lo).length * 6))
        for label, c, t, lens in model.views:
            p = prev[:-4] + "_" + label + ".png"
            lib.render(p, c, t, lens, lights=getattr(model, "view_lights", {}).get(label))
    if not ok:
        print(f"BUILD FAIL {name}")
        sys.stdout.flush()
        os._exit(1)
    print(f"BUILD OK {name}")

main()
