#version 410

layout(location = 0) in vec2 v_pixelPos;
layout(location = 1) in vec2 v_atlasUV;
layout(location = 2) flat in uint v_color;
layout(location = 3) flat in uint v_clipIndex;
// ---- distance field (ui)
layout(location = 4) flat in vec3 v_field;       // reach, outline width, glow radius (pixels); reach 0: coverage
layout(location = 5) flat in vec4 v_region;      // the glyph's atlas rectangle, u0, v0, u1, v1
layout(location = 6) flat in vec2 v_glowShift;   // the glow's offset in atlas UV
layout(location = 7) flat in uint v_outlineColor;
layout(location = 8) flat in uint v_glowColor;
// ---- end distance field

layout(std140) uniform ClipRects {
    vec4 u_clipRects[256];  // (left, bottom, right, top)
    vec4 u_clipRounds[256]; // the rounded rect the clip is also cut to, (left, bottom, right, top)
    vec4 u_clipRadii[256];  // that rect's corner radius in x; 0 when the clip is not rounded
};

// The projection, then the logical canvas size followed by the actual, rounded framebuffer size.
// One std140 block, the same in every canvas shader: Vulkan's GLSL has no plain uniforms.
layout(std140) uniform Canvas {
    mat4 u_projection;
    vec4 u_canvasMetrics;
};

uniform sampler2D u_atlas;

out vec4 f_Color;

vec4 unpackARGB(uint c) {
    float a = float((c >> 24) & 0xFFu) / 255.0;
    float r = float((c >> 16) & 0xFFu) / 255.0;
    float g = float((c >>  8) & 0xFFu) / 255.0;
    float b = float( c        & 0xFFu) / 255.0;
    return vec4(r, g, b, a);
}

// How much of the pixel at p the clip's rounded rect covers: 1 inside it, 0 outside, and between over
// the device pixel its edge crosses. Always 1 for a clip that is not rounded.
float clipCoverage(vec2 p, uint index) {
    float pixel = max(fwidth(p.x), 1e-4);
    float r = u_clipRadii[index].x;
    if (r <= 0.0) return 1.0;
    vec4 rounded = u_clipRounds[index];
    vec2 halfSize = (rounded.zw - rounded.xy) * 0.5;
    vec2 q = abs(p - (rounded.xy + rounded.zw) * 0.5) - (halfSize - vec2(r));
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    return clamp(0.5 - d / pixel, 0.0, 1.0);
}

// ---- distance field (ui): a glyph whose texels are a signed distance field (v_field.x > 0)
// The distance in pixels at an atlas UV, positive inside the glyph: a texel of 128 is the outline,
// 255 and 0 are v_field.x pixels in and out.
float fieldDistance(vec2 uv) {
    return (texture(u_atlas, uv).r * (255.0 / 128.0) - 1.0) * v_field.x;
}

// The glyph's fill over its outline over its glow, premultiplied, in one pass. The edge is a
// pixel wide on the screen whatever the glyph's scale or turn: its width is the screen-space
// derivative of the distance.
vec4 shadeField() {
    float d = fieldDistance(v_atlasUV);
    float edge = max(length(vec2(dFdx(d), dFdy(d))), 1e-3);
    float fill = clamp(d / edge + 0.5, 0.0, 1.0);
    float inked = clamp((d + v_field.y) / edge + 0.5, 0.0, 1.0);    // fill and outline together
    vec4 fillColor = unpackARGB(v_color);
    vec4 lineColor = unpackARGB(v_outlineColor);
    vec4 result = vec4(fillColor.rgb * fillColor.a, fillColor.a) * fill;
    result += vec4(lineColor.rgb * lineColor.a, lineColor.a) * inked * (1.0 - result.a);
    vec4 glowColor = unpackARGB(v_glowColor);
    if (glowColor.a > 0.0) {
        // Sampled where the glow comes from, held inside the glyph's own texels (half a texel in).
        vec2 inset = 0.5 / vec2(textureSize(u_atlas, 0));
        vec2 uv = clamp(v_atlasUV - v_glowShift, v_region.xy + inset, v_region.zw - inset);
        float beyond = -(fieldDistance(uv) + v_field.y);    // pixels outside the outlined glyph
        float glow = 1.0 - smoothstep(-0.5 * edge, v_field.z + 0.5 * edge, beyond);
        result += vec4(glowColor.rgb * glowColor.a, glowColor.a) * glow * (1.0 - result.a);
    }
    return result;
}
// ---- end distance field

void main() {
    float clipCover = clipCoverage(v_pixelPos, v_clipIndex);
    // ---- distance field (ui): shaded before any discard, so its derivatives are defined
    vec4 field = vec4(0.0);
    if (v_field.x > 0.0) field = shadeField();
    // ---- end distance field
    vec4 clip = u_clipRects[v_clipIndex];
    if (v_pixelPos.x < clip.x || v_pixelPos.x >= clip.z ||
        v_pixelPos.y < clip.y || v_pixelPos.y >= clip.w) {
        discard;
    }
    if (clipCover <= 0.0) discard;

    // ---- distance field (ui): straight alpha out, blended as the coverage glyph is
    if (v_field.x > 0.0) {
        if (field.a <= 0.0) discard;
        f_Color = vec4(field.rgb / field.a, field.a * clipCover);
        return;
    }
    // ---- end distance field

    float alpha = texture(u_atlas, v_atlasUV).r;
    if (alpha <= 0.0) discard;

    vec4 color = unpackARGB(v_color);
    f_Color = vec4(color.rgb, color.a * alpha);
    f_Color.a *= clipCover;
}
