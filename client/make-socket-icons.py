#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
make-socket-icons.py - rysuje ikony gemow i narzedzi systemu socketow (32x32 PNG z alfa).

Uruchamiac NA VPS (czysty python3, bez PIL):

    python3 ~/tfs1098/client/make-socket-icons.py            # zapis PNG
    python3 ~/tfs1098/client/make-socket-icons.py --preview  # dodatkowo arkusz podgladu

Domyslnie zapisuje do client/otcv8-dev-master/data/images/items/sockets/ tylko
empty.png - pusty socket w wierszu podpowiedzi (to nie przedmiot). Gemy, dluto i remover
ida do Tibia.spr: --sprites zapisuje je jako <gem>_<stopien>.png, chisel.png, remover.png.
--preview <plik> pokazuje wszystko w wersji miekkiej (albo twardej razem z --sprites).

Dwa warianty:
  - domyslny: PNG z pelna alfa (cien, poswiata) - do podpowiedzi i ewentualnie do
    Tibia.otml (pole image),
  - --sprites <katalog>: wersja pod Tibia.spr. Format spr nie ma kanalu alfa (piksel jest
    pelny albo przezroczysty), wiec bez cienia i poswiaty, z twarda krawedzia i obrysem.
    Te pliki dopisuje do Tibia.spr client/custom-items.py (pole "sprite" w custom-items.json).

    python3 ~/tfs1098/client/make-socket-icons.py --sprites ~/tfs1098/client/sprites/sockets

Rysowanie: wielokaty wypelniane liniami skanowania na siatce 8x gestszej, potem
usrednienie do 32x32 (wygladzone krawedzie). Kazdy gem ma wlasny szlif, zeby rozroznic
je nie tylko kolorem: ruby owal, sapphire poduszka, emerald szlif schodkowy, topaz
gruszka, amethyst trylion, diamond brylant. Chipped = mniejszy, nieregularny surowiec,
polished = szlif, flawless = wiekszy szlif z poswiata i rozblyskiem.
"""

import argparse
import math
import os
import random
import struct
import sys
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.join(HERE, "otcv8-dev-master", "data", "images", "items", "sockets")

SIZE = 32
SS = 8
N = SIZE * SS

# Kolory gemow: (ciemny, sredni, jasny) - zgodne z SOCKETS.gems[].color na serwerze
# (tam jest kolor tekstu, tu pelna paleta kamienia).
GEMS = {
    "ruby":     {"dark": (110, 8, 24), "mid": (214, 32, 52), "light": (255, 120, 128), "shape": "oval"},
    "sapphire": {"dark": (14, 30, 110), "mid": (40, 92, 220), "light": (130, 180, 255), "shape": "cushion"},
    "emerald":  {"dark": (6, 80, 40), "mid": (24, 168, 84), "light": (120, 236, 160), "shape": "step"},
    "topaz":    {"dark": (140, 66, 6), "mid": (238, 150, 30), "light": (255, 214, 120), "shape": "pear"},
    "amethyst": {"dark": (70, 16, 110), "mid": (150, 64, 214), "light": (214, 160, 255), "shape": "trillion"},
    "diamond":  {"dark": (58, 86, 124), "mid": (176, 208, 236), "light": (255, 255, 255), "shape": "brilliant"},
}
TIERS = (1, 2, 3)
# skala gema wg stopnia (promien w pikselach docelowych)
TIER_RADIUS = {1: 6.2, 2: 8.0, 3: 10.0}

TOOL_TEAL = (120, 230, 214)
# Co trafia jako plik do klienta w trybie domyslnym - reszta siedzi w Tibia.spr.
CLIENT_ICONS = {"empty"}


# --------------------------------------------------------------------------
# Plotno w wysokiej rozdzielczosci (premultiplied RGBA, float)
# --------------------------------------------------------------------------
class Canvas:
    def __init__(self):
        self.px = [[0.0, 0.0, 0.0, 0.0] for _ in range(N * N)]

    def blend(self, i, color, alpha):
        if alpha <= 0:
            return
        p = self.px[i]
        inv = 1.0 - alpha
        p[0] = color[0] * alpha + p[0] * inv
        p[1] = color[1] * alpha + p[1] * inv
        p[2] = color[2] * alpha + p[2] * inv
        p[3] = alpha + p[3] * inv

    def polygon(self, pts, color, alpha=1.0, shader=None):
        """Wypelnia wielokat (wspolrzedne w pikselach docelowych 0..32).
        shader(x, y) -> (r, g, b) w pikselach docelowych, zamiast stalego koloru."""
        hp = [(x * SS, y * SS) for x, y in pts]
        ys = [p[1] for p in hp]
        y0 = max(0, int(math.floor(min(ys))))
        y1 = min(N - 1, int(math.ceil(max(ys))))
        count = len(hp)
        for y in range(y0, y1 + 1):
            cy = y + 0.5
            xs = []
            for k in range(count):
                ax, ay = hp[k]
                bx, by = hp[(k + 1) % count]
                if (ay <= cy < by) or (by <= cy < ay):
                    xs.append(ax + (cy - ay) * (bx - ax) / (by - ay))
            xs.sort()
            for k in range(0, len(xs) - 1, 2):
                xa = max(0, int(math.ceil(xs[k] - 0.5)))
                xb = min(N - 1, int(math.floor(xs[k + 1] - 0.5)))
                row = y * N
                for x in range(xa, xb + 1):
                    c = shader((x + 0.5) / SS, cy / SS) if shader else color
                    self.blend(row + x, c, alpha)

    def ellipse(self, cx, cy, rx, ry, color, alpha=1.0, steps=48):
        pts = [(cx + rx * math.cos(2 * math.pi * k / steps), cy + ry * math.sin(2 * math.pi * k / steps))
               for k in range(steps)]
        self.polygon(pts, color, alpha)

    def downsample(self):
        out = []
        area = SS * SS
        for ty in range(SIZE):
            for tx in range(SIZE):
                r = g = b = a = 0.0
                for sy in range(SS):
                    row = (ty * SS + sy) * N + tx * SS
                    for sx in range(SS):
                        p = self.px[row + sx]
                        r += p[0]; g += p[1]; b += p[2]; a += p[3]
                a /= area
                if a > 0:
                    out.append((r / area / a, g / area / a, b / area / a, a))
                else:
                    out.append((0, 0, 0, 0))
        return out


# --------------------------------------------------------------------------
# Obrobka w rozdzielczosci docelowej
# --------------------------------------------------------------------------
def over(dst, src):
    """dst, src: listy (r,g,b,a) 32x32 - src nakladany na dst."""
    res = []
    for d, s in zip(dst, src):
        sa = s[3]
        da = d[3] * (1 - sa)
        a = sa + da
        if a <= 0:
            res.append((0, 0, 0, 0))
            continue
        res.append(((s[0] * sa + d[0] * da) / a, (s[1] * sa + d[1] * da) / a, (s[2] * sa + d[2] * da) / a, a))
    return res


def outline(img, color, strength=0.9):
    """Ciemny obrys 1 px wokol sylwetki - jak kontury sprite'ow Tibii."""
    res = list(img)
    for y in range(SIZE):
        for x in range(SIZE):
            if img[y * SIZE + x][3] >= 0.5:
                continue
            best = 0.0
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < SIZE and 0 <= ny < SIZE:
                    best = max(best, img[ny * SIZE + nx][3])
            if best >= 0.5:
                a = strength * best
                p = img[y * SIZE + x]
                res[y * SIZE + x] = over([p], [(color[0], color[1], color[2], a)])[0]
    return res


def glow(cx, cy, radius, color, peak):
    img = []
    for y in range(SIZE):
        for x in range(SIZE):
            d = math.hypot(x + 0.5 - cx, y + 0.5 - cy) / radius
            a = peak * max(0.0, 1.0 - d) ** 2
            img.append((color[0], color[1], color[2], a))
    return img


def shadow(cx, cy, rx, ry, peak=0.45):
    img = []
    for y in range(SIZE):
        for x in range(SIZE):
            d = math.hypot((x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry)
            a = peak * max(0.0, 1.0 - d) ** 1.5
            img.append((0, 0, 0, a))
    return img


def write_png(path, img):
    raw = bytearray()
    for y in range(SIZE):
        raw.append(0)
        for x in range(SIZE):
            r, g, b, a = img[y * SIZE + x]
            raw += bytes((clamp8(r), clamp8(g), clamp8(b), clamp8(a * 255)))
    png_bytes(path, SIZE, SIZE, raw)


def clamp8(v):
    return max(0, min(255, int(round(v))))


def png_bytes(path, w, h, raw):
    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
    data = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    data += chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(data)


# --------------------------------------------------------------------------
# Kolory i cieniowanie
# --------------------------------------------------------------------------
def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def shade(pal, t):
    """t: 0 = najciemniej, 0.5 = srodek, 1 = najjasniej."""
    if t < 0.5:
        return mix(pal["dark"], pal["mid"], t * 2)
    return mix(pal["mid"], pal["light"], (t - 0.5) * 2)


LIGHT = (-0.62, -0.78)  # swiatlo z lewej gory


def facet_light(cx, cy, mx, my):
    """Jasnosc scianki wg kierunku od srodka gema do srodka scianki."""
    dx, dy = mx - cx, my - cy
    d = math.hypot(dx, dy) or 1.0
    return (dx / d) * LIGHT[0] + (dy / d) * LIGHT[1]  # -1..1


# --------------------------------------------------------------------------
# Szlify: obrys zewnetrzny (lista punktow) wokol (cx, cy)
# --------------------------------------------------------------------------
def shape_points(shape, cx, cy, r):
    pts = []
    if shape == "oval":
        for k in range(12):
            a = 2 * math.pi * k / 12 - math.pi / 2
            pts.append((cx + r * 0.86 * math.cos(a), cy + r * 1.0 * math.sin(a)))
    elif shape == "brilliant":
        for k in range(16):
            a = 2 * math.pi * k / 16 - math.pi / 2
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    elif shape == "cushion":
        # kwadrat z mocno zaokraglonymi rogami
        for k in range(16):
            a = 2 * math.pi * k / 16 + math.pi / 16
            c, s = math.cos(a), math.sin(a)
            # superelipsa
            e = 2.8
            rr = r / ((abs(c) ** e + abs(s) ** e) ** (1 / e))
            pts.append((cx + rr * c * 0.98, cy + rr * s * 0.98))
    elif shape == "step":
        w, h, cut = r * 0.78, r * 1.0, r * 0.32
        pts = [(cx - w + cut, cy - h), (cx + w - cut, cy - h), (cx + w, cy - h + cut), (cx + w, cy + h - cut),
               (cx + w - cut, cy + h), (cx - w + cut, cy + h), (cx - w, cy + h - cut), (cx - w, cy - h + cut)]
    elif shape == "pear":
        for k in range(14):
            t = 2 * math.pi * k / 14
            # kropla: szpic u gory
            x = math.sin(t) * (0.55 + 0.45 * (1 - math.cos(t)) / 2) * r * 0.95
            y = -math.cos(t) * r * 1.05
            pts.append((cx + x, cy + y + r * 0.08))
    elif shape == "trillion":
        corners = []
        for k in range(3):
            a = 2 * math.pi * k / 3 - math.pi / 2
            corners.append((cx + r * 1.08 * math.cos(a), cy + r * 0.08 + r * 1.08 * math.sin(a)))
        # zaokraglone wierzcholki, lekko wypukle boki
        for k in range(3):
            a, b = corners[k], corners[(k + 1) % 3]
            for t in (0.12, 0.5, 0.88):
                x = a[0] + (b[0] - a[0]) * t
                y = a[1] + (b[1] - a[1]) * t
                if t == 0.5:
                    dx, dy = x - cx, y - (cy + r * 0.08)
                    d = math.hypot(dx, dy)
                    x += dx / d * r * 0.12
                    y += dy / d * r * 0.12
                pts.append((x, y))
    return pts


def scale_pts(pts, cx, cy, k, ox=0.0, oy=0.0):
    return [(cx + (x - cx) * k + ox, cy + (y - cy) * k + oy) for x, y in pts]


def roughen(pts, cx, cy, rng, amount):
    res = []
    for x, y in pts:
        f = 1.0 + rng.uniform(-amount, amount * 0.4)
        res.append((cx + (x - cx) * f + rng.uniform(-0.4, 0.4), cy + (y - cy) * f + rng.uniform(-0.4, 0.4)))
    return res


# --------------------------------------------------------------------------
# Gem
# --------------------------------------------------------------------------
def draw_gem(name, tier, soft=True):
    pal = GEMS[name]
    shape = pal["shape"]
    # staly zarodek: ten sam surowiec przy kazdym uruchomieniu (hash() str jest losowany)
    rng = random.Random(zlib.crc32(("%s:%d" % (name, tier)).encode()))
    cx, cy = 16.0, 16.5
    r = TIER_RADIUS[tier]
    outer = shape_points(shape, cx, cy, r)
    if tier == 1:
        outer = roughen(outer, cx, cy, rng, 0.16)

    canvas = Canvas()
    # cien pod kamieniem
    layers = [shadow(cx + 1.2, cy + r * 0.75, r * 0.95, r * 0.42, 0.5 if soft else 0.0)]
    if tier == 3 and soft:
        layers.append(glow(cx, cy, r * 1.65, pal["light"], 0.55))

    # podstawa: najciemniejszy ton (to on zostanie przy krawedziach)
    canvas.polygon(outer, shade(pal, 0.12))

    # stolik (gorna plaszczyzna) - lekko przesuniety ku swiatlu daje wrazenie bryly
    table_k = {1: 0.5, 2: 0.52, 3: 0.48}[tier]
    table = scale_pts(outer, cx, cy, table_k, -0.35, -0.45)

    count = len(outer)
    if shape == "step":
        # szlif schodkowy: dwa pierscienie scianek rownoleglych do krawedzi
        mid_ring = scale_pts(outer, cx, cy, 0.76, -0.2, -0.25)
        for ring_out, ring_in, boost in ((outer, mid_ring, 0.0), (mid_ring, table, 0.12)):
            for k in range(count):
                a, b = ring_out[k], ring_out[(k + 1) % count]
                c, d = ring_in[(k + 1) % count], ring_in[k]
                mx, my = (a[0] + b[0] + c[0] + d[0]) / 4, (a[1] + b[1] + c[1] + d[1]) / 4
                lum = facet_light(cx, cy, mx, my)
                canvas.polygon([a, b, c, d], shade(pal, 0.40 + 0.40 * lum + boost))
    else:
        # korona: kazda krawedz -> dwa trojkaty z naprzemiennym blaskiem (efekt brylantu)
        for k in range(count):
            a, b = outer[k], outer[(k + 1) % count]
            ia, ib = table[k], table[(k + 1) % count]
            m = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
            mx, my = (a[0] + b[0] + ia[0] + ib[0]) / 4, (a[1] + b[1] + ia[1] + ib[1]) / 4
            lum = facet_light(cx, cy, mx, my)
            if tier == 1:
                # surowiec: jedna matowa scianka na krawedz
                canvas.polygon([a, b, ib, ia], shade(pal, 0.36 + 0.32 * lum + rng.uniform(-0.08, 0.08)))
            else:
                canvas.polygon([a, m, ia], shade(pal, 0.34 + 0.44 * lum))
                canvas.polygon([m, b, ib], shade(pal, 0.52 + 0.40 * lum))
                canvas.polygon([m, ib, ia], shade(pal, 0.20 + 0.36 * lum))

    # stolik: gradient od jasnego (lewa gora) do sredniego
    def table_shader(x, y):
        t = ((x - cx) * LIGHT[0] + (y - cy) * LIGHT[1]) / (r * table_k) * 0.5 + 0.5
        t = max(0.0, min(1.0, t))
        base = 0.50 if tier > 1 else 0.42
        return shade(pal, base + 0.36 * t)
    if tier > 1:
        # ciemniejsza obwodka stolika oddziela go od korony
        canvas.polygon(scale_pts(table, cx - 0.35, cy - 0.45, 1.12), shade(pal, 0.22), 0.8)
    canvas.polygon(table, None, 1.0, table_shader)

    if shape == "brilliant" or tier == 3:
        # gwiazdka na stoliku (star facets)
        tc = (cx - 0.35, cy - 0.45)
        tcount = len(table)
        for k in range(0, tcount, 2):
            a, b = table[k], table[(k + 1) % tcount]
            canvas.polygon([tc, a, b], shade(pal, 0.66), 0.35)

    if tier == 1:
        # pekniecie przez surowiec
        p0 = outer[rng.randrange(count)]
        crack = [(p0[0], p0[1]), (cx + rng.uniform(-1.5, 1.5), cy + rng.uniform(-1.5, 1.5))]
        x0, y0 = crack[0]
        x1, y1 = crack[1]
        nx, ny = -(y1 - y0), x1 - x0
        d = math.hypot(nx, ny) or 1.0
        nx, ny = nx / d * 0.28, ny / d * 0.28
        canvas.polygon([(x0 - nx, y0 - ny), (x1 - nx, y1 - ny), (x1 + nx, y1 + ny), (x0 + nx, y0 + ny)],
                       shade(pal, 0.05), 0.75)

    # odblask: maly jasny klin w lewym gornym rogu stolika
    hx, hy = cx - r * 0.32, cy - r * 0.38
    hl = r * (0.22 if tier > 1 else 0.16)
    canvas.polygon([(hx - hl, hy + hl * 0.2), (hx + hl * 0.2, hy - hl), (hx + hl * 0.6, hy - hl * 0.55),
                    (hx - hl * 0.55, hy + hl * 0.6)], (255, 255, 255), 0.85 if tier > 1 else 0.45)
    if tier > 1:
        canvas.ellipse(cx + r * 0.3, cy + r * 0.38, r * 0.09, r * 0.09, (255, 255, 255), 0.6, 12)

    gem = canvas.downsample()
    gem = outline(gem, tuple(c * 0.35 for c in pal["dark"]), 0.92)

    img = layers[0]
    for layer in layers[1:]:
        img = over(img, layer)
    img = over(img, gem)

    if tier == 3:
        img = over(img, sparkle(cx + r * 0.55, cy - r * 0.62, 4.6, soft=soft))
    if name == "diamond" and tier > 1:
        img = over(img, prism(cx, cy, r))
    return img


def sparkle(x, y, size, color=(255, 255, 255), soft=True):
    canvas = Canvas()
    w = size * 0.17
    canvas.polygon([(x, y - size), (x + w, y), (x, y + size), (x - w, y)], color, 0.95)
    canvas.polygon([(x - size, y), (x, y - w), (x + size, y), (x, y + w)], color, 0.95)
    canvas.ellipse(x, y, size * 0.22, size * 0.22, color, 1.0, 12)
    img = canvas.downsample()
    if not soft:
        return img
    halo = glow(x, y, size * 0.9, color, 0.35)
    return over(halo, img)


def prism(cx, cy, r):
    """Teczowe blyski diamentu - kilka malych plamek w kolorach widma."""
    canvas = Canvas()
    spots = [(-0.45, 0.15, (255, 120, 140)), (0.35, -0.2, (120, 200, 255)),
             (0.1, 0.5, (255, 230, 120)), (-0.1, -0.55, (170, 255, 190))]
    for dx, dy, color in spots:
        canvas.ellipse(cx + dx * r, cy + dy * r, r * 0.1, r * 0.1, color, 0.55, 10)
    return canvas.downsample()


# --------------------------------------------------------------------------
# Narzedzia
# --------------------------------------------------------------------------
def rotated_rect(x0, y0, x1, y1, half_width):
    """Prostokat wzdluz odcinka (x0,y0)-(x1,y1) o podanej polowie szerokosci."""
    dx, dy = x1 - x0, y1 - y0
    d = math.hypot(dx, dy)
    nx, ny = -dy / d * half_width, dx / d * half_width
    return [(x0 + nx, y0 + ny), (x1 + nx, y1 + ny), (x1 - nx, y1 - ny), (x0 - nx, y0 - ny)]


def lerp_pt(a, b, t):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)


def draw_chisel(soft=True):
    canvas = Canvas()
    # os narzedzia: od dolnego lewego (koniec trzonka) do gornego prawego (ostrze)
    a, b = (6.0, 26.5), (25.5, 6.5)
    handle_end = lerp_pt(a, b, 0.5)
    ferrule_end = lerp_pt(a, b, 0.6)
    blade_end = lerp_pt(a, b, 0.92)

    wood = ((92, 52, 26), (150, 92, 48), (196, 136, 78))
    # trzonek: ciemny spod, jasna gorna krawedz
    canvas.polygon(rotated_rect(a[0], a[1], handle_end[0], handle_end[1], 2.6), wood[0])
    canvas.polygon(rotated_rect(a[0] - 0.3, a[1] - 0.3, handle_end[0] - 0.3, handle_end[1] - 0.3, 1.8), wood[1])
    canvas.polygon(rotated_rect(a[0] - 0.9, a[1] - 0.9, handle_end[0] - 0.9, handle_end[1] - 0.9, 0.55), wood[2], 0.85)
    canvas.ellipse(a[0], a[1], 2.5, 2.5, wood[0], 1.0, 20)
    canvas.ellipse(a[0] - 0.4, a[1] - 0.4, 1.6, 1.6, wood[1], 1.0, 20)
    # pierscien (mosiadz)
    brass = ((120, 84, 20), (214, 168, 64), (255, 230, 150))
    canvas.polygon(rotated_rect(handle_end[0], handle_end[1], ferrule_end[0], ferrule_end[1], 2.9), brass[0])
    canvas.polygon(rotated_rect(handle_end[0] - 0.3, handle_end[1] - 0.3, ferrule_end[0] - 0.3, ferrule_end[1] - 0.3, 2.1), brass[1])
    canvas.polygon(rotated_rect(handle_end[0] - 0.9, handle_end[1] - 0.9, ferrule_end[0] - 0.9, ferrule_end[1] - 0.9, 0.6), brass[2], 0.9)
    # ostrze: stal, zwezajace sie do skosnego szpica
    steel = ((70, 80, 92), (160, 172, 186), (236, 244, 252))
    dx, dy = b[0] - a[0], b[1] - a[1]
    d = math.hypot(dx, dy)
    nx, ny = -dy / d, dx / d
    base = ferrule_end
    tip = blade_end
    blade = [(base[0] + nx * 1.9, base[1] + ny * 1.9), (tip[0] + nx * 1.6, tip[1] + ny * 1.6),
             (b[0] + nx * 0.2, b[1] + ny * 0.2), (tip[0] - nx * 1.6, tip[1] - ny * 1.6),
             (base[0] - nx * 1.9, base[1] - ny * 1.9)]
    canvas.polygon(blade, steel[0])
    inner = [(base[0] + nx * 1.1 - 0.2, base[1] + ny * 1.1 - 0.2), (tip[0] + nx * 0.9, tip[1] + ny * 0.9),
             (b[0] - 0.6, b[1] + 0.6), (tip[0] - nx * 0.6, tip[1] - ny * 0.6),
             (base[0] - nx * 1.1, base[1] - ny * 1.1)]
    canvas.polygon(inner, steel[1])
    canvas.polygon(rotated_rect(base[0] - 0.7, base[1] - 0.7, tip[0] - 0.4, tip[1] - 0.4, 0.45), steel[2], 0.9)

    tool = outline(canvas.downsample(), (24, 18, 14), 0.92)
    img = over(shadow(16.5, 25.0, 11.0, 3.2, 0.45 if soft else 0.0), tool)
    # magiczny rozblysk na szpicu
    if soft:
        img = over(img, glow(b[0] - 0.5, b[1] + 0.5, 6.5, TOOL_TEAL, 0.55))
    img = over(img, sparkle(b[0] - 0.8, b[1] + 0.8, 4.2, (220, 255, 250), soft=soft))
    return img


def draw_remover(soft=True):
    canvas = Canvas()
    # szczypce jubilerskie: dwa ramiona zlaczone u gory po prawej, szpice w lewym dole
    hinge = (25.0, 7.0)
    tip_a, tip_b = (6.6, 22.4), (9.8, 25.6)
    spread_a, spread_b = (13.0, 12.4), (17.8, 17.4)
    steel = ((64, 72, 84), (150, 162, 178), (232, 240, 250))

    def arm(p_spread, p_tip, side):
        outer = [(hinge[0] + side * 0.4, hinge[1] - 1.4), p_spread, p_tip, (p_tip[0] + 0.9, p_tip[1] + 0.9),
                 (p_spread[0] + 1.6, p_spread[1] + 1.6), (hinge[0] + 1.4, hinge[1] + 0.4)]
        canvas.polygon(outer, steel[0])
        inner = scale_pts(outer, sum(p[0] for p in outer) / 6, sum(p[1] for p in outer) / 6, 0.62, -0.25, -0.25)
        canvas.polygon(inner, steel[1])
        canvas.polygon(rotated_rect(hinge[0] - 0.6, hinge[1] - 0.2, p_spread[0] + 0.2, p_spread[1] - 0.3, 0.35),
                       steel[2], 0.85)

    arm(spread_b, tip_b, -1)
    arm(spread_a, tip_a, 1)
    # nit na zawiasie
    canvas.ellipse(hinge[0] - 0.2, hinge[1] + 0.2, 2.3, 2.3, (120, 84, 20), 1.0, 20)
    canvas.ellipse(hinge[0] - 0.5, hinge[1] - 0.1, 1.4, 1.4, (226, 184, 86), 1.0, 20)
    # gumowe okladziny na srodku ramion (teal - kolor narzedzi socketow)
    grip = ((24, 96, 92), (60, 170, 156), (150, 236, 222))
    for p_spread, off in ((spread_a, 0.0), (spread_b, 0.0)):
        g0 = lerp_pt(hinge, p_spread, 0.28)
        g1 = lerp_pt(hinge, p_spread, 0.78)
        canvas.polygon(rotated_rect(g0[0] + 0.5, g0[1] + 0.4, g1[0] + 0.5, g1[1] + 0.4, 1.35), grip[0])
        canvas.polygon(rotated_rect(g0[0] + 0.2, g0[1] + 0.1, g1[0] + 0.2, g1[1] + 0.1, 0.75), grip[1])
    tool = outline(canvas.downsample(), (22, 22, 28), 0.92)

    # maly diament trzymany w szpicach
    gem = Canvas()
    gx, gy = 6.4, 25.6
    pts = shape_points("brilliant", gx, gy, 2.6)
    gem.polygon(pts, (150, 190, 220))
    gem.polygon(scale_pts(pts, gx, gy, 0.55, -0.3, -0.3), (250, 255, 255))
    gem_img = outline(gem.downsample(), (40, 60, 80), 0.9)

    img = over(shadow(16.0, 26.0, 11.0, 3.0, 0.45 if soft else 0.0), tool)
    if soft:
        img = over(img, glow(gx, gy, 6.0, TOOL_TEAL, 0.55))
    img = over(img, gem_img)
    img = over(img, sparkle(gx + 2.2, gy - 2.6, 3.2, (220, 255, 250), soft=soft))
    return img


def draw_empty_socket():
    """Pusty socket do wiersza podpowiedzi: wglebienie w metalowej oprawie."""
    canvas = Canvas()
    cx, cy = 16.0, 16.0
    canvas.ellipse(cx, cy, 11.5, 11.5, (60, 56, 50), 1.0)
    canvas.ellipse(cx - 0.6, cy - 0.6, 10.2, 10.2, (150, 140, 120), 1.0)
    canvas.ellipse(cx, cy, 9.0, 9.0, (96, 90, 78), 1.0)
    canvas.ellipse(cx + 0.7, cy + 0.7, 7.4, 7.4, (14, 14, 16), 1.0)
    canvas.ellipse(cx + 1.3, cy + 1.3, 6.2, 6.2, (30, 30, 34), 1.0)
    img = outline(canvas.downsample(), (10, 10, 10), 0.8)
    return img


# --------------------------------------------------------------------------
# Wyjscie
# --------------------------------------------------------------------------
def all_icons(soft=True):
    icons = []
    for name in GEMS:
        for tier in TIERS:
            icons.append(("%s_%d" % (name, tier), lambda n=name, t=tier: draw_gem(n, t, soft)))
    icons.append(("chisel", lambda: draw_chisel(soft)))
    icons.append(("remover", lambda: draw_remover(soft)))
    if soft:
        # pusty socket jest tylko w podpowiedzi - nie jest przedmiotem
        icons.append(("empty", draw_empty_socket))
    return icons


def hard(img, threshold=0.5):
    """Twarda krawedz pod Tibia.spr: piksel pelny albo przezroczysty."""
    return [(r, g, b, 1.0) if a >= threshold else (0, 0, 0, 0) for r, g, b, a in img]


def write_preview(path, images, scale=4, columns=6):
    """Arkusz podgladu: kazda ikona na tle slotu, powiekszona bez wygladzania."""
    cell = SIZE * scale + 8
    rows = (len(images) + columns - 1) // columns
    w, h = columns * cell, rows * cell
    bg = (34, 34, 38)
    slot = (58, 56, 52)
    pixels = [[bg for _ in range(w)] for _ in range(h)]
    for index, (_, img) in enumerate(images):
        ox = (index % columns) * cell + 4
        oy = (index // columns) * cell + 4
        for y in range(SIZE * scale):
            for x in range(SIZE * scale):
                r, g, b, a = img[(y // scale) * SIZE + (x // scale)]
                base = slot
                pixels[oy + y][ox + x] = (base[0] * (1 - a) + r * a, base[1] * (1 - a) + g * a, base[2] * (1 - a) + b * a)
    raw = bytearray()
    for row in pixels:
        raw.append(0)
        for r, g, b in row:
            raw += bytes((clamp8(r), clamp8(g), clamp8(b), 255))
    png_bytes(path, w, h, raw)


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[1])
    parser.add_argument("--preview", help="zapisz arkusz podgladu pod ta sciezka")
    parser.add_argument("--out", default=OUT_DIR)
    parser.add_argument("--sprites", help="zapisz wersje pod Tibia.spr (twarda krawedz) do tego katalogu")
    args = parser.parse_args()

    images = []
    if args.sprites:
        os.makedirs(args.sprites, exist_ok=True)
        for name, draw in all_icons(soft=False):
            img = hard(draw())
            write_png(os.path.join(args.sprites, name + ".png"), img)
            images.append((name, img))
        if args.preview:
            write_preview(args.preview, images)
        print("zapisano %d sprite'ow do %s" % (len(images), args.sprites))
        return

    os.makedirs(args.out, exist_ok=True)
    for name, draw in all_icons():
        img = draw()
        if name in CLIENT_ICONS:
            write_png(os.path.join(args.out, name + ".png"), img)
        images.append((name, img))
    if args.preview:
        write_preview(args.preview, images)
    print("zapisano %s do %s" % (", ".join(sorted(CLIENT_ICONS)), args.out))


if __name__ == "__main__":
    main()
