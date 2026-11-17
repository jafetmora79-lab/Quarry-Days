"""Cole from the Meshy model: import C:\\Users\\Themo\\Downloads\\meshy-model.glb (one 10k-triangle textured mesh, no rig), stand it on the floor at game scale,
face -Z in Godot, replace the 3 x 4096 maps with one 512 px colour texture (nearest filtered), bind it to the game's humanoid bone set (the same names and
hierarchy as CHR_QD_Miner) with automatic weights, and export assets/characters/CHR_QD_Cole.glb with stepped Idle / Walk clips.
  blender -b --factory-startup -P tools/character_cole/meshy_rig.py -- <meshy.glb> [--pose-test <out.png>] [--no-export]"""
import bpy, bmesh, math, os, sys
from mathutils import Vector, Matrix
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SRC = argv[0]
POSE_TEST = argv[argv.index("--pose-test") + 1] if "--pose-test" in argv else None
EXPORT = "--no-export" not in argv
HEIGHT = 1.78
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
body = next(o for o in bpy.data.objects if o.type == "MESH")
for o in list(bpy.data.objects):
    if o is not body: bpy.data.objects.remove(o)
body.parent = None
bpy.context.view_layer.objects.active = body
bpy.ops.object.select_all(action="DESELECT"); body.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
body.name = "QD_Cole_Body"; body.data.name = "QD_Cole_Body"

# ---- scale to the game, feet on the floor, centred, turned to face +Y here (= -Z in Godot, like the rest of the cast)
zs = [v.co.z for v in body.data.vertices]
h = max(zs) - min(zs)
k = HEIGHT / h
xs = [v.co.x for v in body.data.vertices]; ys = [v.co.y for v in body.data.vertices]
cx = (max(xs) + min(xs)) / 2.0
m = Matrix.Rotation(math.pi, 4, "Z") @ Matrix.Scale(k, 4) @ Matrix.Translation((-cx, 0.0, -min(zs)))
body.data.transform(m)
body.data.update()
print("SCALE", k, "HEIGHT", HEIGHT)

# ---- one small colour texture, nearest filtered: the source's normal and metallic maps are dropped
src_mat = body.data.materials[0]
base_img = None
for n in src_mat.node_tree.nodes:
    if n.type == "TEX_IMAGE" and n.image and "metallic" not in n.image.name and n.image.name != "normal":
        base_img = n.image
        break
size = 512
base_img.scale(size, size)
base_img.pack()
mat = bpy.data.materials.new("QD_Cole_Meshy")
mat.use_nodes = True
b = mat.node_tree.nodes["Principled BSDF"]
b.inputs["Roughness"].default_value = 1.0
b.inputs["Metallic"].default_value = 0.0
t = mat.node_tree.nodes.new("ShaderNodeTexImage"); t.image = base_img; t.interpolation = "Closest"
mat.node_tree.links.new(t.outputs["Color"], b.inputs["Base Color"])
body.data.materials.clear(); body.data.materials.append(mat)
base_img.name = "T_QD_Cole"

# ---- armature: the game's humanoid names / hierarchy, joint positions scaled from the sheet's measurements (figure 1.65 m there)
S = HEIGHT / 1.65
arm_data = bpy.data.armatures.new("Armature")
arm = bpy.data.objects.new("Armature", arm_data)
bpy.context.scene.collection.objects.link(arm)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="EDIT")
B = {}
def bone(name, head, tail, parent=None):
    e = arm_data.edit_bones.new(name)
    w = lambda p: (-p[0] * S, -p[1] * S, p[2] * S)           # modelled facing -Y with his left on +X; turned half a circle like the mesh
    e.head, e.tail = w(head), w(tail)
    if parent: e.parent = B[parent]
    B[name] = e
bone("Hips", (0, 0, 0.62), (0, 0, 0.72))
bone("Spine", (0, 0, 0.72), (0, 0, 0.86), "Hips")
bone("Chest", (0, 0, 0.86), (0, 0, 0.98), "Spine")
bone("UpperChest", (0, 0, 0.98), (0, 0, 1.12), "Chest")
bone("Neck", (0, 0, 1.12), (0, 0, 1.2), "UpperChest")
bone("Head", (0, 0, 1.2), (0, 0, 1.58), "Neck")
for sx in (-1, 1):
    n = "Left" if sx > 0 else "Right"
    x = sx * 0.127
    bone(n + "UpperLeg", (x, 0, 0.62), (x, 0.01, 0.36), "Hips")
    bone(n + "LowerLeg", (x, 0.01, 0.36), (x, 0.0, 0.14), n + "UpperLeg")
    bone(n + "Foot", (x, 0.0, 0.14), (x, -0.11, 0.035), n + "LowerLeg")
    bone(n + "Toes", (x, -0.11, 0.035), (x, -0.24, 0.035), n + "Foot")
    bone(n + "Shoulder", (sx * 0.05, 0, 1.12), (sx * 0.21, 0, 1.11), "UpperChest")
    bone(n + "UpperArm", (sx * 0.23, 0, 1.11), (sx * 0.30, 0.0, 0.81), n + "Shoulder")
    bone(n + "LowerArm", (sx * 0.30, 0.0, 0.81), (sx * 0.325, -0.01, 0.64), n + "UpperArm")
    bone(n + "Hand", (sx * 0.325, -0.01, 0.64), (sx * 0.33, -0.03, 0.47), n + "LowerArm")
bone("Socket_RightHand", (-0.33, -0.06, 0.55), (-0.33, -0.14, 0.55), "RightHand")
bone("Socket_LeftHand", (0.33, -0.06, 0.55), (0.33, -0.14, 0.55), "LeftHand")
bone("Socket_Head", (0, 0, 1.58), (0, 0, 1.68), "Head")
bone("Socket_Back", (0, 0.13, 0.95), (0, 0.23, 0.95), "UpperChest")
bpy.ops.object.mode_set(mode="OBJECT")

# ---- automatic weights (sockets carry none)
bpy.ops.object.select_all(action="DESELECT")
body.select_set(True); arm.select_set(True)
bpy.context.view_layer.objects.active = arm
for b_ in arm_data.bones:
    b_.use_deform = not b_.name.startswith("Socket_")
bpy.ops.object.parent_set(type="ARMATURE_NAME")          # empty groups; heat weighting fails on this mesh, so weights come from the bone segments below
deform = [b_ for b_ in arm_data.bones if b_.use_deform]
segs = [(b_.name, b_.head_local.copy(), b_.tail_local.copy()) for b_ in deform]
def seg_dist(p, a_, b_):
    ab = b_ - a_
    t_ = max(0.0, min(1.0, (p - a_).dot(ab) / max(ab.length_squared, 1e-9)))
    return (p - (a_ + ab * t_)).length
groups = {n_: (body.vertex_groups.get(n_) or body.vertex_groups.new(name=n_)) for n_, _, _ in segs}
for v in body.data.vertices:
    ds = sorted(((seg_dist(v.co, h_, t2), n_) for n_, h_, t2 in segs))[:3]
    ws = [1.0 / (max(d_, 0.004) ** 4) for d_, _ in ds]
    tot = sum(ws)
    for (d_, n_), w_ in zip(ds, ws):
        if w_ / tot > 0.02:
            groups[n_].add([v.index], w_ / tot, "REPLACE")
print("WEIGHT_GROUPS", len(groups))
bpy.context.view_layer.update()

# ---- stepped clips
bpy.context.scene.render.fps = 24
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="POSE")
for pb in arm.pose.bones: pb.rotation_mode = "XYZ"
def rot(n, x=0.0, y=0.0, z=0.0): arm.pose.bones[n].rotation_euler = (x, y, z)
def key(f):
    for pb in arm.pose.bones: pb.keyframe_insert("rotation_euler", frame=f)
    arm.pose.bones["Hips"].keyframe_insert("location", frame=f)
def reset():
    for pb in arm.pose.bones: pb.rotation_euler = (0, 0, 0); pb.location = (0, 0, 0)
def new_action(name):
    reset(); a = bpy.data.actions.new(name); a.use_fake_user = True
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
    t_ = (f - 1) / 48.0 * math.tau
    reset(); arm.pose.bones["Hips"].location = (0, 0, 0.008 * math.sin(t_))
    rot("Chest", 0.02 * math.sin(t_)); rot("Head", -0.015 * math.sin(t_ + 0.5)); key(f)
reset(); key(49); stepped(a)
a = new_action("Walk")
for f in list(range(1, 25, 3)) + [25]:
    t_ = (f - 1) / 24.0 * math.tau; s = math.sin(t_)
    reset(); arm.pose.bones["Hips"].location = (0, 0, -0.015 * abs(math.cos(t_)))
    rot("LeftUpperLeg", -0.5 * s); rot("RightUpperLeg", 0.5 * s)
    rot("LeftLowerLeg", 0.55 * max(0.0, math.sin(t_ + 1.2))); rot("RightLowerLeg", 0.55 * max(0.0, math.sin(t_ + 1.2 + math.pi)))
    rot("LeftUpperArm", 0.45 * s); rot("RightUpperArm", -0.45 * s)
    rot("Spine", 0, 0, 0.05 * s); rot("Chest", 0, 0, -0.04 * s); key(f)
stepped(a)
arm.animation_data.action = None
reset()
bpy.ops.object.mode_set(mode="OBJECT")

# ---- optional deformation check: a walk-like pose rendered from the front and the side
if POSE_TEST:
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")
    rot("LeftUpperLeg", -0.6); rot("RightUpperLeg", 0.5); rot("LeftLowerLeg", 0.5)
    rot("LeftUpperArm", 0.7); rot("RightUpperArm", -0.6); rot("LeftLowerArm", -0.6)
    rot("Spine", 0, 0, 0.1)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    ev = body.evaluated_get(dg)
    mv = max((ev.data.vertices[i].co - body.data.vertices[i].co).length for i in range(len(body.data.vertices)))
    print("POSE_MAX_DISPLACEMENT", round(mv, 3), "modifiers", [m_.type for m_ in body.modifiers], "parent", body.parent.name if body.parent else None)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"; sc.render.resolution_x, sc.render.resolution_y = 400, 640
    sc.view_settings.view_transform = "Standard"
    sc.world = bpy.data.worlds.new("w"); sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.05, 0.05, 0.07, 1)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); sc.collection.objects.link(cam); sc.camera = cam
    cam.data.type = "ORTHO"; cam.data.ortho_scale = 2.2
    for e, eu in ((2.5, (0.9, 0.2, 0.5)), (1.0, (1, 0.1, 3.8))):
        l = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN")); l.data.energy = e; l.rotation_euler = eu; sc.collection.objects.link(l)
    for i, az in enumerate((180, 90)):                  # the character faces +Y here: from +Y is the front
        a_ = math.radians(az); d = Vector((math.sin(a_), -math.cos(a_), 0))
        cam.location = Vector((0, 0, 0.9)) + d * 8; cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = POSE_TEST.replace(".png", "_%d.png" % i); bpy.ops.render.render(write_still=True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")
    reset()
    bpy.ops.object.mode_set(mode="OBJECT")

if EXPORT:
    out = os.path.join(ROOT, "assets", "characters", "CHR_QD_Cole.glb")
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_animations=True, export_animation_mode="ACTIONS", export_yup=True)
    print("EXPORTED", out, os.path.getsize(out))
print("MESHY_DONE")
