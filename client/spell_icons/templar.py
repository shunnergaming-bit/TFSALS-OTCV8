# -*- coding: utf-8 -*-
"""
Ikony czarow Templara (id 2201-2412) - motywy z notes/28-czary-templar.md, kolumna "Ikona".

    python3 client/make-spell-icons.py --only templar [--preview plik.png]

Inquisitor: zloto sadu na ciemnym ochrowym tle; Hierophant: fiolet many i zlote sigile;
Guardian: morska zielen aur, stal tarcz.
"""

import math

PALETTES = {
    "inquisitor": {"dark": "#140d03", "mid": "#5e4410", "glow": "#ffd860", "rim": "#e8cc80"},
    "hierophant": {"dark": "#0c0820", "mid": "#3a2a72", "glow": "#b99cff", "rim": "#c8b8f0"},
    "guardian": {"dark": "#031418", "mid": "#145058", "glow": "#7ff0e0", "rim": "#a8e0d8"},
}


# ---------------------------------------------------------------- wspolne ksztalty

def _holy(g, y0, y1, alpha=1.0):
    """Swiatlo: biel przechodzaca w zloto."""
    return g.vgrad([(0, "#ffffff"), (0.45, "#fff0b0"), (1, "#d89a2a")], y0, y1, alpha)


def _mana(g, y0, y1, alpha=1.0):
    return g.vgrad([(0, "#f4eeff"), (0.35, "#c0a8ff"), (0.7, "#7048e8"), (1, "#2a1270")], y0, y1, alpha)


def _teal(g, y0, y1, alpha=1.0):
    return g.vgrad([(0, "#f4fffc"), (0.45, "#a8ece2"), (1, "#2a7a74")], y0, y1, alpha)


def _spark(g, cx, cy, r, color="#fff4c8", alpha=0.95):
    return g.L(g.glyph.burst(cx, cy, r, r * 0.3, 4, -90), g.solid(color), outline=False, bevel=False,
               blend="add", alpha=alpha)


def _cross(g, cx, cy, arm, inner, outer):
    """Krzyz templariuszy (pattee): ramiona rozszerzaja sie od srodka (inner) do konca (outer)."""
    a, b, L = inner, outer, arm
    return g.poly((cx - a, cy - a), (cx - b, cy - L), (cx + b, cy - L), (cx + a, cy - a), (cx + L, cy - b),
                  (cx + L, cy + b), (cx + a, cy + a), (cx + b, cy + L), (cx - b, cy + L), (cx - a, cy + a),
                  (cx - L, cy + b), (cx - L, cy - b))


def _bust(g, cx, cy, r):
    """Popiersie: glowa (cx, cy, r) i barki pod nia."""
    shoulders = g.bez((cx - 2.15 * r, cy + 3.5 * r), (cx - 2.1 * r, cy + 1.25 * r), (cx + 2.1 * r, cy + 1.25 * r),
                      (cx + 2.15 * r, cy + 3.5 * r), n=18)
    return g.path(g.circle(cx, cy, r, 28), g.poly(*shoulders))


def _bowl(g, cx, cy, rx, ry):
    """Dolna polowa elipsy (szalka, misa)."""
    return g.poly(*[(cx + rx * math.cos(math.pi * i / 16.0), cy + ry * math.sin(math.pi * i / 16.0)) for i in range(17)])


def _ground_ring(g, cx, cy, rx, ry, t):
    return g.ellipse(cx, cy, rx, ry, 0, 40) + g.hole(g.ellipse(cx, cy, rx - t, ry - t * ry / rx, 0, 40))


def _rays(g, cx, cy, r0, r1, n, w, a0=-90.0):
    out = []
    for k in range(n):
        a = math.radians(a0 + 360.0 * k / n)
        out += g.stroke([(cx + r0 * math.cos(a), cy + r0 * math.sin(a)), (cx + r1 * math.cos(a), cy + r1 * math.sin(a))],
                        w, taper=(w, w * 0.25))
    return out


def _steel_shield(g, cx, cy, w, h, rot=0.0):
    """Tarcza heater ze stalowa obwodka i wnetrzem: (obwodka, wnetrze)."""
    outer = g.glyph.heater_shield(cx, cy, w, h)
    inner = g.glyph.heater_shield(cx, cy - h * 0.015, w * 0.78, h * 0.79)
    if rot:
        outer, inner = g.rotate(outer, rot, cx, cy), g.rotate(inner, rot, cx, cy)
    return outer, inner


# ---------------------------------------------------------------- Inquisitor

def smite(g):
    hx, hy = 25, 33
    return [
        g.L(_ground_ring(g, 19, 54, 17, 5.2, 3.2), _holy(g, 48, 60), outline=False, bevel=False, blend="add", alpha=0.95),
        g.L(g.glyph.burst(19, 49, 15, 4.5, 8, -80), g.solid("#fff0b8"), outline=False, bevel=False, blend="add", alpha=0.9),
        g.L(g.stroke([(55, 5), (hx + 5, hy - 5)], 4.4), g.mat("bronze", 4, 34)),
        g.L(g.stroke([(47.5, 12.5), (43, 17)], 5.6, caps=False), g.mat("gold", 10, 20), outline=False),
        g.L(g.star(hx, hy, 14, 9, 8, -90 + 22.5), g.mat("steel", 19, 47)),
        g.L(g.circle(hx, hy, 8.4, 32), g.mat("gold", 25, 42), outline=False),
        g.L(g.circle(55, 5, 3.2, 16), g.mat("gold", 2, 9)),
    ]


def holy_armor(g):
    pts = [(19, 5), (37, 5), (37, 30)] + g.bez((37, 30), (46, 31), (55, 36), (56, 44), n=10)[1:] + [(56, 47), (14, 47),
                                                                                                    (13, 41), (19, 34)]
    plates = g.path(g.stroke(g.bez((19, 22), (28, 24.5), (37, 22), n=8), 1.4, caps=False),
                    g.stroke(g.bez((19, 29), (28, 31.5), (37, 29), n=8), 1.4, caps=False),
                    g.stroke(g.bez((38, 37), (45, 37), (52, 41), n=8), 1.3))
    steps = []
    for x, y in ((7, 55), (21, 59), (37, 56), (51, 59)):
        steps += g.ellipse(x, y, 4.6, 1.9, 0, 16) + g.ellipse(x - 5.5, y, 1.7, 1.5, 0, 12)
    return [
        g.L(g.ellipse(30, 55, 30, 6.5, 0, 32), g.solid("#ffc840"), outline=False, bevel=False, blend="add", alpha=0.4),
        g.L(steps, g.solid("#fff4c0"), outline=False, bevel=False, blend="add", alpha=0.95),
        g.L(g.poly(*pts), g.mat("steel", 5, 47)),
        g.L(plates, g.solid("#3a4250", 0.85), outline=False, bevel=False),
        g.L(_cross(g, 28, 13.5, 5.8, 1.6, 3.4), g.mat("gold", 8, 20), outline=False),
    ]


def judgment(g):
    left, right = (13, 23), (51, 16)
    chains = g.path(g.stroke([left, (6, 40)], 1.1), g.stroke([left, (20, 40)], 1.1),
                    g.stroke([right, (44, 33)], 1.1), g.stroke([right, (58, 33)], 1.1))
    pans = g.path(_bowl(g, 13, 40, 8, 5.5), _bowl(g, 51, 33, 8, 5.5))
    return [
        g.L(chains, g.mat("gold", 14, 40)),
        g.L(g.stroke([(32, 12), (32, 52)], 3.8), g.mat("gold", 10, 52)),
        g.L(g.poly((21, 59), (43, 59), (37, 51), (27, 51)), g.mat("gold", 50, 60)),
        g.L(g.stroke([left, right], 3.2), g.mat("gold", 14, 24)),
        g.L(g.circle(32, 10, 3.8, 20), g.mat("gold", 6, 14)),
        g.L(pans, g.mat("gold", 38, 47)),
        g.L(g.circle(13, 37.5, 3.6, 20), g.solid("#fffbe0"), outline=False, bevel=False, blend="add", alpha=1.0),
        _spark(g, 13, 37.5, 7, "#fff0a0", 0.9),
    ]


def verdict(g):
    h = g.glyph.hammer(55, 12, 25, 36, head_w=25, head_h=12.5)
    return [
        g.L(g.glyph.sound_waves(31, 50, (10, 16, 22), -40, 30, 2.6), g.solid("#fff0b8"), outline=False, bevel=False,
            blend="add", alpha=0.9),
        g.L(g.rrect(5, 49, 29, 57, 2.5), g.mat("wood", 48, 58)),
        g.L(h["haft"], g.mat("wood", 10, 40)),
        g.L(h["head"], g.mat("wood", 24, 50)),
        g.L(h["bands"], g.mat("gold", 24, 50), outline=False),
    ]


def hallowed_ground(g):
    tile = g.poly((32, 33), (59, 46), (32, 59), (5, 46))
    inner = [(32, 37.5), (50.5, 46), (32, 54.5), (13.5, 46)]
    rise = g.path(g.stroke([(15, 44), (15, 30)], 2.4, taper=(2.6, 0.4)), g.stroke([(49, 44), (49, 27)], 2.4, taper=(2.6, 0.4)),
                  g.stroke([(41, 52), (41, 40)], 2.0, taper=(2.2, 0.4)))
    return [
        g.L(tile, g.lin([(0, "#fff0b0"), (0.5, "#d8a838"), (1, "#6a4a10")], 5, 33, 59, 59)),
        g.L(g.stroke(inner + [inner[0]], 1.3), g.solid("#fff8e0", 0.7), outline=False, bevel=False),
        g.L(rise, g.solid("#fff4c0"), outline=False, bevel=False, blend="add", alpha=0.85),
        g.L(g.glyph.heart(32, 22, 0.78), g.mat("red", 10, 34)),
        g.L(g.ellipse(27, 17.5, 2.6, 1.8, -35, 16), g.solid("#ffffff", 0.7), outline=False, bevel=False),
        _spark(g, 12, 22, 4.5), _spark(g, 53, 16, 4),
    ]


def consecrate(g):
    beams = []
    for x, y, h, w in ((12, 44, 22, 6.5), (32, 36, 30, 8), (52, 44, 22, 6.5)):
        beams += g.stroke([(x, y), (x, y - h)], w, taper=(w, w * 0.3))
    return [
        g.L(g.ellipse(32, 45, 23, 10, 0, 40), g.solid("#ffd860"), outline=False, bevel=False, blend="add", alpha=0.4),
        g.L(beams, g.solid("#fff0b8"), outline=False, bevel=False, blend="add", alpha=0.45),
        g.L(_ground_ring(g, 32, 45, 29, 13, 4.4), g.mat("gold", 32, 58)),
        g.L(g.scale(_cross(g, 32, 45, 13, 2.8, 6.0), 1.0, 0.62, 32, 45), g.mat("gold", 36, 54)),
        _spark(g, 32, 9, 5), _spark(g, 12, 18, 3.5), _spark(g, 52, 18, 3.5),
    ]


def condemn(g):
    lines = g.path(*[g.stroke([(19, y), (x, y)], 1.5, caps=False) for y, x in ((23, 44), (28, 41), (33, 44), (38, 30))])
    tails = g.path(g.poly((35, 47), (30, 61), (34.5, 58.5), (38.5, 49)), g.poly((45, 47), (50, 61), (45.5, 58.5), (41.5, 49)))
    return [
        g.L(g.rect(14, 13, 50, 49), g.mat("bone", 13, 49)),
        g.L(lines, g.solid("#6a4a24", 0.75), outline=False, bevel=False),
        g.L(g.path(g.rrect(10, 7, 54, 16, 4.5), g.rrect(10, 45, 54, 54, 4.5)), g.lin([(0, "#fff8e0"), (1, "#a08a60")], 0, 7, 0, 54)),
        g.L(g.path(g.ellipse(10.5, 11.5, 2.2, 4.5, 0, 16), g.ellipse(10.5, 49.5, 2.2, 4.5, 0, 16)), g.solid("#5a4426"),
            outline=False, bevel=False),
        g.L(tails, g.mat("red", 47, 61)),
        g.L(g.circle(40, 45, 7.6, 28), g.radial([(0, "#ff8a7a"), (0.55, "#c81818"), (1, "#5a0606")], 38, 43, 10)),
        g.L(_cross(g, 40, 45, 4.2, 1.0, 2.0), g.solid("#5a0606", 0.9), outline=False, bevel=False),
    ]


def absolution(g):
    chains = g.path(g.stroke([(32, 4), (22, 21)], 1.2), g.stroke([(32, 4), (32, 15)], 1.2), g.stroke([(32, 4), (42, 21)], 1.2))
    lid = g.poly(*(g.bez((20, 26), (20, 15), (44, 15), (44, 26), n=16)))
    holes = g.path(*[g.circle(x, y, 1.5, 12) for x, y in ((25, 34), (32, 32), (39, 34), (28.5, 40), (35.5, 40))])
    smoke = g.path(*[g.circle(x, y, r, 20) for x, y, r in ((44, 20, 3.6), (48, 14, 4.4), (45, 7, 3.8), (52, 5, 3.0),
                                                          (19, 21, 3.0), (15, 15, 3.6), (19, 9, 2.8))])
    return [
        g.L(smoke, g.solid("#f4eedc", 0.42), outline=False, bevel=False),
        g.L(chains, g.mat("gold", 2, 22)),
        g.L(g.circle(32, 4, 2.4, 14), g.mat("gold", 1, 7)),
        g.L(g.path(g.circle(32, 37, 12.5, 40), g.poly((26, 47), (38, 47), (40, 54), (24, 54))), g.mat("gold", 24, 54)),
        g.L(lid, g.mat("gold", 14, 27)),
        g.L(g.rect(19, 25, 45, 28.5), g.mat("bronze", 24, 29), outline=False),
        g.L(g.circle(32, 14, 2.4, 14), g.mat("gold", 11, 17)),
        g.L(holes, g.solid("#fff2b0"), outline=False, bevel=False, blend="add", alpha=1.0),
    ]


def scourge(g):
    base = (23, 41)
    thongs, knots = [], []
    for ctrl in (((34, 24), (46, 14), (57, 9)), ((38, 33), (50, 27), (60, 29)), ((36, 45), (46, 51), (57, 54))):
        pts = g.bez(base, *ctrl, n=16)
        thongs += g.stroke(pts, 4.2, taper=(4.8, 2.8))
        for i in (9, 16):
            x, y = pts[i]
            knots += g.star(x, y, 5.0, 2.1, 4, 0)
    return [
        g.L(thongs, g.solid("#ffd860"), outline=False, bevel=False, blend="add", alpha=0.45),
        g.L(thongs, _holy(g, 8, 56)),
        g.L(knots, g.mat("gold", 8, 58)),
        g.L(g.stroke([(8, 58), (22, 42)], 6.4), g.mat("leather", 40, 60)),
        g.L(g.stroke([(18.5, 38.5), (26, 45.5)], 3.6), g.mat("gold", 38, 46)),
        g.L(g.circle(8, 58, 3.2, 16), g.mat("gold", 55, 61)),
    ]


def inquisition(g):
    right = g.bez((32, 3), (47, 11), (50, 30), (54, 46), n=16)
    right += g.bez((54, 46), (58, 52), (61, 57), (62, 63), n=8)[1:]
    pts = right + [(2, 63)] + [(64 - x, y) for x, y in reversed(right)][1:-1]
    folds = g.path(g.arc(32, 34, 14.8, 200, 340, 1.6), g.stroke(g.bez((19, 46), (16, 54), (14, 62), n=8), 1.4),
                   g.stroke(g.bez((45, 46), (48, 54), (50, 62), n=8), 1.4))
    eyes = g.path(g.ellipse(27, 34, 3.4, 1.5, -12, 16), g.ellipse(37, 34, 3.4, 1.5, 12, 16))
    return {"layers": [
        g.L(g.poly(*pts), g.vgrad([(0, "#e04848"), (0.5, "#8a1414"), (1, "#3a0606")], 3, 63)),
        g.L(folds, g.solid("#2a0404", 0.7), outline=False, bevel=False),
        g.L(g.ellipse(32, 35, 11.5, 14, 0, 36), g.vgrad([(0, "#000000"), (1, "#1c0606")], 21, 49), outline=False, bevel=False),
        g.L(eyes, g.solid("#ffe880"), outline=False, bevel=False, blend="add", alpha=1.0),
        g.L(g.glyph.burst(27, 34, 5, 1.2, 4, 0), g.solid("#fff4c0"), outline=False, bevel=False, blend="add", alpha=0.6),
        g.L(g.glyph.burst(37, 34, 5, 1.2, 4, 0), g.solid("#fff4c0"), outline=False, bevel=False, blend="add", alpha=0.6),
        g.L(_cross(g, 32, 56, 4.4, 1.1, 2.2), g.mat("gold", 51, 61), outline=False),
    ], "glow_strength": 0.6}


def incorruptible(g):
    center = g.bez((32, 3), (41, 13), (41, 28), (32, 41), n=14) + g.bez((32, 41), (23, 28), (23, 13), (32, 3), n=14)[1:-1]
    petal = g.bez((35, 41), (37, 30), (45, 19), (54, 22), n=12)
    petal += g.bez((54, 22), (61, 25), (60, 36), (51, 36), n=10)[1:]
    petal += g.bez((51, 36), (54, 31), (49, 28), (45, 33), n=8)[1:]
    petal += g.bez((45, 33), (42, 37), (41, 40), (40, 44), n=6)[1:-1]
    right = g.poly(*petal)
    lower = g.path(g.poly(*(g.bez((32, 46), (36, 51), (35, 56), (32, 61), n=10) + g.bez((32, 61), (29, 56), (28, 51), (32, 46), n=10)[1:-1])),
                   g.poly(*(g.bez((26, 46), (25, 52), (20, 56), (15, 55), n=10) + g.bez((15, 55), (19, 52), (21, 49), (22, 46), n=8)[1:-1])))
    lower = g.path(lower, g.flipx(g.poly(*(g.bez((26, 46), (25, 52), (20, 56), (15, 55), n=10) +
                                            g.bez((15, 55), (19, 52), (21, 49), (22, 46), n=8)[1:-1]))))
    paint = g.vgrad([(0, "#ffffff"), (0.5, "#fff0c0"), (1, "#c8902a")], 3, 61)
    return [
        g.L(g.path(g.poly(*center), right, g.flipx(right), lower), paint),
        g.L(g.rrect(16, 40, 48, 47, 2.4), g.mat("gold", 40, 47)),
        g.L(g.stroke([(32, 9), (32, 34)], 1.4), g.solid("#c89838", 0.6), outline=False, bevel=False),
    ]


def final_judgment(g):
    s = g.glyph.sword(32, 4, 32, 56, blade=9, grip=11, guard=24)
    return {"layers": [
        g.L(g.glyph.burst(32, 24, 31, 11, 12, -90), g.solid("#ffd860"), outline=False, bevel=False, blend="add", alpha=0.45),
        g.L(g.ring(32, 22, 16, 12.5, 48), g.mat("gold", 6, 38)),
        g.L(g.path(g.glyph.crack([(32, 57), (21, 61), (12, 64)], 2.6, 0.6), g.glyph.crack([(32, 57), (44, 61), (52, 64)], 2.6, 0.6)),
            g.solid("#120a02"), outline=False, bevel=False),
        g.L(g.ellipse(32, 58, 15, 3.4, 0, 28), g.solid("#fff4c0"), outline=False, bevel=False, blend="add", alpha=0.8),
        g.L(s["blade"], g.lin([(0, "#ffffff"), (0.5, "#e0dcd0"), (1, "#8a8070")], 28, 0, 36, 0)),
        g.L(s["fuller"], g.solid("#ffd860", 0.85), outline=False, bevel=False),
        g.L(s["grip"], g.vgrad([(0, "#c83030"), (1, "#5a0a0a")], 6, 15)),
        g.L(s["guard"], g.mat("gold", 12, 18)),
        g.L(s["pommel"], g.mat("gold", 1, 7)),
    ], "glow_strength": 0.65}


# ---------------------------------------------------------------- Hierophant

def arcane_bolt(g):
    ticks = []
    for k in range(6):
        a = math.radians(-90 + k * 60)
        ticks += g.stroke([(40 + 13 * math.cos(a), 24 + 13 * math.sin(a)), (40 + 17.5 * math.cos(a), 24 + 17.5 * math.sin(a))], 1.8)
    tail = g.stroke(g.bez((5, 59), (14, 48), (24, 37), (33, 30), n=16), 4, taper=(0.8, 12))
    return {"layers": [
        g.L(tail, g.solid("#9a78ff"), outline=False, bevel=False, blend="add", alpha=0.85),
        g.L(g.stroke(g.bez((9, 55), (17, 45), (26, 36), n=10), 1.6, taper=(0.3, 3)), g.solid("#ffffff"), outline=False,
            bevel=False, blend="add", alpha=0.8),
        g.L(g.ring(40, 24, 15.6, 14, 48) + ticks, g.mat("gold", 8, 40), outline=False),
        g.L(g.circle(40, 24, 9.8, 36), g.radial([(0, "#ffffff"), (0.35, "#e0d4ff"), (0.75, "#8a5cff"), (1, "#3a1a9a")], 37, 21, 14)),
        _spark(g, 14, 50, 3.5, "#e8dcff"), _spark(g, 22, 54, 2.5, "#e8dcff"),
    ], "glow_strength": 0.7}


def mana_shield(g):
    diamond = g.poly((32, 17), (45, 32), (32, 47), (19, 32))
    inner = g.poly((32, 23), (39.5, 32), (32, 41), (24.5, 32))
    return [
        g.L(g.circle(32, 32, 25, 56), g.radial([(0, (0.42, 0.3, 0.95, 0.35)), (0.72, (0.5, 0.42, 1.0, 0.5)),
                                                (1, (0.85, 0.8, 1.0, 0.95))], 32, 32, 25)),
        g.L(g.ring(32, 32, 25, 22.6, 56), g.solid("#e4dcff"), outline=False, bevel=False),
        g.L(g.crescent(32, 32, 20, 195, 265, 4.5), g.solid("#ffffff"), outline=False, bevel=False, blend="add", alpha=0.75),
        g.L(diamond + g.hole(inner), g.mat("gold", 17, 47)),
        g.L(inner, g.solid("#c8b4ff"), outline=False, bevel=False, blend="add", alpha=0.8),
    ]


def holy_totem(g):
    obelisk = g.poly((24, 56), (40, 56), (37, 16), (32, 7), (27, 16))
    shade = g.poly((32, 7), (37, 16), (40, 56), (33.5, 56), (33.5, 16))
    rune = g.stroke([(32, 22), (32, 24.4)], 2.2) + g.stroke([(32, 33.6), (32, 45)], 2.2) + g.ring(32, 29, 4.6, 2.6, 20) + \
        g.stroke([(27.5, 39), (32, 44), (36.5, 39)], 2.0)
    return [
        g.L(_ground_ring(g, 32, 57, 22, 5.5, 3.2), g.solid("#ffd870"), outline=False, bevel=False, blend="add", alpha=0.9),
        g.L(g.ellipse(32, 57, 18, 3.6, 0, 32), g.solid("#a888ff"), outline=False, bevel=False, blend="add", alpha=0.45),
        g.L(obelisk, g.lin([(0, "#e4dcf0"), (0.5, "#948ca8"), (1, "#3c3652")], 24, 7, 40, 56)),
        g.L(shade, g.solid("#1a1430", 0.35), outline=False, bevel=False),
        g.L(g.rect(21, 54, 43, 59), g.lin([(0, "#b8b0c8"), (1, "#4a4460")], 0, 54, 0, 59)),
        g.L(rune, g.solid("#ffd860"), outline=False, bevel=False, blend="add", alpha=1.0),
    ]


def brand_of_light(g):
    tri = [(32, 14), (48, 42), (16, 42)]
    e = g.glyph.eye(32, 33, 13, 6.4)
    marks = g.path(*[g.star(x, y, 4, 1.4, 4, 0) for x, y in ((32, 5.5), (58.5, 32), (32, 58.5), (5.5, 32))])
    return {"layers": [
        g.L(g.ring(32, 32, 22.5, 19, 56) + g.stroke(tri + [tri[0]], 2.8), _holy(g, 9, 55)),
        g.L(marks, g.mat("gold", 2, 62), outline=False),
        g.L(e["white"], g.solid("#fffbe8")),
        g.L(e["iris"], g.radial([(0, "#f0e4ff"), (0.5, "#9a6aff"), (1, "#3a1690")], 32, 33, 4), outline=False),
        g.L(e["pupil"], g.solid("#100626"), outline=False, bevel=False),
    ], "glow": "#ffe28a", "glow_strength": 0.75}


def mana_tithe(g):
    gem = g.poly((32, 31), (43, 38), (41, 55), (32, 61), (23, 55), (21, 38))
    facets = g.path(g.stroke([(32, 31), (32, 61)], 1.0), g.stroke([(21, 38), (32, 45), (43, 38)], 1.0),
                    g.stroke([(32, 45), (23, 55)], 0.9), g.stroke([(32, 45), (41, 55)], 0.9))
    return [
        g.L(g.ellipse(32, 30, 16, 3.5, 0, 28), g.solid("#9ab8ff"), outline=False, bevel=False, blend="add", alpha=0.45),
        g.L(gem, g.lin([(0, "#efe6ff"), (0.45, "#9a72f4"), (1, "#2a1270")], 21, 31, 43, 61)),
        g.L(facets, g.solid("#ffffff", 0.45), outline=False, bevel=False),
        g.L(g.glyph.drop(32, 20, 7.6, 17), g.vgrad([(0, "#eef6ff"), (0.5, "#7ab0ff"), (1, "#2a3ec0")], 3, 28)),
        g.L(g.ellipse(29, 18, 2.2, 3.6, 15, 16), g.solid("#ffffff", 0.75), outline=False, bevel=False),
        _spark(g, 13, 18, 4.5, "#e0e8ff"), _spark(g, 51, 13, 4, "#e0e8ff"), _spark(g, 50, 27, 3, "#e0e8ff"),
    ]


def spirit_totem(g):
    stones = g.path(g.rrect(21, 48, 43, 60, 3), g.rrect(23.5, 38, 40.5, 48.6, 3), g.rrect(26, 29, 38, 38.6, 3))
    runes = g.stroke([(32, 51), (32, 57)], 1.6) + g.stroke([(29, 54), (35, 54)], 1.6) + g.ring(32, 43.3, 2.6, 1.3, 16)
    return [
        g.L(g.glyph.flame(32, 30, 18, 27, 2), g.vgrad([(0, "#eafcff"), (0.45, "#8ad8ff"), (1, "#7a5cff")], 3, 30)),
        g.L(g.glyph.flame(32, 29, 9, 15, 1), g.solid("#ffffff"), outline=False, bevel=False, blend="add", alpha=0.55),
        g.L(g.path(g.ellipse(28.5, 21, 1.6, 2.4, 0, 12), g.ellipse(35.5, 21, 1.6, 2.4, 0, 12)), g.solid("#24104a"),
            outline=False, bevel=False),
        g.L(stones, g.lin([(0, "#d8d0e8"), (0.5, "#8a82a0"), (1, "#3a3450")], 21, 29, 43, 60)),
        g.L(runes, g.solid("#ffd860"), outline=False, bevel=False, blend="add", alpha=0.95),
        g.L(g.ring(51, 14, 5.5, 3.6, 24), g.mat("gold", 8, 20), outline=False),
        g.L(g.circle(51, 14, 1.6, 10), g.solid("#fff4c0"), outline=False, bevel=False, blend="add"),
    ]


def outpouring(g):
    body = g.path(g.ellipse(20, 25, 10.5, 9.5, 0, 36), g.rect(16.5, 9, 23.5, 17), g.ellipse(20, 9, 5.6, 2.2, 0, 20),
                  g.poly((15, 33), (25, 33), (26.5, 37), (13.5, 37)))
    handle = g.arc(10, 21, 6, 100, 260, 2.6)
    vessel = g.rotate(g.path(body, handle), 112, 20, 25)
    stream = g.bez((34, 31), (41, 34), (44, 43), (44, 52), n=16)
    return [
        g.L(_ground_ring(g, 44, 55, 16, 5, 3), g.mat("gold", 49, 61), outline=False),
        g.L(g.ellipse(44, 55, 13, 3.4, 0, 28), g.solid("#a888ff"), outline=False, bevel=False, blend="add", alpha=0.6),
        g.L(g.stroke(stream, 9, taper=(7, 11)), g.solid("#8a68ff"), outline=False, bevel=False, blend="add", alpha=0.45),
        g.L(g.stroke(stream, 4, taper=(4.6, 3.0)), _mana(g, 30, 54)),
        g.L(vessel, g.mat("gold", 6, 44)),
        _spark(g, 36, 54, 4.5, "#e8dcff"), _spark(g, 53, 50, 3.5, "#e8dcff"),
    ]


def sigil_of_power(g):
    def square(rot):
        pts = [(32 + 18.5 * math.cos(math.radians(rot + k * 90)), 32 + 18.5 * math.sin(math.radians(rot + k * 90))) for k in range(4)]
        return g.stroke(pts + [pts[0]], 2.4)
    return {"layers": [
        g.L(g.circle(32, 32, 21.5, 48), g.solid("#8a68ff"), outline=False, bevel=False, blend="add", alpha=0.3),
        g.L(g.ring(32, 32, 25, 22, 56) + square(-90) + square(-45) + g.ring(32, 32, 7.5, 5.6, 28), _holy(g, 7, 57)),
        g.L(g.circle(32, 32, 3.2, 20), g.solid("#fffbe0"), outline=False, bevel=False, blend="add", alpha=1.0),
    ], "glow": "#ffe08a", "glow_strength": 0.7}


def sacred_geometry(g):
    nodes = [(32, 9), (9, 51), (55, 51)]
    center = (32, 37)
    edges, spokes = [], []
    for k in range(3):
        edges += g.stroke([nodes[k], nodes[(k + 1) % 3]], 2.4)
        spokes += g.stroke([nodes[k], center], 1.5)
    layers = [
        g.L(g.path(*[g.stroke([nodes[k], nodes[(k + 1) % 3]], 8) for k in range(3)]), g.solid("#8a68ff"), outline=False,
            bevel=False, blend="add", alpha=0.45),
        g.L(edges, g.solid("#f4eeff"), outline=False, bevel=False, blend="add", alpha=1.0),
        g.L(spokes, g.solid("#d8c8ff"), outline=False, bevel=False, blend="add", alpha=0.75),
        g.L(g.star(center[0], center[1], 7, 2.6, 4, -90), _holy(g, 30, 44)),
    ]
    for x, y in nodes:
        layers.append(g.L(g.circle(x, y, 6.2, 28), g.radial([(0, "#fffbe0"), (0.45, "#ffc848"), (1, "#8a5a10")], x - 1.5, y - 1.5, 8)))
    return {"layers": layers, "glow_strength": 0.65}


def divine_conduit(g):
    beam = [(37, 21), (61, 10)]
    return {"layers": [
        g.L(g.stroke(beam, 12, taper=(8, 14)), g.solid("#8a68ff"), outline=False, bevel=False, blend="add", alpha=0.5),
        g.L(g.stroke(beam, 4.5, taper=(5, 3)), g.solid("#f8f4ff"), outline=False, bevel=False, blend="add", alpha=1.0),
        g.L(g.glyph.burst(58, 12, 9, 3, 8, -70), g.solid("#ffffff"), outline=False, bevel=False, blend="add", alpha=0.85),
        g.L(g.stroke([(8, 60), (28, 31)], 3.8), g.mat("wood", 30, 60)),
        g.L(g.arc(31, 24, 8.4, 60, 290, 2.6), g.mat("gold", 14, 34)),
        g.L(g.circle(31, 24, 5.8, 28), g.radial([(0, "#ffffff"), (0.4, "#d8c8ff"), (1, "#5a30d0")], 29, 22, 8)),
        g.L(g.stroke([(24, 35), (30, 39)], 2.6), g.mat("gold", 33, 41), outline=False),
    ], "glow_strength": 0.7}


def reliquary(g):
    lid = g.poly(*([(12, 31)] + g.bez((12, 31), (13, 17), (51, 17), (52, 31), n=18)[1:]))
    seam_rays = g.path(*[g.stroke([(x, 30), (x + dx, 21)], 2.0, taper=(2.4, 0.3)) for x, dx in ((20, -6), (32, 0), (44, 6))])
    bands = g.path(g.stroke([(22, 33), (22, 52)], 1.6, caps=False), g.stroke([(42, 33), (42, 52)], 1.6, caps=False))
    return [
        g.L(g.path(g.rrect(12, 31, 52, 54, 2), g.rect(14, 53, 19, 58), g.rect(45, 53, 50, 58)), g.mat("gold", 30, 58)),
        g.L(bands, g.solid("#6a420e", 0.8), outline=False, bevel=False),
        g.L(lid, g.mat("gold", 18, 32)),
        g.L(g.stroke([(13, 31), (51, 31)], 2.4), g.solid("#e8dcff"), outline=False, bevel=False, blend="add", alpha=1.0),
        g.L(seam_rays, g.solid("#b89cff"), outline=False, bevel=False, blend="add", alpha=0.9),
        g.L(g.poly((32, 37), (37, 42.5), (32, 48), (27, 42.5)), g.radial([(0, "#f0e8ff"), (1, "#5a30c0")], 31, 41, 7)),
        g.L(_cross(g, 32, 13, 5, 1.3, 2.6), g.mat("gold", 7, 19)),
    ]


def grand_hierophant(g):
    left = g.bez((16, 51), (12, 33), (21, 14), (32, 3), n=16)
    right = g.bez((32, 3), (43, 14), (52, 33), (48, 51), n=16)
    mitre = g.poly(*(left + right[1:]))
    sig = g.ring(32, 30, 7, 5, 28) + g.circle(32, 30, 2.2, 14)
    return {"layers": [
        g.L(g.glyph.burst(32, 28, 30, 11, 10, -90), g.solid("#a888ff"), outline=False, bevel=False, blend="add", alpha=0.45),
        g.L(g.path(g.rect(21, 52, 26.5, 62), g.rect(37.5, 52, 43, 62)), g.mat("gold", 52, 62)),
        g.L(mitre, g.vgrad([(0, "#ffffff"), (0.6, "#e6def2"), (1, "#958ab4")], 3, 51)),
        g.L(g.path(g.rect(29.8, 7, 34.2, 47), g.rrect(14.5, 45, 49.5, 53, 2)), g.mat("gold", 8, 53), outline=False),
        g.L(g.circle(32, 30, 7.6, 28), g.solid("#2a1460"), outline=False, bevel=False),
        g.L(sig, g.solid("#d8c4ff"), outline=False, bevel=False, blend="add", alpha=1.0),
    ], "glow_strength": 0.6}


# ---------------------------------------------------------------- Guardian

def shield_strike(g):
    sh = g.glyph.round_shield(29, 37, 22)
    layers = [
        g.L(sh["face"], g.vgrad([(0, "#e8f6f4"), (0.5, "#7aa8b0"), (1, "#24444e")], 15, 59)),
        g.L(sh["rim"], g.mat("gold", 15, 59)),
        g.L(_cross(g, 29, 37, 13, 2.8, 5.8), _holy(g, 24, 50)),
    ]
    for a in (-75, -40, -5):
        x, y = 29 + 27 * math.cos(math.radians(a)), 37 + 27 * math.sin(math.radians(a))
        layers.append(g.L(g.circle(x, y, 4.6, 24), g.radial([(0, "#ffffff"), (0.45, "#9ff4e8"), (1, "#1a8078")], x - 1, y - 1, 6)))
    return layers


def guardian_aura(g):
    return [
        g.L(g.ring(32, 34, 27, 24.2, 56), g.solid("#7ff0e0"), outline=False, bevel=False, blend="add", alpha=0.9),
        g.L(g.path(_bust(g, 17, 30, 5.2), _bust(g, 47, 30, 5.2)), g.vgrad([(0, "#b8e8e0"), (1, "#2a6a68")], 24, 50)),
        g.L(_bust(g, 32, 27, 6.6), _teal(g, 20, 52)),
    ]


def intervene(g):
    outer, inner = _steel_shield(g, 33, 36, 26, 34)
    tip, tail = (46, 30), (63, 22)
    ux, uy = (tip[0] - tail[0]) / 18.8, (tip[1] - tail[1]) / 18.8
    back = (tip[0] - ux * 6.5, tip[1] - uy * 6.5)
    head = g.poly(tip, (back[0] - uy * 3.4, back[1] + ux * 3.4), (back[0] + uy * 3.4, back[1] - ux * 3.4))
    fletch = g.path(g.poly((60, 23.4), (64, 18), (62, 24.5)), g.poly((60, 23.4), (64, 27), (61.5, 22.6)))
    return [
        g.L(_bust(g, 14, 34, 5.4), g.vgrad([(0, "#c8f0e8"), (1, "#2a6a68")], 28, 58)),
        g.L(outer, g.mat("gold", 19, 53)),
        g.L(inner, g.vgrad([(0, "#e8f6f4"), (0.5, "#7aa8b0"), (1, "#24444e")], 21, 51), outline=False),
        g.L(_cross(g, 33, 33, 7.5, 1.8, 3.6), _holy(g, 25, 41), outline=False),
        g.L(g.stroke([tail, back], 2.0), g.mat("wood", 18, 32)),
        g.L(fletch, g.solid("#e8e0d0")),
        g.L(head, g.mat("iron", 25, 35)),
        _spark(g, 45.5, 30.5, 8, "#ffffff"),
    ]


def rebuke(g):
    outer, inner = _steel_shield(g, 32, 34, 26, 32)
    return [
        g.L(g.glyph.burst(32, 33, 29, 10, 12, -90), g.solid("#9ff4e8"), outline=False, bevel=False, blend="add", alpha=0.5),
        g.L(g.path(g.glyph.sound_waves(32, 34, (21, 27), -35, 35, 2.6), g.glyph.sound_waves(32, 34, (21, 27), 145, 215, 2.6)),
            g.solid("#e8fffa"), outline=False, bevel=False, blend="add", alpha=0.9),
        g.L(outer, g.mat("gold", 18, 50)),
        g.L(inner, g.vgrad([(0, "#e8f6f4"), (0.5, "#7aa8b0"), (1, "#24444e")], 20, 48), outline=False),
        g.L(g.circle(32, 31, 4.6, 24), g.mat("gold", 26, 36), outline=False),
    ]


def aura_of_purity(g):
    drops = [((32, 17), [(0, "#fff0a0"), (0.5, "#ff7a1c"), (1, "#a01c04")]),
             ((53, 38), [(0, "#f0ffff"), (0.5, "#6ad8ff"), (1, "#1a5aa0")]),
             ((32, 56), [(0, "#e8ffc0"), (0.5, "#6ac83a"), (1, "#1e5a10")]),
             ((11, 38), [(0, "#ffffe0"), (0.5, "#f0e040"), (1, "#8a7010")])]
    layers = [
        g.L(g.ring(32, 35, 22, 19.6, 56), _teal(g, 13, 57)),
        g.L(g.glyph.burst(32, 35, 9, 2.6, 4, -90), g.solid("#ffffff"), outline=False, bevel=False, blend="add", alpha=1.0),
    ]
    for (x, y), stops in drops:
        layers.append(g.L(g.glyph.drop(x, y, 5.4, 12.5), g.vgrad(stops, y - 12.5, y + 5.4)))
    return layers


def refuge(g):
    dome = g.poly(*g.arcpts(32, 52, 26, 180, 360, 40))
    return [
        g.L(g.ellipse(32, 53, 29, 6.5, 0, 40), g.vgrad([(0, "#5ab8b0"), (1, "#0e3a3c")], 47, 60)),
        g.L(_bust(g, 32, 36, 6.2), g.vgrad([(0, "#ffffff"), (1, "#8ad8d0")], 29, 56)),
        g.L(dome, g.radial([(0, (0.55, 1.0, 0.95, 0.16)), (0.7, (0.5, 0.95, 0.9, 0.38)), (1, (0.9, 1.0, 1.0, 0.95))],
                           32, 52, 26), bevel=False),
        g.L(g.arc(32, 52, 25, 180, 360, 2.8), g.solid("#e8fffa"), outline=False, bevel=False, blend="add", alpha=1.0),
        g.L(g.crescent(32, 52, 21, 200, 255, 5), g.solid("#ffffff"), outline=False, bevel=False, blend="add", alpha=0.75),
    ]


def aura_of_vigilance(g):
    e = g.glyph.eye(32, 33, 25, 10.5)
    return {"layers": [
        g.L(_rays(g, 32, 33, 20, 30, 8, 3.6), g.solid("#bff8ee"), outline=False, bevel=False, blend="add", alpha=0.9),
        g.L(g.ring(32, 33, 18.6, 15.8, 48), g.mat("gold", 14, 52)),
        g.L(e["white"], g.vgrad([(0, "#ffffff"), (1, "#b8d8d4")], 26, 40)),
        g.L(e["iris"], g.radial([(0, "#d8fff8"), (0.5, "#2ab8a8"), (1, "#0a4a48")], 32, 33, 5.5), outline=False),
        g.L(e["pupil"], g.solid("#021012"), outline=False, bevel=False),
    ], "glow_strength": 0.65}


def aura_of_resolve(g):
    outer, inner = _steel_shield(g, 43, 43, 21, 25)
    return [
        g.L(g.glyph.heart(27, 28, 1.08), g.mat("red", 12, 46)),
        g.L(g.ellipse(19, 21, 3.4, 2.2, -35, 16), g.solid("#ffffff", 0.6), outline=False, bevel=False),
        g.L(outer, g.mat("gold", 30, 56)),
        g.L(inner, g.vgrad([(0, "#e8f6f4"), (0.5, "#7aa8b0"), (1, "#24444e")], 32, 54), outline=False),
        g.L(_cross(g, 43, 41, 5.5, 1.4, 2.8), _holy(g, 35, 47), outline=False),
    ]


def divine_guardian(g):
    orbit = g.ellipse(32, 40, 27, 9, -16, 48) + g.hole(g.ellipse(32, 40, 24.6, 6.8, -16, 48))
    outer, inner = _steel_shield(g, 49, 23, 19, 23, 12)
    return [
        g.L(orbit, g.solid("#9ff8ec"), outline=False, bevel=False, blend="add", alpha=1.0),
        g.L(_bust(g, 27, 31, 6.4), _teal(g, 23, 55)),
        g.L(outer, g.solid("#cffff6", 0.9)),
        g.L(inner, g.radial([(0, "#ffffff"), (1, "#3ac8b8")], 47, 19, 13), outline=False),
        g.L(_cross(g, 49, 21.5, 4.2, 1.1, 2.1), g.solid("#0e5a54", 0.8), outline=False, bevel=False),
        _spark(g, 9, 44, 4, "#e8fffa"),
    ]


def bastion(g):
    rays = []
    for x, top in ((14, 14), (22, 4), (42, 4), (50, 14)):
        rays += g.stroke([(x, 44), (x, top)], 3.6, taper=(3.8, 0.4))
    return [
        g.L(rays, g.solid("#bff8ee"), outline=False, bevel=False, blend="add", alpha=0.75),
        g.L(_ground_ring(g, 32, 58, 26, 4.6, 2.6), g.solid("#7ff0e0"), outline=False, bevel=False, blend="add", alpha=0.9),
        g.L(g.rrect(19, 9, 45, 58, 6), g.vgrad([(0, "#f0faf8"), (0.45, "#8ab4b8"), (1, "#26444c")], 9, 58)),
        g.L(g.rrect(19, 9, 45, 58, 6) + g.hole(g.rrect(22, 12, 42, 55, 4)), g.mat("gold", 9, 58), outline=False),
        g.L(g.path(g.stroke([(32, 13), (32, 54)], 3.0), g.stroke([(23.5, 27), (40.5, 27)], 3.0)), g.mat("gold", 12, 54), outline=False),
    ]


def oathkeeper(g):
    return {"layers": [
        g.L(g.ring(32, 32, 26, 23.6, 56) + g.ring(32, 32, 18.5, 16.3, 48) + g.ring(32, 32, 11, 9, 40),
            g.vgrad([(0, "#f4fffc"), (0.5, "#7fe8da"), (1, "#1a7a72")], 6, 58)),
        g.L(g.star(32, 32, 7.5, 2.4, 4, -90), _holy(g, 24, 40)),
        g.L(g.path(*[g.circle(32 + r * math.cos(math.radians(a)), 32 + r * math.sin(math.radians(a)), 2.4, 14)
                     for r, a in ((24.8, -60), (17.4, 150), (10, 30))]), g.mat("gold", 6, 58)),
    ], "glow_strength": 0.7}


def unbreakable_faith(g):
    outer, inner = _steel_shield(g, 32, 39, 31, 37)
    return {"layers": [
        g.L(g.glyph.burst(32, 36, 31, 12, 12, -90), g.solid("#9ff4e8"), outline=False, bevel=False, blend="add", alpha=0.5),
        g.L(_ground_ring(g, 32, 9, 13, 4.2, 2.4), g.mat("gold", 4, 14)),
        g.L(outer, g.mat("gold", 20, 58)),
        g.L(inner, g.vgrad([(0, "#f4fbfa"), (0.5, "#8ab8bc"), (1, "#26444c")], 22, 56), outline=False),
        g.L(_cross(g, 32, 37, 11, 2.4, 5.2), _holy(g, 26, 48), outline=False),
    ], "glow_strength": 0.65}


ICONS = {
    2201: ("inquisitor", smite), 2202: ("inquisitor", holy_armor), 2203: ("inquisitor", judgment),
    2204: ("inquisitor", verdict), 2205: ("inquisitor", hallowed_ground), 2206: ("inquisitor", consecrate),
    2207: ("inquisitor", condemn), 2208: ("inquisitor", absolution), 2209: ("inquisitor", scourge),
    2210: ("inquisitor", inquisition), 2211: ("inquisitor", incorruptible), 2212: ("inquisitor", final_judgment),
    2301: ("hierophant", arcane_bolt), 2302: ("hierophant", mana_shield), 2303: ("hierophant", holy_totem),
    2304: ("hierophant", brand_of_light), 2305: ("hierophant", mana_tithe), 2306: ("hierophant", spirit_totem),
    2307: ("hierophant", outpouring), 2308: ("hierophant", sigil_of_power), 2309: ("hierophant", sacred_geometry),
    2310: ("hierophant", divine_conduit), 2311: ("hierophant", reliquary), 2312: ("hierophant", grand_hierophant),
    2401: ("guardian", shield_strike), 2402: ("guardian", guardian_aura), 2403: ("guardian", intervene),
    2404: ("guardian", rebuke), 2405: ("guardian", aura_of_purity), 2406: ("guardian", refuge),
    2407: ("guardian", aura_of_vigilance), 2408: ("guardian", aura_of_resolve), 2409: ("guardian", divine_guardian),
    2410: ("guardian", bastion), 2411: ("guardian", oathkeeper), 2412: ("guardian", unbreakable_faith),
}
