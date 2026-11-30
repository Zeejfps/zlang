// The UI pass's shapes: ui_stage::ShapeInstance (ui/shaders/canvas_shape.vert.glsl and
// canvas_shape.frag.glsl, ported; ZGF.Gui.OpenGL/Assets/Shaders' canvas_shape). The same maths and
// names: a generic anti-aliased SDF primitive, a filled circle, a ring, a line with a cap (the one
// ui_stage writes: SHAPE_LINE) and a quadratic Bezier.
#include "ui_canvas.slang"

struct VsIn {
    // Per-vertex
    [[vk::location(0)]] float2 a_unitPos : A_UNIT_POS;     // [0,1] x [0,1]
    // Per-instance
    [[vk::location(1)]] float4 i_outerRect : I_OUTER_RECT; // x, y, w, h pixel space (drawn quad)
    [[vk::location(2)]] float4 i_shapeData : I_SHAPE_DATA; // line: p0.xy/p1.xy; circle: center.xy/radius; bezier: p0.xy/control.xy
    [[vk::location(3)]] float4 i_shapeData2 : I_SHAPE_DATA2; // bezier: p2.xy in .xy; line: dash/gap in .zw
    [[vk::location(4)]] float i_halfWidth : I_HALF_WIDTH;
    [[vk::location(5)]] uint i_color : I_COLOR;            // ARGB packed
    [[vk::location(6)]] uint i_shapeType : I_SHAPE_TYPE;   // 0 filled circle, 1 ring, 2 line/capsule, 3 quad bezier
    [[vk::location(7)]] uint i_clipIndex : I_CLIP_INDEX;
    [[vk::location(8)]] uint i_color2 : I_COLOR2;          // line gradient end
    [[vk::location(9)]] uint i_flags : I_FLAGS;            // bits 0-1 cap, bit 2 dash, bit 3 gradient
};

struct VsOut {
    float4 position : SV_Position;
    [[vk::location(0)]] float2 v_pixelPos : V_PIXEL_POS;
    [[vk::location(1)]] float4 v_shapeData : V_SHAPE_DATA;
    [[vk::location(2)]] float4 v_shapeData2 : V_SHAPE_DATA2;
    [[vk::location(3)]] nointerpolation float v_halfWidth : V_HALF_WIDTH;
    [[vk::location(4)]] nointerpolation uint v_color : V_COLOR;
    [[vk::location(5)]] nointerpolation uint v_shapeType : V_SHAPE_TYPE;
    [[vk::location(6)]] nointerpolation uint v_clipIndex : V_CLIP_INDEX;
    [[vk::location(7)]] nointerpolation uint v_color2 : V_COLOR2;
    [[vk::location(8)]] nointerpolation uint v_flags : V_FLAGS;
};

[shader("vertex")]
VsOut vs_main(VsIn i) {
    VsOut o;
    float2 pixelPos = i.i_outerRect.xy + i.a_unitPos * i.i_outerRect.zw;
    o.position = canvas_project(pixelPos);

    o.v_pixelPos = pixelPos;
    o.v_shapeData = i.i_shapeData;
    o.v_shapeData2 = i.i_shapeData2;
    o.v_halfWidth = i.i_halfWidth;
    o.v_color = i.i_color;
    o.v_shapeType = i.i_shapeType;
    o.v_clipIndex = i.i_clipIndex;
    o.v_color2 = i.i_color2;
    o.v_flags = i.i_flags;
    return o;
}

float sdSegment(float2 p, float2 a, float2 b) {
    float2 pa = p - a;
    float2 ba = b - a;
    float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
    return length(pa - ba * h);
}

// Stroked line with selectable cap: 0 round (capsule), 1 butt, 2 square.
float sdLineCapped(float2 p, float2 a, float2 b, float hw, uint cap) {
    if (cap == 0u) return sdSegment(p, a, b) - hw;
    float2 ba = b - a;
    float len = max(length(ba), 1e-6);
    float2 dir = ba / len;
    float2 rel = p - (a + b) * 0.5;
    float along = abs(dot(rel, dir));
    float perp = abs(dot(rel, float2(-dir.y, dir.x)));
    float capExt = (cap == 2u) ? hw : 0.0;
    float2 q = float2(along - (len * 0.5 + capExt), perp - hw);
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
}

// Distance + closest parameter t for the quadratic Bezier A->B->C (B = control).
// Returns (distance, t). Source: Inigo Quilez (https://www.shadertoy.com/view/MlKcDD).
float2 sdBezier(float2 p, float2 A, float2 B, float2 C) {
    float2 b = A - 2.0 * B + C;
    if (dot(b, b) < 1e-4) { // control collinear -> segment
        float2 ac = C - A;
        float td = clamp(dot(p - A, ac) / max(dot(ac, ac), 1e-6), 0.0, 1.0);
        return float2(sdSegment(p, A, C), td);
    }
    float2 a = B - A;
    float2 e = A - p;
    float kk = 1.0 / dot(b, b);
    float kx = kk * dot(a, b);
    float ky = kk * (2.0 * dot(a, a) + dot(e, b)) / 3.0;
    float kz = kk * dot(e, a);
    float res;
    float bestT;
    float pp = ky - kx * kx;
    float pp3 = pp * pp * pp;
    float q = kx * (2.0 * kx * kx - 3.0 * ky) + kz;
    float h = q * q + 4.0 * pp3;
    if (h >= 0.0) {
        h = sqrt(h);
        float2 x = (float2(h, -h) - q) / 2.0;
        float2 uv = sign(x) * pow(abs(x), float2(1.0 / 3.0, 1.0 / 3.0));
        float t = clamp(uv.x + uv.y - kx, 0.0, 1.0);
        float2 dd = e + (2.0 * a + b * t) * t;
        res = dot(dd, dd);
        bestT = t;
    } else {
        float z = sqrt(-pp);
        float v = acos(q / (pp * z * 2.0)) / 3.0;
        float m = cos(v);
        float n = sin(v) * 1.732050808;
        float t0 = clamp((m + m) * z - kx, 0.0, 1.0);
        float t1 = clamp((-n - m) * z - kx, 0.0, 1.0);
        float2 d0 = e + (2.0 * a + b * t0) * t0;
        float2 d1 = e + (2.0 * a + b * t1) * t1;
        float dd0 = dot(d0, d0);
        float dd1 = dot(d1, d1);
        res = min(dd0, dd1);
        bestT = dd0 < dd1 ? t0 : t1;
    }
    return float2(sqrt(res), bestT);
}

// Arc length along the quadratic Bezier A->B->C from 0 to t (trapezoidal).
float bezierArcLength(float2 A, float2 B, float2 C, float t) {
    float2 d0 = 2.0 * (B - A);
    float2 d1 = 2.0 * (C - B);
    const int N = 16;
    float step = t / float(N);
    float prev = length(d0);
    float total = 0.0;
    for (int i = 1; i <= N; i++) {
        float u = t * float(i) / float(N);
        float cur = length(d0 * (1.0 - u) + d1 * u);
        total += (prev + cur) * 0.5 * step;
        prev = cur;
    }
    return total;
}

[shader("fragment")]
float4 fs_main(VsOut i) : SV_Target0 {
    float clipCover = clipCoverage(i.v_pixelPos, i.v_clipIndex);

    // Nothing is discarded until fwidth(d) is taken: it reads the 2x2 quad's neighbours, which must
    // all still run the same code for it to be defined. A dash's gap is discarded with the clip.
    float d;
    float bezierT = 0.0;
    bool gap = false;
    if (i.v_shapeType == 3u) {
        // quadratic bezier stroke (round caps/joins)
        float2 bz = sdBezier(i.v_pixelPos, i.v_shapeData.xy, i.v_shapeData.zw, i.v_shapeData2.xy);
        d = bz.x - i.v_halfWidth;
        bezierT = bz.y;
        if ((i.v_flags & 4u) != 0u) {
            // dashing along the curve's arc length
            float period = i.v_shapeData2.z + i.v_shapeData2.w;
            if (period > 0.0) {
                float s = bezierArcLength(i.v_shapeData.xy, i.v_shapeData.zw, i.v_shapeData2.xy, bezierT);
                if ((s - period * floor(s / period)) > i.v_shapeData2.z) gap = true;
            }
        }
    } else if (i.v_shapeType == 2u) {
        // line with selectable cap
        d = sdLineCapped(i.v_pixelPos, i.v_shapeData.xy, i.v_shapeData.zw, i.v_halfWidth, i.v_flags & 3u);
        if ((i.v_flags & 4u) != 0u) {
            // dashing: carve gaps along the arclength measured from p0
            float2 ba = i.v_shapeData.zw - i.v_shapeData.xy;
            float len = max(length(ba), 1e-6);
            float s = dot(i.v_pixelPos - i.v_shapeData.xy, ba / len);
            float period = i.v_shapeData2.z + i.v_shapeData2.w;
            if (period > 0.0 && (s - period * floor(s / period)) > i.v_shapeData2.z) gap = true;
        }
    } else if (i.v_shapeType == 1u) {
        // ring: distance to the circle outline, then stroke half-width
        d = abs(length(i.v_pixelPos - i.v_shapeData.xy) - i.v_shapeData.z) - i.v_halfWidth;
    } else {
        // filled circle
        d = length(i.v_pixelPos - i.v_shapeData.xy) - i.v_shapeData.z;
    }

    // Analytic coverage: 1px transition centered on the zero isoline.
    float aa = max(fwidth(d), 1e-6);
    float4 clip = u_clipRects[i.v_clipIndex];
    if (i.v_pixelPos.x < clip.x || i.v_pixelPos.x >= clip.z ||
        i.v_pixelPos.y < clip.y || i.v_pixelPos.y >= clip.w) {
        discard;
    }
    if (clipCover <= 0.0) discard;
    if (gap) discard;

    float coverage = clamp(0.5 - d / aa, 0.0, 1.0);
    if (coverage <= 0.0) discard;

    float4 rgba = unpackARGB(i.v_color);
    if ((i.v_flags & 8u) != 0u) {
        // gradient: mix color -> color2 along the stroke
        float g;
        if (i.v_shapeType == 3u) {
            g = bezierT;
        } else {
            float2 ba = i.v_shapeData.zw - i.v_shapeData.xy;
            g = clamp(dot(i.v_pixelPos - i.v_shapeData.xy, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
        }
        rgba = lerp(rgba, unpackARGB(i.v_color2), g);
    }
    float4 f_Color = float4(rgba.rgb, rgba.a * coverage);
    f_Color.a *= clipCover;
    return f_Color;
}
