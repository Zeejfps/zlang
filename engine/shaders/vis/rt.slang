// Ray queries into the RT scene (render_vk/vis/rt.ctx; PIPELINE.md, RT scene): the TLAS over
// the frame's instances, a BLAS per mesh (each section a geometry), and the tables a hit is read
// back through. Inline ray queries (SPIR-V RayQueryKHR) from compute shaders.
//   trace_shadow_ray      1 when nothing that casts shadows lies on a segment, 0 when something
//                         does: blend materials let it through, masked ones are alpha-tested
//                         on the hit, a swaying receiver's own rest pose nearby is ignored
//   trace_closest         the nearest surface along a ray, as a Hit
//   fetch_hit             a hit's triangle read back: render-space position, normals, uv,
//                         vertex colour, material: what GI hit shading feeds
//                         evaluate_material_coarse (make_hit_inputs)
// Rays are given in render space (camera at the origin): the TLAS is in RT space, render space
// moved by VisFrame.rt_eye. The BLASes hold the rest pose: foliage doesn't sway in the RT scene.
#pragma once
#include "scene.slang"
#include "material.slang"

[[vk::binding(38, 0)]] RaytracingAccelerationStructure scene_tlas;
[[vk::binding(39, 0)]] StructuredBuffer<uint4> rt_meshes;       // by mesh: x first geometry, y geometries, z RT_* of any, w triangles
[[vk::binding(40, 0)]] StructuredBuffer<uint4> rt_geometries;   // x first index, y triangles, z material, w RT_*
[[vk::binding(41, 0)]] StructuredBuffer<uint> rt_indices;       // three global vertex indices per triangle

// RT geometry flags (rt_geometries[].w; rt_meshes[].z has every section's).
static const uint RT_MASKED = 1;
static const uint RT_BLEND = 2;
static const uint RT_DEFORMS = 4;
static const uint RT_DOUBLE_SIDED = 8;

// Instance masks: what each kind of ray sees (rt.ctx's RT_MASK_*).
static const uint RT_MASK_SHADOW = 1;
static const uint RT_MASK_CAMERA = 2;
static const uint RT_MASK_BOUNCE = 4;

// The rays this thread traced, by kind (the caller adds them to the control words).
static uint rt_sun_rays = 0;
static uint rt_light_rays = 0;
static uint rt_camera_rays = 0;

// A ray's hit: the instance (its table row), the BLAS geometry (its mesh's section), the
// triangle in it, the hit's barycentrics (of vertices 1 and 2), its distance along the ray,
// its render-space position, the triangle's geometric normal (unit; counter-clockwise front),
// and the section's material. `found` false: nothing within the ray's range.
struct Hit {
    bool found;
    uint instance;
    uint geometry;
    uint primitive;
    float2 barycentrics;
    float t;
    float3 position;
    float3 geometric_normal;
    uint material;
};

// A hit's triangle read back from the scene tables.
struct HitPoint {
    uint instance;
    uint material;
    uint flags;             // the section's RT_*
    float3 position;        // render space
    float3 geometric_normal;// unit, counter-clockwise front
    float3 normal;          // the interpolated vertex normal, unit, same side as geometric_normal
    float2 uv;
    float4 vertex_color;    // rgb linear, a
};

uint4 read_rt_geometry(uint instance, uint geometry) {
    uint4 mesh = rt_meshes[instance_info[instance].x];
    return rt_geometries[mesh.x + geometry];
}

// The point at barycentrics `bary` of triangle `primitive` of `geometry` of `instance`: what
// GI hit shading needs (written once here; trace_shadow_ray's alpha test and rt_primary use it).
HitPoint fetch_hit(uint instance, uint geometry, uint primitive, float2 bary) {
    uint4 geo = read_rt_geometry(instance, geometry);
    Instance inst = instances[instance];
    uint first = geo.x + primitive * 3;
    float3 w = float3(1.0 - bary.x - bary.y, bary.x, bary.y);
    float3 scale = inst.scale_cell.xyz;
    HitPoint h;
    h.instance = instance;
    h.material = geo.z;
    h.flags = geo.w;
    float3 p[3];
    h.normal = float3(0.0, 0.0, 0.0);
    h.uv = float2(0.0, 0.0);
    h.vertex_color = float4(0.0, 0.0, 0.0, 0.0);
    for (uint k = 0; k < 3; k++) {
        VisVertex v = fetch_vertex(instance, rt_indices[first + k]);

        p[k] = instance_position(inst, vertex_position(v));
        h.normal += rotate_by(inst.rot, vertex_normal(v) / scale) * w[k];
        h.uv += vertex_uv(v) * w[k];
        float4 c = vertex_color(v);
        h.vertex_color += float4(srgb_to_linear(c.rgb), c.a) * w[k];
    }
    h.position = p[0] * w.x + p[1] * w.y + p[2] * w.z;
    h.geometric_normal = normalize(cross(p[1] - p[0], p[2] - p[0]));
    h.normal = normalize(h.normal);
    return h;
}

// A hit point as the material library's inputs (no gradients: evaluate_material_coarse and
// is_alpha_tested_out_coarse read it).
MaterialInputs make_hit_inputs(HitPoint h) {
    Instance inst = instances[h.instance];
    MaterialInputs i;
    i.position = h.position;
    i.position_ddx = float3(0.0, 0.0, 0.0);
    i.position_ddy = float3(0.0, 0.0, 0.0);
    i.geometric_normal = h.geometric_normal;
    i.normal = h.normal;
    i.uv = h.uv;
    i.uv_ddx = float2(0.0, 0.0);
    i.uv_ddy = float2(0.0, 0.0);
    i.vertex_color = h.vertex_color;
    i.tint = inst.tint.rgb;
    i.emissive_scale = inst.pos_emissive.w;
    i.material = h.material;
    return i;
}

// Whether a candidate (a non-opaque section's triangle) stops the ray: a blend material never
// (the opaque path doesn't draw it either); within `self_reach` of the origin, never the
// receiver's own instance (a swaying leaf's rest pose); a masked material where its alpha test
// keeps the point, at mip 0 (the cutout's full detail); else always.
bool is_candidate_solid(uint instance, uint geometry, uint primitive, float2 bary, float t, uint self_instance, float self_reach) {
    uint4 geo = read_rt_geometry(instance, geometry);
    if ((geo.w & RT_BLEND) != 0) {
        return false;
    }
    if (instance == self_instance && t < self_reach) {
        return false;
    }
    if ((geo.w & RT_MASKED) != 0) {
        HitPoint h = fetch_hit(instance, geometry, primitive, bary);
        return !is_alpha_tested_out_coarse(make_hit_inputs(h), 0.0);
    }
    return true;
}

RayDesc make_ray(float3 origin, float3 direction, float t_min, float t_max) {
    RayDesc ray;
    ray.Origin = origin + vf.rt_eye.xyz;
    ray.Direction = direction;
    ray.TMin = t_min;
    ray.TMax = t_max;
    return ray;
}

// 1 when nothing that casts shadows (RT_MASK_SHADOW) lies between render-space `origin` and
// `t_max` along unit `direction`, else 0; the caller has moved the origin off its surface.
// `self_instance` (NO_ID: none) is ignored nearer than `self_reach`.
float trace_shadow_ray_from(float3 origin, float3 direction, float t_max, uint self_instance, float self_reach) {
    RayQuery<RAY_FLAG_ACCEPT_FIRST_HIT_AND_END_SEARCH | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> q;
    q.TraceRayInline(scene_tlas, RAY_FLAG_NONE, RT_MASK_SHADOW, make_ray(origin, direction, 0.0, t_max));
    while (q.Proceed()) {
        if (q.CandidateType() == CANDIDATE_NON_OPAQUE_TRIANGLE
            && is_candidate_solid(q.CandidateInstanceID(), q.CandidateGeometryIndex(), q.CandidatePrimitiveIndex(),
                q.CandidateTriangleBarycentrics(), q.CandidateTriangleRayT(), self_instance, self_reach)) {
            q.CommitNonOpaqueTriangleHit();
        }
    }
    return q.CommittedStatus() == COMMITTED_TRIANGLE_HIT ? 0.0 : 1.0;
}

float trace_shadow_ray(float3 origin, float3 direction, float t_max) {
    return trace_shadow_ray_from(origin, direction, t_max, NO_ID, 0.0);
}

// The nearest surface `mask` sees along unit `direction` from render-space `origin`, between
// t_min and t_max; `flags` adds RAY_FLAG_*s (RAY_FLAG_CULL_BACK_FACING_TRIANGLES: as the raster
// culls; instances with a double-sided section keep both faces).
Hit trace_closest_within(float3 origin, float3 direction, float t_min, float t_max, uint mask, uint flags) {
    RayQuery<RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> q;
    q.TraceRayInline(scene_tlas, flags, mask, make_ray(origin, direction, t_min, t_max));
    while (q.Proceed()) {
        if (q.CandidateType() == CANDIDATE_NON_OPAQUE_TRIANGLE
            && is_candidate_solid(q.CandidateInstanceID(), q.CandidateGeometryIndex(), q.CandidatePrimitiveIndex(),
                q.CandidateTriangleBarycentrics(), q.CandidateTriangleRayT(), NO_ID, 0.0)) {
            q.CommitNonOpaqueTriangleHit();
        }
    }
    Hit h;
    h.found = q.CommittedStatus() == COMMITTED_TRIANGLE_HIT;
    h.instance = 0;
    h.geometry = 0;
    h.primitive = 0;
    h.barycentrics = float2(0.0, 0.0);
    h.t = t_max;
    h.position = origin + direction * t_max;
    h.geometric_normal = -direction;
    h.material = 0;
    if (h.found) {
        h.instance = q.CommittedInstanceID();
        h.geometry = q.CommittedGeometryIndex();
        h.primitive = q.CommittedPrimitiveIndex();
        h.barycentrics = q.CommittedTriangleBarycentrics();
        h.t = q.CommittedRayT();
        h.position = origin + direction * h.t;
        HitPoint p = fetch_hit(h.instance, h.geometry, h.primitive, h.barycentrics);
        h.geometric_normal = p.geometric_normal;
        h.material = p.material;
    }
    return h;
}

// The nearest surface camera rays see along `direction` from `origin`, to the far plane.
Hit trace_closest(float3 origin, float3 direction) {
    return trace_closest_within(origin, direction, 0.0, vf.rt_eye.w, RT_MASK_CAMERA, RAY_FLAG_NONE);
}
