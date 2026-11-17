"""Cole Harlan, built from scratch to match the reference sheet: a chunky, bevelled low-poly farmhand (cap, bearded face with real volume, plaid shirt with
rolled cuffs, bib overalls with straps, buttons, pocket and rivets, big curled hands, boots). Rigid-skinned onto the game's humanoid bone set (same names and
hierarchy as CHR_QD_Miner, so scripts/art/veil_rig.gd drives it); facing -Z in Godot, his left is -X. Stepped Idle / Walk clips.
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

# ---------------------------------------------------------------- materials (one small nearest-filtered pixel texture each)
MATS = {}
def mat(name, tex, tile=0.16):
    m = bpy.data.materials.new("QD_Cole_" + name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 1.0
    img = bpy.data.images.load(os.path.join(TEX, tex + ".png")); img.pack()
    t = nt.nodes.new("ShaderNodeTexImage"); t.image = img; t.interpolation = "Closest"
    nt.links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
    MATS[name] = (m, tile)
    return MATS[name]
PLAID = mat("Plaid", "plaid", 0.24); DENIM = mat("Denim", "denim", 0.16); PATCH = mat("Patch", "patch", 0.16); STRAP = mat("Strap", "strapdark", 0.16)
CUFF = mat("Cuff", "cuff", 0.16); CAP = mat("Cap", "cap", 0.16); BOOT = mat("Boot", "boot", 0.16); SOLE = mat("Sole", "sole", 0.16)
SKIN = mat("Skin", "skin", 0.16); NOSE = mat("Nose", "nose", 0.16); BEARD = mat("Beard", "beard", 0.16); HAIR = mat("Hair", "hair", 0.16)
BROW = mat("Brow", "brow", 0.16); MOUTH = mat("Mouth", "mouth", 0.16); GOLD = mat("Gold", "gold", 0.16); HEAD = mat("Head", "head", 1.0)

# ---------------------------------------------------------------- geometry helpers
# Modelled facing -Y with his left on +X, then turned half a circle at the end (Godot's forward is -Z = +Y here, his left is -X).
PARTS = []
def finish(bm, name, material, bone, bevel):
    for v in bm.verts:
        v.co.x, v.co.y = -v.co.x, -v.co.y
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    me.materials.append(material[0])
    for p_ in me.polygons: p_.use_smooth = False
    if bevel:
        md = ob.modifiers.new("b", "BEVEL"); md.width = bevel; md.segments = 1; md.limit_method = "ANGLE"
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.modifier_apply(modifier="b")
    PARTS.append((ob, bone))
    return ob

def box(name, bone, center, size, material, bevel=0.012, taper=None, rot=None, head_uv=False):
    """rot: list of (axis, angle) applied about the box centre."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= size[0]; v.co.y *= size[1]; v.co.z *= size[2]
        if taper:
            k = (v.co.z / size[2]) + 0.5
            v.co.x *= 1 + (taper[0] - 1) * k; v.co.y *= 1 + (taper[1] - 1) * k
    for ax_, ang in (rot or []):
        bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(ang, 3, ax_))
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
                # cross layout on a 64x48 map (16 px faces). Before the half turn the face is -Y and his left is +X.
                regions = {(1, -1): (16, 16), (1, 1): (48, 16), (0, 1): (32, 16), (0, -1): (0, 16), (2, 1): (16, 0), (2, -1): (32, 0)}
                ox, oy = regions[(ax, s)]
                if ax == 1:
                    a = (p.x - lo[0]) / size[0]; b = (p.z - lo[2]) / size[2]
                    a = a if s == -1 else 1 - a
                elif ax == 0:
                    a = (p.y - lo[1]) / size[1]; b = (p.z - lo[2]) / size[2]
                    a = a if s == 1 else 1 - a            # the front (-Y) edge is on the left of the +X face... see paint.py
                    a = 1 - a
                else:
                    a = (p.x - lo[0]) / size[0]; b = (p.y - lo[1]) / size[1]
                l[uv].uv = ((ox + a * 16) / 64.0, 1.0 - (oy + (1 - b) * 16) / 48.0)
            else:
                u, v = [(p.y, p.z), (p.x, p.z), (p.x, p.y)][ax]
                l[uv].uv = (u / tl, v / tl)
    return finish(bm, name, material, bone, bevel)

def cyl(name, bone, center, r, depth, material, seg=8):
    """A short disc facing -Y (buttons, rivets)."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=r, depth=abs(depth))
    bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(math.pi / 2, 3, "X"))
    bmesh.ops.translate(bm, verts=bm.verts, vec=center)
    uv = bm.loops.layers.uv.new("UV")
    for f in bm.faces:
        for l in f.loops: l[uv].uv = (l.vert.co.x * 8 % 1.0, l.vert.co.z * 8 % 1.0)
    return finish(bm, name, material, bone, 0.0)

# ---------------------------------------------------------------- the body (metres; figure ~1.60 m, head and cap ~26 % of it, like the sheet)
for sx in (-1, 1):
    n = "Left" if sx > 0 else "Right"
    x = sx * 0.107
    box("Sole%d" % sx, n + "Foot", (x, -0.03, 0.022), (0.215, 0.32, 0.045), SOLE, bevel=0.008)
    box("Boot%d" % sx, n + "Foot", (x, -0.035, 0.09), (0.205, 0.29, 0.09), BOOT, bevel=0.016)
    box("Toe%d" % sx, n + "Toes", (x, -0.15, 0.075), (0.195, 0.11, 0.07), BOOT, bevel=0.02)
    box("Heel%d" % sx, n + "Foot", (x, 0.10, 0.05), (0.19, 0.07, 0.05), SOLE, bevel=0.008)
    box("Tongue%d" % sx, n + "Foot", (x, -0.07, 0.135), (0.12, 0.08, 0.05), BOOT, bevel=0.012)
    box("Shaft%d" % sx, n + "LowerLeg", (x, 0.02, 0.145), (0.2, 0.21, 0.06), BOOT, bevel=0.014)
    box("Cuff%d" % sx, n + "LowerLeg", (x, 0.0, 0.19), (0.24, 0.235, 0.085), CUFF, bevel=0.012)
    box("CuffEdge%d" % sx, n + "LowerLeg", (x, 0.0, 0.236), (0.245, 0.24, 0.016), STRAP, bevel=0.004)
    box("Shin%d" % sx, n + "LowerLeg", (x, 0.0, 0.40), (0.215, 0.205, 0.33), DENIM, bevel=0.014)
    box("Knee%d" % sx, n + "LowerLeg", (x, -0.108, 0.375), (0.13, 0.016, 0.115), PATCH, bevel=0.006)
    box("Thigh%d" % sx, n + "UpperLeg", (x, 0.0, 0.60), (0.22, 0.21, 0.23), DENIM, bevel=0.014)
box("Pelvis", "Hips", (0, 0.0, 0.665), (0.44, 0.23, 0.15), DENIM, bevel=0.016)
box("Waist", "Hips", (0, -0.121, 0.705), (0.45, 0.022, 0.055), STRAP, bevel=0.006)
box("WaistBack", "Hips", (0, 0.121, 0.705), (0.45, 0.022, 0.055), STRAP, bevel=0.006)
for rx in (-0.19, -0.065, 0.065, 0.19):
    cyl("Rivet%.2f" % rx, "Hips", (rx, -0.135, 0.705), 0.011, 0.012, GOLD, seg=6)
box("ShirtLow", "Spine", (0, 0.0, 0.79), (0.43, 0.235, 0.14), PLAID, bevel=0.014)
box("ShirtMid", "Chest", (0, 0.0, 0.925), (0.45, 0.245, 0.14), PLAID, bevel=0.016)
box("ShirtHigh", "UpperChest", (0, 0.0, 1.05), (0.46, 0.245, 0.11), PLAID, bevel=0.016)
box("Bib", "Spine", (0, -0.127, 0.86), (0.375, 0.02, 0.30), DENIM, bevel=0.008)
box("BibTop", "Chest", (0, -0.127, 1.0), (0.375, 0.02, 0.05), DENIM, bevel=0.008)
box("PocketFrame", "Chest", (0, -0.14, 0.855), (0.245, 0.014, 0.125), PATCH, bevel=0.008)
box("PocketIn", "Chest", (0, -0.148, 0.855), (0.205, 0.012, 0.09), DENIM, bevel=0.005)
box("PocketFlap", "Chest", (0, -0.152, 0.905), (0.215, 0.012, 0.03), STRAP, bevel=0.004)
box("BackBib", "Spine", (0, 0.127, 0.86), (0.375, 0.02, 0.30), DENIM, bevel=0.008)
box("BackPocket", "Spine", (0, 0.14, 0.835), (0.22, 0.014, 0.12), PATCH, bevel=0.008)
for sx in (-1, 1):
    n = "Left" if sx > 0 else "Right"
    box("StrapFront%d" % sx, "UpperChest", (sx * 0.15, -0.127, 1.075), (0.062, 0.02, 0.15), STRAP, bevel=0.006)
    box("StrapTop%d" % sx, "UpperChest", (sx * 0.15, 0.0, 1.135), (0.062, 0.27, 0.024), STRAP, bevel=0.006)
    box("StrapBack%d" % sx, "UpperChest", (sx * 0.15, 0.127, 1.03), (0.062, 0.02, 0.22), STRAP, bevel=0.006)
    cyl("Button%d" % sx, "UpperChest", (sx * 0.15, -0.14, 1.0), 0.026, 0.018, GOLD, seg=8)
    cyl("ButtonBack%d" % sx, "UpperChest", (sx * 0.15, 0.14, 0.99), 0.024, 0.018, GOLD, seg=8)
    ax = sx * 0.31
    box("Shoulder%d" % sx, n + "Shoulder", (sx * 0.255, 0.0, 1.06), (0.15, 0.19, 0.11), PLAID, bevel=0.016)
    box("Sleeve%d" % sx, n + "UpperArm", (ax, 0.0, 0.955), (0.17, 0.19, 0.17), PLAID, bevel=0.014)
    box("CuffRoll%d" % sx, n + "UpperArm", (ax, 0.0, 0.84), (0.195, 0.215, 0.09), PLAID, bevel=0.016)
    box("CuffLip%d" % sx, n + "UpperArm", (ax, 0.0, 0.792), (0.2, 0.22, 0.014), PLAID, bevel=0.004)
    box("Forearm%d" % sx, n + "LowerArm", (ax + sx * 0.012, 0.0, 0.71), (0.125, 0.14, 0.15), SKIN, bevel=0.012)
    hx = ax + sx * 0.018
    box("Wrist%d" % sx, n + "LowerArm", (hx, 0.0, 0.625), (0.115, 0.125, 0.03), SKIN, bevel=0.008)
    box("Palm%d" % sx, n + "Hand", (hx, 0.0, 0.565), (0.12, 0.09, 0.095), SKIN, bevel=0.012)
    for i, (fo, fl) in enumerate(((-0.045, 0.075), (-0.015, 0.088), (0.015, 0.082), (0.045, 0.066))):
        box("Finger%d_%d" % (sx, i), n + "Hand", (hx + fo, -0.056, 0.53 - fl / 2), (0.028, 0.045, fl), SKIN, bevel=0.007)
        box("Tip%d_%d" % (sx, i), n + "Hand", (hx + fo, -0.085, 0.49 - fl * 0.5), (0.027, 0.04, 0.045), SKIN, bevel=0.007)
    box("Thumb%d" % sx, n + "Hand", (hx - sx * 0.07, -0.05, 0.54), (0.045, 0.06, 0.09), SKIN, bevel=0.01, rot=[("Y", sx * 0.25)])
box("Neck", "Neck", (0, 0.0, 1.155), (0.13, 0.13, 0.07), SKIN, bevel=0.008)
box("CollarBack", "Neck", (0, 0.082, 1.15), (0.23, 0.03, 0.055), PLAID, bevel=0.006)
for sx in (-1, 1):
    box("CollarSide%d" % sx, "Neck", (sx * 0.1, 0.0, 1.15), (0.03, 0.16, 0.055), PLAID, bevel=0.006)
    box("CollarFlap%d" % sx, "Neck", (sx * 0.065, -0.095, 1.145), (0.11, 0.026, 0.07), PLAID, bevel=0.006, rot=[("Z", sx * -0.5)])
box("Head", "Head", (0, 0.0, 1.315), (0.34, 0.30, 0.265), HEAD, bevel=0.0, head_uv=True)
box("Nose", "Head", (0, -0.172, 1.285), (0.07, 0.075, 0.08), NOSE, bevel=0.012)
for sx in (-1, 1):
    box("Brow%d" % sx, "Head", (sx * 0.075, -0.156, 1.375), (0.095, 0.02, 0.03), BROW, bevel=0.006)
    box("Ear%d" % sx, "Head", (sx * 0.19, 0.0, 1.30), (0.035, 0.075, 0.095), SKIN, bevel=0.008)
    box("EarIn%d" % sx, "Head", (sx * 0.198, -0.004, 1.30), (0.014, 0.04, 0.05), NOSE, bevel=0.003)
    box("Sideburn%d" % sx, "Head", (sx * 0.176, 0.01, 1.34), (0.022, 0.14, 0.12), HAIR, bevel=0.006)
    box("BeardSide%d" % sx, "Head", (sx * 0.17, -0.075, 1.215), (0.03, 0.16, 0.085), BEARD, bevel=0.008)
box("BeardJaw", "Head", (0, -0.163, 1.2), (0.30, 0.04, 0.095), BEARD, bevel=0.012)
box("BeardChin", "Head", (0, -0.15, 1.165), (0.21, 0.07, 0.04), BEARD, bevel=0.012)
box("Goatee", "Head", (0, -0.178, 1.175), (0.11, 0.03, 0.05), BEARD, bevel=0.01)
box("Moustache", "Head", (0, -0.18, 1.245), (0.17, 0.03, 0.028), BEARD, bevel=0.008)
box("Mouth", "Head", (0, -0.184, 1.212), (0.075, 0.012, 0.018), MOUTH, bevel=0.003)
box("HairBack", "Head", (0, 0.115, 1.345), (0.35, 0.075, 0.17), HAIR, bevel=0.01)
box("CapCrown", "Head", (0, 0.0, 1.525), (0.375, 0.345, 0.17), CAP, taper=(0.92, 0.92), bevel=0.02)
box("CapBand", "Head", (0, 0.0, 1.447), (0.385, 0.355, 0.045), CAP, bevel=0.012)
box("CapPanel", "Head", (0, -0.165, 1.50), (0.30, 0.03, 0.12), CAP, bevel=0.01)
box("CapButton", "Head", (0, 0.0, 1.615), (0.04, 0.04, 0.02), CAP, bevel=0.004)
box("BrimMid", "Head", (0, -0.235, 1.43), (0.28, 0.14, 0.022), CAP, bevel=0.008, rot=[("X", 0.1)])
for sx in (-1, 1):
    box("BrimWing%d" % sx, "Head", (sx * 0.15, -0.215, 1.432), (0.11, 0.15, 0.022), CAP, bevel=0.008, rot=[("X", 0.08), ("Z", sx * 0.45)])

# ---------------------------------------------------------------- armature: the game's humanoid names and hierarchy (Miner's), same facing and sides
arm_data = bpy.data.armatures.new("Armature")
arm = bpy.data.objects.new("Armature", arm_data)
bpy.context.scene.collection.objects.link(arm)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="EDIT")
B = {}
def bone(name, head, tail, parent=None):
    b = arm_data.edit_bones.new(name)
    w = lambda p: (-p[0], -p[1], p[2])
    b.head, b.tail = w(head), w(tail)
    if parent: b.parent = B[parent]
    B[name] = b
bone("Hips", (0, 0, 0.62), (0, 0, 0.72))
bone("Spine", (0, 0, 0.72), (0, 0, 0.86), "Hips")
bone("Chest", (0, 0, 0.86), (0, 0, 0.98), "Spine")
bone("UpperChest", (0, 0, 0.98), (0, 0, 1.12), "Chest")
bone("Neck", (0, 0, 1.12), (0, 0, 1.2), "UpperChest")
bone("Head", (0, 0, 1.2), (0, 0, 1.58), "Neck")
for sx in (-1, 1):
    n = "Left" if sx > 0 else "Right"
    x = sx * 0.107
    bone(n + "UpperLeg", (x, 0, 0.62), (x, 0.01, 0.36), "Hips")
    bone(n + "LowerLeg", (x, 0.01, 0.36), (x, 0.0, 0.14), n + "UpperLeg")
    bone(n + "Foot", (x, 0.0, 0.14), (x, -0.11, 0.035), n + "LowerLeg")
    bone(n + "Toes", (x, -0.11, 0.035), (x, -0.24, 0.035), n + "Foot")
    bone(n + "Shoulder", (sx * 0.04, 0, 1.10), (sx * 0.21, 0, 1.08), "UpperChest")
    bone(n + "UpperArm", (sx * 0.22, 0, 1.08), (sx * 0.325, 0.0, 0.80), n + "Shoulder")
    bone(n + "LowerArm", (sx * 0.325, 0.0, 0.80), (sx * 0.335, -0.01, 0.62), n + "UpperArm")
    bone(n + "Hand", (sx * 0.335, -0.01, 0.62), (sx * 0.34, -0.03, 0.44), n + "LowerArm")
bone("Socket_RightHand", (-0.34, -0.06, 0.54), (-0.34, -0.14, 0.54), "RightHand")
bone("Socket_LeftHand", (0.34, -0.06, 0.54), (0.34, -0.14, 0.54), "LeftHand")
bone("Socket_Head", (0, 0, 1.58), (0, 0, 1.68), "Head")
bone("Socket_Back", (0, 0.13, 0.95), (0, 0.23, 0.95), "UpperChest")
bpy.ops.object.mode_set(mode="OBJECT")

# ---------------------------------------------------------------- rigid skin, join
for ob, bn in PARTS:
    vg = ob.vertex_groups.new(name=bn)
    vg.add(list(range(len(ob.data.vertices))), 1.0, "REPLACE")
bpy.ops.object.select_all(action="DESELECT")
for ob, _ in PARTS: ob.select_set(True)
bpy.context.view_layer.objects.active = PARTS[0][0]
bpy.ops.object.join()
body = bpy.context.view_layer.objects.active
body.name = "QD_Cole_Body"
seen = {}
for i, s in enumerate(body.material_slots):
    k = s.material.name
    if k in seen:
        for p in body.data.polygons:
            if p.material_index == i: p.material_index = seen[k]
    else: seen[k] = i
for i in reversed(range(len(body.material_slots))):
    if i not in seen.values():
        body.active_material_index = i
        bpy.ops.object.material_slot_remove()
mod = body.modifiers.new("Armature", "ARMATURE"); mod.object = arm
body.parent = arm
tris = sum(len(p.vertices) - 2 for p in body.data.polygons)
print("TRIS", tris, "MATERIALS", len(body.data.materials))

# ---------------------------------------------------------------- stepped clips (8 poses a second)
bpy.context.scene.render.fps = 24
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="POSE")
for pb in arm.pose.bones: pb.rotation_mode = "XYZ"
def rot(n, x=0.0, y=0.0, z=0.0): arm.pose.bones[n].rotation_euler = (x, y, z)
def key(frame):
    for pb in arm.pose.bones: pb.keyframe_insert("rotation_euler", frame=frame)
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
a = new_action("Idle")
for f in range(1, 49, 3):
    t = (f - 1) / 48.0 * math.tau
    reset()
    arm.pose.bones["Hips"].location = (0, 0, 0.008 * math.sin(t))
    rot("Chest", 0.02 * math.sin(t)); rot("Head", -0.015 * math.sin(t + 0.5))
    key(f)
reset(); key(49)
stepped(a)
a = new_action("Walk")
for f in list(range(1, 25, 3)) + [25]:
    t = (f - 1) / 24.0 * math.tau
    s = math.sin(t)
    reset()
    arm.pose.bones["Hips"].location = (0, 0, -0.015 * abs(math.cos(t)))
    rot("LeftUpperLeg", -0.5 * s); rot("RightUpperLeg", 0.5 * s)
    rot("LeftLowerLeg", 0.55 * max(0.0, math.sin(t + 1.2))); rot("RightLowerLeg", 0.55 * max(0.0, math.sin(t + 1.2 + math.pi)))
    rot("LeftUpperArm", 0.45 * s); rot("RightUpperArm", -0.45 * s)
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

# ---------------------------------------------------------------- four views on a dark ground, soft ambient light
if RENDER:
    os.makedirs(RENDER, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 440, 640
    sc.world = bpy.data.worlds.new("w"); sc.world.use_nodes = True
    bg = sc.world.node_tree.nodes["Background"]; bg.inputs[0].default_value = (0.045, 0.04, 0.07, 1); bg.inputs[1].default_value = 1.0
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
    cam.data.type = "ORTHO"; cam.data.ortho_scale = 1.95
    def sun(name, e, euler, col=(1, 1, 1)):
        l = bpy.data.objects.new(name, bpy.data.lights.new(name, "SUN")); l.data.energy = e; l.data.color = col; l.data.angle = 0.6
        l.rotation_euler = euler; sc.collection.objects.link(l)
    sun("key", 1.8, (0.9, 0.2, 0.5), (1.0, 0.92, 0.82))
    sun("fill", 1.0, (1.0, 0.1, 3.8), (0.82, 0.86, 1.0))
    sun("top", 0.6, (0.1, 0, 0))
    sun("under", 0.5, (math.pi - 0.5, 0, 1.0), (1.0, 0.9, 0.8))
    for name, ang in (("front", 0), ("q34", 38), ("side", 90), ("back", 180)):
        a = math.radians(ang)
        cam.location = (8 * math.sin(a), 8 * math.cos(a), 0.8)
        d = Vector((0, 0, 0.8)) - cam.location
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(RENDER, name + ".png")
        bpy.ops.render.render(write_still=True)
print("DONE")
