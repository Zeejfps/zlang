// Reading the visibility buffer: what every pass that reads the ID target shares (the material
// resolve now; the RT passes after it).
//   fetch_triangle        ID -> visible meshlet -> instance, meshlet, material, triangle -> its
//                         vertices and their render-space positions, deformed (deform.slang) at
//                         this frame's time as the mesh shader drew them; a viewmodel's as drawn
//                         (warped: viewmodel.slang), whose clip positions give the barycentrics,
//                         and where it is lit (the same vertices through its world body's
//                         transform)
//   compute_barycentrics  a pixel's perspective-correct barycentrics on a triangle, and their
//                         derivatives per pixel right and down, analytic
//   interpolate           a vertex attribute at the pixel (and its derivatives)
#pragma once
#include "scene.slang"
#include "deform.slang"
#include "viewmodel.slang"

struct VisTriangle {
    uint visible_index;
    uint instance;
    uint meshlet;
    uint triangle;
    uint material;
    Instance inst;          // the instance it is lit as (a viewmodel's world body: viewmodel.slang)
    Instance drawn;         // the instance drawn (the visible list's)
    VisVertex v[3];
    uint index[3];          // the vertices' global indices (a skinned instance reads its own: scene.slang)
    float3 p[3];            // render space, deformed, where it is lit
    float4 clip[3];         // as drawn (a viewmodel's warped): the barycentrics' triangle
    bool viewmodel;
    bool back;              // drawn facing away (a double-sided material's back face)
};

VisTriangle fetch_triangle(uint id) {
    VisTriangle t;
    t.visible_index = id >> TRIANGLE_BITS;
    t.triangle = id & ((1u << TRIANGLE_BITS) - 1);
    uint2 entry = visible[t.visible_index];
    t.instance = entry.x;
    t.meshlet = entry.y;
    t.drawn = instances[entry.x];
    t.viewmodel = is_viewmodel(t.instance);
    t.inst = t.viewmodel ? instances[find_lit_instance(t.instance)] : t.drawn;
    VisMeshlet m = meshlets[entry.y];
    t.material = m.material;
    GpuMaterial mat = materials[m.material];
    uint3 local = load_triangle(m, t.triangle);
    float3 drawn[3];
    for (uint k = 0; k < 3; k++) {
        t.index[k] = meshlet_vertices[m.vertex_offset + local[k]];
        t.v[k] = fetch_vertex(t.instance, t.index[k]);
        float3 at = vertex_position(t.v[k]);
        drawn[k] = instance_position(t.drawn, deform_vertex(at, t.v[k], t.drawn, mat, vf.times.x));
        t.p[k] = drawn[k];
        if (t.viewmodel) {
            t.p[k] = instance_position(t.inst, deform_vertex(at, t.v[k], t.inst, mat, vf.times.x));
            drawn[k] = warp_viewmodel(drawn[k]);
        }
        t.clip[k] = project_jittered(drawn[k]);
    }
    // The camera (the origin) behind the drawn triangle's plane (counter-clockwise front).
    t.back = dot(cross(drawn[1] - drawn[0], drawn[2] - drawn[0]), drawn[0]) > 0.0;
    return t;
}

// The triangle's vertices where they were drawn last frame, in last frame's render space:
// deformed at last frame's time, through last frame's transform (a frame instance's
// PrevInstance row; a static's is its own), moved by the camera's motion; a viewmodel's then
// warped by last frame's camera and parameters.
void fetch_previous_positions(VisTriangle t, out float3 prev[3]) {
    GpuMaterial mat = materials[t.material];
    bool moving = t.instance >= vf.counts.y;
    PrevInstance pi = prev_instances[moving ? t.instance : 0];
    for (uint k = 0; k < 3; k++) {
        VisVertex was = fetch_previous_vertex(t.instance, t.index[k]);
        float3 p = deform_vertex(vertex_position(was), was, t.drawn, mat, vf.times.y);

        float3 at = moving ? rotate_by(pi.rot, p * pi.scale.xyz) + pi.pos.xyz : instance_position(t.drawn, p);
        prev[k] = at + vf.prev_move.xyz;
        if (t.viewmodel) {
            prev[k] = warp_previous_viewmodel(prev[k]);
        }
    }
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
float4 interpolate(Barycentrics b, float4 a0, float4 a1, float4 a2) { return a0 * b.b.x + a1 * b.b.y + a2 * b.b.z; }

// An attribute's change one pixel right (ddx) and down (ddy): for texture gradients.
float2 interpolate_ddx(Barycentrics b, float2 a0, float2 a1, float2 a2) { return a0 * b.ddx.x + a1 * b.ddx.y + a2 * b.ddx.z; }
float2 interpolate_ddy(Barycentrics b, float2 a0, float2 a1, float2 a2) { return a0 * b.ddy.x + a1 * b.ddy.y + a2 * b.ddy.z; }
float3 interpolate_ddx(Barycentrics b, float3 a0, float3 a1, float3 a2) { return a0 * b.ddx.x + a1 * b.ddx.y + a2 * b.ddx.z; }
float3 interpolate_ddy(Barycentrics b, float3 a0, float3 a1, float3 a2) { return a0 * b.ddy.x + a1 * b.ddy.y + a2 * b.ddy.z; }
