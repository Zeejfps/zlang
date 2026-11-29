// The visibility path's descriptor set: one for every visibility pass (render_vk/vis/vis.ctx
// lists the bindings). Bindings 0, 1, 2, 4, 5 are common.slang's: the frame's Globals, the
// instance table (static rows first, then this frame's), the cell offsets, the shadow atlas and
// its comparison sampler; so the forward path's shading functions work here unchanged.
// Layouts match render_vk/vis/scene.ctx field for field (float4s, uint4s and scalars only).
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

// Instance flags (instance_info[i].y).
static const uint INSTANCE_OCCLUDER = 1;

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

static const uint OVERFLOW_JOBS = 1;
static const uint OVERFLOW_LATE_INSTANCES = 2;
static const uint OVERFLOW_LATE_MESHLETS = 4;
static const uint OVERFLOW_VISIBLE = 8;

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
};

// A mesh: its bounding sphere (mesh space) and its meshlets.
struct VisMesh {
    float4 sphere;
    uint first_meshlet;
    uint meshlet_count;
    uint triangle_count;
    uint pad;
};

// A meshlet: its bounds (mesh space; meshoptimizer's), where its vertex indices and triangles are.
struct VisMeshlet {
    float4 sphere;          // xyz centre, w radius
    float4 cone;            // xyz axis, w cutoff: back-facing from c when dot(normalize(apex - c), axis) >= cutoff
    float4 apex;            // xyz
    uint vertex_offset;     // into meshlet_vertices
    uint triangle_offset;   // byte offset into meshlet_triangles (a multiple of 4)
    uint vertex_count;
    uint triangle_count;
};

// A vertex, 32 bytes: position, normal, colour (RGBA8 sRGB, r in the low byte), uv (two f16,
// unused until the material step).
struct VisVertex {
    float px, py, pz;
    float nx, ny, nz;
    uint color;
    uint uv;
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
[[vk::binding(19, 0)]] Texture2D<uint> id_image;
[[vk::binding(20, 0)]] Texture2D<float> depth_image;
[[vk::binding(21, 0)]] Texture2D<float> pyramid;                 // every mip, layout GENERAL
[[vk::binding(22, 0)]] [vk::image_format("r32f")] RWTexture2D<float> pyramid_mips[PYRAMID_MAX_LEVELS];
[[vk::binding(23, 0)]] [vk::image_format("rgba16f")] RWTexture2D<float4> hdr_out;
[[vk::binding(24, 0)]] SamplerState samplers[2];                 // 0 linear repeat, 1 nearest clamp
[[vk::binding(25, 0)]] Texture2D<float4> textures[];             // 0: 1x1 white; the material step fills the rest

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

float3 vertex_position(VisVertex v) { return float3(v.px, v.py, v.pz); }
float3 vertex_normal(VisVertex v) { return float3(v.nx, v.ny, v.nz); }

// The vertex colour as the forward path's vertex input reads it (UNORM), sRGB-encoded.
float4 vertex_color(VisVertex v) {
    uint c = v.color;
    return float4(c & 0xFF, (c >> 8) & 0xFF, (c >> 16) & 0xFF, c >> 24) / 255.0;
}
