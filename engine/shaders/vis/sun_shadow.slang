// How much of the sun reaches a point: one function, called by the deferred lighting (and later
// forward+). A ray query toward the sun (rt.slang) over the whole view distance; with
// render::Shadows::atlas, the forward path's shadow atlas instead (common.slang's
// sun_visibility: a test reference); with `off`, lit. Deterministic: the TAA step adds the
// jitter over the sun's disc as one parameter, `float2 disc`, of find_sun_visibility, which it
// passes to find_sun_direction (a point of the disc instead of its centre); TAA resolves it.
//
// Where a shadow ray starts (make_shadow_receiver, find_shadow_origin): the pixel's point on
// the triangle the raster drew (the ID target's triangle and the pixel's barycentrics, not the
// depth's 22 bits), lifted onto the smooth surface its vertex normals describe (Hanika 2021,
// "Hacking the shadow terminator": by how far the point lies below each vertex's tangent plane,
// weighted by its barycentric), so a faceted sphere's or hill's terminator isn't a staircase of
// its facets shadowing each other; then off the surface along its geometric normal, on the side
// facing the light, by find_shadow_bias: 1 mm plus 2e-5 of the distance, against the rounding
// between the raster's transform and the TLAS's (f32 steps of 31 um at 400 m from RT space's
// origin). The BLAS has the very triangle the raster drew (rest pose, same vertices), so nothing
// more is needed against acne, and 2 mm at 50 m is far below what shows as a shadow detached
// from its caster. Taking the light's side of the geometric normal (not the viewer's) keeps the
// origin out of its own triangle for double-sided leaves lit from behind, and at grazing sun
// angles. A swaying receiver (foliage) ignores its own instance within twice the largest sway:
// its rest pose in the BLAS is up to the sway away from what was drawn.
#pragma once
#include "rt.slang"
#include "visibility.slang"

// A surface point whose shadows are traced.
struct ShadowReceiver {
    float3 position;        // render space
    float3 normal;          // geometric, unit (either side)
    uint instance;          // its instance row; NO_ID: none
    float reach;            // how far its instance's rest pose may be from what was drawn (m): the sway, else 0
};

float find_shadow_bias(float dist) {
    return 0.001 + dist * 2e-5;
}

// The receiver drawn at `pixel` as visible-ID `vid`, whose geometric normal (toward the
// viewer) is `geometric`: its lifted point (above), the normal, its instance, and its sway.
ShadowReceiver make_shadow_receiver(uint vid, float2 pixel, float3 geometric) {
    VisTriangle t = fetch_triangle(vid);
    Barycentrics b = compute_barycentrics(project(t.p[0]), project(t.p[1]), project(t.p[2]), pixel, g.screen.xy);
    float3 p = interpolate(b, t.p[0], t.p[1], t.p[2]);
    float3 face = cross(t.p[1] - t.p[0], t.p[2] - t.p[0]);
    float side = dot(face, geometric) >= 0.0 ? 1.0 : -1.0;
    float3 scale = t.inst.scale_cell.xyz;
    float3 lifted = p;
    for (uint k = 0; k < 3; k++) {
        float3 n = normalize(rotate_by(t.inst.rot, vertex_normal(t.v[k]) / scale)) * side;
        lifted += n * (max(dot(t.p[k] - p, n), 0.0) * b.b[k]);
    }
    ShadowReceiver r;
    r.position = lifted;
    r.normal = geometric;
    r.instance = t.instance;
    r.reach = (meshes[instance_info[t.instance].x].flags & MESH_DEFORMS) != 0 ? vf.times.z : 0.0;
    return r;
}

// The shadow ray's origin toward light direction `l`.
float3 find_shadow_origin(ShadowReceiver r, float3 l) {
    float3 n = dot(r.normal, l) >= 0.0 ? r.normal : -r.normal;
    return r.position + n * find_shadow_bias(length(r.position));
}

// The direction toward the sun's centre. The TAA step makes it a point of the sun's disc.
float3 find_sun_direction() {
    return g.sun_dir.xyz;
}

// A ray toward the sun from `r` along `l`, over the view distance: 1 lit, 0 shadowed.
float trace_sun_ray(ShadowReceiver r, float3 l) {
    rt_sun_rays += 1;
    return trace_shadow_ray_from(find_shadow_origin(r, l), l, vf.rt_eye.w, r.instance, 2.0 * r.reach);
}

// 1 lit, 0 shadowed.
float find_sun_visibility(ShadowReceiver r) {
    uint mode = vf.rt.x;
    if ((mode & RT_SUN_ATLAS) != 0) {
        return sun_visibility(r.position, r.normal);
    }
    if ((mode & RT_SUN_RAY) == 0) {
        return 1.0;
    }
    return trace_sun_ray(r, find_sun_direction());
}
