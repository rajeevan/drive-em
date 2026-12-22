"""Horn sounds for the special vehicles (made here, CC0): fire truck and
ambulance two-tone sirens, truck air horn, tractor horn, ice cream van chime.
Run: python3 tools/special_sounds.py"""
import numpy as np, wave, os
SR = 32000
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sounds", "synth")

def save(name, y):
    y = y / (np.abs(y).max() + 1e-9) * 0.85
    w = wave.open(os.path.join(OUT, name + ".wav"), "wb")
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((y * 32767).astype(np.int16).tobytes()); w.close()

def lowpass(y, fc):
    a = np.exp(-2 * np.pi * fc / SR); out = np.empty_like(y); s = 0.0
    for i, v in enumerate(y):
        s = (1 - a) * v + a * s; out[i] = s
    return out

def env(n, att=0.01, rel=0.08):
    t = np.arange(n) / SR; e = np.ones(n)
    e = np.minimum(e, t / att); e = np.minimum(e, (n / SR - t) / rel)
    return np.clip(e, 0, 1)

def horn_tone(freq, dur, bright=1.0):
    """brassy horn: phase-continuous pulse-ish wave with harmonics"""
    n = int(dur * SR)
    f = np.broadcast_to(freq, (n,)) if np.ndim(freq) == 0 else freq
    ph = np.cumsum(2 * np.pi * f / SR)
    y = sum(np.sin(k * ph) / k ** (1.2 / bright) for k in range(1, 14))
    return y

def two_tone(hi, lo, step, total, vib=0.0):
    n = int(total * SR); t = np.arange(n) / SR
    f = np.where((t // step) % 2 == 0, hi, lo).astype(float)
    # smooth the tone change a little (real sirens glide a few ms)
    k = int(0.012 * SR); f = np.convolve(f, np.ones(k) / k, mode="same")
    f *= 1 + vib * np.sin(2 * np.pi * 6 * t)
    y = horn_tone(f, total)
    y = lowpass(y, 3500)
    return y * env(n, 0.03, 0.15)

# fire truck: slow hi-lo (440 / 330 Hz), a little throaty
save("siren_fire", two_tone(440, 330, 0.65, 2.6))
# ambulance: faster hi-lo, a bit higher
save("siren_amb", two_tone(660, 495, 0.45, 2.2))
# truck air horn: two low notes together, rough
n = int(1.0 * SR); t = np.arange(n) / SR
y = horn_tone(185, 1.0) + horn_tone(233, 1.0) * 0.8 + horn_tone(277, 1.0) * 0.6
y += np.random.default_rng(1).normal(0, 0.4, n)
save("air_horn", lowpass(y, 2200) * env(n, 0.05, 0.12))
# tractor: short old-fashioned double "meep meep"
parts = []
for f in (400, 400):
    m = int(0.22 * SR)
    parts.append(lowpass(horn_tone(f * (1 + 0.01 * np.sin(np.arange(m) / SR * 2 * np.pi * 30)), 0.22, 0.6), 1800) * env(m, 0.01, 0.05))
    parts.append(np.zeros(int(0.08 * SR)))
save("tractor_horn", np.concatenate(parts))
# ice cream van: a little music-box tune of our own
notes = [72, 76, 79, 84, 79, 76, 77, 74, 71, 67, 72]
lens = [.2, .2, .2, .4, .2, .2, .2, .2, .2, .2, .6]
y = np.zeros(int((sum(lens) + 1.2) * SR)); pos = 0
for nn, L in zip(notes, lens):
    f = 440 * 2 ** ((nn - 69) / 12); m = int(1.2 * SR); t = np.arange(m) / SR
    tone = (np.sin(2 * np.pi * f * t) + 0.35 * np.sin(2 * np.pi * f * 2.0 * t) * np.exp(-t * 6) + 0.2 * np.sin(2 * np.pi * f * 3.01 * t) * np.exp(-t * 9))
    tone *= np.exp(-t * 3.2) * np.minimum(1, t / 0.004)
    y[pos:pos + m] += tone; pos += int(L * SR)
save("icecream_chime", y)
print("ok")
