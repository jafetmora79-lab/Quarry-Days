"""Pixel textures for Cole (Pillow only, deterministic). python tools/character_cole/paint.py -> tools/character_cole/tex/"""
import os, random
from PIL import Image
OUT = os.path.join(os.path.dirname(__file__), "tex")
os.makedirs(OUT, exist_ok=True)
R = random.Random(7)
def shade(c, k): return tuple(max(0, min(255, int(v * k))) for v in c)
def noisy(c, amt=0.07):
    return shade(c, 1.0 + R.uniform(-amt, amt))

def flat(name, c, size=16, amt=0.06):
    im = Image.new("RGB", (size, size))
    for y in range(size):
        for x in range(size):
            im.putpixel((x, y), noisy(c, amt))
    im.save(os.path.join(OUT, name + ".png"))

def plaid():
    """32x32 tile (0.16 m): orange field, dark-red broad bands, thin cream and dark lines, woven texture."""
    N = 32
    base, red, dark, cream = (222, 128, 52), (156, 56, 40), (92, 40, 34), (240, 196, 104)
    im = Image.new("RGB", (N, N))
    def band(i):
        i %= N
        if 6 <= i < 14: return "red"
        if i in (2,): return "cream"
        if i in (18, 19): return "dark"
        if i in (24,): return "cream"
        return "base"
    for y in range(N):
        for x in range(N):
            a, b = band(x), band(y)
            c = base
            if a == "red" and b == "red": c = shade(red, 0.82)
            elif a == "red" or b == "red": c = red
            elif a == "dark" or b == "dark": c = dark if (a == b) else shade(base, 0.62)
            elif a == "cream" or b == "cream": c = cream
            if (x + y) % 2 == 0: c = shade(c, 0.95)
            im.putpixel((x, y), noisy(c, 0.04))
    im.save(os.path.join(OUT, "plaid.png"))

def denim():
    N = 16
    base = (68, 70, 78)
    im = Image.new("RGB", (N, N))
    for y in range(N):
        for x in range(N):
            c = noisy(base, 0.08)
            if (x + y) % 4 == 0: c = shade(c, 1.12)
            if R.random() < 0.05: c = shade(c, 1.35)            # faded flecks
            im.putpixel((x, y), c)
    im.save(os.path.join(OUT, "denim.png"))

def head():
    W, H, S = 64, 48, 16
    im = Image.new("RGB", (W, H), (0, 0, 0))
    skin, hair, beard = (226, 170, 134), (92, 70, 54), (92, 76, 64)
    def put(x, y, c): im.putpixel((x, y), c)
    def face(ox, oy):      # fill a region with skin
        for y in range(S):
            for x in range(S):
                put(ox + x, oy + y, noisy(skin, 0.04))
    for ox, oy in ((0, 16), (16, 16), (32, 16), (48, 16), (16, 0), (32, 0)): face(ox, oy)
    # FRONT (16,16): rows 0..15, cols 0..15
    fx, fy = 16, 16
    def f(x, y, c): put(fx + x, fy + y, c)
    for x in range(16):
        for y in range(0, 3): f(x, y, noisy(hair, 0.1))                    # fringe under the cap
    for x in (3, 4, 5, 10, 11, 12): f(x, 5, (70, 52, 40))                  # brows
    for x in (4, 5): f(x, 7, (40, 30, 28))                                 # eyes
    for x in (10, 11): f(x, 7, (40, 30, 28))
    for x in (3, 12): f(x, 8, shade(skin, 0.9))
    for y in range(8, 10): f(7, y, shade(skin, 0.86)); f(8, y, shade(skin, 0.86))   # nose
    for y in range(11, 16):                                                # the beard
        for x in range(16):
            f(x, y, noisy(beard if (x + y) % 5 else shade(beard, 1.25), 0.1))
    for x in range(4, 12): f(x, 10, noisy(shade(beard, 0.85), 0.05))       # moustache
    for x in (7, 8): f(x, 12, (150, 84, 76))
    for x in (3, 4, 11, 12): f(x, 11, noisy(beard, 0.1))                               # mouth
    for x in range(6, 10): f(x, 11, shade(beard, 0.7))
    # SIDES (0,16) right, (32,16) left: ear, sideburn, beard along the jaw
    for ox in (0, 32):
        for y in range(16):
            for x in range(16):
                if y < 3: put(ox + x, 16 + y, noisy(hair, 0.1))
                elif (ox == 0 and x >= 12) or (ox == 32 and x <= 3):
                    if y < 9: put(ox + x, 16 + y, noisy(hair, 0.1))
                    else: put(ox + x, 16 + y, noisy(beard, 0.1))
                elif y > 10 and ((ox == 0 and x >= 8) or (ox == 32 and x <= 7)): put(ox + x, 16 + y, noisy(beard, 0.1))
        ex = 6 if ox == 0 else 6
        for y in range(6, 10):
            for x in range(ex, ex + 3): put(ox + x, 16 + y, shade(skin, 0.92))        # ear
    # BACK (48,16): hair then nape
    for y in range(16):
        for x in range(16):
            put(48 + x, 16 + y, noisy(hair, 0.12) if y < 10 else noisy(shade(skin, 0.95), 0.04))
    for x in range(16):
        for y in range(16):
            put(16 + x, y, noisy(hair, 0.1)); put(32 + x, y, noisy(shade(skin, 0.9), 0.04))
    im.save(os.path.join(OUT, "head.png"))

plaid(); denim(); head()
flat("skin", (226, 170, 134), amt=0.04)
flat("cap", (72, 80, 104), amt=0.07)
flat("boot", (160, 92, 48), amt=0.09)
flat("sole", (60, 44, 36), amt=0.05)
flat("strapdark", (50, 52, 60), amt=0.06)
flat("metal", (190, 184, 170), amt=0.05)
flat("beard", (92, 76, 64), amt=0.1)
print("PAINT_OK")
