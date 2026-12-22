#!/usr/bin/env python3
"""Draw the Bard and Druid effect sprites and placeholder icons.   python tools/build_kit_art.py <project dir>"""
import math
import random
import sys

import numpy as np
from PIL import Image, ImageDraw

INK = (20, 16, 30, 255)


def shape(w, h, polys, s=8):
    """Polygons / ellipses in pixel units -> crisp boolean mask (majority of each pixel)."""
    im = Image.new("L", (w * s, h * s), 0)
    d = ImageDraw.Draw(im)
    for p in polys:
        if p[0] == "e":
            d.ellipse([v * s for v in p[1:5]], fill=255)
        elif p[0] == "l":
            pts = [(x * s, y * s) for x, y in p[2]]
            d.line(pts, fill=255, width=int(p[1] * s), joint="curve")
            for x, y in pts:
                r = p[1] * s / 2
                d.ellipse([x - r, y - r, x + r, y + r], fill=255)
        else:
            d.polygon([(x * s, y * s) for x, y in p], fill=255)
    a = np.array(im).reshape(h, s, w, s).mean((1, 3))
    return a > 127


def grow(m):
    p = np.pad(m, 1)
    return m | p[:-2, 1:-1] | p[2:, 1:-1] | p[1:-1, :-2] | p[1:-1, 2:]


def paint(mask, base, hi, lo, ink=INK):
    """Three-tone shading from the top left, black outline."""
    h, w = mask.shape
    o = np.zeros((h, w, 4), np.uint8)
    o[grow(mask)] = ink
    p = np.pad(mask, 2)
    up = mask & ~(p[1:-3, 2:-2] & p[2:-2, 1:-3])
    dn = mask & ~(p[3:-1, 2:-2] & p[2:-2, 3:-1] & p[4:, 2:-2])
    o[mask] = base
    o[dn] = lo
    o[up] = hi
    return o


def over(a, b):
    m = b[:, :, 3] > 0
    a[m] = b[m]
    return a


def pad(a, w, h, x, y):
    o = np.zeros((h, w, 4), np.uint8)
    o[y:y + a.shape[0], x:x + a.shape[1]] = a
    return o


W1, W2, W3 = (225, 235, 240, 255), (255, 255, 255, 255), (150, 165, 180, 255)


def notes():
    q = [("e", 3, 9.5, 8.6, 13.8), ("l", 1.7, [(7.8, 11), (7.8, 3)]), [(7.2, 2.2), (12.5, 5), (12, 8), (7.2, 5.5)]]
    b = [("e", 1.6, 9.8, 6.4, 13.6), ("e", 8.8, 8.8, 13.6, 12.6), ("l", 1.6, [(5.7, 11), (5.7, 3.6)]), ("l", 1.6, [(12.9, 10), (12.9, 2.6)]), [(5, 2.8), (13.7, 1.6), (13.7, 4.6), (5, 5.8)]]
    c = b + [("e", 5.2, 5.6, 9.8, 9)]
    return np.concatenate([paint(shape(16, 16, x), W1, W2, W3) for x in (q, b, c)], 1)


def roots():
    out = []
    base, hi, lo = (112, 72, 46, 255), (168, 116, 72, 255), (66, 40, 30, 255)
    for k in range(3):
        if k == 0:
            m = [[(3, 28), (4.5, 18), (3.5, 11), (7, 1.5), (9.5, 9), (9.5, 18), (13, 28)], ("l", 1.8, [(9, 17), (13, 12), (14, 8)])]
        elif k == 1:
            m = [[(2, 28), (5, 17), (8.4, 1), (11, 13), (14, 28)], ("l", 1.8, [(5, 20), (2, 14)]), ("l", 1.6, [(11, 17), (14, 12)])]
        else:
            m = [[(4, 28), (6, 19), (11.5, 9), (12.5, 5), (13.5, 11), (11, 20), (12, 28)], [(2, 28), (2.5, 21), (1.2, 15), (5.5, 20), (6, 28)]]
        a = paint(shape(16, 28, m), base, hi, lo)
        leaf = shape(16, 28, [[(12, 9), (15.6, 6), (15, 10)]] if k == 0 else ([[(0, 14), (3, 10), (4, 14)]] if k == 1 else [[(0.5, 16), (3, 12), (4, 16)]]))
        a = over(a, paint(leaf, (110, 176, 70, 255), (170, 220, 100, 255), (60, 110, 50, 255)))
        out.append(a)
    return np.concatenate(out, 1)


def oak():
    rnd = random.Random(4)
    w, h = 88, 100
    trunk = shape(w, h, [[(36, 98), (40, 80), (37, 60), (33, 44), (55, 44), (51, 60), (49, 80), (54, 98)], ("l", 4, [(38, 92), (28, 98)]), ("l", 4, [(51, 92), (62, 98)]), ("l", 5, [(38, 56), (24, 42)]), ("l", 5, [(50, 56), (64, 40)]), ("l", 3, [(44, 95), (44, 99)])])
    a = paint(trunk, (104, 68, 46, 255), (150, 104, 66, 255), (62, 40, 32, 255))
    for _ in range(16):          # bark
        x, y = rnd.randint(39, 49), rnd.randint(60, 92)
        for q in range(rnd.randint(2, 5)):
            if y + q < h and trunk[y + q, x]:
                a[y + q, x] = (62, 40, 32, 255)
    blobs = [(44, 26, 24), (24, 34, 17), (64, 33, 18), (34, 16, 14), (56, 15, 15), (44, 42, 16), (14, 40, 10), (74, 41, 10)]
    crown = shape(w, h, [("e", x - r, y - r * .82, x + r, y + r * .82) for x, y, r in blobs])
    a = over(a, paint(crown, (46, 102, 62, 255), (108, 168, 70, 255), (26, 62, 50, 255)))
    for x, y, r in blobs:        # leaf clumps, lit from the top left
        for _ in range(int(r * 5)):
            an, q = rnd.random() * 6.283, math.sqrt(rnd.random()) * r
            px, py = int(x + math.cos(an) * q), int(y + math.sin(an) * q * .82)
            if 1 <= px < w - 2 and 1 <= py < h - 1 and crown[py, px] and crown[py, px + 1]:
                lit = (-(math.cos(an) + math.sin(an) * 1.4) * q / r)
                col = (142, 196, 84, 255) if lit > .75 else (76, 140, 66, 255) if lit > .1 else (32, 76, 54, 255)
                a[py, px:px + 2] = col
    for x, y in ((41, 66), (47, 66)):          # sleepy amber eyes, so it reads as a guardian
        a[y:y + 2, x:x + 2] = (255, 190, 80, 255)
    a[73, 42:48] = INK
    for x, y in ((22, 48), (66, 47), (44, 57)):
        a[y - 4:y, x] = (62, 40, 32, 255)
        a[y:y + 4, x - 1:x + 3] = (255, 176, 60, 255)
        a[y + 1:y + 3, x:x + 2] = (255, 236, 160, 255)
    return a


def amber():
    m = shape(26, 30, [[(5, 28), (2, 18), (5, 8), (12, 1.5), (20, 5), (24, 15), (21, 28)]])
    a = paint(m, (226, 138, 40, 255), (255, 214, 120, 255), (160, 82, 26, 255), (92, 44, 20, 255))
    body = shape(26, 30, [("e", 8, 7, 18, 16), [(4.5, 9), (9, 10), (9, 13)], [(21.5, 9), (17, 10), (17, 13)], [(9, 15), (17, 15), (19, 27), (7, 27)]])
    a[body & m] = (134, 66, 24, 255)
    a[11, 10:12] = a[11, 14:16] = (255, 226, 140, 255)
    for q in range(6):
        a[8 + q, 6] = (255, 240, 190, 255)
    a[5, 9:12] = (255, 240, 190, 255)
    return a


def spirit(kind, f):
    s = 1 if f else -1
    eye = None
    if kind == "wolf":
        legs = [("l", 3.2, [(17, 32), (14 - 5 * f, 40), (11 - 6 * f + 3, 46)]), ("l", 3.2, [(20, 32), (21 + 3 * f, 40), (20 + 6 * f, 46)]), ("l", 3, [(34, 31), (35 + 5 * f, 39), (37 + 6 * f, 45)]), ("l", 3, [(37, 31), (36 - 3 * f, 39), (34 - 5 * f, 46)])]
        m = [("e", 12, 21, 28, 35), ("e", 26, 18, 42, 35), [(18, 22), (36, 18), (36, 33), (18, 34)], ("e", 37, 13, 48, 25), [(44, 17), (54, 21.5), (53, 24.5), (43, 25)], [(38, 16), (38, 7), (43, 14)], [(43, 15), (45, 8), (47.5, 16)], [(14, 25), (3, 18 - 4 * f), (1, 25 - 4 * f), (13, 31)], [(28, 19), (33, 13), (40, 14), (36, 22)]] + legs
        eye = (45, 18)
    elif kind == "bear":
        legs = [("l", 6, [(15, 34), (13 - 2 * f, 41), (13 - 2 * f, 46)]), ("l", 6, [(22, 36), (23 + 2 * f, 42), (23 + 2 * f, 46)]), ("l", 6, [(35, 35), (35 + 2 * f, 42), (36 + 2 * f, 46)]), ("l", 6, [(41, 33), (43 - 2 * f, 41), (43 - 2 * f, 46)])]
        m = [("e", 5, 14, 30, 40), ("e", 20, 10, 46, 38), ("e", 37, 13, 52, 28), [(48, 19), (55.5, 22), (55, 27), (46, 28)], ("e", 37.5, 9.5, 43, 15.5), ("e", 45, 10, 50, 15.5), ("e", 3, 21, 8, 27)] + legs
        eye = (48, 19)
    else:
        legs = [("l", 2.6, [(16, 34), (13 - 6 * f, 41), (15 - 9 * f, 49)]), ("l", 2.6, [(19, 34), (20 + 4 * f, 42), (18 + 8 * f, 49)]), ("l", 2.6, [(32, 33), (34 + 6 * f, 40), (33 + 9 * f, 48)]), ("l", 2.6, [(34, 33), (33 - 3 * f, 41), (35 - 7 * f, 49)])]
        m = [("e", 11, 24, 27, 37), ("e", 23, 22, 39, 37), [(18, 24), (33, 22), (33, 36), (18, 37)], [(30, 26), (37, 13), (43, 16), (38, 32)], ("e", 37, 12, 45, 20), [(42, 14), (50, 18), (49, 21), (41, 20)], [(38, 13), (34, 11), (38, 16)], [(12, 27), (8, 23), (10, 31)],
             ("l", 1.9, [(40, 13), (37, 7), (30, 4), (27, 1.5)]), ("l", 1.7, [(37, 7), (39, 2)]), ("l", 1.7, [(33, 5), (31, 9)]), ("l", 1.9, [(42, 13), (45, 7), (51, 5), (53, 1.5)]), ("l", 1.7, [(45, 7), (44, 2)]), ("l", 1.7, [(49, 5.5), (52, 9)])] + legs
        eye = (43, 16)
    a = paint(shape(56, 52, m), (190, 205, 212, 255), (255, 255, 255, 255), (120, 138, 156, 255), (30, 44, 58, 255))
    a[eye[1]:eye[1] + 2, eye[0]:eye[0] + 2] = (255, 255, 255, 255)
    a[eye[1] - 1, eye[0] - 1:eye[0] + 2] = (30, 44, 58, 255)
    return a


def icon_frame(col):
    a = np.zeros((64, 64, 4), np.uint8)
    a[2:62, 2:62] = INK
    a[4:60, 4:60] = tuple(int(c * .75) for c in col) + (255,)
    for y in range(6, 58):
        k = .2 + .22 * (1 - y / 64)
        a[y, 6:58] = tuple(int(c * k) for c in col) + (255,)
    return a


def icons():
    lute = shape(64, 64, [("e", 12, 28, 38, 54), ("e", 20, 24, 40, 44), ("l", 6, [(34, 32), (50, 15)])])
    head = shape(64, 64, [[(46, 14), (52, 8), (57, 13), (51, 20)]])
    a = over(icon_frame((237, 76, 140)), paint(lute, (170, 104, 52, 255), (222, 158, 84, 255), (112, 62, 36, 255)))
    a = over(a, paint(head, (120, 70, 40, 255), (190, 130, 70, 255), (80, 44, 30, 255)))
    a[shape(64, 64, [("e", 21, 37, 29, 45)])] = INK
    a[shape(64, 64, [("l", 1, [(17, 48), (52, 14)]), ("l", 1, [(20, 50), (54, 17)])])] = (246, 236, 208, 255)
    n = np.array(Image.fromarray(notes()[:, 16:32]).resize((24, 24), 0))
    n[(n[:, :, 0] > 100)] = (64, 224, 208, 255)
    bl = over(a, pad(n, 64, 64, 36, 34))
    boot = shape(64, 64, [[(24, 12), (38, 12), (38, 34), (50, 38), (56, 34), (56, 28), (60, 30), (59, 40), (52, 46), (24, 46)]])
    f = icon_frame((64, 224, 208))
    f[shape(64, 64, [("e", 8, 38, 54, 58)]) & ~shape(64, 64, [("e", 12, 41, 50, 55)])] = (255, 206, 90, 255)
    f = over(f, paint(boot, (120, 72, 44, 255), (178, 118, 70, 255), (76, 42, 32, 255)))
    f = over(f, paint(shape(64, 64, [[(22, 10), (40, 10), (40, 17), (22, 17)]]), (237, 76, 140, 255), (255, 140, 185, 255), (150, 40, 90, 255)))
    f[36:40, 57:61] = (255, 206, 90, 255)
    r = icon_frame((115, 204, 89))
    rs = roots()
    big = lambda i, w, h: np.array(Image.fromarray(rs[:, i * 16:i * 16 + 16]).resize((w, h), 0))
    r = over(r, pad(big(2, 16, 28), 64, 64, 8, 29))
    r = over(r, pad(big(1, 24, 42), 64, 64, 20, 15))
    r = over(r, pad(big(0, 16, 28), 64, 64, 41, 29))
    r[56:58, 8:56] = (66, 40, 30, 255)
    w = icon_frame((153, 242, 204))
    # wolf head over antlers
    w = over(w, paint(shape(64, 64, [("l", 3, [(26, 26), (18, 16), (10, 10)]), ("l", 3, [(18, 16), (20, 8)]), ("l", 3, [(38, 26), (46, 16), (54, 10)]), ("l", 3, [(46, 16), (44, 8)])]), (226, 205, 160, 255), (255, 240, 205, 255), (160, 130, 90, 255)))
    w = over(w, paint(shape(64, 64, [[(16, 18), (26, 26), (38, 26), (48, 18), (49, 36), (40, 48), (35, 57), (29, 57), (24, 48), (15, 36)]]), (120, 170, 175, 255), (200, 240, 235, 255), (62, 100, 112, 255)))
    w[36:39, 23:27] = w[36:39, 37:41] = (255, 200, 90, 255)
    w[52:56, 29:35] = INK
    return dict(bard_lute=bl, fancy_footwork=f, rootquake=r, wild_shape=w)


def main():
    root = sys.argv[1]
    sv = lambda a, p: Image.fromarray(a).save(root + "/art/" + p)
    sv(notes(), "fx/notes.png")
    sv(roots(), "fx/roots.png")
    sv(oak(), "fx/oak.png")
    sv(amber(), "fx/amber_statue.png")
    sv(np.concatenate([spirit(k, f) for k in ("wolf", "bear", "stag") for f in (0, 1)], 1), "fx/spirits.png")
    ic = icons()
    for k in ("bard_lute", "rootquake"):
        sv(ic[k], "weapons/%s.png" % k)
    for k in ("fancy_footwork", "wild_shape"):
        sv(ic[k], "passives/%s.png" % k)


if __name__ == "__main__":
    main()
