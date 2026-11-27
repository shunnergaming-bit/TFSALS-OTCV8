#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
spr-to-rgb.py - kopia Tibia.spr BEZ kanalu alfa (piksel = 3 bajty RGB) dla edytora map.

Klient gry czyta Tibia.spr w formacie RGBA (GameSpritesAlphaChannel, od 21.11.2026). Edytor map
usera (Remere's Map Editor bez opcji "Transparency") czyta tylko RGB - z plikiem RGBA pokazuje
pionowe paski zamiast grafiki. Ten skrypt robi z pliku klienta osobna kopie RGB:

    python3 ~/tfs1098/client/spr-to-rgb.py                 # -> ~/tfs1098/editor-files/Tibia.spr
    python3 ~/tfs1098/client/spr-to-rgb.py --out /sciezka/Tibia.spr

Pliku klienta NIE rusza i niczego nie publikuje - wynik lezy poza drzewem klienta. Polprzezroczyste
piksele (efekty, poswiaty) staja sie pelne albo znikaja (prog ALPHA_CUTOFF), bo RGB nie ma alfy.
Uruchamiac ponownie po kazdej zmianie Tibia.spr (nowe przedmioty z custom-items.py, efekty).
"""

import argparse
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sprformat  # noqa: E402

SRC = os.path.join(sprformat.CLIENT, "data", "things", "1098", "Tibia.spr")
OUT = os.path.join(sprformat.ROOT, "editor-files", "Tibia.spr")
ALPHA_CUTOFF = 96  # piksel o alfie ponizej progu znika, od progu w gore jest pelny


def drop_alpha(run):
    """Ciag pikseli RGBA -> RGB (bez czwartego bajtu)."""
    count = len(run) // 4
    out = bytearray(count * 3)
    out[0::3], out[1::3], out[2::3] = run[0::4], run[1::4], run[2::4]
    return out


def encode_rgb(pixels):
    """32x32 RGBA (alfa juz tylko 0 albo 255) -> rekord RGB."""
    last = 1023
    while last >= 0 and not pixels[last * 4 + 3]:
        last -= 1
    body = bytearray()
    index = 0
    while index <= last:
        start = index
        while index <= last and not pixels[index * 4 + 3]:
            index += 1
        first = index
        while index <= last and pixels[index * 4 + 3]:
            index += 1
        body += struct.pack("<HH", first - start, index - first)
        body += drop_alpha(pixels[first * 4:index * 4])
    return b"\xff\x00\xff" + struct.pack("<H", len(body)) + bytes(body)


def convert(rec):
    """Rekord RGBA -> rekord RGB. Szybka droga: wszystkie piksele pelne (zwykle sprite'y)."""
    size = struct.unpack_from("<H", rec, 3)[0]
    pos, end = 5, 5 + size
    body = bytearray()
    while pos + 4 <= end:
        transparent, colored = struct.unpack_from("<HH", rec, pos)
        run = rec[pos + 4:pos + 4 + colored * 4]
        if len(run) != colored * 4 or run[3::4].count(255) != colored:
            break  # polprzezroczyste piksele albo uciety rekord: wolna droga
        body += rec[pos:pos + 4]
        body += drop_alpha(run)
        pos += 4 + colored * 4
    else:
        return rec[:3] + struct.pack("<H", len(body)) + bytes(body), False
    pixels = sprformat.decode_record(rec, True)
    for index in range(3, 4096, 4):
        pixels[index] = 255 if pixels[index] >= ALPHA_CUTOFF else 0
    return encode_rgb(pixels), True


def main():
    parser = argparse.ArgumentParser(description="Kopia Tibia.spr w formacie RGB dla edytora map")
    parser.add_argument("--src", default=SRC)
    parser.add_argument("--out", default=OUT)
    args = parser.parse_args()

    if os.path.abspath(args.out).startswith(os.path.abspath(sprformat.CLIENT) + os.sep):
        raise SystemExit("wynik nie moze lezec w drzewie klienta - poszedlby do graczy przy publikacji")
    if not sprformat.detect_alpha(args.src):
        raise SystemExit("%s jest juz w formacie RGB - nie ma czego przerabiac" % args.src)

    os.makedirs(os.path.dirname(args.out), exist_ok=True)
    with open(args.src, "rb") as src:
        signature, count = struct.unpack("<II", src.read(8))
        addresses = struct.unpack("<%dI" % count, src.read(count * 4))
        data = src.read()
    base = 8 + count * 4

    out_addresses = [0] * count
    chunks, position, blended = [], base, 0
    for index, address in enumerate(addresses):
        if not address:
            continue
        offset = address - base
        size = struct.unpack_from("<H", data, offset + 3)[0]
        rec, slow = convert(data[offset:offset + 5 + size])
        blended += slow
        out_addresses[index] = position
        chunks.append(rec)
        position += len(rec)

    temporary = args.out + ".tmp"
    with open(temporary, "wb") as out:
        out.write(struct.pack("<II", signature, count))
        out.write(struct.pack("<%dI" % count, *out_addresses))
        for rec in chunks:
            out.write(rec)
    os.replace(temporary, args.out)

    if sprformat.detect_alpha(args.out):
        raise SystemExit("wynik nadal wyglada na RGBA - nie uzywac")
    print("sprite'ow: %d (w tym %d z polprzezroczystymi pikselami, przerobionych progiem %d)"
          % (count, blended, ALPHA_CUTOFF))
    print("zapisano %s (%.1f MB, RGB)" % (args.out, os.path.getsize(args.out) / 1048576.0))


if __name__ == "__main__":
    main()
