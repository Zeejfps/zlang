// What every pass shares: the frame's uniform block, the instance and cell tables, the
// projection, sRGB conversions and the height fog's coverage. The visibility passes' set
// (vis/scene.slang) and the post and HUD passes' set (render_vk/pipelines.ctx) both bind them
// here. Layouts match engine/render_vk/frame.ctx (rvk::Globals, rvk::GpuInstance): float4s only,
// so std140 and std430 agree with a plain C struct.

struct Globals {
    float4 cam_right;       // xyz camera right, w projection x scale (1 / (tan(fov/2) * aspect))
    float4 cam_up;          // xyz camera up, w projection y scale (1 / tan(fov/2))
    float4 cam_fwd;         // xyz camera forward, w near plane
    float4 cam_params;      // x far plane, y camera height (world z), z exposure (Frame.exposure x eye adaptation)
    float4 sun_dir;         // xyz toward the sun (unit), w intensity
    float4 sun_color;       // rgb linear
    float4 fog_color;       // rgb, w density per meter at the base height
    float4 fog_params;      // x height falloff per meter, y base height (world z)
    float4 screen;          // the size the scene is drawn at: x width, y height, z 1/width, w 1/height
    float4 output;          // the output's size (post, HUD): x width, y height, z 1/width, w 1/height;
                            // `screen` is the scene's, smaller if an upscaler drew it smaller
};

// One mesh instance. Position = cells[cell] + local: the CPU writes each cell's offset from the
// camera (computed in f64), the instance keeps its cell-local position (PLAN.md, Positions).
struct Instance {
    float4 rot;             // quaternion x, y, z, w
    float4 pos_emissive;    // xyz cell-local position, w emissive strength
    float4 scale_cell;      // xyz scale, w the index of its cell in `cells`
    float4 tint;            // rgb linear tint, a alpha
};

[[vk::binding(0, 0)]] ConstantBuffer<Globals> g;
[[vk::binding(1, 0)]] StructuredBuffer<Instance> instances;
[[vk::binding(2, 0)]] StructuredBuffer<float4> cells;
[[vk::binding(3, 0)]] Texture2D<float4> hdr_image;
[[vk::binding(6, 0)]] Texture2D<float> font_image;            // the HUD font atlas, coverage in r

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

float3 instance_position(Instance inst, float3 v) {
    uint cell = (uint)inst.scale_cell.w;
    return rotate_by(inst.rot, v * inst.scale_cell.xyz) + inst.pos_emissive.xyz + cells[cell].xyz;
}
