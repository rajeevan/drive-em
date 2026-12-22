"""Builds assets/sounds/engines/<set>/<rpm>.wav from Stunt Rally 3's engine
recordings (data/sounds/engines, by CryHam, CC BY 4.0, recorded in engine-sim).
Each file is cut to a short loop (end cross-faded into the start), resampled to
32 kHz mono and levelled. Usage: python3 tools/engine_sets.py <stuntrally3>/data/sounds/engines
"""
import sys, os, wave, numpy as np
SRC = sys.argv[1]
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sounds", "engines")
SR = 32000
# set id: (file prefix, [(rpm, file number)], gain)
SETS = {
    "boxer4":   ("su-mid", [(i * 1000, i) for i in range(1, 8)], 1.0),
    "family4":  ("tsu",    [(i * 1000, i) for i in range(1, 7)], 1.0),
    "inline6":  ("b-i6r",  [(i * 1000, i) for i in range(1, 8)], 1.0),
    "v8":       ("v8f",    [(i * 1000, i) for i in range(1, 8)], 1.0),
    "hotrod":   ("exh",    [(i * 1000, i) for i in range(1, 8)], 1.0),
    "supercar": ("v12d",   [(i * 1000, i) for i in range(1, 9)], 1.0),
    "van":      ("gv8",    [(i * 1000, i) for i in range(1, 6)], 1.0),
    "diesel":   ("ds8",    [(630, 1), (1000, 2), (1500, 3), (2000, 4), (2350, 5)], 1.0),
}
LOOP_S = 2.6
FADE_S = 0.12

def load(path):
    w = wave.open(path)
    n, ch, sw, fr = w.getnframes(), w.getnchannels(), w.getsampwidth(), w.getframerate()
    d = np.frombuffer(w.readframes(n), dtype={2: np.int16, 4: np.int32}[sw]).astype(np.float64)
    d = d.reshape(-1, ch).mean(1) / (32768.0 if sw == 2 else 2.0 ** 31)
    x = np.arange(0, len(d) - 1, fr / SR)
    return np.interp(x, np.arange(len(d)), d)

def make_loop(d):
    # skip the first 0.2 s, take LOOP_S + fade, fold the tail over the head
    a = int(0.2 * SR)
    L, F = int(LOOP_S * SR), int(FADE_S * SR)
    seg = d[a:a + L + F]
    if len(seg) < L + F:
        seg = d[: L + F]
        L = len(seg) - F
    out = seg[:L].copy()
    t = np.linspace(0.0, 1.0, F)
    out[:F] = seg[:F] * np.sin(t * np.pi / 2) + seg[L:L + F] * np.cos(t * np.pi / 2)
    out -= out.mean()
    return out

for sid, (prefix, files, gain) in SETS.items():
    os.makedirs(os.path.join(OUT, sid), exist_ok=True)
    for rpm, num in files:
        d = make_loop(load(os.path.join(SRC, f"{prefix}-{num}.wav")))
        d *= 0.2 * gain / (np.sqrt(np.mean(d ** 2)) + 1e-9)
        d = np.clip(d, -1, 1)
        w = wave.open(os.path.join(OUT, sid, f"{rpm}.wav"), "wb")
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((d * 32767).astype(np.int16).tobytes()); w.close()
    print(sid, len(files))
