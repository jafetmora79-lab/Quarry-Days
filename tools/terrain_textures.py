"""Richer soil / gravel / rock textures for Quarry Days (used by tools/qd_textures.py). Same conventions: small, pixel-art, tileable, nearest-filtered.

topsoil    warm earthy ground with soft two-tone mottling, small clods and a few pebbles (far less speckle than the old calm_ground)
aggregate  gravel: dark compacted fines with clearly separate angular stones of mixed tones
polished   adds angular fracture strokes (limestone, coal) and dark inclusions (iron) on top of a strata texture
"""
import numpy as np

TOPSOIL = [(74, 48, 32), (94, 62, 40), (114, 77, 48), (134, 92, 57), (152, 108, 68), (170, 126, 82)]
CREAM_LIME = [(150, 142, 124), (172, 164, 142), (192, 184, 160), (208, 199, 172), (222, 213, 186), (234, 227, 202)]
CHARCOAL = [(20, 20, 24), (32, 32, 38), (45, 45, 53), (60, 60, 70), (84, 86, 98), (122, 126, 140)]
RUSTY = [(66, 32, 22), (94, 46, 28), (122, 60, 34), (148, 78, 44), (172, 98, 56), (192, 122, 72)]
GRAVEL_MIX = [(80, 74, 68), (104, 98, 90), (128, 121, 110), (152, 144, 130), (176, 166, 150), (112, 92, 70)]


def _canvas(size):
    return np.zeros((size, size, 3), np.uint8)


def _put(a, x, y, c):
    h, w = a.shape[:2]
    a[y % h, x % w] = c


def _pnoise(size, cells, seed):
    rng = np.random.default_rng(seed)
    g = rng.random((cells, cells))
    ys, xs = np.mgrid[0:size, 0:size]
    fx, fy = xs / size * cells, ys / size * cells
    x0, y0 = np.floor(fx).astype(int), np.floor(fy).astype(int)
    tx, ty = fx - x0, fy - y0
    tx, ty = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)
    a, b = g[y0 % cells, x0 % cells], g[y0 % cells, (x0 + 1) % cells]
    c, d = g[(y0 + 1) % cells, x0 % cells], g[(y0 + 1) % cells, (x0 + 1) % cells]
    return (a * (1 - tx) + b * tx) * (1 - ty) + (c * (1 - tx) + d * tx) * ty


def topsoil(size, r, seed):
    rng = np.random.default_rng(seed)
    a = _canvas(size)
    broad, mid = _pnoise(size, 3, seed), _pnoise(size, 7, seed + 1)
    lv = np.full((size, size), 3, int)
    lv += (broad > 0.60).astype(int) - (broad < 0.40).astype(int)
    lv += ((mid > 0.80) & (rng.random((size, size)) < 0.5)).astype(int)
    for _ in range((size // 7) ** 2):                                   # clods, lit from the top-left
        x, y = int(rng.integers(size)), int(rng.integers(size))
        for dx, dy in ((0, 0), (1, 0), (0, 1), (1, 1)):
            lv[(y + dy) % size, (x + dx) % size] -= 1
        lv[y % size, x % size] += 2
    for _ in range(max(2, size // 18)):                                  # pebbles
        x, y = int(rng.integers(size)) % size, int(rng.integers(size)) % size
        lv[y, x] += 3
        if rng.random() < 0.5:
            lv[y, (x + 1) % size] += 2
    for y in range(size):
        for x in range(size):
            a[y, x] = r[int(np.clip(lv[y, x], 0, len(r) - 1))]
    return a


def aggregate(size, r, seed):
    rng = np.random.default_rng(seed)
    a = _canvas(size)
    n = _pnoise(size, 6, seed)
    for y in range(size):
        for x in range(size):
            a[y, x] = r[0 if n[y, x] < 0.5 else 1]
    for _ in range((size * size) // 22):
        cx, cy = int(rng.integers(size)), int(rng.integers(size))
        rx, ry = int(rng.integers(2, 5)), int(rng.integers(2, 4))
        tone = int(rng.integers(2, len(r)))
        for dy in range(-ry, ry + 1):
            for dx in range(-rx, rx + 1):
                q = (dx / (rx + 0.5)) ** 2 + (dy / (ry + 0.5)) ** 2
                if q > 1.0 + 0.25 * rng.random():
                    continue
                lvl = tone + (1 if (dx + dy < -1 and q <= 0.62) else 0)
                if q > 0.62 and dx + dy > 0:
                    lvl = 0                                              # shadow edge
                _put(a, cx + dx, cy + dy, r[int(np.clip(lvl, 0, len(r) - 1))])
    return a


def _facets(a, r, seed, count, lo, hi):
    rng = np.random.default_rng(seed)
    size = a.shape[0]
    dirs = [(1, 0), (1, 1), (0, 1), (1, -1), (2, 1), (1, 2)]
    for _ in range(count):
        x, y = int(rng.integers(size)), int(rng.integers(size))
        dx, dy = dirs[int(rng.integers(len(dirs)))]
        for i in range(int(rng.integers(4, 9))):
            _put(a, x + dx * i, y + dy * i, r[int(rng.integers(lo, hi + 1))])


def _inclusions(a, col, seed, count):
    rng = np.random.default_rng(seed)
    size = a.shape[0]
    for _ in range(count):
        x, y = int(rng.integers(size)), int(rng.integers(size))
        for dx, dy in ((0, 0), (1, 0), (0, 1), (1, 1), (-1, 0)):
            if rng.random() < 0.75:
                _put(a, x + dx, y + dy, col)


def polished(a, kind):
    size = a.shape[0]
    if kind == "coal":
        _facets(a, CHARCOAL, 71, size, 4, 5)                             # bright angular facets
    elif kind == "iron":
        _inclusions(a, RUSTY[0], 72, size // 6)                          # dark mineral inclusions
        _facets(a, RUSTY, 73, size // 2, 4, 5)
    elif kind == "lime":
        _facets(a, CREAM_LIME, 74, size // 2, 0, 1)                      # dark angular fractures
    return a
