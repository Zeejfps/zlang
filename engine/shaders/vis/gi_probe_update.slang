// GI's world probe update (render_vk/vis/gi.ctx, pass `gi_probes`; PIPELINE.md, GI): one
// workgroup per listed probe (gi_probe_select.slang), dispatched indirectly. DDGI (Majercik et al.
// 2019) with RTXGI's relocation and classification:
//   1. each thread traces one of the probe's rays (a spherical Fibonacci set turned by the
//      frame's rotation) by ray query: a hit's light is shade_bounce_hit's (the radiance
//      cache; a cell it doesn't hold yet lit by its direct light only: this pass writes the
//      atlases the world probes are read from), a miss the sky (sample_sky), a back face (the
//      ray started inside geometry) no light and a fifth of its distance
//   2. each texel of the probe's irradiance tile (6 x 6 octahedral) blends in the rays' light
//      weighted by the cosine, each texel of its depth tile (8 x 8) their distance and its
//      square (Chebyshev's moments) weighted by the cosine to the 50th; by 1 / (updates + 1) at
//      first, at least the floor (gf.tuning.z) after, at least PROBE_FAST_BLEND where the light
//      changed by more than PROBE_CHANGE; then the tiles' borders (octahedral wrap) for bilinear
//      lookups
//   3. its first 8 updates may push it out of a wall: more than a quarter of back faces moves it
//      past the nearest back face; a front face nearer than a fifth of the spacing moves it away;
//      never past 0.45 of the spacing. More than a quarter of back faces after that: inactive
//      (inside geometry: never interpolated); so is an Interior probe outside its volume's shape.
//      A ray crossing a closed portal ends there, unlit (gi.slang, crosses_closed_portal)
#define VIS_WRITES
#include "gi.slang"

[[vk::binding(79, 0)]] [vk::image_format("rgba16f")] RWTexture2D<float4> gi_irradiance_out;
[[vk::binding(80, 0)]] [vk::image_format("rg16f")] RWTexture2D<float2> gi_depth_out;

groupshared float4 ray_light[GI_MAX_PROBE_RAYS];      // rgb, a the hit distance (negative: a back face)
groupshared float3 ray_dir[GI_MAX_PROBE_RAYS];
groupshared float4 tile_irradiance[GI_IRRADIANCE_TEXELS * GI_IRRADIANCE_TEXELS];
groupshared float2 tile_depth[GI_DEPTH_TEXELS * GI_DEPTH_TEXELS];
groupshared uint ray_count;

static const float RELOCATE_UPDATES = 8.0;
// A texel whose new light differs from its old by more than this share blends by at least
// PROBE_FAST_BLEND (RTXGI's change detection): a moved light's second bounce follows in a few
// updates instead of the hysteresis's dozens.
static const float PROBE_CHANGE = 0.15;
static const float PROBE_FAST_BLEND = 0.3;
// An Interior probe more than this outside its volume's shape is inactive (m).
static const float INTERIOR_PROBE_SLACK = 0.05;

// Ray `i` of `n`: a spherical Fibonacci direction turned by the frame's rotation.
float3 find_probe_ray(uint i, uint n) {
    float z = 1.0 - (2.0 * float(i) + 1.0) / float(n);
    float r = sqrt(saturate(1.0 - z * z));
    float phi = float(i) * 2.39996323;
    return rotate_by(gf.ray_rotation, float3(r * cos(phi), r * sin(phi), z));
}

// The source texel inside the tile for border texel `t` of a tile of `inside` + 2 texels
// (octahedral wrap: edges mirrored, corners from the opposite corner).
uint2 find_border_source(uint2 t, uint inside) {
    uint last = inside + 1;
    uint2 s = t;
    if ((t.x == 0 || t.x == last) && (t.y == 0 || t.y == last)) {
        s = uint2(t.x == 0 ? inside : 1, t.y == 0 ? inside : 1);
    } else if (t.y == 0 || t.y == last) {
        s = uint2(last - t.x, t.y == 0 ? 1 : inside);
    } else if (t.x == 0 || t.x == last) {
        s = uint2(t.x == 0 ? 1 : inside, last - t.y);
    }
    return s;
}

[shader("compute")]
[numthreads(64, 1, 1)]
void cs_main(uint3 group : SV_GroupID, uint3 lid : SV_GroupThreadID) {
    uint t = lid.x;
    uint probe = gi_control[GC_LIST + group.x];
    ProbePlace pl = place_probe(probe);
    ProbeState st = gi_probe_state[probe];
    float3 origin = pl.position + st.offset.xyz;
    uint n = min(gf.counts.z, GI_MAX_PROBE_RAYS);
    // The spacing's footprint: a ray covers 4 pi / n steradians.
    float spread = sqrt(4.0 * GI_PI / float(n));
    uint rays = 0;
    uint shadow = 0;
    if (t < n) {
        float3 d = find_probe_ray(t, n);
        ray_dir[t] = d;
        Hit h = trace_closest_within(origin, d, 0.0, vf.rt_eye.w, RT_MASK_BOUNCE, RAY_FLAG_NONE);
        rays += 1;
        float4 c;
        float closed;
        if (crosses_closed_portal(origin, d, h.found ? h.t : vf.rt_eye.w, closed)) {
            c = float4(0.0, 0.0, 0.0, closed);
        } else if (!h.found) {
            c = float4(clamp_radiance(sample_sky(d)), 1e4);
        } else {
            bool back = dot(h.geometric_normal, d) > 0.0;
            uint geo_flags = read_rt_geometry(h.instance, h.geometry).w;
            if (back && (geo_flags & RT_DOUBLE_SIDED) == 0) {
                c = float4(0.0, 0.0, 0.0, -0.2 * h.t);
            } else {
                c = float4(clamp_radiance(shade_bounce_hit(h, d, spread, false, CACHE_ADD, shadow)), h.t);
            }
        }
        ray_light[t] = c;
    }
    uint wave_rays = WaveActiveSum(rays);
    uint wave_shadow = WaveActiveSum(shadow);
    if (WaveIsFirstLane() && wave_rays > 0) {
        InterlockedAdd(gi_control[GC_STATS + GS_PROBE_RAYS], wave_rays);
    }
    if (WaveIsFirstLane() && wave_shadow > 0) {
        InterlockedAdd(gi_control[GC_STATS + GS_CACHE_RAYS], wave_shadow);
    }
    GroupMemoryBarrierWithGroupSync();

    // Blend factor: the running mean at first, the floor after.
    float alpha = max(1.0 / float(st.info.y + 1), gf.tuning.z);
    uint backfaces = 0;
    for (uint k = 0; k < n; k++) {
        if (ray_light[k].a < 0.0) {
            backfaces += 1;
        }
    }
    bool inside = float(backfaces) > 0.25 * float(n);
    float max_depth = pl.spacing * 1.5 * 1.7320508;

    uint2 irr_tile = find_probe_tile(probe, GI_IRRADIANCE_TEXELS + 2);
    uint2 depth_tile = find_probe_tile(probe, GI_DEPTH_TEXELS + 2);
    // Irradiance: 36 texels.
    if (t < GI_IRRADIANCE_TEXELS * GI_IRRADIANCE_TEXELS) {
        uint2 tx = uint2(t % GI_IRRADIANCE_TEXELS, t / GI_IRRADIANCE_TEXELS);
        float3 dir = find_texel_direction(tx, GI_IRRADIANCE_TEXELS);
        float3 sum = 0.0;
        float wsum = 0.0;
        for (uint k = 0; k < n; k++) {
            float4 r = ray_light[k];
            if (r.a < 0.0) {
                continue;
            }
            float w = max(dot(dir, ray_dir[k]), 0.0);
            sum += r.rgb * w;
            wsum += w;
        }
        uint2 at = irr_tile + 1 + tx;
        float4 old = gi_irradiance_out[at];
        float3 now = old.rgb;
        if (wsum > 1e-4 && !inside) {
            float3 fresh = sum / wsum;
            // A light moved, a door opened: a texel off by more than a third follows faster.
            float y_old = find_gi_luminance(old.rgb);
            float y_new = find_gi_luminance(fresh);
            float k = abs(y_new - y_old) > PROBE_CHANGE * max(max(y_old, y_new), 1e-3) ? max(alpha, PROBE_FAST_BLEND) : alpha;
            // A probe's first light replaces the old texel exactly: lerp(old, new, 1) is old +
            // (new - old), which keeps the last bit of a stale value (the atlases aren't cleared),
            // so a settled shot depended on what the atlas held before it (friction/world_gi_det.md 3).
            now = st.info.y == 0 ? fresh : lerp(old.rgb, fresh, k);
        } else if (st.info.y == 0) {
            now = 0.0;
        }
        tile_irradiance[t] = float4(now, 1.0);
        gi_irradiance_out[at] = float4(now, 1.0);
    }
    // Depth moments: 64 texels.
    {
        uint2 tx = uint2(t % GI_DEPTH_TEXELS, t / GI_DEPTH_TEXELS);
        float3 dir = find_texel_direction(tx, GI_DEPTH_TEXELS);
        float2 sum = 0.0;
        float wsum = 0.0;
        for (uint k = 0; k < n; k++) {
            float w = pow(max(dot(dir, ray_dir[k]), 0.0), 50.0);
            float d = min(abs(ray_light[k].a), max_depth);
            sum += float2(d, d * d) * w;
            wsum += w;
        }
        uint2 at = depth_tile + 1 + tx;
        float2 old = gi_depth_out[at];
        float2 now = old;
        if (wsum > 1e-6) {
            now = st.info.y == 0 ? sum / wsum : lerp(old, sum / wsum, alpha);
        } else if (st.info.y == 0) {
            now = float2(max_depth, max_depth * max_depth);
        }
        tile_depth[t] = now;
        gi_depth_out[at] = now;
    }
    GroupMemoryBarrierWithGroupSync();
    // Borders: the irradiance tile's 28 border texels, the depth tile's 36.
    if (t < 28) {
        uint side = GI_IRRADIANCE_TEXELS + 2;
        uint2 b = t < 8 ? uint2(t, 0) : t < 16 ? uint2(t - 8, side - 1) : t < 22 ? uint2(0, t - 16 + 1) : uint2(side - 1, t - 22 + 1);
        uint2 s = find_border_source(b, GI_IRRADIANCE_TEXELS) - 1;
        gi_irradiance_out[irr_tile + b] = tile_irradiance[s.y * GI_IRRADIANCE_TEXELS + s.x];
    }
    if (t < 36) {
        uint side = GI_DEPTH_TEXELS + 2;
        uint2 b = t < 10 ? uint2(t, 0) : t < 20 ? uint2(t - 10, side - 1) : t < 28 ? uint2(0, t - 20 + 1) : uint2(side - 1, t - 28 + 1);
        uint2 s = find_border_source(b, GI_DEPTH_TEXELS) - 1;
        gi_depth_out[depth_tile + b] = tile_depth[s.y * GI_DEPTH_TEXELS + s.x];
    }
    if (t != 0) {
        return;
    }
    // Relocation and classification (thread 0).
    float closest_back = 1e9;
    float3 back_dir = 0.0;
    float closest_front = 1e9;
    float3 front_dir = 0.0;
    for (uint k = 0; k < n; k++) {
        float a = ray_light[k].a;
        if (a < 0.0 && -a * 5.0 < closest_back) {
            closest_back = -a * 5.0;
            back_dir = ray_dir[k];
        } else if (a >= 0.0 && a < closest_front) {
            closest_front = a;
            front_dir = ray_dir[k];
        }
    }
    float3 offset = st.offset.xyz;
    if (float(st.info.y) < RELOCATE_UPDATES) {
        float3 moved = offset;
        float min_front = 0.2 * pl.spacing;
        if (inside) {
            moved += back_dir * (closest_back + min_front * 0.5);
        } else if (closest_front < min_front) {
            moved -= front_dir * (min_front - closest_front);
        }
        if (all(abs(moved) <= 0.45 * pl.spacing)) {
            offset = moved;
        }
    }
    uint flags = 0;
    if (inside) {
        flags |= PROBE_INACTIVE;
    }
    // An Interior probe outside its volume's shape (above the cabin's roof, where the cuts trim
    // the box; or pushed out through a wall): never interpolated, its light isn't the inside's.
    if (pl.group >= 4 && measure_interior_outside(pl.group - 4, locate_in_interior(pl.group - 4, pl.position + offset)) > INTERIOR_PROBE_SLACK) {
        flags |= PROBE_INACTIVE;
    }
    if (any(offset != 0.0)) {
        flags |= PROBE_PUSHED;
    }
    st.offset = float4(offset, 0.0);
    st.info = uint4(flags, st.info.y + 1, backfaces, 0);
    gi_probe_state[probe] = st;
}
