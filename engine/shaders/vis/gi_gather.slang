// GI's final gather (render_vk/vis/gi.ctx, pass `gi_gather`; PIPELINE.md, GI): per pixel, the
// diffuse indirect light (gi_diffuse) and the specular (gi_specular) the lighting pass adds (times
// the albedo and the occlusion; times the environment BRDF and the occlusion).
//   diffuse   the 4 screen probes around the pixel (this frame's history rows), each weighted
//             bilinearly, by its distance from the pixel's plane and by how alike the normals
//             are; their SH evaluated for the pixel's shading normal. Without a usable probe (an
//             edge, a thin object between probes) the 4 x 4 around it by plane and normal alone;
//             without any, the world probes (find_world_irradiance)
//   specular  a surface smoother than the limit (gf.tuning2.x) traces one ray along its
//             reflection (camera mask: what the camera sees, not hidden bodies): a hit's light
//             from the radiance cache (shade_bounce_hit), a miss the sky; rougher ones blend into
//             the probes' light along the reflection (the SH evaluated there)
//   a viewmodel's pixel is lit at its world body's point (PIPELINE.md, Viewmodel): the world
//             probes there, and its reflection ray from there
// Screen-space reflections are excluded (PIPELINE.md, GI says why).
#define VIS_WRITES
#include "gi.slang"
#include "sun_shadow.slang"
#include "visibility.slang"
#include "shading.slang"

[[vk::binding(81, 0)]] [vk::image_format("rgba16f")] RWTexture2D<float4> gi_diffuse;
[[vk::binding(82, 0)]] [vk::image_format("rgba16f")] RWTexture2D<float4> gi_specular;

// A render-space position from the depth target at pixel `px` (lighting.slang's).
float3 find_depth_position(uint2 px, float2 pixel) {
    float z = depth_image.Load(int3(px, 0));
    float near = g.cam_fwd.w;
    float far = g.cam_params.x;
    float d = near * far / (z * (far - near) + near);
    float2 ndc = find_pixel_ndc(pixel);
    return d * (g.cam_fwd.xyz + g.cam_right.xyz * (ndc.x / g.cam_right.w) - g.cam_up.xyz * (ndc.y / g.cam_up.w));
}

float3 find_view_ray(float2 pixel) {
    float2 ndc = find_pixel_ndc(pixel);
    return normalize(g.cam_fwd.xyz + g.cam_right.xyz * (ndc.x / g.cam_right.w) - g.cam_up.xyz * (ndc.y / g.cam_up.w));
}

float find_gather_weight(float3 p, float3 n, float dist, ScreenProbe q) {
    if (q.position.w <= 0.0) {
        return 0.0;
    }
    float plane = abs(dot(q.normal.xyz, p - q.position.xyz)) / max(dist * 0.02, 0.03);
    float facing = saturate((dot(n, q.normal.xyz) - 0.5) / 0.5);
    return saturate(1.0 - plane) * facing * facing;
}

[shader("compute")]
[numthreads(8, 8, 1)]
void cs_main(uint3 id : SV_DispatchThreadID) {
    uint2 px = id.xy;
    if (px.x >= uint(g.screen.x) || px.y >= uint(g.screen.y)) {
        return;
    }
    uint vid = id_image.Load(int3(px, 0));
    if (vid == NO_ID) {
        gi_diffuse[px] = 0.0;
        gi_specular[px] = 0.0;
        return;
    }
    float2 pixel = float2(px) + 0.5;
    float3 v = -find_view_ray(pixel);
    float4 normals = gb_normal[px];
    float3 n = decode_octahedral(normals.xy * 2.0 - 1.0);
    float3 geometric = decode_octahedral(normals.zw * 2.0 - 1.0);
    float roughness = gb_material[px].r;
    uint model = uint(round(gb_material[px].b * 255.0));
    bool warped = is_viewmodel(visible[vid >> TRIANGLE_BITS].x);
    ShadowReceiver rcv = make_shadow_receiver(vid, pixel, geometric);
    float3 p = rcv.position;
    float dist = length(find_depth_position(px, pixel));

    // Diffuse: each probe's light for the pixel's normal (and, for rough specular, along its
    // reflection), weighted.
    float3 refl = reflect(-v, n);
    if (dot(refl, geometric) < 0.0) {
        refl = normalize(refl - geometric * (2.0 * dot(refl, geometric)));
    }
    float3 diffuse = 0.0;
    float3 rough = 0.0;
    float wsum = 0.0;
    if (!warped) {
        uint s = gf.screen.x;
        float2 f = pixel / float(s) - 0.5;
        int2 base = int2(floor(f));
        float2 fr = f - float2(base);
        for (uint k = 0; k < 4; k++) {
            int2 o = int2(k & 1, k >> 1);
            int2 at = base + o;
            if (any(at < 0) || at.x >= int(gf.screen.y) || at.y >= int(gf.screen.z)) {
                continue;
            }
            ScreenProbe q = gi_screen[gf.screen_buf.z + uint(at.y) * gf.screen.y + uint(at.x)];
            float bil = (o.x == 1 ? fr.x : 1.0 - fr.x) * (o.y == 1 ? fr.y : 1.0 - fr.y);
            float w = find_gather_weight(p, geometric, dist, q) * max(bil, 0.02);
            if (w > 0.0) {
                diffuse += evaluate_probe_light(q.light, q.normal.xyz, n) * w;
                rough += evaluate_probe_light(q.light, q.normal.xyz, refl) * w;
                wsum += w;
            }
        }
        if (wsum < 0.02) {
            // A pixel between probes of other surfaces: the 4 x 4 around it, by plane and normal.
            for (uint k = 0; k < 16; k++) {
                int2 at = base + int2(int(k & 3) - 1, int(k >> 2) - 1);
                if (any(at < 0) || at.x >= int(gf.screen.y) || at.y >= int(gf.screen.z)) {
                    continue;
                }
                ScreenProbe q = gi_screen[gf.screen_buf.z + uint(at.y) * gf.screen.y + uint(at.x)];
                float w = find_gather_weight(p, geometric, dist, q);
                if (w > 0.0) {
                    diffuse += evaluate_probe_light(q.light, q.normal.xyz, n) * w;
                    rough += evaluate_probe_light(q.light, q.normal.xyz, refl) * w;
                    wsum += w;
                }
            }
        }
    }
    if (wsum > 1e-3) {
        diffuse /= wsum;
        rough /= wsum;
    } else {
        diffuse = find_world_irradiance(p, n, v);
        rough = find_world_irradiance(p, refl, v);
    }

    // Specular.
    float3 specular = rough;
    float limit = gf.tuning2.x;
    if (roughness < limit && model != MODEL_UNLIT) {
        float3 origin = find_shadow_origin(rcv, refl);
        Hit h = trace_closest_within(origin, refl, 2.0 * rcv.reach, vf.rt_eye.w, RT_MASK_CAMERA, RAY_FLAG_NONE);
        uint shadow = 0;
        float closed;
        float3 mirror = 0.0;
        if (!crosses_closed_portal(origin, refl, h.found ? h.t : vf.rt_eye.w, closed)) {
            mirror = h.found ? shade_bounce_hit(h, refl, 0.002 + roughness * 0.5, true, CACHE_INSERT, shadow) : sample_sky(refl);
        }
        mirror = clamp_radiance(mirror);
        float t = saturate((roughness - limit * 0.6) / (limit * 0.4));
        specular = lerp(mirror, rough, t);
        uint wave_shadow = WaveActiveSum(shadow);
        uint wave_rays = WaveActiveCountBits(true);
        if (WaveIsFirstLane()) {
            InterlockedAdd(gi_control[GC_STATS + GS_REFLECTION_RAYS], wave_rays);
            if (wave_shadow > 0) {
                InterlockedAdd(gi_control[GC_STATS + GS_CACHE_RAYS], wave_shadow);
            }
        }
    }
    gi_diffuse[px] = float4(diffuse, 0.0);
    gi_specular[px] = float4(specular, 0.0);
}
