#!/usr/bin/env python3
"""Makes the Ghost Town sounds: the ghost "boo" pop, the Bat-mobile's spooky horn and the
music-box waltz that plays in the background. Everything is synthesised (no samples).

    python3 tools/ghost_sounds.py        # run from the godot/ folder; needs numpy and ffmpeg
"""
import subprocess
import wave
import numpy as np

SR = 44100
OUT = "assets/sounds/"


def save_wav(path, x):
    x = np.clip(x, -1, 1)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())


def env(n, a, r):
    t = np.arange(n) / SR
    e = np.minimum(t / a, 1.0) * np.exp(-t / r)
    return e


def ghost_pop():
    n = int(SR * 0.7)
    t = np.arange(n) / SR
    f = 520 * np.exp(-t * 2.2) + 150        # gliding down: "booo"
    ph = 2 * np.pi * np.cumsum(f * (1 + 0.025 * np.sin(2 * np.pi * 7 * t))) / SR
    x = (np.sin(ph) + 0.5 * np.sin(2 * ph) + 0.25 * np.sin(3 * ph)) * env(n, 0.02, 0.22)
    rng = np.random.default_rng(3)
    noise = np.convolve(rng.standard_normal(n), np.ones(24) / 24, mode="same")
    x += noise * 1.6 * env(n, 0.01, 0.07)
    for i, fr in enumerate([1568, 2093, 2637]):   # little sparkle
        s0 = int(SR * (0.03 + i * 0.07))
        m = n - s0
        x[s0:] += 0.22 * np.sin(2 * np.pi * fr * np.arange(m) / SR) * env(m, 0.003, 0.08)
    return 0.55 * x / np.max(np.abs(x))


def spooky_horn():
    n = int(SR * 0.95)
    t = np.arange(n) / SR
    f = np.where(t < 0.4, 233.0, 277.0)      # two eerie notes
    f = f * (1 + 0.012 * np.sin(2 * np.pi * 6 * t))
    ph = 2 * np.pi * np.cumsum(f) / SR
    x = np.sin(ph) + 0.6 * np.sin(2 * ph) + 0.35 * np.sin(3 * ph) + 0.2 * np.sin(5 * ph)
    x += 0.5 * np.sin(1.004 * ph)            # detuned twin = wobbly "ghostly" sound
    gate = np.minimum(t / 0.03, 1) * np.minimum((n / SR - t) / 0.25, 1)
    x *= gate * (0.85 + 0.15 * np.sin(2 * np.pi * 9 * t))
    return 0.6 * x / np.max(np.abs(x))


def bell(freq, dur, vel=1.0):
    n = int(SR * dur)
    t = np.arange(n) / SR
    x = np.sin(2 * np.pi * freq * t) * np.exp(-t * 3.2)
    x += 0.4 * np.sin(2 * np.pi * freq * 2.0 * t) * np.exp(-t * 5.5)
    x += 0.15 * np.sin(2 * np.pi * freq * 3.01 * t) * np.exp(-t * 9.0)
    x *= np.minimum(t / 0.004, 1.0)
    return x * vel


def music():
    bpm = 108
    beat = 60.0 / bpm
    bars = 16
    n = int(SR * beat * 3 * bars)
    x = np.zeros(n)
    A, B, C, D, E, F, G = 0, 2, 3, 5, 7, 8, 10   # semitones above A, A natural minor

    def hz(semi, octave=4):
        return 220.0 * 2 ** (octave - 3) * 2 ** (semi / 12.0)

    # melody: (bar, beat, semitone, octave, beats long). A friendly, wobbly little tune.
    tune = [
        [(A, 4), (C, 5), (E, 5)], [(D, 5), (C, 5), (B, 4)], [(C, 5), (B, 4), (A, 4)], [(B, 4), (A, 4), (E, 4)],
        [(A, 4), (C, 5), (E, 5)], [(F, 5), (E, 5), (D, 5)], [(E, 5), (D, 5), (C, 5)], [(B, 4), (None, 0), (None, 0)],
        [(E, 5), (E, 5), (D, 5)], [(C, 5), (D, 5), (E, 5)], [(A, 5), (G + 12, 5), (E, 5)], [(D, 5), (None, 0), (None, 0)],
        [(C, 5), (B, 4), (A, 4)], [(D, 5), (C, 5), (B, 4)], [(C, 5), (B, 4), (G, 4)], [(A, 4), (None, 0), (None, 0)],
    ]
    bass = [A, A, F, E, A, D, F, E, A, A, F, D, F, E, F, A]
    for b in range(bars):
        bt = b * 3 * beat
        for k, (semi, octv) in enumerate(tune[b]):
            if semi is None:
                continue
            s = int((bt + k * beat) * SR)
            w = bell(hz(semi, octv), 1.6, 0.5)
            x[s:s + len(w)] += w[:n - s]
        s = int(bt * SR)
        w = bell(hz(bass[b], 2), 2.2, 0.55)      # low note on beat one
        x[s:s + len(w)] += w[:n - s]
        for k in (1, 2):                          # soft "um-pah-pah" chords
            for semi in (bass[b] + 7, bass[b] + 12):
                s = int((bt + k * beat) * SR)
                w = bell(hz(semi, 3), 0.7, 0.12)
                x[s:s + len(w)] += w[:max(0, min(len(w), n - s))] if s < n else 0
    # a low, slowly breathing drone
    t = np.arange(n) / SR
    x += 0.07 * np.sin(2 * np.pi * 110 * t) * (0.6 + 0.4 * np.sin(2 * np.pi * t / (beat * 6)))
    x += 0.04 * np.sin(2 * np.pi * 164.8 * t) * (0.6 + 0.4 * np.sin(2 * np.pi * t / (beat * 9)))
    # tiny echo
    d = int(SR * beat * 0.75)
    x[d:] += 0.28 * x[:-d]
    # end quietly so the loop does not click
    fade = int(SR * 0.05)
    x[-fade:] *= np.linspace(1, 0, fade)
    x /= np.max(np.abs(x))
    return 0.8 * x


if __name__ == "__main__":
    save_wav(OUT + "synth/ghost_pop.wav", ghost_pop())
    save_wav(OUT + "synth/spooky_horn.wav", spooky_horn())
    save_wav("/tmp/ghost_music.wav", music())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", "/tmp/ghost_music.wav", "-c:a", "libvorbis", "-q:a", "3",
                    OUT + "music/ghost.ogg"], check=True)
    print("ok")
