#!/usr/bin/env python3
"""Locked-survivor silhouettes for the character select.   python tools/build_silhouettes.py      (run from survivor/)
Cuts the portrait cell of every locked character, fills it near-black and gives it a rim light in the character's colour,
plus the hooded "?" for the mystery slot. Output: art/characters/silhouettes/<id>.png, 64x64."""
import glob
import os
import re

import numpy as np
from PIL import Image, ImageDraw

INK = (22, 13, 38)


def near(m):
    p = np.pad(m, 1)
    return p[:-2, 1:-1] & p[2:, 1:-1] & p[1:-1, :-2] & p[1:-1, 2:]


def paint(m, col):
    a = np.zeros((64, 64, 4), np.uint8)
    core = near(m)
    ys = np.linspace(1.0, .45, 64)[:, None]          # the rim fades towards the feet
    for c in range(3):
        a[:, :, c] = np.where(core, INK[c], np.clip(INK[c] + (col[c] - INK[c]) * ys, 0, 255))
    a[:, :, 3] = m * 255
    second = core & ~near(core)
    a[second, :3] = [int(INK[c] + (col[c] - INK[c]) * .22) for c in range(3)]
    return a


def main():
    out = "art/characters/silhouettes"
    os.makedirs(out, exist_ok=True)
    for f in sorted(glob.glob("data/characters/*.tres")):
        t = open(f, encoding="utf-8").read()
        if not re.search(r"(?m)^roster_status = 1", t):
            continue
        cid = os.path.basename(f)[:-5]
        col = [max(90, float(v) * 255) for v in re.search(r"(?m)^color = Color\(([^)]*)\)", t).group(1).split(",")[:3]]
        im = np.array(Image.open("art/characters/%s.png" % cid).convert("RGBA").crop((0, 0, 64, 64)))
        Image.fromarray(paint(im[:, :, 3] > 40, col)).save("%s/%s.png" % (out, cid))
        print(cid)
    s = 8
    im = Image.new("L", (64 * s, 64 * s), 0)
    ImageDraw.Draw(im).polygon([(x * s, y * s) for x, y in [(32, 5), (39, 9), (43, 16), (43, 23), (47, 28), (52, 36), (53, 46), (50, 61), (14, 61), (11, 46), (12, 36), (17, 28), (21, 23), (21, 16), (25, 9)]], fill=255)
    a = paint(np.array(im).reshape(64, s, 64, s).mean((1, 3)) > 127, (160, 110, 240))
    for y, r in enumerate(["01110", "10001", "00001", "00010", "00100", "00100", "00000", "00100"]):
        for x, c in enumerate(r):
            if c == "1":
                a[23 + y * 3:26 + y * 3, 25 + x * 3:28 + x * 3] = (246, 200, 84, 255)
    Image.fromarray(a).save(out + "/mystery.png")


if __name__ == "__main__":
    main()
