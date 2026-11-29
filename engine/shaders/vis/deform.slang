// Replayable deformation (PIPELINE.md, Frame; PLAN.md, Render pipeline: "every deformation is a
// deterministic Slang function of time and IDs"). deform_vertex is pure: the same vertex,
// instance, material and time give the same position, so the mesh shader (draw.slang), the
// resolve's triangle fetch (visibility.slang: its barycentrics match what was rasterised) and
// last frame's position for the motion vectors (resolve.slang, at last frame's time) agree.
//
// Foliage wind: a sway along the wind (and a third of it across), two sines of the time, phased
// by the instance's cell-local position and lagging up the height, growing with the square of
// the height above the instance's base up to the material's reference height (params.z, 4 m when
// 0), times params.x (meters) and the vertex colour's alpha (0 pins a vertex: a trunk's base).
// Never more than params.x meters from the rest pose: culling pads foliage bounds by that
// (cull.slang). Normals aren't bent: the sway is a few degrees.
#pragma once
#include "scene.slang"

static const uint MODEL_FOLIAGE_DEFORM = 1;   // render::ShadingModel::foliage
static const float3 WIND_DIRECTION = float3(0.8, 0.6, 0.0);

// The vertex's mesh-space position `p` moved by its material's deformation at `time` (seconds).
float3 deform_vertex(float3 p, VisVertex v, Instance inst, GpuMaterial m, float time) {
    if ((m.textures.w & 0xFF) != MODEL_FOLIAGE_DEFORM || m.params.x == 0.0) {
        return p;
    }
    float3 scale = inst.scale_cell.xyz;
    float reference = m.params.z > 0.0 ? m.params.z : 4.0;
    float h = max(p.z * scale.z, 0.0);
    float k = saturate(h / reference);
    float weight = k * k * vertex_color(v).a * m.params.x;
    float3 base = inst.pos_emissive.xyz;
    float phase = frac(sin(dot(base, float3(12.9898, 78.233, 37.719))) * 43758.5453) * 6.2831853 + h * 0.35;
    float along = 0.65 * sin(time * 1.7 + phase) + 0.35 * sin(time * 3.9 + phase * 1.3);
    float across = 0.3 * sin(time * 2.3 + phase * 0.7);
    // |along * wind + across * side| <= sqrt(1 + 0.09) < 1.05: times 0.95 stays within weight.
    float3 wind = normalize(WIND_DIRECTION);
    float3 side = float3(-wind.y, wind.x, 0.0);
    float3 offset = (wind * along + side * across) * (0.95 * weight);
    return p + unrotate_by(inst.rot, offset) / scale;
}
