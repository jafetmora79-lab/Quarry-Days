"""Sounds for the buried shelter, synthesised: hollow footsteps on the buried hatch (the clue you walk over), the hatch creaking open, the generator's sputter and its steady hum.
Writes mono 16-bit WAVs to assets/audio/.   Run:  python tools/make_bunker_sounds.py"""
import os, wave
import numpy as np
from scipy import signal

SR = 22050
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")
RNG = np.random.default_rng(77)

def lp(x, fc, order=2):
    b, a = signal.butter(order, min(fc, SR * 0.49) / (SR * 0.5), "low")
    return signal.lfilter(b, a, x)

def bp(x, lo, hi, order=2):
    b, a = signal.butter(order, [lo / (SR * 0.5), min(hi, SR * 0.49) / (SR * 0.5)], "band")
    return signal.lfilter(b, a, x)

def norm(x, peak=0.8):
    return x / (np.max(np.abs(x)) + 1e-9) * peak

def write(name, x):
    data = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())

def step_metal(seed, base):
    """A boot on a hollow steel plate over an empty room: a dull thud, then a low ring that dies away."""
    r = np.random.default_rng(seed)
    n = int(0.9 * SR)
    t = np.arange(n) / SR
    thud = lp(r.standard_normal(n), 700) * np.exp(-t / 0.025)
    ring = np.zeros(n)
    for f, a, tau in [(base, 1.0, 0.30), (base * 1.52, 0.55, 0.22), (base * 2.31, 0.35, 0.16), (base * 3.4, 0.2, 0.10)]:
        ring += a * np.sin(2 * np.pi * f * t + r.uniform(0, 6)) * np.exp(-t / tau)
    x = 0.8 * thud + 0.6 * ring
    x[: int(0.004 * SR)] *= np.linspace(0, 1, int(0.004 * SR))
    return norm(x, 0.8)

def hatch_open():
    n = int(2.6 * SR)
    t = np.arange(n) / SR
    creak = bp(RNG.standard_normal(n), 300, 1400) * (0.5 + 0.5 * np.sin(2 * np.pi * 9 * t + 2 * np.sin(2 * np.pi * 1.3 * t)))
    creak *= np.clip(t / 0.2, 0, 1) * np.clip((1.8 - t) / 0.6, 0, 1)
    clang = np.zeros(n)
    t2 = np.clip(t - 1.8, 0, None)
    for f, a, tau in [(160, 1.0, 0.5), (243, 0.6, 0.4), (370, 0.4, 0.25)]:
        clang += a * np.sin(2 * np.pi * f * t2) * np.exp(-t2 / tau) * (t >= 1.8)
    return norm(0.7 * creak + 0.9 * clang, 0.8)

def generator_loop(sec=2.0):
    n = int(sec * SR)
    t = np.arange(3 * n) / SR
    f = 24.0
    x = np.zeros(3 * n)
    r = np.random.default_rng(9)
    for k in range(1, 20):
        x += (1.0 / k) * np.sin(2 * np.pi * k * f * t + r.uniform(0, 6.28)) * (1.0 + 0.4 * np.sin(2 * np.pi * 2 * t))
    x += 0.15 * lp(r.standard_normal(3 * n), 400)
    x = lp(x, 700)
    return norm(x[2 * n:], 0.7)

def generator_start():
    sec = 3.2
    n = int(sec * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    # a few coughing turns of the engine, faster each time, then it catches
    for i, (t0, dur) in enumerate([(0.1, 0.5), (0.8, 0.4), (1.4, 0.3), (1.9, 0.25)]):
        m = (t >= t0) & (t < t0 + dur)
        tt = t[m] - t0
        out[m] += np.sin(2 * np.pi * (30 + 25 * tt / dur) * tt) * np.exp(-tt * 4) * 0.8
    catch = (t >= 2.3)
    out[catch] += 0.5 * np.sin(2 * np.pi * 24 * t[catch]) * np.clip((t[catch] - 2.3) / 0.4, 0, 1)
    out = lp(out + 0.1 * lp(RNG.standard_normal(n), 500) * (t > 0.1), 800)
    return norm(out, 0.75)

write("step_metal_0", step_metal(1, 170))
write("step_metal_1", step_metal(2, 190))
write("hatch_open", hatch_open())
write("generator_loop", generator_loop())
write("generator_start", generator_start())
print("ok")
