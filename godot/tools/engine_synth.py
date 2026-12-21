#!/usr/bin/env python3
"""Makes the petrol-engine loops for the game (run from godot/: python3 tools/engine_synth.py).

A small 4-cylinder, 4-stroke petrol engine, built the way the sound is made in
a real car: each cylinder firing sends a pressure pulse down the exhaust, the
pipe rings at its own resonances and the silencer takes the edge off; the
intake hisses a little in time with the firings. Cylinders are never exactly
equal, which gives the familiar uneven "burble" at low revs.

Every loop is a whole number of engine cycles and all filtering is done on the
loop as a circle (FFT), so the loops repeat without a click. The game blends
neighbouring loops and only nudges their pitch a little, so nothing sounds like
a chipmunk. The tone of the loops is matched to Kenney's real idle recording
(CC0), which the game uses for idling.
"""
import numpy as np
import wave
import os

SR = 32000
OUT = "assets/sounds/engine"
RPMS = [900, 1500, 2200, 3000, 3900, 4900, 6000]
rng = np.random.default_rng(7)


def write(path, x):
    x = np.clip(x, -1, 1)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())


def resonances(freqs, f0, q, count, falloff):
    """Sum of damped resonance peaks at f0, 2 f0, 3 f0 ... (an open pipe)."""
    h = np.zeros_like(freqs)
    for n in range(1, count + 1):
        fn = f0 * n
        bw = fn / q
        h += (falloff ** (n - 1)) / (1.0 + ((freqs - fn) / (bw * 0.5)) ** 2)
    return h


def engine_loop(rpm, load=1.0, seconds=2.0):
    cycle = 120.0 / rpm                      # two turns of the crank
    cycles = max(4, int(round(seconds / cycle)))
    n = int(round(cycles * cycle * SR))
    t = np.arange(n) / SR
    fire_gap = cycle / 4.0
    # each cylinder: slightly different strength and timing (fixed), plus a
    # little change from cycle to cycle (random)
    cyl_amp = np.array([1.0, 0.86, 0.95, 0.8])
    cyl_shift = np.array([0.0, 0.035, -0.02, 0.05]) * fire_gap
    width = np.clip(fire_gap * 0.025, 0.00035, 0.0011)
    x = np.zeros(n)
    for c in range(cycles):
        for k in range(4):
            at = (c * 4 + k) * fire_gap + cyl_shift[k] + rng.normal(0, 0.004) * fire_gap
            a = cyl_amp[k] * (1.0 + rng.normal(0, 0.07)) * (0.45 + 0.55 * load)
            # pulse: a quick rise and a slower fall, plus a little combustion noise
            d = (t - at) % (n / SR)              # wraps round: the loop is a circle
            m = d < max(width * 5, 0.012)
            dd = d[m]
            pulse = (dd / width) * np.exp(1.0 - dd / width)
            rasp = np.exp(-dd / 0.004) * rng.normal(0, 1, dd.size) * 0.22
            x[m] += a * (pulse * (1.0 + 0.5 * rng.normal(0, 1, dd.size)) + rasp)
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1 / SR)
    # exhaust pipe ~2.3 m: open pipe modes, plus a big silencer box resonance
    pipe = resonances(f, 343.0 / (2 * 2.3), 7.0, 40, 0.93)
    box = 1.0 / (1.0 + ((f - 160.0) / 90.0) ** 2)
    cutoff = 1100.0 + 500.0 * load + rpm * 0.12
    silencer = 1.0 / np.sqrt(1.0 + (f / cutoff) ** 2.5)
    hp = 1.0 / np.sqrt(1.0 + (18.0 / np.maximum(f, 1.0)) ** 4)
    H = (0.6 + pipe * 0.7 + box * 0.5) * silencer * hp
    ex = np.fft.irfft(X * H, n)
    # intake: breathy noise that pulses with the firings
    noise = np.fft.rfft(rng.normal(0, 1, n))
    band = np.exp(-0.5 * ((np.log(np.maximum(f, 1.0)) - np.log(900.0 + rpm * 0.15)) / 0.55) ** 2)
    intake = np.fft.irfft(noise * band, n)
    puls = (0.5 + 0.5 * np.cos(2 * np.pi * t / fire_gap)) ** 3
    intake *= puls * (0.08 + 0.16 * load) * (rpm / 6000.0) ** 0.7
    # a faint ticking valve train on top
    tick = np.fft.irfft(np.fft.rfft(rng.normal(0, 1, n)) * (f > 3500) * (f < 7000), n)
    tick *= (0.5 + 0.5 * np.cos(2 * np.pi * t / (fire_gap * 0.5))) ** 8 * 0.015
    y = ex / (np.abs(ex).max() + 1e-9) + intake + tick
    # same loudness for every loop (by RMS), so the blend between them is even
    y = y / (np.sqrt((y ** 2).mean()) + 1e-9) * 0.2
    return np.tanh(y * 1.3) / 1.3, cycles, cycle   # soft edges on the loudest pops


def centroid(x):
    s = np.abs(np.fft.rfft(x))
    fr = np.fft.rfftfreq(len(x), 1 / SR)
    return float((s * fr).sum() / s.sum())


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for r in RPMS:
        y, cycles, cycle = engine_loop(r)
        write(f"{OUT}/engine_{r}.wav", y)
        print(f"engine_{r}.wav  {cycles} cycles  {len(y) / SR:.2f} s  centroid {centroid(y):.0f} Hz")
