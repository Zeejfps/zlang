// The sky and the fog: one function each, called by the deferred lighting (and later forward+).
// Today the forward path's (common.slang: a zenith-horizon gradient with the sun's glow,
// exponential height fog toward a sun-tinted colour; the sun's disc round in screen space); the
// atmosphere step replaces their bodies with Hillaire's LUTs and froxel fog (PLAN.md, Lighting).
#pragma once
#include "scene.slang"

// The sky seen along `dir` (unit, render space) at `pixel` (pixels from the top-left).
float3 find_sky_color(float3 dir, float2 pixel) {
    float3 c = sky_radiance(dir);
    if (g.sun_screen.w > 0.5) {
        float d = length(pixel - g.sun_screen.xy);
        float r = g.sun_screen.z;
        float disc = 1.0 - smoothstep(r - 1.0, r + 1.0, d);
        float fog = fog_coverage(dir * g.cam_params.x);
        c += g.sun_color.rgb * g.sun_dir.w * disc * 40.0 * (1.0 - g.cam_params.w) * (1.0 - 0.7 * fog);
    }
    return c;
}

// Colour `c` of the surface at render-space point `p`, seen through the fog.
float3 apply_fog(float3 c, float3 p) {
    float dist = length(p);
    float3 dir = p / max(dist, 0.0001);
    return lerp(c, fog_tint(dir), fog_coverage(p));
}
