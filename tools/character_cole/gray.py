"""Cole Harlan - GEOMETRY-ONLY pass (neutral gray, no textures, no rig). Custom lofted meshes with rounded cross-sections, built to the proportions
measured on the ORIGINAL reference sheet (1 reference pixel = 0.0055 m; head+cap = 23 % of the height, shoulders-over-sleeves = 2.6 head widths, ...).
Faces -Y, his left is +X (a front camera at -Y sees his left on screen right).
  blender -b --factory-startup -P tools/character_cole/gray.py -- <out_dir>      -> front.png q34.png side.png back.png (transparent, same scale as the sheet)"""
import bpy, bmesh, math, os, sys
from mathutils import Vector, Matrix
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else os.path.join(os.path.dirname(__file__), "gray_out")
bpy.ops.wm.read_factory_settings(use_empty=True)
GRAY = bpy.data.materials.new("Gray"); GRAY.use_nodes = True
GRAY.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.62, 0.62, 0.64, 1)
GRAY.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.9

def ring_pts(hw, hd, r, cx, cy, z):
    """A rounded rectangle, 3 points per corner, counter-clockwise seen from +Z."""
    r = max(0.001, min(r, hw - 0.001, hd - 0.001))
    pts = []
    for (sx, sy, a0) in ((1, 1, 0.0), (-1, 1, 90.0), (-1, -1, 180.0), (1, -1, 270.0)):
        c = (sx * (hw - r), sy * (hd - r))
        for k in range(3):
            a = math.radians(a0 + 45.0 * k)
            pts.append((cx + c[0] + r * math.cos(a), cy + c[1] + r * math.sin(a), z))
    return pts

def mesh_from_rings(name, rings_pts, close=True):
    bm = bmesh.new()
    rows = [[bm.verts.new(p) for p in pts] for pts in rings_pts]
    n = len(rows[0])
    for i in range(len(rows) - 1):
        for j in range(n):
            bm.faces.new((rows[i][j], rows[i][(j + 1) % n], rows[i + 1][(j + 1) % n], rows[i + 1][j]))
    if close:
        bm.faces.new(list(reversed(rows[0])))
        bm.faces.new(rows[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    me.materials.append(GRAY)
    return ob

def loft(name, rings, cx=0.0, cy=0.0):
    """rings: (z, half width, half depth, corner radius[, x shift, y shift]) bottom to top."""
    out = []
    for g in rings:
        z, hw, hd, r = g[:4]
        sx = g[4] if len(g) > 4 else 0.0
        sy = g[5] if len(g) > 5 else 0.0
        out.append(ring_pts(hw, hd, r, cx + sx, cy + sy, z))
    return mesh_from_rings(name, out)

def loft_y(name, rings, cx=0.0):
    """Along -Y (front is -Y): rings (y, centre z, half width, half height, corner radius), heel to toe. Cross-section in XZ."""
    out = []
    for (y, zc, hw, hh, r) in rings:
        pts = ring_pts(hw, hh, r, cx, 0.0, 0.0)               # (x, z, 0) in a plane, CCW seen from +Z -> remap: x->x, y->z
        out.append([(p[0], y, zc + p[1]) for p in pts])
    ob = mesh_from_rings(name, out)
    return ob

def plate(name, outline, z0, z1, tilt=0.0, pivot=(0, 0, 0)):
    bm = bmesh.new()
    lo = [bm.verts.new((x, y, z0)) for x, y in outline]
    hi = [bm.verts.new((x, y, z1)) for x, y in outline]
    n = len(lo)
    for j in range(n):
        bm.faces.new((lo[j], lo[(j + 1) % n], hi[(j + 1) % n], hi[j]))
    bm.faces.new(list(reversed(lo))); bm.faces.new(hi)
    if tilt:
        bmesh.ops.rotate(bm, verts=bm.verts, cent=pivot, matrix=Matrix.Rotation(tilt, 3, "X"))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(ob); me.materials.append(GRAY)
    return ob

# ---------------------------------------------------------------- measurements from the reference (metres; z up from the floor)
HEAD_CY = -0.014                      # the head sits a little forward of the torso centre (side view)
# head: chin narrows, jaw, cheek, brow; depth 0.28, face width 0.242
loft("Head", [(1.262, 0.103, 0.115, 0.025), (1.30, 0.12, 0.138, 0.03), (1.36, 0.124, 0.14, 0.032), (1.44, 0.126, 0.14, 0.034), (1.503, 0.126, 0.14, 0.036)], cy=HEAD_CY)
loft("Beard", [(1.268, 0.088, 0.045, 0.03, 0, -0.1), (1.30, 0.116, 0.06, 0.032, 0, -0.092), (1.345, 0.113, 0.052, 0.03, 0, -0.092)], cy=HEAD_CY)
loft("Nose", [(1.315, 0.016, 0.022, 0.012), (1.375, 0.021, 0.03, 0.014)], cy=-0.158)
for sx in (-1, 1):
    loft("Ear%d" % sx, [(1.335, 0.012, 0.03, 0.008), (1.39, 0.016, 0.04, 0.01), (1.44, 0.012, 0.032, 0.008)], cx=sx * 0.13, cy=0.0)
# cap: tall rounded crown, band, and a curved brim that reaches 0.115 m past the face
loft("CapCrown", [(1.492, 0.141, 0.152, 0.035), (1.535, 0.143, 0.155, 0.04), (1.60, 0.137, 0.148, 0.05), (1.638, 0.12, 0.13, 0.06), (1.652, 0.09, 0.1, 0.045)], cy=-0.008)
plate("Brim", [(-0.142, -0.10), (-0.148, -0.16), (-0.12, -0.238), (-0.05, -0.268), (0.05, -0.268), (0.12, -0.238), (0.148, -0.16), (0.142, -0.10),
               (0.138, 0.0), (-0.138, 0.0)], 1.488, 1.503, tilt=0.11, pivot=(0, -0.1, 1.495))
loft("Neck", [(1.205, 0.057, 0.06, 0.02), (1.285, 0.055, 0.058, 0.02)], cy=-0.01)
# torso: slightly broader at the chest, flat back, chest forward; shoulders slope to the neck
loft("Torso", [(0.772, 0.196, 0.103, 0.045), (0.90, 0.205, 0.108, 0.05), (1.04, 0.215, 0.112, 0.055), (1.10, 0.238, 0.108, 0.055), (1.15, 0.215, 0.1, 0.05), (1.19, 0.165, 0.09, 0.045), (1.222, 0.11, 0.075, 0.035)], cy=0.0)
loft("Pelvis", [(0.575, 0.208, 0.105, 0.05), (0.68, 0.205, 0.106, 0.05), (0.78, 0.200, 0.105, 0.045)])
for sx in (-1, 1):
    # sleeve with a rounded shoulder, then the thick turned-back cuff (slightly wider), forearm, wrist, big hand
    ax = sx * 0.285
    loft("Sleeve%d" % sx, [(0.81, 0.088, 0.106, 0.04), (0.935, 0.088, 0.106, 0.04), (0.945, 0.077, 0.096, 0.038), (1.04, 0.079, 0.099, 0.042), (1.11, 0.08, 0.1, 0.045), (1.15, 0.06, 0.082, 0.04)], cx=ax)
    loft("Forearm%d" % sx, [(0.69, 0.052, 0.058, 0.022), (0.74, 0.056, 0.06, 0.024), (0.81, 0.058, 0.064, 0.026)], cx=sx * 0.302)
    hx = sx * 0.306
    loft("Palm%d" % sx, [(0.545, 0.068, 0.066, 0.028), (0.62, 0.07, 0.066, 0.03), (0.693, 0.054, 0.058, 0.022)], cx=hx, cy=-0.004)
    for i, (fo, bottom) in enumerate(((-0.045, 0.485), (-0.0155, 0.465), (0.0155, 0.472), (0.045, 0.495))):
        loft("Finger%d_%d" % (sx, i), [(bottom - 0.01, 0.016, 0.026, 0.012, fo, -0.07), (bottom + 0.045, 0.0175, 0.032, 0.013, fo, -0.055), (0.56, 0.018, 0.038, 0.014, fo, -0.03)], cx=hx)
    loft("Thumb%d" % sx, [(0.50, 0.015, 0.018, 0.008, -sx * 0.052, -0.068), (0.54, 0.019, 0.022, 0.009, -sx * 0.056, -0.056), (0.60, 0.021, 0.026, 0.01, -sx * 0.05, -0.034)], cx=hx)
    # legs: straight, with a thick cuff, a boot with a toe cap
    lx = sx * 0.127
    loft("Leg%d" % sx, [(0.236, 0.082, 0.102, 0.035), (0.39, 0.080, 0.100, 0.035), (0.55, 0.082, 0.102, 0.04), (0.62, 0.086, 0.104, 0.04)], cx=lx)
    loft("Cuff%d" % sx, [(0.154, 0.099, 0.110, 0.03), (0.236, 0.099, 0.110, 0.03)], cx=lx)
    loft("Shaft%d" % sx, [(0.07, 0.096, 0.103, 0.03), (0.154, 0.093, 0.1, 0.03)], cx=lx, cy=0.004)
    loft_y("Boot%d" % sx, [(0.125, 0.055, 0.082, 0.055, 0.03), (0.10, 0.074, 0.098, 0.074, 0.035), (-0.02, 0.074, 0.101, 0.074, 0.035), (-0.12, 0.066, 0.1, 0.066, 0.034), (-0.195, 0.047, 0.086, 0.047, 0.03)], cx=lx)

# arms hang slightly out from the shoulder (about 9 degrees, as on the sheet): rotate each arm's parts about its shoulder pivot
for sx in (-1, 1):
    piv = Vector((sx * 0.25, 0.0, 1.12))
    m = Matrix.Translation(piv) @ Matrix.Rotation(-sx * math.radians(4.5), 4, "Y") @ Matrix.Translation(-piv)
    for ob in list(bpy.data.objects):
        if ob.type == "MESH" and (ob.name.startswith(("Sleeve%d" % sx, "Forearm%d" % sx, "Palm%d" % sx, "Finger%d_" % sx, "Thumb%d" % sx))):
            ob.data.transform(m)

# ---------------------------------------------------------------- four orthographic views at the sheet's scale
os.makedirs(OUT, exist_ok=True)
sc = bpy.context.scene
sc.render.engine = "BLENDER_EEVEE"
K = 3                                              # 3x the sheet's pixels
PX = 1.0 / 0.0055                                  # reference pixels per metre
sc.render.resolution_x, sc.render.resolution_y = 150 * K, 308 * K
sc.render.film_transparent = True
sc.render.image_settings.color_mode = "RGBA"
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type = "ORTHO"; cam.data.ortho_scale = 308 / PX          # the long (vertical) side = 308 reference pixels
ZC = 1.65 - (154 - 13) / PX                                        # cap top lands on reference row 13, the sheet's crop is 308 rows
def sun(e, euler, col=(1, 1, 1)):
    l = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN")); l.data.energy = e; l.data.color = col; l.data.angle = 0.5
    l.rotation_euler = euler; sc.collection.objects.link(l)
sun(2.6, (0.9, 0.25, 0.6)); sun(1.2, (1.0, 0.1, 3.8)); sun(0.8, (0.2, 0, 0))
sc.world = bpy.data.worlds.new("w"); sc.world.use_nodes = True
sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.5, 0.5, 0.52, 1); sc.world.node_tree.nodes["Background"].inputs[1].default_value = 0.35
# (name, camera azimuth: 0 = from the front (-Y), +90 = from his left... see below, horizontal shift so the body centre sits on the crop centre)
VIEWS = (("front", 0.0), ("q34", -40.0), ("side", 90.0), ("back", 180.0))
for name, az in VIEWS:
    a = math.radians(az)
    d = Vector((math.sin(a), -math.cos(a), 0.0))           # from the model towards the camera
    cam.location = Vector((0, 0, ZC)) + d * 8.0
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)
print("GRAY_DONE")
