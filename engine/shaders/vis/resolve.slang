// The resolve (render_vk/vis/resolve.ctx): per pixel, the visibility buffer's triangle and
// barycentrics (visibility.slang), then shading into the HDR target. The shading is the forward
// path's (mesh.slang's fragment shader, sky.slang's where nothing was drawn), so both paths give
// the same picture; step 3 replaces `shade_surface` with the material library and deferred
// lighting and keeps the rest. Debug views (VisFrame.counts.w) colour by meshlet, instance,
// triangle, depth or the phase that drew the pixel.
#include "visibility.slang"

// What the forward path's vertex shader passes on, interpolated at the pixel.
struct Surface {
    float3 rel;             // render-space position
    float3 normal;          // not normalized
    float3 albedo;          // linear vertex colour times the tint
    float emissive;
};

Surface interpolate_surface(VisTriangle t, Barycentrics b) {
    float3 scale = t.inst.scale_cell.xyz;
    float3 n[3];
    float3 albedo[3];
    for (uint k = 0; k < 3; k++) {
        n[k] = normalize(rotate_by(t.inst.rot, vertex_normal(t.v[k]) / scale));
        albedo[k] = srgb_to_linear(vertex_color(t.v[k]).rgb) * t.inst.tint.rgb;
    }
    Surface s;
    s.rel = interpolate(b, t.p[0], t.p[1], t.p[2]);
    s.normal = interpolate(b, n[0], n[1], n[2]);
    s.albedo = interpolate(b, albedo[0], albedo[1], albedo[2]);
    s.emissive = t.inst.pos_emissive.w;
    return s;
}

// The forward path's mesh fragment shader (mesh.slang).
float3 shade_surface(Surface s) {
    float3 n = normalize(s.normal);
    float dist = length(s.rel);
    float3 view = -s.rel / max(dist, 0.0001);
    float3 c = shade(s.albedo, s.rel, n, view) + s.albedo * s.emissive;
    float fog = fog_coverage(s.rel);
    return lerp(c, fog_tint(-view), fog);
}

// The forward path's sky fragment shader (sky.slang), at the pixel's centre.
float3 shade_sky(float2 pixel) {
    float2 ndc = pixel / g.screen.xy * 2.0 - 1.0;
    float3 dir = g.cam_fwd.xyz
        + g.cam_right.xyz * (ndc.x / g.cam_right.w)
        - g.cam_up.xyz * (ndc.y / g.cam_up.w);
    float3 c = sky_radiance(normalize(dir));
    if (g.sun_screen.w > 0.5) {
        float d = length(pixel - g.sun_screen.xy);
        float r = g.sun_screen.z;
        float disc = 1.0 - smoothstep(r - 1.0, r + 1.0, d);
        float fog = fog_coverage(normalize(dir) * g.cam_params.x);
        c += g.sun_color.rgb * g.sun_dir.w * disc * 40.0 * (1.0 - g.cam_params.w) * (1.0 - 0.7 * fog);
    }
    return c;
}

float3 hash_color(uint x) {
    x ^= x >> 16;
    x *= 0x7FEB352D;
    x ^= x >> 15;
    x *= 0x846CA68B;
    x ^= x >> 16;
    return float3(x & 0xFF, (x >> 8) & 0xFF, (x >> 16) & 0xFF) / 255.0 * 0.8 + 0.2;
}

// A debug view's colour, lit a little by the sun's direction so shapes read; divided by the
// exposure, which the tonemap applies.
float3 shade_debug(uint view, VisTriangle t, Surface s, uint2 pixel) {
    float3 n = normalize(s.normal);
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
    return c * light * 0.6 / max(g.sky_horizon.w, 0.0001);
}

[shader("compute")]
[numthreads(8, 8, 1)]
void cs_main(uint3 id : SV_DispatchThreadID) {
    if (id.x >= uint(g.screen.x) || id.y >= uint(g.screen.y)) {
        return;
    }
    uint vid = id_image.Load(int3(id.xy, 0));
    float2 pixel = float2(id.xy) + 0.5;
    uint view = vf.counts.w;
    float3 c;
    if (vid == NO_ID) {
        c = view == DEBUG_NONE ? shade_sky(pixel) : float3(0.02, 0.02, 0.03) / max(g.sky_horizon.w, 0.0001);
    } else {
        VisTriangle t = fetch_triangle(vid);
        Barycentrics b = compute_barycentrics(project(t.p[0]), project(t.p[1]), project(t.p[2]), pixel, g.screen.xy);
        Surface s = interpolate_surface(t, b);
        c = view == DEBUG_NONE ? shade_surface(s) : shade_debug(view, t, s, id.xy);
    }
    hdr_out[id.xy] = float4(c, 1.0);
}
