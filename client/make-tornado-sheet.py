#!/usr/bin/env python3
"""Arkusz klatek "tornado_grow" dla silnika czastek (prosba usera 24.11.2026: "969 - zrob odwrotny
efekt z tego jako tornado, ktore leci w target i zamiast sie zwezac rozszerza sie").

Bierze klatki efektu 969 z Tibia.dat/.spr (5x5 kratek, 14 klatek: wir zweza sie i gasnie) i sklada je
W ODWROTNEJ KOLEJNOSCI w jeden PNG: siatka COLS kolumn, komorka 160 px. Silnik czastek
(game_particles/engine.lua, tabela ANIM_SHEETS) pokazuje je po kolei przez zycie czastki.

    python3 client/make-tornado-sheet.py
"""
import importlib.util
import os

HERE = os.path.dirname(os.path.abspath(__file__))
SOURCE_EFFECT = 969
COLS = 7
OUT = os.path.join(HERE, "otcv8-dev-master", "data", "images", "game", "particles", "tornado_grow.png")

spec = importlib.util.spec_from_file_location("dump_effects", os.path.join(HERE, "dump-effects.py"))
dump = importlib.util.module_from_spec(spec)
spec.loader.exec_module(dump)


def main():
    thing = dump.load_dat()[SOURCE_EFFECT]
    sprites = dump.Sprites()
    frames = thing["phases"]
    cell = thing["width"] * 32
    rows = (frames + COLS - 1) // COLS
    sheet = dump.Canvas(COLS * cell, rows * cell)
    for index in range(frames):
        image = dump.effect_image(thing, sprites, frames - 1 - index)
        sheet.paste(image, (index % COLS) * cell, (index // COLS) * cell)
    sheet.save(OUT)
    print("%s: %d klatek %dx%d px, siatka %dx%d" % (OUT, frames, cell, cell, COLS, rows))


if __name__ == "__main__":
    main()
