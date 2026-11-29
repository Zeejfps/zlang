// How a surface point is lit: one implementation, called by the deferred lighting (lighting.slang)
// for the G-buffer's pixels and by the transparent pass (transparent.slang) for glass. The sun
// (sun_shadow.slang's visibility, through the atmosphere's light), the light grid's point lights
// (lights.slang) with ray-traced shadows for a budget of the most important (find_light_shadow),
// the indirect light (the deferred lighting's: GI's final gather, given; the transparents': the
// ambient, ambient.slang), each through the shading model's response (shading.slang).
//   gather_light      the light leaving the point toward the viewer, split into its diffuse and
//                     specular parts (glass weighs the diffuse by its opacity)
//   shade_point       their sum plus the emission; an unlit model's albedo and emission
//   find_camera_ray   the view ray through a pixel: the view direction (a viewmodel's pixel is
//                     lit at its unwarped place but seen along its own ray: viewmodel.slang)
#pragma once
#include "scene.slang"
#include "lights.slang"
#include "shading.slang"
#include "sun_shadow.slang"
#include "ambient.slang"

// Point lights a pixel can trace shadow rays toward (VisFrame.rt.y, at most this).
static const uint MAX_LIGHT_SHADOWS = 8;
// Within this share of the first unshadowed light's importance, a shadowed light's shadow fades
// out, so a light leaving the budget's ranks loses its shadow smoothly (no pop).
static const float LIGHT_SHADOW_FADE = 0.5;
// A shadow ray toward a point light stops this short of it (m): the light's own fitting.
static const float LIGHT_CLEARANCE = 0.02;

float find_luminance(float3 c) {
    return dot(c, float3(0.2126, 0.7152, 0.0722));
}

// The camera's ray through `pixel` (pixels from the top-left), unit.
float3 find_camera_ray(float2 pixel) {
    float2 ndc = find_pixel_ndc(pixel);
    return normalize(g.cam_fwd.xyz + g.cam_right.xyz * (ndc.x / g.cam_right.w) - g.cam_up.xyz * (ndc.y / g.cam_up.w));
}

// How much a point light matters at the surface, to rank it for a shadow ray: its luminance
// there, times n.l (foliage: lit from either side). 0 out of reach or facing away.
float find_light_importance(Surface s, float3 p, PointLight pl) {
    float3 to = pl.pos_radius.xyz - p;
    float d2 = dot(to, to);
    float radius = pl.pos_radius.w;
    if (d2 >= radius * radius) {
        return 0.0;
    }
    float3 ld = to * rsqrt(max(d2, 1e-8));
    float facing = s.model == MODEL_FOLIAGE ? abs(dot(s.normal, ld)) : saturate(dot(s.normal, ld));
    return find_luminance(pl.color.rgb) * find_attenuation(d2, radius) * facing;
}

// A point light's shadow at `r`: 1 lit, 0 shadowed. `importance` is its find_light_importance,
// `cut` the largest importance the budget leaves unshadowed: a light near it fades from its
// traced shadow to none (LIGHT_SHADOW_FADE), so shadows don't pop as lights swap ranks.
float find_light_shadow(ShadowReceiver r, PointLight pl, float importance, float cut) {
    if (pl.color.w < 0.5 || importance <= cut || importance <= 0.0) {
        return 1.0;
    }
    float weight = saturate((importance - cut) / (importance * LIGHT_SHADOW_FADE));
    float3 to = pl.pos_radius.xyz - r.position;
    float3 ld = normalize(to);
    float3 origin = find_shadow_origin(r, ld);
    // Toward the light's centre: a point light has no size here. Jittering the ray over a
    // flame-sized disc was tried and excluded (PIPELINE.md, TAA, Excluded): the slice's lights
    // sit inside cages and rings a few centimetres off, whose penumbrae then cover metres of
    // wall in per-pixel noise, and TAA's neighbourhood clip can't reject history under that
    // noise when the light moves (the sentinel's ring shadows trailed).
    float reach = length(pl.pos_radius.xyz - origin) - LIGHT_CLEARANCE;
    if (reach <= 0.0) {
        return 1.0;
    }
    rt_light_rays += 1;
    float lit = trace_shadow_ray_from(origin, normalize(pl.pos_radius.xyz - origin), reach, r.instance, 2.0 * r.reach);
    return lerp(1.0, lit, weight);
}

// The light leaving the surface at render-space `p` toward the viewer along `v` (unit, toward
// the viewer), whose geometric normal is `geometric`, its shadows traced from `rcv`; before the
// emission and the fog. Its indirect light is the ambient's (find_ambient: the world probes).
LitParts gather_light(Surface s, float3 p, float3 v, float3 geometric, ShadowReceiver rcv) {
    return gather_light_with(s, p, v, geometric, rcv, find_ambient(p, s.normal, v, s.roughness), true);
}

// gather_light with its indirect light given (`a`: the deferred lighting's final gather, GI's
// buffers), and the sun and the point lights left out when `direct` is false (the gi_only view).
LitParts gather_light_with(Surface s, float3 p, float3 v, float3 geometric, ShadowReceiver rcv, Ambient a, bool direct) {
    LitParts c;
    c.diffuse = float3(0.0, 0.0, 0.0);
    c.specular = float3(0.0, 0.0, 0.0);
    // The sun.
    float3 l = g.sun_dir.xyz;
    float3 sun = find_sun_light();               // through the atmosphere (atmosphere.slang)
    if (direct && g.sun_dir.w > 0.0) {
        float reach = s.model == MODEL_DEFAULT || s.model == MODEL_TERRAIN ? dot(geometric, l) : 1.0;
        if (reach > -0.2) {
            add_light(c, shade_light_parts(s, v, l, sun * find_sun_visibility(rcv)));
        }
    }
    // The point lights the grid lists here. With ray-traced shadows, the budget's most
    // important lights first: `top` keeps the largest importances (descending), one past the
    // budget, whose last is the cut.
    LightRange r = find_lights(p);
    if (!direct) {
        r.count = 0;
    }
    bool traced = (vf.rt.x & RT_LIGHT_RAY) != 0;
    uint budget = min(vf.rt.y, MAX_LIGHT_SHADOWS);
    float top[MAX_LIGHT_SHADOWS + 1];
    for (uint t = 0; t <= MAX_LIGHT_SHADOWS; t++) {
        top[t] = 0.0;
    }
    if (traced) {
        for (uint k = 0; k < r.count; k++) {
            PointLight pl = read_light(r, k);
            if (pl.color.w < 0.5) {
                continue;
            }
            float x = find_light_importance(s, p, pl);
            for (uint t = 0; t <= budget; t++) {
                if (x > top[t]) {
                    float y = top[t];
                    top[t] = x;
                    x = y;
                }
            }
        }
    }
    float cut = top[budget];
    for (uint k = 0; k < r.count; k++) {
        PointLight pl = read_light(r, k);
        float3 to = pl.pos_radius.xyz - p;
        float d2 = dot(to, to);
        float radius = pl.pos_radius.w;
        if (d2 < radius * radius) {
            float3 ld = to * rsqrt(max(d2, 1e-8));
            float lit = traced ? find_light_shadow(rcv, pl, find_light_importance(s, p, pl), cut) : 1.0;
            add_light(c, shade_light_parts(s, v, ld, pl.color.rgb * (find_attenuation(d2, radius) * lit)));
        }
    }
    // The indirect light: diffuse, and specular through the environment's BRDF.
    float nv = saturate(dot(s.normal, v));
    float3 diffuse_color = s.albedo * (1.0 - s.metallic);
    float3 specular = find_environment_brdf(find_f0(s), max(s.roughness, MIN_ROUGHNESS), nv);
    if (s.model == MODEL_SKIN) {
        specular = find_environment_brdf(find_f0(s), lerp(s.roughness, 1.0, 0.33), nv);
    }
    c.diffuse += diffuse_color * a.diffuse * s.occlusion;
    c.specular += specular * a.specular * s.occlusion;
    return c;
}

// The lit colour of the surface at `p` seen along `v` (before fog): an unlit model's albedo and
// emission; any other's light (gather_light) and emission.
float3 shade_point(Surface s, float3 p, float3 v, float3 geometric, ShadowReceiver rcv) {
    return shade_point_with(s, p, v, geometric, rcv, find_ambient(p, s.normal, v, s.roughness), true);
}

// shade_point with its indirect light given, and without the sun and point lights when `direct`
// is false (gather_light_with).
float3 shade_point_with(Surface s, float3 p, float3 v, float3 geometric, ShadowReceiver rcv, Ambient a, bool direct) {
    if (s.model == MODEL_UNLIT) {
        return s.albedo + s.emissive;
    }
    LitParts c = gather_light_with(s, p, v, geometric, rcv, a, direct);
    return c.diffuse + c.specular + s.emissive;
}
