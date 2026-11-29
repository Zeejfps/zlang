// HUD quads over the LDR output: rects and text glyphs, each a quad of the font atlas times a
// colour (rects use the atlas's solid cell). Positions in pixels from the top-left.
#include "common.slang"

struct VsIn {
    [[vk::location(0)]] float2 pos : POSITION;
    [[vk::location(1)]] float2 uv : TEXCOORD0;      // in atlas texels
    [[vk::location(2)]] float4 color : COLOR;       // sRGB-encoded, as the LDR target holds
};

struct VsOut {
    float4 clip : SV_Position;
    [[vk::location(0)]] float2 uv : TEXCOORD0;
    [[vk::location(1)]] float4 color : TEXCOORD1;
};

[shader("vertex")]
VsOut vs_main(VsIn v) {
    VsOut o;
    o.clip = float4(v.pos * g.screen.zw * 2.0 - 1.0, 0.0, 1.0);
    o.uv = v.uv;
    o.color = v.color;
    return o;
}

[shader("fragment")]
float4 fs_main(VsOut i) : SV_Target0 {
    float coverage = font_image.Load(int3(int2(floor(i.uv)), 0));
    return float4(i.color.rgb, i.color.a * coverage);
}
