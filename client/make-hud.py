#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
make-hud.py - grafika paska doswiadczenia w srodkowym bloku dolu ekranu.

Uruchamiac NA VPS:

    python3 ~/tfs1098/client/make-hud.py

Zapisuje do ~/tfs1098/client/otcv8-dev-master/data/images/game/orbs/:

  level_ring.png - kolko 32x32 pod numer poziomu: ciemny srodek i metalowa obwodka
                   w tym samym stylu co obwodka kul (make-orbs.py, make_frame)
  exp_gloss.png  - polysk rozciagany na calym pasku: jasna gora, przyciemniony dol

Style, ktore ich uzywaja: ExperienceHud w data/styles/35-orbs.otui.

Tylko biblioteka standardowa (zlib + struct): na VPS nie ma PIL ani numpy, dlatego
to osobny plik, a nie dopisek do make-orbs.py. Skrypt jest poza katalogiem
publikowanym przez publish-client.py - gracz dostaje tylko gotowe PNG.
"""

import math
import os
import struct
import zlib

SS = 6                      # supersampling krawedzi

RING_SIZE = 32              # bok kolka; = size widgetu levelRing
RING_OUT = 15.5             # zewnetrzny promien obwodki
RING_IN = 12.5              # wewnetrzny promien obwodki = promien ciemnego srodka

GLOSS_W = 4                 # rozciagany w poziomie, wiec szerokosc bez znaczenia
GLOSS_H = 12                # = height paska expTrack / expBar

OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                       "otcv8-dev-master", "data", "images", "game", "orbs")


def clamp(value, low=0.0, high=1.0):
    return max(low, min(high, value))


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def ring_sample(x, y):
    """Kolor i krycie jednej probki; x, y liczone od srodka kolka."""
    r = math.hypot(x, y)
    if r > RING_OUT:
        return (0.0, 0.0, 0.0), 0.0

    if r >= RING_IN:
        # metal: jasniej u gory-lewej, ciemniej u dolu-prawej (jak obwodka kul)
        lit = clamp(0.5 - (x + y) / (2.0 * RING_OUT) * 1.1)
        col = mix((34.0, 30.0, 26.0), (196.0, 170.0, 110.0), lit ** 1.4)
        # ciemne kreski na obu krawedziach obwodki
        edge = min(RING_OUT - r, r - RING_IN)
        col = mix((10.0, 9.0, 8.0), col, clamp(edge / 0.9))
        return col, 1.0

    # srodek: prawie czarny, odrobine jasniejszy u gory, zeby nie byl plaska plama
    t = clamp(0.5 - y / (2.0 * RING_IN))
    return mix((9.0, 9.0, 12.0), (30.0, 30.0, 38.0), t), 0.94


def build_ring():
    half = RING_SIZE / 2.0
    rows = []
    for py in range(RING_SIZE):
        row = bytearray([0])  # filtr PNG: brak
        for px in range(RING_SIZE):
            acc = [0.0, 0.0, 0.0]
            alpha = 0.0
            for sy in range(SS):
                for sx in range(SS):
                    col, a = ring_sample(px + (sx + 0.5) / SS - half,
                                         py + (sy + 0.5) / SS - half)
                    for i in range(3):
                        acc[i] += col[i] * a
                    alpha += a
            if alpha > 0.0:
                rgb = [int(round(clamp(acc[i] / alpha, 0.0, 255.0))) for i in range(3)]
            else:
                rgb = [0, 0, 0]
            row += bytes(rgb + [int(round(alpha / (SS * SS) * 255))])
        rows.append(bytes(row))
    return b"".join(rows)


def build_gloss():
    rows = []
    for py in range(GLOSS_H):
        t = (py + 0.5) / GLOSS_H          # 0 = gora, 1 = dol
        if t < 0.5:
            # bialy polysk gasnacy do polowy wysokosci
            rgb, alpha = (255, 255, 255), 0.34 * (1.0 - t / 0.5) ** 1.5
        else:
            # cien narastajacy ku dolowi
            rgb, alpha = (0, 0, 0), 0.42 * ((t - 0.5) / 0.5) ** 1.3
        row = bytearray([0])
        for _ in range(GLOSS_W):
            row += bytes(list(rgb) + [int(round(clamp(alpha) * 255))])
        rows.append(bytes(row))
    return b"".join(rows)


def chunk(kind, data):
    body = kind + data
    return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)


def write_png(path, width, height, raw):
    header = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)  # 8 bit, RGBA
    png = (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
           + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))
    with open(path, "wb") as f:
        f.write(png)
    print("%-16s %5d B" % (os.path.basename(path), len(png)))


if __name__ == "__main__":
    os.makedirs(OUT_DIR, exist_ok=True)
    write_png(os.path.join(OUT_DIR, "level_ring.png"), RING_SIZE, RING_SIZE, build_ring())
    write_png(os.path.join(OUT_DIR, "exp_gloss.png"), GLOSS_W, GLOSS_H, build_gloss())
