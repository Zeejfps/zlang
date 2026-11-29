// The depth pyramid (render_vk/vis/pyramid.ctx): a mip chain of the farthest depth (reversed: the
// smallest value). Mip 0 is half the depth target's size, rounded up; each level half the one
// below, rounded up. A texel takes the 2 x 2 texels under it, and at a far edge whose source size
// is odd the third row or column too, so every source texel is under some texel of each level.
// One dispatch per level; push: x the level written, y, z the source's size.
#include "scene.slang"

float read_source(uint level, int2 p) {
    if (level == 0) {
        return depth_image.Load(int3(p, 0));
    }
    return pyramid.Load(int3(p, level - 1));
}

[shader("compute")]
[numthreads(8, 8, 1)]
void cs_main(uint3 id : SV_DispatchThreadID) {
    uint level = vp.args.x;
    uint2 src = vp.args.yz;
    uint2 dst = (src + 1) / 2;
    if (id.x >= dst.x || id.y >= dst.y) {
        return;
    }
    int2 first = int2(id.xy) * 2;
    int2 last = min(first + 1, int2(src) - 1);
    if (id.x == dst.x - 1 && (src.x & 1) != 0) {
        last.x = int(src.x) - 1;
    }
    if (id.y == dst.y - 1 && (src.y & 1) != 0) {
        last.y = int(src.y) - 1;
    }
    float farthest = 1.0;
    for (int y = first.y; y <= last.y; y++) {
        for (int x = first.x; x <= last.x; x++) {
            farthest = min(farthest, read_source(level, int2(x, y)));
        }
    }
    pyramid_mips[level][id.xy] = farthest;
}
