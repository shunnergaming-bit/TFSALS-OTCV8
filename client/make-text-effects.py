#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
make-text-effects.py - wlasne napisy-efekty w stylu efektu 612 z klienta RA ("LEVEL UP!"):
pochylony, gruby napis z dwukolorowym konturem i czterostopniowym cieniowaniem, ktory przez
9 klatek po 100 ms unosi sie skosem w gore, a spod niego sypia sie iskry. Notatka:
notes/27-efekty-ra.md.

    python3 client/make-text-effects.py --preview <katalog>     # podglad: klatki + animacja (APNG)
    python3 client/make-text-effects.py --build                 # zapisuje paczke do ~/tfs1098/packs/

Napisy i kolory sa w client/text-effects.json (lista "packs": plik paczki + efekty w kolejnosci
numerow). Paczke dolacza do Tibia.dat/.spr client/merge-effects.py --pack <plik> - efekty dostaja
kolejne wolne numery, w kolejnosci z json.

WAZNE: dolaczona paczka jest nie do ruszenia (rejestr packs/merged.json zna ja po sha1, a numery
efektow sa juz u graczy i w skryptach). Nowe napisy = NOWY wpis w "packs" z nowym plikiem, nigdy
dopisywanie do starego; --build nie nadpisuje istniejacego pliku.

Uklad jak we wzorze: efekt ma 2 kratki wysokosci i 2-4 szerokosci (dobierane do dlugosci napisu),
kotwica w prawej dolnej kratce (tam, gdzie serwer wysyla efekt), napis nad nia i na lewo od niej.
Czysty python3 (na VPS-ie nie ma PIL).
"""

import argparse
import colorsys
import hashlib
import importlib.util
import json
import os
import random
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import sprformat  # noqa: E402

DEFINITIONS = os.path.join(HERE, "text-effects.json")
PACKS = os.path.join(sprformat.ROOT, "packs")

PHASES = 9
FRAME_MS = 100
# przesuniecie napisu w kolejnych klatkach (w lewo i w gore), jak we wzorze: 7 = 5, 8 = 6
DRIFT = (0, 1, 2, 3, 4, 5, 6, 5, 6)
BOTTOM_ROW = 51          # dolny kontur napisu w klatce 0 (wzor: wiersze 37-51 przy dwoch liniach)
LINE_PITCH = 7           # 6 wierszy liter + 1 wspolny wiersz konturu
LETTER_GAP = 2           # kontur lewej litery + kontur prawej (wzor: srednio 7,8 px na litere, tu 8)
SPACE = 4

# indeksy palety: 4 stopnie wypelnienia (od najjasniejszego) i 2 kontury
HI, LIGHT, MID, DARK, EDGE, SHADOW = range(6)
# dokladna paleta wzoru (efekt 612) - kolor "gold"
GOLD = [(0xE8, 0xDA, 0x61), (0xD9, 0xC6, 0x25), (0xD6, 0xA0, 0x2C), (0xBE, 0x80, 0x15),
        (0x57, 0x3C, 0x1C), (0x31, 0x24, 0x14)]

# Kroj: 6 wierszy, kreski pionowe 2 px, gorna belka 2 wiersze (jasny pas u gory, jak we wzorze);
# pochylenie i cieniowanie dochodza przy rysowaniu. Szerokosc znaku dowolna.
# Probowane 22.11.2026: kreski 3 px i odstep 1 px (ciezar dokladnie jak w 612) - napis zlewal sie
# w jedna sztabe i nie dalo sie go przeczytac; ten wariant jest czytelny przy tej samej bryle.
FONT = {
    "A": (".XXXX.", "XXXXXX", "XX..XX", "XXXXXX", "XX..XX", "XX..XX"),
    "B": ("XXXXX.", "XX..XX", "XXXXX.", "XX..XX", "XX..XX", "XXXXX."),
    "C": (".XXXXX", "XXXXXX", "XX....", "XX....", "XX....", ".XXXXX"),
    "D": ("XXXXX.", "XXXXXX", "XX..XX", "XX..XX", "XX..XX", "XXXXX."),
    "E": ("XXXXXX", "XXXXXX", "XX....", "XXXXX.", "XX....", "XXXXXX"),
    "F": ("XXXXXX", "XXXXXX", "XX....", "XXXXX.", "XX....", "XX...."),
    "G": (".XXXXX", "XXXXXX", "XX....", "XX.XXX", "XX..XX", ".XXXXX"),
    "H": ("XX..XX", "XX..XX", "XXXXXX", "XXXXXX", "XX..XX", "XX..XX"),
    "I": ("XX", "XX", "XX", "XX", "XX", "XX"),     # bez szeryfow: po pochyleniu szeryfy robily z niej "Z"
    "J": ("....XX", "....XX", "....XX", "XX..XX", "XX..XX", ".XXXX."),
    "K": ("XX..XX", "XX.XX.", "XXXX..", "XXXXX.", "XX.XXX", "XX..XX"),
    "L": ("XX....", "XX....", "XX....", "XX....", "XXXXXX", "XXXXXX"),
    "M": ("XX...XX", "XXX.XXX", "XXXXXXX", "XX.X.XX", "XX...XX", "XX...XX"),
    "N": ("XX..XX", "XXX.XX", "XXXXXX", "XX.XXX", "XX..XX", "XX..XX"),
    "O": (".XXXX.", "XXXXXX", "XX..XX", "XX..XX", "XX..XX", ".XXXX."),
    "P": ("XXXXX.", "XXXXXX", "XX..XX", "XXXXX.", "XX....", "XX...."),
    "Q": (".XXXX.", "XXXXXX", "XX..XX", "XX.XXX", ".XXXX.", "...XXX"),
    "R": ("XXXXX.", "XXXXXX", "XX..XX", "XXXXX.", "XX.XX.", "XX..XX"),
    "S": (".XXXXX", "XXXXXX", "XXX...", ".XXXX.", "...XXX", "XXXXX."),
    "T": ("XXXXXX", "XXXXXX", "..XX..", "..XX..", "..XX..", "..XX.."),
    "U": ("XX..XX", "XX..XX", "XX..XX", "XX..XX", "XXXXXX", ".XXXX."),
    "V": ("XX..XX", "XX..XX", "XX..XX", "XX..XX", ".XXXX.", "..XX.."),
    "W": ("XX...XX", "XX...XX", "XX.X.XX", "XXXXXXX", "XXX.XXX", "XX...XX"),
    "X": ("XX..XX", "XX..XX", ".XXXX.", ".XXXX.", "XX..XX", "XX..XX"),
    "Y": ("XX..XX", "XX..XX", ".XXXX.", "..XX..", "..XX..", "..XX.."),
    "Z": ("XXXXXX", "XXXXXX", "...XX.", "..XX..", ".XX...", "XXXXXX"),
    "0": (".XXXX.", "XXXXXX", "XX.XXX", "XXX.XX", "XX..XX", ".XXXX."),
    "1": (".XX.", "XXX.", ".XX.", ".XX.", ".XX.", "XXXX"),
    "2": (".XXXX.", "XXXXXX", "...XXX", ".XXXX.", "XX....", "XXXXXX"),
    "3": ("XXXXX.", "XXXXXX", ".XXXX.", "....XX", "....XX", "XXXXX."),
    "4": ("XX..XX", "XX..XX", "XXXXXX", "XXXXXX", "....XX", "....XX"),
    "5": ("XXXXXX", "XXXXXX", "XXXXX.", "....XX", "....XX", "XXXXX."),
    "6": (".XXXX.", "XXX...", "XXXXX.", "XX..XX", "XX..XX", ".XXXX."),
    "7": ("XXXXXX", "XXXXXX", "....XX", "...XX.", "..XX..", "..XX.."),
    "8": (".XXXX.", "XX..XX", ".XXXX.", "XX..XX", "XX..XX", ".XXXX."),
    "9": (".XXXX.", "XX..XX", "XX..XX", ".XXXXX", "...XXX", ".XXXX."),
    "!": ("XX", "XX", "XX", "XX", "..", "XX"),
    "?": (".XXXX.", "XXXXXX", "...XXX", "..XXX.", "......", "..XX.."),
    "+": ("......", "..XX..", "XXXXXX", "XXXXXX", "..XX..", "......"),
    "-": ("......", "......", "XXXXXX", "XXXXXX", "......", "......"),
    "%": ("XX...X", "XX..XX", "...XX.", "..XX..", "XX..XX", "X...XX"),
    ".": ("..", "..", "..", "..", "XX", "XX"),
    "'": ("XX", "XX", ".X", "..", "..", ".."),
}

# Iskry: (dx, dy, indeks palety)
SPARK_DOT = {"bright": ((0, 0, HI),), "mid": ((0, 0, MID),), "dim": ((0, 0, DARK),)}
SPARK_PLUS = ((0, -1, MID), (-1, 0, DARK), (0, 0, LIGHT), (1, 0, EDGE), (0, 1, DARK))
SPARK_SOFT = ((0, -1, EDGE), (-1, 0, EDGE), (0, 0, HI), (1, 0, EDGE), (0, 1, EDGE))
SPARK_STAR = ((0, 0, LIGHT), (1, 0, HI), (0, 1, HI), (1, 1, MID),
              (0, -1, EDGE), (1, -1, EDGE), (-1, 0, EDGE), (2, 0, EDGE),
              (-1, 1, EDGE), (2, 1, EDGE), (0, 2, EDGE), (1, 2, EDGE))


def fail(message):
    raise SystemExit("BLAD: " + message)


def load_script(name):
    """Importuje sasiedni skrypt z myslnikiem w nazwie (merge-effects.py, dump-effects.py)."""
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), os.path.join(HERE, name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


# ---------------------------------------------------------------------------------
# paleta
# ---------------------------------------------------------------------------------
def palette(color):
    """6 kolorow z jednego: "gold" = dokladna paleta wzoru, inaczej #rrggbb jako kolor glowny.
    Jak we wzorze cienie nie sa tylko ciemniejsze - barwa odchodzi od zoltego (zloto -> pomarancz,
    niebieski -> indygo, czerwien -> karmazyn), a najjasniejszy stopien blednie."""
    if color == "gold":
        return list(GOLD)
    if not (isinstance(color, str) and len(color) == 7 and color[0] == "#"):
        fail("kolor ma byc \"gold\" albo #rrggbb, jest %r" % (color,))
    red, green, blue = (int(color[i:i + 2], 16) / 255.0 for i in (1, 3, 5))
    hue, saturation, value = colorsys.rgb_to_hsv(red, green, blue)
    value = max(value, 0.88)                       # napis ma swiecic takze przy ciemnym kolorze
    away = 1 if 60 < hue * 360 < 240 else -1       # kierunek "od zoltego" po krotszym luku

    def tone(shift, sat, val):
        r, g, b = colorsys.hsv_to_rgb((hue + away * shift / 360.0) % 1.0, min(1.0, saturation * sat), min(1.0, val))
        return (int(round(r * 255)), int(round(g * 255)), int(round(b * 255)))

    return [tone(-4, 0.60, max(value * 1.08, 0.94)), tone(0, 1.0, value), tone(12, 1.03, value * 0.90),
            tone(17, 1.12, value * 0.74), tone(22, 0.85, value * 0.38), tone(22, 0.75, value * 0.21)]


# ---------------------------------------------------------------------------------
# napis
# ---------------------------------------------------------------------------------
def line_width(text):
    width = 0
    for char in text:
        if char == " ":
            width += SPACE
        elif char in FONT:
            width += len(FONT[char][0]) + LETTER_GAP
        else:
            fail("brak znaku %r w kroju (sa: %s)" % (char, "".join(sorted(FONT))))
    return width - LETTER_GAP


def fill_tone(row, position, length, open_top):
    """Stopien cieniowania piksela litery: wiersz 0-5, miejsce w poziomym odcinku (od lewej),
    open_top = gorna powierzchnia poziomej kreski. Jak we wzorze: jasny pas u gory, ciemniejszy
    dol, swiatlo z lewej i z gory. Wzor ma jeszcze drobne przelamania wewnatrz kresek - tu celowo
    ich nie ma, bo przy tej wielkosci robily szum i psuly czytelnosc."""
    base = (HI, LIGHT, MID, MID, DARK, DARK)[row]
    if row >= 2 and open_top:
        return LIGHT
    if position == 0 and base > LIGHT:
        return base - 1
    return base


def text_block(lines):
    """Pochylony napis jako {(x, y): indeks palety}, z konturem; (0, 0) = lewy gorny rog bloku.
    Zwraca (piksele, szerokosc, wysokosc)."""
    widest = max(line_width(line) for line in lines)
    fill = {}                                      # (x, y) -> wiersz litery 0..5
    for index, line in enumerate(lines):
        cursor = (widest - line_width(line)) // 2  # linie wysrodkowane przed pochyleniem
        for char in line:
            if char == " ":
                cursor += SPACE
                continue
            glyph = FONT[char]
            for row in range(6):
                y = index * LINE_PITCH + row
                for column, mark in enumerate(glyph[row]):
                    if mark == "X":
                        fill[(cursor + column + y, y)] = row     # pochylenie: wiersz nizej = 1 px w prawo
            cursor += len(glyph[0]) + LETTER_GAP

    pixels = {}
    for (x, y), row in fill.items():
        # poziomy odcinek, w ktorym lezy piksel
        left = x
        while (left - 1, y) in fill:
            left -= 1
        right = x
        while (right + 1, y) in fill:
            right += 1
        length, position = right - left + 1, x - left
        # gorna powierzchnia poziomej kreski: nad pikselem i nad sasiadem nie ma wypelnienia
        open_top = (x, y - 1) not in fill and ((x - 1, y - 1) not in fill and (x - 1, y) in fill
                                               or (x + 1, y - 1) not in fill and (x + 1, y) in fill)
        tone = fill_tone(row, position, length, open_top)
        pixels[(x, y)] = tone

    for (x, y) in fill:
        for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
            if (nx, ny) not in fill and (nx, ny) not in pixels:
                # kontur po stronie cienia (wypelnienie po lewej albo nad nim) jest ciemniejszy
                pixels[(nx, ny)] = SHADOW if (nx - 1, ny) in fill or (nx, ny - 1) in fill else EDGE

    min_x = min(x for x, _ in pixels)
    min_y = min(y for _, y in pixels)
    shifted = {(x - min_x, y - min_y): tone for (x, y), tone in pixels.items()}
    return shifted, max(x for x, _ in shifted) + 1, max(y for _, y in shifted) + 1


def spark_shape(particle, age):
    part = age / float(particle["life"])
    if part < 0.18:
        return SPARK_DOT["bright"]
    if part < 0.45:
        return SPARK_SOFT if particle["soft"] else SPARK_PLUS
    if part < 0.72:
        return SPARK_STAR if particle["big"] else SPARK_PLUS
    if part < 0.9:
        return SPARK_DOT["mid"]
    return SPARK_DOT["dim"]


def render(effect):
    """Klatki efektu: lista PHASES slownikow {(x, y): indeks palety} + (szerokosc, wysokosc) w kratkach."""
    lines = effect["text"]
    block, block_width, block_height = text_block(lines)
    tiles_x = 2
    while tiles_x * 32 < block_width + max(DRIFT):
        tiles_x += 1
    if tiles_x > 4:
        fail("napis %r jest za szeroki (%d px) - skroc go albo podziel na dwie linie" % (lines, block_width))
    width, height = tiles_x * 32, 64
    left0, top0 = width - block_width, BOTTOM_ROW - (block_height - 1)

    # iskry: sypia sie spod napisu (bardziej spod jego prawej czesci, jak we wzorze) i opadaja
    rng = random.Random(int(hashlib.sha1(("|".join(lines) + effect.get("seed", "")).encode("utf-8")).hexdigest()[:8], 16))
    particles = []
    warm = 7
    for step in range(-warm, PHASES):
        drift = DRIFT[max(step, 0)]
        for _ in range(2 + (rng.random() < 0.45)):
            particles.append({
                "born": step,
                "x": left0 - drift + block_width * rng.uniform(0.30, 0.93),
                "y": top0 - drift + block_height + rng.uniform(0.0, 2.5),
                "vx": rng.uniform(-0.35, 0.45),
                "vy": rng.uniform(1.1, 2.4),
                "life": rng.randint(4, 7),
                "big": rng.random() < 0.30,
                "soft": rng.random() < 0.40,
            })

    frames = []
    for phase in range(PHASES):
        frame = {}
        for particle in particles:
            age = phase - particle["born"]
            if age < 0 or age >= particle["life"]:
                continue
            px = int(round(particle["x"] + particle["vx"] * age))
            py = int(round(particle["y"] + particle["vy"] * age))
            for dx, dy, tone in spark_shape(particle, age):
                if 0 <= px + dx < width and 0 <= py + dy < height - 1:
                    frame[(px + dx, py + dy)] = tone
        drift = DRIFT[phase]
        for (x, y), tone in block.items():
            target = (left0 - drift + x, top0 - drift + y)
            if 0 <= target[0] < width and 0 <= target[1] < height:
                frame[target] = tone
        frames.append(frame)
    return frames, tiles_x, 2


def frame_rgba(frame, width, height, colors):
    data = bytearray(width * height * 4)
    for (x, y), tone in frame.items():
        data[(y * width + x) * 4:(y * width + x) * 4 + 4] = bytes(colors[tone]) + b"\xff"
    return data


# ---------------------------------------------------------------------------------
# paczka
# ---------------------------------------------------------------------------------
def dat_entry(tiles_x, tiles_y, sprite_ids):
    """Wpis efektu w Tibia.dat, uklad jak wpis 612 ze zrodla: bez atrybutow, 1 warstwa, wzory 1x1x1,
    Animator (0 = asynchronicznie, petla 0, start od klatki 0) i czas kazdej klatki (min, max)."""
    out = bytearray([0xFF, tiles_x, tiles_y, 32 * max(tiles_x, tiles_y), 1, 1, 1, 1, PHASES])
    out += struct.pack("<BiB", 0, 0, 0)
    for _ in range(PHASES):
        out += struct.pack("<II", FRAME_MS, FRAME_MS)
    for sprite_id in sprite_ids:
        out += struct.pack("<I", sprite_id)
    return bytes(out)


def build_pack(effects):
    """(wpisy dat z lokalnymi id sprite'ow, rekordy sprite'ow RGBA) dla listy efektow."""
    records, by_hash, entries = [], {}, []
    for effect in effects:
        frames, tiles_x, tiles_y = render(effect)
        colors = palette(effect["color"])
        ids = []
        for frame in frames:
            image = frame_rgba(frame, tiles_x * 32, tiles_y * 32, colors)
            # kolejnosc jak w ThingType: najpierw wiersz kratek od dolu, w nim kratki od prawej
            for ty in range(tiles_y):
                for tx in range(tiles_x):
                    left, top = (tiles_x - 1 - tx) * 32, (tiles_y - 1 - ty) * 32
                    tile = bytearray()
                    for y in range(top, top + 32):
                        tile += image[(y * tiles_x * 32 + left) * 4:(y * tiles_x * 32 + left + 32) * 4]
                    if not any(tile[3::4]):
                        ids.append(0)              # pusta kratka nie zajmuje sprite'a
                        continue
                    record = sprformat.encode_record(tile)
                    key = hashlib.sha1(record).digest()
                    if key not in by_hash:
                        records.append(record)
                        by_hash[key] = len(records)
                    ids.append(by_hash[key])
        entries.append(dat_entry(tiles_x, tiles_y, ids))
    return entries, records


# ---------------------------------------------------------------------------------
# podglad
# ---------------------------------------------------------------------------------
def label(canvas, left, top, text, color=(205, 205, 212, 255)):
    """Podpis krojem z tego pliku (prosto, bez pochylenia)."""
    for char in text.upper():
        if char == " " or char not in FONT:
            left += SPACE
            continue
        glyph = FONT[char]
        for row in range(6):
            for column, mark in enumerate(glyph[row]):
                x, y = left + column, top + row
                if mark == "X" and 0 <= x < canvas.width and 0 <= y < canvas.height:
                    canvas.data[(y * canvas.width + x) * 4:(y * canvas.width + x) * 4 + 4] = bytes(color)
        left += len(glyph[0]) + 1


def preview(effects, out_dir, first_id, reference, scale):
    dump = load_script("dump-effects")
    rows = []                                      # (podpis, lista klatek Canvas)
    if reference:
        ref_dat, ref_spr, ref_id = reference
        thing = dump.load_dat(ref_dat)[ref_id]
        sprites = dump.Sprites(ref_spr)
        rows.append(("WZOR %d Z RA" % ref_id, [dump.effect_image(thing, sprites, phase) for phase in range(thing["phases"])]))
        compare = {"name": "porownanie", "text": ["LEVEL", "UP!"], "color": "gold"}
        effects = [compare] + list(effects)
    number = first_id
    for effect in effects:
        frames, tiles_x, tiles_y = render(effect)
        colors = palette(effect["color"])
        images = []
        for frame in frames:
            image = dump.Canvas(tiles_x * 32, tiles_y * 32)
            image.data = frame_rgba(frame, tiles_x * 32, tiles_y * 32, colors)
            images.append(image)
        if effect.get("name") == "porownanie":
            rows.append(("TEN SAM NAPIS Z GENERATORA", images))
        else:
            rows.append(("%d  %s" % (number, " ".join(effect["text"])), images))
            number += 1

    os.makedirs(out_dir, exist_ok=True)
    # arkusz klatek: wiersz na efekt
    gap, label_height = 4, 12
    sheet_width = max(sum(image.width * scale + gap for image in images) for _, images in rows) + gap
    sheet_height = sum(label_height + images[0].height * scale + gap for _, images in rows)
    sheet = dump.Canvas(sheet_width, sheet_height, dump.BACKGROUND)
    top = 0
    for text, images in rows:
        label(sheet, gap, top + 3, text)
        left = gap
        for image in images:
            sheet.paste(image.scaled(scale), left, top + label_height)
            left += image.width * scale + gap
        top += label_height + images[0].height * scale + gap
    frames_path = os.path.join(out_dir, "text-effects-frames.png")
    sheet.save(frames_path)

    # animacja: wszystkie efekty naraz w siatce (wszystkie maja 9 klatek po 100 ms)
    columns = 3 if len(rows) > 6 else 2
    cell_width = max(images[0].width for _, images in rows) * scale + 2 * gap
    cell_height = rows[0][1][0].height * scale + label_height + gap
    grid_rows = (len(rows) + columns - 1) // columns
    animation = []
    for phase in range(PHASES):
        grid = dump.Canvas(columns * cell_width, grid_rows * cell_height, dump.BACKGROUND)
        for index, (text, images) in enumerate(rows):
            left, top = (index % columns) * cell_width, (index // columns) * cell_height
            label(grid, left + gap, top + 3, text)
            image = images[phase % len(images)].scaled(scale)
            grid.paste(image, left + cell_width - gap - image.width, top + label_height)
        animation.append(grid.data)
    anim_path = os.path.join(out_dir, "text-effects-anim.png")
    sprformat.write_apng(anim_path, columns * cell_width, grid_rows * cell_height, animation, [FRAME_MS] * PHASES)
    print("podglad: %s (klatki), %s (animacja APNG)" % (frames_path, anim_path))


def main():
    parser = argparse.ArgumentParser(description="Napisy-efekty w stylu efektu 612 (LEVEL UP!) -> paczka UEFX")
    parser.add_argument("--definitions", default=DEFINITIONS)
    parser.add_argument("--pack", help="nazwa pliku paczki z text-effects.json (domyslnie ostatnia na liscie)")
    parser.add_argument("--build", action="store_true", help="zapisz paczke do ~/tfs1098/packs/")
    parser.add_argument("--packs-dir", default=PACKS, help="inny katalog na paczke (proby przed akceptacja zestawu)")
    parser.add_argument("--preview", metavar="KATALOG", help="zapisz arkusz klatek i animacje APNG")
    parser.add_argument("--first-id", type=int, default=0, help="numer pierwszego efektu na podpisach podgladu")
    parser.add_argument("--reference", nargs=3, metavar=("DAT", "SPR", "ID"),
                        help="na podgladzie dodaj wzor (efekt ID z obcego klienta) i ten sam napis z generatora")
    parser.add_argument("--scale", type=int, default=2)
    args = parser.parse_args()

    with open(args.definitions, encoding="utf-8") as f:
        packs = json.load(f)["packs"]
    chosen = packs[-1]
    if args.pack:
        matching = [pack for pack in packs if pack["file"] == args.pack]
        if not matching:
            fail("w %s nie ma paczki %s" % (args.definitions, args.pack))
        chosen = matching[0]
    effects = chosen["effects"]
    for effect in effects:
        effect["text"] = [line.upper() for line in effect["text"]]

    entries, records = build_pack(effects)
    print("%s: %d efektow, %d sprite'ow" % (chosen["file"], len(entries), len(records)))
    for index, effect in enumerate(effects):
        tiles_x = entries[index][1]
        print("  %2d. %-18s %dx2 kratki  %s" % (index + 1, " / ".join(effect["text"]), tiles_x, effect["color"]))

    if args.preview:
        reference = (args.reference[0], args.reference[1], int(args.reference[2])) if args.reference else None
        preview(effects, args.preview, args.first_id, reference, args.scale)
    if args.build:
        merge = load_script("merge-effects")
        path = os.path.join(args.packs_dir, chosen["file"])
        digest = merge.write_pack(path, entries, [], records)
        print("ok %s: %d efektow, %d sprite'ow, %.1f KB, sha1 %s"
              % (path, len(entries), len(records), os.path.getsize(path) / 1024.0, digest))
        print("dolaczenie: python3 client/merge-effects.py --pack %s" % path)
    if not args.preview and not args.build:
        print("nic nie zapisano (podaj --preview <katalog> albo --build)")


if __name__ == "__main__":
    main()
