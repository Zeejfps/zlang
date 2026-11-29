// The viewmodel rule (PIPELINE.md, Viewmodel; PLAN.md, Render pipeline): an instance flagged
// INSTANCE_VIEWMODEL is drawn in the same visibility buffer as the world, warped in view space
// by warp_view, the one function every pass that positions its vertices calls: the cull's
// bounds, the meshlet draw's mesh shader, the resolve's triangle fetch (its barycentrics come
// from the warped triangle), last frame's position for the motion vectors (warped by last
// frame's camera and parameters), and the transparent pass's mesh shader.
//
// The warp, in the camera's basis (x right, y up, d forward; render space has the camera at the
// origin): (x, y, d) -> s (f x, f y, d), with f = tan(fov / 2) / tan(fov_viewmodel / 2) and s
// the depth scale (VisFrame.viewmodel: render::Frame.viewmodel). Its picture is the instance
// seen through the viewmodel's own field of view (a screen position x f / d is x f s / (d s));
// every point is s times nearer, so a model placed within d of the eye draws within s d, in
// front of anything the camera touches. Linear with a positive determinant (f^2 s^3): triangles
// stay triangles, their facing toward the camera is kept, an affine combination of warped points
// is the warp of the same combination: barycentrics found on the warped triangle are those of
// the unwarped one, and so of the same triangle anywhere else (its world body, below).
//
// Lighting uses its world body: the frame's INSTANCE_HIDDEN instance of the same mesh (in the RT
// scene, never drawn), which the backend links to it (instance_info.z = its row + 1:
// render_vk/vis/vis.ctx's link_viewmodels). A viewmodel pixel's point is the same mesh point
// (the same barycentrics on the same triangle) through the body's transform: so the light grid,
// the shadow rays (which start on the body's very triangle, as on any drawn surface) and the
// ambient see where the carried thing really is, while the picture shows it where the view put
// it. Without a body, its own transform's place (unwarped). The view direction is the pixel's
// own ray (what the viewer sees).
#pragma once
#include "scene.slang"

static const uint INSTANCE_VIEWMODEL = 2;     // render_vk/vis/scene.ctx's INSTANCE_* flags
static const uint INSTANCE_HIDDEN = 4;

bool is_viewmodel(uint instance) {
    return (instance_info[instance].y & INSTANCE_VIEWMODEL) != 0;
}

bool is_hidden(uint instance) {
    return (instance_info[instance].y & INSTANCE_HIDDEN) != 0;
}

// Render-space `p` warped in the view whose right and up are `right` and `up`: fov scale `f`,
// depth scale `s`.
float3 warp_view(float3 p, float3 right, float3 up, float f, float s) {
    float3 lateral = right * dot(p, right) + up * dot(p, up);
    return (p + lateral * (f - 1.0)) * s;
}

// This frame's warp.
float3 warp_viewmodel(float3 p) {
    return warp_view(p, g.cam_right.xyz, g.cam_up.xyz, vf.viewmodel.x, vf.viewmodel.y);
}

// Last frame's warp, of a point in last frame's render space (its camera, its parameters).
float3 warp_previous_viewmodel(float3 p) {
    return warp_view(p, vf.prev_right.xyz, vf.prev_up.xyz, vf.viewmodel.z, vf.viewmodel.w);
}

// The largest factor the warp scales a length by: a bounding sphere's radius grows by it.
float find_viewmodel_scale() {
    return max(vf.viewmodel.x, 1.0) * vf.viewmodel.y;
}

// The instance a viewmodel instance is lit as: its world body, else itself (any other: itself).
uint find_lit_instance(uint instance) {
    uint z = instance_info[instance].z;
    return z != 0 ? z - 1 : instance;
}

// Where instance `instance`'s render-space point `p` is drawn: warped for a viewmodel.
float3 place_drawn(uint instance, float3 p) {
    return is_viewmodel(instance) ? warp_viewmodel(p) : p;
}
