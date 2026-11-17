"""Cole Harlan - modelled to the ORIGINAL reference sheet: lofted, softly bevelled low-poly parts (chunky curled hands with a prominent thumb, sloping shoulders,
a modelled nose / cheeks / jaw / ears / beard, bib overalls with thick straps, buttons and pockets, rolled cuffs, a shirt collar, knee patches, boots), then
small nearest-filtered pixel textures. Faces -Y, his left is +X. Renders four views at the sheet's scale for tools/character_cole/compare.py.
  blender -b --factory-startup -P tools/character_cole/cole.py -- <out_dir> [--gray]"""
import bpy, bmesh, math, os, sys
from mathutils import Vector, Matrix
HERE = os.path.dirname(os.path.abspath(__file__))
TEX = os.path.join(HERE, "tex")
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else os.path.join(HERE, "out")
GRAY_ONLY = "--gray" in argv
bpy.ops.wm.read_factory_settings(use_empty=True)

# ---------------------------------------------------------------- materials
MATS = {}
def mat(name, tex, tile=0.16):
    m = bpy.data.materials.new("QD_Cole_" + name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 1.0
    if GRAY_ONLY:
        bsdf.inputs["Base Color"].default_value = (0.62, 0.62, 0.64, 1)
    else:
        img = bpy.data.images.load(os.path.join(TEX, tex + ".png")); img.pack()
        t = m.node_tree.nodes.new("ShaderNodeTexImage"); t.image = img; t.interpolation = "Closest"
        m.node_tree.links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
    MATS[name] = (m, tile)
for n, t, tl in (("Plaid", "plaid", 0.105), ("Denim", "denim", 0.16), ("Patch", "patch", 0.16), ("Strap", "strapdark", 0.16), ("Cuff", "cuff", 0.16), ("Cap", "cap", 0.16),
                 ("Boot", "boot", 0.16), ("Sole", "sole", 0.16), ("Skin", "skin", 0.16), ("Nose", "nose", 0.16), ("Beard", "beard", 0.16), ("Hair", "hair", 0.16),
                 ("Brow", "brow", 0.16), ("Mouth", "mouth", 0.16), ("Gold", "gold", 0.16), ("Head", "head", 1.0)):
    mat(n, t, tl)

# ---------------------------------------------------------------- mesh builders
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
    """An outline extruded between c0 and c1 along `axis` ('y': outline is (x, z); 'z': outline is (x, y)); softly bevelled."""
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

def rounded_outline(w, h, r, cx=0.0, cz=0.0, seg=2):
    pts = []
    for (sx, sy, a0) in ((1, 1, 0.0), (-1, 1, 90.0), (-1, -1, 180.0), (1, -1, 270.0)):
        for k in range(seg + 1):
            a = math.radians(a0 + 90.0 * k / seg)
            pts.append((cx + sx * (w / 2 - r) + r * math.cos(a), cz + sy * (h / 2 - r) + r * math.sin(a)))
    return pts

def xf(ob, m):
    ob.data.transform(m)

# ---------------------------------------------------------------- the body (metres; figure 1.65 m; every number measured from the sheet)
HY = -0.014                                         # the head sits a little forward of the torso
# --- head: broad square jaw, cheek bulge, brow ridge
loft("Head", "Head", [(1.262, 0.100, 0.115, 0.028), (1.292, 0.118, 0.132, 0.030), (1.33, 0.128, 0.14, 0.034), (1.40, 0.126, 0.14, 0.034), (1.46, 0.125, 0.14, 0.036), (1.503, 0.125, 0.14, 0.036)], cy=HY)
loft("Neck", "Skin", [(1.205, 0.058, 0.062, 0.02), (1.285, 0.056, 0.06, 0.02)], cy=-0.01)
loft("Nose", "Nose", [(1.30, 0.03, 0.03, 0.014, 0, 0), (1.34, 0.022, 0.038, 0.014, 0, 0.004), (1.39, 0.017, 0.034, 0.011, 0, -0.002)], cy=-0.16)
for sx in (-1, 1):
    loft("Cheek%d" % sx, "Head", [(1.30, 0.03, 0.02, 0.012), (1.335, 0.038, 0.024, 0.014), (1.365, 0.028, 0.018, 0.01)], cx=sx * 0.075, cy=-0.152)
    loft("Brow%d" % sx, "Brow", [(1.432, 0.05, 0.014, 0.008), (1.462, 0.052, 0.016, 0.008)], cx=sx * 0.066, cy=-0.153)
    loft("Ear%d" % sx, "Skin", [(1.335, 0.012, 0.03, 0.008), (1.39, 0.017, 0.042, 0.011), (1.445, 0.012, 0.032, 0.008)], cx=sx * 0.131, cy=0.0)
    loft("Sideburn%d" % sx, "Beard", [(1.34, 0.012, 0.07, 0.008), (1.40, 0.012, 0.075, 0.008), (1.44, 0.01, 0.06, 0.008)], cx=sx * 0.133, cy=0.005)
# --- the beard: a shell that wraps the jaw from ear to ear, plus goatee, moustache and the mouth
loft("BeardShell", "Beard", [(1.256, 0.106, 0.075, 0.03), (1.29, 0.13, 0.095, 0.032), (1.318, 0.138, 0.102, 0.034), (1.336, 0.13, 0.095, 0.034)], cy=HY - 0.072)
loft("Goatee", "Beard", [(1.25, 0.04, 0.03, 0.015), (1.285, 0.052, 0.034, 0.018), (1.305, 0.05, 0.03, 0.016)], cy=-0.158)
loft("Moustache", "Beard", [(1.305, 0.062, 0.022, 0.011), (1.335, 0.066, 0.022, 0.011)], cy=-0.168)
loft("Mouth", "Mouth", [(1.283, 0.032, 0.008, 0.004), (1.298, 0.034, 0.008, 0.004)], cy=-0.178)
loft("HairBack", "Hair", [(1.33, 0.128, 0.065, 0.03), (1.42, 0.132, 0.07, 0.034), (1.495, 0.128, 0.066, 0.034)], cy=0.085)
# --- cap: tall crown, band, curved brim with side wings
loft("CapCrown", "Cap", [(1.495, 0.141, 0.152, 0.035), (1.535, 0.143, 0.155, 0.04), (1.60, 0.137, 0.148, 0.05), (1.638, 0.12, 0.13, 0.06), (1.652, 0.09, 0.1, 0.045)], cy=-0.008)
loft("CapBand", "Cap", [(1.486, 0.147, 0.158, 0.035), (1.522, 0.148, 0.16, 0.038)], cy=-0.008)
prism("Brim", "Cap", [(-0.146, -0.10), (-0.152, -0.165), (-0.122, -0.242), (-0.05, -0.272), (0.05, -0.272), (0.122, -0.242), (0.152, -0.165), (0.146, -0.10), (0.14, 0.0), (-0.14, 0.0)],
      "z", 1.486, 1.503, bevel=0.004)
b = bpy.data.objects["Brim"]; xf(b, Matrix.Translation((0, -0.1, 1.495)) @ Matrix.Rotation(0.1, 4, "X") @ Matrix.Translation((0, 0.1, -1.495)))
# --- torso: broad sloping shoulders that run into the neck
loft("Torso", "Plaid", [(0.772, 0.196, 0.103, 0.045), (0.90, 0.205, 0.108, 0.05), (1.04, 0.216, 0.112, 0.055), (1.10, 0.238, 0.108, 0.058), (1.15, 0.226, 0.100, 0.055), (1.19, 0.17, 0.09, 0.05), (1.222, 0.105, 0.075, 0.035)])
loft("Pelvis", "Denim", [(0.575, 0.209, 0.106, 0.05), (0.68, 0.207, 0.108, 0.05), (0.78, 0.203, 0.108, 0.048)])
# --- overalls: waistband, bib, framed pocket, buttons, thick straps over the shoulders (front and back)
loft("Waist", "Strap", [(0.698, 0.212, 0.116, 0.05), (0.752, 0.212, 0.116, 0.05)])
prism("Bib", "Denim", [(-0.178, 0.74), (0.178, 0.74), (0.172, 0.98), (0.15, 1.015), (-0.15, 1.015), (-0.172, 0.98)], "y", -0.128, -0.112, bevel=0.005)
prism("PocketFrame", "Patch", rounded_outline(0.23, 0.125, 0.012, 0.0, 0.855), "y", -0.14, -0.126, bevel=0.004)
prism("PocketFlap", "Strap", rounded_outline(0.2, 0.034, 0.008, 0.0, 0.905), "y", -0.147, -0.139, bevel=0.003)
prism("BackBib", "Denim", [(-0.178, 0.74), (0.178, 0.74), (0.172, 0.9), (-0.172, 0.9)], "y", 0.112, 0.128, bevel=0.005)
prism("BackPocket", "Patch", rounded_outline(0.22, 0.12, 0.012, 0.0, 0.82), "y", 0.126, 0.138, bevel=0.004)
for sx in (-1, 1):
    n = "Left" if sx > 0 else "Right"
    sxp = sx * 0.152
    prism("StrapFront%d" % sx, "Strap", [(sxp - 0.034, 1.0), (sxp + 0.034, 1.0), (sxp + 0.034, 1.17), (sxp - 0.034, 1.17)], "y", -0.128, -0.112, bevel=0.004)
    prism("StrapTop%d" % sx, "Strap", [(sxp - 0.034, -0.126), (sxp + 0.034, -0.126), (sxp + 0.034, 0.126), (sxp - 0.034, 0.126)], "z", 1.17, 1.206, bevel=0.005)
    prism("StrapBack%d" % sx, "Strap", [(sxp - 0.034, 0.76), (sxp + 0.034, 0.76), (sxp + 0.034, 1.17), (sxp - 0.034, 1.17)], "y", 0.112, 0.128, bevel=0.004)
    b = loft("Button%d" % sx, "Gold", [(0.985, 0.027, 0.012, 0.012), (1.04, 0.027, 0.012, 0.012)], cx=sxp, cy=-0.138)
    # --- legs: straight, thick cuffs, knee patches
    lx = sx * 0.127
    loft("Leg%d" % sx, "Denim", [(0.236, 0.082, 0.102, 0.035), (0.39, 0.080, 0.100, 0.035), (0.55, 0.083, 0.103, 0.04), (0.62, 0.087, 0.105, 0.04)], cx=lx)
    loft("LegCuff%d" % sx, "Cuff", [(0.15, 0.1, 0.112, 0.03), (0.236, 0.1, 0.112, 0.03)], cx=lx)
    prism("Knee%d" % sx, "Patch", rounded_outline(0.12, 0.105, 0.012, lx, 0.385), "y", -0.118, -0.104, bevel=0.004)
    # --- boots: a sole, a rounded toe box, a heel, a stitched shaft
    loft_y("BootSole%d" % sx, "Sole", [(0.128, 0.02, 0.088, 0.02, 0.012), (-0.2, 0.02, 0.092, 0.02, 0.012)], cx=lx)
    loft_y("Boot%d" % sx, "Boot", [(0.125, 0.06, 0.082, 0.045, 0.03), (0.10, 0.08, 0.098, 0.062, 0.034), (-0.02, 0.082, 0.101, 0.062, 0.034), (-0.12, 0.072, 0.1, 0.052, 0.034), (-0.195, 0.054, 0.088, 0.036, 0.03)], cx=lx)
    loft("Shaft%d" % sx, "Boot", [(0.07, 0.097, 0.104, 0.03), (0.158, 0.095, 0.102, 0.03)], cx=lx, cy=0.004)
    # --- arm: rounded shoulder blending into the slope, tapered sleeve, thick rolled cuff, forearm, chunky hand
    ax = sx * 0.285
    loft("Sleeve%d" % sx, "Plaid", [(0.935, 0.080, 0.100, 0.04), (1.04, 0.083, 0.102, 0.042), (1.10, 0.088, 0.106, 0.046), (1.15, 0.082, 0.1, 0.05), (1.19, 0.05, 0.072, 0.035, -sx * 0.03, 0)], cx=ax)
    loft("CuffRoll%d" % sx, "Plaid", [(0.795, 0.092, 0.112, 0.04), (0.82, 0.098, 0.118, 0.042), (0.91, 0.098, 0.118, 0.042), (0.94, 0.09, 0.11, 0.04)], cx=ax)
    loft("Forearm%d" % sx, "Skin", [(0.66, 0.05, 0.056, 0.022), (0.72, 0.056, 0.062, 0.024), (0.80, 0.06, 0.066, 0.026)], cx=sx * 0.302)
    hx = sx * 0.306
    loft("Palm%d" % sx, "Skin", [(0.56, 0.07, 0.066, 0.03), (0.62, 0.074, 0.068, 0.032), (0.68, 0.062, 0.06, 0.028)], cx=hx, cy=-0.004)
    loft("Fingers%d" % sx, "Skin", [(0.482, 0.052, 0.03, 0.02, 0, -0.078), (0.53, 0.064, 0.042, 0.024, 0, -0.064), (0.58, 0.068, 0.05, 0.026, 0, -0.04), (0.625, 0.07, 0.06, 0.028, 0, -0.014)], cx=hx)
    for gi, fo in enumerate((-0.0225, 0.0, 0.0225)):
        loft("Groove%d_%d" % (sx, gi), "Brow", [(0.50, 0.0035, 0.004, 0.002, fo * 2, -0.104), (0.54, 0.0035, 0.004, 0.002, fo * 2, -0.098), (0.585, 0.0035, 0.004, 0.002, fo * 2, -0.084)], cx=hx)
    loft("Thumb%d" % sx, "Skin", [(0.508, 0.019, 0.026, 0.01, -sx * 0.052, -0.09), (0.55, 0.026, 0.032, 0.012, -sx * 0.058, -0.072), (0.6, 0.027, 0.034, 0.013, -sx * 0.056, -0.04), (0.65, 0.024, 0.03, 0.012, -sx * 0.05, -0.012)], cx=hx)
# --- collar: a stand collar and two pointed flaps lying open on the chest
loft("CollarStand", "Plaid", [(1.2, 0.082, 0.085, 0.03), (1.262, 0.078, 0.082, 0.03)], cy=-0.01)
for sx in (-1, 1):
    prism("CollarFlap%d" % sx, "Plaid", [(sx * 0.012, 1.262), (sx * 0.095, 1.25), (sx * 0.1, 1.2), (sx * 0.024, 1.148)], "y", -0.1, -0.088, bevel=0.004)

# ---------------------------------------------------------------- relaxed arms: out ~4.5 degrees at the shoulder, elbow bent forward ~11 degrees
for sx in (-1, 1):
    sh = Vector((sx * 0.25, 0.0, 1.12))
    el = Vector((sx * 0.30, 0.0, 0.80))
    m_out = Matrix.Translation(sh) @ Matrix.Rotation(-sx * math.radians(4.5), 4, "Y") @ Matrix.Translation(-sh)
    m_el = Matrix.Translation(el) @ Matrix.Rotation(-0.19, 4, "X") @ Matrix.Translation(-el)
    for ob in list(bpy.data.objects):
        nm = ob.name
        if ob.type != "MESH": continue
        if nm.startswith(("Forearm%d" % sx, "Palm%d" % sx, "Fingers%d" % sx, "Groove%d_" % sx, "Thumb%d" % sx)):
            xf(ob, m_el)
        if nm.startswith(("Sleeve%d" % sx, "CuffRoll%d" % sx, "Forearm%d" % sx, "Palm%d" % sx, "Fingers%d" % sx, "Groove%d_" % sx, "Thumb%d" % sx)):
            xf(ob, m_out)

# ---------------------------------------------------------------- UVs: box-projected pixels (the head has its own face atlas), materials already set
def uv_all():
    for ob in bpy.data.objects:
        if ob.type != "MESH": continue
        me = ob.data
        if not me.uv_layers: me.uv_layers.new(name="UV")
        uvl = me.uv_layers.active.data
        tile = MATS[ob["mat"]][1]
        head = ob.name == "Head"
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
uv_all()

# ---------------------------------------------------------------- four orthographic views at the sheet's scale
os.makedirs(OUT, exist_ok=True)
sc = bpy.context.scene
sc.render.engine = "BLENDER_EEVEE"
K = 3
PX = 1.0 / 0.0055
sc.render.resolution_x, sc.render.resolution_y = 150 * K, 308 * K
sc.render.film_transparent = True
sc.view_settings.view_transform = "Standard"
sc.render.image_settings.color_mode = "RGBA"
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type = "ORTHO"; cam.data.ortho_scale = 308 / PX
ZC = 1.65 - (154 - 13) / PX
def sun(e, euler, col=(1, 1, 1)):
    l = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN")); l.data.energy = e; l.data.color = col; l.data.angle = 0.5
    l.rotation_euler = euler; sc.collection.objects.link(l)
sun(1.5, (0.9, 0.25, 0.6), (1.0, 0.92, 0.82)); sun(0.8, (1.0, 0.1, 3.8), (0.85, 0.88, 1.0)); sun(0.8, (0.2, 0, 0))
sc.world = bpy.data.worlds.new("w"); sc.world.use_nodes = True
sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.55, 0.6, 1); sc.world.node_tree.nodes["Background"].inputs[1].default_value = 0.32
for name, az in (("front", 0.0), ("q34", -40.0), ("side", 90.0), ("back", 180.0)):
    a = math.radians(az)
    d = Vector((math.sin(a), -math.cos(a), 0.0))
    cam.location = Vector((0, 0, ZC)) + d * 8.0
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)
print("COLE_DONE", len(bpy.data.objects))
