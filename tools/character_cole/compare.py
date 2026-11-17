"""Side-by-side comparison of the Blender gray renders and the ORIGINAL reference sheet, same scale and camera.
  python tools/character_cole/compare.py <reference.png> <render_dir> <out.png>
Rows: reference crops | Blender render | overlay (reference silhouette in red, render silhouette in cyan, on the render)."""
import sys, os
from PIL import Image, ImageDraw, ImageChops, ImageFilter
ref_path, rdir, out = sys.argv[1:4]
K = 3
ref = Image.open(ref_path).convert("RGB")
BG = ref.getpixel((5, 5))
# (view, body centre x on the sheet, figure x range used for the silhouette)
VIEWS = (("front", 88, (19, 151)), ("q34", 231, (179, 284)), ("side", 360, (310, 382)), ("back", 485, (419, 550)))
W, H = 150, 308
def outline(mask):
    edge = ImageChops.difference(mask.filter(ImageFilter.MaxFilter(3)), mask.filter(ImageFilter.MinFilter(3)))
    return edge
rows = [[], [], []]
for name, cx, (x0, x1) in VIEWS:
    box = (cx - W // 2, 0, cx + W // 2, H)
    crop = ref.crop(box).resize((W * K, H * K), Image.NEAREST)
    # reference silhouette: pixels unlike the background, only inside this figure's own columns
    m = Image.new("L", (W, H), 0)
    px, mp = ref.load(), m.load()
    for y in range(H):
        for x in range(W):
            sx = box[0] + x
            if x0 <= sx <= x1 and sum(abs(px[sx, y][i] - BG[i]) for i in range(3)) > 60:
                mp[x, y] = 255
    m = m.resize((W * K, H * K), Image.NEAREST)
    r = Image.open(os.path.join(rdir, name + ".png")).convert("RGBA")
    flat = Image.new("RGBA", r.size, BG + (255,)); flat.alpha_composite(r); flat = flat.convert("RGB")
    rm = r.split()[3].point(lambda v: 255 if v > 40 else 0)
    ov = flat.copy()
    d = ov.load()
    e1, e2 = outline(m).load(), outline(rm).load()
    for y in range(H * K):
        for x in range(W * K):
            if e1[x, y]: d[x, y] = (255, 60, 60)
            if e2[x, y]: d[x, y] = (60, 230, 255)
    rows[0].append(crop); rows[1].append(flat); rows[2].append(ov)
sheet = Image.new("RGB", (W * K * 4 + 30, H * K * 3 + 20), (20, 20, 24))
for ri, row in enumerate(rows):
    for ci, im in enumerate(row):
        sheet.paste(im, (ci * (W * K + 10), ri * (H * K + 10)))
sheet.save(out)
print("COMPARE_OK", sheet.size)
