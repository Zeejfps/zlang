// The compute helper's check (engine/trials/render_demo/compute_test.ctx): rvk's
// create_compute_pipeline makes a pipeline of this, a dispatch fills `values[i]` with i * 3 + 1.

[[vk::binding(0, 0)]] RWStructuredBuffer<uint> values;

[shader("compute")]
[numthreads(64, 1, 1)]
void cs_main(uint3 id : SV_DispatchThreadID) {
    values[id.x] = id.x * 3 + 1;
}
