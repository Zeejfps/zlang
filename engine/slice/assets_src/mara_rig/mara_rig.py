# Warden Mara: original silhouette rebuilt on the exact shared humanoid skeleton.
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

from mara import _loft, _ribbon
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
        self.arm_ranges=[]

    def add(self, part, tone, mat='cloth', weights=torso_weights, smooth=60, paint=None):
        if isinstance(weights, str):
            bone = weights
            if bone == 'head' and mat == 'skin':
                self.crown = max(self.crown, max(v.co.z for v in part.verts))
            weights = lambda p: {bone: 1.}
        if mat not in self.mats:
            self.mats.append(mat)
        part.normal_update()
        probe=part.copy()
        bmesh.ops.triangulate(probe,faces=list(probe.faces),quad_method='BEAUTY',ngon_method='BEAUTY')
        bad=[tuple(face.calc_center_median()) for face in probe.faces if face.calc_area()<=1e-10]
        probe.free()
        assert not bad, (self.parts,tone,'degenerate part triangles',bad)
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
                dst[self.col] = (*lib.lin(tuple(min(.86,max(.08,c)) for c in paint(src.vert.co, f.normal, None))),1.) if paint else color
        for e in part.edges:
            ne = self.bm.edges.get((mp[e.verts[0]], mp[e.verts[1]]))
            ne.smooth = e.calc_face_angle(0) <= math.radians(smooth)
        part.free()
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



def skirt_panel(side):
    """Closed cloth shell, matching Mara's flare, with front opening and back vent."""
    s = 1 if side == 'l' else -1
    bm = bmesh.new()
    rows = []
    sections = [(.635,.229,.307,-.012,.016),(.69,.227,.298,-.011,.014),
                (.80,.207,.274,-.011,.010),(.90,.186,.245,-.008,.006),
                (.98,.166,.220,-.005,.003),(1.055,.145,.199,0,.001),
                (1.078,.144,.199,0,.001)]
    for z,rx,ry,cx,gap in sections:
        outer, inner = [], []
        for i in range(17):
            a = math.pi*i/16
            k = 1 + .025*math.cos(7*a+.3)*clamp((1.08-z)/.45)
            zz = z + (.009*math.sin(3*a+.4) if z < .64 else 0)
            outer.append(bm.verts.new((cx+rx*math.cos(a)*k,s*(gap+ry*math.sin(a)*k),zz)))
            inner.append(bm.verts.new((cx+(rx-.014)*math.cos(a)*k,
                                      s*(gap+(ry-.014)*math.sin(a)*k),zz)))
        rows.append(outer+list(reversed(inner)))
    n = len(rows[0])
    for a,b in zip(rows,rows[1:]):
        for i in range(n):
            j=(i+1)%n
            bm.faces.new((a[i],a[j],b[j],b[i]))
    for row in [rows[0],rows[-1]]:
        for i in range(16):
            bm.faces.new((row[i],row[i+1],row[n-2-i],row[n-1-i]))
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    return bm


def skirt_weights(side):
    return lambda p: mix_weights('pelvis','thigh_'+side,clamp((1.06-p.z)/.26))


def make_mara(f):
    L=lib
    body, head = 'body', 'head'
    current_weights = torso_weights

    def add(bm,tone,mat='cloth',node=body,smooth=60,paint=None):
        # Static Mara's open cuffs, collar, brim and cut hair become closed solids.
        borders=[e for e in bm.edges if e.is_boundary]
        if borders:
            bmesh.ops.holes_fill(bm,edges=borders,sides=0)
        bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
        f.add(bm,tone,mat,'head' if node==head else current_weights,smooth,paint)

    def orb(at,scale,tone,mat='cloth',node=body,segs=12,rings=8,rot=None):
        facial=node==head and mat=='skin' and max(scale)>.028
        tiny=max(scale)<.020
        bm=L.uvsphere(segs=min(segs,12 if facial else 8 if tiny else 10),
                      rings=min(rings,8 if facial else 4 if tiny else 6))
        L.xform(bm,at=at,scale=scale,rot=rot)
        add(bm,tone,mat,node)

    def block(at,size,tone,mat='leather',bevel=.01,rot=None,node=body):
        # Keep bevel below half the thin axis: static Mara's flap collapsed here.
        bm=L.box(size,bevel=min(bevel,min(size)*.4),segs=1)
        L.xform(bm,at=at,rot=rot)
        add(bm,tone,mat,node,smooth=35)

    def cord(points,radii,tone,mat='cloth',node=body,segs=10,squash=1):
        add(L.tube(points,radii,segs=min(segs,12),squash=squash),tone,mat,node)

    for side,s in [('l',1),('r',-1)]:
        lw=leg_weights(side)
        f.loft([(.23,.064,.067,0),(.39,.067,.069,-.008),(.465,.072,.075,-.008),
                (.50,.073,.076,-.008),(.535,.075,.078,-.008),
                (.68,.085,.088,-.012),(.84,.091,.093,-.008),(.92,.088,.088,0),
                (.96,.083,.085,0)],'trousers',weights=lw,segs=12,at=(0,s*.1,0),ripple=0)
        f.loft([(.035,.110,.080,.033),(.065,.126,.081,.043),(.105,.126,.080,.043),
                (.12,.117,.078,.035),(.155,.100,.075,.015),(.21,.072,.071,-.009),
                (.32,.072,.074,-.013),(.365,.079,.078,-.014)],
               'leather','leather',lw,segs=16,at=(0,s*.1,0),ripple=0)
        f.loft([(0,.140,.084,.040),(.013,.136,.084,.040),(.04,.128,.083,.040),
                (.05,.117,.079,.037)],'leather_dark','leather','foot_'+side,
               segs=16,at=(0,s*.1,0),ripple=0)
        f.loft([(.326,.082,.083,-.014),(.333,.086,.087,-.014),
                (.371,.086,.087,-.014),(.377,.082,.083,-.014)],
               'leather_dark','leather',lw,segs=16,at=(0,s*.1,0),ripple=0)
        f.block((.064,s*.1,.277),(.018,.095,.026),'leather_dark',weights=lw,bevel=.006)
        f.block((.075,s*.1-.025,.277),(.012,.022,.026),'brass','brass',lw,bevel=.003)
        shoulder=Vector((0,s*.18,1.45))
        arm_start=len(f.bm.verts)
        d=Vector((0,s,-1)).normalized()
        aw=arm_weights(side)
        # A continuously descending centreline avoids the pinched, upright tube bend
        # at the clavicle. The first rings are buried in the torso's shoulder mass.
        points=[Vector((0,s*.109,1.421)),Vector((0,s*.152,1.408)),
                Vector((0,s*.18,1.410))]
        lengths=[.05,.12,.21,.245,.28,.315,.37,.45,.505,.535]
        points += [shoulder+d*t+Vector((0,0,-.015*clamp((.12-t)/.07))) for t in lengths]
        f.cord(points,[.025,.050,.073]+[.083,.083,.076,.074,.073,.071,.067,.061,.057,.054],
               'coat',weights=aw,segs=16)
        f.cord([shoulder+d*t for t in [.497,.507,.535,.545]],
               [.059,.063,.061,.054],'coat_dark',weights=aw,segs=16)
        q=Vector((0,0,1)).rotation_difference(d)
        f.orb(shoulder+d*.590,(.044,.043,.070),'skin','skin','hand_'+side,segs=12,rings=8,rot=q)
        thumb=shoulder+d*.568+Vector((.034,-s*.022,.010))
        f.cord([thumb,thumb+d*.030+Vector((.009,0,0)),thumb+d*.055],
               [.020,.019,.013],'skin','skin','hand_'+side,segs=10)
        f.arm_ranges.append((arm_start,len(f.bm.verts)))
        f.add(skirt_panel(side),'coat',weights=skirt_weights(side))
        # Welt pockets follow their own skirt panel, never the opposite thigh.
        f.add(_ribbon([(.143,s*.143,.956),(.127,s*.197,.925),(.108,s*.224,.903)],.025,.012),
              'coat_dark',weights=skirt_weights(side),smooth=35)

    f.loft([(.835,.09,.15,0),(.89,.123,.18,0),(.98,.128,.18,0),(1.055,.121,.17,0)],
           'trousers',weights='pelvis',segs=24,ripple=0)
    coat_rings=[(1.045,.144,.199,0),(1.065,.142,.197,0),(1.13,.147,.204,0),
                (1.17,.153,.212,-.003),(1.25,.167,.228,-.008),(1.30,.166,.236,-.012),
                (1.35,.163,.239,-.014),(1.407,.133,.225,-.012),(1.449,.085,.120,-.006)]
    add(_loft(coat_rings,32,ripple=.012),'coat')
    add(_ribbon([(.150,-.015,1.06),(.155,-.015,1.13),(.169,-.015,1.25),
                 (.155,-.015,1.36),(.102,-.015,1.43)],.037,.012),'coat_dark',smooth=35)
    for z,x in [(1.17,.167),(1.29,.174),(1.37,.151)]:
        orb((x,-.015,z),(.009,.012,.012),'brass','brass')
    # Lower placket belongs entirely to the right panel so the front vent opens.
    current_weights=skirt_weights('r')
    add(_ribbon([(.229,-.020,.645),(.224,-.020,.70),(.205,-.020,.81),
                 (.179,-.020,.94),(.151,-.020,1.06)],.028,.012),'coat_dark',smooth=35)
    for z,x in [(.76,.216),(.90,.189)]:
        orb((x,-.020,z),(.009,.012,.012),'brass','brass')
    current_weights=torso_weights
    belt = L.lathe([(.147, 1.049), (.151, 1.055), (.151, 1.103), (.147, 1.108)],
                   segs=32, sy=1.37, cap_bottom=False, cap_top=False)
    add(belt, "leather_dark", "leather", smooth=35)
    # Open brass buckle frame with leather visible inside it.
    for yy in (-.033, .033):
        block((.159, yy, 1.079), (.013, .009, .055), "brass", "brass", .003)
    for zz in (1.055, 1.103):
        block((.159, 0, zz), (.013, .065, .009), "brass", "brass", .003)
    block((.166, 0, 1.079), (.011, .047, .006), "brass", "brass", .002)


    current_weights='pelvis'
    # Satchel on +Y, slightly behind the hip; diagonal strap from the other shoulder.
    bag_start=len(f.bm.verts)
    block((-.230, .130, .908), (.179, .110, .235), "leather", bevel=.028, rot=L.euler(x=-6))

    block((-.227, .186, .963), (.185, .019, .128), "leather_dark", bevel=.018, rot=L.euler(x=-6))
    block((-.208, .202, .931), (.029, .011, .089), "leather", bevel=.005)
    orb((-.208, .211, .916), (.011, .006, .012), "brass", "brass", segs=12, rings=6)
    f.bag_range=(bag_start,len(f.bm.verts))
    # Strap stays on chest/spine_02 as specified; its lower tip embeds in the pelvis bag.
    current_weights=lambda p: mix_weights('spine_02','chest',clamp((p.z-1.265)/.07))
    strap_front=[(.025,-.180,1.424),(.113,-.154,1.394),(.154,-.112,1.327),
                 (.174,-.055,1.251),(.170,.007,1.175),(.153,.072,1.105),
                 (.134,.133,1.036),(.075,.202,1.010),(.015,.233,1.005),
                 (-.080,.217,1.005),(-.134,.129,.990)]
    add(_ribbon(strap_front,.037,.012),'leather','leather',smooth=35)
    strap_back=[(.025,-.180,1.424),(-.084,-.171,1.409),(-.153,-.120,1.338),
                (-.184,-.040,1.242),(-.167,.047,1.141),(-.145,.130,1.048),
                (-.260,.089,1.005)]
    add(_ribbon(strap_back,.037,.012,axis=(-1,0,0)),'leather','leather',smooth=35)
    for yy,zz in [(-.111,1.326),(-.094,1.301)]:
        block((.166,yy,zz),(.010,.044,.008),'brass','brass',.002,rot=L.euler(x=38))
    current_weights=torso_weights
    # Neck, standing collar, soft overlapping scarf and a weighted folded tail.
    cord([(0, 0, 1.421), (.005, 0, 1.529)], [.069, .063], "skin", "skin", segs=20)
    collar = L.lathe([(.095, 1.410), (.100, 1.452), (.090, 1.482)], segs=24, sy=1.18,
                     cap_top=False, cap_bottom=False)
    add(collar, "coat_dark")
    scarf = L.lathe([(.088, 1.443), (.103, 1.457), (.101, 1.480), (.084, 1.500)],
                    segs=28, sy=1.15, wobble=lambda i, s, a: 1 + .035 * math.sin(3 * a + i * .6))
    add(scarf, "scarf")
    orb((.100, .038, 1.448), (.037, .044, .035), "scarf", rot=L.euler(x=-20))
    tail = [(.110, .044, 1.444), (.148, .050, 1.397), (.181, .058, 1.344),
            (.184, .069, 1.273), (.176, .086, 1.218)]
    add(_ribbon(tail, .068, .019), "scarf")
    for j in range(5):
        cord([(.176, .061 + j * .012, 1.225), (.175, .066 + j * .012, 1.204 + .003 * (j % 2))],
             [.003, .002], "scarf", segs=6)

    # Face cross-sections shape a chin, fuller cheekbones, and a sloping forehead.
    face_sections = [(1.493, .035, .046, .012), (1.513, .068, .071, .020),
                     (1.535, .091, .096, .022), (1.559, .109, .115, .014),
                     (1.589, .121, .128, .006), (1.619, .128, .134, 0),
                     (1.650, .130, .133, -.002), (1.681, .127, .130, -.006),
                     (1.711, .119, .122, -.010), (1.742, .103, .108, -.014),
                     (1.770, .076, .085, -.018), (1.800, .024, .030, -.020)]

    def face_x(y, z):
        for a, b in zip(face_sections, face_sections[1:]):
            if a[0] <= z <= b[0]:
                t = (z - a[0]) / (b[0] - a[0])
                rx, ry, cx = [a[i] * (1 - t) + b[i] * t for i in (1, 2, 3)]
                return cx + rx * math.sqrt(max(.01, 1 - (y / ry) ** 2))
        return .10

    def skin_paint(co, n, rng):
        blush = math.exp(-((abs(co.y) - .083) / .036) ** 2 - ((co.z - 1.591) / .030) ** 2)
        blush *= max(0, min(1, (co.x - .035) / .06))
        return L.mix("skin", "cheek", .64 * blush)

    add(_loft(face_sections, 32), "skin", "skin", head, paint=skin_paint)
    for s in (-1, 1):
        orb((-.008, s * .132, 1.623), (.035, .023, .049), "skin", "skin", head)
        orb((.015, s * .146, 1.625), (.013, .008, .028), L.mix("skin", "cheek", .65), "skin", head,
            segs=12, rings=8)
        # Almond whites, small irises, warm lids, and a tiny catchlight.
        y, z = s * .058, 1.652
        x = face_x(y, z)
        orb((x + .001, y, z), (.012, .032, .018), "eye_white", "skin", head, segs=20, rings=10)
        orb((x + .012, y - s * .002, z), (.007, .0125, .0145), "eye", "skin", head, segs=16, rings=8)
        orb((x + .0182, y - .004, z + .005), (.0022, .0033, .0033), "eye_white", "skin", head,
            segs=8, rings=6)
        upper, lower, brow = [], [], []
        for i in range(7):
            t = i / 6
            yy = y + (2 * t - 1) * .032
            zz = z + .017 * math.sin(math.pi * t)
            upper.append((face_x(yy, zz) + .007, yy, zz))
            zl = z - .0135 * math.sin(math.pi * t)
            lower.append((face_x(yy, zl) + .005, yy, zl))
            zb = 1.687 + .008 * math.sin(math.pi * t) - s * (t - .5) * .008
            brow.append((face_x(yy, zb) + .007, yy, zb))
        cord(upper, [.003, .004, .0045, .0045, .004, .003, .002], "hair", "hair", head, segs=6)
        cord(lower, .003, "skin", "skin", head, segs=6)
        cord(brow, [.003, .006, .007, .007, .006, .004, .002], "hair", "hair", head, segs=8)

    # A tapered bridge and softly rounded nose, integrated into the face silhouette.
    orb((.126, 0, 1.632), (.019, .018, .039), "skin", "skin", head, segs=16, rings=10)
    orb((.144, 0, 1.608), (.023, .025, .019), L.mix("skin", "cheek", .14), "skin", head,
        segs=16, rings=10)
    for s in (-1, 1):
        orb((.139, s * .020, 1.603), (.013, .012, .010), "skin", "skin", head, segs=12, rings=6)
    smile = []
    for i in range(13):
        t = (i - 6) / 6
        y = .043 * t
        z = 1.557 + .012 * t * t
        smile.append((face_x(y, z) + .0038, y, z))
    cord(smile, [.0018] + [.0032] * 11 + [.0018], "lip", "skin", head, segs=8)
    lower_lip = [(face_x(.031 * t, 1.552 + .006 * t * t) + .003,
                  .031 * t, 1.552 + .006 * t * t) for t in (-1, -.66, -.33, 0, .33, .66, 1)]
    cord(lower_lip, [.001, .003, .004, .0045, .004, .003, .001], L.mix("skin", "lip", .35), "skin", head, segs=8)

    # A fitted hair shell covers only the back and temples, with a swept fringe.
    hair = _loft([(1.575, .115, .123, -.020), (1.62, .133, .143, -.014),
                  (1.69, .137, .144, -.012), (1.745, .120, .127, -.015),
                  (1.785, .081, .091, -.019)], 32)
    # Remove the forward half below the brow, rather than placing a whole sphere over the face.
    bmesh.ops.delete(hair, geom=[f for f in hair.faces if f.calc_center_median().x > .025], context='FACES')
    add(hair, "hair", "hair", head)
    # Scalp beneath the brim closes the small sky gaps between the swept locks.
    add(_loft([(1.742, .101, .108, -.015), (1.772, .114, .121, -.015),
               (1.789, .112, .120, -.018)], 24), "hair", "hair", head)
    for s in (-1, 1):
        cord([(.039, s * .113, 1.750), (.048, s * .128, 1.708),
              (.028, s * .135, 1.671), (.010, s * .128, 1.651)],
             [.025, .023, .016, .009], "hair", "hair", head, segs=12, squash=.65)
    for i in range(4):
        cord([(.054, -.090 + i * .039, 1.760), (.092, -.071 + i * .035, 1.747),
              (.112, -.043 + i * .033, 1.724 + i * .008)],
             [.025, .023, .009], L.shade("hair", 1 + .035 * i), "hair", head, segs=12, squash=.55)
    # Low auburn bun with crossing locks and a little leather tie.
    orb((-.154, .020, 1.598), (.056, .070, .065), "hair", "hair", head, segs=20, rings=12)
    for j in range(3):
        cord([(-.177, -.028 + j * .020, 1.635), (-.205, -.013 + j * .020, 1.609),
              (-.200, .012 + j * .020, 1.574)], [.009, .012, .007],
             L.shade("hair", 1.08), "hair", head, segs=8)

    # Ranger hat: rolled irregular brim, pinched crown, real leather band.
    brim = L.lathe([(.133, 1.769), (.207, 1.761), (.281, 1.761), (.290, 1.769),
                    (.281, 1.781), (.211, 1.785), (.137, 1.791)],
                   segs=32, sy=1.08, cap_top=False, cap_bottom=False,
                   wobble=lambda i, s, a: 1 + .018 * math.sin(3 * a + .5))
    for v in brim.verts:
        a = math.atan2(v.co.y, v.co.x)
        v.co.z += .020 * math.sin(a) ** 2 + .007 * math.cos(a + .4)
    add(brim, "hat", "cloth", head)
    crown = _loft([(1.783, .143, .151, -.009), (1.805, .143, .148, -.012),
                   (1.855, .134, .140, -.017), (1.906, .117, .127, -.021),
                   (1.933, .085, .108, -.026), (1.938, .030, .083, -.027)], 24)
    for v in crown.verts:
        if v.co.z > 1.87:
            v.co.x -= .010 * math.exp(-(v.co.y / .05) ** 2)
            v.co.z -= .010 * math.exp(-(v.co.y / .045) ** 2)
    add(crown, "hat", "cloth", head)
    band = _loft([(1.793, .145, .153, -.010), (1.801, .147, .153, -.012),
                  (1.829, .142, .149, -.014), (1.835, .139, .146, -.015)], 24)
    add(band, "leather_dark", "leather", head, smooth=35)
    # Small brass warden pin on the front of the band.
    orb((.133, -.033, 1.814), (.007, .018, .018), "brass", "brass", head, segs=12, rings=6)


def render_previews(arm,name,out):
    lib.setup_preview_scene(ground=True)
    sc=bpy.context.scene
    sc.render.image_settings.color_mode='RGBA'
    reset_pose(arm)
    cap=lib.add_capsule((0,-1.04,0))
    lib.render(os.path.join(out,name+'_rest_capsule.png'),Vector((4.5,-3.2,1.9)),
               Vector((0,-.34,.98)),50,res=(900,900))
    bpy.data.objects.remove(cap,do_unlink=True)
    # Import the delivered static GLB read-only: static on image left, new Mara on right.
    before=set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(os.path.dirname(HERE),'..','content','models','mara.glb'))
    imported=set(bpy.data.objects)-before
    for obj in imported:
        if obj.parent not in imported:
            obj.location.y -= 1.50
    lib.render(os.path.join(out,name+'_rest_static.png'),Vector((5.5,-2.0,1.8)),
               Vector((0,-.65,.98)),50,res=(1200,1000))
    for obj in imported:
        bpy.data.objects.remove(obj,do_unlink=True)
    lib.render(os.path.join(out,name+'_rest_back.png'),Vector((-3.5,2.6,1.6)),
               Vector((0,0,.98)),50,res=(800,900))
    for frame in [0,9]:
        pose_walk(arm,frame/FPS)
        views=[('side',(0,-4.5,1.05)),('34',(3.5,-2.7,1.6))]
        views.append(('satchel',(-3.5,2.7,1.6)))
        for label,cam in views:
            lib.render(os.path.join(out,f'{name}_walk_f{frame:02d}_{label}.png'),Vector(cam),
                       Vector((0,0,.96)),50,res=(800,900))
    pose_idle(arm,15/FPS)
    lib.render(os.path.join(out,name+'_idle_f15.png'),Vector((3.5,-2.7,1.6)),
               Vector((0,0,.96)),50,res=(800,900))
    reset_pose(arm)
    lib.render(os.path.join(out,name+'_head_front.png'),Vector((.8,0,1.65)),
               Vector((0,0,1.65)),48,res=(900,900))


def check_export(path,fig,arm):
    j,size=lib.read_glb_json(path)
    primitives=[p for m in j['meshes'] for p in m['primitives']]
    verts=sum(j['accessors'][p['attributes']['POSITION']]['count'] for p in primitives)
    tris=sum(j['accessors'][p['indices']]['count']//3 for p in primitives)
    assert tris==len(fig.data.polygons) and tris<12000
    assert len(j['skins'])==1 and len(j['skins'][0]['joints'])==27
    assert not j.get('animations') and not j.get('images') and not j.get('textures')
    assert set(b.name for b in arm.data.bones)==set(NAMES+[s[0] for s in SOCKETS])
    for p in primitives:
        assert {'COLOR_0','JOINTS_0','WEIGHTS_0'}<=set(p['attributes'])
        assert 'JOINTS_1' not in p['attributes'] and 'WEIGHTS_1' not in p['attributes']
    for mat in j['materials']:
        assert mat['name'] in {'cloth','leather','skin','hair','iron','brass'}
        assert mat.get('pbrMetallicRoughness',{}).get('baseColorFactor',[1,1,1,1])==[1,1,1,1]
    for v in fig.data.vertices:
        ws=[g.weight for g in v.groups if g.weight>0]
        assert 1<=len(ws)<=4 and abs(sum(ws)-1)<.001
    # Check serialized weights and geometry too, including seams welded at 0.1 mm.
    with open(path,'rb') as stream:
        data=stream.read()
    json_length=struct.unpack_from('<I',data,12)[0]
    binary=data[28+json_length:]
    def accessor(index):
        a=j['accessors'][index]
        view=j['bufferViews'][a['bufferView']]
        code={5121:'B',5123:'H',5125:'I',5126:'f'}[a['componentType']]
        width={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}[a['type']]
        fmt='<'+code*width
        stride=view.get('byteStride',struct.calcsize(fmt))
        offset=view.get('byteOffset',0)+a.get('byteOffset',0)
        return [struct.unpack_from(fmt,binary,offset+i*stride) for i in range(a['count'])]
    edges={}
    welded={}
    for p in primitives:
        points=accessor(p['attributes']['POSITION'])
        joints=accessor(p['attributes']['JOINTS_0'])
        weights=accessor(p['attributes']['WEIGHTS_0'])
        for js,ws in zip(joints,weights):
            assert abs(sum(ws)-1)<.001
            for bone,w in zip(js,ws):
                name=j['nodes'][j['skins'][0]['joints'][bone]]['name']
                assert w==0 or (name!='root' and not name.startswith('socket_'))
        ids=[]
        for point in points:
            key=tuple(round(c*10000) for c in point)
            if key not in welded:
                welded[key]=len(welded)
            ids.append(welded[key])
        indices=[v[0] for v in accessor(p['indices'])]
        for a,b,c in zip(indices[::3],indices[1::3],indices[2::3]):
            assert len({ids[a],ids[b],ids[c]})==3, 'Collapsed exported triangle'
            pa,pb,pc=[Vector(points[v]) for v in [a,b,c]]
            assert (pb-pa).cross(pc-pa).length*.5>1e-10
            for u,v in [(ids[a],ids[b]),(ids[b],ids[c]),(ids[c],ids[a])]:
                edge=tuple(sorted((u,v)))
                edges[edge]=edges.get(edge,0)+1
    assert all(n==2 for n in edges.values()), 'Exported open/non-manifold edges'
    authority,_=lib.read_glb_json(os.path.join(os.path.dirname(HERE),'..','content','rigs','humanoid.glb'))
    actual={node['name']:node for node in j['nodes'] if 'name' in node}
    reference={node['name']:node for node in authority['nodes'] if 'name' in node}
    parent=lambda doc: {doc['nodes'][child]['name']:node.get('name')
                        for node in doc['nodes'] for child in node.get('children',[])}
    ap,rp=parent(j),parent(authority)
    for name in NAMES+[s[0] for s in SOCKETS]:
        assert ap.get(name)==rp.get(name), ('Joint parent',name)
        for prop,default in [('translation',[0,0,0]),('rotation',[0,0,0,1]),('scale',[1,1,1])]:
            assert all(abs(a-b)<1e-4 for a,b in zip(actual[name].get(prop,default),
                         reference[name].get(prop,default))), ('Joint rest transform',name,prop)
    return tris,verts,size


def check_satchel_clearance(arm,fig,f):
    from mathutils.bvhtree import BVHTree
    worst=0.
    # Both directions: a small hand can be swallowed by a large bag without a bag
    # vertex entering it. Sample the whole cycle, including the requested renders.
    for frame in range(31):
        pose_walk(arm,frame/FPS)
        obj=fig.evaluated_get(bpy.context.evaluated_depsgraph_get())
        mesh=obj.to_mesh()
        points=[v.co.copy() for v in mesh.vertices]
        def tree(bounds):
            lo,hi=bounds
            faces=[tuple(p.vertices) for p in mesh.polygons if all(lo<=i<hi for i in p.vertices)]
            return BVHTree.FromPolygons(points,faces,all_triangles=True)
        bag=tree(f.bag_range)
        for bounds in f.arm_ranges:
            limb=tree(bounds)
            for target,source in [(bag,bounds),(limb,f.bag_range)]:
                for p in points[slice(*source)]:
                    nearest,normal,_,distance=target.find_nearest(p)
                    if (p-nearest).dot(normal)<-1e-6:
                        if distance>worst:
                            worst=distance
                            witness=(frame,source,tuple(p),tuple(nearest))
        obj.to_mesh_clear()
    reset_pose(arm)
    assert worst<=.020, f'Satchel/arm penetration {worst:.4f} m: {witness}'
    return f'FIT satchel/arms: maximum sampled penetration {worst*1000:.1f} mm over walk frames 0..30'


def main():
    argv=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
    out=os.path.join(HERE,'out')
    if '--out' in argv:
        out=os.path.abspath(argv[argv.index('--out')+1])
    # Even an accidental --out outside the assigned folder must never write there.
    assert os.path.commonpath([HERE,out])==HERE, 'Output must remain inside mara_rig'
    os.makedirs(out,exist_ok=True)
    lib.reset_scene()
    arm=build_armature()
    reset_pose(arm)
    f=Figure('npc_mara',arm)
    make_mara(f)
    fig=f.finish()
    lo,hi=lib.model_bounds([fig])
    assert abs(lo.z)<.001 and abs(f.crown-1.8)<.001
    assert 1.92<hi.z<1.95
    path=os.path.join(out,'npc_mara.glb')
    export([arm,fig],path,animations=False)
    tris,verts,size=check_export(path,fig,arm)
    fit=check_satchel_clearance(arm,fig,f)
    print(fit,flush=True)
    line=f'MODEL npc_mara: {tris} triangles, {len(fig.data.vertices)} source vertices, {verts} exported vertices, {size} bytes; crown {f.crown:.3f} m; hat {hi.z:.3f} m'
    print(line,flush=True)
    render_previews(arm,'npc_mara',out)
    check='CHECK OK mara_rig: 27 joints; normalized weights; <=4 influences; closed parts; no degenerate triangles; <12000 triangles'
    collision='COLLISION: existing col_mara capsule size (0.6, 0.6, 1.8), centre (0, 0, 0.9); no collision geometry in GLB; no record changes.'
    with open(os.path.join(out,'build_summary.txt'),'w',encoding='utf-8') as stream:
        stream.write('\n'.join([line,fit,check,collision])+'\n')
    print(check,flush=True)


if __name__=='__main__':
    try:
        main()
    except Exception:
        import traceback
        traceback.print_exc()
        sys.stdout.flush()
        sys.stderr.flush()
        os._exit(1)
