// Opaque mesh instances, forward shaded into the HDR target. Vertex layout: rvk's
// render::Vertex (position f32x3, normal f32x3, colour RGBA8 sRGB), 28 bytes.
#include "common.slang"

struct VsIn {
    [[vk::location(0)]] float3 pos : POSITION;
    [[vk::location(1)]] float3 normal : NORMAL;
    [[vk::location(2)]] float4 color : COLOR;
};

struct VsOut {
    float4 clip : SV_Position;
    [[vk::location(0)]] float3 rel : TEXCOORD0;      // render-space position (camera at origin)
    [[vk::location(1)]] float3 normal : TEXCOORD1;
    [[vk::location(2)]] float4 color : TEXCOORD2;    // linear albedo times tint, a = emissive
};

[shader("vertex")]
VsOut vs_main(VsIn v) {
    Instance inst = instances[pc.instance];
    float3 scale = inst.scale_cell.xyz;
    float3 p = instance_position(inst, v.pos);
    // The inverse-transpose of rotate * scale applied to a normal: rotate(n / scale).
    float3 n = normalize(rotate_by(inst.rot, v.normal / scale));
    VsOut o;
    o.clip = project(p);
    o.rel = p;
    o.normal = n;
    o.color = float4(srgb_to_linear(v.color.rgb) * inst.tint.rgb, inst.pos_emissive.w);
    return o;
}

[shader("fragment")]
float4 fs_main(VsOut i) : SV_Target0 {
    float3 n = normalize(i.normal);
    float dist = length(i.rel);
    float3 view = -i.rel / max(dist, 0.0001);
    float3 albedo = i.color.rgb;
    // Emissive: albedo (vertex colour times tint) times emissive, added before the tonemap.
    float3 c = shade(albedo, i.rel, n, view) + albedo * i.color.a;
    float fog = fog_coverage(i.rel);
    c = lerp(c, fog_tint(-view), fog);
    return float4(c, 1.0);
}
