// The UI pass's rectangles: ui_stage::RectInstance (ui/shaders/canvas_rect.vert.glsl and
// canvas_rect.frag.glsl, ported; ZGF.Gui.OpenGL/Assets/Shaders' canvas_rect). The same maths and
// names; the one change is gl_FragCoord's y, which Vulkan counts from the framebuffer's top
// (the GLSL's `#ifdef VULKAN` branch).
#include "ui_canvas.slang"

struct VsIn {
    // Per-vertex
    [[vk::location(0)]] float2 a_unitPos : A_UNIT_POS;         // [0,1] x [0,1]
    // Per-instance
    [[vk::location(1)]] float4 i_rect : I_RECT;                // x, y, w, h (pixel space)
    [[vk::location(2)]] float4 i_borderRadius : I_BORDER_RADIUS; // tl, tr, br, bl
    [[vk::location(3)]] float4 i_borderSize : I_BORDER_SIZE;   // top, right, bottom, left
    [[vk::location(4)]] uint i_bgColor : I_BG_COLOR;           // ARGB packed
    [[vk::location(5)]] uint i_borderColorTop : I_BORDER_COLOR_TOP;
    [[vk::location(6)]] uint i_borderColorRight : I_BORDER_COLOR_RIGHT;
    [[vk::location(7)]] uint i_borderColorBottom : I_BORDER_COLOR_BOTTOM;
    [[vk::location(8)]] uint i_borderColorLeft : I_BORDER_COLOR_LEFT;
    [[vk::location(9)]] uint i_clipIndex : I_CLIP_INDEX;
};

struct VsOut {
    float4 position : SV_Position;
    [[vk::location(0)]] nointerpolation float2 v_rectOrigin : V_RECT_ORIGIN;
    [[vk::location(1)]] nointerpolation float4 v_rectSize : V_RECT_SIZE;   // (w, h, w, h) for convenience
    [[vk::location(2)]] nointerpolation float4 v_borderRadius : V_BORDER_RADIUS;
    [[vk::location(3)]] nointerpolation float4 v_borderSize : V_BORDER_SIZE;
    [[vk::location(4)]] nointerpolation uint v_bgColor : V_BG_COLOR;
    [[vk::location(5)]] nointerpolation uint v_borderColorTop : V_BORDER_COLOR_TOP;
    [[vk::location(6)]] nointerpolation uint v_borderColorRight : V_BORDER_COLOR_RIGHT;
    [[vk::location(7)]] nointerpolation uint v_borderColorBottom : V_BORDER_COLOR_BOTTOM;
    [[vk::location(8)]] nointerpolation uint v_borderColorLeft : V_BORDER_COLOR_LEFT;
    [[vk::location(9)]] nointerpolation uint v_clipIndex : V_CLIP_INDEX;
    // Whether the rect grew to fade an edge between device pixels; a rect on the grid is drawn exactly as before.
    [[vk::location(10)]] nointerpolation float v_fadesEdges : V_FADES_EDGES;
};

[shader("vertex")]
VsOut vs_main(VsIn i) {
    VsOut o;
    // A rect moved or scaled by a transform can have an edge between device pixels. The quad grows a
    // pixel on that axis so the pixels the edge partly covers are drawn, and the fragment shader fades
    // them by how much. An edge on the grid needs neither and the quad stays as it was.
    float2 devicePerLogical = u_canvasMetrics.zw / u_canvasMetrics.xy;
    float2 low = i.i_rect.xy * devicePerLogical;
    float2 high = (i.i_rect.xy + i.i_rect.zw) * devicePerLogical;
    float2 offGrid = max(abs(low - round(low)), abs(high - round(high)));
    // A rect with no area stays without one rather than growing into a faint line.
    bool hasArea = i.i_rect.z > 0.0 && i.i_rect.w > 0.0;
    float2 outset = hasArea ? step(1.0 / 256.0, offGrid) / devicePerLogical : float2(0.0, 0.0);
    o.v_fadesEdges = outset.x > 0.0 || outset.y > 0.0 ? 1.0 : 0.0;
    float2 pixelPos = i.i_rect.xy - outset + i.a_unitPos * (i.i_rect.zw + 2.0 * outset);
    o.position = canvas_project(pixelPos);

    o.v_rectOrigin = i.i_rect.xy;
    o.v_rectSize = float4(i.i_rect.zw, i.i_rect.zw);
    o.v_borderRadius = i.i_borderRadius;
    o.v_borderSize = i.i_borderSize;
    o.v_bgColor = i.i_bgColor;
    o.v_borderColorTop = i.i_borderColorTop;
    o.v_borderColorRight = i.i_borderColorRight;
    o.v_borderColorBottom = i.i_borderColorBottom;
    o.v_borderColorLeft = i.i_borderColorLeft;
    o.v_clipIndex = i.i_clipIndex;
    return o;
}

[shader("fragment")]
float4 fs_main(VsOut i) : SV_Target0 {
    // Interpolated local coordinates can fall on opposite sides of an exact border
    // boundary along the same pixel row. Reconstruct from the fragment's pixel center
    // and flat instance data so straight borders have uniform thickness at any DPI.
    // Vulkan counts gl_FragCoord.y from the framebuffer's top; the canvas counts from its bottom.
    float2 fragCoord = float2(i.position.x, u_canvasMetrics.w - i.position.y);
    float2 v_pixelPos = fragCoord * (u_canvasMetrics.xy / u_canvasMetrics.zw);
    float2 v_localPos = v_pixelPos - i.v_rectOrigin;
    // --- Clip test ---
    float clipCover = clipCoverage(v_pixelPos, i.v_clipIndex);
    float4 clip = u_clipRects[i.v_clipIndex];
    // Discarded only once clipCoverage's derivative is taken: fwidth reads the 2x2 quad's neighbours,
    // which must all still run the same code for it to be defined.
    bool clippedOut = v_pixelPos.x < clip.x || v_pixelPos.x >= clip.z ||
                      v_pixelPos.y < clip.y || v_pixelPos.y >= clip.w || clipCover <= 0.0;

    float rectW = i.v_rectSize.x;
    float rectH = i.v_rectSize.y;
    float halfW = rectW * 0.5;
    float halfH = rectH * 0.5;

    float2 mirror = abs(v_localPos - float2(halfW, halfH)); // 0 at center, halfX at edges

    // Pick the radius for this quadrant.
    // borderRadius = (tl, tr, br, bl). v_localPos.y > halfH means upper, .x > halfW means right.
    bool right = v_localPos.x > halfW;
    bool top   = v_localPos.y > halfH;
    float radius =
        top  ? (right ? i.v_borderRadius.y : i.v_borderRadius.x)   // tr : tl
             : (right ? i.v_borderRadius.z : i.v_borderRadius.w);  // br : bl

    // Border thickness for the active quadrant (used for rounded-corner pivot test).
    float borderW = right ? i.v_borderSize.y : i.v_borderSize.w;
    float borderH = top   ? i.v_borderSize.x : i.v_borderSize.z;

    float2 pivot = float2(halfW - radius, halfH - radius);
    bool inCornerZone = (mirror.x > pivot.x) && (mirror.y > pivot.y);

    // A rounded corner's two edges ramp over one device pixel, each by how far its value moves across one,
    // worked out from the geometry rather than taken with fwidth: the compiler is free to compute a value
    // only inside the branch that uses it, so a 2x2 quad straddling where the corner starts read undefined
    // neighbours there, which left a 1-device-pixel seam down the corner at 1x, where corners start mid-quad.
    float2 logicalPerDevice = u_canvasMetrics.xy / u_canvasMetrics.zw;
    float2 fromPivot = mirror - pivot;
    float d = length(fromPivot);
    float aa = max(dot(abs(fromPivot), logicalPerDevice) / max(d, 1e-6), 1e-6);

    // The inner (fill vs border) ellipse e == 1 and how far e moves across a device pixel.
    float innerW = max(radius - borderW, 1e-6);
    float innerH = max(radius - borderH, 1e-6);
    float ix = (mirror.x - pivot.x) / innerW;
    float iy = (mirror.y - pivot.y) / innerH;
    float e = ix * ix + iy * iy;
    float aaInner = max(dot(abs(float2(2.0 * ix / innerW, 2.0 * iy / innerH)), logicalPerDevice), 1e-6);

    if (clippedOut) discard;

    // At fractional display scales an outer edge can pass through a pixel center.
    // A zero-width side must still count as fill there, not borrow another side's color.
    bool inBottom = i.v_borderSize.z > 0.0 && v_localPos.y < i.v_borderSize.z;
    bool inTop    = i.v_borderSize.x > 0.0 && v_localPos.y >= rectH - i.v_borderSize.x;
    bool inRight  = i.v_borderSize.y > 0.0 && v_localPos.x >= rectW - i.v_borderSize.y;
    bool inLeft   = i.v_borderSize.w > 0.0 && v_localPos.x < i.v_borderSize.w;

    float coverage = 1.0;   // outer silhouette (shape vs background)
    float fillFactor;       // 1 = fill, 0 = border, ramped across the inner boundary
    if (inCornerZone && radius > 0.0) {
        // Antialiased outer edge of the rounded corner: 1 inside, 0 outside, ramped over one pixel.
        coverage = clamp((radius - d) / aa + 0.5, 0.0, 1.0);
        if (coverage <= 0.0) discard;
        if (borderW < radius && borderH < radius) {
            // Antialiased INNER boundary (fill vs border): the ellipse e == 1, ramped like the outer
            // edge. Keeps a filled corner smooth even with a transparent border — a hard test would
            // leave the fill's own corner aliased (reads as square).
            fillFactor = clamp((1.0 - e) / aaInner + 0.5, 0.0, 1.0);
        } else {
            fillFactor = 0.0; // border thicker than the radius: the whole corner is border
        }
    } else if (i.v_fadesEdges > 0.0) {
        // Straight edges a transform left between device pixels: the outer edge and the border's inner
        // edge each fade the pixels they partly cover, so the rect moves smoothly instead of a pixel at a
        // time. A side with no border lets the fill run to the outer edge.
        float2 devicePerLogical = u_canvasMetrics.zw / u_canvasMetrics.xy;
        float2 inside = (float2(halfW, halfH) - mirror) * devicePerLogical;
        coverage = clamp(inside.x + 0.5, 0.0, 1.0) * clamp(inside.y + 0.5, 0.0, 1.0);
        if (coverage <= 0.0) discard;
        const float noBorder = 1.0e6;
        float fromLeft   = i.v_borderSize.w > 0.0 ? v_localPos.x - i.v_borderSize.w : noBorder;
        float fromRight  = i.v_borderSize.y > 0.0 ? rectW - i.v_borderSize.y - v_localPos.x : noBorder;
        float fromBottom = i.v_borderSize.z > 0.0 ? v_localPos.y - i.v_borderSize.z : noBorder;
        float fromTop    = i.v_borderSize.x > 0.0 ? rectH - i.v_borderSize.x - v_localPos.y : noBorder;
        float2 intoFill = float2(min(fromLeft, fromRight), min(fromBottom, fromTop)) * devicePerLogical;
        fillFactor = clamp(intoFill.x + 0.5, 0.0, 1.0) * clamp(intoFill.y + 0.5, 0.0, 1.0);
        // A pixel whose center is just inside the fill takes the nearest side's border color for its share.
        if (!(inBottom || inTop || inRight || inLeft)) {
            float nearest = min(min(fromLeft, fromRight), min(fromBottom, fromTop));
            inBottom = nearest == fromBottom && i.v_borderSize.z > 0.0;
            inTop    = !inBottom && nearest == fromTop && i.v_borderSize.x > 0.0;
            inRight  = !inBottom && !inTop && nearest == fromRight && i.v_borderSize.y > 0.0;
            inLeft   = !inBottom && !inTop && !inRight && nearest == fromLeft && i.v_borderSize.w > 0.0;
        }
    } else {
        // Straight-edge zone on the pixel grid: axis-aligned, needs no antialiasing.
        fillFactor = (inBottom || inTop || inRight || inLeft) ? 0.0 : 1.0;
    }

    // Border side priority: bottom > top > right > left (matches software canvas).
    uint pickedColor;
    if (inBottom)      pickedColor = i.v_borderColorBottom;
    else if (inTop)    pickedColor = i.v_borderColorTop;
    else if (inRight)  pickedColor = i.v_borderColorRight;
    else if (inLeft)   pickedColor = i.v_borderColorLeft;
    else               pickedColor = top ? i.v_borderColorTop : i.v_borderColorBottom;

    // Composite fill over border in premultiplied space, then unpremultiply, so a transparent border
    // lets the fill's rounded corner fade correctly (a straight-alpha mix would darken the edge).
    // coverage applies the outer silhouette.
    float4 fillCol   = unpackARGB(i.v_bgColor);
    float4 borderCol = unpackARGB(pickedColor);
    float outA       = lerp(borderCol.a, fillCol.a, fillFactor);
    float3 outPre    = lerp(borderCol.rgb * borderCol.a, fillCol.rgb * fillCol.a, fillFactor);
    float3 outRgb    = outA > 0.0 ? outPre / outA : float3(0.0, 0.0, 0.0);
    float4 f_Color = float4(outRgb, outA * coverage);
    f_Color.a *= clipCover;
    return f_Color;
}
