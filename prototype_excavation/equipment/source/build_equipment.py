"""Cleans the Meshy equipment and builds the buckets and stakes.
  blender -b --factory-startup -P build_equipment.py

Conventions (the game's own tool convention): in Godot, +Y is up / along a tool's handle and -Z is the working end. In Blender
terms (the glTF exporter converts) that is +Z up and +Y forward. A hand tool's origin is its main grip; anything that stands
on the ground has its origin on the ground."""
import bpy, bmesh, math, os, colorsys, json
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
REF = HERE + '/raw/'
OUT = os.path.dirname(HERE) + '/'
FILL = {}     # model -> sizes for the material fill mesh (Godot 4.3 drops glTF extras, so they go in equipment.json)
PENDING = {}


def fresh():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def load(path, name):
    """One clean mesh object, transforms applied, rig leftovers removed."""
    fresh()
    bpy.ops.import_scene.gltf(filepath=path)
    meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH' and o.data.materials]
    world = {o: o.matrix_world.copy() for o in meshes}
    for o in meshes:
        o.parent = None
        o.modifiers.clear()
        o.vertex_groups.clear()
        o.data.transform(world[o])
        o.matrix_world = Matrix.Identity(4)
    for o in list(bpy.context.scene.objects):
        if o not in meshes:
            bpy.data.objects.remove(o)
    bpy.ops.object.select_all(action='DESELECT')
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = meshes[0]
    obj.name = obj.data.name = name
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-6)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    bm.to_mesh(obj.data)
    bm.free()
    return obj


def tidy_material(obj, name, size=1024):
    for m in obj.data.materials:
        m.name = name
        bsdf = m.node_tree.nodes.get('Principled BSDF')
        if bsdf:
            bsdf.inputs['Metallic'].default_value = 0.0
            bsdf.inputs['Roughness'].default_value = 0.75
    for img in bpy.data.images:
        if img.size[0] > size:
            img.scale(size, size)
            img.pack()


def apply(obj, matrix):
    obj.data.transform(matrix)
    obj.data.update()


def bounds(obj):
    pts = [v.co for v in obj.data.vertices]
    return (Vector([min(p[i] for p in pts) for i in range(3)]), Vector([max(p[i] for p in pts) for i in range(3)]))


def empty(name, at, parent=None, **props):
    e = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(e)
    e.empty_display_size = 0.04
    e.parent = parent
    e.location = Vector(at) - (parent.matrix_world.translation if parent else Vector())
    PENDING.update(props)
    return e


def child(obj, parent, pivot):
    """Makes `obj` a child of `parent` that turns about `pivot`."""
    pivot = Vector(pivot)
    obj.data.transform(Matrix.Translation(-pivot))
    obj.parent = parent
    obj.location = pivot


def split_islands(obj, pick, name):
    """Moves the connected pieces for which pick(centre, size) is true into a new object."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    seen, chosen = set(), set()
    for v in bm.verts:
        if v in seen:
            continue
        stack, part = [v], [v]
        seen.add(v)
        while stack:
            a = stack.pop()
            for e in a.link_edges:
                b = e.other_vert(a)
                if b not in seen:
                    seen.add(b)
                    stack.append(b)
                    part.append(b)
        lo = Vector([min(p.co[i] for p in part) for i in range(3)])
        hi = Vector([max(p.co[i] for p in part) for i in range(3)])
        if pick((lo + hi) / 2, hi - lo):
            chosen.update(x.index for x in part)
    bm.free()
    assert chosen, 'nothing to split for ' + name
    new = obj.copy()
    new.data = obj.data.copy()
    new.name = new.data.name = name
    bpy.context.scene.collection.objects.link(new)
    for o, keep in ((new, True), (obj, False)):
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bm.verts.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if (v.index in chosen) != keep], context='VERTS')
        bm.to_mesh(o.data)
        bm.free()
    return new


def export(name):
    if PENDING:
        FILL[name] = dict(PENDING)
        PENDING.clear()
    bpy.ops.export_scene.gltf(filepath=OUT + name + '.glb', export_format='GLB', export_extras=True, export_yup=True,
                              export_image_format='JPEG', export_image_quality=90, export_animations=False)
    tris = sum(len(p.vertices) - 2 for o in bpy.context.scene.objects if o.type == 'MESH' for p in o.data.polygons)
    print('BUILT', name, 'tris', tris, 'KB', os.path.getsize(OUT + name + '.glb') // 1024)


# ------------------------------------------------------------------ the three generated tools

def square_shovel():
    o = load(REF + 'shovel_square.glb', 'Shovel')
    # the shaft lies at a slant in the Y-Z plane: find its direction from the vertices near the middle line
    pts = [v.co for v in o.data.vertices if abs(v.co.x) < 0.035 and -0.05 < v.co.z < 0.3]
    cy = sum(p.y for p in pts) / len(pts)
    cz = sum(p.z for p in pts) / len(pts)
    syy = sum((p.y - cy) ** 2 for p in pts)
    szz = sum((p.z - cz) ** 2 for p in pts)
    syz = sum((p.y - cy) * (p.z - cz) for p in pts)
    lean = 0.5 * math.atan2(2 * syz, szz - syy)          # angle of the shaft from +Z towards +Y
    apply(o, Matrix.Rotation(lean, 4, 'X'))
    apply(o, Matrix.Rotation(math.pi, 4, 'Y'))            # blade up, D-grip down; the pan still faces -Y
    lo, hi = bounds(o)
    apply(o, Matrix.Scale(0.92 / (hi.z - lo.z), 4))
    lo, hi = bounds(o)
    grip_z = lo.z + 0.028                                  # middle of the D-grip bar
    bar = [v.co for v in o.data.vertices if v.co.z < grip_z + 0.015]
    gy = sum(p.y for p in bar) / len(bar)
    gx = sum(p.x for p in bar) / len(bar)
    apply(o, Matrix.Translation((-gx, -gy, -grip_z)))
    tidy_material(o, 'SquareShovel')
    lo, hi = bounds(o)
    pan = [v.co for v in o.data.vertices if v.co.z > hi.z - 0.2]
    width = max(p.x for p in pan) - min(p.x for p in pan)
    depth = max(p.y for p in pan) - min(p.y for p in pan)
    mid_y = (max(p.y for p in pan) + min(p.y for p in pan)) / 2
    empty('Grip', (0, 0, 0), o)
    band = [v.co for v in o.data.vertices if 0.3 < v.co.z < 0.42 and abs(v.co.x) < 0.06]
    empty('Grip2', (0, sum(p.y for p in band) / len(band), 0.36), o)
    empty('Tip', (0, mid_y, hi.z), o)
    empty('LoadPoint', (0, mid_y - depth * 0.1, hi.z - 0.1), o, fill_radius=round(width * 0.36, 3), pan_width=round(width, 3))
    print('PAN width', round(width, 3), 'depth', round(depth, 3), 'lean_deg', round(math.degrees(lean), 1))
    export('shovel_square')


def rake():
    o = load(REF + 'rake.glb', 'Rake')
    apply(o, Matrix.Rotation(math.pi / 2, 4, 'X'))        # handle up, head on top, teeth forward (+Y)
    lo, hi = bounds(o)
    apply(o, Matrix.Scale(1.2 / (hi.z - lo.z), 4))
    lo, hi = bounds(o)
    butt = [v.co for v in o.data.vertices if v.co.z < lo.z + 0.25]
    cx = sum(p.x for p in butt) / len(butt)
    cy = sum(p.y for p in butt) / len(butt)
    apply(o, Matrix.Translation((-cx, -cy, -(lo.z + 0.15))))
    tidy_material(o, 'Rake')
    lo, hi = bounds(o)
    empty('Grip', (0, 0, 0), o)
    empty('Grip2', (0, 0, 0.45), o)
    empty('Tip', (0, hi.y, hi.z - 0.04), o)
    export('rake')


def survey_level():
    o = load(REF + 'survey_level.glb', 'Tripod')
    apply(o, Matrix.Rotation(math.pi, 4, 'Z'))            # the lens looks forward
    head = split_islands(o, lambda c, s: c.z > 0.18, 'Head')
    lo, hi = bounds(o)
    top = bounds(head)[1].z
    scale = 1.35 / (top - lo.z)
    axis = Vector((0.0, -0.08, 0.0))                       # the dial's upright axis (after the half turn)
    move = Matrix.Scale(scale, 4) @ Matrix.Translation((-axis.x, -axis.y, -lo.z))
    apply(o, move)
    apply(head, move)
    pivot = (0, 0, bounds(head)[0].z)
    child(head, o, pivot)
    tidy_material(o, 'SurveyLevel')
    empty('Grip', (0, 0, 1.30))                            # the carrying handle
    print('HEAD pivot height', round(pivot[2], 3))
    export('survey_level')


# ------------------------------------------------------------------ the two existing models the references ask for

def orange_shovel():
    o = load(REF + 'game_shovel.glb', 'Shovel')
    apply(o, Matrix.Rotation(math.pi, 4, 'Y'))             # as the game does: D-grip down, blade up
    lo, hi = bounds(o)
    apply(o, Matrix.Scale(0.92 / (hi.z - lo.z), 4))
    lo, hi = bounds(o)
    apply(o, Matrix.Translation((0, 0, -(lo.z + 0.028))))
    for img in bpy.data.images:                            # red paint -> the reference's orange
        if not img.size[0]:
            continue
        px = list(img.pixels)
        for i in range(0, len(px), 4):
            h, s, v = colorsys.rgb_to_hsv(px[i], px[i + 1], px[i + 2])
            if (h < 0.035 or h > 0.93) and s > 0.55 and v > 0.2:
                px[i], px[i + 1], px[i + 2] = colorsys.hsv_to_rgb(0.103, min(s, 0.95), min(1.0, v * 1.3))
            elif 0.035 <= h < 0.13 and s > 0.6 and v > 0.15:      # brown shaft -> the reference's painted orange
                px[i], px[i + 1], px[i + 2] = colorsys.hsv_to_rgb(0.100, min(s, 0.95), min(1.0, v * 1.55))
        img.pixels = px
        img.update()
        img.pack()
    tidy_material(o, 'PointedShovel')
    lo, hi = bounds(o)
    empty('Grip', (0, 0, 0), o)
    empty('Grip2', (0, 0, 0.36), o)
    empty('Tip', (0, 0, hi.z), o)
    empty('LoadPoint', (0, -0.012, hi.z - 0.13), o, fill_radius=0.08)
    export('shovel_pointed')


def wheelbarrow():
    o = load(REF + 'game_wheelbarrow.glb', 'Frame')
    wheel = split_islands(o, lambda c, s: c.x < -0.7 and s.z > 0.6 and abs(c.y) < 0.1, 'Wheel')
    axle = split_islands(o, lambda c, s: s.y > 0.8 and s.x < 0.2 and c.x < -0.9, 'Axle')
    # the generated axle sits off the wheel's centre: bring the wheel to the axle, a touch smaller so it clears the tray
    lo, hi = bounds(wheel)
    centre = (lo + hi) / 2
    hub = Vector((-1.04, 0.0, 0.475))
    apply(wheel, Matrix.Translation(hub) @ Matrix.Scale(0.95, 4) @ Matrix.Translation(-centre))
    alo, ahi = bounds(axle)
    apply(axle, Matrix.Translation(hub - (alo + ahi) / 2))
    ground = bounds(o)[0].z
    bpy.ops.object.select_all(action='DESELECT')
    o.select_set(True)
    axle.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.join()
    turn = Matrix.Scale(0.5, 4) @ Matrix.Rotation(-math.pi / 2, 4, 'Z') @ Matrix.Translation((0, 0, -ground))
    apply(o, turn)
    apply(wheel, turn)
    hub = turn @ hub
    child(wheel, o, hub)
    tidy_material(o, 'Wheelbarrow')
    lo, hi = bounds(o)
    for side, name in ((-1, 'GripL'), (1, 'GripR')):
        end = [v.co for v in o.data.vertices if v.co.y < lo.y + 0.1 and v.co.x * side > 0]
        empty(name, sum(end, Vector()) / len(end) + Vector((0, 0.04, 0)), o)
    empty('LoadPoint', (0, 0.12, 0.47), o, fill_radius=0.2)
    print('WHEEL hub', [round(x, 3) for x in hub], 'ground', round(ground, 3), 'wheel bottom', round(bounds(wheel)[0].z + hub.z, 3), 'frame lowest', round(lo.z, 3))
    export('wheelbarrow')


def pickaxe(source, name, turns, length):
    o = load(REF + source, 'Pickaxe')
    for axis, degrees in turns:                            # handle up, head on top, points fore and aft
        apply(o, Matrix.Rotation(math.radians(degrees), 4, axis))
    lo, hi = bounds(o)
    apply(o, Matrix.Scale(length / (hi.z - lo.z), 4))
    lo, hi = bounds(o)
    butt = [v.co for v in o.data.vertices if v.co.z < lo.z + 0.2]
    apply(o, Matrix.Translation((-sum(p.x for p in butt) / len(butt), -sum(p.y for p in butt) / len(butt), -(lo.z + 0.12))))
    tidy_material(o, 'Pickaxe')
    lo, hi = bounds(o)
    head = [v.co for v in o.data.vertices if v.co.z > hi.z - 0.12]
    point = max(head, key=lambda p: p.y)
    empty('Grip', (0, 0, 0), o)
    empty('Grip2', (0, 0, 0.34), o)
    empty('Tip', (0, point.y, point.z), o)
    export(name)


# ------------------------------------------------------------------ built here, no generation

def paint(name, rgb, rough=0.7, metal=0.1):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    lin = [c / 12.92 if c < 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in rgb]
    b.inputs['Base Color'].default_value = (*lin, 1)
    b.inputs['Roughness'].default_value = rough
    b.inputs['Metallic'].default_value = metal
    return m


def lathe(name, profile, sides, mat):
    """A solid of revolution from (radius, height) points, closed where the radius is 0."""
    bm = bmesh.new()
    rings = []
    for r, z in profile:
        if r <= 0:
            rings.append([bm.verts.new((0, 0, z))])
        else:
            rings.append([bm.verts.new((r * math.cos(2 * math.pi * i / sides), r * math.sin(2 * math.pi * i / sides), z)) for i in range(sides)])
    for a, b in zip(rings, rings[1:]):
        for i in range(sides):
            j = (i + 1) % sides
            face = [a[i % len(a)], a[j % len(a)], b[j % len(b)], b[i % len(b)]]
            bm.faces.new(list(dict.fromkeys(face)))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def tube(name, points, radius, mat, sides=6):
    c = bpy.data.curves.new(name, 'CURVE')
    c.dimensions = '3D'
    c.bevel_depth = radius
    c.bevel_resolution = 0
    c.use_fill_caps = True
    s = c.splines.new('POLY')
    s.points.add(len(points) - 1)
    for i, p in enumerate(points):
        s.points[i].co = (*p, 1)
    o = bpy.data.objects.new(name, c)
    bpy.context.scene.collection.objects.link(o)
    bpy.ops.object.select_all(action='DESELECT')
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.convert(target='MESH')
    o = bpy.context.view_layer.objects.active
    o.data.materials.clear()
    o.data.materials.append(mat)
    return o


def join(objs, name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    objs[0].name = objs[0].data.name = name
    return objs[0]


def bucket(name, r, h, body_rgb):
    fresh()
    body_m = paint('BucketPaint', body_rgb)
    steel = paint('BucketSteel', (0.27, 0.26, 0.28), 0.55, 0.4)
    t, rb = 0.012, r * 0.76
    # outside bottom -> outside wall -> over the lip -> inside wall -> inside floor: one hollow shell
    body = lathe('Body', [(0, 0), (rb, 0), (r, h), (r - t, h), (rb - t * 0.8, t * 1.5), (0, t * 1.5)], 18, body_m)
    rim = tube('Rim', [(r * math.cos(a), r * math.sin(a), h) for a in [2 * math.pi * i / 24 for i in range(25)]], t * 0.9, steel)
    ears = [tube('Ear', [(s * (r + 0.004), 0, h - 0.045), (s * (r + 0.02), 0, h - 0.012)], 0.012, steel) for s in (-1, 1)]
    body = join([body, rim] + ears, 'Body')
    hr = r + 0.018
    bail = tube('Handle', [(hr * math.cos(a), 0, h - 0.028 + hr * math.sin(a)) for a in [math.pi * i / 14 for i in range(15)]], 0.007, steel)
    grip = tube('HandGrip', [(-0.055, 0, h - 0.028 + hr), (0.055, 0, h - 0.028 + hr)], 0.016, paint('Grip', (0.14, 0.13, 0.13)), 8)
    bail = join([bail, grip], 'Handle')
    child(bail, body, (0, 0, h - 0.028))                   # swings about the two ears
    empty('Grip', (0, 0, h - 0.028 + hr), body)
    empty('LoadPoint', (0, 0, t * 1.5), body, fill_radius=round(r - t, 3), fill_depth=round(h - t * 1.5, 3))
    export(name)


def stake(name, flag_rgb, length=0.6, flag=True):
    fresh()
    wood = paint('StakeWood', (0.66, 0.49, 0.29), 0.9, 0)
    cloth = paint('Flag', flag_rgb, 0.8, 0)
    s = 0.022
    # square post with a sharpened foot; the origin is at ground level, the point is driven in below it
    post = lathe('Stake', [(0, -0.1), (s, -0.02), (s, length - 0.01), (0, length)], 4, wood)
    cap = lathe('Cap', [(s * 1.06, length - 0.09), (s * 1.06, length - 0.012), (0, length + 0.002)], 4, cloth)
    parts = [post, cap]
    if flag:
        bm = bmesh.new()
        a = bm.verts.new((s * 0.7, 0, length - 0.09))
        b = bm.verts.new((s * 0.7, 0, length - 0.02))
        c = bm.verts.new((0.17, 0.012, length - 0.06))
        bm.faces.new((a, b, c))
        me = bpy.data.meshes.new('Pennant')
        bm.to_mesh(me)
        bm.free()
        cloth.use_backface_culling = False                  # one triangle, seen from both sides
        me.materials.append(cloth)
        p = bpy.data.objects.new('Pennant', me)
        bpy.context.scene.collection.objects.link(p)
        parts.append(p)
    o = join(parts, 'Stake')
    empty('Grip', (0, 0, length * 0.6), o)
    export(name)


os.makedirs(OUT, exist_ok=True)
square_shovel()
rake()
survey_level()
orange_shovel()
wheelbarrow()
pickaxe('game_pickaxe_worn.glb', 'pickaxe', [('Z', 90)], 0.8)
pickaxe('game_pickaxe_reinforced.glb', 'pickaxe_reinforced', [('Y', 90)], 0.85)
pickaxe('game_steel_pickaxe.glb', 'pickaxe_steel', [('Y', 90), ('Z', 90)], 0.85)
ORANGE, TEAL, DARK = (0.93, 0.56, 0.08), (0.16, 0.68, 0.68), (0.30, 0.29, 0.32)
bucket('bucket_small', 0.17, 0.26, TEAL)
bucket('bucket', 0.27, 0.42, ORANGE)                       # the prototype bucket's size
bucket('bucket_large', 0.34, 0.52, DARK)
stake('stake_orange', ORANGE)
stake('stake_teal', TEAL)
stake('stake_plain', ORANGE, 0.45, False)
json.dump(FILL, open(OUT + 'equipment.json', 'w'), indent=1)
