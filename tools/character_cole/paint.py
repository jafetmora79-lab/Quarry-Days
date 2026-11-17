"""Pixel textures for Cole (Pillow only, deterministic). python tools/character_cole/paint.py -> tools/character_cole/tex/
Painted in large deliberate pixels (about 1 cm each) with a small palette and hue-shifted shading, like the reference sheet."""
import os, random
from PIL import Image
OUT = os.path.join(os.path.dirname(__file__), "tex")
os.makedirs(OUT, exist_ok=True)
R = random.Random(11)

def shade(c, k): return tuple(max(0, min(255, int(v * k))) for v in c)
def mix(a, b, t): return tuple(int(a[i] * (1 - t) + b[i] * t) for i in range(3))
def noisy(c, amt=0.05): return shade(c, 1.0 + R.uniform(-amt, amt))

def save(im, name): im.save(os.path.join(OUT, name + ".png"))

def blotchy(name, base, hi, lo, size=16, cluster=3, amt=0.04):
    """A solid colour with a few deliberate lighter / darker pixel clusters (worn cloth, leather, cap)."""
    im = Image.new("RGB", (size, size))
    for y in range(size):
        for x in range(size):
            im.putpixel((x, y), noisy(base, amt))
    for col, n in ((hi, size), (lo, size)):
        for _ in range(n // 2):
            cx, cy = R.randrange(size), R.randrange(size)
            w, h = R.randint(1, cluster), R.randint(1, max(1, cluster - 1))
            for dy in range(h):
                for dx in range(w):
                    im.putpixel(((cx + dx) % size, (cy + dy) % size), noisy(col, 0.03))
    save(im, name)

def plaid():
    """24x24 tile (0.24 m, 1 cm pixels): two overlapping stripe sets, few and large: orange field, maroon bands, a thin yellow line."""
    N = 24
    orange, maroon, yellow, dark = (226, 128, 46), (150, 66, 84), (244, 176, 62), (108, 50, 70)
    def band(i):
        i %= N
        if i < 9: return "maroon"
        if i < 12: return "orange"
        if i < 14: return "yellow"
        if i < 17: return "orange"
        if i < 20: return "maroon"
        return "orange"
    im = Image.new("RGB", (N, N))
    for y in range(N):
        for x in range(N):
            a, b = band(x), band(y)
            if a == "maroon" and b == "maroon": c = dark
            elif a == "maroon" or b == "maroon": c = mix(maroon, orange, 0.5) if (a == "orange" or b == "orange") else mix(maroon, yellow, 0.4)
            elif a == "yellow" or b == "yellow": c = yellow if (a == b) else mix(yellow, orange, 0.45)
            else: c = orange
            if (x + y) % 2 == 0: c = shade(c, 0.96)
            im.putpixel((x, y), noisy(c, 0.03))
    save(im, "plaid")

def head():
    W, H, S = 64, 48, 16
    im = Image.new("RGB", (W, H), (0, 0, 0))
    skin, skin_hi, skin_lo = (250, 172, 112), (255, 194, 134), (226, 144, 94)
    hair, hair_lo = (150, 132, 118), (120, 104, 94)
    beard = (122, 108, 98)
    def put(x, y, c): im.putpixel((x, y), c)
    def fill(ox, oy):
        for y in range(S):
            for x in range(S):
                c = skin
                if y < 2: c = skin_lo
                elif (x + y) % 7 == 0: c = skin_hi
                put(ox + x, oy + y, noisy(c, 0.02))
    for ox, oy in ((0, 16), (16, 16), (32, 16), (48, 16), (16, 0), (32, 0)): fill(ox, oy)
    # FRONT (16,16)
    fx, fy = 16, 16
    def f(x, y, c): put(fx + x, fy + y, c)
    for x in range(16):
        for y in range(0, 2): f(x, y, shade(skin, 0.55))                     # shadow of the cap
    for x in range(1, 6): f(x, 3, (92, 74, 66)); f(x, 4, (92, 74, 66))       # thick brows (also modelled)
    for x in range(10, 15): f(x, 3, (92, 74, 66)); f(x, 4, (92, 74, 66))
    for ex in (2, 10):                                                        # eyes: white with a black pupil toward the nose
        for dx in range(4):
            for dy in range(3): f(ex + dx, 6 + dy, (246, 240, 232))
        for dx in ((2, 3) if ex < 8 else (0, 1)):
            for dy in range(3): f(ex + dx, 6 + dy, (30, 24, 28))
    for y in range(9, 12): f(7, y, shade(skin, 1.0)); f(8, y, shade(skin, 1.0))
    for y in range(10, 16):                                                  # jaw: beard (also modelled), skin shows at cheeks above
        for x in range(16):
            if y >= 12 or x < 2 or x > 13:
                f(x, y, noisy(beard if (x * 3 + y * 5) % 7 else shade(beard, 1.12), 0.05))
    for x in range(6, 10): f(x, 13, (60, 34, 34))                            # mouth
    # SIDES: (0,16) = the character's right (+X before the flip), (32,16) = left
    for ox in (0, 32):
        for y in range(16):
            for x in range(16):
                near_front = (x >= 7) if ox == 0 else (x <= 8)               # the cheek side of the face
                if y < 2: put(ox + x, 16 + y, shade(skin, 0.55))
                elif 2 <= y < 11 and not near_front: put(ox + x, 16 + y, noisy(hair if (x + y) % 5 else hair_lo, 0.04))   # hair above and behind the ear
                elif y >= 11 and not near_front: put(ox + x, 16 + y, noisy(skin, 0.02))
                elif y >= 10 and near_front: put(ox + x, 16 + y, noisy(beard, 0.05))
    # BACK: hair down to the nape
    for y in range(16):
        for x in range(16):
            put(48 + x, 16 + y, noisy(hair if (x * 7 + y * 3) % 6 else hair_lo, 0.04) if y < 12 else noisy(skin_lo, 0.02))
    for x in range(16):
        for y in range(16):
            put(16 + x, y, noisy(hair, 0.04)); put(32 + x, y, noisy(skin_lo, 0.03))
    save(im, "head")

plaid()
blotchy("denim", (86, 80, 84), (100, 92, 92), (70, 64, 70), cluster=2, amt=0.03)
blotchy("patch", (102, 92, 90), (116, 104, 98), (84, 76, 76), cluster=2, amt=0.03)
blotchy("strapdark", (70, 66, 74), (82, 78, 86), (58, 54, 62), cluster=2, amt=0.03)
blotchy("cuff", (72, 70, 84), (88, 86, 100), (58, 56, 70), cluster=3)
blotchy("cap", (84, 86, 110), (98, 100, 124), (70, 72, 96), cluster=5, amt=0.03)
blotchy("boot", (190, 108, 52), (214, 134, 68), (146, 80, 40), cluster=4)
blotchy("sole", (74, 52, 42), (92, 66, 54), (56, 40, 34), cluster=3)
blotchy("skin", (250, 172, 112), (255, 194, 134), (226, 144, 94), cluster=3, amt=0.02)
blotchy("nose", (232, 140, 90), (244, 164, 108), (210, 118, 76), cluster=2, amt=0.02)
blotchy("beard", (122, 108, 98), (146, 130, 118), (100, 88, 80), cluster=3)
blotchy("hair", (150, 132, 118), (166, 148, 132), (120, 104, 94), cluster=3)
blotchy("brow", (92, 74, 66), (110, 92, 82), (74, 58, 52), cluster=2)
blotchy("mouth", (70, 40, 40), (150, 90, 84), (50, 28, 30), cluster=2)
blotchy("gold", (214, 160, 56), (244, 206, 96), (168, 118, 36), cluster=2)
print("PAINT_OK")
