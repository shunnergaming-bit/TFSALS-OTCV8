#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
merge-effects.py - dolacza paczke efektow i missile'ow (~/tfs1098/packs/*.pack) do
Tibia.dat i Tibia.spr klienta. Notatka: notes/23-efekty-honey.md.

    python3 ~/tfs1098/client/merge-effects.py --out-dir /sciezka   # proba: zapis obok, nic nie podmienia
    python3 ~/tfs1098/client/merge-effects.py                      # dolacza w drzewie klienta
    python3 ~/tfs1098/client/merge-effects.py --append-from ~/upload/honey --outfits 1-9050   # outfity obcego klienta na koniec
    python3 ~/tfs1098/client/merge-effects.py --build-from ~/upload/ra-1280 --effects 610-666 \
            --pack ~/tfs1098/packs/ra-effects-20261122.pack         # NOWA paczka z zakresu efektow obcego klienta

--build-from (22.11.2026, notes/27-efekty-ra.md) robi na VPS-ie to, co tools/honey-effects/pack.js robil
na Windowsie, ale dla wybranego zakresu id: czyta Tibia.dat/.spr obcego klienta (ten sam format co nasz,
spr RGB albo RGBA), wycina wpisy efektow (--effects) i missile'ow (--missiles), sprite'y zapisuje w RGBA
bez powtorzen. Niczego nie dolacza - paczke dolacza potem zwykle wywolanie z --pack.

Co robi:
  1. Efekty i missile z paczki ida NA KONIEC swoich kategorii w Tibia.dat (stare id bez zmian:
     paczka z 21.11.2026 daje efekty 350-3096 i missile 83-336 przy obecnych 349/82).
  2. Ich sprite'y (RGBA) ida na koniec Tibia.spr.
  3. Jesli Tibia.spr jest jeszcze w RGB, caly plik jest przepisywany na RGBA (stare sprite'y
     dostaja alfe 255 - wygladaja tak samo), a w features.lua wlacza sie GameSpritesAlphaChannel.
     Plik i feature musza sie zgadzac, inaczej klient rysuje szum.

Paczka powstaje poza VPS-em (sesja na Windowsie, z HoneyClient). Ma na koncu sha1 - uszkodzona
paczka jest odrzucana. Dolaczone paczki sa spisane w packs/merged.json (sha1 -> zakresy id);
druga proba dolaczenia tej samej paczki nic nie robi. Skrypt dziala na AKTUALNYM dat/spr, wiec wolno go puscic dopiero
w oknie wdrozenia (po zmianach innych narzedzi, np. custom-items.py, aur).

Efekty > 255 i missile > 255 serwer moze wyslac dopiero z U16 w protokole
(GameMagicEffectU16 / GameDistanceEffectU16, wlaczane klientowi przez serwer pakietem 0x43,
od 21.11.2026). Ten skrypt dotyczy tylko plikow klienta.

Przed podmiana kopiuje oryginaly do ~/tfs1098/backups-merge-effects-<data>/.
"""

import argparse
import hashlib
import json
import os
import random
import re
import shutil
import struct
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sprformat  # noqa: E402

THINGS = os.path.join(sprformat.CLIENT, "data", "things", "1098")
# Rejestr dolaczonych paczek: sha1 paczki -> co i gdzie trafilo. Po nim skrypt poznaje, ze paczka
# juz jest w plikach (ksztalt wpisow nie wystarcza: nowe efekty moga wygladac jak juz obecne).
LEDGER = os.path.join(sprformat.ROOT, "packs", "merged.json")

# surowe numery atrybutow Tibia.dat (wersja >= 1000) -> bajty danych za znacznikiem
ATTR_SIZE = {0: 2, 8: 2, 9: 2, 22: 4, 25: 4, 26: 2, 29: 2, 30: 2, 33: 2, 35: 2, 39: 16}
ATTR_MARKET = 34


def fail(message):
    raise SystemExit("BLAD: " + message)


def parse_entry(data, pos, outfit):
    """Jeden typ: (start, koniec, offsety id sprite'ow wzgledem startu)."""
    start, attrs = pos, 0
    while True:
        attr = data[pos]
        pos += 1
        if attr == 255:
            break
        if attr == ATTR_MARKET:
            pos += 6 + 2 + struct.unpack_from("<H", data, pos + 6)[0] + 4
        else:
            pos += ATTR_SIZE.get(attr, 0)
        attrs += 1
        if attrs > 255:
            fail("uszkodzony typ w dat (bajt %d)" % start)
    groups = 1
    if outfit:
        groups = data[pos]
        pos += 1
    refs = []
    for _ in range(groups):
        if outfit:
            pos += 1
        width, height = data[pos], data[pos + 1]
        pos += 2
        if width > 1 or height > 1:
            pos += 1
        layers, px, py, pz, phases = data[pos:pos + 5]
        pos += 5
        if phases > 1:
            pos += 6 + 8 * phases
        for _ in range(width * height * layers * px * py * pz * phases):
            refs.append(pos - start)
            pos += 4
    return start, pos, refs


def parse_dat(data, frame_groups=True):
    """frame_groups=False: obcy klient, ktorego outfity nie maja grup klatek (patrz parse_foreign_dat)."""
    signature = struct.unpack_from("<I", data, 0)[0]
    counts = list(struct.unpack_from("<4H", data, 4))
    pos, cats = 12, []
    for cat in range(4):
        entries = []
        for _ in range(100 if cat == 0 else 1, counts[cat] + 1):
            entry = parse_entry(data, pos, cat == 1 and frame_groups)
            entries.append(entry)
            pos = entry[1]
        cats.append(entries)
    if pos != len(data):
        fail("dat: odczytano %d z %d bajtow" % (pos, len(data)))
    return signature, counts, cats


def parse_foreign_dat(data):
    """Tibia.dat obcego klienta: jedyny pewny sprawdzian formatu to odczyt, ktory konczy sie rowno
    z koncem pliku. Plikowi .otfi obok nie wolno ufac - klient RA (22.11.2026) mial w nim
    "frame-groups: false", a outfity w pliku maja grupy klatek tak jak u nas."""
    for frame_groups in (True, False):
        try:
            return parse_dat(data, frame_groups)
        except (SystemExit, IndexError, struct.error):
            continue
    fail("zrodlowy Tibia.dat nie czyta sie do konca ani z grupami klatek outfitow, ani bez - inny format "
         "(np. id sprite'ow na 16 bitach albo brak czasow klatek); wpisy ida do naszego pliku bez zmian, "
         "wiec takiego zrodla nie da sie dolaczyc wprost")


def read_pack(path):
    data = open(path, "rb").read()
    if data[:4] != b"UEFX" or struct.unpack_from("<I", data, 4)[0] != 1:
        fail("%s: to nie jest paczka UEFX v1" % path)
    if hashlib.sha1(data[:-20]).digest() != data[-20:]:
        fail("%s: zla suma sha1 - paczka uszkodzona" % path)
    effects, missiles, count = struct.unpack_from("<HHI", data, 8)
    pos, sprites, entries = 16, [], []
    for _ in range(count):
        length = struct.unpack_from("<I", data, pos)[0]
        sprites.append(data[pos + 4:pos + 4 + length])
        pos += 4 + length
    for _ in range(effects + missiles):
        length = struct.unpack_from("<I", data, pos)[0]
        entries.append(data[pos + 4:pos + 4 + length])
        pos += 4 + length
    if pos != len(data) - 20:
        fail("%s: rozmiar nie zgadza sie z naglowkiem" % path)
    return effects, missiles, sprites, entries, data[-20:].hex()


def load_ledger():
    if not os.path.exists(LEDGER):
        return {}
    with open(LEDGER, encoding="utf-8") as f:
        return json.load(f)


def rgb_to_rgba(rec):
    """Rekord spr RGB -> RGBA (alfa 255). Przebiegi (przezroczyste, kolorowe) bez zmian."""
    size = struct.unpack_from("<H", rec, 3)[0]
    out = bytearray(rec[:5])
    pos, read, end = 5, 0, 5 + size
    while read < size:
        if pos + 4 > end:
            fail("uszkodzony sprite RGB")
        colored = struct.unpack_from("<H", rec, pos + 2)[0]
        if pos + 4 + colored * 3 > end:
            fail("uszkodzony sprite RGB")
        out += rec[pos:pos + 4]
        src = rec[pos + 4:pos + 4 + colored * 3]
        run = bytearray(colored * 4)
        run[0::4], run[1::4], run[2::4] = src[0::3], src[1::3], src[2::3]
        run[3::4] = b"\xff" * colored
        out += run
        pos += 4 + colored * 3
        read += 4 + colored * 3
    struct.pack_into("<H", out, 3, len(out) - 5)
    return bytes(out)


def decode(rec, alpha):
    """Rekord -> 4096 bajtow RGBA (do weryfikacji)."""
    pixels = bytearray(4096)
    if not rec:
        return bytes(pixels)
    size = struct.unpack_from("<H", rec, 3)[0]
    bpp = 4 if alpha else 3
    pos, read, index = 5, 0, 0
    while read < size and index < 1024:
        transparent, colored = struct.unpack_from("<HH", rec, pos)
        pos += 4
        index += transparent
        for _ in range(colored):
            if index < 1024:
                pixels[index * 4:index * 4 + 3] = rec[pos:pos + 3]
                pixels[index * 4 + 3] = rec[pos + 3] if alpha else 255
            pos += bpp
            index += 1
        read += 4 + colored * bpp
    return bytes(pixels)


def spr_record(data, sprite_id):
    address = struct.unpack_from("<I", data, 8 + (sprite_id - 1) * 4)[0]
    if not address:
        return b""
    return data[address:address + 5 + struct.unpack_from("<H", data, address + 3)[0]]


def write_pack(path, effect_entries, missile_entries, sprites):
    """Zapisuje paczke UEFX v1 (format: tools/honey-effects/pack.js). Wpisy maja lokalne id sprite'ow
    (1..N wg kolejnosci w sprites, 0 = pusty). Zwraca sha1 paczki."""
    if os.path.exists(path):
        fail("%s juz istnieje - paczek sie nie nadpisuje (rejestr packs/merged.json zna je po sha1)" % path)
    body = bytearray(b"UEFX" + struct.pack("<IHHI", 1, len(effect_entries), len(missile_entries), len(sprites)))
    for chunk in list(sprites) + list(effect_entries) + list(missile_entries):
        body += struct.pack("<I", len(chunk)) + chunk
    digest = hashlib.sha1(body).digest()
    with open(path, "wb") as f:
        f.write(body + digest)
    return digest.hex()


def pack_local_sprites(entries, read_record):
    """Wpisy dat z id sprite'ow zrodla -> (wpisy z id lokalnymi, lista rekordow RGBA).
    entries: lista (bajty wpisu, offsety id); read_record(id) -> rekord RGBA albo b"".
    Kolejnosc i deduplikacja (po tresci bez klucza koloru) jak w pack.js."""
    local, by_hash, records, out = {}, {}, [], []
    for raw, refs in entries:
        buf = bytearray(raw)
        for off in refs:
            source_id = struct.unpack_from("<I", buf, off)[0]
            if source_id and source_id not in local:
                rec = read_record(source_id)
                if not rec:
                    local[source_id] = 0
                else:
                    key = hashlib.sha1(rec[3:]).digest()
                    if key not in by_hash:
                        records.append(rec)
                        by_hash[key] = len(records)
                    local[source_id] = by_hash[key]
            struct.pack_into("<I", buf, off, local.get(source_id, 0))
        out.append(bytes(buf))
    return out, records


def parse_range(text, limit, what):
    """'610-666' albo '612' -> (od, do); pusty tekst -> None."""
    if not text:
        return None
    first, _, last = text.partition("-")
    first, last = int(first), int(last or first)
    if first < 1 or last < first or last > limit:
        fail("%s %s poza zakresem zrodla (1-%d)" % (what, text, limit))
    return first, last


def build_pack(args):
    """Paczka z zakresu efektow / missile'ow obcego klienta (katalog z Tibia.dat i Tibia.spr)."""
    if not args.pack:
        fail("--build-from wymaga --pack <nowy plik paczki>")
    src_dat = os.path.join(args.build_from, "Tibia.dat")
    src_spr = os.path.join(args.build_from, "Tibia.spr")
    data = open(src_dat, "rb").read()
    _, counts, cats = parse_foreign_dat(data)
    alpha = sprformat.detect_alpha(src_spr)
    print("zrodlo: dat %s, spr %s" % ("/".join(map(str, counts)), "RGBA" if alpha else "RGB"))
    effects = parse_range(args.effects, counts[2], "efekty")
    missiles = parse_range(args.missiles, counts[3], "missile")
    if not effects and not missiles:
        fail("podaj --effects od-do i/lub --missiles od-do")

    chosen = []
    for cat, span in ((2, effects), (3, missiles)):
        for source_id in range(span[0], span[1] + 1) if span else ():
            start, end, refs = cats[cat][source_id - 1]
            chosen.append((data[start:end], refs))

    with open(src_spr, "rb") as spr:
        _, sprite_count = struct.unpack("<II", spr.read(8))

        def read_record(sprite_id):
            if sprite_id > sprite_count:
                fail("zrodlo: wpis wskazuje sprite %d, a Tibia.spr ma ich %d" % (sprite_id, sprite_count))
            spr.seek(8 + (sprite_id - 1) * 4)
            address = struct.unpack("<I", spr.read(4))[0]
            if not address:
                return b""
            spr.seek(address)
            head = spr.read(5)
            rec = head + spr.read(struct.unpack_from("<H", head, 3)[0])
            return rec if alpha else rgb_to_rgba(rec)

        entries, records = pack_local_sprites(chosen, read_record)

    effect_count = effects[1] - effects[0] + 1 if effects else 0
    digest = write_pack(args.pack, entries[:effect_count], entries[effect_count:], records)
    # kontrola: paczka czyta sie z powrotem i kazdy wpis wskazuje istniejacy sprite
    pack_effects, pack_missiles, pack_sprites, pack_entries, _ = read_pack(args.pack)
    for entry in pack_entries:
        for off in parse_entry(entry, 0, False)[2]:
            if struct.unpack_from("<I", entry, off)[0] > len(pack_sprites):
                fail("kontrola paczki: id sprite'a poza paczka")
    print("ok %s: efekty %d%s, missile %d%s, sprite'y %d, %.1f KB, sha1 %s"
          % (args.pack, pack_effects, " (zrodlo %d-%d)" % effects if effects else "",
             pack_missiles, " (zrodlo %d-%d)" % missiles if missiles else "",
             len(pack_sprites), os.path.getsize(args.pack) / 1024.0, digest))


def sha1_file(path):
    digest = hashlib.sha1()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 22), b""):
            digest.update(chunk)
    return digest.hexdigest()


def read_attrs(data, pos):
    """Atrybuty typu od bajtu pos: ({surowy numer: bajty danych}, pozycja za znacznikiem 255)."""
    attrs = {}
    while True:
        attr = data[pos]
        pos += 1
        if attr == 255:
            return attrs, pos
        if attr == ATTR_MARKET:
            size = 6 + 2 + struct.unpack_from("<H", data, pos + 6)[0] + 4
        else:
            size = ATTR_SIZE.get(attr, 0)
        attrs[attr] = (pos, size)
        pos += size


def item_shape(data, start):
    """(atrybuty, szerokosc, wysokosc, fazy) przedmiotu (jedna grupa klatek)."""
    attrs, pos = read_attrs(data, start)
    width, height = data[pos], data[pos + 1]
    pos += 2
    if width > 1 or height > 1:
        pos += 1
    return attrs, width, height, data[pos + 4]


# --- items.otb: wezel przedmiotu z atrybutow Tibia.dat (jak robi to edytor OTB) ---
OTB_ESCAPE, OTB_START, OTB_END = 0xFD, 0xFE, 0xFF
# surowy atrybut dat -> flaga OTB (server/src/itemloader.h)
OTB_FLAG_OF = {12: 1 << 0, 14: 1 << 1, 15: 1 << 2, 26: 1 << 3, 7: 1 << 4, 17: 1 << 5, 5: 1 << 7,
               8: 1 << 14, 9: 1 << 14, 21: 1 << 15, 18: 1 << 16, 19: 1 << 17, 20: 1 << 18,
               32: 1 << 23, 31: 1 << 25, 6: 1 << 26}
OTB_MOVEABLE, OTB_ALWAYSONTOP, OTB_ANIMATION = 1 << 6, 1 << 13, 1 << 24
OTB_GROUP_OF = ((0, 1), (4, 2), (11, 11), (10, 12))      # ground, container, splash, fluid
OTB_TOPORDER_OF = ((1, 1), (2, 2), (3, 3))               # krawedz podloza, on bottom, on top


def otb_node_from_dat(data, start, server_id, client_id):
    """Wezel OTB zgodny z typem w Tibia.dat. Zgodnosc jest konieczna: serwer dopisuje do pakietu
    przedmiotu licznik (stos), plyn (splash/fluid) i bajt fazy (FLAG_ANIMATION) wedlug OTB, a klient
    czyta je wedlug dat - rozjazd gubi caly pakiet (pulapka z custom-items.py, 18.11.2026)."""
    attrs, _, _, phases = item_shape(data, start)
    flags = 0
    for attr, flag in OTB_FLAG_OF.items():
        if attr in attrs:
            flags |= flag
    if 13 not in attrs:
        flags |= OTB_MOVEABLE
    if phases > 1:
        flags |= OTB_ANIMATION
    group = 0
    for attr, value in OTB_GROUP_OF:
        if attr in attrs:
            group = value
            break
    top_order = 0
    for attr, value in OTB_TOPORDER_OF:
        if attr in attrs:
            top_order = value
            flags |= OTB_ALWAYSONTOP
            break
    body = bytearray([group]) + struct.pack("<I", flags)

    def put(key, value):
        body.extend(bytes([key]) + struct.pack("<H", len(value)) + value)

    put(0x10, struct.pack("<H", server_id))
    put(0x11, struct.pack("<H", client_id))
    if 0 in attrs:
        put(0x14, data[attrs[0][0]:attrs[0][0] + 2])                      # predkosc podloza
    if 22 in attrs:
        put(0x2A, data[attrs[22][0]:attrs[22][0] + 4])                    # swiatlo: poziom u16, kolor u16
    if top_order:
        put(0x2B, bytes([top_order]))
    escaped = bytearray()
    for byte in body:
        if byte in (OTB_ESCAPE, OTB_START, OTB_END):
            escaped.append(OTB_ESCAPE)
        escaped.append(byte)
    return bytes([OTB_START]) + bytes(escaped) + bytes([OTB_END])


def otb_server_ids(otb):
    """{id serwera: id klienta} z items.otb (dzieci korzenia)."""
    result, stack, i = {}, [], 4
    while i < len(otb):
        byte = otb[i]
        if byte == OTB_ESCAPE:
            stack[-1].append(otb[i + 1])
            i += 2
        elif byte == OTB_START:
            stack.append(bytearray([otb[i + 1]]))
            i += 2
        elif byte == OTB_END:
            node = stack.pop()
            if len(stack) == 1:
                pos, found = 5, {}
                while pos + 3 <= len(node):
                    length = node[pos + 1] | (node[pos + 2] << 8)
                    found[node[pos]] = bytes(node[pos + 3:pos + 3 + length])
                    pos += 3 + length
                if 0x10 in found:
                    result[struct.unpack("<H", found[0x10])[0]] = struct.unpack("<H", found.get(0x11, b"\0\0"))[0]
            i += 1
        else:
            stack[-1].append(byte)
            i += 1
    if stack:
        fail("items.otb: niedomkniete wezly")
    return result


def xml_item_ids(path):
    """Id wymienione w items.xml (takze zakresy fromid-toid) - wolne w OTB, ale zajete nazwa/atrybutami."""
    taken = set()
    text = open(path, encoding="utf-8", errors="replace").read()
    for match in re.finditer(r'<item\s+id="(\d+)"', text):
        taken.add(int(match.group(1)))
    for match in re.finditer(r'<item\s+fromid="(\d+)"\s+toid="(\d+)"', text):
        taken.update(range(int(match.group(1)), int(match.group(2)) + 1))
    return taken


def select_items(src, src_cats, record_of):
    """Wybor usera z 25.11.2026 (notes/30): bez pustych i bez duzych ikon (podnoszone, co najmniej 2x2);
    z reszty podloza, przedmioty do podniesienia i wszystko 1x1. Zwraca numery klienta w zrodle."""
    chosen = []
    for index, (start, _, refs) in enumerate(src_cats[0]):
        attrs, width, height, _ = item_shape(src, start)
        pickup = 17 in attrs
        if pickup and width >= 2 and height >= 2:
            continue
        if not (0 in attrs or pickup or (width == 1 and height == 1)):
            continue
        if not any(len(record_of(struct.unpack_from("<I", src, start + off)[0])) > 5 for off in refs):
            continue
        chosen.append(index + 100)
    return chosen


def append_things(args, cat):
    """Typy obcego klienta NA KONIEC naszej kategorii (0 = itemy, 1 = outfity), prosto z jego
    Tibia.dat/.spr (25.11.2026, notes/30-outfity-itemy-honey.md). Bez paczki posredniej - sprite'ow
    sa setki MB. Sprite'y: RGBA, bez powtorzen (takze wzgledem tych, ktore juz mamy). Pliki czytane
    przez mmap - stary spr nie trafia do RAM-u.
      outfity: zakres --outfits; zrodlo nr N -> nasz (licznik + N - pierwszy + 1), puste tez, zeby
               przesuniecie bylo stale;
      itemy:   wybor select_items(); kazdy dostaje kolejny numer klienta, wolny numer serwera i wezel
               w items.otb; tabela numerow trafia do packs/honey-items-map.json."""
    import mmap

    alpha = sprformat.spr_alpha(args.spr, args.features)
    if not alpha:
        fail("nasz Tibia.spr musi byc juz w RGBA (dolacz najpierw paczke efektow)")
    what = "items" if cat == 0 else "outfits"
    first_id = 100 if cat == 0 else 1
    src_dat_path = os.path.join(args.append_from, "Tibia.dat")
    src_spr_path = os.path.join(args.append_from, "Tibia.spr")
    src = open(src_dat_path, "rb").read()
    try:
        _, src_counts, src_cats = parse_dat(src, True)
    except (SystemExit, IndexError, struct.error):
        fail("zrodlowy Tibia.dat nie ma outfitow z grupami klatek - wpisow nie da sie przeniesc bez zmian")
    src_alpha = sprformat.detect_alpha(src_spr_path)

    dat = open(args.dat, "rb").read()
    signature, counts, cats = parse_dat(dat)
    print("zrodlo: dat %s, spr %s; nasz dat %s" % ("/".join(map(str, src_counts)), "RGBA" if src_alpha else "RGB",
                                                  "/".join(map(str, counts))))

    def record_at(view, count, sprite_id):
        if not sprite_id or sprite_id > count:
            return b""
        address = struct.unpack_from("<I", view, 8 + (sprite_id - 1) * 4)[0]
        if not address:
            return b""
        return view[address:address + 5 + struct.unpack_from("<H", view, address + 3)[0]]

    with open(args.spr, "rb") as old_file, open(src_spr_path, "rb") as src_file:
        old = mmap.mmap(old_file.fileno(), 0, access=mmap.ACCESS_READ)
        hon = mmap.mmap(src_file.fileno(), 0, access=mmap.ACCESS_READ)
        spr_signature, old_count = struct.unpack_from("<II", old, 0)
        src_count = struct.unpack_from("<I", hon, 4)[0]

        if cat == 1:
            span = parse_range(args.outfits, src_counts[1], "outfity")
            if not span:
                fail("podaj --outfits od-do (numery w zrodle)")
            source_ids = list(range(span[0], span[1] + 1))
            key = "append:%s:outfits:%d-%d" % (sha1_file(src_dat_path), span[0], span[1])
        else:
            if args.items != "small":
                fail("--items przyjmuje na razie tylko wybor 'small' (podloza, do podniesienia, 1x1; bez pustych i duzych ikon)")
            source_ids = select_items(src, src_cats, lambda sprite_id: record_at(hon, src_count, sprite_id))
            key = "append:%s:items:small" % sha1_file(src_dat_path)
        added = len(source_ids)
        new_counts = list(counts)
        new_counts[cat] += added
        if new_counts[cat] > 65535:
            fail("licznik kategorii przekroczylby 65535 (%d)" % new_counts[cat])
        first_new = counts[cat] + 1
        new_ids = list(range(first_new, first_new + added))

        ledger = load_ledger()
        if key in ledger:
            if counts[cat] >= ledger[key][what][1]:
                print("to jest juz dolaczone %s jako %d-%d - nic nie robie"
                      % (ledger[key]["date"], ledger[key][what][0], ledger[key][what][1]))
                return
            fail("rejestr %s mowi, ze wpisy sa dolaczone, ale Tibia.dat ma ich mniej (przywrocony z kopii?). "
                 "Usun wpis %s z rejestru i uruchom ponownie." % (LEDGER, key))

        out_dir = args.out_dir or os.path.dirname(args.dat)
        os.makedirs(out_dir, exist_ok=True)
        suffix = "" if args.out_dir else ".tmp"
        dat_out = os.path.join(out_dir, "Tibia.dat" + suffix)
        spr_out = os.path.join(out_dir, "Tibia.spr" + suffix)
        otb_out = os.path.join(out_dir, "items.otb" + suffix) if args.out_dir else args.otb + ".tmp"
        map_out = os.path.join(out_dir if args.out_dir else os.path.dirname(LEDGER), "honey-items-map.json")
        for path in (dat_out, spr_out) + ((otb_out,) if cat == 0 else ()):
            if os.path.exists(path):
                fail("%s juz istnieje - usun recznie" % path)

        # --- itemy: numery serwera i wezly OTB (przed jakimkolwiek zapisem) ---
        otb = otb_nodes = server_ids = None
        if cat == 0:
            otb = open(args.otb, "rb").read()
            if otb[-1] != OTB_END:
                fail("items.otb nie konczy sie zamknieciem korzenia")
            used = otb_server_ids(otb)
            if max(used.values()) != counts[0]:
                fail("items.otb: najwyzszy numer klienta %d, a Tibia.dat konczy sie na %d - pliki sie rozjechaly"
                     % (max(used.values()), counts[0]))
            taken = set(used) | xml_item_ids(args.items_xml)
            top = max(used)                       # ostatni wlasny przedmiot (custom-items) - za nim zostaje zapas
            low = [sid for sid in range(100, top) if sid not in taken]
            high = [sid for sid in range(65534, top, -1) if sid not in taken]
            free = low + high                     # najpierw dziury ponizej, potem od gory zakresu w dol
            if len(free) < added:
                fail("wolnych numerow serwera jest %d, a potrzeba %d" % (len(free), added))
            server_ids = free[:added]
            print("numery serwera: %d z dziur ponizej %d, %d od 65534 w dol (najnizszy %d); zapas na wlasne przedmioty: %d-%d"
                  % (min(added, len(low)), top, max(0, added - len(low)), min(server_ids[len(low):] or [0]),
                     top + 1, (min(server_ids[len(low):]) - 1) if added > len(low) else 65534))

        # tresc -> nasz id (pierwszy), zeby nie dopisywac sprite'ow, ktore juz mamy
        known = {}
        for sprite_id in range(1, old_count + 1):
            rec = record_at(old, old_count, sprite_id)
            if len(rec) > 5:
                known.setdefault(hashlib.md5(rec[3:]).digest(), sprite_id)

        new_records, mapping, entries, oversized = [], {}, [], set()
        cid_of = dict(zip(source_ids, new_ids))
        for source_id, new_id in zip(source_ids, new_ids):
            start, end, refs = src_cats[cat][source_id - first_id]
            buf = bytearray(src[start:end])
            for off in refs:
                sprite_id = struct.unpack_from("<I", buf, off)[0]
                if sprite_id and sprite_id not in mapping:
                    if sprite_id > src_count:
                        fail("zrodlo: typ %d wskazuje sprite %d, a Tibia.spr ma ich %d" % (source_id, sprite_id, src_count))
                    rec = record_at(hon, src_count, sprite_id)
                    if rec and not src_alpha:
                        rec = rgb_to_rgba(rec)
                    if len(rec) <= 5:
                        mapping[sprite_id] = 0
                    else:
                        digest = hashlib.md5(rec[3:]).digest()
                        if digest not in known:
                            new_records.append(rec)
                            known[digest] = old_count + len(new_records)
                        mapping[sprite_id] = known[digest]
                struct.pack_into("<I", buf, off, mapping.get(sprite_id, 0))
            if len(refs) > MAX_TYPE_SPRITES:
                if cat != 1:
                    fail("item zrodla %d ma ponad %d sprite'ow - klient odrzucilby caly dat" % (source_id, MAX_TYPE_SPRITES))
                print("outfit zrodla %d ma %d sprite'ow (limit klienta %d) - wpisany jako pusty" % (source_id, len(refs), MAX_TYPE_SPRITES))
                oversized.add(source_id)
                buf = bytearray(EMPTY_OUTFIT)
            if cat == 0:
                # wpis marketu ma numery klienta ZRODLA (tradeAs, showAs) - przepinamy na nowy numer
                attrs, _ = read_attrs(buf, 0)
                if ATTR_MARKET in attrs:
                    struct.pack_into("<HH", buf, attrs[ATTR_MARKET][0] + 2, new_id, new_id)
            entries.append(bytes(buf))
        if cat == 0:
            otb_nodes = [otb_node_from_dat(entry, 0, sid, new_id)
                         for entry, sid, new_id in zip(entries, server_ids, new_ids)]

        final_count = old_count + len(new_records)
        shift = len(new_records) * 4            # o tyle rosnie tablica adresow, wiec o tyle przesuwa sie stara tresc
        old_body = 8 + old_count * 4
        position = len(old) + shift
        table = bytearray(final_count * 4)
        for sprite_id in range(1, old_count + 1):
            address = struct.unpack_from("<I", old, 8 + (sprite_id - 1) * 4)[0]
            if address:
                if address < old_body:
                    fail("nasz spr: sprite %d ma adres w tablicy" % sprite_id)
                struct.pack_into("<I", table, (sprite_id - 1) * 4, address + shift)
        with open(spr_out, "wb") as out:
            out.write(struct.pack("<II", spr_signature, final_count))
            out.seek(8 + len(table))
            for chunk_start in range(old_body, len(old), 1 << 24):
                out.write(old[chunk_start:min(len(old), chunk_start + (1 << 24))])
            for index, rec in enumerate(new_records):
                struct.pack_into("<I", table, (old_count + index) * 4, position)
                out.write(rec)
                position += len(rec)
            if position > 0xFFFFFFFF:
                fail("Tibia.spr przekroczylby 4 GB")
            out.seek(8)
            out.write(table)

        def raw(items):
            return dat[items[0][0]:items[-1][1]] if items else b""

        with open(dat_out, "wb") as out:
            out.write(struct.pack("<I4H", signature, *new_counts))
            for index in range(4):
                out.write(raw(cats[index]))
                if index == cat:
                    for buf in entries:
                        out.write(buf)

        # --- weryfikacja: stare typy i stare sprite'y bez zmian, kazdy sprite nowego typu = zrodlowy ---
        new_dat = open(dat_out, "rb").read()
        _, check_counts, new_cats = parse_dat(new_dat)
        if check_counts != new_counts:
            fail("weryfikacja dat: liczniki")
        for index in range(4):
            for old_entry, new_entry in zip(cats[index], new_cats[index]):
                if dat[old_entry[0]:old_entry[1]] != new_dat[new_entry[0]:new_entry[1]]:
                    fail("weryfikacja dat: zmienil sie stary typ (kategoria %d)" % index)
        with open(spr_out, "rb") as new_file:
            new = mmap.mmap(new_file.fileno(), 0, access=mmap.ACCESS_READ)
            if struct.unpack_from("<II", new, 0) != (spr_signature, final_count) or len(new) != position:
                fail("weryfikacja spr: naglowek albo rozmiar")
            for sprite_id in range(1, old_count + 1):
                if record_at(old, old_count, sprite_id) != record_at(new, final_count, sprite_id):
                    fail("weryfikacja spr: stary sprite %d" % sprite_id)
            checked = 0
            for index, source_id in enumerate(source_ids):
                start, end, refs = src_cats[cat][source_id - first_id]
                new_entry = new_cats[cat][len(cats[cat]) + index]
                if source_id in oversized:
                    continue
                if refs != new_entry[2] or end - start != new_entry[1] - new_entry[0]:
                    fail("weryfikacja dat: typ zrodla %d ma inny ksztalt po przeniesieniu" % source_id)
                for off in refs:
                    want = record_at(hon, src_count, struct.unpack_from("<I", src, start + off)[0])
                    if want and not src_alpha:
                        want = rgb_to_rgba(want)
                    got = record_at(new, final_count, struct.unpack_from("<I", new_dat, new_entry[0] + off)[0])
                    if (want[3:] if len(want) > 5 else b"") != (got[3:] if len(got) > 5 else b""):
                        fail("weryfikacja spr: typ zrodla %d, inny sprite niz w zrodle" % source_id)
                    checked += 1
            new.close()
        old.close()
        hon.close()

    if cat == 0:
        with open(otb_out, "wb") as out:
            out.write(otb_sorted(otb[:-1] + b"".join(otb_nodes) + otb[-1:])[0])   # klient wymaga kolejnosci rosnacej
        after = otb_server_ids(open(otb_out, "rb").read())
        if len(after) != len(used) + added:
            fail("weryfikacja otb: liczba wezlow")
        for sid, cid in used.items():
            if after.get(sid) != cid:
                fail("weryfikacja otb: zmienil sie stary wezel %d" % sid)
        for sid, new_id in zip(server_ids, new_ids):
            if after.get(sid) != new_id:
                fail("weryfikacja otb: nowy wezel %d" % sid)
        with open(map_out, "w", encoding="utf-8") as f:
            json.dump({"source": args.append_from, "date": time.strftime("%Y-%m-%d"),
                       "columns": ["honey_client_id", "client_id", "server_id"],
                       "items": [list(row) for row in zip(source_ids, new_ids, server_ids)]}, f)
            f.write("\n")

    print("weryfikacja ok: dat %s; spr %d sprite'ow (+%d nowych), %.1f MB; sprawdzono %d odwolan nowych typow"
          % ("/".join(map(str, new_counts)), final_count, len(new_records), position / 1048576.0, checked))
    if cat == 1:
        print("nowe outfity: %d-%d (zrodlo %d-%d, przesuniecie +%d)"
              % (first_new, new_counts[1], source_ids[0], source_ids[-1], first_new - source_ids[0]))
    else:
        print("nowe itemy: %d sztuk, numery klienta %d-%d; tabela numerow: %s"
              % (added, first_new, new_counts[0], map_out))
    if args.out_dir:
        print("proba: wynik w %s, drzewo klienta i serwer bez zmian" % out_dir)
        return

    os.makedirs(args.backup_dir, exist_ok=True)
    for path in (args.dat, args.spr) + ((args.otb,) if cat == 0 else ()):
        target = os.path.join(args.backup_dir, os.path.basename(path))
        if not os.path.exists(target):
            shutil.copy2(path, target)
    os.replace(spr_out, args.spr)
    os.replace(dat_out, args.dat)
    if cat == 0:
        os.replace(otb_out, args.otb)
    sprformat.spr_alpha(args.spr, args.features)
    ledger[key] = {
        "source": args.append_from,
        "date": time.strftime("%Y-%m-%d"),
        what: [first_new, new_counts[cat]],
        "sprites": [old_count + 1, final_count],
    }
    if cat == 1:
        ledger[key]["source_outfits"] = [source_ids[0], source_ids[-1]]
    with open(LEDGER, "w", encoding="utf-8") as f:
        json.dump(ledger, f, indent=2, sort_keys=True)
        f.write("\n")
    print("zapisano; kopie oryginalow: %s" % args.backup_dir)
    if cat == 0:
        print("Dalej: python3 client/sync-items.py (OTB do klienta), restart serwera i publikacja klienta - razem.")


# Klient (ThingType::unserialize) odrzuca CALY Tibia.dat, gdy jeden typ ma wiecej sprite'ow:
# "a thing type has more than 4096 sprites" -> "Unable to load dat file" przy logowaniu (25.11.2026,
# outfity Honey 9026 i 9027 po 4608 sprite'ow).
MAX_TYPE_SPRITES = 4096
EMPTY_OUTFIT = bytes([255, 1, 0, 1, 1, 1, 1, 1, 1, 1]) + b"\0\0\0\0"   # 1 grupa, 1x1, 1 klatka, sprite 0


def blank_oversized(args):
    """Podmienia w naszym Tibia.dat outfity ponad limit klienta na puste wpisy (numery zostaja)."""
    dat = open(args.dat, "rb").read()
    signature, counts, cats = parse_dat(dat)
    for cat in (0, 2, 3):
        if any(len(entry[2]) > MAX_TYPE_SPRITES for entry in cats[cat]):
            fail("kategoria %d ma typ ponad %d sprite'ow - tego skrypt nie naprawia" % (cat, MAX_TYPE_SPRITES))
    bad = [index + 1 for index, entry in enumerate(cats[1]) if len(entry[2]) > MAX_TYPE_SPRITES]
    if not bad:
        print("zaden typ nie przekracza %d sprite'ow - nic nie robie" % MAX_TYPE_SPRITES)
        return
    out = bytearray(dat[:cats[1][0][0]])
    for index, (start, end, _) in enumerate(cats[1]):
        out += EMPTY_OUTFIT if index + 1 in bad else dat[start:end]
    out += dat[cats[1][-1][1]:]
    _, new_counts, new_cats = parse_dat(bytes(out))
    if new_counts != counts or max(len(entry[2]) for cat in new_cats for entry in cat) > MAX_TYPE_SPRITES:
        fail("weryfikacja po podmianie")
    for cat in (0, 2, 3):
        if dat[cats[cat][0][0]:cats[cat][-1][1]] != bytes(out[new_cats[cat][0][0]:new_cats[cat][-1][1]]):
            fail("weryfikacja: zmienila sie kategoria %d" % cat)
    os.makedirs(args.backup_dir, exist_ok=True)
    target = os.path.join(args.backup_dir, "Tibia.dat.before-blank")
    if not os.path.exists(target):
        shutil.copy2(args.dat, target)
    with open(args.dat + ".tmp", "wb") as f:
        f.write(out)
    os.replace(args.dat + ".tmp", args.dat)
    print("outfity ponad %d sprite'ow zastapione pustymi: %s (kopia: %s)" % (MAX_TYPE_SPRITES, bad, target))


ATTR_ANIMATE_ALWAYS = 28
PETS_LUA = os.path.join(sprformat.ROOT, "server", "data", "lib", "core", "pets.lua")


def pet_outfits(args):
    """Dopisuje atrybut "animate always" outfitom petow z server/data/lib/core/pets.lua.
    Pet jest rysowany przy postaci jako pole wings outfitu (Outfit::draw -> drawWings): typ bez tego
    atrybutu i bez grupy klatek "idle" bierze klatke z kroku postaci, wiec stoi, gdy postac stoi.
    Z atrybutem klient przewija wszystkie klatki w petli 1 s. Ponowne uruchomienie nic nie zmienia."""
    looktypes = sorted(set(int(v) for v in re.findall(r"looktype\s*=\s*(\d+)", open(PETS_LUA, encoding="utf-8").read())))
    if not looktypes:
        fail("w %s nie ma zadnego looktype" % PETS_LUA)
    dat = open(args.dat, "rb").read()
    signature, counts, cats = parse_dat(dat)
    outfits = cats[1]
    todo = []
    for looktype in looktypes:
        if looktype < 1 or looktype > len(outfits):
            fail("looktype %d spoza Tibia.dat (outfitow: %d)" % (looktype, len(outfits)))
        start, end, sprites = outfits[looktype - 1]
        if not sprites:
            fail("looktype %d jest pusty" % looktype)
        attrs, _ = read_attrs(dat, start)
        if ATTR_ANIMATE_ALWAYS not in attrs:
            todo.append(looktype)
    if not todo:
        print("wszystkie %d outfitow petow maja juz animate always - nic nie robie" % len(looktypes))
        return
    out = bytearray(dat[:outfits[0][0]])
    marked = set(todo)
    for index, (start, end, _) in enumerate(outfits):
        if index + 1 in marked:
            out.append(ATTR_ANIMATE_ALWAYS)
        out += dat[start:end]
    out += dat[outfits[-1][1]:]
    out = bytes(out)
    _, new_counts, new_cats = parse_dat(out)
    if new_counts != counts or len(out) != len(dat) + len(todo):
        fail("weryfikacja po dopisaniu atrybutu")
    for cat in (0, 2, 3):
        if dat[cats[cat][0][0]:cats[cat][-1][1]] != out[new_cats[cat][0][0]:new_cats[cat][-1][1]]:
            fail("weryfikacja: zmienila sie kategoria %d" % cat)
    for index, (start, end, sprites) in enumerate(new_cats[1]):
        old_start, old_end, old_sprites = outfits[index]
        shift = 1 if index + 1 in marked else 0   # entry[2] to offsety id sprite'ow od poczatku wpisu
        if [offset - shift for offset in sprites] != old_sprites:
            fail("weryfikacja: zmienily sie sprite'y outfitu %d" % (index + 1))
        if index + 1 in marked:
            attrs, _ = read_attrs(out, start)
            if ATTR_ANIMATE_ALWAYS not in attrs or out[start + 1:end] != dat[old_start:old_end]:
                fail("weryfikacja: outfit %d" % (index + 1))
        elif out[start:end] != dat[old_start:old_end]:
            fail("weryfikacja: outfit %d zmieniony, a nie powinien" % (index + 1))
    if args.out_dir:
        os.makedirs(args.out_dir, exist_ok=True)
        target = os.path.join(args.out_dir, "Tibia.dat")
        with open(target, "wb") as f:
            f.write(out)
        print("proba: %s (animate always dla %s)" % (target, todo))
        return
    os.makedirs(args.backup_dir, exist_ok=True)
    backup = os.path.join(args.backup_dir, "Tibia.dat.before-pets")
    if not os.path.exists(backup):
        shutil.copy2(args.dat, backup)
    with open(args.dat + ".tmp", "wb") as f:
        f.write(out)
    os.replace(args.dat + ".tmp", args.dat)
    print("animate always dopisane outfitom petow: %s (kopia: %s)" % (todo, backup))


def otb_sorted(otb):
    """items.otb z wezlami przedmiotow ulozonymi ROSNACO po numerze serwera.
    Klient (ItemType::unserialize) przy kazdym wezle dopelnia brakujace numery petla
    `while(lastId != serverId - 1) lastId++` na uint16: wezel o numerze NIZSZYM niz poprzedni to
    ~65 tys. obrotow i tyle samo pustych typow nadpisujacych prawdziwe. 25.11.2026 dopisane na koncu
    8704 wezly (czesc malejaco) zawiesily klienta zaraz po wejsciu do gry (game_lootlabels -> loadOtb).
    Serwerowi kolejnosc jest obojetna."""
    if otb[4] != OTB_START or otb[-1] != OTB_END:
        fail("items.otb: zly poczatek albo koniec")
    i, n = 6, len(otb) - 1
    while i < n and otb[i] != OTB_START:                 # dane korzenia (wersja OTB)
        i += 2 if otb[i] == OTB_ESCAPE else 1
    head, nodes = otb[:i], []
    while i < n:
        if otb[i] != OTB_START:
            fail("items.otb: smieci miedzy wezlami (bajt %d)" % i)
        start, depth, i = i, 1, i + 2
        while depth:
            byte = otb[i]
            if byte == OTB_ESCAPE:
                i += 2
            elif byte == OTB_START:
                depth += 1
                i += 2
            else:
                depth -= byte == OTB_END
                i += 1
        raw = otb[start:i]
        plain, j = bytearray(), 2
        while j < len(raw) - 1:
            if raw[j] == OTB_ESCAPE:
                j += 1
            plain.append(raw[j])
            j += 1
        pos, sid = 4, None                                # za flagami (typ wezla juz pominiety)
        while pos + 3 <= len(plain):
            length = plain[pos + 1] | (plain[pos + 2] << 8)
            if plain[pos] == 0x10:
                sid = plain[pos + 3] | (plain[pos + 4] << 8)
                break
            pos += 3 + length
        if sid is None:
            fail("items.otb: wezel bez numeru serwera (bajt %d)" % start)
        nodes.append((sid, raw))
    ids = [sid for sid, _ in nodes]
    if len(set(ids)) != len(ids):
        fail("items.otb: powtorzony numer serwera")
    nodes.sort(key=lambda node: node[0])
    out = head + b"".join(raw for _, raw in nodes) + otb[-1:]
    if len(out) != len(otb):
        fail("items.otb: po ulozeniu zmienil sie rozmiar")
    return out, sum(1 for a, b in zip(ids, ids[1:]) if b < a)


def sort_otb(args):
    otb = open(args.otb, "rb").read()
    out, descents = otb_sorted(otb)
    if out == otb:
        print("items.otb jest juz ulozony rosnaco - nic nie robie")
        return
    if otb_server_ids(out) != otb_server_ids(otb):
        fail("weryfikacja: po ulozeniu zmienila sie zawartosc")
    os.makedirs(args.backup_dir, exist_ok=True)
    target = os.path.join(args.backup_dir, "items.otb.before-sort")
    if not os.path.exists(target):
        shutil.copy2(args.otb, target)
    with open(args.otb + ".tmp", "wb") as f:
        f.write(out)
    os.replace(args.otb + ".tmp", args.otb)
    print("items.otb ulozony rosnaco (bylo %d miejsc, gdzie numer malal); kopia: %s" % (descents, target))


NAMES_BEGIN = "\t<!-- honey-items:begin (blok generuje client/merge-effects.py, opcja name-items; nie edytowac recznie) -->\n"
NAMES_END = "\t<!-- honey-items:end -->\n"


def name_items(args):
    """Nazwy itemow dolaczonych z Honey w items.xml serwera (25.11.2026). Bez wpisu przedmiot nie ma
    nazwy w grze, a edytor map usera go nie pokazuje. Nazwa: z wpisu marketu w Tibia.dat, a gdy go nie
    ma - rodzajowa z przedrostkiem "honey" (latwo wyszukac w edytorze). Blok miedzy znacznikami jest
    przy kazdym uruchomieniu budowany od nowa; wpisy poza nim sa nietykalne."""
    from xml.sax.saxutils import quoteattr

    map_path = os.path.join(os.path.dirname(LEDGER), "honey-items-map.json")
    with open(map_path, encoding="utf-8") as f:
        rows = json.load(f)["items"]
    dat = open(args.dat, "rb").read()
    _, counts, cats = parse_dat(dat)
    named = []
    for _, client_id, server_id in rows:
        start = cats[0][client_id - 100][0]
        attrs, _, _, _ = item_shape(dat, start)
        name = ""
        if ATTR_MARKET in attrs:
            pos = attrs[ATTR_MARKET][0]
            length = struct.unpack_from("<H", dat, pos + 6)[0]
            name = dat[pos + 8:pos + 8 + length].decode("latin-1").strip().lower()
            name = "".join(ch for ch in name if 32 <= ord(ch) < 127)
        if not name:
            name = ("honey ground" if 0 in attrs else "honey border" if 1 in attrs
                    else "honey item" if 17 in attrs else "honey decoration")
        named.append((server_id, name))
    named.sort()
    lines, index = [], 0
    while index < len(named):
        last = index
        while (last + 1 < len(named) and named[last + 1][1] == named[index][1]
               and named[last + 1][0] == named[last][0] + 1):
            last += 1
        name = quoteattr(named[index][1])
        if last == index:
            lines.append('\t<item id="%d" article="a" name=%s />\n' % (named[index][0], name))
        else:
            lines.append('\t<item fromid="%d" toid="%d" article="a" name=%s />\n' % (named[index][0], named[last][0], name))
        index = last + 1
    block = NAMES_BEGIN + "".join(lines) + NAMES_END

    text = open(args.items_xml, encoding="utf-8").read()
    if NAMES_BEGIN in text:
        head, rest = text.split(NAMES_BEGIN, 1)
        text = head + rest.split(NAMES_END, 1)[1]
    # poza blokiem zaden z tych numerow nie moze juz miec wpisu
    taken = set()
    for match in re.finditer(r'<item\s+id="(\d+)"', text):
        taken.add(int(match.group(1)))
    for match in re.finditer(r'<item\s+fromid="(\d+)"\s+toid="(\d+)"', text):
        taken.update(range(int(match.group(1)), int(match.group(2)) + 1))
    both = sorted(taken & {server_id for server_id, _ in named})
    if both:
        fail("items.xml ma juz wpisy dla numerow nowych itemow: %s..." % both[:5])
    if text.count("</items>") != 1:
        fail("items.xml: nie znalazlem pojedynczego </items>")
    text = text.replace("</items>", block + "</items>")
    os.makedirs(args.backup_dir, exist_ok=True)
    target = os.path.join(args.backup_dir, "items.xml.before-names")
    if not os.path.exists(target):
        shutil.copy2(args.items_xml, target)
    with open(args.items_xml + ".tmp", "w", encoding="utf-8") as f:
        f.write(text)
    import xml.etree.ElementTree as ET
    ET.parse(args.items_xml + ".tmp")                     # plik musi sie dalej parsowac
    os.replace(args.items_xml + ".tmp", args.items_xml)
    kinds = {}
    for _, name in named:
        key = name if name.startswith("honey ") else "(nazwa z marketu)"
        kinds[key] = kinds.get(key, 0) + 1
    print("items.xml: %d itemow w %d wpisach; %s; kopia: %s" % (len(named), len(lines), kinds, target))
    print("Dalej: python3 client/sync-items.py, restart serwera (albo reload items) i publikacja klienta.")


# Edytor map (RME i forki, np. Tilera): GraphicManager::loadSpriteMetadata liczy typy zmienna uint16
# (`uint16_t id = 100; while(id <= item_count + creature_count)`), wiec gdy itemy + outfity > 65534,
# petla nigdy sie nie konczy - edytor staje na "Loading metadata file... (0%)" (25.11.2026).
EDITOR_MAX_TYPES = 65534
EDITOR_OUTFITS = 1978        # outfity sprzed importu z Honey - tyle uzywaja potwory i NPC serwera


def editor_files(args):
    """Komplet dat/otb/xml dla edytora map w editor-files/, przyciety do limitu edytora:
    outfity tylko 1-EDITOR_OUTFITS, itemy do numeru klienta (EDITOR_MAX_TYPES - EDITOR_OUTFITS);
    przedmioty ponad ten numer znikaja tez z items.otb i items.xml edytora (nie mialyby grafiki).
    Plikow klienta i serwera nie rusza. Tibia.spr robi osobno spr-to-rgb.py."""
    out_dir = os.path.join(sprformat.ROOT, "editor-files")
    dat = open(args.dat, "rb").read()
    signature, counts, cats = parse_dat(dat)
    outfits = min(counts[1], EDITOR_OUTFITS)
    last_item = min(counts[0], EDITOR_MAX_TYPES - outfits)

    def raw(items):
        return dat[items[0][0]:items[-1][1]] if items else b""

    new_counts = [last_item, outfits, counts[2], counts[3]]
    body = (struct.pack("<I4H", signature, *new_counts) + raw(cats[0][:last_item - 99])
            + raw(cats[1][:outfits]) + raw(cats[2]) + raw(cats[3]))
    _, check, _ = parse_dat(body)
    if check != new_counts or check[0] + check[1] > EDITOR_MAX_TYPES:
        fail("editor-files: weryfikacja dat")

    otb = open(args.otb, "rb").read()
    i, n = 6, len(otb) - 1
    while i < n and otb[i] != OTB_START:
        i += 2 if otb[i] == OTB_ESCAPE else 1
    kept, cut = [otb[:i]], set()
    while i < n:
        start, depth, i = i, 1, i + 2
        while depth:
            byte = otb[i]
            if byte == OTB_ESCAPE:
                i += 2
            elif byte == OTB_START:
                depth += 1
                i += 2
            else:
                depth -= byte == OTB_END
                i += 1
        node = otb[start:i]
        ids = otb_server_ids(b"\0\0\0\0" + bytes([OTB_START, 0]) + node + bytes([OTB_END]))
        (server_id, client_id), = ids.items()
        if client_id > last_item:
            cut.add(server_id)
        else:
            kept.append(node)
    new_otb = b"".join(kept) + otb[-1:]
    if len(otb_server_ids(new_otb)) != len(otb_server_ids(otb)) - len(cut):
        fail("editor-files: weryfikacja otb")

    # items.xml: z klienta (po sync-items.py), bez wpisow dla wycietych numerow
    xml_path = os.path.join(os.path.dirname(args.dat), "items.xml")
    lines, dropped = [], 0
    for line in open(xml_path, encoding="utf-8"):
        single = re.match(r'(\s*)<item\s+id="(\d+)"(.*)$', line, re.S)
        span = re.match(r'(\s*)<item\s+fromid="(\d+)"\s+toid="(\d+)"(.*)$', line, re.S)
        if single and int(single.group(2)) in cut and line.rstrip().endswith("/>"):
            dropped += 1
            continue
        if span and line.rstrip().endswith("/>"):
            first, last = int(span.group(2)), int(span.group(3))
            keep = [sid for sid in range(first, last + 1) if sid not in cut]
            if len(keep) != last - first + 1:
                dropped += last - first + 1 - len(keep)
                for sid in keep:
                    lines.append('%s<item id="%d"%s' % (span.group(1), sid, span.group(4)))
                continue
        lines.append(line)
    if dropped != len(cut & xml_item_ids(xml_path)):
        fail("editor-files: z items.xml wypadlo %d wpisow, a powinno %d (wpis z atrybutami w srodku?)"
             % (dropped, len(cut & xml_item_ids(xml_path))))

    os.makedirs(out_dir, exist_ok=True)
    with open(os.path.join(out_dir, "Tibia.dat"), "wb") as f:
        f.write(body)
    with open(os.path.join(out_dir, "items.otb"), "wb") as f:
        f.write(new_otb)
    with open(os.path.join(out_dir, "items.xml"), "w", encoding="utf-8") as f:
        f.writelines(lines)
    import xml.etree.ElementTree as ET
    ET.parse(os.path.join(out_dir, "items.xml"))
    print("editor-files: dat %s (itemy+outfity = %d, limit edytora %d); z otb/xml wycietych %d przedmiotow "
          "(numery klienta %d-%d)" % ("/".join(map(str, new_counts)), last_item + outfits, EDITOR_MAX_TYPES,
                                      len(cut), last_item + 1, counts[0]))


def main():
    parser = argparse.ArgumentParser(description="Dolacza paczke efektow/missile'ow do Tibia.dat i Tibia.spr")
    parser.add_argument("--pack", help="paczka do dolaczenia (domyslnie honey-effects-20261121.pack) "
                                       "albo, z --build-from, nowy plik paczki")
    parser.add_argument("--build-from", help="katalog z Tibia.dat/.spr obcego klienta: zbuduj paczke, nic nie dolaczaj")
    parser.add_argument("--effects", help="z --build-from: zakres id efektow zrodla, np. 610-666")
    parser.add_argument("--missiles", help="z --build-from: zakres id missile'ow zrodla")
    parser.add_argument("--append-from", help="katalog z Tibia.dat/.spr obcego klienta: dopisz jego outfity na koniec naszych")
    parser.add_argument("--outfits", help="z --append-from: zakres numerow outfitow zrodla, np. 1-9050")
    parser.add_argument("--blank-oversized", action="store_true",
                        help="podmien w naszym dat outfity ponad limit klienta (4096 sprite'ow) na puste")
    parser.add_argument("--pet-outfits", action="store_true",
                        help="dopisz atrybut animate always outfitom petow z server/data/lib/core/pets.lua")
    parser.add_argument("--sort-otb", action="store_true",
                        help="uloz wezly items.otb rosnaco po numerze serwera (wymog klienta)")
    parser.add_argument("--name-items", action="store_true",
                        help="dopisz do items.xml serwera nazwy itemow z packs/honey-items-map.json")
    parser.add_argument("--editor-files", action="store_true",
                        help="zapisz w editor-files/ dat, otb i xml przyciete do limitu edytora map")
    parser.add_argument("--items", help="z --append-from: wybor itemow zrodla ('small' = podloza, do podniesienia i 1x1)")
    parser.add_argument("--otb", default=os.path.join(sprformat.ROOT, "server", "data", "items", "items.otb"))
    parser.add_argument("--items-xml", default=os.path.join(sprformat.ROOT, "server", "data", "items", "items.xml"))
    parser.add_argument("--dat", default=os.path.join(THINGS, "Tibia.dat"))
    parser.add_argument("--spr", default=os.path.join(THINGS, "Tibia.spr"))
    parser.add_argument("--features", default=sprformat.FEATURES)
    parser.add_argument("--out-dir", help="proba: zapisz wynik tutaj, nic nie podmieniaj")
    parser.add_argument("--backup-dir",
                        default=os.path.join(sprformat.ROOT, "backups-merge-effects-" + time.strftime("%Y%m%d")))
    args = parser.parse_args()

    if args.build_from:
        build_pack(args)
        return
    if args.editor_files:
        editor_files(args)
        return
    if args.name_items:
        name_items(args)
        return
    if args.sort_otb:
        sort_otb(args)
        return
    if args.blank_oversized:
        blank_oversized(args)
        return
    if args.pet_outfits:
        pet_outfits(args)
        return
    if args.append_from:
        if bool(args.outfits) == bool(args.items):
            fail("z --append-from podaj albo --outfits od-do, albo --items small")
        append_things(args, 1 if args.outfits else 0)
        return
    if not args.pack:
        args.pack = os.path.join(sprformat.ROOT, "packs", "honey-effects-20261121.pack")

    # stan wejsciowy musi byc spojny (spr i features.lua), inaczej nie ruszamy niczego
    alpha = sprformat.spr_alpha(args.spr, args.features)
    pack_effects, pack_missiles, pack_sprites, pack_entries, pack_digest = read_pack(args.pack)
    print("paczka: efekty %d, missile %d, sprite'y %d" % (pack_effects, pack_missiles, len(pack_sprites)))

    dat = open(args.dat, "rb").read()
    signature, counts, cats = parse_dat(dat)
    pack_parsed = [parse_entry(entry, 0, False) for entry in pack_entries]
    print("dat: %s, spr: %s" % ("/".join(map(str, counts)), "RGBA" if alpha else "RGB"))

    # juz dolaczona? Decyduje rejestr; liczniki w Tibia.dat musza sie z nim zgadzac.
    ledger = load_ledger()
    merged = ledger.get(pack_digest)
    if merged:
        if counts[2] >= merged["effects"][1] and counts[3] >= merged["missiles"][1]:
            print("paczka juz dolaczona %s: efekty %d-%d, missile %d-%d - nic nie robie"
                  % (merged["date"], merged["effects"][0], merged["effects"][1], merged["missiles"][0], merged["missiles"][1]))
            return
        fail("rejestr %s mowi, ze paczka jest dolaczona, ale Tibia.dat ma mniej wpisow (przywrocony z kopii?). "
             "Usun wpis %s z rejestru i uruchom ponownie." % (LEDGER, pack_digest))

    new_counts = [counts[0], counts[1], counts[2] + pack_effects, counts[3] + pack_missiles]
    if max(new_counts) > 65535:
        fail("licznik kategorii przekroczylby 65535")

    out_dir = args.out_dir or os.path.dirname(args.dat)
    os.makedirs(out_dir, exist_ok=True)
    dat_out = os.path.join(out_dir, "Tibia.dat" + ("" if args.out_dir else ".tmp"))
    spr_out = os.path.join(out_dir, "Tibia.spr" + ("" if args.out_dir else ".tmp"))
    for path in (dat_out, spr_out):
        if os.path.exists(path):
            fail("%s juz istnieje - usun recznie" % path)

    # --- spr ---
    old = open(args.spr, "rb").read()
    spr_signature, old_count = struct.unpack_from("<II", old, 0)
    final_count = old_count + len(pack_sprites)
    table = bytearray(final_count * 4)
    position = 8 + len(table)
    shared = {}
    with open(spr_out, "wb") as out:
        out.seek(position)
        for sprite_id in range(1, old_count + 1):
            address = struct.unpack_from("<I", old, 8 + (sprite_id - 1) * 4)[0]
            if not address:
                continue
            if address in shared:
                struct.pack_into("<I", table, (sprite_id - 1) * 4, shared[address])
                continue
            rec = old[address:address + 5 + struct.unpack_from("<H", old, address + 3)[0]]
            if not alpha:
                rec = rgb_to_rgba(rec)
            shared[address] = position
            struct.pack_into("<I", table, (sprite_id - 1) * 4, position)
            out.write(rec)
            position += len(rec)
        for index, rec in enumerate(pack_sprites):
            struct.pack_into("<I", table, (old_count + index) * 4, position)
            out.write(rec)
            position += len(rec)
        if position > 0xFFFFFFFF:
            fail("Tibia.spr przekroczylby 4 GB")
        out.seek(0)
        out.write(struct.pack("<II", spr_signature, final_count))
        out.write(table)

    # --- dat ---
    def raw(entries):
        return dat[entries[0][0]:entries[-1][1]] if entries else b""

    def remapped(index):
        buf = bytearray(pack_entries[index])
        for off in pack_parsed[index][2]:
            local = struct.unpack_from("<I", buf, off)[0]
            struct.pack_into("<I", buf, off, old_count + local if local else 0)
        return bytes(buf)

    with open(dat_out, "wb") as out:
        out.write(struct.pack("<I4H", signature, *new_counts))
        out.write(raw(cats[0]))
        out.write(raw(cats[1]))
        out.write(raw(cats[2]))
        for index in range(pack_effects):
            out.write(remapped(index))
        out.write(raw(cats[3]))
        for index in range(pack_effects, pack_effects + pack_missiles):
            out.write(remapped(index))

    # --- weryfikacja ---
    new_dat = open(dat_out, "rb").read()
    _, check_counts, new_cats = parse_dat(new_dat)
    if check_counts != new_counts:
        fail("weryfikacja dat: liczniki")
    for cat in range(4):
        for old_entry, new_entry in zip(cats[cat], new_cats[cat]):
            if dat[old_entry[0]:old_entry[1]] != new_dat[new_entry[0]:new_entry[1]]:
                fail("weryfikacja dat: zmienil sie stary typ (kategoria %d)" % cat)
        for entry in new_cats[cat]:
            for off in entry[2]:
                if struct.unpack_from("<I", new_dat, entry[0] + off)[0] > final_count:
                    fail("weryfikacja dat: id sprite'a poza Tibia.spr")
    new_spr = open(spr_out, "rb").read()
    if struct.unpack_from("<II", new_spr, 0) != (spr_signature, final_count):
        fail("weryfikacja spr: naglowek")
    for index, rec in enumerate(pack_sprites):
        if spr_record(new_spr, old_count + index + 1) != rec:
            fail("weryfikacja spr: sprite z paczki %d" % (index + 1))
    probes = {1, old_count} | {random.randint(1, old_count) for _ in range(5000)}
    for sprite_id in probes:
        if decode(spr_record(old, sprite_id), alpha) != decode(spr_record(new_spr, sprite_id), True):
            fail("weryfikacja spr: stary sprite %d" % sprite_id)
    print("weryfikacja ok: dat %s, spr %d sprite'ow (%.1f MB)"
          % ("/".join(map(str, new_counts)), final_count, len(new_spr) / 1048576.0))
    print("nowe efekty: %d-%d, nowe missile: %d-%d"
          % (counts[2] + 1, new_counts[2], counts[3] + 1, new_counts[3]))
    del old, new_spr

    if args.out_dir:
        print("proba: wynik w %s, drzewo klienta bez zmian" % out_dir)
        return

    os.makedirs(args.backup_dir, exist_ok=True)
    for path in (args.dat, args.spr, args.features):
        target = os.path.join(args.backup_dir, os.path.basename(path))
        if not os.path.exists(target):
            shutil.copy2(path, target)
    os.replace(spr_out, args.spr)
    os.replace(dat_out, args.dat)
    if not alpha:
        text = open(args.features, encoding="utf-8").read()
        new_text, changed = re.subn(r"^(\s*)--\s*g_game\.enableFeature\(GameSpritesAlphaChannel\)",
                                    r"\1g_game.enableFeature(GameSpritesAlphaChannel) -- Tibia.spr w RGBA (merge-effects.py)",
                                    text, count=1, flags=re.M)
        if not changed:
            fail("nie znalazlem zakomentowanej linii GameSpritesAlphaChannel w %s - wlacz ja recznie, "
                 "inaczej klient pokaze szum" % args.features)
        with open(args.features, "w", encoding="utf-8") as f:
            f.write(new_text)
    sprformat.spr_alpha(args.spr, args.features)
    ledger[pack_digest] = {
        "pack": os.path.basename(args.pack),
        "date": time.strftime("%Y-%m-%d"),
        "effects": [counts[2] + 1, new_counts[2]],
        "missiles": [counts[3] + 1, new_counts[3]],
        "sprites": [old_count + 1, final_count],
    }
    with open(LEDGER, "w", encoding="utf-8") as f:
        json.dump(ledger, f, indent=2, sort_keys=True)
        f.write("\n")
    print("zapisano; kopie oryginalow: %s" % args.backup_dir)
    print("Nowe id (efekty > 255, missile > 255) dzialaja dopiero z serwerem, ktory wysyla je jako U16 "
          "i wlacza GameMagicEffectU16/GameDistanceEffectU16 pakietem 0x43 (notes/23-efekty-honey.md).")


if __name__ == "__main__":
    main()
