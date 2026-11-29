# Render slice status

Goal: replace the forward renderer, behind the render seam, with PLAN.md's pipeline. Design contract: [../render_vk/PIPELINE.md](../render_vk/PIPELINE.md). Friction: [FRICTION.md](FRICTION.md) from entry 92.

## Steps
| # | Step | State | Verified by |
|---|------|-------|-------------|
| 0 | Baseline: forward renderer, 17 test lines PASS, before shots in `out/compare/before/` | **done** (2f1832f7) | `tests/run_all.sh` |
| 1 | Validation clean; GPU timestamps per pass; device with the pipeline's feature list | **done** (c16d128c) | `tests/run_all.sh`: 20 lines PASS, 5 of them under validation with 0 errors, 0 warnings; reverting the `shaderDrawParameters` fix fails them with exit 3 |
| 2 | GPU-driven: bindless, meshlets, indirect draws, two-phase occlusion culling | **done** | `tests/run_all.sh`: 28 lines PASS; vis playthrough dump equals forward's; vis shots within 0.45 % of forward's; 11 views pixel-identical with and without `--no-occlusion`; a camera cut's first frame equals the settled one; meshlets drawn inside the mine 318 against 3366 without occlusion. Shots: `out/compare/step2/` |
| 3a | Materials and textures on the seam, the material library, replayable deformation, material resolve → G-buffer + motion vectors, clustered light grid, deferred lighting | **done** | `tests/run_all.sh`: 31 lines PASS under validation; explicit gradients match the analytic mip (mean error 0.009 levels); motion vectors reproject a moved camera to mean error 0.04; vis shots identical across runs; 200 lights lit in 0.043 ms. Shots: `out/compare/step3a/` |
| 3b | GLB models, material records and detail textures in the game | **done** (288aae3c) | `tests/run_all.sh`: models load (18 of 18, 0 missing materials, 482 ms), gallery (35 shots looked at); dumps equal forward's. Shots: `out/compare/step3b/`, `out/gallery/` |
| 3c | Forward+ transparents (glass is not drawn yet); the viewmodel rule; `PointLight.casts_shadows` on the seam | next | |
| 4 | Ray tracing: BLAS/TLAS under a budget, ray queries, RT sun and point-light shadows | **done** (e7061e2e) | RT depth equals raster depth on 100.000 % of compared pixels (8 views); sun shadows differ from the atlas on at most 0.48 % of pixels; a 2048-triangle BLAS budget gives pixel-identical settled shots. Shots: `out/compare/step4/` |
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

Visibility path after step 4 with the GLB models (776 784 triangles, 11 931 meshlets; RT shadows, hemisphere ambient): frame 0.311 ms at 1280x720 (tlas 0.020, resolve 0.036, lighting 0.072); 0.745 ms at 2560x1440 (lighting 0.246).

Visibility path after step 3a (primitive meshes; deferred lighting, shadow atlas, hemisphere ambient):

| Size | shadow | tables | lights | cull1 | draw1 | pyr1 | cull2 | draw2 | pyr2 | resolve | lighting | post | frame |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1280x720 | 0.084 | 0.007 | 0.018 | 0.019 | 0.027 | 0.022 | 0.015 | 0.002 | 0.019 | 0.032 | 0.020 | 0.041 | 0.317 |
| 2560x1440 | 0.099 | 0.007 | 0.018 | 0.022 | 0.068 | 0.035 | 0.017 | 0.002 | 0.033 | 0.139 | 0.081 | 0.172 | 0.718 |

## Next
- The smoothness diagnosis; then 3c (transparents, viewmodel), GI, TAA, sky and terrain.

## Open
- `smoothness` fails when it runs inside the suite since e7061e2e/288aae3c (421 frames in 5 s instead of 720 on the forward path); alone it passes. Under diagnosis.

## Blockers
- None.
