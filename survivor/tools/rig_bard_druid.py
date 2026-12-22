#!/usr/bin/env python3
"""Cut-out rig for the Bard and the Druid: turns the two 8-direction turnaround GIFs into animated sheets.

    python tools/rig_bard_druid.py <bard_turnaround.gif> <druid_turnaround.gif> <out_dir>

Every direction is cut into parts (polygons below), the pixels hidden behind each part are filled in, and the parts are
posed per frame: legs and arms rotate at hip / shoulder, hat lobes, lanterns, cloak and lute trail behind the body.
Output <id>_anim.png: 96px cells, 8 rows = S SE E NE N NW W SW, 32 columns = idle 8, walk 8, attack 8, attack while
walking 8. Feet stand on row 85 of a cell. Also <id>.png, the 64px front strip menus and portraits read (10 cells).
"""
import math
import sys

import numpy as np
from PIL import Image, ImageDraw

C, OX, OY = 96, 16, 24
DIRS = ["S", "SE", "E", "NE", "N", "NW", "W", "SW"]
VEC = [(0, 1), (.71, .71), (1, 0), (.71, -.71), (0, -1), (-.71, -.71), (-1, 0), (-.71, .71)]
N = 8

# part -> polygon(s) in turnaround pixels. legs/arms are keyed by HIS left / right. j = joints. behind = drawn behind the torso.
BARD = {
 0: dict(head=[(10,1),(45,1),(45,18),(40,18),(37,22),(33,23),(31,26),(28,28),(24,28),(21,25),(20,23),(16,18),(10,18)], cx=27,
         lute=[(37,21),(46,10),(50,6),(56,7),(56,18),(50,18),(45,23),(46,33),(43,33),(40,27),(38,25)],
         armR=[(17,27),(20,28),(20,37),(18,41),(15,42),(15,47),(8,47),(8,38),(13,33)],
         armL=[(36,26),(40,26),(43,30),(47,36),(48,41),(47,49),(40,49),(38,44),(38,38),(35,33),(35,28)],
         legR=[(15,51),(28,51),(28,60),(15,60)], legL=[(31,51),(42,51),(42,62),(31,62)],
         j=dict(armR=(18,29),armL=(38,29),legR=(24,47),legL=(35,47)), order="RL"),
 1: dict(head=[(11,3),(46,3),(46,15),(40,16),(39,24),(36,27),(33,28),(29,25),(26,23),(23,22),(21,18),(11,18)], cx=33,
         armR=[(20,26),(24,29),(25,33),(22,37),(22,48),(13,49),(12,38),(16,31)],
         armL=[(40,27),(44,27),(49,34),(51,40),(51,46),(45,46),(43,41),(40,36)],
         legR=[(20,51),(29,51),(29,62),(20,62)], legL=[(31,51),(45,51),(45,59),(31,59)],
         j=dict(armR=(21,29),armL=(41,29),legR=(25,47),legL=(36,47)), order="LR"),
 2: dict(head=[(15,5),(27,1),(48,1),(48,15),(42,15),(41,24),(39,27),(35,27),(31,24),(27,23),(27,19),(25,18),(24,13),(20,13),(19,19),(14,19)], cx=33,
         lute=[(19,13),(24,13),(24,24),(22,28),(20,33),(19,38),(17,38),(16,25),(19,22)],
         armR=[(24,27),(28,28),(28,34),(26,37),(28,43),(27,48),(19,48),(17,39),(20,34),(22,29)],
         armL=[(40,33),(45,33),(47,44),(41,44),(40,39)],
         legR=[(24,52),(33,52),(35,56),(35,62),(24,62)], legL=[(34,51),(44,51),(44,57),(35,57),(34,55)],
         j=dict(armR=(25,29),armL=(37,31),legR=(29,47),legL=(35,47)), order="LR", behind=["armL"], tread=dict(R=3,L=-7)),
 3: dict(head=[(18,3),(32,1),(47,5),(48,18),(43,18),(42,24),(30,24),(26,22),(26,19),(22,17),(18,17)], cx=33,
         lute=[(6,6),(16,8),(17,13),(20,22),(24,22),(29,26),(29,39),(25,43),(18,42),(16,34),(16,25),(14,20),(7,19)],
         armR=[(34,26),(38,26),(41,30),(44,35),(46,38),(48,42),(48,48),(41,48),(40,43),(37,42),(34,34)],
         legL=[(22,50),(30,50),(30,57),(22,57)], legR=[(32,52),(44,52),(44,60),(32,60)],
         j=dict(armR=(36,28),legL=(27,47),legR=(36,47)), order="LR"),
 4: dict(head=[(17,5),(26,0),(34,0),(50,5),(50,18),(42,20),(39,23),(25,22),(23,20),(23,16),(20,17),(17,17)], cx=31,
         lute=[(8,11),(14,11),(16,15),(20,20),(24,24),(31,25),(34,30),(34,40),(30,43),(23,43),(19,38),(19,27),(15,21),(9,22)],
         armL=[(17,30),(18,31),(18,38),(20,41),(19,43),(13,43),(13,34)],
         armR=[(38,27),(43,26),(47,31),(51,36),(52,46),(46,46),(43,41),(40,34)],
         legL=[(20,51),(28,51),(28,60),(20,60)], legR=[(34,51),(44,51),(44,60),(34,60)],
         j=dict(armL=(20,29),armR=(41,28),legL=(24,47),legR=(38,47)), order="LR"),
 5: dict(head=[(16,4),(36,1),(47,5),(48,18),(41,19),(40,23),(35,23),(24,23),(22,20),(16,16)], cx=32, lute_first=True,
         lute=[(28,15),(32,15),(34,20),(34,24),(38,25),(42,31),(42,38),(39,43),(31,43),(28,39),(27,33),(30,27),(30,20)],
         armL=[(21,26),(25,27),(24,33),(21,38),(19,41),(17,46),(11,46),(11,39),(14,34),(18,29)],
         armR=[(41,25),(44,27),(48,35),(48,43),(42,43),(43,38),(43,32)],
         legL=[(19,51),(29,51),(29,60),(19,60)], legR=[(32,51),(42,51),(42,58),(32,58)],
         j=dict(armL=(22,28),armR=(41,28),legL=(25,47),legR=(36,47)), order="RL"),
 6: dict(head=[(15,1),(46,1),(46,17),(41,17),(36,17),(36,20),(33,23),(31,24),(21,24),(19,22),(19,15),(15,15)], cx=30,
         lute=[(48,11),(54,12),(54,19),(52,23),(47,24),(45,28),(45,36),(41,41),(36,43),(36,38),(38,34),(38,27),(41,23),(45,18)],
         armL=[(23,27),(29,27),(29,35),(27,39),(26,42),(24,48),(16,48),(17,42),(19,37),(22,35)],
         legL=[(20,52),(32,52),(33,61),(20,61)], legR=[(33,51),(37,51),(37,57),(33,57)],
         j=dict(armL=(26,29),legL=(28,47),legR=(34,47)), order="RL", tread=dict(L=3,R=-5)),
 7: dict(head=[(14,2),(42,2),(45,12),(45,19),(40,19),(34,18),(33,23),(28,25),(24,27),(21,26),(19,23),(19,15),(14,15)], cx=29,
         lute=[(50,8),(56,9),(56,20),(51,20),(46,25),(46,36),(42,41),(38,42),(37,36),(37,27),(36,24),(41,23),(44,18),(47,13)],
         armL=[(31,27),(36,27),(38,33),(38,42),(36,47),(31,48),(28,45),(31,41),(30,35),(28,31)],
         armR=[(16,33),(20,35),(20,42),(17,45),(14,43),(14,38)],
         drop=[(37,42),(41,42),(41,48),(37,48)],
         legR=[(16,51),(27,51),(27,58),(16,58)], legL=[(28,52),(37,52),(37,62),(27,62),(27,56)],
         j=dict(armL=(33,29),armR=(20,31),legR=(24,47),legL=(33,47)), order="RL", behind=["armR"]),
}
DRUID = {
 0: dict(head=[(1,1),(55,1),(55,9),(53,14),(53,21),(40,22),(38,16),(36,25),(33,31),(26,31),(23,24),(21,16),(16,22),(3,21),(1,8)],
         lamps=[(4,16,9,21),(11,17,15,22),(41,17,45,22),(46,16,52,21)],
         staff=[(56,2),(63,2),(64,20),(60,30),(56,34),(55,40),(53,46),(52,62),(46,62),(47,46),(49,40),(51,39),(51,33),(50,26),(52,19),(54,12),(56,9)],
         armL=[(41,32),(44,31),(50,33),(52,32),(56,34),(56,40),(49,40),(43,39),(41,37)],
         armR=[(14,32),(19,32),(18,38),(16,42),(16,49),(9,49),(9,39),(11,35)],
         legR=[(14,50),(24,50),(24,62),(14,62)], legL=[(35,50),(45,50),(45,62),(35,62)],
         j=dict(armL=(42,34),armR=(17,33),legR=(20,47),legL=(40,47)), hand=(53,37), order="RL"),
 1: dict(head=[(10,3),(20,1),(50,1),(50,8),(49,14),(50,20),(42,21),(39,16),(39,29),(35,31),(30,27),(28,22),(28,16),(24,24),(12,24),(10,5)],
         lamps=[(13,19,18,24),(19,20,23,24),(42,17,46,21),(46,15,50,19)],
         staff=[(51,2),(57,3),(59,10),(59,18),(56,28),(52,32),(52,40),(50,46),(49,54),(46,59),(42,59),(44,47),(46,40),(47,33),(48,26),(51,19),(50,14),(50,7)],
         armL=[(40,32),(47,32),(52,33),(52,39),(47,40),(40,38)],
         armR=[(18,33),(22,32),(25,35),(24,42),(24,48),(18,49),(17,43),(17,38)],
         legR=[(21,51),(29,51),(29,63),(21,63)], legL=[(30,55),(41,55),(41,60),(30,60)],
         j=dict(armL=(41,34),armR=(22,34),legR=(25,48),legL=(35,48)), hand=(49,36), order="LR", behind=["armL"]),
 2: dict(head=[(24,0),(42,0),(43,15),(46,22),(46,29),(39,29),(34,25),(34,17),(27,13)],
         lamps=[(27,19,32,23),(33,18,36,23)],
         armR=[(26,33),(31,32),(33,37),(33,43),(38,44),(38,48),(32,48),(31,45),(27,44),(26,38)],
         legR=[(27,51),(38,51),(38,62),(27,62)],
         j=dict(armR=(29,34),legR=(32,48),legL=(33,48)), order="LR", twin="legL", borrow=(1,0,1), behind=["armL"]),
 3: dict(head=[(15,0),(26,0),(30,6),(36,7),(39,4),(54,3),(54,13),(52,23),(43,23),(40,25),(24,25),(21,22),(16,21),(17,14),(15,9)],
         lamps=[(16,15,21,20),(42,19,46,23),(47,18,52,23)],
         drop=[(8,2),(14,2),(15,10),(16,16),(20,22),(19,30),(15,34),(11,28),(8,17)],
         armR=[(39,33),(43,34),(47,40),(52,43),(52,49),(45,49),(43,45),(40,40)],
         legL=[(21,56),(30,56),(30,61),(21,61)], legR=[(32,57),(43,57),(43,62),(32,62)],
         j=dict(armR=(41,34),legL=(26,50),legR=(37,50)), order="LR", borrow=(5,4,0), behind=["armL"]),
 4: dict(head=[(8,1),(24,0),(30,6),(36,6),(42,3),(60,2),(60,10),(57,22),(47,23),(43,15),(42,24),(21,24),(21,15),(18,21),(9,20),(9,12),(8,8)],
         lamps=[(9,16,14,20),(15,17,18,21),(47,18,51,22),(52,17,57,22)],
         staff=[(0,2),(7,2),(8,10),(10,15),(10,22),(12,30),(11,33),(13,40),(14,50),(16,59),(11,59),(10,45),(9,40),(8,32),(3,28),(2,20),(0,17)],
         armL=[(8,33),(13,32),(18,31),(19,37),(12,39),(8,38)], armR=[(45,32),(49,33),(52,38),(53,47),(48,47),(46,40)],
         legL=[(19,56),(28,56),(28,62),(19,62)], legR=[(35,56),(45,56),(45,62),(35,62)],
         j=dict(armL=(18,34),armR=(46,33),legL=(24,50),legR=(40,50)), hand=(9,36), order="LR", behind=["armL"]),
 5: dict(head=[(11,1),(27,1),(31,6),(39,3),(43,0),(53,0),(53,10),(51,20),(43,21),(43,24),(23,24),(22,17),(21,22),(14,22),(13,14),(11,10)],
         lamps=[(14,17,17,22),(18,18,21,22),(42,16,46,20),(47,15,51,20)],
         staff=[(4,3),(9,2),(10,10),(13,15),(13,22),(15,30),(15,35),(16,40),(17,50),(19,60),(15,60),(13,47),(13,40),(11,33),(7,29),(7,23),(4,18),(3,9)],
         armL=[(11,33),(16,33),(22,31),(27,32),(27,38),(22,41),(14,41),(11,39)],
         legL=[(21,57),(32,57),(32,62),(21,62)], legR=[(33,55),(42,55),(42,60),(33,60)],
         j=dict(armL=(25,34),legL=(27,50),legR=(37,50)), hand=(14,37), order="RL"),
 6: dict(head=[(20,1),(32,0),(32,12),(29,22),(26,25),(23,30),(18,29),(17,24),(20,17),(20,9)],
         lamps=[(26,17,30,22)],
         staff=[(33,3),(37,3),(39,12),(38,20),(35,23),(34,30),(32,40),(31,50),(30,63),(25,63),(27,52),(28,43),(28,34),(29,25),(31,18),(32,8)],
         armL=[(32,32),(37,32),(39,40),(36,41),(33,40),(33,44),(28,44),(27,38),(32,38),(33,36)],
         legL=[(29,51),(36,51),(36,62),(30,62)],
         j=dict(armL=(36,34),legL=(32,48),legR=(33,48)), hand=(30,40), order="RL", twin="legR"),
 7: dict(head=[(8,1),(48,3),(49,8),(45,15),(45,23),(34,24),(32,18),(31,25),(27,31),(21,30),(20,18),(19,22),(10,21),(8,5)],
         lamps=[(10,16,14,21),(15,18,19,22),(34,19,38,24),(41,18,45,23)],
         staff=[(49,6),(54,6),(56,12),(56,20),(52,22),(53,30),(48,34),(47,38),(46,44),(44,54),(43,63),(39,63),(40,50),(41,44),(43,36),(42,28),(45,22),(47,19),(46,12)],
         armL=[(37,32),(42,33),(43,37),(48,37),(48,43),(41,43),(40,38),(37,37)],
         armR=[(17,33),(22,34),(20,39),(18,42),(17,47),(11,47),(11,41),(14,37)],
         legR=[(18,54),(30,54),(30,60),(18,60)], legL=[(32,51),(39,51),(39,63),(32,63)],
         j=dict(armL=(39,34),armR=(20,34),legR=(25,48),legL=(35,48)), hand=(44,39), order="RL"),
}


# ---------------------------------------------------------------- pixel helpers
def blank():
    return np.zeros((C, C, 4), np.uint8)


def poly_mask(p):
    im = Image.new("L", (64, 64), 0)
    ImageDraw.Draw(im).polygon(p, fill=1, outline=1)
    return np.array(im) > 0


def to_canvas(a):
    o = blank()
    o[OY:OY + 64, OX:OX + 64] = a
    return o


def over(dst, src):
    m = src[:, :, 3] > 0
    dst[m] = src[m]


def move(a, dx, dy):
    dx, dy = int(round(dx)), int(round(dy))
    o = np.zeros_like(a)
    h, w = a.shape[:2]
    o[max(dy, 0):h + min(dy, 0), max(dx, 0):w + min(dx, 0)] = a[max(-dy, 0):h + min(-dy, 0), max(-dx, 0):w + min(-dx, 0)]
    return o


def shear_rows(a, fn):
    o = np.zeros_like(a)
    for y in range(a.shape[0]):
        s = int(round(fn(y)))
        o[y] = np.roll(a[y], s, axis=0)
    return o


def shear_cols(a, fn):
    o = np.zeros_like(a)
    for x in range(a.shape[1]):
        o[:, x] = np.roll(a[:, x], int(round(fn(x))), axis=0)
    return o


def epx(a):
    """Scale2x: enlarge without blur so a rotated part keeps clean pixel edges."""
    p = np.pad(a.view(np.uint32)[:, :, 0], 1)
    e, b, d, f, h = p[1:-1, 1:-1], p[:-2, 1:-1], p[1:-1, :-2], p[1:-1, 2:], p[2:, 1:-1]
    o = np.zeros((a.shape[0] * 2, a.shape[1] * 2), np.uint32)
    ok = (b != h) & (d != f)
    o[0::2, 0::2] = np.where(ok & (d == b), d, e)
    o[0::2, 1::2] = np.where(ok & (b == f), f, e)
    o[1::2, 0::2] = np.where(ok & (d == h), d, e)
    o[1::2, 1::2] = np.where(ok & (h == f), f, e)
    return o.view(np.uint8).reshape(o.shape[0], o.shape[1], 4)


_epx_cache = {}


def rotate(a, deg, piv, to=None):
    """Rotate clockwise (screen) by deg around pixel piv, and put the pivot at `to`."""
    to = to or piv
    if abs(deg) < 1.0:
        return move(a, to[0] - piv[0], to[1] - piv[1])
    key = a.tobytes()
    big = _epx_cache.get(key)
    if big is None:
        big = _epx_cache[key] = epx(epx(np.ascontiguousarray(a)))
    r = math.radians(deg)
    ys, xs = np.mgrid[0:C, 0:C]
    dx, dy = xs - round(to[0]), ys - round(to[1])
    sx = math.cos(r) * dx + math.sin(r) * dy + piv[0] + .5
    sy = -math.sin(r) * dx + math.cos(r) * dy + piv[1] + .5
    ix, iy = np.floor(sx * 4).astype(int), np.floor(sy * 4).astype(int)
    ok = (ix >= 0) & (iy >= 0) & (ix < C * 4) & (iy < C * 4)
    o = blank()
    o[ok] = big[iy[ok], ix[ok]]
    return o


def rot_pt(v, deg):
    r = math.radians(deg)
    return (v[0] * math.cos(r) - v[1] * math.sin(r), v[0] * math.sin(r) + v[1] * math.cos(r))


def shade(a, k):
    o = a.copy()
    o[:, :, :3] = (a[:, :, :3] * k).astype(np.uint8)
    return o


def outline(a):
    """Close the silhouette: any lit pixel on the edge gets the art's black line next to it."""
    m = a[:, :, 3] > 0
    lit = m & (a[:, :, :3].astype(int).sum(2) > 75)
    p = np.pad(lit, 1)
    near = p[:-2, 1:-1] | p[2:, 1:-1] | p[1:-1, :-2] | p[1:-1, 2:]
    a[near & ~m] = (0, 0, 0, 255)


def inside_hull(rest, hole):
    """Hole pixels that have body on both sides in their row, or above and below in their column."""
    l = np.maximum.accumulate(rest, 1) & np.maximum.accumulate(rest[:, ::-1], 1)[:, ::-1]
    v = np.maximum.accumulate(rest, 0) & np.maximum.accumulate(rest[::-1], 0)[::-1]
    return hole & l & v


def fill(base, hole, k=.8):
    """Paint what a removed part was covering, from the nearest lit body pixel (rows weigh more than columns)."""
    out = base.copy()
    lit = (base[:, :, 3] > 0) & (base[:, :, :3].astype(int).sum(2) > 75)
    ys, xs = np.where(lit)
    for y, x in zip(*np.where(inside_hull(base[:, :, 3] > 0, hole))):
        i = np.argmin((ys - y) ** 2 * 2.5 + (xs - x) ** 2)
        out[y, x, :3] = base[ys[i], xs[i], :3] * k
        out[y, x, 3] = 255
    return out


def despeck(a, least):
    """Drop loose crumbs (connected groups smaller than `least` pixels)."""
    m = a[:, :, 3] > 0
    seen = np.zeros_like(m)
    for y, x in zip(*np.where(m)):
        if seen[y, x]:
            continue
        st, grp = [(y, x)], []
        seen[y, x] = True
        while st:
            cy, cx = st.pop()
            grp.append((cy, cx))
            for ny in range(max(cy - 1, 0), min(cy + 2, m.shape[0])):
                for nx in range(max(cx - 1, 0), min(cx + 2, m.shape[1])):
                    if m[ny, nx] and not seen[ny, nx]:
                        seen[ny, nx] = True
                        st.append((ny, nx))
        if len(grp) < least:
            for cy, cx in grp:
                a[cy, cx] = 0
    return a


# ---------------------------------------------------------------- cutting
def cut(img, spec):
    a = img.copy()
    parts, holes = {}, np.zeros((64, 64), bool)

    def take(mask):
        nonlocal holes
        p = np.zeros_like(a)
        m = mask & (a[:, :, 3] > 0)
        p[m] = a[m]
        a[m] = 0
        holes = holes | m
        return p, m

    names = ["head", "lute", "staff", "armL", "armR", "legL", "legR"]
    if spec.get("lute_first"):
        names = ["lute", "head"] + names[2:]
    if "lamps" in spec:
        m = np.zeros((64, 64), bool)
        for x0, y0, x1, y1 in spec["lamps"]:
            m[y0:y1 + 1, x0:x1 + 1] = True
        rgb = img[:, :, :3].astype(int)
        glow = (rgb[:, :, 0] > 80) & (rgb[:, :, 0] > rgb[:, :, 2] * 2 + 20) & (rgb[:, :, 0] > rgb[:, :, 1] * 1.15)
        parts["lamps"], lm = take(m & glow)
    if "drop" in spec:
        head_m = poly_mask(spec["head"])
        take(poly_mask(spec["drop"]) & ~head_m)
        holes[:] = False
    gone = {}
    for n in names:
        if n in spec:
            parts[n], gone[n] = take(poly_mask(spec[n]))
    legs = np.zeros((64, 64), bool)
    for n in ("legL", "legR"):
        if n in gone:
            legs |= gone[n]
    parts["torso"] = fill(a, holes & ~legs)
    h = parts["head"]
    hm = holes & poly_mask(spec["head"]) & ~(h[:, :, 3] > 0)
    parts["head"] = fill(h, hm, 1.0)
    for n in ("legL", "legR"):          # carry the leg up under the clothes so a stride never shows a gap
        if n in parts:
            p = parts[n]
            top = np.where((p[:, :, 3] > 0).any(1))[0].min()
            hx, hy = spec["j"][n]
            row = p[top + 1].copy()
            for y in range(hy, top + 1):
                keep = np.abs(np.arange(64) - hx) <= 3
                p[y][keep] = np.where(row[keep][:, 3:] > 0, row[keep], (47, 21, 26, 255))
    return {k: to_canvas(v if k == "lamps" else despeck(v, 12)) for k, v in parts.items()}


def swap_motley(a):
    """Trade the costume's magenta and teal halves."""
    o = a.copy()
    c = a[:, :, :3].astype(float)
    R, G, B = c[:, :, 0], c[:, :, 1], c[:, :, 2]
    mag = (R > G * 1.6) & (B > G * 1.3) & (B > 40)
    teal = (G > R * 1.5) & (B > R * 1.5)
    o[mag, :3] = np.clip(np.stack([G * .8, R * .95, B * 1.05], 2), 0, 255)[mag]
    o[teal, :3] = np.clip(np.stack([G * 1.05, R * 1.2, B * .9], 2), 0, 255)[teal]
    return o


def mirrored_torso(t, cx):
    """Bard from behind without the lute: rebuild the covered half from the open half, in the other motley colour."""
    o = t.copy()
    for y in range(OY + 26, OY + 45):
        for x in range(cx, cx + 4):
            o[y, x] = t[y, 2 * cx + 7 - x]
    other = swap_motley(o)
    for y in range(OY + 23, OY + 45):
        for d in range(0, 13):
            o[y, cx - 1 - d] = other[y, cx + d]
    return o


# ---------------------------------------------------------------- posing
def cos1(p):
    return math.cos(2 * math.pi * p)


def stride(p):
    """Foot along the stride (+1 in front .. -1 behind) and lift (0..1): on the ground half the time, then swung through."""
    p %= 1.0
    if p < .5:
        return 1 - 4 * p, 0.0
    q = (p - .5) * 2
    return -cos1(q / 2), math.sin(math.pi * q)


def pose(k, anim, bard):
    """Everything direction-independent about frame k."""
    p = k / N
    P = dict(p=p, by=0., hy=0., lag=0., sway=0., lean=0., walk=anim in ("walk", "attack_walk"), atk=anim.startswith("attack"), k=k, tap=0.)
    amp = 1.6 if bard else 1.0
    if P["walk"]:
        P["by"] = amp * cos1(2 * p) * .6 + .3
        P["hy"] = amp * cos1(2 * (p - .09)) * .6 + .3
        P["lag"] = 1.7 * cos1(2 * (p - .25))
        P["sway"] = 1.5 * cos1(p - .12)
        P["lean"] = 1.0
    else:
        b = .5 - .5 * cos1(p)
        P["by"] = round(b)
        P["hy"] = round(.5 - .5 * cos1(p - .1))
        P["lag"] = -1.2 * cos1(p - .3)
        P["sway"] = .9 * cos1(p - .2)
        P["tap"] = 1.0 if (bard and anim == "idle" and k in (2, 3, 6)) else 0.
    if P["atk"]:
        body = ([1, 0, -1, 2, 1, 0, 1, 0] if bard else [1, 0, -1, -2, 2, 2, 1, 0])[k]
        w = .4 if P["walk"] else 0.
        P["by"] = body + w * P["by"]
        P["hy"] = body + (([0, -1, -1, 1, 0, -1, 1, 0] if bard else [0, 0, -1, -1, 1, 0, 0, 0])[k])
        P["lag"] = ([-1, 0, 1, -2.4, 1.6, 0, -1.4, 0] if bard else [-1, 1, 1.6, 2, -2.4, 1.4, -1, 0])[k]
        P["sway"] = ([0, -.8, -1.4, 1.6, 1, -1, 1, 0] if bard else [0, -.6, -1, -1, 2, 1.4, .6, 0])[k]
        P["lean"] = ([0, -1, -1, 1.6, 1, 0, 1, 0] if bard else [0, -1, -1, -1, 2, 1.6, 1, 0])[k]
    return P


def draw_leg(cv, R, spec, side, d, P, base_y, bard):
    n = "leg" + side
    if n not in R:
        return
    dx, dy = VEC[d]
    hip = (spec["j"][n][0] + OX, spec["j"][n][1] + OY)
    if P["walk"]:
        s, lift = stride(P["p"] + (0 if side == "R" else .5))
        ang = -s * dx * (34 if bard else 30)
        oy = s * dy * (2.4 if bard else 1.8) - lift * (3.4 if bard else 2.2)
        ox = spec.get("tread", {}).get(side, 0)      # profile renders stand with the feet apart: bring both under the body
        # lift bends the leg back a little in side views
        ang += lift * dx * 14
    else:
        ang, ox, oy = 0, 0, -P["tap"] if side == "L" else 0
        if P["atk"] and P["k"] in (3, 4) and not dx:
            ox = 1 if hip[0] > 48 else -1
    leg = rotate(R[n], ang, hip, (hip[0] + ox, hip[1] + oy))
    over(cv, leg)


def draw_arm(cv, R, spec, side, d, P, ang=None, off=(0, 0)):
    n = "arm" + side
    if n not in R:
        return
    dx, dy = VEC[d]
    sh = (spec["j"][n][0] + OX, spec["j"][n][1] + OY)
    x, y = off
    if ang is None:
        ang = 0
        if P["walk"]:
            s, _ = stride(P["p"] + (.5 if side == "R" else 0))
            s = cos1(P["p"] + (.5 if side == "R" else 0))
            ang = -s * dx * 24
            y += s * dy * 1.4
            ang += (3 if sh[0] > 48 else -3) * (-s * abs(dy))
    over(cv, rotate(R[n], ang, sh, (sh[0] + x, sh[1] + y)))


def brighten(a, k):
    o = a.copy()
    c = a[:, :, :3].astype(int)
    amber = (a[:, :, 3] > 0) & (c[:, :, 0] > 190) & (c[:, :, 1] > 70) & (c[:, :, 2] < 130) & (c[:, :, 0] > c[:, :, 2] * 2)
    o[amber, :3] = (c[amber] + (np.array([255, 250, 200]) - c[amber]) * k).astype(np.uint8)
    p = np.pad(amber, 1)
    near = (p[:-2, 1:-1] | p[2:, 1:-1] | p[1:-1, :-2] | p[1:-1, 2:]) & ~amber
    if k > .5:
        o[near] = (255, 170, 50, 255)
    return o


class Bard:
    # lute grip per direction: where its belly sits, turn applied to the lute art, mirrored?, drawn behind the torso?
    GRIP = {0: ((28, 38), 4, 1, 0), 1: ((33, 38), 4, 1, 0), 2: ((38, 37), -6, 1, 0), 3: ((38, 36), -14, 0, 1),
            4: ((29, 37), -20, 0, 1), 5: ((25, 36), -14, 0, 1), 6: ((22, 37), 6, 0, 0), 7: ((25, 38), 6, 1, 0)}
    # (strum arm, fret arm) base turn when holding the lute, screen degrees clockwise
    HOLD = {0: (-62, -84), 1: (-58, -84), 2: (-62, 0), 3: (30, 0), 4: (38, -40), 5: (0, -30), 6: (0, 42), 7: (-50, -92)}

    def __init__(self, rots):
        self.R = [cut(rots[d], BARD[d]) for d in range(8)]
        self.lute = self.R[4]["lute"]
        self.lute_c = (26 + OX, 34 + OY)
        self.lute_m = self.lute[:, ::-1]
        nw = np.ascontiguousarray(move(swap_motley(self.R[3]["torso"][:, ::-1]), 0, 0))
        self.back = {4: mirrored_torso(self.R[4]["torso"], 31 + OX), 3: self.R[3]["torso"], 5: nw}
        self.nw_head = np.ascontiguousarray(swap_motley(self.R[3]["head"][:, ::-1]))

    def frame(self, d, anim, k):
        P, spec, R = pose(k, anim, True), BARD[d], self.R[d]
        cv = blank()
        dx = VEC[d][0]
        by, hy = P["by"], P["hy"]
        lx = P["lean"] * dx * (1 if P["atk"] else .9)
        front = d in (0, 1, 2, 6, 7)
        playing = P["atk"]
        behind = spec.get("behind", [])
        lag = 0 if playing else P["lag"] * .5
        for s in spec["order"]:
            if (s == spec["order"][0]):
                draw_leg(cv, R, spec, s, d, P, 0, True)
        draw_leg(cv, R, spec, spec["order"][1], d, P, 0, True)
        if playing:
            c, turn, mir, _ = self.GRIP[d]
            kick = [2, 5, 7, -9, -6, 3, -5, 0][k]
            lift = [0, -1, -1, 1, 1, 0, 1, 0][k]
            art = self.lute_m if mir else self.lute
            piv = (C - 1 - self.lute_c[0], self.lute_c[1]) if mir else self.lute_c
            sg = 1 if mir else -1
            lute = rotate(np.ascontiguousarray(art), turn + sg * -kick * -1, piv, (c[0] + OX + lx, c[1] + OY + by + lift))
            strum = [30, 62, 84, -16, -22, 26, -14, 0][k]     # raised high, whips down through the strings, up-strum, down
            hold_r, hold_l = self.HOLD[d]
            if not front:
                over(cv, lute)
                draw_arm(cv, R, spec, "L", d, P, hold_l + strum * .15, (lx, by))
                if d != 5:
                    draw_arm(cv, R, spec, "R", d, P, hold_r - strum * .75, (lx, by))
                over(cv, move(self.back[d], lx, by))
            else:
                if d == 6:
                    over(cv, move(R["torso"], lx, by))
                    over(cv, lute)
                    draw_arm(cv, R, spec, "L", d, P, hold_l + strum * .55, (lx, by))
                else:
                    if d == 2:
                        over(cv, move(R["torso"], lx, by))
                        over(cv, lute)
                    else:
                        over(cv, move(R["torso"], lx, by))
                        draw_arm(cv, R, spec, "L", d, P, hold_l - kick * .8, (lx - {0: 8, 1: 5}.get(d, 5), by))
                        over(cv, lute)
                    if d == 7:      # this render only shows a sliver of the far arm: play with the front view's full one
                        draw_arm(cv, self.R[0], BARD[0], "R", d, P, hold_r + strum * .8, (lx - 1, by + 1))
                    else:
                        draw_arm(cv, R, spec, "R", d, P, hold_r + strum * .8, (lx, by))
        else:
            if front and "lute" in R:
                over(cv, move(R["lute"], lx, by + lag))
            for s in "LR":
                if "arm" + s in behind:
                    draw_arm(cv, R, spec, s, d, P, None, (lx, by))
            over(cv, move(R["torso"], lx, by))
            for s in "LR":
                if "arm" + s not in behind and front:
                    draw_arm(cv, R, spec, s, d, P, None, (lx, by))
        head, cx = R["head"], spec["cx"] + OX
        if playing and d == 5:      # the lute neck hid part of this head: use the northeast one, mirrored
            head, cx = self.nw_head, C - 1 - (BARD[3]["cx"] + OX)
        hatrow = OY + 18

        def lobe(x):
            return P["lag"] * max(0., (abs(x - cx) - 7) / 11.) ** 1.3
        hat = head.copy()
        hat[hatrow:] = 0
        face = head.copy()
        side = np.abs(np.arange(C) - cx) > 9
        lob = hat.copy()
        lob[:, ~side] = 0
        face[:hatrow][:, side] = 0
        hx = lx * 1.3
        over(cv, move(shear_cols(lob, lobe), hx, hy))
        over(cv, move(face, hx, hy))
        if not playing and not front:
            over(cv, move(R["lute"], lx, by + lag))
            for s in "LR":
                draw_arm(cv, R, spec, s, d, P, None, (lx, by))
        outline(despeck(cv, 5))
        return cv


class Druid:
    RAISE = [-10, 22, 48, 58, -14, -12, -6, 0]

    def __init__(self, rots):
        self.R = [cut(rots[d], DRUID[d]) for d in range(8)]
        self.spec = {d: dict(DRUID[d], j=dict(DRUID[d]["j"])) for d in range(8)}
        for d in range(8):
            s, R = self.spec[d], self.R[d]
            if "borrow" in s:       # E and NE renders lack a full staff: use the neighbouring direction's
                src, ox, oy = s["borrow"]
                for n in ("staff", "armL"):
                    R[n] = move(self.R[src][n], ox, oy)
                s["hand"] = (DRUID[src]["hand"][0] + ox, DRUID[src]["hand"][1] + oy)
                j = DRUID[src]["j"]["armL"]
                s["j"]["armL"] = (j[0] + ox, j[1] + oy)
            if "twin" in s:         # only one leg is visible in pure profile: the far one is a darker copy
                near = "legR" if s["twin"] == "legL" else "legL"
                R[s["twin"]] = move(shade(R[near], .62), s["j"][s["twin"]][0] - s["j"][near][0], -1)

    def frame(self, d, anim, k):
        if d == 6:                  # the west render has the staff across the body: mirror the clean east profile
            return self.frame(2, anim, k)[:, ::-1]
        P, spec, R = pose(k, anim, False), self.spec[d], self.R[d]
        cv = blank()
        dx, dy = VEC[d]
        by, hy = P["by"], P["hy"]
        lx = P["lean"] * dx * (1 if P["atk"] else .6)
        for s in spec["order"]:
            draw_leg(cv, R, spec, s, d, P, 0, False)
        sh, ha = spec["j"]["armL"], spec["hand"]
        v = (ha[0] - sh[0], ha[1] - sh[1])
        up = -1 if v[0] > 0 else 1
        tilt = 0
        if P["atk"]:
            ang = up * self.RAISE[k]
            tilt = [0, -3, -6, -8, 5, 4, 2, 0][k] * (1 if v[0] > 0 else -1)
        elif P["walk"]:
            s = cos1(P["p"])
            ang = up * 7 * s
        else:
            ang = 0
        nv = rot_pt(v, ang)
        hand = (sh[0] + nv[0] + OX + lx, sh[1] + nv[1] + OY + by)
        if P["atk"] and k in (4, 5, 6) or not P["atk"] and not P["walk"]:
            hand = (hand[0], min(hand[1], ha[1] + OY + 1) if P["atk"] else ha[1] + OY)
        staff = R["staff"]
        if P["atk"]:
            staff = brighten(staff, [0, .2, .45, .7, 1, .8, .4, .1][k])
        elif anim == "idle":
            staff = brighten(staff, .18 * (1 - cos1(P["p"])))
        staff = rotate(staff, tilt, (ha[0] + OX, ha[1] + OY), hand)
        behind = "armL" in spec.get("behind", [])

        def arm_staff():
            over(cv, staff)
            draw_arm(cv, R, spec, "L", d, P, ang, (lx, by))
        if behind:
            arm_staff()
        top = OY + 43

        def cloth(y):
            t = max(0., (y - top) / 16.)
            drag = -dx * (1.4 if P["walk"] else 0) * (1 + .5 * cos1(2 * P["p"] - .2))
            return t * (P["sway"] * (1 - .3 * abs(dx)) + drag)
        torso = shear_rows(R["torso"], cloth)
        over(cv, move(torso, lx, by))
        if P["atk"]:
            draw_arm(cv, R, spec, "R", d, P, ([0, 8, 16, 20, -14, -10, -4, 0][k]) * (1 if spec["j"].get("armR", (0,))[0] < 32 else -1), (lx, by))
        else:
            draw_arm(cv, R, spec, "R", d, P, None, (lx, by))
        if not behind:
            arm_staff()
        hx = lx * 1.3
        over(cv, move(R["head"], hx, hy))
        outline(despeck(cv, 5))
        lamp = R["lamps"]
        over(cv, move(lamp, hx + P["sway"] * .8, hy + (P["lag"] * .5)))
        return cv


ANIMS = ["idle", "walk", "attack", "attack_walk"]


def read_gif(path):
    im = Image.open(path)
    out = []
    for i in range(im.n_frames):
        im.seek(i)
        out.append(np.array(im.convert("RGBA")))
    return out


def main():
    out = sys.argv[3]
    for name, cls, path in (("bard", Bard, sys.argv[1]), ("druid", Druid, sys.argv[2])):
        rig = cls(read_gif(path))
        sheet = np.zeros((C * 8, C * N * 4, 4), np.uint8)
        for d in range(8):
            for a, anim in enumerate(ANIMS):
                for k in range(N):
                    f = rig.frame(d, anim, k)
                    al = f[:, :, 3] > 0
                    if al[0].any() or al[-1].any() or al[:, 0].any() or al[:, -1].any():
                        print("touches cell edge:", name, DIRS[d], anim, k)
                    x = (a * N + k) * C
                    sheet[d * C:(d + 1) * C, x:x + C] = f
        Image.fromarray(sheet).save("%s/%s_anim.png" % (out, name))
        cols = [0, 4, 8, 10, 12, 14, 9, 11, 13, 15]     # idle x2, walk keys 0 2 4 6, walk in-betweens 1 3 5 7
        strip = np.concatenate([sheet[OY:OY + 64, c * C + OX:c * C + OX + 64] for c in cols], 1)
        Image.fromarray(strip).save("%s/%s.png" % (out, name))
        print(name, sheet.shape, "strip", strip.shape)


if __name__ == "__main__":
    main()
