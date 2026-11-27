#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
make-editor-creatures.py - pelna lista potworow i NPC serwera dla edytora map (creatures.xml RME).

    python3 ~/tfs1098/client/make-editor-creatures.py      # -> ~/tfs1098/editor-files/creatures.xml

Zrodla: server/data/monster/monsters.xml (+ pliki potworow), potwory w Lua z
server/data/scripts/monsters/*.lua oraz NPC z server/data/npc/*.xml. Wynik lezy obok plikow klienta
dla edytora (editor-files/, patrz spr-to-rgb.py) - nie w drzewie klienta, nic nie jest publikowane.
Format wpisu jak w creatures.xml edytora:
    <creature name="Wolf" type="monster" looktype="27" lookhead=".." lookbody=".." .../>
Uruchamiac ponownie po dodaniu potworow albo NPC.

Drugi wynik: editor-files/monsters/ - PLASKI folder z plikami wszystkich potworow (po jednym pliku,
nazwa w pliku = nazwa z monsters.xml). Edytor usera czyta potwory z folderu wskazanego w
Preferences -> Client Version -> Monsters i nie zaglada do podfolderow, a na serwerze pliki leza
w monster/monsters/ i monster/monsters/tibiopedia/.
"""

import glob
import os
import re
import shutil
import xml.etree.ElementTree as ET
from xml.sax.saxutils import quoteattr

ROOT = os.path.join(os.path.expanduser("~"), "tfs1098")
MONSTER_DIR = os.path.join(ROOT, "server", "data", "monster")
LUA_MONSTERS = os.path.join(ROOT, "server", "data", "scripts", "monsters", "*.lua")
NPC_DIR = os.path.join(ROOT, "server", "data", "npc")
OUT = os.path.join(ROOT, "editor-files", "creatures.xml")
FLAT = os.path.join(ROOT, "editor-files", "monsters")

# atrybut <look> w plikach TFS -> atrybut w creatures.xml edytora
LOOK = (("type", "looktype"), ("typeex", "lookitem"), ("head", "lookhead"), ("body", "lookbody"),
        ("legs", "looklegs"), ("feet", "lookfeet"), ("addons", "lookaddon"), ("mount", "lookmount"))


def look_of(path):
    """Atrybuty wygladu z pliku potwora albo NPC; None, gdy pliku nie da sie przeczytac."""
    try:
        look = ET.parse(path).getroot().find("look")
    except (ET.ParseError, OSError):
        return None
    if look is None:
        return {}
    result = {}
    for source, target in LOOK:
        value = look.get(source)
        if value and value.strip().isdigit() and int(value) > 0:
            result[target] = int(value)
    return result


def export_flat():
    """Wszystkie pliki potworow w jednym folderze; zwraca liczbe zapisanych."""
    if os.path.isdir(FLAT):
        shutil.rmtree(FLAT)
    os.makedirs(FLAT)
    used, written = set(), 0
    for monster in ET.parse(os.path.join(MONSTER_DIR, "monsters.xml")).getroot().iter("monster"):
        name, path = monster.get("name"), monster.get("file")
        if not name or not path:
            continue
        try:
            tree = ET.parse(os.path.join(MONSTER_DIR, path))
        except (ET.ParseError, OSError):
            continue
        # spawn na mapie uzywa nazwy z monsters.xml - plik dla edytora musi miec te sama
        tree.getroot().set("name", name)
        base = re.sub(r"[^a-z0-9]+", "_", name.lower()).strip("_") or "monster"
        filename, number = base, 2
        while filename in used:
            filename, number = "%s_%d" % (base, number), number + 1
        used.add(filename)
        tree.write(os.path.join(FLAT, filename + ".xml"), encoding="UTF-8", xml_declaration=True)
        written += 1
    return written


def main():
    creatures, skipped = {}, []

    def add(name, kind, look):
        key = name.strip().lower()
        if key and key not in creatures:
            creatures[key] = (name.strip(), kind, look)

    for monster in ET.parse(os.path.join(MONSTER_DIR, "monsters.xml")).getroot().iter("monster"):
        name, path = monster.get("name"), monster.get("file")
        if not name or not path:
            continue
        look = look_of(os.path.join(MONSTER_DIR, path))
        if look is None:
            skipped.append(name)
            continue
        add(name, "monster", look)

    # potwory rejestrowane w Lua: Game.createMonsterType("Nazwa") + outfit = {lookType = N, ...}
    for path in sorted(glob.glob(LUA_MONSTERS)):
        if os.path.basename(path).startswith("#"):
            continue
        text = open(path, encoding="utf-8", errors="replace").read()
        for match in re.finditer(r'createMonsterType\(\s*"([^"]+)"\s*\)', text):
            tail = text[match.end():match.end() + 3000]
            look = {}
            for source, target in (("lookType", "looktype"), ("lookTypeEx", "lookitem"), ("lookHead", "lookhead"),
                                   ("lookBody", "lookbody"), ("lookLegs", "looklegs"), ("lookFeet", "lookfeet"),
                                   ("lookAddons", "lookaddon")):
                found = re.search(r"\b%s\s*=\s*(\d+)" % source, tail)
                if found and int(found.group(1)) > 0:
                    look[target] = int(found.group(1))
            add(match.group(1), "monster", look)

    for path in sorted(glob.glob(os.path.join(NPC_DIR, "*.xml"))):
        try:
            name = ET.parse(path).getroot().get("name")
        except ET.ParseError:
            skipped.append(os.path.basename(path))
            continue
        look = look_of(path)
        if name and look is not None:
            add(name, "npc", look)

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    lines = ['<?xml version="1.0" encoding="UTF-8"?>',
             "<!-- Wszystkie potwory i NPC serwera UROBOROUS dla edytora map. Generuje client/make-editor-creatures.py. -->",
             "<creatures>"]
    counts = {"monster": 0, "npc": 0}
    for key in sorted(creatures):
        name, kind, look = creatures[key]
        counts[kind] += 1
        attributes = "".join(' %s="%d"' % (target, look[target]) for _, target in LOOK if target in look)
        lines.append("\t<creature name=%s type=\"%s\"%s/>" % (quoteattr(name), kind, attributes))
    lines.append("</creatures>")
    with open(OUT, "w", encoding="utf-8") as out:
        out.write("\n".join(lines) + "\n")
    ET.parse(OUT)  # wynik musi sie parsowac

    print("potworow: %d, NPC: %d -> %s" % (counts["monster"], counts["npc"], OUT))
    print("plaski folder potworow: %d plikow -> %s" % (export_flat(), FLAT))
    if skipped:
        print("pominiete (brak albo zepsuty plik): %d, np. %s" % (len(skipped), ", ".join(skipped[:5])))


if __name__ == "__main__":
    main()
