"""Generates ARISE's original sound effects as 16-bit mono WAVs.

All sounds are synthesized here from sine/noise math — no samples.
Run: python tool/gen_sounds.py   (writes assets/sfx/*.wav)
"""
import math
import os
import random
import struct
import wave

RATE = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sfx")
random.seed(7)


def env(t, dur, attack=0.01, release=None):
    release = release if release is not None else dur * 0.6
    if t < attack:
        return t / attack
    if t > dur - release:
        return max(0.0, (dur - t) / release)
    return 1.0


def tone(freq_fn, dur, vol=0.5, attack=0.01, release=None, harmonics=(1.0,)):
    n = int(RATE * dur)
    out, phase = [], 0.0
    for i in range(n):
        t = i / RATE
        f = freq_fn(t)
        phase += 2 * math.pi * f / RATE
        s = sum(a * math.sin(phase * (k + 1)) for k, a in enumerate(harmonics))
        out.append(s * vol * env(t, dur, attack, release))
    return out


def mix(*tracks, offsets=None):
    offsets = offsets or [0] * len(tracks)
    n = max(int(o * RATE) + len(t) for t, o in zip(tracks, offsets))
    out = [0.0] * n
    for t, o in zip(tracks, offsets):
        start = int(o * RATE)
        for i, s in enumerate(t):
            out[start + i] += s
    return out


def echo(track, delay=0.12, decay=0.35, taps=3):
    d = int(delay * RATE)
    out = track + [0.0] * d * taps
    for k in range(1, taps + 1):
        g = decay ** k
        for i, s in enumerate(track):
            out[i + d * k] += s * g
    return out


def write(name, samples):
    peak = max(1e-9, max(abs(s) for s in samples))
    scale = 0.89 / peak
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name), "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(
            struct.pack("<h", int(max(-1, min(1, s * scale)) * 32767))
            for s in samples))


# System window opening: two crystalline pings, rising fifth, with echo.
ping = lambda f: tone(lambda t: f, 0.35, 0.5, 0.003, 0.32, (1, 0.3, 0.12))
write("window.wav", echo(mix(ping(1318.5), ping(1975.5), offsets=[0, 0.07])))

# Set logged: short digital tick.
write("tick.wav", tone(lambda t: 2400 - 6000 * t, 0.06, 0.6, 0.001, 0.05,
                       (1, 0.4)))

# Quest clear: bright three-note arpeggio.
notes = [880, 1108.7, 1318.5, 1760]
write("clear.wav", echo(mix(*[tone(lambda t, f=f: f, 0.4, 0.45, 0.004, 0.35,
                                   (1, 0.25, 0.1)) for f in notes],
                            offsets=[0, 0.08, 0.16, 0.24]), 0.1, 0.3))

# Level up: rising sweep + shimmering chord.
sweep = tone(lambda t: 220 * (2 ** (t * 3.2)), 0.9, 0.35, 0.02, 0.2,
             (1, 0.5, 0.25))
chord = mix(*[tone(lambda t, f=f: f * (1 + 0.004 * math.sin(t * 30)), 1.4,
                   0.3, 0.02, 1.0, (1, 0.3)) for f in (1046.5, 1318.5, 1568)])
write("levelup.wav", echo(mix(sweep, chord, offsets=[0, 0.75]), 0.15, 0.3))

# Penalty: low pulsing alarm.
alarm = tone(lambda t: 330 if int(t * 6) % 2 == 0 else 247, 1.2, 0.5, 0.01,
             0.2, (1, 0.6, 0.4, 0.2))
write("penalty.wav", alarm)

# Gate opening: deep boom + rumble noise + rising air.
boom = tone(lambda t: 90 * math.exp(-t * 2.5) + 35, 1.6, 0.9, 0.005, 1.4,
            (1, 0.5))
rumble, lp = [], 0.0
for i in range(int(RATE * 1.8)):
    t = i / RATE
    lp += 0.02 * (random.uniform(-1, 1) - lp)
    rumble.append(lp * 3 * env(t, 1.8, 0.3, 1.2))
air = tone(lambda t: 600 + 900 * t, 1.2, 0.08, 0.6, 0.5)
write("gate.wav", mix(boom, rumble, air, offsets=[0, 0, 0.3]))
