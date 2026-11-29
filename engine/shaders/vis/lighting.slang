// Deferred lighting (render_vk/vis/lighting.ctx; PIPELINE.md, Frame): per pixel, the thin
// G-buffer and the depth -> HDR. The sun (sun_shadow.slang's visibility), the light grid's point
// lights (lights.slang), the ambient (ambient.slang), each through the shading model's response
// (shading.slang); then the emission, and the fog (sky.slang). Where nothing was drawn, the sky
// (sky.slang). Debug views show the G-buffer instead (render::DebugView); `reproject` shows last
// frame's picture moved by this frame's motion vectors (history_in, written by the frame before
// into history_out: the two images alternate between the frame slots); its picture is the albedo
// shaded by the sun's direction alone, which doesn't change with the camera.
#include "scene.slang"
#include "lights.slang"
#include "shading.slang"
#include "sun_shadow.slang"
#include "ambient.slang"
#include "sky.slang"

// The value that the tonemap (exposure, ACES fit, sRGB) shows as display-linear `c`, for debug
// views: ACES inverted, clamped below 0.78, where the tonemap's bloom (above 1) can't reach at an
// exposure of 1.
float3 show_debug(float3 c) {
    float3 y = clamp(c, 0.0, 0.78);
    // y = x (2.51 x + 0.03) / (x (2.43 x + 0.59) + 0.14): (2.43 y - 2.51) x^2 + (0.59 y - 0.03) x + 0.14 y = 0.
    float3 a = 2.43 * y - 2.51;
    float3 b = 0.59 * y - 0.03;
    float3 cc = 0.14 * y;
    float3 x = (-b - sqrt(max(b * b - 4.0 * a * cc, 0.0))) / (2.0 * a);
    return max(x, 0.0) / max(g.sky_horizon.w, 0.0001);
}

// A render-space position from the depth target at `pixel` (its centre).
float3 find_position(uint2 px, float2 pixel) {
    float z = depth_image.Load(int3(px, 0));
    float n = g.cam_fwd.w;
    float f = g.cam_params.x;
    float d = n * f / (z * (f - n) + n);
    float2 ndc = pixel / g.screen.xy * 2.0 - 1.0;
    return d * (g.cam_fwd.xyz + g.cam_right.xyz * (ndc.x / g.cam_right.w) - g.cam_up.xyz * (ndc.y / g.cam_up.w));
}

// The heat map of light_count: blue 0, green 4, yellow 8, red 16 and more.
float3 find_heat(uint n) {
    float x = float(n);
    if (x <= 4.0) {
        return lerp(float3(0.05, 0.1, 0.6), float3(0.1, 0.8, 0.15), x / 4.0);
    }
    if (x <= 8.0) {
        return lerp(float3(0.1, 0.8, 0.15), float3(0.95, 0.85, 0.1), (x - 4.0) / 4.0);
    }
    return lerp(float3(0.95, 0.85, 0.1), float3(1.0, 0.1, 0.05), saturate((x - 8.0) / 8.0));
}

float3 find_model_color(uint model) {
    if (model == MODEL_FOLIAGE) {
        return float3(0.15, 0.75, 0.2);
    } else if (model == MODEL_SKIN) {
        return float3(0.95, 0.55, 0.3);
    } else if (model == MODEL_TERRAIN) {
        return float3(0.5, 0.33, 0.15);
    } else if (model == MODEL_UNLIT) {
        return float3(1.0, 1.0, 1.0);
    }
    return float3(0.45, 0.45, 0.45);
}

// The lit colour of the surface at `p` (before fog).
float3 shade_point(Surface s, float3 p, float3 geometric) {
    if (s.model == MODEL_UNLIT) {
        return s.albedo + s.emissive;
    }
    float dist = length(p);
    float3 v = -p / max(dist, 0.0001);
    // The sun.
    float3 l = g.sun_dir.xyz;
    float3 sun = g.sun_color.rgb * g.sun_dir.w;
    float3 c = float3(0.0, 0.0, 0.0);
    if (g.sun_dir.w > 0.0) {
        float reach = s.model == MODEL_DEFAULT || s.model == MODEL_TERRAIN ? dot(geometric, l) : 1.0;
        if (reach > -0.2) {
            c += shade_light(s, v, l, sun * find_sun_visibility(p, geometric));
        }
    }
    // The point lights the grid lists here.
    LightRange r = find_lights(p);
    for (uint k = 0; k < r.count; k++) {
        PointLight pl = read_light(r, k);
        float3 to = pl.pos_radius.xyz - p;
        float d2 = dot(to, to);
        float radius = pl.pos_radius.w;
        if (d2 < radius * radius) {
            float3 ld = to * rsqrt(max(d2, 1e-8));
            c += shade_light(s, v, ld, pl.color.rgb * find_attenuation(d2, radius));
        }
    }
    // The ambient: diffuse, and specular through the environment's BRDF.
    Ambient a = find_ambient(p, s.normal, v, s.roughness);
    float nv = saturate(dot(s.normal, v));
    float3 diffuse_color = s.albedo * (1.0 - s.metallic);
    float3 specular = find_environment_brdf(find_f0(s), max(s.roughness, MIN_ROUGHNESS), nv);
    if (s.model == MODEL_SKIN) {
        specular = find_environment_brdf(find_f0(s), lerp(s.roughness, 1.0, 0.33), nv);
    }
    c += (diffuse_color * a.diffuse + specular * a.specular) * s.occlusion;
    return c + s.emissive;
}

[shader("compute")]
[numthreads(8, 8, 1)]
void cs_main(uint3 id : SV_DispatchThreadID) {
    if (id.x >= uint(g.screen.x) || id.y >= uint(g.screen.y)) {
        return;
    }
    uint2 px = id.xy;
    float2 pixel = float2(px) + 0.5;
    uint view = vf.counts.w;
    uint vid = id_image.Load(int3(px, 0));
    float3 c;
    float dist = g.cam_params.x;
    if (vid == NO_ID) {
        float2 ndc = pixel / g.screen.xy * 2.0 - 1.0;
        float3 dir = normalize(g.cam_fwd.xyz + g.cam_right.xyz * (ndc.x / g.cam_right.w) - g.cam_up.xyz * (ndc.y / g.cam_up.w));
        c = view == DEBUG_NONE ? find_sky_color(dir, pixel) : show_debug(float3(0.02, 0.02, 0.03));
        if (view == DEBUG_REPROJECT) {
            c = show_debug(find_sky_color(dir, pixel));
        }
        if (view == DEBUG_MOTION) {
            c = show_debug(float3(saturate(0.5 + gb_motion[px] * g.screen.xy * 0.05), 0.5));
        }
    } else {
        float3 p = find_position(px, pixel);
        dist = length(p);
        float4 albedo = gb_albedo[px];
        float4 normals = gb_normal[px];
        float4 mat = gb_material[px];
        Surface s;
        s.albedo = srgb_to_linear(albedo.rgb);
        s.occlusion = albedo.a;
        s.normal = decode_octahedral(normals.xy * 2.0 - 1.0);
        float3 geometric = decode_octahedral(normals.zw * 2.0 - 1.0);
        s.roughness = mat.r;
        s.metallic = mat.g;
        s.model = uint(round(mat.b * 255.0));
        s.param = mat.a;
        s.emissive = gb_emissive[px];
        s.opacity = 1.0;
        if (view == DEBUG_NONE) {
            c = apply_fog(shade_point(s, p, geometric), p);
        } else if (view == DEBUG_REPROJECT) {
            // What is moved: the albedo shaded by the sun's direction alone (no shadows, no
            // specular, nothing that changes with the camera), so only the motion vectors differ.
            c = show_debug(s.albedo * (0.3 + 0.7 * saturate(dot(s.normal, g.sun_dir.xyz))));
        } else if (is_resolve_debug_view(view) || view == DEBUG_ALBEDO) {
            c = show_debug(s.albedo);
        } else if (view == DEBUG_NORMALS) {
            c = show_debug(s.normal * 0.5 + 0.5);
        } else if (view == DEBUG_ROUGHNESS) {
            c = show_debug(float3(s.roughness, s.roughness, s.roughness));
        } else if (view == DEBUG_METALLIC) {
            c = show_debug(float3(s.metallic, s.metallic, s.metallic));
        } else if (view == DEBUG_EMISSIVE) {
            c = show_debug(s.emissive / (1.0 + s.emissive));
        } else if (view == DEBUG_MOTION) {
            c = show_debug(float3(saturate(0.5 + gb_motion[px] * g.screen.xy * 0.05), 0.5));
        } else if (view == DEBUG_MODEL) {
            c = show_debug(find_model_color(s.model));
        } else if (view == DEBUG_LIGHT_COUNT) {
            c = show_debug(find_heat(find_lights(p).count));
        } else {
            // DEBUG_MIP: the level the resolve wrote into the motion target; dark blue untextured.
            float lod = gb_motion[px].x;
            c = show_debug(lod < 0.0 ? float3(0.0, 0.0, 0.15) : float3(lod / 16.0, lod / 16.0, lod / 16.0));
        }
    }
    if (view == DEBUG_REPROJECT) {
        // This frame's picture for the next; last frame's, moved by the motion vectors, shown.
        history_out[px] = float4(c, dist);
        float2 uv = pixel / g.screen.xy;
        float2 was = uv + gb_motion[px];
        float3 magenta = show_debug(float3(1.0, 0.0, 1.0));
        if (any(was < 0.0) || any(was > 1.0)) {
            c = magenta;
        } else {
            float4 h = history_in.SampleLevel(samplers[2], was, 0.0);
            // Disoccluded: last frame saw something else there (its distance differs from this
            // point's distance from last frame's camera: a still point's). The sky matches sky.
            float expected = vid == NO_ID ? g.cam_params.x : length(find_position(px, pixel) + vf.prev_move.xyz);
            float off = abs(h.a - expected) / max(expected, 0.001);
            c = off > 0.02 ? magenta : h.rgb;
        }
    }
    hdr_out[px] = float4(c, 1.0);
}
