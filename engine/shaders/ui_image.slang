// The UI pass's images: ui_stage::ImageInstance over the draw's image (ui/shaders/canvas_image.vert.glsl
// and canvas_image.frag.glsl, ported; ZGF.Gui.OpenGL/Assets/Shaders' canvas_image). The same maths
// and names. The image is set 1's texture: RGBA8 UNORM holding sRGB-encoded bytes, straight alpha,
// top row first, filtered as it was created (render::create_ui_image), clamped at its edges.
#include "ui_canvas.slang"

[[vk::binding(0, 1)]] Sampler2D u_texture;

struct VsIn {
    // Per-vertex
    [[vk::location(0)]] float2 a_unitPos : A_UNIT_POS;         // [0,1] x [0,1]
    // Per-instance
    [[vk::location(1)]] float4 i_rect : I_RECT;                // x, y, w, h (pixel space)
    [[vk::location(2)]] float4 i_srcUV : I_SRC_UV;             // u, v, w, h (normalized texture coords)
    [[vk::location(3)]] uint i_tint : I_TINT;                  // ARGB packed
    [[vk::location(4)]] uint i_clipIndex : I_CLIP_INDEX;
    [[vk::location(5)]] float i_rotation : I_ROTATION;         // radians, rotation about the rect's center
    [[vk::location(6)]] float4 i_cornerRadius : I_CORNER_RADIUS; // tl, tr, br, bl
};

struct VsOut {
    float4 position : SV_Position;
    [[vk::location(0)]] float2 v_pixelPos : V_PIXEL_POS;
    [[vk::location(1)]] float2 v_uv : V_UV;
    // Where the fragment is from the image's center in its own unrotated frame, and half its size.
    [[vk::location(2)]] float2 v_local : V_LOCAL;
    [[vk::location(3)]] nointerpolation float2 v_halfSize : V_HALF_SIZE;
    // The image's own texels, which a grown edge is clamped to; and whether its edges fade at all — only
    // when the quad grew, so an image on the grid, or rotated, is drawn exactly as before.
    [[vk::location(4)]] nointerpolation float4 v_srcUV : V_SRC_UV;
    [[vk::location(5)]] nointerpolation float v_fadesEdges : V_FADES_EDGES;
    [[vk::location(6)]] nointerpolation uint v_tint : V_TINT;
    [[vk::location(7)]] nointerpolation uint v_clipIndex : V_CLIP_INDEX;
    [[vk::location(8)]] nointerpolation float4 v_cornerRadius : V_CORNER_RADIUS;
};

[shader("vertex")]
VsOut vs_main(VsIn i) {
    VsOut o;
    // An unrotated image a transform left between device pixels grows a pixel on that axis, so the
    // fragment shader can fade the pixels its edge partly covers; one on the grid stays as it was.
    float2 devicePerLogical = u_canvasMetrics.zw / u_canvasMetrics.xy;
    float2 low = i.i_rect.xy * devicePerLogical;
    float2 high = (i.i_rect.xy + i.i_rect.zw) * devicePerLogical;
    float2 offGrid = max(abs(low - round(low)), abs(high - round(high)));
    bool growable = i.i_rotation == 0.0 && i.i_rect.z > 0.0 && i.i_rect.w > 0.0;
    float2 outset = growable ? step(1.0 / 256.0, offGrid) / devicePerLogical : float2(0.0, 0.0);
    float2 unit = (i.a_unitPos * (i.i_rect.zw + 2.0 * outset) - outset) / max(i.i_rect.zw, float2(1e-6, 1e-6));

    float2 center = i.i_rect.xy + i.i_rect.zw * 0.5;
    float2 local = (unit - float2(0.5, 0.5)) * i.i_rect.zw;
    float cs = cos(i.i_rotation);
    float sn = sin(i.i_rotation);
    float2 rotated = float2(cs * local.x - sn * local.y, sn * local.x + cs * local.y);
    float2 pixelPos = center + rotated;
    o.position = canvas_project(pixelPos);

    o.v_pixelPos = pixelPos;
    // Past the image's edge the texture clamps, so the grown pixels show its edge texels, faded.
    o.v_uv = float2(
        i.i_srcUV.x + unit.x * i.i_srcUV.z,
        i.i_srcUV.y + unit.y * i.i_srcUV.w
    );
    o.v_local = local;
    o.v_halfSize = i.i_rect.zw * 0.5;
    o.v_srcUV = i.i_srcUV;
    o.v_fadesEdges = outset.x > 0.0 || outset.y > 0.0 ? 1.0 : 0.0;
    o.v_tint = i.i_tint;
    o.v_clipIndex = i.i_clipIndex;
    float half = min(i.i_rect.z, i.i_rect.w) * 0.5;
    o.v_cornerRadius = min(i.i_cornerRadius, float4(half, half, half, half));
    return o;
}

[shader("fragment")]
float4 fs_main(VsOut i) : SV_Target0 {
    // The texture is read first, before any discard: a fragment that is discarded stops, and the fragments
    // beside it in its 2 by 2 block then have no derivatives to pick a mip level by, so an image with mip
    // levels drawn smaller than its texels would read the wrong level along the edge of every clip.
    //
    // An image shows its region once, so it never samples past the region's rim: the coordinate is held to
    // the centres of the region's outermost texels. That is what CLAMP_TO_EDGE does for a whole texture, done
    // here so it holds for a region of an atlas (whose neighbours the linear filter would otherwise reach
    // into) and for a texture made to repeat (whose opposite side it would reach), whenever the image is
    // drawn larger than its texels. A region under a texel wide is held to its middle.
    float2 uvEnd = i.v_srcUV.xy + i.v_srcUV.zw;
    uint texWidth;
    uint texHeight;
    u_texture.GetDimensions(texWidth, texHeight);
    float2 rim = 0.5 / float2(float(texWidth), float(texHeight));
    float2 uvLow = min(i.v_srcUV.xy, uvEnd) + rim;
    float2 uvHigh = max(i.v_srcUV.xy, uvEnd) - rim;
    float2 uv = clamp(i.v_uv, min(uvLow, uvHigh), max(uvLow, uvHigh));
    float4 sample0 = u_texture.Sample(uv);

    float clipCover = clipCoverage(i.v_pixelPos, i.v_clipIndex);
    float4 clip = u_clipRects[i.v_clipIndex];
    if (i.v_pixelPos.x < clip.x || i.v_pixelPos.x >= clip.z ||
        i.v_pixelPos.y < clip.y || i.v_pixelPos.y >= clip.w) {
        discard;
    }
    if (clipCover <= 0.0) discard;

    // An edge between device pixels fades the pixels it partly covers, by how much it covers them.
    float coverage = 1.0;
    if (i.v_fadesEdges > 0.0) {
        float2 devicePerLogical = u_canvasMetrics.zw / u_canvasMetrics.xy;
        float2 inside = (i.v_halfSize - abs(i.v_local)) * devicePerLogical;
        coverage = clamp(inside.x + 0.5, 0.0, 1.0) * clamp(inside.y + 0.5, 0.0, 1.0);
        if (coverage <= 0.0) discard;
    }

    // Rounded corners cut the image to their shape, smoothing its edge there over a device pixel. The
    // canvas's y runs up, so a positive local y is the image's upper half.
    float radius = i.v_local.y > 0.0
        ? (i.v_local.x > 0.0 ? i.v_cornerRadius.y : i.v_cornerRadius.x)
        : (i.v_local.x > 0.0 ? i.v_cornerRadius.z : i.v_cornerRadius.w);
    if (radius > 0.0) {
        float2 devicePerLogical = u_canvasMetrics.zw / u_canvasMetrics.xy;
        float2 q = abs(i.v_local) - (i.v_halfSize - float2(radius, radius));
        float distance = length(max(q, float2(0.0, 0.0))) + min(max(q.x, q.y), 0.0) - radius;
        coverage *= clamp(0.5 - distance * devicePerLogical.x, 0.0, 1.0);
        if (coverage <= 0.0) discard;
    }

    float4 tint = unpackARGB(i.v_tint);
    float4 f_Color = sample0 * tint * float4(1.0, 1.0, 1.0, coverage);
    f_Color.a *= clipCover;
    return f_Color;
}
