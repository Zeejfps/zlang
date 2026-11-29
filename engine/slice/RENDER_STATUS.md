# Render slice status

Goal: replace the forward renderer, behind the render seam, with PLAN.md's pipeline. Design contract: [../render_vk/PIPELINE.md](../render_vk/PIPELINE.md). Friction: [FRICTION.md](FRICTION.md) from entry 92.

## Steps
| # | Step | State | Verified by |
|---|------|-------|-------------|
| 0 | Baseline: forward renderer, 17 test lines PASS, before shots in `out/compare/before/` | **done** (2f1832f7) | `tests/run_all.sh` |
| 1 | Validation clean; GPU timestamps per pass; device with the pipeline's feature list | **done** (c16d128c) | `tests/run_all.sh`: 20 lines PASS, 5 of them under validation with 0 errors, 0 warnings; reverting the `shaderDrawParameters` fix fails them with exit 3 |
| 2 | GPU-driven: bindless, meshlets, indirect draws, two-phase occlusion culling | in progress | |
| 3 | Visibility buffer → material resolve → G-buffer → deferred lighting; clustered lights; forward+ transparents; viewmodel | | |
| 4 | Ray tracing: BLAS/TLAS under a budget, ray queries, RT sun shadows | | |
| 5 | GI: probe clipmaps, radiance cache, screen probes, Interior probe volumes | | |
| 6 | TAA; upscaler | | |
| 7 | Sky (Hillaire), terrain quality (triplanar, near detail, material index blending) | | |
| 8 | Assets: GLB loader, KTX2/BCn, Blender-made models | GLB loader, KTX2 reader/writer **done** (8bda55f1), meshoptimizer binding **done** (112d3c85); models and the BCn texture tool in progress | `trials/gltf_demo`: 26 tests, ALL PASS on a Blender export; `trials/meshlets`: ALL PASS |

## GPU timings per pass
Forward path (the reference), RTX 4090, `ENGINE_VALIDATE=1 run.sh --frames 300`, milliseconds:

| Size | shadow | scene | post | hud | output | frame |
|---|---|---|---|---|---|---|
| 1280x720 | 0.083 | 0.051 | 0.039 | 0.005 | 0.005 | 0.183 |
| 2560x1440 | 0.079 | 0.119 | 0.140 | 0.005 | 0.013 | 0.357 |

## Next
- Step 2 (the visibility path's GPU-driven core), with the models and the texture tool beside it.

## Blockers
- None.
