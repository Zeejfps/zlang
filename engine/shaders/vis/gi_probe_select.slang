// GI's probe selection (render_vk/vis/gi.ctx, pass `gi_select`; PIPELINE.md, GI): one thread per
// world probe (clipmap cascades, then the Interior volumes' grids). A probe whose place changed
// (the clipmap scrolled over it, or the frame's Interior volumes changed) starts over: its push,
// flags and history cleared. Probes due this frame join the update list: new ones, every probe
// while settling (render::settle), and otherwise each probe once every `period` frames (cascade 0
// and the Interior volumes every half period, cascade k every 2^(k - 1); one inside geometry 8
// times as seldom, to notice the scene changing), staggered by its index. The
// list's order follows atomic appends; each probe's update depends on the probe alone, so the
// order changes nothing.
#define VIS_WRITES
#include "gi.slang"

[shader("compute")]
[numthreads(64, 1, 1)]
void cs_main(uint3 id : SV_DispatchThreadID) {
    uint probe = id.x;
    if (probe >= gf.counts.y) {
        return;
    }
    ProbePlace pl = place_probe(probe);
    ProbeState st = gi_probe_state[probe];
    if (any(st.key != pl.key)) {
        st.offset = 0.0;
        st.key = pl.key;
        st.info = uint4(0, 0, 0, 0);
        gi_probe_state[probe] = st;
    }
    uint frame = uint(gf.anchor.z);
    // Near the camera more often: cascade 0 and the Interior volumes every half period, cascade
    // k > 0 every 2^(k - 1) periods (each covers 8 times the last's volume with as many probes).
    uint period = max(gf.counts.w, 1);
    period = pl.group == 0 || pl.group >= 4 ? max(period / 2, 1u) : period << (pl.group - 1);
    bool inactive = (st.info.x & PROBE_INACTIVE) != 0;
    uint turn = (frame + probe) % (inactive ? period * 8 : period);
    bool due = st.info.y == 0 || (uint(gf.anchor.w) & GI_SETTLE) != 0 || turn == 0;
    if (!due) {
        return;
    }
    uint at;
    InterlockedAdd(gi_control[GC_PROBE_DISPATCH + 3], 1u, at);
    gi_control[GC_LIST + at] = probe;
    InterlockedMax(gi_control[GC_PROBE_DISPATCH], at + 1);
}
