#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
make-rune-effects.py - tekstury efektow runicznych 14-97 i podglad wszystkich efektow
(notes/24-efekty-runiczne.md).

Efekt runiczny to lista warstw z server/data/lib/core/runeeffects.lua; warstwa wskazuje plik PNG
z data/images/runeeffects/ (tu: TEXTURES) albo efekt z Tibia.dat. Obrazki 1-13 przyszly gotowe
z klienta Honey; ten skrypt rysuje wlasne - kazdy na innym pomysle (kszalt, uklad, ruch), bo obrot,
barwe i pulsowanie daje juz sam klient. Ruch klatkowy = animowany PNG (APNG): klient czyta go jak
zwykla teksture i sam przelacza klatki (AnimatedTexture).

    python3 client/make-rune-effects.py --build              # zapisuje tekstury do drzewa klienta
    python3 client/make-rune-effects.py --build --only wings # tylko wybrane (fragment nazwy)
    python3 client/make-rune-effects.py --preview <katalog>  # arkusz PNG + animacja APNG, wszystkie efekty
    python3 client/make-rune-effects.py --check              # pliki a definicje serwera

Podglad czyta definicje wprost z serwerowego pliku Lua (przez lua5.4), wiec pokazuje to, co
dostanie klient; sklada warstwy tak jak Creature::drawRuneEffectLayer (obrot, skala, barwa,
flicker, shift, pod/nad postacia). Tekstury bierze z --textures (domyslnie drzewo klienta).

Czysty python3 (zlib + struct): na VPS-ie nie ma PIL ani numpy.
"""

import argparse
import importlib.util
import json
import math
import os
import random
import struct
import subprocess
import sys
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import sprformat  # noqa: E402  (zapis PNG / APNG)

TEXTURE_DIR = os.path.join(HERE, "otcv8-dev-master", "data", "images", "runeeffects")
SERVER_DIR = os.path.join(HERE, "..", "server")

TAU = 2.0 * math.pi
BIG = 1e9


# --------------------------------------------------------------------------
# Rysowanie: obraz w liczbach zmiennoprzecinkowych, alfa wstepnie przemnozona
# --------------------------------------------------------------------------

def rgb(text):
    return tuple(int(text[i:i + 2], 16) / 255.0 for i in (1, 3, 5))


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def clamp(value, low=0.0, high=1.0):
    return low if value < low else high if value > high else value


def smooth(value):
    value = clamp(value)
    return value * value * (3.0 - 2.0 * value)


def polar(cx, cy, radius, angle):
    return cx + radius * math.cos(angle), cy + radius * math.sin(angle)


class Tex:
    """Jedna klatka tekstury. Kanaly r, g, b sa przemnozone przez alfe: swiatlo sie dodaje
    (add), ksztalty kryjace nakladaja sie (over), a zapis dzieli z powrotem."""

    def __init__(self, width, height=None):
        self.w = width
        self.h = height or width
        size = self.w * self.h
        self.r = [0.0] * size
        self.g = [0.0] * size
        self.b = [0.0] * size
        self.a = [0.0] * size

    def copy(self):
        other = Tex(self.w, self.h)
        other.r, other.g, other.b, other.a = self.r[:], self.g[:], self.b[:], self.a[:]
        return other

    def box(self, x0, y0, x1, y1):
        return (max(0, int(math.floor(x0))), max(0, int(math.floor(y0))),
                min(self.w, int(math.ceil(x1)) + 1), min(self.h, int(math.ceil(y1)) + 1))

    def rgba(self):
        """RGBA 8 bit, alfa zwykla. Przezroczyste piksele przy krawedzi ksztaltu dostaja barwe
        sasiada (przy filtrowaniu liniowym nie robi sie ciemna obwodka)."""
        width, height = self.w, self.h
        out = bytearray(width * height * 4)
        r, g, b, a = self.r, self.g, self.b, self.a
        for i in range(width * height):
            alpha = a[i]
            if alpha < 0.012:
                continue
            if alpha > 1.0:
                alpha = 1.0
            o = i * 4
            v = r[i] / alpha
            out[o] = 255 if v >= 1.0 else int(v * 255.0 + 0.5)
            v = g[i] / alpha
            out[o + 1] = 255 if v >= 1.0 else int(v * 255.0 + 0.5)
            v = b[i] / alpha
            out[o + 2] = 255 if v >= 1.0 else int(v * 255.0 + 0.5)
            out[o + 3] = int(alpha * 255.0 + 0.5)
        for y in range(height):
            for x in range(width):
                o = (y * width + x) * 4
                if out[o + 3]:
                    continue
                for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                    if 0 <= nx < width and 0 <= ny < height:
                        n = (ny * width + nx) * 4
                        if out[n + 3]:
                            out[o:o + 3] = out[n:n + 3]
                            break
        return out


def glow(tex, cx, cy, radius, color, k=1.0, power=2.0):
    """Miekka plama swiatla: najjasniej w srodku, zero na promieniu."""
    x0, y0, x1, y1 = tex.box(cx - radius, cy - radius, cx + radius, cy + radius)
    cr, cg, cb = color
    r, g, b, a = tex.r, tex.g, tex.b, tex.a
    for y in range(y0, y1):
        dy = y + 0.5 - cy
        i = y * tex.w + x0
        for x in range(x0, x1):
            dx = x + 0.5 - cx
            dist = math.sqrt(dx * dx + dy * dy)
            if dist < radius:
                v = k * (1.0 - dist / radius) ** power
                r[i] += cr * v
                g[i] += cg * v
                b[i] += cb * v
                a[i] += (v if v < 1.0 else 1.0) * (1.0 - a[i])
            i += 1


def fill(tex, cover, box, color, alpha=1.0, add=False):
    """Wypelnia ksztalt opisany funkcja pokrycia cover(x, y) -> 0..1 (albo odleglosc ze znakiem,
    patrz sdf()). color: krotka albo funkcja (x, y) -> krotka."""
    x0, y0, x1, y1 = tex.box(*box)
    r, g, b, a = tex.r, tex.g, tex.b, tex.a
    shade = color if callable(color) else None
    cr, cg, cb = (0.0, 0.0, 0.0) if shade else color
    for y in range(y0, y1):
        py = y + 0.5
        i = y * tex.w + x0
        for x in range(x0, x1):
            v = cover(x + 0.5, py)
            if v > 0.0:
                if v > 1.0:
                    v = 1.0
                v *= alpha
                if shade:
                    cr, cg, cb = shade(x + 0.5, py)
                if add:
                    r[i] += cr * v
                    g[i] += cg * v
                    b[i] += cb * v
                    a[i] += v * (1.0 - a[i])
                else:
                    keep = 1.0 - v
                    r[i] = cr * v + r[i] * keep
                    g[i] = cg * v + g[i] * keep
                    b[i] = cb * v + b[i] * keep
                    a[i] = v + a[i] * keep
            i += 1


def fill_regions(tex, classify, box, colors, alpha=1.0):
    """Wypelnia obszary o roznych barwach: classify(x, y) -> indeks barwy albo -1 (nic).
    Krawedzie (takze miedzy barwami) wygladza probkowanie 3x3."""
    x0, y0, x1, y1 = tex.box(*box)
    r, g, b, a = tex.r, tex.g, tex.b, tex.a
    steps = (1.0 / 6.0, 0.5, 5.0 / 6.0)
    for y in range(y0, y1):
        i = y * tex.w + x0
        for x in range(x0, x1):
            cr = cg = cb = 0.0
            hits = 0
            for oy in steps:
                for ox in steps:
                    index = classify(x + ox, y + oy)
                    if index >= 0:
                        color = colors[index]
                        cr += color[0]
                        cg += color[1]
                        cb += color[2]
                        hits += 1
            if hits:
                v = hits / 9.0 * alpha
                keep = 1.0 - v
                r[i] = cr / hits * v + r[i] * keep
                g[i] = cg / hits * v + g[i] * keep
                b[i] = cb / hits * v + b[i] * keep
                a[i] = v + a[i] * keep
            i += 1


def soft(inside):
    """Funkcja pokrycia 0..1 z funkcji tak/nie (probkowanie 3x3) - dla ksztaltow bez wzoru na odleglosc."""
    steps = (-1.0 / 3.0, 0.0, 1.0 / 3.0)

    def cover(x, y):
        hits = 0
        for oy in steps:
            for ox in steps:
                if inside(x + ox, y + oy):
                    hits += 1
        return hits / 9.0

    return cover


def sdf(distance):
    """Funkcja pokrycia z odleglosci ze znakiem (ujemna w srodku): wygladzona krawedz 1 px."""
    return lambda x, y: 0.5 - distance(x, y)


def sd_circle(cx, cy, radius):
    return lambda x, y: math.sqrt((x - cx) ** 2 + (y - cy) ** 2) - radius


def sd_polygon(points):
    """Odleglosc ze znakiem do wielokata (dowolnego, bez samoprzeciec)."""
    edges = []
    for index, (ax, ay) in enumerate(points):
        bx, by = points[(index + 1) % len(points)]
        dx, dy = bx - ax, by - ay
        edges.append((ax, ay, bx, by, dx, dy, 1.0 / max(1e-9, dx * dx + dy * dy)))

    def distance(x, y):
        best = BIG
        inside = False
        for ax, ay, bx, by, dx, dy, inv in edges:
            px, py = x - ax, y - ay
            u = (px * dx + py * dy) * inv
            u = 0.0 if u < 0.0 else 1.0 if u > 1.0 else u
            ex, ey = px - dx * u, py - dy * u
            d = ex * ex + ey * ey
            if d < best:
                best = d
            if (ay > y) != (by > y) and x < ax + dx * (y - ay) / dy:
                inside = not inside
        best = math.sqrt(best)
        return -best if inside else best

    return distance


def bounds(points, pad=2.0):
    xs = [p[0] for p in points]
    ys = [p[1] for p in points]
    return min(xs) - pad, min(ys) - pad, max(xs) + pad, max(ys) + pad


class Stroke:
    """Zbior grubych kresek, lukow i kropek malowany jednym przebiegiem: dla kazdego piksela
    pamieta odleglosc do najblizszej kreski (i jej jasnosc k), wiec zlacza i skrzyzowania nie
    swieca podwojnie. reach = jak daleko od kreski cokolwiek bedzie malowane (poswiata)."""

    def __init__(self, tex, reach=1.0):
        self.t = tex
        self.reach = reach
        self.d = [BIG] * (tex.w * tex.h)
        self.k = [0.0] * (tex.w * tex.h)
        self.x0, self.y0, self.x1, self.y1 = tex.w, tex.h, 0, 0

    def _box(self, x0, y0, x1, y1, pad):
        t = self.t
        x0, y0 = max(0, int(x0 - pad)), max(0, int(y0 - pad))
        x1, y1 = min(t.w, int(x1 + pad) + 2), min(t.h, int(y1 + pad) + 2)
        if x0 < x1 and y0 < y1:
            self.x0, self.y0 = min(self.x0, x0), min(self.y0, y0)
            self.x1, self.y1 = max(self.x1, x1), max(self.y1, y1)
        return x0, y0, x1, y1

    def seg(self, ax, ay, bx, by, h0=0.5, h1=None, k0=1.0, k1=None):
        """Odcinek o polowie grubosci h0 -> h1 i jasnosci k0 -> k1."""
        h1 = h0 if h1 is None else h1
        k1 = k0 if k1 is None else k1
        x0, y0, x1, y1 = self._box(min(ax, bx), min(ay, by), max(ax, bx), max(ay, by),
                                   self.reach + max(h0, h1) + 1.0)
        dx, dy = bx - ax, by - ay
        length2 = dx * dx + dy * dy
        inv = 1.0 / length2 if length2 > 1e-9 else 0.0
        dh, dk = h1 - h0, k1 - k0
        d, kk, width, sqrt = self.d, self.k, self.t.w, math.sqrt
        for y in range(y0, y1):
            py = y + 0.5 - ay
            i = y * width + x0
            for x in range(x0, x1):
                px = x + 0.5 - ax
                u = (px * dx + py * dy) * inv
                if u < 0.0:
                    u = 0.0
                elif u > 1.0:
                    u = 1.0
                ex = px - dx * u
                ey = py - dy * u
                dist = sqrt(ex * ex + ey * ey) - (h0 + dh * u)
                if dist < d[i]:
                    d[i] = dist
                    kk[i] = k0 + dk * u
                i += 1

    def path(self, points, h0=0.5, h1=None, k0=1.0, k1=None, closed=False):
        """Lamana; grubosc i jasnosc zmieniaja sie rowno wzdluz dlugosci."""
        h1 = h0 if h1 is None else h1
        k1 = k0 if k1 is None else k1
        points = list(points)
        if closed:
            points.append(points[0])
        lengths = [math.hypot(points[i + 1][0] - points[i][0], points[i + 1][1] - points[i][1])
                   for i in range(len(points) - 1)]
        total = sum(lengths) or 1.0
        run = 0.0
        for i, length in enumerate(lengths):
            u0, u1 = run / total, (run + length) / total
            self.seg(points[i][0], points[i][1], points[i + 1][0], points[i + 1][1],
                     h0 + (h1 - h0) * u0, h0 + (h1 - h0) * u1, k0 + (k1 - k0) * u0, k0 + (k1 - k0) * u1)
            run += length

    def ring(self, cx, cy, radius, half=0.5, k=1.0):
        pad = self.reach + half + 1.0
        x0, y0, x1, y1 = self._box(cx - radius, cy - radius, cx + radius, cy + radius, pad)
        d, kk, width, sqrt = self.d, self.k, self.t.w, math.sqrt
        for y in range(y0, y1):
            dy = y + 0.5 - cy
            i = y * width + x0
            for x in range(x0, x1):
                dx = x + 0.5 - cx
                dist = abs(sqrt(dx * dx + dy * dy) - radius) - half
                if dist < d[i]:
                    d[i] = dist
                    kk[i] = k
                i += 1

    def dot(self, cx, cy, radius, k=1.0):
        self.seg(cx, cy, cx, cy, radius, radius, k, k)

    def ellipse(self, cx, cy, rx, ry, turn=0.0, u0=0.0, u1=TAU, half=0.5, k=1.0, steps=None):
        """Luk elipsy (parametr u0..u1), obroconej o turn. k moze byc funkcja k(u)."""
        steps = steps or max(8, int(abs(u1 - u0) * max(rx, ry) / 2.5))
        cos_t, sin_t = math.cos(turn), math.sin(turn)
        previous = None
        for index in range(steps + 1):
            u = u0 + (u1 - u0) * index / steps
            ex, ey = rx * math.cos(u), ry * math.sin(u)
            point = (cx + ex * cos_t - ey * sin_t, cy + ex * sin_t + ey * cos_t, u)
            if previous:
                ka = k(previous[2]) if callable(k) else k
                kb = k(u) if callable(k) else k
                if ka > 0.0 or kb > 0.0:
                    self.seg(previous[0], previous[1], point[0], point[1], half, half, ka, kb)
            previous = point

    def paint(self, color, core=1.0, glow=0.0, gk=0.5, grow=0.0, add=True, power=2.0):
        """core: krycie samej kreski; glow: zasieg poswiaty poza kreska, gk: jej sila przy krawedzi;
        grow: pogrubia (+) albo zweza (-) wszystko naraz; add=False: kreska kryje to, co pod nia."""
        cr, cg, cb = color
        t = self.t
        r, g, b, a, d, kk = t.r, t.g, t.b, t.a, self.d, self.k
        limit = max(glow, 0.5)
        for y in range(self.y0, self.y1):
            i = y * t.w + self.x0
            for x in range(self.x0, self.x1):
                dist = d[i] - grow
                if dist < limit:
                    cover = 0.5 - dist
                    cover = 0.0 if cover < 0.0 else 1.0 if cover > 1.0 else cover
                    v = cover * core
                    if glow > 0.0 and cover < 1.0:
                        q = 1.0 - (dist if dist > 0.0 else 0.0) / glow
                        if q > 0.0:
                            v += (1.0 - cover) * gk * q ** power
                    v *= kk[i]
                    if v > 0.0:
                        if add:
                            r[i] += cr * v
                            g[i] += cg * v
                            b[i] += cb * v
                            a[i] += (v if v < 1.0 else 1.0) * (1.0 - a[i])
                        else:
                            if v > 1.0:
                                v = 1.0
                            keep = 1.0 - v
                            r[i] = cr * v + r[i] * keep
                            g[i] = cg * v + g[i] * keep
                            b[i] = cb * v + b[i] * keep
                            a[i] = v + a[i] * keep
                i += 1


def sparkle(tex, cx, cy, size, color, k=1.0, turn=0.0):
    """Czteroramienna gwiazdka: dwa zwezajace sie promienie i jasny srodek."""
    stroke = Stroke(tex, 1.5)
    for index in range(4):
        angle = turn + index * TAU / 4
        stroke.seg(cx, cy, cx + size * math.cos(angle), cy + size * math.sin(angle), 0.55, 0.0)
    stroke.paint(color, core=k, glow=1.5, gk=0.35 * k)
    glow(tex, cx, cy, size * 0.6 + 1.0, color, 0.7 * k)


def rotate_points(points, cx, cy, angle):
    cos_a, sin_a = math.cos(angle), math.sin(angle)
    return [(cx + (x - cx) * cos_a - (y - cy) * sin_a, cy + (x - cx) * sin_a + (y - cy) * cos_a) for x, y in points]


def bezier(p0, p1, p2, steps=12):
    points = []
    for index in range(steps + 1):
        t = index / steps
        u = 1.0 - t
        points.append((u * u * p0[0] + 2 * u * t * p1[0] + t * t * p2[0],
                       u * u * p0[1] + 2 * u * t * p1[1] + t * t * p2[1]))
    return points


# --------------------------------------------------------------------------
# Tekstury. Kazda funkcja dostaje numer klatki i liczbe klatek, zwraca Tex.
# Wspolrzedne: srodek tekstury = srodek postaci (chyba ze warstwa ma przesuniecie).
# Brzeg 2 px zostaje pusty (obracany prostokat nie moze miec niczego na krawedzi).
#
# RZUT GRY. Ziemia jest widziana prosto z gory (okrag na ziemi to okrag na ekranie), a wysokosc
# biegnie ukosem w lewo i w gore: sprite postaci lezy po przekatnej - stopy w prawym dolnym rogu,
# glowa w lewym gornym. Srodek efektu wypada w polowie sylwetki. Wszystko, co ma sie unosic,
# opadac albo otaczac postac, musi isc po tej przekatnej (UP), nie pionowo po ekranie; z dwoch
# rzeczy w tym samym miejscu ekranu blizej widza jest ta od strony prawego dolnego rogu.
# Warstwa runy nie zna kierunku, w ktory patrzy postac - nic nie moze od niego zalezec.
# --------------------------------------------------------------------------

UP = (-0.7071, -0.7071)          # ekranowy kierunek "w gore" (wysokosc)
SIDE = (0.7071, -0.7071)         # w bok, prostopadle do sylwetki
FEET = (10.0, 10.0)              # stopy wzgledem srodka efektu
HEAD = (-11.0, -12.0)            # srodek glowy
CROWN = (-14.0, -15.0)           # czubek glowy


def lifted(x, y, height, sideways=0.0):
    """Punkt nad miejscem (x, y) na ziemi, na wysokosci height (i przesuniety w bok)."""
    return x + UP[0] * height + SIDE[0] * sideways, y + UP[1] * height + SIDE[1] * sideways


def body_distance(x, y):
    """Odleglosc punktu (wzgledem srodka efektu) od osi sylwetki glowa-stopy."""
    ax, ay, bx, by = HEAD[0], HEAD[1], FEET[0], FEET[1]
    dx, dy = bx - ax, by - ay
    u = clamp(((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy))
    return math.hypot(x - ax - dx * u, y - ay - dy * u)

def tex_ripple_rings(frame, count):
    """14 Tidal Ripples: trzy kregi fali rozchodzace sie od stop, kazdy lekko pofalowany."""
    t = Tex(112)
    c = 56.0
    aqua, deep, foam = rgb("#49d8d0"), rgb("#1a7fa8"), rgb("#e8fffb")
    glow(t, c, c, 50, deep, 0.16, 1.2)
    p = frame / count
    for ring in range(3):
        life = (p + ring / 3.0) % 1.0
        radius = 6.0 + 45.0 * life
        fade = (1.0 - life) ** 1.3 * min(1.0, life * 7.0)
        points, crest = [], []
        for step in range(80):
            angle = step * TAU / 80
            wobble = life * (1.7 * math.sin(5 * angle + ring * 2.1) + 1.1 * math.sin(3 * angle - ring * 1.3))
            points.append(polar(c, c, radius + wobble, angle))
            crest.append(polar(c, c, radius + wobble - 1.6, angle))
        wave = Stroke(t, 6.0)
        wave.path(points, 1.0 - 0.5 * life, closed=True)
        wave.paint(aqua, core=0.95 * fade, glow=6.0, gk=0.42 * fade)
        top = Stroke(t, 1.0)
        top.path(crest, 0.45, closed=True)
        top.paint(foam, core=0.75 * fade)
        # krople piany jada z fala
        for drop in range(5):
            angle = drop * TAU / 5 + ring * 0.9 + 0.3
            x, y = polar(c, c, radius + 3.0 + 2.0 * math.sin(life * 9.0 + drop), angle)
            glow(t, x, y, 2.6, foam, 0.9 * fade)
    return t


def lightning(rng, ax, ay, bx, by, spread, depth=4):
    """Lamana pioruna: przesuwanie srodkow odcinkow, coraz mniejsze."""
    points = [(ax, ay), (bx, by)]
    for _ in range(depth):
        refined = [points[0]]
        for index in range(len(points) - 1):
            x0, y0 = points[index]
            x1, y1 = points[index + 1]
            length = math.hypot(x1 - x0, y1 - y0) or 1.0
            shift = (rng.random() * 2.0 - 1.0) * spread
            refined.append(((x0 + x1) / 2 - (y1 - y0) / length * shift, (y0 + y1) / 2 + (x1 - x0) / length * shift))
            refined.append((x1, y1))
        points = refined
        spread *= 0.55
    return points


STORM_BOLTS = None


def storm_bolts():
    """10 piorunow, co klatke nowy (kazdy zyje 3 klatki): (klatka startu, lamana, odnogi)."""
    global STORM_BOLTS
    if STORM_BOLTS is None:
        rng = random.Random(1507)
        STORM_BOLTS = []
        c = 56.0
        for index in range(10):
            start = index
            angle = index * 2.39996 + rng.random() * 0.5      # zloty kat: kolejne pioruny daleko od siebie
            ax, ay = polar(c, c, 10.0, angle + rng.random() * 0.6 - 0.3)
            bx, by = polar(c, c, 42.0 + rng.random() * 9.0, angle)
            main = lightning(rng, ax, ay, bx, by, 8.0)
            branches = []
            for _ in range(2):
                node = main[4 + int(rng.random() * 8)]
                turn = angle + (0.5 + rng.random() * 0.5) * (1 if rng.random() < 0.5 else -1)
                ex, ey = polar(node[0], node[1], 10.0 + rng.random() * 9.0, turn)
                branches.append(lightning(rng, node[0], node[1], ex, ey, 4.0, 3))
            STORM_BOLTS.append((start, main, branches))
    return STORM_BOLTS


def tex_storm_arcs(frame, count):
    """15 Storm Cage: pioruny strzelajace od postaci na boki; kazdy gasnie przez 3 klatki."""
    t = Tex(112)
    c = 56.0
    blue, white = rgb("#5f8bff"), rgb("#eef4ff")
    glow(t, c, c, 26, rgb("#3050c8"), 0.22)
    rng = random.Random(900 + frame)
    crackle = [polar(c, c, 11.0 + rng.random() * 5.0, step * TAU / 36) for step in range(36)]
    ringed = Stroke(t, 3.0)
    ringed.path(crackle, 0.4, closed=True)
    ringed.paint(blue, core=0.7, glow=3.0, gk=0.3)
    for start, main, branches in storm_bolts():
        age = (frame - start) % count
        if age > 2:
            continue
        power = (1.0, 0.55, 0.22)[age]
        bolt = Stroke(t, 6.0)
        bolt.path(main, 1.15, 0.4)
        for branch in branches:
            bolt.path(branch, 0.55, 0.15, 0.8, 0.5)
        bolt.paint(blue, core=0.9 * power, glow=6.0, gk=0.55 * power)
        if age < 2:
            bolt.paint(white, core=power, grow=-0.45)
        glow(t, main[-1][0], main[-1][1], 5.0, white, 0.8 * power)
    return t


def tex_storm_sparks(frame, count):
    """15 Storm Cage, warstwa nad postacia: krotkie iskry przeskakujace po sylwetce."""
    t = Tex(64)
    c = 32.0
    blue, white = rgb("#6f97ff"), rgb("#f4f8ff")
    rng = random.Random(4100 + frame)
    for _ in range(3):
        along = rng.random()
        ax = c + HEAD[0] + (FEET[0] - HEAD[0]) * along + (rng.random() - 0.5) * 9.0
        ay = c + HEAD[1] + (FEET[1] - HEAD[1]) * along + (rng.random() - 0.5) * 9.0
        bx, by = polar(ax, ay, 6.0 + rng.random() * 8.0, rng.random() * TAU)
        spark = Stroke(t, 3.0)
        spark.path(lightning(rng, ax, ay, bx, by, 3.0, 3), 0.5, 0.15)
        spark.paint(blue, core=0.8, glow=3.0, gk=0.4)
        spark.paint(white, core=0.8, grow=-0.3)
        glow(t, bx, by, 2.5, white, 0.7)
    return t


def tex_fissure_cracks(frame, count):
    """16 Molten Fissure: popekana ziemia z lawa w szczelinach (nieruchoma, pulsuje flickerem)."""
    t = Tex(112)
    c = 56.0
    rng = random.Random(1616)
    cracks = Stroke(t, 8.0)
    for index in range(6):
        angle = index * TAU / 6 + rng.random() * 0.6
        x, y = polar(c, c, 5.0, angle)
        reach = 36.0 + rng.random() * 14.0
        steps = 7
        for step in range(steps):
            heading = angle + (rng.random() - 0.5) * 1.3
            nx, ny = polar(x, y, reach / steps, heading)
            h0, h1 = 2.1 * (1 - step / steps) + 0.4, 2.1 * (1 - (step + 1) / steps) + 0.4
            cracks.seg(x, y, nx, ny, h0, h1)
            if rng.random() < 0.55 and step > 0:
                side = heading + (0.7 + rng.random() * 0.5) * (1 if rng.random() < 0.5 else -1)
                sx, sy = x, y
                for twig in range(2 + int(rng.random() * 2)):
                    ex, ey = polar(sx, sy, 5.0 + rng.random() * 3.0, side + (rng.random() - 0.5) * 0.9)
                    cracks.seg(sx, sy, ex, ey, 0.9 - twig * 0.25, 0.65 - twig * 0.25)
                    sx, sy = ex, ey
            x, y = nx, ny
    cracks.dot(c, c, 6.0)
    cracks.paint(rgb("#170503"), core=0.9, grow=1.6, add=False)     # osmalony brzeg szczeliny
    cracks.paint(rgb("#e02408"), core=0.0, glow=8.0, gk=0.5, grow=0.5)
    cracks.paint(rgb("#ff6a12"), core=1.0, add=False)
    cracks.paint(rgb("#ffd34a"), core=1.0, grow=-0.7, add=False)
    cracks.paint(rgb("#fff6c8"), core=0.9, grow=-1.5, add=False)
    return t


def tex_ember_rise(frame, count):
    """16 Molten Fissure, nad postacia: iskry wylatujace ze szczelin i unoszace sie w gore
    (po przekatnej rzutu). Srodek efektu jest w (64, 64) - warstwa ma przesuniecie (-12, -12)."""
    t = Tex(104)
    c = 64.0
    rng = random.Random(2016)
    p = frame / count
    hot, orange, red = rgb("#fff2b0"), rgb("#ff8a1e"), rgb("#c81e08")
    for _ in range(26):
        gx, gy = polar(c, c, 5.0 + rng.random() * 25.0, rng.random() * TAU)
        phase, speed = rng.random(), 1 + int(rng.random() * 2)
        sway, turns = 1.5 + rng.random() * 2.5, 1 + int(rng.random() * 2)
        rise = 24.0 + rng.random() * 14.0
        size = 0.9 + rng.random() * 0.9
        life = (p * speed + phase) % 1.0
        x, y = lifted(gx, gy, rise * life, sway * math.sin(TAU * (life * turns + phase)) * life)
        power = min(1.0, life * 8.0) * (1.0 - life) ** 0.8
        color = mix(hot, orange, clamp(life * 2.5)) if life < 0.4 else mix(orange, red, clamp((life - 0.4) / 0.6))
        glow(t, x, y, 3.0 * size + 1.6, color, 0.9 * power)
        fill(t, sdf(sd_circle(x, y, size * (1.0 - 0.5 * life))), (x - 3, y - 3, x + 3, y + 3), hot, power, add=True)
    return t


def tex_frost_flake(frame, count):
    """17 Glacial Star: wielki platek sniegu z rozgalezieniami."""
    t = Tex(128)
    c = 64.0
    flake = Stroke(t, 5.0)
    for arm in range(6):
        angle = arm * TAU / 6 - TAU / 4
        ax, ay = polar(c, c, 5.0, angle)
        bx, by = polar(c, c, 52.0, angle)
        flake.seg(ax, ay, bx, by, 1.4, 0.7)
        for distance, length in ((16.0, 13.0), (27.0, 11.0), (38.0, 8.0), (46.5, 4.5)):
            for side in (-1, 1):
                sx, sy = polar(c, c, distance, angle)
                ex, ey = polar(sx, sy, length, angle + side * TAU / 6)
                flake.seg(sx, sy, ex, ey, 0.9, 0.3)
                if length > 9.0:
                    mx, my = polar(sx, sy, length * 0.55, angle + side * TAU / 6)
                    tx, ty = polar(mx, my, 4.5, angle)
                    flake.seg(mx, my, tx, ty, 0.5, 0.2)
        tip = [polar(c, c, 56.0, angle), polar(c, c, 52.0, angle + 0.05), polar(c, c, 48.0, angle), polar(c, c, 52.0, angle - 0.05)]
        flake.path(tip, 0.5, closed=True)
        # krotki kolec miedzy ramionami
        mx, my = polar(c, c, 9.0, angle + TAU / 12)
        ex, ey = polar(c, c, 21.0, angle + TAU / 12)
        flake.seg(mx, my, ex, ey, 0.8, 0.2)
    for radius in (9.0, 14.5):
        flake.path([polar(c, c, radius, arm * TAU / 6 - TAU / 4) for arm in range(6)], 0.6, closed=True)
    flake.paint(rgb("#3f8fe8"), core=0.0, glow=5.0, gk=0.5)
    flake.paint(rgb("#a8dcff"), core=1.0)
    flake.paint(rgb("#ffffff"), core=0.9, grow=-0.45)
    return t


def tex_frost_glints(frame, count):
    """17 Glacial Star: iskrzace sie drobinki lodu (migaja, nie obracaja sie z platkiem)."""
    t = Tex(128)
    c = 64.0
    rng = random.Random(1717)
    p = frame / count
    for index in range(13):
        x, y = polar(c, c, 14.0 + rng.random() * 38.0, rng.random() * TAU)
        phase, beats, size = rng.random(), 1 + int(rng.random() * 2), 3.0 + rng.random() * 3.5
        power = max(0.0, math.sin(TAU * (p * beats + phase))) ** 3
        if power > 0.04:
            sparkle(t, x, y, size * (0.5 + 0.5 * power), rgb("#eaf6ff") if index % 3 else rgb("#9fd4ff"), power)
    return t


def gear_cover(cx, cy, teeth, root, tip, phase, grow=0.0):
    """Pokrycie kola zebatego: tarcza do stop zebow + zeby (trapez w kacie) do wierzcholkow."""
    pitch = TAU / teeth

    def cover(x, y):
        dx, dy = x - cx, y - cy
        radius = math.sqrt(dx * dx + dy * dy)
        base = 0.5 - (radius - root - grow)
        if base >= 1.0:
            return 1.0
        outer = 0.5 - (radius - tip - grow)
        if outer <= 0.0:
            return 0.0
        offset = (math.atan2(dy, dx) - phase) % pitch
        if offset > pitch / 2:
            offset = pitch - offset
        # zab zweza sie ku wierzcholkowi: polowa szerokosci w pikselach luku
        half = pitch * root * (0.27 - 0.09 * clamp((radius - root) / max(0.1, tip - root))) + grow
        tooth = 0.5 - (offset * radius - half)
        tooth = clamp(tooth) * clamp(outer)
        return max(clamp(base), tooth)

    return cover


GEAR_BRASS = ("#b98a2e", "#f1cf6a", "#6b4a14", "#2a1a06")


def draw_gear(t, cx, cy, teeth, root, tip, phase, hub, holes, hole_radius, hole_ring, tones=GEAR_BRASS):
    brass, light, dark, edge = (rgb(tone) for tone in tones)
    box = (cx - tip - 2, cy - tip - 2, cx + tip + 2, cy + tip + 2)
    fill(t, gear_cover(cx, cy, teeth, root, tip, phase, 1.0), box, edge)

    def metal(x, y):
        radius = math.hypot(x - cx, y - cy)
        # jasny pierscien przy wiencu, ciemniej ku piascie, swiatlo z lewej gory
        rim = smooth(1.0 - abs(radius - (root - 2.0)) / 3.0)
        lit = 0.5 + 0.5 * ((cx - x) + (cy - y)) / (1.5 * tip)
        return mix(mix(dark, brass, clamp(0.35 + 0.65 * lit)), light, 0.55 * rim * clamp(lit + 0.2))

    fill(t, gear_cover(cx, cy, teeth, root, tip, phase), box, metal)
    # wyciecia miedzy piasta a wiencem
    for index in range(holes):
        hx, hy = polar(cx, cy, hole_ring, phase + (index + 0.5) * TAU / holes)
        cut = sd_circle(hx, hy, hole_radius)
        hole_box = (hx - hole_radius - 2, hy - hole_radius - 2, hx + hole_radius + 2, hy + hole_radius + 2)
        fill(t, sdf(lambda x, y, cut=cut: cut(x, y) - 0.9), hole_box, edge)
        x0, y0, x1, y1 = t.box(*hole_box)
        for y in range(y0, y1):
            for x in range(x0, x1):
                v = clamp(0.5 - cut(x + 0.5, y + 0.5))
                if v > 0.0:
                    i = y * t.w + x
                    t.r[i] *= 1.0 - v
                    t.g[i] *= 1.0 - v
                    t.b[i] *= 1.0 - v
                    t.a[i] *= 1.0 - v
    ring = Stroke(t, 1.0)
    ring.ring(cx, cy, hub, 0.7)
    ring.paint(edge, core=0.85, add=False)
    fill(t, sdf(sd_circle(cx, cy, hub - 0.7)), (cx - hub, cy - hub, cx + hub, cy + hub), light, 0.9)
    fill(t, sdf(sd_circle(cx, cy, hub * 0.42)), (cx - hub, cy - hub, cx + hub, cy + hub), edge)


# Zebatki: modul 4 px (promien podzialowy = 2 * liczba zebow). Mala ma przerwe miedzy zebami na
# kierunkach 150 i 330 stopni, duza ma tam zeby - przy przesunieciach warstw (-35, 20) i (35, -20)
# zazebiaja sie, a przy predkosciach w stosunku 12:8 z przeciwnym znakiem zostaja zazebione.
GEAR_AXIS = math.radians(330.0)


def tex_gear_large(frame, count):
    """18 Clockwork: duze kolo, 12 zebow."""
    t = Tex(64)
    draw_gear(t, 32.0, 32.0, 12, 21.6, 26.6, GEAR_AXIS, 6.0, 6, 3.4, 13.0)
    return t


def tex_gear_small(frame, count):
    """18 Clockwork: male kolo, 8 zebow (dwie sztuki po przekatnej)."""
    t = Tex(48)
    draw_gear(t, 24.0, 24.0, 8, 13.6, 18.6, GEAR_AXIS + TAU / 16, 4.4, 4, 2.5, 8.6)
    return t


def leaf_cover(ax, ay, bx, by, width):
    """Lisc: czesc wspolna dwoch kol (soczewka) od A do B."""
    half, bulge = math.hypot(bx - ax, by - ay) / 2.0, width / 2.0
    radius = (half * half + bulge * bulge) / (2.0 * bulge)
    mx, my = (ax + bx) / 2.0, (ay + by) / 2.0
    nx, ny = -(by - ay) / (2.0 * half), (bx - ax) / (2.0 * half)
    shift = radius - bulge
    one, two = sd_circle(mx + nx * shift, my + ny * shift, radius), sd_circle(mx - nx * shift, my - ny * shift, radius)
    return lambda x, y: max(one(x, y), two(x, y))


def draw_leaf(t, ax, ay, bx, by, width, color, vein, alpha=1.0):
    shape = leaf_cover(ax, ay, bx, by, width)
    box = bounds([(ax, ay), (bx, by)], width)
    fill(t, sdf(lambda x, y: shape(x, y) - 0.8), box, mix(color, (0.0, 0.0, 0.0), 0.72), alpha)
    fill(t, sdf(shape), box, color, alpha)
    rib = Stroke(t, 0.5)
    rib.seg(ax, ay, bx, by, 0.3, 0.1)
    rib.paint(vein, core=0.8 * alpha, add=False)


def tex_vine_wreath(frame, count):
    """19 Verdant Wreath: wieniec z dwoch splecionych pedow, liscie i kwiaty."""
    t = Tex(112)
    c = 56.0
    rng = random.Random(1919)
    halo = Stroke(t, 9.0)
    halo.ring(c, c, 38.0, 1.0)
    halo.paint(rgb("#58d048"), core=0.0, glow=9.0, gk=0.3)
    greens = (rgb("#2f8f2a"), rgb("#58b83a"), rgb("#8fd64a"))
    for index in range(16):
        angle = index * TAU / 16 + (rng.random() - 0.5) * 0.12
        outward = index % 2 == 0
        ax, ay = polar(c, c, 38.0 + (2.0 if outward else -2.0), angle)
        bx, by = polar(ax, ay, 10.0 + rng.random() * 4.0, angle + (0.0 if outward else math.pi) + 0.75)
        draw_leaf(t, ax, ay, bx, by, 5.2, greens[index % 3], rgb("#1d5a1c"))
    for sign, tone in ((1.0, rgb("#3c7a22")), (-1.0, rgb("#5c9a2c"))):
        vine = Stroke(t, 1.0)
        vine.path([polar(c, c, 38.0 + sign * 3.4 * math.sin(6 * step * TAU / 96), step * TAU / 96) for step in range(96)],
                  1.3, closed=True)
        vine.paint(rgb("#143c12"), core=0.95, grow=0.8, add=False)
        vine.paint(tone, core=1.0, add=False)
    for index in range(6):
        angle = index * TAU / 6 + 0.26
        fx, fy = polar(c, c, 38.0, angle)
        for petal in range(5):
            px, py = polar(fx, fy, 2.7, angle + petal * TAU / 5)
            fill(t, sdf(sd_circle(px, py, 2.3)), (px - 4, py - 4, px + 4, py + 4), rgb("#8a2f5c"))
        for petal in range(5):
            px, py = polar(fx, fy, 2.7, angle + petal * TAU / 5)
            fill(t, sdf(sd_circle(px, py, 1.7)), (px - 4, py - 4, px + 4, py + 4), rgb("#ff9ccc") if index % 2 else rgb("#ffd0e6"))
        fill(t, sdf(sd_circle(fx, fy, 1.3)), (fx - 3, fy - 3, fx + 3, fy + 3), rgb("#ffe066"))
    return t


def tex_petal_drift(frame, count):
    """19 Verdant Wreath, nad postacia: platki i listki opadajace na ziemie w srodku wienca
    (z gory = z lewego gornego rogu). Srodek efektu w (64, 64), przesuniecie warstwy (-12, -12)."""
    t = Tex(104)
    c = 64.0
    rng = random.Random(2019)
    p = frame / count
    for index in range(9):
        gx, gy = polar(c, c, 4.0 + rng.random() * 26.0, rng.random() * TAU)
        phase, sway = rng.random(), 3.0 + rng.random() * 3.0
        life = (p + phase) % 1.0
        fall = clamp(life / 0.8)                              # ostatnia czesc zycia: lezy i gasnie
        height = 40.0 * (1.0 - fall)
        swing = math.sin(TAU * (fall * 1.5 + phase))
        x, y = lifted(gx, gy, height, sway * swing * (1.0 - fall))
        power = min(1.0, life * 6.0) * min(1.0, (1.0 - life) * 6.0)
        tilt = 0.9 * math.cos(TAU * (fall * 1.5 + phase)) + (0.4 if index % 2 else -0.4)
        dx, dy = 3.2 * math.cos(tilt), 3.2 * math.sin(tilt)
        if index % 3 == 0:
            draw_leaf(t, x - dx, y - dy, x + dx, y + dy, 3.0, rgb("#7ccc44"), rgb("#2c6a1e"), power)
        else:
            draw_leaf(t, x - dx, y - dy, x + dx, y + dy, 3.4, rgb("#ff9ccc") if index % 2 else rgb("#ffd8ea"), rgb("#c0507e"), power)
    return t


def tex_blood_crescents(frame, count):
    """20 Blood Moon: dwa sierpy krazace po przeciwnych stronach, rogami w kierunku ruchu."""
    t = Tex(120)
    c = 60.0
    for index in range(2):
        angle = index * math.pi
        mx, my = polar(c, c, 38.0, angle)
        tx, ty = -math.sin(angle), math.cos(angle)        # kierunek ruchu przy obrocie w prawo
        full, bite = sd_circle(mx, my, 11.5), sd_circle(mx + tx * 5.5, my + ty * 5.5, 9.6)
        moon = lambda x, y, full=full, bite=bite: max(full(x, y), -bite(x, y))
        box = (mx - 20, my - 20, mx + 20, my + 20)
        fill(t, lambda x, y, moon=moon: 0.5 * clamp(1.0 - moon(x, y) / 7.0) ** 2, box, rgb("#ff1a22"), add=True)
        fill(t, sdf(lambda x, y, moon=moon: moon(x, y) - 0.9), box, rgb("#3a0206"))

        def shade(x, y, mx=mx, my=my, tx=tx, ty=ty):
            back = clamp(0.5 - ((x - mx) * tx + (y - my) * ty) / 16.0)
            return mix(rgb("#9c0a12"), rgb("#ff5a48"), back ** 1.5)

        fill(t, sdf(moon), box, shade)
        # krople ciagnace sie za sierpem
        for drop in range(1, 5):
            dx, dy = polar(c, c, 38.0 + (drop % 2) * 2.0 - 1.0, angle - 0.36 - drop * 0.16)
            size = 2.4 - drop * 0.42
            fill(t, sdf(sd_circle(dx, dy, size + 0.7)), (dx - 5, dy - 5, dx + 5, dy + 5), rgb("#3a0206"), 0.9)
            fill(t, sdf(sd_circle(dx, dy, size)), (dx - 5, dy - 5, dx + 5, dy + 5), rgb("#d81420"))
    return t


def tex_blood_pulse(frame, count):
    """20 Blood Moon: kaluza pod stopami bijaca jak serce (dwa uderzenia) i fala po uderzeniu."""
    t = Tex(96)
    c = 48.0
    p = frame / count
    beat = math.exp(-((p - 0.10) / 0.06) ** 2) + 0.6 * math.exp(-((p - 0.34) / 0.07) ** 2)
    size = 19.0 + 3.5 * beat

    def pool(x, y):
        angle = math.atan2(y - c, x - c)
        edge = size * (1.0 + 0.09 * math.sin(3 * angle + 1.0) + 0.06 * math.sin(5 * angle + 2.3) + 0.04 * math.sin(8 * angle))
        return math.hypot(x - c, y - c) - edge

    box = (c - 30, c - 30, c + 30, c + 30)
    fill(t, lambda x, y: 0.45 * clamp(1.0 - pool(x, y) / 6.0) ** 2, box, rgb("#c00812"), add=True)
    fill(t, sdf(pool), box, lambda x, y: mix(rgb("#30020a"), rgb("#8a0610"), clamp(1.0 + pool(x, y) / 9.0) ** 2), 0.88)
    fill(t, lambda x, y: (0.25 + 0.5 * beat) * clamp(1.0 - math.hypot(x - c + 5, y - c + 6) / 9.0), box, rgb("#ff6a5a"), add=True)
    for start, strength in ((0.10, 1.0), (0.34, 0.6)):
        travel = (p - start) % 1.0
        if travel < 0.62:
            q = travel / 0.62
            wave = Stroke(t, 4.0)
            wave.ring(c, c, 22.0 + 19.0 * q, 0.7)
            wave.paint(rgb("#ff2a30"), core=0.9 * strength * (1.0 - q) ** 1.6, glow=4.0, gk=0.4 * strength * (1.0 - q) ** 1.6)
    return t


def tex_consecration(frame, count):
    """21 Consecration: krzyz swiatla lezacy na ziemi (rowno z kratkami); od srodka po ramionach
    biegnie blask."""
    t = Tex(120)
    c = 60.0
    p = frame / count
    gold, pale = rgb("#ffc93c"), rgb("#fff6d2")
    glow(t, c, c, 30, gold, 0.26, 1.5)
    edges = Stroke(t, 4.0)
    for arm in range(4):
        angle = arm * TAU / 4
        shape_points = rotate_points([(c + 9, c - 3.2), (c + 40, c - 9.0), (c + 47, c), (c + 40, c + 9.0), (c + 9, c + 3.2)], c, c, angle)
        shape = sd_polygon(shape_points)
        ux, uy = math.cos(angle), math.sin(angle)
        head = 9.0 + 44.0 * p

        def light(x, y, shape=shape, ux=ux, uy=uy, head=head):
            inside = clamp(0.5 - shape(x, y))
            if inside <= 0.0:
                return 0.0
            along = (x - c) * ux + (y - c) * uy
            return inside * (0.2 + 0.8 * max(0.0, 1.0 - abs(along - head) / 9.0) ** 1.5 * (1.0 - p) ** 0.5)

        fill(t, light, bounds(shape_points, 2), pale, add=True)
        edges.path(shape_points, 0.75)
        # romb miedzy ramionami
        dx, dy = polar(c, c, 25.0, angle + TAU / 8)
        edges.path([(dx, dy - 4.5), (dx + 4.5, dy), (dx, dy + 4.5), (dx - 4.5, dy)], 0.5, closed=True)
    edges.ring(c, c, 8.5, 0.75)
    edges.paint(gold, core=0.0, glow=4.0, gk=0.5)
    edges.paint(rgb("#ffe07a"), core=1.0)
    edges.paint(pale, core=0.8, grow=-0.4)
    return t


def tex_tendrils(frame, count):
    """22 Abyssal Tendrils: siedem macek wijacych sie od postaci na zewnatrz."""
    t = Tex(128)
    c = 64.0
    p = frame / count
    rng = random.Random(2222)
    body, rim, spot = rgb("#160520"), rgb("#8a4cff"), rgb("#e070ff")
    glow(t, c, c, 30, rgb("#5a1ca0"), 0.25)
    arms = Stroke(t, 5.0)
    marks = []
    for index in range(7):
        base = index * TAU / 7 + (rng.random() - 0.5) * 0.25
        reach = 38.0 + rng.random() * 10.0
        phase, waves = rng.random(), 1.25 + rng.random() * 0.5
        points = []
        for step in range(19):
            s = step / 18.0
            side = 10.0 * s ** 1.15 * math.sin(TAU * (waves * s - p + phase))
            x, y = polar(c, c, 6.0 + reach * s, base)
            points.append((x - math.sin(base) * side, y + math.cos(base) * side))
        arms.path(points, 3.6, 0.5)
        marks.append(points)
    arms.dot(c, c, 9.5)
    arms.paint(rim, core=0.0, glow=5.0, gk=0.6)
    arms.paint(rgb("#3a1466"), core=1.0, grow=0.7, add=False)
    arms.paint(body, core=0.96, add=False)
    for points in marks:
        for step in (5, 8, 11, 14):
            glow(t, points[step][0], points[step][1], 2.2, spot, 0.85)
        glow(t, points[-1][0], points[-1][1], 4.0, spot, 0.9)
    eye = Stroke(t, 3.0)
    eye.ring(c, c, 6.0, 0.6)
    eye.paint(rim, core=0.7, glow=3.0, gk=0.35)
    return t


# Elipsy sa rzutami trzech kolowych orbit; pierwsza lezy w poprzek sylwetki, dwie pozostale
# symetrycznie po obu stronach jej osi (os sylwetki to 45 stopni).
ORBITS = ((math.radians(135), 0.00, 1, "#ffd24a"), (math.radians(15), 0.37, 1, "#55e0ff"), (math.radians(75), 0.71, -1, "#ff6f9c"))
ORBIT_RX, ORBIT_RY = 46.0, 15.0


def orbit_point(c, turn, u):
    ex, ey = ORBIT_RX * math.cos(u), ORBIT_RY * math.sin(u)
    return c + ex * math.cos(turn) - ey * math.sin(turn), c + ex * math.sin(turn) + ey * math.cos(turn)


def tex_orrery_rings(frame, count):
    """23 Orrery, pod postacia: trzy orbity (cale)."""
    t = Tex(112)
    rings = Stroke(t, 3.0)
    for turn, _, _, _ in ORBITS:
        rings.ellipse(56.0, 56.0, ORBIT_RX, ORBIT_RY, turn, half=0.45, steps=72)
    rings.paint(rgb("#7f9be0"), core=0.6, glow=3.0, gk=0.22)
    return t


ORRERY_BASE = None


def tex_orrery_planets(frame, count):
    """23 Orrery, nad postacia: blizsze polowki orbit i trzy planety ze smuga. Blizsza polowka
    orbity to ta od strony prawego dolnego rogu (tak wychodzi z rzutu gry). Planeta po dalszej
    stronie jest mniejsza i ciemniejsza, a za sylwetka znika - caly ruch siedzi w jednej
    teksturze, wiec nic nie moze sie rozjechac z warstwa pod postacia."""
    global ORRERY_BASE
    c = 56.0

    def depth_at(x, y):
        return clamp(((x - c) + (y - c)) / 14.0, -1.0, 1.0)

    if ORRERY_BASE is None:
        ORRERY_BASE = Tex(112)
        near = Stroke(ORRERY_BASE, 3.0)
        for turn, _, _, _ in ORBITS:
            near.ellipse(c, c, ORBIT_RX, ORBIT_RY, turn, half=0.5, steps=80,
                         k=lambda u, turn=turn: clamp(depth_at(*orbit_point(c, turn, u)) * 1.6))
        near.paint(rgb("#a9c0ff"), core=0.8, glow=3.0, gk=0.28)
    t = ORRERY_BASE.copy()
    p = frame / count

    def seen(x, y, depth):
        if depth >= 0.0:
            return 1.0
        return clamp((body_distance(x - c, y - c) - 6.0) / 2.5)

    for turn, phase, direction, color in ORBITS:
        tint = rgb(color)
        head = TAU * (p * direction + phase)
        trail = Stroke(t, 3.0)
        previous = None
        for step in range(13):
            u = head - direction * step * 0.085
            x, y = orbit_point(c, turn, u)
            depth = depth_at(x, y)
            k = (1.0 - step / 12.0) ** 1.5 * (0.72 + 0.28 * depth) * seen(x, y, depth)
            if previous:
                trail.seg(previous[0], previous[1], x, y, previous[3], 0.2 + 0.9 * (1 - step / 12.0), previous[2], k)
            previous = (x, y, k, 0.2 + 0.9 * (1 - step / 12.0))
        trail.paint(tint, core=0.8, glow=3.0, gk=0.4)
        x, y = orbit_point(c, turn, head)
        depth = depth_at(x, y)
        power = (0.7 + 0.3 * depth) * seen(x, y, depth)
        size = 2.1 + 0.6 * depth
        glow(t, x, y, size * 2.6, tint, 0.8 * power)
        fill(t, sdf(sd_circle(x, y, size)), (x - 5, y - 5, x + 5, y + 5), mix(tint, (1.0, 1.0, 1.0), 0.45), power)
        fill(t, sdf(sd_circle(x - 0.6, y - 0.6, size * 0.45)), (x - 5, y - 5, x + 5, y + 5), (1.0, 1.0, 1.0), 0.9 * power)
    return t


def draw_sword(t, x, y, angle, length, width):
    """Miecz o srodku ciezkosci w (x, y), ostrzem w kierunku angle."""
    ux, uy = math.cos(angle), math.sin(angle)
    vx, vy = -uy, ux

    def at(along, across):
        return x + ux * along + vx * across, y + uy * along + vy * across

    blade_start, blade_end = -length * 0.22, length * 0.62
    blade = [at(blade_end, 0), at(blade_end - width * 1.5, width / 2), at(blade_start, width / 2),
             at(blade_start, -width / 2), at(blade_end - width * 1.5, -width / 2)]
    guard = [at(blade_start, width * 1.35), at(blade_start - 1.8, width * 1.35), at(blade_start - 1.8, -width * 1.35), at(blade_start, -width * 1.35)]
    grip = [at(blade_start - 1.8, 0.9), at(-length * 0.38, 0.9), at(-length * 0.38, -0.9), at(blade_start - 1.8, -0.9)]
    dark = rgb("#11151f")
    for shape in (blade, guard, grip):
        outline = sd_polygon(shape)
        fill(t, sdf(lambda px, py, outline=outline: outline(px, py) - 0.9), bounds(shape, 3), dark)
    px, py = at(-length * 0.38 - 1.0, 0)
    fill(t, sdf(sd_circle(px, py, 2.4)), (px - 4, py - 4, px + 4, py + 4), dark)
    steel = sd_polygon(blade)

    def shade(sx, sy):
        across = ((sx - x) * vx + (sy - y) * vy) / (width / 2)
        return mix(rgb("#8f9bb0"), rgb("#f4f8ff"), clamp(0.5 - across * 0.6))

    fill(t, sdf(steel), bounds(blade, 2), shade)
    fuller = Stroke(t, 0.5)
    fx0, fy0 = at(blade_start + 1.0, 0)
    fx1, fy1 = at(blade_end - width * 2.0, 0)
    fuller.seg(fx0, fy0, fx1, fy1, 0.35)
    fuller.paint(rgb("#5c6880"), core=0.75, add=False)
    fill(t, sdf(sd_polygon(guard)), bounds(guard, 2), rgb("#e0b040"))
    fill(t, sdf(sd_polygon(grip)), bounds(grip, 2), rgb("#6a3f1c"))
    fill(t, sdf(sd_circle(px, py, 1.6)), (px - 4, py - 4, px + 4, py + 4), rgb("#f0c860"))


def tex_blade_ring(frame, count):
    """24 Blade Dance: cztery miecze lecace po okregu ostrzem naprzod, za kazdym smuga."""
    t = Tex(120)
    c = 60.0
    for index in range(4):
        angle = index * TAU / 4
        trail = Stroke(t, 4.0)
        steps = 14
        for step in range(steps):
            a0, a1 = angle - 0.30 - step * 0.055, angle - 0.30 - (step + 1) * 0.055
            x0, y0 = polar(c, c, 41.0, a0)
            x1, y1 = polar(c, c, 41.0, a1)
            trail.seg(x0, y0, x1, y1, 1.6 * (1 - step / steps) + 0.2, 1.6 * (1 - (step + 1) / steps) + 0.2,
                      (1 - step / steps) ** 1.4, (1 - (step + 1) / steps) ** 1.4)
        trail.paint(rgb("#8fe4ff"), core=0.6, glow=4.0, gk=0.35)
        x, y = polar(c, c, 41.0, angle)
        draw_sword(t, x, y, angle + TAU / 4, 32.0, 5.0)
    return t


def tex_blade_daggers(frame, count):
    """24 Blade Dance: trzy sztylety przy stopach, ostrzami na zewnatrz (kreca sie w druga strone)."""
    t = Tex(64)
    c = 32.0
    ring = Stroke(t, 3.0)
    ring.ring(c, c, 8.0, 0.5)
    ring.paint(rgb("#8fe4ff"), core=0.5, glow=3.0, gk=0.3)
    for index in range(3):
        angle = index * TAU / 3 + 0.5
        x, y = polar(c, c, 16.5, angle)
        draw_sword(t, x, y, angle, 19.0, 3.6)
    return t


def hexagon(cx, cy, radius):
    return [polar(cx, cy, radius, corner * TAU / 6 - TAU / 12) for corner in range(6)]


def tex_honeycomb(frame, count):
    """25 Honeycomb Ward: plaster 37 komorek; po komorkach przechodzi spiralna fala swiatla."""
    t = Tex(112)
    c = 56.0
    p = frame / count
    size = 7.6
    amber, bright = rgb("#ffab1a"), rgb("#ffe27a")
    lines = Stroke(t, 3.0)
    for q in range(-3, 4):
        for r in range(-3, 4):
            if abs(q + r) > 3:
                continue
            cx, cy = c + size * math.sqrt(3.0) * (q + r / 2.0), c + size * 1.5 * r
            ring = max(abs(q), abs(r), abs(q + r))
            lines.path(hexagon(cx, cy, size), 0.45, closed=True, k0=1.0 if ring < 3 else 1.25)
            if ring == 0:
                continue
            turn = math.atan2(cy - c, cx - c) / TAU
            wave = (p + turn + ring * 0.12) % 1.0
            power = max(0.0, 1.0 - wave * 2.4) ** 1.4
            if power > 0.03:
                cell = sd_polygon(hexagon(cx, cy, size - 1.5))
                fill(t, sdf(cell), (cx - size, cy - size, cx + size, cy + size), mix(amber, bright, power), 0.85 * power, add=True)
    lines.paint(amber, core=0.8, glow=3.0, gk=0.3)
    glow(t, c, c, 9.0, bright, 0.5 + 0.3 * math.sin(TAU * p))
    return t


def tex_constellation(frame, count):
    """26 Constellation: gwiazdozbior - gwiazdy polaczone cienkimi liniami, mrugaja."""
    t = Tex(128)
    c = 64.0
    p = frame / count
    rng = random.Random(2626)
    stars = []
    while len(stars) < 14:
        x, y = polar(c, c, 17.0 + rng.random() * 34.0, rng.random() * TAU)
        if all(math.hypot(x - sx, y - sy) > 14.0 for sx, sy, *_ in stars):
            stars.append((x, y, 1 + int(rng.random() * 3), rng.random(), 1 + int(rng.random() * 2)))
    for x, y, radius, tint in ((40, 46, 30, "#3a2a9c"), (86, 58, 32, "#1c4aa8"), (58, 92, 26, "#5a2a8c")):
        glow(t, x, y, radius, rgb(tint), 0.13, 1.5)
    order = sorted(range(len(stars)), key=lambda i: math.atan2(stars[i][1] - c, stars[i][0] - c))
    lines = Stroke(t, 2.0)
    for index, star in enumerate(order):
        other = order[(index + 1) % len(order)]
        ax, ay, bx, by = stars[star][0], stars[star][1], stars[other][0], stars[other][1]
        if math.hypot(bx - ax, by - ay) < 40.0:
            lines.seg(ax, ay, bx, by, 0.35)
    lines.seg(stars[order[0]][0], stars[order[0]][1], stars[order[5]][0], stars[order[5]][1], 0.3)
    lines.seg(stars[order[3]][0], stars[order[3]][1], stars[order[9]][0], stars[order[9]][1], 0.3)
    lines.paint(rgb("#5f86ff"), core=0.6, glow=2.0, gk=0.18)
    for index, (x, y, magnitude, phase, beats) in enumerate(stars):
        twinkle = 0.62 + 0.38 * math.sin(TAU * (p * beats + phase))
        tint = rgb("#ffe7a0") if index % 5 == 0 else rgb("#dfeaff")
        glow(t, x, y, 2.5 + magnitude * 1.8, tint, 0.85 * twinkle)
        fill(t, sdf(sd_circle(x, y, 0.5 + 0.38 * magnitude)), (x - 3, y - 3, x + 3, y + 3), (1.0, 1.0, 1.0), add=True)
        if magnitude == 3:
            sparkle(t, x, y, 3.0 + 4.5 * twinkle, tint, 0.9 * twinkle)
    return t


def gale(size, inner, outer, arcs, seed, leaves=0):
    """27 Whirlwind: smugi wiatru widziane z gory - krotkie spirale z glowa z przodu i gasnacym
    ogonem. Trzy takie tekstury kreca sie z roznymi predkosciami (srodek najszybciej)."""
    t = Tex(size)
    c = size / 2.0
    rng = random.Random(seed)
    sand, pale = rgb("#d6ccac"), rgb("#fffaea")
    streaks = Stroke(t, 3.0)
    for index in range(arcs):
        start = index * TAU / arcs + rng.random() * 0.5
        radius = inner + (outer - inner) * rng.random()
        sweep = 1.0 + rng.random() * 0.9
        points = [polar(c, c, radius + 9.0 * step / 14.0, start - sweep * step / 14.0) for step in range(15)]
        streaks.path(points, 1.3 if size > 70 else 1.0, 0.2, 1.0, 0.0)
    streaks.paint(sand, core=0.8, glow=3.0, gk=0.3)
    streaks.paint(pale, core=0.65, grow=-0.5)
    tones = (rgb("#d8742a"), rgb("#b8922e"), rgb("#a8482a"), rgb("#c8a83a"))
    for index in range(leaves):
        angle = index * TAU / leaves + 0.6 + rng.random() * 0.4
        x, y = polar(c, c, inner + (outer - inner) * rng.random(), angle)
        tilt = angle + TAU / 4 + (rng.random() - 0.5) * 1.2
        draw_leaf(t, x - 3.6 * math.cos(tilt), y - 3.6 * math.sin(tilt), x + 3.6 * math.cos(tilt), y + 3.6 * math.sin(tilt),
                  3.4, tones[index % 4], rgb("#5a2a10"))
    return t


def tex_gale_inner(frame, count):
    return gale(64, 8.0, 15.0, 5, 2701)


def tex_gale_mid(frame, count):
    return gale(96, 24.0, 32.0, 7, 2702, 3)


def tex_gale_outer(frame, count):
    return gale(128, 40.0, 48.0, 8, 2703, 4)


# Te same smugi bez lisci - dla 62 Tornado (prosba usera 24.11.2026: "z /rune 62 usun liscie").
# Liscie sa losowane po smugach, wiec smugi wychodza identyczne jak w gale-mid / gale-outer z 27.
def tex_gale_mid_bare(frame, count):
    return gale(96, 24.0, 32.0, 7, 2702)


def tex_gale_outer_bare(frame, count):
    return gale(128, 40.0, 48.0, 8, 2703)


# Sciezki plytki w cwiartce "wschod" (|y| < x); pozostale trzy to obroty o 90 stopni.
CIRCUIT_TRACES = (
    ((8, -2), (18, -2), (24, -8), (38, -8), (44, -14)),
    ((8, 3), (26, 3), (32, 9), (48, 9)),
    ((8, 6), (14, 6), (22, 14), (34, 14), (40, 20)),
    ((9, 9), (22, 22), (22, 34), (22, 41)),
)


def tex_circuit(frame, count):
    """28 Arcane Circuit: sciezki jak na plytce drukowanej; od ukladu w srodku biegna impulsy."""
    t = Tex(112)
    c = 56.0
    p = frame / count
    green, hot = rgb("#18c860"), rgb("#c8ffd8")
    traces = []
    for quarter in range(4):
        for index, trace in enumerate(CIRCUIT_TRACES):
            points = rotate_points([(c + x, c + y) for x, y in trace], c, c, quarter * TAU / 4)
            traces.append((points, (index * 0.23 + quarter * 0.11) % 1.0))
    base = Stroke(t, 2.5)
    for points, _ in traces:
        base.path(points, 0.55)
        base.ring(points[-1][0], points[-1][1], 2.2, 0.55)
    base.path([(c - 8, c - 8), (c + 8, c - 8), (c + 8, c + 8), (c - 8, c + 8)], 0.7, closed=True)
    base.path([(c - 4, c - 4), (c + 4, c - 4), (c + 4, c + 4), (c - 4, c + 4)], 0.45, closed=True)
    base.paint(green, core=0.7, glow=2.5, gk=0.22)
    pulses = Stroke(t, 4.0)
    for points, phase in traces:
        lengths = [math.hypot(points[i + 1][0] - points[i][0], points[i + 1][1] - points[i][1]) for i in range(len(points) - 1)]
        total = sum(lengths)
        travel = (p + phase) % 1.0
        head = travel * (total + 12.0)

        def along(distance):
            for i, length in enumerate(lengths):
                if distance <= length:
                    u = distance / length
                    return points[i][0] + (points[i + 1][0] - points[i][0]) * u, points[i][1] + (points[i + 1][1] - points[i][1]) * u
                distance -= length
            return points[-1]

        previous = None
        for step in range(9):
            distance = head - step * 1.4
            if 0.0 <= distance <= total:
                x, y = along(distance)
                k = (1.0 - step / 9.0) ** 1.3
                if previous:
                    pulses.seg(previous[0], previous[1], x, y, 0.85, 0.85, previous[2], k)
                previous = (x, y, k)
            else:
                previous = None
        arrival = clamp(1.0 - abs(head - total) / 7.0)
        if arrival > 0.0:
            glow(t, points[-1][0], points[-1][1], 6.0, hot, arrival)
    pulses.paint(green, core=0.0, glow=4.0, gk=0.6)
    pulses.paint(hot, core=1.0)
    glow(t, c, c, 12.0, hot, 0.35 + 0.3 * math.sin(TAU * p) ** 2)
    return t


def wraithfire(frame, count, front):
    """29 Wraithfire: widmowy ogien obejmujacy sylwetke. Jezyki wychodza z ziemi wokol stop i ida
    w gore wzdluz postaci (po przekatnej rzutu), zbiegajac sie nad glowa. Tekstura "za postacia"
    ma wysokie jezyki po obu bokach sylwetki, "przed postacia" niskie przy stopach i lydkach -
    postac stoi w srodku ognia. Srodek efektu w (56, 56) - warstwy maja przesuniecie (-4, -4)."""
    t = Tex(104)
    c = 56.0
    p = frame / count
    rng = random.Random(2929 if front else 2930)
    outer, hot = Stroke(t, 5.0), Stroke(t, 1.0)
    tongues = 6 if front else 9
    for index in range(tongues):
        spread = (index / (tongues - 1.0) - 0.5) * (26.0 if front else 40.0)
        phase, waves = rng.random(), 1.1 + rng.random() * 0.6
        pulse = 1.0 + 0.10 * math.sin(TAU * (p + phase))
        if front:
            length = (10.0 + rng.random() * 9.0) * pulse
            start, width = -6.0, 2.4
        else:
            length = (53.0 - 0.9 * abs(spread) + rng.random() * 5.0) * pulse
            start, width = -5.0 + rng.random() * 4.0, 4.4 - 0.06 * abs(spread)
        points = []
        for step in range(15):
            q = step / 14.0
            sway = (1.5 + 3.5 * q) * q * math.sin(TAU * (waves * q - p + phase))
            # im wyzej, tym blizej osi: jezyki zbiegaja sie w jeden plomien nad glowa
            points.append(lifted(c + FEET[0], c + FEET[1], start + length * q, spread * (1.0 - 0.55 * q * q) + sway))
        outer.path(points, width, 0.25)
        hot.path(points[:8], width * 0.42, 0.1)
        if not front:
            mote = (p * (1 + index % 2) + phase) % 1.0
            mx, my = lifted(points[-1][0], points[-1][1], 2.0 + 8.0 * mote, 2.0 * math.sin(TAU * (mote + phase)))
            glow(t, mx, my, 2.4, rgb("#c8ff8a"), 0.8 * (1.0 - mote) * min(1.0, mote * 6.0))
    outer.paint(rgb("#0c7a30"), core=0.0, glow=5.0, gk=0.55, grow=0.5)
    outer.paint(rgb("#18a844"), core=0.9, grow=0.4, add=False)
    outer.paint(rgb("#4be06a"), core=1.0, grow=-0.7, add=False)
    hot.paint(rgb("#b4ff7a"), core=1.0, add=False)
    hot.paint(rgb("#f2ffd6"), core=0.9, grow=-0.6, add=False)
    return t


def tex_wraithfire_back(frame, count):
    return wraithfire(frame, count, False)


def tex_wraithfire_front(frame, count):
    return wraithfire(frame, count, True)


def tex_chains(frame, count):
    """30 Chains of Fate: cztery lancuchy od postaci po przekatnych; po ogniwach biegnie blask."""
    t = Tex(128)
    c = 64.0
    p = frame / count
    iron, light, dark, rose = rgb("#7c8494"), rgb("#d4dae6"), rgb("#14161c"), rgb("#ff4f9a")
    links, edges, shine = Stroke(t, 2.0), Stroke(t, 2.0), []
    for arm in range(4):
        angle = TAU / 8 + arm * TAU / 4
        ux, uy = math.cos(angle), math.sin(angle)
        for index in range(11):
            distance = 15.0 + index * 5.2
            shake = 0.9 * math.sin(TAU * (p * 2 + index * 0.21 + arm * 0.25)) * index / 10.0
            x, y = c + ux * distance - uy * shake, c + uy * distance + ux * shake
            if index % 2 == 0:
                links.ellipse(x, y, 3.9, 2.3, angle, half=0.75, steps=14)
            else:
                edges.seg(x - ux * 2.6, y - uy * 2.6, x + ux * 2.6, y + uy * 2.6, 1.05)
            wave = (p - index / 11.0 + arm * 0.5) % 1.0     # blask idzie od konca do postaci
            shine.append((x, y, max(0.0, 1.0 - wave * 3.2) ** 1.5))
        ex, ey = c + ux * 72.0, c + uy * 72.0
        lock = [(ex + ux * 5.5, ey + uy * 5.5), (ex - uy * 3.6, ey + ux * 3.6), (ex - ux * 5.5, ey - uy * 5.5), (ex + uy * 3.6, ey - ux * 3.6)]
        shape = sd_polygon(lock)
        fill(t, lambda x, y, shape=shape: 0.55 * clamp(1.0 - shape(x, y) / 6.0) ** 2, bounds(lock, 7), rose, add=True)
        fill(t, sdf(lambda x, y, shape=shape: shape(x, y) - 0.9), bounds(lock, 3), dark)
        fill(t, sdf(shape), bounds(lock, 2), mix(rose, (1.0, 1.0, 1.0), 0.35))
    for stroke in (edges, links):
        stroke.paint(dark, core=0.95, grow=0.8, add=False)
        stroke.paint(iron, core=1.0, add=False)
        stroke.paint(light, core=0.85, grow=-0.45, add=False)
    hub = Stroke(t, 3.0)
    hub.ring(c, c, 11.5, 1.2)
    hub.paint(dark, core=0.95, grow=0.8, add=False)
    hub.paint(iron, core=1.0, add=False)
    hub.paint(rose, core=0.0, glow=3.0, gk=0.35 + 0.25 * math.sin(TAU * p))
    for x, y, power in shine:
        if power > 0.03:
            glow(t, x, y, 6.5, rose, 0.95 * power)
            glow(t, x, y, 2.5, (1.0, 0.9, 0.95), 0.8 * power)
    return t


def tex_ouroboros(frame, count):
    """31 Ouroboros: waz pozerajacy wlasny ogon; pelznie w kolo (obrot warstwy), glowa naprzod."""
    t = Tex(112)
    c = 56.0
    radius = 38.0
    dark, green, light, gold = rgb("#06261c"), rgb("#1c9468"), rgb("#74e6ae"), rgb("#f2c84e")
    aura = Stroke(t, 8.0)
    aura.ring(c, c, radius, 2.0)
    aura.paint(rgb("#2fd08c"), core=0.0, glow=8.0, gk=0.28)
    steps = 132
    first, last = 0.16, TAU - 0.02            # ogon zaczyna sie w pysku, szyja konczy tuz przed glowa
    angles = [first + (last - first) * i / steps for i in range(steps + 1)]
    body = Stroke(t, 1.5)
    body.path([polar(c, c, radius, a) for a in angles], 0.9, 5.4)
    body.paint(dark, core=1.0, grow=0.9, add=False)
    body.paint(green, core=1.0, add=False)
    back = Stroke(t, 0.5)
    back.path([polar(c, c, radius + 0.2 + 2.4 * i / steps, a) for i, a in enumerate(angles)], 0.2, 1.5)
    back.paint(light, core=0.85, add=False)
    belly = Stroke(t, 0.5)
    belly.path([polar(c, c, radius - 0.3 - 3.0 * i / steps, a) for i, a in enumerate(angles)], 0.15, 1.0)
    belly.paint(gold, core=0.8, add=False)
    marks = Stroke(t, 0.5)
    for i in range(14, steps, 4):
        wide = 0.9 + 4.5 * i / steps
        ax, ay = polar(c, c, radius - wide * 0.75, angles[i] - 0.025)
        bx, by = polar(c, c, radius + wide * 0.75, angles[i] + 0.025)
        marks.seg(ax, ay, bx, by, 0.28)
    marks.paint(dark, core=0.5, add=False)
    # glowa: lezy na kacie 0, pyskiem w strone rosnacego kata (tam, gdzie ogon)
    hx, hy = polar(c, c, radius, 0.04)
    heading = TAU / 4 + 0.04

    def at(along, across):
        return (hx + along * math.cos(heading) - across * math.sin(heading),
                hy + along * math.sin(heading) + across * math.cos(heading))

    head = [at(10.5, 0.0), at(5.0, 5.2), at(-3.0, 6.4), at(-8.0, 4.0), at(-8.0, -4.0), at(-3.0, -6.4), at(5.0, -5.2)]
    shape = sd_polygon(head)
    fill(t, sdf(lambda x, y: shape(x, y) - 1.0), bounds(head, 3), dark)
    fill(t, sdf(shape), bounds(head, 2), lambda x, y: mix(green, light, clamp(0.5 + ((x - hx) * math.cos(heading) + (y - hy) * math.sin(heading)) / 20.0)))
    jaw = Stroke(t, 0.5)
    jaw.seg(*at(10.5, 0.0), *at(1.5, 0.0), 0.5)
    jaw.paint(dark, core=0.9, add=False)
    for side in (-1, 1):
        ex, ey = at(-0.5, 3.4 * side)
        fill(t, sdf(sd_circle(ex, ey, 1.9)), (ex - 3, ey - 3, ex + 3, ey + 3), gold)
        fill(t, sdf(sd_circle(ex, ey, 0.8)), (ex - 3, ey - 3, ex + 3, ey + 3), rgb("#7a0c10"))
    return t


def tex_yinyang(frame, count):
    """32 Equilibrium: taijitu - jedyny efekt z pelnych, kryjacych plam czerni i bieli."""
    t = Tex(96)
    c = 48.0
    radius = 27.0
    white, black = rgb("#f1f0ea"), rgb("#14131a")
    halo = Stroke(t, 7.0)
    halo.ring(c, c, radius, 1.0)
    halo.paint(rgb("#dfe4ff"), core=0.0, glow=7.0, gk=0.4)

    def classify(x, y):
        dx, dy = x - c, y - c
        if dx * dx + dy * dy > radius * radius:
            return -1
        up, down = math.hypot(dx, dy + radius / 2), math.hypot(dx, dy - radius / 2)
        if up < radius / 6.5:
            return 1
        if down < radius / 6.5:
            return 0
        if up < radius / 2:
            return 0
        if down < radius / 2:
            return 1
        return 0 if dx < 0 else 1

    fill_regions(t, classify, (c - radius - 1, c - radius - 1, c + radius + 1, c + radius + 1), (white, black), 0.96)
    rim = Stroke(t, 1.0)
    rim.ring(c, c, radius, 0.9)
    rim.paint(rgb("#8f90a4"), core=0.95, add=False)
    for angle, tone, edge in ((0.0, white, rgb("#8f90a4")), (math.pi, black, rgb("#c9cade"))):
        x, y = polar(c, c, 38.0, angle)
        glow(t, x, y, 7.0, rgb("#dfe4ff"), 0.45)
        fill(t, sdf(sd_circle(x, y, 4.2)), (x - 6, y - 6, x + 6, y + 6), edge)
        fill(t, sdf(sd_circle(x, y, 3.2)), (x - 6, y - 6, x + 6, y + 6), tone)
    return t


def tex_compass_rose(frame, count):
    """33 Compass Rose: roza wiatrow - gwiazda z ostrych, dwubarwnych promieni, rowno z kratkami."""
    t = Tex(120)
    c = 60.0
    dark = rgb("#0e1430")
    scale = Stroke(t, 3.0)
    scale.ring(c, c, 27.0, 0.5)
    scale.ring(c, c, 31.0, 0.4)
    for tick in range(32):
        ax, ay = polar(c, c, 27.0, tick * TAU / 32)
        bx, by = polar(c, c, 31.0 if tick % 2 else 33.5, tick * TAU / 32)
        scale.seg(ax, ay, bx, by, 0.35)
    scale.paint(rgb("#e8b83c"), core=0.9, glow=3.0, gk=0.25)

    def ray(angle, length, base, turn, light, shade):
        tip = polar(c, c, length, angle)
        left, right = polar(c, c, base, angle - turn), polar(c, c, base, angle + turn)
        whole = sd_polygon([(c, c), left, tip, right])
        fill(t, sdf(lambda x, y: whole(x, y) - 0.9), bounds([(c, c), left, tip, right], 3), dark)
        fill(t, sdf(sd_polygon([(c, c), left, tip])), bounds([(c, c), left, tip], 2), light)
        fill(t, sdf(sd_polygon([(c, c), tip, right])), bounds([(c, c), tip, right], 2), shade)

    for index in range(8):
        ray(index * TAU / 8 + TAU / 16, 21.0, 7.0, TAU / 16, rgb("#f0c860"), rgb("#9a6c1c"))
    for index in range(4):
        ray(index * TAU / 4 + TAU / 8, 35.0, 9.5, TAU / 8, rgb("#d4defc"), rgb("#2c3f84"))
    for index in range(4):
        ray(index * TAU / 4, 52.0, 9.5, TAU / 8, rgb("#fbeec0"), rgb("#1f2f6c"))
    return t


def tex_compass_needle(frame, count):
    """33 Compass Rose: igla szukajaca polnocy - kolysze sie wokol kierunku "w gore mapy"."""
    t = Tex(72)
    c = 36.0
    p = frame / count
    angle = -TAU / 4 + 0.5 * math.sin(TAU * p) + 0.14 * math.sin(2 * TAU * p + 1.0)
    dark = rgb("#16090c")
    for turn, light, shade in ((0.0, rgb("#ff5a4a"), rgb("#a8121c")), (math.pi, rgb("#f4f4f8"), rgb("#9aa0b4"))):
        tip = polar(c, c, 27.0, angle + turn)
        left, right = polar(c, c, 4.0, angle + turn - TAU / 4), polar(c, c, 4.0, angle + turn + TAU / 4)
        whole = sd_polygon([left, tip, right])
        fill(t, sdf(lambda x, y, whole=whole: whole(x, y) - 0.9), bounds([left, tip, right], 3), dark)
        fill(t, sdf(sd_polygon([(c, c), left, tip])), bounds([left, tip, right], 2), light)
        fill(t, sdf(sd_polygon([(c, c), tip, right])), bounds([left, tip, right], 2), shade)
    fill(t, sdf(sd_circle(c, c, 3.6)), (c - 5, c - 5, c + 5, c + 5), dark)
    fill(t, sdf(sd_circle(c, c, 2.6)), (c - 5, c - 5, c + 5, c + 5), rgb("#f0c860"))
    return t


def tex_web(frame, count):
    """34 Widow's Web: pajeczyna z kroplami rosy; po jednej nici chodzi pajak."""
    t = Tex(120)
    c = 60.0
    p = frame / count
    rng = random.Random(3434)
    spokes = [index * TAU / 11 + (rng.random() - 0.5) * 0.22 for index in range(11)]
    silk = Stroke(t, 2.0)
    for angle in spokes:
        silk.seg(c, c, *polar(c, c, 54.0, angle), 0.32)
    joints = []
    for ring in range(7):
        radius = 9.0 + 7.4 * ring
        for index, angle in enumerate(spokes):
            other = spokes[(index + 1) % 11] + (TAU if index == 10 else 0.0)
            start, end = polar(c, c, radius, angle), polar(c, c, radius, other)
            sag = polar(c, c, radius * 0.86, (angle + other) / 2)
            silk.path(bezier(start, sag, end, 6), 0.3)
            joints.append(start)
    silk.paint(rgb("#aab8d8"), core=0.0, glow=2.0, gk=0.22)
    silk.paint(rgb("#eef2fb"), core=0.8)
    for index in range(16):
        x, y = joints[int(rng.random() * len(joints))]
        phase, beats = rng.random(), 1 + int(rng.random() * 2)
        power = max(0.0, math.sin(TAU * (p * beats + phase))) ** 2
        glow(t, x, y, 2.6, rgb("#cfeaff"), 0.35 + 0.5 * power)
        if power > 0.5:
            sparkle(t, x, y, 3.2 * power, rgb("#ffffff"), power)
    # pajak na czwartej nici: wedruje tam i z powrotem
    angle = spokes[3]
    turn = math.sin(TAU * p)
    sx, sy = polar(c, c, 30.0 + 13.0 * turn, angle)
    facing = angle if math.cos(TAU * p) >= 0 else angle + math.pi
    black = rgb("#120c10")
    legs = Stroke(t, 1.0)
    for side in (-1, 1):
        for leg in range(4):
            spread = facing + side * (0.75 + leg * 0.5) + 0.18 * math.sin(TAU * (4 * p + leg * 0.25 + (0.5 if side < 0 else 0.0)))
            kx, ky = polar(sx, sy, 3.6, spread)
            fx, fy = polar(kx, ky, 3.4, spread + side * 0.7)
            legs.seg(sx, sy, kx, ky, 0.45)
            legs.seg(kx, ky, fx, fy, 0.35)
    legs.paint(rgb("#3c3040"), core=0.9, grow=0.5, add=False)
    legs.paint(black, core=1.0, add=False)
    ax, ay = polar(sx, sy, 2.6, facing + math.pi)
    hx, hy = polar(sx, sy, 2.0, facing)
    for x, y, size in ((ax, ay, 3.1), (hx, hy, 1.9)):
        fill(t, sdf(sd_circle(x, y, size + 0.6)), (x - 5, y - 5, x + 5, y + 5), rgb("#3c3040"))
        fill(t, sdf(sd_circle(x, y, size)), (x - 5, y - 5, x + 5, y + 5), black)
    fill(t, sdf(sd_circle(ax, ay, 1.1)), (ax - 3, ay - 3, ax + 3, ay + 3), rgb("#e0202c"))
    return t


def tex_lotus(frame, count):
    """35 Lotus Bloom: kwiat widziany z gory - trzy okolki platkow rozchylaja sie i stulaja."""
    t = Tex(112)
    c = 56.0
    opened = 0.5 - 0.5 * math.cos(TAU * frame / count)
    glow(t, c, c, 52, rgb("#ff5fa8"), 0.2, 1.4)
    rings = ((8, 0.0, 13.0, 39.0 + 9.0 * opened, 12.5 + 3.0 * opened, "#d2387e", "#ff9cc8"),
             (8, TAU / 16, 8.0, 27.0 + 7.0 * opened, 10.0 + 2.0 * opened, "#f56aa8", "#ffc4dc"),
             (6, 0.2 * opened, 4.0, 15.0 + 5.0 * opened, 7.0 + 1.5 * opened, "#ffaed2", "#fff0f6"))
    for petals, turn, base, tip, width, tone, vein in rings:
        for index in range(petals):
            angle = turn + index * TAU / petals
            ax, ay = polar(c, c, base, angle)
            bx, by = polar(c, c, tip, angle)
            draw_leaf(t, ax, ay, bx, by, width, rgb(tone), rgb(vein))
    fill(t, sdf(sd_circle(c, c, 5.6)), (c - 8, c - 8, c + 8, c + 8), rgb("#8a5a10"))
    fill(t, sdf(sd_circle(c, c, 4.6)), (c - 8, c - 8, c + 8, c + 8), rgb("#ffd24a"))
    return t


MIRROR_SHARDS = None


def mirror_shards():
    """Odlamki lustra: siatka pekniec promienistych i okreznych, odlamki rozsuniete i przerzedzone."""
    global MIRROR_SHARDS
    if MIRROR_SHARDS is None:
        rng = random.Random(3636)
        c = 60.0
        cuts = 10
        angles = [index * TAU / cuts + (rng.random() - 0.5) * 0.3 for index in range(cuts)]
        grid = [[polar(c, c, radius + (rng.random() - 0.5) * 7.0, angle + (rng.random() - 0.5) * 0.08)
                 for radius in (9.0, 25.0, 40.0, 54.0)] for angle in angles]
        MIRROR_SHARDS = []
        for index in range(cuts):
            for band in range(3):
                if rng.random() < 0.16:
                    continue
                quad = [grid[index][band], grid[index][band + 1], grid[(index + 1) % cuts][band + 1], grid[(index + 1) % cuts][band]]
                pieces = [quad] if rng.random() < 0.6 else [[quad[0], quad[1], quad[2]], [quad[0], quad[2], quad[3]]]
                for piece in pieces:
                    mx, my = sum(q[0] for q in piece) / len(piece), sum(q[1] for q in piece) / len(piece)
                    push = 1.0 + rng.random() * 2.0
                    ox, oy = (mx - c) / max(1.0, math.hypot(mx - c, my - c)) * push, (my - c) / max(1.0, math.hypot(mx - c, my - c)) * push
                    shard = []
                    for x, y in piece:
                        length = max(1.0, math.hypot(mx - x, my - y))
                        shard.append((x + (mx - x) / length * 1.4 + ox, y + (my - y) / length * 1.4 + oy))
                    if all(4.0 < x < 116.0 and 4.0 < y < 116.0 for x, y in shard):
                        MIRROR_SHARDS.append((shard, 0.35 + rng.random() * 0.65))
    return MIRROR_SHARDS


def tex_mirror(frame, count):
    """36 Shattered Mirror: odlamki lustra na ziemi; przez wszystkie przesuwa sie odblask."""
    t = Tex(120)
    p = frame / count
    sweep = -95.0 + 190.0 * p
    for shard, tone in mirror_shards():
        shape = sd_polygon(shard)
        box = bounds(shard, 2)
        fill(t, sdf(lambda x, y: shape(x, y) - 0.8), box, rgb("#0c1220"))

        def glass(x, y, tone=tone):
            return mix(rgb("#3f5f8c"), rgb("#dfeaff"), clamp(tone * (0.55 + 0.45 * ((x + y) % 23.0) / 23.0)))

        fill(t, sdf(shape), box, glass, 0.95)

        def flash(x, y):
            inside = clamp(0.5 - shape(x, y))
            return inside * max(0.0, 1.0 - abs((x + y - 120.0) * 0.7071 - sweep) / 9.0) ** 1.6 if inside > 0.0 else 0.0

        fill(t, flash, box, (1.0, 1.0, 1.0), add=True)
    return t


def tex_eclipse(frame, count):
    """37 Eclipse: czarna tarcza z migoczaca korona; po krawedzi wedruje "diamentowy pierscien"."""
    t = Tex(112)
    c = 56.0
    p = frame / count
    rng = random.Random(3737)
    glow(t, c, c, 46, rgb("#ff9a3a"), 0.3, 1.3)
    corona = Stroke(t, 5.0)
    for index in range(30):
        angle = index * TAU / 30 + (rng.random() - 0.5) * 0.12
        reach = (8.0 + rng.random() * 13.0) * (0.72 + 0.28 * math.sin(TAU * (p * (1 + int(rng.random() * 2)) + rng.random())))
        corona.seg(*polar(c, c, 22.0, angle), *polar(c, c, 23.0 + reach, angle), 2.0, 0.0, 1.0, 0.35)
    corona.paint(rgb("#ff7a1a"), core=0.0, glow=5.0, gk=0.5)
    corona.paint(rgb("#ffd67a"), core=1.0)
    corona.paint(rgb("#fff8dc"), core=0.9, grow=-0.7)
    fill(t, sdf(sd_circle(c, c, 23.5)), (c - 26, c - 26, c + 26, c + 26), rgb("#06050a"), 0.97)
    rim = Stroke(t, 2.0)
    rim.ring(c, c, 23.6, 0.55)
    rim.paint(rgb("#fff1c8"), core=0.9, glow=2.0, gk=0.4)
    bx, by = polar(c, c, 23.6, TAU * p)
    glow(t, bx, by, 9.0, rgb("#ffffff"), 1.0)
    sparkle(t, bx, by, 6.5, rgb("#ffffff"), 1.0)
    return t


def tex_fortune_wheel(frame, count):
    """38 Wheel of Fortune: kolo z dwunastu kryjacych pol, zlote szprychy i cwieki."""
    t = Tex(112)
    c = 56.0
    radius, hub = 45.0, 11.0
    gold, light, dark = rgb("#e2b03a"), rgb("#ffe88e"), rgb("#1a1208")

    def classify(x, y):
        dx, dy = x - c, y - c
        distance = dx * dx + dy * dy
        if distance > radius * radius:
            return -1
        if distance < hub * hub:
            return 2
        return int((math.atan2(dy, dx) % TAU) / (TAU / 12)) % 2

    fill(t, sdf(sd_circle(c, c, radius + 2.6)), (c - 50, c - 50, c + 50, c + 50), dark)
    fill_regions(t, classify, (c - 47, c - 47, c + 47, c + 47), (rgb("#a8162c"), rgb("#19151e"), gold), 0.97)
    lines = Stroke(t, 1.0)
    for index in range(12):
        lines.seg(*polar(c, c, hub, index * TAU / 12), *polar(c, c, radius, index * TAU / 12), 0.6)
        mx, my = polar(c, c, 30.0, (index + 0.5) * TAU / 12)
        lines.path([(mx, my - 3.0), (mx + 2.2, my), (mx, my + 3.0), (mx - 2.2, my)], 0.4, closed=True)
    lines.ring(c, c, radius, 1.4)
    lines.ring(c, c, radius - 4.5, 0.4)
    lines.ring(c, c, hub, 0.8)
    lines.paint(gold, core=1.0, add=False)
    lines.paint(light, core=0.8, grow=-0.5, add=False)
    for index in range(12):
        x, y = polar(c, c, radius, index * TAU / 12)
        fill(t, sdf(sd_circle(x, y, 2.6)), (x - 4, y - 4, x + 4, y + 4), dark)
        fill(t, sdf(sd_circle(x, y, 1.8)), (x - 4, y - 4, x + 4, y + 4), light)
    fill(t, sdf(sd_circle(c, c, 4.0)), (c - 6, c - 6, c + 6, c + 6), dark)
    fill(t, sdf(sd_circle(c, c, 2.6)), (c - 6, c - 6, c + 6, c + 6), light)
    return t


def tex_fortune_pointer(frame, count):
    """38 Wheel of Fortune: nieruchomy wskaznik nad kolem (warstwa z przesunieciem w gore mapy)."""
    t = Tex(24)
    shape_points = [(5.5, 4.5), (18.5, 4.5), (12.0, 19.5)]
    shape = sd_polygon(shape_points)
    fill(t, sdf(lambda x, y: shape(x, y) - 1.2), (2, 2, 21, 21), rgb("#1a1208"))
    fill(t, sdf(shape), (2, 2, 21, 21), lambda x, y: mix(rgb("#ffe88e"), rgb("#c88a1a"), clamp((x - 6.0) / 12.0)))
    return t


def draw_bone(t, ax, ay, bx, by):
    bone, dark = rgb("#ece4cc"), rgb("#1c1710")
    shaft = Stroke(t, 1.0)
    shaft.seg(ax, ay, bx, by, 1.25)
    length = math.hypot(bx - ax, by - ay)
    nx, ny = -(by - ay) / length, (bx - ax) / length
    for x, y in ((ax, ay), (bx, by)):
        for side in (-1, 1):
            shaft.dot(x + nx * 1.5 * side, y + ny * 1.5 * side, 1.9)
    shaft.paint(dark, core=1.0, grow=0.8, add=False)
    shaft.paint(bone, core=1.0, add=False)
    shaft.paint(rgb("#fffaf0"), core=0.7, grow=-0.9, add=False)


def draw_skull(t, x, y, angle):
    """Czaszka widziana od frontu, czubkiem w kierunku angle."""
    bone, shade, dark = rgb("#ece4cc"), rgb("#b4a888"), rgb("#1c1710")
    ux, uy = math.cos(angle), math.sin(angle)

    def at(along, across):
        return x + ux * along - uy * across, y + uy * along + ux * across

    jaw = [at(-1.0, 4.4), at(-7.6, 3.4), at(-8.2, 0.0), at(-7.6, -3.4), at(-1.0, -4.4)]
    jaw_shape = sd_polygon(jaw)
    top = at(1.6, 0.0)
    fill(t, sdf(sd_circle(top[0], top[1], 7.4)), (x - 11, y - 11, x + 11, y + 11), dark)
    fill(t, sdf(lambda px, py: jaw_shape(px, py) - 0.9), bounds(jaw, 3), dark)
    fill(t, sdf(jaw_shape), bounds(jaw, 2), shade)
    fill(t, sdf(sd_circle(top[0], top[1], 6.5)), (x - 11, y - 11, x + 11, y + 11), bone)
    for side in (-1, 1):
        ex, ey = at(0.4, 2.7 * side)
        fill(t, sdf(sd_circle(ex, ey, 2.1)), (ex - 4, ey - 4, ex + 4, ey + 4), dark)
        glow(t, ex, ey, 2.4, rgb("#6dff8e"), 0.9)
    nose = [at(-1.8, 0.0), at(-3.6, 1.1), at(-3.6, -1.1)]
    fill(t, sdf(sd_polygon(nose)), bounds(nose, 2), dark)
    teeth = Stroke(t, 0.5)
    for across in (-1.6, 0.0, 1.6):
        teeth.seg(*at(-5.4, across), *at(-7.8, across), 0.3)
    teeth.paint(dark, core=0.85, add=False)


def tex_bone_circle(frame, count):
    """39 Bone Circle: cztery czaszki i skrzyzowane piszczele ulozone w krag."""
    t = Tex(120)
    c = 60.0
    haze = Stroke(t, 8.0)
    haze.ring(c, c, 41.0, 1.0)
    haze.paint(rgb("#4fd07a"), core=0.0, glow=8.0, gk=0.2)
    for index in range(4):
        angle = index * TAU / 4
        mx, my = polar(c, c, 41.0, angle + TAU / 8)
        for lean in (-0.7, 0.7):
            direction = angle + TAU / 8 + TAU / 4 + lean
            draw_bone(t, mx - 8.0 * math.cos(direction), my - 8.0 * math.sin(direction),
                      mx + 8.0 * math.cos(direction), my + 8.0 * math.sin(direction))
    for index in range(4):
        x, y = polar(c, c, 41.0, index * TAU / 4)
        draw_skull(t, x, y, index * TAU / 4)
    return t


def heart_inside(cx, cy, size, tilt=0.0):
    """Serce o polowie szerokosci size; tilt = kierunek, w ktory patrzy szpic (0 = w dol ekranu)."""
    cos_t, sin_t = math.cos(tilt), math.sin(tilt)

    def inside(x, y):
        dx, dy = (x - cx) / size, (y - cy) / size
        hx = dx * cos_t + dy * sin_t
        hy = -(-dx * sin_t + dy * cos_t) + 0.2
        value = hx * hx + hy * hy - 1.0
        return value * value * value - hx * hx * hy * hy * hy < 0.0

    return inside


def draw_heart(t, x, y, size, tilt=0.0, alpha=1.0, fill_color="#ff5fa8"):
    box = (x - size * 1.6 - 2, y - size * 1.6 - 2, x + size * 1.6 + 2, y + size * 1.6 + 2)
    fill(t, soft(heart_inside(x, y, size + 0.9, tilt)), box, rgb("#6a0c38"), alpha)
    fill(t, soft(heart_inside(x, y, size, tilt)), box, rgb(fill_color), alpha)
    lx, ly = x - size * 0.42 * math.cos(tilt) + size * 0.35 * math.sin(tilt), y - size * 0.42 * math.sin(tilt) - size * 0.35 * math.cos(tilt)
    fill(t, sdf(sd_circle(lx, ly, size * 0.2)), (lx - 3, ly - 3, lx + 3, ly + 3), rgb("#ffe0ee"), 0.9 * alpha)


def tex_heart_floor(frame, count):
    """40 Charmed: szesc serc na ziemi, szpicami do postaci."""
    t = Tex(104)
    c = 52.0
    halo = Stroke(t, 8.0)
    halo.ring(c, c, 36.0, 1.0)
    halo.paint(rgb("#ff4f9a"), core=0.0, glow=8.0, gk=0.24)
    for index in range(6):
        angle = index * TAU / 6
        x, y = polar(c, c, 36.0, angle)
        draw_heart(t, x, y, 5.6, angle + TAU / 4, 1.0, "#ff5fa8" if index % 2 else "#ff8fc4")
    return t


def tex_hearts_rise(frame, count):
    """40 Charmed, nad postacia: serduszka unoszace sie w gore (po przekatnej rzutu) i pekajace.
    Srodek efektu w (64, 64), przesuniecie warstwy (-12, -12)."""
    t = Tex(104)
    c = 64.0
    rng = random.Random(4040)
    p = frame / count
    for index in range(11):
        gx, gy = polar(c, c, 6.0 + rng.random() * 22.0, rng.random() * TAU)
        phase, sway, rise = rng.random(), 2.0 + rng.random() * 3.0, 28.0 + rng.random() * 12.0
        size = 2.4 + rng.random() * 1.6
        life = (p + phase) % 1.0
        x, y = lifted(gx, gy, rise * min(life, 0.85) / 0.85, sway * math.sin(TAU * (life * 1.5 + phase)))
        if life < 0.85:
            draw_heart(t, x, y, size * (0.6 + 0.4 * min(1.0, life * 4.0)), 0.25 * math.sin(TAU * (life * 2 + phase)),
                       min(1.0, life * 7.0), "#ff5fa8" if index % 3 else "#ff9ad0")
        else:
            burst = (life - 0.85) / 0.15
            for ray in range(6):
                bx, by = polar(x, y, 2.0 + 6.0 * burst, ray * TAU / 6 + phase)
                glow(t, bx, by, 2.2, rgb("#ffb0d8"), 1.0 - burst)
    return t


def tex_coins(frame, count):
    """41 Midas Touch: osiem zlotych monet w kregu; kolejno obracaja sie na krawedzi i blyskaja."""
    t = Tex(112)
    c = 56.0
    p = frame / count
    rng = random.Random(4141)
    dark, rim, face, shine = rgb("#3c2606"), rgb("#b87e14"), rgb("#ffcf3a"), rgb("#fff6b8")
    for _ in range(12):
        x, y = polar(c, c, 12.0 + rng.random() * 38.0, rng.random() * TAU)
        glow(t, x, y, 2.2, shine, max(0.0, math.sin(TAU * (p * (1 + int(rng.random() * 2)) + rng.random()))) ** 2)
    for index in range(8):
        angle = index * TAU / 8 + TAU / 16
        x, y = polar(c, c, 37.0, angle)
        turn = (p - index / 8.0) % 1.0
        wide = max(0.14, abs(math.cos(math.pi * turn / 0.32))) if turn < 0.32 else 1.0

        def coin(size, x=x, y=y, wide=wide):
            return lambda px, py: 0.5 - (math.hypot((px - x) / wide, py - y) - size) * min(1.0, wide * 1.6)

        box = (x - 9, y - 9, x + 9, y + 9)
        glow(t, x, y, 11.0, rgb("#ffb428"), 0.3)
        fill(t, coin(7.0), box, dark)
        fill(t, coin(6.0), box, rim)
        fill(t, coin(4.6), box, lambda px, py, x=x, y=y: mix(shine, face, clamp(0.5 + ((px - x) + (py - y)) / 9.0)))
        if wide > 0.7:
            mark = Stroke(t, 0.5)
            mark.path([(x, y - 2.4), (x + 1.8, y), (x, y + 2.4), (x - 1.8, y)], 0.4, closed=True)
            mark.paint(rim, core=0.9, add=False)
        if 0.32 <= turn < 0.55:
            sparkle(t, x + 3.0, y - 3.0, 6.0 * (1.0 - (turn - 0.32) / 0.23), shine, 1.0 - (turn - 0.32) / 0.23)
    return t


def tex_watchers(frame, count):
    """42 Watchers: cztery oczy w ziemi patrza na postac, wodza zrenicami i mrugaja po kolei."""
    t = Tex(120)
    c = 60.0
    p = frame / count
    dark = rgb("#150a20")
    for index in range(4):
        angle = TAU / 8 + index * TAU / 4
        x, y = polar(c, c, 38.0, angle)
        shut = (p - (0.12 + index * 0.25) + 0.5) % 1.0 - 0.5
        opened = clamp(abs(shut) / 0.07)
        glow(t, x, y, 17.0, rgb("#7a30d0"), 0.3)
        lid = leaf_cover(x - 12.5, y, x + 12.5, y, max(0.9, 13.0 * opened))
        box = (x - 15, y - 9, x + 15, y + 9)
        fill(t, sdf(lambda px, py, lid=lid: lid(px, py) - 1.1), box, dark)
        if opened > 0.15:
            fill(t, sdf(lid), box, lambda px, py, x=x, y=y: mix(rgb("#f2ecf8"), rgb("#a898c0"), clamp(math.hypot(px - x, py - y) / 13.0) ** 2))
            look = math.atan2(c - y, c - x)
            ix = x + 3.0 * math.cos(look) + 1.3 * math.sin(TAU * (p + index * 0.31))
            iy = y + 1.6 * math.sin(look) + 0.7 * math.cos(TAU * (2 * p + index * 0.17))
            tint = rgb("#a24cff") if index % 2 == 0 else rgb("#ffb21e")
            iris, pupil = sd_circle(ix, iy, 4.7), lambda px, py, ix=ix, iy=iy: math.hypot((px - ix) / 0.34, py - iy) - 3.9
            fill(t, lambda px, py, lid=lid, iris=iris: min(0.5 - lid(px, py), 0.5 - iris(px, py) + 0.9), box, mix(tint, dark, 0.6))
            fill(t, lambda px, py, lid=lid, iris=iris: min(0.5 - lid(px, py), 0.5 - iris(px, py)), box,
                 lambda px, py, ix=ix, iy=iy, tint=tint: mix(mix(tint, (1.0, 1.0, 1.0), 0.35), tint, clamp(math.hypot(px - ix, py - iy) / 4.7)))
            fill(t, lambda px, py, lid=lid, pupil=pupil: min(0.5 - lid(px, py), (0.5 - pupil(px, py) * 0.34)), box, rgb("#07040a"))
            fill(t, sdf(sd_circle(ix - 1.6, iy - 1.6, 1.0)), box, (1.0, 1.0, 1.0), 0.9 * opened)
        lashes = Stroke(t, 0.5)
        for lash in (-0.5, 0.0, 0.5):
            lashes.seg(x + lash * 13.0, y - 6.5 * opened * (1 - abs(lash) * 0.7) - 1.0, x + lash * 17.0, y - 6.5 * opened * (1 - abs(lash) * 0.7) - 4.0, 0.4, 0.15)
        lashes.paint(dark, core=0.9, add=False)
    return t


def tex_resonance(frame, count):
    """43 Resonance: slupki jak w analizatorze dzwieku, ustawione promieniscie; fala biegnie w kolo."""
    t = Tex(120)
    c = 60.0
    p = frame / count
    ring = Stroke(t, 2.0)
    ring.ring(c, c, 18.0, 0.5)
    ring.paint(rgb("#c9b8ff"), core=0.7, glow=2.0, gk=0.3)
    bars = 40
    for index in range(bars):
        angle = index * TAU / bars
        level = (0.5 + 0.5 * math.sin(TAU * (p + 3.0 * index / bars))) * (0.55 + 0.45 * math.sin(TAU * (2 * p - 5.0 * index / bars) + 1.0))
        tint = mix(rgb("#ff3fb4"), rgb("#3fe6ff"), 0.5 + 0.5 * math.cos(angle * 2))
        bar = Stroke(t, 3.0)
        ax, ay = polar(c, c, 21.0, angle)
        bx, by = polar(c, c, 25.0 + 23.0 * level, angle)
        bar.seg(ax, ay, bx, by, 1.05)
        bar.paint(tint, core=0.95, glow=3.0, gk=0.35)
        glow(t, bx, by, 2.4, (1.0, 1.0, 1.0), 0.5 + 0.5 * level)
    return t


def tex_bubble(frame, count):
    """44 Mana Bubble, nad postacia: przejrzysta kula wokol sylwetki. W rzucie gry kula jest
    wydluzona po przekatnej (wysokosc), dlatego obrys to elipsa wzdluz postaci."""
    t = Tex(80)
    c = 40.0
    p = frame / count
    long_axis, short_axis = 31.0, 23.5
    sweep = -44.0 + 88.0 * p

    def place(x, y):
        along, across = ((x - c) + (y - c)) * 0.7071, ((x - c) - (y - c)) * 0.7071
        return math.hypot(along / long_axis, across / short_axis), along, across

    def shell(x, y):
        edge, along, across = place(x, y)
        if edge >= 1.0:
            return 0.0
        return 0.05 + 0.34 * edge ** 4 + 0.16 * max(0.0, 1.0 - abs(across - sweep * 0.5) / 5.0) * (1.0 - edge ** 3)

    fill(t, shell, (2, 2, 77, 77), lambda x, y: mix(rgb("#5f9cff"), rgb("#c79cff"), clamp(0.5 + ((x - c) - (y - c)) / 50.0)), add=True)
    rim = Stroke(t, 2.0)
    rim.ellipse(c, c, long_axis, short_axis, TAU / 8, half=0.6, steps=64)
    rim.paint(rgb("#e4ecff"), core=0.75, glow=2.0, gk=0.35)
    hx, hy = lifted(c, c, 17.0, 6.0)
    glow(t, hx, hy, 9.0, (1.0, 1.0, 1.0), 0.55)
    fill(t, sdf(sd_circle(hx, hy, 2.4)), (hx - 4, hy - 4, hx + 4, hy + 4), (1.0, 1.0, 1.0), 0.8)
    lx, ly = lifted(c, c, -14.0, -9.0)
    glow(t, lx, ly, 5.0, rgb("#d8e4ff"), 0.35)
    return t


SPIRE_TINTS = ("#ff6ad5", "#a06cff", "#5fa8ff", "#5fe8e0", "#7dff9a", "#ffe46a", "#ffa25f", "#ff6a6a")


def spire_list():
    """Krysztaly: (miejsce na ziemi, wysokosc, polowa szerokosci, odchylenie od pionu, barwa)."""
    rng = random.Random(4545)
    c = 60.0
    spires = []
    for index in range(8):
        angle = index * TAU / 8 + 0.2
        for near, tall in ((0.0, 1.0), (1.0, 0.52)):
            gx, gy = polar(c, c, 30.0 + near * 6.5, angle + near * 0.26)
            spires.append((gx, gy, (20.0 + rng.random() * 8.0) * tall, (4.3 + rng.random() * 1.3) * (0.6 + 0.4 * tall),
                           (rng.random() - 0.5) * 0.5, SPIRE_TINTS[index]))
    return spires


def spire_points(gx, gy, height, half, lean):
    """Krysztal stoi na ziemi i idzie w gore po przekatnej rzutu, lekko odchylony."""
    ax, ay = UP[0] * math.cos(lean) - UP[1] * math.sin(lean), UP[0] * math.sin(lean) + UP[1] * math.cos(lean)
    sx, sy = -ay, ax
    tip = (gx + ax * height, gy + ay * height)
    return (tip, (gx + ax * height * 0.72 + sx * half, gy + ay * height * 0.72 + sy * half), (gx + sx * half * 0.75, gy + sy * half * 0.75),
            (gx - sx * half * 0.75, gy - sy * half * 0.75), (gx + ax * height * 0.72 - sx * half, gy + ay * height * 0.72 - sy * half), (gx, gy))


def spires(front):
    """45 Crystal Spires: krag krysztalow wyrastajacych z ziemi. Te od strony prawego dolnego rogu
    sa blizej widza niz postac (osobna tekstura nad postacia), reszta jest za nia."""
    t = Tex(120)
    c = 60.0
    for gx, gy, height, half, lean, tint in spire_list():
        if ((gx - c) + (gy - c) > 0.0) != front:
            continue
        color = rgb(tint)
        tip, right, base_right, base_left, left, root = spire_points(gx, gy, height, half, lean)
        whole = [tip, right, base_right, base_left, left]
        shape = sd_polygon(whole)
        glow(t, gx, gy, 8.0, color, 0.4)
        fill(t, sdf(lambda x, y: shape(x, y) - 0.9), bounds(whole, 3), mix(color, (0.0, 0.0, 0.0), 0.8))
        fill(t, sdf(sd_polygon([tip, right, base_right, root])), bounds(whole, 2), mix(color, (0.0, 0.0, 0.0), 0.32), 0.95)
        fill(t, sdf(sd_polygon([tip, root, base_left, left])), bounds(whole, 2), mix(color, (1.0, 1.0, 1.0), 0.38), 0.95)
        ridge = Stroke(t, 0.5)
        ridge.seg(tip[0], tip[1], root[0], root[1], 0.3)
        ridge.paint((1.0, 1.0, 1.0), core=0.7, add=False)
    return t


def tex_spires_back(frame, count):
    return spires(False)


def tex_spires_front(frame, count):
    return spires(True)


def tex_spire_glints(frame, count):
    """45 Crystal Spires, nad postacia: blyski na czubkach krysztalow."""
    t = Tex(120)
    p = frame / count
    for index, (gx, gy, height, half, lean, tint) in enumerate(spire_list()):
        if index % 2:
            continue
        tip = spire_points(gx, gy, height, half, lean)[0]
        power = max(0.0, math.sin(TAU * (p + index * 0.19))) ** 3
        if power > 0.05:
            sparkle(t, tip[0], tip[1], 2.0 + 4.0 * power, mix(rgb(tint), (1.0, 1.0, 1.0), 0.6), power)
    return t


def draw_raven(t, x, y, heading, flap, shadow):
    ux, uy = math.cos(heading), math.sin(heading)

    def at(along, across):
        return x + ux * along - uy * across, y + uy * along + ux * across

    span, sweep = 10.5 + 3.5 * flap, 2.5 - 2.5 * flap
    wings = [[at(2.6, side * 1.0), at(-sweep, side * span), at(-4.0, side * span * 0.55), at(-2.6, side * 1.0)] for side in (-1, 1)]
    tail = [at(-3.2, 1.0), at(-8.4, 2.6), at(-8.4, -2.6), at(-3.2, -1.0)]
    beak = [at(6.4, 0.9), at(9.0, 0.0), at(6.4, -0.9)]
    if shadow:
        for shape_points in wings + [tail]:
            fill(t, sdf(sd_polygon(shape_points)), bounds(shape_points, 2), (0.0, 0.0, 0.0), 0.3)
        trunk = Stroke(t, 0.5)
        trunk.seg(*at(-3.0, 0), *at(5.0, 0), 1.9)
        trunk.paint((0.0, 0.0, 0.0), core=0.3, add=False)
        return
    edge, wing, body = rgb("#3a3a66"), rgb("#1a1a2c"), rgb("#0e0e16")
    for shape_points in wings + [tail]:
        shape = sd_polygon(shape_points)
        fill(t, sdf(lambda px, py, shape=shape: shape(px, py) - 0.8), bounds(shape_points, 3), edge)
        fill(t, sdf(shape), bounds(shape_points, 2), wing)
    sheen = Stroke(t, 0.5)
    for side in (-1, 1):
        sheen.seg(*at(2.2, side * 1.6), *at(-sweep + 0.6, side * (span - 1.0)), 0.45, 0.15)
    sheen.paint(rgb("#6a6ab8"), core=0.8, add=False)
    trunk = Stroke(t, 1.0)
    trunk.seg(*at(-3.0, 0), *at(3.4, 0), 1.9, 1.6)
    trunk.dot(*at(5.0, 0), 1.8)
    trunk.paint(edge, core=1.0, grow=0.7, add=False)
    trunk.paint(body, core=1.0, add=False)
    fill(t, sdf(sd_polygon(beak)), bounds(beak, 2), rgb("#9a9aae"))
    for side in (-1, 1):
        ex, ey = at(5.3, side * 0.9)
        glow(t, ex, ey, 1.4, rgb("#ff3838"), 0.9)


def tex_ravens(frame, count):
    """46 Raven Flock: piec krukow krazy nad postacia (widok z gory), bija skrzydlami; na ziemi
    ich cienie. Lot jest w klatkach, nie w obrocie warstwy - cien musi zostac po tej samej stronie."""
    t = Tex(128)
    c = 64.0
    p = frame / count
    birds = []
    for index in range(5):
        angle = TAU * (index + p) / 5
        x, y = polar(c, c, 39.0, angle)
        birds.append((x, y, angle + TAU / 4, math.sin(TAU * (2 * p + index * 0.2))))
    for x, y, heading, flap in birds:
        draw_raven(t, x + 7.0, y + 7.0, heading, flap, True)
    for x, y, heading, flap in birds:
        draw_raven(t, x, y, heading, flap, False)
    return t


def tex_fireflies(frame, count):
    """47 Fireflies: jedenascie swietlikow bladzi wokol postaci i miga, kazdy swoim torem."""
    t = Tex(112)
    c = 56.0
    p = frame / count
    rng = random.Random(4747)
    warm, core = rgb("#ffd84a"), rgb("#fffbe0")
    for _ in range(11):
        ox, oy = polar(0.0, 0.0, rng.random() * 22.0, rng.random() * TAU)
        ax, ay = 8.0 + rng.random() * 10.0, 8.0 + rng.random() * 10.0
        mx, my = 1 + int(rng.random() * 3), 1 + int(rng.random() * 3)
        px, py, pb, beats = rng.random(), rng.random(), rng.random(), 1 + int(rng.random() * 3)

        def where(moment):
            return c + ox + ax * math.sin(TAU * (mx * moment + px)), c + oy + ay * math.sin(TAU * (my * moment + py))

        shine = 0.15 + 0.85 * max(0.0, math.sin(TAU * (p * beats + pb))) ** 1.5
        for step in range(5, 0, -1):
            x, y = where(p - step * 0.012)
            glow(t, x, y, 2.6, warm, 0.3 * shine * (1.0 - step / 6.0))
        x, y = where(p)
        glow(t, x, y, 8.0, warm, 0.95 * shine)
        fill(t, sdf(sd_circle(x, y, 1.4)), (x - 3, y - 3, x + 3, y + 3), core, min(1.0, 0.4 + shine), add=True)
    return t


def tex_infinity(frame, count):
    """48 Infinity: lezaca osemka, po ktorej gonia sie dwa swiatla."""
    t = Tex(120)
    c = 60.0
    p = frame / count

    def point(u):
        bottom = 1.0 + math.sin(u) ** 2
        return c + 50.0 * math.cos(u) / bottom, c + 50.0 * math.sin(u) * math.cos(u) / bottom

    loop = Stroke(t, 4.0)
    loop.path([point(step * TAU / 96) for step in range(96)], 1.0, closed=True)
    loop.paint(rgb("#7f6cff"), core=0.6, glow=4.0, gk=0.28)
    for start, tint in ((0.0, rgb("#5ff0ff")), (math.pi, rgb("#ff6ad5"))):
        head = TAU * p + start
        chase = Stroke(t, 4.0)
        previous = None
        for step in range(18):
            x, y = point(head - step * 0.07)
            k, half = (1.0 - step / 18.0) ** 1.4, 1.7 - 1.3 * step / 18.0
            if previous:
                chase.seg(previous[0], previous[1], x, y, previous[3], half, previous[2], k)
            previous = (x, y, k, half)
        chase.paint(tint, core=0.9, glow=4.0, gk=0.5)
        x, y = point(head)
        glow(t, x, y, 6.5, tint, 0.9)
        fill(t, sdf(sd_circle(x, y, 1.9)), (x - 4, y - 4, x + 4, y + 4), (1.0, 1.0, 1.0), add=True)
    return t


def tex_reticle(frame, count):
    """49 Hunter's Mark: celownik - przerywany pierscien, kreski i groty zaciskajace sie na celu."""
    t = Tex(112)
    c = 56.0
    p = frame / count
    red, hot = rgb("#ff2f2a"), rgb("#ffe2d8")
    lines = Stroke(t, 4.0)
    spin = TAU / 4 * p
    for index in range(4):
        middle = TAU / 8 + index * TAU / 4 + spin
        lines.ellipse(c, c, 40.0, 40.0, 0.0, middle - 0.55, middle + 0.55, half=1.0, steps=14)
        cardinal = index * TAU / 4
        lines.seg(*polar(c, c, 18.0, cardinal), *polar(c, c, 25.0, cardinal), 0.6)
        corner = TAU / 8 + index * TAU / 4
        bx, by = polar(c, c, 47.0, corner)
        lines.seg(bx, by, *polar(bx, by, 7.0, corner + math.pi * 0.75), 0.6)
        lines.seg(bx, by, *polar(bx, by, 7.0, corner - math.pi * 0.75), 0.6)
    for index in range(8):
        middle = index * TAU / 8 - TAU / 8 * p
        lines.ellipse(c, c, 14.0, 14.0, 0.0, middle - 0.2, middle + 0.2, half=0.5, steps=5)
    lines.paint(red, core=0.0, glow=4.0, gk=0.45)
    lines.paint(red, core=1.0)
    lines.paint(hot, core=0.75, grow=-0.45)
    squeeze = 29.0 + 6.0 * (0.5 + 0.5 * math.cos(TAU * p))
    for index in range(4):
        angle = index * TAU / 4
        tip = polar(c, c, squeeze, angle)
        base = polar(c, c, squeeze + 8.0, angle)
        wedge = [tip, (base[0] - 4.6 * math.sin(angle), base[1] + 4.6 * math.cos(angle)), polar(c, c, squeeze + 5.5, angle),
                 (base[0] + 4.6 * math.sin(angle), base[1] - 4.6 * math.cos(angle))]
        shape = sd_polygon(wedge)
        fill(t, lambda x, y, shape=shape: 0.5 * clamp(1.0 - shape(x, y) / 4.0) ** 2, bounds(wedge, 5), red, add=True)
        fill(t, sdf(shape), bounds(wedge, 2), mix(red, hot, 0.25))
    return t


RITUAL_POINTS = [polar(56.0, 56.0, 39.0, -TAU / 4 + index * TAU / 5) for index in range(5)]


def tex_ritual_floor(frame, count):
    """50 Ritual Candles: pentagram wyrysowany kreda, na rogach ogarki swiec (stoja: ida w gore
    po przekatnej rzutu)."""
    t = Tex(112)
    rng = random.Random(5050)
    chalk = Stroke(t, 2.0)
    for index in range(5):
        ax, ay = RITUAL_POINTS[index]
        bx, by = RITUAL_POINTS[(index + 2) % 5]
        pieces = 12
        level = 0.6 + rng.random() * 0.3
        for piece in range(pieces):
            following = 0.45 + rng.random() * 0.5
            chalk.seg(ax + (bx - ax) * piece / pieces, ay + (by - ay) * piece / pieces,
                      ax + (bx - ax) * (piece + 1) / pieces, ay + (by - ay) * (piece + 1) / pieces, 0.65, 0.65, level, following)
            level = following
    chalk.paint(rgb("#f0ebdc"), core=0.85, glow=2.0, gk=0.16)
    for gx, gy in RITUAL_POINTS:
        fill(t, sdf(sd_circle(gx, gy, 3.6)), (gx - 5, gy - 5, gx + 5, gy + 5), rgb("#2a2216"), 0.9)
        fill(t, sdf(sd_circle(gx, gy, 2.8)), (gx - 5, gy - 5, gx + 5, gy + 5), rgb("#cdc3a6"))
        wax = Stroke(t, 1.0)
        wax.seg(gx, gy, *lifted(gx, gy, 6.5), 1.7)
        wax.paint(rgb("#2a2216"), core=1.0, grow=0.8, add=False)
        wax.paint(rgb("#f3ecd6"), core=1.0, add=False)
    return t


def tex_ritual_flames(frame, count):
    """50 Ritual Candles: plomyki pieciu swiec i ich blask na ziemi."""
    t = Tex(112)
    p = frame / count
    for index, (gx, gy) in enumerate(RITUAL_POINTS):
        flicker = math.sin(TAU * (p + index * 0.23))
        glow(t, gx, gy, 12.0, rgb("#ffa838"), 0.26 + 0.07 * flicker)
        flame = Stroke(t, 5.0)
        bx, by = lifted(gx, gy, 7.5)
        tx, ty = lifted(gx, gy, 13.0 + 1.6 * flicker, 1.2 * math.sin(TAU * (2 * p + index * 0.4)))
        flame.seg(bx, by, tx, ty, 1.7, 0.2)
        flame.paint(rgb("#ff8a1a"), core=0.0, glow=5.0, gk=0.6)
        flame.paint(rgb("#ffd45a"), core=1.0)
        flame.paint(rgb("#fffbe6"), core=0.9, grow=-0.7)
    return t



# --------------------------------------------------------------------------
# 51-61: efekty przestrzenne ("izometryczne"). Wszystkie stoja na ziemi przy stopach postaci i ida
# w gore po przekatnej rzutu. Poziomy okrag jest na ekranie okregiem; jego polowka od strony
# prawego dolnego rogu jest przed postacia, druga za nia. Tam, gdzie ruch musi sie zgadzac miedzy
# polowkami, wszystko siedzi w jednej teksturze nad postacia, a dalsza polowka znika za sylwetka
# (hidden_behind) - dwie animowane tekstury maja osobne zegary.
# --------------------------------------------------------------------------

def hidden_behind(x, y, cx, cy):
    """Widocznosc punktu po dalszej stronie postaci: 0 za sylwetka, 1 obok niej. (cx, cy) = srodek efektu."""
    return clamp((body_distance(x - cx, y - cy) - 6.0) / 2.5)


def level_ring(stroke, fx, fy, height, radius, half, k=1.0, side=None, center=None, steps=40):
    """Poziomy okrag na wysokosci height nad stopami (fx, fy). side: True = tylko blizsza polowka,
    False = tylko dalsza, None = caly. center = srodek efektu w teksturze: dalsza polowka jest
    wtedy przygaszona i znika za sylwetka (jedna tekstura rysowana nad postacia)."""
    cx, cy = lifted(fx, fy, height)
    previous = None
    for step in range(steps + 1):
        u = step * TAU / steps
        dx, dy = radius * math.cos(u), radius * math.sin(u)
        near = dx + dy >= 0.0
        x, y = cx + dx, cy + dy
        power = k
        if center and not near:
            power *= 0.6 * hidden_behind(x, y, center[0], center[1])
        fits = side is None or near == side
        if previous and fits and previous[3]:
            stroke.seg(previous[0], previous[1], x, y, half, half, previous[2], power)
        previous = (x, y, power, fits)


CYCLONE_FEET = 65.0              # stopy w teksturze 80x80; warstwy maja przesuniecie (-15, -15)
TORNADO_FEET = 92.0              # stopy w teksturze 128x128; warstwy maja przesuniecie (-18, -18)
# Liscie niesione przez tornado: (promien toru, wysokosc toru nad ziemia, przesuniecie fazy, barwa).
# Na kazdym torze sa trzy, co 1/3 obrotu i w jednej barwie - petla animacji to 1/3 obrotu, wiec
# lisc musi po niej trafic dokladnie w miejsce (i wyglad) nastepnego.
TORNADO_LEAVES = (
    (27.0, 14.0, 0.05, "#d8742a"),
    (38.0, 30.0, 0.21, "#c8a83a"),
    (44.0, 46.0, 0.12, "#a8482a"),
)


def funnel(frame, count, front, size, feet, bands, height, base, spread, seed,
           sway=2.0, dust=8.5, width=1.0, leaves=()):
    """Lej z pierscieni smug w rzucie gry (51 Cyclone, 62 Tornado) - pierscienie sa okregami (leza
    poziomo), a ich srodki ida od stop w gore po przekatnej, tak jak stoi postac. Jedna tekstura
    ma polowki za postacia (lewa gorna strona pierscienia), druga przed nia; obie sa liczone
    z tego samego ukladu, a wir powtarza sie co 1/3 obrotu, wiec nie musza isc klatka w klatke.

    size, feet = bok tekstury i polozenie stop w niej; bands = liczba pierscieni; height = wysokosc
    leja; base, spread = promien przy ziemi i przyrost do gory; sway = kolysanie; dust = promien
    kregu kurzu przy stopach; width = mnoznik grubosci smug.
    leaves (TORNADO_LEAVES): liscie krazace wokol leja. Wszystkie siedza w teksturze "front" - jedna
    tekstura to jeden zegar, wiec lisc nie zniknie ani nie zdwoi sie, przechodzac zza postaci przed
    nia (pulapka 2 z notatki 24); po dalszej stronie chowa sie za sylwetka."""
    t = Tex(size)
    p = frame / count
    rng = random.Random(seed)
    sand, pale = rgb("#d9c79a"), rgb("#fff6dc")

    def carried(near_side):
        for orbit, lift, turn, tone in leaves:
            lx, ly = lifted(feet, feet, lift)
            for index in range(3):
                around = (p + index) / 3.0 + turn
                u = TAU * around
                dx, dy = orbit * math.cos(u), orbit * math.sin(u)
                near = dx + dy >= 0.0
                if near != near_side:
                    continue
                x, y = lx + dx, ly + dy
                alpha = 1.0 if near else 0.75 * hidden_behind(x, y, feet - FEET[0], feet - FEET[1])
                if alpha < 0.05:
                    continue
                # lisc leci bokiem do toru i koziolkuje; `around` ma okres petli, wiec nie ma szwu
                tilt = u + TAU / 4 + 0.9 * math.sin(TAU * 2.0 * around)
                draw_leaf(t, x - 3.6 * math.cos(tilt), y - 3.6 * math.sin(tilt),
                          x + 3.6 * math.cos(tilt), y + 3.6 * math.sin(tilt), 3.4, rgb(tone), rgb("#5a2a10"), alpha)

    if not front:
        ground = Stroke(t, 4.0)
        ground.ring(feet, feet, dust, 0.8)
        ground.paint(sand, core=0.3, glow=4.0, gk=0.3)
    else:
        carried(False)               # liscie po dalszej stronie: pod smugami
    streaks = Stroke(t, 3.0)
    for band in range(bands):
        level = band / (bands - 1.0)
        lean = sway * level * math.sin(TAU * (p + level * 0.7))       # lej lekko sie kolysze
        cx, cy = lifted(feet, feet, -1.0 + height * level, lean)
        radius = base + spread * level ** 0.9
        phase = rng.random()
        for arm in range(3):
            head = TAU * ((p + arm) / 3.0 + phase)
            steps = 10
            previous = None
            for step in range(steps + 1):
                u = head - step * 0.135
                dx, dy = radius * math.cos(u), radius * math.sin(u)
                near = dx + dy >= 0.0
                k = (1.0 - step / steps) ** 1.2 * (1.0 if near else 0.6)
                half = (1.15 - 0.8 * step / steps) * (0.8 + 0.3 * level) * width
                if previous and near == front and previous[4] == near:
                    streaks.seg(previous[0], previous[1], cx + dx, cy + dy, previous[3], half, previous[2], k)
                previous = (cx + dx, cy + dy, k, half, near)
        # drobiny piasku krazace z wirem
        for speck in range(3):
            u = TAU * (p / 3.0 + phase * 3.0 + band * 0.21 + speck / 3.0)
            dx, dy = (radius + 2.5) * math.cos(u), (radius + 2.5) * math.sin(u)
            if (dx + dy >= 0.0) == front:
                glow(t, cx + dx, cy + dy, 2.0, pale, 0.7 if front else 0.4)
    streaks.paint(sand, core=0.85, glow=3.0, gk=0.3)
    streaks.paint(pale, core=0.7, grow=-0.45)
    if front:
        carried(True)                # liscie po blizszej stronie: na wierzchu
    return t


def cyclone(frame, count, front):
    """51 Cyclone: lej z szesciu pierscieni smug (funnel)."""
    return funnel(frame, count, front, 80, CYCLONE_FEET, 6, 45.0, 5.0, 17.0, 2727)


def tex_cyclone_back(frame, count):
    return cyclone(frame, count, False)


def tex_cyclone_front(frame, count):
    return cyclone(frame, count, True)


def tornado(frame, count, front):
    """62 Tornado (prosba usera 22.11.2026: "obszerniejsza 51 + drugi efekt na zewnatrz postaci,
    np. polaczyc te 2 w 1"): lej z 51 w wiekszej skali - dziewiec pierscieni, wyzszy i szerszy
    u gory, grubsze smugi - i liscie niesione wokol niego. Drugi efekt, na zewnatrz, to wir wiatru
    na ziemi z 27 (tekstury gale-*): lezy plasko, wiec obraca go warstwa w Lua, nie klatki."""
    return funnel(frame, count, front, 128, TORNADO_FEET, 9, 58.0, 7.0, 29.0, 6262,
                  sway=3.0, dust=11.0, width=1.2)  # bez lisci od 24.11.2026 (TORNADO_LEAVES zostaje do uzycia)


def tex_tornado_back(frame, count):
    return tornado(frame, count, False)


def tex_tornado_front(frame, count):
    return tornado(frame, count, True)


def tex_halo_ring(frame, count):
    """52 Seraph Halo: aureola. Pozioma obrecz w rzucie gry jest okregiem - wisi nad glowa,
    czyli po przekatnej za czubkiem glowy (przesuniecie warstwy); po obreczy biegnie blysk."""
    t = Tex(30)
    c = 15.0
    p = frame / count
    ring = Stroke(t, 4.0)
    ring.ring(c, c, 7.2, 1.1)
    ring.paint(rgb("#ffb028"), core=0.0, glow=4.0, gk=0.55)
    ring.paint(rgb("#ffd45a"), core=1.0)
    ring.paint(rgb("#fff3c0"), core=0.9, grow=-0.55)
    head = TAU * p

    def flash(u):
        gap = (u - head + math.pi) % TAU - math.pi
        return max(0.0, 1.0 - abs(gap) / 1.1) ** 1.5

    spark = Stroke(t, 3.0)
    spark.ellipse(c, c, 7.2, 7.2, half=1.15, steps=40, k=flash)
    spark.paint(rgb("#ffffff"), core=1.0, glow=3.0, gk=0.6)
    return t


def tex_halo_light(frame, count):
    """52 Seraph Halo: plama swiatla z promieniami na ziemi (lezy plasko, obraca sie powoli)."""
    t = Tex(96)
    c = 48.0
    glow(t, c, c, 34, rgb("#ffcf60"), 0.34, 1.6)
    rays = Stroke(t, 3.0)
    for index in range(16):
        angle = index * TAU / 16
        ax, ay = polar(c, c, 13.0, angle)
        bx, by = polar(c, c, 42.0 if index % 2 == 0 else 32.0, angle)
        rays.seg(ax, ay, bx, by, 1.5 if index % 2 == 0 else 1.0, 0.0, 0.8, 0.0)
    rays.paint(rgb("#ffe08a"), core=0.55, glow=3.0, gk=0.25)
    return t


def tex_halo_motes(frame, count):
    """52 Seraph Halo, nad postacia: drobiny swiatla splywajace spod aureoli wzdluz sylwetki.
    Srodek efektu w srodku tekstury."""
    t = Tex(64)
    c = 32.0
    rng = random.Random(2121)
    p = frame / count
    for _ in range(7):
        phase, side = rng.random(), (rng.random() - 0.5) * 16.0
        life = (p + phase) % 1.0
        x, y = lifted(c + FEET[0], c + FEET[1], 40.0 * (1.0 - life) - 2.0, side * (0.5 + 0.5 * life))
        power = min(1.0, life * 5.0) * (1.0 - life) ** 1.2
        if power > 0.05:
            sparkle(t, x, y, 1.6 + 2.0 * power, rgb("#fff3c0"), power)
    return t


FIRE_FEET = 54.0                 # stopy w teksturze 96x96; przesuniecie warstw (4, 4)


def firering(frame, count, front):
    """53 Ring of Fire: krag ognia na ziemi wokol stop. Jezyki stoja na okregu i ida w gore
    (po przekatnej); te od strony widza sa w teksturze nad postacia, pozostale pod nia."""
    t = Tex(96)
    f = FIRE_FEET
    p = frame / count
    rng = random.Random(5353)
    if not front:
        coals = Stroke(t, 6.0)
        coals.ring(f, f, 24.0, 1.3)
        coals.paint(rgb("#ff5a14"), core=0.55, glow=6.0, gk=0.42)
    outer, hot = Stroke(t, 5.0), Stroke(t, 1.0)
    drawn = False
    for index in range(24):
        angle = index * TAU / 24 + (rng.random() - 0.5) * 0.12
        phase, tall = rng.random(), 11.0 + rng.random() * 8.0
        dx, dy = 24.0 * math.cos(angle), 24.0 * math.sin(angle)
        if (dx + dy >= 0.0) != front:
            continue
        drawn = True
        height = tall * (0.8 + 0.25 * math.sin(TAU * (p + phase)))
        points = []
        for step in range(9):
            q = step / 8.0
            points.append(lifted(f + dx, f + dy, height * q, 2.2 * q * math.sin(TAU * (1.2 * q - 2 * p + phase))))
        outer.path(points, 2.7, 0.2)
        hot.path(points[:5], 1.2, 0.1)
    if drawn:
        outer.paint(rgb("#e01c08"), core=0.0, glow=5.0, gk=0.55, grow=0.4)
        outer.paint(rgb("#f04a0c"), core=0.95, grow=0.3, add=False)
        outer.paint(rgb("#ff9a1e"), core=1.0, grow=-0.6, add=False)
        hot.paint(rgb("#ffe680"), core=1.0, add=False)
        hot.paint(rgb("#fffbe0"), core=0.9, grow=-0.6, add=False)
    return t


def tex_firering_back(frame, count):
    return firering(frame, count, False)


def tex_firering_front(frame, count):
    return firering(frame, count, True)


CAGE_FEET = 72.0                 # stopy w teksturze 96x96; przesuniecie warstw (-14, -14)
CAGE_RADIUS, CAGE_HEIGHT, CAGE_BARS = 15.0, 42.0, 10


def cage_bar(index):
    angle = index * TAU / CAGE_BARS + 0.16
    return CAGE_FEET + CAGE_RADIUS * math.cos(angle), CAGE_FEET + CAGE_RADIUS * math.sin(angle)


def icecage(front):
    """54 Frozen Cage: klatka z lodu - prety stoja na okregu wokol stop, spinaja je trzy obrecze,
    spod gornej wisza sople. Blizsza polowa klatki jest w teksturze nad postacia."""
    t = Tex(96)
    f = CAGE_FEET
    if not front:
        glow(t, f, f, 21.0, rgb("#5fb0ff"), 0.28, 1.5)
    ice = Stroke(t, 3.0)
    for index in range(CAGE_BARS):
        gx, gy = cage_bar(index)
        if ((gx - f) + (gy - f) >= 0.0) == front:
            ice.seg(gx, gy, *lifted(gx, gy, CAGE_HEIGHT), 1.5, 1.2)
        mx, my = polar(f, f, CAGE_RADIUS, (index + 0.5) * TAU / CAGE_BARS + 0.16)
        if ((mx - f) + (my - f) >= 0.0) == front:
            ice.seg(*lifted(mx, my, CAGE_HEIGHT), *lifted(mx, my, CAGE_HEIGHT - 5.0 - 4.0 * (index % 3)), 1.0, 0.1)
    for height, half in ((0.0, 1.1), (CAGE_HEIGHT * 0.5, 0.7), (CAGE_HEIGHT, 1.1)):
        level_ring(ice, f, f, height, CAGE_RADIUS, half, side=front)
    ice.paint(rgb("#3f8fe8"), core=0.0, glow=3.0, gk=0.4)
    ice.paint(rgb("#0e2a5c"), core=0.95, grow=0.7, add=False)
    ice.paint(rgb("#8fd0ff"), core=1.0, add=False)
    ice.paint(rgb("#f2fbff"), core=0.9, grow=-0.6, add=False)
    return t


def tex_icecage_back(frame, count):
    return icecage(False)


def tex_icecage_front(frame, count):
    return icecage(True)


def tex_icecage_glints(frame, count):
    """54 Frozen Cage, nad postacia: blyski na pretach od strony widza."""
    t = Tex(96)
    p = frame / count
    rng = random.Random(5454)
    for index in range(CAGE_BARS):
        gx, gy = cage_bar(index)
        if (gx - CAGE_FEET) + (gy - CAGE_FEET) < 0.0:
            continue
        x, y = lifted(gx, gy, 4.0 + rng.random() * (CAGE_HEIGHT - 6.0))
        power = max(0.0, math.sin(TAU * (p + rng.random()))) ** 3
        if power > 0.05:
            sparkle(t, x, y, 2.0 + 3.5 * power, rgb("#f2fbff"), power)
    return t


WRAP_FEET, WRAP_CENTER = 70.0, 60.0   # tekstura 96x96 nad postacia; przesuniecie warstwy (-12, -12)


def tex_helix(frame, count):
    """55 Twin Helix: dwie wstegi swiatla owijajace sylwetke od stop po glowe; wzor przesuwa sie
    w gore jak na slupku fryzjerskim. Wstega po dalszej stronie jest ciensza i znika za postacia."""
    t = Tex(96)
    f, c = WRAP_FEET, WRAP_CENTER
    p = frame / count
    for strand, tint in ((0.0, rgb("#55f0ff")), (math.pi, rgb("#ff6ad5"))):
        ribbon = Stroke(t, 4.0)
        previous = None
        steps = 72
        for step in range(steps + 1):
            s = step / steps
            angle = TAU * (1.75 * s - p) + strand
            radius = 13.0 - 3.0 * s
            dx, dy = radius * math.cos(angle), radius * math.sin(angle)
            x, y = lifted(f + dx, f + dy, -2.0 + 50.0 * s)
            depth = (dx + dy) / (radius * 1.4142)
            power = (0.62 + 0.38 * depth) * min(1.0, s * 8.0, (1.0 - s) * 8.0)
            if depth < 0.0:
                power *= hidden_behind(x, y, c, c)
            half = 1.05 + 0.45 * depth
            if previous:
                ribbon.seg(previous[0], previous[1], x, y, previous[3], half, previous[2], power)
            previous = (x, y, power, half)
        ribbon.paint(tint, core=0.95, glow=4.0, gk=0.4)
        ribbon.paint((1.0, 1.0, 1.0), core=0.7, grow=-0.6)
        # jasny punkt wedrujacy po wstedze w gore
        s = (p + strand / TAU) % 1.0
        angle = TAU * (1.75 * s - p) + strand
        radius = 13.0 - 3.0 * s
        dx, dy = radius * math.cos(angle), radius * math.sin(angle)
        x, y = lifted(f + dx, f + dy, -2.0 + 50.0 * s)
        seen = 1.0 if dx + dy >= 0.0 else hidden_behind(x, y, c, c)
        glow(t, x, y, 5.5, tint, 0.9 * seen * math.sin(math.pi * s))
    return t


def tex_ascension(frame, count):
    """56 Ascension: obrecze swiatla wznoszace sie od stop ponad glowe, jedna za druga; im wyzej,
    tym ciasniejsze. Na ziemi zostaje krag, z ktorego wychodza."""
    t = Tex(96)
    f, c = WRAP_FEET, WRAP_CENTER
    p = frame / count
    mint, white = rgb("#5fffcf"), rgb("#f0fff8")
    base = Stroke(t, 4.0)
    level_ring(base, f, f, 0.0, 16.5, 0.6, 0.55, center=(c, c))
    base.paint(mint, core=0.7, glow=4.0, gk=0.3)
    for index in range(4):
        life = (p + index / 4.0) % 1.0
        rings = Stroke(t, 4.0)
        level_ring(rings, f, f, -1.0 + 56.0 * life, 15.5 - 6.0 * life, 1.2 - 0.4 * life, math.sin(math.pi * life) ** 0.8, center=(c, c))
        rings.paint(mint, core=0.9, glow=4.0, gk=0.45)
        rings.paint(white, core=0.8, grow=-0.5)
    rng = random.Random(5656)
    for _ in range(8):
        angle, phase = rng.random() * TAU, rng.random()
        life = (p + phase) % 1.0
        dx, dy = 12.0 * math.cos(angle), 12.0 * math.sin(angle)
        x, y = lifted(f + dx, f + dy, 50.0 * life)
        seen = 1.0 if dx + dy >= 0.0 else hidden_behind(x, y, c, c)
        glow(t, x, y, 2.4, white, 0.8 * seen * math.sin(math.pi * life))
    return t


TALL_FEET, TALL_CENTER = 90.0, 80.0   # tekstura 128x128 nad postacia; przesuniecie warstwy (-16, -16)


def ground_ring(t, radius, half, color, power, glow_reach=4.0):
    """Okrag na ziemi wokol stop w wysokiej teksturze nad postacia - nie zaslania sylwetki."""
    ring = Stroke(t, glow_reach)
    previous = None
    for step in range(49):
        x, y = polar(TALL_FEET, TALL_FEET, radius, step * TAU / 48)
        k = hidden_behind(x, y, TALL_CENTER, TALL_CENTER)
        if previous:
            ring.seg(previous[0], previous[1], x, y, half, half, previous[2], k)
        previous = (x, y, k)
    ring.paint(color, core=power, glow=glow_reach, gk=0.4 * power)


def tex_thunderstrike(frame, count):
    """57 Thunderstrike: piorun z nieba w postac - leci z gory (z lewego gornego rogu), dwa
    uderzenia na petle, po kazdym fala na ziemi i iskry na sylwetce."""
    t = Tex(128)
    f, c = TALL_FEET, TALL_CENTER
    yellow, white = rgb("#ffc81e"), rgb("#fffbe0")
    stage, strike = frame % 6, frame // 6
    rng = random.Random(5757 + strike)
    power = (1.0, 0.6, 0.25, 0.0, 0.0, 0.0)[stage]
    top = lifted(f, f, 98.0, (rng.random() - 0.5) * 14.0)
    main = lightning(rng, top[0], top[1], f, f, 6.0, 5)
    twigs = []
    for _ in range(3):
        node = main[6 + int(rng.random() * 16)]
        end = lifted(node[0], node[1], -6.0 - rng.random() * 8.0, (10.0 + rng.random() * 8.0) * (1 if rng.random() < 0.5 else -1))
        twigs.append(lightning(rng, node[0], node[1], end[0], end[1], 3.0, 3))
    if power > 0.0:
        bolt = Stroke(t, 6.0)
        bolt.path(main[:7], 0.6, 1.3, 0.0, 1.0)             # gora pioruna wylania sie z nieba
        bolt.path(main[6:], 1.3, 1.0)
        for twig in twigs:
            bolt.path(twig, 0.6, 0.15, 0.8, 0.4)
        bolt.paint(yellow, core=0.9 * power, glow=6.0, gk=0.55 * power)
        if stage < 2:
            bolt.paint(white, core=power, grow=-0.45)
        glow(t, f, f, 14.0, white, 0.9 * power)
    if stage < 4:
        ground_ring(t, 7.0 + 6.5 * stage, 1.0, yellow, (1.0 - stage / 4.0) ** 1.3)
    if stage >= 2:
        sparks = random.Random(5800 + frame)
        for _ in range(2):
            along = sparks.random()
            ax = c + HEAD[0] + (FEET[0] - HEAD[0]) * along + (sparks.random() - 0.5) * 9.0
            ay = c + HEAD[1] + (FEET[1] - HEAD[1]) * along + (sparks.random() - 0.5) * 9.0
            bx, by = polar(ax, ay, 5.0 + sparks.random() * 6.0, sparks.random() * TAU)
            arc = Stroke(t, 3.0)
            arc.path(lightning(sparks, ax, ay, bx, by, 2.5, 3), 0.5, 0.15)
            arc.paint(yellow, core=0.75, glow=3.0, gk=0.4)
            arc.paint(white, core=0.7, grow=-0.3)
    return t


CLOUD_PUFFS = ((-11.0, 2.0, 6.5), (-4.0, -4.0, 8.0), (5.0, -3.0, 8.5), (12.0, 2.5, 6.5), (1.0, 4.5, 7.5), (-6.0, 5.5, 6.0), (7.0, 6.0, 6.0))


def tex_raincloud(frame, count):
    """58 Raincloud: chmura wiszaca nad glowa (wysoko = w lewym gornym rogu), pod nia cien na
    ziemi; z chmury leci deszcz, krople rozbryzguja sie wokol stop; czasem w chmurze blyska."""
    t = Tex(128)
    f, c = TALL_FEET, TALL_CENTER
    p = frame / count
    rng = random.Random(5858)
    fill(t, lambda x, y: 0.26 * clamp(1.0 - math.hypot(x - f, y - f) / 17.0) ** 0.7 * hidden_behind(x, y, c, c),
         (f - 18, f - 18, f + 18, f + 18), (0.0, 0.0, 0.0))
    lift = 60.0 + 1.5 * math.sin(TAU * p)
    flash = max(0.0, 1.0 - abs(frame - 6) / 1.5) if frame in (5, 6, 7) else 0.0
    for _ in range(16):
        ox, oy = polar(0.0, 0.0, rng.random() * 12.0, rng.random() * TAU)
        phase = rng.random()
        life = (p * 2 + phase) % 1.0
        fall = clamp(life / 0.8)
        height = (lift - 6.0) * (1.0 - fall)
        x, y = lifted(f + ox, f + oy, height)
        seen = 1.0 if ox + oy >= 0.0 else hidden_behind(x, y, c, c)
        if life < 0.8:
            drop = Stroke(t, 2.0)
            drop.seg(x, y, *lifted(x, y, 5.0), 0.55, 0.15)
            drop.paint(rgb("#a8d8ff"), core=0.9 * seen, glow=2.0, gk=0.3 * seen)
        else:
            burst = (life - 0.8) / 0.2
            splash = Stroke(t, 2.0)
            splash.ring(f + ox, f + oy, 1.2 + 3.2 * burst, 0.45)
            splash.paint(rgb("#d6ecff"), core=0.85 * (1.0 - burst) * seen, glow=2.0, gk=0.25 * (1.0 - burst) * seen)
    cx, cy = lifted(f, f, lift)
    dark, body, light = rgb("#161b28"), rgb("#465268"), rgb("#93a4c2")
    for grow, tone in ((1.0, dark), (0.0, None)):
        for index, (ox, oy, size) in enumerate(CLOUD_PUFFS):
            size += 0.5 * math.sin(TAU * (p + index * 0.17))
            box = (cx + ox - size - 3, cy + oy - size - 3, cx + ox + size + 3, cy + oy + size + 3)
            if tone:
                fill(t, sdf(sd_circle(cx + ox, cy + oy, size + grow)), box, tone)
            else:
                fill(t, sdf(sd_circle(cx + ox, cy + oy, size)), box,
                     lambda x, y, ox=ox, oy=oy, size=size: mix(mix(light, body, clamp(0.5 + ((x - cx - ox) + (y - cy - oy)) / (size * 1.6))),
                                                                (1.0, 1.0, 0.85), 0.75 * flash))
    if flash > 0.0:
        glow(t, cx, cy, 26.0, rgb("#fff6c0"), 0.5 * flash)
    return t


def tex_damocles(frame, count):
    """59 Sword of Damocles: wielki miecz wiszacy ostrzem w dol nad glowa postaci, na wlosie;
    kolysze sie lekko. Pod nim na ziemi pulsujacy czerwony krag."""
    t = Tex(128)
    f = TALL_FEET
    p = frame / count
    swing = 0.07 * math.sin(TAU * p)
    bob = 1.8 * math.sin(TAU * (p + 0.25))
    ground_ring(t, 11.0, 0.9, rgb("#ff2a30"), 0.55 + 0.35 * math.sin(TAU * p))
    length = 42.0
    cx, cy = lifted(f, f, 44.0 + length * 0.62 + bob)
    heading = TAU / 8 + swing                               # ostrze w dol = w prawo i w dol ekranu
    hilt = (cx - (length * 0.38 + 2.0) * math.cos(heading), cy - (length * 0.38 + 2.0) * math.sin(heading))
    thread = Stroke(t, 1.0)
    thread.seg(hilt[0], hilt[1], *lifted(f, f, 112.0), 0.35, 0.25, 0.8, 0.0)
    thread.paint(rgb("#e8e8f0"), core=0.75)
    tip = (cx + length * 0.62 * math.cos(heading), cy + length * 0.62 * math.sin(heading))
    aura = Stroke(t, 7.0)
    aura.seg(hilt[0], hilt[1], tip[0], tip[1], 2.5)
    aura.paint(rgb("#ff2a30"), core=0.0, glow=7.0, gk=0.45)
    draw_sword(t, cx, cy, heading, length, 6.4)
    sparkle(t, tip[0], tip[1], 3.0 + 3.0 * (0.5 + 0.5 * math.sin(TAU * 2 * p)), rgb("#ffe0e0"), 0.9)
    return t


GEYSER_FEET, GEYSER_CENTER = 74.0, 64.0   # tekstura 112x112 nad postacia; przesuniecie warstwy (-8, -8)


def tex_geyser(frame, count):
    """60 Geyser: fontanna - osiem strug wody tryska spod stop, leci lukiem w gore i spada na
    krag wokol postaci, gdzie rozbryzguje sie w kolka. Strugi za postacia znikaja za sylwetka."""
    t = Tex(112)
    f, c = GEYSER_FEET, GEYSER_CENTER
    p = frame / count
    water, foam = rgb("#58b8ff"), rgb("#eaf6ff")
    for index in range(8):
        angle = index * TAU / 8 + 0.2
        ux, uy = math.cos(angle), math.sin(angle)
        near = ux + uy >= 0.0
        jet = Stroke(t, 3.0)
        previous = None
        steps = 22
        for step in range(steps + 1):
            u = step / steps
            x, y = lifted(f + ux * 24.0 * u, f + uy * 24.0 * u, 4.0 * 33.0 * u * (1.0 - u))
            flow = 0.55 + 0.45 * math.sin(TAU * (3.0 * u - p + index * 0.13))
            power = flow * (1.0 if near else 0.75 * hidden_behind(x, y, c, c))
            half = 1.35 - 0.6 * u
            if previous:
                jet.seg(previous[0], previous[1], x, y, previous[3], half, previous[2], power)
            previous = (x, y, power, half)
        jet.paint(water, core=0.9, glow=3.0, gk=0.35)
        jet.paint(foam, core=0.75, grow=-0.5)
        lx, ly = f + ux * 24.0, f + uy * 24.0
        for ripple in range(2):
            life = (p + index * 0.13 + ripple * 0.5) % 1.0
            splash = Stroke(t, 2.0)
            splash.ring(lx, ly, 1.5 + 5.0 * life, 0.5)
            splash.paint(foam, core=0.8 * (1.0 - life), glow=2.0, gk=0.3 * (1.0 - life))
        for drop in range(3):
            life = (p * 2 + index * 0.21 + drop / 3.0) % 1.0
            dx, dy = lifted(lx + (drop - 1) * 2.5, ly + (1 - drop) * 2.0, 7.0 * math.sin(math.pi * life))
            glow(t, dx, dy, 1.8, foam, 0.8 * (1.0 - life))
    return t


STONE_FEET = 70.0                # stopy w teksturze 112x112; przesuniecie warstw (-4, -4)
STONE_GLYPHS = (
    (((-0.3, 0.15), (-0.3, 0.85)), ((-0.3, 0.6), (0.4, 0.85)), ((-0.3, 0.38), (0.3, 0.6))),
    (((-0.4, 0.15), (-0.4, 0.85), (0.4, 0.55), (0.4, 0.15)),),
    (((-0.3, 0.15), (-0.3, 0.85), (0.3, 0.68), (-0.3, 0.5), (0.35, 0.15)),),
    (((0.0, 0.15), (0.0, 0.85)), ((-0.45, 0.85), (0.0, 0.5), (0.45, 0.85))),
    (((-0.4, 0.15), (0.0, 0.5), (0.4, 0.15)), ((0.0, 0.5), (-0.35, 0.68), (0.0, 0.86), (0.35, 0.68), (0.0, 0.5))),
)


def runestones(frame, count, front):
    """61 Runestones: piec kamiennych tablic unoszacych sie wokol postaci - kazda stoi pionowo
    (jej boki ida po przekatnej rzutu), kolysze sie w gore i w dol, pod nia cien; runy na
    tablicach rozblyskuja po kolei."""
    t = Tex(112)
    f = STONE_FEET
    p = frame / count
    for index in range(5):
        angle = math.radians(18.0) + index * TAU / 5
        gx, gy = f + 25.0 * math.cos(angle), f + 25.0 * math.sin(angle)
        if ((gx - f) + (gy - f) >= 0.0) != front:
            continue
        tx, ty = -math.sin(angle), math.cos(angle)                      # wzdluz tablicy, po ziemi
        nx, ny = math.cos(angle), math.sin(angle)                       # grubosc, na zewnatrz kregu
        low = 8.0 + 2.5 * math.sin(TAU * (p + index / 5.0))
        high, wide = low + 22.0, 5.6

        def at(across, level, out=0.0):
            return lifted(gx + tx * across * wide * (1.0 - 0.2 * level) + nx * out, gy + ty * across * wide * (1.0 - 0.2 * level) + ny * out,
                          low + (high - low) * level)

        fill(t, lambda x, y: 0.32 * clamp(1.0 - math.hypot(x - gx, y - gy) / 6.5), (gx - 7, gy - 7, gx + 7, gy + 7), (0.0, 0.0, 0.0))
        back = [at(-1, 0, 2.6), at(1, 0, 2.6), at(1, 1, 2.6), at(-1, 1, 2.6)]
        face = [at(-1, 0), at(1, 0), at(1, 1), at(-1, 1)]
        for shape_points, tone in ((back, rgb("#262a32")), (face, None)):
            shape = sd_polygon(shape_points)
            fill(t, sdf(lambda x, y, shape=shape: shape(x, y) - 0.9), bounds(shape_points, 3), rgb("#14161c"))
            fill(t, sdf(shape), bounds(shape_points, 2),
                 tone or (lambda x, y: mix(rgb("#6c7280"), rgb("#3c414c"), clamp(0.5 + ((x - gx) * tx + (y - gy) * ty) / (wide * 2.2)))))
        shine = 0.3 + 0.7 * max(0.0, math.sin(TAU * (p - index / 5.0))) ** 2
        rune = Stroke(t, 3.0)
        for line in STONE_GLYPHS[index]:
            rune.path([at(across, level) for across, level in line], 0.42)
        rune.paint(rgb("#3fe8ff"), core=0.95 * shine, glow=3.0, gk=0.4 * shine)
        rune.paint(rgb("#e8fdff"), core=0.7 * shine, grow=-0.25)
    return t


def tex_runestones_back(frame, count):
    return runestones(frame, count, False)


def tex_runestones_front(frame, count):
    return runestones(frame, count, True)



# ==========================================================================
# 63-97 (23.11.2026): izometryczne efekty zbudowane jak 62 Tornado - duzy element przestrzenny
# w rzucie gry (polowka za postacia, polowka przed nia) i WLASNY plaski efekt na ziemi wokol stop.
# Wspolne narzedzia: layered (dwie warstwy - dalsza strona znika za sylwetka), solid/dome/spheroid
# (bryly obrotowe o pionowej osi = suma kol po przekatnej), poly3 (wielosciany cieniowane
# swiatlem z polnocnego zachodu), cylinder. Notatka: notes/24-efekty-runiczne.md.
# ==========================================================================

BIG_SIZE = 160               # tekstury przestrzenne 63-67 (poza meteorami)
BF, BC = 108.0, 98.0         # stopy i srodek efektu w tej teksturze; przesuniecie warstwy (-18, -18)
VIEW = (0.5, 0.5, 0.7071)    # kierunek do widza (wyzej i na poludniowy wschod = blizej)
LIGHT = (-0.38, -0.58, 0.72)  # swiatlo z polnocnego zachodu, z gory


def composite(dst, src, mask):
    """Naklada src na dst (alfa przemnozona); kazdy piksel src razy mask(x, y) 0..1."""
    for y in range(src.h):
        i = y * src.w
        for x in range(src.w):
            a = src.a[i]
            if a > 0.004:
                m = mask(x + 0.5, y + 0.5)
                if m > 0.0:
                    sa = (a if a < 1.0 else 1.0) * m
                    keep = 1.0 - sa
                    dst.r[i] = src.r[i] * m + dst.r[i] * keep
                    dst.g[i] = src.g[i] * m + dst.g[i] * keep
                    dst.b[i] = src.b[i] * m + dst.b[i] * keep
                    dst.a[i] = sa + dst.a[i] * keep
            i += 1


def layered(size, center, draw):
    """Rysuje klatke w dwoch warstwach: draw(front, behind). behind (ziemia i dalsza strona)
    znika za sylwetka, front lezy na wierzchu."""
    w, h = size if isinstance(size, tuple) else (size, size)
    front, behind = Tex(w, h), Tex(w, h)
    draw(front, behind)
    t = Tex(w, h)
    composite(t, behind, lambda x, y: hidden_behind(x, y, center[0], center[1]))
    composite(t, front, lambda x, y: 1.0)
    return t


def puff(t, x, y, radius, color, alpha):
    """Miekki oblok (kryjacy, nie swieci) - dym, kurz."""
    if alpha <= 0.01:
        return
    fill(t, lambda px, py: alpha * clamp(1.0 - math.hypot(px - x, py - y) / radius) ** 1.4,
         (x - radius, y - radius, x + radius, y + radius), color)


def solid(circles):
    """Bryla obrotowa o pionowej osi w rzucie gry = suma kol (poziome przekroje sa okregami
    przesunietymi po przekatnej). circles: (x, y, promien, s). Zwraca (odleglosc, s widocznej
    powierzchni) - wyzszy przekroj jest blizej widza, wiec widac najwyzsze kolo pod pikselem."""
    def distance(x, y):
        best = BIG
        for cx, cy, radius, _ in circles:
            d = math.hypot(x - cx, y - cy) - radius
            if d < best:
                best = d
        return best

    def top(x, y):
        best = 0.0
        for cx, cy, radius, s in circles:
            if s > best and math.hypot(x - cx, y - cy) <= radius:
                best = s
        return best

    box = (min(c[0] - c[2] for c in circles) - 2, min(c[1] - c[2] for c in circles) - 2,
           max(c[0] + c[2] for c in circles) + 2, max(c[1] + c[2] for c in circles) + 2)
    return distance, top, box


def dome(gx, gy, height, radius, rise, steps=12):
    """Kopula (polowa elipsoidy): podstawa na wysokosci height, promien radius, wysokosc rise."""
    circles = []
    for step in range(steps + 1):
        s = step / steps
        x, y = lifted(gx, gy, height + rise * s)
        circles.append((x, y, radius * math.sqrt(max(0.0, 1.0 - s * s)) + 0.05, s))
    return solid(circles)


def near_side(gx, gy, fx, fy):
    return (gx - fx) + (gy - fy) >= 0.0


# ==========================================================================
# 63 Meteor Shower - meteory spadaja z nieba wokol postaci. Wysokosc idzie po przekatnej, a lot
# ma dryf w bok (SIDE), wiec na ekranie spadaja stromo z gory. Upadek, blysk, fala po ziemi, krater
# stygnacy z bieli do czerwieni, odpryski i dym musza sie zgadzac w czasie: jedna tekstura nad
# postacia. Na ziemi wlasna tekstura: osmalona ziemia, stare kratery, migajace wegielki.
# ==========================================================================

MET_W, MET_H = 160, 188
MET_FEET = (96.0, 130.0)                   # przesuniecie warstwy (-6, -26)
MET_CENTER = (MET_FEET[0] - FEET[0], MET_FEET[1] - FEET[1])
MET_FRAMES, MET_FALL, MET_CRATER, MET_EVERY = 36, 6, 20, 4
MET_SKY, MET_DRIFT = 64.0, 36.0


def meteor_list():
    rng = random.Random(6363)
    result = []
    for index in range(MET_FRAMES // MET_EVERY):
        angle = 0.4 + index * 2.39996
        radius = 14.0 + rng.random() * 18.0
        gx, gy = polar(MET_FEET[0], MET_FEET[1], radius, angle)
        result.append((index * MET_EVERY, gx, gy, 0.95 + rng.random() * 0.4, 6300 + index))
    return result


METEORS = meteor_list()


def draw_meteor(t, hx, hy, dx, dy, length, size, power, rng):
    ex, ey = hx - dx * length, hy - dy * length
    tail = Stroke(t, 7.0)
    tail.seg(hx, hy, ex, ey, 2.7 * size, 0.25, power, 0.0)
    tail.paint(rgb("#ff2a08"), core=0.0, glow=7.0, gk=0.55)
    tail.paint(rgb("#ff6a14"), core=0.95)
    tail.paint(rgb("#ffb830"), core=0.95, grow=-0.8)
    hot = Stroke(t, 1.5)
    hot.seg(hx, hy, hx - dx * length * 0.5, hy - dy * length * 0.5, 1.5 * size, 0.2, power, 0.0)
    hot.paint(rgb("#fff4cc"), core=1.0)
    for ember in range(4):
        along = 0.3 + 0.2 * ember + rng.random() * 0.1
        jitter = (rng.random() - 0.5) * 6.0
        x, y = hx - dx * length * along - dy * jitter, hy - dy * length * along + dx * jitter
        glow(t, x, y, 2.6, rgb("#ffb040"), 0.9 * power * (1.0 - along))
    glow(t, hx, hy, 10.0 * size, rgb("#ff8a28"), 0.75 * power)
    fill(t, sdf(sd_circle(hx, hy, 2.1 * size)), (hx - 4, hy - 4, hx + 4, hy + 4), rgb("#fffbea"), power)


def tex_meteor_shower(frame, count):
    fx, fy = MET_FEET

    def draw(front, behind):
        for start, gx, gy, size, seed in METEORS:
            age = (frame - start) % count
            air = front if near_side(gx, gy, fx, fy) else behind
            sx, sy = lifted(gx, gy, MET_SKY, MET_DRIFT)
            span = math.hypot(gx - sx, gy - sy)
            dx, dy = (gx - sx) / span, (gy - sy) / span
            rng = random.Random(seed * 100 + age)
            if age < MET_FALL:
                w = ((age + 0.5) / MET_FALL) ** 1.2
                hx, hy = sx + (gx - sx) * w, sy + (gy - sy) * w
                power = min(1.0, (age + 1) / 2.0)
                smoke = Stroke(air, 1.0)
                smoke.seg(sx, sy, hx, hy, 0.5, 1.4, 0.0, 0.32)
                smoke.paint(rgb("#6a5a50"), core=1.0, add=False)
                # na ziemi rosnie plamka swiatla - tu spadnie
                glow(behind, gx, gy, 5.0 + 6.0 * w, rgb("#ff7a20"), 0.5 * w)
                draw_meteor(air, hx, hy, dx, dy, min(30.0 * size, span * w + 3.0), size, power, rng)
                continue
            a = age - MET_FALL
            if a >= MET_CRATER:
                continue
            cool = a / float(MET_CRATER)
            if a < 4:
                smoke = Stroke(air, 1.0)
                smoke.seg(sx, sy, gx, gy, 0.5, 1.4, 0.0, 0.32 * (1.0 - a / 4.0))
                smoke.paint(rgb("#6a5a50"), core=1.0, add=False)
            puff(behind, gx, gy, 7.5 * size, rgb("#1e120c"), 0.6 * (1.0 - cool ** 2))
            hot = mix(rgb("#fff0a0"), rgb("#ff6a10"), clamp(cool * 2.5)) if cool < 0.4 else mix(rgb("#ff6a10"), rgb("#8a1206"), clamp((cool - 0.4) / 0.6))
            glow(behind, gx, gy, 5.5 * size, hot, 1.0 * (1.0 - cool) ** 0.8)
            rim = Stroke(behind, 2.0)
            rim.ring(gx, gy, 3.4 * size, 0.6)
            rim.paint(hot, core=0.75 * (1.0 - cool), glow=2.0, gk=0.3 * (1.0 - cool))
            if a < 7:
                life = a / 7.0
                wave = Stroke(behind, 3.0)
                wave.ring(gx, gy, 4.0 + 11.0 * life ** 0.7, 1.4 - 0.8 * life)
                fade = (1.0 - life) ** 1.2
                wave.paint(rgb("#ffb040"), core=0.85 * fade, glow=3.0, gk=0.4 * fade)
            if a < 3:
                flash = (1.0, 0.55, 0.22)[a]
                glow(air, gx, gy, 24.0, rgb("#ff8a20"), 0.6 * flash)
                glow(air, gx, gy, 12.0, rgb("#fff6d8"), 1.0 * flash)
            if a < 8:
                life = a / 8.0
                debris = random.Random(seed)
                for _ in range(7):
                    angle = debris.random() * TAU
                    reach = 9.0 + debris.random() * 8.0
                    rise = 7.0 + debris.random() * 7.0
                    ox, oy = polar(gx, gy, 2.0 + reach * life, angle)
                    x, y = lifted(ox, oy, 4.0 * rise * life * (1.0 - life))
                    side = front if near_side(ox, oy, fx, fy) else behind
                    glow(side, x, y, 3.0, rgb("#ff8a20"), 0.85 * (1.0 - life))
                    fill(side, sdf(sd_circle(x, y, 0.95)), (x - 2, y - 2, x + 2, y + 2), rgb("#3a2418"), 1.0 - life * 0.5)
            if 1 <= a < 15:
                life = (a - 1) / 14.0
                x, y = lifted(gx, gy, 3.0 + 17.0 * life)
                puff(air, x, y, 4.0 + 5.5 * life, rgb("#57504c"), 0.42 * (1.0 - life))

    return layered((MET_W, MET_H), MET_CENTER, draw)


def tex_meteor_ground(frame, count):
    """63, pod postacia (srodek = stopy): osmalona ziemia, stare kratery, migajace wegielki."""
    t = Tex(112)
    c = 56.0
    p = frame / count
    rng = random.Random(6301)
    blobs = [(polar(c, c, 6.0 + rng.random() * 28.0, rng.random() * TAU), 10.0 + rng.random() * 10.0) for _ in range(11)]

    def scorch(x, y):
        edge = clamp((48.0 - math.hypot(x - c, y - c)) / 10.0)
        return 0.34 * edge * max(clamp(1.0 - math.hypot(x - bx, y - by) / radius) ** 0.7 for (bx, by), radius in blobs)

    fill(t, scorch, (2, 2, 110, 110), rgb("#1a100a"))
    for index in range(5):
        x, y = polar(c, c, 20.0 + rng.random() * 22.0, rng.random() * TAU)
        size = 2.5 + rng.random() * 2.0
        puff(t, x, y, size + 3.0, rgb("#120a06"), 0.5)
        ring = Stroke(t, 1.5)
        ring.ring(x, y, size, 0.6)
        ring.paint(rgb("#4a3020"), core=0.8, glow=1.5, gk=0.3, add=False)
    for index in range(22):
        x, y = polar(c, c, 10.0 + rng.random() * 36.0, rng.random() * TAU)
        phase, speed = rng.random(), 1 + int(rng.random() * 2)
        power = (0.5 + 0.5 * math.sin(TAU * (p * speed + phase))) ** 2
        glow(t, x, y, 3.2, rgb("#ff6a14"), 0.55 * power + 0.1)
        fill(t, sdf(sd_circle(x, y, 0.7)), (x - 2, y - 2, x + 2, y + 2), rgb("#ffd080"), 0.4 + 0.6 * power)
    return t


# ==========================================================================
# 64 Medusae - trzy swiecace meduzy krazace wokol postaci na wysokosci glowy. Dzwon to kopula
# o pionowej osi (w rzucie: kola po przekatnej), macki zwisaja w dol - po przekatnej w prawo
# i w dol - i ciagna sie za meduza. Petla to 1/3 okrazenia; wysokosc i skurcz zaleza od kata,
# wiec po petli kazda meduza staje sie nastepna. Z ziemi ida babelki. Na ziemi wlasna tekstura:
# falujace refleksy swiatla jak na dnie.
# ==========================================================================

JELLY_FRAMES, JELLY_ORBIT = 32, 25.0


def jellies(p):
    result = []
    for index in range(3):
        angle = 0.3 + index * TAU / 3 + TAU * p / 3
        pulse = 0.5 + 0.5 * math.sin(2 * angle + TAU * 2 * p)          # 1 = skurcz
        height = 31.0 + 6.0 * math.sin(2 * angle) + 2.5 * pulse
        gx, gy = BF + JELLY_ORBIT * math.cos(angle), BF + JELLY_ORBIT * math.sin(angle)
        result.append((gx, gy, height, pulse, (-math.sin(angle), math.cos(angle))))
    return result


def draw_jelly(t, gx, gy, h, pulse, tangent, p, power):
    rb, hb = 8.6 * (1.0 - 0.14 * pulse), 7.6 * (1.0 + 0.22 * pulse)
    pink, white = rgb("#ff8ad8"), rgb("#fff0fb")
    tent = Stroke(t, 2.5)
    for k in range(9):
        u = k * TAU / 9 + 0.2
        sx, sy = gx + rb * 0.85 * math.cos(u), gy + rb * 0.85 * math.sin(u)
        length = 18.0 + 7.0 * (0.5 + 0.5 * math.sin(k * 1.7))
        points = []
        for step in range(12):
            q = step / 11.0
            drag = 6.0 * q * q
            points.append(lifted(sx - tangent[0] * drag, sy - tangent[1] * drag, h - length * q,
                                 1.7 * q * math.sin(TAU * (1.4 * q - 2 * p) + k * 0.9)))
        tent.path(points, 0.6, 0.15, power, 0.1 * power)
    tent.paint(rgb("#ff70d0"), core=0.9, glow=2.5, gk=0.4)
    tent.paint(rgb("#ffd8f4"), core=0.6, grow=-0.35)
    arms = Stroke(t, 2.5)
    for k in range(3):
        u = k * TAU / 3 + 0.9
        sx, sy = gx + 1.6 * math.cos(u), gy + 1.6 * math.sin(u)
        points = []
        for step in range(10):
            q = step / 9.0
            points.append(lifted(sx - tangent[0] * 3.5 * q * q, sy - tangent[1] * 3.5 * q * q, h - 0.5 - 12.0 * q,
                                 2.6 * q * math.sin(TAU * (q - 2 * p) + k * 2.1)))
        arms.path(points, 1.15, 0.35, 0.95 * power, 0.25 * power)
    arms.paint(rgb("#c050ff"), core=0.85, glow=2.5, gk=0.35)
    arms.paint(rgb("#ffd0f4"), core=0.6, grow=-0.6)
    distance, top, box = dome(gx, gy, h, rb, hb)
    fill(t, sdf(lambda x, y: distance(x, y) - 0.7), box, rgb("#4a0a5a"), 0.45 * power)
    # dzwon: przy brzegu przejrzysty fiolet, ku szczytowi jasny roz
    fill(t, lambda x, y: clamp(0.5 - distance(x, y)) * (0.38 + 0.4 * top(x, y)) * power, box,
         lambda x, y: mix(rgb("#8a30d8"), rgb("#ffc4f0"), top(x, y) ** 0.7))
    cx, cy = lifted(gx, gy, h + hb * 0.35)
    glow(t, cx, cy, rb * 2.1, rgb("#e070ff"), 0.45 * power)
    clover = Stroke(t, 1.5)
    for k in range(4):
        lx, ly = polar(cx, cy, rb * 0.3, k * TAU / 4 + 0.4)
        clover.ring(lx, ly, rb * 0.17, 0.45)
    clover.paint(rgb("#ffe0ff"), core=0.5 * power, glow=1.5, gk=0.25 * power)
    rim = Stroke(t, 3.0)
    rx, ry = lifted(gx, gy, h)
    rim.ring(rx, ry, rb, 0.55)
    rim.paint(pink, core=0.9 * power, glow=3.0, gk=0.5 * power)
    rim.paint(white, core=0.6 * power, grow=-0.3)
    hx, hy = lifted(gx - rb * 0.3, gy - rb * 0.3, h + hb * 0.75)
    glow(t, hx, hy, 2.6, white, 0.75 * power)


def tex_medusae(frame, count):
    p = frame / count

    def draw(front, behind):
        rng = random.Random(6464)
        for _ in range(10):                       # babelki
            angle, radius, phase = rng.random() * TAU, 7.0 + rng.random() * 24.0, rng.random()
            life = (p * 2 + phase) % 1.0
            gx, gy = polar(BF, BF, radius, angle)
            x, y = lifted(gx, gy, 52.0 * life, 1.4 * math.sin(TAU * (3 * life + phase)))
            size = 0.9 + 1.3 * life
            power = min(1.0, life * 6.0) * min(1.0, (1.0 - life) * 5.0)
            side = front if near_side(gx, gy, BF, BF) else behind
            bubble = Stroke(side, 1.5)
            bubble.ring(x, y, size, 0.4)
            bubble.paint(rgb("#9ff0ff"), core=0.8 * power, glow=1.5, gk=0.3 * power)
            glow(side, x - size * 0.4, y - size * 0.4, 1.2, rgb("#ffffff"), 0.8 * power)
        order = sorted(jellies(p), key=lambda j: j[0] + j[1])
        for gx, gy, h, pulse, tangent in order:
            draw_jelly(front if near_side(gx, gy, BF, BF) else behind, gx, gy, h, pulse, tangent, p, 1.0)

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_medusa_caustics(frame, count):
    """64, pod postacia (srodek = stopy): siatka refleksow swiatla jak na dnie i ton wody."""
    t = Tex(112)
    c = 56.0
    p = frame / count
    waves = ((0.31, 0.56, 1), (2.45, 0.49, -1), (4.30, 0.53, 2))
    fill(t, lambda x, y: 0.26 * clamp(1.0 - math.hypot(x - c, y - c) / 46.0) ** 0.7, (2, 2, 110, 110), rgb("#0e3a6a"))

    def light(x, y):
        dx, dy = x - c, y - c
        radius = math.hypot(dx, dy)
        if radius > 46.0:
            return 0.0
        total = 0.0
        for angle, freq, turns in waves:
            total += math.sin((dx * math.cos(angle) + dy * math.sin(angle)) * freq + TAU * p * turns + radius * 0.05)
        line = clamp(1.0 - abs(total) / 0.42) ** 1.8
        fade = clamp((radius - 5.0) / 9.0) * clamp((46.0 - radius) / 18.0)
        return 0.42 * line * fade

    fill(t, light, (2, 2, 110, 110), rgb("#7ae8ff"), add=True)
    return t


# ==========================================================================
# 65 Singularity - czarna dziura wisi wysoko nad glowa (po przekatnej), wokol niej poziomy dysk
# goracej materii; dysk lezy plasko, wiec kreci go warstwa (speed), a w rzucie poziomy okrag
# jest okregiem. Z ziemi wokol postaci odrywaja sie kamienie i iskry i spirala ida w gore do
# dysku. Na ziemi wlasna tekstura: ciemny lej grawitacyjny z ramionami pylu, tez obracany.
# ==========================================================================

SING_H = 60.0                               # wysokosc dysku nad stopami; srodek dysku: (-32, -32) od srodka efektu
SING_FRAMES, SING_DISK_IN, SING_DISK_OUT = 48, 9.5, 20.0


def tex_void_debris(frame, count):
    p = frame / count

    def draw(front, behind):
        rng = random.Random(6565)
        for index in range(22):
            a0, r0, phase = rng.random() * TAU, 25.0 + rng.random() * 17.0, rng.random()
            rock = index % 3 == 0
            life = (p + phase) % 1.0

            def at(s, a0=a0, r0=r0):
                angle = a0 + 1.25 * TAU * s ** 0.85
                radius = r0 + (SING_DISK_OUT - 1.5 - r0) * smooth(s)
                gx, gy = BF + radius * math.cos(angle), BF + radius * math.sin(angle)
                return lifted(gx, gy, SING_H * s ** 1.5), gx, gy

            (x, y), gx, gy = at(life)
            power = smooth(life / 0.12) * (1.0 - smooth((life - 0.82) / 0.18))
            if power < 0.03:
                continue
            side = front if near_side(gx, gy, BF, BF) else behind
            trail = [at(max(0.0, life - k * 0.02))[0] for k in range(8)]
            streak = Stroke(side, 3.5)
            streak.path(trail, 1.25 if rock else 1.0, 0.15, power, 0.0)
            streak.paint(rgb("#a050ff"), core=0.9, glow=3.5, gk=0.5)
            streak.paint(rgb("#f6eaff"), core=0.85, grow=-0.5)
            if rock:
                glow(side, x, y, 5.0, rgb("#c070ff"), 0.8 * power)
                spin = TAU * (life * 3.0 + phase)
                shape = [polar(x, y, (2.6, 1.8, 2.3, 1.7)[k], spin + k * TAU / 4) for k in range(4)]
                fill(side, sdf(lambda px, py, shape=sd_polygon(shape): shape(px, py) - 0.7), bounds(shape, 3), rgb("#d8b0ff"), power)
                fill(side, sdf(sd_polygon(shape)), bounds(shape, 2), rgb("#2a1838"), power)
            else:
                glow(side, x, y, 3.4, rgb("#ffffff"), 0.95 * power)
        # kurz zrywany z ziemi wokol stop (lezy na ziemi, znika przy sylwetce)
        for index in range(6):
            angle = index * TAU / 6 + TAU * p
            gx, gy = polar(BF, BF, 13.0, angle)
            puff(behind, gx, gy, 5.0, rgb("#3a1850"), 0.25)

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_void_disk(frame, count):
    """65, dysk akrecyjny (srodek tekstury = srodek dysku). Lezy plasko - kreci go warstwa."""
    t = Tex(52)
    c = 26.0

    def tone(radius):
        u = clamp((radius - SING_DISK_IN) / (SING_DISK_OUT - SING_DISK_IN))
        if u < 0.25:
            return mix(rgb("#fff6d8"), rgb("#ffc040"), u / 0.25)
        if u < 0.6:
            return mix(rgb("#ffc040"), rgb("#ff5418"), (u - 0.25) / 0.35)
        return mix(rgb("#ff5418"), rgb("#8a1a8a"), (u - 0.6) / 0.4)

    def cover(x, y):
        radius = math.hypot(x - c, y - c)
        inner = clamp(radius - SING_DISK_IN + 0.5)
        outer = clamp((SING_DISK_OUT + 1.0 - radius) / 4.0)
        return 0.85 * inner * outer ** 1.2

    fill(t, cover, (2, 2, 50, 50), lambda x, y: tone(math.hypot(x - c, y - c)), add=True)
    rng = random.Random(6566)
    arms = Stroke(t, 2.0)
    for index in range(16):
        a0 = index * TAU / 16 + rng.random() * 0.3
        points = []
        for step in range(9):
            radius = SING_DISK_OUT - 0.5 - step * (SING_DISK_OUT - SING_DISK_IN - 1.0) / 8.0
            points.append(polar(c, c, radius, a0 + (SING_DISK_OUT - radius) * 0.16))
        arms.path(points, 0.45, 0.55, 0.0, 0.5 + 0.5 * rng.random())
    arms.paint(rgb("#fff2c8"), core=0.7, glow=2.0, gk=0.25)
    return t


def tex_void_core(frame, count):
    """65, kula (srodek tekstury = srodek dysku): czern z cienkim pierscieniem fotonow."""
    t = Tex(36)
    c = 18.0
    p = frame / count
    glow(t, c, c, 15.0, rgb("#7a3aff"), 0.35)
    ring = Stroke(t, 3.0)
    ring.ring(c, c, 8.3, 0.55)
    flicker = 0.8 + 0.2 * math.sin(TAU * 2 * p)

    def arc(u):
        return 0.7 + 0.3 * math.cos(u - TAU * p)

    ring.paint(rgb("#ffcf80"), core=flicker, glow=3.0, gk=0.5 * flicker)
    bright = Stroke(t, 1.0)
    bright.ellipse(c, c, 8.3, 8.3, half=0.35, k=arc, steps=40)
    bright.paint(rgb("#ffffff"), core=0.8)
    fill(t, sdf(sd_circle(c, c, 7.6)), (c - 9, c - 9, c + 9, c + 9), rgb("#040106"))
    return t


def tex_void_well(frame, count):
    """65, pod postacia (srodek = stopy): ciemny lej i ramiona pylu wciagane do srodka. Plaski."""
    t = Tex(128)
    c = 64.0
    fill(t, lambda x, y: 0.5 * clamp(1.0 - math.hypot(x - c, y - c) / 44.0) ** 1.1, (2, 2, 126, 126), rgb("#0a0410"))
    rng = random.Random(6567)
    arms = Stroke(t, 4.0)
    for index in range(7):
        a0 = index * TAU / 7 + rng.random() * 0.3
        points = []
        for step in range(22):
            radius = 50.0 - step * 2.0
            points.append(polar(c, c, radius, a0 + (50.0 - radius) * 0.055))
        arms.path(points, 1.6, 0.4, 0.0, 0.8)
    arms.paint(rgb("#6a2ad8"), core=0.45, glow=4.0, gk=0.35)
    arms.paint(rgb("#d0b0ff"), core=0.35, grow=-0.9)
    for index in range(26):
        radius = 12.0 + rng.random() * 36.0
        x, y = polar(c, c, radius, rng.random() * TAU)
        fill(t, sdf(sd_circle(x, y, 0.6 + rng.random() * 0.6)), (x - 2, y - 2, x + 2, y + 2), rgb("#c8a8ff"), 0.3 + 0.5 * (1 - radius / 48.0), add=True)
    return t


# ==========================================================================
# 66 Earthshatter - fala kamiennych kolcow obiega postac: kazdy wybija sie z ziemi (pekniecia
# z bursztynowym blaskiem, kurz, odlamki), stoi chwile i kruszy sie z powrotem. Kolce to
# prawdziwe ostroslupy w rzucie gry: sciany widoczne od strony widza, cieniowane swiatlem
# z polnocnego zachodu. Na ziemi wlasna tekstura: pierscien popekanych plyt nad zarem.
# ==========================================================================

SHATTER_FRAMES, SHATTER_COUNT, SHATTER_RING = 32, 14, 24.0


def shatter_spikes():
    rng = random.Random(6666)
    result = []
    for index in range(SHATTER_COUNT):
        angle = index * TAU / SHATTER_COUNT + (rng.random() - 0.5) * 0.15
        radius = SHATTER_RING + (rng.random() - 0.5) * 4.0
        result.append((angle, radius, 21.0 + rng.random() * 8.0, 5.0 + rng.random() * 1.5,
                       3.0 + rng.random() * 2.5, rng.random() * TAU, 6600 + index, index / SHATTER_COUNT))
    return result


SPIKES = shatter_spikes()


def dot3(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def draw_spike(t, gx, gy, height, base, lean, turn, seed, vein):
    """Kamienny ostroslup o szesciokatnej podstawie na ziemi w (gx, gy); szczyt na wysokosci
    height, odchylony na zewnatrz o lean (wektor po ziemi)."""
    corners = [(gx + base * math.cos(turn + k * TAU / 6), gy + base * math.sin(turn + k * TAU / 6), 0.0) for k in range(6)]
    apex = (gx + lean[0], gy + lean[1], height)
    light_n = math.sqrt(dot3(LIGHT, LIGHT))
    faces = []
    for k in range(6):
        v0, v1 = corners[k], corners[(k + 1) % 6]
        e1 = (v1[0] - v0[0], v1[1] - v0[1], 0.0)
        e2 = (apex[0] - v0[0], apex[1] - v0[1], apex[2])
        n = (e1[1] * e2[2] - e1[2] * e2[1], e1[2] * e2[0] - e1[0] * e2[2], e1[0] * e2[1] - e1[1] * e2[0])
        out = ((v0[0] + v1[0]) / 2 - gx, (v0[1] + v1[1]) / 2 - gy, 0.0)
        if dot3(n, out) < 0.0:
            n = (-n[0], -n[1], -n[2])
        length = math.sqrt(dot3(n, n)) or 1.0
        n = (n[0] / length, n[1] / length, n[2] / length)
        if dot3(n, VIEW) <= 0.0:
            continue
        shade = clamp(dot3(n, LIGHT) / light_n)
        faces.append((shade, [lifted(v0[0], v0[1], 0.0), lifted(v1[0], v1[1], 0.0), lifted(apex[0], apex[1], apex[2])]))
    for _, points in faces:
        shape = sd_polygon(points)
        fill(t, sdf(lambda x, y, shape=shape: shape(x, y) - 0.9), bounds(points, 3), rgb("#121116"))
    for shade, points in faces:
        tone = mix(rgb("#3c3a44"), rgb("#e2dccf"), 0.12 + 0.88 * shade ** 0.85)
        fill(t, sdf(sd_polygon(points)), bounds(points, 2), tone)
    edges = Stroke(t, 0.5)
    for _, points in faces:
        edges.seg(points[0][0], points[0][1], points[2][0], points[2][1], 0.3)
    edges.paint(rgb("#2a221c"), core=0.45, add=False)
    if vein > 0.02:
        rng = random.Random(seed)
        bx, by = lifted(gx + base * 0.55, gy + base * 0.55, 0.5)
        tx, ty = lifted(gx + lean[0] * 0.7, gy + lean[1] * 0.7, height * 0.7)
        crack = Stroke(t, 3.0)
        crack.path(lightning(rng, bx, by, tx, ty, 2.0, 3), 0.55, 0.15)
        crack.paint(rgb("#ff8a1a"), core=0.9 * vein, glow=3.0, gk=0.5 * vein)
        crack.paint(rgb("#ffe6a0"), core=0.8 * vein, grow=-0.3)


def tex_earthshatter(frame, count):
    p = frame / count

    def draw(front, behind):
        spikes = sorted(SPIKES, key=lambda s: math.cos(s[0]) + math.sin(s[0]))
        for angle, radius, tall, base, lean, turn, seed, delay in spikes:
            life = (p - delay) % 1.0
            gx, gy = polar(BF, BF, radius, angle)
            ux, uy = math.cos(angle), math.sin(angle)
            side = front if near_side(gx, gy, BF, BF) else behind
            rng = random.Random(seed)
            if life < 0.8:                           # slad na ziemi: pekniecia, potem gruz
                scar = 1.0 if life < 0.55 else 1.0 - (life - 0.55) / 0.25
                puff(behind, gx, gy, base + 4.0, rgb("#1c1610"), 0.45 * scar)
                cracks = Stroke(behind, 3.0)
                for k in range(5):
                    heading = turn + k * TAU / 5 + rng.random() * 0.5
                    reach = 5.0 + rng.random() * 5.0
                    points = [(gx, gy)]
                    for step in range(3):
                        heading += (rng.random() - 0.5) * 0.8
                        points.append(polar(points[-1][0], points[-1][1], reach / 3.0, heading))
                    cracks.path(points, 0.75, 0.2)
                burst = 1.0 - smooth(life / 0.25)
                cracks.paint(rgb("#14100c"), core=0.9 * scar, grow=0.5, add=False)
                cracks.paint(rgb("#ff8a1a"), core=0.95 * burst, glow=3.0, gk=0.5 * burst)
            if life < 0.07:
                height = tall * (1.0 - (1.0 - life / 0.07) ** 3)
            elif life < 0.45:
                height = tall
            elif life < 0.55:
                height = tall * (1.0 - (life - 0.45) / 0.1) ** 1.3
            else:
                height = 0.0
            if height > 1.0:
                vein = 1.0 if life < 0.1 else max(0.4, 1.0 - (life - 0.1) / 0.15)
                draw_spike(side, gx, gy, height, base, (ux * lean * height / tall, uy * lean * height / tall), turn, seed, vein)
            if life < 0.14:                          # kurz i odlamki przy wybiciu
                burst = life / 0.14
                for k in range(7):
                    px, py = polar(gx, gy, base + 1.0 + 7.0 * burst, turn + k * TAU / 7)
                    puff(side if near_side(px, py, BF, BF) else behind, px, py, 3.5 + 2.5 * burst, rgb("#6a5a4a"), 0.5 * (1.0 - burst))
                for k in range(5):
                    heading = rng.random() * TAU
                    reach, rise = 6.0 + rng.random() * 8.0, 6.0 + rng.random() * 8.0
                    ox, oy = polar(gx, gy, base + reach * burst, heading)
                    x, y = lifted(ox, oy, 4.0 * rise * burst * (1.0 - burst))
                    chip = [polar(x, y, 1.3, heading + k2 * TAU / 3) for k2 in range(3)]
                    fill(side, sdf(sd_polygon(chip)), bounds(chip, 2), rgb("#8a7e6e"), 1.0 - burst * 0.4)
            if 0.45 <= life < 0.65:                  # kruszenie: odlamki spadaja ze zbocza
                fall = (life - 0.45) / 0.2
                for k in range(5):
                    heading = rng.random() * TAU
                    start = tall * (0.3 + 0.5 * rng.random())
                    ox, oy = polar(gx, gy, base * 0.6 + 4.0 * fall, heading)
                    x, y = lifted(ox, oy, start * (1.0 - fall * fall))
                    chip = [polar(x, y, 1.5, heading + fall * 4.0 + k2 * TAU / 3) for k2 in range(3)]
                    fill(side if near_side(ox, oy, BF, BF) else behind, sdf(sd_polygon(chip)), bounds(chip, 2), rgb("#7a6e60"), 1.0 - fall * 0.5)
                puff(side, *lifted(gx, gy, 3.0 + 6.0 * fall), 5.0 + 3.0 * fall, rgb("#6a5a4a"), 0.4 * (1.0 - fall))

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_shatter_ground(frame, count):
    """66, pod postacia (srodek = stopy): pierscien popekanych kamiennych plyt; szczeliny jarza sie zarem."""
    t = Tex(112)
    c = 56.0
    rng = random.Random(6667)
    seams = sorted(rng.random() * TAU for _ in range(12))
    tones = [mix(rgb("#55545a"), rgb("#7c7a78"), rng.random()) for _ in seams]
    inner, outer, middle = 17.0, 30.0, SHATTER_RING

    def slab(x, y):
        radius = math.hypot(x - c, y - c)
        if radius < inner or radius > outer:
            return -1
        angle = math.atan2(y - c, x - c) % TAU
        index = 0
        for k, seam in enumerate(seams):
            if angle >= seam:
                index = k
        return index * 2 + (1 if radius > middle else 0)

    colors = []
    for tone in tones:
        colors.extend([tone, mix(tone, rgb("#2a2a30"), 0.2)])
    fill_regions(t, slab, (2, 2, 110, 110), colors, alpha=0.5)
    lines = Stroke(t, 4.0)
    lines.ring(c, c, inner, 0.6)
    lines.ring(c, c, outer, 0.6)
    lines.ring(c, c, middle, 0.9)
    for seam in seams:
        lines.seg(*polar(c, c, inner, seam), *polar(c, c, outer, seam), 0.6)
    lines.paint(rgb("#141216"), core=0.75, add=False)
    glow_line = Stroke(t, 5.0)
    glow_line.ring(c, c, middle, 0.45)
    glow_line.paint(rgb("#ff7a14"), core=0.0, glow=5.0, gk=0.45)
    glow_line.paint(rgb("#ffc060"), core=0.9)
    for _ in range(14):
        x, y = polar(c, c, outer + 2.0 + rng.random() * 12.0, rng.random() * TAU)
        size = 0.8 + rng.random() * 1.2
        fill(t, sdf(sd_circle(x, y, size + 0.6)), (x - 3, y - 3, x + 3, y + 3), rgb("#1a1512"), 0.8)
        fill(t, sdf(sd_circle(x, y, size)), (x - 3, y - 3, x + 3, y + 3), rgb("#7a6e60"), 0.9)
    return t


# ==========================================================================
# 67 Fairy Ring - krag muchomorow wokol postaci (lodyga stoi po przekatnej, kapelusz to kopula
# z bialymi kropkami i rabkiem blaszek od strony widza). Swiatlo obiega krag, z kapeluszy
# unosza sie zarodniki, a dwie wrozki krazace w przeciwne strony zostawiaja iskrzacy slad.
# Grzyby nie ruszaja sie - dwie statyczne tekstury (za / przed postacia); swiatlo, zarodniki
# i wrozki w trzeciej. Na ziemi wlasna tekstura: ciemniejszy pierscien trawy z kepkami.
# ==========================================================================

FAIRY_FRAMES = 32


def fairy_mushrooms():
    rng = random.Random(6767)
    result = []
    for index in range(14):
        angle = index * TAU / 14 + (rng.random() - 0.5) * 0.2
        radius = 24.0 + (rng.random() - 0.5) * 4.0
        big = index % 2 == 0
        stem = (8.5 + rng.random() * 2.5) if big else (5.0 + rng.random() * 1.5)
        cap = (4.3 + rng.random() * 0.6) if big else (2.9 + rng.random() * 0.5)
        gx, gy = polar(BF, BF, radius, angle)
        result.append((gx, gy, stem, cap, rng.random() * TAU, index))
        if big and rng.random() < 0.4:            # maly towarzysz obok duzego
            ox, oy = polar(gx, gy, 4.5, angle + (1.6 if rng.random() < 0.5 else -1.6))
            result.append((ox, oy, 3.2 + rng.random(), 2.0 + rng.random() * 0.4, rng.random() * TAU, index))
    return result


MUSHROOMS = fairy_mushrooms()


def draw_mushroom(t, gx, gy, stem, cap, turn):
    lean = 0.12 * stem
    tx, ty = gx + lean * math.cos(turn), gy + lean * math.sin(turn)
    stalk = Stroke(t, 1.0)
    bottom, top_point = lifted(gx, gy, 0.0), lifted(tx, ty, stem)
    width = 0.75 + cap * 0.14
    stalk.seg(bottom[0], bottom[1], top_point[0], top_point[1], width * 1.1, width * 0.85)
    stalk.paint(rgb("#4a3a2c"), core=0.95, grow=0.75, add=False)
    stalk.paint(rgb("#e6dcc4"), core=1.0, add=False)
    stalk.paint(rgb("#fff8ea"), core=0.7, grow=-0.6, add=False)
    # rabek blaszek: widac go tylko od strony widza, spod krawedzi kapelusza
    gill = Stroke(t, 0.5)
    rx, ry = lifted(tx, ty, stem - 1.2)
    gill.ellipse(rx + 0.3, ry + 0.3, cap * 0.95, cap * 0.95, u0=-0.6, u1=2.2, half=0.7, steps=16)
    gill.paint(rgb("#f2e2c6"), core=1.0, add=False)
    distance, top, box = dome(tx, ty, stem - 0.6, cap, cap * 0.45)
    fill(t, sdf(lambda x, y: distance(x, y) - 0.8), box, rgb("#2a0406"))
    fill(t, sdf(distance), box, lambda x, y: mix(rgb("#7a0a16"), rgb("#ff4436"), top(x, y) ** 0.6))
    rng = random.Random(int(turn * 1000))
    for k in range(5 if cap > 4 else 3):
        s = 0.25 + rng.random() * 0.55
        u = rng.random() * TAU
        ring = cap * math.sqrt(1.0 - s * s)
        ox, oy = tx + ring * math.cos(u), ty + ring * math.sin(u)
        if math.cos(u) + math.sin(u) < -0.6 and s < 0.5:
            continue                               # ta kropka jest po niewidocznej stronie
        x, y = lifted(ox, oy, stem - 0.6 + cap * 0.45 * s)
        size = cap * (0.13 + rng.random() * 0.07)
        fill(t, sdf(sd_circle(x, y, size)), (x - 3, y - 3, x + 3, y + 3), rgb("#fff6ec"))
    hx, hy = lifted(tx - cap * 0.3, ty - cap * 0.3, stem - 0.6 + cap * 0.35)
    glow(t, hx, hy, cap * 0.55, rgb("#ffd8d0"), 0.45)


def fairy_static(front):
    t = Tex(BIG_SIZE)
    for gx, gy, stem, cap, turn, _ in sorted(MUSHROOMS, key=lambda m: m[0] + m[1]):
        if near_side(gx, gy, BF, BF) == front:
            draw_mushroom(t, gx, gy, stem, cap, turn)
    return t


def tex_fairy_back(frame, count):
    return fairy_static(False)


def tex_fairy_front(frame, count):
    return fairy_static(True)


def fairy_position(index, p):
    direction = 1.0 if index == 0 else -1.0
    angle = 0.7 + index * math.pi + direction * TAU * p
    gx, gy = polar(BF, BF, 15.0 + 2.0 * math.sin(TAU * 2 * p + index), angle)
    return gx, gy, 24.0 + 5.0 * math.sin(TAU * 2 * p + index * 1.3)


def tex_fairy_glow(frame, count):
    p = frame / count

    def draw(front, behind):
        gold = rgb("#ffd86a")
        for gx, gy, stem, cap, turn, index in MUSHROOMS:
            pulse = max(0.0, math.cos(TAU * (p - index / 14.0))) ** 4
            side = front if near_side(gx, gy, BF, BF) else behind
            glow(behind, gx, gy, 9.0 + cap, gold, 0.3 * pulse + 0.05)
            x, y = lifted(gx, gy, stem + cap * 0.4)
            glow(side, x, y, cap * 2.3, gold, 0.55 * pulse)
        rng = random.Random(6768)
        for k in range(18):                      # zarodniki
            gx, gy, stem, cap, turn, index = MUSHROOMS[k % len(MUSHROOMS)]
            phase, sway = rng.random(), 1.5 + rng.random() * 2.0
            life = (p + phase) % 1.0
            x, y = lifted(gx, gy, stem + cap * 0.6 + 26.0 * life, sway * math.sin(TAU * (life + phase)))
            power = min(1.0, life * 5.0) * (1.0 - life) ** 1.1
            side = front if near_side(gx, gy, BF, BF) else behind
            glow(side, x, y, 2.2, rgb("#e8ff8a"), 0.8 * power)
        for index in range(2):                   # wrozki ze sladem
            for k in range(9, -1, -1):
                gx, gy, h = fairy_position(index, p - k * 0.012)
                x, y = lifted(gx, gy, h)
                side = front if near_side(gx, gy, BF, BF) else behind
                if k == 0:
                    glow(side, x, y, 9.0, rgb("#ffe680"), 0.95)
                    flap = 1.0 if frame % 2 else 0.6
                    for wing in (-1.0, 1.0):
                        wx, wy = x + 2.2 * wing * 0.7071 * flap, y - 2.2 * wing * 0.7071 * flap
                        glow(side, wx - 0.6, wy - 0.6, 2.2, rgb("#c8f0ff"), 0.6)
                    fill(side, sdf(sd_circle(x, y, 1.1)), (x - 3, y - 3, x + 3, y + 3), rgb("#ffffff"))
                else:
                    sparkle(side, x, y, 1.4 + 1.6 * (1.0 - k / 10.0), rgb("#fff0b0"), 0.95 * (1.0 - k / 10.0), turn=k * 0.5)

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_fairy_moss(frame, count):
    """67, pod postacia (srodek = stopy): ciemniejszy pierscien bujnej trawy, kepki, kwiatuszki."""
    t = Tex(112)
    c = 56.0
    rng = random.Random(6769)

    def band(x, y):
        radius = math.hypot(x - c, y - c)
        angle = math.atan2(y - c, x - c)
        wobble = 1.5 * math.sin(5 * angle) + 1.0 * math.sin(9 * angle + 1.0)
        edge = clamp(1.0 - abs(radius - 23.0 - wobble) / 9.0) ** 0.7
        noise = 0.75 + 0.25 * math.sin(x * 0.9) * math.sin(y * 0.8 + 1.0)
        return 0.55 * edge * noise

    fill(t, band, (2, 2, 110, 110), rgb("#1f5a1c"))
    blades = Stroke(t, 1.0)
    light = Stroke(t, 1.0)
    for _ in range(46):
        radius = 23.0 + (rng.random() - 0.5) * 16.0
        x, y = polar(c, c, radius, rng.random() * TAU)
        for k in range(3):
            tall = 2.5 + rng.random() * 2.5
            tip = lifted(x, y, tall, (k - 1) * 1.4)
            (light if k == 1 else blades).seg(x, y, tip[0], tip[1], 0.55, 0.1)
    blades.paint(rgb("#3c8a2a"), core=1.0, add=False)
    light.paint(rgb("#7ccc4a"), core=1.0, add=False)
    for _ in range(9):
        x, y = polar(c, c, 14.0 + rng.random() * 22.0, rng.random() * TAU)
        tone = rgb("#ffffff") if rng.random() < 0.6 else rgb("#ffe066")
        for k in range(5):
            px, py = polar(x, y, 1.1, k * TAU / 5)
            fill(t, sdf(sd_circle(px, py, 0.8)), (px - 2, py - 2, px + 2, py + 2), tone)
        fill(t, sdf(sd_circle(x, y, 0.6)), (x - 2, y - 2, x + 2, y + 2), rgb("#ffb030"))
    return t


# ==========================================================================


# --------------------------------------------------------------------------
# Narzedzia brył: wielosciany, walce i elipsoidy w rzucie gry
# --------------------------------------------------------------------------

LIGHT_LEN = math.sqrt(LIGHT[0] ** 2 + LIGHT[1] ** 2 + LIGHT[2] ** 2)


def poly3(t, verts, faces, tone, outline=None, edge=0.8, double=False, alpha=1.0):
    """Wypukla bryla w rzucie gry. verts: (x, y, h) - x, y po ziemi w teksturze, h wysokosc;
    faces: listy indeksow. Sciany odwrocone od widza znikaja; double=True: plaskie wielokaty
    widoczne z obu stron (tone dostaje wtedy back=True). tone(shade 0..1, indeks, back) -> barwa."""
    count = float(len(verts))
    mid = (sum(v[0] for v in verts) / count, sum(v[1] for v in verts) / count, sum(v[2] for v in verts) / count)
    shown = []
    for index, face in enumerate(faces):
        a, b, c = verts[face[0]], verts[face[1]], verts[face[2]]
        u = (b[0] - a[0], b[1] - a[1], b[2] - a[2])
        v = (c[0] - a[0], c[1] - a[1], c[2] - a[2])
        n = (u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0])
        size = math.sqrt(dot3(n, n))
        if size < 1e-9:
            continue
        n = (n[0] / size, n[1] / size, n[2] / size)
        if not double:
            fx = sum(verts[i][0] for i in face) / len(face) - mid[0]
            fy = sum(verts[i][1] for i in face) / len(face) - mid[1]
            fh = sum(verts[i][2] for i in face) / len(face) - mid[2]
            if dot3(n, (fx, fy, fh)) < 0.0:
                n = (-n[0], -n[1], -n[2])
        back = False
        if dot3(n, VIEW) <= 0.0:
            if not double:
                continue
            n, back = (-n[0], -n[1], -n[2]), True
        shade = clamp(dot3(n, LIGHT) / LIGHT_LEN)
        shown.append((index, shade, [lifted(verts[i][0], verts[i][1], verts[i][2]) for i in face], back))
    if outline is not None:
        for _, _, points, _ in shown:
            shape = sd_polygon(points)
            fill(t, sdf(lambda x, y, shape=shape: shape(x, y) - edge), bounds(points, edge + 2), outline, alpha)
    for index, shade, points, back in shown:
        fill(t, sdf(sd_polygon(points)), bounds(points, 2), tone(shade, index, back), alpha)
    return shown


def cylinder(t, gx, gy, h0, h1, radius, dark, light, cap=None, outline=None, alpha=1.0, taper=1.0):
    """Pionowy walec (albo stozek: taper < 1) na ziemi w (gx, gy) od wysokosci h0 do h1.
    Bok cieniowany w poprzek osi (jasniej z prawej-gory), cap = barwa denka u gory."""
    steps = max(3, int(abs(h1 - h0) / 1.2) + 1)
    circles = []
    for step in range(steps + 1):
        s = step / float(steps)
        x, y = lifted(gx, gy, h0 + (h1 - h0) * s)
        circles.append((x, y, max(0.05, radius * (1.0 + (taper - 1.0) * s)), s))
    distance, top, box = solid(circles)
    if outline is not None:
        fill(t, sdf(lambda x, y: distance(x, y) - 0.8), box, outline, alpha)
    bx, by = lifted(gx, gy, 0.0)

    def tone(x, y):
        if cap is not None and top(x, y) >= 0.999:
            return cap
        across = ((x - bx) * SIDE[0] + (y - by) * SIDE[1]) / max(0.5, radius)
        return mix(dark, light, clamp(0.5 + 0.55 * across))

    fill(t, sdf(distance), box, tone, alpha)
    return distance, top, box


def spheroid(gx, gy, center, radius, half, steps=14):
    """Elipsoida o pionowej osi: srodek na wysokosci center, promien poziomy radius, pol-wysokosc half.
    Zwraca (odleglosc, s widocznej powierzchni 0 dol .. 1 gora, ramka)."""
    circles = []
    for step in range(steps + 1):
        u = -1.0 + 2.0 * step / steps
        x, y = lifted(gx, gy, center + half * u)
        circles.append((x, y, radius * math.sqrt(max(0.0, 1.0 - u * u)) + 0.05, (u + 1.0) / 2.0))
    return solid(circles)


def across_axis(x, y, gx, gy):
    """Polozenie piksela w poprzek pionowej osi stojacej w (gx, gy) (w pikselach, + w prawo-gore)."""
    bx, by = lifted(gx, gy, 0.0)
    return (x - bx) * SIDE[0] + (y - by) * SIDE[1]


def depth_key(gx, gy):
    return gx + gy


# ==========================================================================
# 68 Sky Lanterns - papierowe lampiony startuja z ziemi wokol postaci i unosza sie po przekatnej,
# kolyszac sie; pod startujacym lampionem swiatlo na ziemi. Na ziemi wlasna tekstura: krag
# podgrzewaczy z migajacymi plomykami i ciepla poswiata.
# ==========================================================================

LANTERN_FRAMES = 40


def draw_lantern(t, gx, gy, h, size, power, flicker):
    radius, tall = 3.4 * size, 7.6 * size
    circles = []
    for step in range(9):
        s = step / 8.0
        x, y = lifted(gx, gy, h + tall * s)
        circles.append((x, y, radius * (0.8 + 0.2 * s), s))
    distance, top, box = solid(circles)
    glow(t, *lifted(gx, gy, h + tall * 0.4), 14.0 * size, rgb("#ff8a2a"), 0.42 * power * flicker)
    fill(t, sdf(lambda x, y: distance(x, y) - 0.7), box, rgb("#4a1406"), power)

    def tone(x, y):
        s = top(x, y)
        if s >= 0.999:
            return rgb("#a83a16")
        across = across_axis(x, y, gx, gy) / radius
        base = mix(rgb("#fff4b8"), rgb("#ff6a1a"), clamp(s * 1.25))
        return mix(base, rgb("#c02a0c"), clamp(abs(across) - 0.4) * 1.4)

    fill(t, sdf(distance), box, tone, power)
    seams = Stroke(t, 0.5)
    for side in (-0.5, 0.5):
        ax, ay = lifted(gx + SIDE[0] * side * radius * 0.82, gy + SIDE[1] * side * radius * 0.82, h + 0.5)
        bx, by = lifted(gx + SIDE[0] * side * radius, gy + SIDE[1] * side * radius, h + tall - 0.6)
        seams.seg(ax, ay, bx, by, 0.3)
    seams.paint(rgb("#b8481c"), core=0.55 * power, add=False)
    fx, fy = lifted(gx, gy, h + 1.0)
    glow(t, fx, fy, 3.5 * size, rgb("#fff6c0"), 0.8 * power * flicker)


def tex_sky_lanterns(frame, count):
    p = frame / count

    def draw(front, behind):
        rng = random.Random(6868)
        items = []
        for index in range(8):
            angle, radius, phase = rng.random() * TAU, 11.0 + rng.random() * 19.0, (index + rng.random() * 0.5) / 8.0
            size, sway = 1.05 + rng.random() * 0.3, 1.5 + rng.random() * 2.0
            life = (p + phase) % 1.0
            gx, gy = polar(BF, BF, radius + 6.0 * life, angle)
            items.append((depth_key(gx, gy), gx, gy, life, size, sway, phase))
        for _, gx, gy, life, size, sway, phase in sorted(items):
            h = 1.0 + 66.0 * life ** 1.15
            power = smooth(life / 0.08) * (1.0 - smooth((life - 0.78) / 0.22))
            flicker = 0.85 + 0.15 * math.sin(TAU * (p * 5 + phase * 3))
            glow(behind, gx, gy, 11.0, rgb("#ffb050"), 0.4 * power * (1.0 - life) ** 2.5)
            side = front if near_side(gx, gy, BF, BF) else behind
            lx, ly = gx + SIDE[0] * sway * math.sin(TAU * (life * 2 + phase)), gy + SIDE[1] * sway * math.sin(TAU * (life * 2 + phase))
            draw_lantern(side, lx, ly, h, size, power, flicker)
            for spark in range(2):
                drop = ((p * 3 + phase + spark * 0.5) % 1.0)
                x, y = lifted(lx, ly, h - 2.0 - 7.0 * drop, (spark - 0.5) * 2.0)
                glow(side, x, y, 1.8, rgb("#ffd080"), 0.7 * power * (1.0 - drop))

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_lantern_candles(frame, count):
    """68, pod postacia (srodek = stopy): krag podgrzewaczy i ciepla poswiata."""
    t = Tex(112)
    c = 56.0
    p = frame / count
    fill(t, lambda x, y: 0.2 * math.exp(-((math.hypot(x - c, y - c) - 30.0) / 9.0) ** 2), (2, 2, 110, 110), rgb("#ffb050"), add=True)
    rng = random.Random(6869)
    for index in range(10):
        gx, gy = polar(c, c, 31.0 + (rng.random() - 0.5) * 3.0, index * TAU / 10 + rng.random() * 0.3)
        phase = rng.random()
        flick = 0.75 + 0.25 * math.sin(TAU * (p * 2 + phase))
        glow(t, gx, gy, 7.0, rgb("#ff9a3a"), 0.35 * flick)
        cylinder(t, gx, gy, 0.0, 1.6, 2.0, rgb("#8a8c98"), rgb("#f0f0f6"), cap=rgb("#f6f0e0"), outline=rgb("#2a2a30"))
        flame = Stroke(t, 2.0)
        bx, by = lifted(gx, gy, 1.8)
        tx, ty = lifted(gx, gy, 4.2 + 0.8 * flick, 0.5 * math.sin(TAU * (p * 3 + phase)))
        flame.seg(bx, by, tx, ty, 1.0, 0.1)
        flame.paint(rgb("#ff9a20"), core=1.0, glow=2.0, gk=0.5 * flick)
        flame.paint(rgb("#fff4c0"), core=0.9, grow=-0.45)
    return t


# ==========================================================================
# 69 Aegis Dome - zlota kopula geodezyjna wokol postaci (polkula: przekroje poziome sa okregami
# po przekatnej). Po siatce idzie w gore fala energii, a trafienia wywoluja zmarszczki, ktore
# rozchodza sie po powierzchni kopuly. Dalsza polowa siatki jest przygaszona i znika za sylwetka.
# Na ziemi wlasna tekstura: zloty pierscien emiterow i heksagonalna posadzka.
# ==========================================================================

AEGIS_R, AEGIS_RINGS, AEGIS_SEG, AEGIS_FRAMES = 28.0, 4, 14, 36
AEGIS_HITS = ((0.08, 0.95, 0.55), (0.42, 0.25, 0.35), (0.74, 1.65, 0.75))   # (chwila, kat, szerokosc geogr.)


def aegis_point(ring, k):
    if ring >= AEGIS_RINGS:
        return (BF, BF, AEGIS_R)
    phi = (math.pi / 2) * ring / AEGIS_RINGS
    theta = (k + 0.5 * (ring % 2)) * TAU / AEGIS_SEG
    return (BF + AEGIS_R * math.cos(phi) * math.cos(theta), BF + AEGIS_R * math.cos(phi) * math.sin(theta), AEGIS_R * math.sin(phi))


def aegis_edges():
    edges = []
    for ring in range(AEGIS_RINGS):
        for k in range(AEGIS_SEG):
            edges.append((aegis_point(ring, k), aegis_point(ring, k + 1)))
            if ring + 1 >= AEGIS_RINGS:
                edges.append((aegis_point(ring, k), aegis_point(ring + 1, 0)))
            elif ring % 2 == 0:
                edges.append((aegis_point(ring, k), aegis_point(ring + 1, k)))
                edges.append((aegis_point(ring, k), aegis_point(ring + 1, k - 1)))
            else:
                edges.append((aegis_point(ring, k), aegis_point(ring + 1, k)))
                edges.append((aegis_point(ring, k), aegis_point(ring + 1, k + 1)))
    return edges


AEGIS_EDGES = aegis_edges()


def tex_aegis_dome(frame, count):
    p = frame / count
    hits = []
    for moment, theta, lat in AEGIS_HITS:
        life = (p - moment) % 1.0
        point = (BF + AEGIS_R * math.cos(lat) * math.cos(theta), BF + AEGIS_R * math.cos(lat) * math.sin(theta), AEGIS_R * math.sin(lat))
        hits.append((life, point))

    def energy(point):
        k = 0.3
        wave = (p * 2.0) % 1.0 * (AEGIS_R + 10.0) - 5.0
        k += 0.45 * math.exp(-((point[2] - wave) / 3.5) ** 2)
        for life, hit in hits:
            if life < 0.3:
                distance = math.sqrt((point[0] - hit[0]) ** 2 + (point[1] - hit[1]) ** 2 + (point[2] - hit[2]) ** 2)
                radius = 34.0 * life / 0.3
                k += 1.3 * (1.0 - life / 0.3) * math.exp(-((distance - radius) / 3.0) ** 2)
        return k

    def draw(front, behind):
        for side_near in (False, True):
            lines = Stroke(front if side_near else behind, 3.0)
            for a, b in AEGIS_EDGES:
                mx, my = (a[0] + b[0]) / 2.0, (a[1] + b[1]) / 2.0
                if near_side(mx, my, BF, BF) != side_near:
                    continue
                ka, kb = energy(a), energy(b)
                if not side_near:
                    ka, kb = ka * 0.55, kb * 0.55
                ax, ay = lifted(*a)
                bx, by = lifted(*b)
                lines.seg(ax, ay, bx, by, 0.5, 0.5, ka, kb)
            lines.paint(rgb("#ffb028"), core=0.75, glow=3.0, gk=0.4)
            lines.paint(rgb("#fff4c8"), core=0.5, grow=-0.3)
        distance, top, box = dome(BF, BF, 0.0, AEGIS_R, AEGIS_R, steps=20)
        fill(front, lambda x, y: (0.025 + 0.2 * clamp(1.0 + distance(x, y) / 5.0) ** 2) if distance(x, y) < 0.5 else 0.0, box,
             rgb("#ffc850"), add=True)
        for life, hit in hits:
            if life < 0.12:
                x, y = lifted(*hit)
                side = front if near_side(hit[0], hit[1], BF, BF) else behind
                power = 1.0 - life / 0.12
                glow(side, x, y, 9.0, rgb("#fff0b0"), 0.9 * power)
                sparkle(side, x, y, 6.0 * power + 2.0, rgb("#ffffff"), power)

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_aegis_base(frame, count):
    """69, pod postacia (srodek = stopy): zloty pierscien z emiterami i heksagonalna posadzka."""
    t = Tex(128)
    c = 64.0
    floor = Stroke(t, 1.0)
    size = 5.0
    for row in range(-7, 8):
        for col in range(-7, 8):
            hx = c + col * size * 1.5
            hy = c + row * size * 1.732 + (col % 2) * size * 0.866
            if math.hypot(hx - c, hy - c) > AEGIS_R - 4.0:
                continue
            floor.path([polar(hx, hy, size, k * TAU / 6) for k in range(6)], 0.3, closed=True)
    floor.paint(rgb("#ffc850"), core=0.22, glow=1.0, gk=0.1)
    ring = Stroke(t, 4.0)
    ring.ring(c, c, AEGIS_R, 1.2)
    ring.ring(c, c, AEGIS_R + 3.5, 0.45)
    ring.ring(c, c, AEGIS_R - 3.5, 0.45)
    ring.paint(rgb("#ff9a20"), core=0.0, glow=4.0, gk=0.3)
    ring.paint(rgb("#ffc850"), core=0.85)
    for k in range(AEGIS_SEG):
        x, y = polar(c, c, AEGIS_R, k * TAU / AEGIS_SEG)
        stud = [polar(x, y, 2.4, k * TAU / AEGIS_SEG + j * TAU / 4) for j in range(4)]
        fill(t, sdf(lambda px, py, s=sd_polygon(stud): s(px, py) - 0.7), bounds(stud, 3), rgb("#3a2408"))
        fill(t, sdf(sd_polygon(stud)), bounds(stud, 2), rgb("#fff0b0"))
        glow(t, x, y, 5.0, rgb("#ffd060"), 0.45)
    return t


# ==========================================================================
# 70 Tesla Coils - trzy cewki Tesli wokol postaci: zelazna podstawa, miedziane uzwojenie, srebrny
# torus i kula na szczycie. Miedzy szczytami, do ziemi i w postac przeskakuja wyladowania - co
# klatka nowe. Cewki stoja - dwie statyczne tekstury (za / przed postacia); luki w trzeciej.
# Na ziemi wlasna tekstura: miedziany pierscien z kablami do srodka.
# ==========================================================================

TESLA_R, TESLA_TOP, TESLA_FRAMES = 28.0, 31.0, 24
TESLA_ANGLES = tuple(0.62 + k * TAU / 3 for k in range(3))


def tesla_base(index):
    return polar(BF, BF, TESLA_R, TESLA_ANGLES[index])


def draw_tesla(t, gx, gy):
    iron = rgb("#101014")
    cylinder(t, gx, gy, 0.0, 6.0, 4.8, rgb("#2a2c34"), rgb("#7a808e"), cap=rgb("#4a505c"), outline=iron)
    cylinder(t, gx, gy, 6.0, 27.0, 2.9, rgb("#6a2c0c"), rgb("#f09848"), outline=rgb("#2a1006"))
    coil = Stroke(t, 0.5)
    h = 7.0
    while h < 26.5:
        cx, cy = lifted(gx, gy, h)
        coil.ellipse(cx, cy, 2.9, 2.9, u0=-math.pi / 4, u1=3 * math.pi / 4, half=0.28, steps=10)
        h += 1.5
    coil.paint(rgb("#4a1a06"), core=0.7, add=False)
    tx, ty = lifted(gx, gy, 28.8)
    torus = Stroke(t, 1.0)
    torus.ring(tx, ty, 5.6, 1.8)
    torus.paint(iron, core=1.0, grow=0.8, add=False)
    torus.paint(rgb("#9aa2b4"), core=1.0, add=False)
    torus.paint(rgb("#eef2fa"), core=0.8, grow=-0.9, add=False)
    bx, by = lifted(gx, gy, TESLA_TOP)
    fill(t, sdf(sd_circle(bx, by, 2.9)), (bx - 5, by - 5, bx + 5, by + 5), iron)
    fill(t, sdf(sd_circle(bx, by, 2.1)), (bx - 5, by - 5, bx + 5, by + 5), lambda x, y: mix(rgb("#8a92a4"), rgb("#ffffff"), clamp(0.5 - ((x - bx) + (y - by)) * 0.3)))


def tesla_static(front):
    t = Tex(BIG_SIZE)
    for index in sorted(range(3), key=lambda i: depth_key(*tesla_base(i))):
        gx, gy = tesla_base(index)
        if near_side(gx, gy, BF, BF) == front:
            draw_tesla(t, gx, gy)
    return t


def tex_tesla_back(frame, count):
    return tesla_static(False)


def tex_tesla_front(frame, count):
    return tesla_static(True)


def tex_tesla_arcs(frame, count):
    p = frame / count
    blue, white = rgb("#5a9aff"), rgb("#f2f8ff")

    def bolt(side, ax, ay, bx, by, rng, spread, power):
        main = lightning(rng, ax, ay, bx, by, spread, 5)
        stroke = Stroke(side, 6.0)
        stroke.path(main, 1.1, 0.7, power, power)
        for _ in range(2):
            node = main[4 + int(rng.random() * (len(main) - 8))]
            ex, ey = polar(node[0], node[1], 4.0 + rng.random() * 6.0, rng.random() * TAU)
            stroke.path(lightning(rng, node[0], node[1], ex, ey, 2.0, 3), 0.5, 0.1, 0.8 * power, 0.3 * power)
        stroke.paint(blue, core=0.9, glow=6.0, gk=0.55)
        stroke.paint(white, core=1.0, grow=-0.45)

    def draw(front, behind):
        rng = random.Random(7000 + frame // 2)
        power = 1.0 if frame % 2 == 0 else 0.55
        for index in range(3):
            gx, gy = tesla_base(index)
            x, y = lifted(gx, gy, TESLA_TOP)
            side = front if near_side(gx, gy, BF, BF) else behind
            glow(side, x, y, 8.0, blue, 0.5 + 0.3 * math.sin(TAU * (p * 3 + index / 3.0)))
        a, b = rng.sample(range(3), 2)
        (ga, gb), (gc, gd) = tesla_base(a), tesla_base(b)
        side = front if near_side((ga + gc) / 2, (gb + gd) / 2, BF, BF) else behind
        bolt(side, *lifted(ga, gb, TESLA_TOP), *lifted(gc, gd, TESLA_TOP), rng, 7.0, power)
        # druga iskra: do ziemi albo w postac
        index = int(rng.random() * 3)
        gx, gy = tesla_base(index)
        if frame // 2 % 3 == 1:
            hx, hy = lifted(BF, BF, 30.0)
            bolt(front if near_side(gx, gy, BF, BF) else behind, *lifted(gx, gy, TESLA_TOP), hx, hy, rng, 6.0, power)
            glow(front, hx, hy, 8.0, white, 0.6 * power)
        else:
            ex, ey = polar(gx, gy, 9.0 + rng.random() * 7.0, rng.random() * TAU)
            side = front if near_side(ex, ey, BF, BF) else behind
            bolt(side, *lifted(gx, gy, TESLA_TOP), ex, ey, rng, 5.0, power)
            glow(behind, ex, ey, 6.0, white, 0.7 * power)

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_tesla_plate(frame, count):
    """70, pod postacia (srodek = stopy): miedziany pierscien, kable do srodka, nity."""
    t = Tex(128)
    c = 64.0
    cable = Stroke(t, 1.0)
    cable.ring(c, c, TESLA_R, 1.3)
    cable.ring(c, c, 6.0, 1.1)
    for angle in TESLA_ANGLES:
        points = [polar(c, c, 6.0 + (TESLA_R - 6.0) * k / 10.0, angle + 0.18 * math.sin(k * 0.9)) for k in range(11)]
        cable.path(points, 0.9)
    cable.paint(rgb("#1a0c04"), core=0.9, grow=0.7, add=False)
    cable.paint(rgb("#b8642a"), core=1.0, add=False)
    cable.paint(rgb("#ffc890"), core=0.7, grow=-0.7, add=False)
    for k in range(18):
        x, y = polar(c, c, TESLA_R + 3.0, k * TAU / 18)
        fill(t, sdf(sd_circle(x, y, 0.9)), (x - 2, y - 2, x + 2, y + 2), rgb("#c8ccd8"), 0.9)
    glow(t, c, c, 8.0, rgb("#5a9aff"), 0.3)
    return t


# ==========================================================================
# 71 Snow Globe - postac stoi w szklanej kuli ze sniegiem. Kula (przekroje poziome po przekatnej)
# ma lekki odcien, swiecaca krawedz i odblaski od strony swiatla; w srodku powoli pada snieg.
# Podstawa to drewniany pierscien ze zlotym obszyciem. Pod spodem wlasna tekstura: snieg
# i trzy choinki po dalszej stronie.
# ==========================================================================

GLOBE_R, GLOBE_C, GLOBE_FRAMES = 29.0, 17.0, 32
GLOBE_FLOOR = math.sqrt(GLOBE_R ** 2 - GLOBE_C ** 2)


def draw_pine(t, gx, gy, size):
    cylinder(t, gx, gy, 0.0, 2.0 * size, 0.8 * size, rgb("#3a2010"), rgb("#7a4a24"), outline=rgb("#1a0c04"))
    for tier, (h0, radius) in enumerate(((1.5, 4.2), (4.5, 3.3), (7.2, 2.3))):
        cylinder(t, gx, gy, h0 * size, (h0 + 3.6) * size, radius * size, rgb("#1a5a34"), rgb("#4aa86a"),
                 outline=rgb("#0a2414"), taper=0.0)
        x, y = lifted(gx, gy, (h0 + 0.6) * size)
        snow = Stroke(t, 0.5)
        snow.ellipse(x, y, radius * size * 0.8, radius * size * 0.8, u0=math.pi * 0.75, u1=math.pi * 1.75, half=0.5, steps=10)
        snow.paint(rgb("#f4f8ff"), core=0.9, add=False)


def tex_globe_back(frame, count):
    """71, pod postacia: sniezne dno kuli, choinki po dalszej stronie i tylna polowa podstawy."""
    t = Tex(BIG_SIZE)
    fill(t, sdf(sd_circle(BF, BF, GLOBE_FLOOR)), (BF - 30, BF - 30, BF + 30, BF + 30),
         lambda x, y: mix(rgb("#ffffff"), rgb("#b8cce8"), clamp(math.hypot(x - BF, y - BF) / GLOBE_FLOOR) ** 2))
    for angle, radius, size in ((3.55, 15.0, 1.0), (4.25, 17.0, 0.8), (2.9, 16.0, 0.75)):
        draw_pine(t, *polar(BF, BF, radius, angle), size)
    globe_base(t, False)
    return t


def globe_base(t, front):
    """Drewniany pierscien podstawy kuli: gorna obwodka dookola, scianka tylko od strony widza."""
    wood = Stroke(t, 1.0)
    previous = None
    for step in range(73):
        u = step * TAU / 72
        dx, dy = math.cos(u), math.sin(u)
        point = lifted(BF + (GLOBE_FLOOR + 1.8) * dx, BF + (GLOBE_FLOOR + 1.8) * dy, 3.0)
        visible = (dx + dy >= 0.0) == front
        if previous and visible and previous[1]:
            wood.seg(previous[0][0], previous[0][1], point[0], point[1], 1.9)
        previous = (point, visible)
    if front:
        for step in range(37):
            u = -math.pi / 4 + step * math.pi / 36
            x0, y0 = lifted(BF + (GLOBE_FLOOR + 3.6) * math.cos(u), BF + (GLOBE_FLOOR + 3.6) * math.sin(u), 0.0)
            x1, y1 = lifted(BF + (GLOBE_FLOOR + 3.6) * math.cos(u), BF + (GLOBE_FLOOR + 3.6) * math.sin(u), 2.6)
            wood.seg(x0, y0, x1, y1, 1.0)
    wood.paint(rgb("#1a0c04"), core=1.0, grow=0.8, add=False)
    wood.paint(rgb("#6a3a18"), core=1.0, add=False)
    wood.paint(rgb("#9a6232"), core=0.8, grow=-0.9, add=False)
    trim = Stroke(t, 1.0)
    previous = None
    for step in range(73):
        u = step * TAU / 72
        dx, dy = math.cos(u), math.sin(u)
        point = lifted(BF + (GLOBE_FLOOR + 3.3) * dx, BF + (GLOBE_FLOOR + 3.3) * dy, 3.0)
        visible = (dx + dy >= 0.0) == front
        if previous and visible and previous[1]:
            trim.seg(previous[0][0], previous[0][1], point[0], point[1], 0.45)
        previous = (point, visible)
    trim.paint(rgb("#ffd060"), core=1.0, glow=1.5, gk=0.3)


def tex_globe_glass(frame, count):
    p = frame / count

    def draw(front, behind):
        rng = random.Random(7171)
        for _ in range(46):
            angle, radius = rng.random() * TAU, math.sqrt(rng.random()) * 22.0
            start, phase, size = rng.random(), rng.random(), 0.6 + rng.random() * 0.6
            h = 3.0 + ((start - p) % 1.0) * 40.0
            limit = math.sqrt(max(0.0, GLOBE_R ** 2 - (h - GLOBE_C) ** 2)) - 2.0
            if radius > limit:
                continue
            gx, gy = polar(BF, BF, radius, angle + 0.6 * math.sin(TAU * (p + phase)))
            x, y = lifted(gx, gy, h, 1.2 * math.sin(TAU * (2 * p + phase)))
            power = smooth((h - 3.0) / 4.0) * smooth((43.0 - h) / 4.0)
            side = front if near_side(gx, gy, BF, BF) else behind
            fill(side, sdf(sd_circle(x, y, size)), (x - 2, y - 2, x + 2, y + 2), rgb("#ffffff"), 0.95 * power)
            glow(side, x, y, 2.2, rgb("#dcecff"), 0.4 * power)
        globe_base(front, True)
        circles = []
        for step in range(25):
            h = 3.0 + step * (GLOBE_C + GLOBE_R - 3.0) / 24.0
            x, y = lifted(BF, BF, h)
            circles.append((x, y, math.sqrt(max(0.0, GLOBE_R ** 2 - (h - GLOBE_C) ** 2)) + 0.05, step / 24.0))
        distance, top, box = solid(circles)
        fill(front, lambda x, y: (0.05 + 0.4 * clamp(1.0 + distance(x, y) / 4.0) ** 2) if distance(x, y) < 0.4 else 0.0,
             box, rgb("#d8ecff"), add=True)
        # odblask: luk na powierzchni kuli od strony swiatla
        arc = []
        for step in range(13):
            a = -0.9 + 1.8 * step / 12.0
            d = (-0.3 + 0.5 * a, -0.3 - 0.5 * a, 0.86)
            size = math.sqrt(dot3(d, d))
            arc.append(lifted(BF + GLOBE_R * 0.96 * d[0] / size, BF + GLOBE_R * 0.96 * d[1] / size, GLOBE_C + GLOBE_R * 0.96 * d[2] / size))
        shine = Stroke(front, 2.0)
        shine.path(arc, 0.3, 1.6, 0.2, 0.9)
        shine.paint(rgb("#ffffff"), core=0.75, glow=2.0, gk=0.25)
        dot = lifted(BF + 5.0, BF - 9.0, GLOBE_C + 24.0)
        glow(front, dot[0], dot[1], 3.0, rgb("#ffffff"), 0.8)
        sparkle(front, dot[0], dot[1], 3.0 + 1.5 * math.sin(TAU * p), rgb("#ffffff"), 0.7)

    return layered(BIG_SIZE, (BC, BC), draw)


# ==========================================================================
# 72 Blade Ward - osiem mieczy wisi ostrzem w dol wokol postaci; po kregu biegnie fala - miecz
# opada, jego runy i znak na ziemi rozblyskuja, potem znow sie unosi. Dalsze miecze za postacia.
# Na ziemi wlasna tekstura: podwojny krag z osmioma znakami pod mieczami.
# ==========================================================================

WARD_COUNT, WARD_R, WARD_FRAMES, WARD_LENGTH = 8, 24.0, 32, 25.0


def ward_ground(index):
    return polar(BF, BF, WARD_R, index * TAU / WARD_COUNT + 0.2)


def tex_blade_ward(frame, count):
    p = frame / count
    blue, white = rgb("#5ab4ff"), rgb("#e8f6ff")

    def draw(front, behind):
        order = sorted(range(WARD_COUNT), key=lambda i: depth_key(*ward_ground(i)))
        for index in order:
            gx, gy = ward_ground(index)
            wave = 0.5 + 0.5 * math.cos(TAU * (p - index / WARD_COUNT))
            h = 6.0 + 9.0 * (1.0 - wave)
            power = wave ** 2
            mark = Stroke(behind, 3.0)
            mark.ring(gx, gy, 4.0, 0.5)
            mark.paint(blue, core=0.3 + 0.7 * power, glow=3.0, gk=0.5 * power)
            glow(behind, gx, gy, 9.0, blue, 0.4 * power)
            side = front if near_side(gx, gy, BF, BF) else behind
            tip = lifted(gx, gy, h)
            heading = TAU / 8
            cx, cy = tip[0] - 0.62 * WARD_LENGTH * math.cos(heading), tip[1] - 0.62 * WARD_LENGTH * math.sin(heading)
            hilt = (cx - 0.38 * WARD_LENGTH * math.cos(heading), cy - 0.38 * WARD_LENGTH * math.sin(heading))
            aura = Stroke(side, 6.0)
            aura.seg(hilt[0], hilt[1], tip[0], tip[1], 2.2)
            aura.paint(blue, core=0.0, glow=6.0, gk=0.25 + 0.35 * power)
            draw_sword(side, cx, cy, heading, WARD_LENGTH, 4.4)
            runes = Stroke(side, 1.5)
            for k in range(3):
                along = -0.1 * WARD_LENGTH + k * 0.17 * WARD_LENGTH
                rx, ry = cx + along * math.cos(heading), cy + along * math.sin(heading)
                runes.seg(rx - 0.9, ry + 0.9, rx + 0.9, ry - 0.9, 0.35)
            runes.paint(blue, core=0.5 + 0.5 * power, glow=1.5, gk=0.5 * power)
            runes.paint(white, core=0.6 * power, grow=-0.1)
            if power > 0.6:
                sparkle(side, tip[0], tip[1], 2.0 + 3.0 * power, white, power)

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_ward_circle(frame, count):
    """72, pod postacia (srodek = stopy): podwojny krag i osiem znakow pod mieczami."""
    t = Tex(112)
    c = 56.0
    lines = Stroke(t, 3.0)
    lines.ring(c, c, WARD_R + 5.0, 0.5)
    lines.ring(c, c, WARD_R - 5.0, 0.5)
    rng = random.Random(7272)
    for index in range(WARD_COUNT):
        angle = index * TAU / WARD_COUNT + 0.2
        x, y = polar(c, c, WARD_R, angle)
        for k in range(3):
            a = rng.random() * TAU
            lines.seg(*polar(x, y, 2.6, a), *polar(x, y, 2.6, a + 2.2 + rng.random()), 0.4)
        lines.ring(x, y, 4.0, 0.45)
        between = angle + TAU / WARD_COUNT / 2
        lines.ring(*polar(c, c, WARD_R, between), 0.8, 0.5)
    lines.paint(rgb("#3a7ad8"), core=0.6, glow=3.0, gk=0.25)
    lines.paint(rgb("#bfe2ff"), core=0.45, grow=-0.2)
    return t


# ==========================================================================
# 73 Tsunami - wokol postaci rosnie pierscien wody, grzbiet zawija sie na zewnatrz w piane,
# a potem fala rozbija sie na zewnatrz w bryzgach; potem spokoj i od nowa. Sciana to pasma od
# ziemi do grzbietu (od strony widza - zewnetrzna strona, z tylu - wewnetrzna). Na ziemi wlasna
# tekstura: woda wokol stop i mokry krag.
# ==========================================================================

TSUNAMI_FRAMES, TSUNAMI_R, TSUNAMI_H = 40, 24.0, 25.0


def tsunami_state(p):
    if p < 0.45:
        return TSUNAMI_H * smooth(p / 0.45), TSUNAMI_R, smooth(p / 0.45), 0.0
    if p < 0.65:
        q = (p - 0.45) / 0.2
        return TSUNAMI_H * (1.0 - smooth(q)), TSUNAMI_R + 8.0 * q, 1.0, q
    return 0.0, TSUNAMI_R, 0.0, 1.0


def tex_tsunami(frame, count):
    p = frame / count
    height, radius, curl, crash = tsunami_state(p)
    deep, mid, light, foam = rgb("#13407a"), rgb("#2584d0"), rgb("#7ad8ff"), rgb("#f4fcff")

    def draw(front, behind):
        if height > 1.0:
            for side_near in (False, True):
                layer = front if side_near else behind
                low, middle, high = Stroke(layer, 1.0), Stroke(layer, 1.0), Stroke(layer, 1.0)
                crest = Stroke(layer, 3.0)
                previous_top = None
                for step in range(97):
                    u = step * TAU / 96
                    dx, dy = math.cos(u), math.sin(u)
                    near = dx + dy >= 0.0
                    wave = height * (1.0 + 0.12 * math.sin(5 * u + TAU * p) + 0.08 * math.sin(9 * u - 2 * TAU * p))
                    points = []
                    for k in range(7):
                        s = k / 6.0
                        r = radius + 5.0 * curl * s ** 3
                        points.append(lifted(BF + r * dx, BF + r * dy, wave * s - 2.0 * curl * max(0.0, s - 0.85) * 6.0))
                    top_point = points[-1]
                    if near == side_near:
                        for k in range(6):
                            target = low if k < 2 else middle if k < 4 else high
                            target.seg(points[k][0], points[k][1], points[k + 1][0], points[k + 1][1], 1.7, 1.7)
                        if previous_top and previous_top[1]:
                            crest.seg(previous_top[0][0], previous_top[0][1], top_point[0], top_point[1], 1.3, 1.3)
                    previous_top = (top_point, near == side_near)
                alpha = 0.72 if side_near else 0.6
                low.paint(deep, core=alpha, add=False)
                middle.paint(mid, core=alpha, add=False)
                high.paint(light, core=alpha + 0.1, add=False)
                crest.paint(foam, core=0.95, glow=3.0, gk=0.4)
        rng = random.Random(7373)
        if 0.45 <= p < 0.8:                       # bryzgi
            life = (p - 0.45) / 0.35
            for _ in range(40):
                u = rng.random() * TAU
                reach, rise = 6.0 + rng.random() * 12.0, 8.0 + rng.random() * 14.0
                gx, gy = polar(BF, BF, TSUNAMI_R + reach * life, u)
                x, y = lifted(gx, gy, TSUNAMI_H * 0.6 * (1.0 - life) + rise * 4.0 * life * (1.0 - life))
                side = front if near_side(gx, gy, BF, BF) else behind
                glow(side, x, y, 2.2, foam, 0.9 * (1.0 - life))
        if p >= 0.5:                              # piana rozchodzaca sie po ziemi
            life = (p - 0.5) / 0.5
            ring = Stroke(behind, 3.0)
            ring.ring(BF, BF, TSUNAMI_R + 6.0 + 12.0 * life, 1.4 - 0.9 * life)
            ring.paint(foam, core=0.85 * (1.0 - life), glow=3.0, gk=0.4 * (1.0 - life))
        if p < 0.45:                              # woda sciaga do kregu przed fala
            ring = Stroke(behind, 3.0)
            ring.ring(BF, BF, TSUNAMI_R + 8.0 * (1.0 - p / 0.45), 1.0)
            ring.paint(light, core=0.5 * (1.0 - p / 0.45), glow=3.0, gk=0.3)

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_tsunami_pool(frame, count):
    """73, pod postacia (srodek = stopy): plytka woda wokol stop, mokry krag, piana na brzegu."""
    t = Tex(112)
    c = 56.0
    fill(t, lambda x, y: 0.32 * clamp((38.0 - math.hypot(x - c, y - c)) / 6.0), (2, 2, 110, 110), rgb("#0e2440"))
    fill(t, sdf(sd_circle(c, c, TSUNAMI_R + 1.0)), (2, 2, 110, 110),
         lambda x, y: mix(rgb("#1a6ab8"), rgb("#0c3a70"), clamp(math.hypot(x - c, y - c) / TSUNAMI_R)), 0.55)
    rng = random.Random(7374)
    shine = Stroke(t, 2.0)
    for _ in range(9):
        a, radius = rng.random() * TAU, 6.0 + rng.random() * 14.0
        shine.path([polar(c, c, radius, a + k * 0.08) for k in range(5)], 0.45)
    shine.paint(rgb("#9ae6ff"), core=0.6, glow=2.0, gk=0.25)
    edge = Stroke(t, 2.0)
    edge.path([polar(c, c, TSUNAMI_R + 1.0 + 0.8 * math.sin(7 * k * TAU / 90), k * TAU / 90) for k in range(90)], 0.7, closed=True)
    edge.paint(rgb("#e6f8ff"), core=0.75, glow=2.0, gk=0.3)
    return t


# ==========================================================================
# 74 Floating Islands - cztery wysepki ziemi krazace wokol postaci na roznych wysokosciach:
# trawa na wierzchu, pasek gleby, pod spodem skalny stozek (prawdziwe sciany, cieniowane);
# na jednej drzewko, na drugiej krysztal, z trzeciej leje sie wodospad, na czwartej ruina.
# Pod kazda cien na ziemi. Na ziemi wlasna tekstura: doly, z ktorych je wyrwano.
# ==========================================================================

ISLAND_FRAMES = 64
ISLANDS = ((0.3, 26.0, 30.0, 8.6, "tree"), (1.9, 25.0, 40.0, 7.2, "crystal"),
           (3.4, 27.0, 25.0, 7.8, "falls"), (4.9, 24.0, 35.0, 6.8, "ruin"))


def island_rock(seed, size):
    rng = random.Random(seed)
    corners = [(size * (0.85 + 0.25 * rng.random()), k * TAU / 7 + rng.random() * 0.3) for k in range(7)]
    tip = (rng.random() - 0.5) * 2.0, (rng.random() - 0.5) * 2.0, size * (1.5 + 0.4 * rng.random())
    return corners, tip


def draw_island(t, gx, gy, h, size, kind, seed, p):
    corners, tip = island_rock(seed, size)
    verts = [(gx + r * math.cos(a), gy + r * math.sin(a), h - 1.6) for r, a in corners]
    verts.append((gx + tip[0], gy + tip[1], h - 1.6 - tip[2]))
    faces = [[k, (k + 1) % 7, 7] for k in range(7)]
    poly3(t, verts, faces, lambda shade, i, back: mix(rgb("#3a2a20"), rgb("#9a7a5a"), 0.15 + 0.85 * shade), outline=rgb("#140c08"))
    cylinder(t, gx, gy, h - 1.8, h - 0.2, size, rgb("#4a2c16"), rgb("#8a5a2e"), outline=rgb("#140c08"))
    tx, ty = lifted(gx, gy, h)
    fill(t, sdf(sd_circle(tx, ty, size + 0.3)), (tx - size - 3, ty - size - 3, tx + size + 3, ty + size + 3), rgb("#163a10"))
    fill(t, sdf(sd_circle(tx, ty, size - 0.4)), (tx - size - 3, ty - size - 3, tx + size + 3, ty + size + 3),
         lambda x, y: mix(rgb("#3a8a2a"), rgb("#8ad84a"), clamp(0.5 - ((x - tx) + (y - ty)) / (size * 2.2))))
    if kind == "tree":
        cylinder(t, gx, gy, h, h + 6.5, 1.0, rgb("#3a2010"), rgb("#7a4a24"), outline=rgb("#140804"))
        distance, top, box = spheroid(gx, gy, h + 9.5, 4.6, 3.8)
        fill(t, sdf(lambda x, y: distance(x, y) - 0.8), box, rgb("#0e2a0c"))
        fill(t, sdf(distance), box, lambda x, y: mix(rgb("#2a7a24"), rgb("#9ae05a"), top(x, y)))
    elif kind == "crystal":
        verts = [(gx + 2.2 * math.cos(k * TAU / 5), gy + 2.2 * math.sin(k * TAU / 5), h) for k in range(5)] + [(gx + 0.6, gy - 0.6, h + 10.0)]
        poly3(t, verts, [[k, (k + 1) % 5, 5] for k in range(5)],
              lambda shade, i, back: mix(rgb("#2a8ac8"), rgb("#c8f6ff"), shade), outline=rgb("#0a2a44"), edge=0.6)
        glow(t, *lifted(gx, gy, h + 4.0), 6.0, rgb("#7ae0ff"), 0.4 + 0.2 * math.sin(TAU * 3 * p))
    elif kind == "ruin":
        for dx, dy, tall in ((-2.6, 1.3, 6.5), (2.4, -2.0, 4.2)):
            cylinder(t, gx + dx, gy + dy, h, h + tall, 1.2, rgb("#6a6a70"), rgb("#d0d0d8"), cap=rgb("#a8a8b0"), outline=rgb("#202024"))
    elif kind == "falls":
        ex, ey = gx + size * 0.7071, gy + size * 0.7071
        water = Stroke(t, 2.0)
        top_point = lifted(ex, ey, h - 0.4)
        bottom = lifted(ex, ey, h - 16.0)
        water.seg(top_point[0], top_point[1], bottom[0], bottom[1], 1.1, 0.5, 1.0, 0.0)
        water.paint(rgb("#7ac8ff"), core=0.9, glow=2.0, gk=0.3)
        water.paint(rgb("#f0fbff"), core=0.7, grow=-0.5)
        for k in range(3):
            life = (p * 4 + k / 3.0) % 1.0
            x, y = lifted(ex, ey, h - 1.0 - 15.0 * life)
            glow(t, x, y, 1.6, rgb("#ffffff"), 0.9 * (1.0 - life))


def tex_floating_islands(frame, count):
    p = frame / count

    def draw(front, behind):
        items = []
        for index, (a0, radius, height, size, kind) in enumerate(ISLANDS):
            angle = a0 + TAU * p
            gx, gy = polar(BF, BF, radius, angle)
            h = height + 2.0 * math.sin(TAU * 3 * p + index * 1.7)
            items.append((depth_key(gx, gy), gx, gy, h, size, kind, 7400 + index))
        for _, gx, gy, h, size, kind, seed in sorted(items):
            puff(behind, gx, gy, size + 4.0, rgb("#0a0806"), 0.35 * clamp(1.2 - h / 45.0))
            draw_island(front if near_side(gx, gy, BF, BF) else behind, gx, gy, h, size, kind, seed, p)

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_island_craters(frame, count):
    """74, pod postacia (srodek = stopy): doly po wyrwanych wysepkach, grudy ziemi, kepki trawy."""
    t = Tex(112)
    c = 56.0
    rng = random.Random(7475)
    for index in range(4):
        x, y = polar(c, c, 24.0 + (rng.random() - 0.5) * 6.0, 0.8 + index * TAU / 4 + rng.random() * 0.4)
        size = 4.5 + rng.random() * 1.5
        puff(t, x, y, size + 4.0, rgb("#2a1a0e"), 0.5)
        fill(t, sdf(sd_circle(x, y, size)), (x - 9, y - 9, x + 9, y + 9), rgb("#120a04"), 0.85)
        rim = Stroke(t, 1.0)
        rim.path([polar(x, y, size + 0.6 + rng.random() * 1.2, k * TAU / 14) for k in range(14)], 0.8, closed=True)
        rim.paint(rgb("#6a4a2a"), core=0.9, add=False)
    blades = Stroke(t, 0.5)
    for _ in range(26):
        x, y = polar(c, c, 12.0 + rng.random() * 30.0, rng.random() * TAU)
        if rng.random() < 0.5:
            fill(t, sdf(sd_circle(x, y, 0.9 + rng.random() * 0.8)), (x - 3, y - 3, x + 3, y + 3), rgb("#5a4a3a"), 0.9)
        else:
            for k in range(3):
                tip = lifted(x, y, 2.5 + rng.random() * 2.0, (k - 1) * 1.2)
                blades.seg(x, y, tip[0], tip[1], 0.45, 0.1)
    blades.paint(rgb("#4a9a34"), core=1.0, add=False)
    return t


# ==========================================================================
# 75 Spectral Stairway - kreecone schody ze swiatla wokol postaci, od ziemi ponad glowe. Stopnie
# to prawdziwe bryly (plyty w ksztalcie wycinka pierscienia). Dwie fale swiatla wspinaja sie
# po schodach - stopnie materializuja sie przed nimi i rozwiewaja za nimi. Na ziemi wlasna
# tekstura: spiralny rzut schodow.
# ==========================================================================

STAIR_STEPS, STAIR_FRAMES, STAIR_IN, STAIR_OUT, STAIR_RISE = 22, 40, 12.0, 23.0, 2.6
STAIR_TURN = 1.25 * TAU / STAIR_STEPS
STAIR_START = 0.9


def stair_step(index):
    a0 = STAIR_START + index * STAIR_TURN
    a1 = a0 + STAIR_TURN * 0.9
    h = 2.0 + index * STAIR_RISE
    return a0, a1, h


def tex_stairway(frame, count):
    p = frame / count

    def brightness(index):
        best = 0.0
        for wave in (p * 30.0, p * 30.0 - 15.0):
            gap = (index - wave + 15.0) % 30.0 - 15.0
            best = max(best, clamp(1.0 - abs(gap) / 6.0))
        return best

    def draw(front, behind):
        items = []
        for index in range(STAIR_STEPS):
            power = brightness(index)
            if power < 0.04:
                continue
            a0, a1, h = stair_step(index)
            mid = (a0 + a1) / 2.0
            gx, gy = polar(BF, BF, (STAIR_IN + STAIR_OUT) / 2.0, mid)
            items.append((h, index, a0, a1, power, gx, gy))
        for h, index, a0, a1, power, gx, gy in sorted(items):
            side = front if near_side(gx, gy, BF, BF) else behind
            verts = []
            for radius in (STAIR_IN, STAIR_OUT):
                for angle in (a0, a1):
                    for level in (h, h - 1.6):
                        verts.append((BF + radius * math.cos(angle), BF + radius * math.sin(angle), level))
            faces = [[0, 2, 6, 4], [1, 5, 7, 3], [0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6]]
            poly3(side, verts, faces, lambda shade, i, back: mix(rgb("#8a7a50"), rgb("#fff6dc"), 0.3 + 0.7 * shade),
                  alpha=0.82 * power)
            edge = Stroke(side, 3.0)
            corners = [lifted(*verts[i]) for i in (0, 2, 6, 4)]
            edge.path(corners, 0.4, closed=True)
            edge.paint(rgb("#ffd870"), core=0.9 * power, glow=3.0, gk=0.45 * power)
            if power > 0.85:
                x, y = lifted(gx, gy, h + 1.0)
                sparkle(side, x, y, 2.5, rgb("#ffffff"), (power - 0.85) / 0.15)
        rng = random.Random(7575)
        for _ in range(10):
            index, phase, offset = int(rng.random() * STAIR_STEPS), rng.random(), rng.random()
            a0, a1, h = stair_step(index)
            life = (p * 2 + phase) % 1.0
            gx, gy = polar(BF, BF, STAIR_IN + (STAIR_OUT - STAIR_IN) * offset, a0 + (a1 - a0) * offset)
            x, y = lifted(gx, gy, h + 2.0 + 12.0 * life)
            side = front if near_side(gx, gy, BF, BF) else behind
            glow(side, x, y, 2.2, rgb("#fff0c0"), 0.8 * brightness(index) * math.sin(math.pi * life))

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_stair_sigil(frame, count):
    """75, pod postacia (srodek = stopy): rzut schodow - spirala, krag i kreski stopni."""
    t = Tex(112)
    c = 56.0
    lines = Stroke(t, 3.0)
    lines.path([polar(c, c, 6.0 + 26.0 * k / 120.0, STAIR_START + 1.25 * TAU * k / 120.0) for k in range(121)], 0.5)
    lines.ring(c, c, STAIR_OUT + 4.0, 0.45)
    for index in range(STAIR_STEPS):
        angle = STAIR_START + index * STAIR_TURN
        lines.seg(*polar(c, c, STAIR_OUT + 2.0, angle), *polar(c, c, STAIR_OUT + 6.0, angle), 0.4)
    lines.paint(rgb("#d8b860"), core=0.45, glow=3.0, gk=0.2)
    glow(t, c, c, 30.0, rgb("#fff0c0"), 0.12)
    return t


# ==========================================================================
# 76 Jade Serpent - nefrytowy smok owija sie spirala wokol postaci od ogona na ziemi po glowe
# nad nia (cialo to rura po helisie; przez cialo przebiega fala). Na grzbiecie zlote kolce,
# leb ze zlotymi rogami, swiecacymi oczami i wasami, przed pyskiem krazy perla. Cialo idzie
# kawalkami: nizej rysowane wczesniej, wyzej pozniej; dalsza strona znika za postacia.
# Na ziemi wlasna tekstura: krag zawijanych chmur (lezy plasko, wolno sie obraca).
# ==========================================================================

SERPENT_FRAMES, SERPENT_SAMPLES = 24, 132
SERPENT_END = math.pi * 0.62


def serpent_path(p):
    start = SERPENT_END - 1.6 * TAU
    points = []
    for index in range(SERPENT_SAMPLES + 1):
        s = index / SERPENT_SAMPLES
        angle = start + 1.6 * TAU * s
        radius = 22.0 - 4.0 * s + 1.2 * math.sin(TAU * 2 * p - s * 14.0)
        h = 1.5 + 44.0 * s ** 1.05
        gx, gy = polar(BF, BF, radius, angle)
        half = 1.0 + 2.3 * smooth(s / 0.35) - 0.5 * smooth((s - 0.86) / 0.14)
        points.append((lifted(gx, gy, h), gx, gy, half, s))
    return points


def tex_jade_serpent(frame, count):
    p = frame / count
    jade, dark, belly, gold = rgb("#2fa070"), rgb("#082a1a"), rgb("#9ae8c0"), rgb("#f0c040")

    def draw(front, behind):
        path = serpent_path(p)
        # cialo dzielone tylko tam, gdzie przechodzi na druga strone postaci: w jednej polowie
        # zwoj nie zachodzi na siebie, a szew wypada na krawedzi sylwetki
        runs, current = [], [path[0]]
        for point in path[1:]:
            if near_side(point[1], point[2], BF, BF) != near_side(current[-1][1], current[-1][2], BF, BF):
                runs.append(current)
                current = [current[-1]]
            current.append(point)
        runs.append(current)
        for run in runs:
            mid = run[len(run) // 2]
            layer = front if near_side(mid[1], mid[2], BF, BF) else behind
            body = Stroke(layer, 1.0)
            for a, b in zip(run, run[1:]):
                body.seg(a[0][0], a[0][1], b[0][0], b[0][1], a[3], b[3])
            body.paint(dark, core=1.0, grow=0.9, add=False)
            body.paint(jade, core=1.0, add=False)
            body.paint(belly, core=0.5, grow=-1.4, add=False)
            scales = Stroke(layer, 0.5)
            spikes = []
            for a, b in zip(run, run[1:]):
                (ax, ay), _, _, half, s = a
                (bx, by) = b[0]
                tx, ty = bx - ax, by - ay
                length = math.hypot(tx, ty) or 1.0
                ux, uy = tx / length, ty / length
                nx, ny = -uy, ux
                if nx * UP[0] + ny * UP[1] < 0.0:
                    nx, ny = -nx, -ny
                index = int(round(s * SERPENT_SAMPLES))
                if index % 3 == 0 and s < 0.95:
                    for side in (-1.0, 1.0):
                        scales.seg(ax + nx * half * 0.6 * side, ay + ny * half * 0.6 * side, ax + ux * 1.3, ay + uy * 1.3, 0.25)
                if index % 5 == 0 and 0.08 < s < 0.95:
                    base = (ax + nx * half, ay + ny * half)
                    spikes.append([(base[0] - ux * 1.3, base[1] - uy * 1.3), (base[0] + ux * 1.3, base[1] + uy * 1.3),
                                   (base[0] + nx * 2.6 - ux * 0.8, base[1] + ny * 2.6 - uy * 0.8)])
            scales.paint(rgb("#145a38"), core=0.55, add=False)
            for spike in spikes:
                fill(layer, sdf(sd_polygon(spike)), bounds(spike), gold)
        # leb
        (hx, hy) = path[-1][0]
        (px, py) = path[-5][0]
        dx, dy = hx - px, hy - py
        length = math.hypot(dx, dy) or 1.0
        dx, dy = dx / length, dy / length
        nx, ny = -dy, dx

        def at(along, across):
            along, across = along * 1.4, across * 1.4
            return hx + dx * along + nx * across, hy + dy * along + ny * across

        head = [at(9.5, 1.6), at(10.2, 0.0), at(9.5, -1.6), at(5.0, -3.2), at(0.0, -3.6), at(-2.0, -2.4),
                at(-2.0, 2.4), at(0.0, 3.6), at(5.0, 3.2)]
        shape = sd_polygon(head)
        fill(front, sdf(lambda x, y: shape(x, y) - 0.9), bounds(head, 3), dark)
        fill(front, sdf(shape), bounds(head, 2), lambda x, y: mix(jade, belly, clamp(0.5 - ((x - hx) * nx + (y - hy) * ny) / 6.0)))
        horns = Stroke(front, 1.0)
        for side in (1.0, -1.0):
            horns.path([at(-0.5, 2.4 * side), at(-4.0, 3.6 * side), at(-7.0, 3.0 * side)], 0.75, 0.2)
            sway = 1.2 * math.sin(TAU * (p * 2) + side)
            whisker = [at(8.5, 1.6 * side)] + [at(8.5 - 3.0 * k, (2.5 + 1.2 * k) * side + sway * k * 0.4) for k in range(1, 5)]
            horns.path(whisker, 0.35, 0.1)
        horns.paint(rgb("#3a2808"), core=0.9, grow=0.5, add=False)
        horns.paint(gold, core=1.0, add=False)
        for side in (1.0, -1.0):
            ex, ey = at(4.0, 1.9 * side)
            fill(front, sdf(sd_circle(ex, ey, 1.4)), (ex - 3, ey - 3, ex + 3, ey + 3), rgb("#ffe680"))
            fill(front, sdf(sd_circle(ex, ey, 0.5)), (ex - 2, ey - 2, ex + 2, ey + 2), rgb("#3a1a00"))
            glow(front, ex, ey, 3.5, rgb("#ffd040"), 0.5 + 0.3 * math.sin(TAU * p * 2))
        mane = Stroke(front, 1.0)
        for k in range(5):
            mane.seg(*at(-1.5, (k - 2) * 1.3), *at(-5.5 - (k % 2) * 1.5, (k - 2) * 2.0), 0.6, 0.1)
        mane.paint(rgb("#e8fff4"), core=0.9, add=False)
        ox, oy = at(15.0, 0.0)
        orbit = TAU * p
        ox, oy = ox + 3.0 * math.cos(orbit), oy + 3.0 * math.sin(orbit)
        glow(front, ox, oy, 7.0, rgb("#d8fff0"), 0.55)
        fill(front, sdf(sd_circle(ox, oy, 2.0)), (ox - 3, oy - 3, ox + 3, oy + 3),
             lambda x, y: mix(rgb("#ffffff"), rgb("#a8e8d0"), clamp(((x - ox) + (y - oy)) * 0.25 + 0.5)))

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_serpent_clouds(frame, count):
    """76, pod postacia (srodek = stopy): krag zawijanych chmur. Lezy plasko - obraca go warstwa."""
    t = Tex(128)
    c = 64.0
    lines = Stroke(t, 2.0)
    for index in range(7):
        angle = index * TAU / 7
        x, y = polar(c, c, 31.0, angle)
        for k, (ox, oy, radius) in enumerate(((-3.5, 0.0, 3.4), (2.8, -1.0, 4.2), (0.0, 3.2, 2.8))):
            cx, cy = x + ox * math.cos(angle) - oy * math.sin(angle), y + ox * math.sin(angle) + oy * math.cos(angle)
            lines.path([polar(cx, cy, radius * (1.0 - 0.75 * u / 12.0), angle + k + u * 0.55) for u in range(13)], 0.6, 0.3)
        lines.path([polar(c, c, 31.0 + 4.6, angle + a * 0.04 - 0.3) for a in range(15)], 0.5)
    lines.paint(rgb("#2a9a6a"), core=0.0, glow=2.0, gk=0.3)
    lines.paint(rgb("#c8f6e0"), core=0.7)
    return t


# ==========================================================================
# 77 Hallow Patch - krag dyni z wycietymi twarzami (dynia to splaszczona elipsoida z zebrami
# na widocznej stronie; twarz jest zwrocona do widza, wiec - tak jak postac - lezy po przekatnej).
# W srodku dyni migocze swieca, nad postacia kraza nietoperze z cieniami na ziemi. Dynie stoja:
# statyczne tekstury za / przed postacia; twarze, swiatlo i nietoperze w trzeciej.
# Na ziemi wlasna tekstura: ciemna ziemia, pnacza i liscie dyni.
# ==========================================================================

HALLOW_FRAMES = 24


def hallow_pumpkins():
    rng = random.Random(7777)
    return [(polar(BF, BF, 25.0 + (rng.random() - 0.5) * 3.0, 0.3 + k * TAU / 6 + (rng.random() - 0.5) * 0.3),
             6.0 + rng.random() * 1.6, rng.random() * TAU) for k in range(6)]


PUMPKINS = hallow_pumpkins()


def draw_pumpkin(t, gx, gy, radius, turn):
    half = radius * 0.72
    distance, top, box = spheroid(gx, gy, half, radius, half)
    fill(t, sdf(lambda x, y: distance(x, y) - 0.85), box, rgb("#2a0e02"))
    fill(t, sdf(distance), box, lambda x, y: mix(rgb("#b04008"), rgb("#ffa030"), clamp(0.2 + 0.8 * top(x, y) - 0.12 * across_axis(x, y, gx, gy) / radius)))
    ribs = Stroke(t, 0.5)
    for k in range(8):
        u = turn + k * TAU / 8
        previous = None
        for step in range(13):
            v = -1.0 + 2.0 * step / 12.0
            ring = math.sqrt(max(0.0, 1.0 - v * v))
            normal = (ring * math.cos(u) / radius, ring * math.sin(u) / radius, v / half)
            visible = dot3(normal, VIEW) > 0.02
            point = lifted(gx + radius * ring * math.cos(u), gy + radius * ring * math.sin(u), half + half * v)
            if previous and visible and previous[1]:
                ribs.seg(previous[0][0], previous[0][1], point[0], point[1], 0.35)
            previous = (point, visible)
    ribs.paint(rgb("#7a2a04"), core=0.75, add=False)
    cylinder(t, gx + 0.3, gy - 0.3, half * 2.0 - 0.8, half * 2.0 + 2.4, 0.9, rgb("#2a3a10"), rgb("#7a8a2a"), outline=rgb("#141a06"), taper=0.7)


def pumpkin_face(t, gx, gy, radius, light):
    half = radius * 0.72
    cx, cy = lifted(gx, gy, half)
    up, side = UP, SIDE

    def at(a, b):
        return cx + up[0] * a * radius + side[0] * b * radius, cy + up[1] * a * radius + side[1] * b * radius

    shapes = []
    for s in (-1.0, 1.0):
        shapes.append([at(0.62, 0.36 * s), at(0.2, 0.62 * s), at(0.2, 0.12 * s)])
    shapes.append([at(0.12, 0.0), at(-0.08, 0.12), at(-0.08, -0.12)])
    mouth = [at(-0.22, -0.66), at(-0.36, -0.4), at(-0.26, -0.28), at(-0.4, -0.08), at(-0.3, 0.08), at(-0.42, 0.28),
             at(-0.3, 0.42), at(-0.22, 0.66), at(-0.55, 0.42), at(-0.62, 0.0), at(-0.55, -0.42)]
    shapes.append(mouth)
    for shape in shapes:
        fill(t, sdf(lambda x, y, s=sd_polygon(shape): s(x, y) - 0.4), bounds(shape, 2), rgb("#3a1000"))
        fill(t, sdf(sd_polygon(shape)), bounds(shape, 2), mix(rgb("#ff7a10"), rgb("#fff080"), light))
    glow(t, cx, cy, radius * 1.4, rgb("#ffb030"), 0.35 * light)


def pumpkins_static(front):
    t = Tex(BIG_SIZE)
    for (gx, gy), radius, turn in sorted(PUMPKINS, key=lambda item: depth_key(*item[0])):
        if near_side(gx, gy, BF, BF) == front:
            draw_pumpkin(t, gx, gy, radius, turn)
    return t


def tex_pumpkins_back(frame, count):
    return pumpkins_static(False)


def tex_pumpkins_front(frame, count):
    return pumpkins_static(True)


def draw_bat(t, x, y, heading, flap, scale=1.0):
    ux, uy = math.cos(heading), math.sin(heading)
    vx, vy = -uy, ux

    def at(a, b):
        return x + ux * a * scale + vx * b * scale, y + uy * a * scale + vy * b * scale

    span = 5.5 * (0.45 + 0.55 * flap)
    for s in (-1.0, 1.0):
        wing = [at(1.0, 0.6 * s), at(1.6, span * 0.6 * s), at(0.6, span * s), at(-0.4, span * 0.75 * s),
                at(-0.6, span * 0.45 * s), at(-1.0, 0.6 * s)]
        fill(t, sdf(sd_polygon(wing)), bounds(wing, 2), rgb("#1a1020"))
    body = [at(2.0, 0.0), at(1.0, 0.9), at(-1.6, 0.6), at(-1.6, -0.6), at(1.0, -0.9)]
    fill(t, sdf(sd_polygon(body)), bounds(body, 2), rgb("#2a1a30"))
    for s in (-1.0, 1.0):
        ex, ey = at(1.3, 0.45 * s)
        fill(t, sdf(sd_circle(ex, ey, 0.4)), (ex - 2, ey - 2, ex + 2, ey + 2), rgb("#ff5040"))


def tex_hallow_night(frame, count):
    p = frame / count

    def draw(front, behind):
        for index, ((gx, gy), radius, turn) in enumerate(sorted(PUMPKINS, key=lambda item: depth_key(*item[0]))):
            light = 0.7 + 0.3 * math.sin(TAU * (p * 4 + index * 0.37)) * math.sin(TAU * (p * 7 + index))
            glow(behind, gx, gy, radius * 2.6, rgb("#ff8a20"), 0.3 * light)
            pumpkin_face(front if near_side(gx, gy, BF, BF) else behind, gx, gy, radius, light)
        rng = random.Random(7778)
        for index in range(5):
            radius, height, phase = 16.0 + rng.random() * 14.0, 32.0 + rng.random() * 14.0, rng.random()
            direction = 1.0 if index % 2 == 0 else -1.0
            angle = TAU * (phase + direction * p)
            gx, gy = polar(BF, BF, radius, angle)
            h = height + 3.0 * math.sin(TAU * (2 * p + phase))
            x, y = lifted(gx, gy, h)
            heading = angle + direction * TAU / 4
            puff(behind, gx, gy, 3.0, rgb("#000000"), 0.25)
            flap = 0.5 + 0.5 * math.sin(TAU * (p * 12 + phase))
            side = front if near_side(gx, gy, BF, BF) else behind
            glow(side, x, y, 8.0, rgb("#a050ff"), 0.35)
            draw_bat(side, x, y, heading, flap, 1.45)

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_hallow_vines(frame, count):
    """77, pod postacia (srodek = stopy): ciemna ziemia, pnacza laczace dynie, liscie i wasy."""
    t = Tex(128)
    c = 64.0
    fill(t, lambda x, y: 0.4 * math.exp(-((math.hypot(x - c, y - c) - 25.0) / 9.0) ** 2), (2, 2, 126, 126), rgb("#1a0e14"))
    vine = Stroke(t, 1.0)
    vine.path([polar(c, c, 25.0 + 2.2 * math.sin(k * 0.7), k * TAU / 120) for k in range(121)], 0.8)
    rng = random.Random(7779)
    for k in range(9):
        x, y = polar(c, c, 25.0, rng.random() * TAU)
        curl = [polar(x, y, 1.0 + j * 0.35, rng.random() + j * 0.7) for j in range(9)]
        vine.path(curl, 0.35)
    vine.paint(rgb("#0a1a06"), core=0.9, grow=0.6, add=False)
    vine.paint(rgb("#3a6a1c"), core=1.0, add=False)
    for k in range(10):
        angle = k * TAU / 10 + 0.5
        ax, ay = polar(c, c, 25.0, angle)
        bx, by = polar(ax, ay, 7.0, angle + (1.4 if k % 2 else -1.4))
        draw_leaf(t, ax, ay, bx, by, 5.0, rgb("#2e6a24"), rgb("#14320e"))
    return t



def ellipse_points(at, ca, cb, ra, rb, steps=14):
    """Wielokat elipsy w ukladzie at(a, b) (os a, os b)."""
    return [at(ca + ra * math.cos(k * TAU / steps), cb + rb * math.sin(k * TAU / steps)) for k in range(steps)]


# ==========================================================================
# 78 Butterfly Swarm - dziewiec motyli roznych gatunkow kraza wokol postaci na roznych
# wysokosciach, machajac skrzydlami (widok z gory: rozpietosc maleje przy machnieciu); pod
# kazdym cien. Na ziemi wlasna tekstura: pierscien laki z kwiatami.
# ==========================================================================

BUTTERFLY_FRAMES = 40
BUTTERFLY_KINDS = (("#3a8aff", "#0a2a6a", "#bfe6ff"), ("#ff8a1a", "#3a1404", "#fff0d0"), ("#ff6ad5", "#5a0a3a", "#ffe0f6"),
                   ("#ffe23a", "#5a4a04", "#ffffff"), ("#7ae86a", "#0a3a14", "#e0ffd8"))


def draw_butterfly(t, x, y, heading, flap, kind, scale=1.0, alpha=1.0):
    main, edge, spot = (rgb(c) for c in BUTTERFLY_KINDS[kind])
    ux, uy = math.cos(heading), math.sin(heading)
    vx, vy = -uy, ux

    def at(a, b):
        return x + (ux * a + vx * b) * scale, y + (uy * a + vy * b) * scale

    span = 0.25 + 0.75 * flap
    for s in (-1.0, 1.0):
        fore = ellipse_points(at, 0.7, 2.5 * span * s, 2.1, 2.2 * span)
        hind = ellipse_points(at, -1.1, 1.8 * span * s, 1.5, 1.6 * span)
        for shape in (hind, fore):
            fill(t, sdf(lambda px, py, sh=sd_polygon(shape): sh(px, py) - 0.6), bounds(shape, 2), edge, alpha)
            fill(t, sdf(sd_polygon(shape)), bounds(shape, 2), main, alpha)
        sx, sy = at(1.2, 3.4 * span * s)
        fill(t, sdf(sd_circle(sx, sy, 0.55 * scale)), (sx - 2, sy - 2, sx + 2, sy + 2), spot, alpha)
    body = Stroke(t, 0.5)
    body.seg(*at(1.8, 0.0), *at(-2.0, 0.0), 0.55 * scale, 0.35 * scale)
    for s in (-1.0, 1.0):
        body.seg(*at(1.8, 0.0), *at(3.2, 0.9 * s), 0.18)
    body.paint(rgb("#1a1208"), core=alpha, add=False)


def tex_butterflies(frame, count):
    p = frame / count

    def draw(front, behind):
        rng = random.Random(7878)
        items = []
        for index in range(9):
            a0, radius, height = rng.random() * TAU, 15.0 + rng.random() * 13.0, 8.0 + rng.random() * 30.0
            direction = 1.0 if rng.random() < 0.6 else -1.0
            phase, wobble = rng.random(), 2.0 + rng.random() * 4.0
            angle = a0 + direction * TAU * p
            r = radius + wobble * math.sin(TAU * (2 * p + phase))
            gx, gy = polar(BF, BF, r, angle)
            h = height + 5.0 * math.sin(TAU * (3 * p + phase))
            heading = angle + direction * TAU / 4 + 0.3 * math.sin(TAU * (4 * p + phase))
            flap = abs(math.sin(TAU * (p * 12 + phase)))
            items.append((depth_key(gx, gy), gx, gy, h, heading, flap, index % len(BUTTERFLY_KINDS), 0.9 + rng.random() * 0.4))
        for _, gx, gy, h, heading, flap, kind, scale in sorted(items):
            puff(behind, gx, gy, 3.0 * scale, rgb("#000000"), 0.22)
            x, y = lifted(gx, gy, h)
            draw_butterfly(front if near_side(gx, gy, BF, BF) else behind, x, y, heading, flap, kind, scale)

    return layered(BIG_SIZE, (BC, BC), draw)


def draw_flower(t, x, y, petals, radius, color, center, turn=0.0):
    for k in range(petals):
        px, py = polar(x, y, radius * 0.9, turn + k * TAU / petals)
        fill(t, sdf(sd_circle(px, py, radius * 0.62)), (px - radius - 1, py - radius - 1, px + radius + 1, py + radius + 1), color)
    fill(t, sdf(sd_circle(x, y, radius * 0.5)), (x - radius, y - radius, x + radius, y + radius), center)


def tex_meadow(frame, count):
    """78, pod postacia (srodek = stopy): pierscien laki - trawa, kwiaty w kilku kolorach."""
    t = Tex(112)
    c = 56.0
    fill(t, lambda x, y: 0.45 * clamp(1.0 - abs(math.hypot(x - c, y - c) - 25.0) / 13.0) ** 0.8, (2, 2, 110, 110), rgb("#2a6a1c"))
    rng = random.Random(7879)
    blades = Stroke(t, 0.5)
    for _ in range(60):
        x, y = polar(c, c, 25.0 + (rng.random() - 0.5) * 22.0, rng.random() * TAU)
        for k in range(2):
            tip = lifted(x, y, 2.0 + rng.random() * 2.5, (k - 0.5) * 1.6)
            blades.seg(x, y, tip[0], tip[1], 0.4, 0.1)
    blades.paint(rgb("#5ab83a"), core=1.0, add=False)
    tones = ("#ffffff", "#ffe066", "#ff7ab8", "#b08aff", "#ff6a4a")
    for _ in range(22):
        x, y = polar(c, c, 25.0 + (rng.random() - 0.5) * 20.0, rng.random() * TAU)
        draw_flower(t, x, y, 5, 1.4 + rng.random() * 0.7, rgb(tones[int(rng.random() * len(tones))]), rgb("#ffb020"), rng.random())
    return t


# ==========================================================================
# 79 Arcane Tome - otwarta ksiega unosi sie obok postaci (prawdziwe kartki w 3D - lekko
# rozchylone, okladka pod spodem), co pol petli przewraca sie strona; z ksiegi wylatuja runy
# i spirala krazac wokol postaci wznosza sie w gore. Na ziemi wlasna tekstura: krag pisma
# runicznego (lezy plasko, wolno sie obraca).
# ==========================================================================

TOME_FRAMES = 32
TOME_GROUND = polar(BF, BF, 17.0, math.pi * 0.62)
TOME_H = 20.0
TOME_SPINE = (0.7071, -0.7071)          # grzbiet po ziemi (NE-SW)
TOME_ACROSS = (0.7071, 0.7071)          # kartki rozchodza sie w poprzek grzbietu
TOME_GLYPHS = (((-0.5, -0.6), (0.5, 0.6)), ((-0.5, 0.6), (0.0, -0.6), (0.5, 0.6)), ((0.0, -0.7), (0.0, 0.7), (0.5, 0.2)),
               ((-0.5, -0.5), (0.5, -0.5), (-0.5, 0.5), (0.5, 0.5)), ((-0.4, 0.7), (0.4, -0.7), (-0.4, -0.2)))


def tome_point(along, out, lift, angle):
    """Punkt kartki: along wzdluz grzbietu, out od grzbietu po kartce nachylonej o angle."""
    gx, gy = TOME_GROUND
    x = gx + TOME_SPINE[0] * along + TOME_ACROSS[0] * out * math.cos(angle)
    y = gy + TOME_SPINE[1] * along + TOME_ACROSS[1] * out * math.cos(angle)
    return (x, y, TOME_H + lift + out * math.sin(angle))


def page(t, angle, side, tone, lines=True, lift=0.0, width=11.0):
    length = 8.5
    a = math.radians(angle)
    verts = [tome_point(-length, 0.0, lift, a), tome_point(length, 0.0, lift, a),
             tome_point(length, width * side, lift, a), tome_point(-length, width * side, lift, a)]
    poly3(t, verts, [[0, 1, 2, 3]], lambda shade, i, back: mix(mix(tone, rgb("#000000"), 0.25), tone, shade), double=True,
          outline=rgb("#3a2a18"), edge=0.5)
    if lines:
        text = Stroke(t, 0.5)
        for row in range(5):
            along = -6.0 + row * 2.4
            p0 = lifted(*tome_point(along, 1.4 * side, lift + 0.05, a))
            p1 = lifted(*tome_point(along, (width - 1.4) * side, lift + 0.05, a))
            text.seg(p0[0], p0[1], p1[0], p1[1], 0.25)
        text.paint(rgb("#5a4030"), core=0.6, add=False)


def tex_arcane_tome(frame, count):
    p = frame / count
    violet, white = rgb("#8a6aff"), rgb("#f0e8ff")

    def draw(front, behind):
        rng = random.Random(7979)
        glyphs = []
        for index in range(12):
            phase, offset = rng.random(), rng.random() * TAU
            life = (p + phase) % 1.0
            angle = offset + TAU * life * 1.2
            radius = 17.0 + 4.0 * math.sin(TAU * life)
            gx, gy = polar(BF, BF, radius, angle)
            glyphs.append((depth_key(gx, gy), gx, gy, 6.0 + 44.0 * life, life, index))
        for _, gx, gy, h, life, index in sorted(glyphs):
            side = front if near_side(gx, gy, BF, BF) else behind
            x, y = lifted(gx, gy, h)
            power = math.sin(math.pi * life) ** 0.7
            mark = Stroke(side, 3.0)
            mark.path([(x + a * 2.2, y + b * 2.2) for a, b in TOME_GLYPHS[index % len(TOME_GLYPHS)]], 0.45)
            mark.paint(violet, core=0.9 * power, glow=3.0, gk=0.5 * power)
            mark.paint(white, core=0.7 * power, grow=-0.2)
        gx, gy = TOME_GROUND
        glow(behind, gx, gy, 12.0, violet, 0.35)
        bob = 1.2 * math.sin(TAU * p)
        # okladka i blok kartek
        for side in (1.0, -1.0):
            page(front, 8.0, side, rgb("#6a1a22"), lines=False, lift=bob - 1.0, width=12.0)
        flip = ((p * 2.0) % 1.0) / 0.35
        page(front, 14.0, 1.0, rgb("#f2e4c4"), lift=bob)
        page(front, 166.0, 1.0, rgb("#f2e4c4"), lift=bob)
        if flip < 1.0:
            angle = 14.0 + 152.0 * smooth(flip)
            page(front, angle, 1.0, rgb("#fff4dc"), lines=False, lift=bob + 0.3)
        centre = lifted(gx, gy, TOME_H + bob + 4.0)
        glow(front, centre[0], centre[1], 9.0, violet, 0.45 + 0.15 * math.sin(TAU * 3 * p))

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_tome_script(frame, count):
    """79, pod postacia (srodek = stopy): krag pisma runicznego. Lezy plasko - obraca go warstwa."""
    t = Tex(112)
    c = 56.0
    lines = Stroke(t, 2.0)
    lines.ring(c, c, 32.0, 0.45)
    lines.ring(c, c, 24.0, 0.45)
    rng = random.Random(7980)
    for index in range(40):
        angle = index * TAU / 40
        x, y = polar(c, c, 28.0, angle)
        glyph = TOME_GLYPHS[int(rng.random() * len(TOME_GLYPHS))]
        cos_a, sin_a = math.cos(angle + TAU / 4), math.sin(angle + TAU / 4)
        lines.path([(x + (a * cos_a - b * sin_a) * 1.7, y + (a * sin_a + b * cos_a) * 1.7) for a, b in glyph], 0.35)
    lines.paint(rgb("#7a5aff"), core=0.6, glow=2.0, gk=0.3)
    lines.paint(rgb("#e0d8ff"), core=0.4, grow=-0.1)
    return t


# ==========================================================================
# 80 Witch's Cauldron - zeliwny kociol stoi obok postaci na trzech nozkach nad ogniskiem;
# w srodku bulgocze zielona mikstura, babelki pekaja, unosi sie toksyczny dym, a wokol
# postaci lataja zielone babelki. Na ziemi wlasna tekstura: rozlane, swiecace kaluze i kamienie.
# ==========================================================================

CAULDRON_FRAMES = 24
CAULDRON_GROUND = polar(BF, BF, 18.0, 0.2)


def tex_cauldron(frame, count):
    p = frame / count
    gx, gy = CAULDRON_GROUND
    green, pale = rgb("#5aff3a"), rgb("#e0ffc8")

    def draw(front, behind):
        rng = random.Random(8080)
        # ogien pod kotlem
        for k in range(7):
            angle = k * TAU / 7
            fx, fy = polar(gx, gy, 7.0, angle)
            tall = 5.0 + 2.5 * math.sin(TAU * (p * 3 + k * 0.37))
            flame = Stroke(front, 2.5)
            base = lifted(fx, fy, 0.0)
            tip = lifted(fx, fy, tall, 0.8 * math.sin(TAU * (p * 4 + k)))
            flame.seg(base[0], base[1], tip[0], tip[1], 1.4, 0.1)
            flame.paint(rgb("#ff4a10"), core=0.9, glow=2.5, gk=0.5)
            flame.paint(rgb("#ffd060"), core=0.9, grow=-0.6)
        glow(behind, gx, gy, 14.0, rgb("#ff8a30"), 0.3)
        for k in range(3):
            lx, ly = polar(gx, gy, 6.6, 0.5 + k * TAU / 3)
            cylinder(front, lx, ly, 0.0, 3.4, 1.2, rgb("#101014"), rgb("#4a4a56"), outline=rgb("#000000"))
        circles = []
        for step in range(13):
            h = 1.4 + 11.3 * step / 12.0
            x, y = lifted(gx, gy, h)
            circles.append((x, y, 10.5 * math.sqrt(max(0.0, 1.0 - ((h - 8.1) / 8.4) ** 2)) + 0.05, step / 12.0))
        distance, top, box = solid(circles)
        fill(front, sdf(lambda x, y: distance(x, y) - 0.9), box, rgb("#000000"))
        fill(front, sdf(distance), box, lambda x, y: mix(rgb("#14141a"), rgb("#5a5a6a"), clamp(0.45 + 0.5 * across_axis(x, y, gx, gy) / 10.5 - 0.2 * top(x, y))))
        rx, ry = lifted(gx, gy, 12.7)
        rim_radius = 10.5 * math.sqrt(max(0.0, 1.0 - ((12.7 - 8.1) / 8.4) ** 2))
        fill(front, sdf(sd_circle(rx, ry, rim_radius - 0.6)), (rx - 12, ry - 12, rx + 12, ry + 12),
             lambda x, y: mix(rgb("#2aa81a"), rgb("#9aff5a"), clamp(0.5 + 0.12 * math.sin((x - rx) * 0.9 + TAU * p) * math.cos((y - ry) * 0.8 - TAU * p))))
        rim = Stroke(front, 1.0)
        rim.ring(rx, ry, rim_radius, 0.95)
        rim.paint(rgb("#000000"), core=1.0, grow=0.7, add=False)
        rim.paint(rgb("#3a3a46"), core=1.0, add=False)
        rim.paint(rgb("#8a8a9a"), core=0.6, grow=-0.6, add=False)
        glow(front, rx, ry, 10.0, green, 0.4)
        for k in range(4):
            life = (p * 2 + k / 4.0) % 1.0
            bx, by = polar(rx, ry, 5.0 * rng.random(), rng.random() * TAU)
            bubble = Stroke(front, 1.0)
            bubble.ring(bx, by, 0.6 + 1.6 * life, 0.4)
            bubble.paint(pale, core=0.9 * (1.0 - life ** 3), glow=1.0, gk=0.2)
        for k in range(6):                       # dym
            life = (p + k / 6.0) % 1.0
            x, y = lifted(gx, gy, 13.0 + 34.0 * life, 4.0 * math.sin(TAU * (life + k * 0.3)) * life)
            puff(front, x, y, 3.0 + 6.0 * life, rgb("#3a8a2a"), 0.42 * math.sin(math.pi * life))
            glow(front, x, y, 4.0 + 4.0 * life, green, 0.18 * math.sin(math.pi * life))
        for k in range(8):                       # zielone babelki wokol postaci
            angle, radius, phase = rng.random() * TAU, 9.0 + rng.random() * 18.0, rng.random()
            life = (p + phase) % 1.0
            ox, oy = polar(BF, BF, radius, angle + life)
            x, y = lifted(ox, oy, 4.0 + 40.0 * life)
            side = front if near_side(ox, oy, BF, BF) else behind
            bubble = Stroke(side, 1.5)
            size = 1.0 + 1.4 * math.sin(math.pi * life)
            bubble.ring(x, y, size, 0.4)
            bubble.paint(green, core=0.85 * math.sin(math.pi * life), glow=1.5, gk=0.3)
            glow(side, x - size * 0.4, y - size * 0.4, 1.0, pale, 0.7 * math.sin(math.pi * life))

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_cauldron_spill(frame, count):
    """80, pod postacia (srodek = stopy): rozlane swiecace kaluze, kamienie wokol ogniska."""
    t = Tex(112)
    c = 56.0
    rng = random.Random(8081)
    for _ in range(6):
        x, y = polar(c, c, 10.0 + rng.random() * 26.0, rng.random() * TAU)
        blobs = [(polar(x, y, rng.random() * 3.5, rng.random() * TAU), 2.0 + rng.random() * 2.5) for _ in range(4)]
        shape = lambda px, py, blobs=blobs: min(math.hypot(px - bx, py - by) - r for (bx, by), r in blobs)
        fill(t, sdf(lambda px, py, s=shape: s(px, py) - 0.8), (x - 10, y - 10, x + 10, y + 10), rgb("#0a2a06"), 0.8)
        fill(t, sdf(shape), (x - 10, y - 10, x + 10, y + 10), rgb("#3ad82a"), 0.75)
        glow(t, x, y, 8.0, rgb("#5aff3a"), 0.25)
    gx, gy = c + (CAULDRON_GROUND[0] - BF), c + (CAULDRON_GROUND[1] - BF)
    for k in range(9):
        x, y = polar(gx, gy, 9.0, k * TAU / 9 + 0.2)
        fill(t, sdf(sd_circle(x, y, 1.9)), (x - 3, y - 3, x + 3, y + 3), rgb("#1a1a1e"))
        fill(t, sdf(sd_circle(x - 0.3, y - 0.3, 1.3)), (x - 3, y - 3, x + 3, y + 3), rgb("#6a6a72"))
    puff(t, gx, gy, 9.0, rgb("#140c06"), 0.6)
    return t


# ==========================================================================
# 81 Rift Gate - za postacia (po dalszej stronie) stoi pionowy portal. Jego plaszczyzna
# (pion + kierunek NE-SW) przechodzi w rzucie gry bez znieksztalcen, wiec portal jest na ekranie
# kolem, a wir w jego srodku moze krecic warstwa (obrot w jego wlasnej plaszczyznie). Z portalu
# wylatuja odlamki i iskry w strone widza - przelatuja przed postacia. Na ziemi wlasna
# tekstura: rozjarzone pekniecia biegnace od portalu.
# ==========================================================================

RIFT_GROUND = (-11.0, -11.0)              # podstawa portalu wzgledem stop (dalsza strona)
RIFT_H, RIFT_R, RIFT_FRAMES = 22.0, 19.0, 32
RIFT_CENTER = lifted(FEET[0] + RIFT_GROUND[0], FEET[1] + RIFT_GROUND[1], RIFT_H)   # wzgledem srodka efektu


def tex_rift_vortex(frame, count):
    """81: wir w portalu (srodek tekstury = srodek portalu). Kreci go warstwa w plaszczyznie portalu."""
    t = Tex(48)
    c = 24.0
    fill(t, lambda x, y: clamp(0.5 - (math.hypot(x - c, y - c) - RIFT_R + 1.0)), (2, 2, 46, 46),
         lambda x, y: mix(rgb("#05010c"), rgb("#6a1aa8"), clamp(math.hypot(x - c, y - c) / RIFT_R) ** 1.6))
    arms = Stroke(t, 2.0)
    for k in range(5):
        a0 = k * TAU / 5
        arms.path([polar(c, c, 2.0 + 16.0 * u / 14.0, a0 + u * 0.32) for u in range(15)], 0.4, 1.2, 1.0, 0.3)
    arms.paint(rgb("#ff4ad8"), core=0.7, glow=2.0, gk=0.4)
    arms.paint(rgb("#ffd8f8"), core=0.5, grow=-0.4)
    rng = random.Random(8181)
    for _ in range(10):
        x, y = polar(c, c, 3.0 + rng.random() * 14.0, rng.random() * TAU)
        fill(t, sdf(sd_circle(x, y, 0.5)), (x - 2, y - 2, x + 2, y + 2), rgb("#ffffff"), 0.8)
    glow(t, c, c, 7.0, rgb("#ffffff"), 0.35)
    return t


def tex_rift_rim(frame, count):
    """81: pierscien portalu z trzaskajacymi wyladowaniami (srodek tekstury = srodek portalu)."""
    t = Tex(80)
    c = 40.0
    p = frame / count
    rim = Stroke(t, 6.0)
    rim.ring(c, c, RIFT_R + 0.5, 1.6)
    rim.paint(rgb("#c02aff"), core=0.0, glow=6.0, gk=0.6)
    rim.paint(rgb("#ff5ae0"), core=1.0)
    rim.paint(rgb("#fff0ff"), core=0.8, grow=-0.9)
    rng = random.Random(8182 + frame)
    for _ in range(3):
        angle = rng.random() * TAU
        ax, ay = polar(c, c, RIFT_R + 0.5, angle)
        bx, by = polar(c, c, RIFT_R + 5.0 + rng.random() * 5.0, angle + (rng.random() - 0.5) * 0.6)
        arc = Stroke(t, 3.0)
        arc.path(lightning(rng, ax, ay, bx, by, 2.0, 3), 0.5, 0.1)
        arc.paint(rgb("#ff8aff"), core=0.9, glow=3.0, gk=0.4)
    for k in range(8):
        angle = k * TAU / 8 + TAU * p / 8
        x, y = polar(c, c, RIFT_R + 0.5, angle)
        glow(t, x, y, 3.0, rgb("#ffffff"), 0.5 + 0.5 * math.sin(TAU * (p * 2 + k / 8.0)))
    return t


def tex_rift_shards(frame, count):
    p = frame / count
    fx, fy = BF + RIFT_GROUND[0], BF + RIFT_GROUND[1]

    def draw(front, behind):
        rng = random.Random(8183)
        for index in range(16):
            phase, angle, spread = rng.random(), rng.random() * TAU, 0.3 + rng.random() * 0.7
            life = (p * (1 + index % 2) + phase) % 1.0
            # start w srodku portalu, lot w strone widza (+x, +y po ziemi), z rozrzutem w plaszczyznie portalu
            dist = 34.0 * life
            gx = fx + 0.7071 * dist + SIDE[0] * math.cos(angle) * spread * RIFT_R * (0.3 + life)
            gy = fy + 0.7071 * dist + SIDE[1] * math.cos(angle) * spread * RIFT_R * (0.3 + life)
            h = RIFT_H + math.sin(angle) * spread * RIFT_R * (0.3 + life) - 10.0 * life * life
            if h < 0.0:
                continue
            x, y = lifted(gx, gy, h)
            side = front if near_side(gx, gy, BF, BF) else behind
            power = smooth(life / 0.1) * (1.0 - smooth((life - 0.75) / 0.25))
            tail = lifted(gx - 3.0, gy - 3.0, h + 1.0)
            streak = Stroke(side, 3.0)
            streak.seg(x, y, tail[0], tail[1], 1.0, 0.1, power, 0.0)
            streak.paint(rgb("#ff4ad8"), core=0.9, glow=3.0, gk=0.5)
            if index % 3 == 0:
                spin = TAU * (life * 2 + phase)
                shard = [polar(x, y, (2.6, 1.0, 2.0, 0.9)[k], spin + k * TAU / 4) for k in range(4)]
                fill(side, sdf(sd_polygon(shard)), bounds(shard, 2), rgb("#2a0a3a"), power)
                fill(side, sdf(lambda px, py, s=sd_polygon(shard): s(px, py) + 0.6), bounds(shard, 2), rgb("#d878ff"), 0.7 * power)
            else:
                glow(side, x, y, 2.4, rgb("#ffffff"), 0.9 * power)

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_rift_cracks(frame, count):
    """81, pod postacia (srodek = stopy): rozjarzone pekniecia od podstawy portalu."""
    t = Tex(112)
    c = 56.0
    bx, by = c + RIFT_GROUND[0], c + RIFT_GROUND[1]
    rng = random.Random(8184)
    cracks = Stroke(t, 5.0)
    for k in range(9):
        heading = TAU / 8 + (rng.random() - 0.5) * 2.6
        x, y = bx + (rng.random() - 0.5) * 16.0, by - (rng.random() - 0.5) * 16.0
        points = [(x, y)]
        for _ in range(5):
            heading += (rng.random() - 0.5) * 0.8
            points.append(polar(points[-1][0], points[-1][1], 4.0 + rng.random() * 3.0, heading))
        cracks.path(points, 1.0, 0.2)
    cracks.paint(rgb("#14041e"), core=0.9, grow=0.6, add=False)
    cracks.paint(rgb("#c02aff"), core=0.0, glow=5.0, gk=0.45)
    cracks.paint(rgb("#ff8aff"), core=0.9)
    puff(t, bx, by, 14.0, rgb("#2a0a3a"), 0.45)
    return t


# ==========================================================================
# 82 Koi Leap - wokol postaci fosa z woda; trzy karpie koi wyskakuja z niej lukiem i wpadaja
# z powrotem, rozpryskujac wode (ryba lezy wzdluz rzutu stycznej do luku). Na ziemi wlasna
# tekstura: fosa z liscmi lilii, kwiatem lotosu i cieniami ryb pod woda.
# ==========================================================================

KOI_FRAMES, KOI_R = 36, 25.0
KOI_JUMPS = ((0.0, 0.4, "#ff6a1a"), (0.33, 2.5, "#ffffff"), (0.66, 4.4, "#ffb020"))


def draw_koi(t, x, y, heading, tone, wiggle, scale=1.0):
    ux, uy = math.cos(heading), math.sin(heading)
    vx, vy = -uy, ux

    def at(a, b):
        return x + (ux * a + vx * b) * scale, y + (uy * a + vy * b) * scale

    tail = [at(-4.6, 0.0 + wiggle), at(-7.6, 2.6 + wiggle * 1.6), at(-6.8, 0.0 + wiggle * 1.4), at(-7.6, -2.6 + wiggle * 1.6)]
    fill(t, sdf(sd_polygon(tail)), bounds(tail, 2), rgb("#ffd0a0"), 0.9)
    body = [at(5.0, 0.0), at(4.0, 1.5), at(1.0, 2.3), at(-2.5, 1.6 + wiggle * 0.3), at(-4.8, 0.5 + wiggle), at(-4.8, -0.5 + wiggle),
            at(-2.5, -1.6 + wiggle * 0.3), at(1.0, -2.3), at(4.0, -1.5)]
    shape = sd_polygon(body)
    fill(t, sdf(lambda px, py: shape(px, py) - 0.7), bounds(body, 3), rgb("#3a1404"))
    fill(t, sdf(shape), bounds(body, 2), rgb("#fff6ec"))
    for a, b, r in ((2.0, 0.6, 1.4), (-1.2, -0.5, 1.2), (3.6, -0.3, 0.8)):
        px, py = at(a, b)
        fill(t, lambda qx, qy, px=px, py=py, r=r: clamp(0.5 - (math.hypot(qx - px, qy - py) - r * scale)) * clamp(0.5 - shape(qx, qy)),
             (px - 4, py - 4, px + 4, py + 4), rgb(tone if tone != "#ffffff" else "#e8281a"))
    for s in (-1.0, 1.0):
        fin = [at(1.6, 2.0 * s), at(0.0, 3.6 * s), at(0.4, 1.8 * s)]
        fill(t, sdf(sd_polygon(fin)), bounds(fin, 2), rgb("#ffd0a0"), 0.85)
        ex, ey = at(4.0, 0.9 * s)
        fill(t, sdf(sd_circle(ex, ey, 0.4 * scale)), (ex - 2, ey - 2, ex + 2, ey + 2), rgb("#101010"))


def tex_koi_leap(frame, count):
    p = frame / count
    foam = rgb("#f0fbff")

    def draw(front, behind):
        for moment, angle, tone in KOI_JUMPS:
            life = (p - moment) % 1.0
            a0, a1 = angle, angle + 0.95
            start, end = polar(BF, BF, KOI_R, a0), polar(BF, BF, KOI_R, a1)
            if life < 0.32:
                q = life / 0.32
                gx, gy = start[0] + (end[0] - start[0]) * q, start[1] + (end[1] - start[1]) * q
                # luk przez srodek fosy: punkt na okregu, nie na cieciwie
                ang = a0 + (a1 - a0) * q
                gx, gy = polar(BF, BF, KOI_R, ang)
                h = 24.0 * 4.0 * q * (1.0 - q)
                nx, ny = polar(BF, BF, KOI_R, ang + 0.02)
                nh = 24.0 * 4.0 * (q + 0.02 / (a1 - a0)) * (1.0 - q - 0.02 / (a1 - a0))
                p0, p1 = lifted(gx, gy, h), lifted(nx, ny, nh)
                heading = math.atan2(p1[1] - p0[1], p1[0] - p0[0])
                side = front if near_side(gx, gy, BF, BF) else behind
                draw_koi(side, p0[0], p0[1], heading, tone, 0.8 * math.sin(TAU * q * 2), 1.45)
                for k in range(3):
                    drip = (q * 3 + k / 3.0) % 1.0
                    dx, dy = lifted(gx, gy, max(0.0, h - 8.0 * drip))
                    glow(side, dx, dy, 1.6, foam, 0.7 * (1.0 - drip))
            for point, begin in ((start, 0.0), (end, 0.32)):
                splash = (life - begin) % 1.0
                if splash < 0.3:
                    q = splash / 0.3
                    ring = Stroke(behind, 2.0)
                    ring.ring(point[0], point[1], 2.0 + 8.0 * q, 0.9 - 0.5 * q)
                    ring.paint(foam, core=0.9 * (1.0 - q), glow=2.0, gk=0.3 * (1.0 - q))
                    rng = random.Random(int(point[0] * 10))
                    for _ in range(6):
                        heading, reach = rng.random() * TAU, 3.0 + rng.random() * 5.0
                        ox, oy = polar(point[0], point[1], reach * q, heading)
                        x, y = lifted(ox, oy, 4.0 * 7.0 * q * (1.0 - q))
                        side = front if near_side(ox, oy, BF, BF) else behind
                        glow(side, x, y, 1.8, foam, 0.9 * (1.0 - q))

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_koi_moat(frame, count):
    """82, pod postacia (srodek = stopy): fosa z woda, kamienny brzeg, lilie, lotos i cienie ryb."""
    t = Tex(112)
    c = 56.0
    p = frame / count
    inner, outer = KOI_R - 6.0, KOI_R + 6.0

    def water(x, y):
        radius = math.hypot(x - c, y - c)
        return clamp(0.5 - (inner - radius)) * clamp(0.5 - (radius - outer))

    fill(t, water, (2, 2, 110, 110), lambda x, y: mix(rgb("#1a5a7a"), rgb("#2a8aa8"), clamp(0.5 + 0.3 * math.sin(x * 0.3 + y * 0.2 + TAU * p))), 0.85)
    for k in range(2):                              # cienie ryb pod woda
        angle = TAU * (p + k * 0.5)
        x, y = polar(c, c, KOI_R + 2.0 * (k - 0.5), -angle)
        draw_koi(t, x, y, -angle - TAU / 4, "#1a3a4a", 0.6 * math.sin(TAU * p * 4), 0.8)
    t2 = Stroke(t, 1.0)
    rng = random.Random(8282)
    for radius in (inner, outer):
        t2.path([polar(c, c, radius + (rng.random() - 0.5) * 1.2, k * TAU / 60) for k in range(60)], 1.3, closed=True)
    t2.paint(rgb("#2a2a2e"), core=1.0, grow=0.6, add=False)
    t2.paint(rgb("#8a8a8e"), core=1.0, add=False)
    for k in range(5):
        x, y = polar(c, c, KOI_R + (rng.random() - 0.5) * 6.0, 1.3 + k * TAU / 5)
        pad = lambda px, py, x=x, y=y: math.hypot(px - x, py - y) - 3.2
        fill(t, lambda px, py, x=x, y=y: clamp(0.5 - pad(px, py)) * (0.0 if abs(math.atan2(py - y, px - x) - 0.6) < 0.35 else 1.0),
             (x - 5, y - 5, x + 5, y + 5), rgb("#3a9a3a"))
        if k == 2:
            draw_flower(t, x + 0.5, y - 0.5, 6, 1.8, rgb("#ff9ad0"), rgb("#ffe066"))
    return t


# ==========================================================================
# 83 Chronomancer (od 24.11.2026 caly fioletowy - nosi go aura Time Ward) - postac stoi na tarczy zegara: wskazowki to osobne warstwy krecone przez
# klienta (leza plasko), tarcza ma podzialke. Nad postacia unosi sie klepsydra (bryla obrotowa:
# fioletowe denka, slupki, szklane banki z piaskiem; piasek sie przesypuje, co petle klepsydra
# sie przewraca), wokol kraza zebatki ustawione do widza. Na ziemi wlasna tekstura: tarcza.
# ==========================================================================

CHRONO_FRAMES = 48
CHRONO_GEAR = ("#7a4ac8", "#d0a8ff", "#3a1a6a", "#140826")
HOURGLASS_GROUND = polar(BF, BF, 13.0, math.pi * 0.95)
HOURGLASS_H = 30.0


def tex_clock_face(frame, count):
    """83, pod postacia (srodek = stopy): tarcza zegara z podzialka."""
    t = Tex(112)
    c = 56.0
    fill(t, sdf(sd_circle(c, c, 33.0)), (2, 2, 110, 110), lambda x, y: mix(rgb("#24143a"), rgb("#4a2a7a"), clamp(math.hypot(x - c, y - c) / 33.0)), 0.45)
    lines = Stroke(t, 2.0)
    lines.ring(c, c, 33.0, 1.0)
    lines.ring(c, c, 28.0, 0.4)
    for k in range(60):
        angle = k * TAU / 60
        inner = 26.0 if k % 5 == 0 else 28.0
        lines.seg(*polar(c, c, inner, angle), *polar(c, c, 30.5, angle), 0.6 if k % 5 == 0 else 0.3)
    lines.paint(rgb("#140826"), core=0.9, grow=0.4, add=False)
    lines.paint(rgb("#c890ff"), core=0.95, glow=2.0, gk=0.2)
    for k in range(4):
        x, y = polar(c, c, 22.0, -TAU / 4 + k * TAU / 4)
        gem = [polar(x, y, 2.0, j * TAU / 4) for j in range(4)]
        fill(t, sdf(sd_polygon(gem)), bounds(gem, 2), rgb("#ff8af0") if k == 0 else rgb("#c890ff"))
    return t


def clock_hand(size, length, width, tone):
    t = Tex(size)
    c = size / 2.0
    shape = [(c - width, c + 3.0), (c - width * 0.6, c - length + 3.0), (c, c - length), (c + width * 0.6, c - length + 3.0), (c + width, c + 3.0)]
    fill(t, sdf(lambda x, y: sd_polygon(shape)(x, y) - 0.8), bounds(shape, 3), rgb("#10061e"))
    fill(t, sdf(sd_polygon(shape)), bounds(shape, 2), tone)
    fill(t, sdf(sd_circle(c, c, 2.4)), (c - 4, c - 4, c + 4, c + 4), rgb("#f0d0ff"))
    return t


def tex_clock_minute(frame, count):
    return clock_hand(64, 27.0, 1.3, rgb("#c08aff"))


def tex_clock_hour(frame, count):
    return clock_hand(48, 17.0, 1.8, rgb("#9a5ae0"))


def tex_chronomancer(frame, count):
    p = frame / count
    gold, glass = rgb("#c890ff"), rgb("#e0d0ff")

    def draw(front, behind):
        rng = random.Random(8383)
        for index in range(3):                   # zebatki ustawione do widza (plaszczyzna pion + NE-SW)
            angle = TAU * (p + index / 3.0)
            gx, gy = polar(BF, BF, 22.0, angle)
            h = 18.0 + 8.0 * math.sin(TAU * (p * 2 + index / 3.0))
            x, y = lifted(gx, gy, h)
            side = front if near_side(gx, gy, BF, BF) else behind
            teeth = (8, 10, 12)[index]
            root = teeth * 0.55
            draw_gear(side, x, y, teeth, root, root + 1.8, TAU * p * (1 if index % 2 else -1) * 2.0 / teeth * 4,
                      max(1.5, root * 0.35), 4, max(0.6, root * 0.18), root * 0.6, tones=CHRONO_GEAR)
        gx, gy = HOURGLASS_GROUND
        flip = clamp((p - 0.88) / 0.12)
        turn = math.pi * smooth(flip)
        bob = 1.5 * math.sin(TAU * p * 2)
        cx, cy = lifted(gx, gy, HOURGLASS_H + bob)
        cos_t, sin_t = math.cos(turn), math.sin(turn)

        def at(level, sideways=0.0):
            # punkt klepsydry: level wzdluz osi (od srodka), sideways w poprzek; obrot w plaszczyznie pion + NE-SW
            ax, ay = UP[0] * level + SIDE[0] * sideways, UP[1] * level + SIDE[1] * sideways
            return cx + ax * cos_t - ay * sin_t, cy + ax * sin_t + ay * cos_t

        sand = (1.0 - p / 0.88) if p < 0.88 else 0.0
        glow(front, cx, cy, 16.0, rgb("#c890ff"), 0.25)
        bulb = []
        for step in range(25):
            level = -9.0 + 18.0 * step / 24.0
            width = 0.8 + 4.6 * math.sin(math.pi * abs(level) / 9.0) ** 0.8
            bulb.append(at(level, width))
        for step in range(25):
            level = 9.0 - 18.0 * step / 24.0
            width = 0.8 + 4.6 * math.sin(math.pi * abs(level) / 9.0) ** 0.8
            bulb.append(at(level, -width))
        fill(front, sdf(sd_polygon(bulb)), bounds(bulb, 2), glass, 0.22)
        top_level = 1.0 + 6.5 * sand
        upper = [at(1.0, 0.8)] + [at(l, 0.6 + 4.2 * math.sin(math.pi * l / 9.0) ** 0.8) for l in (1.5, 3.0, 4.5, top_level)] + \
                [at(l, -(0.6 + 4.2 * math.sin(math.pi * l / 9.0) ** 0.8)) for l in (top_level, 4.5, 3.0, 1.5)] + [at(1.0, -0.8)]
        if sand > 0.02:
            fill(front, sdf(sd_polygon(upper)), bounds(upper, 2), rgb("#ff7ae8"))
        pile = 1.5 + 6.0 * (1.0 - sand)
        lower = [at(-8.5, -4.2), at(-8.5, 4.2), at(-8.5 + pile * 0.7, 3.6), at(-8.5 + pile, 0.0), at(-8.5 + pile * 0.7, -3.6)]
        fill(front, sdf(sd_polygon(lower)), bounds(lower, 2), rgb("#e05ad0"))
        if 0.02 < sand and flip == 0.0:
            stream = Stroke(front, 1.0)
            stream.seg(*at(1.0), *at(-8.5 + pile), 0.35)
            stream.paint(rgb("#ffa0f0"), core=1.0)
        outline = Stroke(front, 1.0)
        outline.path(bulb, 0.35, closed=True)
        outline.paint(rgb("#ffffff"), core=0.55)
        frame_lines = Stroke(front, 1.0)
        for s in (-1.0, 1.0):
            frame_lines.seg(*at(-10.0, 5.6 * s), *at(10.0, 5.6 * s), 0.55)
        for level in (-10.2, 10.2):
            frame_lines.seg(*at(level, -6.6), *at(level, 6.6), 1.2)
        frame_lines.paint(rgb("#140826"), core=1.0, grow=0.6, add=False)
        frame_lines.paint(gold, core=1.0, add=False)
        if flip > 0.0:
            sparkle(front, cx, cy, 6.0, rgb("#f4e0ff"), math.sin(math.pi * flip))

    return layered(BIG_SIZE, (BC, BC), draw)


# ==========================================================================
# 84 Celestial Cycle - slonce i ksiezyc kraza naprzeciw siebie po pionowym okregu przez postac
# (plaszczyzna pion + NE-SW: na ekranie zwykly okrag, gorny luk nad glowa). Pod ziemia nie widac
# nic. Postac rzuca cien jak wskazowka zegara slonecznego - dlugi o swicie, krotki w poludnie,
# po przeciwnej stronie niz slonce; w nocy wokol ksiezyca mrugaja gwiazdy. Na ziemi wlasna
# tekstura: tarcza zegara slonecznego.
# ==========================================================================

CELESTIAL_FRAMES, CELESTIAL_R = 48, 34.0


def tex_celestial(frame, count):
    p = frame / count
    psi = TAU * p

    def sky(angle):
        return (BF + SIDE[0] * CELESTIAL_R * math.cos(angle) / 1.0, BF - SIDE[0] * CELESTIAL_R * math.cos(angle), CELESTIAL_R * math.sin(angle))

    def draw(front, behind):
        track = Stroke(front, 1.0)
        for k in range(24):
            a = math.pi * k / 23.0
            x, y = lifted(*sky(a))
            track.dot(x, y, 0.35)
        track.paint(rgb("#fff0c0"), core=0.35)
        elevation = math.sin(psi)
        if elevation > -0.1:
            gx, gy, h = sky(psi)
            x, y = lifted(gx, gy, max(0.0, h))
            power = smooth((elevation + 0.1) / 0.2)
            glow(front, x, y, 16.0, rgb("#ffb030"), 0.45 * power)
            rays = Stroke(front, 2.0)
            for k in range(12):
                a = k * TAU / 12 + TAU * p * 2
                rays.seg(*polar(x, y, 6.5, a), *polar(x, y, 10.5 if k % 2 else 8.5, a), 0.9, 0.1)
            rays.paint(rgb("#ffd040"), core=power, glow=2.0, gk=0.4 * power)
            fill(front, sdf(sd_circle(x, y, 5.4)), (x - 7, y - 7, x + 7, y + 7),
                 lambda px, py: mix(rgb("#fff8c0"), rgb("#ffa020"), clamp(math.hypot(px - x + 1.5, py - y + 1.5) / 6.5)), power)
            if elevation > 0.0:                       # cien postaci po przeciwnej stronie
                direction = -1.0 if math.cos(psi) > 0 else 1.0
                length = clamp(9.0 / max(0.15, elevation), 0.0, 34.0) * clamp(elevation * 6.0)
                tip = (BF + SIDE[0] * length * direction, BF - SIDE[0] * length * direction)
                shadow = Stroke(behind, 2.0)
                shadow.seg(BF, BF, tip[0], tip[1], 3.2, 1.0)
                shadow.paint(rgb("#000000"), core=0.3 * power, glow=2.0, gk=0.2 * power, add=False)
                glow(behind, BF, BF, 30.0, rgb("#ffd070"), 0.12 * power)
        moon = psi + math.pi
        elevation = math.sin(moon)
        if elevation > -0.1:
            gx, gy, h = sky(moon)
            x, y = lifted(gx, gy, max(0.0, h))
            power = smooth((elevation + 0.1) / 0.2)
            glow(front, x, y, 12.0, rgb("#8ab0ff"), 0.35 * power)
            fill(front, lambda px, py: clamp(0.5 - (math.hypot(px - x, py - y) - 5.0)) * clamp(0.5 + (math.hypot(px - x - 2.4, py - y + 1.6) - 4.4)),
                 (x - 7, y - 7, x + 7, y + 7), rgb("#e8f0ff"), power)
            for cx, cy, r in ((-2.0, 1.0, 0.8), (-1.0, 3.0, 0.6)):
                fill(front, sdf(sd_circle(x + cx, y + cy, r)), (x - 7, y - 7, x + 7, y + 7), rgb("#a8b4d0"), power)
            glow(behind, BF, BF, 30.0, rgb("#5a7aff"), 0.12 * power)
            rng = random.Random(8484)
            for k in range(14):
                sx, sy = polar(BF, BF, 10.0 + rng.random() * 26.0, rng.random() * TAU)
                sh = 26.0 + rng.random() * 22.0
                star = lifted(sx, sy, sh)
                twinkle = 0.5 + 0.5 * math.sin(TAU * (p * 6 + rng.random()))
                side = front if near_side(sx, sy, BF, BF) else behind
                sparkle(side, star[0], star[1], 1.2 + 1.4 * twinkle, rgb("#eaf0ff"), power * (0.4 + 0.6 * twinkle))

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_sundial(frame, count):
    """84, pod postacia (srodek = stopy): tarcza zegara slonecznego - polkrag godzin po obu stronach."""
    t = Tex(112)
    c = 56.0
    lines = Stroke(t, 2.0)
    lines.ring(c, c, 34.0, 0.7)
    lines.ring(c, c, 30.0, 0.35)
    for k in range(-6, 7):
        angle = math.atan2(-SIDE[0], SIDE[0]) + k * math.pi / 12.0
        for direction in (0.0, math.pi):
            lines.seg(*polar(c, c, 30.0, angle + direction), *polar(c, c, 34.0, angle + direction), 0.5 if k % 3 == 0 else 0.3)
    lines.paint(rgb("#3a2a10"), core=0.9, grow=0.4, add=False)
    lines.paint(rgb("#e8d090"), core=0.8, glow=2.0, gk=0.2)
    for k in range(12):
        x, y = polar(c, c, 38.0, k * TAU / 12)
        fill(t, sdf(sd_circle(x, y, 1.1)), (x - 3, y - 3, x + 3, y + 3), rgb("#ffe08a") if k % 3 == 0 else rgb("#a8b4d0"), 0.9)
    return t


# ==========================================================================
# 85 Grasping Dead - z ziemi wokol postaci kolejno wyrastaja koscione dlonie: przedramie
# wychodzi z ziemi, palce rozwieraja sie, zaciskaja i reka zapada sie z powrotem; przy wyjsciu
# ziemia peka, unosi sie zielona mgla. Na ziemi wlasna tekstura: cmentarna ziemia i nagrobki.
# ==========================================================================

GRASP_FRAMES, GRASP_COUNT = 32, 6


def draw_bone_hand(t, gx, gy, height, reach, grip, power):
    """Reka (skala 1.5): przedramie od ziemi do nadgarstka na wysokosci height (pochylone do postaci o reach),
    dlon i palce w plaszczyznie ekranu. grip 0 = otwarta, 1 = zacisnieta."""
    inward = (BF - gx, BF - gy)
    size = math.hypot(*inward) or 1.0
    inward = (inward[0] / size, inward[1] / size)
    base = lifted(gx, gy, 0.0)
    wrist = lifted(gx + inward[0] * reach, gy + inward[1] * reach, height)
    dx, dy = wrist[0] - base[0], wrist[1] - base[1]
    length = math.hypot(dx, dy) or 1.0
    ux, uy = dx / length, dy / length
    vx, vy = -uy, ux
    bones = Stroke(t, 1.0)
    for s in (-0.9, 0.9):
        bones.seg(base[0] + vx * s, base[1] + vy * s, wrist[0] + vx * s * 0.7, wrist[1] + vy * s * 0.7, 1.0, 0.8)
    palm = (wrist[0] + ux * 3.2, wrist[1] + uy * 3.2)
    bones.seg(wrist[0], wrist[1], palm[0], palm[1], 2.3, 2.6)
    for k in range(4):
        spread = (k - 1.5) * 0.32
        angle = math.atan2(uy, ux) + spread * (1.0 - 0.5 * grip)
        x, y = palm[0] + vx * (k - 1.5) * 1.5, palm[1] + vy * (k - 1.5) * 1.5
        bend = 0.0
        for joint, seg_len in enumerate((3.8, 3.0, 2.4)):
            bend += grip * (0.9 if joint else 0.5)
            heading = angle + bend * (1.0 if k < 2 else 1.0)
            nx_, ny_ = x + math.cos(heading) * seg_len * (1.0 - 0.25 * grip), y + math.sin(heading) * seg_len * (1.0 - 0.25 * grip)
            bones.seg(x, y, nx_, ny_, 0.75, 0.6)
            x, y = nx_, ny_
    thumb_angle = math.atan2(uy, ux) - 1.1 + 0.8 * grip
    tx, ty = palm[0] - vx * 2.6, palm[1] - vy * 2.6
    bones.seg(tx, ty, tx + math.cos(thumb_angle) * 3.8, ty + math.sin(thumb_angle) * 3.8, 0.8, 0.6)
    bones.paint(rgb("#141008"), core=power, grow=0.8, add=False)
    bones.paint(rgb("#d8ceb0"), core=power, add=False)
    bones.paint(rgb("#fffaea"), core=0.6 * power, grow=-0.45, add=False)


def tex_grasping_dead(frame, count):
    p = frame / count

    def draw(front, behind):
        rng = random.Random(8585)
        hands = []
        for index in range(GRASP_COUNT):
            angle = index * TAU / GRASP_COUNT + rng.random() * 0.4
            radius = 18.0 + rng.random() * 8.0
            delay = (index * 0.37) % 1.0
            hands.append((angle, radius, delay, 15.0 + rng.random() * 5.0))
        order = sorted(hands, key=lambda h: depth_key(*polar(BF, BF, h[1], h[0])))
        for angle, radius, delay, tall in order:
            gx, gy = polar(BF, BF, radius, angle)
            life = (p - delay) % 1.0
            if life < 0.8:
                scar = 1.0 if life < 0.6 else 1.0 - (life - 0.6) / 0.2
                puff(behind, gx, gy, 6.5, rgb("#140e06"), 0.6 * scar)
                mist = math.sin(math.pi * clamp(life / 0.7))
                for k in range(3):
                    mx, my = lifted(gx, gy, 2.0 + 10.0 * ((life * 2 + k / 3.0) % 1.0), (k - 1) * 3.0)
                    puff(front if near_side(gx, gy, BF, BF) else behind, mx, my, 4.5, rgb("#4ae07a"), 0.18 * mist)
                glow(behind, gx, gy, 9.0, rgb("#4aff7a"), 0.25 * mist)
            if life < 0.12:
                height, grip = tall * smooth(life / 0.12), 0.0
            elif life < 0.45:
                height, grip = tall, smooth((life - 0.25) / 0.12)
            elif life < 0.6:
                height, grip = tall * (1.0 - smooth((life - 0.45) / 0.15)), 1.0
            else:
                continue
            if height > 1.5:
                draw_bone_hand(front if near_side(gx, gy, BF, BF) else behind, gx, gy, height, 4.0, grip, 1.0)
                mound = Stroke(front if near_side(gx, gy, BF, BF) else behind, 1.0)
                for k in range(5):
                    mound.dot(*polar(gx + 0.6, gy + 0.6, 2.6, k * TAU / 5 + 0.4), 1.1)
                mound.paint(rgb("#3a2a18"), core=1.0, add=False)

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_graveyard(frame, count):
    """85, pod postacia (srodek = stopy): cmentarna ziemia, zielona poswiata i krzywe nagrobki."""
    t = Tex(128)
    c = 64.0
    fill(t, lambda x, y: 0.42 * clamp((40.0 - math.hypot(x - c, y - c)) / 10.0), (2, 2, 126, 126), rgb("#1a140c"))
    fill(t, lambda x, y: 0.2 * math.exp(-((math.hypot(x - c, y - c) - 22.0) / 8.0) ** 2), (2, 2, 126, 126), rgb("#4aff7a"), add=True)
    rng = random.Random(8586)
    for k in range(5):
        angle = 0.7 + k * TAU / 5 + rng.random() * 0.3
        gx, gy = polar(c, c, 36.0, angle)
        lean = (rng.random() - 0.5) * 0.25

        def face(shift):
            def at(b, level):
                x, y = lifted(gx - shift, gy - shift, level)
                b2 = b + level * lean
                return x + SIDE[0] * b2, y + SIDE[1] * b2
            outline = [at(-3.0, 0.0), at(3.0, 0.0), at(3.0, 6.0)] + [at(3.0 * math.cos(u * math.pi / 8), 6.0 + 3.0 * math.sin(u * math.pi / 8)) for u in range(1, 8)] + [at(-3.0, 6.0)]
            return outline, at

        back, _ = face(1.6)
        front_face, at = face(0.0)
        for shape, tone in ((back, rgb("#2a2a30")), (front_face, rgb("#8a8a94"))):
            fill(t, sdf(lambda px, py, sh=sd_polygon(shape): sh(px, py) - 0.7), bounds(shape, 3), rgb("#101014"))
            fill(t, sdf(sd_polygon(shape)), bounds(shape, 2), tone)
        cross = Stroke(t, 0.5)
        cross.seg(*at(0.0, 2.0), *at(0.0, 7.4), 0.4)
        cross.seg(*at(-1.5, 5.8), *at(1.5, 5.8), 0.4)
        cross.paint(rgb("#3a3a42"), core=0.9, add=False)
    return t


# ==========================================================================
# 86 Totem Circle - cztery malowane totemy wokol postaci: kazdy z trzech rzezbionych klockow
# (prawdziwe bryly, lekko obrocone, zeby widac bylo bok), z twarzami malowanymi na scianie od
# widza; na szczycie skrzydla. Oczy rozblyskuja po kolei, miedzy totemami kraza duszki.
# Na ziemi wlasna tekstura: malowany krag z zygzakiem i kropkami.
# ==========================================================================

TOTEM_FRAMES, TOTEM_R = 32, 27.0
TOTEM_ANGLES = tuple(0.35 + k * TAU / 4 for k in range(4))
TOTEM_PAINT = (("#c82a1a", "#1a8a8a"), ("#1a8a8a", "#e8b030"), ("#e8b030", "#c82a1a"))


def totem_frame(gx, gy):
    """Osie klocka: przod (do widza, lekko obrocony), bok, pion."""
    turn = math.pi / 4 + 0.35
    front_axis = (math.cos(turn), math.sin(turn))
    side_axis = (-front_axis[1], front_axis[0])
    return front_axis, side_axis


def draw_totem(t, gx, gy, index):
    fa, sa = totem_frame(gx, gy)
    half = 3.4
    wood = (rgb("#5a3a1e"), rgb("#b07a44"))
    for block in range(3):
        h0, h1 = block * 7.5, block * 7.5 + 7.2
        verts = []
        for a in (-half, half):
            for b in (-half, half):
                for level in (h0, h1):
                    verts.append((gx + fa[0] * a + sa[0] * b, gy + fa[1] * a + sa[1] * b, level))
        faces = [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [1, 5, 7, 3], [0, 2, 6, 4]]
        poly3(t, verts, faces, lambda shade, i, back: mix(wood[0], wood[1], 0.2 + 0.8 * shade), outline=rgb("#1a0e06"))
        main, accent = (rgb(c) for c in TOTEM_PAINT[(block + index) % 3])

        def at(b, level, h0=h0):
            x, y = gx + fa[0] * half + sa[0] * b, gy + fa[1] * half + sa[1] * b
            return lifted(x, y, h0 + level)

        brow = [at(-2.8, 5.8), at(2.8, 5.8), at(2.4, 4.6), at(-2.4, 4.6)]
        fill(t, sdf(sd_polygon(brow)), bounds(brow, 2), main)
        for s in (-1.0, 1.0):
            ex, ey = at(1.4 * s, 3.7)
            fill(t, sdf(sd_circle(ex, ey, 1.1)), (ex - 3, ey - 3, ex + 3, ey + 3), rgb("#f4ecd8"))
            fill(t, sdf(sd_circle(ex, ey, 0.55)), (ex - 2, ey - 2, ex + 2, ey + 2), rgb("#101010"))
        if block == 1:
            beak = [at(-0.9, 3.0), at(0.9, 3.0), at(0.0, 0.6)]
            fill(t, sdf(sd_polygon(beak)), bounds(beak, 2), accent)
        else:
            mouth = [at(-2.0, 2.2), at(2.0, 2.2), at(1.4, 0.9), at(-1.4, 0.9)]
            fill(t, sdf(sd_polygon(mouth)), bounds(mouth, 2), accent)
            teeth = Stroke(t, 0.5)
            for k in range(4):
                tx, ty = at(-1.2 + k * 0.8, 1.6)
                teeth.dot(tx, ty, 0.3)
            teeth.paint(rgb("#f4ecd8"), core=1.0, add=False)
    for s in (-1.0, 1.0):
        wing = [(gx + sa[0] * half * s, gy + sa[1] * half * s, 17.0), (gx + sa[0] * 11.0 * s, gy + sa[1] * 11.0 * s, 21.5),
                (gx + sa[0] * 10.0 * s, gy + sa[1] * 10.0 * s, 18.0), (gx + sa[0] * half * s, gy + sa[1] * half * s, 15.0)]
        poly3(t, wing, [[0, 1, 2, 3]], lambda shade, i, back: rgb(TOTEM_PAINT[index % 3][0]) if not back else rgb("#7a1a10"),
              double=True, outline=rgb("#1a0e06"), edge=0.6)


def totem_base(index):
    return polar(BF, BF, TOTEM_R, TOTEM_ANGLES[index])


def totems_static(front):
    t = Tex(BIG_SIZE)
    for index in sorted(range(4), key=lambda i: depth_key(*totem_base(i))):
        gx, gy = totem_base(index)
        if near_side(gx, gy, BF, BF) == front:
            draw_totem(t, gx, gy, index)
    return t


def tex_totems_back(frame, count):
    return totems_static(False)


def tex_totems_front(frame, count):
    return totems_static(True)


def tex_totem_spirits(frame, count):
    p = frame / count

    def draw(front, behind):
        for index in range(4):
            gx, gy = totem_base(index)
            fa, sa = totem_frame(gx, gy)
            side = front if near_side(gx, gy, BF, BF) else behind
            for block in range(3):
                light = max(0.0, math.cos(TAU * (p * 2 - index / 4.0 - block / 12.0))) ** 6
                if light < 0.05:
                    continue
                for s in (-1.0, 1.0):
                    x, y = lifted(gx + fa[0] * 3.4 + sa[0] * 1.4 * s, gy + fa[1] * 3.4 + sa[1] * 1.4 * s, block * 7.5 + 3.7)
                    glow(side, x, y, 4.0, rgb("#7affe0"), 0.9 * light)
        for index in range(5):
            angle = TAU * (p + index / 5.0)
            radius = 20.0 + 4.0 * math.sin(TAU * (p * 3 + index / 5.0))
            gx, gy = polar(BF, BF, radius, angle)
            h = 12.0 + 10.0 * math.sin(TAU * (p * 2 + index * 0.3))
            side = front if near_side(gx, gy, BF, BF) else behind
            tone = rgb(("#7affe0", "#ffd060", "#ff7a5a")[index % 3])
            for k in range(6):
                lag = k * 0.012
                ox, oy = polar(BF, BF, radius, angle - lag * TAU)
                x, y = lifted(ox, oy, h)
                glow(side, x, y, 3.6 - k * 0.45, tone, 0.8 * (1.0 - k / 6.0))

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_totem_ground(frame, count):
    """86, pod postacia (srodek = stopy): malowany krag - zygzak, kropki, ochra i turkus."""
    t = Tex(112)
    c = 56.0
    fill(t, lambda x, y: 0.35 * clamp(1.0 - abs(math.hypot(x - c, y - c) - 27.0) / 9.0), (2, 2, 110, 110), rgb("#3a2410"))
    zig = Stroke(t, 1.0)
    zig.path([polar(c, c, 27.0 + (2.2 if k % 2 else -2.2), k * TAU / 48) for k in range(48)], 0.7, closed=True)
    zig.paint(rgb("#c8501a"), core=0.85, add=False)
    rings = Stroke(t, 1.0)
    rings.ring(c, c, 21.5, 0.5)
    rings.ring(c, c, 32.5, 0.5)
    rings.paint(rgb("#e8c070"), core=0.7, add=False)
    for k in range(24):
        for radius, tone in ((19.0, "#1a9a9a"), (35.0, "#f0e0b0")):
            x, y = polar(c, c, radius, k * TAU / 24 + (0.13 if radius > 30 else 0.0))
            fill(t, sdf(sd_circle(x, y, 0.9)), (x - 2, y - 2, x + 2, y + 2), rgb(tone), 0.9)
    return t


# ==========================================================================
# 87 Bamboo Grove - kepy bambusa wokol postaci: lodygi z kolankami ida po przekatnej w gore
# i kolysza sie na wietrze (gora wychyla sie w bok), na gornych kolankach peki waskich lisci;
# kilka lisci opada. Na ziemi wlasna tekstura: ogrod zen - grabiony piasek w kregi i kamienie.
# ==========================================================================

BAMBOO_FRAMES = 32


def bamboo_stalks():
    rng = random.Random(8787)
    stalks = []
    for cluster in range(5):
        angle = 0.5 + cluster * TAU / 5 + rng.random() * 0.4
        for k in range(2 + int(rng.random() * 2)):
            gx, gy = polar(BF, BF, 25.0 + (rng.random() - 0.5) * 6.0, angle + (rng.random() - 0.5) * 0.35)
            stalks.append((gx, gy, 30.0 + rng.random() * 18.0, 1.3 + rng.random() * 0.5, rng.random()))
    return stalks


BAMBOO = bamboo_stalks()


def tex_bamboo(frame, count):
    p = frame / count

    def draw(front, behind):
        for gx, gy, tall, radius, phase in sorted(BAMBOO, key=lambda s: depth_key(s[0], s[1])):
            side = front if near_side(gx, gy, BF, BF) else behind
            sway = 2.4 * math.sin(TAU * (p + phase * 0.3))

            def point(h):
                return lifted(gx, gy, h, sway * (h / tall) ** 2)

            stalk = Stroke(side, 1.0)
            nodes = []
            h = 0.0
            while h < tall:
                top = min(tall, h + 6.5)
                a, b = point(h), point(top)
                stalk.seg(a[0], a[1], b[0], b[1], radius, radius * 0.92)
                nodes.append(top)
                h = top
            stalk.paint(rgb("#1a3a0a"), core=1.0, grow=0.7, add=False)
            stalk.paint(rgb("#5a9a2a"), core=1.0, add=False)
            stalk.paint(rgb("#b8e070"), core=0.7, grow=-radius * 0.65, add=False)
            rings = Stroke(side, 0.5)
            for h in nodes[:-1]:
                x, y = point(h)
                rings.seg(x - SIDE[0] * radius, y - SIDE[1] * radius, x + SIDE[0] * radius, y + SIDE[1] * radius, 0.35)
            rings.paint(rgb("#2a4a12"), core=0.9, add=False)
            rng = random.Random(int(gx * 100 + gy))
            for h in nodes[-3:]:
                x, y = point(h)
                for k in range(3):
                    heading = math.atan2(SIDE[1], SIDE[0]) * (1 if k % 2 else -1) + (rng.random() - 0.5) * 1.2 + math.pi * (k == 2)
                    droop = 0.35 + 0.1 * math.sin(TAU * (p + phase + k * 0.2))
                    ex, ey = x + math.cos(heading) * 8.0, y + math.sin(heading) * 8.0 + 2.0 * droop
                    draw_leaf(side, x, y, ex, ey, 2.2, rgb("#4a9a2a") if k % 2 else rgb("#78c048"), rgb("#1e4a10"))
        rng = random.Random(8788)
        for k in range(4):
            gx, gy = polar(BF, BF, 10.0 + rng.random() * 22.0, rng.random() * TAU)
            phase = rng.random()
            life = (p + phase) % 1.0
            x, y = lifted(gx, gy, 40.0 * (1.0 - life), 4.0 * math.sin(TAU * (life * 2 + phase)))
            spin = TAU * (life * 2 + phase)
            side = front if near_side(gx, gy, BF, BF) else behind
            draw_leaf(side, x - 2.8 * math.cos(spin), y - 2.8 * math.sin(spin), x + 2.8 * math.cos(spin), y + 2.8 * math.sin(spin),
                      1.8, rgb("#a8c84a"), rgb("#3a5a14"), min(1.0, (1.0 - life) * 5.0))

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_zen_sand(frame, count):
    """87, pod postacia (srodek = stopy): grabiony piasek w kregi i trzy kamienie."""
    t = Tex(128)
    c = 64.0
    fill(t, lambda x, y: 0.5 * clamp((40.0 - math.hypot(x - c, y - c)) / 4.0), (2, 2, 126, 126), rgb("#d8cca8"))
    grooves = Stroke(t, 0.5)
    for radius in range(10, 39, 3):
        grooves.ring(c, c, float(radius), 0.35)
    grooves.paint(rgb("#9a8a64"), core=0.55, add=False)
    rng = random.Random(8789)
    for k, angle in enumerate((2.6, 4.4, 5.6)):
        x, y = polar(c, c, 33.0, angle)
        size = 2.6 + rng.random() * 1.5
        rake = Stroke(t, 0.5)
        for ring in range(2):
            rake.ring(x, y, size + 2.0 + ring * 2.0, 0.35)
        rake.paint(rgb("#9a8a64"), core=0.55, add=False)
        fill(t, sdf(sd_circle(x, y, size + 1.0)), (x - 8, y - 8, x + 8, y + 8), rgb("#d8cca8"), 0.9)
        cylinder(t, x, y, 0.0, size * 1.1, size, rgb("#3a3a3e"), rgb("#8a8a90"), cap=rgb("#a8a8ae"), outline=rgb("#141416"), taper=0.6)
    return t



def hue(h):
    """Barwa z kola barw (0..1), pelne nasycenie."""
    h = (h % 1.0) * 6.0
    k = int(h)
    f = h - k
    return ((1, f, 0), (1 - f, 1, 0), (0, 1, f), (0, 1 - f, 1), (f, 0, 1), (1, 0, 1 - f))[k % 6]


# ==========================================================================
# 88 Elder Roots - grube korzenie wylaniaja sie z ziemi przy postaci i lukiem wracaja w ziemie
# dalej (luk w pionowej plaszczyznie, wysokosc po przekatnej); kora z jasnymi bruzdami,
# swiecacy mech, a po korzeniach plynie zielone swiatlo w strone postaci. Korzenie stoja -
# statyczne tekstury za / przed postacia; swiatlo i zarodniki w trzeciej. Na ziemi wlasna
# tekstura: ciemna ziemia, otwory po korzeniach, opadle liscie.
# ==========================================================================

ROOT_FRAMES = 32


def root_list():
    rng = random.Random(8888)
    roots = []
    for index in range(7):
        angle = 0.3 + index * TAU / 7 + rng.random() * 0.3
        roots.append((angle, 11.0 + rng.random() * 3.0, 30.0 + rng.random() * 6.0, 9.0 + rng.random() * 6.0,
                      (rng.random() - 0.5) * 0.5, 2.4 + rng.random() * 1.0))
    return roots


ROOTS = root_list()


def root_points(root, steps=24):
    angle, start, end, tall, swerve, thick = root
    points = []
    for step in range(steps + 1):
        s = step / steps
        radius = start + (end - start) * s
        gx, gy = polar(BF, BF, radius, angle + swerve * math.sin(math.pi * s))
        h = tall * math.sin(math.pi * s) - 1.2
        points.append((gx, gy, h, s, thick * (1.0 - 0.45 * s)))
    return points


def roots_static(front):
    t = Tex(BIG_SIZE)
    for root in sorted(ROOTS, key=lambda r: -r[1]):
        points = root_points(root)
        segments = []
        for a, b in zip(points, points[1:]):
            if b[2] < -0.5 and a[2] < -0.5:
                continue
            if near_side((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, BF, BF) != front:
                continue
            segments.append((a, b))
        if not segments:
            continue
        bark = Stroke(t, 1.0)
        ridge = Stroke(t, 0.5)
        for a, b in segments:
            pa, pb = lifted(a[0], a[1], max(0.0, a[2])), lifted(b[0], b[1], max(0.0, b[2]))
            bark.seg(pa[0], pa[1], pb[0], pb[1], a[4], b[4])
            for offset in (-0.45, 0.4):
                ridge.seg(pa[0] + SIDE[0] * a[4] * offset, pa[1] + SIDE[1] * a[4] * offset,
                          pb[0] + SIDE[0] * b[4] * offset, pb[1] + SIDE[1] * b[4] * offset, 0.3)
        bark.paint(rgb("#120a04"), core=1.0, grow=0.9, add=False)
        bark.paint(rgb("#4a3018"), core=1.0, add=False)
        bark.paint(rgb("#7a5430"), core=0.7, grow=-1.2, add=False)
        ridge.paint(rgb("#2a1a0a"), core=0.7, add=False)
        rng = random.Random(int(root[0] * 1000))
        for a, b in segments:
            if rng.random() < 0.35:
                x, y = lifted(a[0], a[1], max(0.0, a[2]) + a[4] * 0.6)
                fill(t, sdf(sd_circle(x, y, 1.0 + rng.random() * 0.8)), (x - 3, y - 3, x + 3, y + 3), rgb("#2a8a5a"), 0.9)
    return t


def tex_roots_back(frame, count):
    return roots_static(False)


def tex_roots_front(frame, count):
    return roots_static(True)


def tex_root_glow(frame, count):
    p = frame / count

    def draw(front, behind):
        for index, root in enumerate(ROOTS):
            points = root_points(root)
            for k in range(2):
                s = 1.0 - ((p * 2 + k / 2.0 + index * 0.13) % 1.0)
                at = points[int(s * (len(points) - 1))]
                if at[2] < 0.0:
                    continue
                x, y = lifted(at[0], at[1], at[2] + at[4] * 0.5)
                side = front if near_side(at[0], at[1], BF, BF) else behind
                glow(side, x, y, 6.0, rgb("#5affb0"), 0.75)
                fill(side, sdf(sd_circle(x, y, 1.1)), (x - 3, y - 3, x + 3, y + 3), rgb("#e0fff0"), 0.9)
        rng = random.Random(8889)
        for _ in range(12):
            gx, gy = polar(BF, BF, 12.0 + rng.random() * 22.0, rng.random() * TAU)
            phase = rng.random()
            life = (p + phase) % 1.0
            x, y = lifted(gx, gy, 2.0 + 30.0 * life, 2.0 * math.sin(TAU * (life + phase)))
            side = front if near_side(gx, gy, BF, BF) else behind
            glow(side, x, y, 2.4, rgb("#8affc8"), 0.8 * math.sin(math.pi * life))

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_root_soil(frame, count):
    """88, pod postacia (srodek = stopy): ciemna ziemia, otwory po korzeniach, liscie, mech."""
    t = Tex(112)
    c = 56.0
    fill(t, lambda x, y: 0.45 * clamp((40.0 - math.hypot(x - c, y - c)) / 8.0), (2, 2, 110, 110), rgb("#1e140a"))
    for root in ROOTS:
        angle, start, end = root[0], root[1], root[2]
        for radius in (start, end):
            x, y = polar(c, c, radius, angle)
            fill(t, sdf(sd_circle(x, y, root[5] + 1.2)), (x - 6, y - 6, x + 6, y + 6), rgb("#0a0602"), 0.9)
    rng = random.Random(8890)
    tones = (rgb("#8a4a1a"), rgb("#b8782a"), rgb("#6a3a14"))
    for k in range(18):
        x, y = polar(c, c, 8.0 + rng.random() * 32.0, rng.random() * TAU)
        tilt = rng.random() * TAU
        draw_leaf(t, x - 2.5 * math.cos(tilt), y - 2.5 * math.sin(tilt), x + 2.5 * math.cos(tilt), y + 2.5 * math.sin(tilt), 2.4,
                  tones[k % 3], rgb("#3a1a06"), 0.85)
    for _ in range(14):
        x, y = polar(c, c, 10.0 + rng.random() * 28.0, rng.random() * TAU)
        glow(t, x, y, 2.5, rgb("#3affa0"), 0.4)
    return t


# ==========================================================================
# 89 Serenade - wokol postaci wije sie w gore pieciolinia (helisa z pieciu linii), po ktorej
# wedruja nuty w kolorach teczy; laseczki nut stoja pionowo, wiec ida po przekatnej rzutu.
# Na ziemi wlasna tekstura: pierscien klawiatury fortepianu.
# ==========================================================================

SERENADE_FRAMES = 40


def staff_point(s, line):
    angle = 0.4 + 1.3 * TAU * s
    radius = 19.0 - 4.0 * s
    return polar(BF, BF, radius, angle) + (4.0 + 44.0 * s + (line - 2) * 1.5,)


def draw_note(t, x, y, tone, double, power):
    up, side = UP, SIDE
    head = [(x + side[0] * 1.7 * math.cos(a) + up[0] * 1.1 * math.sin(a), y + side[1] * 1.7 * math.cos(a) + up[1] * 1.1 * math.sin(a))
            for a in [k * TAU / 12 for k in range(12)]]
    rot = [(x + (px - x) * 0.94 - (py - y) * 0.34, y + (px - x) * 0.34 + (py - y) * 0.94) for px, py in head]
    fill(t, sdf(lambda px, py, s=sd_polygon(rot): s(px, py) - 0.6), bounds(rot, 2), rgb("#100818"), power)
    fill(t, sdf(sd_polygon(rot)), bounds(rot, 2), tone, power)
    stem = Stroke(t, 2.0)
    sx, sy = x + side[0] * 1.5, y + side[1] * 1.5
    tx, ty = sx + up[0] * 7.0, sy + up[1] * 7.0
    stem.seg(sx, sy, tx, ty, 0.4)
    stem.seg(tx, ty, tx + side[0] * 2.4 - up[0] * 1.8, ty + side[1] * 2.4 - up[1] * 1.8, 0.45, 0.2)
    if double:
        stem.seg(sx + side[0] * 4.0, sy + side[1] * 4.0, tx + side[0] * 4.0, ty + side[1] * 4.0, 0.4)
        stem.seg(tx, ty, tx + side[0] * 4.0, ty + side[1] * 4.0, 0.7)
    stem.paint(tone, core=power, glow=2.0, gk=0.35 * power)
    glow(t, x, y, 5.0, tone, 0.3 * power)


def tex_serenade(frame, count):
    p = frame / count

    def draw(front, behind):
        for side_near in (False, True):
            layer = front if side_near else behind
            lines = Stroke(layer, 2.0)
            for line in range(5):
                previous = None
                for step in range(81):
                    s = step / 80.0
                    gx, gy, h = staff_point(s, line)
                    point = lifted(gx, gy, h)
                    fits = near_side(gx, gy, BF, BF) == side_near
                    power = math.sin(math.pi * s) ** 0.5 * (1.0 if side_near else 0.6)
                    if previous and fits and previous[1]:
                        lines.seg(previous[0][0], previous[0][1], point[0], point[1], 0.3, 0.3, previous[2], power)
                    previous = (point, fits, power)
            lines.paint(rgb("#ffe0a0"), core=0.7, glow=2.0, gk=0.3)
        rng = random.Random(8989)
        notes = []
        for index in range(9):
            phase, line = rng.random(), int(rng.random() * 5)
            s = (p + phase) % 1.0
            gx, gy, h = staff_point(s, line)
            notes.append((depth_key(gx, gy), gx, gy, h, s, index))
        for _, gx, gy, h, s, index in sorted(notes):
            x, y = lifted(gx, gy, h)
            power = math.sin(math.pi * s) ** 0.6
            draw_note(front if near_side(gx, gy, BF, BF) else behind, x, y, hue(index / 9.0 + 0.02), index % 3 == 0, power)

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_piano_ring(frame, count):
    """89, pod postacia (srodek = stopy): pierscien klawiatury fortepianu."""
    t = Tex(112)
    c = 56.0
    inner, outer, keys = 24.0, 33.0, 42
    pitch = TAU / keys

    def classify(x, y):
        radius = math.hypot(x - c, y - c)
        if radius < inner or radius > outer:
            return -1
        angle = math.atan2(y - c, x - c) % TAU
        index = int(angle / pitch)
        offset = angle - index * pitch
        if radius < inner + 5.2 and index % 7 in (0, 1, 3, 4, 5) and offset > pitch * 0.65:
            return 1
        if radius < inner + 5.2 and index % 7 in (1, 2, 4, 5, 6) and offset < pitch * 0.35:
            return 1
        if offset < pitch * 0.08:
            return 2
        return 0

    fill_regions(t, classify, (2, 2, 110, 110), [rgb("#f4f0e6"), rgb("#141218"), rgb("#8a8478")], alpha=0.55)
    edge = Stroke(t, 1.0)
    edge.ring(c, c, inner, 0.5)
    edge.ring(c, c, outer, 0.5)
    edge.paint(rgb("#2a2018"), core=0.9, add=False)
    return t


# ==========================================================================
# 90 Arcana Deck - siedem kart tarota krazy wokol postaci na wysokosci piersi; kazda stoi
# pionowo i obraca sie wokol swojej osi, pokazujac na zmiane rewers (fiolet ze zlotym wzorem)
# i awers (zlota ramka i symbol). Karta to prawdziwy prostokat w 3D - przy obrocie zweza sie
# bokiem. Na ziemi wlasna tekstura: siedmioramienna gwiazda w kregu (lezy plasko, obraca sie).
# ==========================================================================

ARCANA_FRAMES, ARCANA_COUNT = 56, 7


def card_symbol(index, at, t, power):
    gold = rgb("#ffd860")
    mark = Stroke(t, 1.5)
    kind = index % 5
    if kind == 0:                          # slonce
        cx, cy = at(0.0, 0.0)
        mark.ring(cx, cy, 1.6, 0.4)
        for k in range(8):
            a = k * TAU / 8
            mark.seg(*at(2.1 * math.cos(a), 2.1 * math.sin(a)), *at(3.0 * math.cos(a), 3.0 * math.sin(a)), 0.3)
    elif kind == 1:                        # ksiezyc
        mark.path([at(1.8 * math.cos(a), 1.8 * math.sin(a)) for a in [0.8 + k * 0.3 for k in range(16)]], 0.45)
    elif kind == 2:                        # gwiazda
        mark.path([at((2.8 if k % 2 == 0 else 1.1) * math.cos(-TAU / 4 + k * TAU / 10), (2.8 if k % 2 == 0 else 1.1) * math.sin(-TAU / 4 + k * TAU / 10)) for k in range(10)], 0.35, closed=True)
    elif kind == 3:                        # oko
        mark.path([at(2.8 * math.cos(a), 1.2 * math.sin(a)) for a in [k * TAU / 16 for k in range(16)]], 0.35, closed=True)
        cx, cy = at(0.0, 0.0)
        mark.dot(cx, cy, 0.8)
    else:                                  # wieza
        mark.path([at(-1.2, 3.0), at(-1.2, -2.0), at(1.2, -2.0), at(1.2, 3.0)], 0.4)
        mark.path([at(-1.6, -2.0), at(0.0, -3.4), at(1.6, -2.0)], 0.4)
    mark.paint(gold, core=power, glow=1.5, gk=0.3 * power)


def tex_arcana(frame, count):
    p = frame / count

    def draw(front, behind):
        cards = []
        for index in range(ARCANA_COUNT):
            angle = index * TAU / ARCANA_COUNT + TAU * p
            gx, gy = polar(BF, BF, 22.0, angle)
            h = 15.0 + 2.5 * math.sin(TAU * (2 * p) + index)
            spin = angle + TAU * p * 2.0 + index
            cards.append((depth_key(gx, gy), gx, gy, h, spin, index))
        for _, gx, gy, h, spin, index in sorted(cards):
            side = front if near_side(gx, gy, BF, BF) else behind
            ux, uy = math.cos(spin), math.sin(spin)
            w, tall = 4.8, 7.6
            verts = [(gx - ux * w, gy - uy * w, h - tall), (gx + ux * w, gy + uy * w, h - tall),
                     (gx + ux * w, gy + uy * w, h + tall), (gx - ux * w, gy - uy * w, h + tall)]
            shown = poly3(side, verts, [[0, 1, 2, 3]],
                          lambda shade, i, back: mix(rgb("#3a1a6a"), rgb("#7a4ad8"), shade) if back else mix(rgb("#c8a878"), rgb("#fff2d0"), shade),
                          double=True, outline=rgb("#1a0a2a"), edge=0.6)
            if not shown:
                continue
            back = shown[0][3]

            def at(a, b):
                return lifted(gx + ux * a * (-1.0 if back else 1.0), gy + uy * a * (-1.0 if back else 1.0), h - b)

            facing = abs(dot3((uy, -ux, 0.0), VIEW)) / 0.7071
            if facing < 0.25:
                continue
            frame_line = Stroke(side, 1.0)
            frame_line.path([at(-w + 0.8, -tall + 0.8), at(w - 0.8, -tall + 0.8), at(w - 0.8, tall - 0.8), at(-w + 0.8, tall - 0.8)], 0.3, closed=True)
            frame_line.paint(rgb("#d8a830"), core=facing, add=False)
            if back:
                mark = Stroke(side, 1.0)
                mark.path([at(0.0, -3.6), at(2.2, 0.0), at(0.0, 3.6), at(-2.2, 0.0)], 0.35, closed=True)
                mark.paint(rgb("#ffd860"), core=0.8 * facing)
            else:
                card_symbol(index, at, side, facing)
            cx, cy = lifted(gx, gy, h)
            glow(side, cx, cy, 9.0, rgb("#a070ff"), 0.25)

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_arcana_star(frame, count):
    """90, pod postacia (srodek = stopy): siedmioramienna gwiazda w kregu. Lezy plasko - obraca ja warstwa."""
    t = Tex(112)
    c = 56.0
    fill(t, lambda x, y: 0.35 * clamp((34.0 - math.hypot(x - c, y - c)) / 6.0), (2, 2, 110, 110), rgb("#1a0a30"))
    lines = Stroke(t, 3.0)
    lines.ring(c, c, 32.0, 0.6)
    lines.ring(c, c, 28.0, 0.35)
    lines.path([polar(c, c, 28.0, -TAU / 4 + k * 3 * TAU / 7) for k in range(7)], 0.5, closed=True)
    lines.paint(rgb("#a070ff"), core=0.0, glow=3.0, gk=0.35)
    lines.paint(rgb("#ffd860"), core=0.85)
    for k in range(7):
        x, y = polar(c, c, 32.0, -TAU / 4 + k * TAU / 7)
        fill(t, sdf(sd_circle(x, y, 1.6)), (x - 3, y - 3, x + 3, y + 3), rgb("#fff0b0"))
    return t


# ==========================================================================
# 91 Hologram - holograficzny walec skanera wokol postaci: pionowe linie i poziome kregi
# (cyjan, przejrzyste), w gore i w dol jezdzi jasny pierscien skanu, czasem obraz drga
# (zaklocenie), obok unosza sie paski danych. Na ziemi wlasna tekstura: platforma projektora;
# wiazka radaru to osobna, plaska warstwa obracana przez klienta.
# ==========================================================================

HOLO_FRAMES, HOLO_R, HOLO_H = 40, 20.0, 44.0


def tex_hologram(frame, count):
    p = frame / count
    cyan, white = rgb("#3ae8ff"), rgb("#e8fdff")
    glitch = frame in (7, 8, 23, 31)

    def draw(front, behind):
        rng = random.Random(9191 + frame)
        shift = (rng.random() - 0.5) * 4.0 if glitch else 0.0
        scan = HOLO_H * (0.5 - 0.5 * math.cos(TAU * p))
        for side_near in (False, True):
            layer = front if side_near else behind
            grid = Stroke(layer, 2.0)
            for k in range(18):
                u = k * TAU / 18
                gx, gy = polar(BF, BF, HOLO_R, u)
                if near_side(gx, gy, BF, BF) != side_near:
                    continue
                a, b = lifted(gx, gy, 0.0, shift), lifted(gx, gy, HOLO_H, shift)
                grid.seg(a[0], a[1], b[0], b[1], 0.3, 0.3, 0.5, 0.1)
            for level in range(0, int(HOLO_H) + 1, 6):
                level_ring(grid, BF + shift * 0.5, BF - shift * 0.5, float(level), HOLO_R, 0.25, 0.35 * (1.0 - level / HOLO_H) + 0.12, side=side_near)
            grid.paint(cyan, core=0.6 if side_near else 0.35, glow=2.0, gk=0.25)
            band = Stroke(layer, 4.0)
            level_ring(band, BF, BF, scan, HOLO_R + 0.5, 0.7, 1.0, side=side_near)
            band.paint(cyan, core=0.9, glow=4.0, gk=0.55)
            band.paint(white, core=0.8, grow=-0.3)
        distance, top, box = solid([lifted(BF, BF, scan + d) + (HOLO_R, 0.0) for d in (-3.0, 0.0, 3.0)])
        fill(front, lambda x, y: 0.12 * clamp(0.5 - distance(x, y)), box, cyan, add=True)
        for k in range(5):                       # paski danych
            life = (p * 2 + k / 5.0) % 1.0
            gx, gy = polar(BF, BF, HOLO_R + 6.0, 0.4 + k * 0.5)
            x, y = lifted(gx, gy, 8.0 + 30.0 * life)
            side = front if near_side(gx, gy, BF, BF) else behind
            for row in range(3):
                width = 2.0 + 4.0 * ((k * 7 + row * 3 + frame // 4) % 5) / 4.0
                bar = Stroke(side, 1.0)
                bar.seg(x + SIDE[0] * 0.0 - UP[0] * row * 1.6, y + SIDE[1] * 0.0 - UP[1] * row * 1.6,
                        x + SIDE[0] * width - UP[0] * row * 1.6, y + SIDE[1] * width - UP[1] * row * 1.6, 0.4)
                bar.paint(cyan, core=0.8 * math.sin(math.pi * life), glow=1.0, gk=0.3)

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_holo_pad(frame, count):
    """91, pod postacia (srodek = stopy): platforma projektora - segmentowany pierscien i swiatla."""
    t = Tex(112)
    c = 56.0
    fill(t, sdf(sd_circle(c, c, HOLO_R + 4.0)), (2, 2, 110, 110), lambda x, y: mix(rgb("#14202a"), rgb("#2a3a48"), clamp(math.hypot(x - c, y - c) / 24.0)), 0.6)
    ring = Stroke(t, 3.0)
    for k in range(12):
        a0 = k * TAU / 12 + 0.05
        ring.path([polar(c, c, HOLO_R + 2.0, a0 + j * 0.04) for j in range(11)], 0.9)
    ring.ring(c, c, HOLO_R - 3.0, 0.3)
    ring.ring(c, c, 8.0, 0.3)
    ring.paint(rgb("#3ae8ff"), core=0.75, glow=3.0, gk=0.3)
    for k in range(12):
        x, y = polar(c, c, HOLO_R + 6.0, k * TAU / 12 + TAU / 24)
        glow(t, x, y, 2.5, rgb("#3ae8ff"), 0.7)
    return t


def tex_holo_sweep(frame, count):
    """91, plaska wiazka radaru od stop (srodek tekstury) - kreci ja warstwa."""
    t = Tex(64)
    c = 32.0

    def beam(x, y):
        radius = math.hypot(x - c, y - c)
        if radius > HOLO_R + 3.0 or radius < 2.0:
            return 0.0
        angle = math.atan2(y - c, x - c) % TAU
        return 0.45 * clamp(1.0 - angle / 1.2) ** 2 * clamp((HOLO_R + 3.0 - radius) / 3.0)

    fill(t, beam, (2, 2, 62, 62), rgb("#3ae8ff"), add=True)
    line = Stroke(t, 2.0)
    line.seg(c, c, c + HOLO_R + 2.0, c, 0.4)
    line.paint(rgb("#e8fdff"), core=0.8, glow=2.0, gk=0.4)
    return t


# ==========================================================================
# 92 Fireworks - z rurek wokol postaci startuja rakiety (smuga iskier w gore po przekatnej),
# na wysokosci wybuchaja kula iskier (kierunki na sferze w 3D, z grawitacja), iskry gasna
# migoczac. Cztery rakiety w petli, kazda w innym kolorze. Na ziemi wlasna tekstura: rurki
# wyrzutni i konfetti.
# ==========================================================================

FIREWORK_FRAMES = 48
FIREWORKS = ((0.0, 0.9, 52.0, 0.02), (0.25, 2.6, 60.0, 0.55), (0.5, 4.1, 48.0, 0.33), (0.75, 5.5, 56.0, 0.8))


def firework_base(angle):
    return polar(BF, BF, 26.0, angle)


def tex_fireworks(frame, count):
    p = frame / count

    def draw(front, behind):
        for moment, angle, peak, tint in FIREWORKS:
            life = (p - moment) % 1.0
            gx, gy = firework_base(angle)
            bx, by = gx + (BF - gx) * 0.25, gy + (BF - gy) * 0.25       # rakieta leci lekko ku srodkowi
            tone = hue(tint)
            if life < 0.18:
                q = life / 0.18
                h = peak * (1.0 - (1.0 - q) ** 2)
                rx, ry = gx + (bx - gx) * q, gy + (by - gy) * q
                side = front if near_side(rx, ry, BF, BF) else behind
                head = lifted(rx, ry, h)
                tail = lifted(gx + (bx - gx) * max(0.0, q - 0.25), gy + (by - gy) * max(0.0, q - 0.25), peak * (1.0 - (1.0 - max(0.0, q - 0.25)) ** 2))
                trail = Stroke(side, 3.0)
                trail.seg(head[0], head[1], tail[0], tail[1], 0.9, 0.2, 1.0, 0.0)
                trail.paint(rgb("#ffd890"), core=0.9, glow=3.0, gk=0.4)
                glow(side, head[0], head[1], 4.0, rgb("#ffffff"), 0.9)
                if q < 0.2:
                    glow(behind, gx, gy, 8.0, rgb("#ffb050"), 1.0 - q / 0.2)
            elif life < 0.7:
                q = (life - 0.18) / 0.52
                rng = random.Random(int(angle * 1000))
                for k in range(34):
                    u, v = rng.random() * TAU, math.acos(2.0 * rng.random() - 1.0)
                    speed = 16.0 + rng.random() * 6.0
                    reach = speed * (1.0 - (1.0 - q) ** 2.2)
                    dx, dy, dh = math.sin(v) * math.cos(u), math.sin(v) * math.sin(u), math.cos(v)
                    sx, sy = bx + dx * reach, by + dy * reach
                    sh = peak + dh * reach - 14.0 * q * q
                    if sh < 0.0:
                        continue
                    twinkle = 1.0 if q < 0.6 else (0.4 + 0.6 * ((k + frame) % 2))
                    power = (1.0 - q) ** 0.7 * twinkle
                    side = front if near_side(sx, sy, BF, BF) else behind
                    x, y = lifted(sx, sy, sh)
                    back = reach - 3.5 if q < 0.5 else reach - 1.5
                    px, py = lifted(bx + dx * back, by + dy * back, peak + dh * back - 14.0 * q * q)
                    spark = Stroke(side, 2.0)
                    spark.seg(x, y, px, py, 0.6, 0.15, power, 0.0)
                    spark.paint(tone, core=0.9, glow=2.0, gk=0.45)
                    glow(side, x, y, 1.6, rgb("#ffffff"), 0.8 * power)
                if q < 0.15:
                    centre = lifted(bx, by, peak)
                    glow(front if near_side(bx, by, BF, BF) else behind, centre[0], centre[1], 18.0, tone, 0.6 * (1.0 - q / 0.15))

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_firework_tubes(frame, count):
    """92, pod postacia (srodek = stopy): rurki wyrzutni i konfetti."""
    t = Tex(112)
    c = 56.0
    rng = random.Random(9292)
    for _ in range(70):
        x, y = polar(c, c, 8.0 + rng.random() * 34.0, rng.random() * TAU)
        tilt = rng.random() * TAU
        piece = [polar(x, y, 1.1, tilt + k * TAU / 4) for k in range(4)]
        piece = [piece[0], polar(x, y, 0.5, tilt + TAU / 4), piece[2], polar(x, y, 0.5, tilt + 3 * TAU / 4)]
        fill(t, sdf(sd_polygon(piece)), bounds(piece, 2), hue(rng.random()), 0.9)
    for _, angle, _, tint in FIREWORKS:
        gx, gy = polar(c, c, 26.0, angle)
        cylinder(t, gx, gy, 0.0, 4.0, 1.8, mix(hue(tint), rgb("#000000"), 0.5), hue(tint), cap=rgb("#1a1a1a"), outline=rgb("#101010"))
    return t


# ==========================================================================
# 93 Kraken - spod postaci rozlewa sie czarna woda, z ktorej wyrastaja cztery macki: kazda to
# zwezajaca sie rura, ktora zakreca w pionowej plaszczyznie (koniec zwija sie nad postacia albo
# na zewnatrz) i faluje; po wewnetrznej stronie ssawki. U nasady piana. Na ziemi wlasna
# tekstura: otchlan wody; wir na niej to osobna, plaska warstwa obracana przez klienta.
# ==========================================================================

KRAKEN_FRAMES = 32
KRAKEN_ARMS = ((0.5, 1.0), (2.0, -1.0), (3.6, 1.0), (5.1, -1.0))


def kraken_arm(angle, curl, p, index, steps=28):
    gx, gy = polar(BF, BF, 22.0, angle)
    inward = ((BF - gx) / 22.0, (BF - gy) / 22.0)
    phase = TAU * p + index * 1.7
    x, y, h = gx, gy, 0.0
    points = [(x, y, h, 3.4)]
    length = 38.0
    for step in range(1, steps + 1):
        s = step / steps
        bend = curl * (s ** 1.8) * (3.6 + 0.8 * math.sin(phase))
        sway = 0.25 * math.sin(phase * 1.0 + s * 4.0)
        dh = math.cos(bend) * length / steps
        dr = math.sin(bend) * length / steps
        x += inward[0] * dr - inward[1] * sway
        y += inward[1] * dr + inward[0] * sway
        h += dh
        points.append((x, y, h, 3.4 * (1.0 - 0.8 * s)))
    return points


def tex_kraken(frame, count):
    p = frame / count

    def draw(front, behind):
        arms = []
        for index, (angle, curl) in enumerate(KRAKEN_ARMS):
            points = kraken_arm(angle, curl, p, index)
            arms.append((depth_key(points[0][0], points[0][1]), points, index))
        for _, points, index in sorted(arms):
            gx, gy = points[0][0], points[0][1]
            side = front if near_side(gx, gy, BF, BF) else behind
            foam = Stroke(behind, 2.0)
            foam.ring(gx, gy, 5.5 + 1.0 * math.sin(TAU * (p * 2) + index), 0.8)
            foam.paint(rgb("#c8e8ff"), core=0.7, glow=2.0, gk=0.3)
            body = Stroke(side, 1.0)
            for a, b in zip(points, points[1:]):
                pa, pb = lifted(a[0], a[1], a[2]), lifted(b[0], b[1], b[2])
                body.seg(pa[0], pa[1], pb[0], pb[1], a[3], b[3])
            body.paint(rgb("#14061e"), core=1.0, grow=0.9, add=False)
            body.paint(rgb("#7a2a8a"), core=1.0, add=False)
            body.paint(rgb("#c060c0"), core=0.6, grow=-1.3, add=False)
            for k in range(2, len(points) - 2, 3):
                a, b = points[k], points[k + 1]
                pa, pb = lifted(a[0], a[1], a[2]), lifted(b[0], b[1], b[2])
                tx, ty = pb[0] - pa[0], pb[1] - pa[1]
                size = math.hypot(tx, ty) or 1.0
                nx, ny = -ty / size, tx / size
                if nx * SIDE[0] + ny * SIDE[1] < 0.0:
                    nx, ny = -nx, -ny
                sx, sy = pa[0] + nx * a[3] * 0.55, pa[1] + ny * a[3] * 0.55
                fill(side, sdf(sd_circle(sx, sy, 0.5 + 0.3 * a[3])), (sx - 3, sy - 3, sx + 3, sy + 3), rgb("#ffc8e8"))
                fill(side, sdf(sd_circle(sx, sy, 0.25 + 0.12 * a[3])), (sx - 2, sy - 2, sx + 2, sy + 2), rgb("#7a2a6a"))
            for k in range(3):
                life = (p * 2 + k / 3.0 + index * 0.21) % 1.0
                dx, dy = polar(gx, gy, 3.0 + 6.0 * life, k * 2.1 + index)
                x, y = lifted(dx, dy, 10.0 * life * (1.0 - life) * 3.0)
                glow(front if near_side(dx, dy, BF, BF) else behind, x, y, 1.8, rgb("#e8f8ff"), 0.8 * (1.0 - life))

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_kraken_abyss(frame, count):
    """93, pod postacia (srodek = stopy): czarna woda otchlani."""
    t = Tex(112)
    c = 56.0
    fill(t, sdf(sd_circle(c, c, 32.0)), (2, 2, 110, 110), lambda x, y: mix(rgb("#020812"), rgb("#0e3050"), clamp(math.hypot(x - c, y - c) / 32.0) ** 1.5), 0.85)
    edge = Stroke(t, 2.0)
    edge.path([polar(c, c, 32.0 + 1.0 * math.sin(9 * k * TAU / 90), k * TAU / 90) for k in range(90)], 0.7, closed=True)
    edge.paint(rgb("#8ac8e8"), core=0.6, glow=2.0, gk=0.3)
    return t


def tex_kraken_swirl(frame, count):
    """93: wir na wodzie otchlani (srodek = stopy). Lezy plasko - kreci go warstwa."""
    t = Tex(96)
    c = 48.0
    arms = Stroke(t, 2.0)
    for k in range(6):
        a0 = k * TAU / 6
        arms.path([polar(c, c, 6.0 + 24.0 * u / 16.0, a0 + u * 0.22) for u in range(17)], 0.5, 0.9, 0.8, 0.0)
    arms.paint(rgb("#3a8ab8"), core=0.55, glow=2.0, gk=0.25)
    return t


# ==========================================================================
# 94 Jackpot - obok postaci stoi skrzynia skarbow z otwartym wiekiem (bryly: skrzynia, wieko,
# zlote okucia), ze srodka bije zloty blask, a w gore tryska fontanna monet - lecacych lukiem
# i obracajacych sie (moneta zweza sie bokiem) - i kilku klejnotow. Na ziemi wlasna tekstura:
# rozsypane monety i klejnoty.
# ==========================================================================

JACKPOT_FRAMES = 32
CHEST_GROUND = polar(BF, BF, 19.0, 0.35 * math.pi)


def box_verts(cx, cy, along, across, h0, h1, a, b):
    verts = []
    for sa in (-a, a):
        for sb in (-b, b):
            for level in (h0, h1):
                verts.append((cx + along[0] * sa + across[0] * sb, cy + along[1] * sa + across[1] * sb, level))
    return verts


BOX_FACES = [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [1, 5, 7, 3], [0, 2, 6, 4]]


def tex_jackpot(frame, count):
    p = frame / count
    gold, light = rgb("#ffc830"), rgb("#fff4b0")
    cx, cy = CHEST_GROUND
    along, across = (0.7071, -0.7071), (0.7071, 0.7071)

    def coin(t, x, y, spin, power):
        width = abs(math.cos(spin))
        pts = [(x + SIDE[0] * 2.2 * width * math.cos(a) + UP[0] * 2.2 * math.sin(a), y + SIDE[1] * 2.2 * width * math.cos(a) + UP[1] * 2.2 * math.sin(a))
               for a in [k * TAU / 12 for k in range(12)]]
        fill(t, sdf(lambda px, py, s=sd_polygon(pts): s(px, py) - 0.5), bounds(pts, 2), rgb("#6a4a04"), power)
        fill(t, sdf(sd_polygon(pts)), bounds(pts, 2), mix(gold, light, 0.5 + 0.5 * math.sin(spin * 2)), power)

    def draw(front, behind):
        glow(behind, cx, cy, 16.0, rgb("#ffc040"), 0.4)
        wood = lambda shade, i, back: mix(rgb("#3a1a08"), rgb("#9a5a24"), 0.2 + 0.8 * shade)
        poly3(front, box_verts(cx, cy, along, across, 0.0, 7.0, 6.5, 4.2), BOX_FACES, wood, outline=rgb("#140804"))
        bands = Stroke(front, 1.0)
        for sa in (-4.0, 4.0):
            a = lifted(cx + along[0] * sa + across[0] * 4.2, cy + along[1] * sa + across[1] * 4.2, 0.0)
            b = lifted(cx + along[0] * sa + across[0] * 4.2, cy + along[1] * sa + across[1] * 4.2, 7.0)
            bands.seg(a[0], a[1], b[0], b[1], 0.7)
        bands.paint(rgb("#3a2804"), core=1.0, grow=0.5, add=False)
        bands.paint(gold, core=1.0, add=False)
        top = lifted(cx, cy, 7.2)
        fill(front, sdf(sd_circle(top[0], top[1], 4.0)), (top[0] - 6, top[1] - 6, top[0] + 6, top[1] + 6), light, 0.9)
        glow(front, top[0], top[1], 14.0, rgb("#ffd040"), 0.55 + 0.15 * math.sin(TAU * p * 2))
        hinge = -4.2
        lid = []
        for sa in (-6.5, 6.5):
            for k in range(2):
                tilt = math.radians(-70.0 if k else -10.0)
                lid.append((cx + along[0] * sa + across[0] * (hinge + 8.4 * math.cos(math.radians(100))) * (1 if k else 0) + across[0] * hinge * (0 if k else 1),
                            cy + along[1] * sa + across[1] * (hinge + 8.4 * math.cos(math.radians(100))) * (1 if k else 0) + across[1] * hinge * (0 if k else 1),
                            7.0 + (8.4 * math.sin(math.radians(100)) if k else 0.0)))
        poly3(behind, [lid[0], lid[2], lid[3], lid[1]], [[0, 1, 2, 3]], wood, double=True, outline=rgb("#140804"))
        rng = random.Random(9494)
        items = []
        for k in range(16):
            phase, heading, reach = rng.random(), rng.random() * TAU, 10.0 + rng.random() * 18.0
            life = (p * 2 + phase) % 1.0
            gx, gy = polar(cx, cy, reach * life, heading)
            h = 7.0 + 4.0 * 22.0 * life * (1.0 - life) - 8.0 * life
            if h < 0.0:
                continue
            items.append((depth_key(gx, gy), gx, gy, h, life, k, phase))
        for _, gx, gy, h, life, k, phase in sorted(items):
            side = front if near_side(gx, gy, BF, BF) else behind
            x, y = lifted(gx, gy, h)
            power = min(1.0, life * 8.0) * min(1.0, (1.0 - life) * 6.0)
            if k % 6 == 5:
                gem = [polar(x, y, 2.2, TAU * (life + phase) + j * TAU / 4) for j in range(4)]
                fill(side, sdf(sd_polygon(gem)), bounds(gem, 2), hue(phase), power)
                sparkle(side, x, y, 3.0, rgb("#ffffff"), power * 0.8)
            else:
                coin(side, x, y, TAU * (life * 3 + phase), power)

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_jackpot_hoard(frame, count):
    """94, pod postacia (srodek = stopy): rozsypane monety i klejnoty."""
    t = Tex(112)
    c = 56.0
    rng = random.Random(9495)
    for k in range(48):
        x, y = polar(c, c, 10.0 + rng.random() * 30.0, rng.random() * TAU)
        if k % 8 == 0:
            gem = [polar(x, y, 1.8, rng.random() + j * TAU / 4) for j in range(4)]
            fill(t, sdf(sd_polygon(gem)), bounds(gem, 2), hue(rng.random()))
        else:
            fill(t, sdf(sd_circle(x, y, 2.0)), (x - 3, y - 3, x + 3, y + 3), rgb("#6a4a04"))
            fill(t, sdf(sd_circle(x - 0.2, y - 0.2, 1.5)), (x - 3, y - 3, x + 3, y + 3), rgb("#ffc830"))
            fill(t, sdf(sd_circle(x - 0.6, y - 0.6, 0.5)), (x - 2, y - 2, x + 2, y + 2), rgb("#fff4b0"))
    return t


# ==========================================================================
# 95 Balloon Garden - kolorowe baloniki przywiazane sznurkami do palikow wokol postaci:
# balon to elipsoida (polysk od strony swiatla, supelek u dolu), sznurek faluje od palika
# do supelka, balony kolysza sie i podskakuja. Na ziemi wlasna tekstura: paliki, wstazki i konfetti.
# ==========================================================================

BALLOON_FRAMES = 32
BALLOONS = tuple((0.4 + k * TAU / 7, 20.0 + (k % 3) * 4.0, 28.0 + (k * 5 % 4) * 4.0, k / 7.0) for k in range(7))


def tex_balloons(frame, count):
    p = frame / count

    def draw(front, behind):
        items = []
        for index, (angle, radius, height, tint) in enumerate(BALLOONS):
            gx, gy = polar(BF, BF, radius, angle)
            sway = 3.0 * math.sin(TAU * (p + index * 0.17))
            bx, by = polar(BF, BF, radius + 2.0, angle + sway / radius)
            h = height + 2.0 * math.sin(TAU * (2 * p + index * 0.3))
            items.append((depth_key(bx, by), gx, gy, bx, by, h, tint, index))
        for _, gx, gy, bx, by, h, tint, index in sorted(items):
            side = front if near_side(bx, by, BF, BF) else behind
            string = Stroke(side, 0.5)
            previous = None
            for k in range(13):
                s = k / 12.0
                x, y = lifted(gx + (bx - gx) * s, gy + (by - gy) * s, (h - 5.0) * s, 1.2 * math.sin(TAU * (s * 1.5 + p * 2 + index)))
                if previous:
                    string.seg(previous[0], previous[1], x, y, 0.3)
                previous = (x, y)
            string.paint(rgb("#e8e8f0"), core=0.85, add=False)
            tone = hue(tint)
            distance, top, box = spheroid(bx, by, h, 4.4, 5.4)
            fill(side, sdf(lambda x, y: distance(x, y) - 0.7), box, mix(tone, rgb("#000000"), 0.65))
            fill(side, sdf(distance), box, lambda x, y: mix(mix(tone, rgb("#000000"), 0.35), tone, clamp(0.3 + 0.8 * top(x, y) + 0.2 * across_axis(x, y, bx, by) / 4.4)))
            hx, hy = lifted(bx - 1.6, by - 1.6, h + 2.2)
            fill(side, sdf(sd_circle(hx, hy, 1.1)), (hx - 3, hy - 3, hx + 3, hy + 3), rgb("#ffffff"), 0.75)
            kx, ky = lifted(bx, by, h - 5.6)
            knot = [(kx, ky - 0.8), (kx + 1.0, ky + 0.8), (kx - 1.0, ky + 0.8)]
            fill(side, sdf(sd_polygon(knot)), bounds(knot, 2), mix(tone, rgb("#000000"), 0.3))

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_balloon_pegs(frame, count):
    """95, pod postacia (srodek = stopy): paliki, wstazki, konfetti."""
    t = Tex(112)
    c = 56.0
    rng = random.Random(9595)
    for _ in range(40):
        x, y = polar(c, c, 8.0 + rng.random() * 32.0, rng.random() * TAU)
        fill(t, sdf(sd_circle(x, y, 0.8)), (x - 2, y - 2, x + 2, y + 2), hue(rng.random()), 0.9)
    ribbon = Stroke(t, 0.5)
    for k in range(5):
        x, y = polar(c, c, 14.0 + rng.random() * 24.0, rng.random() * TAU)
        ribbon.path([(x + j * 1.2, y + 1.6 * math.sin(j * 1.2 + k)) for j in range(9)], 0.4)
    ribbon.paint(rgb("#ff7ab8"), core=0.85, add=False)
    for angle, radius, height, tint in BALLOONS:
        gx, gy = polar(c, c, radius, angle)
        cylinder(t, gx, gy, 0.0, 3.0, 0.9, rgb("#5a3a1a"), rgb("#a87a44"), cap=rgb("#c89a5a"), outline=rgb("#1a0c04"))
    return t


# ==========================================================================
# 96 Braziers - cztery zelazne kosze na trojnogach wokol postaci; w kazdym zar i wysoki ogien
# (jezyki stoja po przekatnej), iskry i dym unosza sie w gore, pod koszem swiatlo na ziemi.
# Kosze stoja - statyczne tekstury za / przed postacia; ogien w trzeciej. Na ziemi wlasna
# tekstura: brazowe slonce z promieniami na ciemnej posadzce.
# ==========================================================================

BRAZIER_FRAMES, BRAZIER_R, BRAZIER_TOP = 20, 27.0, 12.0
BRAZIER_ANGLES = tuple(0.2 + k * TAU / 4 for k in range(4))


def brazier_base(index):
    return polar(BF, BF, BRAZIER_R, BRAZIER_ANGLES[index])


def draw_brazier(t, gx, gy):
    iron = rgb("#0c0c10")
    legs = Stroke(t, 0.5)
    for k in range(3):
        fx, fy = polar(gx, gy, 5.2, 0.4 + k * TAU / 3)
        a, b = lifted(fx, fy, 0.0), lifted(gx + (fx - gx) * 0.5, gy + (fy - gy) * 0.5, 9.5)
        legs.seg(a[0], a[1], b[0], b[1], 0.95)
    legs.paint(iron, core=1.0, grow=0.5, add=False)
    legs.paint(rgb("#6a6a78"), core=1.0, add=False)
    circles = []
    for step in range(9):
        h = 8.5 + 3.5 * step / 8.0
        x, y = lifted(gx, gy, h)
        circles.append((x, y, 2.4 + 4.6 * math.sqrt(step / 8.0), step / 8.0))
    distance, top, box = solid(circles)
    fill(t, sdf(lambda x, y: distance(x, y) - 0.8), box, iron)
    fill(t, sdf(distance), box, lambda x, y: mix(rgb("#1a1a20"), rgb("#6a6a78"), clamp(0.5 + 0.5 * across_axis(x, y, gx, gy) / 5.6)))
    rx, ry = lifted(gx, gy, BRAZIER_TOP)
    fill(t, sdf(sd_circle(rx, ry, 5.8)), (rx - 8, ry - 8, rx + 8, ry + 8), lambda x, y: mix(rgb("#ffb040"), rgb("#a02008"), clamp(math.hypot(x - rx, y - ry) / 5.8)))
    rim = Stroke(t, 0.5)
    rim.ring(rx, ry, 6.7, 0.8)
    rim.paint(rgb("#2a2a32"), core=1.0, add=False)


def braziers_static(front):
    t = Tex(BIG_SIZE)
    for index in sorted(range(4), key=lambda i: depth_key(*brazier_base(i))):
        gx, gy = brazier_base(index)
        if near_side(gx, gy, BF, BF) == front:
            draw_brazier(t, gx, gy)
    return t


def tex_braziers_back(frame, count):
    return braziers_static(False)


def tex_braziers_front(frame, count):
    return braziers_static(True)


def tex_brazier_fire(frame, count):
    p = frame / count

    def draw(front, behind):
        for index in range(4):
            gx, gy = brazier_base(index)
            side = front if near_side(gx, gy, BF, BF) else behind
            glow(behind, gx, gy, 14.0, rgb("#ff8a30"), 0.35)
            rng = random.Random(9696 + index)
            outer, hot = Stroke(side, 5.0), Stroke(side, 1.0)
            for k in range(7):
                angle = k * TAU / 7 + rng.random() * 0.3
                fx, fy = polar(gx, gy, 2.2 * rng.random() + 0.4, angle)
                tall = (9.0 + rng.random() * 7.0) * (0.8 + 0.25 * math.sin(TAU * (p * 2 + rng.random())))
                points = []
                for step in range(9):
                    q = step / 8.0
                    points.append(lifted(fx, fy, BRAZIER_TOP + tall * q, 1.8 * q * math.sin(TAU * (1.3 * q - 2 * p + k * 0.4))))
                outer.path(points, 1.7, 0.2)
                hot.path(points[:5], 0.8, 0.1)
            outer.paint(rgb("#e01c08"), core=0.0, glow=5.0, gk=0.55, grow=0.4)
            outer.paint(rgb("#f04a0c"), core=0.95, grow=0.3, add=False)
            outer.paint(rgb("#ffa020"), core=1.0, grow=-0.6, add=False)
            hot.paint(rgb("#fff0a0"), core=1.0, add=False)
            for k in range(4):
                life = (p * 2 + k / 4.0 + index * 0.13) % 1.0
                x, y = lifted(gx + (rng.random() - 0.5) * 4.0, gy + (rng.random() - 0.5) * 4.0, BRAZIER_TOP + 6.0 + 26.0 * life, 3.0 * math.sin(TAU * (life + k)))
                glow(side, x, y, 1.8, rgb("#ffd080"), 0.9 * (1.0 - life))
            life = (p + index * 0.25) % 1.0
            x, y = lifted(gx, gy, BRAZIER_TOP + 16.0 + 20.0 * life, 3.0 * life)
            puff(side, x, y, 3.0 + 4.0 * life, rgb("#3a3430"), 0.3 * math.sin(math.pi * life))

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_brazier_floor(frame, count):
    """96, pod postacia (srodek = stopy): ciemna posadzka z brazowym sloncem."""
    t = Tex(112)
    c = 56.0
    fill(t, sdf(sd_circle(c, c, 34.0)), (2, 2, 110, 110), lambda x, y: mix(rgb("#141210"), rgb("#2a2622"), clamp(math.hypot(x - c, y - c) / 34.0)), 0.6)
    sun = Stroke(t, 2.0)
    sun.ring(c, c, 12.0, 0.8)
    sun.ring(c, c, 33.0, 0.6)
    for k in range(16):
        a = k * TAU / 16
        sun.seg(*polar(c, c, 14.0, a), *polar(c, c, 30.0 if k % 2 == 0 else 24.0, a), 1.1 if k % 2 == 0 else 0.6, 0.2)
    sun.paint(rgb("#1a0e04"), core=0.9, grow=0.5, add=False)
    sun.paint(rgb("#c88a3a"), core=0.9, glow=2.0, gk=0.2)
    return t


# ==========================================================================
# 97 Prism - obok postaci unosi sie krysztalowy osmioscian (prawdziwe sciany, obraca sie wokol
# pionowej osi) i rozszczepia swiatlo: szesc barwnych promieni schodzi z niego na ziemie
# wachlarzem, ktory obraca sie razem z krysztalem; na ziemi plamy barw. Na ziemi wlasna
# tekstura: teczowy krag (lezy plasko, wolno sie obraca).
# ==========================================================================

PRISM_FRAMES = 40
PRISM_GROUND = polar(BF, BF, 15.0, 0.25 * math.pi)
PRISM_H, PRISM_SIZE = 25.0, 9.0


def tex_prism(frame, count):
    p = frame / count
    gx, gy = PRISM_GROUND

    def draw(front, behind):
        spin = TAU * p / 4.0                      # osmioscian ma symetrie 1/4 obrotu
        h = PRISM_H + 1.5 * math.sin(TAU * p * 2)
        for k in range(6):
            angle = spin * 4.0 + k * 0.32 + 0.3
            ex, ey = polar(BF, BF, 30.0, angle)
            side = front if near_side(ex, ey, BF, BF) else behind
            top = lifted(gx, gy, h)
            end = lifted(ex, ey, 0.0)
            beam = Stroke(side, 3.0)
            beam.seg(top[0], top[1], end[0], end[1], 0.4, 1.4, 0.9, 0.5)
            beam.paint(hue(k / 6.0 * 0.83), core=0.55, glow=3.0, gk=0.35)
            glow(behind, ex, ey, 6.0, hue(k / 6.0 * 0.83), 0.6)
        verts = [(gx + PRISM_SIZE * 0.75 * math.cos(spin + k * TAU / 4), gy + PRISM_SIZE * 0.75 * math.sin(spin + k * TAU / 4), h) for k in range(4)]
        verts += [(gx, gy, h + PRISM_SIZE), (gx, gy, h - PRISM_SIZE)]
        faces = [[k, (k + 1) % 4, 4] for k in range(4)] + [[k, (k + 1) % 4, 5] for k in range(4)]
        glow(front, *lifted(gx, gy, h), 14.0, rgb("#d8f0ff"), 0.4)
        poly3(front, verts, faces, lambda shade, i, back: mix(hue(i / 8.0 + p), rgb("#ffffff"), 0.55 + 0.4 * shade),
              outline=rgb("#2a3a5a"), edge=0.6, alpha=0.92)
        edges = Stroke(front, 1.0)
        for a, b in ((0, 4), (1, 4), (2, 4), (3, 4), (0, 1), (1, 2), (2, 3), (3, 0)):
            pa, pb = lifted(*verts[a]), lifted(*verts[b])
            edges.seg(pa[0], pa[1], pb[0], pb[1], 0.25)
        edges.paint(rgb("#ffffff"), core=0.6)
        sx, sy = lifted(gx, gy, h + PRISM_SIZE * 0.4)
        sparkle(front, sx, sy, 3.0 + 2.0 * math.sin(TAU * p * 3), rgb("#ffffff"), 0.9)
        puff(behind, gx, gy, 5.0, rgb("#000000"), 0.25)

    return layered(BIG_SIZE, (BC, BC), draw)


def tex_prism_ring(frame, count):
    """97, pod postacia (srodek = stopy): teczowy krag. Lezy plasko - obraca go warstwa."""
    t = Tex(112)
    c = 56.0

    def tone(x, y):
        return hue(math.atan2(y - c, x - c) / TAU)

    fill(t, lambda x, y: 0.4 * math.exp(-((math.hypot(x - c, y - c) - 30.0) / 2.6) ** 2), (2, 2, 110, 110), tone, add=True)
    fill(t, lambda x, y: 0.15 * math.exp(-((math.hypot(x - c, y - c) - 24.0) / 1.5) ** 2), (2, 2, 110, 110), tone, add=True)
    return t


# nazwa pliku -> (funkcja, liczba klatek, czas klatki w ms). 1 klatka = zwykly PNG.
# ==========================================================================
# 98 Blood Rage - runa aury Blood Rage (Marauder). Krople krwi odrywaja sie od ziemi i spirala ida
# w gore wokol postaci, z ziemi strzelaja czerwone jezyki, poswiata bije jak serce (dwa uderzenia
# na petle). Na ziemi wlasna tekstura: pierscien ze szponami i klami, krecony przez klienta.
# ==========================================================================

RAGE_FRAMES = 40


def tex_rage_sigil(frame, count):
    """98, pod postacia (srodek = stopy): krwawy pierscien ze szponami do srodka."""
    t = Tex(112)
    c = 56.0
    fill(t, sdf(sd_circle(c, c, 33.0)), (2, 2, 110, 110),
         lambda x, y: mix(rgb("#2a0406"), rgb("#7a0c12"), clamp(math.hypot(x - c, y - c) / 33.0) ** 1.5), 0.5)
    lines = Stroke(t, 2.5)
    lines.ring(c, c, 33.0, 1.1)
    lines.ring(c, c, 25.0, 0.35, 0.7)
    for k in range(8):                           # szpony: luk od pierscienia do srodka, coraz cienszy
        angle = k * TAU / 8
        claw = bezier(polar(c, c, 33.0, angle), polar(c, c, 27.0, angle + 0.42), polar(c, c, 15.0, angle + 0.5), 10)
        for index in range(len(claw) - 1):
            u0, u1 = index / (len(claw) - 1.0), (index + 1) / (len(claw) - 1.0)
            lines.seg(*claw[index], *claw[index + 1], 1.7 * (1.0 - u0) + 0.2, 1.7 * (1.0 - u1) + 0.2)
        tick = angle + TAU / 16                  # krotka kreska miedzy szponami
        lines.seg(*polar(c, c, 29.0, tick), *polar(c, c, 33.0, tick), 0.5)
    lines.paint(rgb("#1a0002"), core=0.9, grow=0.6, add=False)
    lines.paint(rgb("#ff2a30"), core=0.95, glow=2.5, gk=0.3)
    for k in range(4):                           # kly na wewnetrznym pierscieniu
        angle = TAU / 16 + k * TAU / 4
        tip, base = polar(c, c, 17.0, angle), polar(c, c, 25.0, angle)
        side = (math.cos(angle + TAU / 4) * 2.2, math.sin(angle + TAU / 4) * 2.2)
        fang = [tip, (base[0] + side[0], base[1] + side[1]), (base[0] - side[0], base[1] - side[1])]
        fill(t, sdf(lambda x, y, fang=fang: sd_polygon(fang)(x, y) - 0.7), bounds(fang, 3), rgb("#1a0002"))
        fill(t, sdf(sd_polygon(fang)), bounds(fang, 2), rgb("#ffb0a0"))
    return t


def tex_blood_rage(frame, count):
    p = frame / count
    dark, blood, hot = rgb("#2a0004"), rgb("#ff1c2c"), rgb("#ff6a3a")

    def draw(front, behind):
        beat = max(0.0, math.sin(TAU * p * 2)) ** 6
        glow(behind, BF, BF, 30.0 + 5.0 * beat, rgb("#ff1020"), 0.22 + 0.3 * beat)
        strokes = {True: (Stroke(front, 3.0), Stroke(front, 3.0)), False: (Stroke(behind, 3.0), Stroke(behind, 3.0))}
        for index in range(10):                  # jezyki przy ziemi
            angle = TAU * index / 10 + 0.3
            gx, gy = polar(BF, BF, 29.0, angle)
            height = 5.0 + 4.0 * math.sin(TAU * (p * 2 + index * 0.37)) ** 2
            sway = 1.5 * math.sin(TAU * (p + index * 0.21))
            tongues = strokes[near_side(gx, gy, BF, BF)][1]
            tongues.seg(gx, gy, *lifted(gx, gy, height, sway), 1.3, 0.1, 0.9, 0.4)
        for index in range(12):                  # krople: w gore po spirali, zweza sie ku ogonowi
            u = (p + index * 7 / 12.0) % 1.0
            angle = TAU * index / 12 + TAU * 0.35 * u
            gx, gy = polar(BF, BF, 25.0 - 7.0 * u, angle)
            height = 2.0 + 38.0 * u
            k = math.sin(math.pi * u) ** 0.6
            near = near_side(gx, gy, BF, BF)
            hx, hy = lifted(gx, gy, height)
            strokes[near][0].seg(hx, hy, *lifted(gx, gy, max(0.0, height - 8.0)), 1.7, 0.15, k, k * 0.5)
            if u > 0.82:
                sparkle(front if near else behind, hx, hy, 4.0, rgb("#ffd0c0"), math.sin(math.pi * (u - 0.82) / 0.18))
        for drops, tongues in strokes.values():
            tongues.paint(hot, core=0.9, glow=2.5, gk=0.3)
            drops.paint(dark, core=0.9, grow=0.7, add=False)
            drops.paint(blood, core=1.0, glow=2.5, gk=0.35)

    return layered(BIG_SIZE, (BC, BC), draw)


TEXTURES = {
    "ripple-rings": (tex_ripple_rings, 16, 90),
    "storm-arcs": (tex_storm_arcs, 10, 70),
    "storm-sparks": (tex_storm_sparks, 8, 70),
    "fissure-cracks": (tex_fissure_cracks, 1, 0),
    "ember-rise": (tex_ember_rise, 20, 80),
    "frost-flake": (tex_frost_flake, 1, 0),
    "frost-glints": (tex_frost_glints, 14, 110),
    "gear-large": (tex_gear_large, 1, 0),
    "gear-small": (tex_gear_small, 1, 0),
    "vine-wreath": (tex_vine_wreath, 1, 0),
    "petal-drift": (tex_petal_drift, 24, 100),
    "blood-crescents": (tex_blood_crescents, 1, 0),
    "blood-pulse": (tex_blood_pulse, 14, 80),
    "consecration": (tex_consecration, 16, 90),
    "tendrils": (tex_tendrils, 20, 80),
    "orrery-rings": (tex_orrery_rings, 1, 0),
    "orrery-planets": (tex_orrery_planets, 28, 75),
    "blade-ring": (tex_blade_ring, 1, 0),
    "blade-daggers": (tex_blade_daggers, 1, 0),
    "honeycomb": (tex_honeycomb, 18, 90),
    "constellation": (tex_constellation, 16, 110),
    "gale-inner": (tex_gale_inner, 1, 0),
    "gale-mid": (tex_gale_mid, 1, 0),
    "gale-outer": (tex_gale_outer, 1, 0),
    "gale-mid-bare": (tex_gale_mid_bare, 1, 0),
    "gale-outer-bare": (tex_gale_outer_bare, 1, 0),
    "circuit": (tex_circuit, 20, 70),
    "wraithfire-back": (tex_wraithfire_back, 12, 80),
    "wraithfire-front": (tex_wraithfire_front, 12, 80),
    "chains": (tex_chains, 16, 80),
    "ouroboros": (tex_ouroboros, 1, 0),
    "yinyang": (tex_yinyang, 1, 0),
    "compass-rose": (tex_compass_rose, 1, 0),
    "compass-needle": (tex_compass_needle, 20, 80),
    "web": (tex_web, 16, 100),
    "lotus": (tex_lotus, 16, 100),
    "mirror-shards": (tex_mirror, 16, 90),
    "eclipse": (tex_eclipse, 14, 90),
    "fortune-wheel": (tex_fortune_wheel, 1, 0),
    "fortune-pointer": (tex_fortune_pointer, 1, 0),
    "bone-circle": (tex_bone_circle, 1, 0),
    "heart-floor": (tex_heart_floor, 1, 0),
    "hearts-rise": (tex_hearts_rise, 20, 90),
    "coins": (tex_coins, 16, 80),
    "watchers": (tex_watchers, 24, 90),
    "resonance": (tex_resonance, 16, 70),
    "mana-bubble": (tex_bubble, 16, 90),
    "spires-back": (tex_spires_back, 1, 0),
    "spires-front": (tex_spires_front, 1, 0),
    "spire-glints": (tex_spire_glints, 12, 100),
    "ravens": (tex_ravens, 16, 70),
    "fireflies": (tex_fireflies, 24, 90),
    "infinity": (tex_infinity, 20, 70),
    "reticle": (tex_reticle, 16, 80),
    "ritual-floor": (tex_ritual_floor, 1, 0),
    "ritual-flames": (tex_ritual_flames, 10, 80),
    "cyclone-back": (tex_cyclone_back, 12, 60),
    "cyclone-front": (tex_cyclone_front, 12, 60),
    "halo-ring": (tex_halo_ring, 16, 80),
    "halo-light": (tex_halo_light, 1, 0),
    "halo-motes": (tex_halo_motes, 16, 90),
    "firering-back": (tex_firering_back, 10, 80),
    "firering-front": (tex_firering_front, 10, 80),
    "icecage-back": (tex_icecage_back, 1, 0),
    "icecage-front": (tex_icecage_front, 1, 0),
    "icecage-glints": (tex_icecage_glints, 12, 110),
    "helix": (tex_helix, 16, 70),
    "ascension": (tex_ascension, 16, 80),
    "thunderstrike": (tex_thunderstrike, 12, 70),
    "raincloud": (tex_raincloud, 20, 80),
    "damocles": (tex_damocles, 16, 90),
    "geyser": (tex_geyser, 16, 70),
    "runestones-back": (tex_runestones_back, 16, 100),
    "runestones-front": (tex_runestones_front, 16, 100),
    "tornado-back": (tex_tornado_back, 12, 60),
    "tornado-front": (tex_tornado_front, 12, 60),
    "meteor-shower": (tex_meteor_shower, MET_FRAMES, 70),
    "meteor-ground": (tex_meteor_ground, 12, 110),
    "medusae": (tex_medusae, JELLY_FRAMES, 90),
    "medusa-caustics": (tex_medusa_caustics, 32, 100),
    "void-well": (tex_void_well, 1, 0),
    "void-debris": (tex_void_debris, SING_FRAMES, 70),
    "void-disk": (tex_void_disk, 1, 0),
    "void-core": (tex_void_core, 16, 80),
    "shatter-ground": (tex_shatter_ground, 1, 0),
    "earthshatter": (tex_earthshatter, SHATTER_FRAMES, 80),
    "fairy-moss": (tex_fairy_moss, 1, 0),
    "fairy-back": (tex_fairy_back, 1, 0),
    "fairy-front": (tex_fairy_front, 1, 0),
    "fairy-glow": (tex_fairy_glow, FAIRY_FRAMES, 90),
    "sky-lanterns": (tex_sky_lanterns, LANTERN_FRAMES, 90),
    "lantern-candles": (tex_lantern_candles, 12, 100),
    "aegis-dome": (tex_aegis_dome, AEGIS_FRAMES, 80),
    "aegis-base": (tex_aegis_base, 1, 0),
    "tesla-back": (tex_tesla_back, 1, 0),
    "tesla-front": (tex_tesla_front, 1, 0),
    "tesla-arcs": (tex_tesla_arcs, TESLA_FRAMES, 60),
    "tesla-plate": (tex_tesla_plate, 1, 0),
    "globe-back": (tex_globe_back, 1, 0),
    "globe-glass": (tex_globe_glass, GLOBE_FRAMES, 90),
    "blade-ward": (tex_blade_ward, WARD_FRAMES, 80),
    "ward-circle": (tex_ward_circle, 1, 0),
    "tsunami": (tex_tsunami, TSUNAMI_FRAMES, 70),
    "tsunami-pool": (tex_tsunami_pool, 1, 0),
    "floating-islands": (tex_floating_islands, ISLAND_FRAMES, 90),
    "island-craters": (tex_island_craters, 1, 0),
    "stairway": (tex_stairway, STAIR_FRAMES, 80),
    "stair-sigil": (tex_stair_sigil, 1, 0),
    "jade-serpent": (tex_jade_serpent, SERPENT_FRAMES, 90),
    "serpent-clouds": (tex_serpent_clouds, 1, 0),
    "pumpkins-back": (tex_pumpkins_back, 1, 0),
    "pumpkins-front": (tex_pumpkins_front, 1, 0),
    "hallow-night": (tex_hallow_night, HALLOW_FRAMES, 80),
    "hallow-vines": (tex_hallow_vines, 1, 0),
    "butterflies": (tex_butterflies, BUTTERFLY_FRAMES, 80),
    "meadow": (tex_meadow, 1, 0),
    "arcane-tome": (tex_arcane_tome, TOME_FRAMES, 90),
    "tome-script": (tex_tome_script, 1, 0),
    "cauldron": (tex_cauldron, CAULDRON_FRAMES, 90),
    "cauldron-spill": (tex_cauldron_spill, 1, 0),
    "rift-vortex": (tex_rift_vortex, 1, 0),
    "rift-rim": (tex_rift_rim, 16, 70),
    "rift-shards": (tex_rift_shards, RIFT_FRAMES, 70),
    "rift-cracks": (tex_rift_cracks, 1, 0),
    "koi-leap": (tex_koi_leap, KOI_FRAMES, 70),
    "koi-moat": (tex_koi_moat, 24, 100),
    "clock-face": (tex_clock_face, 1, 0),
    "clock-minute": (tex_clock_minute, 1, 0),
    "clock-hour": (tex_clock_hour, 1, 0),
    "chronomancer": (tex_chronomancer, CHRONO_FRAMES, 90),
    "celestial": (tex_celestial, CELESTIAL_FRAMES, 100),
    "sundial": (tex_sundial, 1, 0),
    "grasping-dead": (tex_grasping_dead, GRASP_FRAMES, 80),
    "graveyard": (tex_graveyard, 1, 0),
    "totems-back": (tex_totems_back, 1, 0),
    "totems-front": (tex_totems_front, 1, 0),
    "totem-spirits": (tex_totem_spirits, TOTEM_FRAMES, 90),
    "totem-ground": (tex_totem_ground, 1, 0),
    "bamboo": (tex_bamboo, BAMBOO_FRAMES, 100),
    "zen-sand": (tex_zen_sand, 1, 0),
    "roots-back": (tex_roots_back, 1, 0),
    "roots-front": (tex_roots_front, 1, 0),
    "root-glow": (tex_root_glow, ROOT_FRAMES, 90),
    "root-soil": (tex_root_soil, 1, 0),
    "serenade": (tex_serenade, SERENADE_FRAMES, 90),
    "piano-ring": (tex_piano_ring, 1, 0),
    "arcana": (tex_arcana, ARCANA_FRAMES, 90),
    "arcana-star": (tex_arcana_star, 1, 0),
    "hologram": (tex_hologram, HOLO_FRAMES, 70),
    "holo-pad": (tex_holo_pad, 1, 0),
    "holo-sweep": (tex_holo_sweep, 1, 0),
    "fireworks": (tex_fireworks, FIREWORK_FRAMES, 70),
    "firework-tubes": (tex_firework_tubes, 1, 0),
    "kraken": (tex_kraken, KRAKEN_FRAMES, 90),
    "kraken-abyss": (tex_kraken_abyss, 1, 0),
    "kraken-swirl": (tex_kraken_swirl, 1, 0),
    "jackpot": (tex_jackpot, JACKPOT_FRAMES, 80),
    "jackpot-hoard": (tex_jackpot_hoard, 1, 0),
    "balloons": (tex_balloons, BALLOON_FRAMES, 100),
    "balloon-pegs": (tex_balloon_pegs, 1, 0),
    "braziers-back": (tex_braziers_back, 1, 0),
    "braziers-front": (tex_braziers_front, 1, 0),
    "brazier-fire": (tex_brazier_fire, BRAZIER_FRAMES, 80),
    "brazier-floor": (tex_brazier_floor, 1, 0),
    "prism": (tex_prism, PRISM_FRAMES, 80),
    "prism-ring": (tex_prism_ring, 1, 0),
    "rage-sigil": (tex_rage_sigil, 1, 0),
    "blood-rage": (tex_blood_rage, RAGE_FRAMES, 80),
}


def render(name):
    """Zwraca (szerokosc, wysokosc, [klatki RGBA], [czasy ms])."""
    function, count, delay = TEXTURES[name]
    frames = []
    width = height = 0
    for frame in range(count):
        tex = function(frame, count)
        width, height = tex.w, tex.h
        data = tex.rgba()
        check_border(name, frame, width, height, data)
        frames.append(data)
    return width, height, frames, [delay] * count


def check_border(name, frame, width, height, data, margin=2):
    """Na obrzezu tekstury nie moze byc nic widocznego: obracany prostokat mialby widoczna krawedz."""
    for y in range(height):
        for x in range(width):
            if x < margin or y < margin or x >= width - margin or y >= height - margin:
                if data[(y * width + x) * 4 + 3] > 2:
                    raise SystemExit("%s, klatka %d: piksel (%d, %d) przy krawedzi nie jest pusty" % (name, frame, x, y))


def build(names, out_dir):
    os.makedirs(out_dir, exist_ok=True)
    for name in names:
        width, height, frames, delays = render(name)
        path = os.path.join(out_dir, name + ".png")
        if len(frames) == 1:
            sprformat.write_png(path, width, height, frames[0])
        else:
            sprformat.write_apng(path, width, height, frames, delays)
        print("%-18s %3dx%-3d %2d kl. %7d B" % (name, width, height, len(frames), os.path.getsize(path)))


# --------------------------------------------------------------------------
# Odczyt PNG / APNG (8 bit) - do podgladu i do --check
# --------------------------------------------------------------------------

def _unfilter(raw, width, height, bpp):
    stride = width * bpp
    out = bytearray(height * stride)
    previous = bytearray(stride)
    pos = 0
    for y in range(height):
        kind = raw[pos]
        line = bytearray(raw[pos + 1:pos + 1 + stride])
        pos += 1 + stride
        if kind == 1:
            for i in range(bpp, stride):
                line[i] = (line[i] + line[i - bpp]) & 255
        elif kind == 2:
            for i in range(stride):
                line[i] = (line[i] + previous[i]) & 255
        elif kind == 3:
            for i in range(stride):
                left = line[i - bpp] if i >= bpp else 0
                line[i] = (line[i] + ((left + previous[i]) >> 1)) & 255
        elif kind == 4:
            for i in range(stride):
                a = line[i - bpp] if i >= bpp else 0
                b = previous[i]
                c = previous[i - bpp] if i >= bpp else 0
                estimate = a + b - c
                pa, pb, pc = abs(estimate - a), abs(estimate - b), abs(estimate - c)
                line[i] = (line[i] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        out[y * stride:(y + 1) * stride] = line
        previous = line
    return out


def read_png(path, max_frames=None):
    """PNG albo APNG -> (szerokosc, wysokosc, [klatki RGBA], [czasy ms]). Klatki APNG sa skladane
    tak jak w kliencie (dispose/blend), wiec wynik to pelne obrazy."""
    data = open(path, "rb").read()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise SystemExit("%s: to nie PNG" % path)
    state = {"canvas": None, "zbuf": b"", "control": None}
    info = {}
    frames, delays = [], []
    depth_bytes = {6: 4, 2: 3, 3: 1, 0: 1, 4: 2}

    def to_rgba(buf, count):
        kind = info["type"]
        if kind == 6:
            return buf
        out = bytearray(count * 4)
        if kind == 2:
            for i in range(count):
                out[i * 4:i * 4 + 3] = buf[i * 3:i * 3 + 3]
                out[i * 4 + 3] = 255
        elif kind == 3:
            palette, alpha = info.get("palette", b""), info.get("alpha", b"")
            table = [bytes(palette[i * 3:i * 3 + 3]).ljust(3, b"\0") + bytes([alpha[i] if i < len(alpha) else 255])
                     for i in range(256)]
            out = bytearray(b"".join(table[value] for value in buf))
        elif kind == 0:
            for i in range(count):
                out[i * 4:i * 4 + 4] = bytes((buf[i], buf[i], buf[i], 255))
        else:
            for i in range(count):
                out[i * 4:i * 4 + 4] = bytes((buf[i * 2], buf[i * 2], buf[i * 2], buf[i * 2 + 1]))
        return out

    def flush():
        if not state["zbuf"]:
            return
        width, height = info["width"], info["height"]
        w, h, x0, y0, dispose, blend, delay = state["control"] or (width, height, 0, 0, 0, 0, 0)
        raw = zlib.decompress(state["zbuf"])
        state["zbuf"] = b""
        pixels = to_rgba(_unfilter(raw, w, h, depth_bytes[info["type"]]), w * h)
        if state["canvas"] is None:
            state["canvas"] = bytearray(width * height * 4)
        canvas = state["canvas"]
        before = bytes(canvas) if dispose == 2 else None
        for y in range(h):
            d = ((y0 + y) * width + x0) * 4
            row = pixels[y * w * 4:(y + 1) * w * 4]
            if blend == 0:
                canvas[d:d + w * 4] = row
                continue
            for x in range(w):
                alpha = row[x * 4 + 3]
                if alpha == 255 or (alpha and not canvas[d + x * 4 + 3]):
                    canvas[d + x * 4:d + x * 4 + 4] = row[x * 4:x * 4 + 4]
                elif alpha:
                    under = canvas[d + x * 4 + 3]
                    total = alpha * 255 + under * (255 - alpha)
                    for channel in range(3):
                        canvas[d + x * 4 + channel] = (row[x * 4 + channel] * alpha * 255
                                                       + canvas[d + x * 4 + channel] * under * (255 - alpha)) // total
                    canvas[d + x * 4 + 3] = total // 255
        frames.append(bytearray(canvas))
        delays.append(delay)
        if dispose == 1:
            for y in range(h):
                d = ((y0 + y) * width + x0) * 4
                canvas[d:d + w * 4] = bytes(w * 4)
        elif dispose == 2:
            state["canvas"] = bytearray(before)

    pos = 8
    while pos < len(data):
        length, kind = struct.unpack(">I4s", data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if kind == b"IHDR":
            info["width"], info["height"], depth, info["type"] = struct.unpack(">IIBB", body[:10])
            if depth != 8:
                raise SystemExit("%s: tylko PNG 8-bitowe" % path)
        elif kind == b"PLTE":
            info["palette"] = body
        elif kind == b"tRNS":
            info["alpha"] = body
        elif kind == b"fcTL":
            flush()
            if max_frames and len(frames) >= max_frames:
                break
            _, w, h, x0, y0, num, den, dispose, blend = struct.unpack(">IIIIIHHBB", body)
            state["control"] = (w, h, x0, y0, dispose, blend, num * 1000 // (den or 100))
        elif kind == b"IDAT":
            state["zbuf"] += body
        elif kind == b"fdAT":
            state["zbuf"] += body[4:]
        elif kind == b"IEND":
            flush()
            break
    return info["width"], info["height"], frames, delays


# --------------------------------------------------------------------------
# Definicje z serwera
# --------------------------------------------------------------------------

LUA_DUMP = """
json = dofile("data/lib/compat/json.lua") or json
dofile("data/lib/core/runeeffects.lua")
local out = {}
for id, definition in pairs(RUNE_EFFECTS.definitions) do
    out[#out + 1] = {id = id, name = definition.name, layers = definition.layers}
end
table.sort(out, function(a, b) return a.id < b.id end)
io.write(json.encode(out))
"""


def load_definitions():
    """Definicje efektow prosto z server/data/lib/core/runeeffects.lua (jedno zrodlo prawdy)."""
    result = subprocess.run(["lua5.4", "-e", LUA_DUMP], cwd=SERVER_DIR, capture_output=True, text=True)
    if result.returncode != 0:
        raise SystemExit("lua5.4 nie wczytal runeeffects.lua:\n" + result.stderr)
    return json.loads(result.stdout)


def check():
    """Kazda tekstura z definicji ma plik; kazda tekstura z TEXTURES jest uzyta i ma wlasciwy ksztalt."""
    used = set()
    problems = []
    for definition in load_definitions():
        for layer in definition["layers"]:
            name = layer.get("texture")
            if not name:
                continue
            used.add(name)
            if not os.path.isfile(os.path.join(TEXTURE_DIR, name + ".png")):
                problems.append("efekt %d (%s): brak pliku %s.png" % (definition["id"], definition["name"], name))
    for name, (_, count, delay) in sorted(TEXTURES.items()):
        path = os.path.join(TEXTURE_DIR, name + ".png")
        if name not in used:
            problems.append("%s: zadna definicja nie uzywa tej tekstury" % name)
        if not os.path.isfile(path):
            problems.append("%s: brak pliku (uruchom --build)" % name)
            continue
        width, height, frames, delays = read_png(path)
        if len(frames) != count or (count > 1 and set(delays) != {delay}):
            problems.append("%s: plik ma %d klatek / %s ms, generator %d / %d ms" % (name, len(frames), sorted(set(delays)), count, delay))
        if width > 512 or height > 512:
            problems.append("%s: %dx%d - klient nie lubi tekstur ponad 512" % (name, width, height))
    for problem in problems:
        print("BLAD: " + problem)
    if problems:
        raise SystemExit(1)
    print("ok: %d tekstur z generatora na miejscu, definicje nie wskazuja brakujacych plikow" % len(TEXTURES))


# --------------------------------------------------------------------------
# Podglad: skladanie warstw tak jak klient
# --------------------------------------------------------------------------

CELL = 128                   # 4 kratki; srodek komorki = srodek postaci
LABEL = 14                   # pas na opis pod komorka (przed powiekszeniem)
COLUMNS = 10
GROUND = ((58, 62, 60), (52, 56, 54))

# Czcionka 5x7 do opisow na arkuszu (wiersze od gory, bit 4 = lewa kolumna).
FONT = {
    "A": (14, 17, 17, 31, 17, 17, 17), "B": (30, 17, 17, 30, 17, 17, 30), "C": (14, 17, 16, 16, 16, 17, 14),
    "D": (30, 17, 17, 17, 17, 17, 30), "E": (31, 16, 16, 30, 16, 16, 31), "F": (31, 16, 16, 30, 16, 16, 16),
    "G": (14, 17, 16, 23, 17, 17, 15), "H": (17, 17, 17, 31, 17, 17, 17), "I": (14, 4, 4, 4, 4, 4, 14),
    "J": (7, 2, 2, 2, 2, 18, 12), "K": (17, 18, 20, 24, 20, 18, 17), "L": (16, 16, 16, 16, 16, 16, 31),
    "M": (17, 27, 21, 21, 17, 17, 17), "N": (17, 25, 21, 19, 17, 17, 17), "O": (14, 17, 17, 17, 17, 17, 14),
    "P": (30, 17, 17, 30, 16, 16, 16), "Q": (14, 17, 17, 17, 21, 18, 13), "R": (30, 17, 17, 30, 20, 18, 17),
    "S": (15, 16, 16, 14, 1, 1, 30), "T": (31, 4, 4, 4, 4, 4, 4), "U": (17, 17, 17, 17, 17, 17, 14),
    "V": (17, 17, 17, 17, 17, 10, 4), "W": (17, 17, 17, 21, 21, 27, 17), "X": (17, 17, 10, 4, 10, 17, 17),
    "Y": (17, 17, 10, 4, 4, 4, 4), "Z": (31, 1, 2, 4, 8, 16, 31),
    "0": (14, 17, 19, 21, 25, 17, 14), "1": (4, 12, 4, 4, 4, 4, 14), "2": (14, 17, 1, 2, 4, 8, 31),
    "3": (30, 1, 1, 14, 1, 1, 30), "4": (2, 6, 10, 18, 31, 2, 2), "5": (31, 16, 30, 1, 1, 17, 14),
    "6": (6, 8, 16, 30, 17, 17, 14), "7": (31, 1, 2, 4, 8, 8, 8), "8": (14, 17, 17, 14, 17, 17, 14),
    "9": (14, 17, 17, 15, 1, 2, 12), " ": (0, 0, 0, 0, 0, 0, 0), "-": (0, 0, 0, 14, 0, 0, 0),
    ".": (0, 0, 0, 0, 0, 12, 12), ":": (0, 12, 12, 0, 12, 12, 0), "'": (4, 4, 8, 0, 0, 0, 0),
}


def draw_text(buffer, width, left, top, text, color, scale=2):
    """Napis czcionka 5x7 w buforze RGBA."""
    pixel = bytes(color) + b"\xff"
    for char in text.upper():
        glyph = FONT.get(char, FONT["-"])
        for row in range(7):
            for column in range(5):
                if glyph[row] >> (4 - column) & 1:
                    for dy in range(scale):
                        offset = ((top + row * scale + dy) * width + left + column * scale) * 4
                        buffer[offset:offset + 4 * scale] = pixel * scale
        left += 6 * scale


def text_width(text, scale=2):
    return len(text) * 6 * scale - scale


FIGURE = None                # sprite postaci 64x64 RGBA (load_figure)
FIGURE_COLORS = {(255, 255, 0): (150, 96, 44), (255, 0, 0): (64, 104, 200), (0, 255, 0): (120, 92, 60), (0, 0, 255): (90, 84, 78)}


def load_figure(outfit=128, direction=2):
    """Prawdziwy sprite postaci z Tibia.dat / Tibia.spr (stoi, patrzy na poludnie), pokolorowany
    maska tak jak w kliencie. Po nim widac rzut gry: sylwetka lezy po przekatnej, a srodek efektu
    runicznego to srodek prawej dolnej cwiartki sprite'a 64x64."""
    reader = DUMP.Reader(open(DUMP.DAT, "rb").read())
    reader.u32()
    items = reader.u16()
    reader.skip(6)
    for _ in range(100, items + 1):
        DUMP.read_thing(reader, False)
    thing = None
    for _ in range(outfit):
        thing = DUMP.read_thing(reader, True)
    sprites = DUMP.Sprites()
    width, height, layers = thing["width"], thing["height"], thing["layers"]

    def image(layer):
        canvas, tile = DUMP.Canvas(width * 32, height * 32), DUMP.Canvas(32, 32)
        for y in range(height):
            for x in range(width):
                index = ((direction * layers + layer) * height + y) * width + x
                if index < len(thing["ids"]) and thing["ids"][index]:
                    tile.data = sprites.pixels(thing["ids"][index])
                    canvas.paste(tile, (width - x - 1) * 32, (height - y - 1) * 32)
        return canvas

    base = image(0)
    if layers > 1:
        mask = image(1).data
        for i in range(0, len(mask), 4):
            tint = FIGURE_COLORS.get((mask[i], mask[i + 1], mask[i + 2])) if mask[i + 3] else None
            if tint:
                for channel in range(3):
                    base.data[i + channel] = base.data[i + channel] * tint[channel] // 255
    return base.width, base.height, base.data


class Layer:
    """Jedna warstwa efektu gotowa do rysowania w podgladzie."""

    def __init__(self, layer, textures, effects, sprites):
        self.x, self.y = float(layer.get("x", 0)), float(layer.get("y", 0))
        self.speed = float(layer.get("speed", 0))
        self.scale = float(layer.get("scale", 1))
        self.opacity = clamp(float(layer.get("opacity", 1)))
        color = layer.get("color")
        self.color = rgb(color) if color else (1.0, 1.0, 1.0)
        self.flicker, self.shift = float(layer.get("flicker", 0)), float(layer.get("shift", 0))
        self.order, self.front = int(layer.get("order", 0)), layer.get("front") is True
        self.images = []        # (szerokosc, wysokosc, klatki, czasy, czas calosci)
        name = layer.get("texture")
        if name:
            self.images.append(textures(name))
        effect = int(layer.get("effect", 0))
        if effect and effect in effects:
            self.images.append(effect_frames(effects[effect], sprites))


def effect_frames(thing, sprites):
    """Efekt z Tibia.dat jako klatki RGBA. Klient w warstwie runy przelacza je co 75 ms."""
    frames = [DUMP.effect_image(thing, sprites, phase).data for phase in range(thing["phases"])]
    return thing["width"] * 32, thing["height"] * 32, frames, [75] * len(frames), 75 * len(frames)


def draw_layer(cell, layer, now):
    """Naklada warstwe na komorke RGB (CELL x CELL) w chwili now [ms] - jak drawRuneEffectLayer."""
    r, g, b = layer.color
    alpha = layer.opacity
    if layer.flicker > 0:
        alpha *= 1.0 - layer.flicker * 0.35 * (0.5 + 0.5 * math.sin((now % 2000) / 2000.0 * TAU))
    if layer.shift > 0:
        t = (now % 8000) / 8000.0 * TAU
        amount = layer.shift * 0.4
        r = clamp(r * (1.0 + amount * math.sin(t)))
        g = clamp(g * (1.0 + amount * math.sin(t + 2.094)))
        b = clamp(b * (1.0 + amount * math.sin(t + 4.189)))
    angle = 0.0
    if layer.speed:
        period = 1047.1976 / abs(layer.speed)
        angle = (now % period) / period * TAU * (1 if layer.speed > 0 else -1)
    cos_a, sin_a = math.cos(angle), math.sin(angle)
    mr, mg, mb, ma = int(r * 256), int(g * 256), int(b * 256), int(alpha * 256)
    cx, cy = CELL / 2 + round(layer.x), CELL / 2 + round(layer.y)
    for width, height, frames, delays, total in layer.images:
        frame = frames[0]
        if len(frames) > 1:
            moment = now % total
            for index, delay in enumerate(delays):
                if moment < delay:
                    frame = frames[index]
                    break
                moment -= delay
        scale = layer.scale
        half_w, half_h = width * scale / 2.0, height * scale / 2.0
        reach = math.hypot(half_w, half_h) if angle else max(half_w, half_h)
        x0, y0 = max(0, int(cx - reach)), max(0, int(cy - reach))
        x1, y1 = min(CELL, int(cx + reach) + 1), min(CELL, int(cy + reach) + 1)
        inv = 1.0 / scale
        for y in range(y0, y1):
            dy = y + 0.5 - cy
            for x in range(x0, x1):
                dx = x + 0.5 - cx
                # odwrotny obrot: skad w teksturze pochodzi ten piksel ekranu
                sx = (dx * cos_a + dy * sin_a) * inv + width / 2.0
                sy = (-dx * sin_a + dy * cos_a) * inv + height / 2.0
                if sx < 0 or sy < 0 or sx >= width or sy >= height:
                    continue
                s = (int(sy) * width + int(sx)) * 4
                a = frame[s + 3] * ma >> 8
                if a:
                    d = (y * CELL + x) * 3
                    keep = 255 - a
                    cell[d] = ((frame[s] * mr >> 8) * a + cell[d] * keep) // 255
                    cell[d + 1] = ((frame[s + 1] * mg >> 8) * a + cell[d + 1] * keep) // 255
                    cell[d + 2] = ((frame[s + 2] * mb >> 8) * a + cell[d + 2] * keep) // 255


def blank_cell():
    cell = bytearray(CELL * CELL * 3)
    for y in range(CELL):
        for x in range(CELL):
            # kratka postaci to [srodek - 8, srodek + 24): srodek efektu lezy 8 px w lewo i w gore od srodka kratki
            cell[(y * CELL + x) * 3:(y * CELL + x) * 3 + 3] = bytes(GROUND[(((x + 8) // 32) + ((y + 8) // 32)) % 2])
    return cell


def draw_figure(cell):
    """Postac: sprite zakotwiczony prawym dolnym rogiem, srodek efektu = srodek jego ostatniej kratki."""
    width, height, data = FIGURE
    left, top = CELL // 2 + 16 - width, CELL // 2 + 16 - height
    for y in range(height):
        for x in range(width):
            s = (y * width + x) * 4
            if data[s + 3]:
                d = ((top + y) * CELL + left + x) * 3
                cell[d:d + 3] = data[s:s + 3]


def preview_frame(effects, now, zoom, new_from):
    """Caly arkusz w chwili now jako RGBA (powiekszony zoom razy, opisy juz w docelowej skali)."""
    rows = (len(effects) + COLUMNS - 1) // COLUMNS
    width, height = COLUMNS * (CELL + 4) + 4, rows * (CELL + LABEL + 4) + 4
    sheet = bytearray(bytes((18, 18, 22)) * (width * height))
    for index, (effect_id, name, layers) in enumerate(effects):
        left, top = 4 + (index % COLUMNS) * (CELL + 4), 4 + (index // COLUMNS) * (CELL + LABEL + 4)
        cell = blank_cell()
        for layer in layers:
            if not layer.front:
                draw_layer(cell, layer, now)
        draw_figure(cell)
        for layer in layers:
            if layer.front:
                draw_layer(cell, layer, now)
        for y in range(CELL):
            sheet[((top + y) * width + left) * 3:((top + y) * width + left + CELL) * 3] = cell[y * CELL * 3:(y + 1) * CELL * 3]
    out = bytearray()
    for y in range(height):
        row = sheet[y * width * 3:(y + 1) * width * 3]
        wide = bytearray()
        for x in range(width):
            wide += (row[x * 3:x * 3 + 3] + b"\xff") * zoom
        out += wide * zoom
    for index, (effect_id, name, layers) in enumerate(effects):
        left, top = 4 + (index % COLUMNS) * (CELL + 4), 4 + (index // COLUMNS) * (CELL + LABEL + 4)
        text = "%d %s" % (effect_id, name)
        scale = max(1, zoom) if text_width(text, max(1, zoom)) <= CELL * zoom else max(1, zoom - 1)
        color = (255, 214, 96) if effect_id >= new_from else (160, 166, 178)
        draw_text(out, width * zoom, left * zoom + max(0, (CELL * zoom - text_width(text, scale)) // 2),
                  (top + CELL) * zoom + (LABEL * zoom - 7 * scale) // 2, text, color, scale)
    return width * zoom, height * zoom, out


DUMP = None


def preview(out_dir, texture_dir, frames, step, zoom, only, new_from, name="rune-effects"):
    global DUMP, FIGURE
    spec = importlib.util.spec_from_file_location("dump_effects", os.path.join(HERE, "dump-effects.py"))
    DUMP = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(DUMP)
    FIGURE = load_figure()
    definitions = [d for d in load_definitions() if not only or d["id"] in only]
    needs_dat = any(layer.get("effect") for d in definitions for layer in d["layers"])
    dat_effects = DUMP.load_dat() if needs_dat else {}
    sprites = DUMP.Sprites() if needs_dat else None
    cache = {}

    def textures(name):
        if name not in cache:
            path = os.path.join(texture_dir, name + ".png")
            if not os.path.isfile(path):
                path = os.path.join(TEXTURE_DIR, name + ".png")
            width, height, images, delays = read_png(path)
            cache[name] = (width, height, images, delays, sum(delays) or 1)
            print("  tekstura %s: %dx%d, %d kl." % (name, width, height, len(images)))
        return cache[name]

    effects = []
    for definition in definitions:
        layers = [Layer(layer, textures, dat_effects, sprites) for layer in definition["layers"]]
        layers.sort(key=lambda layer: layer.order)          # sortowanie stabilne, jak w kliencie
        effects.append((definition["id"], definition["name"], layers))
    os.makedirs(out_dir, exist_ok=True)

    still = os.path.join(out_dir, name + "-sheet.png")
    width, height, data = preview_frame(effects, 1300, zoom, new_from)
    sprformat.write_png(still, width, height, data)
    print("arkusz:   %s (%dx%d)" % (still, width, height))
    if frames > 1:
        moving = os.path.join(out_dir, name + "-anim.png")

        class Frames:
            """Klatki liczone dopiero przy zapisie - caly arkusz naraz nie zmiescilby sie w pamieci."""

            def __len__(self):
                return frames

            def __iter__(self):
                for index in range(frames):
                    yield preview_frame(effects, index * step, zoom, new_from)[2]

        sprformat.write_apng(moving, width, height, Frames(), [step] * frames)
        print("animacja: %s (%d klatek po %d ms, %d B)" % (moving, frames, step, os.path.getsize(moving)))


def main():
    parser = argparse.ArgumentParser(description="Tekstury i podglad efektow runicznych")
    parser.add_argument("--build", action="store_true", help="zapisz tekstury z TEXTURES")
    parser.add_argument("--out", default=TEXTURE_DIR, help="katalog na tekstury (domyslnie drzewo klienta)")
    parser.add_argument("--only", nargs="*", default=[], help="--build: tylko nazwy zawierajace te fragmenty")
    parser.add_argument("--preview", metavar="KATALOG", help="arkusz i animacja wszystkich efektow")
    parser.add_argument("--textures", default=TEXTURE_DIR, help="--preview: skad brac tekstury")
    parser.add_argument("--ids", default="", help="--preview: tylko te efekty, np. 14-30 albo 1,5,22")
    parser.add_argument("--frames", type=int, default=48, help="--preview: klatki animacji (1 = sam arkusz)")
    parser.add_argument("--step", type=int, default=90, help="--preview: czas klatki animacji w ms")
    parser.add_argument("--zoom", type=int, default=2, help="--preview: powiekszenie")
    parser.add_argument("--columns", type=int, default=COLUMNS, help="--preview: komorek w wierszu")
    parser.add_argument("--cell", type=int, default=CELL,
                        help="--preview: bok komorki w px (wielokrotnosc 64); 192 dla rozleglych efektow jak 62")
    parser.add_argument("--new-from", type=int, default=14, help="--preview: od tego id opis w kolorze nowych")
    parser.add_argument("--name", default="rune-effects", help="--preview: poczatek nazw plikow wynikowych")
    parser.add_argument("--check", action="store_true", help="sprawdz pliki wzgledem definicji serwera")
    args = parser.parse_args()

    if args.build:
        names = [name for name in TEXTURES if not args.only or any(part in name for part in args.only)]
        build(names, args.out)
    if args.preview:
        globals()["COLUMNS"] = args.columns
        if args.cell % 64 != 0 or args.cell < 128:
            raise SystemExit("--cell: wielokrotnosc 64, co najmniej 128 (srodek komorki musi trafic w siatke kratek)")
        globals()["CELL"] = args.cell
        only = set()
        for part in filter(None, args.ids.split(",")):
            first, _, last = part.partition("-")
            only.update(range(int(first), int(last or first) + 1))
        preview(args.preview, args.textures, args.frames, args.step, args.zoom, only, args.new_from, args.name)
    if args.check:
        check()
    if not (args.build or args.preview or args.check):
        parser.print_help()


if __name__ == "__main__":
    main()
