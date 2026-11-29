// Deferred lighting (render_vk/vis/lighting.ctx; PIPELINE.md, Frame): per pixel, the thin
// G-buffer and the depth -> HDR, through surface_lighting.slang (the one lighting code, shared
// with the transparent pass): the sun (sun_shadow.slang's visibility), the light grid's point
// lights (lights.slang) with ray-traced shadows (a budget of the most important per pixel,
// find_light_shadow), the indirect light (GI's final gather, gi_gather.slang: gi_diffuse and
// gi_specular; without GI the ambient, ambient.slang), each through the shading model's response
// (shading.slang); then the emission, and the fog (sky.slang). A viewmodel's pixel
// (viewmodel.slang) is lit at its world body's place (the same triangle point there), seen
// along its own ray. Writes alpha 0: the transparent pass raises it to its reactive mask. Where nothing was drawn, the sky
// (sky.slang). Debug views show the G-buffer instead (render::DebugView); `reproject` shows last
// frame's picture moved by this frame's motion vectors (history_in, written by the frame before
// into history_out: the two images alternate between the frame slots); its picture is the albedo
// shaded by the sun's direction alone, which doesn't change with the camera. The RT views:
// sun_shadow, rt_primary, rt_depth_error (render::DebugView says what each shows). Each thread's
// rays, and rt_depth_error's pixel counts, are summed per wave into the control words (CTL_RT).
#define VIS_WRITES
#include "scene.slang"
#include "surface_lighting.slang"
#include "sky.slang"
#include "viewmodel.slang"
#include "debug_view.slang"
#include "visibility.slang"
#include "gi.slang"

// GI's final gather (gi_gather.slang): the pixel's diffuse and specular indirect light.
[[vk::binding(81, 0)]] [vk::image_format("rgba16f")] RWTexture2D<float4> gi_diffuse;
[[vk::binding(82, 0)]] [vk::image_format("rgba16f")] RWTexture2D<float4> gi_specular;

// The pixel's indirect light: GI's final gather; without GI the ambient (the sky light).
Ambient find_pixel_ambient(uint2 px, float3 p, Surface s, float3 v) {
    if (!is_gi_on()) {
        return find_ambient(p, s.normal, v, s.roughness);
    }
    Ambient a;
    a.diffuse = gi_diffuse[px].rgb;
    a.specular = gi_specular[px].rgb;
    return a;
}

// rt_depth_error: a primary ray's distance matches the raster depth's within 2 mm + 0.05 %
// (the depth's 22 bits are 2^-13 of the distance, 0.012 %); a pixel is a silhouette when a
// neighbour is sky or the depth's second difference across it passes 1 %.
static const float DEPTH_MATCH_ABSOLUTE = 0.002;
static const float DEPTH_MATCH_RELATIVE = 0.0005;
static const float SILHOUETTE_CURVATURE = 0.01;

// A render-space position from the depth target at `pixel` (its centre).
float3 find_position(uint2 px, float2 pixel) {
    float z = depth_image.Load(int3(px, 0));
    float n = g.cam_fwd.w;
    float f = g.cam_params.x;
    float d = n * f / (z * (f - n) + n);
    float2 ndc = find_pixel_ndc(pixel);
    return d * (g.cam_fwd.xyz + g.cam_right.xyz * (ndc.x / g.cam_right.w) - g.cam_up.xyz * (ndc.y / g.cam_up.w));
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
    // A viewmodel's pixel: drawn warped in view space, not in the RT scene (its hidden body is,
    // but camera rays don't see hidden bodies: rt.ctx's masks).
    bool warped = vid != NO_ID && is_viewmodel(visible[vid >> TRIANGLE_BITS].x);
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
    if (sways || edge || warped) {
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
        bool lit_view = view == DEBUG_NONE || view == DEBUG_REACTIVE || view == DEBUG_GI_ONLY || view == DEBUG_DIRECT_ONLY;
        c = lit_view ? find_sky_color(dir, pixel) : show_debug(float3(0.02, 0.02, 0.03));
        if (view == DEBUG_GI_PROBES) {
            c = show_debug(show_gi_probes(dir, g.cam_params.x, float3(0.02, 0.02, 0.03)));
        }
        if (view == DEBUG_VIEWMODEL || view == DEBUG_TRANSPARENT_OVERDRAW) {
            c = float3(0.0, 0.0, 0.0);
        }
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
            c = show_debug(float3(saturate(0.5 + gb_motion[px].xy * g.screen.xy * 0.05), 0.5));
        }
    } else {
        // Where the pixel's point is drawn (`seen`: the fog's), and where it is lit (`p`: a
        // viewmodel's world body's point), seen along the pixel's ray.
        float3 seen = find_position(px, pixel);
        dist = length(seen);
        bool warped = is_viewmodel(visible[vid >> TRIANGLE_BITS].x);
        float3 p = seen;
        if (warped) {
            VisTriangle t = fetch_triangle(vid);
            Barycentrics b = compute_barycentrics(t.clip[0], t.clip[1], t.clip[2], pixel, g.screen.xy);
            p = interpolate(b, t.p[0], t.p[1], t.p[2]);
        }
        float3 v = -find_camera_ray(pixel);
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
        rcv.noise = float2(0.0, 0.0);
        if ((vf.rt.x & (RT_SUN_RAY | RT_LIGHT_RAY)) != 0) {
            rcv = make_shadow_receiver(vid, pixel, geometric);
        }
        if (view == DEBUG_NONE || view == DEBUG_REACTIVE || view == DEBUG_GI_ONLY || view == DEBUG_DIRECT_ONLY) {
            Ambient a = find_pixel_ambient(px, p, s, v);
            if (view == DEBUG_DIRECT_ONLY) {
                a.diffuse = 0.0;
                a.specular = 0.0;
            }
            c = apply_fog(shade_point_with(s, p, v, geometric, rcv, a, view != DEBUG_GI_ONLY), seen);
        } else if (view == DEBUG_GI) {
            c = show_debug(gi_diffuse[px].rgb);
        } else if (view == DEBUG_RADIANCE_CACHE) {
            // The triangle's own point (not the depth's): the cell a ray hitting it requests.
            c = show_debug(show_radiance_cache(rcv.position, dot(geometric, v) >= 0.0 ? geometric : -geometric, s.albedo));
        } else if (view == DEBUG_SCREEN_PROBES) {
            c = show_debug(show_screen_probe(px, s.normal));
        } else if (view == DEBUG_GI_PROBES) {
            float3 dim = s.albedo * (0.15 + 0.25 * saturate(dot(s.normal, g.sun_dir.xyz)));
            c = show_debug(show_gi_probes(-v, dist, dim));
        } else if (view == DEBUG_VIEWMODEL) {
            c = show_debug(warped ? float3(0.75, 0.75, 0.75) : float3(0.0, 0.0, 0.0));
        } else if (view == DEBUG_TRANSPARENT_OVERDRAW) {
            c = float3(0.0, 0.0, 0.0);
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
            c = show_debug(float3(saturate(0.5 + gb_motion[px].xy * g.screen.xy * 0.05), 0.5));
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
        float2 was = uv + gb_motion[px].xy;
        float3 magenta = show_debug(float3(1.0, 0.0, 1.0));
        if (any(was < 0.0) || any(was > 1.0)) {
            c = magenta;
        } else {
            float4 h = history_in.SampleLevel(samplers[2], was, 0.0);
            // Disoccluded: last frame saw something else there (its distance differs from this
            // point's distance from last frame's camera: a still point's). The sky matches sky.
            float expected = vid == NO_ID ? g.cam_params.x : length(find_position(px, pixel) + vf.prev_move.xyz);
            if (vid != NO_ID && is_viewmodel(visible[vid >> TRIANGLE_BITS].x)) {
                VisTriangle t = fetch_triangle(vid);
                Barycentrics b = compute_barycentrics(t.clip[0], t.clip[1], t.clip[2], pixel, g.screen.xy);
                float3 prev[3];
                fetch_previous_positions(t, prev);
                expected = length(interpolate(b, prev[0], prev[1], prev[2]));
            }
            float off = abs(h.a - expected) / max(expected, 0.001);
            c = off > 0.02 ? magenta : h.rgb;
        }
    }
    hdr_out[px] = float4(c, 0.0);
    return depth_count;
}
