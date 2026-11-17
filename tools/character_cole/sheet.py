"""Joins the four renders into one turnaround sheet: python tools/character_cole/sheet.py <render_dir> [out.png]"""
import sys, os
from PIL import Image
d = sys.argv[1]
ims = [Image.open(os.path.join(d, n + ".png")) for n in ("front", "q34", "side", "back")]
w, h = ims[0].size
m = Image.new("RGB", (w * 4, h))
for i, im in enumerate(ims): m.paste(im, (i * w, 0))
m.save(sys.argv[2] if len(sys.argv) > 2 else os.path.join(d, "sheet.png"))
