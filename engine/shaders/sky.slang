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
    float3 c = sky_radiance(normalize(dir));
    // The sun's disc, round on screen: a circle of fixed pixel radius around its projection
    // (an angular disc projects to an ellipse away from the centre of a wide view).
    if (g.sun_screen.w > 0.5) {
        float d = length(i.clip.xy - g.sun_screen.xy);
        float r = g.sun_screen.z;
        float disc = 1.0 - smoothstep(r - 1.0, r + 1.0, d);
        float fog = fog_coverage(normalize(dir) * g.cam_params.x);
        c += g.sun_color.rgb * g.sun_dir.w * disc * 40.0 * (1.0 - g.cam_params.w) * (1.0 - 0.7 * fog);
    }
    return float4(c, 1.0);
}
