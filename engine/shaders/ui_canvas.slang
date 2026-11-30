// What the UI pass's four shader pairs share (ui_rect, ui_glyph, ui_image, ui_shape): the canvas
// and clip blocks, the packed colour, the rounded clip's coverage. Ported from ZGF's canvas shaders
// as ui/shaders/canvas_*.glsl keep them (ZGF.Gui.OpenGL/Assets/Shaders; ui/PLAN.md section 2.6,
// The shaders): the same maths, the same names. The UI pass's descriptor sets (render_vk/ui.ctx):
//   set 0, binding 0   Canvas      the projection and the canvas's size (per frame in flight)
//   set 0, binding 1   ClipRects   the clip table (per frame in flight)
//   set 1, binding 0   the draw's texture: the glyph atlas (R8) or a program's image (RGBA8)
//
// The canvas is ZGF's: y up, origin bottom left, one unit a device pixel. The pass draws with a
// negative viewport height, so the projection maps it as OpenGL's does; only gl_FragCoord differs:
// Vulkan counts its y from the framebuffer's top (ui_rect.slang flips it).

// The projection, then the logical canvas size followed by the actual, rounded framebuffer size.
// The projection's four columns as GLSL's std140 mat4 holds them: u_projection * v is
// u_projection[0] * v.x + ... + u_projection[3] * v.w (canvas_project).
[[vk::binding(0, 0)]] cbuffer Canvas {
    float4 u_projection[4];
    float4 u_canvasMetrics;
};

[[vk::binding(1, 0)]] cbuffer ClipRects {
    float4 u_clipRects[256];  // (left, bottom, right, top)
    float4 u_clipRounds[256]; // the rounded rect the clip is also cut to, (left, bottom, right, top)
    float4 u_clipRadii[256];  // that rect's corner radius in x; 0 when the clip is not rounded
};

// GLSL's u_projection * vec4(p, 0.0, 1.0).
float4 canvas_project(float2 p) {
    return u_projection[0] * p.x + u_projection[1] * p.y + u_projection[2] * 0.0 + u_projection[3] * 1.0;
}

float4 unpackARGB(uint c) {
    float a = float((c >> 24) & 0xFFu) / 255.0;
    float r = float((c >> 16) & 0xFFu) / 255.0;
    float g = float((c >>  8) & 0xFFu) / 255.0;
    float b = float( c        & 0xFFu) / 255.0;
    return float4(r, g, b, a);
}

// How much of the pixel at p the clip's rounded rect covers: 1 inside it, 0 outside, and between over
// the device pixel its edge crosses. Always 1 for a clip that is not rounded.
float clipCoverage(float2 p, uint index) {
    float pixel = max(fwidth(p.x), 1e-4);
    float r = u_clipRadii[index].x;
    if (r <= 0.0) return 1.0;
    float4 rounded = u_clipRounds[index];
    float2 halfSize = (rounded.zw - rounded.xy) * 0.5;
    float2 q = abs(p - (rounded.xy + rounded.zw) * 0.5) - (halfSize - float2(r, r));
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    return clamp(0.5 - d / pixel, 0.0, 1.0);
}
