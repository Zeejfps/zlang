# texture_tool: the engine's material textures

Generates the tileable stylised material textures (terrain and props), encodes them with `engine/texture` and writes KTX2 files into the derived-data cache. No Python, no external encoder.

## Commands (from the repository root)
```
kotor/tools/ctxc run engine/trials/texture_tool -- build [--out DIR] [--png] [--zstd] [--force]
kotor/tools/ctxc run engine/trials/texture_tool -- convert IN.png OUT.ktx2 --format bc7|bc7_srgb|bc5|bc4 [--mips] [--wrap] [--normal] [--zstd]
kotor/tools/ctxc run engine/trials/texture_tool -- pattern OUT.png        # the cross test's 64x64 source
kotor/tools/ctxc test engine/trials/texture_tool                         # codecs, mips, generators, cross check
```
- `build`: every texture on a task of its own; prints time, bytes, PSNR per map and the mean base colour. DIR defaults to `engine/slice/out/derived/textures` (git-ignored). `--png` adds previews, `--zstd` writes Zstd-supercompressed levels (level 19; PLAN's release form), `--force` ignores the cache.
- `convert`: any 8-bit gray/RGB/RGBA or 16-bit gray PNG. `--mips` full chain (clamped edges, `--wrap` for tiles), `--normal` (bc5 only) reads red/green as x/y and renormalizes the mips. Prints PSNR of level 0.

## File naming contract (what the renderer and material records rely on)
For each material `NAME` in `grass dirt rock gravel forest_floor wood_planks bark stone_wall fieldstone`:
- `NAME_color.ktx2` — `VK_FORMAT_BC7_SRGB_BLOCK`, base colour. Alpha unused (decodes 254–255).
- `NAME_normal.ktx2` — `VK_FORMAT_BC5_UNORM_BLOCK`, tangent-space normal: red = x, green = y, mapped 0..255 → −1..1; z = sqrt(1 − x² − y²). +X along +u, **+Y up the image (toward v = 0)**, +Z out: glTF / OpenGL convention.
- `NAME_orm.ktx2` — `VK_FORMAT_BC7_UNORM_BLOCK`: R occlusion, G roughness (perceptual; mips widened by normal spread, Toksvig), B metallic (0 in all of these), **A height** (0..1, for height blending between terrain materials).
- Every material file: 1024 × 1024, 11 levels to 1×1, filtered with wrap-around edges (mips tile too), no supercompression unless `--zstd`: 1,398,560 bytes (BC7) or 1,398,576 (BC5) each; Zstd shrinks the set from 34 MB to 17 MB.
- `noise_blue.ktx2` — `VK_FORMAT_R8_UNORM`, 256 × 256, one level, blue noise (void-and-cluster, below): each value 0..255 occurs exactly 256 times. Not BC-compressed and not mipped: both would destroy its spectrum.
- `manifest.txt` — the cache: one line `NAME KEY` per texture (KEY = 16 hex digits).
- Previews with `--png`: `NAME_color.png`, `NAME_normal.png` (z rebuilt), `NAME_orm.png` (RGB = AO, rough, metal), `NAME_height.png`, `NAME_tiled.png` (level 1 tiled 2×2, lit from the upper left with the normal map and AO), `noise_blue.png`, `noise_blue_tiled.png`. All from the decoded blocks, i.e. what the GPU samples.

Terrain material IDs (`engine/slice/terrain/README.md`): 0 grass → `grass`, 1 rock → `rock` (strata run along u; meant for triplanar), 2 path → `dirt`, 3 gravel → `gravel`, 4 forest floor → `forest_floor`.

## Materials
| name | tile (m) | look | mean base colour, linear |
|---|---|---|---|
| grass | 2 | tufts of broad blades in two greens, patches a metre across | 0.115 0.195 0.029 |
| dirt | 2 | packed earth in soft tonal steps, faint broken cracks, small stones | 0.303 0.178 0.082 |
| rock | 4 | six strata with lit ledges and shaded undersides, offset vertical joints, faceted blocks, weathering streaks | 0.253 0.237 0.207 |
| gravel | 1.5 | rounded stones in three sizes heaped over dark grit | 0.155 0.138 0.115 |
| forest_floor | 2 | pine needles over dark soil, moss patches, twigs, cones | 0.163 0.074 0.025 |
| wood_planks | 1 | four planks, butt joints, grooves, nail holes, wavy grain, knots | 0.370 0.312 0.247 |
| bark | 1 | long vertical plates between V furrows, fibre grooves | 0.277 0.229 0.179 |
| stone_wall | 2 | eight courses of bevelled stones in running bond, recessed mortar | 0.384 0.329 0.259 |
| fieldstone | 1.5 | laid field and river stones of mixed sizes (additively weighted Voronoi), rounded edges, dark recessed mortar | 0.180 0.148 0.116 |
- The last four are detail maps (multiply vertex colours): near-neutral grey-brown. A shader that wants them to average 1 divides by the mean above (`build` prints it).
- Tileability: every generator works on the torus (lattice noise with whole periods, Worley with wrapped cells, strokes drawn modulo the size). `generators_test.ctx` checks the step across each wrap edge against the steps inside, for every channel of every material.
- ORM channels: `generators_test.ctx` also checks every material's finished ORM map, and level 0 of its mip chain after BC7 encode and decode (256², 8-bit): occlusion mean above 0.6, 1.0 somewhere and darker somewhere; roughness above 0.05; metallic 0 (BC7: at most 2 levels); height spanning more than 10 levels. A channel a painter leaves at the canvas's zero fails it. Occlusion means: grass 0.735, dirt 0.980, rock 0.948, gravel 0.671, forest_floor 0.855, wood_planks 0.959, bark 0.796, stone_wall 0.849 (the same to 0.001 after BC7); fieldstone is checked by the same tests.
- Blue noise: Ulichney's void-and-cluster (Gaussian sigma 1.5, cut at 7 px, toroidal); argmin/argmax kept per row so 256² takes 0.6 s. Test: flat histogram, and 3×3-blurred variance under a quarter of white noise's.

## Cache (PLAN.md, Assets: derived data keyed by content hash)
- Key = FNV-1a 64 of the recipe's description: name, seed, size, every finishing number, the recipe's `version`, `TOOL_VERSION` and `--zstd`. A texture is rebuilt when its key differs from `manifest.txt` or one of its files (or, with `--png`, its tiled preview) is missing.
- The key doesn't hash code: **change a generator → bump its `version` in `recipes.ctx`; change encoders, mips or layout → bump `TOOL_VERSION`.**
- Second run: every texture "up to date", 0.00 s.

## Timing (32-thread machine, `-O2`)
- `build --force`: 8.2 s wall for all nine (before fieldstone) (8.9 s with `--png`); each material 6.4–8.2 s on its own task (paint, finish, three mip chains, two BC7 maps trying modes 4/5/6, one BC5, decodes for PSNR); the tasks' times sum to 58 s.

## Adding a texture
1. Write `fn paint_NAME { c: gen::Canvas, seed: u32 }` in `materials.ctx`: fill `c.color` (sRGB 0..1) and every channel of `c.orm` (AO = 1 unless you paint your own, roughness, metallic, height 0..1): the canvas starts at 0, and the finish multiplies its cavity occlusion into the painted AO, so an unset AO stays black. `fill` sets all four. Use `noise.ctx` (periodic noise, Worley, strokes, blobs) and only periodic functions of (u, v), so it tiles.
2. Add a `Recipe` to `list_recipes` in `recipes.ctx` (name, paint fn, seed, `version = 1`, tile metres, `Finish{ relief, ao_strength, ao_radius, bake }`, `detail`); grow the array type and the `[9]` arrays in `main.ctx` (`run_build`).
3. `kotor/tools/ctxc test engine/trials/texture_tool` (range, NaN, seams, ORM channels), then `build --png` and look at `NAME_tiled.png` and `NAME_color.png`.

## Files
`main.ctx` (commands, cache), `recipes.ctx` (the list, keys), `pipeline.ctx` (one texture to files, previews), `materials.ctx` (generators), `noise.ctx` (noise, canvas, strokes), `finish.ctx` (AO, normals), `blue_noise.ctx`, `convert.ctx`; tests `generators_test.ctx`, `cross_test.ctx` + `testdata/` (`make_testdata.sh` rebuilds it).
