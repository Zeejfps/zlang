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
// Materials: a blend-mode material's meshlets that pass the frustum (and cone) tests go to the
// transparent candidates instead (the transparent pass tests them against the final pyramid and
// draws them, transparent.slang); a deforming one's bounds grow by its sway (deform.slang moves
// a vertex at most that far), and it skips the normal cone test, as a double-sided one does.
// The viewmodel (viewmodel.slang): an INSTANCE_VIEWMODEL instance's bounds are warped as it is
// drawn, and never occlusion-tested (it is squeezed in front of everything); the normal cone is
// tested unwarped (the warp keeps every triangle's facing). INSTANCE_HIDDEN instances (world
// bodies, RT scene only) are neither tested nor counted.
#define VIS_WRITES
#include "scene.slang"
#include "material.slang"
#include "viewmodel.slang"
#include "bounds.slang"

static const uint MODE_INSTANCES_1 = 0;
static const uint MODE_INSTANCES_2 = 1;
static const uint MODE_JOBS_1 = 2;
static const uint MODE_JOBS_2 = 3;
static const uint MODE_LATE_MESHLETS = 4;

static const uint JOB_SIZE = 64;              // meshlets per job: the workgroup size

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
    if ((info.y & INSTANCE_HIDDEN) != 0) {
        return;
    }
    VisMesh mesh = meshes[info.x];
    if (phase == 1) {
        add_stat(STAT_INSTANCES, 1);
        add_stat(STAT_INSTANCES + 1, mesh.meshlet_count);
        add_stat(STAT_INSTANCES + 2, mesh.triangle_count);
    }
    Sphere s = place_sphere(i, inst, find_cull_bounds(i, mesh.sphere));
    if ((mesh.flags & MESH_DEFORMS) != 0) {
        s.r += vf.times.z;
    }
    if (!in_frustum(s)) {
        return;
    }
    bool occlusion = (vf.counts.z & FRAME_OCCLUSION) != 0 && (info.y & INSTANCE_VIEWMODEL) == 0;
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

// A blend meshlet in the frustum: a candidate of the transparent pass.
void append_transparent(uint instance, uint meshlet) {
    uint at;
    InterlockedAdd(control[CTL_TRANSPARENT], 1, at);
    if (at >= TRANSPARENT_CANDIDATES) {
        flag_overflow(OVERFLOW_TRANSPARENT);
        return;
    }
    transparent[at] = uint2(instance, meshlet);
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
    Sphere s = place_sphere(instance, inst, find_cull_bounds(instance, m.sphere));
    bool deforms = material_model(mat) == MODEL_FOLIAGE;
    if (deforms) {
        s.r += abs(mat.params.x);
    }
    if (!late) {
        // A skinned meshlet's normals move with its joints: no normal cone test.
        if (!in_frustum(s) || (!deforms && !is_skinned(instance) && !is_double_sided(mat) && is_backfacing(inst, m))) {

            return;
        }
        if (material_alpha(mat) == ALPHA_BLEND) {
            append_transparent(instance, meshlet);
            return;
        }
    }
    bool occlusion = (vf.counts.z & FRAME_OCCLUSION) != 0 && !is_viewmodel(instance);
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
