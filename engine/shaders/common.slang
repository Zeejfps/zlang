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
    float4 sun_color;       // rgb linear, w cosine of the sun disc's angular radius
    float4 sky_zenith;      // rgb, w sky ambient scale (1 - interior)
    float4 sky_horizon;     // rgb, w exposure
    float4 sky_ground;      // rgb, the ground's bounce for the hemisphere ambient
    float4 fog_color;       // rgb, w density per meter at the base height (interior applied)
    float4 fog_params;      // x height falloff per meter, y base height (world z)
    float4 ambient;         // rgb interior ambient (interior applied), w point light count
    float4 screen;          // x width, y height, z 1/width, w 1/height
    Light lights[MAX_LIGHTS];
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
    uint pad0;
    uint pad1;
    uint pad2;
};

[[vk::binding(0, 0)]] ConstantBuffer<Globals> g;
[[vk::binding(1, 0)]] StructuredBuffer<Instance> instances;
[[vk::binding(2, 0)]] StructuredBuffer<float4> cells;
[[vk::binding(3, 0)]] Texture2D<float4> hdr_image;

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
    float edge = g.sun_color.w;
    float disc = smoothstep(edge, edge + (1.0 - edge) * 0.25, cos_sun);
    float glow = pow(saturate(cos_sun), 64.0) * 0.25 + pow(saturate(cos_sun), 6.0) * 0.08;
    c += g.sun_color.rgb * g.sun_dir.w * (disc * 40.0 + glow) * (h > -0.02 ? 1.0 : 0.0);
    float far_dist = g.cam_params.x;
    float fog = fog_coverage(dir * far_dist);
    c = lerp(c, fog_tint(dir), fog);
    float interior = g.cam_params.w;
    return lerp(c, g.ambient.rgb, interior);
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
    float3 c = albedo * sun * diffuse + sun * spec;

    float up = n.z * 0.5 + 0.5;
    float3 hemi = lerp(g.sky_ground.rgb, g.sky_zenith.rgb, up) * g.sky_zenith.w;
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
