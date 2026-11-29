# Render slice status

Goal: replace the forward renderer, behind the render seam, with PLAN.md's pipeline. Design contract: [../render_vk/PIPELINE.md](../render_vk/PIPELINE.md). Friction: [FRICTION.md](FRICTION.md) from entry 92.

## Steps
| # | Step | State | Verified by |
|---|------|-------|-------------|
| 0 | Baseline: forward renderer, 17 test lines PASS, before shots in `out/compare/before/` | **done** (2f1832f7) | `tests/run_all.sh` |
| 1 | Validation clean; GPU timestamps per pass | in progress | |
| 2 | GPU-driven: bindless, meshlets, indirect draws, two-phase occlusion culling | | |
| 3 | Visibility buffer → material resolve → G-buffer → deferred lighting; clustered lights; forward+ transparents; viewmodel | | |
| 4 | Ray tracing: BLAS/TLAS under a budget, ray queries, RT sun shadows | | |
| 5 | GI: probe clipmaps, radiance cache, screen probes, Interior probe volumes | | |
| 6 | TAA; upscaler | | |
| 7 | Sky (Hillaire), terrain quality (triplanar, near detail, material index blending) | | |
| 8 | Assets: GLB loader, KTX2/BCn, Blender-made models | in progress (loader, meshoptimizer binding) | |

## GPU timings per pass
- None yet (step 1 adds the queries).

## Next
- Step 1 (foundation), with the GLB loader and the meshoptimizer binding beside it.

## Blockers
- None.
