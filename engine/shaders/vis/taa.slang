// Temporal anti-aliasing and upscaling (render_vk/vis/taa.ctx; PIPELINE.md, TAA): the frame's
// jittered colour (binding 23, at the render size) and last frame's resolved history (36, at the
// output size) -> this frame's history (37) -> sharpened into `hdr` (62, the output), which the
// post pass tonemaps. Compute, 8 x 8 a workgroup, a thread per output pixel. Push args.x picks:
//   TAA_RESOLVE  the history reprojected by the motion vectors, dilated to the nearest depth of
//                the 3 x 3 render pixels around (an edge carries its foreground's motion),
//                sampled bicubic (Catmull-Rom, 5 bilinear taps); rejected off screen and where
//                last frame's depth there doesn't hold this point's (disocclusion); clipped to
//                the 3 x 3 neighbourhood's colour box (variance clipping in YCoCg, of colours
//                tonemapped by their luminance); blended with this frame's samples, each weighted
//                by its distance from the pixel's centre (a Blackman-Harris fit: with jitter the
//                samples move every frame; when upscaling they are farther apart than the output's
//                pixels, and a pixel no sample lands near keeps more history) in tonemapped space
//                (Karis 2014: a bright sample can't dominate); the reactive mask (glass) and the
//                anti-flicker term set the history's weight
//   TAA_SHARPEN  RCAS (AMD FidelityFX FSR 1's robust contrast-adaptive sharpening, below) of this
//                frame's history into the output
//   TAA_COPY     no TAA (--aa off, debug views): the frame's colour into the output, bilinear when
//                the render size isn't the output's
// History: rgb the resolved colour, a its view depth (the 3 x 3's nearest, as its motion).
//
// RCAS (find_rcas) follows AMD's FidelityFX Super Resolution 1 (ffx_fsr1.h, FsrRcasF), which
// is under the MIT licence:
//   Copyright (c) 2021 Advanced Micro Devices, Inc. All rights reserved.
//   Permission is hereby granted, free of charge, to any person obtaining a copy of this software
//   and associated documentation files (the "Software"), to deal in the Software without
//   restriction, including without limitation the rights to use, copy, modify, merge, publish,
//   distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the
//   Software is furnished to do so, subject to the following conditions: The above copyright
//   notice and this permission notice shall be included in all copies or substantial portions of
//   the Software. THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
//   IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A
//   PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE
//   LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR
//   OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
//   DEALINGS IN THE SOFTWARE.
// engine/third_party/VERSIONS.md lists it.
#define VIS_WRITES
#include "scene.slang"
#include "debug_view.slang"

[[vk::binding(61, 0)]] [vk::image_format("r8")] RWTexture2D<float> reactive_in;
[[vk::binding(62, 0)]] [vk::image_format("rgba16f")] RWTexture2D<float4> taa_output;

static const uint TAA_RESOLVE = 0;
static const uint TAA_SHARPEN = 1;
static const uint TAA_COPY = 2;

// The history's weight when nothing argues against it: the current frame counts 1/10, an
// exponential average over about 19 frames (2 / 0.1 - 1), past the jitter's 8 phases at 1:1.
static const float TAA_CURRENT_WEIGHT = 0.1;
// A disocclusion: last frame's depth at the reprojected point differs from where this point was
// by more than this share (and the 2 x 2 texels around it all do).
static const float TAA_DEPTH_TOLERANCE = 0.03;
// Variance clipping's box: the neighbourhood's mean +- this many standard deviations.
static const float TAA_CLIP_GAMMA = 1.0;
// This frame's samples weigh exp(-k d^2) at d output pixels from the pixel's centre: 6 keeps
// the nearest sample's alone at 1:1 (its neighbours a pixel off weigh under 0.3 %: the
// Blackman-Harris fit's 2.29 blurred every frame by a tenth of the neighbours, which a moving
// view never accumulates away).
static const float TAA_SAMPLE_SHARPNESS = 6.0;
static const float TAA_MOVING_GAIN = 4.0;
static const float TAA_MOVING_PIXELS = 4.0;
// The share of a still pixel's history kept unclipped (resolve_pixel says why).
static const float TAA_STILL_HISTORY = 0.5;
// The reactive mask's coverage raises the current frame's weight to at least coverage x this.
static const float TAA_REACTIVE_GAIN = 4.0;
// RCAS's sharpness in stops (0 the most; AMD's default 0.2): 1 measured closest to the supersampled
// reference (PIPELINE.md, TAA).
static const float TAA_SHARPNESS_STOPS = 1.0;

float find_luma(float3 c) {
    return dot(c, float3(0.2126, 0.7152, 0.0722));
}

// A colour tonemapped by its luminance (Karis 2014) and back: averages of these aren't ruled by
// one bright sample.
float3 tonemap_luma(float3 c) {
    return c / (1.0 + find_luma(c));
}

float3 untonemap_luma(float3 c) {
    return c / max(1.0 - find_luma(c), 1e-4);
}

float3 to_ycocg(float3 c) {
    return float3(0.25 * c.r + 0.5 * c.g + 0.25 * c.b, 0.5 * c.r - 0.5 * c.b, -0.25 * c.r + 0.5 * c.g - 0.25 * c.b);
}

float3 from_ycocg(float3 c) {
    return float3(c.x + c.y - c.z, c.x + c.z, c.x - c.y - c.z);
}

// `q` pulled toward the box's centre onto its surface when outside (Playdead's clip, Salvi 2016).
float3 clip_to_box(float3 lo, float3 hi, float3 q) {
    float3 c = 0.5 * (hi + lo);
    float3 e = 0.5 * (hi - lo) + 1e-6;
    float3 v = q - c;
    float3 a = abs(v / e);
    float m = max(a.x, max(a.y, a.z));
    return m > 1.0 ? c + v / m : q;
}

// The view depth (m) of reversed depth `z`; the far plane for nothing drawn.
float find_view_depth(float z) {
    float n = g.cam_fwd.w;
    float f = g.cam_params.x;
    return n * f / (z * (f - n) + n);
}

// Last frame's history at `uv` (0..1), Catmull-Rom through 5 bilinear taps (Jimenez 2016's
// form: the corner taps' weights are small and left out).
float3 sample_history(float2 uv) {
    float2 size = vf.output.xy;
    float2 pos = uv * size;
    float2 c = floor(pos - 0.5) + 0.5;
    float2 f = pos - c;
    float2 w0 = f * (-0.5 + f * (1.0 - 0.5 * f));
    float2 w1 = 1.0 + f * f * (-2.5 + 1.5 * f);
    float2 w2 = f * (0.5 + f * (2.0 - 1.5 * f));
    float2 w3 = f * f * (-0.5 + 0.5 * f);
    float2 w12 = w1 + w2;
    float2 t0 = (c - 1.0) / size;
    float2 t3 = (c + 2.0) / size;
    float2 t12 = (c + w2 / w12) / size;
    float3 sum = 0.0;
    float wsum = 0.0;
    float w;
    w = w12.x * w0.y;  sum += history_in.SampleLevel(samplers[2], float2(t12.x, t0.y), 0.0).rgb * w; wsum += w;
    w = w0.x * w12.y;  sum += history_in.SampleLevel(samplers[2], float2(t0.x, t12.y), 0.0).rgb * w; wsum += w;
    w = w12.x * w12.y; sum += history_in.SampleLevel(samplers[2], float2(t12.x, t12.y), 0.0).rgb * w; wsum += w;
    w = w3.x * w12.y;  sum += history_in.SampleLevel(samplers[2], float2(t3.x, t12.y), 0.0).rgb * w; wsum += w;
    w = w12.x * w3.y;  sum += history_in.SampleLevel(samplers[2], float2(t12.x, t3.y), 0.0).rgb * w; wsum += w;
    return max(sum / max(wsum, 1e-6), 0.0);
}

// The jitter view: the frame's offset as a dot in a 96-pixel square at the top left (its edges
// half a render pixel each way), the 8 x scale^-2 phases' grid faint; the picture elsewhere.
float3 show_jitter(uint2 px, float3 c) {
    float2 at = float2(px) - 16.0;
    if (any(at < 0.0) || any(at >= 96.0)) {
        return c;
    }
    float2 j = vf.jitter.xy * 0.5 * g.screen.xy;       // render pixels, -0.5..0.5
    float2 dot_at = (j + 0.5) * 96.0;
    float3 o = show_debug(float3(0.05, 0.05, 0.08));
    if (abs(at.x - 48.0) < 0.5 || abs(at.y - 48.0) < 0.5) {
        o = show_debug(float3(0.25, 0.25, 0.3));
    }
    if (length(at - dot_at) < 4.0) {
        o = show_debug(float3(0.75, 0.6, 0.1));
    }
    return o;
}

// RCAS (AMD FSR 1, MIT: the header) at `px` of this frame's history, in luminance-tonemapped
// space (RCAS wants 0..1): a 5-tap cross whose negative lobe is as strong as the cross's range
// allows without clipping, lessened where the cross looks like noise.
float3 find_rcas(int2 px) {
    int2 hi = int2(vf.output.xy) - 1;
    float3 b = tonemap_luma(history_out[clamp(px + int2(0, -1), 0, hi)].rgb);
    float3 d = tonemap_luma(history_out[clamp(px + int2(-1, 0), 0, hi)].rgb);
    float3 e = tonemap_luma(history_out[px].rgb);
    float3 f = tonemap_luma(history_out[clamp(px + int2(1, 0), 0, hi)].rgb);
    float3 h = tonemap_luma(history_out[clamp(px + int2(0, 1), 0, hi)].rgb);
    // Luma times 2 (FSR's approximation), for the noise detection.
    float bl = b.b * 0.5 + (b.r * 0.5 + b.g);
    float dl = d.b * 0.5 + (d.r * 0.5 + d.g);
    float el = e.b * 0.5 + (e.r * 0.5 + e.g);
    float fl = f.b * 0.5 + (f.r * 0.5 + f.g);
    float hl = h.b * 0.5 + (h.r * 0.5 + h.g);
    float nz = 0.25 * (bl + dl + fl + hl) - el;
    float range = max(max(max(bl, dl), max(el, fl)), hl) - min(min(min(bl, dl), min(el, fl)), hl);
    nz = saturate(abs(nz) / max(range, 1e-5));
    nz = -0.5 * nz + 1.0;
    float3 mn4 = min(min(b, d), min(f, h));
    float3 mx4 = max(max(b, d), max(f, h));
    float3 hit_min = min(mn4, e) / max(4.0 * mx4, 1e-5);
    float3 hit_max = (1.0 - max(mx4, e)) / min(4.0 * mn4 - 4.0, -1e-5);
    float3 lobe3 = max(-hit_min, hit_max);
    const float RCAS_LIMIT = 0.25 - 1.0 / 16.0;
    float lobe = max(-RCAS_LIMIT, min(max(lobe3.r, max(lobe3.g, lobe3.b)), 0.0)) * exp2(-TAA_SHARPNESS_STOPS);
    lobe *= nz;
    float3 c = (lobe * (b + d + h + f) + e) / (4.0 * lobe + 1.0);
    return untonemap_luma(saturate(c));
}

// render::Aa::reference at output pixel `px` (the render size is the output's): this frame's
// sample averaged evenly with the frames since the reset (VisFrame.taa.w of them before it), in
// linear light, nothing clipped or rejected: the supersampled picture of a still view.
float3 accumulate_reference(uint2 px) {
    float3 c = max(hdr_out[px].rgb, 0.0);
    float3 result = c;
    if ((vf.taa.x & TAA_FLAG_HISTORY) != 0) {
        result = lerp(history_in.Load(int3(px, 0)).rgb, c, 1.0 / float(vf.taa.w + 1));
    }
    history_out[px] = float4(result, find_view_depth(depth_image.Load(int3(px, 0))));
    return result;
}

// The resolve at output pixel `px`; writes this frame's history, returns the debug views' value.
float3 resolve_pixel(uint2 px) {
    if ((vf.taa.x & TAA_FLAG_REFERENCE) != 0) {
        return accumulate_reference(px);
    }
    float2 out_size = vf.output.xy;
    float2 render = g.screen.xy;
    float2 uv = (float2(px) + 0.5) / out_size;
    // The output pixel's centre in render pixels, and the render pixel it lies in.
    float2 at = uv * render;
    int2 base = int2(floor(at));
    int2 hi = int2(render) - 1;
    // The frame's samples sit at render pixel centres moved by the jitter (render pixels).
    float2 jitter = vf.jitter.xy * 0.5 * render;
    float2 to_output = out_size / render;

    float3 sum = 0.0;
    float wsum = 0.0;
    float closest = 0.0;
    float3 m1 = 0.0;
    float3 m2 = 0.0;
    float3 lo = 1e9;
    float3 hi_c = -1e9;
    float nearest_z = -1.0;
    int2 nearest_at = clamp(base, 0, hi);
    for (int dy = -1; dy <= 1; dy++) {
        for (int dx = -1; dx <= 1; dx++) {
            int2 q = clamp(base + int2(dx, dy), 0, hi);
            float3 c = tonemap_luma(max(hdr_out[q].rgb, 0.0));
            // The sample's distance from the output pixel's centre, in output pixels.
            float2 d = (float2(q) + 0.5 - jitter - at) * to_output;
            float w = exp(-TAA_SAMPLE_SHARPNESS * dot(d, d));
            sum += c * w;
            wsum += w;
            closest = max(closest, w);
            float3 y = to_ycocg(c);
            m1 += y;
            m2 += y * y;
            lo = min(lo, y);
            hi_c = max(hi_c, y);
            float z = depth_image.Load(int3(q, 0));
            if (z > nearest_z) {
                nearest_z = z;
                nearest_at = q;
            }
        }
    }
    float3 current = sum / max(wsum, 1e-6);
    m1 /= 9.0;
    float3 sigma = sqrt(max(m2 / 9.0 - m1 * m1, 0.0));
    float3 box_lo = max(lo, m1 - TAA_CLIP_GAMMA * sigma);
    float3 box_hi = min(hi_c, m1 + TAA_CLIP_GAMMA * sigma);

    // Where this pixel's point was: the nearest depth's motion (its x, y), and its view depth in
    // last frame's view (z).
    float4 motion = gb_motion[nearest_at];
    float depth = find_view_depth(nearest_z);
    float2 was = uv + motion.xy;
    float current_weight = TAA_CURRENT_WEIGHT;
    bool rejected = (vf.taa.x & TAA_FLAG_HISTORY) == 0;
    if (any(was < 0.0) || any(was > 1.0)) {
        rejected = true;
    }
    float3 history = current;
    if (!rejected) {
        // Disoccluded: this point's depth (where it was, in last frame's view) outside the depths
        // the 3 x 3 history texels around held. Each texel holds its render neighbourhood's
        // nearest depth, which at an edge flips with the jitter between the two sides (more often
        // when upscaling: a render pixel spans more output pixels); 3 x 3 spans both.
        float expected = motion.z;
        int2 hc = int2(floor(was * out_size));
        int2 hmax = int2(out_size) - 1;
        float near = 1e30;
        float far = 0.0;
        for (int hy = -1; hy <= 1; hy++) {
            for (int hx = -1; hx <= 1; hx++) {
                float hd = history_in.Load(int3(clamp(hc + int2(hx, hy), 0, hmax), 0)).a;
                near = min(near, hd);
                far = max(far, hd);
            }
        }
        if (expected < near * (1.0 - TAA_DEPTH_TOLERANCE) || expected > far * (1.0 + TAA_DEPTH_TOLERANCE)) {
            rejected = true;
        }
    }
    float flicker = 0.0;
    if (!rejected) {
        float3 h = to_ycocg(tonemap_luma(sample_history(was)));
        float3 clipped = clip_to_box(box_lo, box_hi, h);
        // A still pixel (under a twentieth of a pixel of motion; none past half a pixel) keeps
        // TAA_STILL_HISTORY of its history unclipped: a sub-pixel feature (a far branch, a thin
        // shadow) the jitter hits in some frames and misses in others would otherwise be clipped
        // away in every frame that misses it, and shimmer in a still view. What really changed
        // under a still pixel (a moving shadow) still fades at (1 - weight) x (TAA_STILL_HISTORY).
        float still = 1.0 - saturate((length(motion.xy * out_size) - 0.05) / 0.45);
        history = from_ycocg(lerp(clipped, h, TAA_STILL_HISTORY * still));
        // Anti-flicker: a thin bright feature comes and goes with the jitter, so the box jumps
        // and the current sample with it. Where the history sits inside the box (nothing to
        // clip: no ghost) but far from this frame's sample, relative to the box's size, the
        // current frame weighs less, down to half.
        float span = max(box_hi.x - box_lo.x, 1e-4);
        float apart = abs(to_ycocg(current).x - clipped.x) / span;
        float moved = length(clipped - h) / max(length(box_hi - box_lo), 1e-4);
        flicker = saturate(apart - 0.25) * saturate(1.0 - moved * 4.0);
        current_weight *= 1.0 - 0.5 * flicker;
        // A pixel no sample lies near (upscaling) keeps more history: the nearest sample's weight
        // against one half a pixel away.
        current_weight *= saturate(closest / exp(-TAA_SAMPLE_SHARPNESS * 0.25));
        // Moving: this frame counts more (up to TAA_MOVING_GAIN times at TAA_MOVING_PIXELS a
        // frame): every frame's reprojection resamples the history, and a history kept long
        // through many resamplings smears texture detail while walking.
        float speed = length(motion.xy * out_size);
        current_weight *= lerp(1.0, TAA_MOVING_GAIN, saturate(speed / TAA_MOVING_PIXELS));
        float reactive = (vf.taa.x & TAA_FLAG_REACTIVE) != 0 ? reactive_in[nearest_at] : 0.0;
        current_weight = max(current_weight, saturate(reactive * TAA_REACTIVE_GAIN));
    } else {
        current_weight = 1.0;
    }
    // Blend in tonemapped space (both already are): the bright sample's weight is its
    // tonemapped one.
    float3 blended = lerp(history, current, current_weight);
    float3 result = untonemap_luma(blended);
    history_out[px] = float4(result, depth);
    uint view = vf.taa.y;
    if (view == TAA_VIEW_HISTORY_WEIGHT) {
        float k = 1.0 - current_weight;
        return show_debug(float3(k, k, k));
    }
    if (view == TAA_VIEW_DISOCCLUSION) {
        float3 dim = untonemap_luma(current) * 0.35;
        return rejected ? show_debug(float3(0.78, 0.05, 0.05)) : dim;
    }
    return result;
}

[shader("compute")]
[numthreads(8, 8, 1)]
void cs_main(uint3 id : SV_DispatchThreadID) {
    uint2 px = id.xy;
    if (px.x >= uint(vf.output.x) || px.y >= uint(vf.output.y)) {
        return;
    }
    uint mode = vp.args.x;
    uint view = vf.taa.y;
    if (mode == TAA_COPY) {
        float2 uv = (float2(px) + 0.5) / vf.output.xy;
        float2 at = uv * g.screen.xy - 0.5;
        int2 base = int2(floor(at));
        float2 f = at - float2(base);
        int2 hi = int2(g.screen.xy) - 1;
        float3 c00 = hdr_out[clamp(base, 0, hi)].rgb;
        float3 c10 = hdr_out[clamp(base + int2(1, 0), 0, hi)].rgb;
        float3 c01 = hdr_out[clamp(base + int2(0, 1), 0, hi)].rgb;
        float3 c11 = hdr_out[clamp(base + int2(1, 1), 0, hi)].rgb;
        float3 c = lerp(lerp(c00, c10, f.x), lerp(c01, c11, f.x), f.y);
        taa_output[px] = float4(c, 0.0);
        return;
    }
    if (mode == TAA_RESOLVE) {
        float3 c = resolve_pixel(px);
        // The debug views are drawn by this pass straight into the output (no sharpening).
        if (view == TAA_VIEW_HISTORY_WEIGHT || view == TAA_VIEW_DISOCCLUSION) {
            taa_output[px] = float4(c, 0.0);
        }
        return;
    }
    // TAA_SHARPEN
    if (view == TAA_VIEW_HISTORY_WEIGHT || view == TAA_VIEW_DISOCCLUSION) {
        return;
    }
    float3 c = (vf.taa.x & TAA_FLAG_SHARPEN) != 0 ? find_rcas(int2(px)) : history_out[px].rgb;
    if (view == TAA_VIEW_JITTER) {
        c = show_jitter(px, c);
    }
    taa_output[px] = float4(c, 0.0);
}
