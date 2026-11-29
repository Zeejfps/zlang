// The sky light (render_vk/vis/atmosphere.ctx; PIPELINE.md, Sky): per frame, the sky-view LUT
// (sample_sky, without the sun's disc: the direct light has it) projected onto 9 SH coefficients
// over 4096 directions of a Fibonacci sphere, convolved with the clamped cosine and divided by
// pi, into the sky buffer's rows 0-8: find_sky_irradiance(n) is then the light a white Lambert
// surface facing n reflects. Rows 9 and 10 the frame's sun light (evaluate_sun_light) and the
// sky light averaged over up and down (the height fog's). One workgroup of 256 threads, 16
// directions each, summed per wave, then over the waves in order (deterministic).
#include "atmosphere.slang"

static const uint SKY_LIGHT_THREADS = 256;
static const uint SKY_LIGHT_SAMPLES = 16;       // per thread
static const uint MAX_WAVES = SKY_LIGHT_THREADS / 4;
groupshared float3 sh_shared[MAX_WAVES][9];

[shader("compute")]
[numthreads(256, 1, 1)]
void cs_main(uint3 id : SV_DispatchThreadID) {
    uint k = id.x;
    float total = float(SKY_LIGHT_THREADS * SKY_LIGHT_SAMPLES);
    float3 sum[9];
    for (uint j = 0; j < 9; j++) {
        sum[j] = 0.0;
    }
    // Thread k's samples are k, k + 256, ...: neighbouring threads, neighbouring directions.
    for (uint i = 0; i < SKY_LIGHT_SAMPLES; i++) {
        float n = float(i * SKY_LIGHT_THREADS + k);
        float z = 1.0 - (2.0 * n + 1.0) / total;
        float r = sqrt(saturate(1.0 - z * z));
        float phi = n * 2.39996323;             // the golden angle
        float3 d = float3(r * cos(phi), r * sin(phi), z);
        float3 l = sample_sky(d);
        float b[9];
        find_sh_basis(d, b);
        for (uint j = 0; j < 9; j++) {
            sum[j] += l * b[j];
        }
    }
    // Each wave's sum, then the waves' in order (a fixed order: deterministic).
    uint lanes = WaveGetLaneCount();
    uint wave = k / lanes;
    uint waves = SKY_LIGHT_THREADS / lanes;
    for (uint j = 0; j < 9; j++) {
        float3 w = WaveActiveSum(sum[j]);
        if (WaveIsFirstLane()) {
            sh_shared[wave][j] = w;
        }
    }
    GroupMemoryBarrierWithGroupSync();
    if (k < 9) {
        float3 c = 0.0;
        for (uint w = 0; w < waves; w++) {
            c += sh_shared[w][k];
        }
        sh_shared[0][k] = c;
    }
    GroupMemoryBarrierWithGroupSync();
    // Ramamoorthi and Hanrahan 2001: irradiance band l is pi, 2 pi / 3, pi / 4 times the
    // radiance's; / pi for the reflected radiance.
    if (k < 9) {
        sky_buffer[k] = float4(sh_shared[0][k] * (4.0 * ATMOSPHERE_PI / total) * find_band_factor(k), 0.0);
    } else if (k == SKY_ROW_SUN) {
        sky_buffer[k] = float4(evaluate_sun_light(), 0.0);
    } else if (k == SKY_ROW_FOG_SKY) {
        // Up and down: only bands' z terms are non-zero (b0, b2 = +-0.488603, b6 = 0.630784).
        float3 c0 = sh_shared[0][0] * (4.0 * ATMOSPHERE_PI / total);
        float3 c2 = sh_shared[0][2] * (4.0 * ATMOSPHERE_PI / total) * find_band_factor(2);
        float3 c6 = sh_shared[0][6] * (4.0 * ATMOSPHERE_PI / total) * find_band_factor(6);
        float3 base = c0 * 0.282095 + c6 * 0.630784;
        float3 up = max(base + c2 * 0.488603, 0.0);
        float3 down = max(base - c2 * 0.488603, 0.0);
        sky_buffer[k] = float4(0.5 * (up + down), 0.0);
    }
}

float find_band_factor(uint k) {
    return k == 0 ? 1.0 : k < 4 ? 2.0 / 3.0 : 0.25;
}
