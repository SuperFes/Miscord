#!/usr/bin/env python3
"""Makes Miscord's built-in soundboard clips, synthesized from scratch, so
they're Miscord's own (CC0, like the rest of its sounds).

    python3 scripts/soundboard.py app/assets/soundboard

and the sounds for raised hands and reactions in calls, beside it in
app/assets/call_sounds.

Each clip is written as 24 kHz mono 16-bit WAV; Miscord plays them at the
call's 48 kHz. Re-running gives the same files: the noise is seeded.
"""

import sys
import wave
from pathlib import Path

import numpy as np
from scipy import signal

RATE = 24_000
rng = np.random.default_rng(7)


def t(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def env(n, attack=0.005, release=0.05):
    """Rises over `attack` and falls over `release` seconds, so nothing clicks."""
    e = np.ones(n)
    a, r = int(attack * RATE), int(release * RATE)
    if a:
        e[:a] = np.linspace(0, 1, a)
    if r:
        e[-r:] *= np.linspace(1, 0, r)
    return e


def decay(n, rate):
    return np.exp(-np.arange(n) / RATE * rate)


def saw(freq, x):
    """A band-limited-ish sawtooth: the first harmonics summed."""
    out = np.zeros_like(x)
    for k in range(1, 16):
        if freq * k > RATE / 2.2:
            break
        out += np.sin(2 * np.pi * freq * k * x) / k
    return out


def sweep(f0, f1, x, curve=1.0):
    """A sine gliding from f0 to f1 over x."""
    frac = (x / x[-1]) ** curve
    freq = f0 + (f1 - f0) * frac
    return np.sin(2 * np.pi * np.cumsum(freq) / RATE)


def band(x, lo, hi, order=4):
    sos = signal.butter(order, [lo, hi], btype="band", fs=RATE, output="sos")
    return signal.sosfilt(sos, x)


def low(x, hz, order=4):
    return signal.sosfilt(signal.butter(order, hz, btype="low", fs=RATE, output="sos"), x)


def high(x, hz, order=4):
    return signal.sosfilt(signal.butter(order, hz, btype="high", fs=RATE, output="sos"), x)


def place(out, clip, at):
    i = int(at * RATE)
    end = min(len(out), i + len(clip))
    out[i:end] += clip[: end - i]


def brass(freq, seconds, vibrato=0.0, bright=4.0):
    """A brassy note: a sawtooth whose brightness follows its loudness."""
    x = t(seconds)
    wobble = 1 + vibrato * np.sin(2 * np.pi * 5.5 * x) * np.clip(x / 0.4, 0, 1)
    phase = np.cumsum(freq * wobble) / RATE
    tone = np.zeros_like(x)
    for k in range(1, 12):
        tone += np.sin(2 * np.pi * k * phase) / k ** (1.6 - 0.1 * bright)
    e = env(len(x), 0.03, 0.08)
    return low(tone * e, 2500)


def air_horn():
    out = np.zeros(int(1.9 * RATE))
    for start, length in [(0.0, 0.28), (0.36, 0.28), (0.72, 1.1)]:
        x = t(length)
        horn = sum(saw(f * (1 + 0.004 * i), x) for i, f in enumerate([440, 554, 659, 445]))
        horn = np.tanh(1.8 * horn) * env(len(x), 0.01, 0.06)
        place(out, horn, start)
    # The distortion's fizz above the horn's own range, taken off.
    return low(band(out, 200, 4000, 2), 3200, 8)


def rimshot():
    out = np.zeros(int(1.8 * RATE))

    def tom(f0, f1, length):
        x = t(length)
        return sweep(f0, f1, x, 0.5) * decay(len(x), 14) + 0.3 * band(rng.standard_normal(len(x)), 300, 3000) * decay(
            len(x), 60
        )

    place(out, tom(220, 150, 0.25), 0.0)
    place(out, tom(150, 95, 0.3), 0.18)
    x = t(1.4)
    noise = high(rng.standard_normal(len(x)), 5000)
    ring = sum(np.sin(2 * np.pi * f * x) for f in [3527, 4810, 6302, 7915]) * 0.08
    place(out, (noise * 0.6 + ring) * decay(len(x), 3.2) * env(len(x), 0.001, 0.2), 0.42)
    return out


def sad_trombone():
    out = np.zeros(int(2.9 * RATE))
    # Down by a semitone each time, the last held and wavering.
    notes = [(233.1, 0.0, 0.34), (220.0, 0.38, 0.34), (207.7, 0.76, 0.34), (196.0, 1.14, 1.55)]
    for i, (freq, start, length) in enumerate(notes):
        place(out, brass(freq, length, vibrato=0.03 if i == 3 else 0.004), start)
    return out


def ta_da():
    out = np.zeros(int(2.0 * RATE))
    for f in [261.6, 329.6, 392.0]:
        place(out, brass(f, 0.16, bright=6), 0.0)
    for f in [349.2, 440.0, 523.3, 698.5]:
        place(out, brass(f, 1.5, vibrato=0.006, bright=6) * 0.9, 0.2)
    x = t(1.2)
    sparkle = sum(np.sin(2 * np.pi * f * x) * decay(len(x), 3 + i) for i, f in enumerate([2093, 2637, 3136]))
    place(out, sparkle * 0.08, 0.22)
    return out


def boing():
    x = t(1.0)
    freq = 140 + 520 * np.exp(-x * 5)
    wobble = 1 + 0.18 * np.sin(2 * np.pi * 11 * x) * np.exp(-x * 2)
    tone = np.sin(2 * np.pi * np.cumsum(freq * wobble) / RATE)
    return tone * decay(len(x), 3.5) * env(len(x), 0.002, 0.1)


def drum_roll():
    out = np.zeros(int(3.0 * RATE))
    hit = lambda: band(rng.standard_normal(int(0.06 * RATE)), 1500, 7000) * decay(int(0.06 * RATE), 70)
    at = 0.0
    while at < 1.9:
        loud = 0.35 + 0.65 * (at / 1.9)
        place(out, hit() * loud * (0.8 + 0.4 * rng.random()), at)
        at += 0.045
    x = t(1.1)
    crash = high(rng.standard_normal(len(x)), 3000) * decay(len(x), 2.6)
    boom = np.sin(2 * np.pi * 70 * x) * decay(len(x), 10)
    place(out, (crash * 0.9 + boom) * env(len(x), 0.001, 0.2), 1.9)
    return out


def crickets():
    out = np.zeros(int(3.2 * RATE))
    for voice, (freq, offset) in enumerate([(4400, 0.0), (4650, 0.37)]):
        at = offset
        while at < 2.9:
            x = t(0.16)
            pulses = (np.sin(2 * np.pi * 30 * x) > 0).astype(float)
            chirp = np.sin(2 * np.pi * freq * x) * low(pulses, 200, 2) * env(len(x), 0.01, 0.03)
            place(out, chirp * (0.5 if voice else 0.4), at)
            at += 0.55 + 0.1 * rng.random()
    return out


def applause():
    seconds = 4.0
    out = np.zeros(int(seconds * RATE))
    clap = lambda: band(rng.standard_normal(int(0.02 * RATE)), 800 + 600 * rng.random(), 3500) * decay(
        int(0.02 * RATE), 180
    )
    for _ in range(26):  # people
        at = rng.random() * 0.3
        rate = 3.5 + 2.5 * rng.random()
        loud = 0.5 + 0.5 * rng.random()
        while at < seconds - 0.05:
            fade = min(1.0, (seconds - at) / 1.2)
            place(out, clap() * loud * fade, at)
            at += 1 / rate * (0.85 + 0.3 * rng.random())
    return out * env(len(out), 0.15, 0.6)


def whoosh():
    x = t(0.9)
    noise = rng.standard_normal(len(x))
    centre = 300 + 2700 * np.sin(np.pi * x / x[-1]) ** 2
    out = np.zeros_like(x)
    block = 256
    for i in range(0, len(x), block):
        c = centre[i]
        seg = band(noise[max(0, i - 2048) : i + block], c * 0.7, min(c * 1.4, RATE / 2.1), 2)
        out[i : i + block] = seg[-len(out[i : i + block]) :]
    return out * np.sin(np.pi * x / x[-1]) ** 1.5


def laser():
    out = np.zeros(int(0.7 * RATE))
    for start in [0.0, 0.28]:
        x = t(0.24)
        zap = signal.square(2 * np.pi * np.cumsum(1800 * np.exp(-x * 12) + 180) / RATE) * 0.5
        place(out, low(zap, 5000) * decay(len(x), 7) * env(len(x), 0.002, 0.03), start)
    return out


def ding():
    x = t(1.6)
    partials = [(1, 1.0, 2.5), (2.76, 0.45, 4), (5.4, 0.25, 6), (8.9, 0.12, 9)]
    bell = sum(a * np.sin(2 * np.pi * 1318.5 * r * x) * decay(len(x), d) for r, a, d in partials)
    return bell * env(len(x), 0.001, 0.2)


def buzzer():
    x = t(0.85)
    tone = signal.square(2 * np.pi * 110 * x) * 0.6 + signal.sawtooth(2 * np.pi * 116 * x) * 0.4
    return low(tone, 1800) * env(len(x), 0.01, 0.08)


def gong():
    x = t(3.5)
    partials = [(1, 1.0, 0.9), (1.53, 0.6, 1.2), (2.08, 0.5, 1.6), (2.83, 0.35, 2.0), (3.6, 0.2, 2.6), (4.9, 0.12, 3)]
    swell = 1 - np.exp(-x * 6)
    tone = sum(a * np.sin(2 * np.pi * 98 * r * x + rng.random() * 6) * decay(len(x), d) for r, a, d in partials)
    hit = band(rng.standard_normal(len(x)), 200, 2000) * decay(len(x), 25) * 0.4
    return (tone * swell + hit) * env(len(x), 0.002, 0.4)


CLIPS = {
    "air-horn": air_horn,
    "rimshot": rimshot,
    "sad-trombone": sad_trombone,
    "ta-da": ta_da,
    "applause": applause,
    "drum-roll": drum_roll,
    "crickets": crickets,
    "boing": boing,
    "whoosh": whoosh,
    "laser": laser,
    "ding": ding,
    "buzzer": buzzer,
    "gong": gong,
}


def hand():
    """A raised hand: two soft bell notes going up, a fifth apart."""
    out = np.zeros(int(0.9 * RATE))
    for freq, start in [(783.99, 0.0), (1174.66, 0.12)]:
        x = t(0.75)
        partials = [(1, 1.0, 5), (2.76, 0.3, 9), (5.4, 0.1, 14)]
        bell = sum(a * np.sin(2 * np.pi * freq * r * x) * decay(len(x), d) for r, a, d in partials)
        place(out, bell * env(len(x), 0.002, 0.1), start)
    return out


def pop():
    """A reaction without a sound of its own: a short bubbly pop."""
    x = t(0.25)
    tone = sweep(500, 1400, x, 0.6) * decay(len(x), 18)
    click = high(rng.standard_normal(len(x)), 3000) * decay(len(x), 120) * 0.15
    return (tone + click) * env(len(x), 0.001, 0.05)


# Played in a call as a hand goes up or a reaction pops up, as Element
# Call's are; reactions with a soundboard clip of their own play that.
CALL_SOUNDS = {
    "hand": hand,
    "pop": pop,
}


def write(path, samples):
    # About as loud as each other and as a voice (RMS 0.15), never past
    # 0.9 at the peak.
    peak = np.max(np.abs(samples)) or 1
    rms = np.sqrt(np.mean(samples**2)) or 1
    gain = min(0.15 / rms, 0.9 / peak)
    pcm = (samples * gain * 32767).astype("<i2")
    with wave.open(str(path), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(pcm.tobytes())


def main():
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "app/assets/soundboard")
    out.mkdir(parents=True, exist_ok=True)
    for name, make in CLIPS.items():
        write(out / f"{name}.wav", make())
        print(name)
    # After the clips, so their noise comes out as it always has.
    calls = out.parent / "call_sounds"
    calls.mkdir(exist_ok=True)
    for name, make in CALL_SOUNDS.items():
        write(calls / f"{name}.wav", make())
        print(f"call_sounds/{name}")


if __name__ == "__main__":
    main()
