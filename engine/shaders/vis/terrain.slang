// The terrain shading model (render_vk/PIPELINE.md, Terrain; PLAN.md, Terrain: Materials), part
// of the one material library: material.slang includes it after its helpers and calls
// evaluate_terrain for a ShadingModel::terrain material.
//   inputs    the cell's index map (two layer IDs + the second's share per heightfield sample,
//             0.5 m apart, read unfiltered), its layers (rows of the materials table: a texture
//             set, whole tiles per cell, triplanar, sharpness, tint, roughness, mean colour, the
//             slope rule's threshold), the mesh's UVs = cell-local meters, the cell's coordinates
//   weights   the four texels around the point (bilinear by hand: IDs can't be filtered), the
//             lookup moved by a small world-anchored warp (edges irregular below a texel); each
//             texel's two layers summed per distinct layer (at most 4); then the slope rule: the
//             steep layer covers ground past its threshold whatever the paint says
//   layers    each layer with weight: its textures (colour, normal, ORM) with explicit gradients
//             through its projection: top-down at its tile, anti-tiled (a second copy rotated by
//             atan(4/3), world-anchored, swapped in by a noise mask over 5 m with a height-led
//             seam), crossfaded to a 4x macro tile with distance (its contrast faded, its tile-sized
//             patches flattened, no normal map past 60 m); a triplanar layer is projected from
//             the sides on slopes (contour-following strata)
//   blend     height blending: b_l = w_l^p (h_l + 0.05)^(p - 1), p the weights' mean sharpness,
//             h the layer's ORM alpha; p = 1 is a plain crossfade, higher a narrower edge led by
//             the heights (dirt fills between tufts, rock breaks through)
//   variation brightness over 32, 10.7 and 5.3 m and a dry / lush hue (world-anchored value noise)
//   coarse    ray hits: the weights and the layers' mean colours, no texture
// Everything world-anchored is integer: lattice points and tile corners are cell x per-cell
// counts + floor(cell-local), never an f32 world coordinate; z (triplanar) is the world height.
#pragma once

static const uint TERRAIN_SLOTS = 4;            // distinct layers a pixel blends
static const float TERRAIN_NEAR_END = 22.0;     // m: the near tile starts fading to the macro tile
static const float TERRAIN_FAR = 40.0;          // m: the macro tile alone beyond
static const float TERRAIN_FLAT_NORMAL = 60.0;  // m: no normal map beyond (its mips are flat there)
static const float TERRAIN_FADE = 140.0;        // m: the colour's contrast is 60 % faded by here
static const float TERRAIN_MACRO = 4.0;          // the macro tile is about this many times the layer's
static const float TERRAIN_FLAT_MIP = 8.0;      // 4 x 4 texels a tile on the sets' 1024 x 1024
static const float TERRAIN_FLATTEN = 0.8;       // how much of the tile-sized patches goes
static const float TERRAIN_MIN_WEIGHT = 0.004;  // a layer below this share isn't sampled

// A terrain material's row (render_vk/vis/material.ctx, make_gpu_terrain).
struct TerrainCell {
    uint index_map;
    uint first;             // the layers' first row in the materials table
    uint count;
    int2 cell;
    int steep;              // the slope rule's layer, -1 none
    float apron;            // index-map texels before the cell's sample 0
    float texels_per_m;
    float cell_size;
    float3 factor;          // the material's base colour
};

TerrainCell read_terrain_cell(GpuMaterial m) {
    TerrainCell c;
    c.index_map = m.textures.x;
    c.first = m.textures.y;
    c.count = max(m.textures.z, 1u);
    c.cell = int2(m.params.xy);
    c.steep = int(m.params.z);
    c.apron = m.params.w;
    c.texels_per_m = m.misc.z;
    c.cell_size = m.misc.w;
    c.factor = m.base_color.rgb;
    return c;
}

// A layer's row (make_gpu_layer).
struct TerrainLayer {
    uint color;
    uint normal;
    uint orm;
    bool triplanar;
    float tiles;            // whole tiles per cell
    float sharpness;
    float3 tint;
    float roughness;        // times the ORM's
    float3 mean;            // the colour texture's mean x tint (ray hits)
    float steep;            // the slope rule's 1 - cos(threshold); 0 none
};

TerrainLayer read_terrain_layer(TerrainCell c, uint id) {
    GpuMaterial r = materials[c.first + min(id, c.count - 1)];
    TerrainLayer l;
    l.color = r.textures.x;
    l.normal = r.textures.y;
    l.orm = r.textures.z;
    l.triplanar = (r.textures.w & MATERIAL_TRIPLANAR) != 0;
    l.tiles = max(r.params.x, 1.0);
    l.sharpness = r.base_color.w;
    l.tint = r.base_color.rgb;
    l.roughness = r.emissive.w;
    l.mean = r.emissive.rgb;
    l.steep = r.params.y;
    return l;
}

// ---- world-anchored noise: integer lattices (cell x per_cell + the step within the cell)

uint hash_terrain_lattice(int2 p, uint seed) {
    uint h = (uint(p.x) * 0x8DA6B343u) ^ (uint(p.y) * 0xD8163841u) ^ (seed * 0xCB1AB31Fu);
    h ^= h >> 16;
    h *= 0x7FEB352Du;
    h ^= h >> 15;
    h *= 0x846CA68Bu;
    h ^= h >> 16;
    return h;
}

float read_lattice_value(int2 p, uint seed) {
    return float(hash_terrain_lattice(p, seed) >> 8) * (1.0 / 16777216.0);
}

// Two value noises 0..1 at once (one hash a lattice point, 16 bits each).
float2 find_world_noise2(TerrainCell c, float2 local, uint per_cell, uint seed) {
    float2 q = local * (float(per_cell) / c.cell_size);
    float2 fq = floor(q);
    int2 k = c.cell * int(per_cell) + int2(fq);
    float2 f = q - fq;
    float2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    uint4 h = uint4(hash_terrain_lattice(k, seed), hash_terrain_lattice(k + int2(1, 0), seed),
        hash_terrain_lattice(k + int2(0, 1), seed), hash_terrain_lattice(k + int2(1, 1), seed));
    float4 x = float4(h & 0xFFFFu) * (1.0 / 65536.0);
    float4 y = float4(h >> 16) * (1.0 / 65536.0);
    return float2(lerp(lerp(x.x, x.y, u.x), lerp(x.z, x.w, u.x), u.y), lerp(lerp(y.x, y.y, u.x), lerp(y.z, y.w, u.x), u.y));
}

// Value noise 0..1, `per_cell` lattice steps across a cell (quintic fade).
float find_world_noise(TerrainCell c, float2 local, uint per_cell, uint seed) {
    float2 q = local * (float(per_cell) / c.cell_size);
    float2 fq = floor(q);
    int2 k = c.cell * int(per_cell) + int2(fq);
    float2 f = q - fq;
    float2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    float a = read_lattice_value(k, seed);
    float b = read_lattice_value(k + int2(1, 0), seed);
    float d = read_lattice_value(k + int2(0, 1), seed);
    float e = read_lattice_value(k + int2(1, 1), seed);
    return lerp(lerp(a, b, u.x), lerp(d, e, u.x), u.y);
}

// ---- the index map

struct TerrainWeights {
    uint id[TERRAIN_SLOTS];
    float w[TERRAIN_SLOTS];
    uint n;
};

// Every slot index below is a constant (unrolled loops, no t.id[t.n]): the slots stay in
// registers instead of spilling to local memory.
void add_terrain_weight(inout TerrainWeights t, uint id, float w) {
    if (w <= 0.0) {
        return;
    }
    bool done = false;
    [unroll]
    for (uint k = 0; k < TERRAIN_SLOTS; k++) {
        if (!done && k < t.n && t.id[k] == id) {
            t.w[k] += w;
            done = true;
        }
    }
    if (done) {
        return;
    }
    if (t.n < TERRAIN_SLOTS) {
        [unroll]
        for (uint k = 0; k < TERRAIN_SLOTS; k++) {
            if (k == t.n) {
                t.id[k] = id;
                t.w[k] = w;
            }
        }
        t.n += 1;
        return;
    }
    // A fifth layer around one point (rare: three materials meeting in a texel's square): it
    // takes the smallest slot's place if it weighs more.
    float least = t.w[0];
    uint at = 0;
    [unroll]
    for (uint k = 1; k < TERRAIN_SLOTS; k++) {
        if (t.w[k] < least) {
            least = t.w[k];
            at = k;
        }
    }
    [unroll]
    for (uint k = 0; k < TERRAIN_SLOTS; k++) {
        if (k == at && w > least) {
            t.id[k] = id;
            t.w[k] = w;
        }
    }
}

// The lookup's warp (m): two octaves, 2 m and 0.5 m, +-0.3 and +-0.1 m. Below the index map's
// texel, so its edges follow no grid.
float2 find_terrain_warp(TerrainCell c, float2 local) {
    return (find_world_noise2(c, local, 64, 0x3A1) - 0.5) * 0.6 + (find_world_noise2(c, local, 256, 0x3A3) - 0.5) * 0.2;
}

// The layers' weights at a cell-local point: the four index-map texels around it, bilinear.
TerrainWeights find_terrain_weights(TerrainCell c, float2 local, bool warp) {
    TerrainWeights t;
    t.n = 0;
    [unroll]
    for (uint k = 0; k < TERRAIN_SLOTS; k++) {
        t.id[k] = 0;
        t.w[k] = 0.0;
    }
    float2 at = local;
    if (warp) {
        at += find_terrain_warp(c, local);
    }
    uint width;
    uint height;
    textures[NonUniformResourceIndex(c.index_map)].GetDimensions(width, height);
    float2 q = clamp(at * c.texels_per_m + c.apron, 0.0, float2(width - 1, height - 1));
    int2 k0 = min(int2(floor(q)), int2(width - 2, height - 2));
    float2 f = q - float2(k0);
    float4 corner = float4((1.0 - f.x) * (1.0 - f.y), f.x * (1.0 - f.y), (1.0 - f.x) * f.y, f.x * f.y);
    [unroll]
    for (uint k = 0; k < 4; k++) {
        int2 at_texel = k0 + int2(k & 1, k >> 1);
        uint3 texel = uint3(round(textures[NonUniformResourceIndex(c.index_map)].Load(int3(at_texel, 0)).rgb * 255.0));
        float share = float(texel.z) / 255.0;
        add_terrain_weight(t, texel.x, corner[k] * (1.0 - share));
        add_terrain_weight(t, texel.y, corner[k] * share);
    }
    return t;
}

// The slope rule: ground steeper than the steep layer's threshold shows it whatever the index
// map says; over +-0.05 of 1 - n.z (about +-5 degrees at 40), the threshold jittered over 4 m so
// the line isn't a contour. In the shader, not the map: the map's texel spans up to 1.4 m of a
// 70-degree face, and per pixel the slope is exact.
void apply_slope_rule(TerrainCell c, inout TerrainWeights t, float3 n, float2 local) {
    if (c.steep < 0) {
        return;
    }
    TerrainLayer l = read_terrain_layer(c, uint(c.steep));
    if (l.steep <= 0.0) {
        return;
    }
    float jitter = (find_world_noise(c, local, 32, 0x51) - 0.5) * 0.08;
    float r = smoothstep(l.steep - 0.05, l.steep + 0.05, 1.0 - n.z + jitter);
    if (r <= 0.0) {
        return;
    }
    [unroll]
    for (uint k = 0; k < TERRAIN_SLOTS; k++) {
        t.w[k] *= 1.0 - r;
    }
    add_terrain_weight(t, uint(c.steep), r);
}

// ---- one layer's textures

struct TerrainSample {
    float3 color;           // linear, x tint
    float4 orm;             // occlusion, roughness, metallic, height
    float3 normal;          // world, unit
};

TerrainSample make_empty_terrain_sample() {
    TerrainSample r;
    r.color = float3(0.0, 0.0, 0.0);
    r.orm = float4(0.0, 0.0, 0.0, 0.0);
    r.normal = float3(0.0, 0.0, 0.0);
    return r;
}

TerrainSample scale_terrain_sample(TerrainSample a, float k) {
    TerrainSample r;
    r.color = a.color * k;
    r.orm = a.orm * k;
    r.normal = a.normal * k;
    return r;
}

TerrainSample add_terrain_sample(TerrainSample a, TerrainSample b) {
    TerrainSample r;
    r.color = a.color + b.color;
    r.orm = a.orm + b.orm;
    r.normal = a.normal + b.normal;
    return r;
}

// The share of `b` in a height-led blend of two weighted samples: w^p (h + 0.05)^(p - 1).
float find_height_share(float wa, float ha, float wb, float hb, float p) {
    float la = p * log2(max(wa, 1e-6)) + (p - 1.0) * log2(ha + 0.05);
    float lb = p * log2(max(wb, 1e-6)) + (p - 1.0) * log2(hb + 0.05);
    return 1.0 / (1.0 + exp2(la - lb));
}

// A tap: the three textures at one projection, the normal through its frame (t along u, b up the
// image, n the surface's). A planar layer's colour loses most of its tile-sized patches (divided
// by the texture at TERRAIN_FLAT_MIP, 4 x 4 texels a tile, times the mean): repeated every tile
// they line up into rows and a grid past 15 m; the macro variation is the ground's large scale.
TerrainSample sample_terrain_tap(TerrainLayer l, float2 uv, float2 dx, float2 dy, float3 t, float3 b, float3 n, Lookup look) {
    TerrainSample s;
    s.color = sample_texture(l.color, uv, dx, dy, look).rgb * l.tint;
    if (!l.triplanar) {
        float3 low = textures[NonUniformResourceIndex(l.color)].SampleLevel(samplers[0], uv, TERRAIN_FLAT_MIP).rgb * l.tint;
        s.color *= lerp(float3(1.0, 1.0, 1.0), l.mean / max(low, 1e-4), TERRAIN_FLATTEN);
    }
    s.orm = sample_texture(l.orm, uv, dx, dy, look);
    s.normal = n;
    if (look.distance < TERRAIN_FLAT_NORMAL) {
        float3 tn = unpack_normal(sample_texture(l.normal, uv, dx, dy, look));
        s.normal = normalize(t * tn.x + b * tn.y + n * tn.z);
    }
    return s;
}

// A horizontal direction d carried onto the heightfield's surface (normal n): the
// parameterisation's own tangent, (d, -(n.xy . d) / n.z), so the frame is seam-free.
float3 find_planar_tangent(float3 n, float2 d) {
    return normalize(float3(d, -dot(n.xy, d) / max(n.z, 0.05)));
}

// A layer projected from above at `tiles` a cell, anti-tiled: the plain copy A and a copy B
// rotated by atan(4/3) (the rotation (3, -4; 4, 3) / 5 keeps whole-tile cell corners on a lattice
// of fifths: its offset is exact integer arithmetic), swapped by a noise mask of `mask` steps a
// cell, the seam led by the copies' heights.
TerrainSample sample_terrain_planar(TerrainLayer l, TerrainCell c, uint layer, MaterialInputs i, float tiles, uint mask, Lookup look) {
    float k = tiles / c.cell_size;
    float2 a = i.uv * k;
    float2 adx = i.uv_ddx * k;
    float2 ady = i.uv_ddy * k;
    float3 n = i.normal;
    float m = find_world_noise(c, i.uv, mask, 0xA70 + layer);
    float t = smoothstep(0.42, 0.58, m);
    TerrainSample sa = make_empty_terrain_sample();
    if (t < 1.0) {
        sa = sample_terrain_tap(l, float2(a.x, -a.y), float2(adx.x, -adx.y), float2(ady.x, -ady.y),
            find_planar_tangent(n, float2(1.0, 0.0)), find_planar_tangent(n, float2(0.0, 1.0)), n, look);
        if (t <= 0.0) {
            return sa;
        }
    }
    int2 o = c.cell * int(tiles);
    int2 r = int2(3 * o.x - 4 * o.y, 4 * o.x + 3 * o.y);
    float2 offset = float2(find_floor_mod5(r.x), find_floor_mod5(r.y)) / 5.0 + float2(0.37, 0.71);
    float2 bq = offset + float2(3.0 * a.x - 4.0 * a.y, 4.0 * a.x + 3.0 * a.y) / 5.0;
    float2 bdx = float2(3.0 * adx.x - 4.0 * adx.y, 4.0 * adx.x + 3.0 * adx.y) / 5.0;
    float2 bdy = float2(3.0 * ady.x - 4.0 * ady.y, 4.0 * ady.x + 3.0 * ady.y) / 5.0;
    TerrainSample sb = sample_terrain_tap(l, float2(bq.x, -bq.y), float2(bdx.x, -bdx.y), float2(bdy.x, -bdy.y),
        find_planar_tangent(n, float2(0.6, -0.8)), find_planar_tangent(n, float2(0.8, 0.6)), n, look);
    if (t >= 1.0) {
        return sb;
    }
    float share = find_height_share(1.0 - t, sa.orm.a, t, sb.orm.a, l.sharpness);
    TerrainSample s = add_terrain_sample(scale_terrain_sample(sa, 1.0 - share), scale_terrain_sample(sb, share));
    s.normal = normalize(s.normal);
    return s;
}

// x mod 5 in 0..4 for any sign of x. Written out: `((x % 5) + 5) % 5` came out of slangc wrong
// for negative x (friction/pipeline_terrain_materials.md 5).
int find_floor_mod5(int x) {
    int q = x / 5;
    int m = x - q * 5;
    return m < 0 ? m + 5 : m;
}

// The macro tile: about TERRAIN_MACRO times the layer's, whole per cell.
float find_macro_tiles(TerrainLayer l) {
    return max(floor(l.tiles / TERRAIN_MACRO + 0.5), 1.0);
}

// The weight of the macro tile at distance d: 0 near, 1 past TERRAIN_FAR.
float find_terrain_far(MaterialInputs i) {
    return smoothstep(TERRAIN_NEAR_END, TERRAIN_FAR, length(i.position));
}

// How much of a triplanar layer is projected from the sides: by the smooth (vertex) normal's
// slope, 0 below 12 degrees, 1 past 26. Rock's strata then follow the contour lines on any slope
// it covers (from above they would read as planks: the slope stretches them at most 1 / sin 26 =
// 2.3 times, where the slope rule puts no rock).
float find_side_share(float3 n) {
    return smoothstep(0.022, 0.101, 1.0 - n.z);
}

// One layer at the point: top-down (near and macro tiles by distance); a triplanar layer on a
// slope turns to the projections along X and Y (world-anchored: cell-local x, y at whole tiles a
// cell; the world height for z), weighted by the normal's x and y to the 8th power.
TerrainSample sample_terrain_layer(TerrainCell c, TerrainLayer l, uint layer, MaterialInputs i, float far, Lookup look) {
    float3 n = i.normal;
    float side = l.triplanar ? find_side_share(n) : 0.0;
    // The side projections weighted by the normal's x and y to the 8th power: a face reads
    // its own projection, the seam between the two is narrow.
    float2 a = abs(n.xy);
    float2 p4 = a * a * a * a;
    float2 p8 = p4 * p4;
    float3 tw = float3(p8 / max(p8.x + p8.y, 1e-12), 0.0);
    float top = 1.0 - side;
    TerrainSample s = make_empty_terrain_sample();
    if (top > 0.01) {
        // A triplanar layer keeps its tile at every distance (rock strata read as strata).
        float macro = l.triplanar ? 0.0 : far;
        if (macro < 1.0) {
            s = add_terrain_sample(s, scale_terrain_sample(sample_terrain_planar(l, c, layer, i, l.tiles, 24, look), top * (1.0 - macro)));
        }
        if (macro > 0.0) {
            s = add_terrain_sample(s, scale_terrain_sample(sample_terrain_planar(l, c, layer, i, find_macro_tiles(l), 6, look), top * macro));
        }
    }
    if (side > 0.0) {
        float k = l.tiles / c.cell_size;
        float z = i.position.z + vf.world.z;
        float zx = i.position_ddx.z;
        float zy = i.position_ddy.z;
        float sx = n.x >= 0.0 ? 1.0 : -1.0;
        float sy = n.y >= 0.0 ? 1.0 : -1.0;
        float3 up = float3(0.0, 0.0, 1.0);
        if (side * tw.x > 0.01) {
            // Along X: u = +-y (seen from the side the normal faces), v down = -z.
            TerrainSample x = sample_terrain_tap(l, float2(sx * i.uv.y, -z) * k, float2(sx * i.uv_ddx.y, -zx) * k, float2(sx * i.uv_ddy.y, -zy) * k,
                float3(0.0, sx, 0.0), up, n, look);
            s = add_terrain_sample(s, scale_terrain_sample(x, side * tw.x));
        }
        if (side * tw.y > 0.01) {
            // Along Y: u = -+x, v down = -z.
            TerrainSample y = sample_terrain_tap(l, float2(-sy * i.uv.x, -z) * k, float2(-sy * i.uv_ddx.x, -zx) * k, float2(-sy * i.uv_ddy.x, -zy) * k,
                float3(-sy, 0.0, 0.0), up, n, look);
            s = add_terrain_sample(s, scale_terrain_sample(y, side * tw.y));
        }
    }
    float total = top > 0.01 ? top : 0.0;
    total += side * tw.x > 0.01 ? side * tw.x : 0.0;
    total += side * tw.y > 0.01 ? side * tw.y : 0.0;
    s = scale_terrain_sample(s, 1.0 / max(total, 1e-4));
    s.normal = normalize(s.normal);
    // Far away the texture's own low frequencies (a tile's patches) would line up into a grid:
    // its colour fades halfway to the layer's mean, the macro variation carries the ground.
    float d = length(i.position);
    s.color = lerp(s.color, l.mean, 0.35 * smoothstep(15.0, TERRAIN_FAR, d) + 0.25 * smoothstep(TERRAIN_FAR, TERRAIN_FADE, d));
    return s;
}

// Brightness and a dry / lush hue over tens of meters (32 m and 10.7 m octaves), and a finer
// brightness octave (5.3 m) that breaks the rows a tile's repeats make at a grazing angle.
float3 find_terrain_variation(TerrainCell c, float2 local, float planar) {
    float v1 = find_world_noise(c, local, 4, 0x11);
    float v2 = find_world_noise(c, local, 12, 0x12);
    float v3 = find_world_noise(c, local, 24, 0x13);
    float bright = 1.0 + 0.22 * (v1 - 0.5) + 0.14 * (v2 - 0.5) + 0.12 * (v3 - 0.5);
    float dry = smoothstep(0.25, 0.75, v1 * 0.6 + v2 * 0.4);
    float3 hue = lerp(float3(0.92, 1.0, 0.92), float3(1.1, 1.03, 0.82), dry);
    return bright * lerp(float3(1.0, 1.0, 1.0), hue, planar);
}

// The terrain model: every layer with weight, height-blended (see the header).
Surface evaluate_terrain(GpuMaterial m, MaterialInputs i, Lookup look) {
    TerrainCell c = read_terrain_cell(m);
    Surface s;
    s.emissive = float3(0.0, 0.0, 0.0);
    s.opacity = 1.0;
    s.metallic = 0.0;
    s.model = MODEL_TERRAIN;
    s.param = 0.0;
    TerrainWeights tw = find_terrain_weights(c, i.uv, !look.coarse);
    apply_slope_rule(c, tw, i.normal, i.uv);
    if (look.coarse) {
        // A ray hit: each layer's mean colour by its weight, no textures (RT hit shading's
        // reduced detail; PLAN, Render pipeline).
        float3 albedo = float3(0.0, 0.0, 0.0);
        float rough = 0.0;
        float sum = 0.0;
        float planar = 0.0;
        [unroll]
        for (uint k = 0; k < TERRAIN_SLOTS; k++) {
            if (k < tw.n) {
                TerrainLayer l = read_terrain_layer(c, tw.id[k]);
                albedo += l.mean * tw.w[k];
                rough += l.roughness * 0.85 * tw.w[k];
                planar += l.triplanar ? 0.0 : tw.w[k];
                sum += tw.w[k];
            }
        }
        float inv = 1.0 / max(sum, 1e-6);
        s.albedo = albedo * inv * c.factor * find_terrain_variation(c, i.uv, planar * inv);
        s.roughness = saturate(rough * inv);
        s.normal = i.normal;
        s.occlusion = 1.0;
        return s;
    }
    float far = find_terrain_far(i);
    // p, the weights' mean sharpness (unrolled: the slots stay in registers).
    float sum = 0.0;
    float p = 0.0;
    [unroll]
    for (uint k = 0; k < TERRAIN_SLOTS; k++) {
        if (k < tw.n && tw.w[k] > TERRAIN_MIN_WEIGHT) {
            sum += tw.w[k];
            p += tw.w[k] * read_terrain_layer(c, tw.id[k]).sharpness;
        }
    }
    p /= max(sum, 1e-6);
    // Each layer sampled once, blended online: b = 2^(lb - top), lb = log2 of w^p (h + 0.05)^(p - 1)
    // and top the largest so far (the sums rescaled when it grows), so nothing underflows and no
    // per-layer array is kept (a rolled loop indexing one spills it to local memory; unrolled, the
    // layer sampler's four copies cost more registers than the loop).
    float top = -1e30;
    float3 albedo = float3(0.0, 0.0, 0.0);
    float4 orm = float4(0.0, 0.0, 0.0, 0.0);
    float3 normal = float3(0.0, 0.0, 0.0);
    float total = 0.0;
    float planar = 0.0;
    float rough = 0.0;
    [loop]
    for (uint k = 0; k < tw.n; k++) {
        uint id = tw.id[0];
        float w = tw.w[0];
        [unroll]
        for (uint j = 1; j < TERRAIN_SLOTS; j++) {
            if (j == k) {
                id = tw.id[j];
                w = tw.w[j];
            }
        }
        if (w <= TERRAIN_MIN_WEIGHT) {
            continue;
        }
        TerrainLayer l = read_terrain_layer(c, id);
        TerrainSample ls = sample_terrain_layer(c, l, id, i, far, look);
        float lb = p * log2(w / sum) + (p - 1.0) * log2(saturate(ls.orm.a) + 0.05);
        if (lb > top) {
            float scale = exp2(top - lb);
            albedo *= scale;
            orm *= scale;
            normal *= scale;
            total *= scale;
            planar *= scale;
            rough *= scale;
            top = lb;
        }
        float b = exp2(lb - top);
        albedo += ls.color * b;
        orm += ls.orm * b;
        normal += ls.normal * b;
        rough += ls.orm.g * l.roughness * b;
        planar += l.triplanar ? 0.0 : b;
        total += b;
    }
    float inv = 1.0 / max(total, 1e-6);
    s.albedo = albedo * inv * c.factor * find_terrain_variation(c, i.uv, planar * inv);
    s.normal = total > 0.0 ? normalize(normal) : i.normal;
    s.roughness = saturate(rough * inv);
    s.occlusion = saturate(orm.r * inv);
    return s;
}

// The colour texture's level of detail at the point: the heaviest layer's, at the tile its
// distance uses (the mip debug view).
float find_terrain_color_lod(GpuMaterial m, MaterialInputs i) {
    TerrainCell c = read_terrain_cell(m);
    TerrainWeights tw = find_terrain_weights(c, i.uv, true);
    apply_slope_rule(c, tw, i.normal, i.uv);
    uint best = tw.id[0];
    float most = tw.w[0];
    [unroll]
    for (uint k = 1; k < TERRAIN_SLOTS; k++) {
        if (k < tw.n && tw.w[k] > most) {
            most = tw.w[k];
            best = tw.id[k];
        }
    }
    TerrainLayer l = read_terrain_layer(c, best);
    float tiles = (!l.triplanar && find_terrain_far(i) >= 0.5) ? find_macro_tiles(l) : l.tiles;
    float k = tiles / c.cell_size;
    return find_texture_lod(l.color, i.uv_ddx * k, i.uv_ddy * k);
}

// find_terrain_variation at a far point: the same world-anchored noise, each octave faded to
// its mean (0.5) where a pixel spans more than a quarter of its wavelength (gone by a half), so
// the far ground doesn't alias; where the near ring hands over (a pixel 0.1 to 0.3 m) every
// octave is whole and near and far agree. `p`: world meters from cell (0, 0)'s corner; `foot`:
// the pixel's footprint in meters (0 for a ray hit: the noise whole, as the near model's hits).
float3 find_far_variation(float2 p, float planar, float foot) {
    TerrainCell c;
    c.cell_size = 128.0;
    c.cell = int2(floor(p / c.cell_size));
    float2 local = p - float2(c.cell) * c.cell_size;
    float3 fade = saturate(2.0 - foot * 4.0 / float3(32.0, 10.667, 5.333));
    float v1 = lerp(0.5, find_world_noise(c, local, 4, 0x11), fade.x);
    float v2 = lerp(0.5, find_world_noise(c, local, 12, 0x12), fade.y);
    float v3 = lerp(0.5, find_world_noise(c, local, 24, 0x13), fade.z);
    float bright = 1.0 + 0.22 * (v1 - 0.5) + 0.14 * (v2 - 0.5) + 0.12 * (v3 - 0.5);
    float dry = smoothstep(0.25, 0.75, v1 * 0.6 + v2 * 0.4);
    float3 hue = lerp(float3(0.92, 1.0, 0.92), float3(1.1, 1.03, 0.82), dry);
    return bright * lerp(float3(1.0, 1.0, 1.0), hue, planar);
}

// The camera's world xy from vf.world (modulo 4096 m; the world lies within +-1024 m of the origin).
float2 find_camera_world_xy() {
    float2 w = vf.world.xy;
    return w - float2(w.x >= 2048.0 ? 4096.0 : 0.0, w.y >= 2048.0 ? 4096.0 : 0.0);
}

// A far terrain tile (render::TerrainCell.far_color; PIPELINE.md, Far terrain): its derived
// colour over the tile (corner samples: texel k of n at k / (n - 1) of the extent), read clamped,
// mipmapped and anisotropic (samplers[3]) with the resolve's gradients, or at the hit's level for
// a ray; lit as terrain with the vertex normal (the mesh's own shape: no normal map that far).
// The colour is the near shading's average (the terrain tool's bake: each layer's mean texel
// times its tint, by the index map's weights and the slope rule; alpha the planar layers' share)
// times the near model's large-scale variation at the same world point, so the two agree where
// the near ring ends.
Surface evaluate_terrain_far(GpuMaterial m, MaterialInputs i, Lookup look) {
    uint w;
    uint h;
    uint levels;
    textures[NonUniformResourceIndex(m.textures.x)].GetDimensions(0, w, h, levels);
    float2 n = float2(w, h);
    float2 k = (n - 1.0) / (n * m.params.x);
    float2 uv = i.uv * k + 0.5 / n;
    float4 c;
    if (look.coarse) {
        c = textures[NonUniformResourceIndex(m.textures.x)].SampleLevel(samplers[3], uv, look.lod);
    } else {
        c = textures[NonUniformResourceIndex(m.textures.x)].SampleGrad(samplers[3], uv, i.uv_ddx * k, i.uv_ddy * k);
    }
    float foot = look.coarse ? 0.0 : max(length(i.position_ddx), length(i.position_ddy));
    Surface s;
    s.albedo = c.rgb * m.base_color.rgb * find_far_variation(i.position.xy + find_camera_world_xy(), c.a, foot);
    s.normal = i.normal;
    s.roughness = m.emissive.w;
    s.metallic = 0.0;
    s.emissive = float3(0.0, 0.0, 0.0);
    s.occlusion = 1.0;
    s.opacity = 1.0;
    s.model = MODEL_TERRAIN;
    s.param = 0.0;
    return s;
}
