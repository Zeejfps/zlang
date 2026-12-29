#version 410

// Generic anti-aliased SDF primitive: filled circle, ring (stroked circle) and
// line/capsule. See canvas_shape.slang for the authoritative source; the OpenGL
// backend uses this hand-written GLSL, matching the rest of the canvas pipeline.

layout(location = 0) in vec2 v_pixelPos;
layout(location = 1) in vec4 v_shapeData;
layout(location = 2) in vec4 v_shapeData2;
layout(location = 3) flat in float v_halfWidth;
layout(location = 4) flat in uint v_color;
layout(location = 5) flat in uint v_shapeType;
layout(location = 6) flat in uint v_clipIndex;
layout(location = 7) flat in uint v_color2;
layout(location = 8) flat in uint v_flags;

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

out vec4 f_Color;

vec4 unpackARGB(uint c) {
    float a = float((c >> 24) & 0xFFu) / 255.0;
    float r = float((c >> 16) & 0xFFu) / 255.0;
    float g = float((c >>  8) & 0xFFu) / 255.0;
    float b = float( c        & 0xFFu) / 255.0;
    return vec4(r, g, b, a);
}

float sdSegment(vec2 p, vec2 a, vec2 b) {
    vec2 pa = p - a;
    vec2 ba = b - a;
    float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
    return length(pa - ba * h);
}

// Stroked line with selectable cap: 0 round (capsule), 1 butt, 2 square.
// Returns the distance to its edge, and how much of the pixel its cut ends leave. The ends are not in
// the distance: its fwidth would jump there and soften the edges beside them (ui).
vec2 sdLineCapped(vec2 p, vec2 a, vec2 b, float hw, uint cap) {
    if (cap == 0u) return vec2(sdSegment(p, a, b) - hw, 1.0);
    vec2 ba = b - a;
    float len = max(length(ba), 1e-6);
    vec2 dir = ba / len;
    vec2 rel = p - (a + b) * 0.5;
    float along = abs(dot(rel, dir));
    float perp = abs(dot(rel, vec2(-dir.y, dir.x)));
    float capExt = (cap == 2u) ? hw : 0.0;
    // An end fades over as far as fwidth would find a pixel to reach along the line.
    float past = (along - (len * 0.5 + capExt)) / max(abs(dir.x) + abs(dir.y), 1e-6);
    return vec2(perp - hw, clamp(0.5 - past, 0.0, 1.0));
}

// Distance + closest parameter t for the quadratic Bezier A->B->C (B = control).
// Returns (distance, t). Source: Inigo Quilez (https://www.shadertoy.com/view/MlKcDD).
vec2 sdBezier(vec2 p, vec2 A, vec2 B, vec2 C) {
    vec2 b = A - 2.0 * B + C;
    if (dot(b, b) < 1e-4) { // control collinear -> segment
        vec2 ac = C - A;
        float td = clamp(dot(p - A, ac) / max(dot(ac, ac), 1e-6), 0.0, 1.0);
        return vec2(sdSegment(p, A, C), td);
    }
    vec2 a = B - A;
    vec2 e = A - p;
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
        vec2 x = (vec2(h, -h) - q) / 2.0;
        vec2 uv = sign(x) * pow(abs(x), vec2(1.0 / 3.0));
        float t = clamp(uv.x + uv.y - kx, 0.0, 1.0);
        vec2 dd = e + (2.0 * a + b * t) * t;
        res = dot(dd, dd);
        bestT = t;
    } else {
        float z = sqrt(-pp);
        float v = acos(q / (pp * z * 2.0)) / 3.0;
        float m = cos(v);
        float n = sin(v) * 1.732050808;
        float t0 = clamp((m + m) * z - kx, 0.0, 1.0);
        float t1 = clamp((-n - m) * z - kx, 0.0, 1.0);
        vec2 d0 = e + (2.0 * a + b * t0) * t0;
        vec2 d1 = e + (2.0 * a + b * t1) * t1;
        float dd0 = dot(d0, d0);
        float dd1 = dot(d1, d1);
        res = min(dd0, dd1);
        bestT = dd0 < dd1 ? t0 : t1;
    }
    return vec2(sqrt(res), bestT);
}

// Arc length along the quadratic Bezier A->B->C from 0 to t (trapezoidal).
float bezierArcLength(vec2 A, vec2 B, vec2 C, float t) {
    vec2 d0 = 2.0 * (B - A);
    vec2 d1 = 2.0 * (C - B);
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

// How much of the pixel at p is on the stroke's side of its end `at`, which it leaves along `along`:
// the end is cut square over a pixel. Far from the end it is 1 (a curve may come back behind its
// own end).
float endCoverage(vec2 p, vec2 at, vec2 along, float reach) {
    vec2 rel = p - at;
    if (dot(rel, rel) > reach * reach) return 1.0;
    float len = length(along);
    return len < 1e-4 ? 1.0 : clamp(0.5 + dot(rel, along / len), 0.0, 1.0);
}

// sdBezier, but a curve that bends less than a 50th of a pixel is its chord: the cubic loses its
// precision there, and a straight stroke would break up.
vec2 sdBend(vec2 p, vec2 A, vec2 B, vec2 C) {
    vec2 b = A - 2.0 * B + C;
    if (dot(b, b) >= 0.0064) return sdBezier(p, A, B, C);
    vec2 ac = C - A;
    return vec2(sdSegment(p, A, C), clamp(dot(p - A, ac) / max(dot(ac, ac), 1e-6), 0.0, 1.0));
}

// A stroke along four points (ui::paint_curve): two quadratics, P0 P1 M and M P2 P3, that meet with
// one direction at M, halfway from P1 to P2. One distance for both, so no joint shows. Returns the
// distance to the stroke's edge, how far along it the nearest point is, and how much its cut ends
// leave of the pixel. The ends are not in the distance: its fwidth would jump there and soften the
// edges beside them, which shows where two strokes meet.
vec3 sdCurve(vec2 p, vec2 P0, vec2 P1, vec2 P2, vec2 P3, float hw, uint cap, bool lengths) {
    vec2 M = (P1 + P2) * 0.5;
    vec2 first = sdBend(p, P0, P1, M);
    vec2 second = sdBend(p, M, P2, P3);
    bool near = first.x <= second.x;
    float d = near ? first.x : second.x;
    float s = 0.0;
    if (lengths) s = near ? bezierArcLength(P0, P1, M, first.y) : bezierArcLength(P0, P1, M, 1.0) + bezierArcLength(M, P2, P3, second.y);
    if (cap == 0u) return vec3(d - hw, s, 1.0);
    vec2 into0 = distance(P0, P1) > 1e-3 ? P1 - P0 : P3 - P0;
    vec2 into3 = distance(P3, P2) > 1e-3 ? P2 - P3 : P0 - P3;
    // The stroke goes straight on past its ends, and is cut there: at its points (butt) or half its
    // width on (square).
    float ext = cap == 2u ? hw : 0.0;
    vec2 on0 = normalize(into0 + vec2(0.0, 1e-9));
    vec2 on3 = normalize(into3 + vec2(0.0, 1e-9));
    d = min(d, min(sdSegment(p, P0, P0 - on0 * (ext + 2.0)), sdSegment(p, P3, P3 - on3 * (ext + 2.0))));
    float reach = 2.0 * hw + ext + 4.0;
    return vec3(d - hw, s, endCoverage(p, P0 - on0 * ext, into0, reach) * endCoverage(p, P3 - on3 * ext, into3, reach));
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

void main() {
    float clipCover = clipCoverage(v_pixelPos, v_clipIndex);

    // Nothing is discarded until fwidth(d) is taken: it reads the 2x2 quad's neighbours, which must
    // all still run the same code for it to be defined. A dash's gap is discarded with the clip.
    float d;
    float bezierT = 0.0;
    bool gap = false;
    float strokeCover = 1.0;    // what a line's or a curve's ends, and a curve's dashes, leave of the pixel
    if (v_shapeType == 4u) {
        bool dashed = (v_flags & 4u) != 0u;
        vec3 c = sdCurve(v_pixelPos, v_shapeData.xy, v_shapeData.zw, v_shapeData2.xy, v_shapeData2.zw, v_halfWidth, v_flags & 3u, dashed);
        d = c.x;
        strokeCover = c.z;
        if (dashed) {
            // Each dash's ends fade over a pixel, as the stroke's edges do.
            float on = float(v_color2 & 0xFFFFu) / 32.0;
            float period = on + float(v_color2 >> 16) / 32.0;
            float s = mod(c.y - on * 0.5 + period * 0.5, period) - period * 0.5;
            strokeCover *= clamp(0.5 + on * 0.5 - abs(s), 0.0, 1.0);
        }
    } else if (v_shapeType == 3u) {
        // quadratic bezier stroke (round caps/joins)
        vec2 bz = sdBezier(v_pixelPos, v_shapeData.xy, v_shapeData.zw, v_shapeData2.xy);
        d = bz.x - v_halfWidth;
        bezierT = bz.y;
        if ((v_flags & 4u) != 0u) {
            // dashing along the curve's arc length
            float period = v_shapeData2.z + v_shapeData2.w;
            if (period > 0.0) {
                float s = bezierArcLength(v_shapeData.xy, v_shapeData.zw, v_shapeData2.xy, bezierT);
                if ((s - period * floor(s / period)) > v_shapeData2.z) gap = true;
            }
        }
    } else if (v_shapeType == 2u) {
        // line with selectable cap
        vec2 l = sdLineCapped(v_pixelPos, v_shapeData.xy, v_shapeData.zw, v_halfWidth, v_flags & 3u);
        d = l.x;
        strokeCover = l.y;
        if ((v_flags & 4u) != 0u) {
            // dashing: carve gaps along the arclength measured from p0
            vec2 ba = v_shapeData.zw - v_shapeData.xy;
            float len = max(length(ba), 1e-6);
            float s = dot(v_pixelPos - v_shapeData.xy, ba / len);
            float period = v_shapeData2.z + v_shapeData2.w;
            if (period > 0.0 && (s - period * floor(s / period)) > v_shapeData2.z) gap = true;
        }
    } else if (v_shapeType == 1u) {
        // ring: distance to the circle outline, then stroke half-width
        d = abs(length(v_pixelPos - v_shapeData.xy) - v_shapeData.z) - v_halfWidth;
    } else {
        // filled circle
        d = length(v_pixelPos - v_shapeData.xy) - v_shapeData.z;
    }

    // Analytic coverage: 1px transition centered on the zero isoline.
    float aa = max(fwidth(d), 1e-6);
    vec4 clip = u_clipRects[v_clipIndex];
    if (v_pixelPos.x < clip.x || v_pixelPos.x >= clip.z ||
        v_pixelPos.y < clip.y || v_pixelPos.y >= clip.w) {
        discard;
    }
    if (clipCover <= 0.0) discard;
    if (gap) discard;

    float coverage = clamp(0.5 - d / aa, 0.0, 1.0) * strokeCover;
    if (coverage <= 0.0) discard;

    vec4 rgba = unpackARGB(v_color);
    if ((v_flags & 8u) != 0u) {
        // gradient: mix color -> color2 along the stroke
        float g;
        if (v_shapeType == 3u) {
            g = bezierT;
        } else {
            vec2 ba = v_shapeData.zw - v_shapeData.xy;
            g = clamp(dot(v_pixelPos - v_shapeData.xy, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
        }
        rgba = mix(rgba, unpackARGB(v_color2), g);
    }
    f_Color = vec4(rgba.rgb, rgba.a * coverage);
    f_Color.a *= clipCover;
}
