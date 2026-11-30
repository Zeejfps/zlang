// The one material library (PIPELINE.md, Frame; PLAN.md, Render pipeline): a material record
// (render::Material, render_vk/vis/material.ctx's GpuMaterial) and a surface point's inputs ->
// the Surface the lighting reads. Called by the material resolve (resolve.slang), the ID pass's
// alpha test (draw.slang), and later the forward+ transparents and RT hit shading. No other
// shader reads a material or samples a material texture.
//   evaluate_material         every texture with explicit gradients (SampleGrad): the visibility
//                             buffer has no quads for hardware derivatives
//   evaluate_material_coarse  every texture at a fixed mip (SampleLevel): RT hit shading's
//                             reduced detail
//   evaluate_opacity, is_alpha_tested_out   the alpha test (mask materials)
//   is_alpha_tested_out_coarse              the same at a fixed mip: ray hits (rt.slang)
//   find_color_lod            the mip level the gradients select for the colour texture (the mip
//                             debug view)
// Normal maps: tangent space, +Y up (toward v = 0); no stored tangents: the frame comes from the
// position and UV derivatives (a cotangent frame), so mirrored UVs work. Triplanar: each axis's
// projection of the world position (camera-relative position + VisFrame.world), x uv_scale,
// blended by the normal's components to the 4th power; gradients from the position's.
// Terrain (MODEL_TERRAIN): terrain.slang, its layers blended by the cell's index map.
#pragma once
#include "scene.slang"

static const uint MODEL_DEFAULT = 0;
static const uint MODEL_FOLIAGE = 1;
static const uint MODEL_SKIN = 2;
static const uint MODEL_TERRAIN = 3;
static const uint MODEL_UNLIT = 4;

static const uint ALPHA_OPAQUE = 0;
static const uint ALPHA_MASK = 1;
static const uint ALPHA_BLEND = 2;

static const uint MATERIAL_DOUBLE_SIDED = 1 << 10;
static const uint MATERIAL_TRIPLANAR = 1 << 11;
static const uint MATERIAL_ALBEDO_EMITS = 1 << 12;
static const uint MATERIAL_TERRAIN_CELL = 1 << 13;   // a terrain cell's row (terrain.slang)
static const uint MATERIAL_TERRAIN_FAR = 1 << 14;    // a far terrain tile's row (terrain.slang's evaluate_terrain_far)

static const float MAX_ANISOTROPY = 8.0;      // samplers[0]'s (render_vk/vis/scene.ctx)

uint material_model(GpuMaterial m) { return m.textures.w & 0xFF; }
uint material_alpha(GpuMaterial m) { return (m.textures.w >> 8) & 3; }
bool is_double_sided(GpuMaterial m) { return (m.textures.w & MATERIAL_DOUBLE_SIDED) != 0; }
// A terrain cell's row: its layers blended by its index map. A terrain-model material without one
// is a plain material lit as terrain.
bool is_terrain_cell(GpuMaterial m) { return (m.textures.w & MATERIAL_TERRAIN_CELL) != 0; }
bool is_terrain_far(GpuMaterial m) { return (m.textures.w & MATERIAL_TERRAIN_FAR) != 0; }

// One surface point, as the caller found it.
struct MaterialInputs {
    float3 position;        // render space
    float3 position_ddx;    // its change one pixel right
    float3 position_ddy;    // one pixel down
    float3 geometric_normal;// unit, toward the viewer's side
    float3 normal;          // the interpolated vertex normal, unit, on the same side
    float2 uv;              // the mesh's (before uv_scale)
    float2 uv_ddx;
    float2 uv_ddy;
    float4 vertex_color;    // rgb linear, a
    float3 tint;            // Instance.tint
    float emissive_scale;   // Instance.emissive
    uint material;
};

// What the lighting reads.
struct Surface {
    float3 albedo;          // linear
    float3 normal;          // shading normal, unit
    float roughness;
    float metallic;
    float3 emissive;        // linear light
    float occlusion;        // ambient occlusion 0..1
    float opacity;
    uint model;             // MODEL_*
    float param;            // the model's per-pixel parameter (foliage: translucency; skin: wrap)
};

// How textures are read: with gradients, or at a fixed level (coarse).
struct Lookup {
    bool coarse;
    float lod;
    float distance;         // the point's from the camera (m): terrain.slang's cost cut-offs
};

float4 sample_texture(uint tex, float2 uv, float2 dx, float2 dy, Lookup look) {
    if (look.coarse) {
        return textures[NonUniformResourceIndex(tex)].SampleLevel(samplers[0], uv, look.lod);
    }
    return textures[NonUniformResourceIndex(tex)].SampleGrad(samplers[0], uv, dx, dy);
}

// A triplanar projection: for each world axis, its uv, gradients, tangent (u) and up (-v)
// directions, and its weight.
struct Triplanar {
    float2 uv[3];
    float2 dx[3];
    float2 dy[3];
    float3 tangent[3];
    float3 up[3];
    float3 weight;
};

Triplanar project_triplanar(MaterialInputs i, float2 scale) {
    float3 w = i.position + vf.world.xyz;
    float3 dpx = i.position_ddx;
    float3 dpy = i.position_ddy;
    float3 n = i.normal;
    float3 s = float3(n.x >= 0.0 ? 1.0 : -1.0, n.y >= 0.0 ? 1.0 : -1.0, n.z >= 0.0 ? 1.0 : -1.0);
    Triplanar t;
    // Along X: u = +Y (seen from +X), v down = -Z.
    t.uv[0] = float2(s.x * w.y, -w.z) * scale;
    t.dx[0] = float2(s.x * dpx.y, -dpx.z) * scale;
    t.dy[0] = float2(s.x * dpy.y, -dpy.z) * scale;
    t.tangent[0] = float3(0.0, s.x, 0.0);
    t.up[0] = float3(0.0, 0.0, 1.0);
    // Along Y: u = -X (seen from +Y), v down = -Z.
    t.uv[1] = float2(-s.y * w.x, -w.z) * scale;
    t.dx[1] = float2(-s.y * dpx.x, -dpx.z) * scale;
    t.dy[1] = float2(-s.y * dpy.x, -dpy.z) * scale;
    t.tangent[1] = float3(-s.y, 0.0, 0.0);
    t.up[1] = float3(0.0, 0.0, 1.0);
    // Along Z: u = +X (seen from +Z), v down = -Y.
    t.uv[2] = float2(s.z * w.x, -w.y) * scale;
    t.dx[2] = float2(s.z * dpx.x, -dpx.y) * scale;
    t.dy[2] = float2(s.z * dpy.x, -dpy.y) * scale;
    t.tangent[2] = float3(s.z, 0.0, 0.0);
    t.up[2] = float3(0.0, 1.0, 0.0);
    float3 a = abs(n);
    float3 k = a * a * a * a;
    t.weight = k / max(k.x + k.y + k.z, 1e-6);
    return t;
}

// A texture through the material's projection: its UVs, or the triplanar blend.
float4 sample_material_texture(uint tex, MaterialInputs i, float2 scale, bool triplanar, Lookup look) {
    if (!triplanar) {
        return sample_texture(tex, i.uv * scale, i.uv_ddx * scale, i.uv_ddy * scale, look);
    }
    Triplanar t = project_triplanar(i, scale);
    float4 c = float4(0.0, 0.0, 0.0, 0.0);
    for (uint k = 0; k < 3; k++) {
        if (t.weight[k] > 0.0) {
            c += sample_texture(tex, t.uv[k], t.dx[k], t.dy[k], look) * t.weight[k];
        }
    }
    return c;
}

// A normal texture's tangent-space normal (x and y from r and g, z rebuilt: BC5 has two
// channels).
float3 unpack_normal(float4 texel) {
    float2 xy = texel.xy * 2.0 - 1.0;
    return float3(xy, sqrt(saturate(1.0 - dot(xy, xy))));
}

// The tangent-space normal `tn` on the surface with normal `n`, its frame from the position and
// UV derivatives (no stored tangents; Schueler's cotangent frame). +Y up is toward v = 0.
float3 perturb_normal(float3 n, float3 dpx, float3 dpy, float2 duvx, float2 duvy, float3 tn) {
    float3 dp2perp = cross(dpy, n);
    float3 dp1perp = cross(n, dpx);
    float3 t = dp2perp * duvx.x + dp1perp * duvy.x;
    float3 b = dp2perp * duvx.y + dp1perp * duvy.y;
    float len2 = max(dot(t, t), dot(b, b));
    if (len2 <= 1e-30) {
        return n;
    }
    float inv = rsqrt(len2);
    return normalize(t * (inv * tn.x) - b * (inv * tn.y) + n * tn.z);
}

// The shading normal with the material's normal texture.
float3 find_shading_normal(uint tex, MaterialInputs i, float2 scale, bool triplanar, Lookup look) {
    if (!triplanar) {
        float3 tn = unpack_normal(sample_texture(tex, i.uv * scale, i.uv_ddx * scale, i.uv_ddy * scale, look));
        return perturb_normal(i.normal, i.position_ddx, i.position_ddy, i.uv_ddx * scale, i.uv_ddy * scale, tn);
    }
    Triplanar t = project_triplanar(i, scale);
    float3 sum = float3(0.0, 0.0, 0.0);
    for (uint k = 0; k < 3; k++) {
        if (t.weight[k] > 0.0) {
            float3 tn = unpack_normal(sample_texture(tex, t.uv[k], t.dx[k], t.dy[k], look));
            // The projection's frame, the surface's own normal for z (curved surfaces keep it).
            sum += normalize(t.tangent[k] * tn.x + t.up[k] * tn.y + i.normal * tn.z) * t.weight[k];
        }
    }
    return normalize(sum);
}

// The base colour (rgb linear, a opacity): factor x texture x vertex colour x tint.
float4 find_base_color(GpuMaterial m, MaterialInputs i, Lookup look) {
    float4 c = m.base_color * float4(i.vertex_color.rgb * i.tint, i.vertex_color.a);
    if (m.textures.x != NO_TEXTURE) {
        c *= sample_material_texture(m.textures.x, i, m.misc.zw, (m.textures.w & MATERIAL_TRIPLANAR) != 0, look);
    }
    return c;
}

#include "terrain.slang"

Surface evaluate_material_with(MaterialInputs i, Lookup look) {
    GpuMaterial m = materials[i.material];
    if (is_terrain_cell(m)) {
        return evaluate_terrain(m, i, look);
    }
    if (is_terrain_far(m)) {
        return evaluate_terrain_far(m, i, look);
    }
    bool triplanar = (m.textures.w & MATERIAL_TRIPLANAR) != 0;
    float2 scale = m.misc.zw;
    float4 base = find_base_color(m, i, look);
    Surface s;
    s.albedo = base.rgb;
    s.opacity = base.a;
    s.roughness = m.emissive.w;
    s.metallic = m.misc.x;
    s.occlusion = 1.0;
    if (m.textures.z != NO_TEXTURE) {
        float4 orm = sample_material_texture(m.textures.z, i, scale, triplanar, look);
        s.occlusion = orm.r;
        s.roughness *= orm.g;
        s.metallic *= orm.b;
    }
    s.normal = i.normal;
    if (m.textures.y != NO_TEXTURE) {
        s.normal = find_shading_normal(m.textures.y, i, scale, triplanar, look);
    }
    s.emissive = m.emissive.rgb * i.emissive_scale;
    if ((m.textures.w & MATERIAL_ALBEDO_EMITS) != 0) {
        s.emissive += s.albedo * i.emissive_scale;
    }
    s.model = material_model(m);
    s.param = 0.0;
    if (s.model == MODEL_FOLIAGE) {
        s.param = saturate(m.params.y);
    } else if (s.model == MODEL_SKIN) {
        s.param = m.params.x > 0.0 ? saturate(m.params.x) : 0.5;
    }
    return s;
}

// Every texture with the inputs' explicit gradients.
Surface evaluate_material(MaterialInputs i) {
    Lookup look = { false, 0.0, length(i.position) };
    return evaluate_material_with(i, look);
}

// Every texture at mip `lod`: RT hit shading's reduced detail (no gradients at a ray hit).
Surface evaluate_material_coarse(MaterialInputs i, float lod) {
    Lookup look = { true, lod, length(i.position) };
    return evaluate_material_with(i, look);
}

// The opacity the alpha test compares: base colour alpha x the colour texture's x the vertex's.
float evaluate_opacity(MaterialInputs i) {
    Lookup look = { false, 0.0, length(i.position) };
    return find_base_color(materials[i.material], i, look).a;
}

// Whether a mask material's point is cut away (opacity below its cutoff). Never for others.
bool is_alpha_tested_out(MaterialInputs i) {
    GpuMaterial m = materials[i.material];
    if (material_alpha(m) != ALPHA_MASK) {
        return false;
    }
    return evaluate_opacity(i) < m.misc.y;
}

// The alpha test with every texture at mip `lod` (a ray hit has no gradients).
bool is_alpha_tested_out_coarse(MaterialInputs i, float lod) {
    GpuMaterial m = materials[i.material];
    if (material_alpha(m) != ALPHA_MASK) {
        return false;
    }
    Lookup look = { true, lod, length(i.position) };
    return find_base_color(m, i, look).a < m.misc.y;
}

// The level of detail Vulkan's anisotropic filtering selects for texture `tex` at uv gradients
// dx, dy (texels: x the size): log2(rho_max / min(rho_max / rho_min, MAX_ANISOTROPY)), clamped to
// the texture's levels.
float find_texture_lod(uint tex, float2 dx, float2 dy) {
    uint w;
    uint h;
    uint levels;
    textures[NonUniformResourceIndex(tex)].GetDimensions(0, w, h, levels);
    float2 size = float2(w, h);
    float rx = length(dx * size);
    float ry = length(dy * size);
    float rmax = max(rx, ry);
    float rmin = max(min(rx, ry), 1e-12);
    float lod = log2(max(rmax / min(rmax / rmin, MAX_ANISOTROPY), 1e-12));
    return clamp(lod, 0.0, float(levels - 1));
}

// The colour texture's level of detail at the point (its UVs' projection; the strongest axis
// of a triplanar one); -1 without a colour texture.
float find_color_lod(MaterialInputs i) {
    GpuMaterial m = materials[i.material];
    if (is_terrain_cell(m)) {
        return find_terrain_color_lod(m, i);
    }
    if (is_terrain_far(m)) {
        float2 k = 1.0 / m.params.x;
        return find_texture_lod(m.textures.x, i.uv_ddx * k, i.uv_ddy * k);
    }
    if (m.textures.x == NO_TEXTURE) {
        return -1.0;
    }
    float2 scale = m.misc.zw;
    if ((m.textures.w & MATERIAL_TRIPLANAR) == 0) {
        return find_texture_lod(m.textures.x, i.uv_ddx * scale, i.uv_ddy * scale);
    }
    Triplanar t = project_triplanar(i, scale);
    uint k = t.weight.x >= t.weight.y && t.weight.x >= t.weight.z ? 0 : (t.weight.y >= t.weight.z ? 1 : 2);
    return find_texture_lod(m.textures.x, t.dx[k], t.dy[k]);
}
