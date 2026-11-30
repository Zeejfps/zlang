// The UI pass's glyphs: ui_stage::GlyphInstance over the glyph atlas (ui/shaders/canvas_glyph.vert.glsl
// and canvas_glyph.frag.glsl, ported; ZGF.Gui.OpenGL/Assets/Shaders' canvas_glyph). The same maths
// and names. The atlas is set 1's texture: R8, coverage or a distance field in r, bottom row first.
//
// A glyph is coverage (its field 0: the atlas texel is its alpha) or a distance field (field > 0:
// fill, outline and glow in one pass; ui/PLAN.md section 2.7, "Distance fields"). The parts marked
// `distance field (ui)` are the GLSL's parts of that name.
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
    // ---- distance field (ui): all 0 for a coverage glyph
    [[vk::location(6)]] float3 i_field : I_FIELD;          // the field's reach, the outline's width, the glow's radius (pixels)
    [[vk::location(7)]] float2 i_glowOffset : I_GLOW_OFFSET; // the glow's offset (canvas pixels, y up)
    [[vk::location(8)]] uint i_outlineColor : I_OUTLINE_COLOR; // ARGB packed
    [[vk::location(9)]] uint i_glowColor : I_GLOW_COLOR;   // ARGB packed
    // ---- end distance field
};

struct VsOut {
    float4 position : SV_Position;
    [[vk::location(0)]] float2 v_pixelPos : V_PIXEL_POS;
    [[vk::location(1)]] float2 v_atlasUV : V_ATLAS_UV;
    [[vk::location(2)]] nointerpolation uint v_color : V_COLOR;
    [[vk::location(3)]] nointerpolation uint v_clipIndex : V_CLIP_INDEX;
    // ---- distance field (ui)
    [[vk::location(4)]] nointerpolation float3 v_field : V_FIELD;       // reach, outline width, glow radius (pixels); reach 0: coverage
    [[vk::location(5)]] nointerpolation float4 v_region : V_REGION;     // the glyph's atlas rectangle, u0, v0, u1, v1
    [[vk::location(6)]] nointerpolation float2 v_glowShift : V_GLOW_SHIFT; // the glow's offset in atlas UV
    [[vk::location(7)]] nointerpolation uint v_outlineColor : V_OUTLINE_COLOR;
    [[vk::location(8)]] nointerpolation uint v_glowColor : V_GLOW_COLOR;
    // ---- end distance field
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

    // ---- distance field (ui): the glow's offset turned into the glyph's own frame (it falls the
    // same way on the screen however the glyph is turned), then into atlas UV.
    o.v_field = i.i_field;
    o.v_region = float4(i.i_atlasUV.xy, i.i_atlasUV.xy + i.i_atlasUV.zw);
    float2 offset = float2(cs * i.i_glowOffset.x + sn * i.i_glowOffset.y, -sn * i.i_glowOffset.x + cs * i.i_glowOffset.y);
    o.v_glowShift = i.i_field.x > 0.0 ? offset * i.i_atlasUV.zw / max(i.i_rect.zw, float2(1e-6, 1e-6)) : float2(0.0, 0.0);
    o.v_outlineColor = i.i_outlineColor;
    o.v_glowColor = i.i_glowColor;
    // ---- end distance field
    return o;
}

// ---- distance field (ui): a glyph whose texels are a signed distance field (v_field.x > 0)
// The distance in pixels at an atlas UV, positive inside the glyph: a texel of 128 is the outline,
// 255 and 0 are v_field.x pixels in and out.
float fieldDistance(float2 uv, float reach) {
    return (u_atlas.Sample(uv).r * (255.0 / 128.0) - 1.0) * reach;
}

// The glyph's fill over its outline over its glow, premultiplied, in one pass. The edge is a
// pixel wide on the screen whatever the glyph's scale or turn: its width is the screen-space
// derivative of the distance.
float4 shadeField(VsOut i) {
    float d = fieldDistance(i.v_atlasUV, i.v_field.x);
    float edge = max(length(float2(ddx(d), ddy(d))), 1e-3);
    float fill = clamp(d / edge + 0.5, 0.0, 1.0);
    float inked = clamp((d + i.v_field.y) / edge + 0.5, 0.0, 1.0);    // fill and outline together
    float4 fillColor = unpackARGB(i.v_color);
    float4 lineColor = unpackARGB(i.v_outlineColor);
    float4 result = float4(fillColor.rgb * fillColor.a, fillColor.a) * fill;
    result += float4(lineColor.rgb * lineColor.a, lineColor.a) * inked * (1.0 - result.a);
    float4 glowColor = unpackARGB(i.v_glowColor);
    if (glowColor.a > 0.0) {
        // Sampled where the glow comes from, held inside the glyph's own texels (half a texel in).
        uint atlasWidth;
        uint atlasHeight;
        u_atlas.GetDimensions(atlasWidth, atlasHeight);         // GLSL's textureSize(u_atlas, 0)
        float2 inset = 0.5 / float2(float(atlasWidth), float(atlasHeight));
        float2 uv = clamp(i.v_atlasUV - i.v_glowShift, i.v_region.xy + inset, i.v_region.zw - inset);
        float beyond = -(fieldDistance(uv, i.v_field.x) + i.v_field.y);    // pixels outside the outlined glyph
        float glow = 1.0 - smoothstep(-0.5 * edge, i.v_field.z + 0.5 * edge, beyond);
        result += float4(glowColor.rgb * glowColor.a, glowColor.a) * glow * (1.0 - result.a);
    }
    return result;
}
// ---- end distance field

[shader("fragment")]
float4 fs_main(VsOut i) : SV_Target0 {
    float clipCover = clipCoverage(i.v_pixelPos, i.v_clipIndex);
    // ---- distance field (ui): shaded before any discard, so its derivatives are defined
    float4 field = float4(0.0, 0.0, 0.0, 0.0);
    if (i.v_field.x > 0.0) field = shadeField(i);
    // ---- end distance field
    float4 clip = u_clipRects[i.v_clipIndex];
    if (i.v_pixelPos.x < clip.x || i.v_pixelPos.x >= clip.z ||
        i.v_pixelPos.y < clip.y || i.v_pixelPos.y >= clip.w) {
        discard;
    }
    if (clipCover <= 0.0) discard;

    // ---- distance field (ui): straight alpha out, blended as the coverage glyph is
    if (i.v_field.x > 0.0) {
        if (field.a <= 0.0) discard;
        return float4(field.rgb / field.a, field.a * clipCover);
    }
    // ---- end distance field

    float alpha = u_atlas.Sample(i.v_atlasUV).r;
    if (alpha <= 0.0) discard;

    float4 color = unpackARGB(i.v_color);
    float4 f_Color = float4(color.rgb, color.a * alpha);
    f_Color.a *= clipCover;
    return f_Color;
}
