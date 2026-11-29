// GI's screen probes, traced (render_vk/vis/gi.ctx, pass `gi_screen_trace`; PIPELINE.md, GI): one
// workgroup per tile of gf.screen.x pixels. The probe sits on a real surface of the G-buffer: the
// first of 8 jittered candidate pixels in its tile (the jitter changes every frame, from the
// frame's seed) that shows something other than the sky or a viewmodel, at the triangle point the
// ID target names (not the depth's 22 bits), lifted as shadow rays are (sun_shadow.slang). Its rays
// (gf.screen.w, stratified over its hemisphere, uniform, jittered per frame) find their light by
// ray query: a hit's through shade_bounce_hit (the radiance cache, requested; a cell it doesn't
// hold yet lit by its direct light and the world probes), a miss the sky (sample_sky). Their
// light, projected on L1 SH (uniform weights 2 pi / n) and summed by its cosine for the light
// facing the probe's normal (gi.slang's ProbeLight), is the probe's this frame (the current rows
// of gi_screen); gi_screen_filter.slang filters and accumulates it.
#define VIS_WRITES
#include "gi.slang"
#include "sun_shadow.slang"

groupshared uint candidate[8];
groupshared float4 sh_wave[4][4];

static const uint CANDIDATES = 8;
static const uint GI_PLACEMENT_SEED = 0;

// The probe's candidate pixel `k` in tile `tile`: jittered inside it by the frame's seed.
int2 find_candidate(uint2 tile, uint k) {
    uint s = gf.screen.x;
    uint h = hash_words(uint4(tile, GI_PLACEMENT_SEED, k), 0xC0FFEEu);
    return int2(tile * s + uint2(h % s, (h >> 16) % s));
}

bool is_probe_pixel(int2 px) {
    if (any(px < 0) || any(px >= int2(g.screen.xy))) {
        return false;
    }
    uint vid = id_image.Load(int3(px, 0));
    if (vid == NO_ID) {
        return false;
    }
    return !is_viewmodel(visible[vid >> TRIANGLE_BITS].x);
}

[shader("compute")]
[numthreads(64, 1, 1)]
void cs_main(uint3 group : SV_GroupID, uint3 lid : SV_GroupThreadID) {
    uint t = lid.x;
    uint2 tile = group.xy;
    uint probe = tile.y * gf.screen.y + tile.x;
    if (t < CANDIDATES) {
        candidate[t] = is_probe_pixel(find_candidate(tile, t)) ? 1u : 0u;
    }
    GroupMemoryBarrierWithGroupSync();
    int chosen = -1;
    for (uint k = 0; k < CANDIDATES; k++) {
        if (chosen < 0 && candidate[k] != 0) {
            chosen = int(k);
        }
    }
    uint out_at = gf.screen_buf.x + probe;
    if (chosen < 0) {
        if (t == 0) {
            ScreenProbe none = (ScreenProbe)0;
            gi_screen[out_at] = none;
        }
        return;
    }
    int2 px = find_candidate(tile, uint(chosen));
    float2 pixel = float2(px) + 0.5;
    uint vid = id_image.Load(int3(px, 0));
    float3 geometric = decode_octahedral(gb_normal[px].zw * 2.0 - 1.0);
    ShadowReceiver rcv = make_shadow_receiver(vid, pixel, geometric);
    // The hemisphere about the geometric normal, facing the camera.
    float3 n = dot(geometric, rcv.position) > 0.0 ? -geometric : geometric;
    uint count = min(gf.screen.w, 64u);
    float spread = sqrt(2.0 * GI_PI / float(count));
    float4 shr = 0.0;
    float4 shg = 0.0;
    float4 shb = 0.0;
    float4 she = 0.0;
    uint rays = 0;
    uint shadow = 0;
    if (t < count) {
        // Stratified: a 8 x (count / 8) grid over (cos theta, phi), jittered per frame.
        uint cols = 8;
        uint rows = max(count / cols, 1u);
        uint h = hash_words(uint4(tile, uint(gf.anchor.z), t), 0xBADA55u);
        float u = (float(t / cols) + find_hash_unit(h)) / float(rows);
        float v = (float(t % cols) + find_hash_unit(hash_pcg(h))) / float(cols);
        float z = u;
        float r = sqrt(saturate(1.0 - z * z));
        float phi = 2.0 * GI_PI * v;
        float3 a = abs(n.z) < 0.999 ? float3(0.0, 0.0, 1.0) : float3(1.0, 0.0, 0.0);
        float3 tx = normalize(cross(a, n));
        float3 ty = cross(n, tx);
        float3 d = normalize(tx * (r * cos(phi)) + ty * (r * sin(phi)) + n * z);
        float3 origin = find_shadow_origin(rcv, d);
        Hit hit = trace_closest_within(origin, d, 2.0 * rcv.reach, vf.rt_eye.w, RT_MASK_BOUNCE, RAY_FLAG_NONE);
        rays += 1;
        float3 l;
        float closed;
        if (crosses_closed_portal(origin, d, hit.found ? hit.t : vf.rt_eye.w, closed)) {
            l = 0.0;
        } else if (!hit.found) {
            l = sample_sky(d);
        } else {
            l = shade_bounce_hit(hit, d, spread, true, CACHE_INSERT, shadow);
        }
        l = clamp_radiance(l);
        float w = 2.0 * GI_PI / float(count);
        float4 basis = float4(0.282095, 0.488603 * d) * w;
        shr = basis * l.r;
        shg = basis * l.g;
        shb = basis * l.b;
        // The light facing the probe's normal: E / pi = (1 / pi) x the integral of L cos, here
        // 2 / n x the sum of L cos (uniform over the hemisphere).
        she = float4(l * (2.0 * z / float(count)), 0.0);
    }
    // Summed per wave, then over the waves in order (deterministic).
    uint lanes = WaveGetLaneCount();
    uint wave = t / lanes;
    float4 wr = WaveActiveSum(shr);
    float4 wg = WaveActiveSum(shg);
    float4 wb = WaveActiveSum(shb);
    float4 we = WaveActiveSum(she);
    uint wave_rays = WaveActiveSum(rays);
    uint wave_shadow = WaveActiveSum(shadow);
    if (WaveIsFirstLane()) {
        sh_wave[wave][0] = wr;
        sh_wave[wave][1] = wg;
        sh_wave[wave][2] = wb;
        sh_wave[wave][3] = we;
        if (wave_rays > 0) {
            InterlockedAdd(gi_control[GC_STATS + GS_SCREEN_RAYS], wave_rays);
        }
        if (wave_shadow > 0) {
            InterlockedAdd(gi_control[GC_STATS + GS_CACHE_RAYS], wave_shadow);
        }
    }
    GroupMemoryBarrierWithGroupSync();
    if (t == 0) {
        uint waves = (64 + lanes - 1) / lanes;
        ScreenProbe p;
        p.light.r = 0.0;
        p.light.g = 0.0;
        p.light.b = 0.0;
        p.light.e = 0.0;
        for (uint w = 0; w < waves; w++) {
            p.light.r += sh_wave[w][0];
            p.light.g += sh_wave[w][1];
            p.light.b += sh_wave[w][2];
            p.light.e += sh_wave[w][3];
        }
        p.position = float4(rcv.position, 1.0);
        p.normal = float4(n, 0.0);
        gi_screen[out_at] = p;
    }
}
