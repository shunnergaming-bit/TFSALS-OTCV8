#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
make-fate-search-ring.py - pierscien wokol wezla znalezionego wyszukiwarka w oknie Fate.

Uruchamiac NA VPS:

    python3 ~/tfs1098/client/make-fate-search-ring.py

Zapisuje:
    ~/tfs1098/client/otcv8-dev-master/modules/game_fate/search_ring.png

Pierscien jest BIALY z miekka poswiata - kolor nadaje klient przez image-color
(styl FateSearchRing w fate.otui, stale SEARCH_RING_* w fate.lua). Dzieki temu
jeden plik obsluguje i zwykle trafienie, i trafienie wskazane przyciskiem Next.

Tylko biblioteka standardowa (zlib + struct): na VPS nie ma PIL ani numpy.
Skrypt jest poza katalogiem publikowanym przez publish-client.py - gracz dostaje
tylko gotowy PNG.
"""

import math
import os
import struct
import zlib

SIZE = 128          # bok obrazka
SS = 4              # supersampling krawedzi pierscienia

R_OUT = 56.0        # promien zewnetrzny pierscienia
R_IN = 47.0         # promien wewnetrzny
GLOW_OUT = 7.5      # zasieg poswiaty na zewnatrz
GLOW_IN = 5.0       # zasieg poswiaty do srodka
GLOW_ALPHA = 0.55   # sila poswiaty przy krawedzi pierscienia

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                   "otcv8-dev-master", "modules", "game_fate", "search_ring.png")


def ring_coverage(cx, cy):
    """Ulamek piksela (cx, cy) pokryty pierscieniem - supersampling SS x SS."""
    hit = 0
    for sy in range(SS):
        for sx in range(SS):
            x = cx + (sx + 0.5) / SS - SIZE / 2.0
            y = cy + (sy + 0.5) / SS - SIZE / 2.0
            r = math.hypot(x, y)
            if R_IN <= r <= R_OUT:
                hit += 1
    return hit / float(SS * SS)


def glow(r):
    """Poswiata wygasajaca na zewnatrz i do srodka od krawedzi pierscienia."""
    if r > R_OUT:
        t = (r - R_OUT) / GLOW_OUT
    elif r < R_IN:
        t = (R_IN - r) / GLOW_IN
    else:
        return GLOW_ALPHA
    if t >= 1.0:
        return 0.0
    return GLOW_ALPHA * (1.0 - t) ** 2


def build():
    rows = []
    for py in range(SIZE):
        row = bytearray([0])  # filtr PNG: brak
        for px in range(SIZE):
            r = math.hypot(px + 0.5 - SIZE / 2.0, py + 0.5 - SIZE / 2.0)
            ring = ring_coverage(px, py)
            alpha = ring + (1.0 - ring) * glow(r)
            row += bytes((255, 255, 255, int(round(max(0.0, min(1.0, alpha)) * 255))))
        rows.append(bytes(row))
    return b"".join(rows)


def chunk(kind, data):
    body = kind + data
    return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)


def write_png(path, raw):
    header = struct.pack(">IIBBBBB", SIZE, SIZE, 8, 6, 0, 0, 0)  # 8 bit, RGBA
    png = (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
           + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))
    with open(path, "wb") as f:
        f.write(png)


if __name__ == "__main__":
    write_png(OUT, build())
    print("zapisano", OUT)
