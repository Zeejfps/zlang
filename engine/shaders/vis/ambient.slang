// The light that isn't the sun or a point light: one function, called by the deferred lighting
// (and forward+'s transparents). The sky light is the atmosphere's (render step 7, atmosphere.slang;
// PIPELINE.md, Sky): diffuse, the sky-view LUT's 9 SH coefficients (find_sky_irradiance, the
// sky above and the sunlit ground below); specular, the sky along the reflection
// (sample_sky), blurred toward that irradiance with roughness. Both times the frame's outdoor
// factor (1 - interior), plus the Interior's own ambient. The GI step replaces its body with
// screen probes and the radiance cache (PLAN.md, Lighting).
#pragma once
#include "scene.slang"
#include "atmosphere.slang"

struct Ambient {
    float3 diffuse;         // radiance a white Lambert surface receives (times albedo)
    float3 specular;        // radiance along the reflection (times the environment BRDF)
};

// At render-space point `p` with shading normal `n`, seen along `v` (toward the viewer), of
// roughness `roughness`.
Ambient find_ambient(float3 p, float3 n, float3 v, float roughness) {
    float outdoor = g.sky_zenith.w;
    Ambient a;
    a.diffuse = find_sky_irradiance(n) * outdoor + g.ambient.rgb;
    float3 r = reflect(-v, n);
    float blur = saturate(roughness * roughness * 1.5);
    a.specular = lerp(sample_sky(r), find_sky_irradiance(r), blur) * outdoor + g.ambient.rgb;
    return a;
}
