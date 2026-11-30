// The UI pass's glyphs: ui_stage::GlyphInstance over the glyph atlas (ui/shaders/canvas_glyph.vert.glsl
// and canvas_glyph.frag.glsl, ported; ZGF.Gui.OpenGL/Assets/Shaders' canvas_glyph). The same maths
// and names. The atlas is set 1's texture: R8, coverage in r, bottom row first.
//
// The instance's fields are read by location, not by the struct's size: GlyphInstance may grow
// trailing fields (an SDF glyph's) that this shader does not read; the pass's stride is
// @size_of(ui_stage::GlyphInstance) (render_vk/ui.ctx).
#include "ui_canvas.slang"

[[vk::binding(0, 1)]] Sampler2D u_atlas;

struct VsIn {
    // Per-vertex
    [[vk::location(0)]] float2 a_unitPos : A_UNIT_POS;     // [0,1] x [0,1]
    // Per-instance
    [[vk::location(1)]] float4 i_rect : I_RECT;            // x, y, w, h (pixel space)
    [[vk::location(2)]] float4 i_atlasUV : I_ATLAS_UV;     // u, v, w, h (normalized atlas coords)
    [[vk::location(3)]] uint i_color : I_COLOR;            // ARGB packed
    [[vk::location(4)]] uint i_clipIndex : I_CLIP_INDEX;
    [[vk::location(5)]] float i_rotation : I_ROTATION;     // radians, rotation about the glyph rect's center
};

struct VsOut {
    float4 position : SV_Position;
    [[vk::location(0)]] float2 v_pixelPos : V_PIXEL_POS;
    [[vk::location(1)]] float2 v_atlasUV : V_ATLAS_UV;
    [[vk::location(2)]] nointerpolation uint v_color : V_COLOR;
    [[vk::location(3)]] nointerpolation uint v_clipIndex : V_CLIP_INDEX;
};

[shader("vertex")]
VsOut vs_main(VsIn i) {
    VsOut o;
    float2 center = i.i_rect.xy + i.i_rect.zw * 0.5;
    float2 local = (i.a_unitPos - float2(0.5, 0.5)) * i.i_rect.zw;
    float cs = cos(i.i_rotation);
    float sn = sin(i.i_rotation);
    float2 rotated = float2(cs * local.x - sn * local.y, sn * local.x + cs * local.y);
    float2 pixelPos = center + rotated;
    o.position = canvas_project(pixelPos);

    o.v_pixelPos = pixelPos;
    // Atlas is uploaded with Y already flipped, so the texture's V-axis matches the
    // pixel-space Y-up axis. Bottom of dest rect (unit y=0) samples bottom of glyph in atlas.
    o.v_atlasUV = float2(
        i.i_atlasUV.x + i.a_unitPos.x * i.i_atlasUV.z,
        i.i_atlasUV.y + i.a_unitPos.y * i.i_atlasUV.w
    );
    o.v_color = i.i_color;
    o.v_clipIndex = i.i_clipIndex;
    return o;
}

[shader("fragment")]
float4 fs_main(VsOut i) : SV_Target0 {
    float clipCover = clipCoverage(i.v_pixelPos, i.v_clipIndex);
    float4 clip = u_clipRects[i.v_clipIndex];
    if (i.v_pixelPos.x < clip.x || i.v_pixelPos.x >= clip.z ||
        i.v_pixelPos.y < clip.y || i.v_pixelPos.y >= clip.w) {
        discard;
    }
    if (clipCover <= 0.0) discard;

    float alpha = u_atlas.Sample(i.v_atlasUV).r;
    if (alpha <= 0.0) discard;

    float4 color = unpackARGB(i.v_color);
    float4 f_Color = float4(color.rgb, color.a * alpha);
    f_Color.a *= clipCover;
    return f_Color;
}
