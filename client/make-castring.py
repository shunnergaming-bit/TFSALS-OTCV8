#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
make-castring.py - pierscien ladowania czaru (cast time) dla klienta.

Uruchamiac NA VPS:

    python3 ~/tfs1098/client/make-castring.py

Zapisuje:
    ~/tfs1098/client/otcv8-dev-master/data/images/game/castbar/cast_ring.png

Jeden plik = siatka COLS x ROWS klatek po SIZE px. Klatka 0 to pusty pierscien,
ostatnia - pelny. Klient (modules/game_castbar) wybiera klatke przez image-clip,
dokladnie tak jak kule hp/many wybieraja poziom cieczy (make-orbs.py).

Postep leci od godziny 12 zgodnie z ruchem wskazowek. Na czubku wypelnienia
siedzi rozmyta iskra - bez niej pierscien wyglada jak statyczna obwodka.

Skrypt jest poza katalogiem publikowanym przez publish-client.py - gracz dostaje
tylko gotowy PNG.
"""

import os
import numpy as np
from PIL import Image, ImageFilter

SIZE = 128                 # bok jednej klatki
SS = 4                     # supersampling
COLS, ROWS = 6, 6          # siatka klatek (36 klatek = 10 stopni na klatke)
FRAMES = COLS * ROWS

R_OUT = 60.0               # promien zewnetrzny pierscienia (w skali SIZE)
R_IN = 52.0                # promien wewnetrzny
EDGE = 1.2                 # miekkosc krawedzi (piksele docelowe)

TRACK_COLOR = (18, 20, 30)      # nieprzebyta czesc pierscienia
TRACK_ALPHA = 190
FILL_COLOR = (226, 244, 255)    # przebyta czesc
FILL_ALPHA = 255
SPARK_COLOR = (255, 255, 255)   # iskra na czubku
GLOW_COLOR = (120, 190, 255)    # poswiata pod wypelnieniem

OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                       "otcv8-dev-master", "data", "images", "game", "castbar")


def smoothstep(edge0, edge1, x):
    t = np.clip((x - edge0) / (edge1 - edge0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def build_grids():
    """Promien i kat (0 na gorze, rosnacy zgodnie z ruchem wskazowek) w skali SIZE."""
    n = SIZE * SS
    coords = (np.arange(n) + 0.5) / SS - SIZE / 2.0
    yy, xx = np.meshgrid(coords, coords, indexing="ij")
    radius = np.sqrt(xx * xx + yy * yy)
    angle = np.arctan2(xx, -yy)            # 0 = gora, pi/2 = prawo
    angle = np.mod(angle, 2.0 * np.pi)
    return radius, angle


def ring_mask(radius):
    """Miekka maska samego pierscienia."""
    inner = smoothstep(R_IN - EDGE, R_IN + EDGE, radius)
    outer = 1.0 - smoothstep(R_OUT - EDGE, R_OUT + EDGE, radius)
    return inner * outer


def downsample(mask):
    """Ze skali SS do docelowej - srednia po blokach SS x SS."""
    n = SIZE
    return mask.reshape(n, SS, n, SS).mean(axis=(1, 3))


def compose(track, fill, spark):
    """Sklada warstwy w obrazek RGBA: tor, poswiata, wypelnienie, iskra."""
    rgb = np.zeros((SIZE, SIZE, 3), dtype=np.float64)
    alpha = np.zeros((SIZE, SIZE), dtype=np.float64)

    def blend(color, weight):
        nonlocal rgb, alpha
        w = weight[..., None]
        rgb[:] = rgb * (1.0 - w) + np.array(color, dtype=np.float64) * w
        alpha[:] = alpha * (1.0 - weight) + weight

    blend(TRACK_COLOR, track * (TRACK_ALPHA / 255.0))
    glow = np.asarray(Image.fromarray((fill * 255).astype(np.uint8))
                      .filter(ImageFilter.GaussianBlur(3.0)), dtype=np.float64) / 255.0
    blend(GLOW_COLOR, glow * 0.55)
    blend(FILL_COLOR, fill * (FILL_ALPHA / 255.0))
    blend(SPARK_COLOR, spark)

    out = np.zeros((SIZE, SIZE, 4), dtype=np.uint8)
    out[..., :3] = np.clip(rgb, 0, 255).astype(np.uint8)
    out[..., 3] = np.clip(alpha * 255.0, 0, 255).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def make_frame(index, radius, angle, ring):
    progress = index / float(FRAMES - 1)
    filled = 2.0 * np.pi * progress

    # wypelnienie: kat mniejszy od osiagnietego, z miekka krawedzia na czubku
    span = np.clip((filled - angle) * (R_OUT / 2.0), 0.0, None)
    fill = ring * np.clip(span, 0.0, 1.0)

    # iskra: jasny punkt na czubku wypelnienia (poza klatka zerowa)
    if index == 0:
        spark = np.zeros((SIZE, SIZE), dtype=np.float64)
    else:
        mid = (R_IN + R_OUT) / 2.0
        head_angle = filled - 0.02
        hx = mid * np.sin(head_angle)
        hy = -mid * np.cos(head_angle)
        n = SIZE * SS
        coords = (np.arange(n) + 0.5) / SS - SIZE / 2.0
        yy, xx = np.meshgrid(coords, coords, indexing="ij")
        dist = np.sqrt((xx - hx) ** 2 + (yy - hy) ** 2)
        spark = downsample(1.0 - smoothstep(2.0, 5.0, dist))
        spark = np.asarray(Image.fromarray((spark * 255).astype(np.uint8))
                           .filter(ImageFilter.GaussianBlur(1.6)), dtype=np.float64) / 255.0
        spark = np.clip(spark * 1.4, 0.0, 1.0)

    return compose(downsample(ring), downsample(fill), spark)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    radius, angle = build_grids()
    ring = ring_mask(radius)

    sheet = Image.new("RGBA", (COLS * SIZE, ROWS * SIZE), (0, 0, 0, 0))
    for index in range(FRAMES):
        frame = make_frame(index, radius, angle, ring)
        col, row = index % COLS, index // COLS
        sheet.paste(frame, (col * SIZE, row * SIZE))

    path = os.path.join(OUT_DIR, "cast_ring.png")
    sheet.save(path)
    print("zapisano %s (%d klatek po %d px, siatka %dx%d)"
          % (path, FRAMES, SIZE, COLS, ROWS))


if __name__ == "__main__":
    main()
