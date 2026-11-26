"""Builds assets/textures/T_log_wall_pixel.png from a flat log-wall concept image (logs seen from the front, round log ends at both sides).
Atlas, 640 x 1024: columns 0-3 are four different log bodies (x = around the log, y = along it; the along-axis is mirrored so it tiles); column 4 (top 128 rows) is the round log end.
Run: python tools/make_wall_texture.py <concept image>"""
import sys, os
import numpy as np
from PIL import Image

src = Image.open(sys.argv[1]).convert("RGB")
W, H = src.size
sx, sy = W / 1536.0, H / 1023.0
def box(x0, y0, x1, y1):
    return (int(x0 * sx), int(y0 * sy), int(x1 * sx), int(y1 * sy))
rows = [(140, 262), (282, 402), (420, 542), (560, 678)]
atlas = Image.new("RGB", (640, 1024), (90, 60, 36))
for i, (y0, y1) in enumerate(rows):
    body = src.crop(box(330, y0, 1210, y1))            # one log, straight on, trimmed clear of the end circles
    body = body.resize((512, 128), Image.LANCZOS)      # along x 512, around y 128
    body = body.transpose(Image.TRANSPOSE)             # now x = around (128), y = along (512)
    tile = Image.new("RGB", (128, 1024))
    tile.paste(body, (0, 0))
    tile.paste(body.transpose(Image.FLIP_TOP_BOTTOM), (0, 512))   # mirrored: seamless along the log
    atlas.paste(tile, (i * 128, 0))
end = src.crop(box(150, 143, 290, 270)).resize((128, 128), Image.LANCZOS)
atlas.paste(end, (512, 0))
# the painted logs are far more saturated than the rest of the game: bring them into the muted palette
hsv = np.array(atlas.convert("HSV")).astype(float)
hsv[:, :, 1] *= 0.74
hsv[:, :, 2] *= 0.86
atlas = Image.fromarray(hsv.astype(np.uint8), "HSV").convert("RGB")
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "textures", "T_log_wall_pixel.png")
atlas.save(out)
print("ok", out)
