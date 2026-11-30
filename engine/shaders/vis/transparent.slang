// The transparent pass (render_vk/vis/transparent.ctx; PIPELINE.md, Transparents): forward+ for
// blend materials (glass), after the deferred lighting, into `hdr`.
//   cs_main, mode SORT     one workgroup: the cull passes' candidates (blend meshlets in the
//                          frustum, the normal cone passed) tested against the final depth
//                          pyramid (bounds.slang; a viewmodel's never), then sorted back to front
//                          by their bounding sphere's distance (a bitonic sort in shared memory;
//                          ties by instance and meshlet, so the order never depends on the
//                          candidates' atomic append order) into the drawn list; its count is
//                          the draw's
//   ms_main                one draw per drawn meshlet (vkCmdDrawMeshTasksIndirectCountEXT, in
//                          the list's order: draws blend in order), its vertices placed as the
//                          ID pass places them (deformed, a viewmodel's warped), its triangles
//                          ranked back to front by their centroid's distance and written in that
//                          order (a meshlet's own layers: a lantern's far pane behind its near
//                          one); back faces culled unless the material is double-sided
//   fs_main                the material library (evaluate_material, hardware derivatives: the
//                          pass rasterises, so it has quads) and the deferred lighting's own
//                          lighting code (surface_lighting.slang: the sun's ray-traced
//                          visibility, the light grid and point-light shadow rays, the ambient,
//                          whose specular is the sky along the reflection), then the fog
//                          (sky.slang). Glass: the light reflected (specular, Fresnel-weighted by
//                          the BRDF) plus the surface's own diffuse times its opacity, over the
//                          light behind let through: (1 - F) (1 - opacity) x the base colour per
//                          channel (dual-source blending: dst x the second output + the first).
//                          The first output's alpha is the coverage, opacity + F (1 - opacity):
//                          the blend's alpha MAX keeps the largest over a pixel's layers
//   cs_main, mode RESOLVE  hdr's alpha (that coverage; the lighting wrote 0) into the reactive
//                          mask (R8) for TAA; the reactive and transparent_overdraw views
// Depth-tested against the opaque depth, no depth write.
#define VIS_WRITES
#include "scene.slang"
#include "deform.slang"
#include "material.slang"
#include "viewmodel.slang"
#include "bounds.slang"
#include "surface_lighting.slang"
#include "sky.slang"
#include "debug_view.slang"

static const uint MODE_SORT = 0;
static const uint MODE_RESOLVE = 1;
static const uint SORT_THREADS = 1024;

[[vk::binding(61, 0)]] [vk::image_format("r8")] RWTexture2D<float> reactive_out;

// ---- the sort (mode SORT)

groupshared float sort_keys[TRANSPARENT_MAX];       // the sphere's distance (m)
groupshared uint2 sort_items[TRANSPARENT_MAX];      // (instance, meshlet)
groupshared uint sort_count;

// Whether item a draws before item b: farther first, then by instance, then by meshlet.
bool is_drawn_before(float ka, uint2 a, float kb, uint2 b) {
    if (ka != kb) {
        return ka > kb;
    }
    if (a.x != b.x) {
        return a.x < b.x;
    }
    return a.y < b.y;
}

void sort_transparents(uint t) {
    if (t == 0) {
        sort_count = 0;
    }
    GroupMemoryBarrierWithGroupSync();
    uint candidates = min(control[CTL_TRANSPARENT], TRANSPARENT_CANDIDATES);
    bool occlusion = (vf.counts.z & FRAME_OCCLUSION) != 0;
    for (uint k = t; k < candidates; k += SORT_THREADS) {
        uint2 item = transparent[k];
        Instance inst = instances[item.x];
        VisMeshlet m = meshlets[item.y];
        Sphere s = place_sphere(item.x, inst, m.sphere);
        GpuMaterial mat = materials[m.material];
        if (material_model(mat) == MODEL_FOLIAGE) {
            s.r += abs(mat.params.x);
        }
        if (occlusion && !is_viewmodel(item.x) && is_occluded(s, this_eye())) {
            continue;
        }
        uint at;
        InterlockedAdd(sort_count, 1, at);
        if (at < TRANSPARENT_MAX) {
            sort_keys[at] = length(s.c);
            sort_items[at] = item;
        }
    }
    GroupMemoryBarrierWithGroupSync();
    uint kept = sort_count;
    uint n = min(kept, TRANSPARENT_MAX);
    uint size = 2;
    while (size < n) {
        size *= 2;
    }
    // Pad to a power of two with entries that sort last.
    for (uint k = n + t; k < size; k += SORT_THREADS) {
        sort_keys[k] = -1.0;
        sort_items[k] = uint2(0xFFFFFFFF, 0xFFFFFFFF);
    }
    GroupMemoryBarrierWithGroupSync();
    for (uint block = 2; block <= size; block *= 2) {
        for (uint stride = block / 2; stride > 0; stride /= 2) {
            for (uint i = t; i < size; i += SORT_THREADS) {
                uint j = i ^ stride;
                if (j > i) {
                    bool forward = (i & block) == 0;
                    bool before = is_drawn_before(sort_keys[i], sort_items[i], sort_keys[j], sort_items[j]);
                    if (before != forward) {
                        float kk = sort_keys[i];
                        sort_keys[i] = sort_keys[j];
                        sort_keys[j] = kk;
                        uint2 it = sort_items[i];
                        sort_items[i] = sort_items[j];
                        sort_items[j] = it;
                    }
                }
            }
            GroupMemoryBarrierWithGroupSync();
        }
    }
    for (uint k = t; k < n; k += SORT_THREADS) {
        transparent[TRANSPARENT_CANDIDATES + k] = sort_items[k];
    }
    if (t == 0) {
        control[CTL_TRANSPARENT + 1] = n;
        if (kept > TRANSPARENT_MAX) {
            InterlockedOr(control[CTL_OVERFLOW], OVERFLOW_TRANSPARENT_DRAWN);
        }
    }
}

// ---- the resolve (mode RESOLVE): 32 x 32 pixels a workgroup

void resolve_transparents(uint2 px) {
    if (px.x >= uint(g.screen.x) || px.y >= uint(g.screen.y)) {
        return;
    }
    float4 h = hdr_out[px];
    reactive_out[px] = h.a;
    uint view = vf.counts.w;
    if (view == DEBUG_REACTIVE) {
        hdr_out[px] = float4(show_debug(float3(h.a, h.a, h.a)), h.a);
    } else if (view == DEBUG_TRANSPARENT_OVERDRAW) {
        // Each layer added 1/16 to a black picture (fs_main).
        uint layers = uint(round(h.r * 16.0));
        float3 c = layers > 0 ? find_heat((layers - 1) * 4) : float3(0.0, 0.0, 0.0);
        if (layers == 0 && id_image.Load(int3(px, 0)) != NO_ID) {
            c = srgb_to_linear(gb_albedo[px].rgb) * 0.25;
        }
        hdr_out[px] = float4(show_debug(c), h.a);
    }
}

[shader("compute")]
[numthreads(1024, 1, 1)]
void cs_main(uint3 group : SV_GroupID, uint3 thread : SV_GroupThreadID) {
    if (vp.args.x == MODE_SORT) {
        sort_transparents(thread.x);
    } else {
        resolve_transparents(uint2(group.x * 32 + (thread.x & 31), group.y * 32 + (thread.x >> 5)));
    }
}

// ---- the draw

struct TransparentVertex {
    float4 clip : SV_Position;
    float2 uv : TEXCOORD0;                  // the mesh's (before uv_scale)
    float3 rel : TEXCOORD1;                 // render space, where it is lit (a viewmodel's world body)
    float4 color : TEXCOORD2;               // linear rgb, a
    float3 normal : TEXCOORD3;              // the vertex normal in render space, where it is lit
    float3 seen : TEXCOORD4;                // render space, as drawn (a viewmodel's warped): the fog's
};

// The draw (the drawn list's index) << 7 | triangle, and TRIANGLE_BACK when it is drawn facing
// away (a double-sided material's back face).
static const uint TRIANGLE_BACK = 0x80000000;

struct TransparentPrimitive {
    uint id : SV_PrimitiveID;
};

groupshared float3 drawn_corner[MAX_MESHLET_VERTICES];
groupshared float triangle_distance[MAX_MESHLET_TRIANGLES];
groupshared bool triangle_back[MAX_MESHLET_TRIANGLES];

[shader("mesh")]
[numthreads(64, 1, 1)]
[outputtopology("triangle")]
void ms_main(
    uint thread : SV_GroupIndex,
    uint draw : SV_DrawIndex,
    out vertices TransparentVertex verts[MAX_MESHLET_VERTICES],
    out indices uint3 tris[MAX_MESHLET_TRIANGLES],
    out primitives TransparentPrimitive prims[MAX_MESHLET_TRIANGLES])
{
    uint2 entry = transparent[TRANSPARENT_CANDIDATES + draw];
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
        verts[thread].normal = rotate_by(lit.rot, vertex_normal(v) / lit.scale_cell.xyz);
        verts[thread].seen = drawn;
        drawn_corner[thread] = drawn;
    }
    GroupMemoryBarrierWithGroupSync();
    // Each triangle's distance (its centroid's, as drawn); back faces (unless double-sided) -1.
    bool two_sided = is_double_sided(mat);
    for (uint t = thread; t < m.triangle_count; t += 64) {
        uint3 tri = load_triangle(m, t);
        float3 a = drawn_corner[tri.x];
        float3 b = drawn_corner[tri.y];
        float3 c = drawn_corner[tri.z];
        bool back = dot(cross(b - a, c - a), a) >= 0.0;
        triangle_back[t] = back;
        triangle_distance[t] = back && !two_sided ? -1.0 : length((a + b + c) / 3.0);
    }
    GroupMemoryBarrierWithGroupSync();
    // Written back to front: a triangle's place is how many draw before it (farther, or as far
    // and earlier in the meshlet).
    for (uint t = thread; t < m.triangle_count; t += 64) {
        float d = triangle_distance[t];
        uint rank = 0;
        for (uint j = 0; j < m.triangle_count; j++) {
            float e = triangle_distance[j];
            if (e > d || (e == d && j < t)) {
                rank++;
            }
        }
        uint3 tri = load_triangle(m, t);
        tris[rank] = d < 0.0 ? uint3(tri.x, tri.x, tri.x) : tri;
        prims[rank].id = (draw << TRIANGLE_BITS) | t | (triangle_back[t] ? TRIANGLE_BACK : 0);
    }
}

struct TransparentOut {
    [[vk::location(0)]] float4 add : SV_Target0;                    // light added; a the coverage
    [[vk::location(0), vk::index(1)]] float4 transmit : SV_Target1; // the light behind let through
};

[shader("fragment")]
TransparentOut fs_main(float4 pos : SV_Position, uint id : SV_PrimitiveID, float2 uv : TEXCOORD0, float3 rel : TEXCOORD1, float4 color : TEXCOORD2, float3 normal : TEXCOORD3, float3 seen : TEXCOORD4) {
    // Hardware derivatives, before any branch.
    float2 uv_dx = ddx(uv);
    float2 uv_dy = ddy(uv);
    float3 rel_dx = ddx(rel);
    float3 rel_dy = ddy(rel);
    uint2 entry = transparent[TRANSPARENT_CANDIDATES + ((id & ~TRIANGLE_BACK) >> TRIANGLE_BITS)];
    bool back = (id & TRIANGLE_BACK) != 0;
    bool warped = is_viewmodel(entry.x);
    uint instance = warped ? find_lit_instance(entry.x) : entry.x;
    Instance inst = instances[instance];
    uint view = vf.counts.w;
    TransparentOut o;
    o.add = float4(0.0, 0.0, 0.0, 0.0);
    o.transmit = float4(1.0, 1.0, 1.0, 0.0);
    if (view == DEBUG_VIEWMODEL) {
        o.add = float4(warped ? show_debug(float3(0.75, 0.75, 0.75)) : float3(0.0, 0.0, 0.0), 0.0);
        o.transmit = float4(warped ? float3(0.0, 0.0, 0.0) : float3(1.0, 1.0, 1.0), 0.0);
        return o;
    }
    if (view == DEBUG_TRANSPARENT_OVERDRAW) {
        o.add = float4(1.0 / 16.0, 0.0, 0.0, 0.0);
        return o;
    }
    MaterialInputs i;
    i.position = rel;
    i.position_ddx = rel_dx;
    i.position_ddy = rel_dy;
    // The side seen: the vertex normal's, flipped on a back face (a double-sided pane's back is
    // lit as the side the viewer sees); the geometric normal on that side.
    float3 n = normalize(normal);
    if (back) {
        n = -n;
    }
    float3 geometric = normalize(cross(rel_dx, rel_dy));
    if (dot(geometric, n) < 0.0) {
        geometric = -geometric;
    }
    i.geometric_normal = geometric;
    i.normal = n;
    i.uv = uv;
    i.uv_ddx = uv_dx;
    i.uv_ddy = uv_dy;
    i.vertex_color = color;
    i.tint = inst.tint.rgb;
    i.emissive_scale = inst.pos_emissive.w;
    i.material = meshlets[entry.y].material;
    Surface s = evaluate_material(i);

    // Seen along the pixel's ray; lit where it is (a viewmodel's unwarped place).
    float3 v = -find_camera_ray(pos.xy);
    float opacity = saturate(s.opacity);
    float3 add;
    float3 transmit;
    float coverage;
    if (s.model == MODEL_UNLIT) {
        add = s.albedo * opacity + s.emissive;
        transmit = float3(1.0, 1.0, 1.0) * (1.0 - opacity);
        coverage = opacity;
    } else {
        ShadowReceiver rcv;
        rcv.position = rel;
        rcv.normal = geometric;
        rcv.instance = instance;
        rcv.reach = 0.0;
        rcv.noise = find_receiver_noise(pos.xy);
        LitParts lit = gather_light(s, rel, v, geometric, rcv);
        float nv = saturate(dot(s.normal, v));
        float fresnel = find_luminance(fresnel_schlick(find_f0(s), nv));
        add = lit.specular + lit.diffuse * opacity + s.emissive;
        transmit = s.albedo * ((1.0 - fresnel) * (1.0 - opacity));
        coverage = opacity + fresnel * (1.0 - opacity);
    }
    // The fog between the eye and the glass: over its own light as over an opaque surface's,
    // weighted by its coverage (the light behind was fogged by the lighting pass already).
    // apply_fog is affine in its colour: apply_fog(c) - (1 - coverage) apply_fog(0) = c T + coverage x in-scattered.
    add = apply_fog(add, seen) - (1.0 - coverage) * apply_fog(float3(0.0, 0.0, 0.0), seen);
    if (view == DEBUG_NONE || view == DEBUG_REACTIVE) {
        o.add = float4(max(add, 0.0), coverage);
        o.transmit = float4(saturate(transmit), 0.0);
    } else {
        // Other debug views show the opaque G-buffer: the transparents add nothing.
        o.add = float4(0.0, 0.0, 0.0, coverage);
    }
    return o;
}
