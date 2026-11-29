// Reading the visibility buffer: what every pass that reads the ID target shares (the resolve
// now; the material resolve and the RT passes after it).
//   fetch_triangle        ID -> visible meshlet -> instance, meshlet, triangle -> its vertices and
//                         their render-space positions
//   compute_barycentrics  a pixel's perspective-correct barycentrics on a triangle, and their
//                         derivatives per pixel right and down, analytic
//   interpolate           a vertex attribute at the pixel (and its derivatives)
#pragma once
#include "scene.slang"

struct VisTriangle {
    uint visible_index;
    uint instance;
    uint meshlet;
    uint triangle;
    Instance inst;
    VisVertex v[3];
    float3 p[3];            // render space
};

VisTriangle fetch_triangle(uint id) {
    VisTriangle t;
    t.visible_index = id >> TRIANGLE_BITS;
    t.triangle = id & ((1u << TRIANGLE_BITS) - 1);
    uint2 entry = visible[t.visible_index];
    t.instance = entry.x;
    t.meshlet = entry.y;
    t.inst = instances[entry.x];
    VisMeshlet m = meshlets[entry.y];
    uint3 local = load_triangle(m, t.triangle);
    for (uint k = 0; k < 3; k++) {
        t.v[k] = vertices[meshlet_vertices[m.vertex_offset + local[k]]];
        t.p[k] = instance_position(t.inst, vertex_position(t.v[k]));
    }
    return t;
}

struct Barycentrics {
    float3 b;               // the weights of the three vertices (sum 1)
    float3 ddx;             // their change one pixel right
    float3 ddy;             // one pixel down
};

// The barycentrics of the point of the triangle (clip positions c0, c1, c2) seen at `pixel`
// (pixels from the top-left, the centre of pixel (x, y) at x + 0.5, y + 0.5) on a `screen`-sized
// target. In 2D homogeneous coordinates (clip x, y, w), the point's clip position is
// sum(b_i * c_i), and it projects to the pixel's NDC s: (s, 1) * w = M b, M's columns the
// vertices. So b is proportional to M^-1 (s, 1) = adj(M) (s, 1) / det: E_i = (c_j x c_k) . (s, 1)
// for (i, j, k) cyclic, and b_i = E_i / sum(E). No vertex is divided by its w, so triangles that
// cross the camera's plane (clipped by the rasterizer) work too. E is affine in s, so the
// derivatives are exact: db_i/ds = (dE_i/ds - b_i dsum/ds) / sum, times 2 / screen per pixel.
Barycentrics compute_barycentrics(float4 c0, float4 c1, float4 c2, float2 pixel, float2 screen) {
    float3 h0 = float3(c0.x, c0.y, c0.w);
    float3 h1 = float3(c1.x, c1.y, c1.w);
    float3 h2 = float3(c2.x, c2.y, c2.w);
    float3 e0 = cross(h1, h2);
    float3 e1 = cross(h2, h0);
    float3 e2 = cross(h0, h1);
    float3 s = float3(pixel / screen * 2.0 - 1.0, 1.0);
    float3 e = float3(dot(e0, s), dot(e1, s), dot(e2, s));
    float sum = e.x + e.y + e.z;
    float3 gx = float3(e0.x, e1.x, e2.x);
    float3 gy = float3(e0.y, e1.y, e2.y);
    Barycentrics r;
    r.b = e / sum;
    r.ddx = (gx - r.b * (gx.x + gx.y + gx.z)) / sum * (2.0 / screen.x);
    r.ddy = (gy - r.b * (gy.x + gy.y + gy.z)) / sum * (2.0 / screen.y);
    return r;
}

float interpolate(Barycentrics b, float a0, float a1, float a2) { return dot(b.b, float3(a0, a1, a2)); }
float2 interpolate(Barycentrics b, float2 a0, float2 a1, float2 a2) { return a0 * b.b.x + a1 * b.b.y + a2 * b.b.z; }
float3 interpolate(Barycentrics b, float3 a0, float3 a1, float3 a2) { return a0 * b.b.x + a1 * b.b.y + a2 * b.b.z; }

// An attribute's change one pixel right (ddx) and down (ddy): for texture gradients.
float2 interpolate_ddx(Barycentrics b, float2 a0, float2 a1, float2 a2) { return a0 * b.ddx.x + a1 * b.ddx.y + a2 * b.ddx.z; }
float2 interpolate_ddy(Barycentrics b, float2 a0, float2 a1, float2 a2) { return a0 * b.ddy.x + a1 * b.ddy.y + a2 * b.ddy.z; }
