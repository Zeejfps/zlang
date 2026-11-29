// HDR scene to the LDR output: exposure, ACES fit (Narkowicz 2015), sRGB encode, a little dither.
// The output image is UNORM, so the bytes read back or blitted to a UNORM swapchain are sRGB.
#include "common.slang"

struct VsOut {
    float4 clip : SV_Position;
};

[shader("vertex")]
VsOut vs_main(uint id : SV_VertexID) {
    float2 p = float2((id == 1) ? 3.0 : -1.0, (id == 2) ? 3.0 : -1.0);
    VsOut o;
    o.clip = float4(p, 0.0, 1.0);
    return o;
}

float3 aces(float3 x) {
    return saturate((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14));
}

// A small, cheap bloom: what is brighter than 1 (an emissive orb, the sun's disc), clamped, taken
// from five rings of 8 taps around the pixel and added back, so bright things read as glowing.
float3 glow(int2 px) {
    int2 size = int2(g.screen.xy);
    float3 sum = float3(0.0, 0.0, 0.0);
    float radii[5] = { 2.0, 5.0, 9.0, 14.0, 21.0 };
    float weights[5] = { 0.020, 0.016, 0.012, 0.008, 0.005 };
    for (int ring = 0; ring < 5; ring++) {
        for (int k = 0; k < 8; k++) {
            float a = (float)k * 0.785398 + (float)ring * 0.39;
            int2 q = clamp(px + int2(float2(cos(a), sin(a)) * radii[ring]), int2(0, 0), size - 1);
            float3 c = hdr_image.Load(int3(q, 0)).rgb;
            sum += min(max(c - 1.0, 0.0), 4.0) * weights[ring];
        }
    }
    return sum;
}

[shader("fragment")]
float4 fs_main(VsOut i) : SV_Target0 {
    int2 px = int2(i.clip.xy);
    float exposure = g.sky_horizon.w;
    float3 c = hdr_image.Load(int3(px, 0)).rgb * exposure;
    c += glow(px) * exposure;
    float3 s = linear_to_srgb(aces(c));
    // Interleaved gradient noise, half an 8-bit step: hides banding in the sky.
    float noise = frac(52.9829189 * frac(dot(float2(px), float2(0.06711056, 0.00583715))));
    s += (noise - 0.5) / 255.0;
    return float4(s, 1.0);
}
