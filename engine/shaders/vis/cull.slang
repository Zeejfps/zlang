// Two-phase occlusion culling (render_vk/vis/cull.ctx): instance tests, then meshlet tests, each
// against the frustum and a depth pyramid; meshlets also against their normal cone. One entry
// point; the push constant's mode picks the pass:
//   MODE_INSTANCES_1   a thread per instance: frustum; last frame's pyramid (bounds reprojected
//                      into last frame's view). Pass: its meshlets become phase-1 jobs. Fail: late.
//   MODE_INSTANCES_2   a thread per late instance: this frame's pyramid. Pass: phase-2 jobs.
//   MODE_JOBS_1/2      a workgroup per job, a thread per meshlet: frustum, cone, then the phase's
//                      pyramid; visible ones are appended to the phase's region of `visible`;
//                      phase 1's pyramid rejects become late meshlets.
//   MODE_LATE_MESHLETS a thread per late meshlet: this frame's pyramid.
// Without history (first frame, resize) phase 1 takes the occluders without a pyramid test and
// sends everything else to phase 2, which tests it against the occluders' pyramid. Phase 2's
// tests use the pyramid built from phase 1's depth, so anything visible in the final image passes
// them: the result is the same as drawing everything.
// Materials: a blend-mode material's meshlets are skipped and counted (STAT_BLEND; forward+
// draws them, render step 3b); a deforming one's bounds grow by its sway (deform.slang moves a
// vertex at most that far), and it skips the normal cone test, as a double-sided one does.
#define VIS_WRITES
#include "scene.slang"
#include "material.slang"

static const uint MODE_INSTANCES_1 = 0;
static const uint MODE_INSTANCES_2 = 1;
static const uint MODE_JOBS_1 = 2;
static const uint MODE_JOBS_2 = 3;
static const uint MODE_LATE_MESHLETS = 4;

static const uint JOB_SIZE = 64;              // meshlets per job: the workgroup size

// A camera: render space (this frame's or last frame's) to its view.
struct Eye {
    float3 right;
    float3 up;
    float3 fwd;
    float sx;               // projection x scale
    float sy;
    float near;
    float far;
};

Eye this_eye() {
    Eye e;
    e.right = g.cam_right.xyz;
    e.up = g.cam_up.xyz;
    e.fwd = g.cam_fwd.xyz;
    e.sx = g.cam_right.w;
    e.sy = g.cam_up.w;
    e.near = g.cam_fwd.w;
    e.far = g.cam_params.x;
    return e;
}

Eye last_eye() {
    Eye e;
    e.right = vf.prev_right.xyz;
    e.up = vf.prev_up.xyz;
    e.fwd = vf.prev_fwd.xyz;
    e.sx = vf.prev_right.w;
    e.sy = vf.prev_up.w;
    e.near = vf.prev_fwd.w;
    e.far = vf.prev_move.w;
    return e;
}

// A bounding sphere in render space, padded for the rounding between this test and the
// rasterizer's transform of the same vertices (1% and 1 cm: the tests stay conservative).
struct Sphere {
    float3 c;
    float r;
};

float largest_scale(Instance inst) {
    float3 s = abs(inst.scale_cell.xyz);
    return max(s.x, max(s.y, s.z));
}

Sphere place_sphere(Instance inst, float4 local) {
    Sphere s;
    s.c = instance_position(inst, local.xyz);
    s.r = local.w * largest_scale(inst) * 1.01 + 0.01;
    return s;
}

// Whether a sphere touches the view frustum: rvk::in_view's test.
bool in_frustum(Sphere s) {
    Eye e = this_eye();
    float x = dot(s.c, e.right);
    float y = dot(s.c, e.up);
    float d = dot(s.c, e.fwd);
    if (d + s.r < e.near || d - s.r > e.far) {
        return false;
    }
    float tx = 1.0 / e.sx;
    float ty = 1.0 / e.sy;
    float nx = sqrt(1.0 + tx * tx);
    if ((x - tx * d) / nx > s.r || (-x - tx * d) / nx > s.r) {
        return false;
    }
    float ny = sqrt(1.0 + ty * ty);
    if ((y - ty * d) / ny > s.r || (-y - ty * d) / ny > s.r) {
        return false;
    }
    return true;
}

// The pyramid's farthest depth (smallest, reversed) over the pixels [p0, p1): at the level where
// the rectangle spans at most 4 x 4 texels. A level-L texel covers 2^(L+1) pixels a side (and the
// odd remainder at the far edges), so the texels read cover every pixel of the rectangle.
float farthest_depth(int2 p0, int2 p1) {
    uint levels = vf.pyramid.z;
    uint level = 0;
    while (level + 1 < levels) {
        int2 t0 = p0 >> (level + 1);
        int2 t1 = (p1 - 1) >> (level + 1);
        if (t1.x - t0.x <= 3 && t1.y - t0.y <= 3) {
            break;
        }
        level++;
    }
    // Each level is half the one below, rounded up.
    uint w = vf.pyramid.x;
    uint h = vf.pyramid.y;
    for (uint k = 0; k < level; k++) {
        w = (w + 1) / 2;
        h = (h + 1) / 2;
    }
    int2 size = int2(w, h);
    int2 t0 = min(p0 >> (level + 1), size - 1);
    int2 t1 = min((p1 - 1) >> (level + 1), size - 1);
    float farthest = 1.0;
    for (int ty = t0.y; ty <= t1.y; ty++) {
        for (int tx = t0.x; tx <= t1.x; tx++) {
            farthest = min(farthest, pyramid.Load(int3(tx, ty, level)));
        }
    }
    return farthest;
}

// Whether the sphere `s` (in the render space of `e`) is behind the depth the pyramid holds over
// its screen rectangle. Its rectangle bounds the projected box around it (8 corners); its nearest
// depth is that of the point `r` nearer than its centre. A sphere crossing the near plane is never
// occluded.
bool is_occluded(Sphere s, Eye e) {
    float x = dot(s.c, e.right);
    float y = dot(s.c, e.up);
    float d = dot(s.c, e.fwd);
    float dn = d - s.r;
    if (dn <= e.near) {
        return false;
    }
    float df = d + s.r;
    // ndc x = x * sx / d; ndc y = -y * sy / d (y down).
    float2 lo = float2(min((x - s.r) / dn, (x - s.r) / df) * e.sx, min(-(y + s.r) / dn, -(y + s.r) / df) * e.sy);
    float2 hi = float2(max((x + s.r) / dn, (x + s.r) / df) * e.sx, max(-(y - s.r) / dn, -(y - s.r) / df) * e.sy);
    float2 screen = g.screen.xy;
    int2 p0 = clamp(int2(floor((lo * 0.5 + 0.5) * screen)), int2(0, 0), int2(screen));
    int2 p1 = clamp(int2(ceil((hi * 0.5 + 0.5) * screen)), int2(0, 0), int2(screen));
    if (p1.x <= p0.x || p1.y <= p0.y) {
        return true;        // no pixel centre on screen
    }
    float nearest = e.near * (e.far - dn) / ((e.far - e.near) * dn);
    return nearest < farthest_depth(p0, p1);
}

// Phase 1's test: the sphere moved into last frame's render space, against last frame's pyramid.
bool was_occluded(Sphere s) {
    Sphere t = s;
    t.c = s.c + vf.prev_move.xyz;
    return is_occluded(t, last_eye());
}

void flag_overflow(uint bit) {
    InterlockedOr(control[CTL_OVERFLOW], bit);
}

void add_stat(uint at, uint n) {
    if (n > 0) {
        InterlockedAdd(control[CTL_STATS + at], n);
    }
}

// Queues instance `i`'s meshlets as jobs of `phase` (1 or 2).
void add_jobs(uint i, VisMesh mesh, uint phase) {
    uint n = (mesh.meshlet_count + JOB_SIZE - 1) / JOB_SIZE;
    if (n == 0) {
        return;
    }
    uint counter = phase == 1 ? CTL_JOBS1 : CTL_JOBS2;
    uint first;
    InterlockedAdd(control[counter], n, first);
    if (first + n > vf.capacity.x) {
        flag_overflow(OVERFLOW_JOBS);
        return;
    }
    uint base = phase == 1 ? 0 : vf.capacity.x;
    for (uint k = 0; k < n; k++) {
        uint at = k * JOB_SIZE;
        jobs[base + first + k] = uint4(i, mesh.first_meshlet + at, min(JOB_SIZE, mesh.meshlet_count - at), 0);
    }
    InterlockedMax(control[(phase == 1 ? CTL_DISPATCH_JOBS1 : CTL_DISPATCH_JOBS2)], first + n);
    uint stat = phase == 1 ? STAT_PASS1 : STAT_PASS2;
    add_stat(stat, 1);
    add_stat(stat + 1, mesh.meshlet_count);
    add_stat(stat + 2, mesh.triangle_count);
}

void test_instance(uint i, uint phase) {
    Instance inst = instances[i];
    uint4 info = instance_info[i];
    VisMesh mesh = meshes[info.x];
    if (phase == 1) {
        add_stat(STAT_INSTANCES, 1);
        add_stat(STAT_INSTANCES + 1, mesh.meshlet_count);
        add_stat(STAT_INSTANCES + 2, mesh.triangle_count);
    }
    Sphere s = place_sphere(inst, mesh.sphere);
    if ((mesh.flags & MESH_DEFORMS) != 0) {
        s.r += vf.times.z;
    }
    if (!in_frustum(s)) {
        return;
    }
    bool occlusion = (vf.counts.z & FRAME_OCCLUSION) != 0;
    if (phase == 2) {
        if (!is_occluded(s, this_eye())) {
            add_jobs(i, mesh, 2);
        }
        return;
    }
    bool late = false;
    if (occlusion) {
        if ((vf.counts.z & FRAME_HISTORY) == 0) {
            late = (info.y & INSTANCE_OCCLUDER) == 0;
        } else {
            late = was_occluded(s);
        }
    }
    if (!late) {
        add_jobs(i, mesh, 1);
        return;
    }
    uint at;
    InterlockedAdd(control[CTL_LATE_INSTANCES], 1, at);
    if (at >= vf.capacity.y) {
        flag_overflow(OVERFLOW_LATE_INSTANCES);
        return;
    }
    late_instances[at] = i;
    InterlockedMax(control[CTL_DISPATCH_LATE_INSTANCES], at / 64 + 1);
}

void append_visible(uint instance, uint meshlet, uint region, uint triangles) {
    uint at;
    InterlockedAdd(control[CTL_VISIBLE + region], 1, at);
    if (at >= vf.capacity.w) {
        flag_overflow(OVERFLOW_VISIBLE);
        return;
    }
    uint first = region == 0 ? vf.regions.x : (region == 1 ? vf.regions.y : vf.regions.z);
    visible[first + at] = uint2(instance, meshlet);
    InterlockedMax(control[CTL_TASKS + region * 3], at / 32 + 1);
    add_stat(region == REGION_PHASE2 ? STAT_DRAWN2 + 1 : STAT_DRAWN1 + 1, 1);
    add_stat(region == REGION_PHASE2 ? STAT_DRAWN2 + 2 : STAT_DRAWN1 + 2, triangles);
}

// Whether meshlet `m` faces away from the camera (at the origin) everywhere: its cone, moved by
// the instance's rotation and uniform scale. Not tested under a non-uniform or mirroring scale.
bool is_backfacing(Instance inst, VisMeshlet m) {
    float3 s = inst.scale_cell.xyz;
    if (s.x <= 0.0 || abs(s.x - s.y) > 1e-4 * s.x || abs(s.x - s.z) > 1e-4 * s.x) {
        return false;
    }
    float3 apex = instance_position(inst, m.apex.xyz);
    float3 axis = rotate_by(inst.rot, m.cone.xyz);
    float len = length(apex);
    if (len <= 0.0) {
        return false;
    }
    return dot(apex / len, axis) >= m.cone.w + 1e-3;
}

// `late`: a meshlet phase 1 sent on (its frustum and cone tests passed already).
void test_meshlet(uint instance, uint meshlet, uint phase, bool late) {
    Instance inst = instances[instance];
    VisMeshlet m = meshlets[meshlet];
    GpuMaterial mat = materials[m.material];
    Sphere s = place_sphere(inst, m.sphere);
    bool deforms = material_model(mat) == MODEL_FOLIAGE;
    if (deforms) {
        s.r += abs(mat.params.x);
    }
    if (!late) {
        if (material_alpha(mat) == ALPHA_BLEND) {
            add_stat(STAT_BLEND, 1);
            return;
        }
        if (!in_frustum(s) || (!deforms && !is_double_sided(mat) && is_backfacing(inst, m))) {
            return;
        }
    }
    bool occlusion = (vf.counts.z & FRAME_OCCLUSION) != 0;
    if (phase == 2) {
        if (occlusion && is_occluded(s, this_eye())) {
            return;
        }
        append_visible(instance, meshlet, REGION_PHASE2, m.triangle_count);
        return;
    }
    bool occluder = (instance_info[instance].y & INSTANCE_OCCLUDER) != 0;
    if (occlusion && (vf.counts.z & FRAME_HISTORY) != 0 && was_occluded(s)) {
        uint at;
        InterlockedAdd(control[CTL_LATE_MESHLETS], 1, at);
        if (at >= vf.capacity.z) {
            flag_overflow(OVERFLOW_LATE_MESHLETS);
            return;
        }
        late_meshlets[at] = uint2(instance, meshlet);
        InterlockedMax(control[CTL_DISPATCH_LATE_MESHLETS], at / 64 + 1);
        return;
    }
    append_visible(instance, meshlet, occluder ? REGION_OCCLUDERS : REGION_PHASE1, m.triangle_count);
}

[shader("compute")]
[numthreads(64, 1, 1)]
void cs_main(uint3 group : SV_GroupID, uint3 thread : SV_GroupThreadID, uint3 id : SV_DispatchThreadID) {
    uint mode = vp.args.x;
    if (mode == MODE_INSTANCES_1) {
        if (id.x < vf.counts.x) {
            test_instance(id.x, 1);
        }
    } else if (mode == MODE_INSTANCES_2) {
        if (id.x < min(control[CTL_LATE_INSTANCES], vf.capacity.y)) {
            test_instance(late_instances[id.x], 2);
        }
    } else if (mode == MODE_JOBS_1 || mode == MODE_JOBS_2) {
        uint phase = mode == MODE_JOBS_1 ? 1 : 2;
        uint4 job = jobs[(phase == 1 ? 0 : vf.capacity.x) + group.x];
        if (thread.x < job.z) {
            test_meshlet(job.x, job.y + thread.x, phase, false);
        }
    } else if (mode == MODE_LATE_MESHLETS) {
        if (id.x < min(control[CTL_LATE_MESHLETS], vf.capacity.z)) {
            uint2 lm = late_meshlets[id.x];
            test_meshlet(lm.x, lm.y, 2, true);
        }
    }
}
