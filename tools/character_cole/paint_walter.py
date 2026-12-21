"""Pixel textures for Grandpa Walter (Pillow only). python tools/character_cole/paint_walter.py -> tools/character_cole/tex_walter/
Palette from tools/character_cast/cast_specs.py: red-and-green flannel, khaki work trousers, navy suspenders, grey flat cap, white hair and brows, gold glasses."""
import os, random
from PIL import Image
OUT = os.path.join(os.path.dirname(__file__), "tex_walter")
os.makedirs(OUT, exist_ok=True)
R = random.Random(5)
def shade(c, k): return tuple(max(0, min(255, int(v * k))) for v in c)
def mix(a, b, t): return tuple(int(a[i] * (1 - t) + b[i] * t) for i in range(3))
def noisy(c, amt=0.04): return shade(c, 1.0 + R.uniform(-amt, amt))
def save(im, name): im.save(os.path.join(OUT, name + ".png"))

def blotchy(name, base, hi, lo, size=16, cluster=3, amt=0.04):
    im = Image.new("RGB", (size, size))
    for y in range(size):
        for x in range(size): im.putpixel((x, y), noisy(base, amt))
    for col in (hi, lo):
        for _ in range(size // 2):
            cx, cy = R.randrange(size), R.randrange(size)
            for dy in range(R.randint(1, max(1, cluster - 1))):
                for dx in range(R.randint(1, cluster)):
                    im.putpixel(((cx + dx) % size, (cy + dy) % size), noisy(col, 0.03))
    save(im, name)

def flannel():
    """24x24 tile: red field, dark green bands, one cream line each way (a faded work flannel)."""
    N = 24
    red, green, cream = (156, 58, 52), (62, 82, 66), (214, 196, 150)
    def band(i):
        i %= N
        if i < 7: return "green"
        if i == 11: return "cream"
        return "red"
    im = Image.new("RGB", (N, N))
    for y in range(N):
        for x in range(N):
            a, b = band(x), band(y)
            if a == "green" and b == "green": c = shade(green, 0.8)
            elif a == "green" or b == "green": c = mix(green, red, 0.55)
            elif a == "cream" or b == "cream": c = mix(cream, red, 0.35)
            else: c = red
            if (x + y) % 2 == 0: c = shade(c, 0.95)
            im.putpixel((x, y), noisy(c, 0.03))
    save(im, "flannel")

def head():
    W, H, S = 64, 48, 16
    im = Image.new("RGB", (W, H))
    skin, hi, lo = (232, 178, 146), (244, 196, 162), (208, 150, 122)
    white, white_lo = (236, 234, 228), (206, 204, 200)
    def put(x, y, c): im.putpixel((x, y), c)
    for ox, oy in ((0, 16), (16, 16), (32, 16), (48, 16), (16, 0), (32, 0)):
        for y in range(S):
            for x in range(S):
                put(ox + x, oy + y, noisy(hi if (x + y) % 7 == 0 else (lo if y < 2 else skin), 0.02))
    fx, fy = 16, 16
    def f(x, y, c): put(fx + x, fy + y, c)
    for x in range(16):
        for y in range(2): f(x, y, shade(skin, 0.6))                         # cap shadow
    for x in list(range(1, 6)) + list(range(10, 15)):                           # bushy white brows
        f(x, 3, white); f(x, 4, white_lo)
    for ex in (3, 10):                                                          # squinting eyes: a dark slit and a hint of blue
        f(ex, 6, (40, 34, 34)); f(ex + 1, 6, (40, 34, 34)); f(ex + 2, 6, (96, 120, 146)); f(ex + 1, 7, lo); f(ex, 7, lo); f(ex + 2, 7, lo)
    for y in range(8, 11): f(7, y, shade(skin, 1.0)); f(8, y, shade(skin, 1.0))
    for x in (2, 3, 12, 13): f(x, 9, (232, 150, 130)); f(x, 10, (232, 150, 130))   # rosy cheeks
    for x in (1, 14): f(x, 6, lo); f(x, 7, lo)                                      # crow's feet
    for x in range(5, 11): f(x, 13, (150, 84, 76))                                  # a smile under the moustache
    for x in range(0, 16): f(x, 15, noisy(lo, 0.02))
    for ox in (0, 32):                                                              # sides: white hair behind the ear, bare cheek in front
        for y in range(16):
            for x in range(16):
                near_front = (x >= 7) if ox == 0 else (x <= 8)
                if y < 2: put(ox + x, 16 + y, shade(skin, 0.6))
                elif 2 <= y < 11 and not near_front: put(ox + x, 16 + y, noisy(white if (x + y) % 4 else white_lo, 0.02))
    for y in range(16):                                                             # back: a horseshoe of white hair, bald crown, nape
        for x in range(16):
            put(48 + x, 16 + y, noisy(white if (x * 5 + y * 3) % 5 else white_lo, 0.02) if 3 <= y < 12 else noisy(lo, 0.02))
    for x in range(16):
        for y in range(16):
            put(16 + x, y, noisy(skin, 0.03)); put(32 + x, y, noisy(lo, 0.03))
    save(im, "head")

flannel(); head()
blotchy("work", (122, 104, 78), (138, 120, 92), (100, 84, 62), cluster=2, amt=0.03)
blotchy("patch", (110, 94, 70), (126, 108, 82), (92, 78, 58), cluster=2, amt=0.03)
blotchy("susp", (44, 56, 86), (56, 70, 104), (34, 44, 70), cluster=2, amt=0.03)
blotchy("cap", (112, 108, 98), (128, 124, 112), (92, 88, 80), cluster=4, amt=0.04)
blotchy("boot", (110, 72, 44), (130, 88, 54), (86, 56, 34), cluster=3)
blotchy("sole", (58, 42, 34), (72, 54, 44), (46, 34, 28), cluster=2)
blotchy("skin", (232, 178, 146), (244, 196, 162), (208, 150, 122), cluster=3, amt=0.02)
blotchy("nose", (230, 150, 124), (242, 170, 140), (208, 126, 104), cluster=2, amt=0.02)
blotchy("white", (236, 234, 228), (248, 246, 242), (204, 202, 198), cluster=2, amt=0.03)
blotchy("gold", (214, 168, 64), (244, 210, 104), (170, 124, 40), cluster=2)
blotchy("lens", (170, 196, 214), (200, 220, 232), (140, 170, 192), cluster=2)
blotchy("mouth", (150, 84, 76), (176, 108, 98), (120, 64, 58), cluster=2)
print("PAINT_WALTER_OK")
