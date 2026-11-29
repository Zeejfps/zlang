// The sky behind everything: a fullscreen triangle drawn first in the scene pass, with no depth.
#include "common.slang"

struct VsOut {
    float4 clip : SV_Position;
    [[vk::location(0)]] float2 ndc : TEXCOORD0;
};

[shader("vertex")]
VsOut vs_main(uint id : SV_VertexID) {
    float2 p = float2((id == 1) ? 3.0 : -1.0, (id == 2) ? 3.0 : -1.0);
    VsOut o;
    o.clip = float4(p, 0.0, 1.0);
    o.ndc = p;
    return o;
}

[shader("fragment")]
float4 fs_main(VsOut i) : SV_Target0 {
    // Inverse of `project`: ndc.x = x * sx / d, ndc.y = -y * sy / d.
    float3 dir = g.cam_fwd.xyz
        + g.cam_right.xyz * (i.ndc.x / g.cam_right.w)
        - g.cam_up.xyz * (i.ndc.y / g.cam_up.w);
    return float4(sky_radiance(normalize(dir)), 1.0);
}
