#!/usr/bin/env python3
"""Synthesize the Bard and Druid sound effects.   python tools/build_kit_sfx.py <out_dir>      (needs numpy, scipy)
22.05 kHz mono 16-bit WAV, like the other weapon sounds. Replace any file with a real recording, same name."""
import sys
import wave

import numpy as np
from scipy.signal import butter, sosfilt

SR = 22050
rng = np.random.default_rng(7)


def T(s):
    return np.arange(int(SR * s)) / SR


def filt(x, kind, f, order=2):
    return sosfilt(butter(order, np.array(f) / (SR / 2), kind, output="sos"), x)


def noise(s):
    return rng.standard_normal(int(SR * s))


def env(s, a=.004, d=6.0):
    t = T(s)
    return np.minimum(t / a, 1) * np.exp(-d * t)


def pluck(f, s, bright=.5, damp=.996):
    """Karplus-Strong string: a burst of noise circulating in a delay line."""
    n = int(SR * s)
    N = SR / f
    L = int(N)
    fr = N - L
    buf = filt(rng.uniform(-1, 1, L + 1), "low", 1500 + 7500 * bright, 1)
    out = np.zeros(n)
    out[:L + 1] = buf[:min(n, L + 1)]
    for i in range(L + 1, n):
        a = out[i - L] * (1 - fr) + out[i - L - 1] * fr
        b = out[i - L - 1] * (1 - fr) + (out[i - L - 2] if i - L - 2 >= 0 else 0) * fr
        out[i] = damp * (.5 + .22 * bright) * a + damp * (.5 - .22 * bright) * b
    return out


def body(x):
    """Small wooden box resonances."""
    return x + .5 * filt(x, "band", (180, 260)) + .4 * filt(x, "band", (380, 520))


def mix(s, *parts):
    o = np.zeros(int(SR * s))
    for at, x, g in parts:
        i = int(SR * at)
        m = min(len(x), len(o) - i)
        if m > 0:
            o[i:i + m] += x[:m] * g
    return o


def sweep(f0, f1, s, curve=1.0):
    t = T(s)
    f = f0 + (f1 - f0) * (t / s) ** curve
    return np.sin(2 * np.pi * np.cumsum(f) / SR)


def voice(f, s, formants, rough=0.0):
    """Buzzy source through formants, for howls and roars. f: per-sample pitch."""
    ph = np.cumsum(f * (1 + rough * filt(rng.standard_normal(len(f)), "low", 60) * 3)) / SR
    src = 2 * (ph % 1) - 1
    o = sum(g * filt(src, "band", (max(40, c - w), c + w)) for c, w, g in formants)
    return o


def save(out, name, x, peak=.8, tail=.02):
    x = filt(x, "high", 35)
    n = int(SR * tail)
    x[-n:] *= np.linspace(1, 0, n)
    x = np.tanh(x / np.abs(x).max() * 1.4)
    x = x / np.abs(x).max() * peak
    with wave.open("%s/%s.wav" % (out, name), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())
    rms = np.sqrt((x ** 2).mean())
    print("%-14s %.2fs peak %.2f rms %.3f" % (name, len(x) / SR, np.abs(x).max(), rms))


def main():
    out = sys.argv[1]
    A = 220.0
    # ---- bard: everything in A major pentatonic so overlapping sounds stay in key
    save(out, "lute_chord", body(mix(.75, *[(.012 * i, pluck(A * r, .7, .75), .8) for i, r in enumerate((1, 1.5, 2, 2.5, 3))], (0, filt(noise(.02), "high", 2500) * env(.02, .001, 150), .4))))
    save(out, "lute_note", body(mix(.32, (0, pluck(A * 2, .32, .85, .99), 1), (0, filt(noise(.01), "high", 3000), .15))), .7)
    save(out, "lute_burst", mix(.45, (0, sweep(190, 55, .3, .5) * env(.3, .002, 11), 1.0), (0, body(pluck(A, .45, .9)), .7), (.005, body(pluck(A * 1.5, .44, .9)), .6), (0, filt(noise(.18), "band", (900, 5000)) * env(.18, .001, 26), .35)))
    save(out, "bard_step", mix(.22, (0, sweep(150, 70, .1) * env(.1, .001, 32), 1), (0, filt(noise(.03), "high", 2500) * env(.03, .001, 120), .5), (.01, (np.sin(2 * np.pi * 2640 * T(.2)) + .6 * np.sin(2 * np.pi * 3950 * T(.2))) * env(.2, .001, 20), .35)), .7)
    save(out, "bard_charm", mix(.7, *[(.06 * i, np.sin(2 * np.pi * A * 4 * r * T(.4) + 3 * np.sin(2 * np.pi * 6 * T(.4)) * .3) * env(.4, .01, 8), .5) for i, r in enumerate((1, 1.125, 1.25, 1.5, 1.667))], (0, filt(noise(.6), "band", (5000, 9000)) * env(.6, .1, 6), .06)), .6)
    fin = [(.0, r) for r in (.5, 1, 1.5, 2, 2.5, 3)]
    save(out, "bard_finale", mix(1.3, *[(.01 * i, body(pluck(A * r, 1.2, .95, .998)), .7) for i, (_, r) in enumerate(fin)], (0, sweep(130, 40, .6, .6) * env(.6, .002, 6), 1.3), (0, filt(noise(1.1), "high", 3500) * env(1.1, .001, 5), .28), (.12, body(pluck(A * 4, .9, .9)), .5)), .9)
    crowd = np.zeros(int(SR * 1.0))
    for _ in range(26):          # a crowd: many short "hey!" voices at random pitches
        f0 = rng.uniform(130, 330)
        s = rng.uniform(.3, .6)
        t = T(s)
        v = voice(f0 * (1 + .25 * np.sin(np.pi * t / s)), s, [(650, 150, 1), (1700, 250, .6), (2500, 300, .3)], .02) * np.sin(np.pi * t / s) ** .6
        i = int(rng.uniform(0, .3) * SR)
        crowd[i:i + len(v)] += v[:len(crowd) - i]
    claps = mix(1.0, *[(rng.uniform(0, .85), filt(noise(.03), "band", (900, 3500)) * env(.03, .001, 130), rng.uniform(.4, 1)) for _ in range(45)])
    save(out, "bard_cheer", crowd / np.abs(crowd).max() + .5 * claps, .65, .15)
    # ---- druid
    crack = lambda s, lo, hi, k: filt(noise(s), "band", (lo, hi)) * env(s, .001, k)
    creak = mix(.6, *[(.05 + .028 * i + rng.uniform(0, .01), crack(.03, 500, 2600, 130), rng.uniform(.4, 1)) for i in range(14)])
    save(out, "root_quake", mix(.75, (0, sweep(110, 32, .5, .5) * env(.5, .002, 6), 1.5), (0, filt(noise(.7), "low", 240) * env(.7, .004, 6), 2.2), (0, crack(.08, 400, 3000, 45), .8), (.02, creak, .55)), .9)
    save(out, "root_spike", mix(.3, (0, crack(.05, 700, 4200, 70), 1), (.015, crack(.08, 300, 1500, 45), .9), (0, sweep(240, 90, .12) * env(.12, .001, 26), .7)), .75)
    gr = T(1.1)
    grow_c = mix(1.1, *[(.9 * (i / 34) ** .75 + rng.uniform(0, .012), crack(.035, 350, 1900, 100), rng.uniform(.3, 1)) for i in range(34)])
    save(out, "oak_grow", grow_c + .9 * filt(noise(1.1), "low", 200) * np.sin(np.pi * gr / 1.1) + .5 * mix(1.1, (.55, filt(noise(.5), "band", (2500, 7000)) * env(.5, .12, 7), .5)) + .8 * mix(1.1, (.75, sweep(120, 45, .3) * env(.3, .002, 10), 1)), .85, .1)
    save(out, "amber_shatter", mix(.6, (0, crack(.05, 2000, 8000, 60), .8), *[(rng.uniform(0, .16), np.sin(2 * np.pi * rng.uniform(1800, 5200) * T(.35)) * env(.35, .001, rng.uniform(12, 28)), rng.uniform(.15, .45)) for _ in range(14)]), .65)
    sn = T(.16)
    save(out, "wolf_bite", mix(.28, (0, voice(np.linspace(170, 90, len(sn)), .16, [(500, 200, 1), (1200, 300, .7)], .12) * np.sin(np.pi * sn / .16), 1), (.11, crack(.05, 900, 5000, 80), .9), (.11, sweep(300, 110, .07) * env(.07, .001, 40), .6)), .75)
    th = T(1.5)
    pitch = 330 + 250 * np.clip(th / .35, 0, 1) ** .7 - 150 * np.clip((th - 1.0) / .5, 0, 1) ** 1.5 + 7 * np.sin(2 * np.pi * 5.2 * th) * (th > .4)
    howl = (np.sin(2 * np.pi * np.cumsum(pitch) / SR) + .35 * np.sin(4 * np.pi * np.cumsum(pitch) / SR) + .12 * np.sin(6 * np.pi * np.cumsum(pitch) / SR)) * np.clip(th / .12, 0, 1) * np.clip((1.5 - th) / .5, 0, 1)
    howl = howl + .06 * filt(noise(1.5), "band", (700, 2400)) * np.clip(th / .2, 0, 1) * np.clip((1.5 - th) / .5, 0, 1)
    echo = howl.copy()
    for dly, g in ((.13, .35), (.27, .2)):
        i = int(dly * SR); echo[i:] += howl[:-i] * g
    save(out, "wolf_howl", echo, .5, .2)
    tb = T(.8)
    roar = voice(105 - 40 * tb / .8 + 14 * np.sin(np.pi * tb / .8), .8, [(320, 140, 1.4), (750, 200, 1), (1500, 400, .5)], .035) * np.sin(np.pi * np.clip(tb / .8, 0, 1) ** .6)
    roar *= 1 + .6 * np.sin(2 * np.pi * 27 * tb)
    save(out, "bear_roar", roar / np.abs(roar).max() + .25 * filt(noise(.8), "band", (300, 2000)) * np.sin(np.pi * tb / .8), .8, .1)
    hoof = lambda g: mix(.12, (0, sweep(170, 60, .09) * env(.09, .001, 35), g), (0, crack(.04, 500, 2400, 90), g * .5))
    ts = T(.8)
    save(out, "stag_charge", mix(.8, *[(x, hoof(1 - .5 * x), 1) for x in (0, .09, .15, .3, .39, .45, .6)], (0, filt(noise(.8), "band", (500, 2200)) * np.sin(np.pi * ts / .8), .25), (0, (np.sin(2 * np.pi * 440 * ts) + .5 * np.sin(2 * np.pi * 660 * ts)) * np.sin(np.pi * ts / .8), .12)), .8, .1)
    tq = T(.5)
    save(out, "spirit_shift", mix(.5, (0, filt(noise(.5), "band", (600, 3000)) * np.sin(np.pi * tq / .5) ** 2, .5), (0, sweep(330, 660, .5) * np.sin(np.pi * tq / .5) ** 1.5, .5), (.05, sweep(495, 990, .45) * np.sin(np.pi * T(.45) / .45) ** 2, .3)), .6)


if __name__ == "__main__":
    main()
