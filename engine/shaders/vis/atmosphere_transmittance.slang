// The transmittance LUT (render_vk/vis/atmosphere.ctx; PIPELINE.md, Sky): 256 x 64 RGBA16F, the
// transmittance from a height toward the atmosphere's top for a zenith cosine (Bruneton 2017's
// mapping, atmosphere.slang). Ported from the reference's RenderTransmittanceLutPS
// (engine/third_party/skyatmosphere-183ead5/Resources/RenderSkyRayMarching.hlsl).
// Copyright (c) 2020 Epic Games, Inc. MIT License: atmosphere.slang has the notice in full.
// 64 samples spaced by their square, each at its segment's midpoint (the reference: 40, 0.3
// into each, the last 0.7 of a segment left out; atmosphere.slang's integrate_scattering).
#include "atmosphere.slang"

[shader("compute")]
[numthreads(8, 8, 1)]
void cs_main(uint3 id : SV_DispatchThreadID) {
    if (id.x >= uint(TRANSMITTANCE_WIDTH) || id.y >= uint(TRANSMITTANCE_HEIGHT)) {
        return;
    }
    float2 uv = (float2(id.xy) + 0.5) / float2(TRANSMITTANCE_WIDTH, TRANSMITTANCE_HEIGHT);
    float view_height;
    float cos_zenith;
    find_transmittance_params(uv, view_height, cos_zenith);
    float3 pos = float3(0.0, 0.0, view_height);
    float3 dir = float3(0.0, sqrt(saturate(1.0 - cos_zenith * cos_zenith)), cos_zenith);
    MarchOptions o;
    o.ground = false;
    o.luminance = false;
    o.samples = 64.0;
    o.max_samples = 0.0;
    o.squared = true;
    o.segment = 0.5;
    o.mie_rayleigh_phase = false;
    o.multiple_scattering = false;
    o.t_max = 9000000.0;
    o.illuminance = 1.0;
    o.ground_sky = 0.0;
    Scattering s = integrate_scattering(pos, dir, float3(0.0, 0.0, 1.0), o);
    atmosphere_out[0][id.xy] = float4(exp(-s.optical_depth), 1.0);
}
