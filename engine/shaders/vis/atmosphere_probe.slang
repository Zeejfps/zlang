// The atmosphere's numeric checks (render_vk/vis/atmosphere.ctx's probe_atmosphere; render_demo
// --check-atmosphere): one thread evaluates the functions other passes call and scans every LUT
// texel, into the sky buffer from PROBE_FIRST (rows as PROBE_* below), which the CPU reads back.
#include "atmosphere.slang"

static const uint PROBE_ZENITH = 0;             // find_transmittance at the ground, straight up
static const uint PROBE_ANGLES = 1;             // 91 rows: the same at zenith angles 0..90 degrees
static const uint PROBE_MS_MIN = 92;            // the multiple-scattering LUT's least texel (rgb)
static const uint PROBE_MS_MAX = 93;
static const uint PROBE_BAD = 94;               // NaN, infinite or negative texels: transmittance, ms, sky view, aerial
static const uint PROBE_SKY_ZENITH = 95;        // sample_sky straight up
static const uint PROBE_SKY_HORIZON = 96;       // sample_sky 1 degree up, the mean of 32 azimuths
static const uint PROBE_SUN_LIGHT = 97;         // find_sun_light
static const uint PROBE_SUN_TRANSMITTANCE = 98; // find_sun_transmittance
static const uint PROBE_IRRADIANCE_UP = 99;     // find_sky_irradiance straight up
static const uint PROBE_SKY_MIN = 100;          // the sky-view LUT's least and largest texels
static const uint PROBE_SKY_MAX = 101;
static const uint PROBE_AERIAL_MIN = 102;       // the aerial volume's (rgba)
static const uint PROBE_AERIAL_MAX = 103;

bool is_bad(float4 v) {
    return any(isnan(v)) || any(isinf(v)) || any(v < 0.0);
}

void write_probe(uint row, float4 v) {
    sky_buffer[PROBE_FIRST + row] = v;
}

[shader("compute")]
[numthreads(1, 1, 1)]
void cs_main(uint3 id : SV_DispatchThreadID) {
    float bottom = find_bottom_radius();
    write_probe(PROBE_ZENITH, float4(find_transmittance(bottom, 1.0), 0.0));
    for (uint a = 0; a <= 90; a++) {
        float angle = float(a) * ATMOSPHERE_PI / 180.0;
        write_probe(PROBE_ANGLES + a, float4(find_transmittance(bottom, cos(angle)), float(a)));
    }
    float4 bad = 0.0;
    for (uint y = 0; y < uint(TRANSMITTANCE_HEIGHT); y++) {
        for (uint x = 0; x < uint(TRANSMITTANCE_WIDTH); x++) {
            bad.x += is_bad(transmittance_lut.Load(int3(x, y, 0))) ? 1.0 : 0.0;
        }
    }
    float3 ms_min = 1e30;
    float3 ms_max = -1e30;
    for (uint y = 0; y < uint(MULTISCATTER_SIZE); y++) {
        for (uint x = 0; x < uint(MULTISCATTER_SIZE); x++) {
            float4 v = multiscatter_lut.Load(int3(x, y, 0));
            bad.y += is_bad(v) ? 1.0 : 0.0;
            ms_min = min(ms_min, v.rgb);
            ms_max = max(ms_max, v.rgb);
        }
    }
    float3 sky_min = 1e30;
    float3 sky_max = -1e30;
    for (uint y = 0; y < uint(SKY_VIEW_HEIGHT); y++) {
        for (uint x = 0; x < uint(SKY_VIEW_WIDTH); x++) {
            float4 v = sky_view_lut.Load(int3(x, y, 0));
            bad.z += is_bad(v) ? 1.0 : 0.0;
            sky_min = min(sky_min, v.rgb);
            sky_max = max(sky_max, v.rgb);
        }
    }
    float4 ap_min = 1e30;
    float4 ap_max = -1e30;
    for (uint z = 0; z < uint(AERIAL_SIZE); z++) {
        for (uint y = 0; y < uint(AERIAL_SIZE); y++) {
            for (uint x = 0; x < uint(AERIAL_SIZE); x++) {
                float4 v = aerial_volume.Load(int4(x, y, z, 0));
                bad.w += is_bad(v) ? 1.0 : 0.0;
                ap_min = min(ap_min, v);
                ap_max = max(ap_max, v);
            }
        }
    }
    write_probe(PROBE_MS_MIN, float4(ms_min, 0.0));
    write_probe(PROBE_MS_MAX, float4(ms_max, 0.0));
    write_probe(PROBE_BAD, bad);
    write_probe(PROBE_SKY_ZENITH, float4(sample_sky(float3(0.0, 0.0, 1.0)), 0.0));
    float3 horizon = 0.0;
    float up = sin(ATMOSPHERE_PI / 180.0);
    for (uint k = 0; k < 32; k++) {
        float phi = float(k) * 2.0 * ATMOSPHERE_PI / 32.0;
        float r = sqrt(1.0 - up * up);
        horizon += sample_sky(float3(r * cos(phi), r * sin(phi), up));
    }
    write_probe(PROBE_SKY_HORIZON, float4(horizon / 32.0, 0.0));
    write_probe(PROBE_SUN_LIGHT, float4(find_sun_light(), 0.0));
    write_probe(PROBE_SUN_TRANSMITTANCE, float4(find_sun_transmittance(), 0.0));
    write_probe(PROBE_IRRADIANCE_UP, float4(find_sky_irradiance(float3(0.0, 0.0, 1.0)), 0.0));
    write_probe(PROBE_SKY_MIN, float4(sky_min, 0.0));
    write_probe(PROBE_SKY_MAX, float4(sky_max, 0.0));
    write_probe(PROBE_AERIAL_MIN, ap_min);
    write_probe(PROBE_AERIAL_MAX, ap_max);
}
