#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
make-particles.py - tekstury czastek dla modulu game_particles.

Uruchamiac NA VPS:

    python3 ~/tfs1098/client/make-particles.py

Zapisuje pojedyncze PNG do:
    ~/tfs1098/client/otcv8-dev-master/data/images/game/particles/

Kazda tekstura jest BIALA z kanalem alpha - kolor nadaje klient przez
image-color, wiec jeden plik obsluguje wszystkie warianty kolorystyczne.
Rozmiar 64 px: czastki rysuje sie zwykle w 4-32 px, wiec skalowanie idzie
w dol (image-smooth), a to nie robi schodkow.

Skrypt jest poza katalogiem publikowanym przez publish-client.py - gracz
dostaje tylko gotowe PNG.
"""

import os
import numpy as np
from PIL import Image

SIZE = 64
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                   'otcv8-dev-master', 'data', 'images', 'game', 'particles')


def grid():
    """Siatka wspolrzednych -1..1 ze srodkiem w (0, 0)."""
    axis = (np.arange(SIZE) + 0.5) / SIZE * 2.0 - 1.0
    x, y = np.meshgrid(axis, axis)
    return x, y


def save(name, alpha):
    alpha = np.clip(alpha, 0.0, 1.0)
    rgba = np.zeros((SIZE, SIZE, 4), dtype=np.uint8)
    rgba[..., 0:3] = 255
    rgba[..., 3] = (alpha * 255).astype(np.uint8)
    path = os.path.join(OUT, name + '.png')
    Image.fromarray(rgba, 'RGBA').save(path)
    print('  %-10s %s' % (name, path))


def make_dot():
    # Miekka kula - podstawowa czastka, dobra pod dym, iskry i poswiate.
    x, y = grid()
    r = np.sqrt(x * x + y * y)
    return np.clip(1.0 - r, 0.0, 1.0) ** 2.2


def make_glow():
    # Jasne jadro + szeroka poswiata. Udaje blending additive, ktorego
    # widget nie ma - srodek jest tak jasny, ze na ciemnym tle "swieci".
    x, y = grid()
    r = np.sqrt(x * x + y * y)
    core = np.clip(1.0 - r * 3.2, 0.0, 1.0) ** 0.6
    halo = np.clip(1.0 - r, 0.0, 1.0) ** 3.0
    return np.clip(core + halo * 0.55, 0.0, 1.0)


def make_spark():
    # Iskra: jadro z dwoma promieniami (pionowym i poziomym).
    x, y = grid()
    r = np.sqrt(x * x + y * y)
    core = np.clip(1.0 - r * 4.0, 0.0, 1.0) ** 0.7
    beam_h = np.clip(1.0 - abs(y) * 14.0, 0.0, 1.0) * np.clip(1.0 - abs(x), 0.0, 1.0) ** 1.8
    beam_v = np.clip(1.0 - abs(x) * 14.0, 0.0, 1.0) * np.clip(1.0 - abs(y), 0.0, 1.0) ** 1.8
    return np.clip(core + (beam_h + beam_v) * 0.8, 0.0, 1.0)


def make_star():
    # Czteroramienna gwiazdka - ramiona cienka koncowka, srodek jasny.
    x, y = grid()
    r = np.sqrt(x * x + y * y) + 1e-6
    arms = np.clip(1.0 - abs(x) * 9.0, 0.0, 1.0) + np.clip(1.0 - abs(y) * 9.0, 0.0, 1.0)
    diag = (np.clip(1.0 - abs(x - y) * 16.0, 0.0, 1.0) +
            np.clip(1.0 - abs(x + y) * 16.0, 0.0, 1.0)) * 0.45
    falloff = np.clip(1.0 - r, 0.0, 1.0) ** 1.4
    core = np.clip(1.0 - r * 6.0, 0.0, 1.0)
    return np.clip((arms + diag) * falloff + core, 0.0, 1.0)


def make_ring():
    # Pierscien - pod fale uderzeniowe i kregi rzucania czaru.
    x, y = grid()
    r = np.sqrt(x * x + y * y)
    return np.clip(1.0 - abs(r - 0.78) * 9.0, 0.0, 1.0) ** 1.6


def make_square():
    # Kwadrat z miekka krawedzia - pikselowe okruchy, szkielka, "PoE loot".
    x, y = grid()
    d = np.maximum(abs(x), abs(y))
    return np.clip((0.86 - d) * 8.0, 0.0, 1.0)


def make_smoke():
    # Klab dymu: kula rozmyta szumem. Sam szum o wysokiej czestotliwosci
    # robil z niej plamki, wiec ciezar lezy na niskich.
    rng = np.random.RandomState(1098)
    x, y = grid()
    r = np.sqrt(x * x + y * y)
    base = np.clip(1.0 - r, 0.0, 1.0) ** 1.5
    noise = np.zeros((SIZE, SIZE))
    for freq, weight in ((3, 0.55), (6, 0.30), (12, 0.15)):
        small = rng.rand(freq, freq)
        img = Image.fromarray((small * 255).astype(np.uint8)).resize((SIZE, SIZE), Image.BICUBIC)
        noise += np.asarray(img, dtype=np.float32) / 255.0 * weight
    return np.clip(base * (0.50 + 0.95 * noise), 0.0, 1.0)


def make_flame():
    # Kropla/jezyk ognia: kula u dolu, szpic do gory (y rosnie w dol obrazka).
    x, y = grid()
    yy = y - 0.28
    width = np.clip(0.30 + (yy + 0.55) * 0.95, 0.10, 1.0)
    d = np.sqrt((x / width) ** 2 + (yy * 0.95) ** 2)
    body = np.clip((1.0 - d) * 1.8, 0.0, 1.0) ** 1.1
    return np.clip(body, 0.0, 1.0)


def make_shard():
    # Romb - odlamki lodu, krysztaly, szklo.
    x, y = grid()
    d = abs(x) * 1.55 + abs(y)
    return np.clip((0.95 - d) * 5.0, 0.0, 1.0) ** 0.9


def make_snow():
    # Szesc ramion + jadro: snieg, mroz, iskry many.
    x, y = grid()
    r = np.sqrt(x * x + y * y)
    arms = np.zeros((SIZE, SIZE))
    for k in range(3):
        a = np.pi * k / 3.0
        proj = abs(-x * np.sin(a) + y * np.cos(a))
        arms = np.maximum(arms, np.clip(1.0 - proj * 13.0, 0.0, 1.0))
    falloff = np.clip(1.0 - r, 0.0, 1.0) ** 1.2
    core = np.clip(1.0 - r * 7.0, 0.0, 1.0)
    return np.clip(arms * falloff + core, 0.0, 1.0)


def make_bubble():
    # Banka: obwodka i blik - krew, trucizna, magiczne kule.
    x, y = grid()
    r = np.sqrt(x * x + y * y)
    edge = np.clip(1.0 - abs(r - 0.82) * 7.0, 0.0, 1.0) ** 1.5
    inner = np.clip(1.0 - r * 1.15, 0.0, 1.0) ** 2.6 * 0.30
    hx, hy = x + 0.34, y + 0.36
    highlight = np.clip(1.0 - np.sqrt(hx * hx + hy * hy) * 5.5, 0.0, 1.0) ** 1.2 * 0.8
    return np.clip(edge + inner + highlight, 0.0, 1.0)


# Tekstury, dla ktorych obrot cokolwiek zmienia. Kazda dostaje dodatkowy arkusz
# <nazwa>_spin.png z SPIN_FRAMES obrotami w siatce SPIN_COLS x N.
#
# Po co arkusz zamiast setRotation: widget obraca sie wokol srodka WLASNEGO
# prostokata, a czastki maja prostokat rowny calej warstwie (inaczej setRect co
# klatke zasypywal kolejke zdarzen klienta). Obrot braloby wiec wokol srodka
# ekranu. Gotowe klatki zalatwiaja to jednym setImageClip.
SPIN_TEXTURES = ('star', 'shard', 'snow', 'spark', 'square', 'flame', 'bubble')
SPIN_FRAMES = 24
SPIN_COLS = 6


def save_spin_sheet(name, alpha):
    """Arkusz obrotow: SPIN_FRAMES klatek co 360/SPIN_FRAMES stopni."""
    alpha = np.clip(alpha, 0.0, 1.0)
    frame = np.zeros((SIZE, SIZE, 4), dtype=np.uint8)
    frame[..., 0:3] = 255
    frame[..., 3] = (alpha * 255).astype(np.uint8)
    base = Image.fromarray(frame, 'RGBA')

    rows = (SPIN_FRAMES + SPIN_COLS - 1) // SPIN_COLS
    sheet = Image.new('RGBA', (SIZE * SPIN_COLS, SIZE * rows), (255, 255, 255, 0))
    for index in range(SPIN_FRAMES):
        angle = 360.0 * index / SPIN_FRAMES
        # resample=BICUBIC, zeby cienkie ramiona gwiazdki nie znikaly przy obrocie
        turned = base.rotate(angle, resample=Image.BICUBIC, expand=False)
        sheet.paste(turned, ((index % SPIN_COLS) * SIZE, (index // SPIN_COLS) * SIZE))
    path = os.path.join(OUT, name + '_spin.png')
    sheet.save(path)
    print('  %-10s %s (%d klatek)' % (name + '_spin', path, SPIN_FRAMES))


TEXTURES = (
    ('dot', make_dot),
    ('glow', make_glow),
    ('spark', make_spark),
    ('star', make_star),
    ('ring', make_ring),
    ('square', make_square),
    ('smoke', make_smoke),
    ('flame', make_flame),
    ('shard', make_shard),
    ('snow', make_snow),
    ('bubble', make_bubble),
)


def main():
    if not os.path.isdir(OUT):
        os.makedirs(OUT)
    print('tekstury czastek ->', OUT)
    for name, fn in TEXTURES:
        alpha = fn()
        save(name, alpha)
        if name in SPIN_TEXTURES:
            save_spin_sheet(name, alpha)
    print('gotowe: %d plikow' % (len(TEXTURES) + len(SPIN_TEXTURES)))


if __name__ == '__main__':
    main()
