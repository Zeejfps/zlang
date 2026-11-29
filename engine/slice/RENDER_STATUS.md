# Render slice status

Goal: replace the forward renderer, behind the render seam, with PLAN.md's pipeline. Design contract: [../render_vk/PIPELINE.md](../render_vk/PIPELINE.md). Friction: [FRICTION.md](FRICTION.md) from entry 92.

## Steps
| # | Step | State | Verified by |
|---|------|-------|-------------|
| 0 | Baseline: forward renderer, 17 test lines PASS, before shots in `out/compare/before/` | **done** (2f1832f7) | `tests/run_all.sh` |
| 1 | Validation clean; GPU timestamps per pass; device with the pipeline's feature list | **done** (c16d128c) | `tests/run_all.sh`: 20 lines PASS, 5 of them under validation with 0 errors, 0 warnings; reverting the `shaderDrawParameters` fix fails them with exit 3 |
| 2 | GPU-driven: bindless, meshlets, indirect draws, two-phase occlusion culling | **done** | `tests/run_all.sh`: 28 lines PASS; vis playthrough dump equals forward's; vis shots within 0.45 % of forward's; 11 views pixel-identical with and without `--no-occlusion`; a camera cut's first frame equals the settled one; meshlets drawn inside the mine 318 against 3366 without occlusion. Shots: `out/compare/step2/` |
| 3 | Visibility buffer → material resolve → G-buffer → deferred lighting; clustered lights; forward+ transparents; viewmodel | in progress | |
| 4 | Ray tracing: BLAS/TLAS under a budget, ray queries, RT sun shadows | | |
| 5 | GI: probe clipmaps, radiance cache, screen probes, Interior probe volumes | | |
| 6 | TAA; upscaler | | |
| 7 | Sky (Hillaire), terrain quality (triplanar, near detail, material index blending) | | |
| 8 | Assets: GLB loader, KTX2/BCn, Blender-made models | GLB loader, KTX2 reader/writer **done** (8bda55f1), meshoptimizer binding **done** (112d3c85); 18 Blender models **done** (0021cf4f), BCn texture tool and 8 materials' textures **done** (7e841dad); loading them in the game is step 3's | `trials/gltf_demo`: 26 tests, ALL PASS on a Blender export; `trials/meshlets`: ALL PASS |

## GPU timings per pass
Forward path (the reference), RTX 4090, `ENGINE_VALIDATE=1 run.sh --frames 300`, milliseconds:

| Size | shadow | scene | post | hud | output | frame |
|---|---|---|---|---|---|---|
| 1280x720 | 0.083 | 0.051 | 0.039 | 0.005 | 0.005 | 0.183 |
| 2560x1440 | 0.079 | 0.119 | 0.140 | 0.005 | 0.013 | 0.357 |

Visibility path after step 2 (`--renderer vis`; shading still the forward path's maths):

| Size | shadow | tables | cull1 | draw1 | pyr1 | cull2 | draw2 | pyr2 | resolve | post | frame |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 1280x720 | 0.103 | 0.007 | 0.021 | 0.029 | 0.025 | 0.017 | 0.002 | 0.023 | 0.041 | 0.050 | 0.332 |
| 2560x1440 | 0.091 | 0.007 | 0.020 | 0.060 | 0.032 | 0.016 | 0.002 | 0.031 | 0.128 | 0.159 | 0.567 |

## Next
- Step 3: materials on the seam, the material library, G-buffer and deferred lighting; then the GLB models in the game, transparents and the viewmodel.

## Blockers
- None.
