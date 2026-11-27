#!/usr/bin/env python3
"""Podmienia blok jednej profesji w data/spells/spells.xml (notes/28-czary-profesji.md).

Kilka sesji dopisuje czary naraz, wiec nikt nie edytuje spells.xml recznie: kazda profesja
trzyma swoje wpisy w data/spells/blocks/<profesja>.xml (zrodlo prawdy dla bloku), a ten skrypt
pod blokada pliku wstawia je miedzy znaczniki

    <!-- === <PROFESJA> BEGIN ... === -->
    <!-- === <PROFESJA> END === -->

sprawdza, ze wynik jest poprawnym XML-em i nie ma dubli spellid/slow/nazw, i zapisuje atomowo.

    python3 server/spells-xml-block.py warrior            # z data/spells/blocks/warrior.xml
    python3 server/spells-xml-block.py warrior --check    # tylko sprawdzenie, bez zapisu
"""
import fcntl
import os
import re
import sys
import xml.dom.minidom

HERE = os.path.dirname(os.path.abspath(__file__))
SPELLS = os.path.join(HERE, "data", "spells", "spells.xml")
BLOCKS = os.path.join(HERE, "data", "spells", "blocks")


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return 2
    key = sys.argv[1].upper()
    check_only = "--check" in sys.argv[2:]
    block_path = os.path.join(BLOCKS, sys.argv[1].lower() + ".xml")
    with open(block_path, encoding="utf-8") as f:
        block = f.read().strip("\n")
    if "=== " in block:
        print("Blok nie moze zawierac znacznikow === (sa w spells.xml).")
        return 1

    with open(SPELLS + ".lock", "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        with open(SPELLS, encoding="utf-8") as f:
            text = f.read()
        begin = re.search(r"[ \t]*<!-- === %s BEGIN[^\n]*-->\n" % re.escape(key), text)
        end = re.search(r"[ \t]*<!-- === %s END === -->" % re.escape(key), text)
        if not begin or not end or end.start() < begin.end():
            print("Brak znacznikow %s BEGIN/END w spells.xml." % key)
            return 1
        body = "\n".join(("\t" + line if line and not line.startswith("\t") else line)
                         for line in block.split("\n"))
        new = text[:begin.end()] + (body + "\n" if body.strip() else "") + text[end.start():]

        xml.dom.minidom.parseString(new.encode("utf-8"))
        seen = {}
        problems = []
        # Tylko czary natychmiastowe: runy dziela spellid ze soba od zawsze (stare dane Tibii).
        for m in re.finditer(r"<(instant)\b[^>]*>", new):
            tag = m.group(0)
            if 'enabled="0"' in tag:
                continue
            for attr in ("spellid", "words", "name"):
                v = re.search(r'\b%s="([^"]*)"' % attr, tag)
                if not v:
                    continue
                k = (attr, v.group(1).lower() if attr != "spellid" else v.group(1))
                if k in seen and seen[k] != tag:
                    problems.append("dubel %s=%s" % k)
                seen[k] = tag
        if problems:
            print("Odrzucone:\n  " + "\n  ".join(sorted(set(problems))))
            return 1
        if check_only:
            print("OK (bez zapisu): %d znakow w bloku %s" % (len(body), key))
            return 0
        tmp = SPELLS + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            f.write(new)
        os.replace(tmp, SPELLS)
    print("Zapisano blok %s w spells.xml (%d linii)." % (key, body.count("\n") + 1 if body.strip() else 0))
    return 0


if __name__ == "__main__":
    sys.exit(main())
