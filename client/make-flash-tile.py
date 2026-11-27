#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
make-flash-tile.py - jednolity kafelek dla list w oknie Outfits (outfity, wierzchowce,
presety...) zrobiony z grafiki przycisku.

Uruchamiac NA VPS:

    python3 ~/tfs1098/client/make-flash-tile.py

Czyta stan "normal" (gorne 22 x 23 px) z:
    otcv8-dev-master/layouts/mobile/images/ui/button.png   (layout Flash)
    otcv8-dev-master/data/images/ui/button.png             (grafika domyslna)
i zapisuje obok kazdego z nich tile.png. Uzywa ich PresetButton i SelectionButton
w data/styles/40-outfitwindow.otui (image-source: /images/ui/tile, image-border: 4).

Po co: klient NIE rozciaga srodka grafiki z image-border, tylko go POWIELA. Przycisk
Flash ma ozdobna ramke grubosci 4 px i fakture w srodku, a kafelki braly go z ramka
3 px - na kafelku 100 px jasna linia ramki i faktura powtarzaly sie co 17 px i kafelek
wygladal jak w kratke. Tutaj ramka zostaje piksel w piksel, a wszystko, co klient
powiela, jest ujednolicone: srodek dostaje jeden kolor (srednia), krawedzie staja sie
rowne wzdluz kierunku powielania.

Tylko biblioteka standardowa (zlib + struct): na VPS nie ma PIL ani numpy.
Skrypt jest poza katalogiem publikowanym przez publish-client.py - gracz dostaje
tylko gotowe PNG.
"""

import os
import struct
import zlib

BORDER = 4          # = image-border w stylu; tyle pikseli ramki zostaje bez zmian w rogach
WIDTH, HEIGHT = 22, 23

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "otcv8-dev-master")
TARGETS = [
    os.path.join(ROOT, "layouts", "mobile", "images", "ui"),
    os.path.join(ROOT, "data", "images", "ui"),
]


def read_png(path):
    """Piksele RGBA z PNG 8-bitowego bez przeplotu (wszystkie typy koloru)."""
    data = open(path, "rb").read()
    pos, idat, palette, alpha = 8, b"", None, None
    while pos < len(data):
        length, kind = struct.unpack(">I4s", data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if kind == b"IHDR":
            width, height, depth, ctype, _, _, interlace = struct.unpack(">IIBBBBB", body)
        elif kind == b"IDAT":
            idat += body
        elif kind == b"PLTE":
            palette = body
        elif kind == b"tRNS":
            alpha = body
    if depth != 8 or interlace != 0:
        raise ValueError("%s: obslugiwany jest tylko PNG 8-bitowy bez przeplotu" % path)
    channels = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[ctype]
    raw = zlib.decompress(idat)
    stride = width * channels
    previous = bytearray(stride)
    rows, offset = [], 0
    for _ in range(height):
        kind = raw[offset]
        line = bytearray(raw[offset + 1:offset + 1 + stride])
        offset += 1 + stride
        for x in range(stride):
            left = line[x - channels] if x >= channels else 0
            up = previous[x]
            corner = previous[x - channels] if x >= channels else 0
            if kind == 1:
                line[x] = (line[x] + left) & 255
            elif kind == 2:
                line[x] = (line[x] + up) & 255
            elif kind == 3:
                line[x] = (line[x] + (left + up) // 2) & 255
            elif kind == 4:
                p = left + up - corner
                pa, pb, pc = abs(p - left), abs(p - up), abs(p - corner)
                line[x] = (line[x] + (left if pa <= pb and pa <= pc else up if pb <= pc else corner)) & 255
        previous = line
        row = []
        for x in range(width):
            v = line[x * channels:(x + 1) * channels]
            if ctype == 6:
                row.append((v[0], v[1], v[2], v[3]))
            elif ctype == 2:
                row.append((v[0], v[1], v[2], 255))
            elif ctype == 3:
                a = alpha[v[0]] if alpha and v[0] < len(alpha) else 255
                row.append((palette[v[0] * 3], palette[v[0] * 3 + 1], palette[v[0] * 3 + 2], a))
            elif ctype == 0:
                row.append((v[0], v[0], v[0], 255))
            else:
                row.append((v[0], v[0], v[0], v[1]))
        rows.append(row)
    return width, height, rows


def average(pixels):
    count = len(pixels)
    return tuple(int(round(sum(p[i] for p in pixels) / float(count))) for i in range(4))


def build_tile(rows):
    tile = [list(row[:WIDTH]) for row in rows[:HEIGHT]]
    inner_x = range(BORDER, WIDTH - BORDER)
    inner_y = range(BORDER, HEIGHT - BORDER)

    # srodek: jeden kolor
    centre = average([tile[y][x] for y in inner_y for x in inner_x])
    for y in inner_y:
        for x in inner_x:
            tile[y][x] = centre

    # gorna i dolna krawedz powielaja sie w poziomie: kazdy wiersz rowny na calej dlugosci
    for y in list(range(BORDER)) + list(range(HEIGHT - BORDER, HEIGHT)):
        colour = average([tile[y][x] for x in inner_x])
        for x in inner_x:
            tile[y][x] = colour

    # lewa i prawa krawedz powielaja sie w pionie: kazda kolumna rowna na calej wysokosci
    for x in list(range(BORDER)) + list(range(WIDTH - BORDER, WIDTH)):
        colour = average([tile[y][x] for y in inner_y])
        for y in inner_y:
            tile[y][x] = colour
    return tile, centre


def chunk(kind, data):
    body = kind + data
    return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)


def write_png(path, tile):
    raw = b"".join(b"\x00" + b"".join(bytes(p) for p in row) for row in tile)
    header = struct.pack(">IIBBBBB", WIDTH, HEIGHT, 8, 6, 0, 0, 0)  # 8 bit, RGBA
    png = (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
           + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))
    with open(path, "wb") as f:
        f.write(png)
    return len(png)


if __name__ == "__main__":
    for directory in TARGETS:
        source = os.path.join(directory, "button.png")
        width, height, rows = read_png(source)
        if width != WIDTH or height < HEIGHT:
            raise SystemExit("%s: spodziewany atlas 22 x 69, jest %d x %d" % (source, width, height))
        tile, centre = build_tile(rows)
        size = write_png(os.path.join(directory, "tile.png"), tile)
        print("%-62s srodek #%02x%02x%02x, %d B" % (os.path.relpath(os.path.join(directory, "tile.png"), ROOT),
                                                   centre[0], centre[1], centre[2], size))
