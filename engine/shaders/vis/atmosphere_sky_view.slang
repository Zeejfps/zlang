// The sky-view LUT (render_vk/vis/atmosphere.ctx; PIPELINE.md, Sky): 192 x 108 RGBA16F, per frame:
// the sky's radiance (scene units, the sun's illuminance applied) seen from the camera's
// altitude, x the view's azimuth from the sun's (squared: dense toward the sun), y its zenith
// angle (the reference's non-linear latitude, atmosphere.slang's find_sky_view_params). Below
// the horizon the march ends on the planet's ground (Atmosphere.ground_albedo), lit by the sun
// and, unlike the reference, by the sky (last frame's sky light), so what shows past the
// terrain's edge, and the sky light from below, is ground seen through the air, never black.
// Ported from the reference's SkyViewLutPS
// (engine/third_party/skyatmosphere-183ead5/Resources/RenderSkyRayMarching.hlsl), with 8 to 32
// samples by length (its 4 to 14) so the long rays at the horizon show no steps.
// Copyright (c) 2020 Epic Games, Inc. MIT License: atmosphere.slang has the notice in full.
#include "atmosphere.slang"

[shader("compute")]
[numthreads(8, 8, 1)]
void cs_main(uint3 id : SV_DispatchThreadID) {
    if (id.x >= uint(SKY_VIEW_WIDTH) || id.y >= uint(SKY_VIEW_HEIGHT)) {
        return;
    }
    float2 uv = (float2(id.xy) + 0.5) / float2(SKY_VIEW_WIDTH, SKY_VIEW_HEIGHT);
    float altitude = atm.radii.z;
    float cos_zenith;
    float cos_light;
    find_sky_view_params(uv, altitude, cos_zenith, cos_light);
    float cos_sun = atm.sun_dir.z;
    float3 sun_dir = float3(sqrt(saturate(1.0 - cos_sun * cos_sun)), 0.0, cos_sun);
    float sin_zenith = sqrt(saturate(1.0 - cos_zenith * cos_zenith));
    float3 dir = float3(sin_zenith * cos_light, sin_zenith * sqrt(saturate(1.0 - cos_light * cos_light)), cos_zenith);
    float3 pos = float3(0.0, 0.0, find_bottom_radius() + altitude);
    MarchOptions o;
    o.ground = true;
    o.luminance = true;
    o.samples = SKY_VIEW_MIN_SAMPLES;
    o.max_samples = SKY_VIEW_MAX_SAMPLES;
    o.squared = true;
    o.segment = 0.3;
    o.mie_rayleigh_phase = true;
    o.multiple_scattering = true;
    o.t_max = 9000000.0;
    o.illuminance = atm.sun.rgb;
    // Last frame's sky light (the sky buffer is zeroed at creation): the ground below the
    // horizon is lit by the sky too.
    o.ground_sky = find_sky_irradiance(float3(0.0, 0.0, 1.0));
    Scattering s = integrate_scattering(pos, dir, sun_dir, o);
    atmosphere_out[2][id.xy] = float4(s.luminance, 1.0);
}
