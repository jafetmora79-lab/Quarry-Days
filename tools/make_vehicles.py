"""Timberlane's vehicles, modelled in Blender: a vintage pickup (the player's truck and the parked ones), a sedan and a station wagon.
Every vehicle is a 'Body' mesh plus four separate wheels (origin on the axle, so the game can spin them). Materials: Paint (recoloured in the game), Chrome, Rubber, Glass,
Snow, Headlight, Taillight, Dark, Wood. The vehicle faces +Y in Blender, which the glTF exporter turns into -Z in Godot (the truck's forward).
Run:  blender -b -P tools/make_vehicles.py"""
import bpy, bmesh, math, os
from mathutils import Vector, Matrix

OUT = os.path.join(r"C:\Users\Themo\Documents\Mountain-Homestead", "assets", "vehicles")
os.makedirs(OUT, exist_ok=True)

MATS = {}
def mat(name, color, rough=0.7, metal=0.0, alpha=1.0, emit=None, emit_strength=0.0):
    if name in MATS:
        return MATS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*[c ** 2.2 for c in color], 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    b.inputs["Alpha"].default_value = alpha
    if emit is not None:
        b.inputs["Emission Color"].default_value = (*[c ** 2.2 for c in emit], 1.0)
        b.inputs["Emission Strength"].default_value = emit_strength
    if alpha < 1.0:
        m.surface_render_method = "BLENDED"
    MATS[name] = m
    return m

PAINT = mat("Paint", (0.24, 0.4, 0.3), 0.55)
CHROME = mat("Chrome", (0.82, 0.84, 0.88), 0.28, 0.9)
RUBBER = mat("Rubber", (0.06, 0.06, 0.07), 0.95)
GLASS = mat("Glass", (0.32, 0.45, 0.56), 0.1, 0.0, 0.62)
GLASS.use_backface_culling = False
SNOW = mat("Snow", (0.95, 0.97, 1.0), 0.9)
HEAD = mat("Headlight", (0.95, 0.93, 0.8), 0.2, 0.0, 1.0, (1.0, 0.95, 0.75), 0.6)
TAIL = mat("Taillight", (0.7, 0.08, 0.06), 0.3, 0.0, 1.0, (0.9, 0.1, 0.05), 0.4)
DARK = mat("Dark", (0.09, 0.09, 0.1), 0.9)
WOOD = mat("Wood", (0.36, 0.25, 0.15), 0.9)
ALL = [PAINT, CHROME, RUBBER, GLASS, SNOW, HEAD, TAIL, DARK, WOOD]

class B:
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()

    def _idx(self, m):
        return ALL.index(m)

    def _finish_geom(self, verts, m, smooth, bevel):
        faces = {f for v in verts for f in v.link_faces}
        for f in faces:
            f.material_index = self._idx(m)
            f.smooth = smooth
        if bevel > 0:
            edges = {e for f in faces for e in f.edges}
            bmesh.ops.bevel(self.bm, geom=list(edges), offset=bevel, segments=1, affine="EDGES" if False else "ADDITIVE") if False else None
            try:
                bmesh.ops.bevel(self.bm, geom=list(edges), offset=bevel, segments=1, affect="EDGES")
            except Exception:
                pass

    def box(self, center, size, m, bevel=0.04, smooth=False):
        res = bmesh.ops.create_cube(self.bm, size=1.0)
        verts = res["verts"]
        bmesh.ops.scale(self.bm, vec=Vector(size), verts=verts)
        bmesh.ops.translate(self.bm, vec=Vector(center), verts=verts)
        self._finish_geom(verts, m, smooth, bevel)

    def cyl(self, center, radius, length, axis, m, seg=18, smooth=True, r2=None):
        res = bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=seg, radius1=radius, radius2=radius if r2 is None else r2, depth=length)
        verts = res["verts"]
        rot = {"x": Matrix.Rotation(math.pi / 2, 4, "Y"), "y": Matrix.Rotation(math.pi / 2, 4, "X"), "z": Matrix.Identity(4)}[axis]
        bmesh.ops.rotate(self.bm, cent=(0, 0, 0), matrix=rot, verts=verts)
        bmesh.ops.translate(self.bm, vec=Vector(center), verts=verts)
        self._finish_geom(verts, m, smooth, 0.0)

    def quad(self, p0, p1, p2, p3, m):
        vs = [self.bm.verts.new(p) for p in (p0, p1, p2, p3)]
        f = self.bm.faces.new(vs)
        f.material_index = self._idx(m)

    def prism_x(self, x0, x1, profile, m, bevel=0.0):
        """a shape extruded along x: `profile` = list of (y, z) points around the side view"""
        area = sum(profile[i][0] * profile[(i + 1) % len(profile)][1] - profile[(i + 1) % len(profile)][0] * profile[i][1] for i in range(len(profile)))
        if area < 0:                                    # make the outline counter-clockwise seen from +x, so the +x end faces outward
            profile = profile[::-1]
        vs0 = [self.bm.verts.new((x0, y, z)) for (y, z) in profile]
        vs1 = [self.bm.verts.new((x1, y, z)) for (y, z) in profile]
        faces = [self.bm.faces.new(vs0[::-1]), self.bm.faces.new(vs1)]
        n = len(profile)
        for i in range(n):
            j = (i + 1) % n
            faces.append(self.bm.faces.new([vs0[j], vs0[i], vs1[i], vs1[j]]))
        for f in faces:
            f.material_index = self._idx(m)
            f.smooth = False
        if bevel > 0:
            try:
                bmesh.ops.bevel(self.bm, geom=list({e for f in faces for e in f.edges}), offset=bevel, segments=1, affect="EDGES")
            except Exception:
                pass

    def finish(self, obj_name):
        self.bm.normal_update()
        me = bpy.data.meshes.new(obj_name)
        self.bm.to_mesh(me)
        self.bm.free()
        for m in ALL:
            me.materials.append(m)
        obj = bpy.data.objects.new(obj_name, me)
        bpy.context.scene.collection.objects.link(obj)
        return obj

def wheel(name, loc, radius=0.42, width=0.3, rim=0.27):
    b = B(name)
    b.cyl((0, 0, 0), radius, width, "x", RUBBER, 22, True)
    b.cyl((0.0, 0, 0), rim, width + 0.02, "x", CHROME, 16, True)
    side = 1 if loc[0] > 0 else -1
    b.cyl((side * (width * 0.5 + 0.012), 0, 0), rim * 0.55, 0.03, "x", DARK, 12, True)
    b.cyl((side * (width * 0.5 + 0.03), 0, 0), 0.07, 0.03, "x", CHROME, 8, True)
    o = b.finish(name)
    o.location = loc
    return o

def clear():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)

def export(name, objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB", use_selection=True, export_apply=True, export_yup=True)

def wheels(front_y, rear_y, x=0.95, r=0.42):
    return [wheel("Wheel_FL", (-x, front_y, r), r), wheel("Wheel_FR", (x, front_y, r), r), wheel("Wheel_RL", (-x, rear_y, r), r), wheel("Wheel_RR", (x, rear_y, r), r)]

# ------------------------------------------------------------------ the vintage pickup
def pickup():
    b = B("Body")
    W = 0.92
    # chassis and running boards
    b.box((0, 0.0, 0.5), (1.5, 4.5, 0.18), DARK, 0.0)
    for sx in (-1, 1):
        b.box((sx * 0.86, 0.1, 0.62), (0.18, 2.2, 0.08), PAINT, 0.02)
    # hood, grille, front fenders
    b.box((0, 1.55, 1.12), (1.5, 1.3, 0.38), PAINT, 0.07)
    b.box((0, 1.45, 1.34), (1.2, 1.1, 0.06), SNOW, 0.02)
    for sx in (-1, 1):
        b.box((sx * 0.74, 1.55, 0.95), (0.42, 1.55, 0.62), PAINT, 0.09)              # fender
        b.box((sx * 0.935, 1.55, 0.5), (0.02, 1.0, 0.1), DARK, 0.0)
    b.box((0, 2.27, 0.98), (1.52, 0.12, 0.72), PAINT, 0.06)                           # nose
    for i in range(5):                                                               # chrome grille bars
        b.box((0, 2.35, 0.78 + i * 0.1), (0.98, 0.04, 0.045), CHROME, 0.0)
    b.box((0, 2.33, 0.75), (1.05, 0.02, 0.03), DARK, 0.0)
    for sx in (-1, 1):
        b.cyl((sx * 0.72, 2.28, 1.1), 0.17, 0.12, "y", CHROME, 16, True)
        b.cyl((sx * 0.72, 2.34, 1.1), 0.135, 0.06, "y", HEAD, 16, True)
    b.box((0, 2.45, 0.55), (1.98, 0.14, 0.14), CHROME, 0.05)                         # bumper
    for sx in (-1, 1):
        b.box((sx * 0.7, 2.47, 0.56), (0.14, 0.12, 0.12), CHROME, 0.02)
    # cab: lower body, greenhouse and roof (single-sided shell: the glass is panes laid on it)
    b.box((0, 0.1, 1.0), (1.84, 1.75, 0.52), PAINT, 0.06)
    b.box((0, 0.05, 1.62), (1.72, 1.45, 0.72), PAINT, 0.05)
    b.box((0, 0.05, 2.03), (1.8, 1.55, 0.08), SNOW, 0.03)
    for sx in (-1, 1):
        b.quad((sx * 0.865, 0.62, 1.38), (sx * 0.865, -0.5, 1.38), (sx * 0.865, -0.45, 1.94), (sx * 0.865, 0.52, 1.94), GLASS)       # door windows
    b.quad((-0.82, 0.775, 1.4), (0.82, 0.775, 1.4), (0.8, 0.7, 1.96), (-0.8, 0.7, 1.96), GLASS)                                   # windshield
    b.quad((0.7, -0.68, 1.4), (-0.7, -0.68, 1.4), (-0.68, -0.66, 1.92), (0.68, -0.66, 1.92), GLASS)                               # rear window
    for sx in (-1, 1):                                                                # mirrors
        b.box((sx * 1.0, 0.55, 1.55), (0.06, 0.16, 0.22), CHROME, 0.02)
        b.box((sx * 0.9, 0.55, 1.55), (0.14, 0.04, 0.04), DARK, 0.0)
    # bed
    b.box((0, -1.5, 0.95), (1.62, 1.75, 0.06), WOOD, 0.0)
    for sx in (-1, 1):
        b.box((sx * 0.88, -1.5, 1.2), (0.12, 1.9, 0.52), PAINT, 0.04)
        b.box((sx * 0.88, -1.5, 1.49), (0.16, 1.95, 0.06), CHROME, 0.02)
        b.box((sx * 0.55, -1.95, 1.05), (0.34, 0.5, 0.2), PAINT, 0.03)                # wheel arches
    b.box((0, -2.4, 1.2), (1.88, 0.1, 0.52), PAINT, 0.04)                             # tailgate
    b.box((0, -2.44, 1.2), (1.5, 0.02, 0.2), CHROME, 0.0)
    b.box((0, -0.93, 1.2), (1.66, 0.1, 0.52), PAINT, 0.03)
    b.box((0, -2.5, 0.62), (1.98, 0.14, 0.14), CHROME, 0.05)                          # rear bumper
    for sx in (-1, 1):
        b.box((sx * 0.8, -2.47, 1.0), (0.14, 0.05, 0.22), TAIL, 0.01)
    # a dusting of snow in the bed
    b.box((0, -1.5, 0.99), (1.5, 1.7, 0.04), SNOW, 0.02)
    body = b.finish("Body")
    return [body] + wheels(1.55, -1.6)

# ------------------------------------------------------------------ the sedan
def sedan():
    b = B("Body")
    b.box((0, 0.0, 0.5), (1.5, 4.5, 0.16), DARK, 0.0)
    b.box((0, 0.0, 0.88), (1.78, 4.5, 0.55), PAINT, 0.09)                              # the long body
    for sx in (-1, 1):
        b.box((sx * 0.9, 0.0, 0.72), (0.02, 3.2, 0.12), DARK, 0.0)
    b.prism_x(-0.78, 0.78, [(-1.2, 1.15), (-0.7, 1.7), (0.55, 1.7), (1.0, 1.15)], PAINT, 0.04)    # the cabin, sloped front and back
    b.prism_x(-0.7, 0.7, [(-0.62, 1.7), (0.5, 1.7), (0.5, 1.76), (-0.62, 1.76)], SNOW, 0.0)
    for sx in (-1, 1):
        b.quad((sx * 0.79, 0.5, 1.2), (sx * 0.79, -0.6, 1.2), (sx * 0.79, -0.55, 1.64), (sx * 0.79, 0.42, 1.64), GLASS)
    b.quad((-0.7, 0.96, 1.18), (0.7, 0.96, 1.18), (0.7, 0.56, 1.66), (-0.7, 0.56, 1.66), GLASS)
    b.quad((0.7, -1.15, 1.2), (-0.7, -1.15, 1.2), (-0.7, -0.72, 1.66), (0.7, -0.72, 1.66), GLASS)
    b.box((0, 1.5, 1.2), (1.7, 1.4, 0.05), SNOW, 0.02)                                 # snow on the hood and boot
    b.box((0, -1.6, 1.2), (1.7, 1.2, 0.05), SNOW, 0.02)
    for sx in (-1, 1):
        b.cyl((sx * 0.62, 2.25, 0.98), 0.14, 0.1, "y", HEAD, 14, True)
        b.box((sx * 0.7, -2.25, 0.98), (0.3, 0.06, 0.16), TAIL, 0.01)
    b.box((0, 2.3, 0.62), (1.9, 0.14, 0.14), CHROME, 0.05)
    b.box((0, -2.3, 0.62), (1.9, 0.14, 0.14), CHROME, 0.05)
    b.box((0, 2.27, 0.9), (1.0, 0.04, 0.2), CHROME, 0.0)
    return [b.finish("Body")] + wheels(1.45, -1.45, 0.9, 0.38)

# ------------------------------------------------------------------ the station wagon
def wagon():
    b = B("Body")
    b.box((0, 0.0, 0.5), (1.5, 4.6, 0.16), DARK, 0.0)
    b.box((0, 0.0, 0.9), (1.82, 4.6, 0.58), PAINT, 0.09)
    b.prism_x(-0.8, 0.8, [(-2.2, 1.19), (-1.8, 1.82), (0.55, 1.82), (1.0, 1.19)], PAINT, 0.04)    # one long cabin down to the tailgate
    b.prism_x(-0.72, 0.72, [(-1.76, 1.82), (0.5, 1.82), (0.5, 1.88), (-1.76, 1.88)], SNOW, 0.0)
    b.box((0, -0.95, 1.9), (1.2, 2.0, 0.05), CHROME, 0.0)                              # roof rails
    for sx in (-1, 1):
        b.quad((sx * 0.81, 0.45, 1.25), (sx * 0.81, -1.9, 1.25), (sx * 0.81, -1.75, 1.74), (sx * 0.81, 0.4, 1.74), GLASS)
        b.box((sx * 0.7, 0.0, 1.95), (0.04, 3.0, 0.04), CHROME, 0.0)
    b.quad((-0.72, 0.96, 1.22), (0.72, 0.96, 1.22), (0.72, 0.56, 1.76), (-0.72, 0.56, 1.76), GLASS)
    b.quad((0.7, -2.2, 1.25), (-0.7, -2.2, 1.25), (-0.68, -1.8, 1.76), (0.68, -1.8, 1.76), GLASS)
    b.box((0, 1.55, 1.22), (1.74, 1.2, 0.05), SNOW, 0.02)
    for sx in (-1, 1):
        b.cyl((sx * 0.64, 2.3, 1.0), 0.15, 0.1, "y", HEAD, 14, True)
        b.box((sx * 0.72, -2.32, 1.02), (0.12, 0.06, 0.3), TAIL, 0.01)
    b.box((0, 2.35, 0.62), (1.92, 0.14, 0.14), CHROME, 0.05)
    b.box((0, -2.35, 0.62), (1.92, 0.14, 0.14), CHROME, 0.05)
    # wood-panel stripe along the flank, as on the old estates
    for sx in (-1, 1):
        b.box((sx * 0.915, 0.0, 0.95), (0.02, 3.6, 0.22), WOOD, 0.0)
    return [b.finish("Body")] + wheels(1.5, -1.5, 0.92, 0.4)

clear()
for name, fn in (("VEH_pickup", pickup), ("VEH_sedan", sedan), ("VEH_wagon", wagon)):
    objs = fn()
    export(name, objs)
    print("EXPORTED", name, [o.name for o in objs], len(objs[0].data.polygons), "faces")
    for o in objs:
        bpy.data.objects.remove(o)
