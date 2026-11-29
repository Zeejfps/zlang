// Bounds against the view (the cull passes, cull.slang, and the transparent pass's test against
// the final pyramid, transparent.slang): a camera (this frame's or last frame's), a bounding
// sphere placed as drawn (viewmodel.slang's warp for a viewmodel), the frustum test, and the
// depth pyramid's occlusion test.
#pragma once
#include "scene.slang"
#include "viewmodel.slang"
// A camera: render space (this frame's or last frame's) to its view.
struct Eye {
    float3 right;
    float3 up;
    float3 fwd;
    float sx;               // projection x scale
    float sy;
    float near;
    float far;
};

Eye this_eye() {
    Eye e;
    e.right = g.cam_right.xyz;
    e.up = g.cam_up.xyz;
    e.fwd = g.cam_fwd.xyz;
    e.sx = g.cam_right.w;
    e.sy = g.cam_up.w;
    e.near = g.cam_fwd.w;
    e.far = g.cam_params.x;
    return e;
}

Eye last_eye() {
    Eye e;
    e.right = vf.prev_right.xyz;
    e.up = vf.prev_up.xyz;
    e.fwd = vf.prev_fwd.xyz;
    e.sx = vf.prev_right.w;
    e.sy = vf.prev_up.w;
    e.near = vf.prev_fwd.w;
    e.far = vf.prev_move.w;
    return e;
}

// A bounding sphere in render space, padded for the rounding between this test and the
// rasterizer's transform of the same vertices (1% and 1 cm: the tests stay conservative).
struct Sphere {
    float3 c;
    float r;
};

float largest_scale(Instance inst) {
    float3 s = abs(inst.scale_cell.xyz);
    return max(s.x, max(s.y, s.z));
}

// Instance `i`'s sphere `local` (mesh space) in render space, as drawn: warped for a viewmodel.
Sphere place_sphere(uint i, Instance inst, float4 local) {
    Sphere s;
    s.c = instance_position(inst, local.xyz);
    s.r = local.w * largest_scale(inst) * 1.01 + 0.01;
    if (is_viewmodel(i)) {
        s.c = warp_viewmodel(s.c);
        s.r *= find_viewmodel_scale();
    }
    return s;
}

// Whether a sphere touches the view frustum: rvk::in_view's test, the frustum widened by a pixel
// each side: TAA's jitter moves the drawn frustum by up to half a pixel (culling tests the
// unjittered camera and stays conservative).
bool in_frustum(Sphere s) {
    Eye e = this_eye();
    float x = dot(s.c, e.right);
    float y = dot(s.c, e.up);
    float d = dot(s.c, e.fwd);
    if (d + s.r < e.near || d - s.r > e.far) {
        return false;
    }
    float tx = (1.0 + 2.0 / g.screen.x) / e.sx;
    float ty = (1.0 + 2.0 / g.screen.y) / e.sy;
    float nx = sqrt(1.0 + tx * tx);
    if ((x - tx * d) / nx > s.r || (-x - tx * d) / nx > s.r) {
        return false;
    }
    float ny = sqrt(1.0 + ty * ty);
    if ((y - ty * d) / ny > s.r || (-y - ty * d) / ny > s.r) {
        return false;
    }
    return true;
}

// The pyramid's farthest depth (smallest, reversed) over the pixels [p0, p1): at the level where
// the rectangle spans at most 4 x 4 texels. A level-L texel covers 2^(L+1) pixels a side (and the
// odd remainder at the far edges), so the texels read cover every pixel of the rectangle.
float farthest_depth(int2 p0, int2 p1) {
    uint levels = vf.pyramid.z;
    uint level = 0;
    while (level + 1 < levels) {
        int2 t0 = p0 >> (level + 1);
        int2 t1 = (p1 - 1) >> (level + 1);
        if (t1.x - t0.x <= 3 && t1.y - t0.y <= 3) {
            break;
        }
        level++;
    }
    // Each level is half the one below, rounded up.
    uint w = vf.pyramid.x;
    uint h = vf.pyramid.y;
    for (uint k = 0; k < level; k++) {
        w = (w + 1) / 2;
        h = (h + 1) / 2;
    }
    int2 size = int2(w, h);
    int2 t0 = min(p0 >> (level + 1), size - 1);
    int2 t1 = min((p1 - 1) >> (level + 1), size - 1);
    float farthest = 1.0;
    for (int ty = t0.y; ty <= t1.y; ty++) {
        for (int tx = t0.x; tx <= t1.x; tx++) {
            farthest = min(farthest, pyramid.Load(int3(tx, ty, level)));
        }
    }
    return farthest;
}

// Whether the sphere `s` (in the render space of `e`) is behind the depth the pyramid holds over
// its screen rectangle. Its rectangle bounds the projected box around it (8 corners); its nearest
// depth is that of the point `r` nearer than its centre. A sphere crossing the near plane is never
// occluded.
bool is_occluded(Sphere s, Eye e) {
    float x = dot(s.c, e.right);
    float y = dot(s.c, e.up);
    float d = dot(s.c, e.fwd);
    float dn = d - s.r;
    if (dn <= e.near) {
        return false;
    }
    float df = d + s.r;
    // ndc x = x * sx / d; ndc y = -y * sy / d (y down).
    float2 lo = float2(min((x - s.r) / dn, (x - s.r) / df) * e.sx, min(-(y + s.r) / dn, -(y + s.r) / df) * e.sy);
    float2 hi = float2(max((x + s.r) / dn, (x + s.r) / df) * e.sx, max(-(y - s.r) / dn, -(y - s.r) / df) * e.sy);
    // A pixel more each side: the pyramid was drawn jittered (up to half a pixel, TAA), this
    // rectangle is the unjittered camera's.
    float2 screen = g.screen.xy;
    int2 p0 = clamp(int2(floor((lo * 0.5 + 0.5) * screen - 1.0)), int2(0, 0), int2(screen));
    int2 p1 = clamp(int2(ceil((hi * 0.5 + 0.5) * screen + 1.0)), int2(0, 0), int2(screen));
    if (p1.x <= p0.x || p1.y <= p0.y) {
        return true;        // no pixel centre on screen
    }
    float nearest = e.near * (e.far - dn) / ((e.far - e.near) * dn);
    return nearest < farthest_depth(p0, p1);
}
