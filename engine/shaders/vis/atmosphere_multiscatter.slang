// The multiple-scattering LUT (render_vk/vis/atmosphere.ctx; PIPELINE.md, Sky): 32 x 32 RGBA16F,
// x the sun's zenith cosine (-1..1), y the height (ground..top); Psi_ms, the light all orders of
// scattering past the second add at a point, per unit of the sun's illuminance (Hillaire 2020,
// Equations 5 to 10). Ported from the reference's NewMultiScattCS
// (engine/third_party/skyatmosphere-183ead5/Resources/RenderSkyRayMarching.hlsl): a workgroup
// per texel, its 64 threads 64 directions of the sphere (8 x 8, uniform), the sums reduced in
// shared memory in a fixed order (deterministic).
// Copyright (c) 2020 Epic Games, Inc. MIT License: atmosphere.slang has the notice in full.
#include "atmosphere.slang"

groupshared float3 multi_as_1_shared[64];
groupshared float3 luminance_shared[64];

[shader("compute")]
[numthreads(1, 1, 64)]
void cs_main(uint3 id : SV_DispatchThreadID) {
    float2 uv = (float2(id.xy) + 0.5) / MULTISCATTER_SIZE;
    uv = float2(from_sub_uv(uv.x, MULTISCATTER_SIZE), from_sub_uv(uv.y, MULTISCATTER_SIZE));
    float cos_sun = uv.x * 2.0 - 1.0;
    float3 sun_dir = float3(0.0, sqrt(saturate(1.0 - cos_sun * cos_sun)), cos_sun);
    float bottom = find_bottom_radius();
    float top = find_top_radius();
    float view_height = bottom + saturate(uv.y + PLANET_RADIUS_OFFSET) * (top - bottom - PLANET_RADIUS_OFFSET);
    float3 pos = float3(0.0, 0.0, view_height);

    const float sphere = 4.0 * ATMOSPHERE_PI;
    const float sqrt_samples = 8.0;
    uint k = id.z;
    float i = 0.5 + float(k / 8);
    float j = 0.5 + float(k % 8);
    float theta = 2.0 * ATMOSPHERE_PI * i / sqrt_samples;
    float phi = acos(1.0 - 2.0 * j / sqrt_samples);
    float3 dir = float3(cos(theta) * sin(phi), sin(theta) * sin(phi), cos(phi));
    MarchOptions o;
    o.ground = true;
    o.luminance = true;
    o.samples = 20.0;
    o.max_samples = 0.0;
    o.squared = false;
    o.segment = 0.5;
    o.mie_rayleigh_phase = false;
    o.multiple_scattering = false;
    o.t_max = 9000000.0;
    o.illuminance = 1.0;
    o.ground_sky = 0.0;
    Scattering s = integrate_scattering(pos, dir, sun_dir, o);
    multi_as_1_shared[k] = s.multiscatter_as_1 * sphere / (sqrt_samples * sqrt_samples);
    luminance_shared[k] = s.luminance * sphere / (sqrt_samples * sqrt_samples);
    GroupMemoryBarrierWithGroupSync();
    for (uint stride = 32; stride >= 1; stride /= 2) {
        if (k < stride) {
            multi_as_1_shared[k] += multi_as_1_shared[k + stride];
            luminance_shared[k] += luminance_shared[k + stride];
        }
        GroupMemoryBarrierWithGroupSync();
    }
    if (k > 0) {
        return;
    }
    const float isotropic = 1.0 / sphere;
    float3 multi_as_1 = multi_as_1_shared[0] * isotropic;     // Equation 7, f_ms
    float3 second_order = luminance_shared[0] * isotropic;    // Equation 5, L_2nd order
    // The geometric series of every further order (Equation 9): 1 / (1 - f_ms).
    float3 l = second_order / (1.0 - multi_as_1);              // Equation 10, Psi_ms
    atmosphere_out[1][id.xy] = float4(l, 1.0);
}
