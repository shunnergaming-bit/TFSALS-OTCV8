# -*- coding: utf-8 -*-
"""
Ikony czarow Shadowa (id 1301-1512) - motywy z notes/28-czary-shadow.md, kolumna "Ikona".

    python3 client/make-spell-icons.py --only shadow [--preview plik.png]

Assassin: grafit i chlodny fiolet (sztylety, kaptur, dym); Saboteur: oliwka i bursztyn
(pulapki, miny, wybuchy); Trickster: morska zielen i turkus (iluzje, lustra, karty).
Brakujace we wspolnych glifach ksztalty (sztylet, kaptur, sylwetka, dym, mina, beczka...)
sa rysowane tutaj z prymitywow g.poly / g.bez / g.stroke.
"""

import math

PALETTES = {
    "assassin": {"dark": "#0b0712", "mid": "#3a2452", "glow": "#b47cff", "rim": "#c4a8e8"},
    "saboteur": {"dark": "#110e04", "mid": "#4a4418", "glow": "#ffc83a", "rim": "#d8c880"},
    "trickster": {"dark": "#03110f", "mid": "#12504a", "glow": "#4cf0d0", "rim": "#98e0d0"},
}

VIOLET = "#c89cff"
TEAL = "#7ff8e0"


# ---------------------------------------------------------------- pomocnicze ksztalty

def _unit(x0, y0, x1, y1):
    dx, dy = x1 - x0, y1 - y0
    length = math.hypot(dx, dy) or 1.0
    return dx / length, dy / length, length


def _cut(g, solid, holes):
    """Ksztalt z dziurami. Uwaga: g.path(x, g.hole(y)) gubi dziure - path() odwraca ja z powrotem
    na zgodna orientacje - dlatego dziury doklejamy do gotowej listy wielokatow."""
    return g.path(solid) + g.hole(holes)


def _dagger(g, x0, y0, x1, y1, w=7.0, grip=10.0, guard=13.0):
    """Sztylet od glowicy (x0, y0) do sztychu (x1, y1): ostrze w ksztalcie liscia.
    Zwraca czesci: blade, half (jasniejsza polowa ostrza), ridge, guard, grip, pommel."""
    ux, uy, length = _unit(x0, y0, x1, y1)
    nx, ny = -uy, ux
    gx, gy = x0 + ux * grip, y0 + uy * grip
    hw = w / 2.0
    bl = length - grip
    mx, my = gx + ux * bl * 0.45, gy + uy * bl * 0.45
    left = g.bez((gx + nx * hw, gy + ny * hw), (mx + nx * hw * 1.25, my + ny * hw * 1.25), (x1, y1), n=14)
    right = g.bez((x1, y1), (mx - nx * hw * 1.25, my - ny * hw * 1.25), (gx - nx * hw, gy - ny * hw), n=14)
    return {
        "blade": g.poly(*(left + right[1:])),
        "half": g.poly(*(left + [(gx + ux * 1.0, gy + uy * 1.0)])),
        "ridge": g.stroke([(gx + ux * 2, gy + uy * 2), (x1 - ux * 5, y1 - uy * 5)], max(1.0, w * 0.16), taper=(w * 0.2, 0.4)),
        "guard": g.stroke([(gx + nx * guard / 2 - ux, gy + ny * guard / 2 - uy), (gx - ux * 0.5, gy - uy * 0.5),
                           (gx - nx * guard / 2 - ux, gy - ny * guard / 2 - uy)], 3.4),
        "grip": g.stroke([(x0 + ux * 2.5, y0 + uy * 2.5), (gx - ux * 1.0, gy - uy * 1.0)], 3.8, caps=False),
        "pommel": g.circle(x0, y0, 2.9, 20),
    }


def _dagger_layers(g, d, y0=8, y1=56, edge=VIOLET, grip="leather"):
    return [
        g.L(d["grip"], g.mat(grip, y0, y1)),
        g.L(d["blade"], g.mat("steel", y0, y1)),
        g.L(d["half"], g.solid("#ffffff", 0.32), outline=False, bevel=False),
        g.L(d["ridge"], g.solid(edge), outline=False, bevel=False, blend="add", alpha=0.75),
        g.L(d["guard"], g.mat("iron", y0, y1)),
        g.L(d["pommel"], g.mat("iron", y0, y1)),
    ]


def _figure(g, cx, cy, s=1.0):
    """Postac w kapturze i plaszczu (od cy-25s do cy+24s): {body, face, eyes}."""
    pts = g.bez((cx - 15 * s, cy + 24 * s), (cx - 13 * s, cy + 6 * s), (cx - 11 * s, cy - 4 * s), (cx - 8 * s, cy - 7 * s), n=10)
    pts += g.bez((cx - 8 * s, cy - 7 * s), (cx - 11 * s, cy - 16 * s), (cx - 5 * s, cy - 25 * s), (cx + 2 * s, cy - 25 * s), n=12)[1:]
    pts += g.bez((cx + 2 * s, cy - 25 * s), (cx + 9 * s, cy - 22 * s), (cx + 10 * s, cy - 14 * s), (cx + 8 * s, cy - 7 * s), n=10)[1:]
    pts += g.bez((cx + 8 * s, cy - 7 * s), (cx + 11 * s, cy - 4 * s), (cx + 13 * s, cy + 6 * s), (cx + 15 * s, cy + 24 * s), n=10)[1:]
    face = g.ellipse(cx + 0.5 * s, cy - 13 * s, 4.6 * s, 5.6 * s, 0, 24)
    eyes = g.path(g.ellipse(cx - 1.4 * s, cy - 13.5 * s, 1.3 * s, 0.8 * s, 10, 10),
                  g.ellipse(cx + 2.6 * s, cy - 13.5 * s, 1.3 * s, 0.8 * s, -10, 10))
    return {"body": g.poly(*pts), "face": face, "eyes": eyes}


def _hood(g, cx, cy, s=1.0):
    """Duzy kaptur (glowa i ramiona): {hood, face, eyes} - face to dziura na twarz."""
    pts = g.bez((cx - 24 * s, cy + 26 * s), (cx - 22 * s, cy + 12 * s), (cx - 18 * s, cy + 6 * s), (cx - 15 * s, cy + 2 * s), n=10)
    pts += g.bez((cx - 15 * s, cy + 2 * s), (cx - 19 * s, cy - 14 * s), (cx - 8 * s, cy - 27 * s), (cx + 4 * s, cy - 28 * s), n=16)[1:]
    pts += g.bez((cx + 4 * s, cy - 28 * s), (cx + 16 * s, cy - 24 * s), (cx + 19 * s, cy - 10 * s), (cx + 15 * s, cy + 2 * s), n=14)[1:]
    pts += g.bez((cx + 15 * s, cy + 2 * s), (cx + 18 * s, cy + 6 * s), (cx + 22 * s, cy + 12 * s), (cx + 24 * s, cy + 26 * s), n=10)[1:]
    face = g.bez((cx - 10 * s, cy - 2 * s), (cx - 12 * s, cy - 16 * s), (cx - 2 * s, cy - 20 * s), (cx + 1 * s, cy - 20 * s), n=12)
    face += g.bez((cx + 1 * s, cy - 20 * s), (cx + 4 * s, cy - 20 * s), (cx + 13 * s, cy - 16 * s), (cx + 10 * s, cy - 2 * s), n=12)[1:]
    face += g.bez((cx + 10 * s, cy - 2 * s), (cx + 6 * s, cy + 7 * s), (cx - 6 * s, cy + 7 * s), (cx - 10 * s, cy - 2 * s), n=12)[1:-1]
    eyes = g.path(g.poly((cx - 8 * s, cy - 8 * s), (cx - 2 * s, cy - 6.5 * s), (cx - 7 * s, cy - 5 * s)),
                  g.poly((cx + 8 * s, cy - 8 * s), (cx + 2 * s, cy - 6.5 * s), (cx + 7 * s, cy - 5 * s)))
    return {"hood": g.poly(*pts), "face": g.poly(*face), "eyes": eyes}


def _cloud(g, cx, cy, r):
    """Klab dymu z kilku kol."""
    return g.path(g.circle(cx, cy, r, 32), g.circle(cx - r * 0.95, cy + r * 0.35, r * 0.7, 28),
                  g.circle(cx + r * 0.95, cy + r * 0.3, r * 0.75, 28), g.circle(cx - r * 0.45, cy - r * 0.55, r * 0.65, 28),
                  g.circle(cx + r * 0.5, cy - r * 0.5, r * 0.6, 28), g.rrect(cx - r * 1.5, cy + r * 0.1, cx + r * 1.6, cy + r * 0.95, r * 0.4))


def _clip(pth, a, b, c):
    """Przycina sciezke do polplaszczyzny a*x + b*y <= c (Sutherland-Hodgman, kazdy wielokat osobno)."""
    out = []
    for p in pth:
        res = []
        n = len(p)
        for i in range(n):
            cur, prev = p[i], p[i - 1]
            dc, dp = a * cur[0] + b * cur[1] - c, a * prev[0] + b * prev[1] - c
            if dc <= 0:
                if dp > 0:
                    t = dp / (dp - dc)
                    res.append((prev[0] + (cur[0] - prev[0]) * t, prev[1] + (cur[1] - prev[1]) * t))
                res.append(cur)
            elif dp <= 0:
                t = dp / (dp - dc)
                res.append((prev[0] + (cur[0] - prev[0]) * t, prev[1] + (cur[1] - prev[1]) * t))
        if len(res) >= 3:
            out.append(res)
    return out


def _spark(g, cx, cy, r, color="#fff0c0", alpha=0.95):
    return g.L(g.glyph.burst(cx, cy, r, r * 0.3, 4, -90), g.solid(color), outline=False, bevel=False, blend="add", alpha=alpha)


def _boom(g, cx, cy, r, n=10, rot=-90.0):
    """Wybuch: gwiazda w trzech barwach (zewnatrz pomarancz, srodek zolty, rdzen bialy)."""
    return [
        g.L(g.glyph.burst(cx, cy, r, r * 0.5, n, rot), g.radial([(0, "#ffe070"), (0.6, "#ff8a1c"), (1, "#c0300a")], cx, cy, r)),
        g.L(g.glyph.burst(cx, cy, r * 0.62, r * 0.32, n, rot + 180.0 / n), g.solid("#fff2a0"), outline=False, bevel=False),
        g.L(g.circle(cx, cy, r * 0.24, 16), g.solid("#ffffff"), outline=False, bevel=False, blend="add", alpha=0.9),
    ]


def _fuse_spark(g, x, y, r=5.0):
    return [g.L(g.glyph.burst(x, y, r * 1.6, r * 0.5, 8, -80), g.solid("#ffb040"), outline=False, bevel=False, blend="add", alpha=0.8),
            _spark(g, x, y, r, "#fff6d0", 1.0)]


OLIVE = [(0, "#c8c890"), (0.45, "#7c7c42"), (1, "#2e2e14")]


def _olive(g, y0, y1):
    return g.vgrad(OLIVE, y0, y1)


# ---------------------------------------------------------------- Assassin

def backstab(g):
    d = _dagger(g, 47, 9, 21, 45, w=8.5, grip=11, guard=15)
    return {"layers": [
        g.L(g.crescent(30, 26, 25, 95, 175, 6), g.solid(VIOLET), outline=False, bevel=False, blend="add", alpha=0.55),
        g.L(g.glyph.burst(18, 48, 14, 4.2, 8, -75), g.solid("#e6d0ff"), outline=False, bevel=False, blend="add", alpha=0.9),
    ] + _dagger_layers(g, d) + [_spark(g, 17, 49, 5, "#ffffff")], "glow_strength": 0.7}


def nightcloak(g):
    h = _hood(g, 32, 34, 1.0)
    return {"layers": [
        g.L(g.path(g.ellipse(14, 58, 14, 4, 0, 24), g.ellipse(50, 59, 14, 4, 0, 24)), g.solid("#8a6ab8"), outline=False,
            bevel=False, blend="add", alpha=0.35),
        g.L(_cut(g, h["hood"], h["face"]), g.lin([(0, "#8e6ab8"), (0.55, "#4a2e6a"), (1, "#1c1028")], 20, 6, 44, 60)),
        g.L(h["face"], g.radial([(0, "#1a0f26"), (1, "#05030a")], 32, 24, 14), outline=False, bevel=False),
        g.L(g.stroke(g.bez((24, 8), (31, 5), (40, 8), n=8), 1.6), g.solid("#c8a8f0", 0.6), outline=False, bevel=False),
        g.L(h["eyes"], g.solid("#d8b0ff"), outline=False, bevel=False, blend="add", alpha=1.0),
        g.L(g.path(g.circle(27.5, 26.5, 3.5, 16), g.circle(36.5, 26.5, 3.5, 16)), g.solid("#a060ff"), outline=False,
            bevel=False, blend="add", alpha=0.35),
    ], "glow_strength": 0.6}


def twin_fangs(g):
    a = _dagger(g, 13, 53, 47, 13, w=7.5, grip=11, guard=13)
    b = _dagger(g, 51, 53, 17, 13, w=7.5, grip=11, guard=13)
    return {"layers": _dagger_layers(g, b) + _dagger_layers(g, a) + [
        _spark(g, 46, 12, 4.5, "#efe0ff"), _spark(g, 18, 12, 4.5, "#efe0ff"),
    ], "glow_strength": 0.6}


def ambush(g):
    d = _dagger(g, 14, 52, 50, 12, w=9, grip=12, guard=16)
    mist = g.path(g.circle(15, 50, 10, 28), g.circle(8, 42, 7, 24), g.circle(26, 56, 8, 24), g.circle(5, 56, 6, 20),
                  g.circle(22, 44, 6, 20))
    return {"layers": [
        g.L(g.crescent(36, 34, 22, 255, 355, 5), g.solid(VIOLET), outline=False, bevel=False, blend="add", alpha=0.5),
    ] + _dagger_layers(g, d) + [
        g.L(mist, g.radial([(0, "#9a80c4"), (0.55, "#5a4280"), (1, "#2a1c40")], 12, 44, 18)),
        g.L(g.path(g.arc(15, 50, 9, 200, 300, 1.8), g.arc(8, 42, 6, 180, 280, 1.6), g.arc(26, 56, 7, 220, 320, 1.6)),
            g.solid("#e0ccff"), outline=False, bevel=False, blend="add", alpha=0.7),
        _spark(g, 49, 13, 5.5, "#ffffff"),
    ], "glow_strength": 0.65}


def vanish(g):
    f = _figure(g, 27, 33, 1.12)
    cut = (1.0, 0.35, 40.0)  # a*x + b*y <= c - lewa czesc postaci zostaje
    body = _clip(_cut(g, f["body"], f["face"]), *cut)
    shards = []
    for x, y, r, a in ((37, 22, 2.6, 20), (41, 30, 2.2, 45), (44, 18, 1.8, 10), (40, 40, 2.4, 60), (47, 27, 1.5, 30),
                       (46, 37, 1.8, 15), (51, 22, 1.2, 50), (35, 48, 2.0, 35), (50, 44, 1.3, 70)):
        shards += g.rotate(g.rect(x - r, y - r, x + r, y + r), a, x, y)
    wisps = g.path(g.stroke(g.bez((38, 50), (46, 46), (50, 38), (58, 34), n=14), 2.4, taper=(3.0, 0.6)),
                   g.stroke(g.bez((36, 14), (44, 10), (50, 14), (58, 8), n=14), 2.0, taper=(2.6, 0.5)))
    return {"layers": [
        g.L(wisps, g.solid("#a888d8"), outline=False, bevel=False, blend="add", alpha=0.55),
        g.L(body, g.lin([(0, "#b49ad8"), (0.6, "#5a3e80"), (1, "#24163a")], 10, 8, 40, 58)),
        g.L(_clip(f["face"], *cut), g.solid("#07040c"), outline=False, bevel=False),
        g.L(f["eyes"], g.solid("#e0c0ff"), outline=False, bevel=False, blend="add", alpha=1.0),
        g.L(shards, g.lin([(0, "#d0b8f0"), (1, "#6a4a90")], 34, 14, 54, 48)),
    ], "glow_strength": 0.6}


def contract(g):
    body = g.rect(17, 14, 45, 50)
    rolls = g.path(g.rrect(13, 9, 49, 17, 3.8), g.rrect(13, 47, 49, 55, 3.8))
    lines = g.path(*[g.stroke([(21, y), (x, y)], 1.3, caps=False) for y, x in ((22, 41), (27, 39), (32, 41), (37, 33))])
    s = g.glyph.skull(42, 45, 0.36)
    drips = g.path(g.glyph.drop(37, 57, 1.8, 4.5), g.glyph.drop(46, 58, 1.5, 4))
    return [
        g.L(body, g.mat("bone", 12, 52)),
        g.L(lines, g.solid("#5a4630", 0.75), outline=False, bevel=False),
        g.L(rolls, g.lin([(0, "#fff6e0"), (0.5, "#d0bc94"), (1, "#7a6444")], 0, 9, 0, 17)),
        g.L(g.rrect(13, 47, 49, 55, 3.8), g.lin([(0, "#f0e4c8"), (1, "#6a5638")], 0, 47, 0, 55), outline=False),
        g.L(g.circle(42, 45, 8.2, 28), g.radial([(0, "#e04060"), (0.6, "#a0102a"), (1, "#4a0412")], 40, 42, 10)),
        g.L(drips, g.mat("blood", 50, 60)),
        g.L(_cut(g, s["skull"], s["holes"]), g.solid("#ffb8c0", 0.75), outline=False, bevel=False),
    ]


def deadly_precision(g):
    plate = g.rotate(g.rrect(26, 20, 60, 62, 6), 8, 43, 41)
    rivets = g.path(g.circle(33, 27, 1.5, 12), g.circle(54, 30, 1.5, 12), g.circle(30, 54, 1.5, 12), g.circle(51, 57, 1.5, 12))
    cracks = g.path(g.glyph.crack([(40, 39), (47, 31), (52, 24)], 2.0, 0.5), g.glyph.crack([(40, 39), (49, 44), (57, 45)], 2.0, 0.5),
                    g.glyph.crack([(40, 39), (38, 50), (42, 58)], 2.0, 0.5))
    d = _dagger(g, 8, 9, 40, 39, w=8, grip=11, guard=14)
    return {"layers": [
        g.L(plate, g.mat("iron", 18, 62)),
        g.L(rivets, g.solid("#30343c"), outline=False, bevel=False),
        g.L(cracks, g.solid("#0a0810"), outline=False, bevel=False),
        g.L(g.glyph.burst(40, 39, 12, 3.5, 8, -70), g.solid("#e8d0ff"), outline=False, bevel=False, blend="add", alpha=0.85),
    ] + _dagger_layers(g, d) + [_spark(g, 41, 40, 4.5, "#ffffff")], "glow_strength": 0.55}


def smoke_bomb(g):
    smoke = _cloud(g, 32, 42, 12)
    bomb = g.circle(32, 26, 9.5, 32)
    return {"layers": [
        g.L(smoke, g.radial([(0, "#b4a8c8"), (0.6, "#6a5c80"), (1, "#30283c")], 26, 34, 28)),
        g.L(g.path(g.arc(20, 44, 6, 190, 290, 1.4), g.arc(43, 42, 7, 220, 320, 1.4), g.arc(32, 50, 8, 200, 300, 1.4)),
            g.solid("#ece4ff", 0.5), outline=False, bevel=False),
        g.L(bomb, g.radial([(0, "#7a7488"), (0.5, "#2c2836"), (1, "#0c0a10")], 28, 22, 12)),
        g.L(g.rect(30, 14, 34, 18), g.mat("iron", 14, 18)),
        g.L(g.stroke(g.bez((32, 15), (33, 9), (38, 8), (40, 5), n=10), 1.8), g.solid("#c8b090"), outline=False),
        g.L(g.ellipse(28.5, 22.5, 2.6, 1.8, -35, 14), g.solid("#ffffff", 0.55), outline=False, bevel=False),
    ] + _fuse_spark(g, 40.5, 5.5, 3.6), "glow_strength": 0.5}


def cut_throat(g):
    # karambit: gruby, zakrzywiony jak pazur, ostrze po wewnetrznej stronie luku
    blade = g.bez((22, 42), (24, 18), (44, 4), (61, 16), n=20)
    blade += g.bez((61, 16), (50, 14), (36, 20), (32, 44), n=18)[1:]
    edge = g.bez((60, 16.5), (50, 14.8), (37, 20.5), (32.5, 42), n=16)
    handle = g.stroke([(13, 53), (28, 40)], 7.5)
    ring = g.ring(10, 56, 5.4, 2.6, 24)
    curve = g.bez((2, 44), (22, 36), (42, 34), (62, 40), n=16)
    return {"layers": [
        g.L(g.stroke(curve, 9, taper=(1, 9)), g.solid("#9a50ff"), outline=False, bevel=False, blend="add", alpha=0.45),
        g.L(handle, g.mat("leather", 36, 58)),
        g.L(g.path(*[g.stroke([(x - 3, y - 3), (x + 3, y + 3)], 1.1) for x, y in ((17, 49), (21, 45), (25, 42))]),
            g.solid("#2a160a"), outline=False, bevel=False),
        g.L(ring, g.mat("iron", 50, 62)),
        g.L(g.poly(*blade), g.lin([(0, "#ffffff"), (0.45, "#b8c0d0"), (1, "#3a4050")], 26, 8, 50, 44)),
        g.L(g.stroke(edge, 2.0), g.solid("#f0e4ff"), outline=False, bevel=False, blend="add", alpha=0.9),
        g.L(g.stroke(curve, 3.4, taper=(0.6, 4.0)), g.lin([(0, "#ffffff"), (1, "#d8b8ff")], 2, 44, 62, 40), outline=False,
            bevel=False, blend="add", alpha=0.95),
    ], "glow_strength": 0.65}


def death_blossom(g):
    layers = [g.L(g.glyph.burst(32, 32, 30, 10, 12, -75), g.solid("#7a40c0"), outline=False, bevel=False, blend="add", alpha=0.35)]
    petals = []
    halves = []
    for k in range(6):
        a = math.radians(-90 + k * 60 + 12)
        ux, uy = math.cos(a), math.sin(a)
        nx, ny = -uy, ux
        bx, by = 32 + ux * 5, 32 + uy * 5
        tx, ty = 32 + ux * 28, 32 + uy * 28
        mx, my = 32 + ux * 15, 32 + uy * 15
        left = g.bez((bx + nx * 3.4, by + ny * 3.4), (mx + nx * 6.5, my + ny * 6.5), (tx, ty), n=12)
        right = g.bez((tx, ty), (mx - nx * 4.5, my - ny * 4.5), (bx - nx * 3.4, by - ny * 3.4), n=12)
        petals += g.poly(*(left + right[1:]))
        halves += g.poly(*(left + [(bx, by)]))
    layers += [
        g.L(petals, g.radial([(0, "#4a4058"), (0.35, "#9aa0b4"), (0.8, "#e8ecf4"), (1, "#ffffff")], 32, 32, 28)),
        g.L(halves, g.solid("#ffffff", 0.3), outline=False, bevel=False),
        g.L(g.circle(32, 32, 7, 28), g.radial([(0, "#f4e0ff"), (0.4, "#b070ff"), (1, "#40106a")], 30, 30, 9)),
    ]
    return {"layers": layers, "glow_strength": 0.7}


def opportunist(g):
    e = g.glyph.eye(32, 34, 46, 18)
    shade = g.path(g.poly((4, 22), (32, 14), (60, 22), (60, 27), (32, 21), (4, 27)))
    return {"layers": [
        g.L(e["white"], g.lin([(0, "#e8dcff"), (1, "#7a62a8")], 0, 24, 0, 46)),
        g.L(g.circle(32, 34, 9.2, 32), g.radial([(0, "#fff0a0"), (0.35, "#f0b030"), (0.7, "#a050e0"), (1, "#30104a")], 32, 34, 10),
            outline=False),
        g.L(g.ellipse(32, 34, 1.9, 8.2, 0, 20), g.solid("#06020a"), outline=False, bevel=False),
        g.L(shade, g.lin([(0, "#3a2a50"), (1, "#120a1c")], 0, 14, 0, 27)),
        g.L(g.ellipse(28.5, 30.5, 1.8, 1.3, -30, 12), g.solid("#ffffff", 0.85), outline=False, bevel=False),
        _spark(g, 51, 44, 6, "#f0e0ff"),
    ], "glow_strength": 0.6}


def silent_death(g):
    h = _hood(g, 32, 33, 1.06)
    s = g.glyph.skull(32, 29, 0.62)
    return {"layers": [
        g.L(g.glyph.burst(32, 30, 31, 13, 12, -90), g.solid("#8a50e0"), outline=False, bevel=False, blend="add", alpha=0.4),
        g.L(_cut(g, h["hood"], h["face"]), g.lin([(0, "#7a5aa4"), (0.55, "#3a2456"), (1, "#140a1e")], 20, 4, 44, 60)),
        g.L(h["face"], g.solid("#05030a"), outline=False, bevel=False),
        g.L(_cut(g, s["skull"], s["holes"]), g.mat("bone", 18, 40), outline=False),
        g.L(g.path(g.ellipse(28.3, 28.4, 2.4, 2.1, 0, 14), g.ellipse(35.7, 28.4, 2.4, 2.1, 0, 14)), g.solid("#d8a8ff"),
            outline=False, bevel=False, blend="add", alpha=1.0),
    ], "glow_strength": 0.7}


# ---------------------------------------------------------------- Saboteur

def blade_trap(g):
    teeth = []
    cx, cy, ro, ri = 32, 38, 23, 17.5
    n = 16
    for k in range(n):
        a0 = math.radians(k * 360.0 / n)
        a1 = math.radians((k + 1) * 360.0 / n)
        teeth.append((cx + ri * math.cos(a0), cy + ri * math.sin(a0)))
        teeth.append((cx + ro * math.cos(a0 + (a1 - a0) * 0.15), cy + ro * math.sin(a0 + (a1 - a0) * 0.15)))
    saw = _cut(g, g.poly(*teeth), g.circle(cx, cy, 4.0, 20))
    plate = g.rrect(4, 44, 60, 58, 3)
    slot = g.rect(6, 43, 58, 46)
    bolts = g.path(*[g.circle(x, 52, 1.5, 12) for x in (9, 55)])
    return [
        g.L(g.arc(cx, cy, 27, 200, 300, 2.0), g.solid("#ffe8a0"), outline=False, bevel=False, blend="add", alpha=0.7),
        g.L(g.arc(cx, cy, 27, 240, 340, 2.0), g.solid("#ffe8a0"), outline=False, bevel=False, blend="add", alpha=0.5),
        g.L(saw, g.radial([(0, "#5a606c"), (0.5, "#c4ccd8"), (0.85, "#f4f6fa"), (1, "#ffffff")], cx, cy, ro)),
        g.L(g.ring(cx, cy, 10, 8.6, 32), g.solid("#606a78"), outline=False, bevel=False),
        g.L(plate, _olive(g, 44, 58)),
        g.L(slot, g.solid("#0c0a04"), outline=False, bevel=False),
        g.L(bolts, g.mat("bronze", 50, 54), outline=False),
    ]


def bear_trap(g):
    # otwarte szczeki w lekkim rzucie z gory: obrecz z zebami do srodka, talerz, dzwignie sprezyn
    cx, cy = 32, 35
    ring = g.ellipse(cx, cy, 25, 15.5, 0, 48) + g.hole(g.ellipse(cx, cy, 20, 11, 0, 48))
    teeth = []
    n = 14
    for k in range(n):
        a = math.radians(k * 360.0 / n + 360.0 / n / 2)
        da = math.radians(360.0 / n * 0.42)
        p0 = (cx + 20.6 * math.cos(a - da), cy + 11.6 * math.sin(a - da))
        p1 = (cx + 12.0 * math.cos(a), cy + 5.6 * math.sin(a))
        p2 = (cx + 20.6 * math.cos(a + da), cy + 11.6 * math.sin(a + da))
        teeth += g.poly(p0, p1, p2)
    levers = g.path(g.rrect(1, 31, 12, 39, 3), g.rrect(52, 31, 63, 39, 3))
    hinges = g.path(g.circle(8, 35, 2.0, 12), g.circle(56, 35, 2.0, 12))
    chain = g.path(g.glyph.chain_link(32, 54, 2.6, 4.2, 1.4, 0), g.glyph.chain_link(32, 60.5, 4.2, 2.6, 1.4, 0))
    return [
        g.L(chain, g.mat("iron", 50, 63)),
        g.L(levers, _olive(g, 30, 40)),
        g.L(hinges, g.mat("bronze", 33, 37), outline=False),
        g.L(ring, g.mat("iron", 19, 51)),
        g.L(teeth, g.lin([(0, "#ffffff"), (0.5, "#d8dee6"), (1, "#7a848e")], 0, 22, 0, 48)),
        g.L(g.ellipse(cx, cy, 7.5, 4.2, 0, 24), g.radial([(0, "#ffe0a0"), (0.6, "#c98a4a"), (1, "#5a3214")], cx - 2, cy - 1, 8)),
        g.L(g.stroke(g.arcpts(cx, cy, 22.5, 200, 330, 20), 1.0), g.solid("#ffffff", 0.35), outline=False, bevel=False),
    ]


def fire_trap(g):
    plate = g.rrect(7, 45, 57, 56, 3)
    top = g.rrect(12, 42, 52, 48, 2)
    studs = g.path(*[g.circle(x, 51, 1.4, 12) for x in (12, 22, 42, 52)])
    return g.glyph.fire_layers(32, 44, 30, 38, lean=1) + [
        g.L(g.glyph.burst(32, 44, 22, 6, 10, -90), g.solid("#ffb040"), outline=False, bevel=False, blend="add", alpha=0.35),
        g.L(plate, _olive(g, 45, 56)),
        g.L(top, g.mat("iron", 41, 48)),
        g.L(studs, g.mat("bronze", 49, 53), outline=False),
        _spark(g, 12, 30, 3.5, "#ffe8b0"), _spark(g, 53, 26, 3.0, "#ffe8b0"),
    ]


def tripwire(g):
    def stake(x):
        return g.poly((x - 3.2, 17), (x + 3.2, 17), (x + 3.2, 50), (x, 57), (x - 3.2, 50))
    stakes = g.path(stake(11), stake(53))
    caps = g.path(g.rrect(7, 14, 15, 19, 1.5), g.rrect(49, 14, 57, 19, 1.5))
    wire_pts = g.bez((12, 25), (32, 27.5), (52, 25), n=16)
    charges = g.path(g.rrect(4, 30, 18, 43, 2), g.rrect(46, 30, 60, 43, 2))
    bands = g.path(g.rect(4, 35.3, 18, 37.7), g.rect(46, 35.3, 60, 37.7))
    return [
        g.L(g.stroke(wire_pts, 4.5), g.solid("#ffe080"), outline=False, bevel=False, blend="add", alpha=0.4),
        g.L(stakes, g.mat("wood", 14, 57)),
        g.L(caps, g.mat("iron", 13, 19)),
        g.L(g.stroke(wire_pts, 2.0), g.solid("#fff6d8"), outline=False),
        g.L(charges, g.lin([(0, "#ff7a6a"), (0.5, "#c82a1a"), (1, "#5a0c06")], 0, 30, 0, 43)),
        g.L(bands, g.solid("#2a2008"), outline=False, bevel=False),
        _spark(g, 32, 27, 5.5, "#fff4c0"),
    ]


def remote_mine(g):
    dome = g.bez((10, 46), (10, 24), (54, 24), (54, 46), n=20)
    rim = g.ellipse(32, 47, 25, 6, 0, 36)
    antenna = g.stroke([(42, 30), (50, 9)], 2.0)
    studs = g.path(*[g.circle(x, 48.5, 1.5, 12) for x in (12, 21, 32, 43, 52)])
    return [
        g.L(rim, g.mat("iron", 41, 54)),
        g.L(g.poly(*dome), g.lin([(0, "#d8d8a0"), (0.4, "#8a8a50"), (1, "#30301a")], 16, 26, 40, 48)),
        g.L(g.stroke(g.bez((16, 38), (20, 30), (28, 28), n=10), 2.2), g.solid("#ffffff", 0.4), outline=False, bevel=False),
        g.L(studs, g.mat("bronze", 46, 51), outline=False),
        g.L(antenna, g.mat("iron", 8, 32)),
        g.L(g.circle(50.5, 8.5, 2.4, 14), g.mat("iron", 6, 11)),
        g.L(g.circle(32, 36, 4.2, 20), g.radial([(0, "#ffe0d0"), (0.4, "#ff3020"), (1, "#7a0804")], 31, 35, 5)),
        g.L(g.circle(32, 36, 8, 24), g.solid("#ff3020"), outline=False, bevel=False, blend="add", alpha=0.35),
    ]


def detonation(g):
    box = g.rrect(14, 34, 50, 58, 3)
    stripe = g.rect(14, 42, 50, 47)
    hazard = []
    for x in range(10, 52, 7):
        hazard += g.poly((x, 47), (x + 3.5, 42), (x + 6.5, 42), (x + 3, 47))
    hazard = [p for p in hazard if all(14 <= px <= 50 for px, _ in p)]
    rod = g.rect(30, 14, 34, 35)
    handle = g.rrect(17, 10, 47, 16, 3)
    wire = g.stroke(g.bez((50, 52), (58, 52), (60, 44), (56, 38), (60, 30), n=18), 2.0)
    return [
        g.L(g.glyph.burst(32, 13, 18, 5, 10, -90), g.solid("#ffd060"), outline=False, bevel=False, blend="add", alpha=0.35),
        g.L(rod, g.mat("steel", 14, 35)),
        g.L(handle, g.lin([(0, "#ff8a6a"), (0.5, "#d02a14"), (1, "#5a0a04")], 0, 10, 0, 16)),
        g.L(box, g.mat("wood", 34, 58)),
        g.L(stripe, g.solid("#f0c020"), outline=False, bevel=False),
        g.L(hazard, g.solid("#1a1404"), outline=False, bevel=False),
        g.L(wire, g.solid("#d84020"), outline=False),
        _spark(g, 60, 29, 3.5, "#ffe8a0"),
    ]


def shrapnel_charge(g):
    body = g.bez((3, 31), (14, 23), (28, 23), (37, 28), n=12)
    body += [(37, 47)]
    body += g.bez((37, 47), (27, 43), (14, 43), (3, 49), n=12)[1:]
    legs = g.path(g.stroke([(10, 48), (5, 60)], 2.6), g.stroke([(29, 45), (34, 59)], 2.6))
    rays, frags = [], []
    for k, a in enumerate((-40, -24, -8, 8, 24)):
        r = math.radians(a)
        x0, y0 = 39, 37
        x1, y1 = x0 + 24 * math.cos(r), y0 + 24 * math.sin(r)
        rays += g.stroke([(x0, y0), (x1, y1)], 3.0, taper=(0.6, 3.6))
        fx, fy = x0 + (14 + (k % 2) * 6) * math.cos(r), y0 + (14 + (k % 2) * 6) * math.sin(r)
        frags += g.rotate(g.rect(fx - 2.0, fy - 2.0, fx + 2.0, fy + 2.0), k * 23, fx, fy)
    return [
        g.L(g.poly((39, 37), (64, 14), (64, 60)), g.solid("#ffb030"), outline=False, bevel=False, blend="add", alpha=0.2),
        g.L(rays, g.solid("#ffe090"), outline=False, bevel=False, blend="add", alpha=0.95),
        g.L(frags, g.mat("iron", 18, 56)),
        g.L(legs, g.mat("iron", 44, 60)),
        g.L(g.poly(*body), _olive(g, 22, 50)),
        g.L(g.stroke([(37, 28.5), (37, 46.5)], 2.6, caps=False), g.solid("#f0f0b8"), outline=False, bevel=False),
        g.L(g.stroke(g.bez((8, 33), (17, 28), (29, 28), n=8), 1.6), g.solid("#ffffff", 0.4), outline=False, bevel=False),
        g.L(g.circle(20, 36, 2.2, 14), g.solid("#ff4020"), outline=False, bevel=False),
        g.L(g.circle(20, 36, 5, 16), g.solid("#ff4020"), outline=False, bevel=False, blend="add", alpha=0.35),
    ]


def concussion_mine(g):
    side = g.path(g.rect(12, 44, 52, 52), g.ellipse(32, 52, 20, 5, 0, 32))
    top = g.ellipse(32, 44, 20, 5.5, 0, 32)
    waves = g.path(g.arc(32, 44, 13, 205, 335, 2.6), g.arc(32, 44, 20, 210, 330, 2.6), g.arc(32, 44, 27, 214, 326, 2.6))
    return [
        g.L(waves, g.solid("#fff0b0"), outline=False, bevel=False, blend="add", alpha=0.95),
        g.L(g.path(g.arc(32, 44, 20, 210, 330, 7), g.arc(32, 44, 27, 214, 326, 7)), g.solid("#ffb030"), outline=False,
            bevel=False, blend="add", alpha=0.25),
        g.L(side, g.mat("iron", 44, 57)),
        g.L(top, _olive(g, 38, 50)),
        g.L(g.ellipse(32, 43.5, 6, 1.8, 0, 20), g.radial([(0, "#fff8d0"), (1, "#ffb020")], 32, 43, 6), outline=False),
        g.L(g.glyph.burst(32, 36, 7, 2.2, 4, -90), g.solid("#fff8e0"), outline=False, bevel=False, blend="add", alpha=0.9),
    ]


def chain_reaction(g):
    dots = []
    for t in [i / 10.0 for i in range(1, 10)]:
        x, y = 13 + (50 - 13) * t, 50 + (15 - 50) * t + math.sin(t * math.pi * 2) * 4
        dots += g.circle(x, y, 1.3, 10)
    return {"layers": [
        g.L(dots, g.solid("#fff0a0"), outline=False, bevel=False, blend="add", alpha=0.9),
    ] + _boom(g, 13, 50, 9, 8) + _boom(g, 29, 34, 12, 9, -80) + _boom(g, 46, 18, 15, 11, -95), "glow_strength": 0.7}


def explosive_arsenal(g):
    sticks = []
    for x in (19, 28, 37):
        sticks.append(g.rrect(x - 4.3, 24, x + 4.3, 58, 2.5))
    band = g.rect(13, 38, 43, 43)
    fuses = g.path(g.stroke(g.bez((19, 24), (20, 17), (28, 15), (34, 11), n=10), 1.6),
                   g.stroke(g.bez((28, 24), (28, 17), (32, 13), (34, 11), n=10), 1.6),
                   g.stroke(g.bez((37, 24), (37, 17), (35, 13), (34, 11), n=10), 1.6))
    sticks_path = g.rotate(g.path(*sticks), 16, 28, 41)
    band = g.rotate(band, 16, 28, 41)
    fuses = g.rotate(fuses, 16, 28, 41)
    a = math.radians(16)  # wspolny koniec lontow (34, 11) po obrocie calej wiazki
    tx, ty = 28 + 6 * math.cos(a) + 30 * math.sin(a), 41 + 6 * math.sin(a) - 30 * math.cos(a)
    ends = []
    for x in (19, 28, 37):
        ends += g.ellipse(x, 24.5, 4.0, 1.4, 0, 16)
    ends = g.rotate(ends, 16, 28, 41)
    return [
        g.L(fuses, g.solid("#d8c090"), outline=False),
        g.L(sticks_path, g.lin([(0, "#ff8a7a"), (0.45, "#d02818"), (1, "#5a0a04")], 14, 30, 46, 44)),
        g.L(ends, g.solid("#f0d8b0"), outline=False, bevel=False),
        g.L(band, g.mat("leather", 36, 46)),
    ] + _fuse_spark(g, tx, ty, 4.5)


def field_workshop(g):
    # totem-warsztat: skrzynia z zapasem prochu, nad nia skrzyzowane klucz i srubokret
    def t(pth):
        return g.move(g.scale(pth, 0.74, cx=32, cy=32), 0, -7)
    head = _cut(g, g.circle(46, 18, 9.5, 32), g.rotate(g.rect(43.5, 5, 48.5, 19), 45, 46, 18))
    wrench = t(g.stroke([(14, 50), (42, 22)], 6.0) + head)  # bez g.path: zgubilby dziure w kluczu
    driver_grip = t(g.stroke([(52, 52), (40, 40)], 8.0))
    driver_shaft = t(g.stroke([(41, 41), (17, 17)], 3.0, caps=False))
    driver_tip = t(g.poly((16.5, 14.5), (19.5, 17.5), (15, 20), (13, 18)))
    crate = g.rrect(9, 38, 55, 61, 2.5)
    planks = g.path(g.stroke([(10, 46), (54, 46)], 1.0, caps=False), g.stroke([(10, 53.5), (54, 53.5)], 1.0, caps=False))
    brackets = g.path(g.rect(9, 38, 15, 42), g.rect(49, 38, 55, 42), g.rect(9, 57, 15, 61), g.rect(49, 57, 55, 61))
    stripe = g.rect(24, 47.5, 40, 52)
    return [
        g.L(crate, g.mat("wood", 38, 61)),
        g.L(planks, g.solid("#3a1e08", 0.8), outline=False, bevel=False),
        g.L(brackets, g.mat("iron", 38, 61), outline=False),
        g.L(stripe, g.solid("#f0c020"), outline=False, bevel=False),
        g.L(g.path(*[g.poly((x, 52), (x + 2.2, 47.5), (x + 4.2, 47.5), (x + 2, 52)) for x in (25, 30, 35)]), g.solid("#1a1404"),
            outline=False, bevel=False),
        g.L(driver_shaft, g.mat("steel", 4, 34)),
        g.L(driver_tip, g.mat("steel", 4, 14)),
        g.L(wrench, g.mat("steel", 2, 40)),
        g.L(driver_grip, g.lin([(0, "#ffe070"), (0.5, "#e8a010"), (1, "#6a4004")], 36, 26, 48, 38)),
        _spark(g, 14, 30, 4.5, "#fff0c0"), _spark(g, 52, 32, 3.5, "#fff0c0"),
    ]


def demolition(g):
    left = g.bez((19, 22), (14, 32), (14, 46), (19, 56), n=12)
    right = g.bez((45, 56), (50, 46), (50, 32), (45, 22), n=12)
    barrel = g.poly(*(left + right))
    hoops = g.path(g.stroke(g.bez((17, 28), (32, 30.5), (47, 28), n=10), 2.6, caps=False),
                   g.stroke(g.bez((16, 50), (32, 52.5), (48, 50), n=10), 2.6, caps=False))
    staves = g.path(*[g.stroke([(x, 23), (x + (x - 32) * 0.12, 39), (x, 55)], 0.9, caps=False) for x in (25, 32, 39)])
    fuse = g.stroke(g.bez((32, 22), (33, 15), (40, 15), (44, 9), n=12), 1.8)
    return [
        g.L(g.glyph.burst(32, 36, 31, 15, 14, -90), g.radial([(0, "#ffd060"), (1, "#ff6010")], 32, 36, 31), outline=False,
            bevel=False, blend="add", alpha=0.55),
        g.L(barrel, g.mat("wood", 20, 56)),
        g.L(staves, g.solid("#3a1e08", 0.7), outline=False, bevel=False),
        g.L(g.ellipse(32, 22.5, 13, 2.6, 0, 24), g.lin([(0, "#c89060"), (1, "#5a3214")], 0, 20, 0, 25), outline=False),
        g.L(hoops, g.mat("iron", 26, 54), outline=False),
        g.L(g.glyph.skull(32, 39, 0.42)["skull"], g.solid("#f0e0c0", 0.85), outline=False, bevel=False),
        g.L(fuse, g.solid("#d8c090"), outline=False),
    ] + _fuse_spark(g, 44.5, 8.5, 5)


# ---------------------------------------------------------------- Trickster

def _ghost(g, pth, alpha=0.45, color="#7ff8e0"):
    return g.L(pth, g.solid(color), outline=False, bevel=False, blend="add", alpha=alpha)


def feint(g):
    ghost = _dagger(g, 7, 47, 39, 9, w=8, grip=11, guard=14)
    real = _dagger(g, 20, 56, 54, 20, w=8.5, grip=11, guard=15)
    return {"layers": [
        _ghost(g, g.path(ghost["blade"], ghost["guard"], ghost["grip"], ghost["pommel"]), 0.5),
        g.L(g.path(g.stroke([(15, 37), (26, 47)], 1.6), g.stroke([(20, 31), (33, 43)], 1.6), g.stroke([(27, 26), (38, 36)], 1.6)),
            g.solid("#b0fff0"), outline=False, bevel=False, blend="add", alpha=0.7),
    ] + _dagger_layers(g, real, edge=TEAL), "glow_strength": 0.6}


def mirror_image(g):
    frame = g.ring(32, 26, 18, 14.6, 48)
    glass = g.ellipse(32, 26, 14.8, 14.8, 0, 48)
    fig = _figure(g, 32, 33, 0.55)
    handle = g.stroke([(32, 44), (32, 59)], 5.0)
    return {"layers": [
        g.L(glass, g.lin([(0, "#c8fff4"), (0.5, "#3aa89a"), (1, "#0a3a36")], 20, 12, 44, 42)),
        g.L(_clip(_cut(g, fig["body"], fig["face"]), 0, 1, 40.0), g.solid("#0a2a28", 0.8), outline=False, bevel=False),
        g.L(fig["eyes"], g.solid("#a0fff0"), outline=False, bevel=False, blend="add", alpha=1.0),
        g.L(g.poly((21, 21), (30, 12), (33, 13), (23, 25)), g.solid("#ffffff", 0.45), outline=False, bevel=False),
        g.L(handle, g.mat("gold", 44, 60)),
        g.L(frame, g.mat("gold", 8, 44)),
        g.L(g.circle(32, 45, 3.2, 16), g.mat("gold", 42, 48)),
    ], "glow_strength": 0.55}


def blink(g):
    dots = []
    pts = g.bez((16, 46), (16, 18), (40, 12), (46, 22), n=9)
    for i, (x, y) in enumerate(pts[1:-1]):
        dots += g.circle(x, y, 1.2 + i * 0.25, 12)
    return {"layers": [
        g.L(g.ring(16, 48, 9, 7, 32), g.solid(TEAL), outline=False, bevel=False, blend="add", alpha=0.55),
        g.L(g.ellipse(16, 52, 8, 2.6, 0, 20), g.solid(TEAL), outline=False, bevel=False, blend="add", alpha=0.3),
        g.L(dots, g.solid("#c8fff4")),
        g.L(g.glyph.burst(46, 30, 15, 4.5, 4, -90), g.radial([(0, "#ffffff"), (0.5, "#a0fff0"), (1, "#20b0a0")], 46, 30, 15)),
        g.L(g.glyph.burst(46, 30, 9, 3.4, 4, -45), g.solid("#ffffff"), outline=False, bevel=False, blend="add", alpha=0.8),
        g.L(g.ring(46, 30, 13, 11.6, 36), g.solid(TEAL), outline=False, bevel=False, blend="add", alpha=0.6),
    ], "glow_strength": 0.7}


def _spade(g, cx, cy, s):
    heart = g.rotate(g.glyph.heart(cx, cy + 2 * s, s * 0.5), 180, cx, cy)
    stem = g.poly((cx, cy + 2 * s), (cx + 3.5 * s, cy + 10 * s), (cx - 3.5 * s, cy + 10 * s))
    return g.path(heart, stem)


def cheap_shot(g):
    card = g.rrect(19, 10, 45, 48, 3.2)
    border = g.rrect(21.5, 12.5, 42.5, 45.5, 2) + g.hole(g.rrect(23, 14, 41, 44, 1.5))
    spade = _spade(g, 32, 26, 1.0)
    rot = 22
    lines = g.glyph.speed_lines(2, 18, (34, 42, 50), 2.0)
    return {"layers": [
        g.L(lines, g.solid("#a0fff0"), outline=False, bevel=False, blend="add", alpha=0.8),
        g.L(g.rotate(card, rot, 32, 29), g.lin([(0, "#ffffff"), (1, "#b8d8d4")], 20, 10, 44, 48)),
        g.L(g.rotate(border, rot, 32, 29), g.solid("#1a8a7c"), outline=False, bevel=False),
        g.L(g.rotate(spade, rot, 32, 29), g.lin([(0, "#30484a"), (1, "#020808")], 0, 16, 0, 40), outline=False),
        g.L(g.rotate(g.stroke([(45, 11), (45, 47)], 1.4, caps=False), rot, 32, 29), g.solid("#ffffff"), outline=False,
            bevel=False, blend="add", alpha=0.9),
        _spark(g, 50, 52, 5, "#e0fff8"),
    ], "glow_strength": 0.6}


def blur(g):
    f = _figure(g, 39, 34, 1.0)
    f2 = _figure(g, 29, 34, 1.0)
    f3 = _figure(g, 19, 34, 1.0)
    return {"layers": [
        _ghost(g, f3["body"], 0.18),
        _ghost(g, f2["body"], 0.35),
        g.L(g.glyph.speed_lines(3, 22, (20, 30, 40, 50), 1.6), g.solid("#a0fff0"), outline=False, bevel=False, blend="add", alpha=0.6),
        g.L(_cut(g, f["body"], f["face"]), g.lin([(0, "#d8fff8"), (0.5, "#5ac8b8"), (1, "#14504a")], 30, 8, 48, 58)),
        g.L(f["face"], g.solid("#021010"), outline=False, bevel=False),
        g.L(f["eyes"], g.solid("#a8fff0"), outline=False, bevel=False, blend="add", alpha=1.0),
    ], "glow_strength": 0.6}


def _arrow_arc(g, cx, cy, r, a0, a1, w, head):
    pts = g.arcpts(cx, cy, r, a0, a1, 24)
    (x0, y0), (x1, y1) = pts[-2], pts[-1]
    ux, uy, _ = _unit(x0, y0, x1, y1)
    nx, ny = -uy, ux
    tip = (x1 + ux * head * 0.9, y1 + uy * head * 0.9)
    arrow = g.poly((x1 + nx * head * 0.75, y1 + ny * head * 0.75), tip, (x1 - nx * head * 0.75, y1 - ny * head * 0.75))
    return g.path(g.stroke(pts[:-1], w, caps=True), arrow)


def misdirection(g):
    f = _figure(g, 25, 36, 0.52)
    f2 = _figure(g, 39, 36, 0.52)
    arrows = g.path(_arrow_arc(g, 32, 34, 22, 200, 318, 4.4, 8.5), _arrow_arc(g, 32, 34, 22, 20, 138, 4.4, 8.5))
    return {"layers": [
        g.L(arrows, g.lin([(0, "#e8fff8"), (0.5, "#6ad8c8"), (1, "#1a6a62")], 10, 10, 54, 58)),
        _ghost(g, f2["body"], 0.45),
        g.L(_cut(g, f["body"], f["face"]), g.lin([(0, "#d8fff8"), (1, "#2a8a7e")], 0, 22, 0, 50)),
        g.L(f["face"], g.solid("#021010"), outline=False, bevel=False),
    ], "glow_strength": 0.55}


def shadow_clone(g):
    a = _figure(g, 22, 35, 0.92)
    b = _figure(g, 42, 35, 0.92)
    b = {k: g.flipx(v, 42) for k, v in b.items()}
    return {"layers": [
        g.L(_cut(g, b["body"], b["face"]), g.lin([(0, "#2a4a4a"), (1, "#020a0a")], 0, 10, 0, 58)),
        g.L(b["face"], g.solid("#000000"), outline=False, bevel=False),
        g.L(b["eyes"], g.solid("#40ffe0"), outline=False, bevel=False, blend="add", alpha=1.0),
        g.L(_cut(g, a["body"], a["face"]), g.lin([(0, "#e0fff8"), (0.5, "#6ad0c0"), (1, "#1a5a52")], 10, 10, 30, 58)),
        g.L(a["face"], g.solid("#021010"), outline=False, bevel=False),
        g.L(a["eyes"], g.solid("#a8fff0"), outline=False, bevel=False, blend="add", alpha=1.0),
        g.L(g.stroke([(32, 6), (32, 60)], 1.2), g.solid(TEAL), outline=False, bevel=False, blend="add", alpha=0.45),
    ], "glow_strength": 0.55}


def distortion(g):
    path_pts = g.bez((4, 50), (8, 22), (26, 10), (44, 14), (58, 22), (56, 40), n=28)
    shaft = g.stroke(path_pts[:-2], 2.8, taper=(0.6, 3.0))
    (x0, y0), (x1, y1) = path_pts[-3], path_pts[-1]
    ux, uy, _ = _unit(x0, y0, x1, y1)
    nx, ny = -uy, ux
    head = g.poly((x1 + nx * 4.5, y1 + ny * 4.5), (x1 + ux * 7, y1 + uy * 7), (x1 - nx * 4.5, y1 - ny * 4.5))
    return {"layers": [
        g.L(g.ring(32, 38, 19, 17.6, 48), g.solid(TEAL), outline=False, bevel=False, blend="add", alpha=0.45),
        g.L(g.ring(32, 38, 14, 12.8, 48), g.solid(TEAL), outline=False, bevel=False, blend="add", alpha=0.6),
        g.L(g.circle(32, 38, 9.5, 36), g.radial([(0, "#ffffff"), (0.35, "#90fff0"), (0.8, "#20a090"), (1, "#06302c")], 29, 35, 11)),
        g.L(g.path(shaft, head), g.lin([(0, "#ffffff"), (1, "#b8c8d0")], 4, 50, 56, 40)),
        g.L(g.poly((3, 52), (8, 47), (9, 54)), g.solid("#e0fff8"), outline=False),
    ], "glow_strength": 0.6}


def escape_artist(g):
    body = g.rrect(16, 30, 48, 58, 4)
    # jeden wielokat - nakladajace sie dziury sie nie odejmuja (nonzero)
    keyhole = g.poly(*(g.arcpts(32, 40, 3.4, 115, 425, 20) + [(35, 50), (29, 50)]))
    shackle = g.path(g.arc(30, 22, 10, 180, 360, 4.6, caps=False), g.stroke([(40, 22), (40, 31)], 4.6, caps=False),
                     g.stroke([(20, 22), (20, 24)], 4.6))
    shackle = g.rotate(g.move(shackle, 0, -5), -28, 40, 27)
    return {"layers": [
        g.L(shackle, g.mat("steel", 4, 32)),
        g.L(_cut(g, body, keyhole), g.mat("gold", 28, 58)),
        g.L(keyhole, g.solid("#140c02"), outline=False, bevel=False),
        g.L(g.rect(16, 34, 48, 35.6), g.solid("#7a5410", 0.7), outline=False, bevel=False),
        _spark(g, 14, 16, 5, "#d0fff4"), _spark(g, 54, 44, 4, "#d0fff4"),
    ], "glow_strength": 0.55}


def _mask(g, cx, cy, s=1.0):
    top = g.bez((cx - 15 * s, cy - 10 * s), (cx - 15 * s, cy - 22 * s), (cx + 15 * s, cy - 22 * s), (cx + 15 * s, cy - 10 * s), n=16)
    side_r = g.bez((cx + 15 * s, cy - 10 * s), (cx + 15 * s, cy + 6 * s), (cx + 8 * s, cy + 18 * s), (cx, cy + 20 * s), n=14)
    side_l = g.bez((cx, cy + 20 * s), (cx - 8 * s, cy + 18 * s), (cx - 15 * s, cy + 6 * s), (cx - 15 * s, cy - 10 * s), n=14)
    face = g.poly(*(top + side_r[1:] + side_l[1:-1]))
    eyes = g.path(g.crescent(cx - 6.5 * s, cy - 3 * s, 5 * s, 200, 340, 3.4 * s), g.crescent(cx + 6.5 * s, cy - 3 * s, 5 * s, 200, 340, 3.4 * s))
    mouth = g.crescent(cx, cy + 2 * s, 10 * s, 25, 155, 5.5 * s)
    return face, g.path(eyes, mouth)


def grand_illusion(g):
    face, holes = _mask(g, 32, 34, 1.15)
    fl, _ = _mask(g, 32, 34, 0.9)
    left = g.rotate(g.move(fl, -14, -2), -20, 18, 34)
    right = g.rotate(g.move(fl, 14, -2), 20, 46, 34)
    return {"layers": [
        g.L(g.glyph.burst(32, 32, 31, 14, 12, -90), g.solid("#40e0c8"), outline=False, bevel=False, blend="add", alpha=0.3),
        _ghost(g, left, 0.4), _ghost(g, right, 0.4),
        g.L(_cut(g, face, holes), g.lin([(0, "#ffffff"), (0.55, "#d8e8e4"), (1, "#7a9894")], 18, 12, 46, 58)),
        g.L(holes, g.solid("#021412"), outline=False, bevel=False),
        g.L(g.path(g.stroke(g.bez((21, 20), (25, 16), (29, 18), n=8), 1.6), g.stroke(g.bez((35, 18), (39, 16), (43, 20), n=8), 1.6)),
            g.solid("#1a8a7c"), outline=False, bevel=False),
        g.L(g.path(g.circle(21, 43, 2.6, 14), g.circle(43, 43, 2.6, 14)), g.solid("#ff8ab0", 0.55), outline=False, bevel=False),
    ], "glow_strength": 0.6}


def untouchable(g):
    shaft = [(14, 56), (22, 44), (34, 28), (50, 8)]
    vane_l = g.bez((20, 47), (10, 36), (18, 18), (50, 8), n=18)
    vane_l += g.bez((50, 8), (40, 22), (32, 34), (22, 46), n=14)[1:-1]
    vane_r = g.bez((50, 8), (52, 26), (42, 44), (24, 48), n=18)
    vane_r += g.bez((24, 48), (32, 38), (40, 24), (50, 8), n=14)[1:-1]
    notches = g.path(g.poly((14.5, 30), (21, 33), (15, 34)), g.poly((45, 35), (40, 34), (44, 39)))
    barbs = g.path(*[g.stroke([(x, y), (x - 6, y + 3)], 0.8) for x, y in ((30, 31), (36, 24), (42, 17))])
    wind = g.path(g.arc(46, 46, 9, 200, 320, 1.6), g.arc(50, 52, 6, 190, 330, 1.4))
    return {"layers": [
        g.L(wind, g.solid("#a0fff0"), outline=False, bevel=False, blend="add", alpha=0.75),
        g.L(_cut(g, g.path(g.poly(*vane_l), g.poly(*vane_r)), notches), g.lin([(0, "#ffffff"), (0.5, "#a8f0e4"), (1, "#2a8a7e")], 44, 8, 18, 52)),
        g.L(barbs, g.solid("#4aa89a", 0.7), outline=False, bevel=False),
        g.L(g.stroke(shaft, 2.0, taper=(2.6, 0.8)), g.lin([(0, "#e8d8b0"), (1, "#ffffff")], 14, 56, 50, 8), outline=False),
    ], "glow_strength": 0.6}


def master_of_tricks(g):
    band = g.rrect(12, 46, 52, 56, 4)
    left = g.bez((14, 47), (6, 36), (4, 22), (10, 16), n=14)
    left += g.bez((10, 16), (14, 28), (22, 36), (28, 46), n=12)[1:]
    mid = g.bez((24, 46), (24, 30), (28, 14), (34, 6), n=14)
    mid += g.bez((34, 6), (38, 18), (40, 32), (40, 46), n=12)[1:]
    right = g.bez((36, 46), (42, 36), (50, 28), (54, 16), n=12)
    right += g.bez((54, 16), (60, 22), (58, 36), (50, 47), n=14)[1:]
    bells = [(10, 16, 4.2), (34, 6, 4.2), (54, 16, 4.2)]
    layers = [
        g.L(g.poly(*left), g.lin([(0, "#ff7ab0"), (1, "#6a0a3a")], 8, 16, 28, 46)),
        g.L(g.poly(*right), g.lin([(0, "#ff7ab0"), (1, "#6a0a3a")], 54, 16, 36, 46)),
        g.L(g.poly(*mid), g.lin([(0, "#a0fff0"), (0.5, "#20b0a0"), (1, "#0a4a44")], 30, 6, 34, 46)),
        g.L(band, g.mat("gold", 46, 56)),
        g.L(g.path(*[g.poly((x, 49), (x + 2.5, 51), (x, 53), (x - 2.5, 51)) for x in (20, 32, 44)]), g.solid("#0a4a44"),
            outline=False, bevel=False),
    ]
    for x, y, r in bells:
        layers.append(g.L(g.circle(x, y, r, 20), g.radial([(0, "#fff8c0"), (0.5, "#f0c040"), (1, "#7a5010")], x - 1, y - 1, r * 1.3)))
        layers.append(g.L(g.stroke([(x - 1.5, y + 1.6), (x + 1.5, y + 1.6)], 0.8), g.solid("#4a3008"), outline=False, bevel=False))
    layers.append(_spark(g, 46, 6, 4, "#ffffff"))
    return {"layers": layers, "glow_strength": 0.55}


ICONS = {
    1301: ("assassin", backstab), 1302: ("assassin", nightcloak), 1303: ("assassin", twin_fangs),
    1304: ("assassin", ambush), 1305: ("assassin", vanish), 1306: ("assassin", contract),
    1307: ("assassin", deadly_precision), 1308: ("assassin", smoke_bomb), 1309: ("assassin", cut_throat),
    1310: ("assassin", death_blossom), 1311: ("assassin", opportunist), 1312: ("assassin", silent_death),
    1401: ("saboteur", blade_trap), 1402: ("saboteur", bear_trap), 1403: ("saboteur", fire_trap),
    1404: ("saboteur", tripwire), 1405: ("saboteur", remote_mine), 1406: ("saboteur", detonation),
    1407: ("saboteur", shrapnel_charge), 1408: ("saboteur", concussion_mine), 1409: ("saboteur", chain_reaction),
    1410: ("saboteur", explosive_arsenal), 1411: ("saboteur", field_workshop), 1412: ("saboteur", demolition),
    1501: ("trickster", feint), 1502: ("trickster", mirror_image), 1503: ("trickster", blink),
    1504: ("trickster", cheap_shot), 1505: ("trickster", blur), 1506: ("trickster", misdirection),
    1507: ("trickster", shadow_clone), 1508: ("trickster", distortion), 1509: ("trickster", escape_artist),
    1510: ("trickster", grand_illusion), 1511: ("trickster", untouchable), 1512: ("trickster", master_of_tricks),
}
