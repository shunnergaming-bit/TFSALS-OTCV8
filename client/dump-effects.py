#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
dump-effects.py - wyciaga sprite'y efektow magicznych z Tibia.dat + Tibia.spr
klienta (data/things/1098) i sklada z nich arkusz kontrolny.

Po co: gdy na ekranie widac efekt, o ktorym nie wiadomo, skad sie bierze, jedyny
pewny sposob to nazwac go po id (CONST_ME_* w server/src/const.h) - a do tego
trzeba zobaczyc sam sprite. OTCv8 nie ma na to narzedzia, klienta na VPS nie ma
jak uruchomic.

    python3 client/dump-effects.py                     # arkusz wszystkich efektow (1. klatka)
    python3 client/dump-effects.py 11 38 40            # tylko wybrane id, duzy podglad
    python3 client/dump-effects.py 3097-3111 --frames  # wiersz na efekt, wszystkie klatki
    python3 client/dump-effects.py 612 --apng          # animowany PNG (czasy klatek z .dat)
    python3 client/dump-effects.py 610-666 --frames --dat X/Tibia.dat --spr X/Tibia.spr
                                                       # obcy klient (ten sam format plikow)

Wynik idzie do --out (domyslnie $EFFECTS_OUT albo /tmp). Czysty python3 - od 22.11.2026
bez PIL, ktorego na VPS-ie nie ma (obrazki pisze sprformat.write_png / write_apng).

Format .dat (protokol 1098) i .spr (extended, offsety u32) opisany jest przy
funkcjach ponizej - to ten sam odczyt, co ThingType::unserialize w kliencie.
"""

import argparse
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sprformat  # noqa: E402  (format Tibia.spr: RGB albo RGBA, zapis PNG)

THINGS = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                      "otcv8-dev-master", "data", "things", "1098")
DAT = os.path.join(THINGS, "Tibia.dat")
SPR = os.path.join(THINGS, "Tibia.spr")
OUT_DIR = os.environ.get("EFFECTS_OUT", "/tmp")

BACKGROUND = (20, 20, 22, 255)
LABEL = (230, 230, 235, 255)

# Atrybuty ThingType dla wersji >= 1000. Wartosc = ile bajtow danych za znacznikiem;
# "market" ma w srodku napis o zmiennej dlugosci, wiec ma wlasna obsluge.
ATTR_DATA_SIZE = {
    0x00: 2,   # ground speed
    0x08: 2,   # writable
    0x09: 2,   # writable once
    0x16: 4,   # light: intensity + color
    0x19: 4,   # displacement x, y
    0x1A: 2,   # elevation
    0x1D: 2,   # minimap color
    0x1E: 2,   # lens help
    0x21: 2,   # cloth
    0x23: 2,   # default action
    0x27: 16,  # bones (OTCv8): 4 kierunki x (x, y)
}
ATTR_MARKET = 0x22
ATTR_LAST = 0xFF


class Reader:
    def __init__(self, data):
        self.data = data
        self.pos = 0

    def u8(self):
        value = self.data[self.pos]
        self.pos += 1
        return value

    def u16(self):
        value = struct.unpack_from("<H", self.data, self.pos)[0]
        self.pos += 2
        return value

    def u32(self):
        value = struct.unpack_from("<I", self.data, self.pos)[0]
        self.pos += 4
        return value

    def skip(self, count):
        self.pos += count


def read_thing(reader, is_outfit):
    """Jeden ThingType: najpierw atrybuty do 0xFF, potem opis sprite'ow."""
    while True:
        attr = reader.u8()
        if attr == ATTR_LAST:
            break
        if attr == ATTR_MARKET:
            reader.skip(6)                 # category, tradeAs, showAs
            reader.skip(reader.u16())      # nazwa
            reader.skip(4)                 # profession, level
        else:
            reader.skip(ATTR_DATA_SIZE.get(attr, 0))

    groups = reader.u8() if is_outfit else 1
    sprites = []
    for _ in range(groups):
        if is_outfit:
            reader.u8()                    # typ grupy klatek
        width, height = reader.u8(), reader.u8()
        if width > 1 or height > 1:
            reader.u8()                    # exact size
        layers = reader.u8()
        pattern_x, pattern_y, pattern_z = reader.u8(), reader.u8(), reader.u8()
        phases = reader.u8()
        durations = [100]
        if phases > 1:
            # enhanced animations (10.50+): async, loopCount, startPhase, czasy klatek (min, max)
            reader.skip(1 + 4 + 1)
            durations = []
            for _ in range(phases):
                durations.append(reader.u32())
                reader.u32()
        total = width * height * layers * pattern_x * pattern_y * pattern_z * phases
        ids = [reader.u32() for _ in range(total)]
        sprites.append({"width": width, "height": height, "layers": layers,
                        "patternX": pattern_x, "patternY": pattern_y, "patternZ": pattern_z,
                        "phases": phases, "durations": durations, "ids": ids})
    return sprites[0]


def load_dat(path=None):
    """Efekty z Tibia.dat. Odczyt musi skonczyc sie rowno z koncem pliku - to jedyny pewny
    sprawdzian formatu. Obcy klient moze nie miec grup klatek w outfitach, wiec probujemy obu
    ukladow (plikowi .otfi obok nie ufamy: u klienta RA podawal nieprawde)."""
    data = open(path or DAT, "rb").read()
    for frame_groups in (True, False):
        reader = Reader(data)
        reader.u32()                       # sygnatura
        item_count, outfit_count = reader.u16(), reader.u16()
        effect_count, missile_count = reader.u16(), reader.u16()
        try:
            for _ in range(100, item_count + 1):
                read_thing(reader, False)
            for _ in range(1, outfit_count + 1):
                read_thing(reader, frame_groups)
            effects = {}
            for effect_id in range(1, effect_count + 1):
                effects[effect_id] = read_thing(reader, False)
            for _ in range(1, missile_count + 1):
                read_thing(reader, False)
        except (IndexError, struct.error):
            continue
        if reader.pos == len(data):
            return effects
    raise SystemExit("odczyt .dat rozjechal sie: %s nie konczy sie rowno ani z grupami klatek outfitow, ani bez"
                     % (path or DAT))


class Sprites:
    """Tibia.spr (extended: licznik i adresy na u32). Plik ma setki MB, wiec czytamy naglowek
    i pojedyncze sprite'y; format pikseli (RGB / RGBA) rozpoznaje sprformat po samym pliku."""

    def __init__(self, path=None):
        self.path = path or SPR
        self.alpha = sprformat.detect_alpha(self.path)
        self.file = open(self.path, "rb")
        _, self.count = struct.unpack("<II", self.file.read(8))
        self.cache = {}

    def record(self, sprite_id):
        if sprite_id <= 0 or sprite_id > self.count:
            return b""
        self.file.seek(8 + (sprite_id - 1) * 4)
        address = struct.unpack("<I", self.file.read(4))[0]
        if not address:
            return b""
        self.file.seek(address)
        head = self.file.read(5)
        return head + self.file.read(struct.unpack_from("<H", head, 3)[0])

    def pixels(self, sprite_id):
        """Jeden sprite jako 32x32 RGBA (4096 B)."""
        if sprite_id not in self.cache:
            self.cache[sprite_id] = sprformat.decode_record(self.record(sprite_id), self.alpha)
        return self.cache[sprite_id]


class Canvas:
    """Obraz RGBA w bytearray - tyle, ile trzeba do arkuszy: wklejanie z alfa, skalowanie, cyfry."""

    def __init__(self, width, height, color=(0, 0, 0, 0)):
        self.width, self.height = width, height
        self.data = bytearray(bytes(color) * (width * height))

    def paste(self, source, left, top):
        """Naklada source (Canvas) z kanalem alfa na ten obraz."""
        dst, src = self.data, source.data
        for y in range(source.height):
            ty = top + y
            if ty < 0 or ty >= self.height:
                continue
            for x in range(source.width):
                tx = left + x
                if tx < 0 or tx >= self.width:
                    continue
                s = (y * source.width + x) * 4
                alpha = src[s + 3]
                if not alpha:
                    continue
                d = (ty * self.width + tx) * 4
                under = dst[d + 3]
                if alpha == 255 or not under:
                    dst[d:d + 4] = src[s:s + 4]
                    continue
                out = alpha * 255 + under * (255 - alpha)
                for c in range(3):
                    dst[d + c] = (src[s + c] * alpha * 255 + dst[d + c] * under * (255 - alpha)) // out
                dst[d + 3] = out // 255

    def scaled(self, factor):
        if factor == 1:
            return self
        result = Canvas(self.width * factor, self.height * factor)
        stride = self.width * 4
        rows = bytearray()
        for y in range(self.height):
            line = self.data[y * stride:(y + 1) * stride]
            wide = bytearray()
            for x in range(self.width):
                wide += line[x * 4:x * 4 + 4] * factor
            rows += wide * factor
        result.data = rows
        return result

    def text(self, left, top, value, color=LABEL, size=2):
        """Napis czcionka 3x5 (cyfry i kilka znakow) - etykiety id na arkuszach."""
        for char in str(value):
            glyph = FONT.get(char.upper(), FONT["?"])
            for row in range(5):
                for column in range(3):
                    if glyph[row] >> (2 - column) & 1:
                        for dy in range(size):
                            for dx in range(size):
                                x, y = left + column * size + dx, top + row * size + dy
                                if 0 <= x < self.width and 0 <= y < self.height:
                                    self.data[(y * self.width + x) * 4:(y * self.width + x) * 4 + 4] = bytes(color)
            left += 4 * size

    def save(self, path):
        sprformat.write_png(path, self.width, self.height, self.data)


FONT = {
    "0": (7, 5, 5, 5, 7), "1": (2, 6, 2, 2, 7), "2": (7, 1, 7, 4, 7), "3": (7, 1, 7, 1, 7),
    "4": (5, 5, 7, 1, 1), "5": (7, 4, 7, 1, 7), "6": (7, 4, 7, 5, 7), "7": (7, 1, 2, 2, 2),
    "8": (7, 5, 7, 5, 7), "9": (7, 5, 7, 1, 7), "-": (0, 0, 7, 0, 0), " ": (0, 0, 0, 0, 0),
    "X": (5, 5, 2, 5, 5), ":": (0, 2, 0, 2, 0), ".": (0, 0, 0, 0, 2), "?": (7, 1, 2, 0, 2),
    "M": (5, 7, 7, 5, 5), "S": (7, 4, 7, 1, 7), "F": (7, 4, 6, 4, 4), ">": (4, 2, 1, 2, 4),
}


def effect_image(thing, sprites, phase=0):
    """Jedna klatka efektu sklejona z kafelkow (kafel 0,0 to prawy dolny rog), wzor 0."""
    width, height = thing["width"], thing["height"]
    image = Canvas(width * 32, height * 32)
    per_phase = thing["patternZ"] * thing["patternY"] * thing["patternX"] * thing["layers"] * height * width
    tile = Canvas(32, 32)
    for layer in range(thing["layers"]):
        for y in range(height):
            for x in range(width):
                index = (phase % thing["phases"]) * per_phase + (layer * height + y) * width + x
                if index >= len(thing["ids"]) or not thing["ids"][index]:
                    continue
                tile.data = sprites.pixels(thing["ids"][index])
                image.paste(tile, (width - x - 1) * 32, (height - y - 1) * 32)
    return image


def on_background(image, width=None, height=None, color=BACKGROUND):
    """Obraz wysrodkowany na jednolitym tle (tak, jak go widac na ciemnej mapie)."""
    canvas = Canvas(width or image.width, height or image.height, color)
    canvas.paste(image, (canvas.width - image.width) // 2, (canvas.height - image.height) // 2)
    return canvas


def describe(effect_id, thing):
    durations = sorted(set(thing["durations"]))
    timing = "%d" % durations[0] if len(durations) == 1 else "%d-%d" % (durations[0], durations[-1])
    return "%d  %dx%d  %df  %sms" % (effect_id, thing["width"], thing["height"], thing["phases"], timing)


def parse_ids(values, effects):
    wanted = []
    for value in values:
        first, _, last = value.partition("-")
        for effect_id in range(int(first), int(last or first) + 1):
            if effect_id in effects:
                wanted.append(effect_id)
            else:
                print("brak efektu %d w .dat (jest 1-%d)" % (effect_id, max(effects)))
    return wanted


def main():
    parser = argparse.ArgumentParser(description="Arkusze kontrolne efektow z Tibia.dat + Tibia.spr")
    parser.add_argument("ids", nargs="*", help="id albo zakresy od-do; bez nich arkusz wszystkich efektow")
    parser.add_argument("--dat", default=DAT)
    parser.add_argument("--spr", default=SPR)
    parser.add_argument("--out", default=OUT_DIR, help="katalog na wynik")
    parser.add_argument("--frames", action="store_true", help="wiersz na efekt ze wszystkimi klatkami")
    parser.add_argument("--apng", action="store_true", help="animowany PNG kazdego wybranego efektu")
    parser.add_argument("--scale", type=int, default=0, help="powiekszenie (domyslnie 4 dla wybranych, 2 dla --frames)")
    parser.add_argument("--columns", type=int, default=1, help="z --frames: efekty w tylu kolumnach obok siebie")
    parser.add_argument("--name", default="effects", help="poczatek nazw plikow wynikowych")
    args = parser.parse_args()

    effects = load_dat(args.dat)
    sprites = Sprites(args.spr)
    wanted = parse_ids(args.ids, effects)
    os.makedirs(args.out, exist_ok=True)

    if args.apng:
        scale = args.scale or 4
        for effect_id in wanted:
            thing = effects[effect_id]
            frames = [on_background(effect_image(thing, sprites, phase)).scaled(scale).data
                      for phase in range(thing["phases"])]
            path = os.path.join(args.out, "%s-%d.png" % (args.name, effect_id))
            sprformat.write_apng(path, thing["width"] * 32 * scale, thing["height"] * 32 * scale,
                                 frames, thing["durations"])
            print("%s -> %s" % (describe(effect_id, thing), path))

    if wanted and args.frames:
        scale = args.scale or 2
        rows = [(effect_id, effects[effect_id]) for effect_id in wanted]
        label_height = 14
        per_column = (len(rows) + args.columns - 1) // args.columns
        columns = [rows[index:index + per_column] for index in range(0, len(rows), per_column)]
        widths = [max(max(thing["phases"] * (thing["width"] * 32 * scale + 4) for _, thing in column) + 8, 220)
                  for column in columns]
        heights = [sum(label_height + thing["height"] * 32 * scale + 8 for _, thing in column) for column in columns]
        sheet = Canvas(sum(widths) + 12 * (len(columns) - 1), max(heights), BACKGROUND)
        left = 0
        for column, width in zip(columns, widths):
            top = 0
            for effect_id, thing in column:
                sheet.text(left + 4, top + 2, describe(effect_id, thing))
                for phase in range(thing["phases"]):
                    image = effect_image(thing, sprites, phase).scaled(scale)
                    sheet.paste(image, left + 4 + phase * (image.width + 4), top + label_height)
                top += label_height + thing["height"] * 32 * scale + 8
            left += width + 12
        path = os.path.join(args.out, "%s-frames.png" % args.name)
        sheet.save(path)
        print("%d efektow, wszystkie klatki -> %s" % (len(rows), path))
    elif wanted and not args.apng:
        scale = args.scale or 4
        images = [(effect_id, effect_image(effects[effect_id], sprites).scaled(scale)) for effect_id in wanted]
        cell = max(image.width for _, image in images)
        sheet = Canvas(cell * len(images), max(image.height for _, image in images) + 18, BACKGROUND)
        for column, (effect_id, image) in enumerate(images):
            sheet.paste(image, column * cell, 18)
            sheet.text(column * cell + 4, 4, effect_id)
        path = os.path.join(args.out, "%s-picked.png" % args.name)
        sheet.save(path)
        print("%d efektow -> %s" % (len(images), path))
    elif not args.ids:
        scale, columns = args.scale or 2, 12
        cell = 64 * scale + 16
        rows = (len(effects) + columns - 1) // columns
        sheet = Canvas(cell * columns, cell * rows, BACKGROUND)
        for index, effect_id in enumerate(sorted(effects)):
            image = effect_image(effects[effect_id], sprites).scaled(scale)
            x, y = (index % columns) * cell, (index // columns) * cell
            sheet.paste(image, x + 4, y + 14)
            sheet.text(x + 4, y + 2, effect_id)
        path = os.path.join(args.out, "%s-sheet.png" % args.name)
        sheet.save(path)
        print("%d efektow -> %s" % (len(effects), path))


if __name__ == "__main__":
    main()
