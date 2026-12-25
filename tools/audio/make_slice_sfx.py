#!/usr/bin/env python3
"""Procedural sound effects for the vertical slice (Phase 4, 0 €): the Real world's foley.
A door that creaks, knocking, falling into the stream, a stepping stone that rocks, a match
and a fire catching, a cat (meowing, behind a door, purring), a goat, dry wood, sitting down
and standing up, a bird landing, the drover's call; the child in Elysia humming the motif
of the later main theme; the hermit's flute (Act III), Lio's lute in the street and Tess's
whistling in the workshop, and Lio's worst concert (the lute with a crowd humming along, the string
that breaks, a few hands clapping beside the beat; Act IV), and the beat of the plant (the levers
that fall by themselves, three, one, two; Act V), and Elysia's song come home to the house (the
garden's motif on a music box, slowly, the end of the valley's answer on a piano; Act VI). The fire in the fireplace is a bed
(make_nature.py, nature_fire_bed).

Like make_sfx.py (whose building blocks it uses): mono 16-bit 44.1 kHz, loudness-normalized
per group (LUFS, see GROUPS), written with .import files to assets/generated/sfx/. The Real world is quiet and a
little uneven: no sound is in tune with anything, variants differ in timing and pitch.

Usage: .venv/bin/python tools/audio/make_slice_sfx.py [--only door] [--preview out.png]
"""
import argparse
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_music import ANSWER, DORIAN, MAJOR, MOTIF, degree, midi_hz, music_box, piano  # noqa: E402
from make_sfx import (RATE, at, bandpass, env, highpass, knock, lowpass, mix, noise, preview,  # noqa: E402
                      reverb, secs, sine, tri, write)
import make_nature  # noqa: E402


def fft_band(x, lo, hi, order=3):
    """Steep band-pass by FFT (Butterworth magnitude, zero phase): noise through the one-pole
    filters of make_sfx stays hissy, a purr or a rustle needs its band to be a band."""
    n = len(x)
    f = np.maximum(np.fft.rfftfreq(2 * n, 1.0 / RATE), 1.0)
    gain = 1.0 / np.sqrt(1 + (lo / f) ** (2 * order)) / np.sqrt(1 + (f / hi) ** (2 * order))
    return np.fft.irfft(np.fft.rfft(x, 2 * n) * gain, 2 * n)[:n]


def room(x, wet=0.18, seconds=0.35):
    """A small wooden room (the house): short, dark reflections."""
    return reverb(x, seconds, wet, seed=11, bright=2500)


def outdoors(x, wet=0.08):
    return reverb(x, 0.25, wet, seed=13, bright=4000)


# --- Wood and doors ---------------------------------------------------------------------


def creak(seconds, rng, f0=180.0, f1=260.0, roughness=0.6):
    """A hinge or a board under load: stick-slip friction, a train of tiny impulses whose
    rate glides, through two wood resonances."""
    n = int(RATE * seconds)
    t = np.arange(n) / RATE
    rate = np.interp(t, [0, seconds * 0.3, seconds * 0.7, seconds],
                     [f0, f1, f1 * 0.9, f0 * 1.1]) * (1 + 0.04 * np.sin(2 * np.pi * 7 * t))
    phase = np.cumsum(rate / RATE)
    jitter = rng.uniform(0.0, roughness, n) * (np.diff(np.floor(phase), prepend=0) > 0)
    pulses = (np.diff(np.floor(phase), prepend=0) > 0).astype(float) * (1 - roughness * 0.5 + jitter)
    body = bandpass(pulses, 400, 1400) * 1.2 + bandpass(pulses, 1800, 3200) * 0.5
    shape = np.sin(np.pi * np.clip(t / seconds, 0, 1)) ** 0.6
    return body * shape


def door_open(rng):
    """Latch click, then the old door swings: a long rising creak, wood settling."""
    latch = mix(knock(1900, 0.05, rng, 0.9) * 0.6, at(knock(1400, 0.04, rng, 0.8) * 0.4, 0.03))
    swing = creak(0.9, rng, 150, 240, 0.5)
    thump = knock(110, 0.25, rng, 0.2) * 0.5
    return room(mix(latch, at(swing * 0.8, 0.12), at(thump, 0.95)))


def door_close(rng):
    """A short creak and the door falls into its frame: a dull thud, the latch."""
    swing = creak(0.35, rng, 220, 160, 0.4)
    thud = mix(knock(85, 0.35, rng, 0.3),
               0.4 * lowpass(noise(int(RATE * 0.3), rng), 300) * env(secs(0.3), 0.002, 0.06))
    latch = knock(2100, 0.04, rng, 0.9) * 0.5
    return room(mix(swing * 0.6, at(thud, 0.32), at(latch, 0.36)))


def door_knock(rng):
    """Three knocks on the door, knuckles on wet wood: not quite even, the last one softer."""
    times = [0.0, 0.24 + rng.uniform(-0.02, 0.02), 0.5 + rng.uniform(-0.03, 0.03)]
    hits = [knock(170 * rng.uniform(0.95, 1.05), 0.22, rng, 0.45) * a for a in (1.0, 0.9, 0.7)]
    return room(mix(*[at(h, s) for h, s in zip(hits, times)]), 0.25, 0.5)


def wood_drop(rng):
    """An armful of dry logs set down on the floor: a few hollow knocks, a rattle."""
    parts = []
    for k in range(6):
        f = rng.uniform(180, 520)
        parts.append(at(knock(f, 0.18, rng, rng.uniform(0.3, 0.7)) * rng.uniform(0.5, 1.0), k * 0.06 + rng.uniform(0, 0.04)))
    return room(mix(*parts))


# --- Water and stones -------------------------------------------------------------------


def splash_fall(rng):
    """Falling into the stream: the body hitting the water, a heavy slosh, bubbles rising,
    drips running off afterwards."""
    t = secs(1.6)
    n = len(t)
    hit = lowpass(noise(n, rng), np.geomspace(5000, 600, n)) * env(t, 0.003, 0.18)
    slosh = bandpass(noise(n, rng), 200, 1200) * env(t, 0.06, 0.35) * 0.8
    bubbles = np.zeros(n)
    for _ in range(26):
        start = rng.uniform(0.08, 0.9)
        f = rng.uniform(350, 900)
        tb = secs(0.05)
        blip = sine(f * (1 + 2.5 * tb / 0.05), tb) * env(tb, 0.002, 0.015)
        bubbles = mix(bubbles, at(blip * rng.uniform(0.1, 0.35), start, n / RATE))
    drips = np.zeros(n)
    for _ in range(9):
        tb = secs(0.04)
        drip = sine(rng.uniform(1200, 2200), tb) * env(tb, 0.001, 0.01)
        drips = mix(drips, at(drip * 0.15, rng.uniform(0.7, 1.5), n / RATE))
    sub = sine(55, t) * env(t, 0.005, 0.12) * 0.6
    return outdoors(mix(hit, slosh, bubbles, drips, sub))


def stone_wobble(rng):
    """A stone rocking on another under water: two dull clacks, a slosh."""
    clack = mix(knock(950, 0.06, rng, 0.8) * 0.8, knock(420, 0.1, rng, 0.4) * 0.6)
    clack2 = knock(1100, 0.05, rng, 0.7) * 0.5
    slosh = bandpass(noise(int(RATE * 0.4), rng), 300, 1500) * env(secs(0.4), 0.03, 0.12) * 0.5
    return outdoors(mix(clack, at(clack2, 0.11), at(slosh, 0.02)))


# --- Fire -------------------------------------------------------------------------------


def crackles(n, rng, density, loud=1.0):
    """Random pops and ticks of burning wood, some in short bursts."""
    out = np.zeros(n)
    count = int(density * n / RATE)
    for _ in range(count):
        pos = int(rng.uniform(0, n - 600))
        length = int(rng.uniform(40, 400))
        burst = highpass(noise(length, rng), rng.uniform(1500, 4000))
        burst *= np.exp(-np.arange(length) / (length * 0.25)) * rng.uniform(0.15, 1.0) ** 2 * loud
        out[pos:pos + length] += burst
        if rng.uniform() < 0.2:  # a little cluster
            for k in range(int(rng.integers(2, 5))):
                p2 = pos + int(rng.uniform(300, 2500)) * (k + 1)
                if p2 + length < n:
                    out[p2:p2 + length] += burst * rng.uniform(0.3, 0.7)
    return out


def fire_light(rng):
    """A match struck on the box, it flares; the kindling catches with a soft whoosh and
    the first crackles."""
    scratch_t = secs(0.18)
    scratch = bandpass(noise(len(scratch_t), rng), 2500, 7000) * env(scratch_t, 0.01, 0.06)
    flare_t = secs(0.5)
    flare = bandpass(noise(len(flare_t), rng), 600, 3000) * env(flare_t, 0.005, 0.12) * 0.8
    whoosh_t = secs(1.6)
    sweep = np.geomspace(150, 900, len(whoosh_t))
    whoosh = lowpass(noise(len(whoosh_t), rng), sweep) * np.sin(np.pi * np.clip(whoosh_t / 1.6, 0, 1)) ** 1.5
    first = crackles(int(RATE * 1.6), rng, 14, 0.6)
    return room(mix(scratch, at(flare, 0.15), at(whoosh * 1.4, 0.6), at(first, 0.9)), 0.12)


# --- Animals ----------------------------------------------------------------------------


def voiced(f0, seconds, rng, formants, vibrato=(0.0, 0.0), breath=0.1):
    """A voice: glottal pulses (sawtooth-ish) at pitch contour f0(t), through moving
    formants [(t, [(freq, bw)...]), ...] given as keyframes."""
    n = int(RATE * seconds)
    t = np.arange(n) / RATE
    pitch = f0(t) * (1 + vibrato[1] * np.sin(2 * np.pi * vibrato[0] * t))
    phase = np.cumsum(pitch / RATE) % 1.0
    src = (2 * phase - 1) - 0.4 * np.sin(2 * np.pi * phase * 2)
    src = src + breath * noise(n, rng)
    out = np.zeros(n)
    keys = [k for k, _ in formants]
    for i in range(len(formants[0][1])):
        f = np.interp(t / seconds, keys, [fs[i][0] for _, fs in formants])
        bw = np.interp(t / seconds, keys, [fs[i][1] for _, fs in formants])
        out += bandpass(src, np.maximum(f - bw / 2, 60), f + bw / 2) * (1.0 / (i + 1))
    return out


def cat_meow(rng, variant):
    """Mi-a-u: pitch rises then falls, the mouth opens (formants up) and closes."""
    peak = rng.uniform(680, 820) * (1.0 if variant == 0 else 1.12)
    length = rng.uniform(0.55, 0.75)

    def f0(t):
        return np.interp(t, [0, length * 0.35, length], [peak * 0.75, peak, peak * 0.62])

    formants = [(0.0, [(700, 300), (1700, 400), (3000, 600)]),
                (0.4, [(1100, 400), (2300, 500), (3500, 700)]),
                (1.0, [(600, 300), (1200, 400), (2800, 600)])]
    t = secs(length)
    shape = np.minimum(1.0, t / 0.05) * np.clip((length - t) / 0.15, 0, 1)
    return outdoors(voiced(f0, length, rng, formants, (6, 0.01), 0.05) * shape, 0.12)


def goat_bleat(rng, variant):
    """Mä-ä-äh: a goat's bleat, nasal, with the typical fast tremolo."""
    base = rng.uniform(290, 340) * (1.0 if variant == 0 else 0.86)
    length = rng.uniform(0.7, 0.95)

    def f0(t):
        return np.interp(t, [0, 0.08, length * 0.7, length], [base * 0.9, base * 1.08, base, base * 0.82])

    formants = [(0.0, [(600, 250), (1500, 300), (2600, 500)]),
                (0.2, [(850, 300), (1800, 350), (2700, 500)]),
                (1.0, [(750, 300), (1650, 350), (2600, 500)])]
    t = secs(length)
    tremolo = 1 - 0.55 * (0.5 + 0.5 * np.sin(2 * np.pi * rng.uniform(8.5, 10.5) * t))
    shape = np.minimum(1.0, t / 0.03) * np.clip((length - t) / 0.12, 0, 1)
    return outdoors(voiced(f0, length, rng, formants, (9.5, 0.03), 0.15) * tremolo * shape, 0.1)


def frog_croak(rng, variant):
    """Quaark: a frog on the bank, two or three rough pulses through a nasal throat. Frogs
    come close when one stands still (ADR-042); this is how one notices them."""
    base = rng.uniform(150, 190) * (1.0 if variant == 0 else 1.18)
    parts = []
    for k in range(2 + variant):
        length = rng.uniform(0.11, 0.16)

        def f0(t, b=base):
            return np.interp(t, [0, length], [b * 1.05, b * 0.9])

        formants = [(0.0, [(420, 160), (1100, 260), (2300, 400)]),
                    (1.0, [(360, 160), (950, 240), (2100, 400)])]
        t = secs(length)
        rattle = 1 - 0.6 * (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * rng.uniform(32, 40) * t)))
        shape = np.minimum(1.0, t / 0.01) * np.clip((length - t) / 0.05, 0, 1)
        pulse = voiced(f0, length, rng, formants, (0.0, 0.0), 0.25) * rattle * shape
        parts.append(at(pulse, k * rng.uniform(0.17, 0.22)))
    return outdoors(mix(*parts), 0.12)


def munch(rng):
    """The goat chewing a potato: wet crunches."""
    parts = []
    for k in range(5):
        tb = secs(0.09)
        crunch = bandpass(noise(len(tb), rng), 800, 3500) * env(tb, 0.004, 0.03)
        parts.append(at(crunch * rng.uniform(0.5, 1.0), k * 0.22 + rng.uniform(0, 0.05)))
    return outdoors(mix(*parts))


def cat_meow_muffled(rng):
    """The cat's meow heard through the house door: the same voice, but dull (everything
    above ~1.2 kHz gone) and a little room in it."""
    return room(lowpass(lowpass(cat_meow(rng, 0), 1200), 1200), 0.3, 0.4)


def purr(rng):
    """A cat purring in your lap: low rumble pulsed at ~25 Hz, breathing in and out."""
    seconds = 1.2
    t = secs(seconds)
    n = len(t)
    rumble = fft_band(noise(n, rng), 80, 300)
    pulse = 0.55 + 0.45 * np.sin(2 * np.pi * 25.0 * t)
    breath = np.sin(np.pi * np.clip(t / seconds, 0, 1)) ** 0.8
    return rumble * pulse * breath


# --- Cloth, wood and wings ----------------------------------------------------------------


def cloth(seconds, rng, lo=500, hi=3000, grain=0.6):
    """A rustle of fabric: noise through a band, shaped as irregular little pushes."""
    t = secs(seconds)
    n = len(t)
    body = fft_band(noise(n, rng), lo, hi, 2)
    pushes = 0.5 + 0.5 * np.abs(lowpass(noise(n, rng), 45)) * 8 * grain
    return body * np.minimum(1.0, pushes) * np.sin(np.pi * np.clip(t / seconds, 0, 1)) ** 1.3


def sit(rng):
    """Sitting down on the bench: cloth settling, then the wood takes the weight."""
    thud = knock(110, 0.2, rng, 0.2) * 0.35
    return room(mix(cloth(0.28, rng), at(thud, 0.1)), 0.1, 0.25)


def stand(rng):
    """Getting up: a shorter rustle, the bench lets go with a faint tick."""
    tick = knock(180, 0.08, rng, 0.2) * 0.12
    return room(mix(cloth(0.18, rng, 600, 3200, 0.5), tick), 0.1, 0.25)


def bird_landing(rng, variant):
    """A bird lands: two wing beats (noise 1.5-4 kHz) and a short blackbird call."""
    beats = []
    for k in range(2):
        t = secs(0.06)
        beat = fft_band(noise(len(t), rng), 1500, 4000, 2) * np.sin(np.pi * t / 0.06) ** 1.5
        beats.append(at(beat * (0.8 - 0.25 * k), 0.07 * k))
    call_rng = np.random.default_rng(100 + variant)
    call = make_nature.blackbird(call_rng)[: int(make_nature.RATE * 0.7)]
    call = np.interp(np.arange(int(len(call) * RATE / make_nature.RATE)) / RATE,
                     np.arange(len(call)) / make_nature.RATE, call)
    call = call * np.minimum(1.0, np.arange(len(call)) / (0.02 * RATE))
    call = call * np.clip((len(call) - np.arange(len(call))) / (0.06 * RATE), 0, 1)
    return outdoors(mix(*beats, at(call * 0.5, 0.2)), 0.1)


def drover_call(rng, variant):
    """The drover's shout, dry and short: three hard knocks of a stick on wood. No voice,
    nobody here is meant to be heard as a person yet."""
    parts = []
    for k in range(3):
        f = rng.uniform(180, 260)
        parts.append(at(knock(f, 0.14, rng, 0.6) * (1.0 - 0.12 * k), k * (0.095 + 0.015 * variant)))
    return mix(*parts)[: int(RATE * 0.3)]


# --- The child ----------------------------------------------------------------------------


def child_hum(rng, phrase=MOTIF, unit=0.48, space=None):
    """The child in Elysia humming to itself, mouth closed: the motif that the valley loop and
    Mira's fire play later (Game Bible §35, §46), in the same D dorian. Unlike everything in
    Elysia it is not quite in time and not quite in tune."""
    t0 = 0.2
    times = [0.0]
    pitches = []
    for deg, eighths in phrase:
        f = midi_hz(degree(62, DORIAN, deg)) * rng.uniform(0.99, 1.01)
        length = eighths * unit * rng.uniform(0.9, 1.18)
        times += [t0, t0 + length - 0.07]
        pitches += [f, f]
        t0 += length
    total = t0 + 0.45
    times.append(total)
    pitches = [pitches[0] * 0.96] + pitches + [pitches[-1] * 0.93]

    def f0(t):
        return np.interp(t, times, pitches)

    hum = [(320, 200), (950, 260), (2500, 450)]
    t = secs(total)
    # closed lips: mostly the fundamental (a soft sine), a little voice texture on top
    pitch = f0(t) * (1 + 0.007 * np.sin(2 * np.pi * 5.0 * t))
    body = np.sin(2 * np.pi * np.cumsum(pitch) / RATE)
    texture = voiced(f0, total, rng, [(0.0, hum), (1.0, hum)], (5.0, 0.007), 0.05)
    sig = body * 0.7 + texture / (np.max(np.abs(texture)) + 1e-9) * 0.3
    # a little louder on the long notes, the breath fading at the end
    swell = 0.8 + 0.2 * np.interp(t, times, [0.0] + [0.0, 1.0] * len(phrase) + [0.0])
    shape = np.minimum(1.0, t / 0.15) * np.clip((total - t) / 0.5, 0, 1)
    out = lowpass(sig * swell * shape, 1800)
    return outdoors(out, 0.14) if space is None else space(out)


# --- The hermit ---------------------------------------------------------------------------

# D4, the key of the valley (D dorian): the degrees are those of the child's hum, one note family
HERMIT_ROOT = 62
# His tune: the motif (3-5-6-5-3-2), a breath, the end of the answer (3-2-1), so it comes home.
# (degree, eighths); degree 0 is a breath. Together about 7.9 s with HERMIT_UNIT.
HERMIT_TUNE = [(3, 1), (5, 1), (6, 2), (5, 1), (3, 1), (2, 2), (0, 1.5), (3, 1), (2, 1), (1, 3)]
HERMIT_UNIT = 0.45  # seconds per eighth: slower than the child (0.48 for the motif, but he holds longer)


def flute_note(freq, seconds, rng, vibrato=0.0, breath=0.05):
    """One note of a wooden flute: nearly a sine (a hollow second and a faint third and fourth
    partial), breath noise that swells with the tone and a small chiff at the start. The pitch
    scoops up from a hair under, drifts a little (about two cents) and only the long notes get a
    vibrato, late and shallow. `breath` is the noise level against the tone."""
    n = int(RATE * seconds)
    t = np.arange(n) / RATE
    scoop = 2 ** (-0.30 / 12 * np.exp(-t / 0.05))
    knots = np.linspace(0, seconds, max(int(seconds / 0.4), 1) + 1)
    drift = np.interp(t, knots, rng.normal(0, 0.0010, len(knots)))
    swing = vibrato * 0.0045 * np.clip((t - 0.3) / 0.4, 0, 1) * np.sin(2 * np.pi * rng.uniform(4.8, 5.4) * t)
    phase = 2 * np.pi * np.cumsum(freq * scoop * (1 + drift + swing)) / RATE
    tone = sum(a * np.sin(k * phase) for k, a in ((1, 1.0), (2, 0.30), (3, 0.10), (4, 0.03)))
    attack = np.minimum(1.0, t / 0.05)
    shape = np.sin(0.5 * np.pi * attack) ** 2 * np.clip((seconds - t) / 0.12, 0, 1)
    shape = shape * (1 + 0.04 * np.sin(2 * np.pi * rng.uniform(0.6, 1.1) * t + rng.uniform(0, 6.28)))
    air = fft_band(noise(n, rng), 1200, 4200, 2)
    air = air / (np.std(air) + 1e-9) * breath * np.std(tone)
    chiff = air * np.exp(-t / 0.035) * 2.2
    return tone * shape + air * shape + chiff * attack


def hermit_flute(rng, unit=HERMIT_UNIT, space=None):
    """The hermit's flute (Act III, W3): his tune once through, slow and a little uneven, in the
    small wooden room of the hut. Notes overlap a hair (legato), the last one is held and dies.
    Not a loop; no pitch spread when it is played (AudioDirector.sfx(..., 1.0)): a tune stays a tune."""
    pos = 0.4
    parts = []
    for deg, eighths in HERMIT_TUNE:
        length = eighths * unit * rng.uniform(0.96, 1.06)
        if deg > 0:
            f = midi_hz(degree(HERMIT_ROOT, DORIAN, deg)) * rng.uniform(0.996, 1.004)
            held = length + 0.06 + (0.35 if eighths >= 3 else 0.0)
            note = flute_note(f, held, rng, vibrato=1.0 if eighths >= 2 else 0.0)
            parts.append(at(note * rng.uniform(0.86, 1.0), pos + rng.normal(0, 0.012)))
        pos += length
    dry = mix(*parts)
    return room(dry, 0.22, 0.40) if space is None else space(dry)


# --- Lio -----------------------------------------------------------------------------------

# Lio plays in the street (Act IV, S2): a small lute, plucked with the thumb, in the key of the
# valley (D dorian) and cheerful rather than glossy. The rising figure 3-5-6-8 is what the ear
# can follow: he sets in with it twice (the first time he stops the third note before it can
# ring), then the tune goes round, the high note of the first round is pulled somewhere else
# (sharp, a bend that does not get back) and the phrase goes on as if nothing had happened; a
# second round, where the high note sits, and a cadence (3-2-1) bring it home.
LIO_ROOT = 62  # D4, as in the hermit's tune
LIO_UNIT = 0.30  # seconds per eighth: brisker than the child (0.48) and the hermit (0.45)
# (degree, eighths); degrees above 7 continue upwards (8 is the D above the root). Together
# about 7.9 s with LIO_UNIT, a breath between the rounds and a held end.
LIO_TUNE = [(3, 1), (5, 1), (6, 1), (8, 2), (6, 1), (5, 1), (3, 2),
            (3, 1), (5, 1), (6, 1), (8, 1), (9, 2), (8, 1), (6, 1), (5, 2),
            (3, 1), (2, 1), (1, 4)]
LIO_MISS = 3  # the note of LIO_TUNE that gets away
LIO_BREATH = 7  # the note after which he takes a breath (the second round)
LIO_END = len(LIO_TUNE) - 1
# The bass strings: (index of the melody note it sounds with, MIDI note, seconds after it).
LIO_BASS = [(0, 50, -0.10), (4, 45, 0.0), (6, 50, 0.0), (11, 43, 0.0), (14, 45, 0.0),
            (15, 50, 0.0), (17, 50, 0.0), (17, 57, 0.09)]


def lute_note(freq, seconds, rng, velocity=0.85, tau=0.95, bend=None, cut=None):
    """One note of a small gut-strung lute: a plucked string (partials with a thumb's comb of
    missing ones, the high ones dying first, a hair of inharmonicity), two strings of a course
    a few cents apart so that the note shimmers slowly, a chiff of the thumb and the knock of
    the wooden body at the start. `tau` is how long the fundamental rings; `bend` is a function
    of time (cents) for a string that is pulled; `cut` stops the string with the hand after that
    many seconds. The peak of the first moments is `velocity`."""
    n = int(RATE * seconds)
    t = np.arange(n) / RATE
    base = freq if bend is None else freq * 2 ** (bend(t) / 1200)
    place = rng.uniform(0.15, 0.21)  # where along the string the thumb plucks
    bright = 0.40 + 0.60 * velocity
    out = np.zeros(n)
    for side in (-1, 1):
        spread = 1 + side * rng.uniform(0.0005, 0.0012)
        for k in range(1, 15):
            ratio = k * np.sqrt(1 + 0.00015 * k * k)
            if np.max(base) * ratio * spread > 9000:
                break
            amp = abs(np.sin(np.pi * k * place)) / k**1.1 * bright ** (k - 1)
            hz_k = np.broadcast_to(base * ratio * spread, (n,))
            phase = 2 * np.pi * np.cumsum(hz_k) / RATE + rng.uniform(0, 2 * np.pi)
            out += amp * np.exp(-t * (1 + 0.55 * (k - 1)) / tau) * np.sin(phase)
    out *= np.minimum(1.0, t / 0.002)
    out = out / (np.max(np.abs(out[: int(RATE * 0.12)])) + 1e-9)
    m = int(RATE * 0.03)
    tm = np.arange(m) / RATE
    chiff = fft_band(noise(m, rng), 1500, 5500, 2) * np.exp(-tm / 0.004)
    thump = np.sin(2 * np.pi * rng.uniform(170, 210) * tm) * np.exp(-tm / 0.03)
    out[:m] += 0.28 * chiff / (np.max(np.abs(chiff)) + 1e-9) + 0.22 * thump
    if cut is None:
        out *= np.clip((seconds - t) / 0.08, 0, 1)
    else:
        out *= np.where(t > cut, np.exp(-(t - cut) / 0.012), 1.0)
    return out * velocity


def lio_street(rng, unit=LIO_UNIT, space=None):
    """Lio's street music (Act IV, S2): see LIO_TUNE. Not a loop; no pitch spread when it is
    played (AudioDirector.sfx(..., 1.0)): a tune stays a tune, and the one wrong note is its own."""

    def pitch(deg):
        return midi_hz(degree(LIO_ROOT, DORIAN, deg)) * rng.uniform(0.998, 1.002)

    parts = []
    # the first attempt: two notes, then the third is stopped before it can ring
    for when, deg, vel, cut in ((0.35, 3, 0.78, None), (0.68, 5, 0.80, None), (1.03, 6, 0.70, 0.08)):
        note = lute_note(pitch(deg), 0.5 if cut else 2.4, rng, vel, cut=cut)
        parts.append(at(note, when + rng.normal(0, 0.008)))
    # a knuckle on the wood: again, from the top
    parts.append(at(knock(190, 0.12, rng, 0.2) * 0.10, 1.62))
    # the second attempt carries through
    pos = 2.20
    onsets = []
    for i, (deg, eighths) in enumerate(LIO_TUNE):
        stretch = 1.0
        if i in (LIO_MISS + 1, LIO_MISS + 2):
            stretch = 0.93  # on he goes, a little quicker
        elif i == LIO_END - 1:
            stretch = 1.15  # the cadence settles
        if i == LIO_BREATH:
            pos += 0.38
        onsets.append(pos)
        length = eighths * unit * stretch * rng.uniform(0.97, 1.04)
        vel = rng.uniform(0.76, 0.92)
        if i == LIO_MISS:
            # meant to be the high D: lands a semitone sharp and is pulled half-way back
            def pulled(t):
                return 105 - 55 * np.clip(t / 0.45, 0, 1) + 5 * np.sin(2 * np.pi * 5.5 * t)

            note = lute_note(pitch(deg), 2.4, rng, 0.95, bend=pulled)
        else:
            note = lute_note(pitch(deg), 3.4 if i == LIO_END else 2.4, rng, vel)
        parts.append(at(note, pos + rng.normal(0, 0.010)))
        pos += length
    for index, midi, late in LIO_BASS:
        note = lute_note(midi_hz(midi) * rng.uniform(0.998, 1.002), 3.0, rng, 0.62, tau=1.5)
        parts.append(at(note, onsets[index] + late + rng.normal(0, 0.008)))
    dry = mix(*parts)
    dry = mix(dry, 0.3 * fft_band(dry, 110, 320, 2))  # the wooden body
    return reverb(dry, 0.5, 0.18, seed=19, bright=3800) if space is None else space(dry)


# --- Tess ------------------------------------------------------------------------------------

# Tess whistles while she measures (Act IV, S4): to herself, between the work, not for anyone. Not
# the valley's D dorian but F mixolydian, high (F5 is the root, a whistle lives between 600 and
# 1300 Hz), and a line that only goes down: from the D above, in two sighs, the second one
# leaves its last note a third of a semitone low and does not mind, then a trill (G and A,
# nine turns) and the root, held, that sags at the end as a breath does.
TESS_ROOT = 77  # F5


def workshop(x):
    """The workshop: wood, sawdust and tools, so a dry room. A pure tone meets a random room as a
    room mode, a note at one pitch comes out several dB louder than its neighbour; the seed was
    picked (of 200) for the flattest response on the notes of the tune, and the tail is thin."""
    return reverb(x, 0.34, 0.14, seed=42, bright=2800)
# (semitones over the root, units, cents off (0: a few cents at random), a rest after in units);
# the trill and the last note are added in tess_whistle.
TESS_TUNE = [(9, 1.5, 0, 0.0), (7, 0.5, 0, 0.0), (5, 1.0, 0, 0.0), (4, 1.5, 0, 0.0), (2, 1.5, 0, 1.6),
             (5, 1.0, 0, 0.0), (4, 1.0, 0, 0.0), (2, 1.5, -38, 0.0)]
TESS_UNIT = 0.42  # seconds per unit
TESS_TRILL = (2, 4)  # the two notes of the trill (semitones over the root)
TESS_TURNS = 9  # notes of the trill (it begins on the lower one)
TESS_TURN = 0.113  # seconds per note of the trill


def tess_whistle(rng, unit=TESS_UNIT, space=None, tune=None, root=None, turns=None):
    """Tess's whistling (Act IV, S4): see TESS_TUNE. One breath, one oscillator: the pitch is a
    curve (notes slide into each other, a note after a rest is scooped up from a hair under, the
    long ones carry a shallow late vibrato, the last one sags), the tone is nearly a sine with a
    faint second partial, and the air is noise around the tone (it follows the pitch) and a hiss
    above it that comes with the start of a note. Not a loop; no pitch spread when it is played
    (AudioDirector.sfx(..., 1.0)): a tune stays a tune, and the low note is its own."""
    tune = TESS_TUNE if tune is None else tune
    root = TESS_ROOT if root is None else root
    turns = TESS_TURNS if turns is None else turns
    notes = []  # (start, end, semitones, cents off, after a rest)
    pos = 0.35
    after_rest = True
    for semis, units, off, rest in tune:
        length = units * unit * rng.uniform(0.97, 1.05)
        if off == 0:
            off = float(np.clip(rng.normal(0, 6), -11, 11))  # a whistle is never quite on the note
        notes.append((pos, pos + length, semis, off, after_rest))
        pos += length + rest * unit
        after_rest = rest > 0
    for k in range(turns):
        length = TESS_TURN * rng.uniform(0.94, 1.06)
        notes.append((pos, pos + length, TESS_TRILL[k % 2], float(rng.normal(-8, 4)), False))
        pos += length
    final = (pos, pos + 1.5, 0, -4.0, False)  # the root, held and let go
    notes.append(final)
    total = final[1] + 0.12

    # the pitch curve in cents over the root, built from breakpoints: (time, cents)
    knots = []
    for i, (s, e, semis, off, rested) in enumerate(notes):
        cents = 100.0 * semis + off
        glide = 0.018 if i >= len(tune) and i < len(notes) - 1 else 0.06
        if rested:
            knots += [(s, cents - 45), (s + 0.09, cents)]  # scooped up from under
        else:
            knots += [(s + glide, cents)]
        knots += [(e - 0.02, cents)] if i < len(notes) - 1 else [(e - 0.60, cents), (e, cents - 130)]
    ts = np.array([k[0] for k in knots])
    cs = np.array([k[1] for k in knots])
    order = np.argsort(ts, kind="stable")
    t = np.arange(int(RATE * total)) / RATE
    cents = np.interp(t, ts[order], cs[order])
    # long notes carry a late, shallow vibrato; the pitch wanders a few cents on its own
    depth = np.zeros_like(t)
    for s, e, semis, off, rested in notes:
        if e - s >= 0.8:
            ramp = np.interp(t, [s, s + 0.35, s + 0.75, e - 0.10, e], [0, 0, 1, 1, 0])
            depth = np.maximum(depth, ramp)
    cents = cents + depth * 11 * np.sin(2 * np.pi * rng.uniform(5.0, 5.6) * t)
    wander_t = np.linspace(0, total, int(total / 0.4) + 2)
    cents = cents + np.interp(t, wander_t, rng.normal(0, 3.0, len(wander_t)))
    smooth = int(RATE * 0.012)
    cents = np.convolve(np.pad(cents, smooth, mode="edge"), np.ones(smooth) / smooth, mode="same")[smooth:-smooth]
    freq = midi_hz(root) * 2 ** (cents / 1200)
    phase = 2 * np.pi * np.cumsum(freq) / RATE

    # the breath: up quickly, a little swell, down; a rest is silence. Between the turns of the
    # trill the breath dips but does not stop.
    breaks = [(0.0, 0.0)]
    for i, (s, e, semis, off, rested) in enumerate(notes):
        trill = len(tune) <= i < len(notes) - 1
        level = rng.uniform(0.86, 1.0) if not trill else 0.80 + 0.12 * np.sin(np.pi * (i - len(tune) + 0.5) / turns)
        last = i == len(notes) - 1
        next_rest = (not last) and i + 1 < len(notes) and notes[i + 1][0] - e > 0.2
        if rested or i == 0:
            breaks += [(s - 0.03, 0.0), (s + 0.045, level)]
        elif trill:
            breaks += [(s + 0.006, level * 0.80), (s + 0.04, level)]
        else:
            breaks += [(s + 0.02, level * 0.72), (s + 0.07, level)]  # a soft dip where one note takes the next
        if last:
            breaks += [(e - 0.70, level * 0.9), (e - 0.05, level * 0.25), (e, 0.0)]
        elif next_rest:
            breaks += [(e - 0.12, level * 0.9), (e + 0.03, 0.0)]
        else:
            breaks += [(e - 0.03, level)]
    breaks.append((total, 0.0))
    bt = np.array([b[0] for b in breaks])
    bv = np.array([b[1] for b in breaks])
    order = np.argsort(bt, kind="stable")
    amp = np.interp(t, bt[order], bv[order])
    amp = amp * (1 + 0.04 * np.sin(2 * np.pi * 0.7 * t + rng.uniform(0, 6.28)))

    tone = np.sin(phase) + 0.045 * np.sin(2 * phase + 0.7) + 0.012 * np.sin(3 * phase + 1.9)
    # air around the tone: low noise carried up to the pitch by the oscillator, so it follows it
    carrier = fft_band(noise(len(t), rng), 20, 240, 2)
    carrier = carrier / (np.std(carrier) + 1e-9)
    near = carrier * np.sin(phase + 0.4) * 1.4
    hiss = fft_band(noise(len(t), rng), 2200, 6500, 2)
    hiss = hiss / (np.std(hiss) + 1e-9)
    sig_std = float(np.std(tone * amp)) + 1e-9
    breath = amp**0.8
    puff = np.zeros_like(t)
    for s, e, semis, off, rested in notes:
        if rested:
            m = (t >= s - 0.02) & (t < s + 0.12)
            puff[m] = np.exp(-(t[m] - (s - 0.02)) / 0.03)
    out = tone * amp + sig_std * (0.085 * near * breath + 0.020 * hiss * breath + 0.060 * hiss * puff)
    out = out * np.minimum(1.0, t / 0.01)
    return workshop(out) if space is None else space(out)


# --- The concert ---------------------------------------------------------------------------

# Lio's worst concert in the world (Act IV, S6). The same lute, the same key as in the street
# (D dorian, D4 is degree 1), but a tune that can be sung and a string less: the lowest courses
# are gone after the snap, so the lute has no note below G3 and no root under the chords until
# the crowd comes in, a D3 hummed by whoever stands there. It goes wrong first (see
# lio_concert) and is beautiful in the end. All in 6/8: two bars to the verse, two to the
# refrain, an eighth is CONCERT_UNIT seconds.
CONCERT_UNIT = 0.24
CONCERT_LOW = 55  # G3: the lowest note the lute still has
# (degree, eighths) per bar; degrees as in LIO_TUNE (1 = D4, 8 = D5)
CONCERT_VERSE = [[(1, 1), (3, 1), (5, 1), (6, 1), (5, 1), (3, 1)],
                 [(2, 1), (3, 1), (5, 1), (3, 1), (2, 2)]]
# The refrain: six tones, long-short-long, A A B | A F D. It lands on the root.
CONCERT_REFRAIN = [[(5, 2), (5, 1), (6, 3)],
                   [(5, 2), (3, 1), (1, 3)]]
# The chord under each bar: (MIDI of the low note on the first eighth, MIDI on the fourth)
CONCERT_BASS = {"verse": [(57, 62), (57, 64)], "refrain": [(55, 62), (57, 62)]}
CONCERT_START = {"first": 0.35, "verse": 3.05, "refrain_wrong": 5.93, "refrain_right": 9.50, "crowd": 13.00}
CONCERT_SECONDS = 19.2
CONCERT_CHORD_SEED = 46
CROWD_LEVEL = 0.07  # one voice against a lute note of 1.0 (the voices add up, and the crowd is meant to be soft)


def formant_filter(x, formants, floor=0.12):
    """A vowel for a whole signal: the source spectrum through resonators in parallel, one per
    formant (frequency, bandwidth, height of its peak), plus a low floor for the voice's
    fundamental. Zero phase and static, as a held vowel is; the pitch of the source may move."""
    n = len(x)
    f = np.fft.rfftfreq(2 * n, 1.0 / RATE)
    gain = floor / np.sqrt(1 + (f / 350.0) ** 2)
    for centre, bandwidth, height in formants:
        q = centre / bandwidth
        gain = gain + height / q * centre**2 / np.sqrt((centre**2 - f**2) ** 2 + (centre * f / q) ** 2)
    return np.fft.irfft(np.fft.rfft(x, 2 * n) * gain, 2 * n)[:n]


# open "o" (men, women): first, second and third formant, each with the height of its peak
HUM_O_MEN = [(430, 90, 1.0), (780, 120, 0.6), (2700, 300, 0.2)]
HUM_O_WOMEN = [(500, 100, 1.0), (900, 140, 0.6), (3000, 330, 0.2)]


def hum_voice(notes, seconds, rng, women=False, cents_sd=10.0, vibrato=9.0, breathy=0.05, level=1.0):
    """One person humming an open "o" along a tune. `notes` is a list of (start, end, hz); the
    voice slides into each note over ~70 ms, is a little off (`cents_sd` per note and a slow
    wander), the vibrato of the long notes comes late and shallow (`vibrato` cents), and the
    breath dips a hair between two notes. The source is a sum of harmonics with the roll-off of
    a relaxed voice, the vowel is formant_filter."""
    n = int(RATE * seconds)
    t = np.arange(n) / RATE
    knots_t = [0.0]
    amp_t, amp_v = [0.0], [0.0]
    pitch = [notes[0][2]]
    for i, (s, e, hz) in enumerate(notes):
        off = float(np.clip(rng.normal(0, cents_sd), -2.4 * cents_sd, 2.4 * cents_sd))
        hz_i = hz * 2 ** (off / 1200)
        knots_t += [max(s, knots_t[-1] + 0.001), e]
        pitch += [hz_i, hz_i]
        nxt = notes[i + 1][0] if i + 1 < len(notes) else None
        joined = nxt is not None and nxt - e < 0.05
        amp_t += [s - 0.03, s + 0.07, e - 0.05, e + (0.02 if joined else 0.18)]
        amp_v += [0.0, 1.0, 0.92, 0.55 if joined else 0.0]
    knots_t = np.array(knots_t)
    f0 = np.interp(t, knots_t, np.array(pitch))
    # a slide is not a step: smooth the pitch over ~60 ms
    k = int(RATE * 0.06)
    f0 = np.convolve(np.pad(f0, k, mode="edge"), np.ones(k) / k, mode="same")[k:-k]
    wander = np.interp(t, np.linspace(0, seconds, int(seconds / 0.5) + 2), rng.normal(0, 4.0, int(seconds / 0.5) + 2))
    # vibrato grows over the first 0.4 s of every note
    swell = np.zeros(n)
    for s, e, hz in notes:
        swell = np.maximum(swell, np.interp(t, [s, s + 0.35, s + 0.6, e, e + 0.1], [0, 0, 1, 1, 0]))
    swing = vibrato * swell * np.sin(2 * np.pi * rng.uniform(4.6, 5.6) * t + rng.uniform(0, 6.28))
    f0 = f0 * 2 ** ((wander + swing) / 1200)
    phase = 2 * np.pi * np.cumsum(f0) / RATE + rng.uniform(0, 6.28)
    top = 5500.0
    src = np.zeros(n)
    for h in range(1, 48):
        if h * float(np.max(f0)) > top:
            break
        src += np.sin(h * phase + rng.uniform(0, 6.28)) / h
    src = src + breathy * noise(n, rng) * 2.0
    voice = formant_filter(src, HUM_O_WOMEN if women else HUM_O_MEN)
    amp = np.interp(t, amp_t, amp_v)
    amp = amp * (1 + 0.05 * np.sin(2 * np.pi * rng.uniform(0.5, 1.2) * t + rng.uniform(0, 6.28)))
    out = voice * amp
    # a hummed note is about as loud on a low pitch as on a high one: level the voice (partly),
    # so that the D3 under the chord is not lost to the formants
    smooth = int(RATE * 0.3)
    cum = np.concatenate([[0.0], np.cumsum(np.pad(out**2, smooth // 2, mode="edge"))])
    env_now = np.sqrt((cum[smooth:smooth + n] - cum[:n]) / smooth) + 1e-4
    out = out / env_now**0.8
    active = amp > 0.5
    return out / (np.sqrt(np.mean(out[active] ** 2)) + 1e-9) * level


def _concert_notes(start, bars, shift_octave=0):
    """Absolute (start, end, hz) of the tones of `bars` from `start`, shifted by octaves."""
    out = []
    pos = start
    for bar in bars:
        for deg, eighths in bar:
            length = eighths * CONCERT_UNIT
            out.append((pos, pos + length, midi_hz(degree(LIO_ROOT, DORIAN, deg)) * 2**shift_octave))
            pos += length
    return out


def lio_concert(rng, parts_out=None, log=None):
    """Lio's concert (Act IV, S6), about 19 s, not a loop; no pitch spread when it is played
    (AudioDirector.sfx(..., 1.0)): a tune stays a tune.

    - 0.35 to 2.4 s, the first try: the tune starts, two entries come late (the low note, the A),
      a note lands a semitone over its place (B flat for B), he goes on, the last one is stopped
      with the hand: a knuckle on the wood, again from the top.
    - 3.05 s, the second try: the verse carries through, then the refrain, which does not land
      (the last tone is an E, late, and cut short); a pause, two taps of the foot.
    - 9.5 s, the refrain again, and this time the last tone is the D, held.
    - 12.3 s, one voice joins on the D; from 13.0 s, the last six seconds, the crowd hums the
      refrain (open "o", men an octave under the women, nobody quite together), the lute plays
      along and the last tone opens into a long chord: the crowd stands on the root the lute
      lost (D3), a few hold the A and the F instead of going down to the D.
    `parts_out` (a dict) gets the lute and the crowd separately, `log` (a list) every lute note
    as (seconds, Hz, label), so the tune can be checked against the notes written here."""
    u = CONCERT_UNIT
    log = [] if log is None else log
    lute = []
    wood = []  # knuckles and the foot on the stage: a hand over the strings does not mute these
    tune_only = []  # the notes of the tune alone, for the check

    def hz(deg=None, midi=None):
        m = degree(LIO_ROOT, DORIAN, deg) if midi is None else midi
        return midi_hz(m) * rng.uniform(0.998, 1.002)

    def pluck(freq, when, seconds, vel, label, **kw):
        note = at(lute_note(freq, seconds, rng, vel, **kw), when)
        lute.append(note)
        if label in ("melody", "late_melody", "wrong", "stopped", "wrong_landing", "landing"):
            tune_only.append(note)
        log.append((when, freq, label))

    def bass(midi, when, vel=0.58, label="bass", seconds=2.0):
        assert midi >= CONCERT_LOW
        pluck(hz(midi=midi), when + rng.normal(0, 0.008), seconds, vel, label, tau=1.3)

    # --- the first try, written out: the grid is T + 0.24 k ---
    T = CONCERT_START["first"]
    pluck(hz(1), T, 1.6, 0.78, "melody")  # D
    pluck(hz(3), T + u, 1.6, 0.80, "melody")  # F
    bass(57, T + 0.20 + 0.22, 0.5, "late_bass")  # the A3 that should have come with the D
    pluck(hz(5), T + 2 * u + 0.19, 1.6, 0.74, "late_melody")  # the A, late
    pluck(midi_hz(70) * rng.uniform(0.999, 1.001), T + 3 * u + 0.17, 1.5, 0.86, "wrong")  # B flat for B
    pluck(hz(5), T + 4 * u + 0.20, 1.5, 0.76, "melody")  # A
    pluck(hz(3), T + 5 * u + 0.20, 0.5, 0.70, "stopped", cut=0.05)  # F, stopped with the hand
    wood.append(at(knock(190, 0.12, rng, 0.2) * 0.10, 2.38))
    wood.append(at(knock(210, 0.10, rng, 0.2) * 0.06, 2.72))

    def play_bars(bars, start, bass_key, ornament=False, wrong_end=False, melody_vel=(0.76, 0.92)):
        pos = start
        for b, bar in enumerate(bars):
            low, high = CONCERT_BASS[bass_key][b]
            bass(low, pos, 0.60)
            bass(high, pos + 3 * u, 0.50)
            if ornament:  # a third string, on the way
                bass(low + 12 if low + 12 <= 69 else 69, pos + 5 * u, 0.36, "ornament", 1.2)
            at_eighth = pos
            for i, (deg, eighths) in enumerate(bar):
                last = bass_key == "refrain" and b == 1 and i == 2
                when = at_eighth + rng.normal(0, 0.010)
                vel = rng.uniform(*melody_vel)
                if last and wrong_end:
                    pluck(hz(2), when + 0.17, 0.5, 0.84, "wrong_landing", cut=0.28)
                elif last:
                    pluck(hz(deg), when, 3.2, 0.92, "landing")
                else:
                    pluck(hz(deg), when, 2.0 if eighths > 1 else 1.7, vel, "melody")
                at_eighth += eighths * u
            pos += 6 * u

    play_bars(CONCERT_VERSE, CONCERT_START["verse"], "verse")
    play_bars(CONCERT_REFRAIN, CONCERT_START["refrain_wrong"], "refrain", wrong_end=True)
    # two taps of the foot to count in, the same beat as the unit
    for k, tap in enumerate((CONCERT_START["refrain_right"] - 2 * u, CONCERT_START["refrain_right"] - u)):
        wood.append(at(knock(98, 0.18, rng, 0.1) * (0.22 - 0.04 * k), tap))
    play_bars(CONCERT_REFRAIN, CONCERT_START["refrain_right"], "refrain", ornament=True, melody_vel=(0.82, 0.94))
    # the crowd's round: the lute carries the chords and doubles the tune, softer
    round_start = CONCERT_START["crowd"]
    play_bars([CONCERT_REFRAIN[0]], round_start, "refrain", ornament=True, melody_vel=(0.62, 0.74))
    # last bar of the round, the root is written by hand: the landing opens into the chord
    pos = round_start + 6 * u
    bass(57, pos, 0.60)
    bass(62, pos + 3 * u, 0.50)
    pluck(hz(5), pos + rng.normal(0, 0.008), 1.7, 0.70, "melody")
    pluck(hz(3), pos + 2 * u + rng.normal(0, 0.008), 1.7, 0.68, "melody")
    chord_at = pos + 3 * u
    # the chord: A3 D4 F4 A4 D5, strummed from the bottom, left to ring. Two strings of a course
    # beat against each other slowly and a long chord shows it: which of the five fundamentals
    # comes out loudest is down to the phases, so the strings have their own random stream, the
    # seed picked (of 400) for a chord whose notes stand within about 2 dB of what is written
    chord_rng = np.random.default_rng(CONCERT_CHORD_SEED)
    for k, (midi, vel) in enumerate(((57, 0.50), (62, 0.60), (65, 0.38), (69, 0.54), (74, 0.48))):
        freq = midi_hz(midi) * chord_rng.uniform(0.998, 1.002)
        note = at(lute_note(freq, 3.6, chord_rng, vel, tau=2.7), chord_at + 0.030 * k)
        lute.append(note)
        log.append((chord_at + 0.030 * k, freq, "chord"))

    strings = mix(*lute)
    # the palm on the strings: after the stopped F of the first try and after the E that did not
    # land, all the strings stop at once (12 ms), well before the next note
    for stop_at, until in ((1.84, 3.00), (8.58, 9.45)):
        a, b = int(RATE * stop_at), int(RATE * until)
        gain = np.ones(len(strings))
        gain[a:b] = 0.0
        ramp = int(RATE * 0.012)
        gain[a - ramp:a] = np.linspace(1.0, 0.0, ramp)
        strings = strings * gain
    dry = mix(strings, *wood)
    dry = mix(dry, 0.18 * fft_band(strings, 110, 320, 2))  # the wooden body, a little less than in the street
    # --- the crowd ---
    men = _concert_notes(round_start, CONCERT_REFRAIN, -1)
    women = _concert_notes(round_start, CONCERT_REFRAIN, 0)
    # nobody holds exactly together: each voice has its own entry shift (30 ms) and its own breath
    total = CONCERT_SECONDS
    voices = []
    plan = [
        # (women, notes, level, entry shift, holds)
        (True, women, 1.00, -0.02, "D"),
        (True, women, 0.42, 0.03, "F"),
        (True, women, 0.60, 0.05, "A"),
        (True, women, 0.70, 0.01, "D"),
        (False, men, 1.40, 0.00, "D"),
        (False, men, 1.10, 0.04, "D"),
        (False, men, 0.80, 0.07, "A"),
    ]
    for women_voice, tune, level, shift, hold in plan:
        notes = [(s + shift, e + shift, h) for s, e, h in tune]
        s, e, h = notes[-1]
        e = e + 2.7  # the last tone is held through the chord and let go
        if hold == "F":
            h = tune[-2][2]
        elif hold == "A":
            h = tune[0][2]
        notes[-1] = (s, e, h)
        out = hum_voice(notes, total, rng, women=women_voice, cents_sd=9.0, level=level * CROWD_LEVEL)
        voices.append(out)
    # the first to join, alone, on the D of the second round
    first = [(CONCERT_START["refrain_right"] + 10 * u + 0.1, CONCERT_START["crowd"] + 0.35, midi_hz(62))]
    voices.append(hum_voice(first, total, rng, women=True, cents_sd=8.0, level=CROWD_LEVEL * 0.55))
    crowd = mix(*voices)
    if parts_out is not None:
        parts_out["lute"] = dry
        parts_out["tune"] = mix(*tune_only)
        parts_out["crowd"] = crowd
        parts_out["chord_at"] = chord_at
    wet_lute = reverb(dry, 0.5, 0.18, seed=19, bright=3800)
    wet_crowd = reverb(crowd, 0.7, 0.28, seed=23, bright=3200)
    out = mix(wet_lute, wet_crowd)[: int(RATE * total)]
    fade = int(RATE * 1.5)
    out[-fade:] *= np.cos(np.linspace(0, np.pi / 2, fade)) ** 2
    return out


# --- The string that breaks and the hands that clap ---------------------------------------


def string_snap(rng):
    """A string of Lio's lute breaks (Act IV, S6), about 0.6 s: a hard pluck, 30 ms later the
    "peng" (a crack of the string letting go, a short fall of pitch as the loose end whips, the
    body jolting), and the other strings answering, ringing a little and dying. The string that
    breaks is the D3: no note of it afterwards, in the answer or in the concert."""
    total = 0.64
    n = int(RATE * total)
    t = np.arange(n) / RATE
    # the pluck that does it: hard, bright, a string under tension (a hair sharp)
    pluck = lute_note(midi_hz(50) * 1.012, 0.05, rng, 0.62, tau=0.4, cut=0.034)
    pluck = pluck * np.minimum(1.0, np.arange(len(pluck)) / (0.0012 * RATE))  # the file starts on zero
    snap_at = 0.034
    m = int(RATE * 0.05)
    tm = np.arange(m) / RATE
    crack = fft_band(noise(m, rng), 1800, 9000, 2) * np.exp(-tm / 0.0035)
    crack = crack / (np.max(np.abs(crack)) + 1e-9)
    # the loose end whips: a metallic fall from ~2.2 kHz to ~700 Hz, rattling
    w = int(RATE * 0.16)
    tw = np.arange(w) / RATE
    glide = 700 + 1500 * np.exp(-tw / 0.035)
    whip = np.sin(2 * np.pi * np.cumsum(glide) / RATE) * np.exp(-tw / 0.03)
    whip = whip * (0.6 + 0.4 * np.sin(2 * np.pi * 95 * tw)) * 0.5
    jolt = np.sin(2 * np.pi * rng.uniform(185, 205) * tw) * np.exp(-tw / 0.035) * 0.55
    peng = mix(0.95 * crack, at(0.8 * whip, 0.002), 0.7 * jolt[: len(tm)] if len(jolt) >= len(tm) else jolt)
    # the others answer: the courses that are left, not the one that broke
    answers = []
    for midi, vel, late in ((55, 0.34, 0.004), (57, 0.30, 0.009), (62, 0.30, 0.003), (65, 0.26, 0.013), (69, 0.22, 0.007), (74, 0.16, 0.011)):
        answers.append(at(lute_note(midi_hz(midi) * rng.uniform(0.997, 1.003), 0.55, rng, vel, tau=0.30), snap_at + late))
    buzz = fft_band(noise(n, rng), 2500, 7000, 2) * np.exp(-np.maximum(t - snap_at, 0) / 0.05) * (t > snap_at) * 0.06
    dry = mix(at(pluck, 0.0), at(peng, snap_at), *answers)
    dry = mix(dry, buzz)[:n]
    return outdoors(dry, 0.10)[:n]


def hand_clap(rng, bright=1.0, size=1.0):
    """One pair of hands: a click of the palms (noise 700 Hz to 4.5 kHz, a few ms), the air
    between them ringing a moment (a damped tone around 1.3 kHz), sometimes a flam of two hits
    within 8 ms. `bright` moves the band, `size` the tone."""
    length = int(RATE * 0.12)
    t = np.arange(length) / RATE
    band = fft_band(noise(length, rng), 450 * bright, 3000 * bright, 2)
    body = band * np.exp(-t / 0.0085)
    flam = at(band[: int(RATE * 0.03)] * np.exp(-np.arange(int(RATE * 0.03)) / RATE / 0.006), 0.007 + 0.003 * rng.random())
    ring = np.sin(2 * np.pi * 1300 * size * t) * np.exp(-t / 0.014) * 0.35
    hit = mix(body, 0.6 * flam, ring)[:length]
    return hit / (np.max(np.abs(hit)) + 1e-9)


def crowd_clap(rng):
    """A few hands, about 3 s (Act IV, S6): single claps, never together and never on the beat
    of the song (a dotted quarter is 0.72 s: the beat is at 0.3, 1.02, 1.74, 2.46; the hands are
    a tenth or two before or after it), eight claps in all, never closer than 0.19 s and none within 0.1 s of a beat. Nothing here
    is an applause carpet: between two claps there is always air."""
    total = 3.05
    # (seconds, hand, level): hand 0 is Tess (dry, a bit high), always a little behind the beat
    # and a little more behind each time; hand 1 is someone deeper, hand 2 someone small
    claps = [(0.43, 0, 0.90), (0.95, 1, 0.55), (1.18, 0, 0.80), (1.56, 2, 0.50), (1.93, 0, 0.85),
             (2.17, 1, 0.60), (2.36, 2, 0.45), (2.68, 0, 0.75)]
    parts = []
    for when, hand, level in claps:
        bright, size = ((1.15, 1.0), (0.80, 0.72), (1.0, 1.25))[hand]
        c = hand_clap(rng, bright, size)
        parts.append(at(c * level * rng.uniform(0.9, 1.0), when + rng.normal(0, 0.006), total))
    dry = mix(*parts)
    return outdoors(dry, 0.12)[: int(RATE * total)]


# --- The plant's beat ----------------------------------------------------------------------------

# The beat of the plant (Act V, G5): the levers of the console fall by themselves, three, one,
# two (the order of the probe in G3), and what the keeper had counted for years becomes a
# little figure. A bar is four equal places and the fourth is a rest: three, one, two, (rest),
# three, one, two. Not a march: every click is soft, wood on metal, none is accented, and each
# lever has its own pitch. Under it a quiet, low chord (D, A, D: an open fifth, the lever
# numbers in order, one is the lowest) that each lever brings in with its click and that dies
# away after the last one. The pitches of the clicks are the third partial of the chord's
# tones, so the clicks and the chord are one thing. Dry: the hall is large, but a cloud of
# reverb would turn the click into a room.
MACHINE_BEAT = 0.42  # seconds from one click to the next (and the rest is one as well)
MACHINE_ORDER = (3, 1, 2)  # drei, eins, zwei
MACHINE_TONES = {1: 38, 2: 45, 3: 50}  # MIDI of the chord tone each lever brings in: D2, A2, D3
MACHINE_START = 0.03  # the first click: the scene plays the sound when the first lever falls
MACHINE_FADE = (0.30, 1.0)  # the chord holds this long after the last click, then dies over this long
MACHINE_CHORD = 0.20  # the chord against clicks of about 1.0: under them (the clicks stand about 12 dB over its level)


def lever_klack(freq, rng, level=1.0):
    """One lever falling into its stop: a wooden stick on a metal bar. A damped wooden body at
    `freq`, a short tap of noise, a thin metallic ring (a bar's partials are not harmonic: 1 and
    2.76) and, a few ms behind, the lever settling in its guide, quieter and a little higher.
    Soft: the top is rolled off at 5 kHz."""
    t = secs(0.17)
    body = sine(freq, t) * env(t, 0.0008, 0.022) + 0.35 * sine(freq * 2.3, t) * env(t, 0.0008, 0.012)
    tap = fft_band(noise(len(t), rng), 900, 3200, 2) * env(t, 0.0004, 0.004)
    ring_f = freq * 3.0 * rng.uniform(0.995, 1.005)
    ring = (sine(ring_f, t) * env(t, 0.0006, 0.045) + 0.5 * sine(ring_f * 2.76, t) * env(t, 0.0006, 0.022)) * 0.18
    main = 0.8 * body + 0.55 * tap + ring
    t2 = secs(0.07)
    settle = (0.5 * sine(freq * 1.5, t2) * env(t2, 0.0008, 0.012)
              + 0.35 * fft_band(noise(len(t2), rng), 1200, 3800, 2) * env(t2, 0.0004, 0.003)) * 0.30
    return lowpass(mix(main, at(settle, 0.034 + rng.uniform(-0.003, 0.003))), 5000) * level


def machine_count(rng, beat=MACHINE_BEAT):
    """The beat of the plant, about 3.7 s (Act V, G5): see MACHINE_ORDER. Two bars of three
    clicks and a rest; a click is placed a few ms off its place and differs a little in level,
    as a hand and a spring do."""
    slots = [MACHINE_START + beat * k for k in range(8)]  # the fourth place of each bar is the rest
    clicks = [(slots[k], MACHINE_ORDER[k % 4]) for k in range(8) if k % 4 != 3]
    last = clicks[-1][0]
    total = last + MACHINE_FADE[0] + MACHINE_FADE[1]
    n = int(RATE * total)
    t = np.arange(n) / RATE
    wood = np.zeros(n)
    for when, lever in clicks:
        freq = midi_hz(MACHINE_TONES[lever]) * 3.0
        hit = lever_klack(freq, rng, rng.uniform(0.88, 1.0))
        wood = mix(wood, at(hit, max(when + rng.normal(0, 0.004), 0.0), total)[:n])
    wood = reverb(wood, 0.16, 0.06, seed=23, bright=3200)[:n]

    # the chord: every lever's tone comes in softly with its first click and is struck again
    # (a swell, no new onset) with its second; a second voice a few cents up makes it breathe
    fade_from = last + MACHINE_FADE[0]
    tail = np.where(t < fade_from, 1.0, np.cos(np.clip((t - fade_from) / MACHINE_FADE[1], 0, 1) * np.pi / 2) ** 2)
    chord = np.zeros(n)
    for lever in MACHINE_ORDER:
        f = midi_hz(MACHINE_TONES[lever])
        times = [when for when, k in clicks if k == lever]
        knots_t, knots_v = [0.0], [0.0]
        for i, when in enumerate(times):
            if i == 0:
                knots_t += [when, when + 0.16]
                knots_v += [0.0, 1.0]
            else:
                knots_t += [when - 0.02, when + 0.10, when + 0.40]
                knots_v += [0.80, 1.0, 0.86]
        swell = np.interp(t, knots_t + [total], knots_v + [knots_v[-1]])
        voice = 0.62 * tri(f, t) + 0.38 * sine(f, t) + 0.30 * (tri(f * 1.0035, t) * 0.62 + sine(f * 1.0035, t, 1.1) * 0.38)
        chord += voice * swell * (1.0 + 0.04 * np.sin(2 * np.pi * rng.uniform(0.22, 0.34) * t + rng.uniform(0, 6.28)))
    chord = chord * tail * MACHINE_CHORD
    out = mix(wood, chord)[:n]
    return out * np.minimum(1.0, t / 0.004)  # the file starts on zero



# --- Elysia's song, come home (Act VI, R8) -----------------------------------------------------

# The garden's motif (3-5-6-5-3-2, the bells of the loop in C major) on a music box, played by a
# hand: slow and not quite even; a breath; then the end of the valley's answer (3-2-1 in D dorian,
# the same seven notes as C major, so the song comes home to D) on a soft piano. The perfect loop
# of the garden is the same notes; here somebody plays them, in a room.
HOME_UNIT = 0.46  # seconds per eighth: the loop's eighth is 0.3 s
HOME_END = [(3, 2), (2, 2), (1, 5)]  # degrees of D dorian, lengths in eighths


def elysia_home(rng, unit=HOME_UNIT):
    """Elysia's song come home, about 10 s (Act VI, R8, melody.elysia_home): see HOME_UNIT."""
    parts = []
    t0 = 0.25
    for deg, eighths in MOTIF:
        f = midi_hz(degree(60, MAJOR, deg, 0)) * rng.uniform(0.9985, 1.0015)
        parts.append(at(music_box(f, 2.8, 0.9) * rng.uniform(0.80, 1.0), max(t0 + rng.normal(0, 0.012), 0.0)))
        t0 += eighths * unit * rng.uniform(0.96, 1.07)
    t0 += 0.5  # a breath
    for deg, eighths in HOME_END:
        f = midi_hz(degree(62, DORIAN, deg, 0)) * rng.uniform(0.9985, 1.0015)
        parts.append(at(piano(f, 3.6, rng.uniform(0.5, 0.62), rng) * 2.4, max(t0 + rng.normal(0, 0.014), 0.0)))
        t0 += eighths * unit * rng.uniform(0.96, 1.07)
    total = t0 + 2.4
    out = lowpass(mix(*parts), 5200)
    out = room(out, 0.22, 0.5)[: int(RATE * total)]
    t = np.arange(len(out)) / RATE
    return out * np.minimum(1.0, t / 0.004) * np.clip((total - t) / 0.9, 0.0, 1.0)


# --- The coast (Act VII, M11) ---------------------------------------------------------------------

# Mira whistles when she works and never when she speaks (docs/akt7/REGIONSBRIEFE.md, O14): the same breath and
# the same air as Tess's whistling, outdoors, a root of her own, a tune that wanders and does not trill. Its last
# three notes (E, F, D over the root C) are the answer of the main theme.
MIRA_ROOT = 72  # C5
MIRA_TUNE = [(7, 1.0, 0, 0.0), (9, 0.5, 0, 0.0), (7, 1.0, 0, 0.0), (4, 1.5, 0, 1.4), (5, 1.0, 0, 0.0),
             (4, 1.0, 0, 0.0), (2, 1.5, 0, 0.0)]
MIRA_UNIT = 0.38


def mira_whistle(rng, unit=MIRA_UNIT):
    """Mira's whistling at her boat, about 7 s (Act VII, M11, melody.mira_whistle): see MIRA_TUNE."""
    return tess_whistle(rng, unit, space=lambda x: outdoors(x, 0.12), tune=MIRA_TUNE, root=MIRA_ROOT, turns=0)


# The water's song: waves as the motif. A swell of surf that comes and goes, five times, each one a little slower
# than the one before, and in the wash of the second, third and fourth a note of the garden's motif (3-5-6-5-3 of C
# major, music box) as if the sea were humming it back and forgot the rest. No loop; it is the melody of the
# coast, heard from the head of the pier.
WATER_SWELL = 3.2  # seconds of the first wave


def water_song(rng):
    """The water's song, about 16 s (Act VII, M11, melody.sea_song): see WATER_SWELL."""
    total = 16.0
    n = int(RATE * total)
    t = np.arange(n) / RATE
    surf = fft_band(noise(n, rng), 120, 1800, 2)
    surf = surf / (np.std(surf) + 1e-9)
    amp = np.zeros(n)
    start = 0.4
    length = WATER_SWELL
    for k in range(5):
        rise = length * 0.45
        shape = np.where(t < start, 0.0, np.where(t < start + rise, np.clip((t - start) / rise, 0.0, 1.0) ** 1.6,
                         np.exp(-(t - start - rise) / (length * 0.38))))
        amp += shape * (0.7 + 0.1 * k)
        start += length * 0.92
        length *= 1.08
    parts = [surf * amp * 0.5]
    t0 = 4.1
    for deg, eighths in MOTIF[:5]:
        f = midi_hz(degree(72, MAJOR, deg, 0)) * rng.uniform(0.9985, 1.0015)
        parts.append(at(music_box(f, 3.0, 0.55) * rng.uniform(0.7, 0.9), max(t0 + rng.normal(0, 0.02), 0.0)))
        t0 += eighths * 0.62 * rng.uniform(0.96, 1.07)
    out = lowpass(mix(*parts), 5200)[:n]
    return out * np.minimum(1.0, t / 0.05) * np.clip((total - t) / 1.5, 0.0, 1.0)


# Loudness per group (LUFS, K-weighted), see make_sfx.GROUPS: the Real world's foley sits a
# few dB over the beds (-27 LUFS) so that doors, steps and animals are heard. The door,
# water and stone targets are what their sharp peaks allow under the -1 dBFS ceiling. The plant's beat is clicks
# over a soft chord: at -26 its click peaks (about -8 dBFS) are those of a lever pulled, the chord sits under them.
GROUPS = {"door": -18.0, "knock": -15.0, "water": -15.5, "stone": -18.0, "fire": -16.0,
          "animal": -17.0, "wood": -17.0, "child_hum": -18.0, "house_hum": -20.0, "cat": -17.0, "purr": -20.0,
          "cloth": -18.0, "bird": -16.0, "bark": -17.0, "flute": -20.0, "lute": -20.0, "whistle": -21.0,
          "snap": -17.0, "claps": -21.0, "machine": -26.0, "home_song": -21.0, "coast_whistle": -21.0, "sea_song": -23.0}
LOOPS = set()


def build(only=None):
    rng = np.random.default_rng(29)
    sounds = {
        "door_open": (door_open(rng), "door"),
        "door_close": (door_close(rng), "door"),
        "door_knock": (door_knock(rng), "knock"),
        "wood_drop": (wood_drop(rng), "wood"),
        "splash_fall": (splash_fall(rng), "water"),
        "stone_wobble": (stone_wobble(rng), "stone"),
        "fire_light": (fire_light(rng), "fire"),
        "goat_munch": (munch(rng), "animal"),
    }
    for i in range(2):
        sounds["cat_meow_%d" % i] = (cat_meow(rng, i), "cat")
        sounds["goat_bleat_%d" % i] = (goat_bleat(rng, i), "animal")
    # its own random stream, so the sounds above stay as they were
    hum_rng = np.random.default_rng(31)
    for i in range(2):
        sounds["child_hum_%d" % i] = (child_hum(hum_rng), "child_hum")
    # the song in the house (Act II, B5): its own stream again
    home_rng = np.random.default_rng(43)
    sounds["house_hum_0"] = (child_hum(home_rng, ANSWER, 0.30, lambda x: room(x, 0.25, 0.45)), "house_hum")
    # frogs get their own random stream too (ADR-042)
    frog_rng = np.random.default_rng(37)
    for i in range(2):
        sounds["frog_croak_%d" % i] = (frog_croak(frog_rng, i), "animal")
    # the sounds of the second polish round get their own random stream as well
    new_rng = np.random.default_rng(41)
    sounds["cat_meow_muffled"] = (cat_meow_muffled(new_rng), "cat")
    sounds["purr"] = (purr(new_rng), "purr")
    sounds["sit"] = (sit(new_rng), "cloth")
    sounds["stand"] = (stand(new_rng), "cloth")
    sounds["bird"] = (bird_landing(new_rng, 0), "bird")
    for i in range(3):
        sounds["bark_%d" % i] = (drover_call(new_rng, i), "bark")
    # the hermit's flute (Act III, W3): its own random stream again
    flute_rng = np.random.default_rng(47)
    sounds["hermit_flute_0"] = (hermit_flute(flute_rng), "flute")
    # Lio's lute (Act IV, S2): its own random stream again
    lute_rng = np.random.default_rng(53)
    sounds["lio_street_0"] = (lio_street(lute_rng), "lute")
    # Tess's whistling (Act IV, S4): its own random stream again
    whistle_rng = np.random.default_rng(59)
    sounds["tess_whistle_0"] = (tess_whistle(whistle_rng), "whistle")
    # Lio's worst concert (Act IV, S6): the lute with the crowd, the string that breaks, the hands
    # that clap, each with its own random stream again
    sounds["lio_concert_0"] = (lio_concert(np.random.default_rng(61)), "lute")
    sounds["string_snap_0"] = (string_snap(np.random.default_rng(67)), "snap")
    sounds["crowd_clap_0"] = (crowd_clap(np.random.default_rng(71)), "claps")
    # The beat of the plant (Act V, G5): its own random stream again
    sounds["machine_count_0"] = (machine_count(np.random.default_rng(73)), "machine")
    # Elysia's song come home (Act VI, R8): its own random stream again
    sounds["elysia_home_0"] = (elysia_home(np.random.default_rng(79)), "home_song")
    # Mira's whistling and the water's song (Act VII, M11): their own random streams again
    sounds["mira_whistle_0"] = (mira_whistle(np.random.default_rng(83)), "coast_whistle")
    sounds["sea_song_0"] = (water_song(np.random.default_rng(89)), "sea_song")
    for name, (sig, group) in sounds.items():
        if only and not name.startswith(only):
            continue
        write(name, sig, GROUPS[group], loop=group in LOOPS)
    return sounds


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--only")
    parser.add_argument("--preview")
    args = parser.parse_args()
    built = build(args.only)
    if args.preview:
        preview(built, args.preview)
