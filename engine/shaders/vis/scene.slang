// The visibility pipeline's descriptor set: one for every visibility pass (render_vk/vis/vis.ctx
// lists the bindings). Bindings 0, 1, 2 are common.slang's: the frame's Globals, the instance
// table (static rows first, then this frame's), the cell offsets.
// Layouts match render_vk/vis/*.ctx field for field (float4s, uint4s and scalars only).
//
// Lists the cull passes write are read-only elsewhere: a shader that writes them defines
// VIS_WRITES before including this file (task, mesh and fragment stages may not write storage
// buffers without vertexPipelineStoresAndAtomics / fragmentStoresAndAtomics).
#pragma once
#include "common.slang"

static const uint NO_ID = 0xFFFFFFFF;         // the ID target's clear value: nothing drawn
static const uint TRIANGLE_BITS = 7;          // ID = visible-meshlet index << 7 | triangle
static const uint MAX_MESHLET_VERTICES = 64;
static const uint MAX_MESHLET_TRIANGLES = 124;
static const uint PYRAMID_MAX_LEVELS = 16;
static const uint NO_TEXTURE = 0xFFFFFFFF;

// Instance flags (instance_info[i].y).
static const uint INSTANCE_OCCLUDER = 1;
static const uint INSTANCE_SKINNED = 8;       // drawn from the skin pass's vertices (skin.slang)

// VisMesh.flags: a section's material deforms (foliage).
static const uint MESH_DEFORMS = 1;

// VisFrame.counts.z
static const uint FRAME_HISTORY = 1;          // last frame's pyramid and view are valid
static const uint FRAME_OCCLUSION = 2;        // the pyramid tests are on

// Debug views (VisFrame.counts.w), render::DebugView's order.
static const uint DEBUG_NONE = 0;
static const uint DEBUG_MESHLETS = 1;
static const uint DEBUG_INSTANCES = 2;
static const uint DEBUG_TRIANGLES = 3;
static const uint DEBUG_DEPTH = 4;
static const uint DEBUG_PHASES = 5;
static const uint DEBUG_ALBEDO = 6;
static const uint DEBUG_NORMALS = 7;
static const uint DEBUG_ROUGHNESS = 8;
static const uint DEBUG_METALLIC = 9;
static const uint DEBUG_EMISSIVE = 10;
static const uint DEBUG_MOTION = 11;
static const uint DEBUG_MODEL = 12;
static const uint DEBUG_LIGHT_COUNT = 13;
static const uint DEBUG_MIP = 14;
static const uint DEBUG_REPROJECT = 15;
static const uint DEBUG_SUN_SHADOW = 16;
static const uint DEBUG_RT_PRIMARY = 17;
static const uint DEBUG_RT_DEPTH_ERROR = 18;
static const uint DEBUG_REACTIVE = 19;
static const uint DEBUG_VIEWMODEL = 20;
static const uint DEBUG_TRANSPARENT_OVERDRAW = 21;

// The material resolve draws these views itself (from the ID target and the triangle): it
// writes their colour as the albedo, which the lighting pass shows as it is.
bool is_resolve_debug_view(uint view) {
    return view == DEBUG_MESHLETS || view == DEBUG_INSTANCES || view == DEBUG_TRIANGLES || view == DEBUG_DEPTH || view == DEBUG_PHASES;
}

// The visible-meshlet list's regions: phase 1's occluders, phase 1's others, phase 2.
static const uint REGION_OCCLUDERS = 0;
static const uint REGION_PHASE1 = 1;
static const uint REGION_PHASE2 = 2;

// The control buffer (uint words): indirect arguments, list counters, overflow bits, statistics.
static const uint CTL_DISPATCH_JOBS1 = 0;     // x, y, z: workgroups of 64 meshlets, phase 1
static const uint CTL_DISPATCH_JOBS2 = 3;     // phase 2
static const uint CTL_DISPATCH_LATE_INSTANCES = 6;
static const uint CTL_DISPATCH_LATE_MESHLETS = 9;
static const uint CTL_TASKS = 12;             // 3 draws (one per region) of x, y, z task workgroups
static const uint CTL_JOBS1 = 21;             // counts
static const uint CTL_JOBS2 = 22;
static const uint CTL_LATE_INSTANCES = 23;
static const uint CTL_LATE_MESHLETS = 24;
static const uint CTL_VISIBLE = 25;           // 3 counts, one per region
static const uint CTL_OVERFLOW = 28;          // OVERFLOW_* bits
static const uint CTL_STATS = 32;             // STAT_* words from here
static const uint STAT_INSTANCES = 0;         // total, then 3 words per kind: instances, meshlets, triangles
static const uint STAT_PASS1 = 3;             // in instances that passed phase 1's instance test
static const uint STAT_PASS2 = 6;             // ... phase 2's
static const uint STAT_DRAWN1 = 9;            // drawn in phase 1 (instances: 0, only meshlets and triangles count)
static const uint STAT_DRAWN2 = 12;           // drawn in phase 2

static const uint CTL_RT = 48;                // the RT words: rays toward the sun, toward point lights, from
                                              // the camera; rt_depth_error's pixels compared, matched, left out
static const uint RT_SUN_RAYS = 0;
static const uint RT_LIGHT_RAYS = 1;
static const uint RT_CAMERA_RAYS = 2;
static const uint RT_DEPTH_COMPARED = 3;
static const uint RT_DEPTH_MATCHED = 4;
static const uint RT_DEPTH_EXCLUDED = 5;

// VisFrame.rt.x: where shadows come from (render::Config.shadows).
static const uint RT_SUN_RAY = 1;             // a ray query toward the sun
static const uint RT_LIGHT_RAY = 4;           // ray queries toward point lights

static const uint OVERFLOW_JOBS = 1;
static const uint OVERFLOW_LATE_INSTANCES = 2;
static const uint OVERFLOW_LATE_MESHLETS = 4;
static const uint OVERFLOW_VISIBLE = 8;
static const uint OVERFLOW_TRANSPARENT = 16;  // the transparent candidates (cull's appends)
static const uint OVERFLOW_TRANSPARENT_DRAWN = 32; // the sorted transparent list (transparent.slang)

// The transparent pass's words (render_vk/vis/transparent.ctx): the candidates the cull passes
// appended (blend meshlets in the frustum), then the meshlets drawn (the draw's count).
static const uint CTL_TRANSPARENT = 56;
static const uint TRANSPARENT_CANDIDATES = 8192;  // the list's first part
static const uint TRANSPARENT_MAX = 2048;         // its second: the sorted, drawn meshlets

// What the CPU writes per frame besides Globals.
struct VisFrame {
    float4 prev_right;      // last frame's camera right, w its projection x scale
    float4 prev_up;         // w its projection y scale
    float4 prev_fwd;        // w its near plane
    float4 prev_move;       // xyz: this frame's render space to last frame's (add), w last frame's far plane
    uint4 counts;           // x instances (statics, then this frame's), y statics, z FRAME_* flags, w debug view
    uint4 pyramid;          // x, y mip 0's size, z its levels
    uint4 regions;          // x, y, z each region's first visible index, w the list's capacity
    uint4 capacity;         // x jobs per phase, y late instances, z late meshlets, w a region's capacity
    float4 times;           // x this frame's time (s), y last frame's, z the largest wind sway (m)
    float4 grid0;           // the light grid's level 0: xyz its corner (render space), w its cell size (m)
    float4 grid1;           // level 1
    uint4 grid_dims;        // xyz cells a side per level, w the frame's lights
    float4 world;           // xyz the camera's world position modulo 4096 m (triplanar projection)
    float4 rt_eye;          // xyz the camera in RT space (a ray's origin = render space + this), w the far plane
    uint4 rt;               // x RT_* shadow flags, y point lights shadowed per pixel
    float4 viewmodel;       // the viewmodel warp (viewmodel.slang): x fov scale, y depth scale; zw last frame's
    float4 jitter;          // TAA: xy this frame's sub-pixel offset of every projection (NDC units), zw last frame's
    uint4 taa;              // x TAA_FLAG_*, y the TAA debug view (TAA_VIEW_*), z the jitter's phase, w the noise frame (0 at a settle's start)
    float4 output;          // the output's size: xy pixels, zw their reciprocals (the render size is g.screen's)
};

// VisFrame.taa.x
static const uint TAA_FLAG_ON = 1;            // TAA resolves (render::Aa::taa): otherwise the colour is copied
static const uint TAA_FLAG_HISTORY = 2;       // last frame's history is valid (not after a reset, cut, resize)
static const uint TAA_FLAG_SHARPEN = 4;       // RCAS after the resolve
static const uint TAA_FLAG_NOISE = 8;         // stochastic samples (the sun's disc, light radii) change per frame
static const uint TAA_FLAG_REFERENCE = 16;    // render::Aa::reference: every frame since the reset averaged evenly
static const uint TAA_FLAG_REACTIVE = 32;     // the reactive mask lowers the history's weight (render::Config.reactive)
// VisFrame.taa.y: TAA's own debug views (the lit picture otherwise: VisFrame.counts.w is none).
static const uint TAA_VIEW_NONE = 0;
static const uint TAA_VIEW_HISTORY_WEIGHT = 1;
static const uint TAA_VIEW_DISOCCLUSION = 2;
static const uint TAA_VIEW_JITTER = 3;

// A mesh: its bounding sphere (mesh space) and its meshlets.
struct VisMesh {
    float4 sphere;
    uint first_meshlet;
    uint meshlet_count;
    uint triangle_count;
    uint flags;             // MESH_*
};

// A meshlet: its bounds (mesh space; meshoptimizer's), its material, where its vertex indices
// and triangles are.
struct VisMeshlet {
    float4 sphere;          // xyz centre, w radius
    float4 cone;            // xyz axis, w cutoff: back-facing from c when dot(normalize(apex - c), axis) >= cutoff
    float3 apex;
    uint material;          // its section's material
    uint vertex_offset;     // into meshlet_vertices
    uint triangle_offset;   // byte offset into meshlet_triangles (a multiple of 4)
    uint vertex_count;
    uint triangle_count;
};

// A vertex, 32 bytes: position, normal (octahedral snorm16 x 2), colour (RGBA8 sRGB, r in the
// low byte), uv (u right, v down the image), 4 spare bytes.
struct VisVertex {
    float px, py, pz;
    uint normal;
    uint color;
    float u, v;
    uint spare;
};

// A material (render_vk/vis/material.ctx's GpuMaterial): read through material.slang only.
struct GpuMaterial {
    float4 base_color;      // linear rgba
    float4 emissive;        // rgb linear emission, w roughness
    float4 params;          // the shading model's
    float4 misc;            // x metallic, y alpha cutoff, zw uv scale
    uint4 textures;         // x colour, y normal, z ORM (NO_TEXTURE: none), w MATERIAL_* flags
};

// Last frame's transform of one of this frame's instances (render_vk/vis/motion.ctx).
struct PrevInstance {
    float4 rot;             // quaternion
    float4 pos;             // xyz: its origin in this frame's render space
    float4 scale;           // xyz
};

// A point light (render_vk/vis/lights.ctx).
struct PointLight {
    float4 pos_radius;      // xyz render space, w radius (m)
    float4 color;           // rgb linear, times its intensity; w 1 when it casts shadows
};

#ifdef VIS_WRITES
#define VIS_LIST RWStructuredBuffer
#else
#define VIS_LIST StructuredBuffer
#endif

[[vk::binding(7, 0)]] ConstantBuffer<VisFrame> vf;
[[vk::binding(8, 0)]] StructuredBuffer<uint4> instance_info;     // x mesh, y INSTANCE_* flags
[[vk::binding(9, 0)]] StructuredBuffer<VisMesh> meshes;
[[vk::binding(10, 0)]] StructuredBuffer<VisMeshlet> meshlets;
[[vk::binding(11, 0)]] StructuredBuffer<uint> meshlet_vertices;  // global vertex indices
[[vk::binding(12, 0)]] StructuredBuffer<uint> meshlet_triangles; // u8 triples, read as words
[[vk::binding(13, 0)]] StructuredBuffer<VisVertex> vertices;
[[vk::binding(14, 0)]] VIS_LIST<uint2> visible;                  // (instance, meshlet) per visible meshlet
[[vk::binding(15, 0)]] VIS_LIST<uint> control;
[[vk::binding(16, 0)]] VIS_LIST<uint4> jobs;                     // (instance, first meshlet, count, 0); phase 2 after capacity.x
[[vk::binding(17, 0)]] VIS_LIST<uint> late_instances;
[[vk::binding(18, 0)]] VIS_LIST<uint2> late_meshlets;
// (instance, meshlet): the transparent candidates, then from TRANSPARENT_CANDIDATES the sorted
// list the transparent pass draws (back to front).
[[vk::binding(60, 0)]] VIS_LIST<uint2> transparent;
[[vk::binding(19, 0)]] Texture2D<uint> id_image;
[[vk::binding(20, 0)]] Texture2D<float> depth_image;
[[vk::binding(21, 0)]] Texture2D<float> pyramid;                 // every mip, layout GENERAL
[[vk::binding(22, 0)]] [vk::image_format("r32f")] RWTexture2D<float> pyramid_mips[PYRAMID_MAX_LEVELS];
[[vk::binding(23, 0)]] [vk::image_format("rgba16f")] RWTexture2D<float4> hdr_out;
[[vk::binding(24, 0)]] SamplerState samplers[4];                 // 0 linear repeat 8x anisotropic, 1 nearest clamp, 2 linear clamp, 3 linear clamp mipmapped 8x anisotropic (far terrain colour)
[[vk::binding(25, 0)]] Texture2D<float4> textures[];             // 0: 1x1 white; render::upload_texture's
[[vk::binding(26, 0)]] StructuredBuffer<GpuMaterial> materials;
[[vk::binding(27, 0)]] StructuredBuffer<PrevInstance> prev_instances; // the frame's rows (from counts.y)
[[vk::binding(28, 0)]] StructuredBuffer<PointLight> lights;
[[vk::binding(29, 0)]] StructuredBuffer<uint2> light_cells;      // (first, count) per grid cell, level 0 then 1
[[vk::binding(30, 0)]] StructuredBuffer<uint> light_indices;
// The thin G-buffer (render_vk/vis/resolve.ctx says why each format).
[[vk::binding(31, 0)]] [vk::image_format("rgba8")] RWTexture2D<float4> gb_albedo;     // rgb sRGB-encoded albedo, a occlusion
[[vk::binding(32, 0)]] [vk::image_format("rgba16")] RWTexture2D<float4> gb_normal;    // xy shading normal, zw geometric (octahedral, 0..1)
[[vk::binding(33, 0)]] [vk::image_format("rgba8")] RWTexture2D<float4> gb_material;   // r roughness, g metallic, b model / 255, a the model's parameter
[[vk::binding(34, 0)]] [vk::image_format("r11f_g11f_b10f")] RWTexture2D<float3> gb_emissive;
// xy last frame's uv - this frame's (uv 0..1 across the screen, without jitter); z the point's view
// depth in last frame's view (m: TAA's disocclusion test); w 0.
[[vk::binding(35, 0)]] [vk::image_format("rgba16f")] RWTexture2D<float4> gb_motion;
[[vk::binding(36, 0)]] Texture2D<float4> history_in;             // last frame's lit picture (DEBUG_REPROJECT), rgb, a its view distance
[[vk::binding(37, 0)]] [vk::image_format("rgba16f")] RWTexture2D<float4> history_out;

// Skinning (render_vk/vis/skin.ctx, skin.slang): a skinned instance's vertices, written once a
// frame by the skin pass; its skin row (per frame row, from vf.counts.y): x this frame's skinned
// vertex of its mesh's vertex 0 (wrapping: add a global vertex index), y last frame's, z SKIN_*
// flags; `sphere` (mesh space) bounds it this frame. Palettes: 3 rows (a 3 x 4 matrix) a joint.
struct SkinRow {
    uint4 refs;
    float4 sphere;
};
static const uint SKIN_BOUNDS = 1;            // culled by the row's sphere (not the rest pose's bounds)
#ifdef SKIN_WRITES
[[vk::binding(90, 0)]] RWStructuredBuffer<VisVertex> skinned_vertices;
#else
[[vk::binding(90, 0)]] StructuredBuffer<VisVertex> skinned_vertices;
#endif
[[vk::binding(91, 0)]] StructuredBuffer<SkinRow> skin_rows;
[[vk::binding(92, 0)]] StructuredBuffer<float4> palettes;

bool is_skinned(uint instance) {
    return (instance_info[instance].y & INSTANCE_SKINNED) != 0;
}

// Vertex `index` (global) as instance `instance` draws it: skinned this frame, or the table's.
VisVertex fetch_vertex(uint instance, uint index) {
    if (is_skinned(instance)) {
        return skinned_vertices[index + skin_rows[instance - vf.counts.y].refs.x];
    }
    return vertices[index];
}

// The same vertex as last frame's skin pass wrote it (motion vectors).
VisVertex fetch_previous_vertex(uint instance, uint index) {
    if (is_skinned(instance)) {
        return skinned_vertices[index + skin_rows[instance - vf.counts.y].refs.y];
    }
    return vertices[index];
}

// The sphere culling tests for `local` (a mesh's or meshlet's, mesh space): a skinned instance's
// own this frame, every meshlet of it the same.
float4 find_cull_bounds(uint instance, float4 local) {
    if (is_skinned(instance)) {
        SkinRow r = skin_rows[instance - vf.counts.y];
        if ((r.refs.z & SKIN_BOUNDS) != 0) {
            return r.sphere;
        }
    }
    return local;
}


// TAA's jitter (PIPELINE.md, TAA): every pass that projects shears the projection by
// VisFrame.jitter.xy (NDC), so the pixel centres sample sub-pixel offsets that change every frame.
// Render space to clip space, jittered: what the rasterizer and the visibility buffer's
// barycentrics use.
float4 project_jittered(float3 p) {
    float4 c = project(p);
    c.xy += vf.jitter.xy * c.w;
    return c;
}


// The unjittered NDC of the point a pixel position (pixels from the top-left, a centre at
// x + 0.5) samples this frame: what a ray through the pixel needs.
float2 find_pixel_ndc(float2 pixel) {
    return pixel / g.screen.xy * 2.0 - 1.0 - vf.jitter.xy;
}

// A pixel's fixed noise, 0..1 (interleaved gradient noise, Jimenez 2014): where a stochastic
// sequence starts in that pixel (sun_shadow.slang's find_receiver_noise). `salt` decorrelates
// two uses in one pixel.
float find_pixel_noise(float2 pixel, uint salt) {
    float2 p = floor(pixel) + 5.588238 * float(salt) * 17.0;
    return frac(52.9829189 * frac(dot(p, float2(0.06711056, 0.00583715))));
}

// Push constants of every visibility pass: what the pass's draw or dispatch is.
struct VisPush {
    uint4 args;
};
[[vk::push_constant]] ConstantBuffer<VisPush> vp;

// Byte `k` of the meshlet triangle bytes.
uint load_triangle_byte(uint k) {
    return (meshlet_triangles[k >> 2] >> ((k & 3) * 8)) & 0xFF;
}

// Triangle `t` of meshlet `m`: three meshlet-local vertex numbers.
uint3 load_triangle(VisMeshlet m, uint t) {
    uint k = m.triangle_offset + t * 3;
    return uint3(load_triangle_byte(k), load_triangle_byte(k + 1), load_triangle_byte(k + 2));
}

// A unit vector from its octahedral form p (each -1..1).
float3 decode_octahedral(float2 p) {
    float3 n = float3(p.x, p.y, 1.0 - abs(p.x) - abs(p.y));
    float t = saturate(-n.z);
    n.x += n.x >= 0.0 ? -t : t;
    n.y += n.y >= 0.0 ? -t : t;
    return normalize(n);
}

// A unit vector's octahedral form (each -1..1).
float2 encode_octahedral(float3 n) {
    float3 a = n / (abs(n.x) + abs(n.y) + abs(n.z));
    if (a.z < 0.0) {
        float2 s = float2(a.x >= 0.0 ? 1.0 : -1.0, a.y >= 0.0 ? 1.0 : -1.0);
        return (1.0 - abs(a.yx)) * s;
    }
    return a.xy;
}

float3 vertex_position(VisVertex v) { return float3(v.px, v.py, v.pz); }
float2 vertex_uv(VisVertex v) { return float2(v.u, v.v); }

// The vertex normal (mesh space, unit).
float3 vertex_normal(VisVertex v) {
    int2 q = int2(int(v.normal << 16) >> 16, int(v.normal) >> 16);
    return decode_octahedral(max(float2(q) / 32767.0, -1.0));
}

// The vertex colour as MeshData holds it (render::Rgba8 read as UNORM): sRGB-encoded.
float4 vertex_color(VisVertex v) {
    uint c = v.color;
    return float4(c & 0xFF, (c >> 8) & 0xFF, (c >> 16) & 0xFF, c >> 24) / 255.0;
}

// A quaternion's inverse rotation.
float3 unrotate_by(float4 q, float3 v) {
    return rotate_by(float4(-q.xyz, q.w), v);
}
