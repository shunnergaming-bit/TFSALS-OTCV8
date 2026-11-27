# -*- coding: utf-8 -*-
"""
Ikony czarow Warriora (id 401-612) - motywy z notes/28-czary-warrior.md, kolumna "Ikona".

    python3 client/make-spell-icons.py --only warrior [--preview plik.png]

Titan: kamien i bursztyn (odrzut, glazy); Warbringer: jadeit i braz (okrzyki, odlamki, jadeitowe totemy);
Warlord: granat i zloto (sztandary, szyk, rozkazy).
"""

import math
import random

PALETTES = {
    "titan": {"dark": "#140e07", "mid": "#5c4426", "glow": "#ffc45a", "rim": "#dcc08a"},
    "warbringer": {"dark": "#03130c", "mid": "#124a34", "glow": "#4effb0", "rim": "#8ce0b8"},
    "warlord": {"dark": "#080d1a", "mid": "#24385a", "glow": "#ffd36a", "rim": "#b8c8e8"},
}

ROCK = [(0, "#f4e8d0"), (0.45, "#b69e7a"), (1, "#4a3c2c")]
DARK_ROCK = [(0, "#c8b494"), (0.5, "#7e6a50"), (1, "#30261a")]
JADE = [(0, "#e8fff2"), (0.35, "#72e4a8"), (0.7, "#1f925e"), (1, "#083c26")]
CRIMSON = [(0, "#ff9a8a"), (0.45, "#d8283a"), (1, "#5a0a14")]
STEEL_FLAG = [(0, "#eef2f8"), (0.5, "#8e9aaa"), (1, "#3a4452")]
VIOLET = [(0, "#e8b0ff"), (0.45, "#9a44e8"), (1, "#36106a")]
PARCHMENT = [(0, "#fff4d8"), (0.6, "#e2c894"), (1, "#a07c48")]
CRACK = "#1c140c"


def _rock(g, y0, y1, dark=False):
    return g.vgrad(DARK_ROCK if dark else ROCK, y0, y1)


def _jade(g, y0, y1):
    return g.vgrad(JADE, y0, y1)


def _spark(g, cx, cy, r, color="#fff0c0", alpha=0.95):
    return g.L(g.glyph.burst(cx, cy, r, r * 0.3, 4, -90), g.solid(color), outline=False, bevel=False,
               blend="add", alpha=alpha)


def _chunk(g, cx, cy, r, seed, n=8, squash=1.0):
    """Nieregularny kawal skaly (powtarzalny dla danego seed)."""
    rng = random.Random(seed)
    pts = []
    for i in range(n):
        a = math.radians(360.0 * i / n + rng.uniform(-12, 12))
        rr = r * rng.uniform(0.8, 1.05)
        pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a) * squash))
    return g.poly(*pts)


def _tri(g, cx, cy, s, deg):
    """Grot strzalki skierowany pod katem deg (0 = w prawo, 90 = w dol)."""
    a = math.radians(deg)
    ux, uy = math.cos(a), math.sin(a)
    nx, ny = -uy, ux
    return g.poly((cx + ux * s * 0.7, cy + uy * s * 0.7),
                  (cx - ux * s * 0.5 + nx * s * 0.75, cy - uy * s * 0.5 + ny * s * 0.75),
                  (cx - ux * s * 0.5 - nx * s * 0.75, cy - uy * s * 0.5 - ny * s * 0.75))


def _shard(g, cx, cy, deg, r0, r1, w):
    """Odlamek: wydluzony romb od promienia r0 do r1 wzdluz kata deg."""
    a = math.radians(deg)
    ux, uy = math.cos(a), math.sin(a)
    nx, ny = -uy, ux
    rm = r0 + (r1 - r0) * 0.38
    return g.poly((cx + ux * r0, cy + uy * r0), (cx + ux * rm + nx * w / 2, cy + uy * rm + ny * w / 2),
                  (cx + ux * r1, cy + uy * r1), (cx + ux * rm - nx * w / 2, cy + uy * rm - ny * w / 2))


# ---------------------------------------------------------------- Titan

def heavy_slam(g):
    arm = g.rrect(-4, 29, 14, 44, 3)
    palm = g.rrect(9, 19, 33, 49, 6)
    thumb = g.rrect(13, 14, 33, 24, 4.5)
    fingers = g.path(*[g.rrect(23, y - 3.5, 42, y + 3.5, 3.5) for y in (23.5, 30.5, 37.5, 44.5)])
    seams = g.path(*[g.stroke([(29, y), (41, y)], 1.0, caps=False) for y in (27, 34, 41)])
    cracks = g.path(g.glyph.crack([(13, 31), (19, 36), (16, 43)], 1.5, 0.4), g.glyph.crack([(24, 16), (29, 21)], 1.2, 0.4))
    ux, uy = 0.6, -0.8
    trail = []
    for k in (-4.5, 0.0, 4.5):
        ox, oy = 0.8 * k, 0.6 * k
        trail += g.stroke([(41 + ox, 33 + oy), (48 + ox + ux * 2, 23 + oy + uy * 2)], 2.2, taper=(0.5, 2.4))
    return [
        g.L(g.glyph.burst(44, 34, 11, 4, 9, -70), g.solid("#ffe0a0"), outline=False, bevel=False, blend="add", alpha=0.85),
        g.L(trail, g.solid("#ffc870"), outline=False, bevel=False, blend="add", alpha=0.8),
        g.L(arm, _rock(g, 28, 46, dark=True)),
        g.L(g.path(palm, thumb), _rock(g, 14, 50)),
        g.L(fingers, _rock(g, 19, 49)),
        g.L(seams, g.solid(CRACK, 0.7), outline=False, bevel=False),
        g.L(cracks, g.solid(CRACK, 0.8), outline=False, bevel=False),
        g.L(_chunk(g, 53, 14, 8.5, 4011), g.vgrad([(0, "#f0b088"), (0.5, "#a05a3a"), (1, "#40180c")], 6, 21)),
    ]


def titanic_hide(g):
    pts = g.bez((5, 41), (7, 22), (26, 15), (33, 30), n=16)
    pts += [(35, 25), (37, 19)]
    pts += [(51, 19)]
    pts += g.bez((51, 19), (56, 30), (57, 45), (47, 54), n=12)[1:]
    pts += g.bez((47, 54), (32, 59), (15, 57), (5, 51), n=12)[1:-1]
    arm = g.poly(*pts)
    fist = g.rrect(33, 3, 55, 21, 5)
    knuckles = g.path(*[g.stroke([(x, 5), (x, 11)], 1.1, caps=False) for x in (38.5, 44, 49.5)])
    plates = g.path(g.glyph.crack([(11, 30), (17, 39), (13, 50)], 1.6, 0.5),
                    g.glyph.crack([(23, 21), (26, 31), (35, 39), (46, 37)], 1.6, 0.5),
                    g.glyph.crack([(41, 47), (48, 40), (52, 27)], 1.5, 0.5),
                    g.glyph.crack([(20, 41), (30, 49)], 1.4, 0.5))
    waves = g.path(g.arc(6, 46, 7, 110, 250, 2.0), g.arc(6, 46, 12, 125, 235, 2.0))
    return [
        g.L(waves, g.solid("#ffd080"), outline=False, bevel=False, blend="add", alpha=0.8),
        g.L(arm, _rock(g, 15, 59)),
        g.L(fist, _rock(g, 3, 22)),
        g.L(knuckles, g.solid(CRACK, 0.7), outline=False, bevel=False),
        g.L(plates, g.solid(CRACK, 0.85), outline=False, bevel=False),
        g.L(g.ellipse(19, 26, 7, 3.6, -25, 20), g.solid("#ffffff", 0.3), outline=False, bevel=False),
    ]


def repelling_stomp(g):
    dx = -5
    pts = [(22 + dx, 5), (38 + dx, 5), (38 + dx, 31)]
    pts += g.bez((38 + dx, 31), (48 + dx, 31), (54 + dx, 36), (54 + dx, 42), n=10)[1:]
    pts += [(54 + dx, 45), (19 + dx, 45), (19 + dx, 38), (22 + dx, 33)]
    boot = g.poly(*pts)
    sole = g.rrect(17 + dx, 44, 56 + dx, 49, 1.5)
    cuff = g.rect(21 + dx, 5, 39 + dx, 10.5)
    straps = g.path(g.stroke([(22 + dx, 18), (38 + dx, 18)], 1.6, caps=False), g.stroke([(22 + dx, 26), (38 + dx, 26)], 1.6, caps=False))
    ring = g.ellipse(32, 52, 25, 6.5, 0, 40) + g.hole(g.ellipse(32, 52, 21.5, 4.2, 0, 40))
    arrows = g.path(_tri(g, 6, 52, 9, 180), _tri(g, 58, 52, 9, 0))
    cracks = g.path(g.glyph.crack([(16, 50), (9, 57)], 1.6, 0.5), g.glyph.crack([(48, 50), (55, 58)], 1.6, 0.5),
                    g.glyph.crack([(32, 50), (31, 60)], 1.6, 0.5))
    return [
        g.L(ring, g.solid("#ffbe50"), outline=False, bevel=False, blend="add", alpha=0.85),
        g.L(g.ellipse(32, 52, 30, 9, 0, 40), g.solid("#ff9a30"), outline=False, bevel=False, blend="add", alpha=0.25),
        g.L(cracks, g.solid("#0c0804"), outline=False, bevel=False),
        g.L(arrows, g.mat("gold", 44, 60)),
        g.L(boot, _rock(g, 5, 47)),
        g.L(sole, _rock(g, 44, 50, dark=True)),
        g.L(cuff, g.mat("bronze", 5, 11), outline=False),
        g.L(straps, g.solid(CRACK, 0.65), outline=False, bevel=False),
        g.L(g.glyph.crack([(26 + dx, 30), (30 + dx, 36), (40 + dx, 38)], 1.3, 0.4), g.solid(CRACK, 0.7), outline=False, bevel=False),
    ]


def boulder_toss(g):
    trail = g.stroke(g.bez((5, 60), (8, 38), (18, 28), (30, 26), n=16), 8, taper=(1.2, 10))
    puffs = g.path(g.circle(9, 49, 3.6), g.circle(13, 39, 3.0), g.circle(20, 32, 2.6), g.circle(6, 56, 2.4))
    boulder = _chunk(g, 41, 27, 16, 4041, n=9)
    facet = g.poly((30, 18), (40, 12), (46, 19), (37, 25))
    cracks = g.path(g.glyph.crack([(46, 19), (44, 29), (52, 36)], 1.8, 0.5), g.glyph.crack([(44, 29), (34, 34), (32, 40)], 1.6, 0.5))
    return [
        g.L(trail, g.solid("#ffd690"), outline=False, bevel=False, blend="add", alpha=0.45),
        g.L(puffs, g.solid("#d8c4a0", 0.55), outline=False, bevel=False),
        g.L(boulder, _rock(g, 11, 43)),
        g.L(facet, g.solid("#ffffff", 0.28), outline=False, bevel=False),
        g.L(cracks, g.solid(CRACK, 0.85), outline=False, bevel=False),
        g.L(g.path(_chunk(g, 56, 50, 3.4, 4042, 6), _chunk(g, 47, 56, 2.6, 4043, 6), _chunk(g, 58, 41, 2.0, 4044, 5)),
            _rock(g, 38, 59)),
    ]


def bedrock(g):
    top = g.rotate(g.rrect(15, 11, 49, 24, 3), -3, 32, 17)
    mid = g.rotate(g.rrect(8, 25, 56, 39, 3), 2, 32, 32)
    bot = g.rotate(g.rrect(11, 40, 54, 55, 3), -1.5, 32, 47)
    strata = g.path(g.stroke([(12, 32), (25, 33)], 0.9, caps=False), g.stroke([(40, 30), (53, 31)], 0.9, caps=False),
                    g.stroke([(15, 48), (26, 47)], 0.9, caps=False), g.stroke([(41, 49), (51, 48)], 0.9, caps=False),
                    g.stroke([(19, 17), (27, 17)], 0.9, caps=False))
    vein = [(30, 12), (34, 19), (28, 27), (37, 34), (30, 42), (36, 54)]
    return [
        g.L(bot, g.vgrad(DARK_ROCK, 40, 56)),
        g.L(mid, g.vgrad([(0, "#d8c8a8"), (0.5, "#9a8462"), (1, "#4e3e2a")], 25, 40)),
        g.L(top, _rock(g, 10, 25)),
        g.L(strata, g.solid(CRACK, 0.55), outline=False, bevel=False),
        g.L(g.stroke(vein, 6.5), g.solid("#ffb030"), outline=False, bevel=False, blend="add", alpha=0.5),
        g.L(g.stroke(vein, 2.6, taper=(3.0, 1.6)), g.mat("gold", 12, 54), outline=False),
    ]


def wrecking_blow(g):
    x0, y0, x1, y1 = 6, 3, 30, 26
    ang = math.degrees(math.atan2(y1 - y0, x1 - x0))
    chain = []
    for k in range(4):
        t = (k + 0.5) / 4.0
        cx, cy = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
        if k % 2 == 0:
            chain += g.glyph.chain_link(cx, cy, 5.2, 3.2, 1.6, ang)
        else:
            dx, dy = math.cos(math.radians(ang)) * 4.2, math.sin(math.radians(ang)) * 4.2
            chain += g.stroke([(cx - dx, cy - dy), (cx + dx, cy + dy)], 2.4)
    return [
        g.L(g.crescent(38, 39, 21, 110, 205, 6), g.solid("#ffd080"), outline=False, bevel=False, blend="add", alpha=0.6),
        g.L(g.crescent(38, 39, 26, 125, 190, 4), g.solid("#ffb050"), outline=False, bevel=False, blend="add", alpha=0.4),
        g.L(g.glyph.burst(53, 52, 10, 3.5, 8, -60), g.solid("#ffe6b0"), outline=False, bevel=False, blend="add", alpha=0.9),
        g.L(chain, g.mat("iron", 2, 28)),
        g.L(g.rrect(27, 21, 35, 27, 1.5), g.mat("iron", 21, 27)),
        g.L(g.circle(38, 39, 14, 48), g.radial([(0, "#d8dee6"), (0.45, "#6e7884"), (1, "#20252c")], 33, 33, 20)),
        g.L(g.ellipse(33, 33, 4.5, 3, -35, 18), g.solid("#ffffff", 0.6), outline=False, bevel=False),
    ]


def upheaval(g):
    def spike(deg, h, w, seed):
        rng = random.Random(seed)
        pts = [(32 - w / 2, 60), (32 - w * 0.3, 60 - h * 0.45), (32 - w * 0.12 + rng.uniform(-1, 1), 60 - h * 0.7),
               (32, 60 - h), (32 + w * 0.2, 60 - h * 0.6), (32 + w * 0.34, 60 - h * 0.35), (32 + w / 2, 60)]
        return g.rotate(g.poly(*pts), deg, 32, 62)
    back = g.path(spike(-52, 32, 10, 1), spike(52, 32, 10, 2))
    midl = g.path(spike(-26, 42, 12, 3), spike(26, 42, 12, 4))
    front = spike(0, 50, 14, 5)
    rubble = g.path(_chunk(g, 14, 58, 5, 4071, 6), _chunk(g, 50, 58, 5, 4072, 6), _chunk(g, 32, 60, 6, 4073, 7))
    debris = g.path(_chunk(g, 13, 14, 2.6, 4074, 5), _chunk(g, 51, 10, 2.2, 4075, 5), _chunk(g, 43, 5, 1.8, 4076, 5))
    return [
        g.L(g.ellipse(32, 60, 30, 8, 0, 32), g.solid("#ffb040"), outline=False, bevel=False, blend="add", alpha=0.55),
        g.L(back, _rock(g, 24, 62, dark=True)),
        g.L(midl, _rock(g, 16, 62)),
        g.L(front, _rock(g, 9, 62)),
        g.L(g.path(g.glyph.crack([(32, 14), (31, 30), (33, 44)], 1.4, 0.4)), g.solid(CRACK, 0.7), outline=False, bevel=False),
        g.L(rubble, _rock(g, 52, 64, dark=True)),
        g.L(debris, _rock(g, 2, 18)),
    ]


def mountain_stance(g):
    mountain = g.poly((11, 54), (24, 30), (28, 32), (33, 16), (42, 30), (45, 28), (53, 54))
    shade = g.poly((33, 16), (42, 30), (45, 28), (53, 54), (36, 54), (38, 36))
    snow = g.poly((33, 16), (38.5, 23.5), (35.5, 22.5), (33, 26), (30.5, 22), (28.5, 24.5))
    waves = []
    for r in (22, 27.5):
        waves += g.arc(32, 42, r, 150, 210, 2.6) + g.arc(32, 42, r, -30, 30, 2.6)
    return [
        g.L(waves, g.solid("#ffd080"), outline=False, bevel=False, blend="add", alpha=0.85),
        g.L(mountain, _rock(g, 16, 56)),
        g.L(shade, g.solid("#1c140a", 0.35), outline=False, bevel=False),
        g.L(snow, g.vgrad([(0, "#ffffff"), (1, "#d8e4ee")], 16, 26), outline=False),
        g.L(g.rrect(6, 53, 58, 60, 2), _rock(g, 52, 60, dark=True)),
    ]


def giants_grip(g):
    head = g.circle(32, 21, 13, 40)
    horns = g.path(g.poly((21, 13), (16, 2), (25, 9)), g.poly((43, 13), (48, 2), (39, 9)))
    eyes = g.path(g.poly((24, 17), (30, 19), (24, 21)), g.poly((40, 17), (34, 19), (40, 21)))
    fingers = g.path(*[g.rrect(x - 3.9, top, x + 3.9, 42, 3.9) for x, top in ((17, 27), (25, 23.5), (33, 23), (41, 25.5))])
    palm = g.rrect(12, 36, 47, 58, 7)
    thumb = g.stroke([(52, 54), (48, 44), (38, 38)], 8)
    knuckles = g.path(*[g.stroke([(x - 2.5, 31 + (2 if x in (17, 41) else 0)), (x + 2.5, 31 + (2 if x in (17, 41) else 0))], 1.0)
                        for x in (17, 25, 33, 41)])
    strain = g.path(g.arc(32, 21, 17, 200, 235, 2.0), g.arc(32, 21, 17, -55, -20, 2.0))
    return [
        g.L(strain, g.solid("#ff7050"), outline=False, bevel=False, blend="add", alpha=0.85),
        g.L(horns, g.mat("bone", 2, 14)),
        g.L(head, g.radial([(0, "#c05848"), (0.6, "#6a1c18"), (1, "#2a0808")], 28, 15, 18)),
        g.L(eyes, g.solid("#ffe040"), outline=False, bevel=False, blend="add", alpha=1.0),
        g.L(palm, _rock(g, 34, 60)),
        g.L(fingers, _rock(g, 22, 44)),
        g.L(thumb, _rock(g, 36, 58)),
        g.L(knuckles, g.solid(CRACK, 0.7), outline=False, bevel=False),
    ]


def avalanche(g):
    def on_slope(x):
        return 20 + 34 * x / 64.0
    slope = g.poly((-2, 19), (66, 56), (66, 66), (-2, 66))
    surface = g.stroke([(0, on_slope(0) + 1.2), (64, on_slope(64) + 1.2)], 1.4, caps=False)
    layers = [g.L(slope, _rock(g, 25, 64, dark=True)),
              g.L(surface, g.solid("#f0dcb8", 0.5), outline=False, bevel=False)]
    for i, (x, r) in enumerate(((12, 6.5), (29, 8.5), (48, 11))):
        cy = on_slope(x) - r * 0.92
        ux, uy = math.cos(math.atan2(34, 64)), math.sin(math.atan2(34, 64))
        lines = []
        for k in (-0.5, 0.4):
            sx, sy = x - ux * (r + 2) - uy * r * k, cy - uy * (r + 2) + ux * r * k
            lines += g.stroke([(sx - ux * r * 1.3, sy - uy * r * 1.3), (sx, sy)], 1.6, taper=(0.4, 1.8))
        layers.append(g.L(lines, g.solid("#ffd690"), outline=False, bevel=False, blend="add", alpha=0.8))
        layers.append(g.L(_chunk(g, x, cy, r, 4100 + i, 8), _rock(g, cy - r, cy + r)))
        layers.append(g.L(g.glyph.crack([(x - r * 0.3, cy - r * 0.6), (x + r * 0.1, cy), (x - r * 0.2, cy + r * 0.5)], 1.2, 0.4),
                          g.solid(CRACK, 0.8), outline=False, bevel=False))
    return layers


def weight_of_the_world(g):
    cx, cy, r = 32, 25, 17
    lines = []
    for dy in (-9, 0, 9):
        hw = math.sqrt(r * r - dy * dy) - 1.2
        lines += g.stroke(g.bez((cx - hw, cy + dy), (cx, cy + dy + 2.5), (cx + hw, cy + dy), n=12), 1.1, caps=False)
    lines += g.ellipse(cx, cy, 7.5, r - 0.8, 0, 32) + g.hole(g.ellipse(cx, cy, 6.3, r - 2.0, 0, 32))
    lines += g.stroke([(cx, cy - r + 1), (cx, cy + r - 1)], 1.1, caps=False)
    arrows = g.path(g.rotate(g.glyph.chevron(32, 49, 9, 20, 5), 90, 32, 49), g.rotate(g.glyph.chevron(32, 57, 9, 20, 5), 90, 32, 57))
    return [
        g.L(g.ellipse(32, 44, 22, 4, 0, 32), g.solid("#ffb040"), outline=False, bevel=False, blend="add", alpha=0.5),
        g.L(g.circle(cx, cy, r, 48), g.radial([(0, "#ffe0a8"), (0.45, "#c08a48"), (1, "#4a2a10")], cx - 6, cy - 6, 26)),
        g.L(lines, g.solid("#3a2008", 0.75), outline=False, bevel=False),
        g.L(g.ellipse(cx - 6, cy - 7, 4.5, 3, -30, 18), g.solid("#ffffff", 0.55), outline=False, bevel=False),
        g.L(arrows, g.mat("gold", 42, 62)),
    ]


def wrath_of_the_titan(g):
    def menhir(x, deg):
        body = g.poly((x, 58), (x, 30), (x + 1.5, 24), (x + 5.5, 21), (x + 9.5, 24), (x + 11, 30), (x + 11, 58))
        rune = g.path(g.stroke([(x + 5.5, 30), (x + 5.5, 48)], 1.4), g.stroke([(x + 5.5, 36), (x + 9, 32)], 1.4),
                      g.stroke([(x + 5.5, 42), (x + 2, 38)], 1.4))
        return g.rotate(body, deg, x + 11, 58), g.rotate(rune, deg, x + 11, 58)
    stones = [menhir(4, 6), menhir(19, 24), menhir(35, 52)]
    layers = [g.L(g.glyph.burst(34, 34, 30, 11, 12, -90), g.solid("#ffb040"), outline=False, bevel=False, blend="add", alpha=0.42)]
    for body, rune in stones:
        layers.append(g.L(body, _rock(g, 16, 60)))
        layers.append(g.L(rune, g.solid("#ffc858"), outline=False, bevel=False, blend="add", alpha=1.0))
    layers += [_spark(g, 22.5, 26, 6), _spark(g, 40, 32, 7), _spark(g, 56, 44, 6.5),
               g.L(g.rrect(0, 57, 64, 62, 2), _rock(g, 56, 62, dark=True))]
    return {"layers": layers, "glow_strength": 0.7}


# ---------------------------------------------------------------- Warbringer

def war_cry(g):
    bar = g.poly((26.5, 9), (37.5, 9), (34.5, 40), (29.5, 40))
    return [
        g.L(g.path(g.glyph.sound_waves(32, 30, (17, 23.5), -38, 38, 2.6), g.glyph.sound_waves(32, 30, (17, 23.5), 142, 218, 2.6)),
            g.solid("#aaffd8"), outline=False, bevel=False, blend="add", alpha=0.9),
        g.L(g.path(bar, g.circle(32, 50, 5.2, 28)), _jade(g, 9, 56)),
        g.L(g.stroke([(30, 12), (31, 36)], 1.6), g.solid("#ffffff", 0.45), outline=False, bevel=False),
    ]


def deafening_shout(g):
    star = g.star(41, 32, 19, 5.5, 4, -90)
    crack = [(46, 13), (42, 24), (45, 30), (38, 38), (41, 51)]
    shards = g.path(_shard(g, 41, 32, -35, 20, 26, 3.4), _shard(g, 41, 32, 20, 19, 25, 3.0), _shard(g, 41, 32, 60, 19, 24, 2.8))
    return [
        g.L(g.glyph.sound_waves(4, 32, (10, 16, 22), -45, 45, 2.6), g.solid("#aaffd8"), outline=False, bevel=False, blend="add", alpha=0.95),
        g.L(star, g.radial([(0, "#ffe8ff"), (0.4, "#c070ff"), (1, "#4a1488")], 41, 32, 20)),
        g.L(g.stroke(crack, 2.2, taper=(2.6, 1.0)), g.solid("#14041e"), outline=False, bevel=False),
        g.L(shards, g.solid("#d8a0ff"), outline=False),
    ]


def bellow(g):
    waves = []
    for k, r in enumerate((16, 23, 30, 37, 44)):
        waves += g.arc(8, 32, r, -27, 27, 2.0 + k * 0.45, 18)
    cone = g.poly((14, 30), (58, 10), (58, 54), (14, 34))
    upper = g.poly((2, 28), (5, 17), (18, 13), (27, 22), (18, 27.5))
    lower = g.poly((2, 36), (5, 47), (18, 51), (27, 42), (18, 36.5))
    teeth = g.path(*[g.poly((x, 25.8 - (x - 9) * 0.35), (x + 2.6, 26.4 - (x - 9) * 0.35), (x + 1.3, 30.5)) for x in (9, 13.5)],
                   *[g.poly((x, 38.2 + (x - 9) * 0.35), (x + 2.6, 37.6 + (x - 9) * 0.35), (x + 1.3, 33.5)) for x in (9, 13.5)])
    return [
        g.L(cone, g.lin([(0, "#4effb0"), (1, "#0a3a26")], 14, 32, 58, 32), outline=False, bevel=False, blend="add", alpha=0.35),
        g.L(waves, g.solid("#b0ffd8"), outline=False, bevel=False, blend="add", alpha=0.95),
        g.L(g.path(upper, lower), _jade(g, 13, 51)),
        g.L(teeth, g.mat("bone", 24, 40), outline=False),
    ]


def defiant_roar(g):
    sh = g.glyph.round_shield(27, 36, 21)
    crack = [(40, 20), (34, 28), (37, 33), (28, 39), (30, 47), (23, 54)]
    shards = g.path(_shard(g, 41, 20, -45, 5, 17, 6.0), _shard(g, 41, 20, -2, 7, 19, 5.0), _shard(g, 41, 20, -88, 7, 17, 4.6),
                    _shard(g, 41, 20, 38, 9, 18, 4.2))
    return [
        g.L(g.glyph.burst(42, 19, 17, 5, 9, -80), g.solid("#a8ffd0"), outline=False, bevel=False, blend="add", alpha=0.75),
        g.L(sh["face"], g.radial([(0, "#b8ffd8"), (0.5, "#2fa86a"), (1, "#08402a")], 21, 29, 26)),
        g.L(sh["rim"], g.mat("bronze", 14, 58)),
        g.L(sh["boss"], g.mat("bronze", 30, 42), outline=False),
        g.L(g.stroke(crack, 2.6, taper=(3.2, 0.8)), g.solid("#02140a"), outline=False, bevel=False),
        g.L(shards, _jade(g, 2, 36)),
    ]


def _jade_crystal(g, cx, by, w, h, deg):
    """Krysztal jadeitu wyrastajacy z ziemi: (bryla, jasna sciana)."""
    pts = [(cx - w / 2, by), (cx - w / 2, by - h * 0.72), (cx, by - h), (cx + w / 2, by - h * 0.72), (cx + w / 2, by)]
    face = [(cx - w / 2, by), (cx - w / 2, by - h * 0.72), (cx, by - h), (cx - w * 0.05, by)]
    return g.rotate(g.poly(*pts), deg, cx, by), g.rotate(g.poly(*face), deg, cx, by)


def jade_totem(g):
    t = g.glyph.totem(32, 15, 18, 37, faces=2)
    cap = g.poly((24.5, 15.5), (32, 3), (39.5, 15.5))
    rings = []
    for rx, ry, w in ((21, 5.5, 2.6), (28, 7.5, 2.2)):
        rings += g.ellipse(32, 55, rx, ry, 0, 40) + g.hole(g.ellipse(32, 55, rx - w, ry - w * 0.6, 0, 40))
    return [
        g.L(rings, g.solid("#ff5a3a"), outline=False, bevel=False, blend="add", alpha=0.9),
        g.L(g.rrect(19, 50, 45, 58, 2), _rock(g, 50, 58, dark=True)),
        g.L(t["pole"], _jade(g, 14, 54)),
        g.L(cap, g.vgrad([(0, "#f0fff6"), (1, "#3cba7c")], 3, 16)),
        g.L(g.poly((32, 3), (35, 12), (32, 15.5), (28, 14)), g.solid("#ffffff", 0.3), outline=False, bevel=False),
        g.L(t["eyes"], g.solid("#ff6a3a"), outline=False, bevel=False, blend="add", alpha=1.0),
        g.L(t["mouths"], g.solid("#02140a"), outline=False, bevel=False),
    ]


def totem_ward(g):
    head = g.rrect(15, 13, 49, 58, 6)
    crest = g.path(g.poly((18, 14), (20, 4), (25, 13)), g.poly((28, 13), (32, 1), (36, 13)), g.poly((39, 13), (44, 4), (46, 14)))
    brow = g.rect(15, 24, 49, 28.5)
    eyes = g.path(g.poly((19, 31), (29, 33), (19, 36.5)), g.poly((45, 31), (35, 33), (45, 36.5)))
    mouth = g.ellipse(32, 47, 8.5, 7, 0, 32)
    teeth = g.path(*[g.poly((x, 40.4), (x + 2.6, 40.4), (x + 1.3, 43.6)) for x in (26.6, 30.7, 34.8)])
    return [
        g.L(g.path(g.glyph.sound_waves(32, 46, (22.5, 28.5), -32, 32, 2.6), g.glyph.sound_waves(32, 46, (22.5, 28.5), 148, 212, 2.6)),
            g.solid("#aaffd8"), outline=False, bevel=False, blend="add", alpha=0.95),
        g.L(crest, g.vgrad([(0, "#f0fff6"), (1, "#2fa86a")], 1, 14)),
        g.L(g.path(head, g.hole(mouth)), _jade(g, 12, 60)),
        g.L(brow, g.mat("bronze", 24, 29), outline=False),
        g.L(eyes, g.solid("#e8fff2"), outline=False, bevel=False, blend="add", alpha=1.0),
        g.L(mouth, g.radial([(0, "#000000"), (1, "#0a2a18")], 32, 48, 9), outline=False, bevel=False),
        g.L(teeth, g.mat("bone", 40, 44), outline=False),
    ]


def earthbound_totem(g):
    t = g.glyph.totem(32, 11, 16, 40, faces=2)
    ground = g.poly((-2, 44), (13, 41), (25, 45), (39, 42), (51, 45), (66, 41), (66, 66), (-2, 66))
    crystals = [_jade_crystal(g, 11, 50, 7, 17, -32), _jade_crystal(g, 19, 52, 6, 12, -14),
                _jade_crystal(g, 45, 52, 6, 13, 16), _jade_crystal(g, 53, 50, 7.5, 18, 34)]
    veins = g.path(g.stroke([(26, 47), (18, 53), (8, 56)], 1.6), g.stroke([(38, 47), (46, 54), (57, 57)], 1.6),
                   g.stroke([(32, 48), (33, 58)], 1.6))
    layers = [
        g.L(t["pole"], _jade(g, 10, 52)),
        g.L(t["eyes"], g.solid("#ff6a3a"), outline=False, bevel=False, blend="add", alpha=1.0),
        g.L(t["mouths"], g.solid("#02140a"), outline=False, bevel=False),
        g.L(ground, _rock(g, 40, 64, dark=True)),
        g.L(veins, g.solid("#5effb8"), outline=False, bevel=False, blend="add", alpha=0.85),
    ]
    for body, face in crystals:
        layers.append(g.L(body, _jade(g, 32, 54)))
        layers.append(g.L(face, g.solid("#ffffff", 0.25), outline=False, bevel=False))
    return layers


def battle_hymn(g):
    body = g.path(g.rect(13, 31, 51, 52), g.ellipse(32, 52, 19, 6, 0, 36))
    top = g.ellipse(32, 31, 19, 6, 0, 36)
    rim_top = g.ellipse(32, 31, 19, 6, 0, 36) + g.hole(g.ellipse(32, 31, 16.5, 4.6, 0, 36))
    rope = []
    xs = [15, 20, 26, 32, 38, 44, 49]
    for i in range(len(xs) - 1):
        ya = 36 if i % 2 == 0 else 52
        yb = 52 if i % 2 == 0 else 36
        rope += g.stroke([(xs[i], ya + (1.5 if ya > 40 else 0)), (xs[i + 1], yb + (1.5 if yb > 40 else 0))], 1.6)
    band = g.stroke(g.bez((13, 50), (32, 60), (51, 50), n=14), 2.4, caps=False)
    sticks = g.path(g.stroke([(6, 5), (27, 28)], 3.2), g.stroke([(58, 5), (37, 28)], 3.2))
    knobs = g.path(g.circle(27.5, 28.5, 3.0, 16), g.circle(36.5, 28.5, 3.0, 16))
    return [
        g.L(g.glyph.sound_waves(32, 30, (25, 30), -60, -20, 2.0), g.solid("#aaffd8"), outline=False, bevel=False, blend="add", alpha=0.8),
        g.L(g.glyph.sound_waves(32, 30, (25, 30), 200, 240, 2.0), g.solid("#aaffd8"), outline=False, bevel=False, blend="add", alpha=0.8),
        g.L(body, g.mat("wood", 30, 58)),
        g.L(rope, g.solid("#b8ffd8"), outline=False),
        g.L(band, g.mat("bronze", 48, 58), outline=False),
        g.L(top, g.vgrad([(0, "#fff8e8"), (1, "#c8b088")], 25, 37)),
        g.L(rim_top, g.mat("bronze", 25, 37), outline=False),
        g.L(sticks, g.mat("wood", 4, 30)),
        g.L(knobs, _jade(g, 25, 32)),
    ]


def shattering_cry(g):
    parts = [_jade_crystal(g, 18, 56, 10, 26, -32), _jade_crystal(g, 46, 56, 10, 28, 28), _jade_crystal(g, 32, 56, 13, 44, 0)]
    layers = [g.L(g.glyph.sound_waves(32, 30, (27, 32), 200, 240, 2.2) + g.glyph.sound_waves(32, 30, (27, 32), -60, -20, 2.2),
                  g.solid("#aaffd8"), outline=False, bevel=False, blend="add", alpha=0.75)]
    for body, face in parts:
        layers.append(g.L(body, _jade(g, 10, 58)))
        layers.append(g.L(face, g.solid("#ffffff", 0.22), outline=False, bevel=False))
    layers += [
        g.L(g.glyph.crack([(33, 14), (30, 26), (35, 34), (31, 46)], 2.2, 0.6), g.solid("#02140a"), outline=False, bevel=False),
        g.L(g.path(_shard(g, 32, 30, -60, 16, 24, 3.6), _shard(g, 32, 30, -120, 17, 24, 3.2), _shard(g, 32, 30, -20, 18, 25, 3.0)),
            _jade(g, 6, 22)),
        g.L(g.rrect(8, 54, 56, 60, 3), _rock(g, 53, 61, dark=True)),
    ]
    return layers


def warbringers_call(g):
    def axe(dx, dy):
        a = g.glyph.axe(20 + dx, 58 + dy, 38 + dx, 10 + dy, size=1.0, side=1)
        return a
    ghosts = []
    for dx, dy, alpha in ((-16, 5, 0.22), (-8, 2.5, 0.38)):
        a = axe(dx, dy)
        ghosts.append(g.L(g.path(a["head"], a["haft"]), g.solid("#6effc0"), outline=False, bevel=False, blend="add", alpha=alpha))
    a = axe(4, 0)
    return {"layers": ghosts + [
        g.L(a["haft"], g.mat("wood", 10, 58)),
        g.L(a["head"], _jade(g, 4, 34)),
        g.L(a["edge"], g.solid("#f0fff6"), outline=False, bevel=False),
    ], "glow_strength": 0.7}


def booming_voice(g):
    pts = g.bez((25, 17), (25, 8), (39, 8), (39, 17), n=12)
    pts += g.bez((39, 17), (40, 32), (43, 40), (51, 46), n=12)[1:]
    pts += [(51, 49)]
    pts += g.bez((51, 49), (32, 53), (13, 49), n=12)[1:]
    pts += [(13, 46)]
    pts += g.bez((13, 46), (21, 40), (24, 32), (25, 17), n=12)[1:-1]
    bell = g.poly(*pts)
    bands = g.path(g.stroke(g.bez((25, 22), (32, 24), (39, 22), n=8), 1.4, caps=False),
                   g.stroke(g.bez((17, 44), (32, 48), (47, 44), n=10), 1.6, caps=False))
    return [
        g.L(g.path(g.glyph.sound_waves(32, 38, (25, 31), -30, 30, 2.4), g.glyph.sound_waves(32, 38, (25, 31), 150, 210, 2.4)),
            g.solid("#aaffd8"), outline=False, bevel=False, blend="add", alpha=0.9),
        g.L(g.ring(32, 7, 4.2, 2.2, 24), g.mat("bronze", 2, 12)),
        g.L(bell, g.lin([(0, "#ffe0a8"), (0.45, "#c88a48"), (1, "#5a3214")], 18, 10, 46, 52)),
        g.L(bands, g.solid("#3a2008", 0.7), outline=False, bevel=False),
        g.L(g.ellipse(27, 24, 2.6, 6, 10, 16), g.solid("#ffffff", 0.45), outline=False, bevel=False),
        g.L(g.circle(32, 54, 3.6, 20), _jade(g, 50, 58)),
    ]


def herald_of_war(g):
    ux, uy = math.cos(math.radians(-45)), math.sin(math.radians(-45))
    nx, ny = -uy, ux
    x0, y0 = 8, 56
    ex, ey = 33, 31
    rx, ry = 46, 18

    def P(x, y, along, side):
        return (x + ux * along + nx * side, y + uy * along + ny * side)
    tube = g.stroke([(x0, y0), (ex, ey)], 4.4)
    flare = g.bez(P(ex, ey, 0, 2.3), P(ex, ey, 9, 2.8), P(rx, ry, 0, 12), n=12)
    flare += g.bez(P(rx, ry, 0, 12), P(rx, ry, 2.5, 0), P(rx, ry, 0, -12), n=10)[1:]
    flare += g.bez(P(rx, ry, 0, -12), P(ex, ey, 9, -2.8), P(ex, ey, 0, -2.3), n=12)[1:]
    mouth = g.ellipse(rx + ux * 0.6, ry + uy * 0.6, 10.5, 2.8, 45, 28)
    bands = g.path(g.stroke([P(17, 47, 0, -3.2), P(17, 47, 0, 3.2)], 2.2, caps=False),
                   g.stroke([P(27, 37, 0, -3.2), P(27, 37, 0, 3.2)], 2.2, caps=False))
    tassel = g.path(g.stroke([(22, 42), (23, 50)], 1.4), g.poly((20, 49), (26, 49), (27.5, 59), (18.5, 59)))
    waves = []
    for r in (8, 14):
        waves += g.arc(rx + ux * 2, ry + uy * 2, r, -95, 5, 2.4)
    return {"layers": [
        g.L(g.glyph.burst(rx, ry, 21, 7, 10, -80), g.solid("#7affc0"), outline=False, bevel=False, blend="add", alpha=0.35),
        g.L(waves, g.solid("#ccffe4"), outline=False, bevel=False, blend="add", alpha=0.95),
        g.L(tassel, _jade(g, 40, 60)),
        g.L(g.path(tube, g.poly(*flare)), g.mat("gold", 6, 58)),
        g.L(mouth, g.radial([(0, "#1a0c02"), (1, "#5a3a10")], rx, ry, 11), outline=False, bevel=False),
        g.L(bands, g.solid("#7a4a10"), outline=False, bevel=False),
        g.L(g.circle(x0, y0, 3.4, 18), g.mat("gold", 51, 59)),
    ], "glow_strength": 0.7}


# ---------------------------------------------------------------- Warlord

def _banner(g, px, top, bottom, fw, fh, notch=8):
    """Choragiew: drzewce w x = px od top do bottom, plachta na prawo od drzewca."""
    fx0, fy0 = px + 1.6, top + 3
    flag = g.bez((fx0, fy0), (fx0 + fw * 0.5, fy0 - 2.5), (fx0 + fw, fy0 + 1), n=10)
    flag += [(fx0 + fw, fy0 + fh), (fx0 + fw * 0.5, fy0 + fh - notch), (fx0, fy0 + fh)]
    folds = g.path(g.stroke([(fx0 + fw * 0.33, fy0 + 3), (fx0 + fw * 0.31, fy0 + fh - notch * 0.6)], 1.6, caps=False),
                   g.stroke([(fx0 + fw * 0.7, fy0 + 3), (fx0 + fw * 0.72, fy0 + fh - notch * 0.4)], 1.6, caps=False))
    return {
        "pole": g.stroke([(px, top), (px, bottom)], 3.2),
        "tip": g.poly((px, top - 8), (px + 3.2, top - 1), (px, top + 1), (px - 3.2, top - 1)),
        "flag": g.poly(*flag),
        "folds": folds,
        "bar": g.stroke([(px - 1, fy0 - 0.5), (fx0 + fw + 1.5, fy0 + 0.5)], 2.2),
        "center": (fx0 + fw / 2.0, fy0 + fh * 0.42),
    }


def _banner_layers(g, b, cloth, top, bottom):
    return [
        g.L(b["pole"], g.mat("wood", top, bottom)),
        g.L(b["flag"], cloth),
        g.L(b["folds"], g.solid("#000000", 0.18), outline=False, bevel=False),
        g.L(b["bar"], g.mat("gold", top, top + 8), outline=False),
        g.L(b["tip"], g.mat("gold", top - 8, top + 2)),
    ]


def _crossed_swords(g, cx, cy, s):
    blades = g.path(g.stroke([(cx - s, cy - s), (cx + s, cy + s)], 2.4), g.stroke([(cx + s, cy - s), (cx - s, cy + s)], 2.4))
    guards = g.path(g.stroke([(cx + s * 0.35, cy + s * 0.95), (cx + s * 0.95, cy + s * 0.35)], 2.0),
                    g.stroke([(cx - s * 0.35, cy + s * 0.95), (cx - s * 0.95, cy + s * 0.35)], 2.0))
    return blades, guards


def command_strike(g):
    s = g.glyph.sword(10, 54, 50, 12, blade=7, grip=10, guard=17)
    chevrons = g.path(*[g.rotate(g.glyph.chevron(49, y, 8, 18, 4.2), -90, 49, y) for y in (38, 45.5, 53)])
    return [
        _spark(g, 51, 11, 7, "#fff4c8"),
        g.L(s["blade"], g.mat("steel", 12, 46)),
        g.L(s["fuller"], g.solid("#5a6878", 0.8), outline=False, bevel=False),
        g.L(s["grip"], g.mat("leather", 42, 56)),
        g.L(s["guard"], g.mat("gold", 38, 50)),
        g.L(s["pommel"], g.mat("gold", 51, 57)),
        g.L(chevrons, g.mat("gold", 33, 58)),
    ]


def war_banner(g):
    b = _banner(g, 17, 9, 61, 36, 38)
    cx, cy = b["center"]
    blades, guards = _crossed_swords(g, cx, cy, 7)
    return _banner_layers(g, b, g.vgrad(CRIMSON, 10, 50), 9, 61) + [
        g.L(blades, g.mat("steel", cy - 8, cy + 8), outline=False),
        g.L(guards, g.mat("gold", cy, cy + 8), outline=False),
    ]


def shield_wall(g):
    layers = []
    for cx, cy, r in ((17, 37, 13.5), (47, 37, 13.5), (32, 34, 16)):
        sh = g.glyph.round_shield(cx, cy, r)
        layers += [
            g.L(sh["face"], g.radial([(0, "#8ab0e8"), (0.6, "#2c4c88"), (1, "#101c3a")], cx - 4, cy - 5, r * 1.4)),
            g.L(sh["rim"], g.mat("iron", cy - r, cy + r)),
            g.L(sh["boss"], g.mat("gold", cy - r * 0.3, cy + r * 0.3), outline=False),
        ]
    layers.append(g.L(g.path(g.stroke([(32, 21), (32, 29)], 2.0), g.stroke([(32, 39), (32, 47)], 2.0),
                             g.stroke([(19, 34), (27, 34)], 2.0), g.stroke([(37, 34), (45, 34)], 2.0)),
                      g.mat("gold", 20, 48), outline=False))
    return layers


def flank_attack(g):
    left = g.glyph.sword(5, 59, 27, 35, blade=7, grip=10, guard=16)
    right = g.glyph.sword(59, 59, 37, 35, blade=7, grip=10, guard=16)
    layers = [
        g.L(g.ring(32, 24, 9.5, 6.5), g.solid("#ff5040"), outline=False, bevel=False, blend="add", alpha=0.95),
        g.L(g.circle(32, 24, 3.2, 16), g.solid("#ff8070"), outline=False, bevel=False, blend="add", alpha=1.0),
        g.L(g.path(g.arc(32, 24, 17, 195, 250, 2.4), g.arc(32, 24, 17, -70, -15, 2.4)), g.solid("#ffd36a"), outline=False,
            bevel=False, blend="add", alpha=0.85),
    ]
    for s in (left, right):
        layers += [
            g.L(s["blade"], g.mat("steel", 30, 52)),
            g.L(s["grip"], g.mat("leather", 46, 60)),
            g.L(s["guard"], g.mat("gold", 40, 56)),
            g.L(s["pommel"], g.mat("gold", 55, 62)),
        ]
    return layers


def iron_banner(g):
    b = _banner(g, 17, 9, 61, 36, 38)
    cx, cy = b["center"]
    shield = g.glyph.heater_shield(cx, cy, 15, 18)
    return _banner_layers(g, b, g.vgrad(STEEL_FLAG, 10, 50), 9, 61) + [
        g.L(shield, g.lin([(0, "#3a5a9a"), (1, "#101c3a")], 0, cy - 9, 0, cy + 9)),
        g.L(g.path(g.stroke([(cx, cy - 7), (cx, cy + 6)], 1.8), g.stroke([(cx - 5, cy - 2), (cx + 5, cy - 2)], 1.8)),
            g.mat("gold", cy - 8, cy + 6), outline=False),
    ]


def battle_orders(g):
    paper = g.rect(13, 18, 51, 44)
    rolls = g.path(g.rrect(8, 15, 16, 47, 3.5), g.rrect(48, 15, 56, 47, 3.5))
    text = g.path(*[g.stroke([(20, y), (20 + w, y)], 1.4) for y, w in ((24, 22), (29, 24), (34, 17), (39, 10))])
    seal = g.circle(39, 44, 6.8, 28)
    ribbons = g.path(g.poly((35, 47), (38.5, 48), (36, 58), (33.5, 55.5)), g.poly((43, 47), (39.5, 48), (42, 58), (44.5, 55.5)))
    return [
        g.L(paper, g.vgrad(PARCHMENT, 18, 44)),
        g.L(text, g.solid("#5a3a1a", 0.8), outline=False, bevel=False),
        g.L(rolls, g.lin([(0, "#fff0cc"), (0.5, "#d8b87c"), (1, "#7a5228")], 8, 0, 16, 0)),
        g.L(ribbons, g.vgrad(CRIMSON, 46, 58)),
        g.L(seal, g.radial([(0, "#ff8a7a"), (0.55, "#b01828"), (1, "#4a0610")], 37, 42, 9)),
        g.L(g.star(39, 44, 3.6, 1.6, 5, -90), g.solid("#4a0610", 0.8), outline=False, bevel=False),
    ]


def phalanx(g):
    spears, tips = [], []
    for x0, y0 in ((6, 46), (19, 46), (32, 46)):
        x1, y1 = x0 + 24, y0 - 38
        spears += g.stroke([(x0, y0), (x1, y1)], 2.6)
        ux, uy = (x1 - x0) / math.hypot(x1 - x0, y1 - y0), (y1 - y0) / math.hypot(x1 - x0, y1 - y0)
        nx, ny = -uy, ux
        tips += g.poly((x1 + ux * 8, y1 + uy * 8), (x1 + nx * 3, y1 + ny * 3), (x1 - ux * 1.5, y1 - uy * 1.5), (x1 - nx * 3, y1 - ny * 3))
    layers = [
        g.L(spears, g.mat("wood", 6, 46)),
        g.L(tips, g.mat("steel", 2, 14)),
    ]
    for x in (3, 23, 43):
        layers += [
            g.L(g.rrect(x, 33, x + 19, 61, 4), g.lin([(0, "#9ab8f0"), (0.5, "#2e4e8e"), (1, "#101c3a")], x, 33, x + 19, 61)),
            g.L(g.rrect(x + 1.6, 34.6, x + 17.4, 59.4, 3) + g.hole(g.rrect(x + 3, 36, x + 16, 58, 2.4)), g.mat("gold", 33, 61),
                outline=False),
            g.L(g.circle(x + 9.5, 47, 2.8, 16), g.mat("gold", 44, 50), outline=False),
        ]
    return layers


def dread_banner(g):
    b = _banner(g, 17, 9, 61, 36, 38)
    cx, cy = b["center"]
    s = g.glyph.skull(cx, cy - 1, 0.55)
    return _banner_layers(g, b, g.vgrad(VIOLET, 10, 50), 9, 61) + [
        g.L(g.path(s["skull"], g.hole(s["holes"])), g.mat("bone", cy - 10, cy + 9)),
        g.L(s["holes"], g.solid("#c070ff"), outline=False, bevel=False, blend="add", alpha=0.7),
    ]


def tactical_retreat(g):
    arc = g.arc(32, 31, 14, 0, -180, 7, 28, caps=False)
    stem = g.stroke([(46, 31), (46, 45)], 7, caps=False)
    head = _tri(g, 18, 37, 15, 90)
    dust = g.glyph.speed_lines(36, 60, (50, 55, 60), 1.8)
    return [
        g.L(dust, g.solid("#c8d8f0"), outline=False, bevel=False, blend="add", alpha=0.7),
        g.L(g.path(arc, stem, head), g.lin([(0, "#fff6d0"), (0.5, "#f2c452"), (1, "#8a5a14")], 10, 14, 50, 50)),
        g.L(g.arc(32, 31, 14, -20, -160, 1.6, 20, caps=False), g.solid("#ffffff", 0.5), outline=False, bevel=False),
    ]


def warlords_charge(g):
    x0, y0, x1, y1 = 5, 61, 54, 10
    length = math.hypot(x1 - x0, y1 - y0)
    ux, uy = (x1 - x0) / length, (y1 - y0) / length
    nx, ny = -uy, ux
    lance = g.stroke([(x0, y0), (x1, y1)], 4.6, taper=(5.2, 2.0))
    tip = g.poly((x1 + ux * 7, y1 + uy * 7), (x1 + nx * 2.6, y1 + ny * 2.6), (x1 - ux * 1.5, y1 - uy * 1.5), (x1 - nx * 2.6, y1 - ny * 2.6))
    px, py = x0 + ux * 11, y0 + uy * 11
    qx, qy = x0 + ux * 21, y0 + uy * 21
    vamplate = g.poly((px + nx * 7.5, py + ny * 7.5), (qx + nx * 2.6, qy + ny * 2.6), (qx - nx * 2.6, qy - ny * 2.6),
                      (px - nx * 7.5, py - ny * 7.5))
    pennant = g.poly((44, 21), (50, 15), (30, 7), (36, 14), (27, 20))
    speed = []
    for off in (-10, 0, 10):
        ox, oy = nx * off, ny * off
        speed += g.stroke([(22 + ox, 40 + oy), (34 + ox, 27.5 + oy)], 1.6, taper=(0.3, 1.8))
    return [
        g.L(speed, g.solid("#c8d8f0"), outline=False, bevel=False, blend="add", alpha=0.8),
        g.L(lance, g.mat("wood", 8, 60)),
        g.L(tip, g.mat("steel", 2, 13)),
        g.L(pennant, g.vgrad(CRIMSON, 6, 21)),
        g.L(g.stroke([(36, 14), (44, 18)], 1.2), g.solid("#ffd36a", 0.7), outline=False, bevel=False),
        g.L(vamplate, g.mat("gold", 38, 60)),
    ]


def standard_bearer(g):
    pole = g.stroke([(24, 6), (24, 62)], 3.4)
    tip = g.poly((24, -1), (27.4, 6), (24, 8), (20.6, 6))
    top = g.bez((25.6, 9), (38, 4), (48, 14), (60, 9), n=14)
    bottom = g.bez((60, 28), (48, 32), (38, 24), (25.6, 30), n=14)
    pennon = g.poly(*(top + [(52, 18.5)] + bottom))
    stripe = g.stroke(g.bez((26, 19.5), (38, 14), (46, 22), (54, 18.5), n=14), 2.4, caps=False)
    palm = g.rrect(13, 38, 30, 56, 5)
    knuckles = g.path(*[g.rrect(24, y, 36, y + 4.6, 2.3) for y in (38.5, 43, 47.5, 52)])
    thumb = g.rrect(15, 34, 29, 40, 3)
    cuff = g.rrect(12, 55, 31, 63, 2)
    seams = g.path(*[g.stroke([(29, y), (35, y)], 1.0, caps=False) for y in (43, 47.5, 52)])
    return [
        g.L(pole, g.mat("wood", 6, 62)),
        g.L(tip, g.mat("gold", -1, 9)),
        g.L(pennon, g.vgrad([(0, "#9ac0ff"), (0.5, "#2c5ab8"), (1, "#0e1e4a")], 4, 32)),
        g.L(stripe, g.mat("gold", 12, 24), outline=False),
        g.L(cuff, g.mat("iron", 55, 63)),
        g.L(g.path(palm, thumb), g.mat("steel", 34, 57)),
        g.L(knuckles, g.mat("steel", 37, 57)),
        g.L(seams, g.solid("#2a3442", 0.8), outline=False, bevel=False),
        g.L(g.path(g.circle(16.5, 47, 1.3, 10), g.circle(16.5, 52, 1.3, 10)), g.mat("gold", 45, 54), outline=False),
    ]


def supreme_commander(g):
    b = _banner(g, 13, 10, 61, 42, 42, notch=9)
    cx, cy = b["center"]
    crown = g.poly((cx - 11, cy + 7), (cx - 11, cy - 6), (cx - 5.5, cy), (cx, cy - 10), (cx + 5.5, cy), (cx + 11, cy - 6), (cx + 11, cy + 7))
    gems = g.path(g.circle(cx - 11, cy - 6.5, 1.8, 12), g.circle(cx, cy - 10.5, 2.0, 12), g.circle(cx + 11, cy - 6.5, 1.8, 12))
    cloth = g.vgrad([(0, "#fff8d8"), (0.4, "#f2c452"), (0.75, "#b07a1c"), (1, "#5a3a08")], 12, 56)
    return {"layers": [
        g.L(g.glyph.burst(cx, cy, 30, 12, 12, -90), g.solid("#ffd36a"), outline=False, bevel=False, blend="add", alpha=0.4),
    ] + _banner_layers(g, b, cloth, 10, 61) + [
        g.L(crown, g.vgrad(CRIMSON, cy - 10, cy + 7)),
        g.L(g.rect(cx - 11, cy + 3, cx + 11, cy + 7), g.mat("gold", cy + 2, cy + 8), outline=False),
        g.L(gems, g.solid("#ffffff"), outline=False, bevel=False, blend="add", alpha=0.9),
    ], "glow_strength": 0.75}


ICONS = {
    401: ("titan", heavy_slam), 402: ("titan", titanic_hide), 403: ("titan", repelling_stomp),
    404: ("titan", boulder_toss), 405: ("titan", bedrock), 406: ("titan", wrecking_blow),
    407: ("titan", upheaval), 408: ("titan", mountain_stance), 409: ("titan", giants_grip),
    410: ("titan", avalanche), 411: ("titan", weight_of_the_world), 412: ("titan", wrath_of_the_titan),
    501: ("warbringer", war_cry), 502: ("warbringer", jade_totem), 503: ("warbringer", deafening_shout),
    504: ("warbringer", bellow), 505: ("warbringer", totem_ward), 506: ("warbringer", defiant_roar),
    507: ("warbringer", earthbound_totem), 508: ("warbringer", battle_hymn), 509: ("warbringer", shattering_cry),
    510: ("warbringer", warbringers_call), 511: ("warbringer", booming_voice), 512: ("warbringer", herald_of_war),
    601: ("warlord", command_strike), 602: ("warlord", war_banner), 603: ("warlord", shield_wall),
    604: ("warlord", flank_attack), 605: ("warlord", iron_banner), 606: ("warlord", battle_orders),
    607: ("warlord", phalanx), 608: ("warlord", dread_banner), 609: ("warlord", tactical_retreat),
    610: ("warlord", warlords_charge), 611: ("warlord", standard_bearer), 612: ("warlord", supreme_commander),
}
