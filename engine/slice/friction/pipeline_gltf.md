# Friction: GLB loader and KTX2 (engine/gltf, engine/base/ktx2.ctx)

Entry form: **Area** · what happened · fix or workaround · suggested real fix.

## 1. Blender's GLB exporter can't write a referenced-only image
- **Area:** Blender.
- **What happened:** Blender 5.2's GLB exporter always embeds images in the BIN chunk. `export_keep_originals=True` adds the original file's relative `uri` but keeps the embedded copy, so the image has both `uri` and `bufferView` (glTF forbids both). `export_image_format="NONE"` drops textures from materials entirely.
- **Fix or workaround:** an exporter hook (`gather_image_hook`, registered as an add-on module) in `make_sample.py` clears `buffer_view` where a `uri` exists. The GLB then holds a reference alone and the PNG bytes are gone from BIN (6636 → 6384 bytes).
- **Suggested real fix:** an engine Blender add-on (PLAN, Tools) that carries this hook and the export preset, so artists export from the UI with the same result.

## 2. glTF has no standard way to reference a non-Basis KTX2 file
- **Area:** glTF, plan.
- **What happened:** core glTF images are PNG or JPEG. The only Khronos extension that references KTX2 is `KHR_texture_basisu`, whose payload must be Basis Universal, which PLAN rules out ("No Basis Universal"). PLAN's release textures are BCn + Zstd KTX2.
- **Fix or workaround:** the loader accepts a plain `uri` ending `.ktx2` (non-standard: other glTF readers reject it) and also `KHR_texture_basisu`'s `source` (preferred when present), whatever format the file holds. Why: the GLB stays plain glTF where Blender writes it (PNG), and the derived-data step can point the same field at a `.ktx2` without a new extension.
- **Suggested real fix:** PLAN names the decision. If interchange with other tools matters, a vendor extension (`ENGINE_texture_ktx2{ source }`) states it properly.

## 3. PLAN doesn't say which way a model faces
- **Area:** plan.
- **What happened:** DESIGN fixes the world's axes (Z up, +Y north) but not a model's forward. glTF's front is +Z; Blender's front view looks along +Y, so a model's front is Blender −Y.
- **Fix or workaround:** the loader keeps Blender's coordinates (glTF (x, y, z) → engine (x, −z, y)), so an asset's front faces engine −Y. Why: the trial can check positions against Blender with no conversion, and authors see in Blender what the engine loads.
- **Suggested real fix:** DESIGN states "a model's front is −Y in its own space" (or +Y, with the loader turning 180° about Z; then Blender coordinates no longer round-trip).

## 4. Sockets are nodes without meshes
- **Area:** plan.
- **What happened:** the brief said each mesh-bearing node becomes a part, but sockets (PLAN: game data in `extras`) are empties: they would be dropped.
- **Fix or workaround:** every node of the default scene is a part, with `mesh: ?u32`, `parent: ?u32` and its extras.
- **Suggested real fix:** none; PLAN's Assets section could say "every node is kept: sockets are empties".

## 5. No JSON in std
- **Area:** std.
- **What happened:** std has `utf8::push_json` (writing) but no reader.
- **Fix or workaround:** `engine/gltf/json.ctx`: a strict tape reader (one flat node array, subtree skips, raw spans for `extras`, strings decoded on demand), 400 lines.
- **Suggested real fix:** a std `json` reader of the same shape.

## 6. `is` can't test a payload field against a value
- **Area:** ctxlang.
- **What happened:** `r is gltf::release_only{ extension = "MSFT_lod" }` is "expected a name": a pattern only binds. Each error test needed a bind and a second check.
- **Fix or workaround:** the tests match an error into a plain `Failure{ name, list, index, detail }` and compare that with `==`.
- **Suggested real fix:** literal sub-patterns (`E{ field == "x" }` or `E{ field = "x" }` meaning compare), or say in the quickref that patterns only bind.

## 7. An enum has no `@fmt` writer
- **Area:** ctxlang, std.
- **What happened:** `@fmt(&io, "{}", t.kind)` for an enum is "no writer of gltf::ImageKind to Io: convert it with @as", while an enum inside an error payload prints as `Kind::char`.
- **Fix or workaround:** small `match` fns giving names (`filter_name`, `ktx2::name_of`).
- **Suggested real fix:** std writers print an enum's variant name in holes too, as payload printing already does.

## 8. A stateless C library needs a capability only to be linked
- **Area:** ctxlang.
- **What happened:** libzstd's functions touch only their arguments (`#pure` would fit), but `#c_link` goes on a capability, and linking it only into programs that use it needs the extern fns to take that capability. So `ktx2::unpack` and `write_zstd` take `mut zstd: ktx2::Zstd`, and `main` (and each test) must receive and pass it.
- **Fix or workaround:** `capability Zstd` with `#c_link{ lib = "zstd", archive = true }`; `parse` needs none (it reads the level index only). Programs that never decompress link nothing (checked: data_demo builds unchanged).
- **Suggested real fix:** `#c_link` on a namespace or on `#pure` extern fns, linked when such a fn is reached.

## 9. KTX2's DFD details are not in the spec's prose
- **Area:** KTX2.
- **What happened:** which channel ids and qualifiers each BCn and sRGB format carries (BC1A's `ALPHAPRESENT` channel 1, BC3's alpha 15, the 0x10 LINEAR qualifier on an sRGB format's alpha) took reading `ktx create`'s output.
- **Fix or workaround:** `ktx2.ctx` writes byte-for-byte the DFDs `ktx create --raw` (KTX-Software 4.4) writes; every file the trial writes passes `ktx validate --warnings-as-errors`.
- **Suggested real fix:** none; recorded so the texture tool's author doesn't redo it.

## 10. Blender export defaults that bite
- **Area:** Blender.
- **What happened:** `export_vertex_color` defaults to `MATERIAL` (colours only when a material reads them); `export_extras` defaults off (sockets lose their properties); `export_tangents` fails on n-gons ("Could not calculate tangents"); materials export `doubleSided: true` because Backface Culling is off by default in Blender.
- **Fix or workaround:** the exact options in README.md; the sample triangulates its cylinder.
- **Suggested real fix:** the add-on of entry 1 sets them; the derived-data step could warn on `doubleSided` for closed meshes.

## 11. PLAN's release extension list is out of date
- **Area:** plan.
- **What happened:** PLAN names `EXT_meshopt_compression`; Blender 5.2's exporter offers `KHR_meshopt_compression` beside it (the Khronos successor).
- **Fix or workaround:** both are `release_only` errors.
- **Suggested real fix:** PLAN picks one when the derived-data step is written.

## 12. A heredoc or sed edit turned `\n` in ctxlang strings into a real newline
- **Area:** toolchain (agent shell).
- **What happened:** a `sed` replacement with `\\n` inside a ctxlang string literal wrote a newline into the source: "unterminated literal". Same as data.md entry 9.
- **Fix or workaround:** edits with the file tool.
- **Suggested real fix:** none for the language.
