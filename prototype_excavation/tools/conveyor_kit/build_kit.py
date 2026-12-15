# Quarry Days modular conveyor kit generator (Blender 5.x, headless).
# blender -b --python build_kit.py -- <glb_out_dir> <preview_dir> [export|demo|all]
# Frame convention in Blender: X = flow, Y = left of flow, Z = up (glTF export converts to Y-up).
# Every module: In at origin, port empties' local +X = flow direction, +Z = surface normal.
import bpy, bmesh, math, sys, os, json
from mathutils import Vector, Matrix

A = sys.argv[sys.argv.index('--') + 1:]
GLB, PREV = A[0], A[1]
MODE = A[2] if len(A) > 2 else 'all'
os.makedirs(GLB, exist_ok=True); os.makedirs(PREV, exist_ok=True)

# ---- master dimensions (m) ----
LEN = 2.0; HB = 0.37; HO = 0.5; BELT_TOP = 0.265; BELT_T = 0.03; RAIL = 0.34
R_CURVE = 2.0; SLOPE = 20.0; R_KNEE = 3.0; UVLEN = 0.5; DRUM_R = 0.1325
YEL = (1.0, 0.72, 0.10); GREY = (0.42, 0.44, 0.47); CHAR = (0.10, 0.10, 0.11)
BLUE = (0.16, 0.33, 0.62); DGREY = (0.25, 0.26, 0.28)

# ---------- materials ----------
def belt_img():
    if 'belt_tex' in bpy.data.images: return bpy.data.images['belt_tex']
    n = 64; img = bpy.data.images.new('belt_tex', n, n); px = []
    for y in range(n):
        for x in range(n):
            u = x / n; v = y / n; c = 0.085
            if abs(u - (0.72 - 0.6 * abs(v - 0.5))) < 0.05: c = 0.20
            if u < 0.03: c = 0.16
            if (x * 7 + y * 13) % 11 == 0: c *= 1.15
            px += [c, c, c, 1.0]
    img.pixels = px; img.pack()
    return img

def mat(name, col, rough=0.55, metal=0.0, tex=False):
    if name in bpy.data.materials: return bpy.data.materials[name]
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (*col, 1); b.inputs['Roughness'].default_value = rough
    b.inputs['Metallic'].default_value = metal; m.diffuse_color = (*col, 1)
    if tex:
        t = m.node_tree.nodes.new('ShaderNodeTexImage'); t.image = belt_img()
        m.node_tree.links.new(t.outputs['Color'], b.inputs['Base Color'])
    return m

def M_yel(): return mat('Steel_Yellow', YEL, 0.5, 0.1)
def M_grey(): return mat('Metal_Grey', GREY, 0.45, 0.4)
def M_dgrey(): return mat('Metal_DarkGrey', DGREY, 0.5, 0.3)
def M_char(): return mat('Slot_Charcoal', CHAR, 0.8)
def M_belt(): return mat('Rubber_Belt', (0.1, 0.1, 0.11), 0.9, 0.0, tex=True)
def M_blue(): return mat('Motor_Blue', BLUE, 0.4, 0.2)

# ---------- mesh builder ----------
class Part:
    def __init__(s, name): s.name = name; s.v = []; s.uv = []; s.f = []; s.fm = []; s.mats = []
    def mi(s, m):
        if m not in s.mats: s.mats.append(m)
        return s.mats.index(m)
    def vert(s, p, uv=(0, 0)): s.v.append(tuple(p)); s.uv.append(uv); return len(s.v) - 1
    def face(s, idx, mi): s.f.append(list(idx)); s.fm.append(mi)
    def build(s):
        if not s.v: return None
        bm = bmesh.new(); vs = [bm.verts.new(p) for p in s.v]; bm.verts.ensure_lookup_table()
        uvl = bm.loops.layers.uv.new('UVMap')
        for idx, mi in zip(s.f, s.fm):
            try: f = bm.faces.new([vs[i] for i in idx])
            except ValueError: continue
            f.material_index = mi
            for l, i in zip(f.loops, idx): l[uvl].uv = s.uv[i]
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        me = bpy.data.meshes.new(s.name); bm.to_mesh(me); bm.free()
        for m in s.mats: me.materials.append(m)
        ob = bpy.data.objects.new(s.name, me); bpy.context.scene.collection.objects.link(ob)
        return ob

def frame(P, T):
    T = T.normalized(); S = Vector((-T.y, T.x, 0)).normalized(); U = T.cross(S)
    return P, T, S, U

def fmat(P, T, S=None, U=None):
    if S is None: _, T, S, U = frame(P, T)
    return Matrix(((T.x, S.x, U.x, P.x), (T.y, S.y, U.y, P.y), (T.z, S.z, U.z, P.z), (0, 0, 0, 1)))

def box(pt, C, ax, size, m):
    h = [x / 2 for x in size]; mi = pt.mi(m); vs = []
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1):
                vs.append(pt.vert(C + ax[0] * h[0] * sx + ax[1] * h[1] * sy + ax[2] * h[2] * sz))
    for f in [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]:
        pt.face([vs[i] for i in f], mi)

def bx(pt, lo, hi, m):  # axis aligned box from corner to corner (world axes)
    X = Vector((1, 0, 0)); Y = Vector((0, 1, 0)); Z = Vector((0, 0, 1))
    box(pt, (Vector(lo) + Vector(hi)) / 2, (X, Y, Z), [hi[i] - lo[i] for i in range(3)], m)

def cyl(pt, C, ax, t0, t1, a1, a2, r, n, m):
    mi = pt.mi(m); r0 = []; r1 = []
    for k in range(n):
        a = 2 * math.pi * k / n; d = a1 * math.cos(a) * r + a2 * math.sin(a) * r
        r0.append(pt.vert(C + ax * t0 + d)); r1.append(pt.vert(C + ax * t1 + d))
    for k in range(n):
        j = (k + 1) % n; pt.face([r0[k], r0[j], r1[j], r1[k]], mi)
    pt.face(r0, mi); pt.face(r1, mi)

def prism(pt, poly, z0, z1, m):  # poly: list of (x,y) world, extruded in z
    mi = pt.mi(m); b = [pt.vert(Vector((x, y, z0))) for x, y in poly]; t = [pt.vert(Vector((x, y, z1))) for x, y in poly]
    n = len(poly)
    for k in range(n):
        j = (k + 1) % n; pt.face([b[k], b[j], t[j], t[k]], mi)
    pt.face(b, mi); pt.face(t, mi)

def prism_xz(pt, poly, y0, y1, m):  # poly (x,z), extruded along y
    mi = pt.mi(m); b = [pt.vert(Vector((x, y0, z))) for x, z in poly]; t = [pt.vert(Vector((x, y1, z))) for x, z in poly]
    n = len(poly)
    for k in range(n):
        j = (k + 1) % n; pt.face([b[k], b[j], t[j], t[k]], mi)
    pt.face(b, mi); pt.face(t, mi)

# ---------- paths ----------
class Path:
    def __init__(s, pitch=0.0, yaw=0.0, P=None):
        s.P = P or Vector((0, 0, 0)); p = math.radians(pitch); y = math.radians(yaw)
        s.T = Vector((math.cos(p) * math.cos(y), math.cos(p) * math.sin(y), math.sin(p)))
        s.cum = 0.0; s.pts = [(s.P.copy(), s.T.copy(), 0.0)]
    def line(s, L, step=0.5):
        n = max(1, round(L / step)); d = L / n
        for i in range(n):
            s.P = s.P + s.T * d; s.cum += d; s.pts.append((s.P.copy(), s.T.copy(), s.cum))
    def arc(s, kind, deg, R):
        _, T0, S0, U0 = frame(s.P, s.T); P0 = s.P.copy(); c0 = s.cum
        tot = math.radians(abs(deg)); sg = 1 if deg > 0 else -1
        N0 = (S0 if kind == 'yaw' else U0) * sg
        n = max(2, math.ceil(tot / math.radians(7.5)))
        for i in range(1, n + 1):
            th = tot * i / n
            P = P0 + T0 * (R * math.sin(th)) + N0 * (R * (1 - math.cos(th)))
            T = T0 * math.cos(th) + N0 * math.sin(th)
            s.pts.append((P, T, c0 + R * th))
        s.P, s.T, s.cum = s.pts[-1][0], s.pts[-1][1], s.pts[-1][2]

def at(pts, s):
    s = max(0.0, min(pts[-1][2], s))
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        if s <= b[2] + 1e-9:
            t = (s - a[2]) / max(b[2] - a[2], 1e-9)
            return (a[0].lerp(b[0], t), a[1].lerp(b[1], t).normalized(), s)
    return pts[-1]

def sub(pts, s0, s1):
    return [at(pts, s0)] + [p for p in pts if s0 + 1e-6 < p[2] < s1 - 1e-6] + [at(pts, s1)]

def sweep(pt, pts, prof, m, uvfn=None, dz=0.0):
    mi = pt.mi(m); rings = []
    for (P, T, c) in pts:
        _, T, S, U = frame(P, T)
        rings.append([pt.vert(P + S * y + U * (z + dz), uvfn(c, y) if uvfn else (0, 0)) for (y, z) in prof])
    n = len(prof)
    for i in range(len(rings) - 1):
        for j in range(n):
            k = (j + 1) % n; pt.face([rings[i][j], rings[i][k], rings[i + 1][k], rings[i + 1][j]], mi)
    pt.face(rings[0], mi); pt.face(rings[-1], mi)

PL = [(HB, 0), (0.475, 0), (HO, 0.025), (HO, RAIL - 0.025), (0.475, RAIL), (HB, RAIL)]
PR = [(-y, z) for y, z in PL][::-1]
SLOTL = [(HO, 0.10), (HO + 0.008, 0.10), (HO + 0.008, 0.19), (HO, 0.19)]
SLOTR = [(-y, z) for y, z in SLOTL][::-1]
BP = [(-HB, BELT_TOP - BELT_T), (HB, BELT_TOP - BELT_T), (HB, BELT_TOP), (-HB, BELT_TOP)]
beltuv = lambda c, y: (c / UVLEN, (y + HB) / (2 * HB))

def empty(name, M):
    e = bpy.data.objects.new(name, None); e.empty_display_type = 'ARROWS'; e.empty_display_size = 0.15
    bpy.context.scene.collection.objects.link(e); e.matrix_world = M; return e

class Piece:
    def __init__(s, name):
        s.name = name; s.parts = {}; s.ports = {}
    def part(s, n):
        if n not in s.parts: s.parts[n] = Part(n)
        return s.parts[n]
    def port(s, n, M): s.ports[n] = M
    def finish(s):
        for p in s.parts.values(): p.build()
        for n, M in s.ports.items(): empty(n, M)

def conveyor(pc, pts, left=True, right=True, belt_dz=0.0, slot_range=None, drum_end=False,
             rollers=True, ties=True, tie_min=0.0, roller_min=0.0, belt=True):
    L = pts[-1][2]; fr = pc.part('Frame'); bl = pc.part('Belt'); rl = pc.part('Rollers')
    if left: sweep(fr, pts, PL, M_yel())
    if right: sweep(fr, pts, PR, M_yel())
    a, b = slot_range if slot_range else (0.25, L - 0.25)
    if b - a > 0.6:
        sp = sub(pts, a, b)
        if left: sweep(fr, sp, SLOTL, M_char())
        if right: sweep(fr, sp, SLOTR, M_char())
    if ties:
        k = 0
        while 0.25 + 0.5 * k < L - 0.1:
            s = 0.25 + 0.5 * k; k += 1
            if s < tie_min: continue
            P, T, S, U = frame(*at(pts, s)[:2])
            box(fr, P + U * 0.045, (T, S, U), (0.06, 2 * HB, 0.05), M_yel())
    if rollers:
        k = 0
        while 0.2 + 0.4 * k < L - 0.2:
            s = 0.2 + 0.4 * k; k += 1
            if s < roller_min: continue
            P, T, S, U = frame(*at(pts, s)[:2])
            cyl(rl, P + U * 0.2, S, -HB, HB, T, U, 0.03, 8, M_grey())
    if belt:
        bend = L - (DRUM_R if drum_end else 0)
        sweep(bl, sub(pts, 0, bend), BP, M_belt(), beltuv, belt_dz)
    if drum_end:
        P, T, S, U = frame(*at(pts, L - DRUM_R)[:2])
        cyl(rl, P + U * DRUM_R, S, -HB, HB, T, U, DRUM_R, 14, M_belt())
        cyl(rl, P + U * DRUM_R, S, -HB - 0.02, HB + 0.02, T, U, 0.04, 8, M_grey())

def markers(pc, pts, label='', supports=(), pfx=''):
    pc.port('Port_In' + pfx, fmat(*frame(pts[0][0], pts[0][1])))
    pc.port('Port_Out' + pfx, fmat(*frame(pts[-1][0], pts[-1][1])))
    for k, (P, T, c) in enumerate(pts):
        _, T, S, U = frame(P, T); pc.port('Path%s_%02d' % (label, k), fmat(P + U * BELT_TOP, T, S, U))
    for k, s in enumerate(supports):
        P, T = at(pts, s)[:2]; pc.port('Support_%d' % k, fmat(*frame(P, T)))

# ---------- pieces ----------
def p_straight(name='straight'):
    pc = Piece(name); p = Path(); p.line(LEN); conveyor(pc, p.pts); markers(pc, p.pts, supports=(1.0,)); return pc

def p_incline():
    pc = Piece('inclined'); p = Path(pitch=SLOPE); p.line(LEN); conveyor(pc, p.pts); markers(pc, p.pts, supports=(1.0,)); return pc

def p_knee(up):
    pc = Piece('knee_concave' if up else 'knee_convex')
    p = Path(pitch=0 if up else SLOPE); p.arc('pitch', SLOPE if up else -SLOPE, R_KNEE)
    conveyor(pc, p.pts, slot_range=(9, 0)); markers(pc, p.pts); return pc

def p_curve(deg, right=False):
    pc = Piece('curve%d%s' % (deg, '_r' if right else '')); p = Path(); p.arc('yaw', -deg if right else deg, R_CURVE)
    conveyor(pc, p.pts, slot_range=(0.2, p.cum - 0.2)); markers(pc, p.pts, supports=(p.cum / 2,)); return pc

def p_y(merge):
    pc = Piece('y_merge' if merge else 'y_split')
    pa = Path(); pa.line(0.6, 0.3); pa.arc('yaw', 45, R_CURVE)
    pb = Path(); pb.line(0.6, 0.3); pb.arc('yaw', -45, R_CURVE)
    Xe = pa.pts[-1][0].x
    def mir(pts):
        if not merge: return pts
        tot = pts[-1][2]
        return [(Vector((Xe - P.x, P.y, P.z)), Vector((T.x, -T.y, -T.z)), tot - c) for P, T, c in reversed(pts)]
    mx = (lambda x: Xe - x) if merge else (lambda x: x)
    A = mir(pa.pts); B = mir(pb.pts)
    conveyor(pc, A, left=True, right=False, slot_range=(0.2, A[-1][2] - 0.2))
    # second branch: belt a hair lower so the shared deck never z-fights
    conveyor(pc, B, left=False, right=True, belt_dz=-0.001, slot_range=(0.2, B[-1][2] - 0.2), tie_min=0.9 if not merge else 0, roller_min=0.8 if not merge else 0)
    # divider wedge between the two belts (replaces both inner rails)
    th0 = math.acos(R_CURVE / (R_CURVE + HB)); n = 8; ea = []; eb = []
    for i in range(n + 1):
        th = th0 + (math.radians(45) - th0) * i / n
        P = Vector((0.6 + R_CURVE * math.sin(th), R_CURVE * (1 - math.cos(th)))); S = Vector((-math.sin(th), math.cos(th)))
        ea.append(P - S * HB); eb.append(Vector((P.x, -P.y)) - Vector((S.x, -S.y)) * 0 - Vector((S.x, -S.y)) * 0)
        eb[-1] = Vector((ea[-1].x, -ea[-1].y))
    th = math.radians(45); P = Vector((0.6 + R_CURVE * math.sin(th), R_CURVE * (1 - math.cos(th)))); S = Vector((-math.sin(th), math.cos(th)))
    ca = P - S * HO; cb = Vector((ca.x, -ca.y))
    poly = [ea[0]] + ea[1:] + [ca, cb] + eb[1:][::-1]
    poly = [(mx(q.x), q.y) for q in poly]
    prism(pc.part('Frame'), poly, 0, RAIL, M_yel())
    if not merge:
        pc.port('Port_In', fmat(*frame(A[0][0], A[0][1]))); pc.port('Port_Out_L', fmat(*frame(A[-1][0], A[-1][1])))
        pc.port('Port_Out_R', fmat(*frame(B[-1][0], B[-1][1])))
    else:
        pc.port('Port_In_L', fmat(*frame(A[0][0], A[0][1]))); pc.port('Port_In_R', fmat(*frame(B[0][0], B[0][1])))
        pc.port('Port_Out', fmat(*frame(A[-1][0], A[-1][1])))
    for k, (P, T, c) in enumerate(A):
        _, T, S, U = frame(P, T); pc.port('PathL_%02d' % k, fmat(P + U * BELT_TOP, T, S, U))
    for k, (P, T, c) in enumerate(B):
        _, T, S, U = frame(P, T); pc.port('PathR_%02d' % k, fmat(P + U * BELT_TOP, T, S, U))
    sx = Xe - 0.3 if merge else 0.3
    pc.port('Support_0', fmat(Vector((sx, 0, 0)), Vector((1, 0, 0))))
    return pc

def p_chute():
    pc = Piece('transfer_chute'); p = Path(); p.line(LEN); conveyor(pc, p.pts, slot_range=(1.0, LEN - 0.25)); markers(pc, p.pts, supports=(1.4,))
    fr = pc.part('Frame'); poly = [(0, RAIL), (0, 1.05), (0.45, 1.05), (0.95, RAIL)]
    for y0, y1 in ((HB, HO), (-HO, -HB)): prism_xz(fr, poly, y0, y1, M_yel())
    bx(fr, (0, -HO, BELT_TOP), (0.06, HO, 1.05), M_yel())
    pc.port('Port_Drop_In', fmat(Vector((0.5, 0, 1.3)), Vector((0, 0, -1)), Vector((0, 1, 0)), Vector((1, 0, 0))))
    return pc

def p_drive():
    pc = Piece('drive_head'); p = Path(); p.line(LEN)
    conveyor(pc, p.pts, slot_range=(0.25, LEN - 0.85), drum_end=True); markers(pc, p.pts, supports=(1.0,))
    pc.port('Motor_Mount', fmat(Vector((LEN - 0.45, HO, 0.17)), Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))))
    return pc

def p_endcap():
    pc = Piece('end_cap'); p = Path(); p.line(1.0); conveyor(pc, p.pts, slot_range=(0.2, 0.8), drum_end=True)
    markers(pc, p.pts, supports=(0.5,)); return pc

def p_hopper():
    pc = Piece('hopper_feed'); p = Path(); p.line(LEN); conveyor(pc, p.pts, slot_range=(1.7, 1.8)); markers(pc, p.pts)
    h = pc.part('Hopper'); cx = 0.9; zb = RAIL + 0.02; zt = 1.2
    def ring(hx, hy, zs): return [Vector((cx - hx, -hy, zs[0])), Vector((cx + hx, -hy, zs[1])), Vector((cx + hx, hy, zs[1])), Vector((cx - hx, hy, zs[0]))]
    ot = ring(0.82, 0.85, (zt, zt)); ob = ring(0.45, 0.45, (zb, zb + 0.28))
    t = 0.035
    it = ring(0.82 - t, 0.85 - t, (zt, zt)); ib = ring(0.45 - t, 0.45 - t, (zb + 0.01, zb + 0.29))
    mi = h.mi(M_yel()); V = lambda L_: [h.vert(q) for q in L_]
    vot, vob, vit, vib = V(ot), V(ob), V(it), V(ib)
    for k in range(4):
        j = (k + 1) % 4
        h.face([vot[k], vot[j], vob[j], vob[k]], mi); h.face([vit[k], vit[j], vib[j], vib[k]], mi)
        h.face([vot[k], vot[j], vit[j], vit[k]], mi); h.face([vob[k], vob[j], vib[j], vib[k]], mi)
    ps = pc.part('Stand')
    for sx in (-1, 1):
        for sy in (-1, 1):
            X = cx + sx * 0.74; Y = sy * 0.76
            bx(ps, (X - 0.05, Y - 0.05, -0.5), (X + 0.05, Y + 0.05, 0.93), M_grey())
            bx(ps, (X - 0.11, Y - 0.11, -0.5), (X + 0.11, Y + 0.11, -0.46), M_dgrey())
    for sy in (-1, 1):
        bx(ps, (cx - 0.79, sy * 0.76 - 0.04, 0.86), (cx + 0.79, sy * 0.76 + 0.04, 0.94), M_grey())
        bx(ps, (cx - 0.79, sy * 0.76 - 0.04, -0.3), (cx + 0.79, sy * 0.76 + 0.04, -0.22), M_grey())
    for sx in (-1, 1):
        bx(ps, (cx + sx * 0.74 - 0.04, -0.8, 0.86), (cx + sx * 0.74 + 0.04, 0.8, 0.94), M_grey())
        bx(ps, (cx + sx * 0.74 - 0.04, -0.8, -0.3), (cx + sx * 0.74 + 0.04, 0.8, -0.22), M_grey())
    return pc

def p_joint():
    pc = Piece('joint_bracket'); b = pc.part('Bracket'); g = M_grey()
    for sy in (-1, 1):
        bx(b, (-0.14, sy * HO + (0 if sy > 0 else -0.035), 0.03), (0.14, sy * HO + (0.035 if sy > 0 else 0), RAIL - 0.03), g)
        for sx in (-0.08, 0.08):
            for z in (0.1, 0.24):
                cyl(b, Vector((sx, sy * (HO + 0.035), z)), Vector((0, 1, 0)), 0, 0.02 * sy if False else 0.02, Vector((1, 0, 0)), Vector((0, 0, 1)), 0.022, 6, M_dgrey()) if sy > 0 else \
                cyl(b, Vector((sx, sy * (HO + 0.035), z)), Vector((0, 1, 0)), -0.02, 0, Vector((1, 0, 0)), Vector((0, 0, 1)), 0.022, 6, M_dgrey())
    bx(b, (-0.14, -HO - 0.035, -0.035), (0.14, HO + 0.035, 0.0), g)
    pc.port('Port_Joint', Matrix.Identity(4)); return pc

def p_foot():
    pc = Piece('support_foot'); f = pc.part('Foot')
    bx(f, (-0.13, -0.13, 0), (0.13, 0.13, 0.04), M_dgrey()); bx(f, (-0.085, -0.085, 0.04), (0.085, 0.085, 0.09), M_grey())
    pc.port('Port_Ground', Matrix.Identity(4)); return pc

def p_support(h=0.6, name='adjustable_support'):
    pc = Piece(name); c = pc.part('Cradle'); g = M_grey()
    bx(c, (-0.14, -HO, -0.03), (0.14, HO, 0), g)
    for sy in (-1, 1):
        Y = sy * 0.435
        bx(c, (-0.06, Y - 0.06, -0.28), (0.06, Y + 0.06, -0.03), M_dgrey())
    p = pc.part('Post')    # unit length, origin at its top: scale Z to adjust
    for sy in (-1, 1):
        Y = sy * 0.435; bx(p, (-0.04, Y - 0.04, -1.0), (0.04, Y + 0.04, 0), g)
    f = pc.part('Foot')
    for sy in (-1, 1):
        Y = sy * 0.435; bx(f, (-0.13, Y - 0.13, 0), (0.13, Y + 0.13, 0.04), M_dgrey()); bx(f, (-0.07, Y - 0.07, 0.04), (0.07, Y + 0.07, 0.08), g)
    pc.h = h; pc.port('Port_Attach', Matrix.Identity(4)); pc.port('Port_Ground', Matrix.Translation((0, 0, -h)))
    return pc

def p_motor():
    pc = Piece('motor_unit'); m = pc.part('Motor'); g = M_grey(); bl = M_blue()
    X = Vector((1, 0, 0)); Y = Vector((0, 1, 0)); Z = Vector((0, 0, 1))
    bx(m, (-0.11, 0, -0.13), (0.11, 0.03, 0.13), g); bx(m, (-0.09, 0.03, -0.1), (0.09, 0.17, 0.1), g)
    C = Vector((0, 0, 0)); cyl(m, C, Y, 0.17, 0.47, X, Z, 0.11, 8, bl)
    for k in range(5): cyl(m, C, Y, 0.24 + 0.045 * k, 0.26 + 0.045 * k, X, Z, 0.128, 8, bl)
    cyl(m, C, Y, 0.47, 0.5, X, Z, 0.06, 8, g)
    pc.port('Port_Mount', Matrix.Identity(4)); return pc

BUILD = {
    'straight': p_straight, 'inclined': p_incline, 'knee_concave': lambda: p_knee(True), 'knee_convex': lambda: p_knee(False),
    'curve90': lambda: p_curve(90), 'curve90_r': lambda: p_curve(90, True), 'curve45': lambda: p_curve(45), 'curve45_r': lambda: p_curve(45, True),
    'y_split': lambda: p_y(False), 'y_merge': lambda: p_y(True), 'transfer_chute': p_chute, 'drive_head': p_drive, 'end_cap': p_endcap,
    'hopper_feed': p_hopper, 'joint_bracket': p_joint, 'support_foot': p_foot, 'adjustable_support': p_support, 'motor_unit': p_motor,
}

def build(name, **kw):
    before = set(bpy.data.objects)
    pc = (p_support(**kw) if name == 'adjustable_support' else BUILD[name]()); pc.finish()
    objs = [o for o in bpy.data.objects if o not in before]
    if name == 'adjustable_support':
        h = pc.h
        for o in objs:
            if o.name.startswith('Post'): o.location.z = -0.12; o.scale.z = h - 0.04 - 0.12
            if o.name.startswith('Foot'): o.location.z = -h
    return objs, pc.ports

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)

# ---------- export ----------
def export_all():
    man = {}
    for name in BUILD:
        reset(); objs, ports = build(name)
        fp = os.path.join(GLB, name + '.glb')
        bpy.ops.export_scene.gltf(filepath=fp, export_format='GLB', export_apply=True, export_cameras=False, export_lights=False)
        tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs if o.type == 'MESH')
        man[name] = {'tris': tris, 'ports': {k: [round(v, 4) for v in (M.translation.x, M.translation.y, M.translation.z)] for k, M in ports.items() if not k.startswith('Path')},
                     'path_points': len([k for k in ports if k.startswith('Path')])}
        print('EXPORT', name, tris, 'tris')
    json.dump(man, open(os.path.join(GLB, 'kit_manifest.json'), 'w'), indent=1)

# ---------- demo ----------
def scene_setup():
    sc = bpy.context.scene; sc.render.engine = 'BLENDER_WORKBENCH'
    sh = sc.display.shading; sh.light = 'STUDIO'; sh.color_type = 'TEXTURE'; sh.show_shadows = True; sh.studio_light = 'outdoor.sl'; sh.shadow_intensity = 0.25
    sh.show_cavity = False
    sc.world = bpy.data.worlds.new('w'); sc.world.color = (0.80, 0.88, 0.96)
    sc.view_settings.view_transform = 'Standard'

def ground(cx, cy, size):
    bpy.ops.mesh.primitive_plane_add(size=size, location=(cx, cy, -0.01)); g = bpy.context.active_object
    m = mat('Ground', (0.78, 0.72, 0.60), 1.0); g.data.materials.append(m)

def add(name, inport, inname='Port_In', **kw):
    objs, lp = build(name, **kw); M = inport @ lp[inname].inverted()
    for o in objs: o.matrix_world = M @ o.matrix_basis
    return {k: M @ v for k, v in lp.items()}

def joint(M): add('joint_bracket', M, 'Port_Joint')

def supports(w, h_override=None):
    for k, M in w.items():
        if k.startswith('Support_'):
            P = M.translation; h = P.z
            if h < 0.2: continue
            yaw = math.atan2(M.col[0][1], M.col[0][0])
            add('adjustable_support', Matrix.Translation(P) @ Matrix.Rotation(yaw, 4, 'Z'), 'Port_Attach', h=h)

def demo():
    reset(); scene_setup(); allp = {}
    cur = Matrix.Translation((0, 0, 0.5))
    w = add('hopper_feed', cur); prev = w['Port_Out']; joint(prev); L = [w]
    for n in ['straight', 'straight', 'curve90', 'straight', 'knee_concave', 'inclined', 'knee_convex', 'straight']:
        w = add(n, prev); supports(w); prev = w['Port_Out']; joint(prev)
    w = add('y_split', prev); supports(w); A = w['Port_Out_L']; B = w['Port_Out_R']; joint(A); joint(B)
    for n in ['curve45_r', 'straight', 'curve45_r']: w = add(n, A); supports(w); A = w['Port_Out']; joint(A)
    for n in ['curve45', 'straight', 'curve45']: w = add(n, B); supports(w); B = w['Port_Out']; joint(B)
    w = add('y_merge', A, 'Port_In_L'); supports(w)
    print('MERGE_MISMATCH', (w['Port_In_R'].translation - B.translation).length)
    prev = w['Port_Out']; joint(prev)
    w = add('straight', prev); supports(w); prev = w['Port_Out']; joint(prev)
    w = add('drive_head', prev); supports(w)
    add('motor_unit', w['Motor_Mount'], 'Port_Mount')
    render_all('demo')

def bbox():
    mn = Vector((1e9,) * 3); mx = Vector((-1e9,) * 3)
    for o in bpy.data.objects:
        if o.type == 'MESH' and o.name != 'Plane':
            for c in o.bound_box:
                w = o.matrix_world @ Vector(c); mn = Vector(map(min, mn, w)); mx = Vector(map(max, mx, w))
    return mn, mx

def cam_shot(tag, loc, target, ortho=None, lens=26, res=(1600, 1000)):
    sc = bpy.context.scene
    cam = bpy.data.objects.get('cam') or bpy.data.objects.new('cam', bpy.data.cameras.new('cam'))
    if cam.name not in sc.collection.objects: sc.collection.objects.link(cam)
    sc.camera = cam; cam.data.clip_end = 1000; cam.data.clip_start = 0.05
    cam.location = loc
    cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler() if ortho is None or tag != 'top' else (0, 0, 0)
    if ortho: cam.data.type = 'ORTHO'; cam.data.ortho_scale = ortho
    else: cam.data.type = 'PERSP'; cam.data.lens = lens
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.filepath = os.path.join(PREV, tag + '.png'); bpy.ops.render.render(write_still=True)

def render_all(prefix):
    mn, mx = bbox(); c = (mn + mx) / 2; size = max(mx.x - mn.x, mx.y - mn.y); osz = max(mx.x - mn.x, (mx.y - mn.y) * 1.6)
    ground(c.x, c.y, size * 1.6)
    cam_shot('top', (c.x, c.y, 60), c, ortho=osz * 1.1)
    cam_shot('iso', c + Vector((size * 0.55, -size * 0.6, size * 0.45)), c, lens=28)
    # side: along X looking -X, ortho
    cam_shot('side', (c.x + 80, c.y, c.z), c, ortho=max(mx.y - mn.y, (mx.z - mn.z) * 1.6) * 1.15)
    # first person at 1.7 m: start of line looking down it, and beside the incline / splitter
    cam_shot('fp_hopper', (-2.6, -0.9, 1.7), (3.0, 0.0, 0.8), lens=22)
    cam_shot('fp_incline', (13.5, 6.0, 1.7), (8.0, 8.5, 0.8), lens=22)
    cam_shot('fp_split', (11.0, 9.0, 1.7), (8.0, 14.0, 1.0), lens=22)
    cam_shot('fp_curve', (3.5, 3.5, 1.7), (7.5, 1.5, 0.8), lens=22)

def sheet():
    reset(); scene_setup()
    names = ['straight', 'inclined', 'knee_concave', 'knee_convex', 'curve90', 'curve45', 'y_split', 'y_merge', 'transfer_chute', 'hopper_feed',
             'drive_head', 'end_cap', 'adjustable_support', 'support_foot', 'joint_bracket', 'motor_unit']
    for i, n in enumerate(names):
        x = (i % 4) * 7.0; y = -(i // 4) * 6.0
        M = Matrix.Translation((x, y, 0.5 if n not in ('adjustable_support', 'support_foot', 'joint_bracket', 'motor_unit') else 0.6))
        if n == 'adjustable_support': add(n, M, 'Port_Attach', h=0.6)
        elif n == 'support_foot': add(n, Matrix.Translation((x, y, 0)), 'Port_Ground')
        elif n == 'joint_bracket': add(n, M, 'Port_Joint')
        elif n == 'motor_unit': add(n, M, 'Port_Mount')
        elif n == 'y_merge': add(n, M, 'Port_In_L')
        else: add(n, M)
        t = bpy.data.curves.new('t' + n, 'FONT'); t.body = n; t.size = 0.35
        o = bpy.data.objects.new('lbl' + n, t); bpy.context.scene.collection.objects.link(o); o.location = (x, y - 1.2 - (0.9 if n == 'hopper_feed' else 0), 0.0)
        t.materials.append(mat('Lbl', (0.1, 0.1, 0.1), 1.0))
    render_all('sheet')

if MODE in ('export', 'all'): export_all()
if MODE in ('demo', 'all'): demo()
if MODE in ('sheet', 'all'):
    PREV = os.path.join(PREV, 'sheet'); os.makedirs(PREV, exist_ok=True); sheet()
