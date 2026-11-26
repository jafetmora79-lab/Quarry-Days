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
    base = np.array([0.80, 0.805, 0.82])      # a mid snow white, not paper: the sun and sky lift it, they should not have to be fought
    img = np.ones((n, n, 3)) * base
    # three tones of snow in blocky patches: loose bright snow, normal, and light grey compacted snow
    broad = blocky(n, 32, 4, rng) * 0.6 + blocky(n, 32, 8, rng) * 0.4
    tone = np.digitize(broad, [0.38, 0.62])            # 0 compact, 1 normal, 2 loose
    mult = np.array([[0.84, 0.87, 0.94], [0.97, 0.975, 0.985], [1.10, 1.10, 1.09]])      # compacted snow is cooler and darker, loose snow lighter
    img *= mult[tone]
    # small irregular clusters of single pixels, lighter and darker
    for _ in range(520):
        x, y = rng.integers(0, n, 2)
        w, h = rng.integers(1, 4, 2)
        k = 1.0 + rng.choice([-1, 1]) * rng.uniform(0.06, 0.13)
        for dx in range(w):
            for dy in range(h):
                if rng.random() < 0.7:
                    img[(y + dy) % n, (x + dx) % n] *= k
    # a few darker specks of grit (never black marks)
    for _ in range(90):
        x, y = rng.integers(0, n, 2)
        img[y, x] *= 0.72
    return (np.clip(img, 0, 1) * 255).astype(np.uint8)

def road(n=128):
    """Compacted snow on a track: mid grey-white with cooler packed patches, warm brown-grey slush, grit and a few bright flecks."""
    img = np.ones((n, n, 3)) * np.array([0.66, 0.66, 0.675])
    broad = blocky(n, 32, 4, rng) * 0.6 + blocky(n, 32, 8, rng) * 0.4
    tone = np.digitize(broad, [0.34, 0.66])
    mult = np.array([[0.80, 0.78, 0.78], [1.0, 1.0, 1.0], [1.12, 1.12, 1.13]])
    img *= mult[tone]
    slush = blocky(n, 64, 6, rng) > 0.72
    img[slush] *= np.array([0.9, 0.84, 0.78])
    for _ in range(420):
        x, y = rng.integers(0, n, 2)
        w, h = rng.integers(1, 4, 2)
        k = 1.0 + rng.choice([-1, 1]) * rng.uniform(0.06, 0.14)
        for dx in range(w):
            for dy in range(h):
                if rng.random() < 0.7:
                    img[(y + dy) % n, (x + dx) % n] *= k
    for _ in range(120):
        x, y = rng.integers(0, n, 2)
        img[y, x] *= 0.8
    return (np.clip(img, 0, 1) * 255).astype(np.uint8)

def log_wood(n=32):
    """Clean, chunky log wood: warm brown, long grain bands running down the image (along the log), slightly wobbling, a pair of small knots, a faint silvering. Restrained: not rotten."""
    base = np.array([0.62, 0.43, 0.27])
    img = np.ones((n, n, 3)) * base
    x = 0
    while x < n:
        w = int(rng.integers(2, 5))
        tone = rng.uniform(0.9, 1.08)
        for xx in range(x, min(x + w, n)):
            for yy in range(n):
                sh = int(round(1.4 * np.sin(yy / 6.0 + x)))
                img[yy, (xx + sh) % n] = base * tone
        for yy in range(n):
            sh = int(round(1.4 * np.sin(yy / 6.0 + x)))
            img[yy, (x + sh) % n] = base * tone * 0.8
        x += w
    low = np.kron(tiled_noise(8, 4, rng), np.ones((n // 8, n // 8)))
    img *= (0.96 + 0.08 * low)[:, :, None]
    img *= (1.0 + (rng.random((n, n, 1)) - 0.5) * 0.05)
    for _ in range(2):
        kx, ky = rng.integers(2, n - 3, 2)
        img[ky:ky + 3, kx:kx + 3] *= 0.7
        img[ky + 1, kx + 1] *= 0.8
    img *= np.array([0.99, 1.0, 1.01])
    return (np.clip(img, 0, 1) * 255).astype(np.uint8)

def floor_planks(n=64):
    """Interior plank floor: boards 8 px wide running along x, staggered end joints, a dark seam between boards, warm brown tones, a little grain and two nail dots per joint. Seamless."""
    base = np.array([0.58, 0.40, 0.24])
    img = np.zeros((n, n, 3))
    bh = 8
    for r in range(n // bh):
        tone = rng.uniform(0.88, 1.1)
        joint = int(rng.integers(0, n))
        for x in range(n):
            for y in range(bh):
                col = base * tone
                if y == 0:
                    col = col * 0.55
                elif y == bh - 1:
                    col = col * 1.06
                img[r * bh + y, x] = col
        for y in range(bh):
            img[r * bh + y, joint] = base * tone * 0.5
        for dy in (2, 5):
            img[r * bh + dy, (joint + 2) % n] = base * 0.35
            img[r * bh + dy, (joint - 2) % n] = base * 0.35
    grain = np.kron(tiled_noise(16, 4, rng), np.ones((n // 16, n // 16)))
    img *= (0.95 + 0.1 * grain)[:, :, None]
    img *= (1.0 + (rng.random((n, n, 1)) - 0.5) * 0.06)
    return (np.clip(img, 0, 1) * 255).astype(np.uint8)

def fieldstone(n=64):
    """Mortared fieldstone: rows of rounded stones of different widths in warm greys, dark joints, a lit top edge on each stone. Seamless."""
    img = np.ones((n, n, 3)) * np.array([0.2, 0.19, 0.18])
    y = 0
    while y < n:
        h = int(rng.integers(9, 14))
        h = min(h, n - y) if n - y < 14 else h
        x = int(rng.integers(0, 8))
        start = x
        while x < start + n:
            w = int(rng.integers(12, 22))
            if start + n - x < w + 6:
                w = start + n - x
            tone = rng.uniform(0.85, 1.15)
            warm = rng.uniform(-0.03, 0.04)
            col = np.array([0.50 + warm, 0.48, 0.45 - warm]) * tone
            for yy in range(y + 1, y + h):
                for xx in range(x + 1, x + w):
                    c = col.copy()
                    if yy == y + 1:
                        c = c * 1.15
                    if yy >= y + h - 2:
                        c = c * 0.8
                    if xx in (x + 1, x + w - 1) and (yy in (y + 1, y + h - 1)):
                        c = np.array([0.2, 0.19, 0.18])
                    img[yy % n, xx % n] = c
            x += w
        y += h
    img *= (1.0 + (rng.random((n, n, 1)) - 0.5) * 0.08)
    return (np.clip(img, 0, 1) * 255).astype(np.uint8)

def bark(n=64, base=(0.50, 0.35, 0.22), dark=(0.30, 0.20, 0.13), light=(0.66, 0.50, 0.34)):
    """Pixel-art pine bark: long vertical furrows (dark), flat plates between them (mid brown) and a few lighter ridges, wrapping seamlessly."""
    cols = n // 4
    x = np.arange(n)
    # furrow lines: a wobbling vertical line every few pixels
    img = np.zeros((n, n, 3))
    base = np.array(base)
    dark = np.array(dark)
    light = np.array(light)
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

def shingles(n=64):
    """Weathered roof shakes: rows of boards with staggered joints, grey-brown, dark gaps, wrapping seamlessly."""
    img = np.zeros((n, n, 3))
    base = np.array([0.34, 0.28, 0.23])
    row_h = 8
    for ry in range(n // row_h):
        off = int(rng.integers(0, 8))
        tone = rng.uniform(0.86, 1.1)
        for xx in range(n):
            seg = (xx + off) // 8
            k = tone * (0.9 + 0.1 * ((seg * 7 + ry * 3) % 5) / 4.0)
            for yy in range(row_h):
                col = base * k * (0.8 + 0.2 * yy / (row_h - 1))
                if (xx + off) % 8 == 0:
                    col = base * 0.45
                if yy == 0:
                    col = col * 0.6
                img[ry * row_h + yy, xx] = col
    img *= (1.0 + (rng.random((n, n, 1)) - 0.5) * 0.16)
    return (np.clip(img, 0, 1) * 255).astype(np.uint8)

Image.fromarray(bark(64), "RGB").save(os.path.join(OUT, "T_bark_pixel.png"))
Image.fromarray(snow(128), "RGB").save(os.path.join(OUT, "T_snow_pixel.png"))
Image.fromarray(road(128), "RGB").save(os.path.join(OUT, "T_road_pixel.png"))
Image.fromarray(log_wood(32), "RGB").save(os.path.join(OUT, "T_log_weathered_pixel.png"))
Image.fromarray(shingles(64), "RGB").save(os.path.join(OUT, "T_shingle_pixel.png"))
Image.fromarray(floor_planks(64), "RGB").save(os.path.join(OUT, "T_floor_pixel.png"))
Image.fromarray(fieldstone(64), "RGB").save(os.path.join(OUT, "T_stone_pixel.png"))
print("ok")
