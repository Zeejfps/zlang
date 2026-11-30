// GI's radiance cache update (render_vk/vis/gi.ctx, pass `gi_cache`; PIPELINE.md, GI): one thread
// per slot, after every pass that requests entries.
//   a slot requested this frame takes its requests' mean point and normal (blended into what it
//   had, as its light is), and the frame it was last asked for
//   a slot not asked for in gf.tuning2.z frames is evicted (its key and entry cleared: the next
//   request of any key may take it)
//   a slot asked for in the last 4 frames is shaded: its direct light (the sun and the light
//   grid's lights, with shadow rays from its point, lifted off the surface by a quarter of its
//   cell) plus the world probes' light there (find_world_irradiance: the clipmaps, or its Interior
//   volume's probes), so each frame carries the light one bounce further; blended by
//   1 / (frames + 1), at least the floor (gf.tuning.y), at least CACHE_FAST_BLEND where the light
//   changed by more than CACHE_CHANGE
// Counts the live slots and the shadow rays.
#define VIS_WRITES
#include "gi.slang"

static const uint SHADE_RECENT = 4;
// An entry whose light differs from what it holds by more than this share blends by at least
// CACHE_FAST_BLEND.
static const float CACHE_CHANGE = 0.25;
static const float CACHE_FAST_BLEND = 0.5;

[shader("compute")]
[numthreads(64, 1, 1)]
void cs_main(uint3 id : SV_DispatchThreadID) {
    uint slot = id.x;
    uint live = 0;
    uint rays = 0;
    if (slot < find_cache_slots() && gi_cache_keys[slot] != 0) {
        live = 1;
        uint frame = uint(gf.anchor.z);
        uint at = slot * GI_CACHE_ACCUM;
        uint count = gi_cache_accum[at];
        CacheEntry e = gi_cache[slot];
        CacheCell cell = read_cache_cell(e.key.xyz);
        if (count > 0) {
            float3 q = float3(gi_cache_accum[at + 1], gi_cache_accum[at + 2], gi_cache_accum[at + 3]) / (float(count) * GI_ACCUM_STEPS);
            float3 m = float3(gi_cache_accum[at + 4], gi_cache_accum[at + 5], gi_cache_accum[at + 6]) / (float(count) * GI_ACCUM_STEPS) * 2.0 - 1.0;
            float3 point_ = q * cell.size;
            float3 normal = length(m) > 1e-3 ? normalize(m) : float3(0.0, 0.0, 1.0);
            if (e.normal.w <= 0.0) {
                e.point.xyz = point_;
                e.normal.xyz = normal;
            } else {
                float k = max(1.0 / (e.point.w + 1.0), gf.tuning.y);
                e.point.xyz = lerp(e.point.xyz, point_, k);
                e.normal.xyz = normalize(lerp(e.normal.xyz, normal, k));
            }
            e.key.w = frame;
            for (uint i = 0; i < GI_CACHE_ACCUM; i++) {
                gi_cache_accum[at + i] = 0;
            }
        }
        if (count == 0 && frame - e.key.w > uint(gf.tuning2.z)) {
            gi_cache_keys[slot] = 0;
            CacheEntry none = (CacheEntry)0;
            gi_cache[slot] = none;
            live = 0;
        } else if (frame - e.key.w < SHADE_RECENT) {
            float3 p = cell.corner + e.point.xyz - vf.rt_eye.xyz;
            float3 n = e.normal.xyz;
            float3 direct = find_direct_irradiance(p, n, 0.02 + 0.25 * cell.size, rays);
            float3 indirect = find_world_irradiance(p + n * (0.1 * cell.size), n, n);
            float3 now = direct + indirect;
            float k = e.normal.w <= 0.0 ? 1.0 : max(1.0 / (e.point.w + 1.0), gf.tuning.y);
            // Its light changed (a light moved, the sun came out): follow at once. The direct term
            // has no noise, the probes' little.
            float y_old = find_gi_luminance(e.irradiance.rgb);
            float y_new = find_gi_luminance(now);
            if (abs(y_new - y_old) > CACHE_CHANGE * max(max(y_old, y_new), 1e-3)) {
                k = max(k, CACHE_FAST_BLEND);
            }
            e.irradiance = float4(lerp(e.irradiance.rgb, now, k), 0.0);
            e.point.w = min(e.point.w + 1.0, 255.0);
            e.normal.w = 1.0;
            gi_cache[slot] = e;
        } else if (count > 0) {
            gi_cache[slot] = e;
        }
    }
    uint wave_live = WaveActiveSum(live);
    uint wave_rays = WaveActiveSum(rays);
    if (WaveIsFirstLane()) {
        if (wave_live > 0) {
            InterlockedAdd(gi_control[GC_STATS + GS_CACHE_ENTRIES], wave_live);
        }
        if (wave_rays > 0) {
            InterlockedAdd(gi_control[GC_STATS + GS_CACHE_RAYS], wave_rays);
        }
    }
}
