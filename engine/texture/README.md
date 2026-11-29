# texture: BCn codecs and mip chains

Block encoders and decoders (namespace `bcn`) and float images with their mip chains (namespace `texture`). Imports `engine/base` (`math`) and std only. The tool that uses them: `engine/trials/texture_tool`.

## Formats
- **BC7** (`bc7.ctx`, `bc7_split.ctx`): the decoder reads all eight modes. The encoder writes:
  - mode 6 (one RGBA line, 7-bit + p-bit endpoints, 4-bit indices): principal axis, least-squares refit against the indices (3 rounds), all four p-bit pairs;
  - modes 4 and 5 (colour line + a separate scalar line, all four rotations, mode 4 both index selections), kept when their error is lower. On opaque input alpha is weighed so it stays in the rotated colour slot: decoded alpha is 255 (254 or 255 from mode 6). Partitioned modes (0–3, 7) are not written: measured colour quality on the material set is 42–59 dB without them (below).
  - solid blocks are exact: mode 6 by search over p-bits, index and endpoint pairs, else mode 5.
- **BC4** (`bc4.ctx`): both palettes (8 values; 6 values + 0 and 255), endpoints searched in a window round the block's range. Within 8% of an exhaustive search's squared error (test). Decoder rounds the palette to 8 bits (GPUs keep more; under half a step).
- **BC5**: two BC4 blocks, red then green.
- **BC1**: not written. Colour goes to BC7 at the same 1 byte/texel budget with far better quality; nothing in the engine wants 0.5 byte/texel colour.
- `surface.ctx`: whole images (`encode_image`, `encode_rows` for a band of block rows, `decode_image`, `measure_psnr`). Edges of non-multiple-of-4 images repeat the last row/column.

## Mips (`mips.ctx`)
- `make_mips`: full chain to 1x1, each level from the one before, Kaiser-windowed sinc (alpha 4, radius 3 source pixels for a halving), `Edge::wrap` for tiles, `Edge::clamp` otherwise. Non-power-of-two sizes halve rounding down.
- `Kind::color`: RGB filtered in linear light (sRGB decode, filter, encode); alpha linear. A black/white checker's mip is sRGB 188, not 128 (test).
- `Kind::normal`: filtered as vectors, renormalized at each level.
- `adjust_roughness`: Toksvig-style specular AA. Per level, the box mean of the level-0 normals under the texel gives length r; vMF sharpness kappa = (3r − r³)/(1 − r²); GGX alpha² += 2/kappa; roughness (perceptual, alpha = roughness²) = alpha^(1/2). Two normals 90° apart over roughness 0.3 give 0.87 (test).

## Quality (level 0 PSNR, dB; 1024², from `texture_tool build`)
| texture | colour BC7 sRGB | normal BC5 | orm BC7: AO | rough | metal | height |
|---|---|---|---|---|---|---|
| grass | 47.04 | 34.68 | 37.52 | 42.55 | 56.08 | 36.30 |
| dirt | 58.42 | 53.45 | 54.82 | 55.79 | 66.50 | 55.00 |
| rock | 59.04 | 50.24 | 57.48 | 60.25 | 65.13 | 56.58 |
| gravel | 47.95 | 39.70 | 40.53 | 41.71 | 57.70 | 39.84 |
| forest_floor | 42.14 | 32.53 | 37.58 | 39.66 | 60.35 | 36.38 |
| wood_planks | 56.32 | 52.20 | 52.10 | 53.57 | 61.61 | 51.46 |
| bark | 56.27 | 50.02 | 50.98 | 56.17 | 60.33 | 50.54 |
| stone_wall | 57.58 | 53.12 | 51.18 | 55.06 | 63.70 | 50.28 |

- Modes 4/5 raised the ORM maps' height from 29.4 to 36.3 dB (grass) and 29.2 to 36.4 (forest floor) over mode 6 alone; AO by 3–6 dB.
- Grass and forest floor normals (BC5, ~33–35 dB) are the floor: one-pixel blade and needle edges; BC4's palette of 8 levels per block is the limit there, not the search.
- Synthetic 64² (four unrelated gradients + noise): BC7 RGBA 36.75, opaque RGB 36.48, BC5 46.44, BC4 46.31.

## Checked against another encoder
- `engine/trials/texture_tool/cross_test.ctx`: the tool's 64² pattern through Khronos `ktx create --encode uastc` and Basis's transcoder (`make_testdata.sh`). Our decode of Basis's BC7 blocks (modes 3, 5, 6) vs the UASTC decode: 53.73 dB, never more than 2 levels off. BC4: 1993/4096 pixels exact, at most 15 off (Basis re-encodes BC4 from pixels, so its blocks differ from UASTC's).
- On the same pattern our BC7 is 24.52 dB vs Basis UASTC 24.06 (a quadrant of per-pixel RGB noise sets the level); our BC4 34.38 vs Basis BC4 32.13.
- Not checked externally: modes 0, 1, 2, 4, 7 and the three-subset tables (no tool here decodes BC; friction log). Mode 4 is written by the encoder.

## Tests
`kotor/tools/ctxc test engine/trials/texture_tool` (runs `bcn_test.ctx`, `mips_test.ctx` here and the tool's tests): partition anchors, solid blocks exact (every grey, 3000 random RGBA, opaque and not; every BC4/BC5 value), synthetic PSNR thresholds, BC4 search vs exhaustive, linear-light mips, wrap vs clamp, unit normals, Toksvig.
