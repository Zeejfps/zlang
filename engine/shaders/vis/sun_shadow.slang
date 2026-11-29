// How much of the sun reaches a point: one function, called by the deferred lighting (and later
// forward+). Today the forward path's shadow atlas (common.slang's sun_visibility: two cascades,
// 9 bilinear compare taps); the RT step replaces its body with a ray query toward a jittered
// point of the sun's disc (PIPELINE.md, Frame: sun shadows).
#pragma once
#include "scene.slang"

// `p` render space, `n` the geometric normal (unit; the receiver is pushed along it against
// acne). 1 lit, 0 shadowed.
float find_sun_visibility(float3 p, float3 n) {
    return sun_visibility(p, n);
}
