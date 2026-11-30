# NPC variants: shared humanoid rig, Mara-style lofts, vertex-colour outfits.
# Skeleton, poses and RIG_EXPORT copied from rig_reference.py; never import its main().
import sys
sys.dont_write_bytecode = True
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
def _loft(rings, segments=24, ripple=0.0, hem=0.0):
    """Closed elliptical dress/head sections: (z, x radius, y radius, x centre)."""
    bm = bmesh.new()
    rows = []
    for j, (z, rx, ry, cx) in enumerate(rings):
        row = []
        for i in range(segments):
            a = 2 * math.pi * i / segments
            k = 1 + ripple * math.cos(7 * a + 0.3) * (1 - j / len(rings))
            dz = hem * (math.sin(3 * a + 0.4) + 0.35 * math.sin(5 * a)) if j == 0 else 0
            row.append(bm.verts.new((cx + rx * math.cos(a) * k, ry * math.sin(a) * k, z + dz)))
        rows.append(row)
    for a, b in zip(rows, rows[1:]):
        for i in range(segments):
            k = (i + 1) % segments
            bm.faces.new((a[i], a[k], b[k], b[i]))
    bm.faces.new(list(reversed(rows[0])))
    bm.faces.new(rows[-1])
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    return bm


def _ribbon(points, width, thickness=0.008, axis=(1, 0, 0)):
    """Solid cloth/leather strip, with width perpendicular to its centreline."""
    bm = bmesh.new()
    pts = [Vector(p) for p in points]
    normal = Vector(axis).normalized()
    rows = []
    for i, p in enumerate(pts):
        tangent = (pts[min(i + 1, len(pts) - 1)] - pts[max(0, i - 1)]).normalized()
        side = tangent.cross(normal).normalized() * width / 2
        rows.append([bm.verts.new(p + side * s + normal * thickness * d / 2)
                     for s, d in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
    for a, b in zip(rows, rows[1:]):
        for i in range(4):
            j = (i + 1) % 4
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(list(reversed(rows[0])))
    bm.faces.new(rows[-1])
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    return bm


# Authored materials are all shared; eyes retain Mara's warm ivory / brown relationship,
# clamped to STYLE's newer 0.08..0.86 albedo limits.
LINEN = (.78, .71, .56)
OCHRE = (.55, .20, .14)
BLUE = (.24, .28, .36)
GREEN = (.30, .36, .25)
BLEND = .07
NAMES = [n for n, _, _, _ in BONES]


def clamp(t):
    return max(0., min(1., t))


def mix_weights(a, b, t):
    t = clamp(t)
    return {k: w for k, w in ((a, 1-t), (b, t)) if w > 1e-8}


def chain_weights(value, joints, bones):
    """Continuous shared weights on either side of a joint; 7 cm transition total."""
    for i, joint in enumerate(joints):
        if value < joint + BLEND / 2:
            return mix_weights(bones[i], bones[i+1], (value-joint)/BLEND+.5)
    return {bones[-1]: 1.}


def torso_weights(p):
    return chain_weights(p.z, [1.05, 1.17, 1.30, 1.50, 1.58],
                         ['pelvis', 'spine_01', 'spine_02', 'chest', 'neck', 'head'])


def arm_weights(side):
    s = 1 if side == 'l' else -1
    direction = Vector((0, s, -1)).normalized()
    shoulder = Vector((0, s*.18, 1.45))
    return lambda p: chain_weights((p-shoulder).dot(direction), [0, .28, .54],
                                  ['clavicle_'+side, 'upper_arm_'+side,
                                   'lower_arm_'+side, 'hand_'+side])


def leg_weights(side):
    return lambda p: chain_weights(p.z, [.12, .50, .92],
                                  ['foot_'+side, 'calf_'+side, 'thigh_'+side, 'pelvis'])


class Figure:
    def __init__(self, name, arm):
        self.name, self.arm = name, arm
        self.bm = bmesh.new()
        self.col = self.bm.loops.layers.float_color.new(lib.COLOR_ATTR)
        self.uv = self.bm.loops.layers.uv.new('UVMap')
        self.deform = self.bm.verts.layers.deform.verify()
        self.mats = []
        self.parts = 0
        self.crown = 0.
        self.limb_ranges = []
        self.part_ranges = []

    def add(self, part, tone, mat='cloth', weights=torso_weights, smooth=60):
        part_start=len(self.bm.verts)
        if isinstance(weights, str):
            bone = weights
            if bone == 'head' and mat == 'skin':
                self.crown = max(self.crown, max(v.co.z for v in part.verts))
            weights = lambda p: {bone: 1.}
        if mat not in self.mats:
            self.mats.append(mat)
        part.normal_update()
        assert all(e.is_manifold for e in part.edges), 'Unclosed authored part'
        up = lib.is_upright(part)
        mp = {}
        # Per-part dye variation, never per-vertex noise or painted illumination.
        factor = 1 + .025 * math.sin(self.parts * 2.399)
        rgb = tuple(min(.86, max(.08, v*factor)) for v in lib.col(tone))
        color = (*lib.lin(rgb), 1.)
        for v in part.verts:
            nv = self.bm.verts.new(v.co)
            ws = weights(v.co)
            assert 1 <= len(ws) <= 4 and abs(sum(ws.values())-1) < 1e-6
            assert not any(b == 'root' or b.startswith('socket') for b in ws)
            for bone, weight in ws.items():
                nv[self.deform][NAMES.index(bone)] = weight
            mp[v] = nv
        for f in part.faces:
            nf = self.bm.faces.new([mp[v] for v in f.verts])
            nf.material_index = self.mats.index(mat)
            nf.smooth = True
            for src, dst in zip(f.loops, nf.loops):
                dst[self.uv].uv = lib.part_uv(src.vert.co, f.normal, up)
                dst[self.col] = color
        for e in part.edges:
            ne = self.bm.edges.get((mp[e.verts[0]], mp[e.verts[1]]))
            ne.smooth = e.calc_face_angle(0) <= math.radians(smooth)
        part.free()
        self.part_ranges.append((part_start,len(self.bm.verts)))
        self.parts += 1

    def orb(self, at, scale, tone, mat='skin', weights='head', segs=10, rings=6, rot=None):
        bm = lib.uvsphere(segs=segs, rings=rings)
        lib.xform(bm, at=at, scale=scale, rot=rot)
        self.add(bm, tone, mat, weights)

    def block(self, at, size, tone, mat='leather', weights=torso_weights, bevel=.008, rot=None):
        bm = lib.box(size, bevel=bevel, segs=1)
        lib.xform(bm, at=at, rot=rot)
        self.add(bm, tone, mat, weights, 35)

    def cord(self, points, radii, tone, mat='cloth', weights=torso_weights, segs=12):
        self.add(lib.tube(points, radii, segs=segs), tone, mat, weights)

    def loft(self, rings, tone, mat='cloth', weights=torso_weights, segs=24, at=(0,0,0), ripple=.012):
        bm = _loft(rings, segs, ripple=ripple)
        lib.xform(bm, at=at)
        self.add(bm, tone, mat, weights)

    def finish(self):
        bmesh.ops.triangulate(self.bm, faces=list(self.bm.faces), quad_method='BEAUTY', ngon_method='BEAUTY')
        assert all(f.calc_area() > 1e-10 for f in self.bm.faces), 'Degenerate geometry'
        assert all(e.is_manifold for e in self.bm.edges), 'Non-manifold geometry'
        self.bm.normal_update()
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        self.bm.free()
        for mat in self.mats:
            me.materials.append(lib.material(mat))
        me.color_attributes.active_color = me.color_attributes.get(lib.COLOR_ATTR)
        me.color_attributes.render_color_index = me.color_attributes.find(lib.COLOR_ATTR)
        obj = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(obj)
        for name in NAMES:
            obj.vertex_groups.new(name=name)
        obj.parent = self.arm
        obj.modifiers.new('skin', 'ARMATURE').object = self.arm
        obj['skeleton'] = SKELETON
        return obj


def shared_base(f, role):
    """Same skeletal locations, with outfit padding rather than rescaled joints."""
    skin = {'villager': (.82,.62,.48), 'trader': (.74,.55,.42), 'guard': (.64,.47,.35)}[role]
    cloth = {'villager': LINEN, 'trader': BLUE, 'guard': GREEN}[role]
    for side, s in [('l',1), ('r',-1)]:
        lw = leg_weights(side)
        f.loft([(.28,.062,.062,0), (.39,.068,.067,0), (.465,.073,.071,0),
                (.50,.075,.073,0), (.535,.077,.075,0), (.65,.084,.081,-.003),
                (.80,.089,.086,0), (.885,.089,.088,0), (.92,.088,.088,0),
                (.96,.083,.085,0)], 'trousers', weights=lw, segs=12, at=(0,s*.1,0))
        f.loft([(.028,.128,.074,.038), (.045,.132,.077,.038), (.065,.132,.077,.036),
                (.09,.126,.075,.035), (.13,.108,.071,.023), (.16,.077,.065,.005),
                (.22,.067,.066,-.006), (.31,.071,.071,-.006), (.35,.076,.074,-.006)],
               'leather', 'leather', lw, segs=16, at=(0,s*.1,0),ripple=0)
        f.loft([(0,.134,.077,.038), (.018,.141,.081,.038), (.038,.138,.080,.038)],
               'leather_dark', 'leather', 'foot_'+side, segs=20, at=(0,s*.1,0), ripple=0)
        f.loft([(.315,.075,.074,-.006), (.325,.080,.079,-.006), (.353,.080,.079,-.006),
                (.365,.076,.075,-.006)], 'leather_dark','leather',lw,segs=16,at=(0,s*.1,0))
        limb_start=len(f.bm.verts)
        shoulder = Vector((0,s*.18,1.45))
        d = Vector((0,s,-1)).normalized()
        aw = arm_weights(side)
        sleeve_end = .30 if role == 'villager' else .535
        lengths = [.045,.12,.21,.245,.28,.315]
        lengths = [t for t in lengths if t < sleeve_end] + [sleeve_end]
        if sleeve_end > .4:
            lengths = lengths[:-1] + [.37,.45,.505,sleeve_end]
        pad = .025 if role == 'villager' else .04 if role == 'guard' else .02
        radii = [.065 + pad*max(0,1-t/.23) - .025*max(0,t)/.54 for t in lengths]
        points=[Vector((0,s*.10,1.405)),Vector((0,s*.13,1.43)),
                Vector((0,s*.165,1.445)),Vector((0,s*.19,1.44))]+[shoulder+d*t for t in lengths]
        f.cord(points,[.028,.045,.060,.075]+radii,cloth,weights=aw,segs=12)
        if role == 'villager':
            f.cord([shoulder+d*t for t in [.275,.32,.40,.48,.55]],
                   [.050,.049,.046,.039,.035], skin,'skin',aw,segs=16)
            f.cord([shoulder+d*t for t in [.27,.282,.315,.325]],
                   [.061,.067,.067,.057],LINEN,weights=aw,segs=16)
        if role == 'guard':
            f.cord([shoulder+d*t for t in [.345,.36,.46,.51]],
                   [.054,.057,.052,.048], 'leather','leather',aw,segs=16)
            for t in [.375,.485]:
                f.cord([shoulder+d*(t-.012),shoulder+d*(t+.012)], [.060,.056],
                       'leather_dark','leather',aw,segs=12)
        q = Vector((0,0,1)).rotation_difference(d)
        f.orb(shoulder+d*.588,(.042,.046,.067),skin,weights='hand_'+side,rot=q)
        thumb = shoulder+d*.575+Vector((.037,-s*.020,.013))
        f.cord([thumb,thumb+d*.029+Vector((.009,0,0)),thumb+d*.052],
               [.021,.021,.015],skin,'skin','hand_'+side,segs=10)
        f.limb_ranges.append((limb_start,len(f.bm.verts)))
    f.loft([(.835,.09,.15,0),(.89,.123,.18,0),(.98,.128,.18,0),(1.055,.121,.17,0)],
           'trousers',weights='pelvis',segs=24)
    belly = .045 if role == 'trader' else .025 if role == 'villager' else .015
    body = [(.945,.129+belly,.185,0),(1.015,.137+belly,.185,0),
            (1.085,.148+belly,.19,.008),(1.17,.142+belly,.194,.006),
            (1.25,.145,.205,0),(1.30,.143,.211,0),
            (1.38,.132,.207,0),(1.43,.102,.187,0),(1.47,.067,.08,0)]
    if role == 'guard':
        body = [(z,rx,ry + (.018 if 1.25 <= z <= 1.43 else 0),cx) for z,rx,ry,cx in body]
    if role=='guard':
        f.add(guard_quilt(body),cloth)
    else:
        f.loft(body, cloth, segs=28)
    f.cord([(0,0,1.445),(0,0,1.50),(0,0,1.56)],[.065,.060,.062],skin,'skin',torso_weights,segs=16)
    make_face(f,role,skin)
    return body


def make_face(f,role,skin):
    hair = {'villager':(.38,.29,.17),'trader':(.37,.34,.29),'guard':(.24,.16,.11)}[role]
    wide = 1.04 if role == 'trader' else .97 if role == 'guard' else 1.
    sections = [(1.50,.038,.047,.010),(1.52,.073,.076,.017),(1.55,.101,.107,.015),
                (1.59,.121,.128,.004),(1.62,.129,.133,0),(1.65,.130,.133,-.002),
                (1.68,.127,.130,-.006),(1.71,.120,.123,-.010),(1.745,.103,.109,-.014),
                (1.775,.074,.083,-.018),(1.80,.024,.030,-.02)]
    sections = [(z,rx,ry*wide,cx) for z,rx,ry,cx in sections]
    f.loft(sections,skin,'skin','head',segs=32,ripple=0)
    def fx(y,z):
        for a,b in zip(sections,sections[1:]):
            if a[0]<=z<=b[0]:
                t=(z-a[0])/(b[0]-a[0])
                rx,ry,cx=[a[i]*(1-t)+b[i]*t for i in [1,2,3]]
                return cx+rx*math.sqrt(max(.01,1-(y/ry)**2))
        return .10
    for s in [-1,1]:
        f.orb((-.008,s*.133*wide,1.624),(.032,.023,.046),skin)
        f.orb((.014,s*.147*wide,1.625),(.012,.008,.026),lib.mix(skin,'lip',.25),segs=10,rings=6)
        y,z=s*.058,1.653
        x=fx(y,z)
        for yy,scale,offset,tone in [(y,(.005,.030,.016),.003,(.86,.85,.81)),
                                   (y-s*.002,(.003,.010,.012),.008,(.10,.09,.08))]:
            eye=lib.uvsphere(segs=12,rings=6)
            lib.xform(eye,at=(0,yy,z),scale=scale)
            for v in eye.verts:
                v.co.x += fx(v.co.y,v.co.z)+offset
            f.add(eye,tone,'skin','head')
        upper,lower,brow=[],[],[]
        for i in range(7):
            t=i/6
            yy=y+(2*t-1)*.031
            zz=z+.015*math.sin(math.pi*t)
            upper.append((fx(yy,zz)+.008,yy,zz))
            zl=z-.012*math.sin(math.pi*t)
            lower.append((fx(yy,zl)+.006,yy,zl))
            tilt = .013 if role=='guard' else -.005 if role=='trader' else .005
            zb=1.684+.007*math.sin(math.pi*t)+s*(t-.5)*tilt
            brow.append((fx(yy,zb)+.008,yy,zb))
        f.cord(upper,[.002,.003,.004,.004,.004,.003,.002],hair,'hair','head',segs=6)
        f.cord(lower,.003,skin,'skin','head',segs=6)
        f.cord(brow,[.003,.006,.008,.009,.007,.005,.002],hair,'hair','head',segs=8)
    nose = {'villager':(.025,.025,.020),'trader':(.030,.027,.025),'guard':(.022,.019,.023)}[role]
    f.orb((.128,0,1.632),(.021,.017,.040),skin)
    f.orb((.148,0,1.606),nose,lib.mix(skin,'lip',.1))
    for s in [-1,1]:
        f.orb((.139,s*.020,1.603),(.012,.012,.010),skin,segs=10,rings=6)
    smile=[]
    for i in range(9):
        t=(i-4)/4
        y=.040*t
        z=1.559+(.008 if role=='villager' else .003)*t*t
        smile.append((fx(y,z)+.005,y,z))
    f.cord(smile,[.002]+[.0032]*7+[.002],lib.mix(skin,'lip',.65),'skin','head',segs=6)
    # Closed scalp and chunky swept locks, without Mara's open-backed hair shell.
    f.loft([(1.741,.101,.110,-.015),(1.771,.113,.122,-.016),(1.795,.075,.084,-.019),
            (1.805,.025,.031,-.02)],hair,'hair','head',segs=24)
    for i in range(8):
        a=math.pi/2+i*math.pi/7
        f.orb((.116*math.cos(a)-.013,.128*math.sin(a),1.690),(.035,.034,.083),hair,'hair',segs=10,rings=6)
    for i in range(4):
        f.cord([(.047,-.085+i*.043,1.767),(.091,-.065+i*.037,1.749),
                (.110,-.043+i*.030,1.728+i*.004)],[.026,.025,.012],hair,'hair','head',segs=10)
    if role=='trader':
        for i in range(7):
            y=(i-3)*.029
            f.orb((fx(y,1.55)-.009,y,1.538+abs(y)*.43),
                  (.040,.030,.071-abs(y)*.23),lib.shade(hair,1+.025*i),'hair',segs=10,rings=6)
        for s in [-1,1]:
            f.cord([(.150,s*.008,1.585),(.148,s*.035,1.579),(.128,s*.064,1.568)],
                   [.014,.018,.011],hair,'hair','head',segs=10)


def surface_x(body,y,z):
    for a,b in zip(body,body[1:]):
        if a[0]<=z<=b[0]:
            t=(z-a[0])/(b[0]-a[0])
            rx,ry,cx=[a[i]*(1-t)+b[i]*t for i in [1,2,3]]
            return cx+rx*math.sqrt(max(.01,1-(y/ry)**2))
    return .1


def band(f,rx,ry,z,height,tone='leather_dark',mat='leather'):
    f.loft([(z,rx,ry,0),(z+.009,rx+.004,ry+.004,0),
            (z+height-.009,rx+.004,ry+.004,0),(z+height,rx,ry,0)],tone,mat,segs=32)


def buckle(f,x,z,mat='brass'):
    for y in [-.034,.034]:
        f.block((x,y,z),(.02,.018,.064),mat,mat,'spine_01',bevel=.004)
    for dz in [-.026,.026]:
        f.block((x,0,z+dz),(.02,.064,.016),mat,mat,'spine_01',bevel=.003)


def make_hat(f,role):
    if role == 'guard':
        guard_helmet(f)
        return
    mat,tone = ('thatch','thatch') if role=='villager' else ('iron','iron') if role=='guard' else ('cloth',(.25,.26,.28))
    radius = .23 if role=='villager' else .245 if role=='trader' else .215
    # Solid closed brim; its centre is buried inside the closed crown.
    brim=_loft([(1.757,.136,.142,-.009),(1.754,radius,radius,-.009),
                (1.778,radius+.002,radius+.002,-.009),(1.790,.138,.144,-.009)],24)
    for v in brim.verts:
        a=math.atan2(v.co.y,v.co.x)
        v.co.z += (.008 if role=='guard' else .013)*math.sin(a+.4)**2
    f.add(brim,tone,mat,'head')
    if role=='guard':
        crown=[(1.78,.141,.149,-.012),(1.83,.130,.139,-.013),(1.88,.099,.108,-.016),
               (1.91,.052,.064,-.018),(1.916,.020,.027,-.018)]
    else:
        crown=[(1.78,.141,.149,-.012),(1.82,.139,.147,-.015),(1.88,.127,.136,-.020),
               (1.915,.106,.119,-.026),(1.923,.060,.093,-.028)]
    f.loft(crown,tone,mat,'head',segs=24)
    f.loft([(1.791,.144,.152,-.012),(1.823,.141,.150,-.015)],
           'leather_dark','leather','head',segs=24,ripple=0)


def skirt_panel(side):
    """Closed 14 mm cloth shell; front opening and back vent, no caps through legs."""
    s=1 if side=='l' else -1
    bm=bmesh.new()
    rows=[]
    for z,rx,ry,split in [(.535,.204,.244,.018),(.59,.203,.242,.016),(.69,.200,.237,.012),
                          (.79,.191,.227,.008),(.89,.184,.217,.004),(.96,.179,.208,0),
                          (1.015,.182,.194,0)]:
        ring=[]
        for inside in [False,True]:
            arc=[]
            for i in range(13):
                a=math.pi*i/12
                thick=.014 if inside else 0
                x=(rx-thick)*math.cos(a)
                y=s*(split+(ry-thick)*math.sin(a))
                zz=z+(.008*math.sin(a*3+.4) if z<.55 else 0)
                arc.append(bm.verts.new((x,y,zz)))
            ring.extend(arc if not inside else list(reversed(arc)))
        rows.append(ring)
    n=len(rows[0])
    for a,b in zip(rows,rows[1:]):
        for i in range(n):
            j=(i+1)%n
            bm.faces.new((a[i],a[j],b[j],b[i]))
    # End caps are individual quads, not concave n-gons spanning the hollow skirt.
    for row in [rows[0],rows[-1]]:
        for i in range(12):
            bm.faces.new((row[i],row[i+1],row[n-2-i],row[n-1-i]))
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    return bm


def ellipse_samples(rx, ry, count, half=False):
    """Equal arc spacing keeps padded channels 7-9 cm apart on the oval body."""
    end = math.pi if half else 2 * math.pi
    angles = [end*i/512 for i in range(513)]
    lengths = [0.]
    for a,b in zip(angles,angles[1:]):
        lengths.append(lengths[-1] + math.hypot(rx*(math.cos(b)-math.cos(a)),
                                               ry*(math.sin(b)-math.sin(a))))
    result=[]
    j=1
    for i in range(count+1):
        target=lengths[-1]*i/count
        while j<512 and lengths[j]<target:
            j+=1
        t=(target-lengths[j-1])/(lengths[j]-lengths[j-1])
        result.append(angles[j-1]*(1-t)+angles[j]*t)
    return result


def quilt_point(rx, ry, angle, sample, fade=1.):
    normal=Vector((math.cos(angle)/rx,math.sin(angle)/ry,0)).normalized()
    # Four samples per broad, smoothly shaded ridge; 15 mm from trough to crest.
    relief=.015*(.5-.5*math.cos(sample*math.pi/2))*fade
    return Vector((rx*math.cos(angle),ry*math.sin(angle),0))+normal*relief


def guard_quilt(body):
    bm=bmesh.new()
    rows=[]
    for z,rx,ry,cx in body:
        fade=clamp((1.47-z)/.09)
        fade*=clamp((abs(z-1.065)-.025)/.04)  # Padding compressed under the leather belt.
        ring=[]
        for i,a in enumerate(ellipse_samples(rx,ry,56)[:-1]):
            p=quilt_point(rx,ry,a,i,fade)+Vector((cx,0,z))
            ring.append(bm.verts.new(p))
        rows.append(ring)
    for a,b in zip(rows,rows[1:]):
        for i in range(56):
            j=(i+1)%56
            bm.faces.new((a[i],a[j],b[j],b[i]))
    bm.faces.new(list(reversed(rows[0])))
    bm.faces.new(rows[-1])
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    return bm


def guard_skirt(side):
    """Two closed padded shells; front and back vents open below the belt."""
    s=1 if side=='l' else -1
    bm=bmesh.new()
    rows=[]
    sections=[(.62,.200,.236,.018),(.84,.181,.219,.009),
              (.96,.163,.200,.003),(1.065,.164,.195,0)]
    for z,rx,ry,split in sections:
        angles=ellipse_samples(rx,ry,32,half=True)
        outer=[]
        inner=[]
        for i,a in enumerate(angles):
            p=quilt_point(rx,ry,a,i)
            # Hem waviness is authored cloth shape, not vertex noise.
            zz=z+(.003*math.sin(3*a+.4) if z==.62 else 0)
            outer.append(bm.verts.new((p.x,s*(p.y+split),zz)))
            inner.append(bm.verts.new(((rx-.018)*math.cos(a),
                                      s*((ry-.018)*math.sin(a)+split),zz)))
        rows.append(outer+list(reversed(inner)))
    n=len(rows[0])
    for a,b in zip(rows,rows[1:]):
        for i in range(n):
            j=(i+1)%n
            bm.faces.new((a[i],a[j],b[j],b[i]))
    for row in [rows[0],rows[-1]]:
        for i in range(32):
            bm.faces.new((row[i],row[i+1],row[n-2-i],row[n-1-i]))
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    return bm


def guard_helmet(f):
    # Shallow conical plate: 44 cm outside diameter, exactly 8 degrees down.
    inner,outer=.140,.220
    drop=(outer-inner)*math.tan(math.radians(8))
    brim_z=1.790
    f.loft([(brim_z-.014,inner,inner,-.012),
            (brim_z-drop-.014,outer,outer,-.012),
            (brim_z-drop,outer,outer,-.012),(brim_z,inner,inner,-.012)],
           'iron','iron','head',segs=32,ripple=0)
    f.loft([(1.783,.142,.147,-.012),(1.818,.139,.144,-.012),
            (1.863,.116,.121,-.013),(1.898,.080,.085,-.015),
            (1.914,.037,.042,-.016),(1.918,.012,.016,-.016)],
           'iron','iron','head',segs=24,ripple=0)
    # Worn rolled edge and riveted iron reinforcement, never a leather hatband.
    rim=[(-.012+outer*math.cos(a),outer*math.sin(a),brim_z-drop-.006)
         for a in [2*math.pi*i/32 for i in range(32)]]
    f.add(lib.tube(rim,.010,segs=6,closed=True),(.39,.38,.36),'iron','head')
    f.loft([(1.791,.146,.151,-.012),(1.817,.143,.148,-.012)],
           'iron','iron','head',segs=24,ripple=0)
    for i in range(8):
        a=2*math.pi*(i+.5)/8
        f.orb((-.012+.144*math.cos(a),.149*math.sin(a),1.805),
              (.011,.011,.011),(.37,.36,.34),'iron','head',segs=8,rings=4)


def guard_padding(f):
    # High padded standing collar, closed through the neck rather than open borders.
    f.loft([(1.442,.082,.089,0),(1.465,.098,.103,0),
            (1.506,.096,.100,0),(1.520,.080,.085,0)],
           GREEN,weights=torso_weights,segs=24,ripple=0)
    for side,s in [('l',1),('r',-1)]:
        d=Vector((0,s,-1)).normalized()
        q=Vector((0,0,1)).rotation_difference(d)
        center=Vector((0,s*.18,1.45))+d*.060
        # 4 cm thick roll partially buried in sleeve: a strong rounded shoulder seam.
        points=[center+q@Vector((.082*math.cos(a),.082*math.sin(a),0))
                for a in [2*math.pi*i/16 for i in range(16)]]
        f.add(lib.tube(points,.020,segs=6,closed=True),lib.shade(GREEN,1.06),
              weights=arm_weights(side))


def guard_sword(f):
    angle=math.radians(18)
    down=Vector((-math.sin(angle),0,-math.cos(angle)))
    across=Vector((math.cos(angle),0,-math.sin(angle)))
    # Left hip; extra rearward offset clears the walking hand and coat.
    throat=Vector((-.090,.310,1.060))
    sword_start=len(f.bm.verts)
    sw=lambda p: mix_weights('pelvis','thigh_l',.12*clamp((1.06-p.z)/.7133))
    # Flattened 6 cm-wide leather scabbard, exactly 75 cm down its centreline.
    shell=_loft([(0,.030,.018,0),(.035,.030,.018,0),(.65,.029,.018,0),
                 (.73,.025,.016,0),(.75,.017,.013,0)],12)
    q=Vector((0,0,1)).rotation_difference(down)
    lib.xform(shell,at=throat,rot=q)
    f.add(shell,'leather','leather',sw)
    for t,length in [(.012,.025),(.725,.040)]:
        fitting=_loft([(0,.032,.020,0),(length,.030,.019,0)],12)
        lib.xform(fitting,at=throat+down*(t-length/2),rot=q)
        f.add(fitting,'iron','iron',sw)
    # Crossguard spans 16 cm in the blade's plane, readable from the left side.
    center=throat-down*.018
    f.cord([center-across*.080,center,center+across*.080],
           [.013,.016,.013],'iron','iron','pelvis',segs=8)
    f.cord([center-down*.016,center-down*.135],[.022,.020],
           'iron','iron','pelvis',segs=10)
    f.orb(center-down*.151,(.028,.025,.028),'iron','iron','pelvis',segs=10,rings=6)
    f.sword_range=(sword_start,len(f.bm.verts))
    f.add(_ribbon([(-.015,.207,1.077),(-.055,.285,1.042),
                   tuple(throat+down*.085)],.040,.020,axis=(0,1,0)),
          'leather_dark','leather',sw)


def outfit(f,role,body):
    if role=='villager':
        # Waistcoat fitted on top of the shirt, with a V-shaped open neckline.
        vest=[(z,rx+.007,ry+.008,cx) for z,rx,ry,cx in body if z<1.44]
        vest += [(1.448,.080,.152,0)]
        f.loft(vest,OCHRE,segs=32)
        for s in [-1,1]:
            pts=[(.084,s*.049,1.449),(.129,s*.040,1.391),(.152,s*.022,1.32)]
            f.add(_ribbon(pts,.037,.014),lib.shade(OCHRE,1.09))
        # Cream shirt bib over the upper front gives the red waistcoat its opening.
        f.add(_ribbon([(.097,0,1.439),(.138,0,1.38),(.153,0,1.321)],.045,.012),LINEN)
        for z in [1.08,1.19,1.30]:
            f.orb((surface_x(body,0,z)+.016,0,z),(.012,.014,.014),'leather_dark','leather',torso_weights,segs=10,rings=6)
        band(f,.171,.196,1.01,.047)
        f.loft([(1.451,.079,.081,0),(1.47,.087,.09,0),(1.494,.076,.079,0)],
               (.36,.39,.30),weights=torso_weights,segs=24)
        f.orb((.088,.024,1.453),(.026,.034,.026),(.36,.39,.30),'cloth',torso_weights)
        f.add(_ribbon([(.096,.024,1.452),(.145,.038,1.39),(.163,.060,1.334)],.055,.018),(.36,.39,.30))
    elif role=='trader':
        for side in ['l','r']:
            def skirt_weights(p,side=side):
                # Side is the panel's actual leg; no cross-leg weight that bridges the vent.
                lateral=clamp(abs(p.y)/.10)
                t=clamp((1.015-p.z)/.27)*( .88+.12*lateral )
                return mix_weights('pelvis','thigh_'+side,t)
            f.add(skirt_panel(side),BLUE,weights=skirt_weights)
        for s in [-1,1]:
            pts=[(.083,s*.070,1.46),(.138,s*.082,1.385),(.160,s*.057,1.31),(.179,s*.026,1.23)]
            f.add(_ribbon(pts,.066,.018),lib.shade(BLUE,1.13))
        band(f,.199,.202,1.045,.066)
        buckle(f,.211,1.078)
        strap=[]
        for i in range(10):
            t=i/9
            y=-.13+.31*t
            z=1.43-.43*t
            strap.append((surface_x(body,y,z)+.014,y,z))
        f.add(_ribbon(strap,.045,.016),'leather','leather')
        back=[]
        for x,y,z in strap:
            center=0.
            for a,b in zip(body,body[1:]):
                if a[0]<=z<=b[0]:
                    t=(z-a[0])/(b[0]-a[0])
                    center=a[3]*(1-t)+b[3]*t
                    break
            back.append((2*center-x+.006,y,z))
        f.add(_ribbon(back,.045,.016,axis=(-1,0,0)),'leather','leather')
        f.block((.025,.235,.932),(.15,.10,.19),'leather',weights='pelvis',bevel=.025)
        f.block((.027,.287,.967),(.15,.025,.09),'leather_dark',weights='pelvis',bevel=.01)
        f.block((.032,.303,.948),(.024,.020,.032),'brass','brass','pelvis',bevel=.004)
    else:
        for side in ['l','r']:
            def skirt_weights(p,side=side):
                t=clamp((1.065-p.z)/.29)*(.88+.12*clamp(abs(p.y)/.10))
                return mix_weights('pelvis','thigh_'+side,t)
            f.add(guard_skirt(side),GREEN,weights=skirt_weights)
        guard_padding(f)
        band(f,.178,.211,1.035,.06)
        buckle(f,.192,1.064,'iron')
        guard_sword(f)
    make_hat(f,role)


def render_previews(arm,name,out):
    lib.setup_preview_scene(ground=True)
    sc=bpy.context.scene
    sc.render.image_settings.color_mode='RGBA'
    reset_pose(arm)
    cap=lib.add_capsule((0,-1.04,0))
    lib.render(os.path.join(out,name+'_rest_capsule.png'),Vector((4.5,-3.2,1.9)),
               Vector((0,-.34,.98)),50,res=(900,900))
    bpy.data.objects.remove(cap,do_unlink=True)
    for frame in [0,9]:
        pose_walk(arm,frame/FPS)
        views=[('side',(0,-4.5,1.05)),('34',(3.5,-2.7,1.6))]
        if name=='npc_guard':
            views=[('side',(0,4.5,1.05)),('34',(3.5,2.7,1.6)),
                   ('right_side',(0,-4.5,1.05)),('back',(-3.5,2.7,1.6))]
        for label,cam in views:
            lib.render(os.path.join(out,f'{name}_walk_f{frame:02d}_{label}.png'),Vector(cam),
                       Vector((0,0,.96)),50,res=(800,900))
    pose_idle(arm,15/FPS)
    lib.render(os.path.join(out,name+'_idle_f15.png'),Vector((3.5,2.7 if name=='npc_guard' else -2.7,1.6)),
               Vector((0,0,.96)),50,res=(800,900))
    reset_pose(arm)
    lib.render(os.path.join(out,name+'_head_front.png'),Vector((.8,0,1.65)),
               Vector((0,0,1.65)),48,res=(900,900))
    if name=='npc_guard':
        render_guard_silhouettes(arm,bpy.data.objects[name],out)


def render_guard_silhouettes(arm,fig,out):
    """Unlit black outlines at a true 20 m camera distance, after export only."""
    pose_idle(arm,15/FPS)
    material=bpy.data.materials.new('preview_silhouette')
    material.use_nodes=True
    nodes=material.node_tree.nodes
    nodes.clear()
    emission=nodes.new('ShaderNodeEmission')
    emission.inputs['Color'].default_value=(0,0,0,1)
    output=nodes.new('ShaderNodeOutputMaterial')
    material.node_tree.links.new(emission.outputs[0],output.inputs['Surface'])
    saved=list(fig.data.materials)
    for i in range(len(saved)):
        fig.data.materials[i]=material
    ground=bpy.data.objects['preview_ground']
    ground.hide_render=True
    bg=bpy.context.scene.world.node_tree.nodes.get('Background')
    color=tuple(bg.inputs['Color'].default_value)
    strength=bg.inputs['Strength'].default_value
    bg.inputs['Color'].default_value=(1,1,1,1)
    bg.inputs['Strength'].default_value=1
    for label,xy in [('front',(20,0)),('side',(0,20)),('34',(math.sqrt(200),math.sqrt(200)))]:
        lib.render(os.path.join(out,'npc_guard_silhouette_20m_'+label+'.png'),
                   Vector((*xy,.96)),Vector((0,0,.96)),50,res=(900,900))
    for i,mat in enumerate(saved):
        fig.data.materials[i]=mat
    ground.hide_render=False
    bg.inputs['Color'].default_value=color
    bg.inputs['Strength'].default_value=strength
    reset_pose(arm)


def approved_geometry_check(path,name):
    """Compare every indexed corner, material and weight, ignoring triangle order only."""
    from collections import Counter
    reference=os.path.join(lib.SLICE,'content','rigs',name+'.glb')
    def triangles(filename):
        with open(filename,'rb') as stream:
            data=stream.read()
        length=struct.unpack_from('<I',data,12)[0]
        j=json.loads(data[20:20+length])
        binary=data[28+length:]
        def accessor(index):
            a=j['accessors'][index]
            view=j['bufferViews'][a['bufferView']]
            fmt={5120:'b',5121:'B',5122:'h',5123:'H',5125:'I',5126:'f'}[a['componentType']]
            count={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}[a['type']]
            fmt='<'+fmt*count
            stride=view.get('byteStride',struct.calcsize(fmt))
            offset=view.get('byteOffset',0)+a.get('byteOffset',0)
            return [struct.unpack_from(fmt,binary,offset+i*stride) for i in range(a['count'])]
        result=Counter()
        for mesh in j['meshes']:
            for p in mesh['primitives']:
                attrs=[accessor(p['attributes'][k]) for k in sorted(p['attributes'])]
                indices=[v[0] for v in accessor(p['indices'])]
                mat=j['materials'][p['material']]['name']
                for i in range(0,len(indices),3):
                    corners=tuple(tuple(attr[v] for attr in attrs) for v in indices[i:i+3])
                    canonical=min(corners,corners[1:]+corners[:1],corners[2:]+corners[:2])
                    result[(mat,canonical)]+=1
        return result
    assert triangles(path)==triangles(reference), name+' differs from approved content geometry'
    line=f'APPROVED {name}: geometry, materials, attributes and weights identical to content/rigs'
    print(line,flush=True)
    return line


def guard_clearance_check(arm,fig,f):
    """Inspect the posed sword against both arms, including hands and bracers."""
    from mathutils.bvhtree import BVHTree
    worst=0.
    for pose in ['rest','idle',0,9]:
        if pose=='rest':
            reset_pose(arm)
        elif pose=='idle':
            pose_idle(arm,15/FPS)
        else:
            pose_walk(arm,pose/FPS)
        obj=fig.evaluated_get(bpy.context.evaluated_depsgraph_get())
        mesh=obj.to_mesh()
        points=[v.co.copy() for v in mesh.vertices]
        for lo,hi in f.part_ranges:
            if not any(start<=lo and hi<=end for start,end in f.limb_ranges):
                continue
            faces=[tuple(p.vertices) for p in mesh.polygons
                   if all(lo<=i<hi for i in p.vertices)]
            tree=BVHTree.FromPolygons(points,faces,all_triangles=True)
            bounds=[(min(p[i] for p in points[lo:hi]),max(p[i] for p in points[lo:hi]))
                    for i in range(3)]
            for p in points[slice(*f.sword_range)]:
                if not all(low<=p[i]<=high for i,(low,high) in enumerate(bounds)):
                    continue
                direction=Vector((1,.367,.591)).normalized()
                origin=p.copy()
                hits=0
                while True:
                    hit,_,_,_=tree.ray_cast(origin,direction)
                    if hit is None:
                        break
                    hits+=1
                    origin=hit+direction*.00001
                if hits%2:
                    worst=max(worst,tree.find_nearest(p)[3])
        obj.to_mesh_clear()
    reset_pose(arm)
    assert worst<=.020, f'Sword penetrates an arm by {worst:.4f} m'
    line=f'FIT guard sword/arms: maximum sampled penetration {worst*1000:.1f} mm (rest, idle 15, walk 0/9)'
    print(line,flush=True)
    return line


def main():
    argv=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
    out=os.path.join(HERE,'out')
    if '--out' in argv:
        out=os.path.abspath(argv[argv.index('--out')+1])
    os.makedirs(out,exist_ok=True)
    summary=[]
    for role in ['villager','trader','guard']:
        lib.reset_scene()
        name='npc_'+role
        arm=build_armature()
        reset_pose(arm)
        f=Figure(name,arm)
        body=shared_base(f,role)
        outfit(f,role,body)
        fig=f.finish()
        triangles=len(fig.data.polygons)
        assert 6000<=triangles<=12000, (name,triangles)
        assert 1.76<=f.crown<=1.84, (name,f.crown)
        lo,hi=lib.model_bounds([fig])
        assert abs(lo.z)<.001, (name,lo.z)
        for v in fig.data.vertices:
            weights=[g.weight for g in v.groups if g.weight>0]
            assert 1<=len(weights)<=4 and abs(sum(weights)-1)<.001
        if role=='guard':
            summary.append(guard_clearance_check(arm,fig,f))
        export([arm,fig],os.path.join(out,name+'.glb'),animations=False)
        j,size=lib.read_glb_json(os.path.join(out,name+'.glb'))
        primitives=[p for m in j['meshes'] for p in m['primitives']]
        verts=sum(j['accessors'][p['attributes']['POSITION']]['count'] for p in primitives)
        tris=sum(j['accessors'][p['indices']]['count']//3 for p in primitives)
        assert tris==triangles and len(j['skins'][0]['joints'])==27
        assert not j.get('animations') and not j.get('images') and not j.get('textures')
        for p in primitives:
            assert {'COLOR_0','JOINTS_0','WEIGHTS_0'}<=set(p['attributes'])
        line=f'MODEL {name}: {tris} triangles, {verts} exported vertices, {size} bytes; crown {f.crown:.3f} m'
        print(line,flush=True)
        summary.append(line)
        if role in ['villager','trader']:
            summary.append(approved_geometry_check(os.path.join(out,name+'.glb'),name))
        render_previews(arm,name,out)
    summary.append('CHECK OK npcs: 27 joints each; normalized weights; <=4 influences; closed parts; no degenerate triangles; <=12000 triangles')
    with open(os.path.join(out,'build_summary.txt'),'w',encoding='utf-8') as stream:
        stream.write('\n'.join(summary)+'\n')
    print(summary[-1],flush=True)


if __name__=='__main__':
    try:
        main()
    except Exception:
        # Blender otherwise returns success even when a background Python script fails.
        import traceback
        traceback.print_exc()
        sys.stdout.flush()
        sys.stderr.flush()
        os._exit(1)


