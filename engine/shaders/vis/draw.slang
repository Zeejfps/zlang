// The meshlet draw (render_vk/vis/draw.ctx): task + mesh shaders into the ID target (R32_UINT)
// and depth (D32, reversed). One indirect draw per region of the visible-meshlet list; push:
// x the region's first visible index, y its counter's word in `control`, z the region's capacity.
//   task      one workgroup per 32 visible meshlets: launches a mesh workgroup for each
//   mesh      one workgroup per visible meshlet: its vertices through the instance's transform
//             and the forward path's projection; each triangle's ID per primitive
//   fragment  writes the ID, and the depth with a per-meshlet tie-break (fs below)
#include "scene.slang"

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
};

struct MeshPrimitive {
    uint id : SV_PrimitiveID;
};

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
    SetMeshOutputCounts(m.vertex_count, m.triangle_count);
    if (thread < m.vertex_count) {
        VisVertex v = vertices[meshlet_vertices[m.vertex_offset + thread]];
        verts[thread].clip = project(instance_position(inst, vertex_position(v)));
    }
    for (uint t = thread; t < m.triangle_count; t += 64) {
        tris[t] = load_triangle(m, t);
        prims[t].id = (index << TRIANGLE_BITS) | t;
    }
}

struct FragmentOut {
    uint id : SV_Target0;
    float depth : SV_DepthLessEqual;
};

// The ID, and the depth with a tie-break, so that which surface a pixel shows never depends on
// draw order. The visible list's order changes from frame to frame (atomic appends) and between
// phases, and surfaces that overlap in a plane (parts merged into one mesh, the same face in two
// instances) give depths equal to the last bits, or exactly. Any nudge added to the depth still
// collides somewhere with that noise; so the depth is cut to its upper 22 bits, one step down
// (at most 2^-13 relative: 1.2 mm at 10 m, and only farther, so early depth rejection still works
// and the pyramid stays conservative), and its low 10 bits hold the meshlet's key: 1023 - k,
// k = (the meshlet's index in its mesh + 61 * its instance) mod 1024. Depths then compare as
// (depth, key) pairs: a tie needs the same 22 bits and the same k; within a meshlet, ties follow
// primitive order, which is fixed. Done here, after the rasterizer's clipping and coverage.
[shader("fragment")]
FragmentOut fs_main(float4 pos : SV_Position, uint id : SV_PrimitiveID) {
    uint2 entry = visible[id >> TRIANGLE_BITS];
    uint local = entry.y - meshes[instance_info[entry.x].x].first_meshlet;
    uint k = (local + entry.x * 61) & 1023;
    uint bits = asuint(pos.z);
    FragmentOut o;
    o.id = id;
    o.depth = bits >= 2048 ? asfloat((((bits >> 10) - 1) << 10) | (1023 - k)) : 0.0;
    return o;
}
