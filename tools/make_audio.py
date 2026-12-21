#!/usr/bin/env python3
"""Synthesises every sound in assets/audio/ from code (no samples, no downloads).

    python3 tools/make_audio.py          # needs numpy, and ffmpeg for .ogg

Re-run it after changing a sound; the game only loads the .ogg files it writes.
Everything is seeded, so the output is the same every run.
"""
import os
import subprocess
import tempfile
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")
rng = np.random.default_rng(7)


# --- building blocks ------------------------------------------------------------

def t_axis(seconds):
    return np.arange(int(seconds * SR)) / SR


def env_ad(n, attack, decay):
    """Fast attack, exponential decay (decay = seconds to fall to ~1/e)."""
    t = np.arange(n) / SR
    a = np.clip(t / max(attack, 1e-4), 0, 1)
    return a * np.exp(-t / decay)


def fft_filter(x, lo=0.0, hi=None):
    """Brick-wall band-pass in the frequency domain, soft edges."""
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = np.ones_like(f)
    if lo > 0:
        g *= 1 / (1 + (lo / np.maximum(f, 1)) ** 4)
    if hi:
        g *= 1 / (1 + (f / hi) ** 4)
    return np.fft.irfft(spec * g, len(x))


def pluck(freq, seconds, bright=0.5, damp=0.996):
    """Karplus-Strong plucked string, processed one period at a time."""
    n = int(seconds * SR)
    p = max(2, int(round(SR / freq)))
    buf = rng.uniform(-1, 1, p)
    buf = fft_filter(np.tile(buf, 4), hi=2000 + 6000 * bright)[:p]
    out = np.empty(n + p + 1)
    out[:p] = buf
    out[p] = buf[0]
    i = p + 1
    while i < n + p + 1:
        j = min(i + p - 1, n + p + 1)
        seg = out[i - p:j - p]
        seg1 = out[i - p - 1:j - p - 1]
        out[i:j] = damp * 0.5 * (seg + seg1)
        i = j
    y = out[p:p + n]
    return y / (np.max(np.abs(y)) + 1e-9) * env_ad(n, 0.002, seconds * 0.6)


def tone(freq, seconds, partials=((1, 1.0),), attack=0.01, decay=0.5, vibrato=0.0):
    t = t_axis(seconds)
    ph = 2 * np.pi * freq * t
    if vibrato:
        ph += vibrato * np.sin(2 * np.pi * 5.0 * t)
    y = sum(a * np.sin(ph * k) for k, a in partials)
    return y * env_ad(len(t), attack, decay)


def metal_hit(base, seconds=0.9, decay=0.25, noise=0.5):
    """Hammer on anvil: inharmonic partials plus a click of noise."""
    t = t_axis(seconds)
    ratios = [1.0, 2.76, 5.40, 8.93, 13.34]
    y = np.zeros_like(t)
    for k, r in enumerate(ratios):
        y += np.sin(2 * np.pi * base * r * t + rng.uniform(0, 6)) * np.exp(-t / (decay / (1 + k * 0.6))) / (1 + k * 0.5)
    click = fft_filter(rng.standard_normal(len(t)), lo=2500) * np.exp(-t / 0.008)
    return y * 0.6 + click * noise * 0.4


def thud(freq=90, seconds=0.35, decay=0.08):
    t = t_axis(seconds)
    f = freq * (1 + 1.5 * np.exp(-t / 0.02))
    ph = 2 * np.pi * np.cumsum(f) / SR
    return np.sin(ph) * np.exp(-t / decay)


def noise_burst(seconds, lo, hi, decay):
    t = t_axis(seconds)
    return fft_filter(rng.standard_normal(len(t)), lo=lo, hi=hi) * np.exp(-t / decay)


def place(dst, src, at, gain=1.0):
    i = int(at * SR)
    end = min(len(dst), i + len(src))
    if end > i:
        dst[i:end] += src[:end - i] * gain


def room(x, amount=0.25, delays=(0.031, 0.047, 0.071, 0.113), fb=0.35):
    """Cheap reverb: a few feedback echoes, low-passed."""
    y = x.copy()
    for d in delays:
        n = int(d * SR)
        echo = np.zeros_like(x)
        g = amount
        k = 1
        while g > 0.01 and n * k < len(x):
            echo[n * k:] += x[:len(x) - n * k] * g
            g *= fb
            k += 1
        y += fft_filter(echo, hi=3500) / len(delays)
    return y


def normalise(x, peak=0.9):
    return x / (np.max(np.abs(x)) + 1e-9) * peak


def fade(x, inn=0.003, out=0.02):
    n_in, n_out = int(inn * SR), int(out * SR)
    x = x.copy()
    if n_in:
        x[:n_in] *= np.linspace(0, 1, n_in)
    if n_out:
        x[-n_out:] *= np.linspace(1, 0, n_out)
    return x


def write(name, x, quality=4):
    os.makedirs(OUT, exist_ok=True)
    pcm = (np.clip(x, -1, 1) * 32767).astype(np.int16)
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
        path = tmp.name
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    dst = os.path.join(OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", path, "-c:a", "libvorbis", "-q:a", str(quality), dst], check=True)
    os.remove(path)
    print(f"{dst}  {len(x) / SR:.2f}s")


def midi(n):
    return 440.0 * 2 ** ((n - 69) / 12)


# --- music ------------------------------------------------------------------------

def music():
    """A gentle folk loop in D dorian: lute-ish plucks over a drone, soft frame drum.

    8 bars of 4/4 at 76 bpm, played twice with a small variation (~50 s), and the
    reverb tail is wrapped round to the start so it loops without a seam."""
    bpm = 76
    beat = 60 / bpm
    bars = 16
    length = bars * 4 * beat
    tail = 3.0
    mix = np.zeros(int((length + tail) * SR))

    # chords per bar (root midi, then the triad tones used by the arpeggio)
    prog = [(50, [62, 65, 69]),  # Dm
            (48, [60, 64, 67]),  # C
            (46, [58, 62, 65]),  # Bb
            (48, [60, 64, 67]),  # C
            (50, [62, 65, 69]),  # Dm
            (53, [65, 69, 72]),  # F
            (48, [60, 64, 67]),  # C
            (45, [57, 61, 64])]  # A (dorian turn-around)

    # drone: low D and A, slowly breathing
    t = t_axis(length + tail)
    drone = (np.sin(2 * np.pi * midi(38) * t) * 0.6 + np.sin(2 * np.pi * midi(45) * t) * 0.35
             + np.sin(2 * np.pi * midi(50) * t) * 0.15)
    drone *= 0.55 + 0.45 * np.sin(2 * np.pi * t / (length / 4) - np.pi / 2) ** 2
    mix += fft_filter(drone, hi=500) * 0.10

    # bass plucks on beat 1 and 3
    for b in range(bars):
        root, triad = prog[b % 8]
        place(mix, pluck(midi(root), 2.4, bright=0.2, damp=0.997), b * 4 * beat, 0.32)
        place(mix, pluck(midi(root + 7), 1.6, bright=0.2, damp=0.996), (b * 4 + 2) * beat, 0.2)

    # arpeggio in eighths; second half climbs an octave on the last notes of each bar
    pattern = [0, 1, 2, 1, 0, 2, 1, 2]
    for b in range(bars):
        root, triad = prog[b % 8]
        for k, idx in enumerate(pattern):
            note = triad[idx]
            if b >= 8 and k >= 6:
                note += 12
            at = (b * 4 + k * 0.5) * beat + rng.normal(0, 0.006)
            gain = 0.22 if k % 2 == 0 else 0.15
            place(mix, pluck(midi(note), 1.3, bright=0.55, damp=0.995), max(0, at), gain)

    # a simple flute-like melody over the second half
    melody = [(69, 0, 2), (67, 2, 1), (65, 3, 1), (64, 4, 3), (62, 7, 1),
              (65, 8, 2), (64, 10, 1), (62, 11, 1), (60, 12, 3), (64, 15, 1),
              (65, 16, 2), (69, 18, 2), (72, 20, 3), (69, 23, 1),
              (67, 24, 2), (65, 26, 1), (64, 27, 1), (62, 28, 4)]
    for note, start, dur in melody:
        n = tone(midi(note), dur * beat + 0.4, partials=((1, 1.0), (2, 0.25), (3, 0.08)),
                 attack=0.08, decay=dur * beat * 0.9, vibrato=0.6)
        n = fade(n, 0.0, 0.25)
        place(mix, n, (32 + start) * beat, 0.09)

    # soft frame drum: low thump on 1, light taps on the offbeats
    for b in range(bars):
        for k in range(8):
            at = (b * 4 + k * 0.5) * beat
            if k == 0:
                place(mix, thud(70, 0.5, 0.12), at, 0.28)
            elif k == 4:
                place(mix, thud(80, 0.4, 0.09), at, 0.16)
            elif k in (3, 7):
                place(mix, noise_burst(0.12, 1200, 5000, 0.025), at, 0.05)

    mix = room(mix, 0.35)
    # wrap the tail onto the start, so the end flows into the beginning
    n = int(length * SR)
    looped = mix[:n].copy()
    looped[:len(mix) - n] += mix[n:]
    write("music_loop", normalise(looped, 0.8), quality=3)


# --- sound effects -----------------------------------------------------------------

def sfx_build():
    """Hammer on metal, three strikes, the last one ringing."""
    x = np.zeros(int(1.4 * SR))
    place(x, metal_hit(410, 0.8, 0.12), 0.00, 0.9)
    place(x, metal_hit(395, 0.8, 0.10), 0.17, 0.75)
    place(x, metal_hit(430, 1.0, 0.30), 0.38, 1.0)
    place(x, noise_burst(0.3, 150, 900, 0.06), 0.0, 0.25)  # wooden scaffold knock
    write("build", fade(normalise(room(x, 0.2), 0.85), out=0.1))


def sfx_select():
    """Soft wooden tick for clicking a tile."""
    x = thud(320, 0.12, 0.018) * 0.6 + noise_burst(0.12, 900, 4000, 0.008) * 0.4
    write("select", fade(normalise(x, 0.5)))


def sfx_click():
    """A UI button: a slightly brighter tick than tile select."""
    x = tone(1250, 0.09, ((1, 1), (2.4, 0.3)), 0.001, 0.015) + noise_burst(0.09, 2000, 7000, 0.006) * 0.3
    write("click", fade(normalise(x, 0.45)))


def sfx_collect():
    """Dawn harvest: two soft, high coin-like chimes."""
    x = np.zeros(int(1.2 * SR))
    for i, n in enumerate([84, 88]):
        place(x, tone(midi(n), 1.0, ((1, 1), (2.76, 0.25), (5.4, 0.08)), 0.002, 0.25), i * 0.09, 1.0)
    write("collect", fade(normalise(room(x, 0.25), 0.45), out=0.2))


def sfx_buy_tile():
    """Claiming land: an earthy thump plus a coin."""
    x = np.zeros(int(0.9 * SR))
    place(x, thud(110, 0.5, 0.09), 0, 0.9)
    place(x, noise_burst(0.3, 200, 1500, 0.05), 0, 0.3)
    place(x, tone(midi(86), 0.6, ((1, 1), (2.76, 0.3)), 0.002, 0.12), 0.06, 0.35)
    write("buy_tile", fade(normalise(x, 0.7), out=0.1))


def sfx_built():
    """Construction finished: a bright little rising chime."""
    x = np.zeros(int(1.4 * SR))
    for i, n in enumerate([74, 78, 81]):
        place(x, pluck(midi(n), 1.0, bright=0.7), i * 0.08, 0.6)
    place(x, metal_hit(880, 1.0, 0.35, noise=0.1), 0.24, 0.25)
    write("built", fade(normalise(room(x, 0.3), 0.6), out=0.2))


def sfx_upgrade():
    """Town hall upgrade: a short horn fanfare."""
    x = np.zeros(int(2.2 * SR))
    notes = [(62, 0.0, 0.22), (66, 0.22, 0.22), (69, 0.44, 0.9)]
    for n, at, d in notes:
        h = tone(midi(n), d + 0.5, ((1, 1), (2, 0.6), (3, 0.4), (4, 0.2), (5, 0.1)), 0.04, d * 1.2, vibrato=0.3)
        place(x, fade(h, 0, 0.2), at, 0.5)
    place(x, metal_hit(300, 1.6, 0.5, noise=0.2), 0.44, 0.35)
    write("upgrade", fade(normalise(room(x, 0.35), 0.75), out=0.3))


def sfx_demolish():
    """Timber and stone coming down."""
    x = np.zeros(int(1.3 * SR))
    place(x, thud(60, 0.8, 0.2), 0, 0.9)
    for i in range(7):
        place(x, noise_burst(0.4, 150, 2500, 0.05 + 0.03 * rng.random()), 0.05 + i * 0.09 + rng.uniform(0, 0.04), 0.5 / (1 + i * 0.3))
    write("demolish", fade(normalise(x, 0.75), out=0.2))


def sfx_reckoning():
    """The Reckoning lands: deep drum hits and a low, uneasy horn."""
    x = np.zeros(int(3.2 * SR))
    for i, at in enumerate([0.0, 0.45, 0.9]):
        place(x, thud(55, 1.0, 0.25), at, 0.9 if i < 2 else 1.0)
    for n in (38, 41, 44):  # diminished, low
        h = tone(midi(n), 2.4, ((1, 1), (2, 0.5), (3, 0.3), (4, 0.15)), 0.25, 1.4, vibrato=0.4)
        place(x, fade(h, 0, 0.6), 0.9, 0.25)
    write("reckoning", fade(normalise(room(x, 0.4), 0.85), out=0.4))


def sfx_paid():
    """Tribute paid: a cascade of coins."""
    x = np.zeros(int(1.6 * SR))
    for i in range(9):
        f = midi(rng.choice([84, 86, 88, 91, 93]))
        place(x, tone(f, 0.5, ((1, 1), (2.76, 0.3), (5.4, 0.1)), 0.001, 0.08), i * 0.06 + rng.uniform(0, 0.03), 0.5 + 0.5 * rng.random())
    write("paid", fade(normalise(room(x, 0.3), 0.6), out=0.2))


def sfx_cursed():
    """Taking a curse: a falling, sour drone."""
    t = t_axis(2.0)
    f = midi(50) * (1 - 0.12 * t / 2.0)
    ph = 2 * np.pi * np.cumsum(f) / SR
    y = (np.sin(ph) + 0.5 * np.sin(ph * 1.5 * 1.03) + 0.3 * np.sin(ph * 2.02)) * env_ad(len(t), 0.15, 0.9)
    y += noise_burst(2.0, 100, 600, 0.6) * 0.2
    write("cursed", fade(normalise(room(y, 0.4), 0.7), out=0.4))


def sfx_death():
    """The run ends: a slow, low bell toll."""
    x = np.zeros(int(4.0 * SR))
    place(x, metal_hit(110, 4.0, 1.4, noise=0.05), 0, 1.0)
    place(x, metal_hit(110, 2.5, 1.0, noise=0.05), 1.6, 0.6)
    write("death", fade(normalise(room(x, 0.5), 0.8), out=0.6))


if __name__ == "__main__":
    for fn in (sfx_build, sfx_select, sfx_click, sfx_collect, sfx_buy_tile, sfx_built,
               sfx_upgrade, sfx_demolish, sfx_reckoning, sfx_paid, sfx_cursed, sfx_death, music):
        fn()
