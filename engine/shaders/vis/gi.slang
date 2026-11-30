// Global illumination's shared code (render_vk/vis/gi.ctx; PIPELINE.md, GI): PLAN.md, Lighting's
// idTech 8 / Frostbite model as this backend builds it. Every GI pass includes it; so does
// ambient.slang (the transparents' indirect light).
//   the radiance cache    a hash grid of surface cells (keys: the 128 m world cell, the position
//                         quantized at a size that grows with the distance from the camera, a
//                         coarse normal, the Interior volume) holding the light a white Lambert
//                         surface there reflects; requested by ray hits (find_cache_slot,
//                         add_cache_sample), shaded by gi_cache_update.slang
//   world probes          cascaded clipmaps around the camera and a dense grid per Interior
//                         volume: irradiance and depth moments, octahedral, in two atlases;
//                         find_world_irradiance interpolates them (Chebyshev visibility), a point
//                         inside an Interior from its own volume only (no leaks through walls)
//   hit shading           shade_bounce_hit: a ray's hit through fetch_hit and the material library
//                         (evaluate_material_coarse) times the cache's light, plus emission
//   direct light          find_direct_irradiance: the sun and the light grid's lights with
//                         shadow rays, at any point (the cache's direct term)
// Units: "irradiance" here is what a white Lambert surface reflects (E / pi), the scene's
// convention (shading.slang): a sunlit white surface facing the sun reads the sun's light.
// Positions are render space (the camera at the origin) unless named RT space (+ VisFrame.rt_eye)
// or cell-local; keys never hold an f32 world coordinate (PLAN.md, Positions).
#pragma once
#include "scene.slang"
#include "rt.slang"
#include "lights.slang"
#include "atmosphere.slang"

// render_vk/vis/gi.ctx's GiFrame.
struct GiFrame {
    int4 anchor;            // xy the RT space's anchor cell, z GI frames since the reset, w GI_* flags
    uint4 counts;           // x clipmap probes, y every probe (clipmaps, then Interiors), z rays a probe update, w update period
    uint4 clip_dims;        // xyz a cascade's probes a side, w cascades
    uint4 screen;           // x screen probe spacing (px), y probes across, z down, w rays a screen probe
    uint4 screen_buf;       // x this frame's probes' first row in gi_screen, y last frame's (history), z this frame's history, w history valid
    float4 tuning;          // x cache cell size near the camera (m), y cache blend floor, z probe blend floor, w screen probe blend floor
    float4 ray_rotation;    // this frame's world probe rays' rotation (a unit quaternion)
    float4 tuning2;         // x reflection ray roughness limit, y the opening blend's limit (m), z frames a cache entry lives unused, w a ray's radiance limit
    float4 clip_origin[4];  // xyz the cascade's corner probe (RT space), w its spacing (m)
    int4 clip_corner[4];    // xyz the corner probe's global index (world position / spacing)
    float4 interior_center[8];  // xyz RT space, w its margin (m: a surface this far outside its shape is inside)
    float4 interior_axes[24];   // per volume, its x, y, z axes: xyz unit, w the half extent along it
    uint4 interior_grid[8];     // xyz probes a side, w its first probe
    uint4 interior_info[8];     // x its portals (first | count << 8), y identity (a hash of the box, grid and cuts), z its cuts
    uint4 interior_count;       // x volumes, y portals, z closed portals, w the radiance cache's slots
    float4 interior_cut[32];    // 4 per volume: xyz a unit normal in its frame, w d (inside where n . p <= d)
    float4 portal_center[16];   // xyz the rectangle's centre in its volume's frame, w its blend distance (m; 0 closed)
    float4 portal_half[16];     // xyz its half extents (one 0), w its volume, + 16 when closed
};

static const uint GI_ON = 1;                   // GiFrame.anchor.w: GI is on
static const uint GI_SETTLE = 2;               // settling (render::settle): every probe updated every frame
static const uint GI_DEBUG_PROBES = 4;         // (unused bit kept for the views)

// The radiance cache: find_cache_slots() slots (gi.ctx's GI_CACHE_SLOTS, through GiFrame: one
// constant) in buckets of GI_CACHE_BUCKET.
static const uint GI_CACHE_BUCKET = 16;
static const uint GI_CACHE_ACCUM = 8;          // words a slot: requests, position sums xyz, normal sums xyz
static const float GI_CACHE_LEVEL_SCALE = 0.02;// a cell is at least this times its distance from the camera
static const uint GI_CACHE_LEVELS = 8;
static const float GI_ACCUM_STEPS = 1023.0;    // a request's position and normal, quantized
// The cells' grid is shifted by this share of a cell: walls built on round coordinates (a box kit,
// a 0.5 m grid) would otherwise lie on cell borders, and the rounding of each request would split
// them between two cells.
static const float GI_CACHE_GRID_OFFSET = 0.371;

// The world probes' atlases: probe p's tile at (p % GI_ATLAS_PROBES_X, p / GI_ATLAS_PROBES_X).
static const uint GI_ATLAS_PROBES_X = 512;
static const uint GI_ATLAS_ROWS = 160;
static const uint GI_IRRADIANCE_TEXELS = 6;    // a tile's inside; 1 texel of border each side
static const uint GI_DEPTH_TEXELS = 8;
static const uint GI_MAX_PROBE_RAYS = 64;

// ProbeState.flags
static const uint PROBE_INACTIVE = 1;          // inside geometry: never interpolated
static const uint PROBE_PUSHED = 2;            // moved out of a wall (offset != 0)

// gi_control's words (gi.ctx's GC_*).
static const uint GC_PROBE_DISPATCH = 0;       // x, y, z: probe updates' workgroups
static const uint GC_STATS = 8;                // the frame's counts (GS_*)
static const uint GS_PROBE_RAYS = 0;
static const uint GS_SCREEN_RAYS = 1;
static const uint GS_CACHE_RAYS = 2;
static const uint GS_REFLECTION_RAYS = 3;
static const uint GS_PROBES = 4;
static const uint GS_CACHE_ENTRIES = 5;
static const uint GS_CACHE_FULL = 6;
static const uint GC_HISTOGRAM = 64;           // gi_exposure.slang's luminance histogram (64 bins)
static const uint GC_LIST = 128;               // the probes to update this frame

// A cache slot (64 bytes).
struct CacheEntry {
    uint4 key;              // xyz the key's words (make_cache_key), w the last frame it was requested
    float4 point;           // xyz the cell's requests' mean point, from the key cell's corner (m), w frames blended
    float4 normal;          // xyz their mean normal, w 1 once shaded
    float4 irradiance;      // rgb
};

// A world probe's state (48 bytes).
struct ProbeState {
    float4 offset;          // xyz how far it was pushed out of geometry (m)
    int4 key;               // where it is: a clipmap's global index and cascade; an Interior's local index and identity
    uint4 info;             // x PROBE_* flags, y updates since it was placed, z backface rays of its last update
};

// A screen probe's light: L1 SH of the light arriving over its hemisphere (per channel: c0, then
// the band-1 coefficients along x, y, z), and `e.rgb` the light a white Lambert surface facing the
// probe's own normal reflects, by the rays' exact cosine weights. L1 SH can't hold a clamped
// cosine: alone it is up to a quarter off for light from near the normal (and lights a surface
// from below its horizon); with `e` a surface facing the probe's normal is exact, and the SH only
// carries the change toward another normal (evaluate_probe_light).
struct ProbeLight {
    float4 r;
    float4 g;
    float4 b;
    float4 e;
};

// A screen probe (96 bytes): its light, its point and its normal.
struct ScreenProbe {
    ProbeLight light;
    float4 position;        // xyz render space (of its frame), w 1 valid, 0 no probe
    float4 normal;          // xyz unit (geometric), w frames accumulated
};

ProbeLight scale_probe_light(ProbeLight a, float k) {
    ProbeLight o;
    o.r = a.r * k;
    o.g = a.g * k;
    o.b = a.b * k;
    o.e = a.e * k;
    return o;
}

ProbeLight add_probe_light(ProbeLight a, ProbeLight b) {
    ProbeLight o;
    o.r = a.r + b.r;
    o.g = a.g + b.g;
    o.b = a.b + b.b;
    o.e = a.e + b.e;
    return o;
}

ProbeLight mix_probe_light(ProbeLight a, ProbeLight b, float t) {
    return add_probe_light(scale_probe_light(a, 1.0 - t), scale_probe_light(b, t));
}

[[vk::binding(70, 0)]] ConstantBuffer<GiFrame> gf;
[[vk::binding(71, 0)]] RWStructuredBuffer<uint> gi_cache_keys;
[[vk::binding(72, 0)]] RWStructuredBuffer<CacheEntry> gi_cache;
[[vk::binding(73, 0)]] RWStructuredBuffer<uint> gi_cache_accum;
[[vk::binding(74, 0)]] RWStructuredBuffer<ProbeState> gi_probe_state;
[[vk::binding(75, 0)]] RWStructuredBuffer<uint> gi_control;
[[vk::binding(76, 0)]] RWStructuredBuffer<ScreenProbe> gi_screen;
[[vk::binding(77, 0)]] Texture2D<float4> gi_irradiance;
[[vk::binding(78, 0)]] Texture2D<float2> gi_depth;

static const float GI_PI = 3.14159265;

bool is_gi_on() {
    return (uint(gf.anchor.w) & GI_ON) != 0;
}

float find_gi_luminance(float3 c) {
    return dot(c, float3(0.2126, 0.7152, 0.0722));
}

// ---- hashing

uint hash_pcg(uint v) {
    uint state = v * 747796405u + 2891336453u;
    uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
    return (word >> 22u) ^ word;
}

uint hash_words(uint4 k, uint seed) {
    return hash_pcg(k.w ^ hash_pcg(k.z ^ hash_pcg(k.y ^ hash_pcg(k.x ^ seed))));
}

// A uniform number in [0, 1) from a hash.
float find_hash_unit(uint h) {
    return float(h >> 8) * (1.0 / 16777216.0);
}

// ---- Interior volumes

// `p` (render space) in volume `i`'s own frame (m from its centre, along its axes).
float3 locate_in_interior(uint i, float3 p) {
    float3 d = p + vf.rt_eye.xyz - gf.interior_center[i].xyz;
    return float3(dot(d, gf.interior_axes[i * 3].xyz), dot(d, gf.interior_axes[i * 3 + 1].xyz), dot(d, gf.interior_axes[i * 3 + 2].xyz));
}

// A direction in volume `i`'s own frame.
float3 turn_into_interior(uint i, float3 d) {
    return float3(dot(d, gf.interior_axes[i * 3].xyz), dot(d, gf.interior_axes[i * 3 + 1].xyz), dot(d, gf.interior_axes[i * 3 + 2].xyz));
}

// How far `l` (volume `i`'s frame) lies outside its shape, the box cut by its planes: 0 or less
// inside (world::measure_outside).
float measure_interior_outside(uint i, float3 l) {
    float out = -1e9;
    for (uint a = 0; a < 3; a++) {
        out = max(out, abs(l[a]) - gf.interior_axes[i * 3 + a].w);
    }
    uint cuts = min(gf.interior_info[i].z, 4u);
    for (uint k = 0; k < cuts; k++) {
        float4 c = gf.interior_cut[i * 4 + k];
        out = max(out, dot(c.xyz, l) - c.w);
    }
    return out;
}

// The Interior volume holding render-space `p`, or -1: inside its shape, or, for a surface
// (`surface`), within its margin of it (its walls' inner faces lie on the shape within that;
// their outer faces, further out, are outdoors).
int find_interior(float3 p, bool surface) {
    for (uint i = 0; i < gf.interior_count.x; i++) {
        float margin = surface ? gf.interior_center[i].w : 0.0;
        if (measure_interior_outside(i, locate_in_interior(i, p)) <= margin) {
            return int(i);
        }
    }
    return -1;
}

// How far inside volume `i` the outdoor light still mixes in: 0 at an open portal, 1 from its
// blend distance away (the smaller of render::INTERIOR_OPENING_BLEND and half the opening's
// smaller side: a band wider than the opening would reach surfaces that see the outside only
// through it); 1 everywhere without open portals. The distance is to the portal's rectangle, so
// the hand-over is around each opening (its jambs too, through the wall), not along a whole face.
float find_interior_weight(uint i, float3 p) {
    uint info = gf.interior_info[i].x;
    uint first = info & 0xFF;
    uint count = (info >> 8) & 0xFF;
    if (count == 0) {
        return 1.0;
    }
    float3 l = locate_in_interior(i, p);
    float t = 1.0;
    for (uint k = first; k < first + count; k++) {
        float4 c = gf.portal_center[k];
        if (c.w <= 0.0) {
            continue;
        }
        float3 off = max(abs(l - c.xyz) - gf.portal_half[k].xyz, 0.0);
        t = min(t, saturate(length(off) / c.w));
    }
    return t;
}

// Whether the ray from render-space `origin` along unit `dir` crosses a closed portal before
// `t_max` (`t_hit`: where): GI's rays take a closed portal for an unlit wall (the RT scene's
// stand-in for a door leaf; PLAN.md, Lighting: "a closed door is toggled in the RT scene").
bool crosses_closed_portal(float3 origin, float3 dir, float t_max, out float t_hit) {
    t_hit = t_max;
    if (gf.interior_count.z == 0) {
        return false;
    }
    bool found = false;
    for (uint k = 0; k < min(gf.interior_count.y, 16u); k++) {
        float4 h = gf.portal_half[k];
        if (h.w < 16.0) {
            continue;
        }
        uint i = uint(h.w) - 16;
        float3 o = locate_in_interior(i, origin);
        float3 d = turn_into_interior(i, dir);
        float3 c = gf.portal_center[k].xyz;
        uint a = h.x <= h.y && h.x <= h.z ? 0 : (h.y <= h.z ? 1 : 2);
        if (abs(d[a]) < 1e-6) {
            continue;
        }
        float t = (c[a] - o[a]) / d[a];
        if (t <= 0.0 || t >= t_hit) {
            continue;
        }
        float3 q = o + d * t - c;
        if (all(abs(q) <= h.xyz + 1e-3)) {
            t_hit = t;
            found = true;
        }
    }
    return found;
}

// ---- the radiance cache's keys

struct CacheKey {
    uint3 words;            // x the cell (16 bits each), y quantized x, y (11 bits each), level, normal bin, Interior; z quantized z
    uint bucket;
    uint check;             // nonzero: what gi_cache_keys holds for it
    float size;             // its cell's size (m)
    float3 corner;          // its cell's corner, from the 128 m cell's corner (m; z: world z)
};

// The key's normal bin: the normal's largest axis and its sign (0 +x, 1 -x, 2 +y, ...).
uint find_normal_bin(float3 n) {
    float3 a = abs(n);
    if (a.x >= a.y && a.x >= a.z) {
        return n.x >= 0.0 ? 0 : 1;
    }
    if (a.y >= a.z) {
        return n.y >= 0.0 ? 2 : 3;
    }
    return n.z >= 0.0 ? 4 : 5;
}

// The radiance cache's slots (gi.ctx's GI_CACHE_SLOTS; at least a bucket, so an exe older than
// the field divides by no zero).
uint find_cache_slots() {
    return max(gf.interior_count.w, GI_CACHE_BUCKET);
}

// The size of the cache's cells at `dist` m from the camera: gf.tuning.x near it, doubling with
// the distance (at least GI_CACHE_LEVEL_SCALE x the distance).
uint find_cache_level(float dist) {
    float base = gf.tuning.x;
    return min(uint(max(ceil(log2(max(dist * GI_CACHE_LEVEL_SCALE / base, 1.0))), 0.0)), GI_CACHE_LEVELS - 1);
}

// The key of render-space point `p` with normal `n`: its world cell (the RT space's anchor cell
// plus whole cells), its position in that cell quantized at the level's size, its normal's bin,
// its Interior volume (0 none, else its index + 1). The same surface keeps its key when the
// camera moves (bar a level change) and when the RT space is re-anchored.
// shade_bounce_hit's `request`. The world probe update adds to the cells the screen probes'
// and the reflections' requests made, and never inserts one: with insertions from both, settled
// shots differed between runs in a few pixels (at most 1 of 255) once TAA's jitter moved the
// screen probes every frame, and not with either alone (friction/pipeline_taa.md 5).
static const uint CACHE_LOOKUP = 0;
static const uint CACHE_ADD = 1;
static const uint CACHE_INSERT = 2;

CacheKey make_cache_key(float3 p, float3 n) {
    float3 rt = p + vf.rt_eye.xyz;
    uint level = find_cache_level(length(p));
    float size = gf.tuning.x * exp2(float(level));
    float2 whole = floor(rt.xy / 128.0);
    int2 cell = gf.anchor.xy + int2(whole);
    float3 local = float3(rt.xy - whole * 128.0, rt.z);
    int3 q = int3(floor(local / size + GI_CACHE_GRID_OFFSET));
    int interior = find_interior(p, true) + 1;
    CacheKey k;
    k.words.x = (uint(cell.x) & 0xFFFF) | (uint(cell.y) << 16);
    k.words.y = (uint(q.x) & 0x7FF) | ((uint(q.y) & 0x7FF) << 11) | (level << 22) | (find_normal_bin(n) << 25) | (uint(interior) << 28);
    k.words.z = uint(q.z);
    k.bucket = hash_words(uint4(k.words, 0), 0x1234567u) % (find_cache_slots() / GI_CACHE_BUCKET);
    k.check = hash_words(uint4(k.words, 0x9E3779B9u), 0x7654321u) | 1u;
    k.size = size;
    k.corner = (float3(q) - GI_CACHE_GRID_OFFSET) * size;
    return k;
}

// A slot's key words back as its cell's corner in RT space and its size.
struct CacheCell {
    float3 corner;          // RT space
    float size;
    uint interior;          // 0 none, else the Interior's index + 1
};

CacheCell read_cache_cell(uint3 words) {
    int2 cell = int2(int(words.x << 16) >> 16, int(words.x) >> 16);
    int qx = int(words.y & 0x7FF);
    int qy = int((words.y >> 11) & 0x7FF);
    uint level = (words.y >> 22) & 7;
    CacheCell c;
    c.size = gf.tuning.x * exp2(float(level));
    float2 cell_corner = float2(cell - gf.anchor.xy) * 128.0;
    c.corner = float3(cell_corner + (float2(qx, qy) - GI_CACHE_GRID_OFFSET) * c.size, (float(int(words.z)) - GI_CACHE_GRID_OFFSET) * c.size);
    c.interior = words.y >> 28;
    return c;
}

// The slot holding `k`, or NO_ID; `insert`: claimed when it has none (and its words written), or
// NO_ID when its bucket is full (counted). Lookups scan the whole bucket: evicted slots leave
// holes. Every request of one key ends in the same slot (the first free one in order), so
// concurrent requests never duplicate a key; which slot a key gets depends on the order requests
// arrive, what the slot holds doesn't.
uint find_cache_slot(CacheKey k, bool insert) {
    uint first = k.bucket * GI_CACHE_BUCKET;
    for (uint i = 0; i < GI_CACHE_BUCKET; i++) {
        if (gi_cache_keys[first + i] == k.check) {
            return first + i;
        }
    }
    if (!insert) {
        return NO_ID;
    }
    for (uint i = 0; i < GI_CACHE_BUCKET; i++) {
        uint was;
        InterlockedCompareExchange(gi_cache_keys[first + i], 0u, k.check, was);
        if (was == 0u) {
            gi_cache[first + i].key.xyz = k.words;
            return first + i;
        }
        if (was == k.check) {
            return first + i;
        }
    }
    InterlockedAdd(gi_control[GC_STATS + GS_CACHE_FULL], 1u);
    return NO_ID;
}

// A request for slot `slot` from render-space point `p` with normal `n`: summed in integers
// (order-independent: the same requests give the same sums however they arrive).
void add_cache_sample(uint slot, CacheKey k, float3 p, float3 n) {
    float3 rt = p + vf.rt_eye.xyz;
    float3 local = float3(rt.xy - floor(rt.xy / 128.0) * 128.0, rt.z);
    uint3 q = uint3(saturate((local - k.corner) / k.size) * GI_ACCUM_STEPS + 0.5);
    uint3 m = uint3(saturate(n * 0.5 + 0.5) * GI_ACCUM_STEPS + 0.5);
    uint at = slot * GI_CACHE_ACCUM;
    InterlockedAdd(gi_cache_accum[at], 1u);
    InterlockedAdd(gi_cache_accum[at + 1], q.x);
    InterlockedAdd(gi_cache_accum[at + 2], q.y);
    InterlockedAdd(gi_cache_accum[at + 3], q.z);
    InterlockedAdd(gi_cache_accum[at + 4], m.x);
    InterlockedAdd(gi_cache_accum[at + 5], m.y);
    InterlockedAdd(gi_cache_accum[at + 6], m.z);
}

// ---- world probes

// Probe `probe`'s tile corner in an atlas of `tile` texels a probe.
uint2 find_probe_tile(uint probe, uint tile) {
    return uint2(probe % GI_ATLAS_PROBES_X, probe / GI_ATLAS_PROBES_X) * tile;
}

// The texel coordinate (pixels) of direction `d` inside probe `probe`'s tile of `inside` texels.
float2 find_probe_texel(uint probe, float3 d, uint inside) {
    float2 o = encode_octahedral(d) * 0.5 + 0.5;
    return float2(find_probe_tile(probe, inside + 2)) + 1.0 + o * float(inside);
}

// The direction of texel (x, y) of a tile's inside of `inside` texels.
float3 find_texel_direction(uint2 t, uint inside) {
    float2 o = (float2(t) + 0.5) / float(inside);
    return decode_octahedral(o * 2.0 - 1.0);
}

float3 sample_probe_irradiance(uint probe, float3 d) {
    float2 size = float2(GI_ATLAS_PROBES_X, GI_ATLAS_ROWS) * float(GI_IRRADIANCE_TEXELS + 2);
    return gi_irradiance.SampleLevel(samplers[2], find_probe_texel(probe, d, GI_IRRADIANCE_TEXELS) / size, 0.0).rgb;
}

float2 sample_probe_depth(uint probe, float3 d) {
    float2 size = float2(GI_ATLAS_PROBES_X, GI_ATLAS_ROWS) * float(GI_DEPTH_TEXELS + 2);
    return gi_depth.SampleLevel(samplers[2], find_probe_texel(probe, d, GI_DEPTH_TEXELS) / size, 0.0);
}

int positive_mod(int a, int b) {
    int r = a % b;
    return r < 0 ? r + b : r;
}

// Where world probe `probe` is meant to be (render space, before its push), its spacing, and
// its key (ProbeState.key): a clipmap probe by toroidal addressing (its slot is its global index
// modulo the cascade's size: a moving clipmap re-initialises only the probes it gains); an
// Interior probe on its volume's grid.
struct ProbePlace {
    float3 position;
    float spacing;
    int4 key;
    uint group;             // 0..3 the cascade, 4 + i Interior volume i
};

ProbePlace place_probe(uint probe) {
    ProbePlace pl;
    uint3 dims = gf.clip_dims.xyz;
    uint per = dims.x * dims.y * dims.z;
    if (probe < gf.counts.x) {
        uint c = probe / per;
        uint k = probe % per;
        int3 slot = int3(k % dims.x, (k / dims.x) % dims.y, k / (dims.x * dims.y));
        int3 corner = gf.clip_corner[c].xyz;
        int3 local = int3(positive_mod(slot.x - corner.x, int(dims.x)), positive_mod(slot.y - corner.y, int(dims.y)), positive_mod(slot.z - corner.z, int(dims.z)));
        float s = gf.clip_origin[c].w;
        pl.position = gf.clip_origin[c].xyz + float3(local) * s - vf.rt_eye.xyz;
        pl.spacing = s;
        pl.key = int4(corner + local, int(c));
        pl.group = c;
        return pl;
    }
    uint rest = probe - gf.counts.x;
    uint v = 0;
    for (uint i = 0; i < gf.interior_count.x; i++) {
        if (rest >= gf.interior_grid[i].w) {
            v = i;
        }
    }
    uint3 n = gf.interior_grid[v].xyz;
    uint k = rest - gf.interior_grid[v].w;
    uint3 l = uint3(k % n.x, (k / n.x) % n.y, k / (n.x * n.y));
    float3 p = gf.interior_center[v].xyz;
    float spacing = 1e9;
    for (uint a = 0; a < 3; a++) {
        float4 axis = gf.interior_axes[v * 3 + a];
        float step = n[a] > 1 ? 2.0 * axis.w / float(n[a] - 1) : 0.0;
        p += axis.xyz * (-axis.w + step * float(l[a]));
        if (n[a] > 1) {
            spacing = min(spacing, step);
        }
    }
    pl.position = p - vf.rt_eye.xyz;
    pl.spacing = spacing;
    pl.key = int4(int3(l), int(0x40000000u | (gf.interior_info[v].y & 0x3FFFFFFu) | (v << 26)));
    pl.group = 4 + v;
    return pl;
}

// Whether probe `probe` holds light it may be interpolated with: its state is this place's, it
// has been updated, and it isn't inside geometry.
bool is_probe_usable(uint probe, int4 key, out float3 offset) {
    ProbeState st = gi_probe_state[probe];
    offset = st.offset.xyz;
    return all(st.key == key) && st.info.y > 0 && (st.info.x & PROBE_INACTIVE) == 0;
}

// DDGI's interpolation of 8 probes around render-space `p` (normal `n`, toward the viewer `v`):
// trilinear weights, a smooth backface weight (the probe behind the surface counts little), and
// Chebyshev's visibility from the probe's depth moments (a probe that can't see the point
// counts nothing: walls block light). Probe (i, j, k) of the grid is found by `probe_at`.
struct ProbeSample {
    float3 irradiance;
    float weight;
};

// The grid the 8 probes come from: a cascade or an Interior volume.
struct ProbeGrid {
    float3 origin;          // probe (0, 0, 0), render space
    float3 axis[3];         // unit axes
    float3 spacing;         // along each axis
    uint3 dims;
    uint group;             // 0..3 cascade, 4 + i Interior i
};

uint find_grid_probe(ProbeGrid grid, int3 l) {
    if (grid.group < 4) {
        uint3 dims = gf.clip_dims.xyz;
        int3 g = gf.clip_corner[grid.group].xyz + l;
        uint3 slot = uint3(positive_mod(g.x, int(dims.x)), positive_mod(g.y, int(dims.y)), positive_mod(g.z, int(dims.z)));
        return grid.group * dims.x * dims.y * dims.z + slot.x + dims.x * (slot.y + dims.y * slot.z);
    }
    uint v = grid.group - 4;
    uint3 n = gf.interior_grid[v].xyz;
    return gf.counts.x + gf.interior_grid[v].w + uint(l.x) + n.x * (uint(l.y) + n.y * uint(l.z));
}

int4 find_grid_key(ProbeGrid grid, int3 l) {
    if (grid.group < 4) {
        return int4(gf.clip_corner[grid.group].xyz + l, int(grid.group));
    }
    uint v = grid.group - 4;
    return int4(l, int(0x40000000u | (gf.interior_info[v].y & 0x3FFFFFFu) | (v << 26)));
}

ProbeGrid make_cascade_grid(uint c) {
    ProbeGrid g;
    float s = gf.clip_origin[c].w;
    g.origin = gf.clip_origin[c].xyz - vf.rt_eye.xyz;
    g.axis[0] = float3(1.0, 0.0, 0.0);
    g.axis[1] = float3(0.0, 1.0, 0.0);
    g.axis[2] = float3(0.0, 0.0, 1.0);
    g.spacing = float3(s, s, s);
    g.dims = gf.clip_dims.xyz;
    g.group = c;
    return g;
}

ProbeGrid make_interior_grid(uint v) {
    ProbeGrid g;
    uint3 n = gf.interior_grid[v].xyz;
    g.origin = gf.interior_center[v].xyz - vf.rt_eye.xyz;
    for (uint a = 0; a < 3; a++) {
        float4 axis = gf.interior_axes[v * 3 + a];
        g.axis[a] = axis.xyz;
        g.spacing[a] = n[a] > 1 ? 2.0 * axis.w / float(n[a] - 1) : 1.0;
        g.origin -= axis.xyz * axis.w;
    }
    g.dims = n;
    g.group = 4 + v;
    return g;
}

ProbeSample sample_probe_grid(ProbeGrid grid, float3 p, float3 n, float3 v) {
    float s = min(grid.spacing.x, min(grid.spacing.y, grid.spacing.z));
    // DDGI's surface bias: off the surface, toward the viewer, so the point isn't behind the
    // depth its probes saw.
    float3 biased = p + (n * 0.2 + v * 0.8) * (0.3 * s);
    float3 d = biased - grid.origin;
    float3 rel = float3(dot(d, grid.axis[0]), dot(d, grid.axis[1]), dot(d, grid.axis[2])) / grid.spacing;
    int3 base = clamp(int3(floor(rel)), int3(0, 0, 0), int3(grid.dims) - 2);
    float3 alpha = saturate(rel - float3(base));
    ProbeSample r;
    r.irradiance = 0.0;
    r.weight = 0.0;
    for (uint i = 0; i < 8; i++) {
        int3 o = int3(i & 1, (i >> 1) & 1, (i >> 2) & 1);
        int3 l = base + o;
        uint probe = find_grid_probe(grid, l);
        float3 offset;
        if (!is_probe_usable(probe, find_grid_key(grid, l), offset)) {
            continue;
        }
        float3 at = grid.origin + grid.axis[0] * (float(l.x) * grid.spacing.x) + grid.axis[1] * (float(l.y) * grid.spacing.y)
            + grid.axis[2] * (float(l.z) * grid.spacing.z) + offset;
        float3 tri3 = lerp(1.0 - alpha, alpha, float3(o));
        float tri = tri3.x * tri3.y * tri3.z;
        float3 to_probe = normalize(at - p);
        float w = (dot(to_probe, n) + 1.0) * 0.5;
        w = w * w + 0.2;
        // Chebyshev: how likely the probe sees the biased point, from its depth moments along
        // the direction toward the point.
        float3 from_probe = biased - at;
        float dist = length(from_probe);
        float2 m = sample_probe_depth(probe, from_probe / max(dist, 1e-4));
        if (dist > m.x) {
            float variance = abs(m.x * m.x - m.y);
            float x = dist - m.x;
            float cheb = variance / (variance + x * x);
            w *= max(cheb * cheb * cheb, 0.0);
        }
        w = max(w, 1e-6);
        // Crush tiny weights (DDGI): a probe that barely sees the point shouldn't light it.
        if (w < 0.2) {
            w *= w * w / (0.2 * 0.2);
        }
        w *= tri;
        r.irradiance += sample_probe_irradiance(probe, n) * w;
        r.weight += w;
    }
    return r;
}

// Where `p` lies in cascade `c` (its probes, from the corner): 0 at its outer probes, more inside.
float find_cascade_depth(uint c, float3 p) {
    float s = gf.clip_origin[c].w;
    float3 rel = (p + vf.rt_eye.xyz - gf.clip_origin[c].xyz) / s;
    float3 inside = min(rel, float3(gf.clip_dims.xyz) - 1.0 - rel);
    return min(inside.x, min(inside.y, inside.z));
}

// The clipmaps' irradiance at `p`: the finest cascade holding it (a probe in from its edge),
// blended into the next over the two probes nearest its edge; the sky light past the last.
float3 find_clipmap_irradiance(float3 p, float3 n, float3 v) {
    uint cascades = gf.clip_dims.w;
    for (uint c = 0; c < cascades; c++) {
        float depth = find_cascade_depth(c, p);
        if (depth < 1.0) {
            continue;
        }
        ProbeSample a = sample_probe_grid(make_cascade_grid(c), p, n, v);
        float t = saturate((depth - 1.0) / 2.0);
        if (a.weight <= 1e-4) {
            continue;
        }
        float3 e = a.irradiance / a.weight;
        if (t < 1.0 && c + 1 < cascades && find_cascade_depth(c + 1, p) >= 1.0) {
            ProbeSample b = sample_probe_grid(make_cascade_grid(c + 1), p, n, v);
            if (b.weight > 1e-4) {
                e = lerp(b.irradiance / b.weight, e, t);
            }
        }
        return e;
    }
    // Past the probes (PLAN.md, Lighting: "beyond probe range: sky irradiance").
    return find_sky_irradiance(n);
}

// The world probes' irradiance at render-space `p` with normal `n`, seen along `v` (toward the
// viewer): inside an Interior volume its own probes only, blended into the clipmaps within its
// open portals' bands; elsewhere the clipmaps only. The light at a point inside never comes from a
// probe outside its walls.
float3 find_world_irradiance(float3 p, float3 n, float3 v) {
    int i = find_interior(p, true);
    if (i < 0) {
        return find_clipmap_irradiance(p, n, v);
    }
    ProbeSample s = sample_probe_grid(make_interior_grid(uint(i)), p, n, v);
    float3 inner = s.weight > 1e-4 ? s.irradiance / s.weight : float3(0.0, 0.0, 0.0);
    float t = find_interior_weight(uint(i), p);
    if (t >= 1.0) {
        return inner;
    }
    return lerp(find_clipmap_irradiance(p, n, v), inner, t);
}

// ---- direct light at a point (the cache's direct term)

// A point light's shadow ray stops this short of it (m): its own fitting (surface_lighting.slang's).
static const float GI_LIGHT_CLEARANCE = 0.02;
// Point lights a point traces shadow rays toward, nearest first in the grid's order; the rest
// count unshadowed (the slice has at most 3 reaching any point).
static const uint GI_LIGHT_SHADOWS = 8;

// The sun's and the point lights' light a white Lambert surface at render-space `p` with normal
// `n` reflects, with shadow rays from `p` lifted `bias` m along `n`; `rays` counts them.
float3 find_direct_irradiance(float3 p, float3 n, float bias, inout uint rays) {
    float3 e = 0.0;
    float3 origin = p + n * bias;
    bool traced = (vf.rt.x & (RT_SUN_RAY | RT_LIGHT_RAY)) != 0;
    float3 l = g.sun_dir.xyz;
    float nl = dot(n, l);
    if (nl > 0.0 && g.sun_dir.w > 0.0) {
        float lit = 1.0;
        if (traced) {
            rays += 1;
            lit = trace_shadow_ray(origin, l, vf.rt_eye.w);
            float closed;
            if (lit > 0.0 && crosses_closed_portal(origin, l, vf.rt_eye.w, closed)) {
                lit = 0.0;
            }
        }
        e += find_sun_light() * (nl * lit);
    }
    LightRange r = find_lights(p);
    uint shadowed = 0;
    for (uint k = 0; k < r.count; k++) {
        PointLight pl = read_light(r, k);
        float3 to = pl.pos_radius.xyz - p;
        float d2 = dot(to, to);
        float radius = pl.pos_radius.w;
        if (d2 >= radius * radius) {
            continue;
        }
        float3 ld = to * rsqrt(max(d2, 1e-8));
        float lnl = dot(n, ld);
        if (lnl <= 0.0) {
            continue;
        }
        float lit = 1.0;
        if (traced && pl.color.w > 0.5 && shadowed < GI_LIGHT_SHADOWS) {
            float3 to_light = pl.pos_radius.xyz - origin;
            float reach = length(to_light) - GI_LIGHT_CLEARANCE;
            if (reach > 0.0) {
                shadowed += 1;
                rays += 1;
                float3 ld2 = to_light / max(length(to_light), 1e-6);
                lit = trace_shadow_ray(origin, ld2, reach);
                float closed;
                if (lit > 0.0 && crosses_closed_portal(origin, ld2, reach, closed)) {
                    lit = 0.0;
                }
            }
        }
        e += pl.color.rgb * (find_attenuation(d2, radius) * lnl * lit);
    }
    return e;
}

// ---- hit shading

// The surface a GI ray hit, as hit shading needs it.
struct BounceSurface {
    float3 position;        // render space
    float3 normal;          // geometric, facing the ray's origin
    float3 diffuse;         // albedo x (1 - metallic)
    float3 emissive;
    bool unlit;
};

// What the ray along `dir` hit: fetch_hit through the material library at reduced detail (PLAN.md,
// Render pipeline: "RT hit shading: same material library, reduced detail"), its textures at a
// mip their footprint (`spread` rad a ray, at the hit's distance) selects.
BounceSurface read_bounce_surface(Hit h, float3 dir, float spread) {
    HitPoint hp = fetch_hit(h.instance, h.geometry, h.primitive, h.barycentrics);
    MaterialInputs mi = make_hit_inputs(hp);
    if (dot(mi.geometric_normal, dir) > 0.0) {
        mi.geometric_normal = -mi.geometric_normal;
        mi.normal = -mi.normal;
    }
    // A texel a centimetre (a 1 m UV tile of 1024 texels), against the footprint.
    float lod = max(log2(max(h.t * spread * 1024.0, 1.0)), 0.0);
    Surface s = evaluate_material_coarse(mi, lod);
    BounceSurface b;
    b.position = hp.position;
    b.normal = mi.geometric_normal;
    b.diffuse = s.albedo * (1.0 - s.metallic);
    b.emissive = s.emissive;
    b.unlit = s.model == MODEL_UNLIT;
    if (b.unlit) {
        b.diffuse = s.albedo;
    }
    return b;
}

// The light leaving a hit toward the ray's origin: its diffuse colour times the cache's light at
// its cell, plus its emission (an unlit surface: its albedo and emission). A cell the cache
// doesn't hold yet (requested now, shaded at the end of the frame) is lit on the spot: its direct
// light with shadow rays, plus the world probes' when `probes` (the passes after the probe
// update; the probe update itself may not read the atlases it writes). `request` (CACHE_*): a
// lookup only; the request counted for a cell the cache holds; or counted, the cell inserted
// when it has none (the cache keeps what is asked for).
float3 shade_bounce_hit(Hit h, float3 dir, float spread, bool probes, uint request, inout uint rays) {
    BounceSurface b = read_bounce_surface(h, dir, spread);
    if (b.unlit) {
        return b.diffuse + b.emissive;
    }
    CacheKey k = make_cache_key(b.position, b.normal);
    uint slot = find_cache_slot(k, request == CACHE_INSERT);
    float3 e;
    if (slot != NO_ID && request != CACHE_LOOKUP) {
        add_cache_sample(slot, k, b.position, b.normal);
    }
    if (slot != NO_ID && gi_cache[slot].normal.w > 0.0) {
        e = gi_cache[slot].irradiance.rgb;
    } else {
        e = find_direct_irradiance(b.position, b.normal, 0.01 + 1e-4 * h.t, rays);
        if (probes) {
            e += find_world_irradiance(b.position, b.normal, b.normal);
        }
    }
    return b.diffuse * e + b.emissive;
}

// A ray's radiance kept under the limit (gf.tuning2.w, luminance): a tiny bright emitter a few
// rays hit would sparkle in the probes (fireflies) otherwise.
float3 clamp_radiance(float3 c) {
    float y = find_gi_luminance(c);
    float limit = gf.tuning2.w;
    return y > limit ? c * (limit / y) : c;
}

// ---- L1 SH (the screen probes')

// What a white Lambert surface facing `n` reflects of the light the SH holds: Ramamoorthi and
// Hanrahan's band factors (pi, 2 pi / 3) over pi.
float evaluate_sh_irradiance(float4 sh, float3 n) {
    return sh.x * 0.282095 + (2.0 / 3.0) * 0.488603 * dot(sh.yzw, n);
}

float3 evaluate_sh3(ProbeLight l, float3 n) {
    return float3(evaluate_sh_irradiance(l.r, n), evaluate_sh_irradiance(l.g, n), evaluate_sh_irradiance(l.b, n));
}

// A probe's light for a surface facing `n`: exact facing the probe's own normal `probe_n`, the
// SH's change toward `n` added.
float3 evaluate_probe_light(ProbeLight l, float3 probe_n, float3 n) {
    return max(l.e.rgb + evaluate_sh3(l, n) - evaluate_sh3(l, probe_n), 0.0);
}

// The light `e` (a white Lambert surface's) arriving evenly over the hemisphere about `n`: what
// evaluate_probe_light gives back as `e` facing `n`.
ProbeLight make_hemisphere_light(float3 e, float3 n) {
    float c0 = 2.0 * GI_PI * 0.282095;
    float3 c1 = n * (GI_PI * 0.488603);
    ProbeLight l;
    l.r = float4(c0, c1) * e.r;
    l.g = float4(c0, c1) * e.g;
    l.b = float4(c0, c1) * e.b;
    l.e = float4(e, 0.0);
    return l;
}

// ---- debug views (render::DebugView's order: scene.slang's DEBUG_* go on from here)

static const uint DEBUG_GI = 22;
static const uint DEBUG_GI_PROBES = 23;
static const uint DEBUG_RADIANCE_CACHE = 24;
static const uint DEBUG_SCREEN_PROBES = 25;
static const uint DEBUG_GI_ONLY = 26;
static const uint DEBUG_DIRECT_ONLY = 27;

// A colour per world probe group: cascades 0..3 blue, cyan, green, yellow; an Interior orange.
float3 find_group_color(uint group) {
    if (group == 0) {
        return float3(0.1, 0.25, 0.9);
    } else if (group == 1) {
        return float3(0.1, 0.75, 0.8);
    } else if (group == 2) {
        return float3(0.15, 0.8, 0.2);
    } else if (group == 3) {
        return float3(0.9, 0.85, 0.1);
    }
    return float3(0.95, 0.5, 0.1);
}

// radiance_cache: the cache's light at render-space `p` (geometric normal `n`, facing the camera)
// times the albedo, tinted by its cell's hash so the cells show; magenta where it has none yet.
float3 show_radiance_cache(float3 p, float3 n, float3 albedo) {
    CacheKey k = make_cache_key(p, n);
    uint slot = find_cache_slot(k, false);
    if (slot == NO_ID || gi_cache[slot].normal.w <= 0.0) {
        return float3(0.6, 0.0, 0.6);
    }
    uint h = k.check;
    float3 tint = 0.7 + 0.3 * float3(h & 255, (h >> 8) & 255, (h >> 16) & 255) / 255.0;
    return albedo * gi_cache[slot].irradiance.rgb * tint;
}

// gi_probes: the world probes along the camera ray through `pixel` before distance `dist` as
// spheres (the Interior volume the camera stands in, else cascade 0), shaded by their irradiance
// toward the sphere's normal, ringed by their group's colour; a white dot when pushed, red when
// inactive, grey before their first update. `background` where none is hit.
float3 show_gi_probes(float3 dir, float dist, float3 background) {
    int inside = find_interior(float3(0.0, 0.0, 0.0), false);
    ProbeGrid grid = inside >= 0 ? make_interior_grid(uint(inside)) : make_cascade_grid(0);
    float s = min(grid.spacing.x, min(grid.spacing.y, grid.spacing.z));
    float radius = 0.1 * s;
    float best = dist;
    float3 c = background;
    float end = min(dist, 48.0 * s);
    for (uint i = 0; i < 512; i++) {
        float t = s * 0.25 * float(i);
        if (t > end) {
            break;
        }
        float3 q = dir * t - grid.origin;
        float3 rel = float3(dot(q, grid.axis[0]), dot(q, grid.axis[1]), dot(q, grid.axis[2])) / grid.spacing;
        int3 l = clamp(int3(round(rel)), int3(0, 0, 0), int3(grid.dims) - 1);
        uint probe = find_grid_probe(grid, l);
        ProbeState st = gi_probe_state[probe];
        float3 at = grid.origin + grid.axis[0] * (float(l.x) * grid.spacing.x) + grid.axis[1] * (float(l.y) * grid.spacing.y)
            + grid.axis[2] * (float(l.z) * grid.spacing.z) + st.offset.xyz;
        float b = dot(dir, at);
        float disc = b * b - dot(at, at) + radius * radius;
        if (disc < 0.0) {
            continue;
        }
        float hit = b - sqrt(disc);
        if (hit <= 0.0 || hit >= best) {
            continue;
        }
        best = hit;
        float3 n = normalize(dir * hit - at);
        float facing = dot(n, -dir);
        bool valid = all(st.key == find_grid_key(grid, l)) && st.info.y > 0;
        float3 e = valid ? sample_probe_irradiance(probe, n) : float3(0.35, 0.35, 0.35);
        if (valid && (st.info.x & PROBE_INACTIVE) != 0) {
            e = float3(0.8, 0.05, 0.05);
        }
        c = facing < 0.35 ? find_group_color(grid.group) : e;
        if (valid && (st.info.x & PROBE_PUSHED) != 0 && facing > 0.97) {
            c = float3(1.0, 1.0, 1.0);
        }
    }
    return c;
}

// screen_probes: the light of the screen probe whose tile holds pixel `px` for normal `n` (this
// frame's history rows); white where a probe sits, black for a tile without one.
float3 show_screen_probe(uint2 px, float3 n) {
    uint2 tile = px / gf.screen.x;
    if (tile.x >= gf.screen.y || tile.y >= gf.screen.z) {
        return 0.0;
    }
    ScreenProbe q = gi_screen[gf.screen_buf.z + tile.y * gf.screen.y + tile.x];
    if (q.position.w <= 0.0) {
        return 0.0;
    }
    float4 c = project(q.position.xyz);
    float2 at = (c.xy / c.w * 0.5 + 0.5) * g.screen.xy;
    if (length(at - (float2(px) + 0.5)) < 1.5) {
        return float3(1.0, 1.0, 1.0);
    }
    return evaluate_probe_light(q.light, q.normal.xyz, n);
}

// ---- no weather inside an Interior (PLAN.md, Volumes: "Interior: no sun or weather")

// The stretches of the camera's ray to render-space `p` that lie inside the Interior volumes'
// boxes (one per volume, clipped to [0, |p|]): the height fog and the aerial perspective, the
// outdoors' air, aren't integrated over them: the walls, not the eye's depth inside, decide
// (the removed forward renderer faded the fog by an interior factor at the eye).
uint find_inside_spans(float3 p, out float2 spans[8]) {
    float len = length(p);
    float3 dir = p / max(len, 1e-5);
    uint n = 0;
    for (uint i = 0; i < gf.interior_count.x; i++) {
        spans[i] = float2(0.0, 0.0);
        float3 o = locate_in_interior(i, float3(0.0, 0.0, 0.0));
        float3 dl = turn_into_interior(i, dir);
        float t0 = 0.0;
        float t1 = len;
        for (uint a = 0; a < 3; a++) {
            float half_extent = gf.interior_axes[i * 3 + a].w;
            float oa = o[a];
            float da = dl[a];
            if (abs(da) < 1e-6) {
                if (abs(oa) > half_extent) {
                    t1 = -1.0;
                }
                continue;
            }
            float ta = (-half_extent - oa) / da;
            float tb = (half_extent - oa) / da;
            t0 = max(t0, min(ta, tb));
            t1 = min(t1, max(ta, tb));
        }
        // Its cuts: each plane keeps the side where n . p <= d.
        uint cuts = min(gf.interior_info[i].z, 4u);
        for (uint k = 0; k < cuts; k++) {
            float4 c = gf.interior_cut[i * 4 + k];
            float no = dot(c.xyz, o);
            float nd = dot(c.xyz, dl);
            if (abs(nd) < 1e-6) {
                if (no > c.w) {
                    t1 = -1.0;
                }
                continue;
            }
            float tp = (c.w - no) / nd;
            if (nd > 0.0) {
                t1 = min(t1, tp);
            } else {
                t0 = max(t0, tp);
            }
        }
        if (t1 > t0) {
            spans[n] = float2(t0, t1);
            n += 1;
        }
    }
    return n;
}

// The height fog's optical depth from the camera to render-space `q` (common.slang's coverage, inverted).
float find_fog_depth(float3 q) {
    return -log(max(1.0 - fog_coverage(q), 1e-6));
}

// fog_coverage to render-space `p` over the ray's outdoor stretches only.
float find_outdoor_fog_coverage(float3 p) {
    if (gf.interior_count.x == 0) {
        return fog_coverage(p);
    }
    float2 spans[8];
    uint n = find_inside_spans(p, spans);
    if (n == 0) {
        return fog_coverage(p);
    }
    float3 dir = normalize(p);
    float depth = find_fog_depth(p);
    for (uint k = 0; k < n; k++) {
        depth -= find_fog_depth(dir * spans[k].y) - find_fog_depth(dir * spans[k].x);
    }
    return 1.0 - exp(-max(depth, 0.0));
}

// find_aerial to render-space `p` over the ray's outdoor stretches only: what the inside stretches
// scattered in is taken out, and their transmittance divided out.
float4 find_outdoor_aerial(float3 p) {
    float4 a = find_aerial(p);
    if (gf.interior_count.x == 0) {
        return a;
    }
    float2 spans[8];
    uint n = find_inside_spans(p, spans);
    float3 dir = normalize(p);
    for (uint k = 0; k < n; k++) {
        float4 near = find_aerial(dir * spans[k].x);
        float4 far = find_aerial(dir * spans[k].y);
        a.rgb -= max(far.rgb - near.rgb, 0.0);
        a.a = min(a.a * near.a / max(far.a, 1e-4), 1.0);
    }
    a.rgb = max(a.rgb, 0.0);
    return a;
}
