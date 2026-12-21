"""Grandpa Walter (78) with the lofted-part method: flat cap, gold round glasses, bushy white brows, walrus moustache, white horseshoe hair, red-and-green flannel with
rolled sleeves, navy suspenders over high-waisted khaki work trousers, a stoop and a little belly. Same builder kit as Cole.
  blender -b --factory-startup -P tools/character_cole/walter.py -- <out_dir> [--gray]"""
import bpy, math, os, sys
from mathutils import Vector, Matrix
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import kit
from kit import loft, loft_y, prism, tube, circle_pts, rounded_outline, rotate_about
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else os.path.join(HERE, "out_walter")
kit.init(os.path.join(HERE, "tex_walter"), gray="--gray" in argv)
for n, t, tl in (("Plaid", "flannel", 0.105), ("Denim", "work", 0.16), ("Patch", "patch", 0.16), ("Strap", "susp", 0.16), ("Cap", "cap", 0.16), ("Boot", "boot", 0.16),
                 ("Sole", "sole", 0.16), ("Skin", "skin", 0.16), ("Nose", "nose", 0.16), ("Beard", "white", 0.16), ("Hair", "white", 0.16), ("Brow", "white", 0.16),
                 ("Mouth", "mouth", 0.16), ("Gold", "gold", 0.16), ("Head", "head", 1.0)):
    kit.mat(n, t, tl)
HY = -0.014
O = bpy.data.objects

# ---- head: a broad old face with a big ear, a bulb nose, bushy brows and a walrus moustache
loft("Head", "Head", [(1.262, 0.102, 0.116, 0.028), (1.292, 0.12, 0.134, 0.03), (1.33, 0.13, 0.142, 0.034), (1.40, 0.128, 0.142, 0.034), (1.46, 0.127, 0.142, 0.036), (1.503, 0.127, 0.142, 0.036)], cy=HY)
loft("Neck", "Skin", [(1.205, 0.056, 0.06, 0.02), (1.285, 0.054, 0.058, 0.02)], cy=-0.01)
loft("Nose", "Nose", [(1.29, 0.034, 0.034, 0.016), (1.335, 0.028, 0.044, 0.016, 0, 0.004), (1.39, 0.02, 0.036, 0.012, 0, -0.002)], cy=-0.162)
for sx in (-1, 1):
    loft("Cheek%d" % sx, "Head", [(1.30, 0.032, 0.02, 0.012), (1.335, 0.04, 0.024, 0.014), (1.365, 0.03, 0.018, 0.01)], cx=sx * 0.078, cy=-0.153)
    loft("Brow%d" % sx, "Brow", [(1.425, 0.058, 0.02, 0.01), (1.452, 0.062, 0.026, 0.012), (1.476, 0.05, 0.02, 0.01)], cx=sx * 0.068, cy=-0.158)
    loft("Ear%d" % sx, "Skin", [(1.33, 0.013, 0.034, 0.008), (1.39, 0.02, 0.046, 0.012), (1.45, 0.013, 0.036, 0.008)], cx=sx * 0.133, cy=0.0)
    loft("HairSide%d" % sx, "Hair", [(1.35, 0.014, 0.075, 0.008), (1.42, 0.017, 0.082, 0.01), (1.47, 0.014, 0.07, 0.008)], cx=sx * 0.135, cy=0.012)
    loft("Whisker%d" % sx, "Beard", [(1.262, 0.026, 0.02, 0.01), (1.30, 0.034, 0.026, 0.012), (1.33, 0.03, 0.022, 0.01)], cx=sx * 0.072, cy=-0.158)
loft("Moustache", "Beard", [(1.298, 0.098, 0.03, 0.014), (1.325, 0.108, 0.032, 0.015), (1.348, 0.09, 0.028, 0.013)], cy=-0.168)
loft("Mouth", "Mouth", [(1.272, 0.03, 0.008, 0.004), (1.284, 0.032, 0.008, 0.004)], cy=-0.175)
loft("HairBack", "Hair", [(1.34, 0.13, 0.062, 0.03), (1.42, 0.134, 0.068, 0.034), (1.49, 0.13, 0.064, 0.034)], cy=0.088)
# gold round glasses: two rims, a bridge and temples to the ears
for sx in (-1, 1):
    tube("Rim%d" % sx, "Gold", circle_pts((sx * 0.064, -0.168, 1.398), 0.034, 14), 0.0034, 5)
    tube("Temple%d" % sx, "Gold", [(sx * 0.098, -0.162, 1.404), (sx * 0.128, -0.12, 1.404), (sx * 0.131, -0.02, 1.40)], 0.0032, 4)
tube("Bridge", "Gold", [(-0.03, -0.17, 1.41), (0.0, -0.172, 1.416), (0.03, -0.17, 1.41)], 0.0034, 5)
# flat cap: a soft pancake crown pulled forward, a short stiff peak
loft("CapCrown", "Cap", [(1.488, 0.142, 0.154, 0.04), (1.528, 0.153, 0.168, 0.05), (1.568, 0.158, 0.175, 0.06), (1.592, 0.146, 0.16, 0.06), (1.6, 0.112, 0.122, 0.05)], cy=-0.014)
prism("Peak", "Cap", [(-0.13, -0.12), (-0.135, -0.18), (-0.1, -0.225), (0.0, -0.238), (0.1, -0.225), (0.135, -0.18), (0.13, -0.12), (0.128, 0.0), (-0.128, 0.0)], "z", 1.484, 1.498, bevel=0.004)
O["Peak"].data.transform(Matrix.Translation((0, -0.1, 1.49)) @ Matrix.Rotation(0.16, 4, "X") @ Matrix.Translation((0, 0.1, -1.49)))

# ---- body: sloped shoulders, a rounded belly, high-waisted trousers with a belt
loft("Torso", "Plaid", [(0.772, 0.198, 0.108, 0.045), (0.90, 0.21, 0.128, 0.055), (1.04, 0.218, 0.124, 0.058), (1.10, 0.23, 0.112, 0.058), (1.15, 0.218, 0.102, 0.055), (1.19, 0.166, 0.09, 0.05), (1.222, 0.1, 0.075, 0.035)])
loft("Pelvis", "Denim", [(0.575, 0.209, 0.106, 0.05), (0.70, 0.212, 0.116, 0.05), (0.86, 0.214, 0.131, 0.055), (0.935, 0.206, 0.126, 0.05)])
loft("Belt", "Boot", [(0.905, 0.218, 0.136, 0.05), (0.94, 0.218, 0.136, 0.05)])
prism("BeltBuckle", "Gold", rounded_outline(0.05, 0.036, 0.006, 0.0, 0.922), "y", -0.142, -0.134, bevel=0.002)
for sx in (-1, 1):
    n = "Left" if sx > 0 else "Right"
    sxp = sx * 0.118
    prism("SuspFront%d" % sx, "Strap", [(sxp - 0.026, 0.94), (sxp + 0.026, 0.94), (sxp + 0.026, 1.172), (sxp - 0.026, 1.172)], "y", -0.14, -0.126, bevel=0.003)
    prism("SuspTop%d" % sx, "Strap", [(sxp - 0.026, -0.128), (sxp + 0.026, -0.128), (sxp + 0.026, 0.128), (sxp - 0.026, 0.128)], "z", 1.172, 1.205, bevel=0.004)
    prism("SuspBack%d" % sx, "Strap", [(sxp - 0.026, 0.93), (sxp + 0.026, 0.93), (sxp + 0.026, 1.172), (sxp - 0.026, 1.172)], "y", 0.124, 0.138, bevel=0.003)
    prism("SuspClip%d" % sx, "Gold", rounded_outline(0.036, 0.04, 0.006, sxp, 0.95), "y", -0.146, -0.138, bevel=0.002)
    lx = sx * 0.127
    loft("Leg%d" % sx, "Denim", [(0.2, 0.082, 0.102, 0.035), (0.39, 0.080, 0.100, 0.035), (0.55, 0.083, 0.103, 0.04), (0.62, 0.087, 0.105, 0.04)], cx=lx)
    loft("Hem%d" % sx, "Patch", [(0.15, 0.092, 0.106, 0.03), (0.2, 0.092, 0.106, 0.03)], cx=lx)
    loft_y("BootSole%d" % sx, "Sole", [(0.128, 0.02, 0.088, 0.02, 0.012), (-0.2, 0.02, 0.092, 0.02, 0.012)], cx=lx)
    loft_y("Boot%d" % sx, "Boot", [(0.125, 0.06, 0.082, 0.045, 0.03), (0.10, 0.08, 0.098, 0.062, 0.034), (-0.02, 0.082, 0.101, 0.062, 0.034), (-0.12, 0.072, 0.1, 0.052, 0.034), (-0.195, 0.054, 0.088, 0.036, 0.03)], cx=lx)
    loft("Shaft%d" % sx, "Boot", [(0.07, 0.097, 0.104, 0.03), (0.158, 0.095, 0.102, 0.03)], cx=lx, cy=0.004)
    ax = sx * 0.28
    loft("Sleeve%d" % sx, "Plaid", [(0.935, 0.080, 0.100, 0.04), (1.04, 0.082, 0.102, 0.042), (1.10, 0.086, 0.106, 0.046), (1.15, 0.08, 0.1, 0.05), (1.19, 0.05, 0.072, 0.035, -sx * 0.03, 0)], cx=ax)
    loft("CuffRoll%d" % sx, "Plaid", [(0.795, 0.09, 0.11, 0.04), (0.82, 0.096, 0.116, 0.042), (0.91, 0.096, 0.116, 0.042), (0.94, 0.088, 0.108, 0.04)], cx=ax)
    loft("Forearm%d" % sx, "Skin", [(0.66, 0.05, 0.056, 0.022), (0.72, 0.056, 0.062, 0.024), (0.80, 0.06, 0.066, 0.026)], cx=sx * 0.296)
    hx = sx * 0.3
    loft("Palm%d" % sx, "Skin", [(0.56, 0.072, 0.068, 0.03), (0.62, 0.076, 0.07, 0.032), (0.68, 0.064, 0.062, 0.028)], cx=hx, cy=-0.004)
    loft("Fingers%d" % sx, "Skin", [(0.478, 0.054, 0.032, 0.02, 0, -0.08), (0.53, 0.066, 0.044, 0.024, 0, -0.066), (0.58, 0.07, 0.052, 0.026, 0, -0.04), (0.625, 0.072, 0.062, 0.028, 0, -0.014)], cx=hx)
    for gi, fo in enumerate((-0.0225, 0.0, 0.0225)):
        loft("Groove%d_%d" % (sx, gi), "Brow", [(0.495, 0.0035, 0.004, 0.002, fo * 2, -0.106), (0.54, 0.0035, 0.004, 0.002, fo * 2, -0.1), (0.585, 0.0035, 0.004, 0.002, fo * 2, -0.086)], cx=hx)
    loft("Thumb%d" % sx, "Skin", [(0.505, 0.02, 0.027, 0.01, -sx * 0.054, -0.092), (0.55, 0.027, 0.033, 0.012, -sx * 0.06, -0.074), (0.6, 0.028, 0.035, 0.013, -sx * 0.058, -0.042), (0.65, 0.025, 0.031, 0.012, -sx * 0.052, -0.014)], cx=hx)
loft("CollarStand", "Plaid", [(1.2, 0.082, 0.085, 0.03), (1.262, 0.078, 0.082, 0.03)], cy=-0.01)
for sx in (-1, 1):
    prism("CollarFlap%d" % sx, "Plaid", [(sx * 0.012, 1.262), (sx * 0.095, 1.25), (sx * 0.1, 1.2), (sx * 0.024, 1.148)], "y", -0.1, -0.088, bevel=0.004)

# ---- relaxed arms (out a little, elbows forward), then the stoop: the whole upper body leans forward from the hips, the head a little more from the neck
for sx in (-1, 1):
    sh, el = Vector((sx * 0.25, 0.0, 1.12)), Vector((sx * 0.30, 0.0, 0.80))
    m_out = Matrix.Translation(sh) @ Matrix.Rotation(-sx * math.radians(4.5), 4, "Y") @ Matrix.Translation(-sh)
    m_el = Matrix.Translation(el) @ Matrix.Rotation(-0.19, 4, "X") @ Matrix.Translation(-el)
    for ob in list(O):
        nm = ob.name
        if ob.type != "MESH": continue
        if nm.startswith(("Forearm%d" % sx, "Palm%d" % sx, "Fingers%d" % sx, "Groove%d_" % sx, "Thumb%d" % sx)): ob.data.transform(m_el)
        if nm.startswith(("Sleeve%d" % sx, "CuffRoll%d" % sx, "Forearm%d" % sx, "Palm%d" % sx, "Fingers%d" % sx, "Groove%d_" % sx, "Thumb%d" % sx)): ob.data.transform(m_out)
LOWER = ("Pelvis", "Leg", "Hem", "BootSole", "Boot", "Shaft")
HEADISH = ("Head", "Neck", "Nose", "Cheek", "Brow", "Ear", "HairSide", "Whisker", "Moustache", "Mouth", "HairBack", "Rim", "Temple", "Bridge", "CapCrown", "Peak")
upper = [o for o in O if o.type == "MESH" and not o.name.startswith(LOWER)]
rotate_about(upper, (0, 0, 0.62), "X", 0.11)
heads = [o for o in O if o.type == "MESH" and o.name.startswith(HEADISH)]
rotate_about(heads, (0, 0.04, 1.2), "X", 0.05)
# scale the whole figure up to 1.70 m standing
top = max(v.co.z for o in O if o.type == "MESH" for v in o.data.vertices)
S = 1.70 / top
for o in O:
    if o.type == "MESH": o.data.transform(Matrix.Scale(S, 4))
print("WALTER_HEIGHT", round(top * S, 3), "scale", round(S, 3))
kit.uv_all()
kit.render_views(OUT, 1.70, 0.86)
print("WALTER_DONE")
