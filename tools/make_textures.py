"""Timberline's own low-resolution textures: a seamless pixel-art snow (off-white with small irregular pixel clusters and light grey compacted patches). Run: python tools/make_textures.py"""
import os
import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "textures")
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(1125)

def tiled_noise(n, cells, rng):
    """Seamless value noise on an n x n grid with `cells` lattice cells (wraps at the edges)."""
    lat = rng.random((cells, cells))
    xs = np.linspace(0, cells, n, endpoint=False)
    x0 = xs.astype(int) % cells
    x1 = (x0 + 1) % cells
    f = xs - np.floor(xs)
    f = f * f * (3 - 2 * f)
    a = lat[np.ix_(x0, x0)]; b = lat[np.ix_(x0, x1)]; c = lat[np.ix_(x1, x0)]; d = lat[np.ix_(x1, x1)]
    fx = f[None, :]; fy = f[:, None]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy

def blocky(n, res, cells, rng):
    """Noise computed at res x res, then enlarged with hard pixel edges (so the patches are made of chunky pixels)."""
    low = tiled_noise(res, cells, rng)
    k = n // res
    return np.kron(low, np.ones((k, k)))

def snow(n=128):
    base = np.array([0.93, 0.935, 0.945])
    img = np.ones((n, n, 3)) * base
    # three tones of snow in blocky patches: loose bright snow, normal, and light grey compacted snow
    broad = blocky(n, 32, 4, rng) * 0.6 + blocky(n, 32, 8, rng) * 0.4
    tone = np.digitize(broad, [0.38, 0.62])            # 0 compact, 1 normal, 2 loose
    mult = np.array([[0.865, 0.875, 0.895], [0.955, 0.958, 0.965], [1.03, 1.03, 1.03]])
    img *= mult[tone]
    # small irregular clusters of single pixels, lighter and darker
    for _ in range(520):
        x, y = rng.integers(0, n, 2)
        w, h = rng.integers(1, 4, 2)
        k = 1.0 + rng.choice([-1, 1]) * rng.uniform(0.03, 0.065)
        for dx in range(w):
            for dy in range(h):
                if rng.random() < 0.7:
                    img[(y + dy) % n, (x + dx) % n] *= k
    # a few darker specks of grit (never black marks)
    for _ in range(50):
        x, y = rng.integers(0, n, 2)
        img[y, x] *= 0.86
    return (np.clip(img, 0, 1) * 255).astype(np.uint8)

def bark(n=64):
    """Pixel-art pine bark: long vertical furrows (dark), flat plates between them (mid brown) and a few lighter ridges, wrapping seamlessly."""
    cols = n // 4
    x = np.arange(n)
    # furrow lines: a wobbling vertical line every few pixels
    img = np.zeros((n, n, 3))
    base = np.array([0.50, 0.35, 0.22])
    dark = np.array([0.30, 0.20, 0.13])
    light = np.array([0.66, 0.50, 0.34])
    phase = rng.random(cols) * 6.28
    wob = tiled_noise(n, 8, rng)
    for xx in range(n):
        for yy in range(n):
            c = (xx + int(round(3 * np.sin(yy / 9.0 + phase[xx % cols])))) % n
            band = c % 8
            if band == 0:
                col = dark
            elif band == 1:
                col = base * 0.82
            elif band in (4, 5):
                col = light if wob[yy, xx] > 0.5 else base * 1.08
            else:
                col = base
            img[yy, xx] = col
    # pixel noise and a few broken plates (short horizontal cracks)
    img *= (1.0 + (rng.random((n, n, 1)) - 0.5) * 0.14)
    for _ in range(40):
        x0, y0 = rng.integers(0, n, 2)
        for dx in range(rng.integers(2, 6)):
            img[y0 % n, (x0 + dx) % n] *= 0.7
    return (np.clip(img, 0, 1) * 255).astype(np.uint8)

Image.fromarray(bark(64), "RGB").save(os.path.join(OUT, "T_bark_pixel.png"))
Image.fromarray(snow(128), "RGB").save(os.path.join(OUT, "T_snow_pixel.png"))
print("ok")
