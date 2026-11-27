"""The river and the waterfall, synthesised like the other sounds (tools/make_sounds.py), written as seamless loops to assets/audio/.
Run:  python tools/make_water_sounds.py   (needs numpy and scipy)"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
import make_sounds as ms

ms.RNG = np.random.default_rng(20261126)
SR = ms.SR

def river(sec=10.0):
    """a shallow river over stones: a soft rush, with bubbling and little gurgles that come and go"""
    n = int((sec + 1.5) * SR)
    x = ms.bp(ms.noise(n), 250, 2600, 2) * (0.35 + 0.12 * ms.slow_noise(n, 0.7))
    x += 0.25 * ms.lp(ms.noise(n), 220, 2) * (0.5 + 0.3 * ms.slow_noise(n, 0.4))
    gur = np.zeros(n)
    for _ in range(int(sec * 22)):
        at = int(ms.RNG.uniform(0, n - 3000))
        ln = int(ms.RNG.uniform(0.02, 0.07) * SR)
        t = np.arange(ln) / SR
        f0 = ms.RNG.uniform(350, 1100)
        f = f0 * (1.0 + ms.RNG.uniform(0.3, 1.2) * t / t[-1])          # bubbles rise in pitch as they close
        env = np.sin(np.pi * np.arange(ln) / ln) ** 2
        gur[at:at + ln] += np.sin(2 * np.pi * np.cumsum(f) / SR) * env * ms.RNG.exponential(0.25)
    x = x + gur * 0.22
    x = ms.reverb(x, 0.5, 0.2)
    return ms.norm(ms.loopify(x, 1.5), 0.6)

def waterfall(sec=10.0):
    """a waterfall: a deep steady roar with a bright hiss of spray on top"""
    n = int((sec + 1.5) * SR)
    x = ms.lp(ms.noise(n), 420, 2) * (0.7 + 0.08 * ms.slow_noise(n, 0.5))
    x += 0.35 * ms.bp(ms.noise(n), 600, 5000, 2) * (0.6 + 0.15 * ms.slow_noise(n, 1.1))
    x += 0.12 * ms.hp(ms.noise(n), 5000, 2)
    x = ms.reverb(x, 0.9, 0.25)
    return ms.norm(ms.loopify(x, 1.5), 0.7)

if __name__ == "__main__":
    ms.write("river_loop", river(10.0))
    ms.write("waterfall_loop", waterfall(10.0))
    print("wrote river_loop.wav and waterfall_loop.wav")
