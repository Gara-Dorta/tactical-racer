#!/usr/bin/env python3
"""Synthesise the game's sound effects into assets/audio/sfx/*.wav.

Every effect is built from oscillators, noise, envelopes and filters, so the sounds can be tweaked
and regenerated like the procedural meshes. Needs Python 3 and numpy:

    python3 tools/gen_sfx.py              # write every effect
    python3 tools/gen_sfx.py dice_land    # write only effects whose name starts with this
    python3 tools/gen_sfx.py --no-import  # skip the Godot import afterwards

The random seed comes from each effect's name, so regenerating gives byte-identical files and
adding or removing an effect leaves the others alone.

Afterwards it runs Godot's import, because the game plays Godot's imported copies of the sounds
(in .godot/imported/), and running the game without the editor does not refresh them. It runs
Godot as $GODOT if that is set, else `godot` if it is on the PATH, else the Godot flatpak.
"""

import math
import os
import shlex
import shutil
import subprocess
import sys
import wave
import zlib
from pathlib import Path

import numpy as np

RATE = 44100
OUT = Path(__file__).resolve().parent.parent / "assets" / "audio" / "sfx"


# ---------------------------------------------------------------- building blocks

def t_axis(dur):
    return np.arange(int(dur * RATE)) / RATE


def ramp(a, b, dur, curve=1.0):
    """A sweep from a to b over dur seconds; curve > 1 eases in, < 1 eases out."""
    x = np.linspace(0.0, 1.0, int(dur * RATE))
    return a + (b - a) * x ** curve


def fit(sig, n):
    if len(sig) >= n:
        return sig[:n]
    return np.concatenate([sig, np.full(n - len(sig), sig[-1] if len(sig) else 0.0)])


def phase(freq, n):
    f = fit(np.broadcast_to(np.asarray(freq, float), (n,)) if np.ndim(freq) == 0 else freq, n)
    return np.cumsum(f) / RATE


def sine(freq, dur):
    n = int(dur * RATE)
    return np.sin(2 * math.pi * phase(freq, n))


def saw(freq, dur, harmonics=None):
    """Band-limited-ish sawtooth (additive, harmonics up to Nyquist of the top frequency)."""
    n = int(dur * RATE)
    ph = phase(freq, n)
    top = float(np.max(freq)) if np.ndim(freq) else float(freq)
    k_max = harmonics or max(1, int(RATE / 2 / max(top, 1.0)) - 1)
    out = np.zeros(n)
    for k in range(1, k_max + 1):
        out += np.sin(2 * math.pi * k * ph) / k
    return out * (2 / math.pi)


def square(freq, dur, duty=0.5):
    n = int(dur * RATE)
    ph = phase(freq, n) % 1.0
    return np.where(ph < duty, 1.0, -1.0)


def triangle(freq, dur):
    n = int(dur * RATE)
    ph = phase(freq, n) % 1.0
    return 4 * np.abs(ph - 0.5) - 1


def noise(dur, rng):
    return rng.uniform(-1, 1, int(dur * RATE))


def env_adsr(dur, a=0.005, d=0.05, s=0.6, r=0.1):
    n = int(dur * RATE)
    na, nd, nr = int(a * RATE), int(d * RATE), int(r * RATE)
    ns = max(0, n - na - nd - nr)
    e = np.concatenate([np.linspace(0, 1, na, endpoint=False), np.linspace(1, s, nd, endpoint=False),
                        np.full(ns, s), np.linspace(s, 0, nr)])
    return fit(e, n)


def env_perc(dur, attack=0.002, decay=None):
    """Fast attack, exponential decay to silence at dur (decay is the time constant)."""
    n = int(dur * RATE)
    t = np.arange(n) / RATE
    tau = decay or dur / 5
    e = np.exp(-t / tau)
    na = max(1, int(attack * RATE))
    e[:na] *= np.linspace(0, 1, na)
    e *= np.linspace(1, 0, n) ** 0.3  # land exactly on zero
    return e


def svf(x, cutoff, q=0.7, mode="lp"):
    """Chamberlin state-variable filter; cutoff may be a scalar or a per-sample array."""
    n = len(x)
    cut = fit(np.broadcast_to(np.asarray(cutoff, float), (n,)).copy() if np.ndim(cutoff) == 0
              else np.asarray(cutoff, float), n)
    f = 2 * np.sin(np.pi * np.clip(cut, 10, RATE / 6) / RATE)
    damp = 1.0 / q
    low = band = 0.0
    out = np.empty(n)
    xs = x.tolist()
    fs = f.tolist()
    pick = {"lp": 0, "hp": 1, "bp": 2}[mode]
    for i in range(n):
        fi = fs[i]
        low += fi * band
        high = xs[i] - low - damp * band
        band += fi * high
        out[i] = (low, high, band)[pick]
    return out


def lp(x, cutoff, q=0.7):
    return svf(x, cutoff, q, "lp")


def hp(x, cutoff, q=0.7):
    return svf(x, cutoff, q, "hp")


def bp(x, cutoff, q=2.0):
    return svf(x, cutoff, q, "bp")


def silence(dur):
    return np.zeros(int(dur * RATE))


def mix(*parts):
    """Sum signals of any lengths; each part is a signal or (offset_seconds, signal)."""
    items = [(0.0, p) if isinstance(p, np.ndarray) else p for p in parts]
    n = max(int(o * RATE) + len(s) for o, s in items)
    out = np.zeros(n)
    for o, s in items:
        i = int(o * RATE)
        out[i:i + len(s)] += s
    return out


def drive(x, amount=2.0):
    return np.tanh(x * amount) / np.tanh(amount)


def tone(freq, dur, wave_fn=sine, a=0.004, d=0.06, s=0.5, r=0.08):
    return wave_fn(freq, dur) * env_adsr(dur, a, d, s, r)


def note(name):
    """Note name such as 'C5' or 'F#4' to Hz."""
    names = {"C": 0, "C#": 1, "D": 2, "D#": 3, "E": 4, "F": 5, "F#": 6, "G": 7, "G#": 8, "A": 9,
             "A#": 10, "B": 11}
    pitch, octave = name[:-1], int(name[-1])
    return 440.0 * 2 ** ((names[pitch] + 12 * (octave + 1) - 69) / 12)


def chip_note(name, dur, duty=0.25, vol=1.0):
    f = note(name)
    return (square(f, dur, duty) * 0.6 + triangle(f, dur) * 0.4) * env_adsr(dur, 0.003, 0.04, 0.7, 0.05) * vol


def bell(freq, dur):
    partials = [(1.0, 1.0), (2.76, 0.4), (5.4, 0.2), (8.9, 0.08)]
    return sum(sine(freq * m, dur) * g * env_perc(dur, 0.001, dur / (3 + 2 * m)) for m, g in partials)


def finish(x, peak=0.89, fade_in=0.001, fade_out=0.01):
    x = x - np.mean(x)
    m = np.max(np.abs(x)) or 1.0
    x = x / m * peak
    ni, no = int(fade_in * RATE), int(fade_out * RATE)
    if ni:
        x[:ni] *= np.linspace(0, 1, ni)
    if no:
        x[-no:] *= np.linspace(1, 0, no)
    return x


# ---------------------------------------------------------------- effects

def ui_click(rng):
    body = sine(ramp(2400, 1200, 0.03), 0.03) * env_perc(0.03, 0.0005, 0.006)
    tick = hp(noise(0.01, rng), 4000) * env_perc(0.01, 0.0002, 0.002)
    return finish(mix(body, tick), 0.6)


def ui_hover(rng):
    return finish(sine(ramp(1500, 1900, 0.04), 0.04) * env_perc(0.04, 0.002, 0.012), 0.3)


def ui_confirm(rng):
    a = tone(note("E5"), 0.09, triangle, s=0.4, r=0.05)
    b = tone(note("B5"), 0.16, triangle, s=0.4, r=0.12)
    return finish(mix(a, (0.07, b)), 0.6)


def ui_back(rng):
    a = tone(note("B4"), 0.08, triangle, s=0.4, r=0.05)
    b = tone(note("E4"), 0.14, triangle, s=0.4, r=0.1)
    return finish(mix(a, (0.06, b)), 0.55)


def ui_error(rng):
    buzz = lp(square(140, 0.22, 0.4), 1200) * env_adsr(0.22, 0.004, 0.05, 0.7, 0.08)
    return finish(mix(buzz, (0.0, lp(square(147, 0.22, 0.4), 1200) * env_adsr(0.22, 0.004, 0.05, 0.7, 0.08))), 0.5)


def ui_toggle(rng):
    return finish(mix(sine(1800, 0.02) * env_perc(0.02, 0.0005, 0.004),
                      (0.035, sine(2400, 0.02) * env_perc(0.02, 0.0005, 0.004))), 0.45)


def _die_hit(rng, dur, bright):
    """One die striking the table: a short wooden knock plus a click."""
    f0 = rng.uniform(900, 1500) * bright
    knock = bp(noise(dur, rng), f0, 6) * env_perc(dur, 0.0003, dur / 6)
    body = sine(rng.uniform(180, 260), dur) * env_perc(dur, 0.0005, dur / 8) * 0.5
    click = hp(noise(0.006, rng), 5000) * env_perc(0.006, 0.0001, 0.0015) * 0.6
    return mix(knock * 2.5, body, click)


def dice_shake(rng):
    parts = []
    t = 0.0
    while t < 0.55:
        parts.append((t, _die_hit(rng, 0.03, 1.6) * rng.uniform(0.3, 0.8)))
        t += rng.uniform(0.012, 0.045)
    return finish(hp(mix(*parts), 700), 0.6)


def _dice_land(rng):
    parts = []
    t, gain, gap = 0.0, 1.0, 0.11
    for _ in range(rng.integers(5, 8)):
        parts.append((t, _die_hit(rng, 0.06, 1.0) * gain))
        if rng.random() < 0.5:  # the second die, slightly out of step
            parts.append((t + rng.uniform(0.008, 0.03), _die_hit(rng, 0.05, 1.1) * gain * 0.7))
        t += gap * rng.uniform(0.7, 1.2)
        gap *= 0.72
        gain *= 0.62
    roll = lp(noise(t + 0.05, rng), 1800) * np.linspace(0.12, 0, int((t + 0.05) * RATE))
    return finish(mix(*parts, roll), 0.85)


def dice_land_1(rng):
    return _dice_land(rng)


def dice_land_2(rng):
    return _dice_land(rng)


def dice_land_3(rng):
    return _dice_land(rng)


def dice_six(rng):
    notes = ["C5", "E5", "G5", "C6"]
    parts = [(i * 0.06, chip_note(n, 0.12 if i < 3 else 0.35, 0.25)) for i, n in enumerate(notes)]
    sparkle = sum(bell(note("C7") * m, 0.4) * 0.15 for m in (1.0, 1.5))
    return finish(mix(*parts, (0.18, sparkle)), 0.7)


def dice_one(rng):
    notes = ["G4", "D#4", "C4"]
    parts = [(i * 0.12, chip_note(n, 0.14 if i < 2 else 0.4, 0.5)) for i, n in enumerate(notes)]
    wah = lp(saw(ramp(note("C3"), note("C3") * 0.94, 0.5), 0.5), ramp(1200, 300, 0.5)) * env_adsr(0.5, 0.01, 0.1, 0.6, 0.2)
    return finish(mix(*parts, (0.24, wah * 0.6)), 0.7)


def card_draw(rng):
    dur = 0.18
    swish = bp(noise(dur, rng), ramp(1500, 4500, dur), 1.5) * env_adsr(dur, 0.03, 0.05, 0.6, 0.08)
    return finish(swish, 0.55)


def card_play(rng):
    swish = bp(noise(0.12, rng), ramp(3000, 1500, 0.12), 1.2) * env_adsr(0.12, 0.01, 0.03, 0.5, 0.05)
    slap = lp(noise(0.06, rng), 2500) * env_perc(0.06, 0.0005, 0.01)
    thump = sine(ramp(160, 90, 0.08), 0.08) * env_perc(0.08, 0.001, 0.02)
    return finish(mix(swish * 0.6, (0.1, slap), (0.1, thump * 0.8)), 0.8)


def card_select(rng):
    lift = bp(noise(0.07, rng), ramp(2000, 3500, 0.07), 2) * env_adsr(0.07, 0.01, 0.02, 0.5, 0.03)
    pip = sine(note("A5"), 0.06) * env_perc(0.06, 0.001, 0.015) * 0.5
    return finish(mix(lift, (0.01, pip)), 0.45)


def card_flip(rng):
    a = bp(noise(0.05, rng), 2800, 2) * env_perc(0.05, 0.001, 0.012)
    b = bp(noise(0.05, rng), 2000, 2) * env_perc(0.05, 0.001, 0.015)
    return finish(mix(a, (0.05, b)), 0.5)


def deck_shuffle(rng):
    parts = []
    t = 0.0
    while t < 0.75:  # a riffle: many quick card flicks
        flick = bp(noise(0.02, rng), rng.uniform(2500, 4500), 3) * env_perc(0.02, 0.0005, 0.004)
        parts.append((t, flick * rng.uniform(0.4, 1.0)))
        t += rng.uniform(0.008, 0.02)
    bridge = bp(noise(0.25, rng), ramp(1800, 900, 0.25), 1.0) * env_adsr(0.25, 0.04, 0.05, 0.6, 0.1)
    knock = lp(noise(0.05, rng), 1500) * env_perc(0.05, 0.0005, 0.01)
    return finish(mix(*parts, (0.78, bridge * 0.8), (1.05, knock)), 0.7)


# The engine is dense and plays on almost every move, so it sits well below the other effects.
ENGINE_PEAK = 0.13


def _engine(rng, rpm_curve, dur, grit=0.25, cutoff=None):
    """An F1-ish screaming engine: firing-rate harmonics, a whine, and exhaust noise."""
    n = int(dur * RATE)
    f = fit(rpm_curve, n)
    wobble = 1 + 0.004 * np.sin(2 * math.pi * 7 * t_axis(dur))  # a little unsteadiness
    f = f * wobble
    core = saw(f, dur, harmonics=14) * 0.6 + square(f * 0.5, dur, 0.3) * 0.25
    whine = sine(f * 4, dur) * 0.12 + sine(f * 6, dur) * 0.05
    exhaust = bp(noise(dur, rng), f * 2, 3) * grit
    sig = core + whine + exhaust
    sig = lp(sig, cutoff if cutoff is not None else f * 9, 0.9)
    return drive(sig, 1.8)


def engine_rev(rng):
    """Pulling away: revs climb through two gear changes then ease off."""
    dur = 1.6
    seg1 = ramp(140, 420, 0.55, 0.8)
    shift1 = ramp(420, 300, 0.06)
    seg2 = ramp(300, 480, 0.55, 0.8)
    shift2 = ramp(480, 340, 0.06)
    coast = ramp(340, 300, dur - 1.22)
    f = np.concatenate([seg1, shift1, seg2, shift2, coast])
    e = env_adsr(dur, 0.04, 0.1, 0.9, 0.35)
    e[int(0.55 * RATE):int(0.61 * RATE)] *= 0.55
    e[int(1.16 * RATE):int(1.22 * RATE)] *= 0.55
    return finish(_engine(rng, f, dur) * e, ENGINE_PEAK)


def engine_short(rng):
    """A short hop of one or two spaces."""
    dur = 0.7
    f = np.concatenate([ramp(160, 380, 0.4, 0.8), ramp(380, 260, 0.3)])
    return finish(_engine(rng, f, dur) * env_adsr(dur, 0.03, 0.08, 0.85, 0.25), ENGINE_PEAK)


def engine_idle(rng):
    """A loopable idle (the file starts and ends on the same phase and level)."""
    dur, xf = 2.0, 0.25
    base = 55.0  # whole cycles in 2 s
    f = np.full(int((dur + xf) * RATE), base)
    sig = _engine(rng, f, dur + xf, grit=0.35, cutoff=900)
    sig *= 1 + 0.25 * np.sin(2 * math.pi * 4 * t_axis(dur + xf))  # 4 Hz lope, whole cycles too
    # Fold the extra tail over the start with an equal-power crossfade, so the loop has no seam.
    n, nx = int(dur * RATE), int(xf * RATE)
    k = np.linspace(0, 1, nx)
    out = sig[:n].copy()
    out[:nx] = sig[:nx] * np.sin(k * math.pi / 2) + sig[n:n + nx] * np.cos(k * math.pi / 2)
    return finish(out, 0.5, 0, 0)


def engine_sputter(rng):
    """Out of petrol: coughs, a last gasp, silence."""
    parts = []
    t = 0.0
    for i, gap in enumerate([0.0, 0.18, 0.15, 0.3, 0.22, 0.45]):
        t += gap
        d = rng.uniform(0.08, 0.16)
        cough = _engine(rng, ramp(120 - i * 8, 70, d), d, grit=0.6, cutoff=1400) * env_perc(d, 0.003, d / 2.5)
        parts.append((t, cough * (1 - i * 0.12)))
    pop = lp(noise(0.08, rng), 900) * env_perc(0.08, 0.0005, 0.015)
    return finish(mix(*parts, (t + 0.35, pop * 0.7)), 0.75)


def _screech(rng, dur, f_lo, f_hi, wobble_hz):
    t = t_axis(dur)
    f = f_lo + (f_hi - f_lo) * (0.5 + 0.5 * np.sin(2 * math.pi * wobble_hz * t + rng.uniform(0, 6)))
    f = f * (1 + 0.02 * lp(noise(dur, rng), 30) * 20)
    squeal = sine(f, dur) * 0.6 + sine(f * 2.02, dur) * 0.2 + sine(f * 3.01, dur) * 0.08
    hiss = bp(noise(dur, rng), f * 1.5, 2) * 0.6
    return drive(squeal + hiss, 1.5)


def tyre_skid(rng):
    dur = 0.75
    return finish(_screech(rng, dur, 1100, 1500, 6) * env_adsr(dur, 0.02, 0.1, 0.8, 0.3), 0.7)


def tyre_squeal(rng):
    """A short complaint from worn tyres."""
    dur = 0.35
    return finish(_screech(rng, dur, 1300, 1600, 9) * env_adsr(dur, 0.01, 0.05, 0.7, 0.18), 0.5)


def car_spin(rng):
    """A long spin: screech whose pitch swings with each rotation, Doppler-ish."""
    dur = 1.8
    t = t_axis(dur)
    sc = _screech(rng, dur, 900, 1700, 2.2)
    sweep = 0.55 + 0.45 * np.sin(2 * math.pi * 2.2 * t)  # loudness follows the rotation too
    e = env_adsr(dur, 0.03, 0.2, 0.9, 0.7)
    rumble = lp(noise(dur, rng), 250) * 0.8 * e
    return finish(sc * sweep * e + rumble, 0.8)


def _gravel(rng, dur, count, t0=0.0, t1=None, lo=1200, hi=3500):
    """Stones crunching under tyres: `count` short grains spread from t0 to t1 seconds."""
    t1 = dur if t1 is None else t1
    return mix(silence(dur), *[(rng.uniform(t0, t1 - 0.03), bp(noise(0.03, rng), rng.uniform(lo, hi), 4)
                                * env_perc(0.03, 0.0005, 0.006) * rng.uniform(0.3, 1.0)) for _ in range(count)])


def off_track(rng):
    """Losing it into the grass: a screech that gives way to grass and gravel churning (the crash
    itself is car_crash)."""
    dur = 1.6
    screech = _screech(rng, 0.9, 1000, 1400, 7) * env_adsr(0.9, 0.01, 0.1, 0.8, 0.5)
    screech *= np.linspace(1.0, 0.4, len(screech))
    churn = _gravel(rng, dur, 160, 0.3, 1.5)
    churn *= np.clip(np.linspace(-0.3, 1.6, len(churn)), 0, 1) * np.linspace(1, 0.3, len(churn))
    rumble = lp(noise(dur, rng), 260) * env_adsr(dur, 0.3, 0.2, 0.8, 0.5) * 1.6
    return finish(mix(screech * 0.8, churn, rumble), 0.8)


def off_track_alert(rng):
    """The off-track check comes up 1: a falling two-tone warning over a low hit."""
    parts = []
    for i, (a, b) in enumerate([("E5", "C5"), ("C5", "G#4")]):
        d = 0.22 if i == 0 else 0.42
        f = ramp(note(a), note(b), d, 1.5)
        tone_ = lp(square(f, d, 0.4), 2500) * 0.5 + triangle(f, d) * 0.5
        parts.append((i * 0.2, tone_ * env_adsr(d, 0.005, 0.05, 0.8, 0.12)))
    hit = sine(ramp(110, 55, 0.4), 0.4) * env_perc(0.4, 0.002, 0.1)
    return finish(mix(*parts, (0.2, hit * 0.9)), 0.7)


def car_crash(rng):
    """\"Crash!\": a heavy thump, a clatter of bodywork, then debris and stones settling."""
    dur = 1.1
    thump = sine(ramp(85, 40, 0.35), 0.35) * env_perc(0.35, 0.001, 0.09) * 1.6
    smack = lp(noise(0.12, rng), 1800) * env_perc(0.12, 0.0005, 0.025) * 1.4
    clank = sum(sine(f, 0.5) * env_perc(0.5, 0.001, 0.5 / (3 + k)) * g
                for k, (f, g) in enumerate([(430, 0.5), (1170, 0.35), (2390, 0.25), (3720, 0.15)]))
    rattle = mix(*[(rng.uniform(0.04, 0.35), bp(noise(0.025, rng), rng.uniform(2000, 5000), 6)
                    * env_perc(0.025, 0.0003, 0.006) * rng.uniform(0.3, 0.8)) for _ in range(25)])
    debris = _gravel(rng, dur, 30, 0.25, 1.0, 2500, 5000) * np.linspace(1, 0.2, int(dur * RATE)) * 0.6
    return finish(mix(thump, smack, clank * 0.5, rattle, debris), 0.85)


def car_reverse(rng):
    """Backing slowly out of the grass: a low, gentle engine with the reverse-gear whine and the
    odd stone under the tyres."""
    dur = 2.2
    f = np.concatenate([ramp(70, 95, 0.6, 0.7), ramp(95, 92, dur - 0.6)])
    eng = _engine(rng, f, dur, grit=0.3, cutoff=1100)
    whine = sine(ramp(520, 760, dur, 0.6), dur) * 0.12
    stones = _gravel(rng, dur, 22, 0.2, 1.8) * 0.5
    e = env_adsr(dur, 0.2, 0.2, 0.85, 0.7)
    return finish(mix((eng + whine) * e, stones), ENGINE_PEAK * 1.3)


def _crowd(rng, dur, voices, whistles, claps):
    """A grandstand cheering: many voices shouting short, bright, rising \"yeah!\" / \"hey!\" /
    \"woo!\" bursts (breathy, through open vowels), with claps and whistles over a hiss. Low
    voices, dark vowels and long falling notes would sound like booing, so they are avoided."""
    vowels = [(800, 1250), (700, 1700), (550, 1900), (650, 2100), (400, 2300)]  # ah, ae, eh, ey, ee
    n = int(dur * RATE)
    out = np.zeros(n)
    for _ in range(voices):
        f0 = rng.uniform(260, 620)
        t0 = rng.uniform(0, 0.25) if rng.random() < 0.75 else rng.uniform(0, dur * 0.6)
        for _ in range(rng.integers(1, 4)):  # one to three shouts each
            d = rng.uniform(0.18, 0.45)
            if t0 + d > dur:
                break
            t = t_axis(d)
            # A quick rise that stays up: excited, not mournful.
            rise = 1 + rng.uniform(0.25, 0.6) * (1 - np.exp(-t / (0.25 * d)))
            src = saw(f0 * rise, d, 10) * 0.55 + noise(d, rng) * 0.45
            f1, f2 = vowels[rng.integers(len(vowels))]
            shout = bp(src, f1, 3) + bp(src, f2, 4) * 0.8 + bp(src, 3200, 3) * 0.25
            shout *= env_adsr(d, 0.012, 0.06, 0.7, d * 0.35) * rng.uniform(0.3, 1.0)
            i = int(t0 * RATE)
            out[i:i + len(shout)] += shout[:n - i]
            t0 += d + rng.uniform(0.05, 0.25)
            f0 *= rng.uniform(0.95, 1.12)
    hiss = bp(noise(dur, rng), 3000, 0.6) * 0.35  # breath and chatter
    for _ in range(claps):
        i = int(rng.uniform(0.05, dur - 0.05) * RATE)
        c = bp(noise(0.03, rng), rng.uniform(1400, 2800), 2) * env_perc(0.03, 0.0005, 0.006) * rng.uniform(0.4, 1.0)
        out[i:i + len(c)] += c[:n - i] * 1.6
    for _ in range(whistles):
        d = rng.uniform(0.3, 0.7)
        onset = rng.uniform(0.1, dur - d)
        f = ramp(rng.uniform(2000, 2600), rng.uniform(2900, 3500), d, 0.4) * (1 + 0.02 * np.sin(2 * np.pi * 8 * t_axis(d)))
        w = sine(f, d) * env_adsr(d, 0.02, 0.05, 0.8, 0.12) * 0.4
        i = int(onset * RATE)
        out[i:i + len(w)] += w[:n - i]
    swell = env_adsr(dur, 0.08, 0.3, 0.75, dur * 0.45)
    return hp((out + hiss) * swell, 220)


def crowd_cheer(rng):
    """The grandstand cheers a car over the line."""
    return finish(_crowd(rng, 2.2, 50, 3, 60), 0.75)


def crowd_roar(rng):
    """The grandstand goes wild for a finish: bigger, longer, more whistles."""
    return finish(_crowd(rng, 3.6, 100, 10, 160), 0.85)


def back_on_track(rng):
    """Wheels spin up out of the gravel, then grip."""
    dur = 1.0
    f = np.concatenate([ramp(150, 330, 0.7, 0.7), ramp(330, 300, 0.3)])
    eng = _engine(rng, f, dur) * env_adsr(dur, 0.03, 0.1, 0.8, 0.3)
    spray = mix(*[(rng.uniform(0, 0.5), bp(noise(0.025, rng), rng.uniform(1500, 4000), 4)
                   * env_perc(0.025, 0.0005, 0.005) * rng.uniform(0.2, 0.6)) for _ in range(50)])
    return finish(mix(eng * 0.8, spray), 0.25)


def car_blocked(rng):
    """A move that can't go ahead: a dull knock and a low buzz."""
    thud = sine(ramp(110, 70, 0.2), 0.2) * env_perc(0.2, 0.001, 0.05)
    knock = lp(noise(0.05, rng), 900) * env_perc(0.05, 0.0005, 0.01)
    buzz = lp(square(98, 0.25, 0.35), 700) * env_adsr(0.25, 0.005, 0.05, 0.5, 0.1) * 0.35
    return finish(mix(thud, knock * 0.7, (0.08, buzz)), 0.7)


def pit_wrench(rng):
    """Two quick impact-wrench bursts."""
    def burst(d):
        t = t_axis(d)
        rattle = (0.5 + 0.5 * np.sign(np.sin(2 * math.pi * 38 * t)))
        motor = saw(ramp(600, 780, d), d, harmonics=10) * 0.4
        clank = bp(noise(d, rng), 3200, 5) * rattle
        return drive((motor + clank) * env_adsr(d, 0.005, 0.03, 0.9, 0.04), 2.0)
    air = hp(noise(0.15, rng), 3000) * env_perc(0.15, 0.002, 0.04) * 0.4
    return finish(mix(burst(0.32), (0.42, burst(0.26)), (0.7, air)), 0.75)


def pit_refuel(rng):
    """Hose clunk, a rush of petrol, a clunk off."""
    clunk = lp(noise(0.06, rng), 1200) * env_perc(0.06, 0.0005, 0.012)
    clank = bell(620, 0.25) * 0.25
    rush = bp(noise(0.9, rng), 800, 0.8) * env_adsr(0.9, 0.08, 0.1, 0.8, 0.25)
    glug = sine(140 + 40 * np.sin(2 * math.pi * 9 * t_axis(0.9)), 0.9) * env_adsr(0.9, 0.08, 0.1, 0.5, 0.25) * 0.25
    return finish(mix(clunk, (0.0, clank), (0.08, rush + glug), (1.02, clunk), (1.02, clank)), 0.7)


def start_beep(rng):
    """One red start light."""
    return finish(tone(note("A5"), 0.22, sine, 0.003, 0.02, 0.8, 0.05) + tone(note("A6"), 0.22, sine, 0.003, 0.02, 0.8, 0.05) * 0.2, 0.6)


def start_go(rng):
    """Lights out."""
    return finish(tone(note("A6"), 0.55, sine, 0.003, 0.05, 0.8, 0.25) + tone(note("A7"), 0.55, sine, 0.003, 0.05, 0.8, 0.25) * 0.2, 0.7)


def power_used(rng):
    """A turbo-ish whoosh with a rising tone."""
    dur = 0.6
    whoosh = bp(noise(dur, rng), ramp(500, 5000, dur, 1.5), 1.8) * env_adsr(dur, 0.15, 0.1, 0.8, 0.25)
    zing = sine(ramp(400, 1600, dur, 1.5), dur) * env_adsr(dur, 0.1, 0.1, 0.5, 0.25) * 0.3
    return finish(whoosh + zing, 0.7)


def lap_complete(rng):
    notes = [("G5", 0.0), ("C6", 0.1)]
    return finish(mix(*[(o, bell(note(n), 0.7)) for n, o in notes]), 0.6)


def final_lap(rng):
    notes = [("C5", 0.0), ("C5", 0.12), ("G5", 0.24)]
    parts = [(o, chip_note(n, 0.1 if i < 2 else 0.45, 0.25)) for i, (n, o) in enumerate(notes)]
    return finish(mix(*parts, (0.24, bell(note("G6"), 0.6) * 0.3)), 0.7)


def player_finished(rng):
    """Chequered flag: a short brassy fanfare."""
    seq = [("G4", 0.0, 0.12), ("C5", 0.13, 0.12), ("E5", 0.26, 0.12), ("G5", 0.39, 0.3),
           ("E5", 0.72, 0.12), ("G5", 0.85, 0.7)]
    def brass(n, d):
        f = note(n)
        sig = saw(f, d, 10) * 0.6 + saw(f * 1.004, d, 10) * 0.4
        return lp(sig, ramp(800, 3500, d, 0.5) if d > 0.2 else 2500) * env_adsr(d, 0.02, 0.06, 0.75, 0.1)
    parts = [(o, brass(n, d)) for n, o, d in seq]
    low = (0.85, brass("C4", 0.7) * 0.5)
    cym = (0.85, hp(noise(0.9, rng), 6000) * env_perc(0.9, 0.002, 0.2) * 0.12)
    return finish(mix(*parts, low, cym), 0.8)


def race_over(rng):
    """End of the race: a warm, resolving chord swell."""
    dur = 2.4
    chord = ["C4", "E4", "G4", "C5", "E5"]
    pad = sum(lp(saw(note(n), dur, 16) + saw(note(n) * 1.006, dur, 16), 1800) for n in chord)
    pad *= env_adsr(dur, 0.25, 0.3, 0.8, 1.2)
    arp = mix(*[(i * 0.09, bell(note(n) * 2, 0.8) * 0.25) for i, n in enumerate(chord)])
    return finish(mix(pad, arp), 0.75)


def deck_reshuffle_spin(rng):
    """A spin card goes back in the deck: a quick reverse whoosh."""
    dur = 0.4
    w = bp(noise(dur, rng), ramp(4000, 800, dur), 2) * env_adsr(dur, 0.02, 0.05, 0.7, 0.2)
    return finish(w, 0.55)


def cheat(rng):
    """The dev console's cheat chime: a sparkly upward glissando."""
    parts = [(i * 0.035, bell(note("C6") * 2 ** (k / 12), 0.35) * 0.4)
             for i, k in enumerate([0, 4, 7, 12, 16, 19, 24])]
    return finish(mix(*parts), 0.55)


def countdown_tick(rng):
    return finish(sine(1000, 0.05) * env_perc(0.05, 0.0005, 0.01), 0.4)


EFFECTS = [
    ui_click, ui_hover, ui_confirm, ui_back, ui_error, ui_toggle,
    dice_shake, dice_land_1, dice_land_2, dice_land_3, dice_six, dice_one,
    card_draw, card_play, card_select, card_flip, deck_shuffle, deck_reshuffle_spin,
    engine_rev, engine_short, engine_idle, engine_sputter,
    tyre_skid, tyre_squeal, car_spin, off_track, off_track_alert, car_crash, car_reverse,
    back_on_track, car_blocked, crowd_cheer, crowd_roar,
    pit_wrench, pit_refuel,
    start_beep, start_go, power_used, lap_complete, final_lap,
    player_finished, race_over, cheat, countdown_tick,
]


def write_wav(path, x):
    pcm = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(pcm.tobytes())


def godot_command():
    if os.environ.get("GODOT"):
        return shlex.split(os.environ["GODOT"])
    if shutil.which("godot"):
        return ["godot"]
    return ["flatpak", "run", "org.godotengine.Godot"]


def godot_import():
    """Refreshes Godot's imported copies of the project's assets."""
    root = OUT.parent.parent.parent
    cmd = godot_command() + ["--headless", "--path", str(root), "--import"]
    print("importing:", " ".join(cmd))
    try:
        done = subprocess.run(cmd, capture_output=True, text=True)
    except FileNotFoundError:
        done = None
    if done is None or done.returncode != 0:
        print("Godot import failed: open the project in the editor, or run the command above, before playing.",
              file=sys.stderr)
        if done is not None:
            print(done.stderr[-2000:], file=sys.stderr)
        return False
    return True


def main(prefix=""):
    OUT.mkdir(parents=True, exist_ok=True)
    for fn in EFFECTS:
        if not fn.__name__.startswith(prefix):
            continue
        rng = np.random.default_rng(zlib.crc32(fn.__name__.encode()))
        x = fn(rng)
        write_wav(OUT / f"{fn.__name__}.wav", x)
        print(f"{fn.__name__:22s} {len(x) / RATE:5.2f}s")


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if a != "--no-import"]
    main(args[0] if args else "")
    if "--no-import" not in sys.argv and not godot_import():
        sys.exit(1)
