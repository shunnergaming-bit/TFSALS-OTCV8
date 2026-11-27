#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
make-orbs.py - generuje grafike kul HP/many dla klienta (styl Diablo).

Uruchamiac NA VPS:

    python3 ~/tfs1098/client/make-orbs.py

Zapisuje pliki do:
    ~/tfs1098/client/otcv8-dev-master/data/images/game/orbs/

  orb_health_empty.png / orb_mana_empty.png - przygaszone wnetrze (tlo)
  orb_health.png   - czerwony plyn; PAS 32 klatek animacji jedna pod druga
  orb_mana.png     - niebieski plyn (tak samo, pas klatek)
  orb_shield.png   - bialo-blekitna warstwa energy shielda (tak samo, pas klatek)
  orb_glass.png    - polysk szkla rysowany nad plynem
  orb_frame.png    - obwodka
  orb_surface.png  - jasna kreska na powierzchni plynu (rozciagana w poziomie)

Skrypt jest poza katalogiem publikowanym przez publish-client.py - gracz dostaje
tylko gotowe PNG.
"""

import os
import numpy as np
from PIL import Image, ImageFilter

SS = 4                      # supersampling
SIZE = 128                  # docelowy rozmiar kafla
# Plyn jest animowany: kazdy PNG cieczy to PIONOWY PAS klatek 128x128. Klient wybiera
# klatke przesuwajac zrodlowy image-clip o FRAMES * 128 (healthinfo.lua, ORB_FRAMES).
# Wzor petli sie: faza idzie 0..2pi na przestrzeni wszystkich klatek.
FRAMES = 32
N = SIZE * SS
CX = CY = (N - 1) / 2.0

R_OUT = N / 2.0 - 1 * SS    # zewnetrzna krawedz obwodki
R_ORB = R_OUT - 4 * SS      # promien plynu / wnetrza

# Plyn i tlo rysujemy odrobine SZERZEJ niz R_ORB i chowamy nadmiar pod obwodka.
# Inaczej na styku obie krawedzie sa polprzezroczyste naraz (plyn gasnie, obwodka
# dopiero narasta) i miedzy wypelnieniem a pierscieniem widac ciemna szpare.
# 1.05 * R_ORB = 62 px przy R_OUT = 63 px, wiec nadmiar nadal miesci sie w ramce.
DISC_EDGE = 1.05

OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                       "otcv8-dev-master", "data", "images", "game", "orbs")


def grid(radius):
    """Znormalizowane wspolrzedne kuli + wektor normalnej."""
    y, x = np.mgrid[0:N, 0:N].astype(np.float64)
    u = (x - CX) / radius
    v = (y - CY) / radius
    r2 = u * u + v * v
    nz = np.sqrt(np.clip(1.0 - r2, 0.0, 1.0))
    return u, v, nz, np.sqrt(r2)


def normalize(vec):
    vec = np.array(vec, dtype=np.float64)
    return vec / np.linalg.norm(vec)


def shade(u, v, nz, r, base_rgb, deep_mul, spec_power, spec_str, rim_str,
          ambient=0.30):
    """Oswietlenie kuli: swiatlo z gory-lewej, polysk i podswietlona krawedz."""
    L = normalize((-0.42, -0.58, 0.70))
    H = normalize(L + np.array([0.0, 0.0, 1.0]))

    ndotl = np.clip(u * L[0] + v * L[1] + nz * L[2], 0.0, 1.0)
    ndoth = np.clip(u * H[0] + v * H[1] + nz * H[2], 0.0, 1.0)

    base = np.array(base_rgb, dtype=np.float64)
    deep = base * deep_mul

    col = deep[None, None, :] + (base - deep)[None, None, :] * \
        (ambient + (1.0 - ambient) * ndotl)[:, :, None]

    # polysk
    col += 255.0 * spec_str * (ndoth ** spec_power)[:, :, None]

    # podswietlona krawedz (fresnel) - daje wrazenie szkla
    rim = np.clip((r - 0.72) / 0.28, 0.0, 1.0) ** 2
    col += (base * 1.6 + 40.0)[None, None, :] * (rim * rim_str)[:, :, None]

    return col


def alpha_disc(r, edge=1.0):
    """Maska kola z lagodna krawedzia (i tak schodzimy z supersamplingu)."""
    a = np.clip((edge - r) * (N / 8.0), 0.0, 1.0)
    return a


# Iskierka wedruje w gore o tyle na jeden pelny cykl animacji.
MOTE_RISE = R_ORB


def motes(seed, count, rmin, rmax, strength, r, phase):
    """Iskierki w cieczy: wznosza sie i migocza, zamiast stac jak kropki na szkle.

    Petla wychodzi bez szwu, bo kazda iskierka jest rysowana w kilku kopiach
    odleglych o MOTE_RISE. Zbior pozycji {y0 - t*rise + m*rise} jest okresowy
    wzgledem t z okresem 1, wiec ostatnia klatka schodzi sie z pierwsza; kopie,
    ktore wyjda poza kule, gasi mnoznik krawedziowy na koncu.
    """
    rng = np.random.default_rng(seed)
    layer = np.zeros((N, N), dtype=np.float64)
    y, x = np.mgrid[0:N, 0:N].astype(np.float64)
    t = phase / (2.0 * np.pi)

    for _ in range(count):
        ang = rng.uniform(0, 2 * np.pi)
        dist = np.sqrt(rng.uniform(0, 1)) * 0.82
        bx = CX + np.cos(ang) * dist * R_ORB
        by0 = CY + np.sin(ang) * dist * R_ORB
        br = rng.uniform(rmin, rmax) * SS
        # migotanie tez ma okres rowny cyklowi, kazda iskierka z wlasnym offsetem
        twinkle = 0.55 + 0.45 * np.sin(2.0 * np.pi * (t + rng.uniform(0.0, 1.0)))

        for m in range(-1, 3):
            by = by0 - (t - m) * MOTE_RISE
            d2 = (x - bx) ** 2 + (y - by) ** 2
            layer += np.exp(-d2 / (2 * br * br)) * twinkle

    layer = np.clip(layer, 0.0, 1.0) * strength
    layer *= np.clip((0.95 - r) * 4.0, 0.0, 1.0)
    return layer


def caustics(u, v, nz, r, phase):
    """Siec swiatla jak na dnie basenu. Zwraca 0..1 - samo rozjasnienie.

    Trzy rzeczy robia z tego ciecz, a nie migajaca plame:
      * rzut przez 1/nz - wzor oblewa kule i zageszcza sie przy krawedzi,
      * domain warping - jedno pole sinusow zniekształca drugie, wiec ksztalty sa
        organiczne, a nie kratkowane,
      * grzbiety (1-|x|)^n zamiast gladkich plam - daja cienkie, jasne zylki.

    WSZYSTKIE mnozniki przy phase musza byc CALKOWITE, inaczej ostatnia klatka nie
    zeszlaby sie z pierwsza i petla mialaby przeskok.
    """
    k = 1.0 / np.clip(nz, 0.35, 1.0)
    su, sv = u * k, v * k

    wx = np.sin(sv * 3.1 + phase) * 0.45
    wy = np.cos(su * 2.7 - phase) * 0.45

    a = np.sin((su + wx) * 5.5 + 2.0 * phase)
    b = np.sin((sv + wy) * 4.9 - phase)
    c = np.sin((su + sv) * 3.3 + phase)

    ridge = np.clip(1.0 - np.abs(a * 0.6 + b * 0.4), 0.0, 1.0) ** 3.0
    ridge = ridge * (0.65 + 0.35 * (0.5 + 0.5 * c))

    # Wolna, duza fala pod spodem - przez nia jasne zylki nie migaja w miejscu,
    # tylko wedruja po cieczy. Mnoznik przy phase znowu calkowity.
    swell = np.sin(su * 1.7 - phase) * np.sin(sv * 1.3 + phase)
    ridge = ridge * (0.70 + 0.30 * (0.5 + 0.5 * swell)) + 0.18 * np.clip(swell, 0.0, 1.0)

    return np.clip(ridge, 0.0, 1.0) * np.clip((0.95 - r) * 3.0, 0.0, 1.0)


def to_image(rgb, alpha):
    arr = np.dstack([np.clip(rgb, 0, 255), np.clip(alpha * 255.0, 0, 255)])
    img = Image.fromarray(arr.astype(np.uint8), "RGBA")
    return img.resize((SIZE, SIZE), Image.LANCZOS)


def make_liquid(base_rgb, seed, bubble_count, bubble_strength, path):
    """Pas FRAMES klatek jedna pod druga - plyn "zyje", zamiast stac nieruchomo."""
    u, v, nz, r = grid(R_ORB)
    base = shade(u, v, nz, r, base_rgb,
                 deep_mul=0.26, spec_power=22.0, spec_str=0.45, rim_str=0.40)

    alpha = alpha_disc(r, DISC_EDGE)
    tint = (np.array(base_rgb) * 0.5 + 90.0)[None, None, :]
    spark = (np.array(base_rgb) * 0.6 + 180.0)[None, None, :]

    sheet = Image.new("RGBA", (SIZE, SIZE * FRAMES))
    first = None
    for f in range(FRAMES):
        phase = 2.0 * np.pi * f / FRAMES
        w = caustics(u, v, nz, r, phase)
        b = motes(seed, bubble_count, 0.8, 2.2, bubble_strength, r, phase)
        col = base + tint * (w * 0.42)[:, :, None] + spark * b[:, :, None]
        img = to_image(col, alpha)
        sheet.paste(img, (0, SIZE * f))
        if f == 0:
            first = img

    sheet.save(path)
    # do podgladu oddajemy pojedyncza klatke - preview sklada kafle 128x128
    return first


def make_empty(base_rgb, path):
    """Pusta czesc kuli - ten sam kolor co plyn, tylko mocno przygaszony."""
    u, v, nz, r = grid(R_ORB)
    dark = np.array(base_rgb, dtype=np.float64) * 0.20 + 10.0
    col = shade(u, v, nz, r, dark,
                deep_mul=0.30, spec_power=34.0, spec_str=0.14, rim_str=0.30,
                ambient=0.34)
    # cien wewnetrzny od gory - pusta kula ma byc glebsza
    shadow = np.clip((0.55 - v) * 0.7, 0.0, 1.0)
    col *= (0.60 + 0.40 * (1.0 - shadow))[:, :, None]
    img = to_image(col, alpha_disc(r, DISC_EDGE))
    img.save(path)
    return img


def make_glass(path):
    u, v, nz, r = grid(R_ORB)
    inside = alpha_disc(r)

    # gorny polysk - splaszczona elipsa w lewym gornym rogu
    gu = (u + 0.26) / 0.46
    gv = (v + 0.46) / 0.26
    top = np.exp(-(gu * gu + gv * gv) * 2.2)
    top *= np.clip((0.94 - r) * 6.0, 0.0, 1.0)

    # odbicie przy dolnej krawedzi
    bu = u / 0.60
    bv = (v - 0.68) / 0.16
    bottom = np.exp(-(bu * bu + bv * bv) * 2.4) * 0.45
    bottom *= np.clip((0.97 - r) * 8.0, 0.0, 1.0)

    a = np.clip(top * 0.68 + bottom, 0.0, 1.0) * inside
    rgb = np.dstack([np.full((N, N), 255.0)] * 3)
    img = to_image(rgb, a)
    img.save(path)
    return img


def make_frame(path):
    u, v, nz, r_out = grid(R_OUT)
    _, _, _, r_in = grid(R_ORB)

    ring = np.clip((1.0 - r_out) * (N / 8.0), 0.0, 1.0) * \
        np.clip((r_in - 1.0) * (N / 10.0), 0.0, 1.0)

    # metal: jasniej u gory-lewej, ciemniej u dolu-prawej
    lit = np.clip(0.5 - (u + v) * 0.55, 0.0, 1.0)
    base = np.array([16.0, 15.0, 19.0])
    top = np.array([96.0, 95.0, 106.0])
    col = base[None, None, :] + (top - base)[None, None, :] * (lit ** 1.6)[:, :, None]

    # ciemne kreski na obu krawedziach obwodki
    edge_out = np.clip(1.0 - np.abs(r_out - 0.985) * 90.0, 0.0, 1.0)
    edge_in = np.clip(1.0 - np.abs(r_in - 1.02) * 80.0, 0.0, 1.0)
    col *= (1.0 - 0.75 * np.clip(edge_out + edge_in, 0.0, 1.0))[:, :, None]

    img = to_image(col, ring)
    img.save(path)
    return img


def make_surface(path):
    """Powierzchnia plynu: falista kreska, 256 px szerokosci = DWA pelne okresy.
    Klient wycina z niej okno 128 px (setImageClip) i przesuwa je w prawo - dzieki
    dwom okresom przewijanie zawija sie bez szwu i fala plynie wzdluz krawedzi.
    Wczesniej byla tu gladka plama, wiec przesuwanie jej w bok nie bylo widac."""
    w, h = 256 * SS, 7 * SS
    y, x = np.mgrid[0:h, 0:w].astype(np.float64)

    # dwa okresy na cala szerokosc -> po wycieciu 128 px widac dokladnie jeden
    phase = 2.0 * np.pi * 2.0 * x / w
    amp = 1.6 * SS
    crest = (h - 1) / 2.0 + amp * np.sin(phase)

    # jasna kreska wzdluz grzbietu fali, gasnaca w pionie
    d = (y - crest) / (1.5 * SS)
    a = np.exp(-d * d)
    # grzbiety odrobine jasniejsze od dolin - fala ma byc widoczna, nie tylko falista
    a = a * (0.72 + 0.28 * (0.5 + 0.5 * np.sin(phase)))

    rgb = np.dstack([np.full((h, w), 255.0)] * 3)
    arr = np.dstack([rgb, np.clip(a * 205.0, 0, 255)])
    img = Image.fromarray(arr.astype(np.uint8), "RGBA")
    img = img.resize((256, 7), Image.LANCZOS)
    img.save(path)
    return img


def preview(images, path, bg=(58, 92, 46)):
    """Podglad na tle zblizonym do trawy - tylko do ogladania, nie dla klienta."""
    tile = Image.new("RGBA", (SIZE, SIZE), bg + (255,))
    for im in images:
        tile.alpha_composite(im)
    tile.convert("RGB").save(path)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    p = lambda name: os.path.join(OUT_DIR, name)

    make_empty((196, 26, 26), p("orb_health_empty.png"))
    make_empty((34, 74, 226), p("orb_mana_empty.png"))
    # count spadl, bo kazda iskierka pojawia sie teraz w kilku kopiach naraz
    make_liquid((210, 30, 30), 7, 7, 0.22, p("orb_health.png"))
    make_liquid((40, 84, 236), 13, 11, 0.40, p("orb_mana.png"))
    make_liquid((168, 230, 255), 29, 9, 0.30, p("orb_shield.png"))
    make_glass(p("orb_glass.png"))
    make_frame(p("orb_frame.png"))
    make_surface(p("orb_surface.png"))

    for f in sorted(os.listdir(OUT_DIR)):
        full = p(f)
        print("%-22s %6d B" % (f, os.path.getsize(full)))


if __name__ == "__main__":
    main()
