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

[shader("fragment")]
float4 fs_main(VsOut i) : SV_Target0 {
    int2 px = int2(i.clip.xy);
    float3 c = hdr_image.Load(int3(px, 0)).rgb * g.sky_horizon.w;
    float3 s = linear_to_srgb(aces(c));
    // Interleaved gradient noise, half an 8-bit step: hides banding in the sky.
    float noise = frac(52.9829189 * frac(dot(float2(px), float2(0.06711056, 0.00583715))));
    s += (noise - 0.5) / 255.0;
    return float4(s, 1.0);
}
