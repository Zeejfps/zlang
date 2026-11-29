// The sky and the fog: one function each, called by the deferred lighting (and forward+'s
// transparents: apply_fog's signature stays). The atmosphere (render step 7, atmosphere.slang;
// PIPELINE.md, Sky): the sky is the sky-view LUT plus the sun's limb-darkened disc; the fog is
// the aerial perspective (the froxel volume's in-scattering and transmittance), then
// Frame.fog's exponential height fog on top: its amount the forward path's (common.slang's
// fog_coverage: the same density, falloff and base height), its colour Frame.fog.color as the
// fog's albedo lit by the atmosphere's sun and sky light (find_fog_light), so it dims and
// reddens with the sun instead of glowing a fixed grey at twilight.
#pragma once
#include "scene.slang"
#include "atmosphere.slang"
#include "gi.slang"

// The height fog's phase function: Henyey-Greenstein, mildly forward (haze droplets).
static const float FOG_PHASE_G = 0.4;

// The light the height fog scatters toward the camera along `dir` where it is optically thick
// (its colour as coverage reaches 1): albedo x (the sun's light x the phase x pi, the sky light
// averaged over up and down), single scattering. Outdoor light only: both carry the frame's
// interior factor.
float3 find_fog_light(float3 dir) {
    float c = dot(dir, g.sun_dir.xyz);
    float gg = FOG_PHASE_G * FOG_PHASE_G;
    // 4 pi x the phase: 1 on average over the sphere.
    float phase = (1.0 - gg) / pow(max(1.0 + gg - 2.0 * FOG_PHASE_G * c, 1e-4), 1.5);
    // A radiance S x n.l (the sun's light) is an illuminance pi S: scattered, pi S x phase / (4 pi).
    return g.fog_color.rgb * (find_sun_light() * phase * 0.25 + find_mean_sky_irradiance() * g.sky_zenith.w);
}

// The sky seen along `dir` (unit, render space) at `pixel` (pixels from the top-left): the
// sky-view LUT and the sun's disc, through the height fog to the far plane; indoors (interior
// 1) the interior's ambient, as the forward path's.
float3 find_sky_color(float3 dir, float2 pixel) {
    // A pixel's angular size (rad) at the screen's centre: the disc's edge is antialiased over it.
    float pixel_angle = 2.0 / (g.cam_up.w * g.screen.y);
    float3 c = sample_sky(dir) + find_sun_disc(dir, pixel_angle);
    c = lerp(c, find_fog_light(dir), find_outdoor_fog_coverage(dir * g.cam_params.x));
    return lerp(c, g.ambient.rgb, g.cam_params.w);
}

// Colour `c` of the surface at render-space point `p`, seen through the air: the aerial
// perspective (c x its transmittance + its in-scattering), then the height fog; neither over the
// stretches of the ray inside Interior volumes (gi.slang's find_inside_spans: no weather inside).
float3 apply_fog(float3 c, float3 p) {
    float4 aerial = find_outdoor_aerial(p);
    c = c * aerial.a + aerial.rgb;
    float dist = length(p);
    float3 dir = p / max(dist, 0.0001);
    return lerp(c, find_fog_light(dir), find_outdoor_fog_coverage(p));
}
