#version 410

// Per-vertex
layout(location = 0) in vec2 a_unitPos;     // [0,1] x [0,1]

// Per-instance
layout(location = 1) in vec4 i_rect;        // x, y, w, h (pixel space)
layout(location = 2) in vec4 i_atlasUV;     // u, v, w, h (normalized atlas coords)
layout(location = 3) in uint i_color;       // ARGB packed
layout(location = 4) in uint i_clipIndex;
layout(location = 5) in float i_rotation;   // radians, rotation about the glyph rect's center
// ---- distance field (ui): all 0 for a coverage glyph
layout(location = 6) in vec3 i_field;       // the field's reach, the outline's width, the glow's radius (pixels)
layout(location = 7) in vec2 i_glowOffset;  // the glow's offset (canvas pixels, y up)
layout(location = 8) in uint i_outlineColor; // ARGB packed
layout(location = 9) in uint i_glowColor;   // ARGB packed
// ---- end distance field

// The projection, then the logical canvas size followed by the actual, rounded framebuffer size.
// One std140 block, the same in every canvas shader: Vulkan's GLSL has no plain uniforms.
layout(std140) uniform Canvas {
    mat4 u_projection;
    vec4 u_canvasMetrics;
};

layout(location = 0) out vec2 v_pixelPos;
layout(location = 1) out vec2 v_atlasUV;
layout(location = 2) flat out uint v_color;
layout(location = 3) flat out uint v_clipIndex;
// ---- distance field (ui)
layout(location = 4) flat out vec3 v_field;
layout(location = 5) flat out vec4 v_region;     // the glyph's atlas rectangle, u0, v0, u1, v1
layout(location = 6) flat out vec2 v_glowShift;  // the glow's offset in atlas UV
layout(location = 7) flat out uint v_outlineColor;
layout(location = 8) flat out uint v_glowColor;
// ---- end distance field

void main() {
    vec2 center = i_rect.xy + i_rect.zw * 0.5;
    vec2 local = (a_unitPos - vec2(0.5)) * i_rect.zw;
    float cs = cos(i_rotation);
    float sn = sin(i_rotation);
    vec2 rotated = vec2(cs * local.x - sn * local.y, sn * local.x + cs * local.y);
    vec2 pixelPos = center + rotated;
    gl_Position = u_projection * vec4(pixelPos, 0.0, 1.0);

    v_pixelPos = pixelPos;
    // Atlas is uploaded with Y already flipped, so the texture's V-axis matches the
    // pixel-space Y-up axis. Bottom of dest rect (unit y=0) samples bottom of glyph in atlas.
    v_atlasUV = vec2(
        i_atlasUV.x + a_unitPos.x * i_atlasUV.z,
        i_atlasUV.y + a_unitPos.y * i_atlasUV.w
    );
    v_color = i_color;
    v_clipIndex = i_clipIndex;

    // ---- distance field (ui): the glow's offset turned into the glyph's own frame (it falls the
    // same way on the screen however the glyph is turned), then into atlas UV.
    v_field = i_field;
    v_region = vec4(i_atlasUV.xy, i_atlasUV.xy + i_atlasUV.zw);
    vec2 offset = vec2(cs * i_glowOffset.x + sn * i_glowOffset.y, -sn * i_glowOffset.x + cs * i_glowOffset.y);
    v_glowShift = i_field.x > 0.0 ? offset * i_atlasUV.zw / max(i_rect.zw, vec2(1e-6)) : vec2(0.0);
    v_outlineColor = i_outlineColor;
    v_glowColor = i_glowColor;
    // ---- end distance field
}
