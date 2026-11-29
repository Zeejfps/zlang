// GI's screen probes, filtered and accumulated (render_vk/vis/gi.ctx, pass `gi_screen_filter`;
// PIPELINE.md, GI): one thread per probe.
//   spatial   this frame's probe and its 24 neighbours (the outer ring at half weight), each
//             weighted by how near it lies to the probe's plane and how alike their normals are
//             (another surface counts nothing)
//   temporal  last frame's probes where this one was: its point moved into last frame's view
//             (VisFrame.prev_*), the 4 probes around it there weighted bilinearly and by the same
//             plane and normal tests; their mean blended with this frame's by 1 / (frames + 1),
//             at least the floor (gf.tuning.w)
//   no history (the first frame after a reset or a resize, a disocclusion): the world probes'
//             light at the point (find_world_irradiance: the clipmaps or its Interior volume)
//             stands in for PRIOR_FRAMES frames of history, as far as it agrees with this
//             frame's own (find_prior_trust): world probes leak through walls that aren't an
//             Interior volume's (the cabin's logs), and a fast turn reveals many probes a frame,
//             each of which took that leak at 3/4 weight (friction/pipeline_gi.md: tinted,
//             blocky copies of the logs while turning)
// Writes this frame's history rows (gf.screen_buf.z); the gather reads them.
#define VIS_WRITES
#include "gi.slang"

static const float PRIOR_FRAMES = 3.0;
static const float MAX_HISTORY = 64.0;
// The world probes' light is trusted whole within PRIOR_AGREE stops of this frame's spatially
// filtered light in every channel, not at all past PRIOR_REJECT stops.
static const float PRIOR_AGREE = 0.5;
static const float PRIOR_REJECT = 1.0;

// How far the world probes' light `prior` may stand in for history, from 0 to 1: how well it
// agrees with this frame's light `now` (both a white surface's at the probe's normal), the
// worst channel's ratio in stops. This frame's light is unbiased (its noise, spatially filtered
// over up to 25 probes' rays, is a few tenths of a stop); a leak through a wall is a stop or more
// and coloured (the sky's blue, the sunlit outside's orange).
float find_prior_trust(float3 prior, float3 now) {
    float eps = 0.05 * max(max(now.r, max(now.g, now.b)), max(prior.r, max(prior.g, prior.b))) + 1e-5;
    float3 stops = abs(log2((prior + eps) / (now + eps)));
    float worst = max(stops.r, max(stops.g, stops.b));
    return saturate((PRIOR_REJECT - worst) / (PRIOR_REJECT - PRIOR_AGREE));
}

// How much probe `q` (point, normal) counts for a probe at `p` with normal `n`, `dist` m from the
// camera: 0 off its plane (more than 3 % of the distance, at least 5 cm) or facing elsewhere.
float find_probe_similarity(float3 p, float3 n, float dist, ScreenProbe q) {
    if (q.position.w <= 0.0) {
        return 0.0;
    }
    float plane = abs(dot(n, q.position.xyz - p)) / max(dist * 0.03, 0.05);
    float facing = saturate((dot(n, q.normal.xyz) - 0.8) / 0.2);
    return saturate(1.0 - plane) * facing;
}

[shader("compute")]
[numthreads(8, 8, 1)]
void cs_main(uint3 id : SV_DispatchThreadID) {
    uint2 tile = id.xy;
    uint across = gf.screen.y;
    uint down = gf.screen.z;
    if (tile.x >= across || tile.y >= down) {
        return;
    }
    uint probe = tile.y * across + tile.x;
    ScreenProbe c = gi_screen[gf.screen_buf.x + probe];
    uint out_at = gf.screen_buf.z + probe;
    if (c.position.w <= 0.0) {
        gi_screen[out_at] = c;
        return;
    }
    float3 p = c.position.xyz;
    float3 n = c.normal.xyz;
    float dist = length(p);
    // Spatial: this probe twice, each similar neighbour once (the 5 x 5 ring past the 3 x 3:
    // half).
    ProbeLight now = scale_probe_light(c.light, 2.0);
    float wsum = 2.0;
    for (int dy = -2; dy <= 2; dy++) {
        for (int dx = -2; dx <= 2; dx++) {
            int2 at = int2(tile) + int2(dx, dy);
            if ((dx == 0 && dy == 0) || any(at < 0) || at.x >= int(across) || at.y >= int(down)) {
                continue;
            }
            ScreenProbe q = gi_screen[gf.screen_buf.x + uint(at.y) * across + uint(at.x)];
            float w = find_probe_similarity(p, n, dist, q) * (abs(dx) > 1 || abs(dy) > 1 ? 0.5 : 1.0);
            if (w > 0.0) {
                now = add_probe_light(now, scale_probe_light(q.light, w));
                wsum += w;
            }
        }
    }
    now = scale_probe_light(now, 1.0 / wsum);

    // Temporal: where this point was in last frame's view.
    ProbeLight history = scale_probe_light(now, 0.0);
    float hw = 0.0;
    float frames = 0.0;
    if (gf.screen_buf.w != 0) {
        float3 was = p + vf.prev_move.xyz;
        float depth = dot(was, vf.prev_fwd.xyz);
        if (depth > vf.prev_fwd.w) {
            float2 ndc = float2(dot(was, vf.prev_right.xyz) * vf.prev_right.w, -dot(was, vf.prev_up.xyz) * vf.prev_up.w) / depth;
            float2 pixel = (ndc * 0.5 + 0.5) * g.screen.xy;
            float2 f = pixel / float(gf.screen.x) - 0.5;
            int2 base = int2(floor(f));
            float2 fr = f - float2(base);
            for (uint k = 0; k < 4; k++) {
                int2 o = int2(k & 1, k >> 1);
                int2 at = base + o;
                if (any(at < 0) || at.x >= int(across) || at.y >= int(down)) {
                    continue;
                }
                ScreenProbe q = gi_screen[gf.screen_buf.y + uint(at.y) * across + uint(at.x)];
                float bil = (o.x == 1 ? fr.x : 1.0 - fr.x) * (o.y == 1 ? fr.y : 1.0 - fr.y);
                float w = find_probe_similarity(was, n, dist, q) * max(bil, 0.01);
                if (w > 0.0) {
                    history = add_probe_light(history, scale_probe_light(q.light, w));
                    hw += w;
                    frames += q.normal.w * w;
                }
            }
        }
    }
    ProbeLight result;
    float count;
    if (hw > 0.05) {
        frames = frames / hw;
        float alpha = max(1.0 / (frames + 1.0), gf.tuning.w);
        result = mix_probe_light(scale_probe_light(history, 1.0 / hw), now, alpha);
        count = min(frames + 1.0, MAX_HISTORY);
    } else {
        // No history: the world probes' light as up to PRIOR_FRAMES frames of it, as far as
        // it agrees with this frame's.
        float3 world = find_world_irradiance(p, n, n);
        float prior_frames = PRIOR_FRAMES * find_prior_trust(world, now.e.rgb);
        ProbeLight prior = make_hemisphere_light(world, n);
        result = mix_probe_light(prior, now, 1.0 / (prior_frames + 1.0));
        count = prior_frames + 1.0;
    }
    ScreenProbe o;
    o.light = result;
    o.position = c.position;
    o.normal = float4(n, count);
    gi_screen[out_at] = o;
}
