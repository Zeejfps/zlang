// What every pass of the forward renderer shares: the frame's uniform block, the instance and
// cell tables, and the lighting, fog and sky functions. Layouts match engine/render_vk/frame.ctx
// (rvk::Globals, rvk::GpuInstance): float4s only, so std140 and std430 agree with a plain C struct.

static const uint MAX_LIGHTS = 8;

struct Light {
    float4 pos_radius;      // xyz in render space (camera at the origin), w radius in meters
    float4 color;           // rgb linear, already times the light's intensity
};

struct Globals {
    float4 cam_right;       // xyz camera right, w projection x scale (1 / (tan(fov/2) * aspect))
    float4 cam_up;          // xyz camera up, w projection y scale (1 / tan(fov/2))
    float4 cam_fwd;         // xyz camera forward, w near plane
    float4 cam_params;      // x far plane, y camera height (world z), z time, w interior 0..1
    float4 sun_dir;         // xyz toward the sun (unit), w intensity with the interior factor applied
    float4 sun_color;       // rgb linear
    float4 sky_zenith;      // rgb, w sky ambient scale (1 - interior)
    float4 sky_horizon;     // rgb, w exposure
    float4 sky_ground;      // rgb, the ground's bounce for the hemisphere ambient
    float4 fog_color;       // rgb, w density per meter at the base height (interior applied)
    float4 fog_params;      // x height falloff per meter, y base height (world z)
    float4 ambient;         // rgb interior ambient (interior applied), w point light count
    float4 screen;          // x width, y height, z 1/width, w 1/height
    Light lights[MAX_LIGHTS];
    // Cascade c's light-space transform is rows 3c, 3c+1, 3c+2 applied to (p, 1): x and y -1..1
    // across the cascade, z the depth 0 (toward the sun) .. 1.
    float4 shadow_rows[6];
    float4 shadow_params;   // x 1 when shadows are on, y/z cascade 0/1 texel size in meters, w fade start (m)
    float4 shadow_depth;    // x/y cascade 0/1 depth units per meter, z shadow distance (m), w 1 / atlas width
    float4 sun_screen;      // xy the sun disc's centre in pixels, z its radius in pixels, w 1 if in front
    float4 output;          // the output's size (post, HUD): x width, y height, z 1/width, w 1/height;
                            // `screen` is the scene's, smaller when the visibility path upscales
};

// One mesh instance. Position = cells[cell] + local: the CPU writes each cell's offset from the
// camera (computed in f64), the instance keeps its cell-local position (PLAN.md, Positions).
struct Instance {
    float4 rot;             // quaternion x, y, z, w
    float4 pos_emissive;    // xyz cell-local position, w emissive strength
    float4 scale_cell;      // xyz scale, w the index of its cell in `cells`
    float4 tint;            // rgb linear tint, a alpha
};

struct Push {
    uint instance;
    uint cascade;           // the shadow pass's cascade
    uint pad1;
    uint pad2;
};

[[vk::binding(0, 0)]] ConstantBuffer<Globals> g;
[[vk::binding(1, 0)]] StructuredBuffer<Instance> instances;
[[vk::binding(2, 0)]] StructuredBuffer<float4> cells;
[[vk::binding(3, 0)]] Texture2D<float4> hdr_image;
[[vk::binding(4, 0)]] Texture2D<float> shadow_map;            // the cascades side by side
[[vk::binding(5, 0)]] SamplerComparisonState shadow_sampler;  // LESS_OR_EQUAL, linear: 2x2 PCF per tap
[[vk::binding(6, 0)]] Texture2D<float> font_image;            // the HUD font atlas, coverage in r

static const uint SHADOW_CASCADES = 2;
static const float SHADOW_CASCADE_TEXELS = 2048.0;

[[vk::push_constant]] ConstantBuffer<Push> pc;

float3 rotate_by(float4 q, float3 v) {
    float3 t = 2.0 * cross(q.xyz, v);
    return v + q.w * t + cross(q.xyz, t);
}

// Render space to Vulkan clip space: reversed depth (1 at near, 0 at far), y down.
float4 project(float3 p) {
    float x = dot(p, g.cam_right.xyz);
    float y = dot(p, g.cam_up.xyz);
    float d = dot(p, g.cam_fwd.xyz);
    float n = g.cam_fwd.w;
    float f = g.cam_params.x;
    return float4(x * g.cam_right.w, -y * g.cam_up.w, n * (f - d) / (f - n), d);
}

float srgb_to_linear1(float c) {
    return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4);
}

float3 srgb_to_linear(float3 c) {
    return float3(srgb_to_linear1(c.x), srgb_to_linear1(c.y), srgb_to_linear1(c.z));
}

float linear_to_srgb1(float c) {
    return c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1.0 / 2.4) - 0.055;
}

float3 linear_to_srgb(float3 c) {
    return float3(linear_to_srgb1(c.x), linear_to_srgb1(c.y), linear_to_srgb1(c.z));
}

// Exponential height fog along the ray from the camera over `rel` (render space): the density
// falls off with height, integrated in closed form along the ray. Returns 0..1 coverage.
float fog_coverage(float3 rel) {
    float density = g.fog_color.w;
    if (density <= 0.0) {
        return 0.0;
    }
    float dist = length(rel);
    float falloff = g.fog_params.x;
    float cam_h = g.cam_params.y - g.fog_params.y;
    float k = falloff * rel.z;
    float along = abs(k) > 0.0001 ? (1.0 - exp(-k)) / k : 1.0;
    float optical = density * exp(-falloff * cam_h) * along * dist;
    return 1.0 - exp(-optical);
}

// The fog's colour seen along `dir`: brighter toward the sun.
float3 fog_tint(float3 dir) {
    float s = saturate(dot(dir, g.sun_dir.xyz));
    return g.fog_color.rgb + g.sun_color.rgb * (g.sun_dir.w * 0.06 * pow(s, 8.0));
}

// The sky along `dir` (unit, render space = world orientation): a zenith-to-horizon gradient, a
// darker ground below the horizon, the sun's disc and glow, then the fog toward the horizon.
float3 sky_radiance(float3 dir) {
    float h = dir.z;
    float above = saturate(h);
    float3 sky = lerp(g.sky_horizon.rgb, g.sky_zenith.rgb, pow(above, 0.5));
    float3 below = lerp(g.sky_horizon.rgb, g.sky_ground.rgb, saturate(-h * 6.0));
    float3 c = h >= 0.0 ? sky : below;
    float cos_sun = dot(dir, g.sun_dir.xyz);
    float glow = pow(saturate(cos_sun), 64.0) * 0.25 + pow(saturate(cos_sun), 6.0) * 0.08;
    c += g.sun_color.rgb * g.sun_dir.w * glow * (h > -0.02 ? 1.0 : 0.0);
    float far_dist = g.cam_params.x;
    float fog = fog_coverage(dir * far_dist);
    c = lerp(c, fog_tint(dir), fog);
    float interior = g.cam_params.w;
    return lerp(c, g.ambient.rgb, interior);
}

float3 instance_position(Instance inst, float3 v) {
    uint cell = (uint)inst.scale_cell.w;
    return rotate_by(inst.rot, v * inst.scale_cell.xyz) + inst.pos_emissive.xyz + cells[cell].xyz;
}

float3 shadow_space(uint c, float3 p) {
    float4 q = float4(p, 1.0);
    return float3(dot(g.shadow_rows[c * 3], q), dot(g.shadow_rows[c * 3 + 1], q), dot(g.shadow_rows[c * 3 + 2], q));
}

// How much of the sun reaches `p` (render space, unit normal `n`): 1 lit, 0 shadowed. The
// receiver is pushed along its normal by about a texel (more at grazing angles) against acne;
// the tightest cascade that holds the point is used; 9 bilinear compare taps; the far end of the
// shadow distance fades to lit.
float sun_visibility(float3 p, float3 n) {
    if (g.shadow_params.x < 0.5) {
        return 1.0;
    }
    float dist = length(p);
    if (dist > g.shadow_depth.z) {
        return 1.0;
    }
    float ndl = saturate(dot(n, g.sun_dir.xyz));
    float grazing = 1.0 + 2.0 * (1.0 - ndl);
    for (uint c = 0; c < SHADOW_CASCADES; c++) {
        float texel = c == 0 ? g.shadow_params.y : g.shadow_params.z;
        float3 ls = shadow_space(c, p + n * (texel * 1.5 * grazing));
        float margin = 1.0 - 4.0 / SHADOW_CASCADE_TEXELS;
        if (abs(ls.x) < margin && abs(ls.y) < margin && ls.z < 1.0) {
            float per_meter = c == 0 ? g.shadow_depth.x : g.shadow_depth.y;
            float ref = ls.z - per_meter * texel * 0.5;
            float2 uv = float2((ls.x * 0.5 + 0.5 + (float)c) * 0.5, ls.y * 0.5 + 0.5);
            float2 step = float2(g.shadow_depth.w, g.shadow_depth.w * 2.0);
            float sum = 0.0;
            for (int y = -1; y <= 1; y++) {
                for (int x = -1; x <= 1; x++) {
                    sum += shadow_map.SampleCmpLevelZero(shadow_sampler, uv + float2(x, y) * step, ref);
                }
            }
            float lit = sum / 9.0;
            float fade = saturate((dist - g.shadow_params.w) / max(g.shadow_depth.z - g.shadow_params.w, 0.001));
            return lerp(lit, 1.0, fade);
        }
    }
    return 1.0;
}

// The light reaching a surface at `p` with normal `n`, seen from the camera along `view` (from
// the surface toward the camera): sun (wrapped Lambert + Blinn-Phong), hemisphere sky ambient,
// interior ambient and up to MAX_LIGHTS point lights.
float3 shade(float3 albedo, float3 p, float3 n, float3 view) {
    float3 l = g.sun_dir.xyz;
    float ndl = dot(n, l);
    float diffuse = saturate((ndl + 0.1) / 1.1);
    float3 hv = normalize(l + view);
    float spec = pow(saturate(dot(n, hv)), 64.0) * 0.02 * (ndl > 0.0 ? 1.0 : 0.0);
    float3 sun = g.sun_color.rgb * g.sun_dir.w;
    float vis = sun_visibility(p, n);
    float3 c = (albedo * sun * diffuse + sun * spec) * vis;

    // Hemisphere ambient: the sky's average (zenith and horizon) above, the ground's below.
    float up = n.z * 0.5 + 0.5;
    float3 sky_avg = 0.5 * (g.sky_zenith.rgb + g.sky_horizon.rgb);
    float3 hemi = lerp(g.sky_ground.rgb, sky_avg, up) * g.sky_zenith.w;
    c += albedo * (hemi + g.ambient.rgb);

    uint count = (uint)g.ambient.w;
    for (uint i = 0; i < count; i++) {
        float3 to = g.lights[i].pos_radius.xyz - p;
        float d2 = dot(to, to);
        float r = g.lights[i].pos_radius.w;
        float d = sqrt(d2);
        float3 ld = to / max(d, 0.0001);
        float window = saturate(1.0 - pow(d / r, 4.0));
        float atten = window * window / (d2 + 1.0);
        float lam = saturate(dot(n, ld));
        float3 lh = normalize(ld + view);
        float ls = pow(saturate(dot(n, lh)), 32.0) * 0.2;
        c += g.lights[i].color.rgb * atten * (albedo * lam + ls * lam);
    }
    return c;
}
