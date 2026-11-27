#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Generator kursorow myszy dla klienta OTCv8.

Rysuje 24 style x 4 rozmiary do data/cursors/pointer_<styl>_<rozmiar>.png
i przepisuje data/cursors/cursors.otml. Obrazek powstaje w nadprobkowaniu 8x
i jest zmniejszany, zeby krawedzie byly gladkie.

Uwaga: kolejnosc STYLE_ORDER musi sie zgadzac z lista cursorStyles w
modules/client_options/options.lua i z opcjami w interface.otui. Nowe style
dopisywac ZAWSZE na koncu - wybor gracza jest zapisany jako numer pozycji.
"""
import io, math, os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = "/home/debian/tfs1098/client/otcv8-dev-master/data/cursors"
SS = 8  # nadprobkowanie

# ksztalt grotu w jednostkach 0..1 (y w dol)
TIP    = (0.055, 0.030)
RIGHT  = (0.880, 0.545)
BOTTOM = (0.360, 0.930)
FOLD   = (RIGHT[0] + 0.45 * (BOTTOM[0] - RIGHT[0]),
          RIGHT[1] + 0.45 * (BOTTOM[1] - RIGHT[1]))
SHADOW_OFF = (0.055, 0.055)
OUTLINE = (18, 18, 20, 255)      # domyslny kontur; styl moze podac wlasny
ORB_C = (0.455, 0.520)
ORB_R = 0.205

# rozmiar -> (px, hot-spot x, hot-spot y); czubek grotu siedzi na (0.055, 0.030)
SIZES = [("small", 24, 1, 1), ("normal", 32, 2, 1), ("medium", 48, 3, 1), ("large", 64, 4, 2)]

STEEL = dict(top=((246,246,248),(198,199,205)), bot=((156,158,166),(104,106,114)))
PARCH = dict(top=((228,220,186),(202,192,152)), bot=((168,158,118),(122,113,80)), noise=0.10)
OBSID = dict(top=((78,80,90),(44,45,54)), bot=((28,29,36),(12,12,16)),
             outline=(166,170,180,255))  # jasny kontur, inaczej ginie na czarnym tle

STYLES = {
    "white":          dict(top=((255,255,255),(238,238,240)), bot=((214,214,218),(176,176,182))),
    "steel":          dict(**STEEL),
    "steel_orb":      dict(orb=(196,198,204), **STEEL),
    "steel_ring":     dict(orb=(196,198,204), ring=(196,42,38), **STEEL),
    "steel_ruby":     dict(orb=(198,44,40), **STEEL),
    "parchment":      dict(**PARCH),
    "parchment_orb":  dict(orb=(86,84,80), **PARCH),
    "parchment_ring": dict(orb=(196,198,204), ring=(196,42,38), **PARCH),
    "parchment_ruby": dict(orb=(198,44,40), **PARCH),
    "crimson":        dict(top=((104,106,114),(72,73,80)), bot=((58,59,65),(34,35,40)), orb=(214,46,40)),
    "gold":           dict(top=((252,230,158),(228,188,88)),  bot=((188,148,56),(132,100,30))),
    "gold_ruby":      dict(top=((252,230,158),(228,188,88)),  bot=((188,148,56),(132,100,30)), orb=(198,44,40)),
    "obsidian":       dict(**OBSID),
    "obsidian_pearl": dict(orb=(232,236,240), **OBSID),
    "emerald":        dict(top=((152,226,166),(86,182,112)),  bot=((44,134,76),(22,86,48))),
    "emerald_orb":    dict(top=((152,226,166),(86,182,112)),  bot=((44,134,76),(22,86,48)), orb=(226,236,230)),
    "sapphire":       dict(top=((160,198,248),(96,146,222)),  bot=((48,94,182),(24,56,124))),
    "sapphire_orb":   dict(top=((160,198,248),(96,146,222)),  bot=((48,94,182),(24,56,124)), orb=(228,234,242)),
    "amethyst":       dict(top=((208,170,240),(158,110,212)), bot=((110,66,162),(68,38,108))),
    "bone":           dict(top=((248,243,228),(224,215,190)), bot=((190,179,150),(144,133,104))),
    "copper":         dict(top=((240,180,134),(208,136,88)),  bot=((160,92,52),(110,58,30))),
    "steel_emerald":  dict(orb=(46,170,94),  **STEEL),
    "steel_sapphire": dict(orb=(54,118,216), **STEEL),
    "steel_amber":    dict(orb=(234,160,44), **STEEL),
}
STYLE_ORDER = list(STYLES.keys())


def pt(u, n, off=(0.0, 0.0)):
    return ((u[0] + off[0]) * n, (u[1] + off[1]) * n)


def gradient(n, c0, c1, p0, p1):
    """Liniowy gradient c0->c1 wzdluz odcinka p0-p1 (jednostki)."""
    yy, xx = np.mgrid[0:n, 0:n]
    ax, ay = p0[0] * n, p0[1] * n
    dx, dy = p1[0] * n - ax, p1[1] * n - ay
    den = dx * dx + dy * dy
    t = np.clip(((xx - ax) * dx + (yy - ay) * dy) / (den if den else 1.0), 0.0, 1.0)[..., None]
    c = np.array(c0, float) * (1 - t) + np.array(c1, float) * t
    img = np.zeros((n, n, 4), np.uint8)
    img[..., :3] = np.clip(c, 0, 255).astype(np.uint8)
    img[..., 3] = 255
    return Image.fromarray(img, "RGBA")


def parchment_noise(n, strength, seed=7):
    rng = np.random.RandomState(seed)
    small = rng.rand(n // 8 + 2, n // 8 + 2).astype(np.float32)
    tex = np.array(Image.fromarray((small * 255).astype(np.uint8)).resize((n, n), Image.BICUBIC), np.float32) / 255.0
    return 1.0 + ((0.65 * tex + 0.35 * rng.rand(n, n).astype(np.float32)) - 0.5) * 2.0 * strength


def make_orb(n, base, ring=None):
    """Blyszczaca kula ze swiatlem z gory-lewej."""
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    c = (n - 1) / 2.0
    dx = (xx - c) / (n / 2.0)
    dy = (yy - c) / (n / 2.0)
    d2 = dx * dx + dy * dy
    dz = np.sqrt(np.clip(1.0 - d2, 0, 1))

    lx, ly, lz = -0.42, -0.52, 0.74
    ln = math.sqrt(lx * lx + ly * ly + lz * lz)
    lx, ly, lz = lx / ln, ly / ln, lz / ln
    lam = np.clip(dx * lx + dy * ly + dz * lz, 0, 1)

    shade = 0.18 + 0.92 * lam ** 0.85
    spec = (lam ** 40) * 210.0
    rim = 1.0 - np.clip(d2, 0, 1) ** 3 * 0.35

    col = np.array(base, np.float32)[None, None, :] * (shade * rim)[..., None] + spec[..., None]
    out = np.zeros((n, n, 4), np.uint8)
    out[..., :3] = np.clip(col, 0, 255).astype(np.uint8)
    out[..., 3] = np.where(d2 <= 1.0, 255, 0).astype(np.uint8)
    img = Image.fromarray(out, "RGBA")

    if ring:
        w = max(2, int(n * 0.085))
        ImageDraw.Draw(img).ellipse([w // 2, w // 2, n - 1 - w // 2, n - 1 - w // 2],
                                    outline=ring + (255,), width=w)
    return img


def build(style, size):
    n = size * SS
    cfg = STYLES[style]
    canvas = Image.new("RGBA", (n, n), (0, 0, 0, 0))

    outer = [pt(TIP, n), pt(RIGHT, n), pt(BOTTOM, n)]
    upper = [pt(TIP, n), pt(RIGHT, n), pt(FOLD, n)]
    lower = [pt(TIP, n), pt(FOLD, n), pt(BOTTOM, n)]

    sh = Image.new("L", (n, n), 0)
    ImageDraw.Draw(sh).polygon([pt(p, n, SHADOW_OFF) for p in (TIP, RIGHT, BOTTOM)], fill=150)
    sh = sh.filter(ImageFilter.GaussianBlur(n * 0.022))
    canvas.paste(Image.new("RGBA", (n, n), (0, 0, 0, 255)), (0, 0), sh)

    for pts, key, p0, p1 in ((upper, "top", TIP, RIGHT), (lower, "bot", TIP, BOTTOM)):
        c0, c1 = cfg[key]
        grad = gradient(n, c0, c1, p0, p1)
        if cfg.get("noise"):
            arr = np.array(grad, np.float32)
            arr[..., :3] *= parchment_noise(n, cfg["noise"])[..., None]
            grad = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA")
        mask = Image.new("L", (n, n), 0)
        ImageDraw.Draw(mask).polygon(pts, fill=255)
        canvas.paste(grad, (0, 0), mask)

    line = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    ld = ImageDraw.Draw(line)
    ld.line(outer + [outer[0]], fill=cfg.get("outline", OUTLINE),
            width=max(2, int(n * 0.030)), joint="curve")
    ld.line([pt(TIP, n), pt(FOLD, n)], fill=(0, 0, 0, 90), width=max(1, int(n * 0.014)))
    canvas.alpha_composite(line)

    if cfg.get("orb"):
        od = int(ORB_R * 2 * n)
        orb = make_orb(od, cfg["orb"], cfg.get("ring"))
        ox = int(ORB_C[0] * n - od / 2)
        oy = int(ORB_C[1] * n - od / 2)
        pad = Image.new("RGBA", (n, n), (0, 0, 0, 0))
        ImageDraw.Draw(pad).ellipse([ox - n * 0.012, oy - n * 0.012,
                                     ox + od + n * 0.012, oy + od + n * 0.012], fill=(0, 0, 0, 120))
        canvas.alpha_composite(pad)
        canvas.alpha_composite(orb, (ox, oy))

    return canvas.resize((size, size), Image.LANCZOS)


def write_otml():
    head = """Cursors
  text:
    image: textcursor
    hot-spot: 4 9
  target:
    image: targetcursor
    hot-spot: 9 9
  horizontal:
    image: horizontalcursor
    hot-spot: 9 4
  vertical:
    image: verticalcursor
    hot-spot: 4 9
  pointer:
    image: pointer
    hot-spot: 5 0
  // kopia stockowego pointera - Lua wraca do niej, gdy gracz wybierze kursor systemowy
  pointer_stock:
    image: pointer
    hot-spot: 5 0

  // wlasne kursory: %d stylow x %d rozmiary, nazwa = <styl>_<rozmiar>
""" % (len(STYLE_ORDER), len(SIZES))

    parts = [head]
    for st in STYLE_ORDER:
        for sname, _px, hx, hy in SIZES:
            parts.append("  %s_%s:\n    image: pointer_%s_%s\n    hot-spot: %d %d\n" % (st, sname, st, sname, hx, hy))
        parts.append("\n")
    with io.open(os.path.join(OUT, "cursors.otml"), "w", encoding="utf-8") as f:
        f.write("".join(parts).rstrip() + "\n")


def main():
    os.makedirs(OUT, exist_ok=True)
    for st in STYLE_ORDER:
        for sname, size, _hx, _hy in SIZES:
            build(st, size).save(os.path.join(OUT, "pointer_%s_%s.png" % (st, sname)))
    write_otml()
    print("stylow: %d, rozmiarow: %d, plikow: %d" % (len(STYLE_ORDER), len(SIZES), len(STYLE_ORDER) * len(SIZES)))
    print("cursors.otml przepisany")


if __name__ == "__main__":
    main()
