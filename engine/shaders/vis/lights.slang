// The world-space clustered light grid (PLAN.md, Lighting: "one world-space clustered light grid,
// used by screen shading and GI ray hits"; render_vk/vis/lights.ctx builds it per frame on the
// CPU). Two levels of 32 x 32 x 16 cells around the camera, each anchored to the world (its
// corner a whole number of cells from the world's origin), so a light's cells don't change as
// the camera moves: level 0 of 4 m cells (128 x 128 x 64 m), level 1 of 16 m cells (512 x 512 x
// 256 m). A cell lists every light whose sphere touches it. A point takes the finest level that
// holds it; outside both, every light of the frame. Each list holds every light that reaches the
// point, so which level answers changes only the cost, never the light: nothing pops at an edge.
//   find_lights(p)        the lights that may reach render-space point p
//   read_light(r, k)      its k-th light
//   find_attenuation      a point light's windowed falloff
// Called by the deferred lighting (lighting.slang); later by forward+ and RT hit shading.
#pragma once
#include "scene.slang"

struct LightRange {
    uint first;             // into light_indices
    uint count;
    uint all;               // 1: outside the grid, every light (read_light's k is the light)
};

LightRange find_lights(float3 p) {
    uint3 dims = vf.grid_dims.xyz;
    uint per_level = dims.x * dims.y * dims.z;
    for (uint level = 0; level < 2; level++) {
        float4 grid = level == 0 ? vf.grid0 : vf.grid1;
        float3 c = floor((p - grid.xyz) / grid.w);
        if (all(c >= 0.0) && all(c < float3(dims))) {
            uint3 u = uint3(c);
            uint2 r = light_cells[level * per_level + (u.z * dims.y + u.y) * dims.x + u.x];
            LightRange range = { r.x, r.y, 0 };
            return range;
        }
    }
    LightRange every = { 0, vf.grid_dims.w, 1 };
    return every;
}

PointLight read_light(LightRange r, uint k) {
    return lights[r.all != 0 ? k : light_indices[r.first + k]];
}

// A point light's falloff at squared distance d2: inverse square (softened by 1 m^2 near the
// light) times a window that reaches 0 smoothly at the radius (the units the looks were tuned in).
float find_attenuation(float d2, float radius) {
    float d = sqrt(d2);
    float window = saturate(1.0 - pow(d / radius, 4.0));
    return window * window / (d2 + 1.0);
}
