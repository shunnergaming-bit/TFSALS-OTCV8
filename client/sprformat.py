# -*- coding: utf-8 -*-
"""
sprformat.py - wspolny odczyt formatu Tibia.spr dla skryptow w client/.

Tibia.spr moze byc zapisany bez kanalu alfa (piksel = 3 bajty RGB) albo z alfa
(4 bajty RGBA). Klient czyta go wedlug feature'a GameSpritesAlphaChannel
w modules/game_features/features.lua - plik i feature MUSZA sie zgadzac, inaczej
caly obraz w grze to szum (21.11.2026: spr RGBA przy wylaczonym feature).

spr_alpha() sprawdza obie strony: sam plik (probka sprite'ow) i features.lua.
Gdy sie nie zgadzaja, przerywa - lepiej nie zapisac nic niz dopisac sprite'y
w zlym formacie.
"""

import os
import re
import struct
import zlib

ROOT = os.path.join(os.path.expanduser("~"), "tfs1098")
CLIENT = os.path.join(ROOT, "client", "otcv8-dev-master")
FEATURES = os.path.join(CLIENT, "modules", "game_features", "features.lua")

_ALPHA_LINE = re.compile(r"^\s*g_game\.enableFeature\(\s*GameSpritesAlphaChannel\s*\)", re.M)


def features_alpha(features_path=FEATURES):
    """True, gdy features.lua wlacza GameSpritesAlphaChannel (linia nie jest komentarzem)."""
    with open(features_path, encoding="utf-8") as f:
        return bool(_ALPHA_LINE.search(f.read()))


def _record_ok(rec, bpp):
    size = struct.unpack_from("<H", rec, 3)[0]
    pos, end, read, pixels = 5, 5 + size, 0, 0
    while read < size:
        if pos + 4 > end:
            return False
        transparent, colored = struct.unpack_from("<HH", rec, pos)
        pos += 4 + colored * bpp
        read += 4 + colored * bpp
        pixels += transparent + colored
        if pos > end or pixels > 1024:
            return False
    return read == size


def detect_alpha(spr_path, samples=400):
    """Format pliku na podstawie probki sprite'ow: True = RGBA, False = RGB."""
    rgb = rgba = seen = 0
    with open(spr_path, "rb") as f:
        _, count = struct.unpack("<II", f.read(8))
        step = max(1, count // samples)
        for sprite_id in range(1, count + 1, step):
            f.seek(8 + (sprite_id - 1) * 4)
            address = struct.unpack("<I", f.read(4))[0]
            if not address:
                continue
            f.seek(address)
            head = f.read(5)
            if len(head) < 5:
                # adres za koncem pliku = plik uciety (np. przerwane wgrywanie przez scp)
                raise SystemExit("%s: plik jest uciety (sprite %d wskazuje poza koniec, %d B) - wgraj go jeszcze raz"
                                 % (spr_path, sprite_id, os.path.getsize(spr_path)))
            rec = head + f.read(struct.unpack_from("<H", head, 3)[0])
            seen += 1
            rgb += _record_ok(rec, 3)
            rgba += _record_ok(rec, 4)
    if not seen:
        raise SystemExit("%s: brak sprite'ow do sprawdzenia formatu" % spr_path)
    if rgba == seen and rgb < seen:
        return True
    if rgb == seen and rgba < seen:
        return False
    raise SystemExit("%s: nie da sie ustalic formatu (RGB ok: %d, RGBA ok: %d z %d)" % (spr_path, rgb, rgba, seen))


def spr_alpha(spr_path, features_path=FEATURES):
    """Format spr zgodny z features.lua albo przerwanie z opisem rozjazdu."""
    in_file = detect_alpha(spr_path)
    in_features = features_alpha(features_path)
    if in_file != in_features:
        raise SystemExit(
            "ROZJAZD: %s jest %s, a features.lua ma GameSpritesAlphaChannel %s. "
            "Klient pokazalby szum - popraw jedno albo drugie przed dalsza praca."
            % (spr_path, "RGBA" if in_file else "RGB", "wlaczone" if in_features else "wylaczone"))
    return in_file


# ---------------------------------------------------------------------------------
# Piksele sprite'a i obrazki podgladu - czysty python3 (na VPS-ie nie ma PIL).
# Uzywaja ich dump-effects.py i merge-effects.py (22.11.2026, notes/27-efekty-ra.md).
# ---------------------------------------------------------------------------------
def decode_record(rec, alpha):
    """Rekord sprite'a (klucz koloru, rozmiar, przebiegi) -> bytearray 32x32 RGBA (4096 B)."""
    pixels = bytearray(4096)
    if not rec:
        return pixels
    size = struct.unpack_from("<H", rec, 3)[0]
    bpp = 4 if alpha else 3
    pos, end, index = 5, 5 + size, 0
    while pos + 4 <= end and index < 1024:
        transparent, colored = struct.unpack_from("<HH", rec, pos)
        pos += 4
        index += transparent
        for _ in range(colored):
            if index < 1024 and pos + bpp <= end:
                pixels[index * 4:index * 4 + 3] = rec[pos:pos + 3]
                pixels[index * 4 + 3] = rec[pos + 3] if alpha else 255
            pos += bpp
            index += 1
    return pixels


def encode_record(pixels):
    """32x32 RGBA (4096 B) -> rekord RGBA. Piksel o alfie 0 jest przezroczysty, koncowych
    przezroczystych sie nie zapisuje (tak samo czyta SpriteManager i pisze custom-items.py)."""
    if len(pixels) != 4096:
        raise SystemExit("encode_record: sprite musi miec 32x32 RGBA")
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
        body += pixels[first * 4:index * 4]
    return b"\xff\x00\xff" + struct.pack("<H", len(body)) + bytes(body)


def _png_chunk(tag, body):
    return struct.pack(">I", len(body)) + tag + body + struct.pack(">I", zlib.crc32(tag + body) & 0xFFFFFFFF)


def _png_rows(width, height, rgba):
    stride = width * 4
    raw = bytearray()
    for y in range(height):
        raw.append(0)
        raw += rgba[y * stride:(y + 1) * stride]
    return zlib.compress(bytes(raw), 9)


def write_png(path, width, height, rgba):
    """Zapisuje obraz RGBA (bytes/bytearray, width*height*4) jako PNG."""
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(_png_chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)))
        f.write(_png_chunk(b"IDAT", _png_rows(width, height, rgba)))
        f.write(_png_chunk(b"IEND", b""))


def write_apng(path, width, height, frames, delays_ms):
    """Animowany PNG (APNG, petla bez konca): frames = lista obrazow RGBA tej samej wielkosci,
    delays_ms = czas kazdej klatki. Przegladarki i podglad w aplikacji odtwarzaja go jak GIF,
    ale z pelna alfa i bez palety."""
    sequence = 0
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(_png_chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)))
        f.write(_png_chunk(b"acTL", struct.pack(">II", len(frames), 0)))
        for index, frame in enumerate(frames):
            # caly obraz, bez przesuniecia; dispose 0 (zostaw), blend 0 (podmien)
            f.write(_png_chunk(b"fcTL", struct.pack(">IIIIIHHBB", sequence, width, height, 0, 0,
                                                    max(1, int(delays_ms[index])), 1000, 0, 0)))
            sequence += 1
            data = _png_rows(width, height, frame)
            if index == 0:
                f.write(_png_chunk(b"IDAT", data))
            else:
                f.write(_png_chunk(b"fdAT", struct.pack(">I", sequence) + data))
                sequence += 1
        f.write(_png_chunk(b"IEND", b""))
