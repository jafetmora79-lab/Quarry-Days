"""Timberlane mountain country V2: four composed mountain sectors (north with the signature mountain, east, south, west) sculpted as ONE continuous
eroded heightfield, split into four meshes along the diagonals. Heights are absolute (metres above the valley floor), so nothing is scaled in the game.
Also writes the decorative far-forest positions (thinning with height up to a tree line)."""
import bpy, bmesh, math, os, random, json
from mathutils import Vector

OUT = r"C:\Users\Themo\Documents\Mountain-Homestead\assets\mountains"
os.makedirs(OUT, exist_ok=True)
PLAY = 600.0

# ------------------------------------------------------------------ noise with derivatives (value noise, quintic)
def _h(ix, iy, seed):
    h = (ix * 73856093) ^ (iy * 19349663) ^ (seed * 2654435761)
    h &= 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    h ^= h >> 16
    return (h & 0xFFFF) / 65535.0

def noise_d(x, y, seed):
    ix, iy = math.floor(x), math.floor(y)
    fx, fy = x - ix, y - iy
    ux = fx * fx * fx * (fx * (fx * 6 - 15) + 10)
    uy = fy * fy * fy * (fy * (fy * 6 - 15) + 10)
    dux = 30 * fx * fx * (fx - 1) ** 2
    duy = 30 * fy * fy * (fy - 1) ** 2
    a, b, c, d = _h(ix, iy, seed), _h(ix + 1, iy, seed), _h(ix, iy + 1, seed), _h(ix + 1, iy + 1, seed)
    k1, k2, k4 = b - a, c - a, a - b - c + d
    return a + k1 * ux + k2 * uy + k4 * ux * uy, (k1 + k4 * uy) * dux, (k2 + k4 * ux) * duy

def vn(x, y, seed=0):
    return noise_d(x, y, seed)[0]

def eroded(x, y, seed, octaves=5):
    """fbm whose octaves are damped where the running slope is steep: smooth ridges with gullies cut down the flanks (the look of water-eroded rock)"""
    v, amp, f, dx, dy = 0.0, 0.5, 1.0, 0.0, 0.0
    tot = 0.0
    for o in range(octaves):
        n, gx, gy = noise_d(x * f, y * f, seed + o * 31)
        dx += gx
        dy += gy
        v += amp * n / (1.0 + 2.2 * (dx * dx + dy * dy))
        tot += amp
        amp *= 0.5
        f *= 2.07
    return v / tot

def smooth(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)

def mixc(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))

def lin(c):
    return tuple((x / 255.0) ** 2.2 for x in c)

# ------------------------------------------------------------------ the composition
# points (x east, z south: north is -z), absolute heights. [ridge, ...] each is a polyline of (x, z, height, half-width); `sharp` is the cross-section exponent.
SUMMIT = (60.0, -2300.0, 1560.0)
RIDGES = [
    # --- NORTH: the signature mountain. Asymmetric: a long gentle west arete with three secondary peaks, a short steep east arete, a buttress toward the cabin.
    dict(sharp=0.95, pts=[(60, -2300, 1560, 360), (-520, -2150, 1180, 400), (-1100, -2000, 900, 400), (-1750, -2250, 1010, 420), (-2500, -2100, 640, 420)]),
    dict(sharp=0.85, pts=[(60, -2300, 1560, 300), (430, -2350, 1050, 330), (880, -2200, 820, 330), (1500, -2450, 700, 360)]),
    dict(sharp=1.0, pts=[(60, -2300, 1560, 340), (10, -1750, 900, 400), (-60, -1300, 480, 420)]),
    dict(sharp=1.0, pts=[(60, -2300, 1560, 340), (100, -2900, 1100, 420), (-300, -3500, 800, 460)]),
    dict(sharp=1.1, pts=[(430, -2350, 1050, 320), (560, -1850, 560, 340)]),
    dict(sharp=1.1, pts=[(-520, -2150, 1180, 360), (-600, -1650, 600, 380), (-820, -1280, 380, 380)]),
    # --- EAST: a long jagged range of sharp arêtes running north to south
    dict(sharp=0.8, pts=[(1500, -2450, 700, 360), (2050, -2200, 800, 340), (2300, -1500, 1000, 330), (2450, -700, 900, 330), (2250, 100, 1100, 340), (2500, 900, 850, 340), (2200, 1700, 950, 340), (2350, 2500, 700, 360)]),
    dict(sharp=0.9, pts=[(2300, -1500, 1000, 300), (1750, -1250, 560, 340)]),
    dict(sharp=0.9, pts=[(2250, 100, 1100, 300), (1700, 280, 520, 340), (1500, 700, 380, 360)]),
    # --- SOUTH: lower, broader, with a pass left open behind Pinecrest
    dict(sharp=1.25, pts=[(2350, 2500, 700, 400), (1100, 2800, 760, 420), (200, 2650, 560, 420)]),
    dict(sharp=1.2, pts=[(-1800, 2400, 650, 440), (-800, 2700, 800, 440), (-300, 2650, 540, 420)]),
    dict(sharp=1.1, pts=[(-800, 2700, 800, 400), (-700, 3500, 1000, 460), (100, 3700, 900, 460)]),
    dict(sharp=1.1, pts=[(1100, 2800, 760, 400), (1200, 3600, 920, 460)]),
    # --- WEST: a broad, rounded massif with snowfields
    dict(sharp=1.5, pts=[(-2500, -2100, 640, 460), (-2300, -900, 950, 520), (-2500, 0, 1100, 540), (-2200, 900, 850, 500), (-2300, 1800, 700, 480), (-1800, 2400, 650, 460)]),
    dict(sharp=1.4, pts=[(-2500, 0, 1100, 480), (-1850, -350, 560, 440), (-1500, -100, 380, 420)]),
    dict(sharp=1.3, pts=[(-2200, 900, 850, 440), (-1700, 1100, 520, 440)]),
]

def _spurs():
    """secondary spurs and cols: short side ridges off every long ridge, so the range is a network and not a row of separate peaks"""
    rng = random.Random(77)
    out = []
    for r in RIDGES:
        pts = r["pts"]
        for i in range(len(pts) - 1):
            ax, az, ah, aw = pts[i]
            bx, bz, bh, bw = pts[i + 1]
            for k in range(2):
                t = rng.uniform(0.25, 0.75)
                px, pz, ph = ax + (bx - ax) * t, az + (bz - az) * t, ah + (bh - ah) * t
                ang = math.atan2(bz - az, bx - ax) + rng.choice((-1, 1)) * rng.uniform(0.7, 1.3)
                ln = rng.uniform(350, 800)
                out.append(dict(sharp=r["sharp"] + 0.1, pts=[(px, pz, ph * 0.92, 300), (px + math.cos(ang) * ln, pz + math.sin(ang) * ln, ph * rng.uniform(0.35, 0.6), 280)]))
    return out

def _compose(r, north):
    """composition: each sector is pulled in (or pushed back) and scaled so its peaks clear the tree line seen from the cabin and from Pinecrest"""
    pts = []
    for (x, z, h, w) in r["pts"]:
        if abs(z) >= abs(x) and z < 0:          # north: the signature mountain, ~34 degrees over the cabin
            pts.append((x, z * 0.93, h * 1.04, w * 1.1))
        elif abs(z) >= abs(x):                  # south: lower, but it must still tower over Pinecrest
            pts.append((x, z * 0.85, h * 1.2, w))
        else:                                   # east and west ranges
            pts.append((x * 0.87, z, h * 1.0, w))
    return dict(sharp=r["sharp"], pts=pts)

SEGS = []
for k, r in enumerate(RIDGES + _spurs()):
    rr = _compose(r, False)
    for i in range(len(rr["pts"]) - 1):
        SEGS.append((rr["pts"][i], rr["pts"][i + 1], rr["sharp"]))

def height(x, z):
    d_edge = max(abs(x), abs(z)) - PLAY
    # foothills: a broad slope that rises gently from the valley floor
    t = max(0.0, min(1.0, d_edge / 1500.0))
    base = 36.0 + 250.0 * (t * t * (3 - 2 * t)) ** 1.25 + 46.0 * (eroded(x * 0.0016, z * 0.0016, 5) - 0.4)
    # domain warp: no ridge is straight
    wx = x + 150.0 * (vn(x * 0.0021, z * 0.0021, 3) - 0.5) + 45.0 * (vn(x * 0.0087, z * 0.0087, 4) - 0.5)
    wz = z + 150.0 * (vn(x * 0.0021 + 40, z * 0.0021, 6) - 0.5) + 45.0 * (vn(x * 0.0087 + 9, z * 0.0087, 7) - 0.5)
    best = 0.0
    for (a, b, sharp) in SEGS:
        ax, az, ah, aw = a
        bx, bz, bh, bw = b
        dx, dz = bx - ax, bz - az
        l2 = dx * dx + dz * dz
        tt = ((wx - ax) * dx + (wz - az) * dz) / l2
        tt = max(0.0, min(1.0, tt))
        px, pz = ax + dx * tt, az + dz * tt
        w = aw + (bw - aw) * tt
        d = math.hypot(wx - px, wz - pz)
        if d >= w:
            continue
        hp = ah + (bh - ah) * tt
        v = hp * (1.0 - d / w) ** sharp
        if v > best:
            best = v
    h = max(base, best)
    # erosion: gullies and channels carved into the rock, strongest on the high ground
    rel = max(0.0, min(1.0, (h - 220.0) / 900.0))
    carve = eroded(x * 0.0042 + 11, z * 0.0042 + 5, 11) - 0.35
    fine = eroded(x * 0.013 + 3, z * 0.013 + 7, 17) - 0.35
    h += carve * 360.0 * (0.12 + 0.88 * rel) + fine * 90.0 * rel
    # the border toward the playable ground sinks under the valley floor
    env = smooth(40.0, 360.0, d_edge)
    return h * env - 70.0 * (1.0 - env)

# ------------------------------------------------------------------ the mesh
def axis():
    pos = [0.0]
    x, step = 0.0, 60.0
    while x < 4200.0:
        x += step
        pos.append(x)
        if x > 1400.0:
            step *= 1.08
    return [-p for p in reversed(pos[1:])] + pos

ROCK_A = lin((106, 112, 128))
ROCK_B = lin((136, 140, 154))
ROCK_C = lin((120, 116, 122))
FOREST = lin((70, 108, 100))
FOREST_B = lin((88, 124, 110))
SNOW = lin((238, 242, 250))
SNOW_COOL = lin((206, 218, 238))

def face_color(a, b, c, rng, nseed):
    n = (b - a).cross(c - a)
    n.normalize()
    if n.z < 0:
        n = -n
    mid = (a + b + c) / 3.0
    h = mid.z
    up = n.z
    # concavity (gullies and channels) from the height field around the face; convex = a crest
    s = 70.0
    around = (height(mid.x + s, mid.y) + height(mid.x - s, mid.y) + height(mid.x, mid.y + s) + height(mid.x, mid.y - s)) / 4.0
    conc = max(-1.0, min(1.0, (around - h) / 55.0))
    gully = smooth(0.0, 0.55, conc)
    crest = smooth(0.0, 0.55, -conc)
    tl = 270.0 + 90.0 * vn(mid.x * 0.0021, mid.y * 0.0021, nseed + 1)          # tree line
    sl = tl + 170.0 + 100.0 * vn(mid.x * 0.0017 + 8, mid.y * 0.0017, nseed + 2)  # snow line
    steep = 1.0 - smooth(0.33, 0.62, up)                                          # 1 = cliff
    north = max(0.0, -n.y)                                                         # north-facing slopes keep their snow longer
    elev = smooth(sl - 160.0, sl + 160.0, h + 70.0 * (vn(mid.x * 0.006, mid.y * 0.006, nseed + 3) - 0.5) + 60.0 * north)
    # snow gathers on the upper slopes; cliffs shed it, the gullies and the gentler shoulders keep it, windswept crests lose a little
    snow = elev * (1.0 - steep ** 1.1 * (1.0 - 0.65 * gully)) * (1.0 - 0.25 * crest * steep)
    below = smooth(tl, sl, h) * 0.55 * gully * (1.0 - steep)                       # tongues of snow in the channels below the snow line
    snow = max(snow, below)
    rock = mixc(ROCK_A, ROCK_B, vn(mid.x * 0.01, mid.y * 0.01, nseed + 4))
    rock = mixc(rock, ROCK_C, 0.35 * vn(mid.x * 0.02 + 3, mid.y * 0.02, nseed + 5))
    rock = mixc(rock, ROCK_A, 0.4 * steep)
    forest = mixc(FOREST, FOREST_B, vn(mid.x * 0.03, mid.y * 0.03, nseed + 6))
    ground = mixc(rock, forest, (1.0 - smooth(tl - 60.0, tl + 80.0, h)) * (1.0 - 0.9 * steep))
    col = mixc(ground, mixc(SNOW, SNOW_COOL, 0.45 * (1.0 - elev) + 0.25 * steep), snow)
    # pixelated variation: a few discrete brightness steps per face
    q = rng.choice((0.93, 0.97, 1.0, 1.03, 1.07))
    return tuple(min(1.0, v * q) for v in col)

def build_all():
    ax = axis()
    n = len(ax)
    print("grid", n, "x", n)
    hs = [[height(ax[i], ax[j]) for i in range(n)] for j in range(n)]
    rng = random.Random(5)
    sectors = {"north": [], "east": [], "south": [], "west": []}
    for j in range(n - 1):
        for i in range(n - 1):
            x0, x1, z0, z1 = ax[i], ax[i + 1], ax[j], ax[j + 1]
            if max(abs(x0), abs(x1), abs(z0), abs(z1)) < PLAY + 20.0:
                continue
            p00 = Vector((x0, z0, hs[j][i]))
            p10 = Vector((x1, z0, hs[j][i + 1]))
            p01 = Vector((x0, z1, hs[j + 1][i]))
            p11 = Vector((x1, z1, hs[j + 1][i + 1]))
            if max(p00.z, p10.z, p01.z, p11.z) < -45.0:
                continue
            cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
            if abs(cz) >= abs(cx):
                key = "north" if cz < 0 else "south"
            else:
                key = "east" if cx > 0 else "west"
            if (i + j) % 2 == 0:
                tris = [(p00, p10, p01), (p10, p11, p01)]
            else:
                tris = [(p00, p10, p11), (p00, p11, p01)]
            sectors[key] += tris
    mat = bpy.data.materials.new("MtnMat")
    mat.use_nodes = True
    vc = mat.node_tree.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    mat.node_tree.links.new(vc.outputs["Color"], mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    report = []
    for key, tris in sectors.items():
        bm = bmesh.new()
        layer = bm.loops.layers.float_color.new("Col")
        for (a, b, c) in tris:
            if (b - a).cross(c - a).length < 1e-6:
                continue
            col = face_color(a, b, c, rng, 40)
            # the exporter turns Blender +Y into Godot -Z, so the north-south axis is mirrored here to keep Godot's z as it is
            a, b, c = (Vector((q.x, -q.y, q.z)) for q in (a, b, c))
            if (b - a).cross(c - a).z < 0:
                b, c = c, b
            vs = [bm.verts.new(p) for p in (a, b, c)]
            try:
                f = bm.faces.new(vs)
            except ValueError:
                continue
            f.smooth = False
            for lp in f.loops:
                lp[layer] = (col[0], col[1], col[2], 1.0)
        bm.normal_update()
        me = bpy.data.meshes.new("MTN_sector_" + key)
        bm.to_mesh(me)
        bm.free()
        me.color_attributes.active_color = me.color_attributes["Col"]
        me.color_attributes.render_color_index = 0
        me.materials.append(mat)
        obj = bpy.data.objects.new("MTN_sector_" + key, me)
        bpy.context.scene.collection.objects.link(obj)
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "MTN_sector_%s.glb" % key), export_format="GLB", use_selection=True, export_apply=True, export_yup=True, export_vertex_color="ACTIVE")
        report.append((key, len(me.polygons), round(max(v.co.z for v in me.vertices))))
    return report

def trees():
    """decorative far-forest positions on the slopes: dense in the foothills, thinning with height, none above the tree line"""
    rng = random.Random(123)
    out = []
    step = 34.0
    lim = 2900.0
    x = -lim
    while x < lim:
        z = -lim
        while z < lim:
            px, pz = x + rng.uniform(-16, 16), z + rng.uniform(-16, 16)
            z += step
            if max(abs(px), abs(pz)) < PLAY + 260.0:
                continue
            h = height(px, pz)
            if h < 8.0:
                continue
            tl = 270.0 + 90.0 * vn(px * 0.0021, pz * 0.0021, 41)
            if h > tl:
                continue
            gx = height(px + 30, pz) - height(px - 30, pz)
            gz = height(px, pz + 30) - height(px, pz - 30)
            slope = math.hypot(gx, gz) / 60.0
            if slope > 0.75:
                continue
            p = (1.0 - smooth(tl * 0.35, tl, h)) * (1.0 - smooth(0.4, 0.75, slope))
            p *= 0.5 + 0.5 * vn(px * 0.004, pz * 0.004, 43)
            p *= 1.0 - smooth(1800.0, 2900.0, max(abs(px), abs(pz)))
            if rng.random() > p:
                continue
            out.append([round(px, 1), round(h, 1), round(pz, 1)])
        x += step
    return out

for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
rep = build_all()
print("SECTORS", rep)
t = trees()
with open(os.path.join(OUT, "far_trees.json"), "w") as fh:
    json.dump(t, fh, separators=(",", ":"))
print("TREES", len(t))
print("SUMMIT height", height(SUMMIT[0], SUMMIT[1]))
