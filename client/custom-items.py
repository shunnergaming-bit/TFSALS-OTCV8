#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
custom-items.py - dopisuje wlasne przedmioty z grafika PNG (spis: client/custom-items.json).

Uruchamiac NA VPS (czysty python3):

    python3 ~/tfs1098/client/custom-items.py --check   # tylko sprawdza, nic nie pisze
    python3 ~/tfs1098/client/custom-items.py           # dopisuje brakujace wpisy
    python3 ~/tfs1098/client/custom-items.py --update  # dodatkowo nadpisuje istniejace wpisy,
                                                       # ktore roznia sie od spisu (np. kategoria marketu)

Dla kazdego wpisu ze spisu:
  1. server/data/items/items.otb - nowy wezel: id serwerowe -> id klienta, flagi wg "kind",
     wareId = id klienta (bez niego przedmiotu nie da sie wystawic na markecie).
  2. client/.../data/things/1098/Tibia.dat - nowy typ przedmiotu na koncu sekcji items
     (id klienta musza isc po kolei za ostatnim istniejacym). Sprite to pierwszy sprite
     przedmiotu "fallback" - widac go tylko, gdyby PNG sie nie wczytal.
  3. grafika - jedna z dwoch drog:
     - "sprite": PNG 32x32 dopisany jako nowy sprite na koncu Tibia.spr;
       typ w Tibia.dat wskazuje na niego. Tak chce user (17.11.2026): wszystko w jednym
       Tibia.spr, razem z jego pasami. Minus: zmiana spr = ~117 MB do pobrania dla gracza.
       Format sprite'a (RGB z twarda alfa albo RGBA) wynika z Tibia.spr i features.lua
       (GameSpritesAlphaChannel) - sprawdza to sprformat.spr_alpha, rozjazd przerywa skrypt.
     - "spr_ids": lista id sprite'ow, ktore JUZ SA w Tibia.spr (np. klatka istniejacego efektu) -
       typ w Tibia.dat tylko na nie wskazuje, Tibia.spr sie nie zmienia (gracz pobiera sam .dat).
     - "image": PNG z pelna alfa podpiety przez Tibia.otml (ThingType::unserializeOtml),
       bez ruszania Tibia.spr. Plik otml znika, gdy zaden wpis nie ma "image".

Wpis, ktory juz jest w pliku, musi zgadzac sie bajt w bajt (dat) albo id klienta (OTB) -
inaczej skrypt przerywa bez zapisu. Przed zapisem kopiuje oryginaly do --backup-dir.

Po zmianie: python3 client/sync-items.py (OTB i items.xml do klienta), potem publikacja.
Nazwy i opisy dla serwera siedza w server/data/items/items.xml - tu nazwa trafia tylko
do OTB i do danych marketu w Tibia.dat.
"""

import argparse
import json
import os
import shutil
import struct
import sys
import time
import zlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sprformat  # noqa: E402  (format Tibia.spr: RGB albo RGBA)

HOME = os.path.expanduser("~")
ROOT = os.path.join(HOME, "tfs1098")
SPEC = os.path.join(ROOT, "client", "custom-items.json")
SERVER_OTB = os.path.join(ROOT, "server", "data", "items", "items.otb")
THINGS = os.path.join(ROOT, "client", "otcv8-dev-master", "data", "things", "1098")
CLIENT_DAT = os.path.join(THINGS, "Tibia.dat")
CLIENT_SPR = os.path.join(THINGS, "Tibia.spr")
CLIENT_OTML = os.path.join(THINGS, "Tibia.otml")
CLIENT_DATA = os.path.join(ROOT, "client", "otcv8-dev-master", "data")

# --- OTB ---------------------------------------------------------------------------
OTB_ESCAPE, OTB_START, OTB_END = 0xFD, 0xFE, 0xFF
ATTR_SERVERID, ATTR_CLIENTID, ATTR_NAME, ATTR_WAREID = 0x10, 0x11, 0x12, 0x2D
# flagi z server/src/itemloader.h
FLAG_USEABLE, FLAG_PICKUPABLE, FLAG_MOVEABLE, FLAG_STACKABLE = 1 << 4, 1 << 5, 1 << 6, 1 << 7
# Przedmiot animowany. MUSI isc w parze z liczba faz w Tibia.dat: serwer dopisuje bajt fazy
# animacji tylko przy tej fladze (NetworkMessage::addItem, it.isAnimation), a OTCv8 czyta go
# dla kazdego typu z faz > 1 (ProtocolGame::getItem, GameItemAnimationPhase). Bez flagi
# klient czyta o bajt za duzo i gubi caly pakiet - plecak z takim przedmiotem sie nie
# otwiera (18.11.2026, corrupted flame).
FLAG_ANIMATION = 1 << 24

# --- Tibia.dat 10.98 (surowe numery atrybutow, przed mapowaniem OTCv8) --------------
RAW_STACKABLE, RAW_MULTIUSE, RAW_PICKUPABLE, RAW_MARKET = 5, 7, 17, 34
RAW_NOTMOVEABLE = 13

# Szablony: flagi OTB i atrybuty Tibia.dat. "stackable-use" = jak small ruby: stos,
# "Use with..." w kliencie (multiuse) i FLAG_USEABLE na serwerze (Game::playerUseItemEx).
KINDS = {
    "stackable-use": {
        "otb_flags": FLAG_USEABLE | FLAG_PICKUPABLE | FLAG_MOVEABLE | FLAG_STACKABLE,
        "dat_flags": [RAW_STACKABLE, RAW_MULTIUSE, RAW_PICKUPABLE],
    },
    # Pas (slot Belt): pojedynczy, do podniesienia i przeniesienia, bez "Use". Slot nadaje
    # serwer z items.xml (slotType=belt); Tibia.dat nie ma atrybutu slotu pasa.
    "belt": {
        "otb_flags": FLAG_PICKUPABLE | FLAG_MOVEABLE,
        "dat_flags": [RAW_PICKUPABLE],
    },
    # Sztandar stawiany czarem (notes/24-efekty-runiczne.md): lezy na mapie, nie da sie go
    # podniesc ani przesunac, nie ma wpisu marketu. Zwykly przedmiot (bez "on top"), zeby
    # kolejnosc na stosie byla taka sama po stronie serwera i klienta bez dodatkowych flag OTB.
    "banner": {
        "otb_flags": 0,
        "dat_flags": [RAW_NOTMOVEABLE],
        "market": False,
    },
}


def fail(message):
    print("BLAD: " + message, file=sys.stderr)
    sys.exit(1)


# ---------------------------------------------------------------------------------
# OTB
# ---------------------------------------------------------------------------------
def otb_items(data):
    """{server id: client id} dla wezlow przedmiotow (dzieci korzenia)."""
    result = {}
    stack = []
    i, n = 4, len(data)
    while i < n:
        b = data[i]
        if b == OTB_ESCAPE:
            stack[-1].append(data[i + 1])
            i += 2
        elif b == OTB_START:
            stack.append(bytearray([data[i + 1]]))
            i += 2
        elif b == OTB_END:
            node = stack.pop()
            if len(stack) == 1:
                attrs = otb_attrs(node)
                if ATTR_SERVERID in attrs:
                    sid = struct.unpack("<H", attrs[ATTR_SERVERID])[0]
                    cid = struct.unpack("<H", attrs[ATTR_CLIENTID])[0] if ATTR_CLIENTID in attrs else 0
                    result[sid] = cid
            i += 1
        else:
            stack[-1].append(b)
            i += 1
    if stack:
        fail("items.otb: niedomkniete wezly")
    return result


def otb_spans(data):
    """{id serwerowe: (poczatek, koniec)} surowych bajtow wezlow przedmiotow (dzieci korzenia),
    razem z OTB_START i OTB_END - do podmiany calego wezla w trybie --update."""
    spans = {}
    stack, starts = [], []
    i, n = 4, len(data)
    while i < n:
        b = data[i]
        if b == OTB_ESCAPE:
            stack[-1].append(data[i + 1])
            i += 2
        elif b == OTB_START:
            stack.append(bytearray([data[i + 1]]))
            starts.append(i)
            i += 2
        elif b == OTB_END:
            node = stack.pop()
            start = starts.pop()
            if len(stack) == 1:
                attrs = otb_attrs(node)
                if ATTR_SERVERID in attrs:
                    spans[struct.unpack("<H", attrs[ATTR_SERVERID])[0]] = (start, i + 1)
            i += 1
        else:
            stack[-1].append(b)
            i += 1
    return spans


def otb_attrs(node):
    attrs = {}
    j = 5  # typ wezla (1) + flagi (4)
    while j + 3 <= len(node):
        attr = node[j]
        length = node[j + 1] | (node[j + 2] << 8)
        j += 3
        attrs[attr] = bytes(node[j:j + length])
        j += length
    return attrs


def otb_escape(raw):
    out = bytearray()
    for b in raw:
        if b in (OTB_ESCAPE, OTB_START, OTB_END):
            out.append(OTB_ESCAPE)
        out.append(b)
    return out


def tile_count(item):
    """Ile sprite'ow 32x32 sklada sie na jedna klatke: pole "tiles": [szerokosc, wysokosc]
    w kratkach (np. [2, 2] = przedmiot 64x64). Kolejnosc sprite'ow w klatce jak w Tibia.dat:
    od prawego dolnego rogu w lewo, potem rzad wyzej."""
    tiles = item.get("tiles")
    return tiles[0] * tiles[1] if tiles else 1


def is_animated(item):
    """Wiecej niz jedna klatka w "sprite" (albo "spr_ids") = wiecej niz jedna faza w Tibia.dat."""
    sprite = item.get("sprite") or item.get("spr_ids")
    return isinstance(sprite, list) and len(sprite) > tile_count(item)


def otb_node(item):
    kind = KINDS[item["kind"]]
    flags = kind["otb_flags"]
    if is_animated(item):
        flags |= FLAG_ANIMATION
    body = bytearray([0])  # ITEM_GROUP_NONE
    body += struct.pack("<I", flags)

    def attr(key, value):
        body.extend(bytes([key]) + struct.pack("<H", len(value)) + value)

    attr(ATTR_SERVERID, struct.pack("<H", item["server"]))
    attr(ATTR_CLIENTID, struct.pack("<H", item["client"]))
    attr(ATTR_NAME, item["name"].encode("latin-1"))
    if kind.get("market", True):
        attr(ATTR_WAREID, struct.pack("<H", item["client"]))
    # typ wezla (pierwszy bajt) i reszta ida z ucieczka bajtow specjalnych
    return bytes([OTB_START]) + otb_escape(body) + bytes([OTB_END])


# ---------------------------------------------------------------------------------
# Tibia.dat (format OTCv8 dla 10.98: mapowanie >= 1000, enhanced animations,
# frame groups tylko dla outfitow)
# ---------------------------------------------------------------------------------
U16_ATTRS = {0, 8, 9, 25, 28, 29, 32, 34}  # numery po mapowaniu OTCv8 (enum ThingAttr)


def otc_attr(raw):
    if raw == 16:
        return 253
    if raw > 16:
        return raw - 1
    return raw


def read_thing(data, pos, category):
    """Zwraca (pozycja konca, lista sprite'ow pierwszej grupy)."""
    while True:
        raw = data[pos]
        pos += 1
        if raw == 0xFF:
            break
        attr = otc_attr(raw)
        if attr in (21, 24):          # light, displacement
            pos += 4
        elif attr == 33:              # market
            pos += 6
            length = struct.unpack_from("<H", data, pos)[0]
            pos += 2 + length + 4
        elif attr in U16_ATTRS:
            pos += 2
        elif attr == 38:              # bones
            pos += 16
    groups = 1
    if category == 1:
        groups = data[pos]
        pos += 1
    first = None
    for _ in range(groups):
        if category == 1:
            pos += 1
        width, height = data[pos], data[pos + 1]
        pos += 2
        if width > 1 or height > 1:
            pos += 1
        layers, px, py, pz, phases = data[pos:pos + 5]
        pos += 5
        if phases > 1:
            pos += 6 + 8 * phases
        count = width * height * layers * px * py * pz * phases
        sprites = struct.unpack_from("<%dI" % count, data, pos)
        pos += 4 * count
        if first is None:
            first = sprites
    return pos, first


def parse_dat(data):
    counts = struct.unpack_from("<4H", data, 4)
    pos = 12
    items = {}
    items_end = None
    for category in range(4):
        first_id = 100 if category == 0 else 1
        for cid in range(first_id, counts[category] + 1):
            start = pos
            pos, sprites = read_thing(data, pos, category)
            if category == 0:
                items[cid] = (start, pos, sprites)
        if category == 0:
            items_end = pos
    if pos != len(data):
        fail("Tibia.dat: parser skonczyl na %d, plik ma %d bajtow" % (pos, len(data)))
    return counts, items, items_end


def dat_entry(item, sprite):
    # sprite: id w Tibia.spr - nowy (pole "sprite") albo sprite przedmiotu "fallback"
    # (pole "image": obraz i tak podmienia Tibia.otml). Lista id = animacja: jedna faza
    # na klatke, w kolejnosci z "sprite".
    sprites = sprite if isinstance(sprite, (list, tuple)) else [sprite]
    kind = KINDS[item["kind"]]
    out = bytearray(kind["dat_flags"])
    if kind.get("market", True):
        name = item["name"].encode("latin-1")
        out.append(RAW_MARKET)
        out += struct.pack("<HHH", item["market"], item["client"], item["client"])
        out += struct.pack("<H", len(name)) + name
        out += struct.pack("<HH", 0, 0)  # wokacja, poziom
    out.append(0xFF)
    # rozmiar w kratkach (domyslnie 1x1; przy wiekszym dochodzi bajt "exact size" = dluzszy
    # bok w pikselach), 1 warstwa, wzory 1x1x1, liczba faz animacji
    width, height = item.get("tiles") or (1, 1)
    phases = len(sprites) // (width * height)
    out += bytes([width, height])
    if width > 1 or height > 1:
        out.append(32 * max(width, height))
    out += bytes([1, 1, 1, 1, phases])
    if phases > 1:
        # Animator (GameEnhancedAnimations): 0 = asynchronicznie, petla bez konca (0),
        # start od fazy 0, potem czas kazdej fazy (min, max) w ms - jak u istniejacych
        # animowanych przedmiotow (np. small enchanted ruby)
        frame_ms = int(item.get("frame_ms", 150))
        out += struct.pack("<BiB", 0, 0, 0)
        for _ in range(phases):
            out += struct.pack("<II", frame_ms, frame_ms)
    for sprite_id in sprites:
        out += struct.pack("<I", sprite_id)
    return bytes(out)


# ---------------------------------------------------------------------------------
# PNG (tylko 8-bit RGBA bez przeplotu - tak zapisuje make-socket-icons.py) i Tibia.spr
# ---------------------------------------------------------------------------------
def read_png(path):
    data = open(path, "rb").read()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        fail("%s: to nie PNG" % path)
    pos, idat, width, height = 8, b"", 0, 0
    while pos < len(data):
        length = struct.unpack(">I", data[pos:pos + 4])[0]
        tag = data[pos + 4:pos + 8]
        body = data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if tag == b"IHDR":
            width, height, depth, ctype, _, _, interlace = struct.unpack(">IIBBBBB", body)
            if depth != 8 or ctype != 6 or interlace != 0:
                fail("%s: obslugiwany tylko 8-bit RGBA bez przeplotu" % path)
        elif tag == b"IDAT":
            idat += body
    raw = zlib.decompress(idat)
    stride = width * 4
    rows, prev = [], bytearray(stride)
    for y in range(height):
        kind = raw[y * (stride + 1)]
        line = bytearray(raw[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
        for x in range(stride):
            a = line[x - 4] if x >= 4 else 0
            b = prev[x]
            c = prev[x - 4] if x >= 4 else 0
            if kind == 1:
                line[x] = (line[x] + a) & 0xFF
            elif kind == 2:
                line[x] = (line[x] + b) & 0xFF
            elif kind == 3:
                line[x] = (line[x] + (a + b) // 2) & 0xFF
            elif kind == 4:
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                line[x] = (line[x] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 0xFF
        rows.append(line)
        prev = line
    return width, height, rows


def encode_sprite(path, threshold=None, alpha=False):
    """Sprite w formacie Tibia.spr: klucz koloru, rozmiar, potem pary (przezroczyste,
    kolorowe) i piksele. Koncowe przezroczyste piksele sie pomija - tak samo czyta
    SpriteManager::getSpriteImageCasual.
    alpha=False (GameSpritesAlphaChannel wylaczone): piksel = 3 bajty RGB, tylko twarda alfa.
    alpha=True (wlaczone, od merge-effects.py): piksel = 4 bajty RGBA, miekka alfa dozwolona.
    threshold (pole "alpha_threshold"): wymusza twarda krawedz - piksel o alfie >= progu
    staje sie pelny, reszta przezroczysta. Przy RGB bez progu polprzezroczysty piksel to blad."""
    width, height, rows = read_png(path)
    if (width, height) != (32, 32):
        fail("%s: sprite musi miec 32x32" % path)
    pixels = []
    for row in rows:
        for x in range(32):
            r, g, b, a = row[x * 4:x * 4 + 4]
            if threshold is not None:
                a = 255 if a >= threshold else 0
            if not alpha and a not in (0, 255):
                fail("%s: polprzezroczysty piksel - wygeneruj wersje --sprites albo podaj alpha_threshold" % path)
            pixels.append(None if a == 0 else ((r, g, b, a) if alpha else (r, g, b)))
    body = bytearray()
    i = 0
    while i < len(pixels):
        start = i
        while i < len(pixels) and pixels[i] is None:
            i += 1
        if i >= len(pixels):
            break
        transparent = i - start
        colored = []
        while i < len(pixels) and pixels[i] is not None:
            colored.append(pixels[i])
            i += 1
        body += struct.pack("<HH", transparent, len(colored))
        for pixel in colored:
            body += bytes(pixel)
    return b"\xff\x00\xff" + struct.pack("<H", len(body)) + bytes(body)


class Spr:
    """Tibia.spr z 32-bitowym licznikiem (GameSpritesU32): naglowek, tablica adresow
    (bezwzglednych, 0 = pusty sprite) i dane. Plik ma 500 MB - czytamy tylko naglowek
    i pojedyncze sprite'y."""

    def __init__(self, path):
        self.path = path
        with open(path, "rb") as f:
            self.signature, self.count = struct.unpack("<II", f.read(8))
            self.offsets = list(struct.unpack("<%dI" % self.count, f.read(4 * self.count)))
        self.size = os.path.getsize(path)

    def read(self, sprite_id):
        address = self.offsets[sprite_id - 1]
        if address == 0:
            return b""
        with open(self.path, "rb") as f:
            f.seek(address)
            head = f.read(5)
            length = struct.unpack("<H", head[3:5])[0]
            return head + f.read(length)

    def write_with(self, target, sprites):
        """Zapisuje kopie z dopisanymi sprite'ami. Tablica adresow rosnie o 4 bajty na
        sprite, wiec wszystkie stare adresy przesuwaja sie o tyle samo."""
        shift = 4 * len(sprites)
        data_start = 8 + 4 * self.count
        with open(self.path, "rb") as src, open(target, "wb") as out:
            out.write(struct.pack("<II", self.signature, self.count + len(sprites)))
            out.write(struct.pack("<%dI" % self.count, *[o + shift if o else 0 for o in self.offsets]))
            address = self.size + shift
            new_offsets = []
            for sprite in sprites:
                new_offsets.append(address)
                address += len(sprite)
            out.write(struct.pack("<%dI" % len(sprites), *new_offsets))
            src.seek(data_start)
            shutil.copyfileobj(src, out, 16 * 1024 * 1024)
            for sprite in sprites:
                out.write(sprite)


# ---------------------------------------------------------------------------------
def write_otml(items):
    lines = ["// Wygenerowane przez client/custom-items.py - nie edytowac recznie.",
             "// Wlasne grafiki przedmiotow (ThingType::unserializeOtml): PNG zamiast sprite'a.",
             "items"]
    for item in sorted(items, key=lambda entry: entry["client"]):
        if item.get("image"):
            lines.append("  %d" % item["client"])
            lines.append("    image: %s" % item["image"])
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description="Wlasne przedmioty z grafika PNG")
    parser.add_argument("--check", action="store_true", help="tylko sprawdz, nic nie zapisuj")
    parser.add_argument("--spec", default=SPEC)
    parser.add_argument("--otb", default=SERVER_OTB)
    parser.add_argument("--dat", default=CLIENT_DAT)
    parser.add_argument("--spr", default=CLIENT_SPR)
    parser.add_argument("--otml", default=CLIENT_OTML)
    parser.add_argument("--backup-dir", default=os.path.join(ROOT, "backups-custom-items-" + time.strftime("%Y%m%d")))
    parser.add_argument("--update", action="store_true",
                        help="nadpisz istniejace typy Tibia.dat i wezly OTB, ktore roznia sie od spisu "
                             "(np. zmiana kategorii marketu, dopisanie wareId); sprite musi sie zgadzac")
    args = parser.parse_args()

    spec = json.load(open(args.spec, encoding="utf-8"))["items"]
    spec.sort(key=lambda entry: entry["client"])
    # format nowych sprite'ow = format Tibia.spr (zgodny z features.lua albo przerwanie)
    spr_alpha = sprformat.spr_alpha(args.spr) if any(item.get("sprite") for item in spec) else False
    for item in spec:
        if item["kind"] not in KINDS:
            fail("nieznany kind %r (%s)" % (item["kind"], item["name"]))
        if sum(1 for key in ("image", "sprite", "spr_ids") if item.get(key)) != 1:
            fail("%s: wpis potrzebuje dokladnie jednego z pol image / sprite / spr_ids" % item["name"])
        if item.get("spr_ids"):
            # gotowe sprite'y, ktore juz sa w Tibia.spr (np. klatka istniejacego efektu) - nic nie
            # dopisujemy do spr, typ w Tibia.dat tylko na nie wskazuje
            ids = item["spr_ids"]
            if not isinstance(ids, list) or not all(isinstance(n, int) and n >= 0 for n in ids) \
                    or len(ids) % tile_count(item) != 0:
                fail("%s: spr_ids to lista id sprite'ow, wielokrotnosc rozmiaru w kratkach" % item["name"])
        image = item.get("image")
        if image and not os.path.isfile(os.path.join(CLIENT_DATA, image.lstrip("/"))):
            fail("brak obrazka %s - najpierw wygeneruj grafiki" % image)
        if item.get("sprite"):
            # jedna sciezka = zwykly sprite, lista = klatki animacji
            paths = item["sprite"] if isinstance(item["sprite"], list) else [item["sprite"]]
            tiles = item.get("tiles")
            if tiles is not None and (not isinstance(tiles, list) or len(tiles) != 2
                                      or not all(isinstance(n, int) and 1 <= n <= 4 for n in tiles)):
                fail("%s: \"tiles\" to [szerokosc, wysokosc] w kratkach, kazda 1..4" % item["name"])
            if len(paths) % tile_count(item) != 0:
                fail("%s: liczba sprite'ow (%d) nie dzieli sie przez rozmiar w kratkach (%d)"
                     % (item["name"], len(paths), tile_count(item)))
            item["_sprites"] = [encode_sprite(os.path.join(ROOT, path), item.get("alpha_threshold"), spr_alpha)
                                for path in paths]

    otb = open(args.otb, "rb").read()
    if otb[-1] != OTB_END:
        fail("items.otb nie konczy sie zamknieciem korzenia")
    otb_map = otb_items(otb)
    otb_span = otb_spans(otb) if args.update else {}
    dat = open(args.dat, "rb").read()
    counts, dat_items, items_end = parse_dat(dat)
    spr = Spr(args.spr) if any(item.get("sprite") or item.get("spr_ids") for item in spec) else None

    otb_new = bytearray()
    otb_replace = {}   # id serwerowe -> nowy wezel (tylko --update)
    dat_new = bytearray()
    dat_replace = {}   # id klienta -> nowy typ (tylko --update)
    spr_new = []
    next_cid = counts[0] + 1
    changes = []
    for item in spec:
        sid, cid = item["server"], item["client"]

        if item.get("sprite"):
            frames = item["_sprites"]
            if cid in dat_items:
                # istniejacy typ: ten sam opis i ten sam obraz pod kazdym jego sprite'em
                start, end, sprites = dat_items[cid]
                if (len(sprites) != len(frames) or any(sid_ > spr.count for sid_ in sprites)
                        or any(spr.read(sid_) != frame for sid_, frame in zip(sprites, frames))):
                    fail("%s: Tibia.dat ma juz typ %d z innym sprite'em" % (item["name"], cid))
                sprite_id = list(sprites)
            else:
                sprite_id = []
                for frame in frames:
                    spr_new.append(frame)
                    sprite_id.append(spr.count + len(spr_new))
                changes.append("spr +%s (%s)" % ("-".join(str(i) for i in (sprite_id[0], sprite_id[-1]))
                                                 if len(sprite_id) > 1 else sprite_id[0], item["name"]))
        elif item.get("spr_ids"):
            sprite_id = list(item["spr_ids"])
            if any(n > spr.count for n in sprite_id):
                fail("%s: spr_ids wskazuje sprite spoza Tibia.spr (jest %d)" % (item["name"], spr.count))
        else:
            fallback_cid = otb_map.get(item["fallback"])
            if not fallback_cid or fallback_cid not in dat_items:
                fail("%s: fallback %d nie istnieje w OTB/dat" % (item["name"], item["fallback"]))
            sprite_id = dat_items[fallback_cid][2][0]
        entry = dat_entry(item, sprite_id)

        # OTB
        if sid in otb_map:
            if otb_map[sid] != cid:
                fail("%s: OTB ma juz id %d -> klient %d (spis: %d)" % (item["name"], sid, otb_map[sid], cid))
            if args.update:
                start, end = otb_span[sid]
                node = otb_node(item)
                if otb[start:end] != node:
                    otb_replace[sid] = node
                    changes.append("OTB ~%d (%s)" % (sid, item["name"]))
        else:
            otb_new += otb_node(item)
            changes.append("OTB +%d (%s)" % (sid, item["name"]))

        # Tibia.dat
        if cid in dat_items:
            start, end, _ = dat_items[cid]
            if dat[start:end] != entry:
                if not args.update:
                    fail("%s: Tibia.dat ma juz inny typ %d (zmiana celowa? uzyj --update)" % (item["name"], cid))
                dat_replace[cid] = entry
                changes.append("dat ~%d (%s)" % (cid, item["name"]))
        elif cid == next_cid:
            dat_new += entry
            next_cid += 1
            changes.append("dat +%d (%s)" % (cid, item["name"]))
        else:
            fail("%s: id klienta %d nie idzie po kolei (nastepne wolne: %d)" % (item["name"], cid, next_cid))

    images = [item for item in spec if item.get("image")]
    otml = write_otml(spec) if images else None
    otml_old = open(args.otml, encoding="utf-8").read() if os.path.exists(args.otml) else None
    if otml != otml_old:
        changes.append("Tibia.otml (%d obrazkow)" % len(images) if otml else "Tibia.otml - do usuniecia")

    if not changes:
        print("wszystko na miejscu: %d przedmiotow" % len(spec))
        return
    for change in changes:
        print(("do zrobienia: " if args.check else "") + change)
    if args.check:
        sys.exit(2)

    os.makedirs(args.backup_dir, exist_ok=True)
    for path, needed in ((args.otb, otb_new or otb_replace), (args.dat, dat_new or dat_replace),
                         (args.otml, True), (args.spr, spr_new)):
        if needed and os.path.exists(path):
            target = os.path.join(args.backup_dir, os.path.basename(path))
            if not os.path.exists(target):
                shutil.copy2(path, target)

    if spr_new:
        tmp = args.spr + ".tmp"
        spr.write_with(tmp, spr_new)
        check = Spr(tmp)
        if check.count != spr.count + len(spr_new):
            fail("weryfikacja Tibia.spr: zly licznik")
        for index, sprite in enumerate(spr_new):
            if check.read(spr.count + index + 1) != sprite:
                fail("weryfikacja Tibia.spr: sprite %d" % (spr.count + index + 1))
        # stary sprite pod przesunietym adresem musi sie czytac tak samo
        for probe in (1, spr.count // 2, spr.count):
            if check.read(probe) != spr.read(probe):
                fail("weryfikacja Tibia.spr: stary sprite %d" % probe)
        os.replace(tmp, args.spr)
    if otb_new or otb_replace:
        # podmiany od konca pliku nie przesuwaja wczesniejszych zakresow
        body = bytearray(otb[:-1])
        for sid in sorted(otb_replace, key=lambda key: otb_span[key][0], reverse=True):
            start, end = otb_span[sid]
            body[start:end] = otb_replace[sid]
        tmp = args.otb + ".tmp"
        with open(tmp, "wb") as f:
            f.write(bytes(body) + otb_new + otb[-1:])
        written = open(tmp, "rb").read()
        check = otb_items(written)
        for item in spec:
            if check.get(item["server"]) != item["client"]:
                fail("weryfikacja OTB nie przeszla dla %d" % item["server"])
        added = sum(1 for entry in spec if entry["server"] not in otb_map)
        if len(check) != len(otb_map) + added:
            fail("weryfikacja OTB: zmienila sie liczba przedmiotow")
        check_spans = otb_spans(written)
        for sid, node in otb_replace.items():
            start, end = check_spans[sid]
            if written[start:end] != node:
                fail("weryfikacja OTB: wezel %d" % sid)
        os.replace(tmp, args.otb)
    if dat_new or dat_replace:
        header = bytearray(dat[:12])
        struct.pack_into("<H", header, 4, next_cid - 1)
        items_part = bytearray(dat[12:items_end])
        for cid in sorted(dat_replace, reverse=True):
            start, end, _ = dat_items[cid]
            items_part[start - 12:end - 12] = dat_replace[cid]
        tmp = args.dat + ".tmp"
        with open(tmp, "wb") as f:
            f.write(bytes(header) + bytes(items_part) + dat_new + dat[items_end:])
        written = open(tmp, "rb").read()
        new_counts, new_items, _ = parse_dat(written)
        if new_counts[0] != next_cid - 1 or new_counts[1:] != counts[1:]:
            fail("weryfikacja Tibia.dat nie przeszla")
        for cid, entry in dat_replace.items():
            start, end, _ = new_items[cid]
            if written[start:end] != entry:
                fail("weryfikacja Tibia.dat: typ %d" % cid)
        # reszta typow bez zmian bajt w bajt
        for cid, (start, end, _) in dat_items.items():
            if cid not in dat_replace:
                n_start, n_end, _ = new_items[cid]
                if written[n_start:n_end] != dat[start:end]:
                    fail("weryfikacja Tibia.dat: nieoczekiwana zmiana typu %d" % cid)
        os.replace(tmp, args.dat)
    if otml != otml_old:
        if otml:
            with open(args.otml, "w", encoding="utf-8") as f:
                f.write(otml)
        else:
            os.remove(args.otml)
    print("zapisano; kopie oryginalow: %s" % args.backup_dir)


if __name__ == "__main__":
    main()
