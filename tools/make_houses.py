"""Timberlane's houses, modelled in Blender: a two-storey farmhouse with a porch, an A-frame cabin with a glazed front and a deck, and a small cottage with a dormer.
Materials: Siding (recoloured in the game), Trim, Roof, Snow, Glow (warm lit windows), Brick, Wood, Dark. Each house faces +Y in Blender (-Z in Godot).
Run:  blender -b -P tools/make_houses.py"""
import bpy, bmesh, math, os
from mathutils import Vector, Matrix

OUT = os.path.join(r"C:\Users\Themo\Documents\Mountain-Homestead", "assets", "houses")
os.makedirs(OUT, exist_ok=True)

def mat(name, color, rough=0.85, emit=None, es=0.0, alpha=1.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*[c ** 2.2 for c in color], 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Alpha"].default_value = alpha
    if emit is not None:
        b.inputs["Emission Color"].default_value = (*[c ** 2.2 for c in emit], 1.0)
        b.inputs["Emission Strength"].default_value = es
    return m

SIDING = mat("Siding", (0.62, 0.5, 0.36))
TRIM = mat("Trim", (0.93, 0.92, 0.88))
ROOF = mat("Roof", (0.3, 0.2, 0.17))
SNOW = mat("Snow", (0.95, 0.97, 1.0))
GLOW = mat("Glow", (0.95, 0.8, 0.5), 0.3, (1.0, 0.72, 0.38), 0.7)
BRICK = mat("Brick", (0.5, 0.25, 0.2))
WOOD = mat("Wood", (0.36, 0.24, 0.14))
DARK = mat("Dark", (0.13, 0.1, 0.09))
ALL = [SIDING, TRIM, ROOF, SNOW, GLOW, BRICK, WOOD, DARK]

class H:
    def __init__(self):
        self.bm = bmesh.new()

    def _mark(self, verts, m, bevel):
        faces = {f for v in verts for f in v.link_faces}
        for f in faces:
            f.material_index = ALL.index(m)
            f.smooth = False
        if bevel > 0:
            try:
                bmesh.ops.bevel(self.bm, geom=list({e for f in faces for e in f.edges}), offset=bevel, segments=1, affect="EDGES")
            except Exception:
                pass

    def box(self, c, s, m, bevel=0.0):
        res = bmesh.ops.create_cube(self.bm, size=1.0)
        bmesh.ops.scale(self.bm, vec=Vector(s), verts=res["verts"])
        bmesh.ops.translate(self.bm, vec=Vector(c), verts=res["verts"])
        self._mark(res["verts"], m, bevel)

    def prism(self, axis, a0, a1, profile, m):
        """a convex outline (u, v) extruded between a0 and a1 along `axis` ('x' or 'y'); the outline is in (y, z) for x and in (x, z) for y"""
        def P(a, u, v):
            return (a, u, v) if axis == "x" else (u, a, v)
        v0 = [self.bm.verts.new(P(a0, u, v)) for (u, v) in profile]
        v1 = [self.bm.verts.new(P(a1, u, v)) for (u, v) in profile]
        faces = [self.bm.faces.new(v0), self.bm.faces.new(v1[::-1])]
        n = len(profile)
        for i in range(n):
            j = (i + 1) % n
            faces.append(self.bm.faces.new([v0[i], v0[j], v1[j], v1[i]]))
        c = sum((v.co for v in v0 + v1), Vector()) / (2 * n)
        for f in faces:
            if (f.calc_center_median() - c).dot(f.normal) < 0:
                f.normal_flip()
            f.material_index = ALL.index(m)
            f.smooth = False

    def quad(self, p0, p1, p2, p3, m):
        f = self.bm.faces.new([self.bm.verts.new(p) for p in (p0, p1, p2, p3)])
        f.material_index = ALL.index(m)

    def window(self, x, y, z, w, h, side="front"):
        """a framed window with a sill and a warm lit pane, on a wall facing front (+y) or sideways (x)"""
        if side == "front":
            self.box((x, y + 0.03, z), (w + 0.24, 0.08, h + 0.24), TRIM)
            self.box((x, y + 0.07, z), (w, 0.05, h), GLOW)
            self.box((x, y + 0.1, z), (0.05, 0.05, h), TRIM)
            self.box((x, y + 0.1, z), (w, 0.05, 0.05), TRIM)
            self.box((x, y + 0.14, z - h * 0.5 - 0.14), (w + 0.4, 0.22, 0.07), TRIM)
            self.box((x, y + 0.14, z - h * 0.5 - 0.1), (w + 0.36, 0.2, 0.05), SNOW)
        else:
            sx = 1 if x > 0 else -1
            self.box((x + sx * 0.03, y, z), (0.08, w + 0.24, h + 0.24), TRIM)
            self.box((x + sx * 0.07, y, z), (0.05, w, h), GLOW)
            self.box((x + sx * 0.1, y, z), (0.05, 0.05, h), TRIM)

    def finish(self, name):
        self.bm.normal_update()
        me = bpy.data.meshes.new(name)
        self.bm.to_mesh(me)
        self.bm.free()
        for m in ALL:
            me.materials.append(m)
        o = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(o)
        return o

def export(o, name):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB", use_selection=True, export_apply=True, export_yup=True)

def farmhouse():
    h = H()
    W, D, Hh = 4.2, 3.6, 5.2
    h.box((0, 0, -0.1), (W * 2 + 0.4, D * 2 + 0.4, 0.5), DARK)                               # stone footing
    h.box((0, 0, Hh * 0.5 + 0.15), (W * 2, D * 2, Hh), SIDING, 0.03)                           # the walls
    for z in (2.7,):
        h.box((0, 0, z), (W * 2 + 0.1, D * 2 + 0.1, 0.12), TRIM)                              # the line between the floors
    for sx in (-1, 1):
        h.box((sx * W, 0, Hh * 0.5 + 0.15), (0.14, D * 2 + 0.1, Hh), TRIM)                    # corner boards
    h.prism("x", -W - 0.7, W + 0.7, [(-D - 0.7, Hh + 0.15), (D + 0.7, Hh + 0.15), (0, Hh + 3.0)], ROOF)
    h.prism("x", -W - 0.75, W + 0.75, [(-D - 0.55, Hh + 0.28), (D + 0.55, Hh + 0.28), (0, Hh + 3.08), (0, Hh + 2.92)][:3] if False else [(-D - 0.72, Hh + 0.25), (D + 0.72, Hh + 0.25), (0, Hh + 3.12)], SNOW)
    h.prism("x", -W - 0.7, W + 0.7, [(-D - 0.7, Hh + 0.15), (D + 0.7, Hh + 0.15), (0, Hh + 3.0)], ROOF)
    # front: door, windows
    h.box((0, D + 0.03, 1.2), (1.5, 0.08, 2.5), TRIM)
    h.box((0, D + 0.07, 1.15), (1.2, 0.06, 2.3), WOOD)
    for k in range(2):
        h.box((0, D + 0.1, 0.55 + k * 1.1), (1.0, 0.04, 0.9), SIDING)
    h.box((0.42, D + 0.13, 1.2), (0.1, 0.06, 0.1), TRIM)
    for x in (-2.6, 2.6):
        h.window(x, D, 1.7, 1.2, 1.4)
    for x in (-2.8, 0.0, 2.8):
        h.window(x, D, 3.9, 1.1, 1.3)
    for sy in (-1.5, 1.5):
        for sx in (-1, 1):
            h.window(sx * W, sy, 1.7, 1.1, 1.3, "side")
            h.window(sx * W, sy, 3.9, 1.0, 1.2, "side")
    # the porch: deck, columns, railing, a shed roof with snow
    h.box((0, D + 1.2, 0.25), (6.2, 2.4, 0.3), WOOD)
    h.box((0, D + 2.45, 0.12), (6.2, 0.25, 0.12), TRIM)
    for sx in (-2.9, 2.9):
        h.box((sx, D + 2.15, 1.4), (0.2, 0.2, 2.5), TRIM)
    for x in (-2.9, -1.6, -0.2, 1.2, 2.9):
        h.box((x * 1.0, D + 2.3, 0.85), (0.07, 0.07, 0.8), TRIM)
    h.box((0, D + 2.3, 1.28), (6.0, 0.1, 0.08), TRIM)
    h.prism("x", -3.3, 3.3, [(D + 0.1, 2.85), (D + 2.5, 2.55), (D + 2.5, 2.7), (D + 0.1, 3.05)], ROOF)
    h.prism("x", -3.3, 3.3, [(D + 0.1, 3.05), (D + 2.5, 2.7), (D + 2.55, 2.85), (D + 0.1, 3.2)], SNOW)
    # the chimney
    h.box((-W + 1.0, -1.2, Hh + 2.3), (0.9, 0.9, 3.4), BRICK)
    h.box((-W + 1.0, -1.2, Hh + 4.05), (1.1, 1.1, 0.14), DARK)
    h.box((-W + 1.0, -1.2, Hh + 4.16), (1.05, 1.05, 0.1), SNOW)
    return h.finish("House")

def aframe():
    h = H()
    W, D = 3.4, 3.6
    h.box((0, 0, -0.1), (W * 2 + 0.6, D * 2 + 0.4, 0.3), DARK)
    h.prism("y", -D, D, [(-W, 0.1), (W, 0.1), (0.0, 7.4)], SIDING)                            # the frame itself: a triangle along the house
    h.prism("y", -D - 0.3, D + 0.3, [(-W - 0.35, 0.0), (-W + 0.18, 0.0), (0.18, 7.45), (0.0, 7.5)], ROOF)    # roof slabs
    h.prism("y", -D - 0.3, D + 0.3, [(W - 0.18, 0.0), (W + 0.35, 0.0), (0.0, 7.5), (-0.18, 7.45)], ROOF)
    h.prism("y", -D - 0.3, D + 0.3, [(-W - 0.5, -0.1), (-W - 0.35, -0.1), (-0.1, 7.6), (-0.0, 7.7)], SNOW)
    h.prism("y", -D - 0.3, D + 0.3, [(W + 0.35, -0.1), (W + 0.5, -0.1), (0.0, 7.7), (0.1, 7.6)], SNOW)
    # the glazed front: a tall triangle of lit glass, framed, with a door
    h.prism("y", D, D + 0.1, [(-W + 0.35, 0.3), (W - 0.35, 0.3), (0.0, 6.7)], TRIM)
    h.prism("y", D + 0.05, D + 0.14, [(-W + 0.65, 0.5), (W - 0.65, 0.5), (0.0, 6.2)], GLOW)
    h.box((0, D + 0.17, 3.0), (0.07, 0.05, 5.0), TRIM)
    h.box((0, D + 0.17, 2.2), (4.4, 0.05, 0.07), TRIM)
    h.box((0, D + 0.17, 4.2), (2.5, 0.05, 0.07), TRIM)
    h.box((0.9, D + 0.2, 1.1), (1.0, 0.08, 2.1), WOOD)
    # the deck
    h.box((0, D + 1.5, 0.3), (6.4, 3.0, 0.3), WOOD)
    for x in (-3.0, -1.5, 0.0, 1.5, 3.0):
        h.box((x, D + 2.95, 0.85), (0.08, 0.08, 0.85), TRIM)
    h.box((0, D + 2.95, 1.3), (6.2, 0.1, 0.08), TRIM)
    # a stove pipe
    h.box((1.6, -1.0, 7.0), (0.35, 0.35, 1.8), DARK)
    h.box((1.6, -1.0, 7.95), (0.5, 0.5, 0.1), SNOW)
    return h.finish("House")

def cottage():
    h = H()
    W, D, Hh = 3.2, 2.8, 3.2
    h.box((0, 0, -0.08), (W * 2 + 0.3, D * 2 + 0.3, 0.4), DARK)
    h.box((0, 0, Hh * 0.5 + 0.12), (W * 2, D * 2, Hh), SIDING, 0.03)
    for sx in (-1, 1):
        h.box((sx * W, 0, Hh * 0.5 + 0.12), (0.12, D * 2 + 0.1, Hh), TRIM)
    h.prism("x", -W - 0.6, W + 0.6, [(-D - 0.6, Hh + 0.12), (D + 0.6, Hh + 0.12), (0, Hh + 2.3)], ROOF)
    h.prism("x", -W - 0.65, W + 0.65, [(-D - 0.62, Hh + 0.2), (D + 0.62, Hh + 0.2), (0, Hh + 2.38)], SNOW)
    # a dormer on the front slope
    h.box((0.0, D - 0.6, Hh + 0.85), (1.7, 1.2, 1.4), SIDING, 0.02)
    h.prism("x", -1.0, 1.0, [(D - 1.3, Hh + 1.5), (D + 0.1, Hh + 1.5), (D - 0.6, Hh + 2.3)], ROOF)
    h.prism("x", -1.05, 1.05, [(D - 1.32, Hh + 1.57), (D + 0.12, Hh + 1.57), (D - 0.6, Hh + 2.38)], SNOW)
    h.window(0.0, D + 0.01, Hh + 0.85, 0.9, 0.8)
    h.box((0, D + 0.03, 1.1), (1.3, 0.08, 2.2), TRIM)
    h.box((0, D + 0.07, 1.05), (1.0, 0.06, 2.0), WOOD)
    for x in (-2.0, 2.0):
        h.window(x, D, 1.6, 1.0, 1.2)
    for sx in (-1, 1):
        h.window(sx * W, 0.0, 1.6, 1.0, 1.2, "side")
    h.box((0, D + 0.9, 0.12), (2.4, 1.2, 0.2), WOOD)                                          # a small stoop
    h.box((0, D + 0.9, 0.24), (2.3, 1.1, 0.05), SNOW)
    h.box((W - 0.9, -0.8, Hh + 2.2), (0.75, 0.75, 2.6), BRICK)
    h.box((W - 0.9, -0.8, Hh + 3.55), (0.95, 0.95, 0.12), DARK)
    h.box((W - 0.9, -0.8, Hh + 3.64), (0.9, 0.9, 0.09), SNOW)
    return h.finish("House")

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
for name, fn in (("HOUSE_farmhouse", farmhouse), ("HOUSE_aframe", aframe), ("HOUSE_cottage", cottage)):
    o = fn()
    export(o, name)
    print("EXPORTED", name, len(o.data.polygons), "faces")
    bpy.data.objects.remove(o)
