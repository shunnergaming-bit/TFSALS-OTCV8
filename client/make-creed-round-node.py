#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Okragly wezel drzewka Creed (pula "talent").

Kwadratowe wezly (pula "passive") uzywaja /images/ui/panel_flat, ktory jest ciety
na dziewiec kawalkow (image-border), wiec ramka zostaje ostra przy kazdym rozmiarze.
Kolo tak sie nie da - jest rozciagane w calosci, wiec rysujemy je duze i wlaczamy
w stylu image-smooth. Paleta jak w panel_flat: wypelnienie #494949, obwodka #272727;
styl i tak przemnaza to przez image-color, wiec kolor wezla ustawia sie tam.
"""
from PIL import Image, ImageDraw

SIZE = 64
SS = 4              # nadprobkowanie, zeby krawedz byla gladka
RING = 2            # grubosc obwodki w pikselach docelowych
FILL = (0x49, 0x49, 0x49, 255)
EDGE = (0x27, 0x27, 0x27, 255)
OUT = "otcv8-dev-master/data/images/ui/creed_node_round.png"

big = Image.new("RGBA", (SIZE * SS, SIZE * SS), (0, 0, 0, 0))
draw = ImageDraw.Draw(big)
draw.ellipse([0, 0, SIZE * SS - 1, SIZE * SS - 1], fill=EDGE)
inset = RING * SS
draw.ellipse([inset, inset, SIZE * SS - 1 - inset, SIZE * SS - 1 - inset], fill=FILL)

big.resize((SIZE, SIZE), Image.LANCZOS).save(OUT)
print("zapisano %s (%dx%d)" % (OUT, SIZE, SIZE))
