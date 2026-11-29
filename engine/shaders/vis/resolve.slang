// The material resolve (render_vk/vis/resolve.ctx; PIPELINE.md, Frame): per pixel, the visibility
// buffer's triangle (deformed as drawn) and its barycentrics with their screen derivatives
// (visibility.slang), the vertex attributes interpolated, the material library
// (material.slang) -> the thin G-buffer. Also the motion vector: where the point was last frame
// (last frame's transform and deformation time, last frame's camera; a viewmodel warped by last
// frame's camera, viewmodel.slang) minus where it is; for the sky, the camera's turn alone. A
// viewmodel's surface is its unwarped place (where it is lit). Debug views that come from the
// triangle (meshlets, instances,
// triangles, depth, phases) are written as the albedo; the mip view's level into the motion
// target.
#include "visibility.slang"
#include "material.slang"

float3 hash_color(uint x) {
    x ^= x >> 16;
    x *= 0x7FEB352D;
    x ^= x >> 15;
    x *= 0x846CA68B;
    x ^= x >> 16;
    return float3(x & 0xFF, (x >> 8) & 0xFF, (x >> 16) & 0xFF) / 255.0 * 0.8 + 0.2;
}

// A render-space point of last frame's render space -> last frame's screen uv (0..1).
float2 project_previous(float3 p) {
    float x = dot(p, vf.prev_right.xyz) * vf.prev_right.w;
    float y = -dot(p, vf.prev_up.xyz) * vf.prev_up.w;
    float d = dot(p, vf.prev_fwd.xyz);
    return float2(x, y) / d * 0.5 + 0.5;
}

// The view ray through `pixel`'s centre as sampled this frame (jittered; render space, not unit).
float3 find_view_ray(float2 pixel) {
    float2 ndc = find_pixel_ndc(pixel);
    return g.cam_fwd.xyz + g.cam_right.xyz * (ndc.x / g.cam_right.w) - g.cam_up.xyz * (ndc.y / g.cam_up.w);
}

// A debug view drawn from the triangle, lit a little by a fixed direction so shapes read.
float3 find_triangle_debug(uint view, VisTriangle t, float3 n, uint2 pixel) {
    float light = 0.45 + 0.55 * saturate(dot(n, normalize(float3(0.3, 0.4, 0.85))));
    float3 c;
    if (view == DEBUG_MESHLETS) {
        c = hash_color(t.instance * 0x9E3779B9 + t.meshlet);
    } else if (view == DEBUG_INSTANCES) {
        c = hash_color(t.instance + 1);
    } else if (view == DEBUG_TRIANGLES) {
        c = hash_color((t.instance * 0x9E3779B9 + t.meshlet) * 131 + t.triangle);
    } else if (view == DEBUG_DEPTH) {
        float z = depth_image.Load(int3(pixel, 0));
        float n0 = g.cam_fwd.w;
        float f = g.cam_params.x;
        float d = n0 * f / (z * (f - n0) + n0);
        c = float3(1.0 - saturate(log2(d / n0) / log2(f / n0)));
        light = 1.0;
    } else {
        // DEBUG_PHASES: phase 1's occluders blue, phase 1's others green, phase 2 red.
        if (t.visible_index < vf.regions.y) {
            c = float3(0.15, 0.35, 1.0);
        } else if (t.visible_index < vf.regions.z) {
            c = float3(0.2, 0.9, 0.25);
        } else {
            c = float3(1.0, 0.2, 0.1);
        }
    }
    return c * light * 0.8;
}

[shader("compute")]
[numthreads(8, 8, 1)]
void cs_main(uint3 id : SV_DispatchThreadID) {
    if (id.x >= uint(g.screen.x) || id.y >= uint(g.screen.y)) {
        return;
    }
    uint2 px = id.xy;
    float2 pixel = float2(px) + 0.5;
    // Where the pixel's sample lies without the jitter: motion vectors describe motion alone.
    float2 uv = pixel / g.screen.xy - vf.jitter.xy * 0.5;
    uint vid = id_image.Load(int3(px, 0));
    uint view = vf.counts.w;
    if (vid == NO_ID) {
        // The sky: only the camera's turn moves it; at the far plane in either view.
        float3 dir = find_view_ray(pixel);
        gb_motion[px] = float4(project_previous(dir) - uv, vf.prev_move.w, 0.0);
        return;
    }
    VisTriangle t = fetch_triangle(vid);
    Barycentrics b = compute_barycentrics(t.clip[0], t.clip[1], t.clip[2], pixel, g.screen.xy);

    MaterialInputs i;
    i.position = interpolate(b, t.p[0], t.p[1], t.p[2]);
    i.position_ddx = interpolate_ddx(b, t.p[0], t.p[1], t.p[2]);
    i.position_ddy = interpolate_ddy(b, t.p[0], t.p[1], t.p[2]);
    float3 geometric = normalize(cross(t.p[1] - t.p[0], t.p[2] - t.p[0]));
    float3 scale = t.inst.scale_cell.xyz;
    float3 n[3];
    float2 uvs[3];
    float4 colors[3];
    for (uint k = 0; k < 3; k++) {
        n[k] = normalize(rotate_by(t.inst.rot, vertex_normal(t.v[k]) / scale));
        uvs[k] = vertex_uv(t.v[k]);
        float4 c = vertex_color(t.v[k]);
        colors[k] = float4(srgb_to_linear(c.rgb), c.a);
    }
    float3 normal = normalize(interpolate(b, n[0], n[1], n[2]));
    // A back face (only drawn for a double-sided material): lit as the side seen. Facing as
    // drawn (a viewmodel's lit place is elsewhere: its world body).
    if (t.back) {
        geometric = -geometric;
        normal = -normal;
    }
    i.geometric_normal = geometric;
    i.normal = normal;
    i.uv = interpolate(b, uvs[0], uvs[1], uvs[2]);
    i.uv_ddx = interpolate_ddx(b, uvs[0], uvs[1], uvs[2]);
    i.uv_ddy = interpolate_ddy(b, uvs[0], uvs[1], uvs[2]);
    i.vertex_color = interpolate(b, colors[0], colors[1], colors[2]);
    i.tint = t.inst.tint.rgb;
    i.emissive_scale = t.inst.pos_emissive.w;
    i.material = t.material;

    Surface s = evaluate_material(i);

    // Where the point was last frame.
    float3 prev[3];
    fetch_previous_positions(t, prev);
    float3 was = interpolate(b, prev[0], prev[1], prev[2]);
    float2 motion = project_previous(was) - uv;
    float prev_depth = dot(was, vf.prev_fwd.xyz);

    if (is_resolve_debug_view(view)) {
        s.albedo = find_triangle_debug(view, t, geometric, px);
    } else if (view == DEBUG_MIP) {
        motion = float2(find_color_lod(i), 0.0);
    }
    gb_albedo[px] = float4(linear_to_srgb(saturate(s.albedo)), saturate(s.occlusion));
    gb_normal[px] = float4(encode_octahedral(s.normal) * 0.5 + 0.5, encode_octahedral(geometric) * 0.5 + 0.5);
    gb_material[px] = float4(saturate(s.roughness), saturate(s.metallic), float(s.model) / 255.0, saturate(s.param));
    gb_emissive[px] = max(s.emissive, 0.0);
    gb_motion[px] = float4(motion, prev_depth, 0.0);
}
