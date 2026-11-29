// The sky's atmosphere (render step 7; engine/render_vk/PIPELINE.md, Sky): Hillaire 2020, "A
// Scalable and Production Ready Sky and Atmosphere Rendering Technique", ported from the MIT
// reference engine/third_party/skyatmosphere-183ead5/Resources/RenderSkyRayMarching.hlsl and
// RenderSkyCommon.hlsl (the ray marcher, the LUT mappings, the media and phase functions).
//
//   Copyright (c) 2020 Epic Games, Inc.
//   Permission is hereby granted, free of charge, to any person obtaining a copy of this
//   software and associated documentation files (the "Software"), to deal in the Software
//   without restriction, including without limitation the rights to use, copy, modify, merge,
//   publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons
//   to whom the Software is furnished to do so, subject to the following conditions:
//   The above copyright notice and this permission notice shall be included in all copies or
//   substantial portions of the Software.
//   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED,
//   INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR
//   PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE
//   FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR
//   OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
//   DEALINGS IN THE SOFTWARE.
//
// Planet space: kilometres, the planet's centre at the origin, Z up; the camera at (0, 0, bottom
// radius + its altitude), so a render-space direction (world axes, Z up) is a planet-space one
// and a render-space point p (metres from the camera) is camera + p / 1000.
// Radiance is the scene's unit (render/README.md): the sky-view LUT and the aerial-perspective
// volume hold it with the sun's illuminance above the atmosphere (AtmosphereFrame.sun) applied;
// the transmittance and multiple-scattering LUTs are transfer factors (illuminance 1).
//
// What other passes call (render_vk/vis/atmosphere.ctx owns the LUTs, PIPELINE.md, Sky):
//   sample_sky(dir)        the sky's radiance along a world direction (no sun disc): the
//                          sky-view LUT, one bilinear fetch. Sky pixels, the sky light, GI misses.
//   find_sun_light()       the sun's light reaching the camera's altitude (Frame.sun x the
//                          transmittance toward the sun x the interior factor); like
//                          find_sky_irradiance, valid in passes after `sky_light`
//   find_sun_disc(dir, px) the sun's disc radiance along dir (limb-darkened, its integral the
//                          sun's illuminance), px the pixel's angular size
//   find_aerial(p)         aerial perspective toward render-space point p: rgb in-scattered
//                          radiance, a transmittance (grey); c * a + rgb
//   find_sky_irradiance(n) the sky light a white Lambert surface facing n reflects (9 SH)
//   find_mean_sky_irradiance() that averaged over facing up and down (the height fog's)
#pragma once
#include "scene.slang"

static const float ATMOSPHERE_PI = 3.1415926535897932384626433832795;

// The LUTs' sizes (render_vk/vis/atmosphere.ctx's).
static const float TRANSMITTANCE_WIDTH = 256.0;
static const float TRANSMITTANCE_HEIGHT = 64.0;
static const float MULTISCATTER_SIZE = 32.0;
static const float SKY_VIEW_WIDTH = 192.0;
static const float SKY_VIEW_HEIGHT = 108.0;
static const float AERIAL_SIZE = 32.0;          // froxels a side, and slices
// The reference's: a point is kept this far (km) above the ground, so marches never start
// inside it (the camera's altitude is clamped to it by the CPU too).
static const float PLANET_RADIUS_OFFSET = 0.01;
// The sky-view LUT's ray march: samples by length, the reference's variable count (4 to 14)
// raised so the horizon's band of long rays shows no steps.
static const float SKY_VIEW_MIN_SAMPLES = 8.0;
static const float SKY_VIEW_MAX_SAMPLES = 32.0;
// The sky buffer (binding 57): SH rows, then the probe's (atmosphere_probe.slang).
static const uint SKY_LIGHT_ROWS = 9;
static const uint SKY_ROW_SUN = 9;              // find_sun_light's value this frame
static const uint SKY_ROW_FOG_SKY = 10;         // the sky light averaged over up and down (the height fog's)
static const uint PROBE_FIRST = 16;
// The f16 targets' largest value: the sun's disc is clamped to it.
static const float HALF_MAX = 60000.0;

// What the CPU writes per frame (render_vk/vis/atmosphere.ctx's AtmosphereFrame).
struct AtmosphereFrame {
    float4 rayleigh;        // rgb scattering at the ground (1/km), w density exponent (-1 / scale height, 1/km)
    float4 mie_scattering;  // rgb (1/km), w density exponent
    float4 mie_extinction;  // rgb (1/km), w phase g
    float4 mie_absorption;  // rgb (1/km), w the multiple-scattering factor
    float4 ozone;           // rgb absorption at the peak (1/km), w the lower layer's width (km)
    float4 ozone_layers;    // x, y the lower layer's linear and constant terms; z, w the upper's
    float4 ground_albedo;   // rgb, w the sun's angular radius (rad)
    float4 radii;           // x bottom, y top (km), z the camera's altitude (km), w the aerial distance scale
    float4 sun;             // rgb the sun's illuminance above the atmosphere (scene units), w 1 - interior
    float4 aerial;          // x the volume's depth (km, the far plane), y its slices' depth (km a slice), z sun scale
    float4 sun_dir;         // xyz toward the sun (unit)
};

[[vk::binding(50, 0)]] ConstantBuffer<AtmosphereFrame> atm;
[[vk::binding(51, 0)]] Texture2D<float4> transmittance_lut;
[[vk::binding(52, 0)]] Texture2D<float4> multiscatter_lut;
[[vk::binding(53, 0)]] Texture2D<float4> sky_view_lut;
[[vk::binding(54, 0)]] Texture3D<float4> aerial_volume;
// The LUT passes' targets: 0 transmittance, 1 multiple scattering, 2 sky view.
[[vk::binding(55, 0)]] [vk::image_format("rgba16f")] RWTexture2D<float4> atmosphere_out[3];
[[vk::binding(56, 0)]] [vk::image_format("rgba16f")] RWTexture3D<float4> aerial_out;
// SH of the sky light (rows 0-8), the frame's sun light and fog sky light (rows 9, 10: per-frame
// values every pixel would otherwise recompute), the probe's results from PROBE_FIRST.
[[vk::binding(57, 0)]] RWStructuredBuffer<float4> sky_buffer;

float find_bottom_radius() { return atm.radii.x; }
float find_top_radius() { return atm.radii.y; }

// The camera in planet space.
float3 find_camera_planet() { return float3(0.0, 0.0, atm.radii.x + atm.radii.z); }

// ---- the reference's helpers (Common.hlsl, RenderSkyCommon.hlsl)

// The distance from r0 along unit rd to the nearest intersection with the sphere of radius sr
// about the origin, or -1. The constant term as a product (|r0| - r)(|r0| + r): near the ground
// its difference of squares would lose most of its digits.
float intersect_sphere(float3 r0, float3 rd, float sr) {
    float len = length(r0);
    float b = 2.0 * dot(rd, r0);
    float c = (len - sr) * (len + sr);
    float delta = b * b - 4.0 * c;
    // Outside or on the sphere and moving away: no hit (on it, sqrt(b^2)'s rounding could leave
    // a positive root of a few ulps, a hit at once).
    if (delta < 0.0 || (c >= 0.0 && b >= 0.0)) {
        return -1.0;
    }
    float sol0 = (-b - sqrt(delta)) * 0.5;
    float sol1 = (-b + sqrt(delta)) * 0.5;
    // Both behind, or (unlike the reference) leaving the sphere from its surface or grazing it
    // there: no hit. The transmittance LUT's first row starts exactly on the ground.
    if (sol1 <= 0.0) {
        return -1.0;
    }
    return sol0 < 0.0 ? sol1 : sol0;
}

float to_sub_uv(float u, float resolution) { return (u + 0.5 / resolution) * (resolution / (resolution + 1.0)); }
float from_sub_uv(float u, float resolution) { return (u - 0.5 / resolution) * (resolution / (resolution - 1.0)); }

// The transmittance LUT's uv of a view height (km from the centre) and zenith cosine (Bruneton
// 2017's mapping). Unlike the reference, through the sub-texel mapping: its first column is
// exactly the zenith and its first row exactly the ground, so those values are texels, not
// blends (the numeric checks read them).
float2 find_transmittance_uv(float view_height, float cos_zenith) {
    float bottom = find_bottom_radius();
    float top = find_top_radius();
    float h = sqrt(max(0.0, (top - bottom) * (top + bottom)));
    float rho = sqrt(max(0.0, (view_height - bottom) * (view_height + bottom)));
    float discriminant = view_height * view_height * (cos_zenith * cos_zenith - 1.0) + top * top;
    float d = max(0.0, -view_height * cos_zenith + sqrt(max(discriminant, 0.0)));
    float d_min = top - view_height;
    float d_max = rho + h;
    float x_mu = (d - d_min) / max(d_max - d_min, 1e-6);
    float x_r = rho / h;
    return float2(to_sub_uv(saturate(x_mu), TRANSMITTANCE_WIDTH), to_sub_uv(saturate(x_r), TRANSMITTANCE_HEIGHT));
}

// The inverse: a texel's view height and zenith cosine.
void find_transmittance_params(float2 uv, out float view_height, out float cos_zenith) {
    float bottom = find_bottom_radius();
    float top = find_top_radius();
    float x_mu = saturate(from_sub_uv(uv.x, TRANSMITTANCE_WIDTH));
    float x_r = saturate(from_sub_uv(uv.y, TRANSMITTANCE_HEIGHT));
    float h = sqrt((top - bottom) * (top + bottom));
    float rho = h * x_r;
    // sqrt(rho^2 + bottom^2) as bottom + the difference: exactly the ground where rho is 0 (in
    // f32, bottom^2's rounding put that row's horizon ray inside the planet).
    view_height = bottom + rho * rho / (sqrt(rho * rho + bottom * bottom) + bottom);
    float d_min = top - view_height;
    float d_max = rho + h;
    float d = d_min + x_mu * (d_max - d_min);
    cos_zenith = d == 0.0 ? 1.0 : (h * h - rho * rho - d * d) / (2.0 * view_height * d);
    cos_zenith = clamp(cos_zenith, -1.0, 1.0);
}

// The transmittance from a point at view_height toward the atmosphere's top along a direction
// of zenith cosine cos_zenith (the planet ignored: callers test it).
float3 find_transmittance(float view_height, float cos_zenith) {
    return transmittance_lut.SampleLevel(samplers[2], find_transmittance_uv(view_height, cos_zenith), 0.0).rgb;
}

// The cosine of the zenith angle at which a viewer at altitude h (km) sees the horizon
// (negative): sqrt(h (2R + h)) / (R + h), without the difference of squares.
float find_horizon_cos(float altitude) {
    float bottom = find_bottom_radius();
    return -sqrt(max(altitude * (2.0 * bottom + altitude), 0.0)) / (bottom + altitude);
}

// The sky-view LUT's mapping (the reference's non-linear latitude: half the rows above the
// horizon, half below, each squeezed toward it): the zenith cosine of the view and the cosine of
// its azimuth from the sun's, at the camera's altitude.
void find_sky_view_params(float2 uv, float altitude, out float cos_zenith, out float cos_light) {
    uv = float2(from_sub_uv(uv.x, SKY_VIEW_WIDTH), from_sub_uv(uv.y, SKY_VIEW_HEIGHT));
    float cos_beta = -find_horizon_cos(altitude);
    float beta = acos(cos_beta);
    float zenith_horizon = ATMOSPHERE_PI - beta;
    if (uv.y < 0.5) {
        float coord = 1.0 - 2.0 * uv.y;
        coord = 1.0 - coord * coord;
        cos_zenith = cos(zenith_horizon * coord);
    } else {
        float coord = uv.y * 2.0 - 1.0;
        coord *= coord;
        cos_zenith = cos(zenith_horizon + beta * coord);
    }
    float coord = uv.x * uv.x;
    cos_light = -(coord * 2.0 - 1.0);
}

float2 find_sky_view_uv(bool below_horizon, float cos_zenith, float cos_light, float altitude) {
    float cos_beta = -find_horizon_cos(altitude);
    float beta = acos(cos_beta);
    float zenith_horizon = ATMOSPHERE_PI - beta;
    float2 uv;
    if (!below_horizon) {
        float coord = acos(clamp(cos_zenith, -1.0, 1.0)) / zenith_horizon;
        coord = 1.0 - sqrt(saturate(1.0 - coord));
        uv.y = coord * 0.5;
    } else {
        float coord = (acos(clamp(cos_zenith, -1.0, 1.0)) - zenith_horizon) / beta;
        coord = sqrt(saturate(coord));
        uv.y = coord * 0.5 + 0.5;
    }
    uv.x = sqrt(saturate(-cos_light * 0.5 + 0.5));
    return float2(to_sub_uv(uv.x, SKY_VIEW_WIDTH), to_sub_uv(uv.y, SKY_VIEW_HEIGHT));
}

// ---- participating media

struct Medium {
    float3 scattering;
    float3 extinction;
    float3 scattering_mie;
    float3 scattering_rayleigh;
};

// The medium at planet-space point p.
Medium sample_medium(float3 p) {
    float height = length(p) - find_bottom_radius();
    float density_mie = exp(atm.mie_scattering.w * height);
    float density_rayleigh = exp(atm.rayleigh.w * height);
    float density_ozone = saturate(height < atm.ozone.w
        ? atm.ozone_layers.x * height + atm.ozone_layers.y
        : atm.ozone_layers.z * height + atm.ozone_layers.w);
    Medium m;
    m.scattering_mie = density_mie * atm.mie_scattering.rgb;
    m.scattering_rayleigh = density_rayleigh * atm.rayleigh.rgb;
    m.scattering = m.scattering_mie + m.scattering_rayleigh;
    m.extinction = density_mie * atm.mie_extinction.rgb + m.scattering_rayleigh + density_ozone * atm.ozone.rgb;
    return m;
}

float find_rayleigh_phase(float cos_theta) {
    return 3.0 / (16.0 * ATMOSPHERE_PI) * (1.0 + cos_theta * cos_theta);
}

// Cornette-Shanks (the reference's choice for Mie).
float find_mie_phase(float g, float cos_theta) {
    float k = 3.0 / (8.0 * ATMOSPHERE_PI) * (1.0 - g * g) / (2.0 + g * g);
    return k * (1.0 + cos_theta * cos_theta) / pow(1.0 + g * g - 2.0 * g * -cos_theta, 1.5);
}

// The multiple-scattering LUT at planet-space point p, for the sun at zenith cosine cos_sun.
float3 find_multiple_scattering(float3 p, float cos_sun) {
    float2 uv = saturate(float2(cos_sun * 0.5 + 0.5, (length(p) - find_bottom_radius()) / (find_top_radius() - find_bottom_radius())));
    uv = float2(to_sub_uv(uv.x, MULTISCATTER_SIZE), to_sub_uv(uv.y, MULTISCATTER_SIZE));
    return multiscatter_lut.SampleLevel(samplers[2], uv, 0.0).rgb;
}

// ---- the ray marcher (the reference's IntegrateScatteredLuminance, without the depth buffer
// and the shadow map: the camera volume and the sky-view LUT here march to a given length)

struct Scattering {
    float3 luminance;           // in-scattered, times `illuminance`
    float3 optical_depth;
    float3 transmittance;
    float3 multiscatter_as_1;   // the multiple-scattering LUT's f_ms (Equation 7)
};

struct MarchOptions {
    bool ground;                // add the sunlit ground where the ray ends on it
    bool luminance;             // in-scattering too (false: optical depth only, the transmittance LUT)
    float samples;              // the sample count, or with max_samples the count of short rays
    float max_samples;          // > 0: the count grows to this with the length (the reference's variable count)
    bool squared;               // samples spaced by the square of their index (dense near the start)
    float segment;              // where in its segment a sample sits (the reference's 0.3; 0.5 the midpoint)
    bool mie_rayleigh_phase;    // the real phase functions (false: isotropic, for the LUTs)
    bool multiple_scattering;   // add the multiple-scattering LUT's light
    float t_max;                // a length limit (km)
    float3 illuminance;         // the sun's (1 for transfer factors)
    float3 ground_sky;          // the sky light a white ground reflects (find_sky_irradiance up; 0 in the LUTs of transfer factors)
};

Scattering integrate_scattering(float3 world_pos, float3 world_dir, float3 sun_dir, MarchOptions o) {
    Scattering result;
    result.luminance = 0.0;
    result.optical_depth = 0.0;
    result.transmittance = 1.0;
    result.multiscatter_as_1 = 0.0;
    float bottom = find_bottom_radius();
    float top = find_top_radius();
    float t_bottom = intersect_sphere(world_pos, world_dir, bottom);
    float t_top = intersect_sphere(world_pos, world_dir, top);
    float t_max = 0.0;
    if (t_bottom < 0.0) {
        if (t_top < 0.0) {
            return result;
        }
        t_max = t_top;
    } else if (t_top > 0.0) {
        t_max = min(t_top, t_bottom);
    }
    t_max = min(t_max, o.t_max);

    // The reference's fixed count put each sample 0.3 into its segment and left the last 0.7
    // of a segment out (14 % less Rayleigh depth at the zenith with its 40 samples): fixed
    // counts here take the midpoint and cover the whole length.
    float sample_count = o.samples;
    if (o.max_samples > 0.0) {
        sample_count = lerp(o.samples, o.max_samples, saturate(t_max * 0.01));
    }
    float sample_floor = max(floor(sample_count), 1.0);
    float t_max_floor = t_max * sample_floor / sample_count;

    float cos_theta = dot(sun_dir, world_dir);
    float mie_phase = find_mie_phase(atm.mie_extinction.w, -cos_theta);
    float rayleigh_phase = find_rayleigh_phase(cos_theta);
    const float uniform_phase = 1.0 / (4.0 * ATMOSPHERE_PI);

    float3 l = 0.0;
    float3 throughput = 1.0;
    float t = 0.0;
    float dt = t_max / sample_count;
    for (float s = 0.0; s < sample_count; s += 1.0) {
        if (o.squared) {
            float t0 = s / sample_floor;
            float t1 = (s + 1.0) / sample_floor;
            t0 = t_max_floor * t0 * t0;
            t1 = t1 * t1 > 1.0 ? t_max : t_max_floor * t1 * t1;
            t = t0 + (t1 - t0) * o.segment;
            dt = t1 - t0;
        } else {
            t = (s + o.segment) * dt;
        }
        float3 p = world_pos + t * world_dir;
        Medium m = sample_medium(p);
        float3 sample_depth = m.extinction * dt;
        float3 sample_transmittance = exp(-sample_depth);
        result.optical_depth += sample_depth;

        if (o.luminance) {
            float height = length(p);
            float3 up = p / height;
            float cos_sun = dot(sun_dir, up);
            float3 to_sun = find_transmittance(height, cos_sun);
            float3 phase_scattering = o.mie_rayleigh_phase
                ? m.scattering_mie * mie_phase + m.scattering_rayleigh * rayleigh_phase
                : m.scattering * uniform_phase;
            // The planet's shadow.
            float t_earth = intersect_sphere(p - PLANET_RADIUS_OFFSET * up, sun_dir, bottom);
            float earth_shadow = t_earth >= 0.0 ? 0.0 : 1.0;
            float3 multi = o.multiple_scattering ? find_multiple_scattering(p, cos_sun) * atm.mie_absorption.w : float3(0.0, 0.0, 0.0);
            float3 source = o.illuminance * (earth_shadow * to_sun * phase_scattering + multi * m.scattering);
            float3 extinction = max(m.extinction, 1e-9);
            // The power series' integral over the segment (the reference's MULTI_SCATTERING_POWER_SERIE 1).
            result.multiscatter_as_1 += throughput * (m.scattering - m.scattering * sample_transmittance) / extinction;
            // Frostbite 2015's analytic integral of the source over the segment.
            l += throughput * (source - source * sample_transmittance) / extinction;
        }
        throughput *= sample_transmittance;
    }
    if (o.luminance && o.ground && t_max == t_bottom && t_bottom > 0.0) {
        float3 p = world_pos + t_bottom * world_dir;
        float height = length(p);
        float3 up = p / height;
        float cos_sun = dot(sun_dir, up);
        float3 to_sun = find_transmittance(height, cos_sun);
        l += o.illuminance * to_sun * throughput * saturate(cos_sun) * atm.ground_albedo.rgb / ATMOSPHERE_PI;
        // Unlike the reference, the sky's light on the ground too: at a low sun it is most of the
        // ground's light, and without it the planet's ground below the horizon went black.
        l += throughput * atm.ground_albedo.rgb * o.ground_sky;
    }
    result.luminance = l;
    result.transmittance = throughput;
    return result;
}

// ---- what other passes call

// The sky's radiance along unit world direction `dir` from the camera, without the sun's disc:
// the sky-view LUT (scene units). Below the horizon: the sunlit planet ground seen through the
// air (Atmosphere.ground_albedo). Cheap: one bilinear fetch.
float3 sample_sky(float3 dir) {
    float altitude = atm.radii.z;
    float2 h = dir.xy;
    float2 sh = atm.sun_dir.xy;
    float lh = length(h);
    float ls = length(sh);
    // The azimuth from the sun's: undefined straight up or down, or with the sun at the zenith.
    float cos_light = lh > 1e-5 && ls > 1e-5 ? dot(h, sh) / (lh * ls) : 1.0;
    bool below = dir.z < find_horizon_cos(altitude);
    float2 uv = find_sky_view_uv(below, dir.z, cos_light, altitude);
    return sky_view_lut.SampleLevel(samplers[2], uv, 0.0).rgb;
}

// The transmittance from the camera toward the sun (the planet ignored).
float3 find_sun_transmittance() {
    float3 cam = find_camera_planet();
    return find_transmittance(length(cam), atm.sun_dir.z);
}

// How much of the sun's disc is above the horizon (0 set, 1 risen), its edge linear.
float find_sun_above_horizon() {
    float horizon = find_horizon_cos(atm.radii.z);
    float r = atm.ground_albedo.w;
    // The sun's centre's elevation above the horizon, in sun radii (sin ~ angle at these sizes).
    float above = (atm.sun_dir.z - horizon) / max(r, 1e-6);
    return saturate(above * 0.5 + 0.5);
}

// The sun's light reaching the camera, as the lighting multiplies it by a surface's BRDF and
// n.l (the scene's units: Frame.sun colour x intensity, as the forward path's): Frame.sun is the
// sun above the atmosphere, so this is it times sun_scale, times the transmittance toward the sun
// at the camera's altitude, times the share of its disc above the horizon, times 1 - interior.
// Evaluated once a frame by the sky light pass (find_sun_light reads it).
float3 evaluate_sun_light() {
    return g.sun_color.rgb * g.sun_dir.w * atm.aerial.z * find_sun_transmittance() * find_sun_above_horizon();
}

// evaluate_sun_light's value this frame (the sky buffer's row SKY_ROW_SUN, written by the sky
// light pass): for passes after it.
float3 find_sun_light() {
    return sky_buffer[SKY_ROW_SUN].rgb;
}

// The sky light a white Lambert surface reflects, averaged over facing up and facing down (the
// height fog's sky light; the sky buffer's row SKY_ROW_FOG_SKY). Outdoor: no interior factor.
float3 find_mean_sky_irradiance() {
    return sky_buffer[SKY_ROW_FOG_SKY].rgb;
}

// The sun's disc along unit `dir`: limb-darkened (Neckel and Labs' fit as Frostbite 2015 uses
// it, u = 1: I(mu) = mu^a, a = (0.397, 0.503, 0.652) for 680, 550, 440 nm), normalised so the
// disc's integral is the sun's illuminance at the camera (sun x transmittance): radiance =
// E (2 + a) / (2 pi r^2) mu^a. `pixel` is a pixel's angular size (rad): the edge is antialiased
// over it. 0 where the planet hides it. Clamped to the f16 target's range.
float3 find_sun_disc(float3 dir, float pixel) {
    float3 sun = atm.sun_dir.xyz;
    float c = dot(dir, sun);
    if (c <= 0.0) {
        return 0.0;
    }
    float r = atm.ground_albedo.w;
    float angle = asin(min(length(cross(dir, sun)), 1.0));
    float coverage = saturate((r - angle) / max(pixel, 1e-6) + 0.5);
    if (coverage <= 0.0 || dir.z < find_horizon_cos(atm.radii.z)) {
        return 0.0;
    }
    float x = min(angle / r, 1.0);
    float mu = sqrt(max(1.0 - x * x, 0.0));
    float3 a = float3(0.397, 0.503, 0.652);
    float3 limb = pow(max(mu, 1e-4), a);
    float3 e = atm.sun.rgb * find_sun_transmittance();
    float3 radiance = e * (2.0 + a) / (2.0 * ATMOSPHERE_PI * r * r) * limb;
    return min(radiance * coverage, HALF_MAX);
}

// Aerial perspective toward render-space point p (metres from the camera): rgb the radiance
// the air between scatters toward the camera, a its transmittance (grey, the reference's); the
// surface's colour c becomes c * a + rgb. The froxel volume (32 x 32 x 32 over the screen; slice
// depth = far plane x w^2), trilinear, with the reference's depth mapping: the first half slice
// fades to 0 at the camera. Outdoor light only: the in-scattering x (1 - interior).
float4 find_aerial(float3 p) {
    float d = length(p);
    float depth = dot(p, g.cam_fwd.xyz);
    float2 ndc = float2(dot(p, g.cam_right.xyz) * g.cam_right.w, -dot(p, g.cam_up.xyz) * g.cam_up.w) / max(depth, 1e-4);
    float2 uv = saturate(ndc * 0.5 + 0.5);
    float slice = d * 0.001 / atm.aerial.y;
    float weight = 1.0;
    if (slice < 0.5) {
        weight = saturate(slice * 2.0);
        slice = 0.5;
    }
    float w = sqrt(slice / AERIAL_SIZE);
    float4 ap = aerial_volume.SampleLevel(samplers[2], float3(uv, w), 0.0);
    float outdoor = atm.sun.w;
    float3 scattered = ap.rgb * weight * outdoor;
    float transmittance = lerp(1.0, 1.0 - ap.a * weight, outdoor);
    return float4(scattered, transmittance);
}

// The SH basis (real, bands 0-2) at unit d.
void find_sh_basis(float3 d, out float b[9]) {
    b[0] = 0.282095;
    b[1] = 0.488603 * d.y;
    b[2] = 0.488603 * d.z;
    b[3] = 0.488603 * d.x;
    b[4] = 1.092548 * d.x * d.y;
    b[5] = 1.092548 * d.y * d.z;
    b[6] = 0.315392 * (3.0 * d.z * d.z - 1.0);
    b[7] = 1.092548 * d.x * d.z;
    b[8] = 0.546274 * (d.x * d.x - d.y * d.y);
}

// The sky light a white Lambert surface facing unit n reflects (its irradiance / pi), from the
// sky light pass's 9 SH coefficients (already convolved with the clamped cosine and / pi).
float3 find_sky_irradiance(float3 n) {
    float b[9];
    find_sh_basis(n, b);
    float3 e = 0.0;
    for (uint i = 0; i < SKY_LIGHT_ROWS; i++) {
        e += sky_buffer[i].rgb * b[i];
    }
    return max(e, 0.0);
}
