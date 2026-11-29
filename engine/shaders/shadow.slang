// The sun's shadow map: depth only, one cascade per draw (pc.cascade), into its half of the atlas.
#include "common.slang"

struct VsIn {
    [[vk::location(0)]] float3 pos : POSITION;
    [[vk::location(1)]] float3 normal : NORMAL;
    [[vk::location(2)]] float4 color : COLOR;
};

[shader("vertex")]
float4 vs_main(VsIn v) : SV_Position {
    Instance inst = instances[pc.instance];
    float3 ls = shadow_space(pc.cascade, instance_position(inst, v.pos));
    return float4(ls, 1.0);
}
