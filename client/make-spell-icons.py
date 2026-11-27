#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
make-spell-icons.py - ikony czarow do okna Spells (notes/28-czary-profesji.md).

Klient bierze ikone po id czaru: data/images/game/spelltree/<id>.png (64x64 z alfa);
brak pliku = placeholder.png. Definicje ikon profesji: client/spell_icons/<profesja>.py
(PALETTES = {klucz drzewka: paleta}, ICONS = {id: (klucz drzewka, funkcja)}); wspolne
ksztalty: client/spell_icons/glyphs.py. Funkcja ikony dostaje obiekt `g` (ksztalty, farby,
glify) i zwraca liste warstw g.L(...) albo slownik {"layers": [...], "glow": "#rrggbb", "glow_strength": 0.6}.

    python3 client/make-spell-icons.py                              # wszystkie profesje + placeholder
    python3 client/make-spell-icons.py --only marauder              # jedna profesja
    python3 client/make-spell-icons.py --only marauder --preview /tmp/x.png   # tylko arkusz podgladu
    python3 client/make-spell-icons.py --check                      # id ikon a SPELL_TREE.trees

Czysty python3 (na VPS-ie nie ma PIL): wielokaty wypelniane liniami skanowania (4 podlinie na
piksel, dokladne pokrycie w poziomie), farby to funkcje (x, y) -> kolor, ciemny obrys i poswiata
licza sie z maski glifu, plytka tla ma kolor drzewka.

Wspolrzedne ikony: 0..64, (0, 0) w lewym gornym rogu, y w dol.
"""

import argparse
import glob
import importlib.util
import math
import os
import random
import re
import subprocess
import sys
import types

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import sprformat  # noqa: E402  (zapis PNG)

OUT_DIR = os.path.join(HERE, "otcv8-dev-master", "data", "images", "game", "spelltree")
DEFS_DIR = os.path.join(HERE, "spell_icons")
SPELLTREE_LUA = os.path.join(HERE, "..", "server", "data", "lib", "core", "spelltree.lua")

SIZE = 64
SUB = 4          # podlinie skanowania na piksel
N = SIZE * SIZE
TAU = 2.0 * math.pi


# --------------------------------------------------------------------------
# Kolory
# --------------------------------------------------------------------------

def hexc(text, alpha=1.0):
    text = text.lstrip("#")
    return (int(text[0:2], 16) / 255.0, int(text[2:4], 16) / 255.0, int(text[4:6], 16) / 255.0, alpha)


def _mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(4))


def _smooth(t):
    t = 0.0 if t < 0 else 1.0 if t > 1 else t
    return t * t * (3 - 2 * t)


# --------------------------------------------------------------------------
# Ksztalty - kazda funkcja zwraca "sciezke": liste wielokatow [(x, y), ...].
# Wielokaty sa skierowane zgodnie (nonzero), wiec nakladajace sie czesci sie sumuja;
# dziura to wielokat odwrocony funkcja hole().
# --------------------------------------------------------------------------

def _area(p):
    return sum(p[i - 1][0] * p[i][1] - p[i][0] * p[i - 1][1] for i in range(len(p))) / 2.0


def _orient(p):
    return list(p) if _area(p) >= 0 else list(reversed(p))


def path(*items):
    """Splaszcza wielokaty i sciezki do jednej sciezki."""
    out = []
    for item in items:
        if not item:
            continue
        if isinstance(item[0][0], (int, float)):
            out.append(_orient(item))
        else:
            out.extend(path(*item))
    return out


def hole(*items):
    return [list(reversed(p)) for p in path(*items)]


def poly(*pts):
    return [_orient(pts)]


def circle(cx, cy, r, n=48):
    return [_orient([(cx + r * math.cos(TAU * i / n), cy + r * math.sin(TAU * i / n)) for i in range(n)])]


def ellipse(cx, cy, rx, ry, rot=0.0, n=48):
    c, s = math.cos(math.radians(rot)), math.sin(math.radians(rot))
    pts = []
    for i in range(n):
        a = TAU * i / n
        x, y = rx * math.cos(a), ry * math.sin(a)
        pts.append((cx + x * c - y * s, cy + x * s + y * c))
    return [_orient(pts)]


def ring(cx, cy, ro, ri, n=48):
    return circle(cx, cy, ro, n) + hole(circle(cx, cy, ri, n))


def rect(x0, y0, x1, y1):
    return [_orient([(x0, y0), (x1, y0), (x1, y1), (x0, y1)])]


def rrect(x0, y0, x1, y1, r, n=6):
    pts = []
    for cx, cy, a0 in ((x1 - r, y0 + r, -90), (x1 - r, y1 - r, 0), (x0 + r, y1 - r, 90), (x0 + r, y0 + r, 180)):
        for i in range(n + 1):
            a = math.radians(a0 + 90.0 * i / n)
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return [_orient(pts)]


def star(cx, cy, ro, ri, n, rot=-90.0):
    pts = []
    for i in range(2 * n):
        a = math.radians(rot + 180.0 * i / n)
        r = ro if i % 2 == 0 else ri
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return [_orient(pts)]


def bez(*ctrl, n=16):
    """Punkty krzywej Beziera (dowolny stopien) - do sklejania obrysow w poly(*...)."""
    out = []
    for i in range(n + 1):
        t = i / float(n)
        pts = list(ctrl)
        while len(pts) > 1:
            pts = [(pts[k][0] + (pts[k + 1][0] - pts[k][0]) * t, pts[k][1] + (pts[k + 1][1] - pts[k][1]) * t)
                   for k in range(len(pts) - 1)]
        out.append(pts[0])
    return out


def stroke(pts, w, caps=True, taper=None):
    """Gruba linia przez punkty; taper=(w0, w1) zweza ja od poczatku do konca."""
    out = []
    total = len(pts) - 1
    for i in range(total):
        (x0, y0), (x1, y1) = pts[i], pts[i + 1]
        dx, dy = x1 - x0, y1 - y0
        length = math.hypot(dx, dy)
        if length < 1e-6:
            continue
        nx, ny = -dy / length, dx / length
        wa = wb = w
        if taper:
            wa = taper[0] + (taper[1] - taper[0]) * i / float(total)
            wb = taper[0] + (taper[1] - taper[0]) * (i + 1) / float(total)
        ha, hb = wa / 2.0, wb / 2.0
        out.append(_orient([(x0 + nx * ha, y0 + ny * ha), (x1 + nx * hb, y1 + ny * hb),
                            (x1 - nx * hb, y1 - ny * hb), (x0 - nx * ha, y0 - ny * ha)]))
        if caps or 0 < i:
            out += circle(x0, y0, ha, 16)
        if caps and i == total - 1:
            out += circle(x1, y1, hb, 16)
    return out


def arcpts(cx, cy, r, a0, a1, n=24):
    return [(cx + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)),
             cy + r * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]


def arc(cx, cy, r, a0, a1, w, n=24, caps=True, taper=None):
    return stroke(arcpts(cx, cy, r, a0, a1, n), w, caps, taper)


def crescent(cx, cy, r, a0, a1, thick, n=24):
    """Sierp: zewnetrzny luk promienia r, wewnetrzny cienszy na koncach (slad ciecia)."""
    outer = arcpts(cx, cy, r, a0, a1, n)
    inner = []
    for i in range(n, -1, -1):
        t = i / float(n)
        rr = r - thick * math.sin(math.pi * t)
        a = math.radians(a0 + (a1 - a0) * t)
        inner.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    return [_orient(outer + inner)]


def _map(pth, fn):
    return [_orient([fn(x, y) for x, y in p]) if _area(p) >= 0 else
            list(reversed(_orient([fn(x, y) for x, y in p]))) for p in pth]


def rotate(pth, deg, cx=32.0, cy=32.0):
    c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    return _map(pth, lambda x, y: (cx + (x - cx) * c - (y - cy) * s, cy + (x - cx) * s + (y - cy) * c))


def move(pth, dx, dy):
    return _map(pth, lambda x, y: (x + dx, y + dy))


def scale(pth, sx, sy=None, cx=32.0, cy=32.0):
    sy = sx if sy is None else sy
    return _map(pth, lambda x, y: (cx + (x - cx) * sx, cy + (y - cy) * sy))


def flipx(pth, cx=32.0):
    return _map(pth, lambda x, y: (2 * cx - x, y))


# --------------------------------------------------------------------------
# Rasteryzacja
# --------------------------------------------------------------------------

def coverage(pth):
    """Pokrycie 0..1 kazdego piksela przez sciezke (regula nonzero)."""
    cov = [0.0] * N
    edges = []
    for p in pth:
        for i in range(len(p)):
            x0, y0 = p[i - 1]
            x1, y1 = p[i]
            if y0 == y1:
                continue
            d = 1 if y1 > y0 else -1
            if y0 > y1:
                x0, y0, x1, y1 = x1, y1, x0, y0
            edges.append((y0, y1, x0, (x1 - x0) / (y1 - y0), d))
    if not edges:
        return cov
    inv = 1.0 / SUB
    lo = max(0, int(min(e[0] for e in edges) * SUB))
    hi = min(SIZE * SUB, int(math.ceil(max(e[1] for e in edges) * SUB)))
    for sy in range(lo, hi):
        y = (sy + 0.5) * inv
        xs = [(ex + (y - ey0) * slope, d) for ey0, ey1, ex, slope, d in edges if ey0 <= y < ey1]
        if len(xs) < 2:
            continue
        xs.sort()
        row = (sy // SUB) * SIZE
        wind = 0
        for k in range(len(xs) - 1):
            wind += xs[k][1]
            if wind == 0:
                continue
            xa, xb = max(0.0, xs[k][0]), min(float(SIZE), xs[k + 1][0])
            if xb <= xa:
                continue
            ia, ib = int(xa), int(xb)
            if ia == ib:
                cov[row + ia] += (xb - xa) * inv
                continue
            cov[row + ia] += (ia + 1 - xa) * inv
            for ix in range(ia + 1, ib):
                cov[row + ix] += inv
            if ib < SIZE:
                cov[row + ib] += (xb - ib) * inv
    return [c if c < 1.0 else 1.0 for c in cov]


def blur(field, radius):
    """Rozmycie pudelkowe 3x w obu osiach (prawie gauss)."""
    r = max(1, int(radius))
    out = list(field)
    for _ in range(3):
        for horizontal in (True, False):
            src = out
            out = [0.0] * N
            for line in range(SIZE):
                acc = 0.0
                vals = [src[line * SIZE + k] if horizontal else src[k * SIZE + line] for k in range(SIZE)]
                window = 2 * r + 1
                for k in range(-r, r + 1):
                    acc += vals[k] if 0 <= k < SIZE else 0.0
                for k in range(SIZE):
                    idx = line * SIZE + k if horizontal else k * SIZE + line
                    out[idx] = acc / window
                    add, sub = k + r + 1, k - r
                    acc += (vals[add] if add < SIZE else 0.0) - (vals[sub] if sub >= 0 else 0.0)
    return out


def dilate(field, radius):
    reach = int(math.ceil(radius))
    kernel = []
    for dy in range(-reach, reach + 1):
        for dx in range(-reach, reach + 1):
            w = radius + 0.5 - math.hypot(dx, dy)
            if w > 0:
                kernel.append((dx, dy, min(1.0, w)))
    out = [0.0] * N
    for i in range(N):
        x, y = i % SIZE, i // SIZE
        best = 0.0
        for dx, dy, w in kernel:
            xx, yy = x + dx, y + dy
            if 0 <= xx < SIZE and 0 <= yy < SIZE:
                v = field[yy * SIZE + xx] * w
                if v > best:
                    best = v
        out[i] = best
    return out


# --------------------------------------------------------------------------
# Farby: krotka (r, g, b, a) albo funkcja (x, y) -> krotka
# --------------------------------------------------------------------------

def solid(color, alpha=1.0):
    return hexc(color, alpha)


def _stops(stops):
    return [(t, hexc(c) if isinstance(c, str) else c) for t, c in stops]


def _at(stops, t):
    if t <= stops[0][0]:
        return stops[0][1]
    for k in range(1, len(stops)):
        if t <= stops[k][0]:
            t0, c0 = stops[k - 1]
            t1, c1 = stops[k]
            return _mix(c0, c1, (t - t0) / (t1 - t0) if t1 > t0 else 0.0)
    return stops[-1][1]


def lin(stops, x0, y0, x1, y1, alpha=1.0):
    st = _stops(stops)
    dx, dy = x1 - x0, y1 - y0
    ll = dx * dx + dy * dy or 1.0

    def paint(x, y):
        c = _at(st, ((x - x0) * dx + (y - y0) * dy) / ll)
        return (c[0], c[1], c[2], c[3] * alpha)
    return paint


def vgrad(stops, y0=0.0, y1=64.0, alpha=1.0):
    return lin(stops, 0, y0, 0, y1, alpha)


def radial(stops, cx, cy, r, alpha=1.0):
    st = _stops(stops)

    def paint(x, y):
        c = _at(st, math.hypot(x - cx, y - cy) / r)
        return (c[0], c[1], c[2], c[3] * alpha)
    return paint


# Materialy (gradient z gory na dol w podanym pasie y)
MATERIALS = {
    "steel": [(0, "#f6f9fc"), (0.42, "#bcc8d6"), (0.52, "#7f8d9e"), (1, "#3c4656")],
    "iron": [(0, "#d4d9df"), (0.5, "#7d858f"), (1, "#30353c")],
    "gold": [(0, "#fff3b8"), (0.42, "#f2c452"), (0.55, "#c98a22"), (1, "#6a420e")],
    "bronze": [(0, "#ffd9a0"), (0.45, "#c98a4a"), (1, "#5a3214")],
    "wood": [(0, "#d39a5e"), (0.5, "#9a6232"), (1, "#4e2a12")],
    "stone": [(0, "#cfc7b8"), (0.5, "#8e877b"), (1, "#4a453e")],
    "bone": [(0, "#fffbea"), (0.6, "#e0d4b4"), (1, "#9c8c6a")],
    "blood": [(0, "#ff6a6a"), (0.35, "#d81828"), (1, "#5c0008")],
    "fire": [(0, "#b41806"), (0.35, "#ff5a0c"), (0.72, "#ffb83a"), (1, "#fff6c8")],
    "lava": [(0, "#fff2a8"), (0.3, "#ffb020"), (0.7, "#e0400a"), (1, "#6a0e04")],
    "leather": [(0, "#a8744a"), (1, "#4a2c16")],
    "red": [(0, "#ff8a8a"), (0.5, "#e02a2a"), (1, "#701010")],
}


def mat(name, y0=8.0, y1=56.0, alpha=1.0):
    return vgrad(MATERIALS[name], y0, y1, alpha)


def L(pth, paint, outline=True, bevel=True, blend="over", alpha=1.0):
    """Warstwa ikony. outline/bevel: czy wchodzi do ciemnego obrysu i czy dostaje faze krawedzi;
    blend="add" rozjasnia (poswiaty, iskry)."""
    return {"path": pth, "paint": paint, "outline": outline, "bevel": bevel, "blend": blend, "alpha": alpha}


# --------------------------------------------------------------------------
# Obraz
# --------------------------------------------------------------------------

class Img:
    def __init__(self):
        self.r, self.g, self.b, self.a = [0.0] * N, [0.0] * N, [0.0] * N, [0.0] * N

    def paint(self, cov, paint, blend="over", alpha=1.0):
        fixed = None if callable(paint) else paint
        r, g, b, a = self.r, self.g, self.b, self.a
        for i in range(N):
            c = cov[i]
            if c <= 0.0:
                continue
            pr, pg, pb, pa = fixed or paint(i % SIZE + 0.5, i // SIZE + 0.5)
            k = c * pa * alpha
            if k <= 0.0:
                continue
            if blend == "add":
                r[i] = min(1.0, r[i] + pr * k)
                g[i] = min(1.0, g[i] + pg * k)
                b[i] = min(1.0, b[i] + pb * k)
                a[i] = min(1.0, a[i] + k)
            else:
                q = 1.0 - k
                r[i] = pr * k + r[i] * q
                g[i] = pg * k + g[i] * q
                b[i] = pb * k + b[i] * q
                a[i] = k + a[i] * q

    def bevel(self, cov, light=0.38, dark=0.32):
        """Jasna krawedz od lewej-gory, ciemna od prawej-dolu - glif wyglada na wypukly."""
        for i in range(N):
            c = cov[i]
            if c <= 0.0:
                continue
            x, y = i % SIZE, i // SIZE
            tl = cov[i - SIZE - 1] if x > 0 and y > 0 else 0.0
            br = cov[i + SIZE + 1] if x < SIZE - 1 and y < SIZE - 1 else 0.0
            hl = c * (1.0 - tl) * light
            sh = c * (1.0 - br) * dark
            al = self.a[i]
            for ch in (self.r, self.g, self.b):
                v = ch[i] + (al - ch[i]) * hl
                ch[i] = v * (1.0 - sh)

    def scale_rgb(self, fn):
        for i in range(N):
            k = fn(i % SIZE + 0.5, i // SIZE + 0.5)
            self.r[i] *= k
            self.g[i] *= k
            self.b[i] *= k

    def clip(self, cov):
        for i in range(N):
            c = cov[i]
            self.r[i] *= c
            self.g[i] *= c
            self.b[i] *= c
            self.a[i] *= c

    def to_bytes(self):
        out = bytearray(N * 4)
        for i in range(N):
            a = self.a[i]
            if a <= 0.0:
                continue
            inv = 1.0 / a
            out[i * 4] = max(0, min(255, int(round(self.r[i] * inv * 255))))
            out[i * 4 + 1] = max(0, min(255, int(round(self.g[i] * inv * 255))))
            out[i * 4 + 2] = max(0, min(255, int(round(self.b[i] * inv * 255))))
            out[i * 4 + 3] = max(0, min(255, int(round(a * 255))))
        return bytes(out)


PLATE = None


def plate():
    global PLATE
    if PLATE is None:
        PLATE = coverage(rrect(0, 0, SIZE, SIZE, 6))
    return PLATE


def background(img, pal, seed):
    """Plytka w kolorze drzewka: gradient od srodka, delikatna faktura i winieta."""
    dark, mid = hexc(pal["dark"]), hexc(pal["mid"])
    rng = random.Random(seed)
    noise = [rng.random() for _ in range(N)]
    full = [1.0] * N

    def paint(x, y):
        d = math.hypot(x - 32, y - 27) / 46.0
        c = _mix(mid, dark, _smooth(d))
        i = int(y) * SIZE + int(x)
        k = 1.0 + (noise[i] - 0.5) * 0.07 + math.sin((x + y) * 0.55) * 0.018
        return (c[0] * k, c[1] * k, c[2] * k, 1.0)
    img.paint(full, paint)


def frame(img, pal):
    rim = hexc(pal.get("rim", "#9aa6b4"))
    outer = rrect(0, 0, SIZE, SIZE, 6)
    inner1 = rrect(1.3, 1.3, SIZE - 1.3, SIZE - 1.3, 5)
    inner2 = rrect(2.6, 2.6, SIZE - 2.6, SIZE - 2.6, 4)
    img.paint(coverage(outer + hole(inner1)), (0.02, 0.02, 0.03, 0.95))
    img.paint(coverage(inner1 + hole(inner2)),
              lin([(0, (rim[0], rim[1], rim[2], 0.55)), (0.5, (rim[0], rim[1], rim[2], 0.12)), (1, (0, 0, 0, 0.5))],
                  4, 4, 60, 60))
    # winieta - rogi ciemniejsze, srodek bez zmian
    img.scale_rgb(lambda x, y: 1.0 - 0.28 * _smooth((math.hypot(x - 32, y - 30) - 22) / 22.0))


def render(fn, pal, seed=0):
    img = Img()
    background(img, pal, seed)
    spec = fn(API)
    if isinstance(spec, dict):
        layers = spec["layers"]
        glow = spec.get("glow", pal["glow"])
        strength = spec.get("glow_strength", 0.55)
    else:
        layers, glow, strength = spec, pal["glow"], 0.55
    covs = [coverage(layer["path"]) for layer in layers]
    mask = [0.0] * N
    for layer, cov in zip(layers, covs):
        if layer["outline"]:
            mask = [m if m > c else c for m, c in zip(mask, cov)]
    if strength > 0:
        img.paint(blur(mask, 3), hexc(glow), "add", strength)
    img.paint(dilate(mask, 1.6), (0.02, 0.02, 0.03, 0.88))
    for layer, cov in zip(layers, covs):
        img.paint(cov, layer["paint"], layer["blend"], layer["alpha"])
        if layer["bevel"] and layer["blend"] != "add":
            img.bevel(cov)
    frame(img, pal)
    img.clip(plate())
    return img.to_bytes()


# --------------------------------------------------------------------------
# API dla plikow definicji (g.circle, g.mat, g.glyph.sword, ...)
# --------------------------------------------------------------------------

API = types.SimpleNamespace(
    SIZE=SIZE, hexc=hexc, path=path, hole=hole, poly=poly, circle=circle, ellipse=ellipse, ring=ring,
    rect=rect, rrect=rrect, star=star, bez=bez, stroke=stroke, arcpts=arcpts, arc=arc, crescent=crescent,
    rotate=rotate, move=move, scale=scale, flipx=flipx, solid=solid, lin=lin, vgrad=vgrad, radial=radial,
    mat=mat, L=L, MATERIALS=MATERIALS,
)


def _load(name, filename):
    spec = importlib.util.spec_from_file_location(name, filename)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def load_definitions(only=None):
    glyphs = _load("spell_icons_glyphs", os.path.join(DEFS_DIR, "glyphs.py"))
    API.glyph = glyphs.Glyphs(API)
    result = {}
    for filename in sorted(glob.glob(os.path.join(DEFS_DIR, "*.py"))):
        name = os.path.splitext(os.path.basename(filename))[0]
        if name == "glyphs" or name.startswith("_"):
            continue
        if only and name not in only:
            continue
        module = _load("spell_icons_" + name, filename)
        result[name] = module
    return result


def placeholder(g):
    return [
        g.L(g.ring(32, 32, 15, 11), g.mat("iron", 17, 47)),
        g.L(g.path(g.arc(32, 26, 5.5, 200, 400, 4, caps=True), g.stroke([(32 + 5.5 * math.cos(math.radians(40)),
            26 + 5.5 * math.sin(math.radians(40))), (32, 34)], 4)), g.mat("iron", 18, 36)),
        g.L(g.circle(32, 40, 2.4), g.mat("iron", 37, 43)),
    ]


PLACEHOLDER_PALETTE = {"dark": "#121418", "mid": "#2a2e36", "glow": "#6a7484", "rim": "#7a8494"}


def write_preview(path_out, images, columns=12, scale_px=2, gap=6):
    rows = (len(images) + columns - 1) // columns
    cell = SIZE * scale_px
    width = columns * cell + (columns + 1) * gap
    height = rows * cell + (rows + 1) * gap
    out = bytearray(width * height * 4)
    for i in range(width * height):
        out[i * 4:i * 4 + 4] = bytes((26, 28, 32, 255))
    for index, data in enumerate(images):
        ox = gap + (index % columns) * (cell + gap)
        oy = gap + (index // columns) * (cell + gap)
        for y in range(cell):
            for x in range(cell):
                si = ((y // scale_px) * SIZE + x // scale_px) * 4
                a = data[si + 3] / 255.0
                di = ((oy + y) * width + ox + x) * 4
                for ch in range(3):
                    out[di + ch] = int(data[si + ch] * a + out[di + ch] * (1 - a))
    sprformat.write_png(path_out, width, height, bytes(out))


def tree_ids():
    """Id czarow z SPELL_TREE.trees (przez lua5.4) - do --check."""
    script = ('json = {}; dofile("%s"); for v, trees in pairs(SPELL_TREE.trees) do for _, t in ipairs(trees) do '
              'for _, n in ipairs(t.nodes) do print(n.id .. "\\t" .. t.key .. "\\t" .. n.name) end end end'
              % SPELLTREE_LUA.replace("\\", "/"))
    out = subprocess.run(["lua5.4", "-e", script], capture_output=True, text=True, check=True).stdout
    ids = {}
    for line in out.splitlines():
        sid, key, name = line.split("\t")
        ids[int(sid)] = (key, name)
    return ids


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--only", action="append", help="tylko ta profesja (nazwa pliku w spell_icons/)")
    parser.add_argument("--preview", help="zapisz tylko arkusz podgladu (PNG), bez plikow ikon")
    parser.add_argument("--out", default=OUT_DIR, help="katalog ikon (domyslnie drzewo klienta)")
    parser.add_argument("--check", action="store_true", help="porownaj id ikon z SPELL_TREE.trees")
    args = parser.parse_args()

    modules = load_definitions(args.only)
    if args.check:
        ids = tree_ids()
        problems = 0
        for name, module in modules.items():
            for sid, (key, _fn) in module.ICONS.items():
                if sid not in ids:
                    print("%s: id %d nie istnieje w SPELL_TREE.trees" % (name, sid))
                    problems += 1
                elif ids[sid][0] != key:
                    print("%s: id %d nalezy do drzewka %s, nie %s" % (name, sid, ids[sid][0], key))
                    problems += 1
        covered = {sid for m in modules.values() for sid in m.ICONS}
        missing = sorted(sid for sid in ids if sid not in covered)
        print("ikon: %d, czarow bez ikony: %d, bledow: %d" % (len(covered), len(missing), problems))
        return 1 if problems else 0

    images = []
    if not args.preview:
        os.makedirs(args.out, exist_ok=True)
    for name, module in modules.items():
        for sid in sorted(module.ICONS):
            key, fn = module.ICONS[sid]
            data = render(fn, module.PALETTES[key], seed=sid)
            images.append(data)
            if not args.preview:
                sprformat.write_png(os.path.join(args.out, "%d.png" % sid), SIZE, SIZE, data)
        print("%s: %d ikon" % (name, len(module.ICONS)))
    if not args.only:
        data = render(placeholder, PLACEHOLDER_PALETTE)
        images.append(data)
        if not args.preview:
            sprformat.write_png(os.path.join(args.out, "placeholder.png"), SIZE, SIZE, data)
    if args.preview:
        write_preview(args.preview, images)
        print("podglad:", args.preview)
    return 0


if __name__ == "__main__":
    sys.exit(main())
