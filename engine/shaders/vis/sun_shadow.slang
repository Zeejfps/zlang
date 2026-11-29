// How much of the sun reaches a point: one function, called by the deferred lighting (and later
// forward+). A ray query toward the sun (rt.slang) over the whole view distance; with
// render::Shadows::atlas, the forward path's shadow atlas instead (common.slang's
// sun_visibility: a test reference); with `off`, lit. The ray goes toward a point of the sun's
// disc (its angular radius the atmosphere's) picked by the receiver's noise, which changes every
// frame while TAA resolves (scene.slang's find_frame_noise): TAA averages the rays into
// penumbrae as wide as the sun makes them, growing with the distance to the caster. Without TAA
// (and for receivers without a pixel: glass, GI's cache) the noise is 0: the disc's centre,
// one hard, deterministic ray.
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
#include "atmosphere.slang"

// A surface point whose shadows are traced.
struct ShadowReceiver {
    float3 position;        // render space
    float3 normal;          // geometric, unit (either side)
    uint instance;          // its instance row; NO_ID: none
    float reach;            // how far its instance's rest pose may be from what was drawn (m): the sway, else 0
    float2 noise;           // 0..1 each: where on an area light (the sun's disc, a light's radius) its rays aim; 0: the centre
};

// A receiver's noise for its area lights while TAA resolves (VisFrame.taa.x's TAA_FLAG_NOISE),
// else 0 (the lights' centres): each pixel walks the R2 sequence (Roberts 2018: the plastic
// number's 2D low-discrepancy steps) from its own start (interleaved gradient noise), one step a
// frame. Any run of frames covers the disc evenly, so TAA's running mean of a thin caster's
// shadow wavers far less than with a fresh random point a frame (consecutive settled frames
// differed by up to 88 of 255 at thin shadows that way).
float2 find_receiver_noise(float2 pixel) {
    if ((vf.taa.x & TAA_FLAG_NOISE) == 0) {
        return float2(0.0, 0.0);
    }
    float2 start = float2(find_pixel_noise(pixel, 0), find_pixel_noise(pixel, 1));
    return frac(start + float(vf.taa.w % 64u) * float2(0.7548776662, 0.5698402910));
}

// A point of a disc of radius `radius` about the origin, perpendicular to unit `axis`, uniform in
// area for noise `u` (0..1 each; u.x 0 the centre).
float3 find_disc_offset(float3 axis, float radius, float2 u) {
    float3 t = normalize(abs(axis.z) < 0.9 ? cross(axis, float3(0.0, 0.0, 1.0)) : cross(axis, float3(1.0, 0.0, 0.0)));
    float3 b = cross(axis, t);
    float r = radius * sqrt(u.x);
    float a = 6.2831853 * u.y;
    return (t * cos(a) + b * sin(a)) * r;
}

float find_shadow_bias(float dist) {
    return 0.001 + dist * 2e-5;
}

// The receiver drawn at `pixel` as visible-ID `vid`, whose geometric normal (toward the
// viewer) is `geometric`: its lifted point (above), the normal, its instance, and its sway.
ShadowReceiver make_shadow_receiver(uint vid, float2 pixel, float3 geometric) {
    VisTriangle t = fetch_triangle(vid);
    Barycentrics b = compute_barycentrics(t.clip[0], t.clip[1], t.clip[2], pixel, g.screen.xy);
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
    r.noise = find_receiver_noise(pixel);
    return r;
}

// The shadow ray's origin toward light direction `l`.
float3 find_shadow_origin(ShadowReceiver r, float3 l) {
    float3 n = dot(r.normal, l) >= 0.0 ? r.normal : -r.normal;
    return r.position + n * find_shadow_bias(length(r.position));
}

// The direction toward the point of the sun's disc that noise `u` picks (u.x 0: its centre).
float3 find_sun_direction(float2 u) {
    float3 l = g.sun_dir.xyz;
    if (u.x <= 0.0) {
        return l;
    }
    return normalize(l + find_disc_offset(l, tan(atm.ground_albedo.w), u));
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
    return trace_sun_ray(r, find_sun_direction(r.noise));
}
