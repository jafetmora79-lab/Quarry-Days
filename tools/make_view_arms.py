# blender -b --python tools/make_view_arms.py
# Cuts the hero's two arms (fists closed) out of assets/people/hero.glb as rigid first-person arms: assets/people/arms_{right,left}.glb.
# In Godot each one has the handle it holds along +Y through the origin, and the arm running back along +Z. Sizes are the hero's own.
import bpy, math, os
from mathutils import Vector, Matrix
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CURLS = (("Middle1", 60), ("Middle2", 75), ("Middle3", 65), ("Thumb1", 25), ("Thumb2", 35), ("Thumb3", 35))
for side, palm in (("Right", 1.0), ("Left", -1.0)):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(root, "assets/people/hero.glb"))
    arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
    body = [o for o in bpy.data.objects if o.type == 'MESH' and not o.name.startswith("Icosphere")][0]
    arm.animation_data_clear()
    for pb in arm.pose.bones:
        pb.matrix_basis = Matrix()
    bpy.context.view_layer.update()
    head = lambda n: arm.matrix_world @ arm.data.bones['mixamorig:' + side + n].head_local
    wrist, knuckle = head("Hand"), head("HandMiddle1")
    along = knuckle - wrist
    f = along.normalized()
    t = head("HandThumb1") - wrist
    t = (t - f * t.dot(f)).normalized()
    n = t.cross(f)
    for joint, deg in CURLS:
        pb = arm.pose.bones['mixamorig:' + side + 'Hand' + joint]
        at = pb.head.copy()
        R = Matrix.Translation(at) @ Matrix.Rotation(math.radians(deg * palm), 4, t) @ Matrix.Translation(-at)
        pb.matrix = R @ pb.matrix
        bpy.context.view_layer.update()
    centre = wrist + along + (n * 0.29 * palm - t * 0.058 - f * 0.048) * along.length
    names = [side + "Arm", side + "ForeArm", side + "Hand"]
    keep_groups = {g.index for g in body.vertex_groups if any(g.name.endswith(':' + k) for k in names) or (side + "Hand") in g.name}
    keep = {v.index for v in body.data.vertices if sum(g.weight for g in v.groups if g.group in keep_groups) > 0.5}
    bpy.context.view_layer.objects.active = body
    for m in list(body.modifiers):
        if m.type == 'ARMATURE':
            bpy.ops.object.modifier_apply(modifier=m.name)
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.index not in keep], context='VERTS')
    bm.to_mesh(body.data)
    bm.free()
    world = body.matrix_world.copy()
    body.parent = None
    body.data.transform(world)
    body.matrix_world = Matrix()
    # thumb line -> Blender +Z (Godot +Y), fingers -> Blender +Y (Godot -Z)
    src = Matrix((t, f, t.cross(f))).transposed()
    dst = Matrix((Vector((0, 0, 1)), Vector((0, 1, 0)), Vector((0, 0, 1)).cross(Vector((0, 1, 0))))).transposed()
    body.data.transform((dst @ src.inverted()).to_4x4() @ Matrix.Translation(-centre))
    for o in list(bpy.data.objects):
        if o != body:
            bpy.data.objects.remove(o)
    body.vertex_groups.clear()
    body.name = "Arm" + side
    out = os.path.join(root, "assets/people/arms_%s.glb" % side.lower())
    bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_animations=False, export_skins=False)
    print("ARM", side, len(body.data.vertices))
