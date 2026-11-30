# The reference rig (assets_src/RIG.md): the shared humanoid skeleton, a skinned placeholder figure
# and the procedural `idle` and `walk` clips, written as three GLBs into content/rigs/:
#
#   humanoid.glb             the skeleton: the joint hierarchy in its rest pose, nothing else
#   humanoid_locomotion.glb  the clip set: the same joints, the animations `idle` and `walk`
#   rig_reference.glb        the skinned figure: one mesh, one skin over the same joints
#
#   blender --background --factory-startup --python engine/slice/assets_src/rig_reference/rig_reference.py -- [--out DIR] [--no-render]
#
# Previews (one frame of idle, two of walk, the rest pose beside a 1.8 m capsule) go to
# engine/slice/out/assets/rig_reference/. Exits non-zero if a Blender-side check fails.
# Deterministic: no random numbers; every curve is a function of the clip's phase.
import sys
import os
import math
import struct
import json

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import bpy
import bmesh
from mathutils import Vector, Matrix, Quaternion
import lib

SKELETON = "humanoid"
FPS = 30

# ---------------------------------------------------------------------------------------------
# The skeleton (RIG.md, Skeleton): (name, parent, head, tail). Metres, engine axes (+X forward,
# +Y the figure's left, Z up), the A-pose rest. A bone's tail is its child's head; a bone with
# no child (head, hands, toes, sockets) has its own. Order is RIG.md's: parents first.
SHOULDER_Z = 1.45
ARM = Vector((0.0, math.cos(math.radians(45)), -math.sin(math.radians(45))))   # the left arm, 45 degrees down


def _arm(side):
    s = 1 if side == "l" else -1
    a = Vector((ARM.x, ARM.y * s, ARM.z))
    shoulder = Vector((0.0, 0.18 * s, SHOULDER_Z))
    elbow = shoulder + a * 0.28
    wrist = elbow + a * 0.26
    hand_end = wrist + a * 0.09
    return [
        (f"clavicle_{side}", "chest", Vector((0.0, 0.03 * s, SHOULDER_Z)), shoulder),
        (f"upper_arm_{side}", f"clavicle_{side}", shoulder, elbow),
        (f"lower_arm_{side}", f"upper_arm_{side}", elbow, wrist),
        (f"hand_{side}", f"lower_arm_{side}", wrist, hand_end),
    ]


def _leg(side):
    s = 1 if side == "l" else -1
    hip = Vector((0.0, 0.10 * s, 0.92))
    knee = Vector((0.0, 0.10 * s, 0.50))
    ankle = Vector((0.0, 0.10 * s, 0.08))
    ball = Vector((0.13, 0.10 * s, 0.02))
    toe_end = Vector((0.21, 0.10 * s, 0.02))
    return [
        (f"thigh_{side}", "pelvis", hip, knee),
        (f"calf_{side}", f"thigh_{side}", knee, ankle),
        (f"foot_{side}", f"calf_{side}", ankle, ball),
        (f"toe_{side}", f"foot_{side}", ball, toe_end),
    ]


BONES = [
    ("root", None, Vector((0, 0, 0)), Vector((0, 0, 0.20))),
    ("pelvis", "root", Vector((0, 0, 0.95)), Vector((0, 0, 1.05))),
    ("spine_01", "pelvis", Vector((0, 0, 1.05)), Vector((0, 0, 1.17))),
    ("spine_02", "spine_01", Vector((0, 0, 1.17)), Vector((0, 0, 1.30))),
    ("chest", "spine_02", Vector((0, 0, 1.30)), Vector((0, 0, 1.50))),
    ("neck", "chest", Vector((0, 0, 1.50)), Vector((0, 0, 1.58))),
    ("head", "neck", Vector((0, 0, 1.58)), Vector((0, 0, 1.80))),
] + _arm("l") + _arm("r") + _leg("l") + _leg("r")
# Sockets: weightless joints things attach to (RIG.md, Sockets). Their axes are their parent's.
SOCKETS = [
    ("socket_hand_r", "hand_r", 0.05, "hand_r"),       # the weapon / tool hand
    ("socket_hand_l", "hand_l", 0.05, "hand_l"),       # the off hand: lantern, shield
    ("socket_head", "head", 0.10, "head"),             # hats, helmets
    ("socket_back", "chest", 0.0, "back"),             # a slung bow, a sheathed blade
]
GAMEPLAY = ["root", "pelvis", "spine_02", "chest", "head", "upper_arm_l", "upper_arm_r", "lower_arm_l",
            "lower_arm_r", "hand_l", "hand_r", "thigh_l", "thigh_r", "calf_l", "calf_r", "foot_l",
            "foot_r", "socket_hand_r"]

FORWARD = Vector((1, 0, 0))
UP = Vector((0, 0, 1))


def build_armature():
    arm_data = bpy.data.armatures.new(SKELETON)
    obj = bpy.data.objects.new(SKELETON, arm_data)
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = {}
    for name, parent, head, tail in BONES:
        b = arm_data.edit_bones.new(name)
        b.head, b.tail = head, tail
        # Roll (RIG.md, Axes): local +Z toward the front (+X); feet and toes, which point forward,
        # take +Z up.
        b.align_roll(UP if name.startswith(("foot_", "toe_")) else FORWARD)
        if parent:
            b.parent = eb[parent]
            b.use_connect = False
        b.use_deform = True
        eb[name] = b
    for name, parent, along, _ in SOCKETS:
        p = eb[parent]
        d = (p.tail - p.head).normalized()
        b = arm_data.edit_bones.new(name)
        if name == "socket_back":
            b.head = Vector((-0.13, 0.0, 1.38))          # between the shoulder blades, behind the chest
        elif name == "socket_head":
            b.head = p.tail.copy()                       # the crown
        else:
            b.head = p.head + d * along                  # the palm's centre
        b.tail = b.head + d * 0.06
        b.align_roll(p.z_axis)                           # the parent's axes
        b.parent = p
        b.use_deform = False
        eb[name] = b
    bpy.ops.object.mode_set(mode="OBJECT")
    for name, _, _, socket in SOCKETS:
        arm_data.bones[name]["socket"] = socket
    obj["skeleton"] = SKELETON
    obj["gameplay_bones"] = ",".join(GAMEPLAY)
    return obj

# ---------------------------------------------------------------------------------------------
# The placeholder figure: segmented capsules and boxes in the palette, one mesh, skinned. Each
# segment follows one bone; vertices within BLEND of a joint share their weight with the bone on
# the other side of it (at most 2 influences, normalized).

BLEND = 0.05


def capsule(a, b, r0, r1, segs=10, rings=3):
    """A closed capsule-ish segment from point a to b (radii r0 at a, r1 at b, hemispherical-ish
    ends of `rings` rings)."""
    a, b = Vector(a), Vector(b)
    L = (b - a).length
    prof = []
    for i in range(rings, 0, -1):
        t = i / rings
        ang = t * math.pi / 2
        prof.append((r0 * math.cos(ang), -r0 * math.sin(ang) * 0.7))
    prof.append((r0, 0.0))
    prof.append((r1, L))
    for i in range(1, rings + 1):
        ang = i / rings * math.pi / 2
        prof.append((r1 * math.cos(ang), L + r1 * math.sin(ang) * 0.7))
    prof[0] = (0.0, prof[0][1])
    prof[-1] = (0.0, prof[-1][1])
    bm = lib.lathe(prof, segs=segs)
    q = Vector((0, 0, 1)).rotation_difference((b - a).normalized())
    lib.xform(bm, at=a, rot=q)
    return bm


def block(center, size, rot=None, bevel=0.012):
    bm = lib.box(size, bevel=bevel, segs=1)
    lib.xform(bm, at=center, rot=rot)
    return bm


def bone_pos(name):
    for n, _, h, t in BONES:
        if n == name:
            return h, t
    raise KeyError(name)


def segments():
    """(bmesh, bone, material, colour) per part. Colours are palette names."""
    out = []
    ph, pt = bone_pos("pelvis")
    out.append((block((0.0, 0.0, 0.94), (0.22, 0.34, 0.20)), "pelvis", "cloth", "trousers"))
    out.append((capsule((0, 0, 1.03), (0, 0, 1.20), 0.13, 0.14, segs=12), "spine_01", "cloth", "coat"))
    out.append((block((0.0, 0.0, 1.33), (0.24, 0.38, 0.26)), "chest", "cloth", "coat"))
    out.append((block((0.13, 0.0, 1.33), (0.02, 0.05, 0.22), bevel=0.006), "chest", "leather", "leather_dark"))
    out.append((capsule((0, 0, 1.45), (0, 0, 1.60), 0.05, 0.05, segs=8), "neck", "skin", "skin"))
    out.append((block((0.01, 0.0, 1.69), (0.19, 0.17, 0.22), bevel=0.04), "head", "skin", "skin"))
    out.append((block((-0.015, 0.0, 1.775), (0.18, 0.18, 0.07), bevel=0.03), "head", "hair", "hair"))
    out.append((block((0.105, 0.04, 1.71), (0.012, 0.025, 0.02), bevel=0.004), "head", "skin", "eye"))
    out.append((block((0.105, -0.04, 1.71), (0.012, 0.025, 0.02), bevel=0.004), "head", "skin", "eye"))
    for s in ("l", "r"):
        for seg, r0, r1, mat, tone in (("upper_arm", 0.055, 0.048, "cloth", "coat"),
                                        ("lower_arm", 0.046, 0.04, "cloth", "coat")):
            h, t = bone_pos(f"{seg}_{s}")
            out.append((capsule(h, t, r0, r1), f"{seg}_{s}", mat, tone))
        h, t = bone_pos(f"hand_{s}")
        d = (t - h).normalized()
        q = Vector((0, 0, 1)).rotation_difference(d)
        out.append((block(h + d * 0.05, (0.05, 0.08, 0.11), rot=q, bevel=0.015), f"hand_{s}", "skin", "skin"))
        h, t = bone_pos(f"thigh_{s}")
        out.append((capsule(h + Vector((0, 0, 0.04)), t, 0.085, 0.065), f"thigh_{s}", "cloth", "trousers"))
        h, t = bone_pos(f"calf_{s}")
        out.append((capsule(h, t + Vector((0, 0, 0.03)), 0.06, 0.048), f"calf_{s}", "leather", "leather"))
        h, t = bone_pos(f"foot_{s}")
        out.append((block(Vector((0.045, h.y, 0.045)), (0.19, 0.10, 0.09), bevel=0.015), f"foot_{s}", "leather", "leather_dark"))
        h, t = bone_pos(f"toe_{s}")
        out.append((block(Vector((0.175, h.y, 0.03)), (0.08, 0.095, 0.06), bevel=0.015), f"toe_{s}", "leather", "leather_dark"))
    return out


def joint_of(name):
    """(head, tail, parent, children) of a bone."""
    parent = next(p for n, p, _, _ in BONES if n == name)
    kids = [n for n, p, _, _ in BONES if p == name]
    h, t = bone_pos(name)
    return h, t, parent, kids


def weights_for(co, bone):
    """{bone: weight} for a vertex of `bone`'s segment: shared with the parent near the head and
    with the child near the tail (one child in the chain: spine, limbs)."""
    h, t, parent, kids = joint_of(bone)
    w = {bone: 1.0}
    chain_kids = [k for k in kids if not k.startswith(("clavicle", "thigh", "socket"))]
    if bone in ("pelvis", "chest", "head") or bone.startswith(("hand_", "toe_")):
        chain_kids = []
    d = t - h
    L = d.length
    s = (co - h).dot(d) / (L * L) * L          # metres along the bone from its head
    if parent and parent != "root" and s < BLEND:
        o = 0.5 * (1.0 - max(0.0, s) / BLEND)
        w = {bone: 1.0 - o, parent: o}
    elif len(chain_kids) == 1 and s > L - BLEND:
        o = 0.5 * (1.0 - max(0.0, L - s) / BLEND)
        w = {bone: 1.0 - o, chain_kids[0]: o}
    return w


def build_figure(arm):
    me = bpy.data.meshes.new("rig_reference")
    bm = bmesh.new()
    col = bm.loops.layers.float_color.new(lib.COLOR_ATTR)
    uv = bm.loops.layers.uv.new("UVMap")
    deform = bm.verts.layers.deform.verify()
    mats = []
    names = [n for n, _, _, _ in BONES]
    for part, bone, mat, tone in segments():
        if mat not in mats:
            mats.append(mat)
        mi = mats.index(mat)
        part.normal_update()
        up = lib.is_upright(part)
        mp = {}
        for v in part.verts:
            nv = bm.verts.new(v.co)
            for b, wt in weights_for(v.co, bone).items():
                nv[deform][names.index(b)] = wt
            mp[v] = nv
        c = lib.lin(lib.col(tone))
        for f in part.faces:
            nf = bm.faces.new([mp[v] for v in f.verts])
            nf.material_index = mi
            nf.smooth = False
            for ls, ld in zip(f.loops, nf.loops):
                ld[uv].uv = lib.part_uv(ls.vert.co, f.normal, up)
                k = 1.0 + lib.hjit(ls.vert.co) * 0.05
                ld[col] = (c[0] * k, c[1] * k, c[2] * k, 1.0)
        part.free()
    bmesh.ops.triangulate(bm, faces=bm.faces, quad_method="BEAUTY", ngon_method="BEAUTY")
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    for m in mats:
        me.materials.append(lib.material(m))
    me.color_attributes.active_color = me.color_attributes.get(lib.COLOR_ATTR)
    me.color_attributes.render_color_index = me.color_attributes.find(lib.COLOR_ATTR)
    obj = bpy.data.objects.new("rig_reference", me)
    bpy.context.scene.collection.objects.link(obj)
    for n in names:
        obj.vertex_groups.new(name=n)
    # bmesh deform layers index vertex groups by position: the groups were made in BONES order.
    obj.parent = arm
    mod = obj.modifiers.new("skin", "ARMATURE")
    mod.object = arm
    obj["skeleton"] = SKELETON
    return obj

# ---------------------------------------------------------------------------------------------
# Clips (RIG.md, Clips): in place, sampled at FPS, the last frame equal to the first.

WALK_SPEED = 1.2       # m/s the feet move back while planted: the runtime matches it
WALK_CYCLE = 1.0       # s: two steps
WALK_DUTY = 0.6        # of the cycle a foot is planted
IDLE_CYCLE = 2.0


def world_axis_rot(arm, name, axis, angle):
    """A pose-bone rotation (bone space, rest-relative) turning the bone by `angle` about the
    armature-space `axis` (exact when its parents are at rest; the clips' small parent turns make
    it close)."""
    m = arm.data.bones[name].matrix_local.to_3x3()
    a = (m.inverted() @ Vector(axis)).normalized()
    return Quaternion(a, angle)


def aim_rot(arm, name, direction):
    """The pose rotation that turns the bone's rest direction to `direction` (armature space),
    by the shortest arc, given its parent's posed rotation."""
    pb = arm.pose.bones[name]
    b = arm.data.bones[name]
    rest = b.matrix_local.to_3x3()
    parent_pose = pb.parent.matrix.to_3x3() if pb.parent else Matrix.Identity(3)
    parent_rest = b.parent.matrix_local.to_3x3() if b.parent else Matrix.Identity(3)
    # The bone's armature-space rest frame carried by its parent's pose.
    carried = parent_pose @ parent_rest.inverted() @ rest
    cur = carried.col[1].normalized()
    q = cur.rotation_difference(Vector(direction).normalized())
    target = q.to_matrix() @ carried
    return (carried.inverted() @ target).to_quaternion()


def two_bone(hip, ankle, l1, l2):
    """Knee position for a leg from hip to ankle (both at one y: the sagittal plane), the knee
    bent forward (+X)."""
    d = ankle - hip
    dist = min(d.length, l1 + l2 - 1e-4)
    dn = d.normalized()
    cos_a = max(-1.0, min(1.0, (l1 * l1 + dist * dist - l2 * l2) / (2 * l1 * dist)))
    perp = Vector((0, 1, 0)).cross(dn)
    if perp.x < 0:
        perp = -perp
    perp.normalize()
    return hip + dn * (l1 * cos_a) + perp * (l1 * math.sqrt(1 - cos_a * cos_a))


def key_pose(arm, frame):
    for pb in arm.pose.bones:
        pb.keyframe_insert("rotation_quaternion", frame=frame)
        pb.keyframe_insert("location", frame=frame)


def reset_pose(arm):
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = Quaternion()
        pb.location = Vector()
        pb.scale = Vector((1, 1, 1))
    bpy.context.view_layer.update()


def set_world_offset(arm, name, offset):
    """Moves a bone by an armature-space offset (its location is bone space)."""
    m = arm.data.bones[name].matrix_local.to_3x3()
    arm.pose.bones[name].location = m.inverted() @ Vector(offset)


def foot_track(phase, side_shift):
    """Ankle target (x, z) and foot pitch for a foot at cycle phase 0..1 (0 = heel strike)."""
    p = (phase + side_shift) % 1.0
    half = WALK_SPEED * WALK_DUTY * WALK_CYCLE / 2           # 0.36 m either side of the hip
    if p < WALK_DUTY:
        s = p / WALK_DUTY                                      # planted: slides back at WALK_SPEED
        x = half - 2 * half * s
        lift = 0.05 * (2 * s - 1) ** 2                         # heel strike and toe-off raise the ankle
        pitch = math.radians(-12) * max(0.0, 1 - s * 4) + math.radians(22) * max(0.0, s * 3 - 2)
        return x, 0.08 + lift, pitch, True
    s = (p - WALK_DUTY) / (1 - WALK_DUTY)                      # swing: forward, lifted
    e = 0.5 - 0.5 * math.cos(math.pi * s)
    x = -half + 2 * half * e
    lift = 0.05 + 0.09 * math.sin(math.pi * s)
    pitch = math.radians(22) * (1 - s) + math.radians(-12) * s
    return x, 0.08 + lift, pitch, False


def pose_walk(arm, t):
    reset_pose(arm)
    ph = t / WALK_CYCLE
    w = 2 * math.pi * ph
    # Pelvis: lowest at each heel strike, highest mid-stance (twice a cycle); a little sway
    # over the planted foot and a yaw with the stride.
    bob = -0.065 + 0.018 * math.cos(2 * w - 2 * math.pi * WALK_DUTY)
    sway = 0.012 * math.cos(w - 2 * math.pi * WALK_DUTY / 2)
    set_world_offset(arm, "pelvis", (0.0, sway, bob))
    # Left heel strike (phase 0): the left hip forward, the pelvis turned right.
    arm.pose.bones["pelvis"].rotation_quaternion = world_axis_rot(arm, "pelvis", UP, math.radians(-5) * math.cos(w))
    bpy.context.view_layer.update()
    # Spine turns back against the pelvis; the head stays level.
    arm.pose.bones["spine_02"].rotation_quaternion = world_axis_rot(arm, "spine_02", UP, math.radians(4) * math.cos(w))
    arm.pose.bones["chest"].rotation_quaternion = world_axis_rot(arm, "chest", UP, math.radians(3) * math.cos(w))
    arm.pose.bones["head"].rotation_quaternion = world_axis_rot(arm, "head", UP, math.radians(-2) * math.cos(w))
    bpy.context.view_layer.update()
    l1, l2 = 0.42, 0.42
    for side, shift, sgn in (("l", 0.0, 1), ("r", 0.5, -1)):
        x, z, pitch, _ = foot_track(ph, shift)
        hip = arm.pose.bones[f"thigh_{side}"].head.copy()
        ankle = Vector((x, hip.y, z))
        knee = two_bone(hip, ankle, l1, l2)
        arm.pose.bones[f"thigh_{side}"].rotation_quaternion = aim_rot(arm, f"thigh_{side}", knee - hip)
        bpy.context.view_layer.update()
        knee_now = arm.pose.bones[f"calf_{side}"].head.copy()
        arm.pose.bones[f"calf_{side}"].rotation_quaternion = aim_rot(arm, f"calf_{side}", ankle - knee_now)
        bpy.context.view_layer.update()
        fdir = Quaternion(Vector((0, 1, 0)), pitch) @ Vector((0.13, 0.0, -0.06))   # rest direction, pitched
        arm.pose.bones[f"foot_{side}"].rotation_quaternion = aim_rot(arm, f"foot_{side}", fdir)
        bpy.context.view_layer.update()
        # The toe stays flat on the ground while the heel rises (toe-off).
        arm.pose.bones[f"toe_{side}"].rotation_quaternion = aim_rot(arm, f"toe_{side}", FORWARD)
        # Arms swing against the legs; forearms bend a little more on the forward swing.
        swing = math.radians(18) * math.cos(w + (0 if side == "l" else math.pi))   # + back
        arm.pose.bones[f"upper_arm_{side}"].rotation_quaternion = (
            world_axis_rot(arm, f"upper_arm_{side}", (0, 1, 0), swing)
            @ world_axis_rot(arm, f"upper_arm_{side}", (1, 0, 0), sgn * math.radians(-35)))
        arm.pose.bones[f"lower_arm_{side}"].rotation_quaternion = world_axis_rot(
            arm, f"lower_arm_{side}", (0, 1, 0), math.radians(-12) - max(0.0, -swing) * 0.6)
    bpy.context.view_layer.update()


def pose_idle(arm, t):
    reset_pose(arm)
    w = 2 * math.pi * t / IDLE_CYCLE
    breathe = math.sin(w)
    set_world_offset(arm, "pelvis", (0.0, 0.008 * math.sin(w), -0.004 + 0.003 * breathe))
    arm.pose.bones["spine_02"].rotation_quaternion = world_axis_rot(arm, "spine_02", (0, 1, 0), math.radians(1.0) * breathe)
    arm.pose.bones["chest"].rotation_quaternion = world_axis_rot(arm, "chest", (0, 1, 0), math.radians(1.5) * breathe)
    arm.pose.bones["head"].rotation_quaternion = world_axis_rot(arm, "head", UP, math.radians(4) * math.sin(w + 0.7))
    for side, sgn in (("l", 1), ("r", -1)):
        arm.pose.bones[f"upper_arm_{side}"].rotation_quaternion = world_axis_rot(
            arm, f"upper_arm_{side}", (1, 0, 0), sgn * math.radians(-36 - 1.5 * breathe))
        arm.pose.bones[f"lower_arm_{side}"].rotation_quaternion = world_axis_rot(
            arm, f"lower_arm_{side}", (0, 1, 0), math.radians(-10))
    bpy.context.view_layer.update()
    # Legs: the pelvis moved, so aim the legs back at feet planted where they stand.
    for side in ("l", "r"):
        hip = arm.pose.bones[f"thigh_{side}"].head.copy()
        ankle = Vector((0.0, 0.10 if side == "l" else -0.10, 0.08))
        knee = two_bone(hip, ankle, 0.42, 0.42)
        arm.pose.bones[f"thigh_{side}"].rotation_quaternion = aim_rot(arm, f"thigh_{side}", knee - hip)
        bpy.context.view_layer.update()
        k = arm.pose.bones[f"calf_{side}"].head.copy()
        arm.pose.bones[f"calf_{side}"].rotation_quaternion = aim_rot(arm, f"calf_{side}", ankle - k)
        bpy.context.view_layer.update()
        arm.pose.bones[f"foot_{side}"].rotation_quaternion = aim_rot(arm, f"foot_{side}", Vector((0.13, 0.0, -0.06)))
        bpy.context.view_layer.update()
    bpy.context.view_layer.update()


CLIPS = {
    # name: (pose fn, seconds, extras). Extras (RIG.md, Clip extras): loop, the speed the feet
    # move at (m/s, 0 standing), the stride (m per cycle), and events (time s, name, foot).
    "idle": (pose_idle, IDLE_CYCLE, {"loop": True, "speed": 0.0, "stride": 0.0, "events": []}),
    "walk": (pose_walk, WALK_CYCLE, {"loop": True, "speed": WALK_SPEED, "stride": WALK_SPEED * WALK_CYCLE,
                                      "events": [{"time": 0.0, "name": "footstep", "foot": "l"},
                                                 {"time": WALK_CYCLE / 2, "name": "footstep", "foot": "r"}]}),
}


def make_clips(arm):
    arm.animation_data_create()
    actions = []
    for name, (fn, seconds, extras) in CLIPS.items():
        act = bpy.data.actions.new(name)
        act.use_fake_user = True
        arm.animation_data.action = act
        frames = int(round(seconds * FPS))
        for f in range(frames + 1):
            fn(arm, (f % frames) / FPS)        # the last frame is the first again: the loop closes
            key_pose(arm, f)
        act.use_frame_range = True
        act.frame_range = (0, frames)
        act["clip"] = json.dumps(extras, sort_keys=True)
        actions.append(act)
        arm.animation_data.action = None
    # Every action on an NLA track so ACTIONS mode exports each, named after it.
    for act in actions:
        tr = arm.animation_data.nla_tracks.new()
        tr.name = act.name
        tr.strips.new(act.name, 0, act)
    reset_pose(arm)
    return actions

# ---------------------------------------------------------------------------------------------
# Export

RIG_EXPORT = dict(lib.EXPORT_OPTIONS)
RIG_EXPORT.update(
    export_skins=True, export_influence_nb=4, export_all_influences=False, export_def_bones=False,
    export_leaf_bone=False, export_rest_position_armature=True, export_reset_pose_bones=True,
    export_hierarchy_flatten_bones=False, export_armature_object_remove=False,
)


def export(objs, path, animations):
    lib._patch_exporter_vertex_colors()
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    opts = dict(RIG_EXPORT)
    opts.update(export_animations=animations)
    if animations:
        opts.update(export_animation_mode="ACTIONS", export_force_sampling=True, export_frame_step=1,
                    export_optimize_animation_size=False, export_anim_slide_to_zero=True,
                    export_bake_animation=False, export_nla_strips=True, export_frame_range=False)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=path, **opts)
    fix_clip_extras(path)


def fix_clip_extras(path):
    """The exporter writes an action's custom properties as its animation's extras, the clip
    JSON as a string. Rewrites each to the object it holds, so a reader takes `extras.loop`, not a
    string to parse twice; the JSON chunk is padded with spaces as GLB requires."""
    with open(path, "rb") as f:
        data = f.read()
    jlen = struct.unpack_from("<I", data, 12)[0]
    j = json.loads(data[20:20 + jlen].decode("utf-8"))
    changed = False
    for a in j.get("animations", []):
        ex = a.get("extras", {})
        if isinstance(ex.get("clip"), str):
            a["extras"] = json.loads(ex["clip"])
            changed = True
    if not changed:
        return
    text = json.dumps(j, separators=(",", ":"), sort_keys=False).encode("utf-8")
    text += b" " * ((4 - len(text) % 4) % 4)
    rest = data[20 + jlen:]
    out = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(text) + len(rest)) + struct.pack("<II", len(text), 0x4E4F534A) + text + rest
    with open(path, "wb") as f:
        f.write(out)

# ---------------------------------------------------------------------------------------------
# Blender-side checks (asset_check repeats the rig rules on the GLBs, without Blender)


def check(arm, fig):
    ok = True
    names = [n for n, _, _, _ in BONES] + [n for n, _, _, _ in SOCKETS]
    got = [b.name for b in arm.data.bones]
    if sorted(got) != sorted(names):
        print(f"CHECK FAIL rig bones {sorted(set(got) ^ set(names))}")
        ok = False
    worst = 0
    for v in fig.data.vertices:
        ws = [g.weight for g in v.groups if g.weight > 0]
        worst = max(worst, len(ws))
        if abs(sum(ws) - 1.0) > 1e-4:
            print(f"CHECK FAIL rig weights sum {sum(ws):.5f} at vertex {v.index}")
            ok = False
            break
    print(f"CHECK {'ok  ' if worst <= 4 else 'FAIL'} rig influences: at most {worst} per vertex (limit 4)")
    lo, hi = lib.model_bounds([fig])
    print(f"CHECK {'ok  ' if abs(lo.z) < 0.01 and abs(hi.z - 1.8) < 0.03 else 'FAIL'} rig height: {lo.z:.3f}..{hi.z:.3f} (0..1.80)")
    ok = ok and worst <= 4 and abs(lo.z) < 0.01 and abs(hi.z - 1.8) < 0.03
    return ok


def foot_speed_check(arm):
    """Measures how fast the planted foot moves back in `walk` against WALK_SPEED."""
    act = bpy.data.actions["walk"]
    for tr in arm.animation_data.nla_tracks:
        tr.mute = True
    arm.animation_data.action = act
    sc = bpy.context.scene
    xs = []
    for f in range(0, int(WALK_CYCLE * FPS) + 1):
        sc.frame_set(f)
        xs.append(arm.matrix_world @ arm.pose.bones["foot_l"].head)
    # planted frames: phase < duty, away from the ends
    n = int(WALK_DUTY * WALK_CYCLE * FPS)
    a, b = xs[2], xs[n - 2]
    speed = (a.x - b.x) / ((n - 4) / FPS)
    zs = [p.z for p in xs[2:n - 1]]
    arm.animation_data.action = None
    for tr in arm.animation_data.nla_tracks:
        tr.mute = False
    good = abs(speed - WALK_SPEED) < 0.05
    print(f"CHECK {'ok  ' if good else 'FAIL'} rig walk planted foot speed {speed:.3f} m/s vs {WALK_SPEED} (ankle z {min(zs):.3f}..{max(zs):.3f})")
    loop = (xs[0] - xs[-1]).length
    print(f"CHECK {'ok  ' if loop < 1e-4 else 'FAIL'} rig walk loop closes: first and last frame {loop * 1000:.3f} mm apart")
    return good and loop < 1e-4

# ---------------------------------------------------------------------------------------------
# Previews


def render_previews(arm, fig, out_dir):
    # The NLA tracks (the export's clips) would play under every shot: mute them; each shot sets
    # its clip as the action, the rest pose none.
    for tr in arm.animation_data.nla_tracks:
        tr.mute = True
    arm.animation_data.action = None
    reset_pose(arm)
    lib.setup_preview_scene(ground=True)
    # A 1.8 m capsule (r 0.35, the player's) beside the rest pose.
    cap = capsule((0, -0.9, 0.35 * 0.7), (0, -0.9, 1.8 - 0.35 * 0.7), 0.35, 0.35, segs=16, rings=4)
    me = bpy.data.meshes.new("preview_capsule")
    cap.to_mesh(me)
    cap.free()
    gm = bpy.data.materials.new("preview_capsule")
    try:
        gm.use_nodes = True
    except Exception:
        pass
    b = next(n for n in gm.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (0.5, 0.5, 0.55, 1.0)
    me.materials.append(gm)
    capo = bpy.data.objects.new("preview_capsule", me)
    bpy.context.scene.collection.objects.link(capo)
    sc = bpy.context.scene
    target = Vector((0.0, -0.3, 0.9))
    lib.render(os.path.join(out_dir, "rest_capsule.png"), Vector((4.2, -3.0, 1.6)), target, 50)
    bpy.data.objects.remove(capo)
    shots = [("idle", 15, "idle_f15.png", Vector((3.6, -2.4, 1.4))),
             ("walk", 0, "walk_f00.png", Vector((0.4, -4.4, 1.1))),
             ("walk", 9, "walk_f09.png", Vector((0.4, -4.4, 1.1))),
             ("walk", 9, "walk_f09_34.png", Vector((3.4, -2.6, 1.4)))]
    for clip, frame, fname, cam in shots:
        arm.animation_data.action = bpy.data.actions[clip]
        sc.frame_set(frame)
        lib.render(os.path.join(out_dir, fname), cam, Vector((0.0, 0.0, 0.9)), 50)
    arm.animation_data.action = None


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = os.path.join(lib.SLICE, "content", "rigs")
    if "--out" in argv:
        out = os.path.abspath(argv[argv.index("--out") + 1])
    render = "--no-render" not in argv
    lib.reset_scene()
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    for a in list(bpy.data.armatures):
        bpy.data.armatures.remove(a)
    sc = bpy.context.scene
    sc.render.fps = FPS
    sc.render.fps_base = 1.0
    sc.frame_start, sc.frame_end = 0, int(WALK_CYCLE * FPS)
    arm = build_armature()
    reset_pose(arm)
    fig = build_figure(arm)
    ok = check(arm, fig)
    export([arm], os.path.join(out, "humanoid.glb"), animations=False)
    export([arm, fig], os.path.join(out, "rig_reference.glb"), animations=False)
    make_clips(arm)
    ok = foot_speed_check(arm) and ok
    # The clip set: the armature alone (its NLA tracks are the clips).
    export([arm], os.path.join(out, "humanoid_locomotion.glb"), animations=True)
    for n in ("humanoid", "humanoid_locomotion", "rig_reference"):
        p = os.path.join(out, n + ".glb")
        j, size = lib.read_glb_json(p)
        print(f"RIG {n}: {size} bytes, nodes {len(j.get('nodes', []))}, skins {len(j.get('skins', []))}, "
              f"animations {[a.get('name') for a in j.get('animations', [])]}, meshes {len(j.get('meshes', []))}")
    if render:
        render_previews(arm, fig, os.path.join(lib.PREVIEW_DIR, "rig_reference"))
    if not ok:
        print("BUILD FAIL rig_reference")
        sys.stdout.flush()
        os._exit(1)
    print("BUILD OK rig_reference")


main()
