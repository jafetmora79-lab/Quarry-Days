"""Shared builders for the lofted low-poly character generator (Blender). Faces -Y, his left is +X, metres, feet at z = 0.
Used by walter.py (and cole.py has the same helpers inline). Import with:  sys.path.insert(0, dir); import kit"""
import bpy, bmesh, math, os
from mathutils import Vector, Matrix

MATS = {}
TEX_DIR = ""
GRAY = False

def init(tex_dir, gray=False):
    global TEX_DIR, GRAY
    TEX_DIR, GRAY = tex_dir, gray
    bpy.ops.wm.read_factory_settings(use_empty=True)
    MATS.clear()

def mat(name, tex, tile=0.16):
    m = bpy.data.materials.new("QD_" + name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 1.0
    if GRAY:
        bsdf.inputs["Base Color"].default_value = (0.62, 0.62, 0.64, 1)
    else:
        img = bpy.data.images.load(os.path.join(TEX_DIR, tex + ".png")); img.pack()
        t = m.node_tree.nodes.new("ShaderNodeTexImage"); t.image = img; t.interpolation = "Closest"
        m.node_tree.links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
    MATS[name] = (m, tile)

def ring_pts(hw, hd, r, cx, cy, z):
    r = max(0.001, min(r, hw - 0.001, hd - 0.001))
    pts = []
    for (sx, sy, a0) in ((1, 1, 0.0), (-1, 1, 90.0), (-1, -1, 180.0), (1, -1, 270.0)):
        c = (sx * (hw - r), sy * (hd - r))
        for k in range(3):
            a = math.radians(a0 + 45.0 * k)
            pts.append((cx + c[0] + r * math.cos(a), cy + c[1] + r * math.sin(a), z))
    return pts

def finish(bm, name, material):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    me.materials.append(MATS[material][0])
    for p in me.polygons: p.use_smooth = False
    ob["mat"] = material
    return ob

def loft(name, material, rings, cx=0.0, cy=0.0):
    """rings: (z, half width, half depth, corner radius[, x shift, y shift]) bottom to top."""
    bm = bmesh.new()
    rows = []
    for g in rings:
        z, hw, hd, r = g[:4]
        sx = g[4] if len(g) > 4 else 0.0
        sy = g[5] if len(g) > 5 else 0.0
        rows.append([bm.verts.new(p) for p in ring_pts(hw, hd, r, cx + sx, cy + sy, z)])
    n = len(rows[0])
    for i in range(len(rows) - 1):
        for j in range(n):
            bm.faces.new((rows[i][j], rows[i][(j + 1) % n], rows[i + 1][(j + 1) % n], rows[i + 1][j]))
    bm.faces.new(list(reversed(rows[0]))); bm.faces.new(rows[-1])
    return finish(bm, name, material)

def loft_y(name, material, rings, cx=0.0):
    """Heel to toe along -Y: rings (y, centre z, half width, half height, corner radius)."""
    bm = bmesh.new()
    rows = []
    for (y, zc, hw, hh, r) in rings:
        rows.append([bm.verts.new((p[0], y, zc + p[1])) for p in ring_pts(hw, hh, r, cx, 0.0, 0.0)])
    n = len(rows[0])
    for i in range(len(rows) - 1):
        for j in range(n):
            bm.faces.new((rows[i][j], rows[i][(j + 1) % n], rows[i + 1][(j + 1) % n], rows[i + 1][j]))
    bm.faces.new(list(reversed(rows[0]))); bm.faces.new(rows[-1])
    return finish(bm, name, material)

def prism(name, material, outline, axis, c0, c1, bevel=0.004):
    """An outline extruded between c0 and c1 along `axis` ('y': outline is (x, z); 'z': outline is (x, y))."""
    bm = bmesh.new()
    def v(p, c):
        return bm.verts.new((p[0], c, p[1]) if axis == "y" else (p[0], p[1], c))
    lo = [v(p, c0) for p in outline]; hi = [v(p, c1) for p in outline]
    n = len(lo)
    for j in range(n):
        bm.faces.new((lo[j], lo[(j + 1) % n], hi[(j + 1) % n], hi[j]))
    bm.faces.new(list(reversed(lo))); bm.faces.new(hi)
    ob = finish(bm, name, material)
    if bevel:
        md = ob.modifiers.new("b", "BEVEL"); md.width = bevel; md.segments = 1; md.limit_method = "ANGLE"
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.modifier_apply(modifier="b")
    return ob

def tube(name, material, pts, r, seg=6):
    """A thin round bar along a polyline (glasses frames, temples, laces)."""
    bm = bmesh.new()
    rows = []
    for i, p in enumerate(pts):
        d = (Vector(pts[min(i + 1, len(pts) - 1)]) - Vector(pts[max(i - 1, 0)])).normalized()
        up = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))
        a = d.cross(up).normalized(); b = d.cross(a).normalized()
        rows.append([bm.verts.new(Vector(p) + (a * math.cos(2 * math.pi * k / seg) + b * math.sin(2 * math.pi * k / seg)) * r) for k in range(seg)])
    for i in range(len(rows) - 1):
        for j in range(seg):
            bm.faces.new((rows[i][j], rows[i][(j + 1) % seg], rows[i + 1][(j + 1) % seg], rows[i + 1][j]))
    bm.faces.new(list(reversed(rows[0]))); bm.faces.new(rows[-1])
    return finish(bm, name, material)

def circle_pts(c, r, n=14, plane="xz"):
    pts = []
    for k in range(n + 1):
        a = 2 * math.pi * k / n
        pts.append((c[0] + r * math.cos(a), c[1], c[2] + r * math.sin(a)) if plane == "xz" else (c[0] + r * math.cos(a), c[1] + r * math.sin(a), c[2]))
    return pts

def rounded_outline(w, h, r, cx=0.0, cz=0.0, seg=2):
    pts = []
    for (sx, sy, a0) in ((1, 1, 0.0), (-1, 1, 90.0), (-1, -1, 180.0), (1, -1, 270.0)):
        for k in range(seg + 1):
            a = math.radians(a0 + 90.0 * k / seg)
            pts.append((cx + sx * (w / 2 - r) + r * math.cos(a), cz + sy * (h / 2 - r) + r * math.sin(a)))
    return pts

def xf(ob, m):
    ob.data.transform(m)

def rotate_about(obs, pivot, axis, angle):
    p = Vector(pivot)
    m = Matrix.Translation(p) @ Matrix.Rotation(angle, 4, axis) @ Matrix.Translation(-p)
    for ob in obs: ob.data.transform(m)

def uv_all():
    for ob in bpy.data.objects:
        if ob.type != "MESH": continue
        me = ob.data
        if not me.uv_layers: me.uv_layers.new(name="UV")
        uvl = me.uv_layers.active.data
        tile = MATS[ob["mat"]][1]
        head = ob["mat"] == "Head"
        if head:
            xs = [v.co.x for v in me.vertices]; ys = [v.co.y for v in me.vertices]; zs = [v.co.z for v in me.vertices]
            xlo, xhi, ylo, yhi, zlo, zhi = min(xs), max(xs), min(ys), max(ys), min(zs), max(zs)
        for poly in me.polygons:
            n = poly.normal
            ax = max(range(3), key=lambda i: abs(n[i]))
            s = 1 if n[ax] > 0 else -1
            for li in poly.loop_indices:
                co = me.vertices[me.loops[li].vertex_index].co
                if head:
                    cells = {(1, -1): (16, 16), (1, 1): (48, 16), (0, 1): (32, 16), (0, -1): (0, 16), (2, 1): (16, 0), (2, -1): (32, 0)}
                    ox, oy = cells[(ax, s)]
                    if ax == 1:
                        a = (co.x - xlo) / (xhi - xlo); b = (co.z - zlo) / (zhi - zlo)
                        a = a if s == -1 else 1 - a
                    elif ax == 0:
                        a = (co.y - ylo) / (yhi - ylo); b = (co.z - zlo) / (zhi - zlo)
                        a = a if s == 1 else 1 - a
                    else:
                        a = (co.x - xlo) / (xhi - xlo); b = (co.y - ylo) / (yhi - ylo)
                    uvl[li].uv = ((ox + a * 16) / 64.0, 1.0 - (oy + (1 - b) * 16) / 48.0)
                else:
                    u, v = [(co.y, co.z), (co.x, co.z), (co.x, co.y)][ax]
                    uvl[li].uv = (u / tile, v / tile)

def render_views(out_dir, height, zc=None, w=420, h=640, views=(("front", 0.0), ("q34", -38.0), ("side", 90.0), ("back", 180.0))):
    os.makedirs(out_dir, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = w, h
    sc.render.film_transparent = False
    sc.view_settings.view_transform = "Standard"
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
    cam.data.type = "ORTHO"; cam.data.ortho_scale = height * 1.18
    zc = height * 0.5 if zc is None else zc
    def sun(e, euler, col=(1, 1, 1)):
        l = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN")); l.data.energy = e; l.data.color = col; l.data.angle = 0.5
        l.rotation_euler = euler; sc.collection.objects.link(l)
    sun(1.5, (0.9, 0.25, 0.6), (1.0, 0.92, 0.82)); sun(0.8, (1.0, 0.1, 3.8), (0.85, 0.88, 1.0)); sun(0.8, (0.2, 0, 0))
    sc.world = bpy.data.worlds.new("w"); sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.045, 0.04, 0.07, 1); sc.world.node_tree.nodes["Background"].inputs[1].default_value = 1.0
    for name, az in views:
        a = math.radians(az)
        d = Vector((math.sin(a), -math.cos(a), 0.0))
        cam.location = Vector((0, 0, zc)) + d * 8.0
        cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(out_dir, name + ".png")
        bpy.ops.render.render(write_still=True)
