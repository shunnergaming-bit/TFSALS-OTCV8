# -*- coding: utf-8 -*-
"""
Ikony czarow Duelista (id 701-912) - motywy z notes/28-czary-duelist.md, kolumna "Ikona".

    python3 client/make-spell-icons.py --only duelist [--preview plik.png]

Slayer: wino i karmazyn, stal i kosc (kat, wampir); Gladiator: piasek areny, braz i czerwien;
Champion: krolewski fiolet i zloto (bohater, chwala).

Ksztalty, ktorych nie ma w glyphs.py (tasak, kly, kosa, scutum, siec, helmy, kolumna, wieniec...),
rysowane sa tutaj z prymitywow g.poly / g.bez / g.stroke.
"""

import math

PALETTES = {
    "slayer": {"dark": "#120610", "mid": "#4c1432", "glow": "#ff3a64", "rim": "#d88aa2"},
    "gladiator": {"dark": "#170f06", "mid": "#6a5026", "glow": "#ffd890", "rim": "#e2c890"},
    "champion": {"dark": "#0d0a1e", "mid": "#3c2a72", "glow": "#ffd860", "rim": "#c8b4f4"},
}


# ---------------------------------------------------------------- pomocnicze

def _axis(x0, y0, x1, y1):
    dx, dy = x1 - x0, y1 - y0
    length = math.hypot(dx, dy) or 1.0
    ux, uy = dx / length, dy / length
    return ux, uy, -uy, ux, length


def _at(x0, y0, ux, uy, nx, ny, t, n):
    """Punkt t wzdluz osi i n w bok (n > 0 = strona normalnej)."""
    return (x0 + ux * t + nx * n, y0 + uy * t + ny * n)


def _slash(g, x0, y0, x1, y1, width, bend):
    """Slad ciecia: sierp od (x0, y0) do (x1, y1), najszerszy w srodku."""
    ux, uy, nx, ny, length = _axis(x0, y0, x1, y1)
    mx, my = (x0 + x1) / 2 + nx * bend, (y0 + y1) / 2 + ny * bend
    outer = g.bez((x0, y0), (mx + nx * width, my + ny * width), (x1, y1), n=18)
    inner = g.bez((x1, y1), (mx - nx * width * 0.2, my - ny * width * 0.2), (x0, y0), n=18)
    return g.poly(*(outer + inner[1:-1]))


def _spark(g, cx, cy, r, color="#fff0c0", alpha=0.95):
    return g.L(g.glyph.burst(cx, cy, r, r * 0.3, 4, -90), g.solid(color), outline=False, bevel=False,
               blend="add", alpha=alpha)


def _arrowhead(g, x, y, ang, size):
    """Grot strzalki w (x, y) skierowany pod katem ang (stopnie)."""
    a = math.radians(ang)
    ux, uy = math.cos(a), math.sin(a)
    nx, ny = -uy, ux
    return g.poly((x + ux * size, y + uy * size), (x - ux * size * 0.5 + nx * size * 0.8, y - uy * size * 0.5 + ny * size * 0.8),
                  (x - ux * size * 0.1, y - uy * size * 0.1),
                  (x - ux * size * 0.5 - nx * size * 0.8, y - uy * size * 0.5 - ny * size * 0.8))


def _falchion(g, x0, y0, x1, y1, back=2.6, belly=8.5):
    """Tasak/kord: grzbiet prosty, ostrze wybrzuszone ku sztychowi. Od jelca (x0, y0) do sztychu (x1, y1)."""
    ux, uy, nx, ny, length = _axis(x0, y0, x1, y1)
    edge = []
    for i in range(21):
        t = i / 20.0
        w = back + (belly - back) * math.sin(math.pi * min(1.0, t * 1.12) * 0.62) ** 1.3
        if t > 0.8:
            w *= max(0.0, (1.0 - t) / 0.2) ** 0.7
        edge.append(_at(x0, y0, ux, uy, nx, ny, length * t, w))
    spine = [_at(x0, y0, ux, uy, nx, ny, length * t, -back) for t in (0.97, 0.6, 0.3, 0.0)]
    return g.poly(*(edge + spine))


def _leaf(g, cx, cy, length, width, ang):
    """Lisc (wawrzyn): soczewka o osi pod katem ang."""
    a = math.radians(ang)
    ux, uy = math.cos(a), math.sin(a)
    nx, ny = -uy, ux
    p0 = (cx - ux * length / 2, cy - uy * length / 2)
    p1 = (cx + ux * length / 2, cy + uy * length / 2)
    side1 = g.bez(p0, (cx + nx * width, cy + ny * width), p1, n=10)
    side2 = g.bez(p1, (cx - nx * width, cy - ny * width), p0, n=10)
    return g.poly(*(side1 + side2[1:-1]))


def _skull_layers(g, cx, cy, s, eye="#ff2a4a"):
    sk = g.glyph.skull(cx, cy, s)
    return [
        g.L(sk["skull"] + g.hole(sk["holes"]), g.mat("bone", cy - 18 * s, cy + 16 * s)),
        g.L(sk["holes"], g.solid(eye), outline=False, bevel=False, blend="add", alpha=0.85),
    ]


def _helm_crest(g, cx, top, w, h):
    """Grzebien helmu: polkole pior nad kopula (od (cx - w/2, top + h) do (cx + w/2, top + h))."""
    pts = g.bez((cx - w / 2, top + h), (cx - w / 2, top - h * 0.35), (cx + w / 2, top - h * 0.35), (cx + w / 2, top + h), n=20)
    inner = g.bez((cx + w / 2 - 4, top + h), (cx + w / 2 - 5, top + h * 0.35), (cx - w / 2 + 5, top + h * 0.35), (cx - w / 2 + 4, top + h), n=16)
    return g.poly(*(pts + inner))


# ---------------------------------------------------------------- Slayer

def slash(g):
    blade = _falchion(g, 21, 43, 54, 10, back=2.4, belly=8.0)
    return {"layers": [
        g.L(g.crescent(30, 34, 27, 145, 300, 8), g.lin([(0, "#ffffff"), (0.45, "#ff7090"), (1, "#a0102e")], 6, 50, 50, 8),
            outline=False, bevel=False, blend="add", alpha=0.85),
        g.L(g.stroke([(10, 54), (20, 44)], 4.2, caps=False), g.mat("leather", 42, 56)),
        g.L(g.circle(9.5, 54.5, 3.2, 20), g.mat("iron", 51, 58)),
        g.L(g.stroke([(15, 37), (27, 49)], 4.0), g.mat("iron", 36, 50)),
        g.L(blade, g.lin([(0, "#ffffff"), (0.5, "#c8ccd8"), (1, "#5a6070")], 30, 20, 44, 34)),
        g.L(g.stroke([(25, 39), (50, 14)], 1.2, caps=False), g.solid("#ff5070", 0.9), outline=False, bevel=False),
    ], "glow_strength": 0.7}


def blood_leech(g):
    gum = g.bez((5, 9), (32, -1), (59, 9), n=18)
    gum += g.bez((59, 9), (52, 27), (12, 27), (5, 9), n=18)[1:-1]
    fang_l = g.poly(*(g.bez((15, 19), (16, 34), (21, 42), (23, 47), n=12) + g.bez((23, 47), (25, 38), (27, 30), (27, 22), n=10)[1:]))
    fang_r = g.flipx(fang_l)
    teeth = g.path(*[g.poly((x, 23), (x + 4, 23.5), (x + 2, 29)) for x in (28.5, 33)])
    drops = g.path(g.glyph.drop(23.5, 55, 3.0, 7.5), g.glyph.drop(40.5, 57, 2.4, 6), g.glyph.drop(32, 41, 1.8, 4.5))
    return [
        g.L(g.poly(*gum), g.lin([(0, "#e05070"), (1, "#5a0c1c")], 0, 6, 0, 26)),
        g.L(teeth, g.mat("bone", 22, 30), outline=False),
        g.L(g.path(fang_l, fang_r), g.mat("bone", 18, 48)),
        g.L(g.path(g.glyph.drop(23, 49, 1.6, 4), g.glyph.drop(41, 49, 1.6, 4)), g.mat("blood", 44, 51), outline=False),
        g.L(drops, g.mat("blood", 36, 60)),
    ]


def culling_strike(g):
    # miecz katowski: szeroka glownia z plaskim, zaokraglonym sztychem i otworem
    ang = 32.0
    blade = g.poly((23, 16), (41, 16), (42, 57), (39, 61), (25, 61), (22, 57))
    blade = blade + g.hole(g.circle(32, 54, 3.2, 18))
    fuller = g.stroke([(32, 20), (32, 46)], 2.6, caps=False)
    guard = g.rrect(15, 11, 49, 17, 2)
    grip = g.rect(29, 1, 35, 12)
    pommel = g.circle(32, 1.5, 4.0, 20)
    rot = lambda p: g.rotate(p, ang, 32, 32)
    return {"layers": [
        g.L(g.crescent(36, 40, 24, 20, 160, 7), g.lin([(0, "#ff8aa0"), (1, "#c0102e")], 10, 40, 60, 60),
            outline=False, bevel=False, blend="add", alpha=0.9),
        g.L(rot(grip), g.mat("leather", 0, 30)),
        g.L(rot(pommel), g.mat("iron", 0, 20)),
        g.L(rot(guard), g.mat("iron", 4, 30)),
        g.L(rot(blade), g.lin([(0, "#f4f6fa"), (0.5, "#a8b0c0"), (1, "#4a5060")], 20, 10, 50, 50)),
        g.L(rot(fuller), g.solid("#5a6274", 0.8), outline=False, bevel=False),
    ], "glow_strength": 0.65}


def sever(g):
    r = 17.0
    a0 = -45.0
    half_a = g.poly(*g.arcpts(0, 0, r, a0, a0 + 180, 24))
    half_b = g.poly(*g.arcpts(0, 0, r, a0 + 180, a0 + 360, 24))
    off = 3.4 / math.sqrt(2)
    half_a = g.move(half_a, 32 + off, 32 + off)
    half_b = g.move(half_b, 32 - off, 32 - off)
    orb = g.radial([(0, "#ffb0c0"), (0.45, "#e0204a"), (1, "#5a0418")], 26, 24, 26)
    return {"layers": [
        g.L(half_b, orb),
        g.L(half_a, orb),
        g.L(g.stroke([(6, 58), (58, 6)], 5.0, taper=(0.5, 5.0)), g.solid("#ffd0dc"), outline=False, bevel=False, blend="add", alpha=0.6),
        g.L(g.stroke([(8, 56), (56, 8)], 1.8, taper=(0.4, 2.2)), g.solid("#ffffff"), outline=False, bevel=False),
        g.L(g.path(g.ellipse(25, 21, 4, 2.4, -40, 16)), g.solid("#ffffff", 0.6), outline=False, bevel=False),
        _spark(g, 56, 8, 6, "#ffe0e8"),
    ], "glow_strength": 0.6}


def vital_drain(g):
    streams = []
    tips = []
    for k in range(5):
        a = math.radians(-90 + k * 72 + 18)
        pts = []
        for i in range(16):
            t = i / 15.0
            rr = 27 - 17 * t
            aa = a + 1.1 * t
            pts.append((32 + rr * math.cos(aa), 32 + rr * math.sin(aa)))
        streams += g.stroke(pts, 3.4, taper=(4.4, 1.2))
        tips += g.circle(pts[0][0], pts[0][1], 3.0, 16)
    return {"layers": [
        g.L(g.circle(32, 32, 16, 32), g.solid("#ff3050"), outline=False, bevel=False, blend="add", alpha=0.35),
        g.L(g.path(streams, tips), g.lin([(0, "#ff8090"), (1, "#8a0a20")], 6, 6, 58, 58)),
        g.L(g.circle(32, 32, 8.5, 32), g.radial([(0, "#ffffff"), (0.3, "#ff90a0"), (0.8, "#d01030"), (1, "#600010")], 29, 29, 11)),
    ], "glow_strength": 0.7}


def merciless(g):
    hood = g.bez((32, 4), (40, 10), (46, 22), (47, 34), n=12)
    hood += g.bez((47, 34), (48, 44), (56, 50), (60, 62), n=10)[1:]
    hood += [(4, 62)]
    hood += g.bez((4, 62), (8, 50), (16, 44), (17, 34), n=10)[1:]
    hood += g.bez((17, 34), (18, 22), (24, 10), (32, 4), n=12)[1:-1]
    eyes = g.path(g.poly((20, 28), (29, 30), (28, 34), (21, 33)), g.poly((44, 28), (35, 30), (36, 34), (43, 33)))
    seam = g.stroke(g.bez((32, 6), (31, 20), (32, 40), n=10), 1.0, caps=False)
    collar = g.stroke(g.bez((10, 56), (32, 49), (54, 56), n=12), 1.6, caps=False)
    return {"layers": [
        g.L(g.poly(*hood) + g.hole(eyes), g.lin([(0, "#7a6a78"), (0.5, "#3a2c38"), (1, "#18101a")], 0, 4, 0, 62)),
        g.L(eyes, g.solid("#ff2448"), outline=False, bevel=False, blend="add", alpha=1.0),
        g.L(g.path(g.ellipse(24.5, 31, 2.0, 1.2, 8, 12), g.ellipse(39.5, 31, 2.0, 1.2, -8, 12)), g.solid("#fff0f0"),
            outline=False, bevel=False),
        g.L(g.path(seam, collar), g.solid("#0c080c", 0.7), outline=False, bevel=False),
    ], "glow": "#ff2448", "glow_strength": 0.7}


def overkill(g):
    trail = g.bez((27, 33), (28, 12), (44, 8), (49, 18), n=20)
    return {"layers": [
        g.L(g.glyph.burst(23, 41, 20, 7, 10, -80), g.lin([(0, "#ffd0a0"), (0.5, "#ff3048"), (1, "#7a0818")], 10, 26, 36, 58)),
        g.L(g.glyph.burst(23, 41, 9, 3.5, 8, -60), g.solid("#fff4e0"), outline=False, bevel=False, blend="add", alpha=0.95),
        g.L(g.stroke(trail, 3.6, taper=(5.0, 2.0)), g.lin([(0, "#ffffff"), (1, "#ff4060")], 27, 33, 49, 18)),
        g.L(_arrowhead(g, 50, 21, 75, 6.5), g.solid("#ffd0d8")),
        g.L(g.glyph.burst(49, 33, 9, 3.5, 8, -90), g.solid("#ff6080"), outline=False, bevel=False, blend="add", alpha=0.95),
        _spark(g, 49, 33, 4.5, "#ffffff"),
    ], "glow_strength": 0.6}


def endless_hunger(g):
    teeth = []
    for k in range(12):
        a = math.radians(k * 30)
        b0, b1 = math.radians(k * 30 - 11), math.radians(k * 30 + 11)
        teeth += g.poly((32 + 20 * math.cos(b0), 32 + 20 * math.sin(b0)), (32 + 20 * math.cos(b1), 32 + 20 * math.sin(b1)),
                        (32 + 11 * math.cos(a), 32 + 11 * math.sin(a)))
    inner = []
    for k in range(9):
        a = math.radians(k * 40 + 20)
        b0, b1 = math.radians(k * 40 + 11), math.radians(k * 40 + 29)
        inner += g.poly((32 + 12 * math.cos(b0), 32 + 12 * math.sin(b0)), (32 + 12 * math.cos(b1), 32 + 12 * math.sin(b1)),
                        (32 + 6 * math.cos(a), 32 + 6 * math.sin(a)))
    return [
        g.L(g.ring(32, 32, 27, 19.5), g.radial([(0, "#ff98a8"), (0.75, "#c02848"), (1, "#5a0a1c")], 32, 32, 27)),
        g.L(g.circle(32, 32, 19.6, 40), g.radial([(0, "#000000"), (0.6, "#2a0410"), (1, "#7a1028")], 32, 32, 20), outline=False),
        g.L(teeth, g.lin([(0, "#fffbea"), (1, "#b8a888")], 0, 12, 0, 52), outline=False),
        g.L(inner, g.solid("#d8ccb0"), outline=False),
    ]


def headhunt(g):
    sk = g.glyph.skull(32, 30, 0.82)
    horns = g.path(g.glyph.horn(g.bez((22, 22), (12, 22), (6, 14), (9, 5), n=14), 5.2, 1.0),
                   g.glyph.horn(g.bez((42, 22), (52, 22), (58, 14), (55, 5), n=14), 5.2, 1.0))
    shaft = g.path(g.stroke([(32, 45), (32, 63)], 3.4, caps=False))
    head = g.poly((32, 1), (36, 9), (34, 13), (30, 13), (28, 9))
    return [
        g.L(shaft, g.mat("wood", 44, 64)),
        g.L(g.stroke([(32, 9), (32, 20)], 2.6, caps=False), g.mat("wood", 8, 20)),
        g.L(head, g.mat("steel", 1, 13)),
        g.L(horns, g.mat("bone", 4, 24)),
        g.L(sk["skull"] + g.hole(sk["holes"]), g.mat("bone", 16, 44)),
        g.L(sk["holes"], g.solid("#ff2a4a"), outline=False, bevel=False, blend="add", alpha=0.85),
        g.L(g.path(g.glyph.drop(29, 53, 1.7, 4.2), g.glyph.drop(35, 57, 1.5, 3.8)), g.mat("blood", 48, 60)),
    ]


def massacre(g):
    layers = [g.L(_slash(g, 6, 50, 58, 12, 7, -6), g.lin([(0, "#ffffff"), (0.4, "#ff6a88"), (1, "#a0102e")], 6, 50, 58, 12),
                  outline=False, bevel=False, blend="add", alpha=0.7)]
    layers += _skull_layers(g, 18.5, 43, 0.62)
    layers += _skull_layers(g, 45.5, 43, 0.62)
    layers += _skull_layers(g, 32, 22, 0.66)
    layers.append(g.L(_slash(g, 6, 50, 58, 12, 3.4, -5), g.solid("#ffffff"), outline=False, bevel=False, alpha=0.95))
    return {"layers": layers, "glow_strength": 0.65}


def bloodbound(g):
    arrows = g.path(g.arc(32, 33, 22, 200, 320, 4.6, taper=(1.4, 5.0)), g.arc(32, 33, 22, 20, 140, 4.6, taper=(1.4, 5.0)))
    heads = g.path(_arrowhead(g, 32 + 22 * math.cos(math.radians(326)), 33 + 22 * math.sin(math.radians(326)), 56, 6.5),
                   _arrowhead(g, 32 + 22 * math.cos(math.radians(146)), 33 + 22 * math.sin(math.radians(146)), 236, 6.5))
    return {"layers": [
        g.L(g.ring(32, 33, 25, 19), g.solid("#ff3a64"), outline=False, bevel=False, blend="add", alpha=0.25),
        g.L(g.path(arrows, heads), g.lin([(0, "#ffe0e8"), (0.5, "#ff7090"), (1, "#a01030")], 8, 8, 56, 58)),
        g.L(g.glyph.drop(32, 38, 10.5, 25), g.mat("blood", 12, 49)),
        g.L(g.ellipse(28, 35, 2.6, 4.4, 20, 18), g.solid("#ffffff", 0.7), outline=False, bevel=False),
    ], "glow_strength": 0.65}


def death_dealer(g):
    snath = g.stroke(g.bez((16, 62), (24, 40), (36, 22), (48, 6), n=16), 5.0)
    grip = g.stroke([(19, 41), (30, 46)], 4.0)
    blade = g.bez((48, 5), (34, 1), (12, 6), (2, 30), n=18)
    blade += g.bez((2, 30), (14, 16), (30, 13), (46, 15), n=14)[1:-1]
    edge = g.stroke(g.bez((47, 6), (33, 2.5), (13, 7.5), (3, 28), n=16), 2.0, caps=False)
    return {"layers": [
        g.L(g.crescent(36, 36, 27, 175, 300, 9), g.solid("#ff2a48"), outline=False, bevel=False, blend="add", alpha=0.55),
        g.L(g.path(snath, grip), g.lin([(0, "#c89a70"), (0.5, "#8a5a38"), (1, "#3a2010")], 0, 6, 0, 62)),
        g.L(g.poly(*blade), g.lin([(0, "#f0f2f8"), (0.6, "#8a92a4"), (1, "#3a3e4c")], 0, 4, 0, 24)),
        g.L(edge, g.solid("#ff5070"), outline=False, bevel=False),
        g.L(g.circle(47, 9, 3.0, 16), g.mat("iron", 5, 13), outline=False),
    ], "glow_strength": 0.85}


# ---------------------------------------------------------------- Gladiator

def riposte(g):
    ux, uy, nx, ny, length = _axis(14, 50, 56, 8)
    tip = (56, 8)
    base = _at(14, 50, ux, uy, nx, ny, 9, 0)
    blade = g.poly(_at(14, 50, ux, uy, nx, ny, 9, 2.8), _at(14, 50, ux, uy, nx, ny, length - 7, 1.7), tip,
                   _at(14, 50, ux, uy, nx, ny, length - 7, -1.7), _at(14, 50, ux, uy, nx, ny, 9, -2.8))
    cup = g.path(g.arc(base[0], base[1], 8, 95, 335, 3.0), g.stroke([_at(14, 50, ux, uy, nx, ny, 9, 8.5),
                                                                     _at(14, 50, ux, uy, nx, ny, 9, -8.5)], 2.6))
    grip = g.stroke([(8, 56), base], 4.0, caps=False)
    return {"layers": [
        g.L(g.crescent(30, 34, 20, 100, 230, 6), g.lin([(0, "#fff4d0"), (1, "#c89030")], 10, 20, 30, 56),
            outline=False, bevel=False, blend="add", alpha=0.85),
        g.L(_arrowhead(g, 22.5, 52.8, 60, 6), g.solid("#ffe6a8"), outline=False, bevel=False, blend="add", alpha=0.9),
        g.L(grip, g.mat("leather", 44, 58)),
        g.L(g.circle(7, 57, 2.8, 16), g.mat("gold", 54, 60)),
        g.L(blade, g.lin([(0, "#ffffff"), (0.5, "#c4ccd8"), (1, "#5a6474")], 30, 24, 40, 34)),
        g.L(cup, g.mat("gold", 34, 52)),
        _spark(g, 56, 8, 7, "#fff6d0"),
    ], "glow_strength": 0.6}


def parry(g):
    s1 = g.glyph.sword(9, 57, 42, 21, blade=7, grip=10, guard=16)
    s2 = g.glyph.sword(55, 57, 22, 21, blade=7, grip=10, guard=16)
    layers = [g.L(g.glyph.burst(32, 25, 17, 5, 10, -90), g.solid("#ffe8a8"), outline=False, bevel=False, blend="add", alpha=0.85)]
    for s, flip in ((s1, 0), (s2, 1)):
        layers += [
            g.L(s["grip"], g.mat("leather", 40, 58)),
            g.L(s["pommel"], g.mat("bronze", 52, 60)),
            g.L(s["blade"], g.lin([(0, "#ffffff"), (0.5, "#c0c8d4"), (1, "#56606e")], 20 + flip * 20, 20, 40 - flip * 20, 44)),
            g.L(s["guard"], g.mat("bronze", 36, 52)),
        ]
    layers.append(_spark(g, 32, 25, 8, "#ffffff"))
    return layers


def sand_toss(g):
    e = g.glyph.eye(38, 22, 44, 19)
    lid = g.poly(*(g.bez((16, 22), (24, 5), (52, 5), (60, 22), n=16) + g.bez((60, 22), (50, 16.5), (26, 16.5), (16, 22), n=14)[1:-1]))
    lashes = g.path(*[g.stroke([(x, 18.6 + abs(x - 38) * 0.12), (x - 2 + (x - 38) * 0.14, 26)], 1.5) for x in (26, 32, 38, 44, 50)])
    grains = []
    pts = [(9, 57, 3.0), (16, 51, 2.6), (7, 47, 2.0), (22, 45, 2.8), (14, 41, 2.0), (28, 39, 2.2), (21, 36, 1.8),
           (33, 33, 1.8), (26, 31, 1.5), (11, 33, 1.5), (34, 44, 1.6), (4, 39, 1.4), (24, 54, 1.8), (38, 37, 1.4)]
    for x, y, r in pts:
        grains += g.circle(x, y, r, 12)
    cloud = g.path(g.circle(24, 42, 8, 24), g.circle(15, 49, 7, 24), g.circle(31, 36, 6, 20), g.circle(10, 56, 6, 20))
    return [
        g.L(cloud, g.solid("#f0d8a0", 0.45), outline=False, bevel=False),
        g.L(e["white"], g.lin([(0, "#fff8ec"), (1, "#d8b8a0")], 0, 10, 0, 34)),
        g.L(e["iris"], g.radial([(0, "#c8e0ff"), (0.6, "#3a78c0"), (1, "#14305a")], 38, 24, 9), outline=False),
        g.L(lid, g.lin([(0, "#f0c49e"), (1, "#8a5a3c")], 0, 6, 0, 22)),
        g.L(lashes, g.solid("#2a1a10"), outline=False, bevel=False),
        g.L(grains, g.lin([(0, "#fff0c0"), (1, "#c09040")], 0, 30, 0, 58)),
    ]


def dragnet(g):
    # siec: kwadrat obrocony o 45 stopni, liny rownolegle do bokow, obciazniki w rogach i na bokach
    c, h = (32.0, 30.0), 23.0
    corners = [(c[0], c[1] - h), (c[0] + h, c[1]), (c[0], c[1] + h), (c[0] - h, c[1])]
    def P(u, v):
        x0, y0 = corners[0]
        return (x0 + (corners[1][0] - x0) * u + (corners[3][0] - x0) * v,
                y0 + (corners[1][1] - y0) * u + (corners[3][1] - y0) * v)
    ropes = []
    for k in range(1, 5):
        t = k / 5.0
        ropes += g.stroke([P(t, 0), P(t, 0.5) , P(t, 1)], 1.7, caps=False)
        ropes += g.stroke([P(0, t), P(0.5, t), P(1, t)], 1.7, caps=False)
    border = g.stroke([P(0, 0), P(1, 0), P(1, 1), P(0, 1), P(0, 0)], 3.0)
    weights = []
    for (u, v), r in (((0, 0), 3.4), ((1, 0), 3.4), ((1, 1), 3.4), ((0, 1), 3.4), ((0.5, 0), 2.4), ((1, 0.5), 2.4),
                      ((0.5, 1), 2.4), ((0, 0.5), 2.4)):
        x, y = P(u, v)
        weights += g.circle(x, y, r, 16)
    pull = g.stroke(g.bez((32, 53), (30, 58), (20, 60), (8, 62), n=10), 2.0)
    return [
        g.L(g.path(ropes, border, pull), g.lin([(0, "#f0dcb0"), (1, "#8a6a3a")], 0, 6, 0, 62)),
        g.L(weights, g.mat("iron", 4, 58)),
    ]


def arena_stance(g):
    body = g.bez((17, 10), (32, 6), (47, 10), n=12)
    body += [(47, 54)]
    body += g.bez((47, 54), (32, 58), (17, 54), n=12)[1:-1]
    rim_inner = g.bez((20, 13), (32, 9.5), (44, 13), n=12) + [(44, 51.5)] + g.bez((44, 51.5), (32, 55), (20, 51.5), n=12)[1:-1]
    wings = g.path(g.stroke(g.bez((22, 22), (26, 30), (28, 30), n=8), 1.6), g.stroke(g.bez((42, 22), (38, 30), (36, 30), n=8), 1.6),
                   g.stroke(g.bez((22, 46), (26, 38), (28, 38), n=8), 1.6), g.stroke(g.bez((42, 46), (38, 38), (36, 38), n=8), 1.6))
    spine = g.path(g.stroke([(32, 12), (32, 26)], 2.2, caps=False), g.stroke([(32, 42), (32, 54)], 2.2, caps=False))
    return [
        g.L(g.poly(*body), g.mat("gold", 6, 58)),
        g.L(g.poly(*rim_inner), g.lin([(0, "#ff6a5a"), (0.5, "#c0201c"), (1, "#5a0a08")], 14, 10, 50, 56), outline=False),
        g.L(g.path(wings, spine), g.mat("gold", 10, 56), outline=False),
        g.L(g.circle(32, 34, 6.5, 28), g.mat("steel", 27, 41)),
        g.L(g.ellipse(30, 32, 2.4, 1.6, -30, 12), g.solid("#ffffff", 0.7), outline=False, bevel=False),
    ]


def counterattack(g):
    s = g.glyph.sword(16, 46, 58, 8, blade=7, grip=10, guard=16)
    sh = g.glyph.round_shield(22, 40, 17)
    return [
        g.L(s["blade"], g.lin([(0, "#ffffff"), (0.5, "#c0c8d4"), (1, "#56606e")], 34, 20, 44, 30)),
        g.L(s["guard"], g.mat("bronze", 20, 36)),
        _spark(g, 57, 9, 7.5, "#fff2c0"),
        g.L(sh["face"], g.mat("bronze", 24, 58)),
        g.L(sh["rim"], g.mat("iron", 22, 58)),
        g.L(sh["boss"], g.mat("steel", 34, 46)),
        g.L(g.path(*[g.circle(22 + 15.4 * math.cos(a), 40 + 15.4 * math.sin(a), 0.9, 8) for a in
                     [k * math.pi / 4 for k in range(8)]]), g.solid("#2a1c08"), outline=False, bevel=False),
    ]


def shield_toss(g):
    face = g.ellipse(40, 24, 17, 11, -25, 40)
    rim = g.ellipse(40, 24, 17, 11, -25, 40) + g.hole(g.ellipse(40, 24, 13.5, 8.2, -25, 40))
    boss = g.ellipse(40, 24, 4.6, 3.0, -25, 20)
    spins = g.path(g.arc(40, 24, 22, 150, 215, 2.0, taper=(0.4, 2.2)), g.arc(40, 24, 22, -30, 35, 2.0, taper=(0.4, 2.2)))
    back = g.bez((26, 38), (16, 46), (12, 54), (22, 58), n=14)
    return {"layers": [
        g.L(spins, g.solid("#ffe8b0"), outline=False, bevel=False, blend="add", alpha=0.9),
        g.L(g.stroke(back, 3.0, taper=(1.2, 3.6)), g.solid("#ffd890"), outline=False, bevel=False, blend="add", alpha=0.85),
        g.L(_arrowhead(g, 27, 57.5, 5, 6.5), g.solid("#ffe6b0"), outline=False, bevel=False, blend="add", alpha=0.95),
        g.L(face, g.mat("bronze", 13, 35)),
        g.L(rim, g.mat("steel", 13, 35), outline=False),
        g.L(boss, g.mat("gold", 21, 27), outline=False),
    ], "glow_strength": 0.6}


def blade_wall(g):
    blades = []
    for k in range(5):
        ang = -150 + k * 30
        a = math.radians(ang)
        ux, uy = math.cos(a), math.sin(a)
        nx, ny = -uy, ux
        cx, cy = 32, 56
        p0 = (cx + ux * 10, cy + uy * 10)
        p1 = (cx + ux * 46, cy + uy * 46)
        blades += g.poly((p0[0] + nx * 2.6, p0[1] + ny * 2.6), (p1[0] - ux * 6 + nx * 2.6, p1[1] - uy * 6 + ny * 2.6), p1,
                         (p1[0] - ux * 6 - nx * 2.6, p1[1] - uy * 6 - ny * 2.6), (p0[0] - nx * 2.6, p0[1] - ny * 2.6))
    hub = g.circle(32, 56, 7, 24)
    arrow = g.path(g.stroke([(4, 4), (14, 13)], 1.8), g.poly((15.5, 14.5), (11, 14), (14, 10.5)),
                   g.stroke([(4, 4), (2, 8)], 1.4), g.stroke([(4, 4), (8, 2)], 1.4))
    return [
        g.L(g.arc(32, 56, 42, -160, -20, 3.0), g.solid("#ffe2a0"), outline=False, bevel=False, blend="add", alpha=0.6),
        g.L(blades, g.radial([(0, "#4e5868"), (0.5, "#c8d0dc"), (1, "#ffffff")], 32, 56, 48)),
        g.L(hub, g.mat("bronze", 49, 63)),
        g.L(arrow, g.mat("wood", 2, 16)),
        _spark(g, 17, 16, 5, "#fff0c0"),
    ]


def salute_the_crowd(g):
    s = g.glyph.sword(32, 60, 32, 6, blade=8.5, grip=11, guard=20)
    spears = []
    for x0, y0, x1, y1 in ((2, 8, 16, 30), (62, 8, 48, 30)):
        ux, uy, nx, ny, length = _axis(x0, y0, x1, y1)
        spears += g.stroke([(x0, y0), (x1 - ux * 5, y1 - uy * 5)], 1.8, caps=False)
        spears += g.poly((x1, y1), _at(x0, y0, ux, uy, nx, ny, length - 6, 2.4), _at(x0, y0, ux, uy, nx, ny, length - 6, -2.4))
    return [
        g.L(g.glyph.burst(32, 22, 30, 9, 12, -90), g.solid("#ffd070"), outline=False, bevel=False, blend="add", alpha=0.45),
        g.L(spears, g.lin([(0, "#e8d0a0"), (1, "#8a6a3a")], 0, 6, 0, 32)),
        g.L(s["blade"], g.lin([(0, "#ffffff"), (0.5, "#c8d0dc"), (1, "#5a6474")], 26, 0, 38, 0)),
        g.L(s["fuller"], g.solid("#8a94a8", 0.7), outline=False, bevel=False),
        g.L(s["grip"], g.mat("leather", 48, 60)),
        g.L(s["guard"], g.mat("gold", 46, 52)),
        g.L(s["pommel"], g.mat("gold", 57, 63)),
        _spark(g, 32, 6, 6, "#ffffff"),
    ]


def colosseum(g):
    # gorny skraj: luk, a od x = 44 zrujnowane schodki jak w Koloseum
    top = [pt for pt in g.bez((6, 22), (32, 14), (58, 22), n=16) if pt[0] <= 44]
    top += [(46, 18.5), (49, 18.5), (49, 21.5), (53, 21.5), (53, 25), (58, 25)]
    body = top + [(58, 54)] + g.bez((58, 54), (32, 60), (6, 54), n=16)[1:]
    arches = []
    for tier, (y0, y1, r) in enumerate(((44, 55, 3.2), (30, 39, 2.8))):
        for k in range(5):
            x = 12.5 + k * 9.8
            shift = (abs(x - 32) / 26.0) ** 2 * 2.5
            yy0, yy1 = y0 + shift - tier * 0.5, y1 + shift
            arches += g.path(g.rect(x - r, yy0, x + r, yy1), g.circle(x, yy0, r, 14))
    bands = g.path(g.stroke(g.bez((6, 41), (32, 35.5), (58, 41), n=14), 1.6, caps=False),
                   g.stroke(g.bez((6, 27), (32, 21), (58, 27), n=14), 1.4, caps=False))
    return [
        g.L(g.poly(*body) + g.hole(arches), g.lin([(0, "#fff0c8"), (0.5, "#d0aa6a"), (1, "#6a4a22")], 0, 14, 0, 60)),
        g.L(arches, g.lin([(0, "#2a1a08"), (1, "#0c0804")], 0, 28, 0, 58), outline=False, bevel=False),
        g.L(bands, g.solid("#5a3c18", 0.75), outline=False, bevel=False),
    ]


def perfect_guard(g):
    sh = g.glyph.round_shield(32, 33, 20)
    rays = []
    for k in range(8):
        a = math.radians(k * 45 - 90)
        rays += g.stroke([(32 + 23 * math.cos(a), 33 + 23 * math.sin(a)), (32 + 29 * math.cos(a), 33 + 29 * math.sin(a))], 2.6,
                         taper=(2.8, 0.6))
    return {"layers": [
        g.L(g.ring(32, 33, 25, 21.5), g.solid("#ffe080"), outline=False, bevel=False, blend="add", alpha=0.7),
        g.L(rays, g.solid("#fff0b0"), outline=False, bevel=False, blend="add", alpha=0.95),
        g.L(sh["face"], g.lin([(0, "#f0f4fa"), (0.5, "#a0aabb"), (1, "#3e4656")], 14, 14, 50, 52)),
        g.L(sh["rim"], g.mat("gold", 12, 54)),
        g.L(g.star(32, 33, 8.5, 3.4, 4, -90), g.mat("gold", 24, 42), outline=False),
    ], "glow": "#ffe080", "glow_strength": 0.7}


def undefeated(g):
    crest = _helm_crest(g, 32, 2, 40, 18)
    dome = g.bez((12, 40), (10, 10), (54, 10), (52, 40), n=20)
    dome = g.poly(*(dome + [(52, 42), (12, 42)]))
    brim = g.path(g.poly(*(g.bez((3, 44), (14, 37), (50, 37), (61, 44), n=16) + g.bez((61, 44), (52, 48), (12, 48), (3, 44), n=16)[1:-1])))
    visor = g.poly(*(g.bez((17, 24), (32, 20), (47, 24), n=12) + [(47, 50)] + g.bez((47, 50), (40, 60), (24, 60), (17, 50), n=12)[1:]))
    holes = []
    for row in range(6):
        for col in range(5):
            x, y = 22.5 + col * 4.75, 28.5 + row * 4.6
            if y > 50 and (col == 0 or col == 4):
                continue
            holes += g.circle(x, y, 1.45, 10)
    return {"layers": [
        g.L(g.glyph.burst(32, 34, 31, 13, 12, -90), g.solid("#ffd060"), outline=False, bevel=False, blend="add", alpha=0.45),
        g.L(crest, g.lin([(0, "#ff7a6a"), (0.5, "#d0201c"), (1, "#6a0806")], 0, 0, 0, 22)),
        g.L(dome, g.mat("bronze", 8, 44)),
        g.L(brim, g.mat("gold", 36, 48)),
        g.L(visor + g.hole(holes), g.lin([(0, "#fff0c8"), (0.5, "#c8a060"), (1, "#5a3a12")], 0, 20, 0, 60)),
        g.L(holes, g.solid("#120a04"), outline=False, bevel=False),
    ], "glow_strength": 0.7}


# ---------------------------------------------------------------- Champion

def valiant_strike(g):
    s = g.glyph.sword(10, 9, 47, 46, blade=8.5, grip=11, guard=20)
    return {"layers": [
        g.L(g.glyph.burst(48, 47, 17, 5.5, 8, -90), g.solid("#ffe070"), outline=False, bevel=False, blend="add", alpha=0.9),
        g.L(g.crescent(28, 32, 24, 20, 120, 6), g.solid("#ffd860"), outline=False, bevel=False, blend="add", alpha=0.55),
        g.L(s["blade"], g.lin([(0, "#ffffff"), (0.5, "#d0d4e4"), (1, "#5a5e78")], 30, 20, 20, 30)),
        g.L(s["fuller"], g.solid("#ffd860", 0.8), outline=False, bevel=False),
        g.L(s["grip"], g.mat("leather", 4, 22)),
        g.L(s["guard"], g.mat("gold", 10, 30)),
        g.L(s["pommel"], g.mat("gold", 5, 13)),
        _spark(g, 48, 47, 7, "#ffffff"),
    ], "glow_strength": 0.55}


def fortitude(g):
    capital = g.path(g.rrect(14, 9, 50, 14, 2), g.circle(15, 15.5, 4.2, 20), g.circle(49, 15.5, 4.2, 20), g.rect(18, 13, 46, 19))
    shaft = g.poly((20, 19), (44, 19), (42.5, 49), (21.5, 49))
    base = g.path(g.rrect(17, 49, 47, 53.5, 1.5), g.rrect(14, 53, 50, 58, 1.5))
    flutes = []
    for k in range(5):
        x0 = 23.5 + k * 4.25
        x1 = 24.3 + k * 3.85
        flutes += g.stroke([(x0, 22), (x1, 46)], 1.2, caps=False)
    volutes = g.path(g.ring(15, 15.5, 2.6, 1.2), g.ring(49, 15.5, 2.6, 1.2))
    marble = lambda y0, y1: g.lin([(0, "#ffffff"), (0.6, "#d0cce0"), (1, "#7a7494")], 0, y0, 0, y1)
    return [
        g.L(g.ellipse(32, 30, 22, 26, 0, 40), g.solid("#ffd860"), outline=False, bevel=False, blend="add", alpha=0.18),
        g.L(shaft, g.lin([(0, "#8a84a4"), (0.3, "#ffffff"), (0.7, "#d8d4e8"), (1, "#8a84a4")], 20, 0, 44, 0)),
        g.L(flutes, g.solid("#7a7494", 0.55), outline=False, bevel=False),
        g.L(capital, marble(8, 20)),
        g.L(volutes, g.solid("#6a6488"), outline=False, bevel=False),
        g.L(base, marble(48, 58)),
    ]


def taunt(g):
    # rzucona rekawica: mankiet, grzbiet dloni, cztery palce, kciuk - potem obrot calosci
    cuff = g.poly((6, 24), (22, 27), (22, 41), (6, 46))
    back = g.rrect(20, 26, 38, 42, 5)
    fingers = []
    for k, (y, ln) in enumerate(((28.5, 15), (32.5, 17), (36.5, 16), (40, 13))):
        fingers += g.stroke([(36, y), (36 + ln * 0.55, y + 0.6), (36 + ln, y + 2.4)], 4.0)
    thumb = g.stroke([(27, 26.5), (33, 21.5), (39, 21)], 4.2)
    plates = g.path(g.stroke([(25, 27), (25, 41)], 1.2, caps=False), g.stroke([(30, 27), (30, 41)], 1.2, caps=False),
                    g.stroke([(10, 26), (10, 44)], 1.2, caps=False))
    knuckles = g.path(*[g.circle(37, y, 1.4, 10) for y in (28.5, 32.5, 36.5, 40)])
    rot = lambda p: g.move(g.rotate(p, 32, 30, 34), 2, -2)
    impact = g.path(g.stroke([(36, 58), (28, 62)], 1.6), g.stroke([(46, 57), (46, 62)], 1.6), g.stroke([(55, 54), (62, 58)], 1.6))
    return [
        g.L(g.ellipse(44, 57, 16, 3.6, 0, 28), g.solid("#ffd860"), outline=False, bevel=False, blend="add", alpha=0.45),
        g.L(impact, g.solid("#ffe8a0"), outline=False, bevel=False, blend="add", alpha=0.9),
        g.L(rot(g.path(cuff, back, fingers, thumb)), g.lin([(0, "#ffffff"), (0.45, "#b8bcd0"), (1, "#4a4e66")], 10, 10, 50, 56)),
        g.L(rot(plates), g.solid("#3a3e56", 0.8), outline=False, bevel=False),
        g.L(rot(knuckles), g.mat("gold", 20, 50), outline=False),
        g.L(rot(g.stroke([(6, 24), (6, 46)], 2.2, caps=False)), g.mat("gold", 20, 50), outline=False),
    ]


def impale(g):
    ux, uy, nx, ny, length = _axis(5, 59, 58, 6)
    head = g.poly((58, 6), _at(5, 59, ux, uy, nx, ny, length - 11, 6.4), _at(5, 59, ux, uy, nx, ny, length - 18, 2.6),
                  _at(5, 59, ux, uy, nx, ny, length - 18, -2.6), _at(5, 59, ux, uy, nx, ny, length - 11, -6.4))
    shaft = g.stroke([(5, 59), _at(5, 59, ux, uy, nx, ny, length - 17, 0)], 4.8)
    socket = g.stroke([_at(5, 59, ux, uy, nx, ny, length - 22, 0), _at(5, 59, ux, uy, nx, ny, length - 16, 0)], 6.0, caps=False)
    return {"layers": [
        g.L(g.glyph.burst(23, 41, 12, 4, 8, -70), g.solid("#ffd060"), outline=False, bevel=False, blend="add", alpha=0.85),
        g.L(g.glyph.burst(38, 25, 10, 3.5, 8, -60), g.solid("#ffd060"), outline=False, bevel=False, blend="add", alpha=0.85),
        g.L(shaft, g.mat("wood", 8, 58)),
        g.L(socket, g.mat("gold", 10, 22)),
        g.L(head, g.lin([(0, "#ffffff"), (0.5, "#c8ccdc"), (1, "#5a5e78")], 44, 4, 54, 14)),
        _spark(g, 23, 41, 4.5, "#ffffff"), _spark(g, 38, 25, 4, "#ffffff"),
    ], "glow_strength": 0.55}


def _heater(g, cx, cy, w, h):
    return g.glyph.heater_shield(cx, cy, w, h)


def goading_presence(g):
    outer = _heater(g, 32, 33, 26, 30)
    inner = _heater(g, 32, 32.6, 20, 24)
    return {"layers": [
        g.L(g.ring(32, 33, 28.5, 26.5), g.solid("#ffd860"), outline=False, bevel=False, blend="add", alpha=0.45),
        g.L(g.ring(32, 33, 23, 20.6), g.solid("#ffe080"), outline=False, bevel=False, blend="add", alpha=0.8),
        g.L(outer, g.mat("gold", 18, 50)),
        g.L(inner, g.lin([(0, "#9a7ae0"), (0.6, "#4a2a9a"), (1, "#1e0e48")], 0, 20, 0, 46), outline=False),
        g.L(g.star(32, 31, 6.5, 2.6, 5, -90), g.mat("gold", 24, 38), outline=False),
    ], "glow_strength": 0.6}


def unyielding(g):
    s = g.glyph.sword(32, 5, 32, 50, blade=9, grip=11, guard=22)
    slab = g.poly((2, 48), (24, 45), (40, 46), (62, 48), (62, 62), (2, 62))
    cracks = g.path(g.glyph.crack([(32, 49), (20, 55), (8, 60)], 2.4, 0.6), g.glyph.crack([(32, 49), (44, 54), (57, 61)], 2.4, 0.6),
                    g.glyph.crack([(32, 49), (33, 62)], 2.2, 0.8))
    return [
        g.L(g.glyph.burst(32, 15, 15, 6, 10, -90), g.solid("#ffd860"), outline=False, bevel=False, blend="add", alpha=0.55),
        g.L(slab, g.mat("stone", 44, 62)),
        g.L(cracks, g.solid("#0c0a10"), outline=False, bevel=False),
        g.L(s["blade"], g.lin([(0, "#ffffff"), (0.5, "#c8ccdc"), (1, "#5a5e78")], 27, 0, 37, 0)),
        g.L(s["fuller"], g.solid("#8a8eaa", 0.7), outline=False, bevel=False),
        g.L(s["grip"], g.mat("leather", 6, 17)),
        g.L(s["guard"], g.mat("gold", 13, 20)),
        g.L(s["pommel"], g.mat("gold", 2, 8)),
    ]


def heroic_leap(g):
    trail = g.bez((6, 52), (12, 6), (40, 2), (47, 40), n=24)
    crater = g.ellipse(48, 52, 13, 4.2, 0, 28)
    debris = []
    for x, y, r, a in ((34, 44, 2.4, 20), (60, 42, 2.2, 50), (38, 38, 1.6, 10), (57, 36, 1.6, 70)):
        debris += g.rotate(g.rect(x - r, y - r, x + r, y + r), a, x, y)
    return {"layers": [
        g.L(g.stroke(trail, 5.0, taper=(1.6, 6.5)), g.lin([(0, "#fff4c0"), (1, "#ffc040")], 6, 52, 47, 40),
            outline=False, bevel=False, blend="add", alpha=0.95),
        g.L(_arrowhead(g, 47.5, 43, 82, 7), g.mat("gold", 36, 50)),
        g.L(crater, g.lin([(0, "#2a1e3a"), (1, "#0a0614")], 0, 48, 0, 56)),
        g.L(g.glyph.burst(48, 50, 15, 5, 9, -90), g.solid("#ffd860"), outline=False, bevel=False, blend="add", alpha=0.85),
        g.L(debris, g.mat("stone", 34, 46)),
    ], "glow_strength": 0.6}


def banner_of_valor(g):
    pole = g.stroke([(17, 6), (17, 62)], 3.6)
    bar = g.stroke([(15, 12), (52, 12)], 2.8)
    cloth = g.poly((19, 13), (50, 13), (50, 50), (34.5, 41), (19, 50))
    trim = g.poly((19, 13), (50, 13), (50, 50), (34.5, 41), (19, 50)) + \
        g.hole(g.poly((22, 16), (47, 16), (47, 45), (34.5, 37.5), (22, 45)))
    laurel = []
    for k in range(5):
        a = 200 + k * 22
        x, y = 34.5 + 9 * math.cos(math.radians(a)), 27 + 9 * math.sin(math.radians(a))
        laurel += _leaf(g, x, y, 5.5, 1.8, a + 90)
        a2 = 340 - k * 22
        x, y = 34.5 + 9 * math.cos(math.radians(a2)), 27 + 9 * math.sin(math.radians(a2))
        laurel += _leaf(g, x, y, 5.5, 1.8, a2 - 90)
    return [
        g.L(pole, g.mat("wood", 6, 62)),
        g.L(bar, g.mat("gold", 10, 14)),
        g.L(g.path(g.circle(17, 5, 3.4, 20), g.circle(53, 12, 2.4, 16)), g.mat("gold", 1, 15)),
        g.L(cloth, g.lin([(0, "#b08af0"), (0.5, "#5a32b0"), (1, "#24104e")], 16, 10, 48, 50)),
        g.L(trim, g.mat("gold", 12, 50), outline=False),
        g.L(laurel, g.mat("gold", 16, 38), outline=False),
        g.L(g.star(34.5, 27, 4.4, 1.8, 5, -90), g.solid("#fff0b0"), outline=False),
    ]


def aegis_of_glory(g):
    """Ikona dla propozycji Aegis of Glory (id 908) - podmienic w ICONS, jesli user wybierze zamiane."""
    sh = g.glyph.round_shield(32, 33, 21)
    rays = g.glyph.burst(32, 33, 31, 18, 16, -90)
    return {"layers": [
        g.L(rays, g.solid("#ffd860"), outline=False, bevel=False, blend="add", alpha=0.6),
        g.L(sh["face"], g.lin([(0, "#fff6c8"), (0.5, "#f0c040"), (1, "#7a4c0e")], 14, 14, 50, 52)),
        g.L(sh["rim"], g.mat("gold", 12, 54)),
        g.L(g.star(32, 33, 9.5, 3.8, 5, -90), g.lin([(0, "#ffffff"), (1, "#c8a8ff")], 0, 24, 0, 42), outline=False),
    ], "glow_strength": 0.7}


def conqueror(g):
    leaves = []
    for side in (-1, 1):
        for k in range(7):
            a = 90 + side * (22 + k * 21)
            x, y = 32 + 19 * math.cos(math.radians(a)), 32 + 19 * math.sin(math.radians(a))
            tang = a + 90 * side
            leaves += _leaf(g, x + 3.2 * math.cos(math.radians(a)), y + 3.2 * math.sin(math.radians(a)), 9, 3.0, tang - side * 30)
            leaves += _leaf(g, x - 3.0 * math.cos(math.radians(a)), y - 3.0 * math.sin(math.radians(a)), 8, 2.6, tang + side * 30)
    stems = g.path(g.arc(32, 32, 19, 112, 247, 1.6), g.arc(32, 32, 19, -67, 68, 1.6))
    ribbon = g.path(g.poly((27, 50), (32, 53), (25, 62), (22, 58)), g.poly((37, 50), (32, 53), (39, 62), (42, 58)),
                    g.circle(32, 51.5, 3.2, 16))
    return [
        g.L(g.circle(32, 32, 13, 32), g.solid("#ffd860"), outline=False, bevel=False, blend="add", alpha=0.18),
        g.L(stems, g.mat("gold", 12, 52)),
        g.L(leaves, g.lin([(0, "#fff3b8"), (0.45, "#f2c452"), (1, "#7a4a0e")], 0, 8, 0, 56)),
        g.L(ribbon, g.lin([(0, "#c8a0ff"), (1, "#3a1a7a")], 0, 48, 0, 62)),
    ]


def crowning_blow(g):
    crown = g.poly((9, 60), (9, 40), (20, 49), (32, 34), (44, 49), (55, 40), (55, 60))
    band = g.rect(9, 53, 55, 60)
    s = g.glyph.sword(32, 3, 32, 46, blade=8.5, grip=10, guard=22)
    tips = g.path(g.circle(9, 38.5, 3.0, 16), g.circle(55, 38.5, 3.0, 16), g.circle(32, 32.5, 3.2, 16))
    gems = g.path(g.circle(20, 56.5, 2.0, 12), g.circle(32, 56.5, 2.2, 12), g.circle(44, 56.5, 2.0, 12))
    return {"layers": [
        g.L(g.glyph.burst(32, 44, 26, 9, 12, -90), g.solid("#ffe890"), outline=False, bevel=False, blend="add", alpha=0.5),
        g.L(s["blade"], g.lin([(0, "#ffffff"), (0.5, "#c8ccdc"), (1, "#5a5e78")], 27, 0, 37, 0)),
        g.L(s["fuller"], g.solid("#ffd860", 0.8), outline=False, bevel=False),
        g.L(s["grip"], g.mat("leather", 4, 14)),
        g.L(s["guard"], g.mat("gold", 10, 17)),
        g.L(s["pommel"], g.mat("gold", 0, 6)),
        g.L(g.path(crown, tips), g.mat("gold", 32, 60)),
        g.L(band, g.mat("gold", 52, 61), outline=False),
        g.L(gems, g.radial([(0, "#e8d0ff"), (1, "#5a2ab0")], 32, 55, 14), outline=False),
        _spark(g, 32, 35, 6, "#ffffff"),
    ], "glow_strength": 0.55}


def renown(g):
    ribbon_l = g.poly((14, 2), (26, 2), (36, 34), (28, 38))
    ribbon_r = g.poly((50, 2), (38, 2), (28, 34), (36, 38))
    stripe_l = g.poly((18, 2), (22, 2), (32.5, 35.5), (30.5, 36.5))
    stripe_r = g.poly((46, 2), (42, 2), (31.5, 35.5), (33.5, 36.5))
    medal = g.circle(32, 44, 13, 40)
    inner = g.ring(32, 44, 10.5, 9.4)
    return [
        g.L(ribbon_l, g.lin([(0, "#b890ff"), (1, "#3a1a80")], 0, 2, 0, 38)),
        g.L(ribbon_r, g.lin([(0, "#9a6ae8"), (1, "#2a1060")], 0, 2, 0, 38)),
        g.L(g.path(stripe_l, stripe_r), g.mat("gold", 2, 38), outline=False),
        g.L(medal, g.mat("gold", 30, 58)),
        g.L(inner, g.solid("#7a4a0e", 0.7), outline=False, bevel=False),
        g.L(g.star(32, 44, 7.5, 3.0, 5, -90), g.lin([(0, "#fffbe0"), (1, "#e0a830")], 0, 36, 0, 52), outline=False),
    ]


def living_legend(g):
    crest = _helm_crest(g, 32, 3, 34, 15)
    helm = g.bez((14, 30), (12, 12), (52, 12), (50, 30), n=20)
    helm += [(51, 46), (44, 58), (36, 58), (36, 44), (28, 44), (28, 58), (20, 58), (13, 46)]
    hole = g.path(g.poly((18, 31), (30, 33), (30, 37), (34, 37), (34, 33), (46, 31), (46, 35), (35, 39), (35, 44), (29, 44),
                         (29, 39), (18, 35)))
    brow = g.stroke(g.bez((16, 29), (32, 25), (48, 29), n=12), 1.6, caps=False)
    return {"layers": [
        g.L(g.ring(32, 31, 29, 26.5), g.solid("#ffe080"), outline=False, bevel=False, blend="add", alpha=0.75),
        g.L(g.glyph.burst(32, 31, 31, 22, 16, -90), g.solid("#ffd860"), outline=False, bevel=False, blend="add", alpha=0.3),
        g.L(crest, g.lin([(0, "#c8a0ff"), (0.5, "#6a3ad0"), (1, "#2a1060")], 0, 0, 0, 20)),
        g.L(g.poly(*helm) + g.hole(hole), g.mat("gold", 10, 58)),
        g.L(hole, g.solid("#0a0616"), outline=False, bevel=False),
        g.L(brow, g.solid("#7a4a0e", 0.8), outline=False, bevel=False),
    ], "glow_strength": 0.7}


ICONS = {
    701: ("slayer", slash), 702: ("slayer", blood_leech), 703: ("slayer", culling_strike),
    704: ("slayer", sever), 705: ("slayer", vital_drain), 706: ("slayer", merciless),
    707: ("slayer", overkill), 708: ("slayer", endless_hunger), 709: ("slayer", headhunt),
    710: ("slayer", massacre), 711: ("slayer", bloodbound), 712: ("slayer", death_dealer),
    801: ("gladiator", riposte), 802: ("gladiator", parry), 803: ("gladiator", sand_toss),
    804: ("gladiator", dragnet), 805: ("gladiator", arena_stance), 806: ("gladiator", counterattack),
    807: ("gladiator", shield_toss), 808: ("gladiator", blade_wall), 809: ("gladiator", salute_the_crowd),
    810: ("gladiator", colosseum), 811: ("gladiator", perfect_guard), 812: ("gladiator", undefeated),
    901: ("champion", valiant_strike), 902: ("champion", fortitude), 903: ("champion", taunt),
    904: ("champion", impale), 905: ("champion", goading_presence), 906: ("champion", unyielding),
    907: ("champion", heroic_leap), 908: ("champion", banner_of_valor), 909: ("champion", conqueror),
    910: ("champion", crowning_blow), 911: ("champion", renown), 912: ("champion", living_legend),
}
