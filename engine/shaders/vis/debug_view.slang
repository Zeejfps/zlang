// What the debug views share (render::DebugView): written through the tonemap inverted, so a
// value shows as written; the heat map of counts. Called by the deferred lighting (lighting.slang)
// and the transparent pass (transparent.slang).
#pragma once
#include "scene.slang"

// The value that the tonemap (exposure, ACES fit, sRGB) shows as display-linear `c`, for debug
// views: ACES inverted, clamped below 0.78, where the tonemap's bloom (above 1) can't reach at an
// exposure of 1.
float3 show_debug(float3 c) {
    float3 y = clamp(c, 0.0, 0.78);
    // y = x (2.51 x + 0.03) / (x (2.43 x + 0.59) + 0.14): (2.43 y - 2.51) x^2 + (0.59 y - 0.03) x + 0.14 y = 0.
    float3 a = 2.43 * y - 2.51;
    float3 b = 0.59 * y - 0.03;
    float3 cc = 0.14 * y;
    float3 x = (-b - sqrt(max(b * b - 4.0 * a * cc, 0.0))) / (2.0 * a);
    return max(x, 0.0) / max(g.sky_horizon.w, 0.0001);
}

// A count as a heat map: blue 0, green 4, yellow 8, red 16 and more (light_count; the
// transparent_overdraw view passes (layers - 1) x 4: blue 1, green 2, yellow 3, red 5 and more).
float3 find_heat(uint n) {
    float x = float(n);
    if (x <= 4.0) {
        return lerp(float3(0.05, 0.1, 0.6), float3(0.1, 0.8, 0.15), x / 4.0);
    }
    if (x <= 8.0) {
        return lerp(float3(0.1, 0.8, 0.15), float3(0.95, 0.85, 0.1), (x - 4.0) / 4.0);
    }
    return lerp(float3(0.95, 0.85, 0.1), float3(1.0, 0.1, 0.05), saturate((x - 8.0) / 8.0));
}
