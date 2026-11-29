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
| 3c | Forward+ transparents (glass, with a reactive mask); the viewmodel rule (one warp in every pass, a hidden world body in the RT scene); `PointLight.casts_shadows` | **done** | `tests/run_all.sh`: the viewmodel covers the same 0.623 % of the screen in the open and against walls; its hidden body's shadow falls on the ground; motion vectors reproject with it in view; glass drawn sorted through the meshlet path. Shots: `out/compare/step3c/` |
| 4 | Ray tracing: BLAS/TLAS under a budget, ray queries, RT sun and point-light shadows | **done** (e7061e2e) | RT depth equals raster depth on 100.000 % of compared pixels (8 views); sun shadows differ from the atlas on at most 0.48 % of pixels; a 2048-triangle BLAS budget gives pixel-identical settled shots. Shots: `out/compare/step4/` |
| 5 | GI: probe clipmaps, radiance cache, screen probes, Interior probe volumes | in progress | |
| 6 | TAA; upscaler | | |
| 7a | Sky: Hillaire atmosphere (four LUTs), sun colour from transmittance, aerial perspective, sky light as SH | **done** | `--check-atmosphere`: zenith transmittance (0.9399, 0.8677, 0.7622) against the expected (0.9404, 0.8676, 0.7623); monotone in zenith angle; sun red/blue at 5° 6.67 times 60°'s; no bad texels. Shots: `out/compare/step7_sky/` |
| 7b | Terrain quality: material index blending, triplanar cliffs, near detail | in progress | |
| 8 | Assets: GLB loader, KTX2/BCn, Blender-made models | GLB loader, KTX2 reader/writer **done** (8bda55f1), meshoptimizer binding **done** (112d3c85); 18 Blender models **done** (0021cf4f), BCn texture tool and 8 materials' textures **done** (7e841dad); loading them in the game is step 3's | `trials/gltf_demo`: 26 tests, ALL PASS on a Blender export; `trials/meshlets`: ALL PASS |

## GPU timings per pass
Forward path (the reference), RTX 4090, `ENGINE_VALIDATE=1 run.sh --frames 300`, milliseconds:

| Size | shadow | scene | post | hud | output | frame |
|---|---|---|---|---|---|---|
| 1280x720 | 0.083 | 0.051 | 0.039 | 0.005 | 0.005 | 0.183 |
| 2560x1440 | 0.079 | 0.119 | 0.140 | 0.005 | 0.013 | 0.357 |

Visibility path after steps 3c and 7a (GLB models, RT shadows, glass, atmosphere; `ENGINE_VALIDATE=1 run.sh --renderer vis --frames 300`):

| Size | tables | lights | tlas | cull1 | draw1 | pyr1 | cull2 | draw2 | pyr2 | resolve | sky_view | aerial | sky_light | lighting | transparent | post | hud | output | frame |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1280x720 | 0.006 | 0.017 | 0.022 | 0.018 | 0.028 | 0.021 | 0.013 | 0.002 | 0.021 | 0.044 | 0.011 | 0.017 | 0.008 | 0.081 | 0.031 | 0.044 | 0.005 | 0.006 | 0.401 |
| 2560x1440 | 0.007 | 0.018 | 0.026 | 0.022 | 0.072 | 0.034 | 0.014 | 0.002 | 0.033 | 0.169 | 0.013 | 0.018 | 0.009 | 0.328 | 0.054 | 0.171 | 0.006 | 0.016 | 1.016 |

Visibility path after step 4 with the GLB models (776 784 triangles, 11 931 meshlets; RT shadows, hemisphere ambient): frame 0.311 ms at 1280x720 (tlas 0.020, resolve 0.036, lighting 0.072); 0.745 ms at 2560x1440 (lighting 0.246).

Visibility path after step 3a (primitive meshes; deferred lighting, shadow atlas, hemisphere ambient):

| Size | shadow | tables | lights | cull1 | draw1 | pyr1 | cull2 | draw2 | pyr2 | resolve | lighting | post | frame |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1280x720 | 0.084 | 0.007 | 0.018 | 0.019 | 0.027 | 0.022 | 0.015 | 0.002 | 0.019 | 0.032 | 0.020 | 0.041 | 0.317 |
| 2560x1440 | 0.099 | 0.007 | 0.018 | 0.022 | 0.068 | 0.035 | 0.017 | 0.002 | 0.033 | 0.139 | 0.081 | 0.172 | 0.718 |

## Next
- Terrain materials (7b) beside GI (5); then TAA and the upscaler (6); then a look and conformance pass.

## Open
- None. (`smoothness` failing inside the suite was a covered window paced at 64 Hz by Windows: fixed in 454ebb32 by keeping scripted windows on top.)

## Blockers
- None.
