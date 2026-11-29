// The light that isn't the sun or a point light: one function, called by the deferred lighting
// (and later forward+). Today the forward path's hemisphere: the sky's average above, the
// ground's colour below, times the frame's outdoor factor (1 - interior), plus the Interior's
// own ambient; and for specular, the sky gradient along the reflection, blurred toward the
// hemisphere with roughness. The GI step replaces its body with screen probes and the radiance
// cache (PLAN.md, Lighting).
#pragma once
#include "scene.slang"

struct Ambient {
    float3 diffuse;         // radiance a white Lambert surface receives (times albedo)
    float3 specular;        // radiance along the reflection (times the environment BRDF)
};

// The hemisphere's light from direction `d` (unit): sky above, ground below, plus the interior.
float3 find_hemisphere(float3 d) {
    float3 sky_avg = 0.5 * (g.sky_zenith.rgb + g.sky_horizon.rgb);
    return lerp(g.sky_ground.rgb, sky_avg, d.z * 0.5 + 0.5) * g.sky_zenith.w + g.ambient.rgb;
}

// The sky's gradient along `d` without the sun (the direct light has it), the ground below.
float3 find_sky_gradient(float3 d) {
    float h = d.z;
    float3 above = lerp(g.sky_horizon.rgb, g.sky_zenith.rgb, pow(saturate(h), 0.5));
    float3 below = lerp(g.sky_horizon.rgb, g.sky_ground.rgb, saturate(-h * 6.0));
    return (h >= 0.0 ? above : below) * g.sky_zenith.w + g.ambient.rgb;
}

// At render-space point `p` with shading normal `n`, seen along `v` (toward the viewer), of
// roughness `roughness`.
Ambient find_ambient(float3 p, float3 n, float3 v, float roughness) {
    Ambient a;
    a.diffuse = find_hemisphere(n);
    float3 r = reflect(-v, n);
    float blur = saturate(roughness * roughness * 1.5);
    a.specular = lerp(find_sky_gradient(r), find_hemisphere(r), blur);
    return a;
}
