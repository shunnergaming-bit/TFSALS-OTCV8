#!/usr/bin/env python3
"""Opisy czarow do dymkow w oknie Spells (prosba usera z 22.11.2026: "dodaj krotki opis danego
czaru w Spells w ikonce").

Zrodlo: tabele czarow w notes/28-czary-<profesja>.md (kolumny Lvl | Kol. | Czar (id) | Typ |
Opis dla gracza | 1 -> 10 | Koszt / CD / cast | Ikona). Wynik:
client/otcv8-dev-master/modules/game_spelltree/spell_descriptions.lua - tabela SPELL_DESCRIPTIONS
[id] = {kind, text, values, cost}. W tekscie X, Y, Z, W zamienione na {1}, {2}, ... - klient wstawia
wartosc dla aktualnych punktow (pary 1 pkt -> 10 pkt z kolumny "1 -> 10", liniowo jak base/perPoint).

    python3 client/make-spell-descriptions.py            # zapis
    python3 client/make-spell-descriptions.py --check    # tylko raport (brakujace opisy)
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NOTES = os.path.join(ROOT, "notes")
OUT = os.path.join(ROOT, "client", "otcv8-dev-master", "modules", "game_spelltree", "spell_descriptions.lua")
SPELLTREE = os.path.join(ROOT, "server", "data", "lib", "core", "spelltree.lua")
PROFESSIONS = ["marauder", "warrior", "duelist", "ranger", "shadow", "witch", "sorcerer", "templar", "priest"]

# Typ z rozpiski (po polsku) -> tekst dla gracza (po angielsku).
KINDS = [
    ("ostateczny", "Ultimate"), ("pasyw", "Passive"), ("aura", "Aura"), ("okrzyk", "Warcry"),
    ("totem", "Totem"), ("przywolanie", "Summon"), ("sztandar", "Banner"), ("rozkaz", "Order"),
    ("pulapka", "Trap"), ("mina", "Mine"), ("klatwa", "Curse"), ("pietno", "Brand"), ("znacznik", "Mark"),
    ("znak", "Sigil"), ("iluzja", "Illusion"), ("ukrycie", "Stealth"), ("wskrzeszenie", "Resurrection"),
    ("poswiecenie", "Sacrifice"), ("pakt", "Pact"), ("slub", "Vow"), ("strefa", "Zone"), ("kopula", "Dome"),
    ("kanal", "Channel"), ("kontrola", "Control"), ("ochrona", "Protection"), ("debuff", "Debuff"),
    ("doskok", "Leap"), ("zamiana", "Swap"), ("rzut", "Throw"), ("ruch", "Movement"),
    ("leczenie", "Heal"), ("buff", "Buff"), ("atak", "Attack"), ("obszar", "Area"), ("czar", "Spell"),
]

PAIR = re.compile(r"([+-]?\d+(?:\.\d+)?)\s*(?:%|s|x)?\s*->\s*([+-]?\d+(?:\.\d+)?)")
TOKEN = re.compile(r"(?<![A-Za-z0-9'])([XYZW])(?![A-Za-z0-9'])")


def tree_spells():
    """id -> nazwa z SPELL_TREE.trees (idBase + pozycja)."""
    text = open(SPELLTREE, encoding="utf-8").read()
    result = {}
    for m in re.finditer(r'idBase\s*=\s*(\d+),\s*spells\s*=\s*\{(.*?)\}\}', text, re.S):
        base = int(m.group(1))
        names = re.findall(r'"([^"]+)"', m.group(2))
        for i, name in enumerate(names, 1):
            result[base + i] = name
    return result


def kind_of(text):
    low = text.lower()
    for key, label in KINDS:
        if key in low:
            return label
    return ""


def cost_of(text):
    """'10 many / 2 s / 0.4 s' -> 'Mana 10, cooldown 2 s, cast 0.4 s' (inne zapisy pomijamy)."""
    parts = [p.strip() for p in text.split("/")]
    if len(parts) != 3:
        return ""
    out = []
    mana = re.fullmatch(r"(\d+)(?:\s*many)?", parts[0])
    if mana:
        out.append("Mana " + mana.group(1))
    else:
        res = re.fullmatch(r"rezerwacja\s+(\d+)%\s*many", parts[0])
        if res:
            out.append("Reserves " + res.group(1) + "% mana")
    cd = re.fullmatch(r"(\d+(?:\.\d+)?)\s*s", parts[1])
    if cd:
        out.append("cooldown " + cd.group(1) + " s")
    cast = re.fullmatch(r"(\d+(?:\.\d+)?)\s*s", parts[2])
    if cast:
        out.append("cast " + cast.group(1) + " s")
    return ", ".join(out)


def number(text):
    v = float(text)
    return int(v) if v == int(v) else v


def parse(profession, names):
    path = os.path.join(NOTES, "28-czary-%s.md" % profession)
    found = {}
    for line in open(path, encoding="utf-8"):
        if not line.startswith("|"):
            continue
        cols = [c.strip() for c in line.strip().strip("|").split("|")]
        if len(cols) < 7:
            continue
        m = re.search(r"\((\d+)\)", cols[2])
        if not m:
            continue
        spell_id = int(m.group(1))
        if spell_id not in names or spell_id in found:
            continue
        text = cols[4]
        if not re.search(r"[A-Za-z]{3}", text) or text.lower().startswith("opis"):
            continue
        values = [(number(a), number(b)) for a, b in PAIR.findall(cols[5])]
        slots = {}

        def put(match):
            letter = match.group(1)
            if letter not in slots:
                slots[letter] = len(slots) + 1
            index = slots[letter]
            return "{%d}" % index if index <= len(values) else letter

        template = TOKEN.sub(put, text)
        # Wartosci schodkowe ("3 (+1 przy 5 i 10 pkt)") nie sa para 1 -> 10 - wstawiamy je tekstem.
        steps = re.findall(r"(\d+)\s*\(\+1 przy 5 i 10 pkt\)", cols[5])
        for letter in [k for k, v in sorted(slots.items(), key=lambda kv: kv[1]) if v > len(values)]:
            if steps:
                template = re.sub(r"(?<![A-Za-z0-9'])%s(?![A-Za-z0-9'])" % letter,
                                  steps.pop(0) + " (+1 at 5 and 10 points)", template)
        found[spell_id] = {
            "kind": kind_of(cols[3]),
            "text": template,
            "values": values[: len(slots)],
            "cost": cost_of(cols[6]),
        }
    return found


def lua_string(text):
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'


def main():
    names = tree_spells()
    all_found = {}
    for profession in PROFESSIONS:
        all_found.update(parse(profession, names))
    missing = sorted(set(names) - set(all_found))
    print("opisy: %d/%d, brak: %s" % (len(all_found), len(names), ", ".join(str(i) for i in missing) or "-"))
    if "--check" in sys.argv:
        return 0
    lines = [
        "-- Opisy czarow do dymkow w oknie Spells. WYGENEROWANE przez client/make-spell-descriptions.py",
        "-- z tabel w notes/28-czary-*.md - nie edytowac recznie. {n} = wartosc dla aktualnych punktow",
        "-- (values[n] = {przy 1 pkt, przy 10 pkt}, liniowo).",
        "SPELL_DESCRIPTIONS = {",
    ]
    for spell_id in sorted(all_found):
        d = all_found[spell_id]
        values = ", ".join("{%s, %s}" % (a, b) for a, b in d["values"])
        lines.append("  [%d] = {kind = %s, cost = %s, values = {%s},\n    text = %s}," % (
            spell_id, lua_string(d["kind"]), lua_string(d["cost"]), values, lua_string(d["text"])))
    lines.append("}")
    with open(OUT, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    print("zapisano", os.path.relpath(OUT, ROOT))
    return 0


if __name__ == "__main__":
    sys.exit(main())
