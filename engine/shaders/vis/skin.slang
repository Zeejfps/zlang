// The skin pass (render_vk/vis/skin.ctx; PIPELINE.md, Skinning): one skinned instance a dispatch,
// a thread a vertex. Its mesh's vertex span holds n bind-pose vertices, then n skin records
// (skin.ctx's make_skin_record: weights in px, py, pz, u; joints as u16 pairs in normal and
// colour). Writes the vertex skinned by the instance's palette (mesh space: the instance's
// transform is applied where it is drawn), its normal through the same matrices, colour and uv
// copied, into the skinned vertex buffer.
//   vp.args: x the mesh's first vertex (global), y its vertex count, z its palette's first row,
//            w where its skinned vertices go

#define SKIN_WRITES
#include "scene.slang"

float3 apply_joint(uint row, float4 p) {
    return float3(dot(palettes[row], p), dot(palettes[row + 1], p), dot(palettes[row + 2], p));
}

[shader("compute")]
[numthreads(64, 1, 1)]
void cs_main(uint3 id : SV_DispatchThreadID) {
    uint i = id.x;
    uint n = vp.args.y;
    if (i >= n) {
        return;
    }
    uint first = vp.args.x;
    VisVertex v = vertices[first + i];
    VisVertex s = vertices[first + n + i];
    float4 w = float4(s.px, s.py, s.pz, s.u);
    uint4 j = uint4(s.normal & 0xFFFF, s.normal >> 16, s.color & 0xFFFF, s.color >> 16);
    float3 p = vertex_position(v);
    float3 nrm = vertex_normal(v);
    float3 sp = float3(0.0, 0.0, 0.0);
    float3 sn = float3(0.0, 0.0, 0.0);
    float total = 0.0;
    for (uint k = 0; k < 4; k++) {
        if (w[k] > 0.0) {
            uint row = vp.args.z + j[k] * 3;
            sp += w[k] * apply_joint(row, float4(p, 1.0));
            sn += w[k] * apply_joint(row, float4(nrm, 0.0));
            total += w[k];
        }
    }
    VisVertex o = v;
    if (total > 0.0) {
        sp /= total;
        float2 e = encode_octahedral(normalize(sn));
        int2 q = int2(round(clamp(e, -1.0, 1.0) * 32767.0));
        o.px = sp.x;
        o.py = sp.y;
        o.pz = sp.z;
        o.normal = (uint(q.x) & 0xFFFF) | (uint(q.y) << 16);
    }
    skinned_vertices[vp.args.w + i] = o;
}
