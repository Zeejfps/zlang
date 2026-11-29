// The aerial-perspective volume (render_vk/vis/atmosphere.ctx; PIPELINE.md, Sky): 32 x 32 x 32
// RGBA16F froxels over the view frustum, per frame: rgb the radiance the air scatters toward the
// camera between it and the froxel's depth (scene units, the sun's illuminance applied), a 1 -
// its grey transmittance. Slice k's centre is at the far plane x ((k + 0.5) / 32)^2 along the
// camera's ray through the froxel (the reference's squared distribution), the march that long
// times Atmosphere.aerial_scale. Ported from the reference's RenderCameraVolumePS
// (engine/third_party/skyatmosphere-183ead5/Resources/RenderSkyRayMarching.hlsl): max(1, 2 (k +
// 1)) samples, here at their segments' midpoints.
// Copyright (c) 2020 Epic Games, Inc. MIT License: atmosphere.slang has the notice in full.
#include "atmosphere.slang"

[shader("compute")]
[numthreads(4, 4, 4)]
void cs_main(uint3 id : SV_DispatchThreadID) {
    float2 uv = (float2(id.xy) + 0.5) / AERIAL_SIZE;
    float2 ndc = uv * 2.0 - 1.0;
    float3 dir = normalize(g.cam_fwd.xyz + g.cam_right.xyz * (ndc.x / g.cam_right.w) - g.cam_up.xyz * (ndc.y / g.cam_up.w));
    float w = (float(id.z) + 0.5) / AERIAL_SIZE;
    float slice = w * w * AERIAL_SIZE;
    float t_max = slice * atm.aerial.y * atm.radii.w;
    float3 cam = find_camera_planet();
    float3 end = cam + t_max * dir;
    // A froxel under the ground is moved onto it (the reference's offset).
    float bottom = find_bottom_radius();
    if (length(end) <= bottom + PLANET_RADIUS_OFFSET) {
        end = normalize(end) * (bottom + PLANET_RADIUS_OFFSET + 0.001);
        dir = normalize(end - cam);
        t_max = length(end - cam);
    }
    MarchOptions o;
    o.ground = false;
    o.luminance = true;
    o.samples = max(1.0, float(id.z + 1) * 2.0);
    o.max_samples = 0.0;
    o.squared = false;
    o.segment = 0.5;
    o.mie_rayleigh_phase = true;
    o.multiple_scattering = true;
    o.t_max = t_max;
    o.illuminance = atm.sun.rgb;
    o.ground_sky = 0.0;
    Scattering s = integrate_scattering(cam, dir, atm.sun_dir.xyz, o);
    float transmittance = dot(s.transmittance, float3(1.0, 1.0, 1.0) / 3.0);
    aerial_out[id] = float4(s.luminance, 1.0 - transmittance);
}
