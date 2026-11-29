// The light that isn't the sun or a point light, where the screen probes don't reach: one
// function, called by the transparents (forward+; transparent.slang through surface_lighting's
// gather_light) and by anything the G-buffer doesn't hold. The deferred lighting takes its
// indirect light from the final gather instead (gi_gather.slang's buffers; lighting.slang).
// With GI (PIPELINE.md, GI): diffuse, the world probes (find_world_irradiance: the clipmaps, or
// the point's Interior volume's own probes: no light through walls); specular, a surface smoother
// than the reflection limit traces one ray along its reflection into the radiance cache (a lookup:
// transparents don't request cells), rougher ones blend into the probes' light along the
// reflection. Without GI (Config.gi.on false, a reference): the atmosphere's sky light, unoccluded
// (find_sky_irradiance; the sky along the reflection, blurred toward it with roughness).
#pragma once
#include "scene.slang"
#include "atmosphere.slang"
#include "gi.slang"

struct Ambient {
    float3 diffuse;         // radiance a white Lambert surface receives (times albedo)
    float3 specular;        // radiance along the reflection (times the environment BRDF)
};

// At render-space point `p` with shading normal `n`, seen along `v` (toward the viewer), of
// roughness `roughness`.
Ambient find_ambient(float3 p, float3 n, float3 v, float roughness) {
    Ambient a;
    float3 r = reflect(-v, n);
    if (!is_gi_on()) {
        a.diffuse = find_sky_irradiance(n);
        float blur = saturate(roughness * roughness * 1.5);
        a.specular = lerp(sample_sky(r), find_sky_irradiance(r), blur);
        return a;
    }
    a.diffuse = find_world_irradiance(p, n, v);
    float3 rough = find_world_irradiance(p, r, v);
    a.specular = rough;
    float limit = gf.tuning2.x;
    if (roughness < limit) {
        float3 origin = p + n * (0.002 + 2e-5 * length(p));
        Hit h = trace_closest_within(origin, r, 0.0, vf.rt_eye.w, RT_MASK_CAMERA, RAY_FLAG_NONE);
        uint shadow = 0;
        float3 mirror = h.found ? shade_bounce_hit(h, r, 0.002 + roughness * 0.5, true, CACHE_LOOKUP, shadow) : sample_sky(r);
        float t = saturate((roughness - limit * 0.6) / (limit * 0.4));
        a.specular = lerp(clamp_radiance(mirror), rough, t);
    }
    return a;
}
