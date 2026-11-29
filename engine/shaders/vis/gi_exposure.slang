// Eye adaptation's measurement (render_vk/vis/gi.ctx, pass `exposure`; PIPELINE.md, GI, Exposure):
// with GI an interior is lit only by what really reaches it, often a hundredth of the outdoors,
// and the game's exposure (Frame.exposure: a fixed look, raised inside an Interior volume by the
// view) leaves an unmarked one like the cabin black. A histogram of the lit picture's luminance
// (log2, EXPOSURE_BINS bins over EXPOSURE_LOG_MIN..EXPOSURE_LOG_MAX) over every pixel of a grid
// of EXPOSURE_SAMPLES_Y rows (the same share of the screen at any size): each workgroup counts a
// strip in shared memory, then adds its counts into gi_control[GC_HISTOGRAM..]; the CPU reads it
// back and takes the mean log luminance between its 50th and 95th percentiles (the bright half
// without a lamp's flame or the sun's disc: adapt_exposure). Integer counts: deterministic.
#define VIS_WRITES
#include "gi.slang"

static const uint EXPOSURE_BINS = 64;
static const float EXPOSURE_LOG_MIN = -16.0;
static const float EXPOSURE_LOG_MAX = 6.0;
static const uint EXPOSURE_SAMPLES_Y = 180;
groupshared uint histogram[EXPOSURE_BINS];

[shader("compute")]
[numthreads(256, 1, 1)]
void cs_main(uint3 group : SV_GroupID, uint3 lid : SV_GroupThreadID) {
    uint t = lid.x;
    if (t < EXPOSURE_BINS) {
        histogram[t] = 0;
    }
    GroupMemoryBarrierWithGroupSync();
    uint2 size = uint2(g.screen.xy);
    uint step = max(size.y / EXPOSURE_SAMPLES_Y, 1u);
    uint across = (size.x + step - 1) / step;
    // Workgroup `group.x` takes row `group.x` of the grid.
    uint row = group.x;
    for (uint k = t; k < across; k += 256) {
        uint2 px = uint2(k * step, row * step);
        if (px.y < size.y) {
            float y = find_gi_luminance(hdr_out[px].rgb);
            float f = (log2(max(y, 1e-9)) - EXPOSURE_LOG_MIN) / (EXPOSURE_LOG_MAX - EXPOSURE_LOG_MIN);
            uint bin = uint(clamp(f * float(EXPOSURE_BINS), 0.0, float(EXPOSURE_BINS - 1)));
            InterlockedAdd(histogram[bin], 1u);
        }
    }
    GroupMemoryBarrierWithGroupSync();
    if (t < EXPOSURE_BINS && histogram[t] > 0) {
        InterlockedAdd(gi_control[GC_HISTOGRAM + t], histogram[t]);
    }
}
