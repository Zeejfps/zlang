// Deferred lighting (render_vk/vis/lighting.ctx; PIPELINE.md, Frame): per pixel, the thin
// G-buffer and the depth -> HDR. The sun (sun_shadow.slang's visibility), the light grid's point
// lights (lights.slang) with ray-traced shadows (a budget of the most important per pixel,
// find_light_shadow), the ambient (ambient.slang), each through the shading model's response
// (shading.slang); then the emission, and the fog (sky.slang). Where nothing was drawn, the sky
// (sky.slang). Debug views show the G-buffer instead (render::DebugView); `reproject` shows last
// frame's picture moved by this frame's motion vectors (history_in, written by the frame before
// into history_out: the two images alternate between the frame slots); its picture is the albedo
// shaded by the sun's direction alone, which doesn't change with the camera. The RT views:
// sun_shadow, rt_primary, rt_depth_error (render::DebugView says what each shows). Each thread's
// rays, and rt_depth_error's pixel counts, are summed per wave into the control words (CTL_RT).
#define VIS_WRITES
#include "scene.slang"
#include "lights.slang"
#include "shading.slang"
#include "sun_shadow.slang"
#include "ambient.slang"
#include "sky.slang"

// Point lights a pixel can trace shadow rays toward (VisFrame.rt.y, at most this).
static const uint MAX_LIGHT_SHADOWS = 8;
// Within this share of the first unshadowed light's importance, a shadowed light's shadow fades
// out, so a light leaving the budget's ranks loses its shadow smoothly (no pop).
static const float LIGHT_SHADOW_FADE = 0.5;
// A shadow ray toward a point light stops this short of it (m): the light's own fitting.
static const float LIGHT_CLEARANCE = 0.02;
// rt_depth_error: a primary ray's distance matches the raster depth's within 2 mm + 0.05 %
// (the depth's 22 bits are 2^-13 of the distance, 0.012 %); a pixel is a silhouette when a
// neighbour is sky or the depth's second difference across it passes 1 %.
static const float DEPTH_MATCH_ABSOLUTE = 0.002;
static const float DEPTH_MATCH_RELATIVE = 0.0005;
static const float SILHOUETTE_CURVATURE = 0.01;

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

float find_luminance(float3 c) {
    return dot(c, float3(0.2126, 0.7152, 0.0722));
}

// How much a point light matters at the surface, to rank it for a shadow ray: its luminance
// there, times n.l (foliage: lit from either side). 0 out of reach or facing away.
float find_light_importance(Surface s, float3 p, PointLight pl) {
    float3 to = pl.pos_radius.xyz - p;
    float d2 = dot(to, to);
    float radius = pl.pos_radius.w;
    if (d2 >= radius * radius) {
        return 0.0;
    }
    float3 ld = to * rsqrt(max(d2, 1e-8));
    float facing = s.model == MODEL_FOLIAGE ? abs(dot(s.normal, ld)) : saturate(dot(s.normal, ld));
    return find_luminance(pl.color.rgb) * find_attenuation(d2, radius) * facing;
}

// A point light's shadow at `r`: 1 lit, 0 shadowed. `importance` is its find_light_importance,
// `cut` the largest importance the budget leaves unshadowed: a light near it fades from its
// traced shadow to none (LIGHT_SHADOW_FADE), so shadows don't pop as lights swap ranks.
float find_light_shadow(ShadowReceiver r, PointLight pl, float importance, float cut) {
    if (pl.color.w < 0.5 || importance <= cut || importance <= 0.0) {
        return 1.0;
    }
    float weight = saturate((importance - cut) / (importance * LIGHT_SHADOW_FADE));
    float3 to = pl.pos_radius.xyz - r.position;
    float3 ld = normalize(to);
    float3 origin = find_shadow_origin(r, ld);
    float reach = length(pl.pos_radius.xyz - origin) - LIGHT_CLEARANCE;
    if (reach <= 0.0) {
        return 1.0;
    }
    rt_light_rays += 1;
    float lit = trace_shadow_ray_from(origin, normalize(pl.pos_radius.xyz - origin), reach, r.instance, 2.0 * r.reach);
    return lerp(1.0, lit, weight);
}

// The lit colour of the surface at `p` (before fog).
float3 shade_point(Surface s, float3 p, float3 geometric, ShadowReceiver rcv) {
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
            c += shade_light(s, v, l, sun * find_sun_visibility(rcv));
        }
    }
    // The point lights the grid lists here. With ray-traced shadows, the budget's most
    // important lights first: `top` keeps the largest importances (descending), one past the
    // budget, whose last is the cut.
    LightRange r = find_lights(p);
    bool traced = (vf.rt.x & RT_LIGHT_RAY) != 0;
    uint budget = min(vf.rt.y, MAX_LIGHT_SHADOWS);
    float top[MAX_LIGHT_SHADOWS + 1];
    for (uint t = 0; t <= MAX_LIGHT_SHADOWS; t++) {
        top[t] = 0.0;
    }
    if (traced) {
        for (uint k = 0; k < r.count; k++) {
            PointLight pl = read_light(r, k);
            if (pl.color.w < 0.5) {
                continue;
            }
            float x = find_light_importance(s, p, pl);
            for (uint t = 0; t <= budget; t++) {
                if (x > top[t]) {
                    float y = top[t];
                    top[t] = x;
                    x = y;
                }
            }
        }
    }
    float cut = top[budget];
    for (uint k = 0; k < r.count; k++) {
        PointLight pl = read_light(r, k);
        float3 to = pl.pos_radius.xyz - p;
        float d2 = dot(to, to);
        float radius = pl.pos_radius.w;
        if (d2 < radius * radius) {
            float3 ld = to * rsqrt(max(d2, 1e-8));
            float lit = traced ? find_light_shadow(rcv, pl, find_light_importance(s, p, pl), cut) : 1.0;
            c += shade_light(s, v, ld, pl.color.rgb * (find_attenuation(d2, radius) * lit));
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

// An instance's colour for rt_primary.
float3 find_instance_color(uint instance) {
    uint h = instance * 2654435761u;
    h ^= h >> 15;
    h *= 2246822519u;
    h ^= h >> 13;
    return float3(h & 0xFF, (h >> 8) & 0xFF, (h >> 16) & 0xFF) / 255.0 * 0.7 + 0.15;
}

// Whether the visible meshlet list's instance at ID `vid` sways (its mesh deforms).
bool is_drawn_swaying(uint vid) {
    uint instance = visible[vid >> TRIANGLE_BITS].x;
    return (meshes[instance_info[instance].x].flags & MESH_DEFORMS) != 0;
}

// The camera's ray through `pixel`.
float3 find_camera_ray(float2 pixel) {
    float2 ndc = pixel / g.screen.xy * 2.0 - 1.0;
    return normalize(g.cam_fwd.xyz + g.cam_right.xyz * (ndc.x / g.cam_right.w) - g.cam_up.xyz * (ndc.y / g.cam_up.w));
}

// The raster's distance along the camera ray at `px`, or -1 for sky.
float find_drawn_distance(int2 px) {
    int2 q = clamp(px, int2(0, 0), int2(g.screen.xy) - 1);
    if (id_image.Load(int3(q, 0)) == NO_ID) {
        return -1.0;
    }
    return length(find_position(uint2(q), float2(q) + 0.5));
}

// The primary ray at `pixel`: the raster's near plane to its far.
Hit trace_primary(float2 pixel) {
    float3 dir = find_camera_ray(pixel);
    rt_camera_rays += 1;
    float t_min = g.cam_fwd.w / max(dot(dir, g.cam_fwd.xyz), 1e-4);
    return trace_closest_within(float3(0.0, 0.0, 0.0), dir, t_min, vf.rt_eye.w, RT_MASK_CAMERA, RAY_FLAG_CULL_BACK_FACING_TRIANGLES);
}

// rt_primary: the hit's geometric normal (as seen) blended with its instance's colour.
float3 show_rt_primary(float2 pixel) {
    Hit h = trace_primary(pixel);
    if (!h.found) {
        return float3(0.02, 0.02, 0.05);
    }
    float3 n = dot(h.geometric_normal, h.position) > 0.0 ? -h.geometric_normal : h.geometric_normal;
    return lerp(find_instance_color(h.instance), n * 0.5 + 0.5, 0.5);
}

// rt_depth_error at pixel `px`: green within the tolerance (brighter: closer), red past it,
// blue left out, dark sky; `count` gets 0 compared, 1 matched, 2 left out (x, y, z), each 0 or 1.
float3 show_depth_error(uint2 px, float2 pixel, uint vid, out uint3 count) {
    count = uint3(0, 0, 0);
    Hit h = trace_primary(pixel);
    float d = find_drawn_distance(int2(px));
    if (vid == NO_ID && !h.found) {
        return float3(0.02, 0.02, 0.05);
    }
    bool sways = (vid != NO_ID && is_drawn_swaying(vid)) || (h.found && (rt_meshes[instance_info[h.instance].x].z & RT_DEFORMS) != 0);
    // A silhouette: a sky neighbour, or the depth bending more than SILHOUETTE_CURVATURE across.
    bool edge = vid == NO_ID;
    if (!edge) {
        float l = find_drawn_distance(int2(px) + int2(-1, 0));
        float rr = find_drawn_distance(int2(px) + int2(1, 0));
        float u = find_drawn_distance(int2(px) + int2(0, -1));
        float dn = find_drawn_distance(int2(px) + int2(0, 1));
        edge = l < 0.0 || rr < 0.0 || u < 0.0 || dn < 0.0
            || abs(l + rr - 2.0 * d) > SILHOUETTE_CURVATURE * d || abs(u + dn - 2.0 * d) > SILHOUETTE_CURVATURE * d;
    }
    if (sways || edge) {
        count.z = 1;
        return float3(0.1, 0.2, 0.75);
    }
    count.x = 1;
    float err = h.found ? abs(h.t - d) : d;
    if (err <= DEPTH_MATCH_ABSOLUTE + DEPTH_MATCH_RELATIVE * d) {
        count.y = 1;
        return float3(0.05, 0.75 - 0.5 * saturate(err / (DEPTH_MATCH_ABSOLUTE + DEPTH_MATCH_RELATIVE * d)), 0.05);
    }
    return float3(0.78, 0.05, 0.05);
}

[shader("compute")]
[numthreads(8, 8, 1)]
void cs_main(uint3 id : SV_DispatchThreadID) {
    uint3 depth_count = uint3(0, 0, 0);
    if (id.x < uint(g.screen.x) && id.y < uint(g.screen.y)) {
        depth_count = light_pixel(id.xy);
    }
    // The rays and counts of the wave, added once.
    uint sun_rays = WaveActiveSum(rt_sun_rays);
    uint light_rays = WaveActiveSum(rt_light_rays);
    uint camera_rays = WaveActiveSum(rt_camera_rays);
    uint3 depth = WaveActiveSum(depth_count);
    if (WaveIsFirstLane()) {
        if (sun_rays > 0) {
            InterlockedAdd(control[CTL_RT + RT_SUN_RAYS], sun_rays);
        }
        if (light_rays > 0) {
            InterlockedAdd(control[CTL_RT + RT_LIGHT_RAYS], light_rays);
        }
        if (camera_rays > 0) {
            InterlockedAdd(control[CTL_RT + RT_CAMERA_RAYS], camera_rays);
        }
        if (any(depth > 0)) {
            InterlockedAdd(control[CTL_RT + RT_DEPTH_COMPARED], depth.x);
            InterlockedAdd(control[CTL_RT + RT_DEPTH_MATCHED], depth.y);
            InterlockedAdd(control[CTL_RT + RT_DEPTH_EXCLUDED], depth.z);
        }
    }
}

// One pixel's colour into hdr_out (and the reproject view's history); rt_depth_error's counts.
uint3 light_pixel(uint2 px) {
    uint3 depth_count = uint3(0, 0, 0);
    float2 pixel = float2(px) + 0.5;
    uint view = vf.counts.w;
    uint vid = id_image.Load(int3(px, 0));
    float3 c;
    float dist = g.cam_params.x;
    if (vid == NO_ID) {
        float3 dir = find_camera_ray(pixel);
        c = view == DEBUG_NONE ? find_sky_color(dir, pixel) : show_debug(float3(0.02, 0.02, 0.03));
        if (view == DEBUG_SUN_SHADOW) {
            c = show_debug(float3(0.75, 0.75, 0.75));
        } else if (view == DEBUG_RT_PRIMARY) {
            c = show_debug(show_rt_primary(pixel));
        } else if (view == DEBUG_RT_DEPTH_ERROR) {
            c = show_debug(show_depth_error(px, pixel, vid, depth_count));
        }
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
        // Ray-traced shadows start on the drawn triangle (sun_shadow.slang); the atlas, from the depth.
        ShadowReceiver rcv;
        rcv.position = p;
        rcv.normal = geometric;
        rcv.instance = NO_ID;
        rcv.reach = 0.0;
        if ((vf.rt.x & (RT_SUN_RAY | RT_LIGHT_RAY)) != 0) {
            rcv = make_shadow_receiver(vid, pixel, geometric);
        }
        if (view == DEBUG_NONE) {
            c = apply_fog(shade_point(s, p, geometric, rcv), p);
        } else if (view == DEBUG_SUN_SHADOW) {
            // Where the atlas's answer isn't its own it can't tell: magenta (image_diff
            // --mask-magenta): past the start of its fade toward lit (shadow_params.w), and
            // everywhere when it is off (an interior). A surface facing away from the sun gets
            // none either way: blue.
            bool beyond = (vf.rt.x & RT_SUN_ATLAS) != 0 && (g.shadow_params.x < 0.5 || dist > g.shadow_params.w);
            bool away = dot(geometric, g.sun_dir.xyz) <= 0.0;
            float lit = beyond || away ? 1.0 : find_sun_visibility(rcv);
            c = show_debug(beyond ? float3(1.0, 0.0, 1.0) : away ? float3(0.1, 0.15, 0.5) : float3(lit, lit, lit) * 0.73 + 0.02);
        } else if (view == DEBUG_RT_PRIMARY) {
            c = show_debug(show_rt_primary(pixel));
        } else if (view == DEBUG_RT_DEPTH_ERROR) {
            c = show_debug(show_depth_error(px, pixel, vid, depth_count));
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
    return depth_count;
}
