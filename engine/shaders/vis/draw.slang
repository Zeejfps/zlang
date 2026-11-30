// The meshlet draw (render_vk/vis/draw.ctx): task + mesh shaders into the ID target (R32_UINT)
// and depth (D32, reversed). One indirect draw per region of the visible-meshlet list; push:
// x the region's first visible index, y its counter's word in `control`, z the region's capacity.
//   task      one workgroup per 32 visible meshlets: launches a mesh workgroup for each
//   mesh      one workgroup per visible meshlet: its vertices deformed (deform.slang) at this
//             frame's time, through the instance's transform (a viewmodel's then warped in view
//             space: viewmodel.slang) and common.slang's projection;
//             each triangle's ID per primitive; back faces culled here (as zero-area triangles)
//             unless the meshlet's material is double-sided (the pipeline culls nothing)
//   fragment  a mask material's alpha test (the material library's), then the ID, and the depth
//             with a per-meshlet tie-break (fs below)
#include "scene.slang"
#include "deform.slang"
#include "material.slang"
#include "viewmodel.slang"

static const uint MESHLETS_PER_TASK = 32;

struct Payload {
    uint first;             // the first visible index of this task's mesh workgroups
};

groupshared Payload payload;

[shader("amplification")]
[numthreads(1, 1, 1)]
void ts_main(uint3 group : SV_GroupID) {
    uint count = min(control[vp.args.y], vp.args.z);
    uint first = group.x * MESHLETS_PER_TASK;
    uint n = first < count ? min(MESHLETS_PER_TASK, count - first) : 0;
    payload.first = vp.args.x + first;
    DispatchMesh(n, 1, 1, payload);
}

struct MeshVertex {
    float4 clip : SV_Position;
    float2 uv : TEXCOORD0;                  // the mesh's (before uv_scale)
    float3 rel : TEXCOORD1;                 // render space, where it is lit (a viewmodel's world body)
    float4 color : TEXCOORD2;               // linear rgb, a
};

struct MeshPrimitive {
    uint id : SV_PrimitiveID;
};

groupshared float3 corner[MAX_MESHLET_VERTICES];

[shader("mesh")]
[numthreads(64, 1, 1)]
[outputtopology("triangle")]
void ms_main(
    uint thread : SV_GroupIndex,
    uint3 group : SV_GroupID,
    in payload Payload task,
    out vertices MeshVertex verts[MAX_MESHLET_VERTICES],
    out indices uint3 tris[MAX_MESHLET_TRIANGLES],
    out primitives MeshPrimitive prims[MAX_MESHLET_TRIANGLES])
{
    uint index = task.first + group.x;
    uint2 entry = visible[index];
    Instance inst = instances[entry.x];
    VisMeshlet m = meshlets[entry.y];
    GpuMaterial mat = materials[m.material];
    bool warped = is_viewmodel(entry.x);
    Instance lit = warped ? instances[find_lit_instance(entry.x)] : inst;
    SetMeshOutputCounts(m.vertex_count, m.triangle_count);
    if (thread < m.vertex_count) {
        VisVertex v = fetch_vertex(entry.x, meshlet_vertices[m.vertex_offset + thread]);

        float3 rel = instance_position(inst, deform_vertex(vertex_position(v), v, inst, mat, vf.times.x));
        float3 drawn = warped ? warp_viewmodel(rel) : rel;
        float4 c = vertex_color(v);
        verts[thread].clip = project_jittered(drawn);
        verts[thread].uv = vertex_uv(v);
        verts[thread].rel = warped ? instance_position(lit, deform_vertex(vertex_position(v), v, lit, mat, vf.times.x)) : rel;
        verts[thread].color = float4(srgb_to_linear(c.rgb), c.a);
        corner[thread] = drawn;
    }
    GroupMemoryBarrierWithGroupSync();
    bool two_sided = is_double_sided(mat);
    for (uint t = thread; t < m.triangle_count; t += 64) {
        uint3 tri = load_triangle(m, t);
        // Back-facing: the camera (the origin) behind the triangle's plane; counter-clockwise
        // seen from the front. A culled triangle is written with three equal indices: no area,
        // no fragment (SV_CullPrimitive is what this is for, but the validation layer's spirv-val
        // rejects slangc's bool array: friction/pipeline_materials.md).
        float3 a = corner[tri.x];
        float3 facing = cross(corner[tri.y] - a, corner[tri.z] - a);
        bool cull = !two_sided && dot(facing, a) >= 0.0;
        tris[t] = cull ? uint3(tri.x, tri.x, tri.x) : tri;
        prims[t].id = (index << TRIANGLE_BITS) | t;
    }
}

struct FragmentOut {
    uint id : SV_Target0;
    float depth : SV_DepthLessEqual;
};

// A mask material's alpha test, with the hardware's derivatives of the interpolated attributes
// (taken before any branch: the quad's pixels may be of other materials).
bool is_cut_away(uint material, float2 uv, float2 uv_dx, float2 uv_dy, float3 rel, float3 rel_dx, float3 rel_dy, float4 color, uint instance) {
    GpuMaterial m = materials[material];
    if (material_alpha(m) != ALPHA_MASK) {
        return false;
    }
    Instance inst = instances[instance];
    MaterialInputs i;
    i.position = rel;
    i.position_ddx = rel_dx;
    i.position_ddy = rel_dy;
    float3 geometric = normalize(cross(i.position_ddx, i.position_ddy));
    if (dot(geometric, rel) > 0.0) {
        geometric = -geometric;
    }
    i.geometric_normal = geometric;
    i.normal = geometric;
    i.uv = uv;
    i.uv_ddx = uv_dx;
    i.uv_ddy = uv_dy;
    i.vertex_color = color;
    i.tint = inst.tint.rgb;
    i.emissive_scale = 0.0;
    i.material = material;
    return is_alpha_tested_out(i);
}

// The ID, and the depth with a tie-break, so that which surface a pixel shows never depends on
// draw order. The visible list's order changes from frame to frame (atomic appends) and between
// phases, and surfaces that overlap in a plane (parts merged into one mesh, the same face in two
// instances) give depths equal to the last bits, or exactly. Any nudge added to the depth still
// collides somewhere with that noise; so the depth is cut to its upper 22 bits, one step down
// (at most 2^-13 relative: 1.2 mm at 10 m, and only farther, so early depth rejection still works
// and the pyramid stays conservative), and its low 10 bits hold the meshlet's key: 1023 - k,
// k = (the meshlet's index in its mesh + its instance's place key + 61 * its mesh's triangle
// count) mod 1024 (instance_info.w: a hash of its cell and position, render_vk/vis/scene.ctx's
// hash_instance_place; the triangle count parts two meshes at one place, a model's lit mesh and
// its glow; not the row, which depends on the order things streamed in). Depths then compare as
// (depth, key) pairs: a tie needs the same 22 bits and the same k; within a meshlet, ties follow
// primitive order, which is fixed. Done here, after the rasterizer's clipping and coverage.
[shader("fragment")]
FragmentOut fs_main(float4 pos : SV_Position, uint id : SV_PrimitiveID, float2 uv : TEXCOORD0, float3 rel : TEXCOORD1, float4 color : TEXCOORD2) {
    float2 uv_dx = ddx(uv);
    float2 uv_dy = ddy(uv);
    float3 rel_dx = ddx(rel);
    float3 rel_dy = ddy(rel);
    uint2 entry = visible[id >> TRIANGLE_BITS];
    if (is_cut_away(meshlets[entry.y].material, uv, uv_dx, uv_dy, rel, rel_dx, rel_dy, color, entry.x)) {
        discard;
    }
    VisMesh mesh = meshes[instance_info[entry.x].x];
    uint local = entry.y - mesh.first_meshlet;
    uint k = (local + instance_info[entry.x].w + mesh.triangle_count * 61) & 1023;
    uint bits = asuint(pos.z);
    FragmentOut o;
    o.id = id;
    o.depth = bits >= 2048 ? asfloat((((bits >> 10) - 1) << 10) | (1023 - k)) : 0.0;
    return o;
}
