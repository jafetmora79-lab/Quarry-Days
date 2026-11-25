"""Timberlane's ground clutter, modelled in Blender with painted vertex colours (blue-grey rock with snow on its tops and some moss, snowy evergreen shrubs, a berry bush, a bare
red-twig bush, a low juniper). Each model stands on z=0, about 1 m in radius, flat-shaded and low-poly. Run:  blender -b -P tools/make_nature.py"""
import bpy, bmesh, math, os, random
from mathutils import Vector

OUT = os.path.join(r"C:\Users\Themo\Documents\Mountain-Homestead", "assets", "nature")
os.makedirs(OUT, exist_ok=True)

def _h(ix, iy, iz, seed):
    h = (ix * 73856093) ^ (iy * 19349663) ^ (iz * 83492791) ^ (seed * 2654435761)
    h &= 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    h ^= h >> 16
    return (h & 0xFFFF) / 65535.0

def vn(x, y, z, seed=0):
    ix, iy, iz = math.floor(x), math.floor(y), math.floor(z)
    fx, fy, fz = x - ix, y - iy, z - iz
    fx, fy, fz = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy), fz * fz * (3 - 2 * fz)
    l = lambda a, b, t: a + (b - a) * t
    c = [[[_h(ix + i, iy + j, iz + k, seed) for k in (0, 1)] for j in (0, 1)] for i in (0, 1)]
    return l(l(l(c[0][0][0], c[0][0][1], fz), l(c[0][1][0], c[0][1][1], fz), fy), l(l(c[1][0][0], c[1][0][1], fz), l(c[1][1][0], c[1][1][1], fz), fy), fx)

def smooth(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)

def lin(c):
    return tuple((x / 255.0) ** 2.2 for x in c)

def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))

SNOW = lin((240, 245, 252))
SNOW_B = lin((208, 220, 240))
ROCK_A = lin((96, 100, 116))
ROCK_B = lin((130, 130, 142))
MOSS = lin((86, 112, 62))
GREEN_A = lin((34, 78, 52))
GREEN_B = lin((52, 100, 64))
JUNIPER = lin((60, 104, 100))
TWIG = lin((200, 92, 66))
BERRY = lin((196, 40, 36))
BARK = lin((88, 62, 44))

mat = bpy.data.materials.new("NatureMat")
mat.use_nodes = True
vc = mat.node_tree.nodes.new("ShaderNodeVertexColor")
vc.layer_name = "Col"
mat.node_tree.links.new(vc.outputs["Color"], mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.95

def blob(bm, centre, radii, seed, jitter=0.2, sub=1):
    res = bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0)
    rng = random.Random(seed)
    for v in res["verts"]:
        k = 1.0 + rng.uniform(-jitter, jitter)
        v.co = Vector((v.co.x * radii[0] * k, v.co.y * radii[1] * k, v.co.z * radii[2] * k)) + Vector(centre)
    return res["verts"]

def finish(name, bm, colorfn):
    bm.normal_update()
    layer = bm.loops.layers.float_color.new("Col")
    bm.verts.index_update()
    for f in bm.faces:
        f.smooth = False
        c = colorfn(f)
        for lp in f.loops:
            lp[layer] = (c[0], c[1], c[2], 1.0)
    # stand it on the ground: the lowest point is z = 0
    lo = min(v.co.z for v in bm.verts)
    for v in bm.verts:
        v.co.z -= lo
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.color_attributes.active_color = me.color_attributes["Col"]
    me.color_attributes.render_color_index = 0
    me.materials.append(mat)
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB", use_selection=True, export_apply=True, export_yup=True, export_vertex_color="ACTIVE")
    n = len(me.polygons)
    bpy.data.objects.remove(o)
    return n

def rock(name, seed, sx, sy, sz, mossy):
    bm = bmesh.new()
    verts = blob(bm, (0, 0, 0), (sx, sy, sz), seed, 0.26, 2)
    rng = random.Random(seed)
    for v in verts:                                      # flatten the underside, rough up the top
        if v.co.z < -sz * 0.35:
            v.co.z = -sz * 0.35
    # angular chunks: push a few vertices out
    for v in rng.sample(verts, max(3, len(verts) // 6)):
        v.co *= rng.uniform(1.06, 1.18)
    def colorfn(f):
        n = f.normal
        mid = f.calc_center_median()
        top = smooth(0.42 + 0.12 * vn(mid.x * 2, mid.y * 2, mid.z * 2, seed + 3), 0.7, n.z)
        c = mix(ROCK_A, ROCK_B, vn(mid.x * 1.5, mid.y * 1.5, mid.z * 1.5, seed + 1))
        if mossy and 0.1 < n.z < 0.65 and vn(mid.x * 2.2, mid.y * 2.2, mid.z * 2.2, seed + 7) > 0.68:
            c = mix(c, MOSS, 0.85)
        c = mix(c, ROCK_A, smooth(0.0, -0.4, n.z) * 0.5)
        return mix(c, mix(SNOW, SNOW_B, 1 - n.z), top)
    return finish(name, bm, colorfn)

def shrub(name, seed, kind):
    bm = bmesh.new()
    rng = random.Random(seed)
    if kind == "evergreen":
        for i in range(7):
            a = rng.uniform(0, math.tau)
            d = rng.uniform(0.0, 0.7)
            r = rng.uniform(0.45, 0.8)
            blob(bm, (math.cos(a) * d, math.sin(a) * d, r * 0.4), (r, r, r * 0.8), seed + i, 0.22, 1)
        def colorfn(f):
            n = f.normal
            mid = f.calc_center_median()
            c = mix(GREEN_A, GREEN_B, vn(mid.x * 3, mid.y * 3, mid.z * 3, seed))
            return mix(c, mix(SNOW, SNOW_B, 1 - n.z), smooth(0.35, 0.62, n.z + 0.1 * vn(mid.x * 4, mid.y * 4, 0, seed + 2)))
    elif kind == "berry":
        for i in range(6):
            a = rng.uniform(0, math.tau)
            d = rng.uniform(0.0, 0.6)
            r = rng.uniform(0.4, 0.7)
            blob(bm, (math.cos(a) * d, math.sin(a) * d, r * 0.45), (r, r, r * 0.85), seed + i, 0.2, 1)
        berries = []
        for i in range(16):
            a = rng.uniform(0, math.tau)
            z = rng.uniform(0.45, 0.95)
            d = rng.uniform(0.35, 0.75)
            berries.append(blob(bm, (math.cos(a) * d, math.sin(a) * d, z), (0.07, 0.07, 0.07), seed + 40 + i, 0.1, 0))
        berry_verts = {v for vs in berries for v in vs}
        def colorfn(f):
            if all(v in berry_verts for v in f.verts):
                return BERRY
            n = f.normal
            mid = f.calc_center_median()
            c = mix(GREEN_A, GREEN_B, vn(mid.x * 3, mid.y * 3, mid.z * 3, seed))
            return mix(c, mix(SNOW, SNOW_B, 1 - n.z), smooth(0.45, 0.7, n.z))
    elif kind == "twig":
        for i in range(14):                               # bare red twigs fanning out of the ground, each with a thin snow cap
            a = rng.uniform(0, math.tau)
            lean = rng.uniform(0.15, 0.55)
            ln = rng.uniform(0.9, 1.5)
            tip = Vector((math.cos(a) * lean * ln, math.sin(a) * lean * ln, ln))
            res = bmesh.ops.create_cone(bm, cap_ends=True, segments=4, radius1=0.04, radius2=0.012, depth=ln)
            dirv = tip.normalized()
            quat = Vector((0, 0, 1)).rotation_difference(dirv)
            bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=quat.to_matrix(), verts=res["verts"])
            bmesh.ops.translate(bm, vec=tip * 0.5, verts=res["verts"])
        def colorfn(f):
            n = f.normal
            return mix(TWIG, SNOW, smooth(0.25, 0.6, n.z) * 0.9)
    else:   # juniper
        for i in range(5):
            a = rng.uniform(0, math.tau)
            d = rng.uniform(0.2, 0.9)
            r = rng.uniform(0.5, 0.85)
            blob(bm, (math.cos(a) * d, math.sin(a) * d, r * 0.22), (r * 1.2, r * 1.2, r * 0.45), seed + i, 0.18, 1)
        def colorfn(f):
            n = f.normal
            mid = f.calc_center_median()
            c = mix(JUNIPER, GREEN_B, vn(mid.x * 3, mid.y * 3, mid.z * 3, seed))
            return mix(c, mix(SNOW, SNOW_B, 1 - n.z), smooth(0.3, 0.55, n.z))
    return finish(name, bm, colorfn)

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
report = []
report.append(("ROCK_a", rock("ROCK_a", 11, 1.0, 0.9, 0.75, False)))
report.append(("ROCK_b", rock("ROCK_b", 23, 1.25, 0.8, 0.9, True)))
report.append(("ROCK_c", rock("ROCK_c", 37, 0.8, 0.75, 1.1, False)))
report.append(("ROCK_d", rock("ROCK_d", 51, 1.5, 1.1, 0.6, True)))
report.append(("BUSH_evergreen", shrub("BUSH_evergreen", 5, "evergreen")))
report.append(("BUSH_berry", shrub("BUSH_berry", 9, "berry")))
report.append(("BUSH_twig", shrub("BUSH_twig", 13, "twig")))
report.append(("BUSH_juniper", shrub("BUSH_juniper", 17, "juniper")))
print("EXPORTED", report)
