#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Ikona pustego slotu na potiony (pola 12 i 14 pod butami).

Pas w slocie 15 ma grafike z imagegena; tutaj rysujemy flaszke proceduralnie,
zeby trzymac te sama, wyprana z koloru palete pustego slotu: ciemna obwodka,
szare szklo, najjasniejszy punkt w okolicach #7a7a7a. Klient skaluje plik do
28x28 (icon-size w stylach ExtraSlot1/ExtraSlot3), wiec rysujemy w siatce 28
pomnozonej przez SS i dopiero na koncu schodzimy do 8x tej siatki - zostaje
zapas na wieksze skalowanie UI, a krawedz nie jest postrzepiona.
"""
from PIL import Image, ImageDraw, ImageFilter

GRID = 28           # logiczna siatka ikony
SS = 16             # nadprobkowanie przy rysowaniu
OUT_SCALE = 8       # plik wychodzi jako 28*8 = 224 px
EDGE = (0x20, 0x20, 0x20, 255)
GLASS = (0x3d, 0x3d, 0x3d, 255)
LIQUID = (0x5e, 0x5e, 0x5e, 255)
HILIGHT = (0x7a, 0x7a, 0x7a, 255)
CORK = (0x4c, 0x4c, 0x4c, 255)
OUT = "otcv8-dev-master/data/images/game/slots/potion-placeholder.png"

W = GRID * SS


def px(v):
    return int(round(v * SS))


def box(x0, y0, x1, y1):
    return [px(x0), px(y0), px(x1), px(y1)]


# --- sylwetka flaszki: okragly brzuch, szyjka, korek ---
shape = Image.new("L", (W, W), 0)
sd = ImageDraw.Draw(shape)
sd.ellipse(box(5.0, 11.5, 23.0, 25.5), fill=255)      # brzuch
sd.polygon([(px(10.6), px(12.0)), (px(17.4), px(12.0)),
            (px(16.1), px(8.0)), (px(11.9), px(8.0))], fill=255)  # ramiona szyjki
sd.rectangle(box(11.9, 6.0, 16.1, 12.0), fill=255)    # szyjka

cork = Image.new("L", (W, W), 0)
ImageDraw.Draw(cork).rectangle(box(11.0, 3.4, 17.0, 6.4), fill=255)

body = Image.new("L", (W, W), 0)
body.paste(shape, (0, 0), shape)
body.paste(cork, (0, 0), cork)

# --- obwodka: rozlana sylwetka minus sylwetka ---
grown = body.filter(ImageFilter.MaxFilter(2 * px(0.55) + 1))
outline = Image.eval(body, lambda v: 255 - v)
outline = Image.composite(grown, Image.new("L", (W, W), 0), outline)

icon = Image.new("RGBA", (W, W), (0, 0, 0, 0))
icon.paste(GLASS, (0, 0), shape)
icon.paste(CORK, (0, 0), cork)

# --- ciecz: dolne dwie trzecie brzucha ---
level = Image.new("L", (W, W), 0)
ImageDraw.Draw(level).rectangle(box(0, 16.2, GRID, GRID), fill=255)
liquid = Image.new("L", (W, W), 0)
liquid.paste(shape, (0, 0), shape)
liquid = Image.composite(liquid, Image.new("L", (W, W), 0), level)
icon.paste(LIQUID, (0, 0), liquid)

# --- refleks na szkle ---
gloss = Image.new("L", (W, W), 0)
ImageDraw.Draw(gloss).ellipse(box(8.4, 14.0, 11.4, 19.6), fill=255)
gloss = Image.composite(gloss, Image.new("L", (W, W), 0), shape)
icon.paste(HILIGHT, (0, 0), gloss)
neck_gloss = Image.new("L", (W, W), 0)
ImageDraw.Draw(neck_gloss).rectangle(box(12.6, 6.6, 13.5, 11.2), fill=255)
icon.paste(HILIGHT, (0, 0), neck_gloss)

icon.paste(EDGE, (0, 0), outline)

out = icon.resize((GRID * OUT_SCALE, GRID * OUT_SCALE), Image.LANCZOS)
out.save(OUT)
print("zapisano %s (%dx%d)" % (OUT, out.width, out.height))
