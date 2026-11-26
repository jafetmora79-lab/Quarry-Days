"""Keeps every Meshy house-kit piece in one palette. Each generated image (and so each texture) drifts a little in saturation and brightness; this pulls the WOOD pixels of every
assets/house_kit/HK_*_0.png toward the same target (hue 8-32 degrees, mean saturation 0.62, a touch darker) and leaves snow, stone, green shutters and amber glass alone.
Run after every batch of new kit pieces:  python tools/normalise_kit_textures.py"""
import glob, os, sys
import numpy as np
from PIL import Image

TARGET_SAT = 0.62
HUE_LO, HUE_HI = 8.0 / 360.0, 32.0 / 360.0
here = os.path.dirname(os.path.abspath(__file__))
folder = os.path.join(here, "..", "assets", "house_kit")

def rgb_to_hsv(a):
    mx = a.max(-1); mn = a.min(-1); d = mx - mn
    h = np.zeros_like(mx)
    m = d > 1e-6
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    h = np.where(m & (mx == r), ((g - b) / np.where(m, d, 1)) % 6, h)
    h = np.where(m & (mx == g), (b - r) / np.where(m, d, 1) + 2, h)
    h = np.where(m & (mx == b), (r - g) / np.where(m, d, 1) + 4, h)
    return np.stack([h / 6.0, np.where(mx > 1e-6, d / np.where(mx > 1e-6, mx, 1), 0), mx], -1)

def hsv_to_rgb(hsv):
    h, s, v = hsv[..., 0] * 6.0, hsv[..., 1], hsv[..., 2]
    i = np.floor(h).astype(int) % 6; f = h - np.floor(h)
    p = v * (1 - s); q = v * (1 - f * s); t = v * (1 - (1 - f) * s)
    out = np.zeros(hsv.shape)
    for k, (r, g, b) in enumerate([(v, t, p), (q, v, p), (p, v, t), (p, q, v), (t, p, v), (v, p, q)]):
        m = i == k
        out[..., 0][m] = r[m]; out[..., 1][m] = g[m]; out[..., 2][m] = b[m]
    return out

for path in sorted(glob.glob(os.path.join(folder, "HK_*_0.png")) + glob.glob(os.path.join(folder, "HK_*_0.jpg"))):
    im = Image.open(path).convert("RGBA")
    a = np.array(im).astype(float) / 255.0
    hsv = rgb_to_hsv(a[..., :3])
    wood = (hsv[..., 0] >= HUE_LO) & (hsv[..., 0] <= HUE_HI) & (hsv[..., 1] > 0.35) & (hsv[..., 2] > 0.1) & (a[..., 3] > 0.5)
    if wood.sum() < 500:
        print("skip", os.path.basename(path)); continue
    mean_s = hsv[..., 1][wood].mean()
    k = float(np.clip(TARGET_SAT / mean_s, 0.55, 1.0))
    if k > 0.97:
        print("ok  ", os.path.basename(path), "sat %.2f" % mean_s); continue
    hsv[..., 1][wood] *= k
    hsv[..., 2][wood] *= 0.94
    # hue towards 20 degrees, a little
    hsv[..., 0][wood] = hsv[..., 0][wood] * 0.75 + (20.0 / 360.0) * 0.25
    a[..., :3] = np.clip(hsv_to_rgb(hsv), 0, 1)
    out = Image.fromarray((a * 255).astype(np.uint8), "RGBA")
    if path.lower().endswith(".jpg"):
        out.convert("RGB").save(path, quality=95)
    else:
        out.save(path)
    print("fix ", os.path.basename(path), "sat %.2f -> %.2f" % (mean_s, mean_s * k))
