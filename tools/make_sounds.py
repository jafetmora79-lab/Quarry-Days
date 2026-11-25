"""Timberlane's sound effects and music, synthesised (no recordings, so there are no licences to track). Writes mono 16-bit WAVs to assets/audio/.
Run:  python tools/make_sounds.py"""
import os, wave
import numpy as np
from scipy import signal

SR = 22050
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")
os.makedirs(OUT, exist_ok=True)
RNG = np.random.default_rng(20241125)

def t_of(sec):
    return np.arange(int(sec * SR)) / SR

def lp(x, fc, order=2):
    b, a = signal.butter(order, min(fc, SR * 0.49) / (SR * 0.5), "low")
    return signal.lfilter(b, a, x)

def hp(x, fc, order=2):
    b, a = signal.butter(order, fc / (SR * 0.5), "high")
    return signal.lfilter(b, a, x)

def bp(x, lo, hi, order=2):
    b, a = signal.butter(order, [lo / (SR * 0.5), min(hi, SR * 0.49) / (SR * 0.5)], "band")
    return signal.lfilter(b, a, x)

def noise(n):
    return RNG.standard_normal(n)

def norm(x, peak=0.85):
    m = np.max(np.abs(x)) + 1e-9
    return x / m * peak

def decay(n, tau):
    return np.exp(-np.arange(n) / (tau * SR))

def fade(x, a=0.005, b=0.02):
    x = x.copy()
    na, nb = int(a * SR), int(b * SR)
    if na > 0:
        x[:na] *= np.linspace(0, 1, na)
    if nb > 0:
        x[-nb:] *= np.linspace(1, 0, nb)
    return x

def loopify(x, xf):
    """a seamless loop: the tail is crossfaded into the head"""
    n = int(xf * SR)
    y = x[:-n].copy()
    w = np.linspace(0, 1, n)
    y[:n] = x[:n] * w + x[-n:] * (1 - w)
    return y

def slow_noise(n, fc):
    """smooth random control signal in about -1..1"""
    x = lp(noise(n), fc, 2)
    return x / (np.max(np.abs(x)) + 1e-9)

def reverb(x, tail=0.7, mix=0.3):
    n = int(tail * SR)
    ir = noise(n) * np.exp(-np.arange(n) / (tail * SR * 0.28))
    ir = lp(ir, 3500)
    wet = signal.fftconvolve(x, ir)[: len(x)]
    wet = wet / (np.max(np.abs(wet)) + 1e-9) * np.max(np.abs(x))
    return x * (1 - mix) + wet * mix

def write(name, x):
    x = np.clip(x, -1, 1)
    data = (x * 32767).astype("<i2")
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())

# ---------------------------------------------------------------- wind
def wind(sec, storm):
    n = int((sec + 2) * SR)
    base = lp(noise(n), 700 if not storm else 1400, 2)
    g1 = 0.55 + 0.45 * slow_noise(n, 0.35 if not storm else 0.7)
    out = base * g1
    out += 0.55 * lp(noise(n), 120, 2) * (0.7 + 0.3 * slow_noise(n, 0.2))
    t = np.arange(n) / SR
    # a thin whistle through the cabin eaves and the pine tops
    for f0, a in (((420, 0.05) if not storm else (780, 0.16)), ((960, 0.0) if not storm else (1700, 0.12))):
        if a <= 0:
            continue
        sweep = f0 * (1.0 + 0.18 * slow_noise(n, 0.4))
        ph = 2 * np.pi * np.cumsum(sweep) / SR
        out += a * np.sin(ph) * (0.5 + 0.5 * slow_noise(n, 0.5))
    if storm:
        out += 0.6 * bp(noise(n), 1600, 4200, 2) * (0.5 + 0.5 * slow_noise(n, 0.9))
    out = loopify(out, 2.0)
    return norm(out, 0.8)

# ---------------------------------------------------------------- footsteps and chopping
def step_snow(seed):
    r = np.random.default_rng(seed)
    n = int(0.34 * SR)
    x = np.zeros(n)
    body = bp(r.standard_normal(n), 1200, 5500, 2) * decay(n, 0.07)
    x += body * 0.9
    for _ in range(r.integers(5, 9)):                         # the grains of snow squeaking under the boot
        at = int(r.uniform(0.0, 0.14) * SR)
        ln = int(r.uniform(0.004, 0.012) * SR)
        g = bp(r.standard_normal(ln + 1), r.uniform(2200, 4200), r.uniform(5000, 8000), 2) * np.hanning(ln + 1)
        x[at:at + len(g)] += g * r.uniform(0.5, 1.2)
    x += lp(r.standard_normal(n), 220, 2) * decay(n, 0.05) * 1.5      # the weight on the ground
    return fade(norm(x, 0.7), 0.002, 0.03)

def step_wood(seed):
    r = np.random.default_rng(seed)
    n = int(0.22 * SR)
    t = np.arange(n) / SR
    x = np.sin(2 * np.pi * (95 + 12 * r.random()) * t) * decay(n, 0.045)
    x += lp(r.standard_normal(n), 1200, 2) * decay(n, 0.02) * 0.7
    x += np.sin(2 * np.pi * (260 + 40 * r.random()) * t) * decay(n, 0.03) * 0.25
    return fade(norm(x, 0.7), 0.001, 0.02)

def chop(seed):
    r = np.random.default_rng(seed)
    n = int(0.55 * SR)
    t = np.arange(n) / SR
    x = np.sin(2 * np.pi * (82 + 14 * r.random()) * t) * decay(n, 0.10)
    x += bp(r.standard_normal(n), 700, 2600, 2) * decay(n, 0.035) * 0.9          # the blade biting
    x += np.sin(2 * np.pi * (205 + 30 * r.random()) * t) * decay(n, 0.13) * 0.45  # the trunk ringing hollow
    x[:int(0.004 * SR)] += hp(r.standard_normal(int(0.004 * SR)), 2500) * 1.2
    return fade(norm(x, 0.85), 0.001, 0.05)

def tree_fall():
    sec = 3.6
    n = int(sec * SR)
    t = np.arange(n) / SR
    x = np.zeros(n)
    creak_n = int(1.5 * SR)
    am = 0.5 + 0.5 * np.sin(2 * np.pi * (9 + 5 * t[:creak_n]) * t[:creak_n])
    cr = bp(noise(creak_n), 260, 760, 2) * am * np.linspace(0.2, 1.0, creak_n) ** 1.5
    x[:creak_n] += cr * 0.8
    at = int(1.5 * SR)
    m = n - at
    x[at:] += lp(noise(m), 2800, 2) * decay(m, 0.30) * 1.1                      # the crash through the branches
    x[at:] += np.sin(2 * np.pi * 52 * np.arange(m) / SR) * decay(m, 0.38) * 1.0  # the trunk hitting the ground
    b2 = int(0.28 * SR)
    x[at + b2:] += (np.sin(2 * np.pi * 60 * np.arange(m - b2) / SR) * decay(m - b2, 0.18) * 0.5 + lp(noise(m - b2), 900, 2) * decay(m - b2, 0.1) * 0.4)
    return fade(norm(x, 0.9), 0.01, 0.2)

# ---------------------------------------------------------------- the fire
def fire(sec=8.0):
    n = int((sec + 1) * SR)
    x = lp(noise(n), 260, 2) * (0.35 + 0.15 * slow_noise(n, 1.5))
    x += 0.15 * bp(noise(n), 400, 1200, 2) * (0.4 + 0.6 * np.abs(slow_noise(n, 4.0)))
    pops = np.zeros(n)
    for _ in range(int(sec * 28)):
        at = int(RNG.uniform(0, n - 2000))
        ln = int(RNG.uniform(0.002, 0.02) * SR)
        g = bp(noise(ln + 1), RNG.uniform(900, 3000), RNG.uniform(4000, 9000), 2) * np.exp(-np.arange(ln + 1) / (ln * 0.4 + 1))
        pops[at:at + len(g)] += g * RNG.exponential(0.6)
    for _ in range(int(sec * 2.2)):                           # a bigger snap now and then
        at = int(RNG.uniform(0, n - 4000))
        ln = int(0.03 * SR)
        g = lp(noise(ln), 2500, 2) * np.exp(-np.arange(ln) / (0.006 * SR)) * RNG.uniform(1.5, 3.0)
        pops[at:at + ln] += g
    x = x + pops * 0.5
    return norm(loopify(x, 1.0), 0.8)

# ---------------------------------------------------------------- the animals
def vowel(x, f1, f2, q=1.0):
    return bp(x, f1 * 0.8, f1 * 1.25, 2) * 0.8 + bp(x, f2 * 0.85, f2 * 1.2, 2) * 0.5

def howl(sec, f_lo, f_hi, seed):
    r = np.random.default_rng(seed)
    n = int(sec * SR)
    t = np.arange(n) / SR
    u = t / sec
    contour = np.interp(u, [0, 0.08, 0.3, 0.6, 0.85, 1.0], [f_lo * 0.9, f_lo, f_hi, f_hi * 0.97, f_lo * 1.08, f_lo * 0.8])
    contour = contour * (1 + 0.012 * np.sin(2 * np.pi * 5.2 * t) * np.minimum(1, t / 1.0))
    ph = 2 * np.pi * np.cumsum(contour) / SR
    x = np.zeros(n)
    for k, a in ((1, 1.0), (2, 0.55), (3, 0.3), (4, 0.16), (5, 0.08)):
        x += a * np.sin(k * ph + r.uniform(0, 6.28))
    x = vowel(x, 650, 1150) + 0.06 * lp(r.standard_normal(n), 2500)
    env = np.interp(u, [0, 0.12, 0.45, 0.8, 1.0], [0, 0.8, 1.0, 0.7, 0.0])
    x = x * env
    x = reverb(x, 1.1, 0.35)
    return norm(lp(x, 4200, 2), 0.85)

def bear_roar(sec=3.0):
    n = int(sec * SR)
    t = np.arange(n) / SR
    u = t / sec
    f0 = np.interp(u, [0, 0.1, 0.5, 1.0], [70, 95, 80, 58]) * (1 + 0.03 * slow_noise(n, 12))
    ph = np.cumsum(f0) / SR
    pulse = (signal.sawtooth(2 * np.pi * ph, 0.2)) * (0.6 + 0.4 * np.sin(2 * np.pi * 21 * t))      # the rattling growl
    src = pulse + 0.35 * noise(n) * (0.4 + 0.6 * np.abs(slow_noise(n, 6)))
    x = bp(src, 180, 520, 2) * 1.0 + bp(src, 700, 1300, 2) * 0.8 + bp(src, 1500, 2300, 2) * 0.35
    x = np.tanh(x * 2.2)
    env = np.interp(u, [0, 0.07, 0.25, 0.7, 1.0], [0, 0.9, 1.0, 0.8, 0.0])
    x = reverb(x * env, 0.8, 0.25)
    return norm(lp(x, 3800, 2), 0.9)

def bear_huff():
    n = int(0.9 * SR)
    x = np.zeros(n)
    for at, ln, a in ((0.05, 0.22, 1.0), (0.4, 0.28, 0.85)):
        i, m = int(at * SR), int(ln * SR)
        env = np.sin(np.linspace(0, np.pi, m)) ** 1.5
        x[i:i + m] += (lp(noise(m), 900, 2) * 0.9 + 0.5 * bp(noise(m), 120, 300)) * env * a
    return norm(x, 0.8)

# ---------------------------------------------------------------- vehicles, body, interface
def engine(sec=2.0):
    n = int(sec * SR)
    t = np.arange(3 * n) / SR                                 # three periods, filtered, then the last one kept: no start-up transient at the loop point
    f = 30.0                                                  # 60 firing cycles in the loop: exactly periodic
    x = np.zeros(3 * n)
    r = np.random.default_rng(5)
    for k in range(1, 26):
        x += (1.0 / k ** 1.1) * np.sin(2 * np.pi * k * f * t + r.uniform(0, 6.28)) * (1.0 + 0.3 * np.sin(2 * np.pi * 2 * t + k))
    x += 0.05 * np.sin(2 * np.pi * 7 * t)
    x = lp(x, 900, 2)
    x = x[2 * n:]
    return norm(x, 0.7)

def breath(sec=4.0):
    n = int(sec * SR)
    t = np.arange(n) / SR
    cyc = 0.62
    env = np.clip(np.sin(2 * np.pi * cyc * t), 0, 1) ** 1.6
    x = bp(noise(n), 500, 2600, 2) * env
    x += 0.4 * bp(noise(n), 2000, 5000, 2) * env * (0.5 + 0.5 * np.sin(2 * np.pi * 13 * t))     # chattering teeth
    # make the loop seamless: the cycle count is a whole number
    cyc_n = int(round(cyc * sec))
    x = x[: int(cyc_n / cyc * SR)]
    return norm(x, 0.6)

def ui_click():
    n = int(0.07 * SR)
    t = np.arange(n) / SR
    x = np.sin(2 * np.pi * 1500 * t) * decay(n, 0.012) + 0.5 * hp(noise(n), 3000) * decay(n, 0.004)
    return norm(x, 0.5)

def coin():
    n = int(0.6 * SR)
    t = np.arange(n) / SR
    x = np.sin(2 * np.pi * 1318 * t) * decay(n, 0.12)
    i = int(0.07 * SR)
    x[i:] += np.sin(2 * np.pi * 1760 * t[: n - i]) * decay(n - i, 0.2) * 1.1
    x += 0.2 * np.sin(2 * np.pi * 3520 * t) * decay(n, 0.05)
    return fade(norm(x, 0.6), 0.001, 0.05)

# ---------------------------------------------------------------- music: a slow, warm generative piece in A minor
def music(sec=64.0):
    n = int((sec + 4) * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    r = np.random.default_rng(7)
    note = lambda m: 440.0 * 2 ** ((m - 69) / 12)
    chords = [[57, 60, 64, 67, 71], [53, 57, 60, 64, 67], [48, 55, 59, 64, 67], [55, 59, 62, 64, 69]]     # Am9, Fmaj7, Cmaj7, G6
    bar = sec / 8.0
    for b in range(8):
        ch = chords[b % 4]
        i0 = int((b * bar - 0.8) * SR)
        i1 = int(((b + 1) * bar + 1.6) * SR)
        i0c = max(0, i0)
        i1c = min(n, i1)
        tt = (np.arange(i0c, i1c) - i0) / SR
        length = (i1 - i0) / SR
        env = np.sin(np.pi * np.clip(tt / length, 0, 1)) ** 1.4
        pad = np.zeros(len(tt))
        for m in ch:
            for det in (-0.12, 0.0, 0.1):
                f = note(m) * 2 ** (det / 12)
                pad += (np.sin(2 * np.pi * f * tt) + 0.35 * np.sin(2 * np.pi * 2 * f * tt + 1.0) + 0.12 * np.sin(2 * np.pi * 3 * f * tt)) * (1.0 / (1 + (m - 45) / 24))
        out[i0c:i1c] += pad * env * 0.05
    # sparse bell notes from the A minor pentatonic, with a long echo
    scale = [69, 72, 74, 76, 79, 81, 84]
    bells = np.zeros(n)
    at = 1.0
    while at < sec + 1.0:
        m = int(r.choice(scale))
        f = note(m)
        ln = int(3.0 * SR)
        i = int(at * SR)
        tt = np.arange(ln) / SR
        g = (np.sin(2 * np.pi * f * tt) + 0.4 * np.sin(2 * np.pi * 2.76 * f * tt) * np.exp(-tt * 3) + 0.2 * np.sin(2 * np.pi * 5.4 * f * tt) * np.exp(-tt * 6)) * np.exp(-tt * 1.3)
        g *= np.minimum(1, tt / 0.005)
        j = min(n, i + ln)
        bells[i:j] += g[: j - i] * r.uniform(0.5, 1.0)
        at += r.uniform(1.6, 4.4)
    d1, d2 = int(0.42 * SR), int(0.84 * SR)
    echo = bells.copy()
    echo[d1:] += 0.45 * bells[:-d1]
    echo[d2:] += 0.22 * bells[:-d2]
    out += echo * 0.06
    out = lp(out, 5200, 2)
    out = loopify(out, 4.0)
    return norm(out, 0.6)

if __name__ == "__main__":
    write("wind_loop", wind(12.0, False))
    write("wind_storm_loop", wind(12.0, True))
    for i in range(4):
        write("step_snow_%d" % i, step_snow(100 + i))
    for i in range(2):
        write("step_wood_%d" % i, step_wood(200 + i))
    for i in range(3):
        write("chop_%d" % i, chop(300 + i))
    write("tree_fall", tree_fall())
    write("fire_loop", fire(8.0))
    write("howl_0", howl(4.6, 330, 520, 1))
    write("howl_1", howl(3.8, 380, 600, 2))
    write("bear_roar", bear_roar(3.0))
    write("bear_huff", bear_huff())
    write("engine_loop", engine(2.0))
    write("breath_cold", breath(4.0))
    write("ui_click", ui_click())
    write("coin", coin())
    write("music_calm", music(64.0))
    total = sum(os.path.getsize(os.path.join(OUT, f)) for f in os.listdir(OUT))
    print("wrote", len(os.listdir(OUT)), "files,", round(total / 1e6, 2), "MB")
