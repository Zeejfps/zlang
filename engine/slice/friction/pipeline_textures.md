# Friction: texture tool (engine/texture, trials/texture_tool)

## Lending distinct array elements to tasks of one group
- **Area:** ctxlang
- **What happened:** `task::start_in{ &threads, group = &g, run = build_material{ ..., report = &reports[k], _ } }` in a loop: "`reports[_]` is lent into `g` ... held until `g` is ended", for the second start. The checker can't tell `reports[k]` from `reports[j]`, so a group can't fill an array of results in place.
- **Fix or workaround:** an array of `task::Task(!Report)` handles, one per texture; each task returns its report and `task::wait` hands it back.
- **Suggested real fix:** none needed for results (the handle array is the better shape); for `[]mut` outputs split into disjoint parts, a std helper that splits a slice into chunks lent to one task each would cover band-parallel loops.

## A literal's fields can't each advance one RNG
- **Area:** ctxlang
- **What happened:** `Blade{ x = next_unit{ &rng } * size, y = next_unit{ &rng } * size, ... }` is an error: both fields change `rng.state`, so field order would decide the values. Seven places in the generators.
- **Fix or workaround:** `let q = gen::draw_units{ &rng }` (eight draws into an array), then `x = q[0] * size, y = q[1] * size`.
- **Suggested real fix:** none: the rule caught real order dependence. The error could suggest the array-of-draws shape for the common RNG case.

## Basis's BC5 of a two-channel UASTC texture is red and alpha
- **Area:** KTX2
- **What happened:** `ktx create --format R8G8_UNORM --encode uastc` then `ktx extract --transcode bc5` gives BC5 whose green decodes to 255 everywhere, while `--transcode rg8` of the same file gives the real green. The transcoder's BC5 takes red and alpha. Our first cross-check failed at 7.75 dB on green for that reason, not a decoder bug.
- **Fix or workaround:** the cross test checks BC4 (one channel) against Basis and leaves BC5 out: BC5 is two BC4 blocks, so the layout is covered.
- **Suggested real fix:** none on our side; note it wherever someone builds a BC5 test from `ktx` output.

## No reference BC decoder for modes 0, 1, 2, 4, 7
- **Area:** toolchain
- **What happened:** `ktx extract` refuses BCn input ("format conversion from VK_FORMAT_BC7_SRGB_BLOCK is not supported"), and Basis's UASTC-to-BC7 transcode writes only modes 3, 5 and 6 (36, 211 and 9 blocks of the test pattern, opaque or not). So our decoder is checked against another implementation for modes 3, 5, 6 and the two-subset table only. Our encoder writes modes 4, 5 and 6: mode 4 (148 of the test pattern's 256 blocks, and common in the ORM maps) is checked only by our own decoder, which shares its reading of the format.
- **Fix or workaround:** the three-subset partitions and anchors get a structural test (every anchor lies in its subset, every subset is used); mode 4's field order was written from the format's description and is the same code path as mode 5 apart from the index-selection bit.
- **Suggested real fix:** a reference decoder in msys2 (for example bcdec as a small C test tool, or Compressonator's CLI), or a GPU readback test once the renderer samples these files: decode a mode-4-heavy texture on the GPU and compare with `bcn::decode_bc7_block`.

## A passing test's output is dropped
- **Area:** toolchain
- **What happened:** the PSNR and mode counts the tests print (`try @fmt(&io, ...)`) vanish when the test passes (spec §20, rule 7). Reporting the measured numbers meant making the checks fail on purpose, reading the output, and restoring them.
- **Fix or workaround:** temporarily failing checks; the build command prints the per-texture numbers itself.
- **Suggested real fix:** `ctxc test --output` (or `--json` records with `output` for passing tests too) to keep a passing test's lines.

## PLAN.md doesn't say which texture maps a material has
- **Area:** plan
- **What happened:** PLAN.md names KTX2 + BCn + Zstd and "height blending" for terrain materials, but not the map set (where height lives, whether occlusion is packed with roughness), the normal-map convention (+Y up or down, BC5 z reconstruction), sRGB vs linear per map, nor how the derived-data cache records its keys (one manifest, per-asset files, a database).
- **Fix or workaround:** decided and documented in engine/trials/texture_tool/README.md: `NAME_color` (BC7 sRGB), `NAME_normal` (BC5, glTF's +Y up), `NAME_orm` (BC7: occlusion, roughness, metallic, height in alpha); the cache key is a hash of the generator's parameters and versions, kept in `manifest.txt` beside the files.
- **Suggested real fix:** a "Texture maps" line in PLAN.md's Materials bullet that fixes this set, and a cache section that names the key and where it is stored, so the renderer and the material records don't each guess.

## The rock's occlusion was all zero, and nothing checked it
- **Area:** textures
- **What happened:** `paint_rock` set height and roughness but never occlusion or metallic; the canvas starts at 0 and `finish_canvas` multiplies its cavity occlusion into the painted value, so `rock_orm.ktx2`'s red was 0 everywhere (its "86 dB" AO PSNR in texture/README.md was a constant channel). The game drew rock faces black in shade (pipeline_models.md, entry 1). The same zero, baked into the colour at 0.25, had darkened the whole rock colour to three quarters (sRGB), and the slice was tuned with that. The range test passed: 0 is in range.
- **Fix or workaround:** `paint_rock` writes AO = 1 and metallic = 0 (recipe version 2); its palette is three quarters of the old one, so the mean colour stays (0.253 vs 0.255 linear). New test `every_material_fills_every_orm_channel`: per material, painted and after BC7, occlusion mean above 0.6 and varying, roughness above 0.05, metallic 0, height not flat. Rock's occlusion mean is now 0.948, darker in the joints and under the ledges. The other seven painters set every channel (four through `fill`, three per pixel).
- **Suggested real fix:** a canvas that starts as `fill`'s defaults (AO 1, metallic 0) rather than zero, so a painter only writes what it changes; the view's workaround (pipeline_models.md, entry 1) can go once the slice picks up the new file.
