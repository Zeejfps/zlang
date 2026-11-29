// How a lit point answers one light, by shading model (render::ShadingModel): the deferred
// lighting's and the transparents' (through surface_lighting.slang). Units: a light's `radiance` is what a white
// Lambert surface facing it reflects (the convention the looks were tuned in: diffuse = albedo x
// light x n.l), so the specular lobe is the GGX BRDF x pi.
//   default, terrain   Lambert + GGX (Smith height-correlated visibility, Schlick Fresnel), F0
//                      0.04 for dielectrics, the albedo for metals
//   foliage            default, plus light through the leaf: albedo x translucency x the
//                      light's reach on the back (two-sided)
//   skin               wrapped diffuse ((n.l + w) / (1 + w)^2, w the material's wrap) and a
//                      softer specular (roughness raised a third of the way to 1, F0 0.028);
//                      the subsurface-scattering post pass is excluded (PIPELINE.md)
//   unlit              no light: the lighting pass shows albedo + emission
#pragma once
#include "material.slang"

static const float PI = 3.14159265;
static const float MIN_ROUGHNESS = 0.045;     // a perfect mirror's highlight of a point sun is one sample

float3 fresnel_schlick(float3 f0, float vh) {
    float k = pow(1.0 - saturate(vh), 5.0);
    return f0 + (1.0 - f0) * k;
}

// GGX specular x pi, times n.l: the reflected share of a light from `l`.
float3 find_specular(float3 n, float3 v, float3 l, float roughness, float3 f0) {
    float nl = saturate(dot(n, l));
    if (nl <= 0.0) {
        return float3(0.0, 0.0, 0.0);
    }
    float nv = max(dot(n, v), 1e-4);
    float3 h = normalize(l + v);
    float nh = saturate(dot(n, h));
    float a = max(roughness, MIN_ROUGHNESS);
    a = a * a;
    float a2 = a * a;
    float d = nh * nh * (a2 - 1.0) + 1.0;
    float dist = a2 / (PI * d * d);
    float vis = 0.5 / (nl * sqrt(nv * nv * (1.0 - a2) + a2) + nv * sqrt(nl * nl * (1.0 - a2) + a2));
    return fresnel_schlick(f0, dot(v, h)) * (dist * vis * PI * nl);
}

// The reflectance at normal incidence.
float3 find_f0(Surface s) {
    float dielectric = s.model == MODEL_SKIN ? 0.028 : 0.04;
    return lerp(float3(dielectric, dielectric, dielectric), s.albedo, s.metallic);
}

// Light leaving a surface, in two parts: the diffuse (and translucent) and the specular.
struct LitParts {
    float3 diffuse;
    float3 specular;
};

void add_light(inout LitParts c, LitParts x) {
    c.diffuse += x.diffuse;
    c.specular += x.specular;
}

// The light leaving the surface toward `v` from a light of `radiance` along `l` (unit, toward
// the light), by part.
LitParts shade_light_parts(Surface s, float3 v, float3 l, float3 radiance) {
    float3 n = s.normal;
    float nl = dot(n, l);
    float3 diffuse_color = s.albedo * (1.0 - s.metallic);
    LitParts c;
    if (s.model == MODEL_SKIN) {
        float w = s.param;
        float wrap = saturate((nl + w) / ((1.0 + w) * (1.0 + w)));
        float rough = lerp(s.roughness, 1.0, 0.33);
        c.diffuse = diffuse_color * wrap;
        c.specular = find_specular(n, v, l, rough, find_f0(s));
    } else if (s.model == MODEL_FOLIAGE) {
        float through = saturate(-nl) * s.param;
        c.diffuse = diffuse_color * (saturate(nl) + through);
        c.specular = find_specular(n, v, l, s.roughness, find_f0(s));
    } else {
        // MODEL_DEFAULT and MODEL_TERRAIN (the terrain step's own model shades as default).
        c.diffuse = diffuse_color * saturate(nl);
        c.specular = find_specular(n, v, l, s.roughness, find_f0(s));
    }
    c.diffuse *= radiance;
    c.specular *= radiance;
    return c;
}

// Both parts together.
float3 shade_light(Surface s, float3 v, float3 l, float3 radiance) {
    LitParts c = shade_light_parts(s, v, l, radiance);
    return c.diffuse + c.specular;
}

// The environment's split-sum BRDF, analytic (Karis's fit for mobile): what share of the
// ambient specular a surface reflects toward a viewer at n.v.
float3 find_environment_brdf(float3 f0, float roughness, float nv) {
    const float4 c0 = float4(-1.0, -0.0275, -0.572, 0.022);
    const float4 c1 = float4(1.0, 0.0425, 1.04, -0.04);
    float4 r = roughness * c0 + c1;
    float a004 = min(r.x * r.x, exp2(-9.28 * nv)) * r.x + r.y;
    float2 ab = float2(-1.04, 1.04) * a004 + r.zw;
    return f0 * ab.x + ab.y;
}
