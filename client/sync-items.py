#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
sync-items.py - kopiuje items.otb i items.xml serwera do danych klienta OTCv8
(data/things/<wersja>/), z ktorych modul game_lootlabels czyta nazwy przedmiotow.

Uruchamiac NA VPS po kazdej zmianie items.xml/items.otb, przed publish-client.py:

    python3 ~/tfs1098/client/sync-items.py

Dlaczego nie zwykle cp: items.xml serwera ma wpisy o id, ktorych nie ma w items.otb
(np. stare plyny 19, 21, 35, 43). Klient przy g_things.loadXml loguje dla kazdego z nich
"ERROR: invalid thing type" i dopisuje ich nazwe do pustego typu. Tutaj odsiewamy je
na podstawie listy id z OTB; zakresy fromid/toid rozbijamy na pojedyncze wpisy, jesli
czesc id brakuje.
"""

import os
import shutil
import sys
import xml.etree.ElementTree as ET

HOME = os.path.expanduser("~")
SERVER_ITEMS = os.path.join(HOME, "tfs1098", "server", "data", "items")
CLIENT_THINGS = os.path.join(HOME, "tfs1098", "client", "otcv8-dev-master", "data", "things", "1098")
AMBIGUOUS_LUA = os.path.join(HOME, "tfs1098", "client", "otcv8-dev-master", "modules", "game_lootlabels",
                             "ambiguous_sprites.lua")

OTB_ATTR_SERVERID = 0x10


def otb_server_ids(path):
    """Zbior server id z items.otb. Format: drzewo wezlow (0xFE start, 0xFF koniec,
    0xFD znak ucieczki); wezel = [typ u8][flagi u32][atrybuty: u8 id, u16 len, dane]."""
    data = open(path, "rb").read()
    ids = set()
    stack = []
    cur = None
    depth = 0
    i = 4  # sygnatura 0x00000000
    n = len(data)
    while i < n:
        b = data[i]
        if b == 0xFD:
            if cur is not None:
                cur.append(data[i + 1])
            i += 2
        elif b == 0xFE:
            depth += 1
            cur = []
            stack.append(cur)
            i += 2  # 0xFE + typ wezla
        elif b == 0xFF:
            node = stack.pop()
            if depth == 2:  # dziecko roota = przedmiot
                j = 4  # za flagami
                while j + 3 <= len(node):
                    attr = node[j]
                    ln = node[j + 1] | (node[j + 2] << 8)
                    j += 3
                    if attr == OTB_ATTR_SERVERID and ln == 2:
                        ids.add(node[j] | (node[j + 1] << 8))
                    j += ln
            depth -= 1
            cur = stack[-1] if stack else None
            i += 1
        else:
            if cur is not None:
                cur.append(b)
            i += 1
    return ids


def filter_items_xml(src, dst, ids):
    tree = ET.parse(src)
    root = tree.getroot()
    dropped, split = 0, 0
    for item in list(root):
        if item.tag != "item":
            continue
        if item.get("id") is not None:
            present = [i for i in expand_ids(item.get("id")) if i in ids]
            if not present:
                root.remove(item)
                dropped += 1
            elif len(present) != len(expand_ids(item.get("id"))):
                item.set("id", ";".join(str(i) for i in present))
                split += 1
        else:
            first, last = int(item.get("fromid")), int(item.get("toid"))
            present = [i for i in range(first, last + 1) if i in ids]
            if not present:
                root.remove(item)
                dropped += 1
            elif len(present) != last - first + 1:
                del item.attrib["fromid"]
                del item.attrib["toid"]
                item.set("id", ";".join(str(i) for i in present))
                split += 1
    tree.write(dst, encoding="utf-8", xml_declaration=True)
    return dropped, split


def expand_ids(value):
    """'2148' / '2148;2152' / '100-105' -> lista int (skladnia z items.xml)."""
    out = []
    for part in value.split(";"):
        if "-" in part:
            a, b = part.split("-", 1)
            out.extend(range(int(a), int(b) + 1))
        else:
            out.append(int(part))
    return out


def write_ambiguous_sprites(otb, xml, dst):
    """Lista klienckich id (grafik), ktore w items.otb maja kilka przedmiotow o ROZNYCH nazwach
    (np. 3129: "some leaves" 2244 i "some special leaves" 8109). Klient dostaje od serwera samo
    id grafiki, wiec nazwe takiej rzeczy moze tylko zgadywac - game_lootlabels czeka wtedy na
    nazwe z serwera zamiast pokazywac zgadnieta (25.11.2026). Zwraca liczbe wpisow."""
    import importlib.util
    spec = importlib.util.spec_from_file_location(
        "custom_items", os.path.join(os.path.dirname(os.path.abspath(__file__)), "custom-items.py"))
    custom_items = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(custom_items)
    with open(otb, "rb") as f:
        server_to_client = custom_items.otb_items(f.read())

    names = {}
    for item in ET.parse(xml).getroot().iter("item"):
        name = (item.get("name") or "").strip().lower()
        if item.get("id"):
            ids = expand_ids(item.get("id"))
        elif item.get("fromid") and item.get("toid"):
            ids = range(int(item.get("fromid")), int(item.get("toid")) + 1)
        else:
            continue
        for server_id in ids:
            names[server_id] = name

    by_client = {}
    for server_id, client_id in server_to_client.items():
        by_client.setdefault(client_id, set()).add(names.get(server_id, ""))
    ambiguous = sorted(client_id for client_id, found in by_client.items() if len(found) > 1)

    lines = ["-- PLIK GENEROWANY przez client/sync-items.py - nie edytowac recznie.",
             "-- Klienckie id (grafiki), ktore naleza do kilku przedmiotow o roznych nazwach.",
             "-- Etykieta lootu takiej rzeczy czeka na nazwe z serwera (lootlabels.lua).",
             "LootAmbiguousSprites = {"]
    for start in range(0, len(ambiguous), 12):
        lines.append("  " + " ".join("[%d]=true," % client_id for client_id in ambiguous[start:start + 12]))
    lines.append("}")
    with open(dst, "w", encoding="utf-8") as out:
        out.write("\n".join(lines) + "\n")
    return len(ambiguous)


def main():
    otb = os.path.join(SERVER_ITEMS, "items.otb")
    xml = os.path.join(SERVER_ITEMS, "items.xml")
    if not os.path.isfile(otb) or not os.path.isfile(xml):
        print("brak items.otb / items.xml w", SERVER_ITEMS)
        return 1
    os.makedirs(CLIENT_THINGS, exist_ok=True)

    ids = otb_server_ids(otb)
    shutil.copy2(otb, os.path.join(CLIENT_THINGS, "items.otb"))
    dropped, split = filter_items_xml(xml, os.path.join(CLIENT_THINGS, "items.xml"), ids)
    print("items.otb: %d przedmiotow" % len(ids))
    print("items.xml: odrzucono %d wpisow spoza OTB, rozbito %d zakresow" % (dropped, split))
    print("cel:", CLIENT_THINGS)
    count = write_ambiguous_sprites(otb, xml, AMBIGUOUS_LUA)
    print("grafiki wspolne dla przedmiotow o roznych nazwach: %d -> %s" % (count, AMBIGUOUS_LUA))
    return 0


if __name__ == "__main__":
    sys.exit(main())
