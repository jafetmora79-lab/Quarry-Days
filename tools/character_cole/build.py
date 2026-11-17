"""Cole, built from scratch: blocky low-poly farmhand (cap, beard, plaid shirt, bib overalls, big hands and boots), rigged rigid-body style on a
humanoid skeleton, with stepped ("pixel") Idle and Walk clips.
  blender -b --factory-startup -P tools/character_cole/build.py -- [--render <dir>] [--no-export]"""
import bpy, bmesh, math, os, sys
from mathutils import Vector, Matrix
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
TEX = os.path.join(HERE, "tex")
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
RENDER = argv[argv.index("--render") + 1] if "--render" in argv else None
EXPORT = "--no-export" not in argv

bpy.ops.wm.read_factory_settings(use_empty=True)

# ---------------------------------------------------------------- materials
MATS = {}
def mat(name, tex, tile=0.16):
    if name in MATS: return MATS[name]
    m = bpy.data.materials.new("QD_Cole_" + name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 1.0
    img = bpy.data.images.load(os.path.join(TEX, tex + ".png"))
    img.pack()
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = img
    t.interpolation = "Closest"
    nt.links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
    MATS[name] = (m, tile)
    return MATS[name]

# ---------------------------------------------------------------- geometry: boxes with planar UVs
PARTS = []   # (object, bone)
# proportion warp (the reference is chunky: short legs, a big head, big hands and boots): modelled in a 1.75 m frame, mapped piecewise onto ~1.6 m
ZK = [(0.0, 0.0), (0.86, 0.68), (1.47, 1.16), (1.80, 1.60)]
def zmap(z):
    for (a, b), (c, d) in zip(ZK, ZK[1:]):
        if z <= c or (c, d) == ZK[-1]:
            return b + (z - a) / (c - a) * (d - b)
def zslope(z):
    for (a, b), (c, d) in zip(ZK, ZK[1:]):
        if z <= c or (c, d) == ZK[-1]:
            return (d - b) / (c - a)
def group_scale(bone, name):
    if bone == "Head": return 1.32, 1.0
    if bone in ("LeftHand", "RightHand") or name.startswith(("Forearm",)): return 1.28, 1.25
    if bone.endswith("Foot") or name.startswith("Shaft"): return 1.18, 1.25
    return 1.12, 1.0
def box(name, bone, center, size, material, bevel=0.006, taper=None, rot=None, head_uv=False):
    fxy, fz = group_scale(bone, name)
    sl = zslope(center[2])
    fpos = 1.32 if bone == "Head" else 1.12
    center = (center[0] * fpos, center[1] * fpos, zmap(center[2]))
    size = (size[0] * fxy, size[1] * fxy, size[2] * sl * fz)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= size[0]; v.co.y *= size[1]; v.co.z *= size[2]
        if taper:
            k = (v.co.z / size[2]) + 0.5
            v.co.x *= 1 + (taper[0] - 1) * k; v.co.y *= 1 + (taper[1] - 1) * k
    if rot:
        bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(rot[1], 3, rot[0]))
    bmesh.ops.translate(bm, verts=bm.verts, vec=center)
    uv = bm.loops.layers.uv.new("UV")
    m, tl = material
    lo = [center[i] - size[i] / 2 for i in range(3)]
    for f in bm.faces:
        n = f.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        s = 1 if n[ax] > 0 else -1
        for l in f.loops:
            p = l.vert.co
            if head_uv:
                # cross layout on a 64x48 map, 16 px faces; the Blender front is -Y
                regions = {(1, -1): (16, 16), (1, 1): (48, 16), (0, 1): (32, 16), (0, -1): (0, 16), (2, 1): (16, 0), (2, -1): (32, 0)}
                ox, oy = regions[(ax, s)]
                if ax == 1:
                    a = (p.x - lo[0]) / size[0]; b = (p.z - lo[2]) / size[2]
                    a = a if s == -1 else 1 - a
                elif ax == 0:
                    a = (p.y - lo[1]) / size[1]; b = (p.z - lo[2]) / size[2]
                    a = a if s == 1 else 1 - a
                    a = 1 - a if s == 1 else a
                else:
                    a = (p.x - lo[0]) / size[0]; b = (p.y - lo[1]) / size[1]
                l[uv].uv = ((ox + a * 16) / 64.0, 1.0 - (oy + (1 - b) * 16) / 48.0)
            else:
                u, v = [(p.y, p.z), (p.x, p.z), (p.x, p.y)][ax]
                l[uv].uv = (u / tl, v / tl)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    me.materials.append(m)
    for p_ in me.polygons: p_.use_smooth = False
    if bevel:
        md = ob.modifiers.new("b", "BEVEL"); md.width = bevel * 1.8; md.segments = 2; md.limit_method = "ANGLE"
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.modifier_apply(modifier="b")
    PARTS.append((ob, bone))
    return ob

PLAID = mat("Plaid", "plaid", 0.22); DENIM = mat("Denim", "denim", 0.12); SKIN = mat("Skin", "skin", 0.2); CAP = mat("Cap", "cap", 0.2)
BOOT = mat("Boot", "boot", 0.2); SOLE = mat("Sole", "sole", 0.2); STRAP = mat("Strap", "strapdark", 0.2); METAL = mat("Metal", "metal", 0.2)
BEARD = mat("Beard", "beard", 0.2); HEAD = mat("Head", "head", 1.0)

# ---------------------------------------------------------------- the body (metres, +Z up, the character faces -Y, his left is +X)
for sx in (-1, 1):
    n = "Left" if sx > 0 else "Right"
    x = sx * 0.105
    box("Sole%d" % sx, n + "Foot", (x, -0.035, 0.022), (0.17, 0.36, 0.045), SOLE, bevel=0.004)
    box("Boot%d" % sx, n + "Foot", (x, -0.04, 0.085), (0.165, 0.34, 0.085), BOOT, bevel=0.012)
    box("Toe%d" % sx, n + "Foot", (x, -0.15, 0.075), (0.15, 0.10, 0.07), BOOT, bevel=0.014)
    box("Heel%d" % sx, n + "Foot", (x, 0.09, 0.05), (0.15, 0.08, 0.04), SOLE, bevel=0.004)
    box("Shaft%d" % sx, n + "LowerLeg", (x, 0.0, 0.17), (0.17, 0.19, 0.10), BOOT, bevel=0.01)
    box("Shin%d" % sx, n + "LowerLeg", (x, 0.0, 0.45), (0.165, 0.165, 0.40), DENIM, bevel=0.008)
    box("Cuff%d" % sx, n + "LowerLeg", (x, 0.0, 0.265), (0.19, 0.19, 0.07), STRAP, bevel=0.008)
    box("Knee%d" % sx, n + "LowerLeg", (x, -0.088, 0.54), (0.12, 0.014, 0.13), DENIM, bevel=0.003)
    box("Thigh%d" % sx, n + "UpperLeg", (x, 0.0, 0.72), (0.18, 0.18, 0.24), DENIM, bevel=0.008)
box("Pelvis", "Hips", (0, 0.0, 0.92), (0.40, 0.23, 0.18), DENIM, bevel=0.01)
box("Belly", "Spine", (0, 0.0, 1.10), (0.42, 0.235, 0.20), PLAID, bevel=0.012)
box("Chest", "Chest", (0, 0.0, 1.31), (0.46, 0.245, 0.24), PLAID, bevel=0.014)
box("BibLow", "Spine", (0, -0.121, 1.08), (0.42, 0.016, 0.22), DENIM, bevel=0.004)
box("BibHigh", "Chest", (0, -0.126, 1.30), (0.36, 0.018, 0.23), DENIM, bevel=0.004)
box("BibPocket", "Chest", (0, -0.139, 1.285), (0.19, 0.012, 0.10), STRAP, bevel=0.003)
box("BibSeam", "Spine", (0, -0.131, 1.17), (0.38, 0.016, 0.018), STRAP, bevel=0.002)
for sx in (-1, 1):
    n = "Left" if sx > 0 else "Right"
    box("StrapFront%d" % sx, "Chest", (sx * 0.115, -0.128, 1.40), (0.055, 0.016, 0.20), DENIM, bevel=0.003)
    box("StrapTop%d" % sx, "Chest", (sx * 0.115, 0.0, 1.435), (0.055, 0.26, 0.022), DENIM, bevel=0.003)
    box("StrapBack%d" % sx, "Chest", (sx * 0.115, 0.128, 1.32), (0.055, 0.016, 0.26), DENIM, bevel=0.003)
    box("Button%d" % sx, "Chest", (sx * 0.115, -0.138, 1.355), (0.032, 0.012, 0.032), METAL, bevel=0.003)
    box("HipPocket%d" % sx, "Hips", (sx * 0.10, -0.121, 0.93), (0.13, 0.012, 0.11), DENIM, bevel=0.003)
    ax = sx * 0.295
    box("Shoulder%d" % sx, n + "UpperArm", (sx * 0.265, 0.0, 1.405), (0.13, 0.17, 0.12), PLAID, bevel=0.012)
    box("Sleeve%d" % sx, n + "UpperArm", (ax, 0.0, 1.30), (0.155, 0.17, 0.20), PLAID, bevel=0.01)
    box("Roll%d" % sx, n + "UpperArm", (ax + sx * 0.004, 0.0, 1.185), (0.175, 0.19, 0.06), PLAID, bevel=0.012)
    box("Forearm%d" % sx, n + "LowerArm", (ax + sx * 0.015, 0.0, 1.03), (0.125, 0.135, 0.27), SKIN, bevel=0.008)
    hx = ax + sx * 0.03
    box("Palm%d" % sx, n + "Hand", (hx, 0.0, 0.83), (0.105, 0.085, 0.12), SKIN, bevel=0.008)
    box("Fingers%d" % sx, n + "Hand", (hx, -0.028, 0.735), (0.10, 0.12, 0.075), SKIN, bevel=0.01)
    box("Thumb%d" % sx, n + "Hand", (hx - sx * 0.065, -0.045, 0.80), (0.045, 0.06, 0.085), SKIN, bevel=0.01)
box("Neck", "Neck", (0, 0.0, 1.49), (0.13, 0.13, 0.07), SKIN, bevel=0.004)
box("CollarF", "Neck", (0, -0.075, 1.475), (0.22, 0.05, 0.05), PLAID, bevel=0.006)
box("CollarB", "Neck", (0, 0.075, 1.475), (0.22, 0.05, 0.05), PLAID, bevel=0.006)
for sx in (-1, 1): box("CollarS%d" % sx, "Neck", (sx * 0.095, 0.0, 1.475), (0.05, 0.12, 0.05), PLAID, bevel=0.006)
box("Head", "Head", (0, 0.0, 1.62), (0.235, 0.245, 0.235), HEAD, bevel=0.0, head_uv=True)
box("Nose", "Head", (0, -0.131, 1.600), (0.05, 0.04, 0.06), SKIN, bevel=0.004)
box("BeardBlock", "Head", (0, -0.114, 1.53), (0.225, 0.034, 0.07), BEARD, bevel=0.01)
box("BeardChin", "Head", (0, -0.108, 1.495), (0.19, 0.045, 0.045), BEARD, bevel=0.01)
for sx in (-1, 1):
    box("Ear%d" % sx, "Head", (sx * 0.125, 0.0, 1.615), (0.022, 0.05, 0.07), SKIN, bevel=0.004)
box("CapCrown", "Head", (0, 0.005, 1.78), (0.26, 0.27, 0.085), CAP, taper=(0.96, 0.96), bevel=0.014)
box("CapBand", "Head", (0, 0.0, 1.735), (0.255, 0.265, 0.02), CAP, bevel=0.004)
box("CapBrim", "Head", (0, -0.175, 1.745), (0.24, 0.15, 0.014), CAP, bevel=0.006, rot=("X", 0.1))

# ---------------------------------------------------------------- armature (Godot humanoid bone names)
arm_data = bpy.data.armatures.new("Armature")
arm = bpy.data.objects.new("Armature", arm_data)
bpy.context.scene.collection.objects.link(arm)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="EDIT")
B = {}
def bone(name, head, tail, parent=None):
    b = arm_data.edit_bones.new(name)
    w = lambda p: (p[0] * 1.12, p[1] * 1.12, zmap(p[2]))
    b.head, b.tail = w(head), w(tail)
    if parent: b.parent = B[parent]
    B[name] = b
    return b
bone("Hips", (0, 0, 0.86), (0, 0, 0.98))
bone("Spine", (0, 0, 0.98), (0, 0, 1.2), "Hips")
bone("Chest", (0, 0, 1.2), (0, 0, 1.43), "Spine")
bone("Neck", (0, 0, 1.43), (0, 0, 1.52), "Chest")
bone("Head", (0, 0, 1.52), (0, 0, 1.8), "Neck")
for sx in (-1, 1):
    n = "Left" if sx > 0 else "Right"
    x = sx * 0.105
    bone(n + "UpperLeg", (x, 0, 0.86), (x, 0, 0.50), "Hips")
    bone(n + "LowerLeg", (x, 0, 0.50), (x, 0, 0.12), n + "UpperLeg")
    bone(n + "Foot", (x, 0, 0.12), (x, -0.2, 0.04), n + "LowerLeg")
    bone(n + "UpperArm", (sx * 0.265, 0, 1.43), (sx * 0.295, 0, 1.17), "Chest")
    bone(n + "LowerArm", (sx * 0.295, 0, 1.17), (sx * 0.325, 0, 0.89), n + "UpperArm")
    bone(n + "Hand", (sx * 0.325, 0, 0.89), (sx * 0.325, 0, 0.72), n + "LowerArm")
bone("Socket_RightHand", (-0.325, -0.04, 0.80), (-0.325, -0.1, 0.80), "RightHand")
bone("Socket_LeftHand", (0.325, -0.04, 0.80), (0.325, -0.1, 0.80), "LeftHand")
bone("Socket_Head", (0, 0, 1.8), (0, 0, 1.9), "Head")
bone("Socket_Back", (0, 0.15, 1.3), (0, 0.25, 1.3), "Chest")
bpy.ops.object.mode_set(mode="OBJECT")

# ---------------------------------------------------------------- join with rigid weights
for ob, bn in PARTS:
    vg = ob.vertex_groups.new(name=bn)
    vg.add(list(range(len(ob.data.vertices))), 1.0, "REPLACE")
bpy.ops.object.select_all(action="DESELECT")
for ob, _ in PARTS: ob.select_set(True)
bpy.context.view_layer.objects.active = PARTS[0][0]
bpy.ops.object.join()
body = bpy.context.view_layer.objects.active
body.name = "QD_Cole"
# dedupe material slots
seen = {}
for i, s in enumerate(body.material_slots):
    key_ = s.material.name
    if key_ in seen:
        for p in body.data.polygons:
            if p.material_index == i: p.material_index = seen[key_]
    else: seen[key_] = i
for i in reversed(range(len(body.material_slots))):
    if i not in seen.values():
        body.active_material_index = i
        bpy.ops.object.material_slot_remove()
mod = body.modifiers.new("Armature", "ARMATURE"); mod.object = arm
body.parent = arm

# ---------------------------------------------------------------- animation: stepped clips (8 poses per second)
scene = bpy.context.scene
scene.render.fps = 24
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="POSE")
for pb in arm.pose.bones: pb.rotation_mode = "XYZ"
def rot(bone_name, x=0.0, y=0.0, z=0.0):
    arm.pose.bones[bone_name].rotation_euler = (x, y, z)
def key(frame):
    for pb in arm.pose.bones:
        pb.keyframe_insert("rotation_euler", frame=frame)
    arm.pose.bones["Hips"].keyframe_insert("location", frame=frame)
def reset():
    for pb in arm.pose.bones: pb.rotation_euler = (0, 0, 0); pb.location = (0, 0, 0)
def new_action(name):
    reset()
    a = bpy.data.actions.new(name); a.use_fake_user = True
    arm.animation_data_create(); arm.animation_data.action = a
    return a
def stepped(a):
    for layer in a.layers:
        for strip in layer.strips:
            for cb in strip.channelbags:
                for fc in cb.fcurves:
                    for kp in fc.keyframe_points: kp.interpolation = "CONSTANT"
STEP = 3
a = new_action("Idle")
for f in range(1, 49, STEP):
    t = (f - 1) / 48.0 * math.tau
    reset()
    arm.pose.bones["Hips"].location = (0, 0, 0.012 * math.sin(t))
    rot("Chest", 0.02 * math.sin(t)); rot("Head", -0.015 * math.sin(t + 0.5))
    rot("LeftUpperArm", 0, 0, -0.03 + 0.015 * math.sin(t)); rot("RightUpperArm", 0, 0, 0.03 - 0.015 * math.sin(t))
    key(f)
reset(); key(49)
stepped(a)
a = new_action("Walk")
for f in list(range(1, 25, STEP)) + [25]:
    t = (f - 1) / 24.0 * math.tau
    reset()
    s = math.sin(t)
    arm.pose.bones["Hips"].location = (0, 0, -0.02 * abs(math.cos(t)))
    rot("LeftUpperLeg", -0.55 * s); rot("RightUpperLeg", 0.55 * s)
    rot("LeftLowerLeg", 0.6 * max(0.0, math.sin(t + 1.2))); rot("RightLowerLeg", 0.6 * max(0.0, math.sin(t + 1.2 + math.pi)))
    rot("LeftFoot", 0.2 * s); rot("RightFoot", -0.2 * s)
    rot("LeftUpperArm", 0.5 * s); rot("RightUpperArm", -0.5 * s)
    rot("LeftLowerArm", -0.3 - 0.15 * s); rot("RightLowerArm", -0.3 + 0.15 * s)
    rot("Spine", 0, 0, 0.05 * s); rot("Chest", 0, 0, -0.04 * s)
    key(f)
stepped(a)
arm.animation_data.action = None
reset()
bpy.ops.object.mode_set(mode="OBJECT")

# ---------------------------------------------------------------- export
if EXPORT:
    out = os.path.join(ROOT, "assets", "characters", "CHR_QD_Cole.glb")
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=True, export_animation_mode="ACTIONS", export_yup=True)
    print("EXPORTED", out)

# ---------------------------------------------------------------- 4-view render
if RENDER:
    os.makedirs(RENDER, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 420, 620
    sc.world = bpy.data.worlds.new("w"); sc.world.use_nodes = True
    bg = sc.world.node_tree.nodes["Background"]; bg.inputs[0].default_value = (0.05, 0.05, 0.06, 1); bg.inputs[1].default_value = 1.0
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
    cam.data.type = "ORTHO"; cam.data.ortho_scale = 2.0
    l = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); l.data.energy = 3.2; l.rotation_euler = (0.9, 0.2, 0.6); sc.collection.objects.link(l)
    l2 = bpy.data.objects.new("fill", bpy.data.lights.new("fill", "SUN")); l2.data.energy = 1.6; l2.rotation_euler = (1.0, 0.1, 3.6); sc.collection.objects.link(l2)
    for name, ang in (("front", 0), ("q34", 40), ("side", 90), ("back", 180)):
        a = math.radians(ang)
        cam.location = (8 * math.sin(a), -8 * math.cos(a), 0.9)
        cam.rotation_euler = (math.pi / 2, 0, a)
        sc.render.filepath = os.path.join(RENDER, name + ".png")
        bpy.ops.render.render(write_still=True)
print("DONE")
