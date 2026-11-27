# -*- coding: utf-8 -*-
"""
Ikony czarow Priesta (id 2501-2712) - motywy z notes/28-czary-priest.md, kolumna "Ikona".

    python3 client/make-spell-icons.py --only priest [--preview plik.png]

Seraph: zloto i biel (swiatlo, skrzydla, aureola); Oracle: indygo z zlotem i blekitem (czas);
Zealot: karmazyn z bialo-zlotym swietym ogniem. Ksztalty, ktorych nie ma w glyphs.py (skrzydla,
klepsydra, aureola, kola zebate, ankh, dzwon...), sa rysowane tutaj z prymitywow.
"""

import math

PALETTES = {
    "seraph": {"dark": "#171003", "mid": "#6e5416", "glow": "#fff2a8", "rim": "#f2d78a"},
    "oracle": {"dark": "#090717", "mid": "#2d2468", "glow": "#a898ff", "rim": "#b8acf2"},
    "zealot": {"dark": "#16040e", "mid": "#5e1440", "glow": "#ffb648", "rim": "#eaa0b8"},
}

LIGHT = [(0, "#ffffff"), (0.45, "#fff2b8"), (1, "#d8a030")]
IVORY = [(0, "#ffffff"), (0.55, "#f2e6c8"), (1, "#b89a5a")]
VIOLET = [(0, "#e8e0ff"), (0.5, "#9a84ff"), (1, "#3a2a8a")]
CYAN = [(0, "#f0ffff"), (0.5, "#80e0ff"), (1, "#2a70b0")]
CRIMSON = [(0, "#ff9aa8"), (0.45, "#e02848"), (1, "#5a0418")]


# ---------------------------------------------------------------- wlasne ksztalty

def _leaf(g, x0, y0, x1, y1, w, start=0.0, bend=0.0, n=14):
    """Lisc / pioro / grot: od (x0, y0) do czubka (x1, y1); start > 0 = tepa nasada."""
    dx, dy = x1 - x0, y1 - y0
    length = math.hypot(dx, dy) or 1.0
    nx, ny = -dy / length, dx / length
    left, right = [], []
    for i in range(n + 1):
        t = i / float(n)
        s = math.sin(math.pi * (start + (1.0 - start) * t))
        off = bend * math.sin(math.pi * t)
        cx, cy = x0 + dx * t + nx * off, y0 + dy * t + ny * off
        hw = w / 2.0 * s
        left.append((cx + nx * hw, cy + ny * hw))
        right.append((cx - nx * hw, cy - ny * hw))
    return g.poly(*(left + list(reversed(right))[1:]))


def _place(g, pth, x, y, s=1.0, rot=0.0, side=1):
    """Ksztalt narysowany wokol (0, 0): skala, obrot, odbicie (side=-1) i przesuniecie."""
    pth = g.scale(pth, s, s, 0, 0)
    if rot:
        pth = g.rotate(pth, rot, 0, 0)
    if side < 0:
        pth = g.flipx(pth, 0)
    return g.move(pth, x, y)


def _wing_parts(g):
    """Prawe skrzydlo wokol nasady (0, 0): {"back", "front", "arm"} - piora na przemian w dwoch warstwach."""
    arm = g.bez((0, 2), (4, -8), (12, -14), (22, -16), n=16)
    feathers = [(1.00, -22, 15, 6.6), (0.86, 0, 17, 6.6), (0.70, 22, 18, 6.6),
                (0.52, 45, 17, 6.4), (0.34, 68, 15, 6.0), (0.16, 90, 12, 5.4)]
    back, front = [], []
    for k, (t, ang, length, w) in enumerate(feathers):
        idx = int(round(t * (len(arm) - 1)))
        x0, y0 = arm[idx]
        a = math.radians(ang)
        leaf = _leaf(g, x0, y0, x0 + math.cos(a) * length, y0 + math.sin(a) * length, w, start=0.3)
        (back if k % 2 == 0 else front).extend(leaf)
    return {"back": back, "front": front, "arm": g.path(g.stroke(arm, 6.5, taper=(7.5, 4.0)), g.circle(0.5, 1, 4.2, 20))}


def _wing_layers(g, x, y, s=1.0, rot=0.0, side=1, y0=None, y1=None, shade=False):
    parts = _wing_parts(g)
    top = y - 24 * s if y0 is None else y0
    bottom = y + 12 * s if y1 is None else y1
    back = [(0, "#e0d4b0"), (1, "#8a6a2a")] if shade else [(0, "#f4ecd8"), (1, "#a8884a")]
    front = [(0, "#f4ecd0"), (1, "#a08040")] if shade else IVORY
    return [
        g.L(_place(g, parts["back"], x, y, s, rot, side), g.vgrad(back, top, bottom)),
        g.L(_place(g, parts["front"], x, y, s, rot, side), g.vgrad(front, top, bottom)),
        g.L(_place(g, parts["arm"], x, y, s, rot, side), g.vgrad(front if shade else LIGHT, top, bottom)),
    ]


def _halo(g, cx, cy, rx, ry, t):
    return g.ellipse(cx, cy, rx, ry, 0, 40) + g.hole(g.ellipse(cx, cy, rx - t, ry - t * 0.75, 0, 40))


def _sparkle(g, cx, cy, r, color="#ffffff", alpha=0.95):
    return g.L(g.glyph.burst(cx, cy, r, r * 0.28, 4, -90), g.solid(color), outline=False, bevel=False,
               blend="add", alpha=alpha)


def _holy_fire(g, cx, by, w, h, lean=0.0, outline=True):
    """Swiety ogien: jak glyph.fire_layers, ale bialo-zloty."""
    f = g.glyph.fire(cx, by, w, h, lean)
    top = by - h
    return [g.L(f["outer"], g.vgrad([(0, "#d06a10"), (0.5, "#ffb030"), (1, "#ffd870")], top, by), outline=outline),
            g.L(f["middle"], g.vgrad([(0, "#ffd050"), (1, "#fff0a0")], top + h * 0.3, by), outline=False),
            g.L(f["core"], g.vgrad([(0, "#fff8d8"), (1, "#ffffff")], top + h * 0.6, by), outline=False, bevel=False)]


def _hourglass(g, cx, cy, w, h):
    """Klepsydra: {"frame", "glass", "sand"}."""
    hw, hh = w / 2.0, h / 2.0
    top, bottom = cy - hh, cy + hh
    bar = 4.2
    gw = hw - 3.5
    frame = g.path(g.rrect(cx - hw, top, cx + hw, top + bar, 1.6), g.rrect(cx - hw, bottom - bar, cx + hw, bottom, 1.6),
                   g.stroke([(cx - hw + 2.2, top + bar), (cx - hw + 2.2, bottom - bar)], 2.2, caps=False),
                   g.stroke([(cx + hw - 2.2, top + bar), (cx + hw - 2.2, bottom - bar)], 2.2, caps=False))
    gt, gb = top + bar, bottom - bar
    right = g.bez((cx + gw, gt), (cx + gw, cy - 3), (cx + 1.6, cy - 2), (cx + 1.6, cy), n=12)
    right += g.bez((cx + 1.6, cy), (cx + 1.6, cy + 2), (cx + gw, cy + 3), (cx + gw, gb), n=12)[1:]
    glass = g.poly(*(right + [(x * -1 + 2 * cx, y) for x, y in reversed(right)]))
    sand_top = g.poly((cx - gw * 0.62, cy - hh * 0.34), (cx + gw * 0.62, cy - hh * 0.34), (cx + 1.0, cy - 1), (cx - 1.0, cy - 1))
    stream = g.rect(cx - 0.7, cy - 1, cx + 0.7, gb - 4)
    pile = g.poly((cx - gw * 0.9, gb - 0.4), (cx + gw * 0.9, gb - 0.4), (cx + 2.5, gb - hh * 0.42), (cx - 2.5, gb - hh * 0.42))
    return {"frame": frame, "glass": glass, "sand": g.path(sand_top, stream, pile)}


def _gear(g, cx, cy, ro, ri, teeth, rot=0.0, hole=0.0):
    pts = []
    step = 360.0 / teeth
    for k in range(teeth):
        a = rot + k * step
        for da, r in ((-0.30, ri), (-0.17, ro), (0.17, ro), (0.30, ri)):
            ang = math.radians(a + da * step)
            pts.append((cx + r * math.cos(ang), cy + r * math.sin(ang)))
    shape = g.poly(*pts)
    if hole:
        shape = shape + g.hole(g.circle(cx, cy, hole, 24))
    return shape


def _ticks(g, cx, cy, r0, r1, n=12, w=1.6, skip=()):
    out = []
    for k in range(n):
        if k in skip:
            continue
        a = math.radians(-90 + k * 360.0 / n)
        out += g.stroke([(cx + r0 * math.cos(a), cy + r0 * math.sin(a)), (cx + r1 * math.cos(a), cy + r1 * math.sin(a))], w, caps=False)
    return out


def _spiral(g, cx, cy, r0, r1, turns, a0=0.0, n=60):
    pts = []
    for i in range(n + 1):
        t = i / float(n)
        a = math.radians(a0) + t * turns * 2 * math.pi
        r = r0 + (r1 - r0) * t
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def _arrowhead(g, x, y, dx, dy, size):
    length = math.hypot(dx, dy) or 1.0
    ux, uy = dx / length, dy / length
    nx, ny = -uy, ux
    return g.poly((x + ux * size, y + uy * size), (x - ux * size * 0.5 + nx * size * 0.9, y - uy * size * 0.5 + ny * size * 0.9),
                  (x - ux * size * 0.5 - nx * size * 0.9, y - uy * size * 0.5 - ny * size * 0.9))


# ---------------------------------------------------------------- Seraph

def holy_light(g):
    beam = g.stroke([(25, 24), (52, 52)], 6, taper=(3.0, 11.0))
    return {"layers": [
        g.L(g.stroke([(22, 21), (54, 54)], 14, taper=(4, 18)), g.solid("#ffe890"), outline=False, bevel=False, blend="add", alpha=0.35),
        g.L(beam, g.lin([(0, "#ffffff"), (1, "#ffd060")], 25, 24, 52, 52)),
        g.L(g.glyph.burst(51, 51, 9, 3, 8, -70), g.solid("#fff0b0"), outline=False, bevel=False, blend="add", alpha=0.9),
        g.L(g.glyph.burst(23, 22, 18, 4.2, 4, -90), g.radial([(0, "#ffffff"), (0.5, "#fff4c0"), (1, "#e8b040")], 23, 22, 18)),
        g.L(g.glyph.burst(23, 22, 10, 2.4, 4, -45), g.solid("#ffffff"), outline=False, bevel=False, blend="add", alpha=0.7),
    ], "glow_strength": 0.7}


def blessing(g):
    rays = []
    for x in (13, 22.5, 32, 41.5, 51):
        rays += g.stroke([(32 + (x - 32) * 0.18, 24), (x, 58)], 2, taper=(1.2, 5.5))
    return {"layers": [
        g.L(g.poly((24, 22), (40, 22), (58, 60), (6, 60)), g.vgrad([(0, "#fff4c0"), (1, "#fff4c0")], 22, 60, alpha=0.18),
            outline=False, bevel=False, blend="add"),
        g.L(rays, g.vgrad([(0, "#ffffff"), (1, "#ffd060")], 22, 60), outline=False, bevel=False, blend="add", alpha=0.85),
        g.L(g.circle(32, 40, 6.5, 28), g.radial([(0, "#ffffff"), (0.6, "#fff0b0"), (1, "#e8b040")], 31, 38, 7)),
        g.L(_halo(g, 32, 15, 19, 7.5, 4.4), g.vgrad(LIGHT, 7, 23)),
        g.L(g.ellipse(25, 10.5, 4, 1.2, -8, 16), g.solid("#ffffff", 0.8), outline=False, bevel=False),
    ], "glow_strength": 0.7}


def mercy(g):
    plus = g.path(g.rrect(29, 22, 35, 44, 1.5), g.rrect(22, 28.5, 42, 34.5, 1.5))
    return {"layers": [
        g.L(g.glyph.heart(32, 34, 1.32), g.vgrad([(0, "#ffe6a0"), (0.45, "#f09a28"), (1, "#7a3a06")], 14, 54)),
        g.L(g.path(g.rrect(28, 21, 36, 45, 2), g.rrect(21, 27.5, 43, 35.5, 2)), g.solid("#5a2a04", 0.55), outline=False, bevel=False),
        g.L(plus, g.vgrad([(0, "#ffffff"), (1, "#fff0c8")], 22, 44), outline=False),
        g.L(g.ellipse(22, 25, 3.5, 2.4, -35, 16), g.solid("#ffffff", 0.7), outline=False, bevel=False),
    ], "glow_strength": 0.6}


def radiance(g):
    rays = []
    for k in range(12):
        a = -90 + k * 30
        long_ray = k % 2 == 0
        r1 = 29 if long_ray else 24
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        na, nb = -sa, ca
        w = 4.2 if long_ray else 3.4
        rays += g.poly((32 + ca * 12 + na * w, 32 + sa * 12 + nb * w), (32 + ca * r1, 32 + sa * r1), (32 + ca * 12 - na * w, 32 + sa * 12 - nb * w))
    return {"layers": [
        g.L(rays, g.radial([(0, "#ffffff"), (0.5, "#ffe070"), (1, "#e09020")], 32, 32, 29)),
        g.L(g.circle(32, 32, 13, 40), g.radial([(0, "#ffffff"), (0.55, "#fff2b0"), (1, "#f0b030")], 29, 29, 15)),
        g.L(g.circle(32, 32, 7, 28), g.solid("#ffffff"), outline=False, bevel=False, blend="add", alpha=0.6),
    ], "glow_strength": 0.75}


def divine_shield(g):
    outer = g.glyph.heater_shield(32, 33, 38, 44)
    inner = g.glyph.heater_shield(32, 32.5, 30, 36)
    cross = g.path(g.rrect(29.5, 16, 34.5, 49, 1.2), g.rrect(19, 25.5, 45, 30.5, 1.2))
    return [
        g.L(outer, g.mat("gold", 10, 56)),
        g.L(inner, g.vgrad([(0, "#fffaf0"), (1, "#d8c49a")], 14, 52), outline=False),
        g.L(g.glyph.burst(32, 28, 15, 5, 8, -90), g.solid("#fff0a0"), outline=False, bevel=False, blend="add", alpha=0.6),
        g.L(cross, g.mat("gold", 16, 50), outline=False),
    ]


def light_wings(g):
    layers = [g.L(g.ellipse(32, 32, 27, 17, 0, 32), g.solid("#fff0b0"), outline=False, bevel=False, blend="add", alpha=0.22)]
    layers += _wing_layers(g, 35, 40, 0.92, -30, 1, 6, 50)
    layers += _wing_layers(g, 29, 40, 0.92, -30, -1, 6, 50)
    layers.append(g.L(g.circle(32, 41, 5, 24), g.radial([(0, "#ffffff"), (1, "#ffc040")], 31, 40, 5.5)))
    return {"layers": layers, "glow_strength": 0.6}


def sacred_nova(g):
    return {"layers": [
        g.L(g.ring(32, 32, 28, 25.5), g.solid("#fff4c0"), outline=False, bevel=False, blend="add", alpha=0.55),
        g.L(g.ring(32, 32, 22, 19.5), g.solid("#ffe080"), outline=False, bevel=False, blend="add", alpha=0.8),
        g.L(g.glyph.burst(32, 32, 17, 6.5, 8, -90), g.radial([(0, "#ffffff"), (0.6, "#fff0a0"), (1, "#e8a830")], 32, 32, 17)),
        g.L(g.glyph.burst(32, 32, 9, 3.4, 8, -67.5), g.solid("#ffffff"), outline=False, bevel=False, blend="add", alpha=0.8),
        _sparkle(g, 10, 12, 5), _sparkle(g, 54, 14, 4.5), _sparkle(g, 52, 52, 5), _sparkle(g, 11, 50, 4),
    ], "glow_strength": 0.75}


def renewal(g):
    stem = g.stroke(g.bez((30, 60), (34, 48), (29, 36), (32, 26), n=14), 3.2, taper=(3.6, 2.2))
    leaves = g.path(_leaf(g, 31, 45, 10, 36, 11, bend=-3), _leaf(g, 31.5, 37, 53, 27, 11, bend=3))
    veins = g.path(g.stroke([(30, 44.5), (15, 38)], 1.0, caps=False), g.stroke([(32, 36.5), (48, 29.5)], 1.0, caps=False))
    return {"layers": [
        g.L(g.circle(32, 19, 11, 32), g.solid("#fff0a0"), outline=False, bevel=False, blend="add", alpha=0.45),
        g.L(stem, g.vgrad([(0, "#c8e890"), (1, "#4a7a20")], 26, 60)),
        g.L(leaves, g.lin([(0, "#e8ffb0"), (0.6, "#8ac040"), (1, "#3a6a18")], 32, 26, 32, 48)),
        g.L(veins, g.solid("#3a5a14", 0.8), outline=False, bevel=False),
        g.L(g.glyph.drop(32, 21, 6.5, 14), g.radial([(0, "#ffffff"), (0.5, "#fff2b0"), (1, "#e8b040")], 31, 19, 9)),
    ], "glow_strength": 0.6}


def angelic_grace(g):
    rachis = g.stroke(g.bez((14, 58), (22, 44), (36, 24), (50, 6), n=16), 2.4, taper=(3.0, 1.0))
    vane = _leaf(g, 20, 48, 50, 6, 17, start=0.12, bend=1.5)
    cuts = g.path(g.stroke([(31, 31), (24, 30)], 1.3), g.stroke([(36, 22), (44, 26)], 1.3), g.stroke([(26, 40), (33, 44)], 1.1))
    return {"layers": [
        g.L(vane, g.lin(IVORY, 30, 10, 40, 50)),
        g.L(cuts, g.mat("gold", 20, 46), outline=False, bevel=False),
        g.L(rachis, g.mat("gold", 6, 58)),
        _sparkle(g, 14, 18, 5.5, "#fff4c0"), _sparkle(g, 50, 46, 4.5, "#fff4c0"),
    ], "glow_strength": 0.65}


def resurrection(g):
    loop = g.ellipse(32, 18, 9.5, 11.5, 0, 36) + g.hole(g.ellipse(32, 18.5, 5, 7, 0, 32))
    bar = g.poly((13, 28.5), (24, 30), (40, 30), (51, 28.5), (51, 37.5), (40, 36), (24, 36), (13, 37.5))
    stem = g.poly((28.5, 35), (35.5, 35), (39, 59), (25, 59))
    return {"layers": [
        g.L(g.glyph.burst(32, 32, 30, 12, 12, -90), g.solid("#fff0a0"), outline=False, bevel=False, blend="add", alpha=0.35),
        g.L(g.path(loop, bar, stem), g.mat("gold", 6, 60)),
        g.L(g.stroke([(32, 38), (32, 56)], 1.4), g.solid("#fff8d0", 0.8), outline=False, bevel=False),
    ], "glow_strength": 0.8}


def wellspring(g):
    basin = g.bez((8, 44), (12, 58), (52, 58), (56, 44), n=18)
    basin = g.poly(*(basin + [(50, 44), (14, 44)]))
    bowl = g.bez((19, 27), (22, 35), (42, 35), (45, 27), n=14)
    bowl = g.poly(*(bowl + [(41, 27), (23, 27)]))
    pillar = g.rect(29.5, 33, 34.5, 45)
    jets = g.path(g.stroke(g.bez((24, 27), (16, 22), (12, 34), (12, 44), n=14), 2.4, taper=(2.8, 1.4)),
                  g.stroke(g.bez((40, 27), (48, 22), (52, 34), (52, 44), n=14), 2.4, taper=(2.8, 1.4)),
                  g.stroke([(32, 27), (32, 12)], 2.6, taper=(3.2, 1.6)))
    return {"layers": [
        g.L(g.ellipse(32, 45, 21, 3.4, 0, 28), g.solid("#bfe8ff"), outline=False, bevel=False, blend="add", alpha=0.7),
        g.L(jets, g.vgrad([(0, "#ffffff"), (1, "#a8dcff")], 8, 46), outline=False, bevel=False, blend="add", alpha=0.95),
        g.L(g.glyph.drop(32, 11, 3.6, 8), g.solid("#ffffff"), outline=False),
        g.L(pillar, g.mat("gold", 32, 46)),
        g.L(bowl, g.mat("gold", 26, 36)),
        g.L(basin, g.mat("gold", 42, 58)),
        g.L(g.ellipse(32, 28, 9, 1.8, 0, 20), g.solid("#e0f4ff"), outline=False, bevel=False),
    ], "glow_strength": 0.6}


def seraphic_ascension(g):
    # trzy pary skrzydel jako pelne sylwetki (bez pior), kazda para innym odcieniem - inaczej sie zlewaja
    layers = [g.L(g.glyph.burst(32, 34, 31, 13, 12, -90), g.solid("#fff0a0"), outline=False, bevel=False, blend="add", alpha=0.35)]
    pairs = ((-62, 0.56, 36, 29, [(0, "#fff8e8"), (1, "#c8a860")]),
             (52, 0.56, 34.5, 42, [(0, "#f0e2c0"), (1, "#9a7a3a")]),
             (-18, 0.74, 36, 36, IVORY))
    for rot, sc, x, y, stops in pairs:
        parts = _wing_parts(g)
        wing = g.path(parts["back"], parts["front"], parts["arm"])
        both = g.path(_place(g, wing, x, y, sc, rot, 1), _place(g, wing, 64 - x, y, sc, rot, -1))
        layers.append(g.L(both, g.vgrad(stops, 6, 58)))
    layers.append(g.L(g.circle(32, 36, 6.4, 28), g.radial([(0, "#ffffff"), (0.6, "#fff2b0"), (1, "#e8b040")], 31, 34, 7)))
    layers.append(g.L(_halo(g, 32, 23.5, 9, 3.4, 2.5), g.vgrad(LIGHT, 20, 27)))
    return {"layers": layers, "glow_strength": 0.7}


# ---------------------------------------------------------------- Oracle

def omen_bolt(g):
    e = g.glyph.eye(41, 23, 17, 8)
    return {"layers": [
        g.L(g.stroke([(41, 23), (6, 58)], 6, taper=(19, 1.0)), g.lin([(0, "#c8b8ff"), (1, "#3a2a8a")], 40, 22, 8, 56),
            outline=False, bevel=False, blend="add", alpha=0.8),
        g.L(g.stroke([(36, 30), (14, 54)], 4, taper=(6, 0.8)), g.solid("#a0f0ff"), outline=False, bevel=False, blend="add", alpha=0.6),
        g.L(g.circle(41, 23, 12.5, 40), g.radial([(0, "#f4f0ff"), (0.6, "#9a84ff"), (1, "#40308a")], 38, 20, 15)),
        g.L(e["white"], g.solid("#fff8e0"), outline=False),
        g.L(e["iris"], g.radial([(0, "#ffe080"), (1, "#c07810")], 41, 23, 4), outline=False),
        g.L(e["pupil"], g.solid("#100820"), outline=False, bevel=False),
    ], "glow_strength": 0.7}


def time_ward(g):
    sh = g.glyph.round_shield(32, 33, 25)
    h = _hourglass(g, 32, 33, 18, 26)
    return [
        g.L(sh["face"], g.radial([(0, "#6a5ac8"), (1, "#1e1650")], 30, 28, 24)),
        g.L(sh["rim"], g.mat("gold", 8, 58)),
        g.L(_ticks(g, 32, 33, 18.2, 20.6, 12, 1.4), g.solid("#d8ccff", 0.8), outline=False, bevel=False),
        g.L(h["glass"], g.solid("#d8e8ff", 0.35), outline=False, bevel=False),
        g.L(h["sand"], g.vgrad([(0, "#ffffff"), (1, "#80e0ff")], 20, 46), outline=False, bevel=False),
        g.L(h["frame"], g.mat("gold", 20, 46), outline=False),
    ]


def prophecy(g):
    stand = g.poly((19, 47), (45, 47), (50, 57), (14, 57))
    claws = g.path(g.stroke(g.bez((20, 47), (17, 42), (19, 38), n=8), 2.6), g.stroke(g.bez((44, 47), (47, 42), (45, 38), n=8), 2.6))
    return {"layers": [
        g.L(g.circle(32, 28, 19, 48), g.radial([(0, "#f0eaff"), (0.35, "#a898ff"), (0.8, "#3a2a9a"), (1, "#1a1050")], 28, 23, 24)),
        g.L(g.stroke(_spiral(g, 32, 29, 1.5, 10, 1.4, 40), 2.2, taper=(1.0, 2.8)), g.solid("#e8f8ff"), outline=False, bevel=False,
            blend="add", alpha=0.75),
        _sparkle(g, 38, 21, 3.5), _sparkle(g, 25, 34, 2.8),
        g.L(g.ellipse(24, 19, 5.5, 3.2, -35, 20), g.solid("#ffffff", 0.75), outline=False, bevel=False),
        g.L(claws, g.mat("gold", 36, 48)),
        g.L(stand, g.mat("gold", 46, 58)),
    ], "glow_strength": 0.7}


def slow_time(g):
    h = _hourglass(g, 32, 32, 30, 48)
    return {"layers": [
        g.L(g.stroke(_spiral(g, 32, 32, 6, 28, 1.6, -90, 80), 2.0, taper=(0.8, 3.0)), g.solid("#7ad8ff"), outline=False, bevel=False,
            blend="add", alpha=0.55),
        g.L(h["glass"], g.solid("#dceeff", 0.45)),
        g.L(h["sand"], g.vgrad(CYAN, 18, 54), outline=False),
        g.L(h["frame"], g.mat("gold", 8, 56)),
        g.L(g.ellipse(25.5, 18, 2.2, 3.6, 10, 16), g.solid("#ffffff", 0.7), outline=False, bevel=False),
    ], "glow_strength": 0.6}


def stasis(g):
    hexa = g.poly((32, 5), (47, 15), (47, 47), (32, 59), (17, 47), (17, 15))
    left = g.poly((32, 5), (17, 15), (17, 47), (32, 59), (27, 47), (27, 17))
    right = g.poly((32, 5), (37, 17), (37, 47), (32, 59), (47, 47), (47, 15))
    return {"layers": [
        g.L(hexa, g.vgrad([(0, "#d8f4ff"), (0.5, "#7ab8ff"), (1, "#3a3a9a")], 5, 59, alpha=0.9)),
        g.L(left, g.solid("#1a1a5a", 0.35), outline=False, bevel=False),
        g.L(right, g.solid("#ffffff", 0.22), outline=False, bevel=False),
        g.L(g.circle(32, 32, 7.5, 28), g.solid("#a8f0ff"), outline=False, bevel=False, blend="add", alpha=0.5),
        g.L(g.glyph.burst(32, 32, 10, 2.6, 4, -90), g.solid("#ffffff"), outline=False, bevel=False),
        g.L(g.glyph.burst(32, 32, 5.5, 1.6, 4, -45), g.solid("#ffffff"), outline=False, bevel=False),
    ], "glow_strength": 0.6}


def mind_blast(g):
    return {"layers": [
        g.L(g.glyph.burst(32, 32, 29, 13, 10, -90), g.radial([(0, "#e8d8ff"), (0.5, "#8a60ff"), (1, "#3a1890")], 32, 32, 29)),
        g.L(g.circle(32, 32, 13.5, 40), g.radial([(0, "#2a1060"), (1, "#140630")], 32, 32, 14), outline=False),
        g.L(g.stroke(_spiral(g, 32, 32, 1.0, 11.5, 2.2, 0, 90), 2.6, taper=(1.2, 3.2)), g.solid("#f4e8ff"), outline=False,
            bevel=False),
        _sparkle(g, 10, 10, 4.5, "#d8c8ff"), _sparkle(g, 55, 54, 4.5, "#d8c8ff"),
    ], "glow_strength": 0.75}


def temporal_shift(g):
    big = _gear(g, 25, 38, 18, 14, 10, 0, 5.5)
    small = _gear(g, 46.5, 20, 11.5, 8.6, 8, 11, 3.4)
    arrow = g.arc(25, 38, 23.5, 200, 290, 2.6, caps=True)
    a = math.radians(290)
    head = _arrowhead(g, 25 + 23.5 * math.cos(a), 38 + 23.5 * math.sin(a), -math.sin(a), math.cos(a), 4.2)
    return {"layers": [
        g.L(g.path(arrow, head), g.solid("#9ae8ff"), outline=False, bevel=False, blend="add", alpha=0.85),
        g.L(small, g.mat("bronze", 8, 32)),
        g.L(big, g.mat("gold", 20, 56)),
        g.L(g.path(g.ring(25, 38, 10, 8.4)), g.solid("#8a5a10", 0.7), outline=False, bevel=False),
    ], "glow_strength": 0.55}


def clairvoyance(g):
    e = g.glyph.eye(32, 33, 44, 19)
    white = g.rotate(e["white"], 90, 32, 33)
    iris = e["iris"]
    pupil = g.circle(32, 33, 3.8, 20)
    return {"layers": [
        g.L(g.glyph.burst(32, 33, 30, 13, 12, -90), g.solid("#c8b8ff"), outline=False, bevel=False, blend="add", alpha=0.35),
        g.L(white, g.lin([(0, "#fffaf0"), (1, "#b8a8e8")], 22, 14, 42, 52)),
        g.L(iris, g.radial([(0, "#a8f8ff"), (0.5, "#4a90ff"), (1, "#1a2a80")], 32, 33, 8), outline=False),
        g.L(pupil, g.solid("#080418"), outline=False, bevel=False),
        g.L(g.circle(29.6, 30.4, 2.0, 12), g.solid("#ffffff", 0.9), outline=False, bevel=False),
    ], "glow_strength": 0.7}


def rewind(g):
    arc_pts = g.arcpts(32, 33, 20, 335, 30, 40)
    end = arc_pts[-1]
    a = math.radians(30)
    head = _arrowhead(g, end[0] + 3.5 * math.sin(a), end[1] - 3.5 * math.cos(a), math.sin(a), -math.cos(a), 9)
    hands = g.path(g.stroke([(32, 33), (32, 21)], 3), g.stroke([(32, 33), (23, 38)], 3))
    return {"layers": [
        g.L(g.circle(32, 33, 15, 36), g.radial([(0, "#5a4ab8"), (1, "#20185a")], 30, 30, 16), outline=False),
        g.L(g.path(g.stroke(arc_pts, 6.5, caps=True), head), g.lin([(0, "#ffffff"), (0.5, "#a0e8ff"), (1, "#3a80d0")], 12, 12, 52, 54)),
        g.L(_ticks(g, 32, 33, 11, 13.5, 12, 1.3), g.solid("#c8c0ff", 0.8), outline=False, bevel=False),
        g.L(hands, g.mat("gold", 20, 40)),
        g.L(g.circle(32, 33, 2.4, 16), g.mat("gold", 30, 36)),
    ], "glow_strength": 0.6}


def time_stop(g):
    crown = g.path(g.rrect(28.5, 5, 35.5, 11, 1.5), g.ring(32, 4.5, 3.4, 1.6))
    crack = g.glyph.crack([(45, 17), (38, 26), (41, 30), (33, 40), (36, 44), (30, 50)], 2.0, 0.5)
    hands = g.path(g.stroke([(32, 34), (32, 18)], 3), g.stroke([(32, 34), (42, 34)], 3.2))
    return {"layers": [
        g.L(g.ring(32, 34, 30, 27), g.solid("#a898ff"), outline=False, bevel=False, blend="add", alpha=0.45),
        g.L(crown, g.mat("gold", 1, 12)),
        g.L(g.ring(32, 34, 22.5, 18.5), g.mat("gold", 11, 57)),
        g.L(g.circle(32, 34, 18.5, 48), g.radial([(0, "#f4f0ff"), (0.7, "#c8c0f0"), (1, "#8a80c8")], 28, 28, 22), outline=False),
        g.L(_ticks(g, 32, 34, 14, 17, 12, 1.6), g.solid("#2a2060"), outline=False, bevel=False),
        g.L(crack, g.solid("#4a4090"), outline=False, bevel=False),
        g.L(hands, g.solid("#1a1240"), outline=False, bevel=False),
        g.L(g.circle(32, 34, 2.4, 16), g.mat("gold", 31, 37), outline=False),
    ], "glow_strength": 0.6}


def prescience(g):
    upper = g.path(g.ellipse(21, 24, 12.5, 9, -35, 32), g.flipx(g.ellipse(21, 24, 12.5, 9, -35, 32)))
    lower = g.path(g.ellipse(23, 41, 9, 6.5, 35, 28), g.flipx(g.ellipse(23, 41, 9, 6.5, 35, 28)))
    spots = g.path(g.circle(19, 23, 3.6, 18), g.circle(45, 23, 3.6, 18), g.circle(24, 42, 2.2, 14), g.circle(40, 42, 2.2, 14))
    body = g.ellipse(32, 33, 2.6, 13.5, 0, 24)
    antennae = g.path(g.stroke(g.bez((31, 21), (29, 13), (24, 9), n=8), 1.4), g.stroke(g.bez((33, 21), (35, 13), (40, 9), n=8), 1.4),
                      g.circle(24, 9, 1.8, 12), g.circle(40, 9, 1.8, 12))
    return {"layers": [
        g.L(lower, g.lin(CYAN, 20, 34, 30, 50)),
        g.L(upper, g.lin(VIOLET, 14, 12, 30, 38)),
        g.L(spots, g.radial([(0, "#fff4c0"), (1, "#e8a020")], 32, 30, 16), outline=False),
        g.L(antennae, g.solid("#e8e0ff")),
        g.L(body, g.vgrad([(0, "#3a2a6a"), (1, "#100820")], 20, 47)),
    ], "glow_strength": 0.65}


def eye_of_eternity(g):
    e = g.glyph.eye(32, 32, 34, 14)
    return {"layers": [
        g.L(g.ring(32, 32, 27, 21.5), g.mat("gold", 5, 59)),
        g.L(_ticks(g, 32, 32, 22.5, 26, 12, 1.6), g.solid("#4a3010"), outline=False, bevel=False),
        g.L(e["white"], g.lin([(0, "#ffffff"), (1, "#c8c0f0")], 20, 24, 44, 40)),
        g.L(e["iris"], g.radial([(0, "#fff4a0"), (0.45, "#ffb020"), (1, "#7a3a08")], 32, 32, 7.5), outline=False),
        g.L(e["pupil"], g.solid("#0a0410"), outline=False, bevel=False),
        g.L(g.circle(29.8, 29.6, 1.6, 12), g.solid("#ffffff", 0.9), outline=False, bevel=False),
    ], "glow": "#ffd070", "glow_strength": 0.7}


# ---------------------------------------------------------------- Zealot

def zealous_strike(g):
    spikes = g.glyph.burst(41, 23, 16, 9, 8, -90)
    return {"layers": _holy_fire(g, 41, 34, 28, 34, lean=2, outline=False) + [
        g.L(g.stroke([(12, 58), (35, 30)], 4.4), g.mat("wood", 28, 58)),
        g.L(g.stroke([(33, 32.5), (37, 27.5)], 6.5, caps=False), g.mat("gold", 26, 34), outline=False),
        g.L(spikes, g.mat("iron", 7, 39)),
        g.L(g.circle(41, 23, 9.5, 32), g.radial([(0, "#e8ecf0"), (0.6, "#8a929c"), (1, "#3a3e46")], 38, 20, 12)),
        g.L(g.circle(12, 58, 3.0, 16), g.mat("gold", 55, 61)),
    ], "glow_strength": 0.6}


def fervor(g):
    # uniesiona piesc w zlotej rekawicy, otoczona swietym ogniem
    arm = g.rrect(25, 44, 40, 62, 3)
    cuff = g.rrect(22, 41, 43, 47, 2)
    fist = g.path(g.rrect(19, 21, 45, 43, 6), *[g.circle(x, 22.5, 3.6, 20) for x in (22.8, 29.2, 35.6, 42)])
    thumb = g.rrect(17, 31, 36, 39, 3.6)
    knuckles = g.path(*[g.stroke([(x, 23), (x, 31)], 1.2, caps=False) for x in (26, 32.4, 38.8)])
    return {"layers": _holy_fire(g, 32, 50, 46, 50, lean=0, outline=False) + [
        g.L(arm, g.mat("bronze", 44, 62)),
        g.L(fist, g.mat("gold", 18, 44)),
        g.L(knuckles, g.solid("#7a4a0a", 0.8), outline=False, bevel=False),
        g.L(thumb, g.mat("gold", 30, 40)),
        g.L(cuff, g.mat("gold", 40, 48)),
    ], "glow_strength": 0.6}


def retribution(g):
    flames = []
    for k in range(8):
        flames += g.rotate(g.glyph.flame(32, 18, 8.5, 12), k * 45, 32, 32)
    return {"layers": [
        g.L(flames, g.radial([(0, "#fff0a0"), (0.6, "#ffb030"), (1, "#d06010")], 32, 32, 30)),
        g.L(g.circle(32, 32, 13, 36), g.solid("#ffd060"), outline=False, bevel=False, blend="add", alpha=0.45),
        g.L(g.glyph.burst(32, 32, 14, 5.5, 8, -67.5), g.radial([(0, "#ffffff"), (0.6, "#fff0b0"), (1, "#f0a030")], 32, 32, 14)),
        g.L(g.circle(32, 32, 4, 20), g.solid("#ffffff"), outline=False, bevel=False),
    ], "glow_strength": 0.7}


def holy_fire(g):
    # kadzielnica rozkolysana w prawo: lancuch od lewego gornego rogu, ogien bucha z wieczka
    chain = []
    for k in range(4):
        cx, cy = 9 + k * 4.4, 5 + k * 3.9
        chain += g.glyph.chain_link(cx, cy, 3.6, 2.3, 1.2, 42 if k % 2 == 0 else -48)
    lid = g.poly(*g.bez((17, 34), (16, 20), (38, 16), (42, 30), n=16))
    holes = g.path(g.circle(23.5, 27, 1.7, 12), g.circle(29.5, 23.5, 1.7, 12), g.circle(35.5, 24.5, 1.7, 12))
    bowl = g.poly(*g.bez((15, 34), (14, 50), (42, 52), (45, 32), n=18))
    band = g.rotate(g.rect(13, 31.5, 46, 35), -12, 30, 33)
    foot = g.rotate(g.poly((24, 48), (34, 48), (37, 54), (21, 54)), -12, 30, 33)
    return {"layers": _holy_fire(g, 40, 30, 24, 30, lean=8) + [
        g.L(chain, g.mat("gold", 1, 20)),
        g.L(bowl, g.mat("bronze", 32, 52)),
        g.L(band, g.mat("gold", 29, 37), outline=False),
        g.L(foot, g.mat("bronze", 46, 56)),
        g.L(g.path(lid, g.hole(holes)), g.mat("gold", 17, 34)),
        g.L(holes, g.solid("#ffe080"), outline=False, bevel=False, blend="add", alpha=1.0),
        g.L(g.path(g.glyph.ember(9, 44, 2.8), g.glyph.ember(56, 50, 2.6), g.glyph.ember(52, 58, 2.0)), g.solid("#ffd060"),
            outline=False, bevel=False, blend="add", alpha=0.9),
    ], "glow_strength": 0.6}


def martyrdom(g):
    crack = [(33, 19.5), (29, 27), (35, 33), (29, 40), (32, 48)]
    rays = []
    for ang in (-150, -120, -90, -60, -30):
        a = math.radians(ang)
        rays += g.stroke([(32 + 6 * math.cos(a), 30 + 6 * math.sin(a)), (32 + 30 * math.cos(a), 30 + 30 * math.sin(a))], 3,
                         taper=(1.0, 5.0))
    return {"layers": [
        g.L(rays, g.solid("#ffe890"), outline=False, bevel=False, blend="add", alpha=0.7),
        g.L(g.glyph.heart(32, 35, 1.3), g.vgrad(CRIMSON, 16, 56)),
        g.L(g.stroke(crack, 5, taper=(5, 2)), g.solid("#ffd060"), outline=False, bevel=False, blend="add", alpha=0.6),
        g.L(g.stroke(crack, 2.4, taper=(2.8, 1.0)), g.solid("#fffbe0"), outline=False, bevel=False),
        g.L(g.ellipse(22.5, 26, 3.6, 2.4, -35, 16), g.solid("#ffffff", 0.6), outline=False, bevel=False),
    ], "glow_strength": 0.6}


def crusade(g):
    spears = ((14, 19), (32, 9), (50, 19))
    layers = []
    for x, top in spears:
        layers += _holy_fire(g, x, top + 10, 14, 21, lean=0, outline=False)
    shafts, heads = [], []
    for x, top in spears:
        shafts += g.stroke([(x, top + 13), (x, 60)], 3.4, caps=False)
        heads += _leaf(g, x, top + 16, x, top + 1, 9.5)
        heads += g.rect(x - 4.4, top + 14, x + 4.4, top + 16.4)
    layers += [
        g.L(shafts, g.mat("wood", 20, 60)),
        g.L(heads, g.mat("steel", 8, 36)),
    ]
    return {"layers": layers, "glow_strength": 0.55}


def wrath(g):
    # lancuch z prawego gornego rogu do haka w swietym ogniu (przyciaganie)
    links = []
    for k in range(5):
        cx, cy = 54 - k * 6.2, 9 + k * 6.2
        if k % 2 == 0:
            links += g.glyph.chain_link(cx, cy, 6.0, 4.0, 2.3, -45)
        else:
            links += g.stroke([(cx + 3.8, cy - 3.8), (cx - 3.8, cy + 3.8)], 3.2)
    hook = g.path(g.stroke(g.arcpts(24, 45, 11, -55, 175, 26), 6, taper=(6.4, 3.6)),
                  g.poly((14, 45), (8, 35), (19.5, 39.5)))
    return {"layers": _holy_fire(g, 24, 60, 34, 34, lean=-2, outline=False) + [
        g.L(links, g.mat("steel", 4, 38)),
        g.L(g.ring(29.5, 34, 3.4, 1.7), g.mat("steel", 30, 38)),
        g.L(hook, g.mat("steel", 34, 56)),
    ], "glow_strength": 0.6}


def fanaticism(g):
    sheet = g.rect(17, 12, 47, 52)
    rolls = g.path(g.rrect(13, 7, 51, 15, 3.5), g.rrect(13, 49, 51, 57, 3.5))
    lines = g.path(*[g.stroke([(21, y), (43 - (k % 2) * 6, y)], 1.4, caps=False) for k, y in enumerate((20, 25, 30, 35))])
    seal = g.circle(40, 44, 6.6, 28)
    ribbons = g.path(g.poly((36, 47), (39, 49), (35, 58), (32, 55)), g.poly((44, 47), (41, 49), (45, 58), (48, 55)))
    return {"layers": [
        g.L(sheet, g.vgrad([(0, "#fff4d8"), (1, "#c8a870")], 12, 52)),
        g.L(lines, g.solid("#6a3a20", 0.85), outline=False, bevel=False),
        g.L(rolls, g.mat("bone", 6, 58)),
        g.L(ribbons, g.vgrad(CRIMSON, 46, 58)),
        g.L(seal, g.radial([(0, "#ff7080"), (0.6, "#c01830"), (1, "#5a0410")], 38, 42, 8)),
        g.L(g.glyph.burst(40, 44, 3.6, 1.4, 6, -90), g.solid("#ffd060"), outline=False, bevel=False),
        g.L(g.glyph.flame(31, 7, 7, 9), g.vgrad([(0, "#ffd050"), (1, "#ffffff")], -2, 7), outline=False, bevel=False, blend="add"),
    ], "glow_strength": 0.5}


def penance(g):
    handle = g.stroke([(10, 9), (24, 23)], 7.5)
    tails, knots = [], []
    for ctrl, end in (((42, 20), (57, 31)), ((40, 34), (50, 52)), ((26, 40), (29, 58))):
        tails += g.stroke(g.bez((25, 24), ctrl, end, n=16), 4.4, taper=(5.0, 3.0))
        knots += g.glyph.burst(end[0], end[1], 5.4, 3.2, 6, -90)
    swing = g.path(g.arc(25, 24, 33, 30, 80, 2.0), g.arc(25, 24, 27, 35, 75, 1.4))
    return {"layers": [
        g.L(swing, g.solid("#ffd0a0"), outline=False, bevel=False, blend="add", alpha=0.6),
        g.L(tails, g.vgrad([(0, "#d08a58"), (1, "#5a2a14")], 18, 58)),
        g.L(handle, g.mat("wood", 6, 26)),
        g.L(g.path(g.circle(9.5, 8.5, 3.6, 18), g.circle(24.5, 23.5, 3.4, 18)), g.mat("gold", 4, 28)),
        g.L(knots, g.mat("iron", 24, 62)),
    ], "glow_strength": 0.55}


def holy_war(g):
    body = g.bez((24, 18), (24, 8), (40, 8), (40, 18), n=12)
    body += g.bez((40, 18), (41, 34), (46, 42), (52, 47), n=12)[1:]
    body += [(52, 50), (12, 50)]
    body += g.bez((12, 47), (18, 42), (23, 34), (24, 18), n=12)[:-1]
    bell = g.poly(*body)
    lip = g.ellipse(32, 49, 20.5, 3.2, 0, 32)
    return {"layers": _holy_fire(g, 32, 60, 56, 58, lean=0, outline=False) + [
        g.L(g.glyph.sound_waves(32, 32, (24, 29), -35, 35, 2.2) + g.glyph.sound_waves(32, 32, (24, 29), 145, 215, 2.2),
            g.solid("#fff0b0"), outline=False, bevel=False, blend="add", alpha=0.85),
        g.L(g.ring(32, 7, 3.6, 1.8), g.mat("gold", 2, 11)),
        g.L(bell, g.lin([(0, "#fff0b8"), (0.4, "#f2c452"), (0.7, "#c98a22"), (1, "#6a420e")], 14, 10, 50, 50)),
        g.L(g.rect(23.5, 22, 40.5, 25), g.solid("#8a5a10", 0.8), outline=False, bevel=False),
        g.L(lip, g.mat("gold", 46, 52), outline=False),
        g.L(g.circle(32, 54.5, 4, 20), g.mat("bronze", 50, 59)),
    ], "glow_strength": 0.6}


def conviction(g):
    body = g.rect(24, 30, 40, 55)
    drips = g.path(g.poly((24, 30), (29, 30), (28, 38), (26, 40), (24, 38)), g.poly((34, 30), (40, 30), (40, 35), (38, 36), (36, 34)))
    return {"layers": [
        g.L(g.circle(32, 18, 14, 32), g.solid("#ffd060"), outline=False, bevel=False, blend="add", alpha=0.3),
        g.L(_halo(g, 32, 18, 13, 13, 1.6), g.solid("#ffe8a0"), outline=False, bevel=False, blend="add", alpha=0.6),
    ] + _holy_fire(g, 32, 29, 11, 22, lean=0) + [
        g.L(g.stroke([(32, 30), (32, 26)], 1.4, caps=False), g.solid("#2a1408"), outline=False, bevel=False),
        g.L(body, g.vgrad([(0, "#fffaf0"), (1, "#c8b090")], 30, 55)),
        g.L(drips, g.solid("#ffffff"), outline=False),
        g.L(g.ellipse(32, 56, 16, 4.2, 0, 32), g.mat("gold", 51, 61)),
    ], "glow_strength": 0.6}


def burning_saint(g):
    # ciemna sylwetka z rekami uniesionymi w V, w swietym ogniu, z plonaca aureola
    torso = g.poly(*(g.bez((18, 61), (19, 49), (24, 41.5), (32, 41.5), n=10) + g.bez((32, 41.5), (40, 41.5), (45, 49), (46, 61), n=10)[1:]))
    arms = g.path(g.stroke(g.bez((26, 46), (20, 40), (15, 30), (13, 20), n=10), 5.2, taper=(6.0, 3.6)),
                  g.stroke(g.bez((38, 46), (44, 40), (49, 30), (51, 20), n=10), 5.2, taper=(6.0, 3.6)))
    figure = g.path(g.circle(32, 35.5, 6.2, 28), torso, arms)
    return {"layers": _holy_fire(g, 32, 63, 54, 58, lean=0, outline=False) + [
        g.L(figure, g.vgrad([(0, "#6a1430"), (1, "#24040e")], 20, 61)),
        g.L(_halo(g, 32, 23, 10.5, 3.8, 2.6), g.vgrad(LIGHT, 19, 27)),
        g.L(g.path(g.glyph.flame(24, 22, 3.6, 6.5, -1), g.glyph.flame(32, 19, 3.8, 7.5), g.glyph.flame(40, 22, 3.6, 6.5, 1)),
            g.solid("#fff0a0"), outline=False, bevel=False, blend="add", alpha=0.9),
    ], "glow_strength": 0.7}


ICONS = {
    2501: ("seraph", holy_light), 2502: ("seraph", blessing), 2503: ("seraph", mercy),
    2504: ("seraph", radiance), 2505: ("seraph", divine_shield), 2506: ("seraph", light_wings),
    2507: ("seraph", sacred_nova), 2508: ("seraph", renewal), 2509: ("seraph", angelic_grace),
    2510: ("seraph", resurrection), 2511: ("seraph", wellspring), 2512: ("seraph", seraphic_ascension),
    2601: ("oracle", omen_bolt), 2602: ("oracle", time_ward), 2603: ("oracle", prophecy),
    2604: ("oracle", slow_time), 2605: ("oracle", stasis), 2606: ("oracle", mind_blast),
    2607: ("oracle", temporal_shift), 2608: ("oracle", clairvoyance), 2609: ("oracle", rewind),
    2610: ("oracle", time_stop), 2611: ("oracle", prescience), 2612: ("oracle", eye_of_eternity),
    2701: ("zealot", zealous_strike), 2702: ("zealot", fervor), 2703: ("zealot", retribution),
    2704: ("zealot", holy_fire), 2705: ("zealot", martyrdom), 2706: ("zealot", crusade),
    2707: ("zealot", wrath), 2708: ("zealot", fanaticism), 2709: ("zealot", penance),
    2710: ("zealot", holy_war), 2711: ("zealot", conviction), 2712: ("zealot", burning_saint),
}
