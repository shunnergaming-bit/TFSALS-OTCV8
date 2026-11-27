# -*- coding: utf-8 -*-
"""
Ikony czarow Sorcerera (id 1901-2112) - motywy z notes/28-czary-sorcerer.md, kolumna "Ikona".

    python3 client/make-spell-icons.py --only sorcerer [--preview plik.png]

Elementalist: morska zielen tla i trzy zywioly - ogien (pomarancz), blyskawica (fiolet),
ziemia (ochra); Stormweaver: granat i bialo-blekitne pioruny, chmury burzowe;
Infernalist: karmazyn i fiolet, piekielny ogien (czerwien przechodzaca w pomarancz), krew, demony.
"""

import math
import random

PALETTES = {
    "elementalist": {"dark": "#04100f", "mid": "#1a4842", "glow": "#7fe8d0", "rim": "#8fd4c4"},
    "stormweaver": {"dark": "#06061a", "mid": "#29296c", "glow": "#8ab4ff", "rim": "#a8b4ff"},
    "infernalist": {"dark": "#130208", "mid": "#4c0a2c", "glow": "#ff3a5a", "rim": "#e07a9a"},
}

# Zywioly Elementalisty: gradienty kul (od srodka na zewnatrz)
FIRE_ORB = [(0, "#fff6c8"), (0.35, "#ffb030"), (0.75, "#e04a0a"), (1, "#7a1804")]
VOLT_ORB = [(0, "#ffffff"), (0.35, "#e6d2ff"), (0.75, "#9a5cf0"), (1, "#3e1478")]
EARTH_ORB = [(0, "#fff0d0"), (0.35, "#e0b070"), (0.75, "#9a6428"), (1, "#3e2408")]
FIRE_C, VOLT_C, EARTH_C = "#ff8a2a", "#c79cff", "#e0b060"

STONE = [(0, "#e6d6b6"), (0.5, "#9a8468"), (1, "#40342a")]
CRYSTAL = [(0, "#ffffff"), (0.45, "#cfeee8"), (1, "#5aa098")]
CLOUD = [(0, "#aab4d8"), (0.5, "#56608c"), (1, "#20243e")]
BOLT_FILL = [(0, "#ffffff"), (0.5, "#dceeff"), (1, "#7aa6ff")]
DEMON_SKIN = [(0, "#e0485a"), (0.5, "#9a1430"), (1, "#3a0412")]
HORN = [(0, "#f0e4d4"), (0.5, "#9a8474"), (1, "#3a2e28")]


# ---------------------------------------------------------------- pomocnicze ksztalty

# Klasyczny piorun w ukladzie (-0.4..0.62, -1..1): gora szeroka, ostry grot w lewo-dol
BOLT = [(0.10, -1.0), (0.62, -1.0), (0.22, -0.18), (0.58, -0.18), (-0.30, 1.0), (-0.02, 0.12), (-0.40, 0.12)]


def _bolt(g, cx, cy, w, h, rot=0.0):
    p = g.poly(*[(cx + x * w, cy + y * h) for x, y in BOLT])
    return g.rotate(p, rot, cx, cy) if rot else p


def _zigzag(x0, y0, x1, y1, n, amp, seed=1):
    """Lamana miedzy dwoma punktami - wyladowanie elektryczne."""
    rng = random.Random(seed)
    dx, dy = x1 - x0, y1 - y0
    length = math.hypot(dx, dy) or 1.0
    nx, ny = -dy / length, dx / length
    pts = [(x0, y0)]
    for i in range(1, n):
        t = i / float(n)
        o = amp * (1 if i % 2 else -1) * (0.55 + 0.45 * rng.random())
        pts.append((x0 + dx * t + nx * o, y0 + dy * t + ny * o))
    pts.append((x1, y1))
    return pts


def _arc_layers(g, pts, w, color="#bfe0ff", core="#ffffff", outline=True, glow=0.45):
    """Wyladowanie: poswiata, kolorowy kanal i bialy rdzen."""
    return [g.L(g.stroke(pts, w * 2.6), g.solid(color), outline=False, bevel=False, blend="add", alpha=glow),
            g.L(g.stroke(pts, w), g.solid(color), outline=outline, bevel=False),
            g.L(g.stroke(pts, w * 0.42), g.solid(core), outline=False, bevel=False)]


def _orb(g, x, y, r, stops, outline=True):
    return g.L(g.circle(x, y, r, 32), g.radial(stops, x - r * 0.35, y - r * 0.35, r * 1.45), outline=outline)


def _shine(g, x, y, r, alpha=0.75):
    return g.L(g.ellipse(x - r * 0.35, y - r * 0.42, r * 0.36, r * 0.24, -30, 16), g.solid("#ffffff", alpha),
               outline=False, bevel=False)


def _spark(g, cx, cy, r, color="#ffffff", alpha=0.95):
    return g.L(g.glyph.burst(cx, cy, r, r * 0.28, 4, -90), g.solid(color), outline=False, bevel=False,
               blend="add", alpha=alpha)


def _cloud(g, cx, cy, s=1.0):
    return g.path(g.circle(cx - 10 * s, cy + 1 * s, 7 * s, 28), g.circle(cx - 1 * s, cy - 4 * s, 10 * s, 32),
                  g.circle(cx + 10 * s, cy, 7.5 * s, 28), g.rrect(cx - 16 * s, cy - 1 * s, cx + 17.5 * s, cy + 8 * s, 4 * s))


def _cloud_layers(g, cx, cy, s=1.0, dark=False):
    stops = [(0, "#8a92b8"), (0.5, "#3e4670"), (1, "#14182c")] if dark else CLOUD
    return [g.L(_cloud(g, cx, cy, s), g.vgrad(stops, cy - 14 * s, cy + 8 * s)),
            g.L(g.path(g.arc(cx - 1 * s, cy - 4 * s, 8 * s, 200, 290, 1.6 * s), g.arc(cx - 10 * s, cy + 1 * s, 5.2 * s, 190, 260, 1.4 * s)),
                g.solid("#ffffff", 0.45), outline=False, bevel=False)]


def _hellfire(g, cx, by, w, h, lean=0.0, outline=True):
    """Piekielny ogien Infernalisty: karmazynowy plaszcz, pomaranczowy srodek, jasny rdzen."""
    f = g.glyph.fire(cx, by, w, h, lean)
    top = by - h
    return [g.L(f["outer"], g.vgrad([(0, "#6a0420"), (0.5, "#cc1630"), (1, "#ff4a28")], top, by), outline=outline),
            g.L(f["middle"], g.vgrad([(0, "#ff3a2a"), (1, "#ff9a3a")], top + h * 0.3, by), outline=False),
            g.L(f["core"], g.vgrad([(0, "#ffc860"), (1, "#fff6d8")], top + h * 0.6, by), outline=False, bevel=False)]


def _rot_layers(g, layers, deg, cx, cy):
    for layer in layers:
        layer["path"] = g.rotate(layer["path"], deg, cx, cy)
    return layers


def _golem(g, cx=32.0):
    """Golem z przodu: mala glowa, szerokie barki, ciezkie rece z piesciami, krotkie nogi."""
    return {
        "head": g.rrect(cx - 6, 8, cx + 6, 19.5, 3),
        "torso": g.poly((cx - 17, 20), (cx + 17, 20), (cx + 19.5, 27), (cx + 12, 42), (cx - 12, 42), (cx - 19.5, 27)),
        "arms": g.path(g.rrect(cx - 25, 21, cx - 16, 40, 4), g.rrect(cx + 16, 21, cx + 25, 40, 4)),
        "fists": g.path(g.circle(cx - 20.5, 43, 5.6, 24), g.circle(cx + 20.5, 43, 5.6, 24)),
        "legs": g.path(g.rrect(cx - 12, 40, cx - 3, 56, 2.5), g.rrect(cx + 3, 40, cx + 12, 56, 2.5)),
    }


def _golem_layers(g, body, limbs, y0=8, y1=56):
    p = _golem(g)
    return p, [
        g.L(g.path(p["legs"], p["arms"]), g.vgrad(limbs, y0, y1)),
        g.L(p["fists"], g.vgrad(limbs, 36, 50)),
        g.L(p["torso"], g.vgrad(body, 18, 44)),
        g.L(p["head"], g.vgrad(body, 8, 20)),
    ]


# ---------------------------------------------------------------- Elementalist

def prismatic_bolt(g):
    c = (38.0, 26.0)
    u = (math.cos(math.radians(-45)), math.sin(math.radians(-45)))
    n = (-u[1], u[0])
    front = (c[0] + u[0] * 19, c[1] + u[1] * 19)
    back = (c[0] - u[0] * 12, c[1] - u[1] * 12)
    s1 = (c[0] + n[0] * 8.5, c[1] + n[1] * 8.5)
    s2 = (c[0] - n[0] * 8.5, c[1] - n[1] * 8.5)
    layers = []
    for k, color in ((1, FIRE_C), (0, VOLT_C), (-1, EARTH_C)):
        ox, oy = n[0] * 5.4 * k, n[1] * 5.4 * k
        tail = [(back[0] - u[0] * 26 + ox * 1.7, back[1] - u[1] * 26 + oy * 1.7), (back[0] + ox * 0.6, back[1] + oy * 0.6)]
        layers.append(g.L(g.stroke(tail, 5, taper=(1.2, 7.5)), g.solid(color), outline=True, bevel=False))
        layers.append(g.L(g.stroke(tail, 2, taper=(0.4, 2.6)), g.solid("#ffffff", 0.6), outline=False, bevel=False))
    layers += [
        g.L(g.poly(front, s1, back, s2), g.lin(CRYSTAL, s2[0], s2[1], s1[0], s1[1])),
        g.L(g.poly(front, s1, c), g.solid("#ffffff", 0.55), outline=False, bevel=False),
        g.L(g.poly(back, s2, c), g.solid("#1a5a52", 0.45), outline=False, bevel=False),
        _spark(g, front[0], front[1], 6),
    ]
    return {"layers": layers, "glow_strength": 0.7}


def elemental_ward(g):
    """Okragla tarcza podzielona na trzy sektory zywiolow, krysztalowy umbo w srodku."""
    cx, cy, r = 32.0, 33.0, 20.5
    sectors = (
        (-90, 30, [(0, "#ffd070"), (0.5, "#ff7a1a"), (1, "#8a2006")]),
        (30, 150, [(0, "#fff0c8"), (0.5, "#c89048"), (1, "#4a2c0c")]),
        (150, 270, [(0, "#f4e8ff"), (0.5, "#a46cf4"), (1, "#3e1478")]),
    )
    layers = [g.L(g.circle(cx, cy, r + 4, 48), g.lin([(0, "#e8fff8"), (0.5, "#6aa89c"), (1, "#1e4a44")], 10, 8, 54, 58))]
    for a0, a1, stops in sectors:
        pts = [(cx, cy)] + g.arcpts(cx, cy, r, a0, a1, 20)
        mid = math.radians((a0 + a1) / 2.0)
        mx, my = cx + r * 0.6 * math.cos(mid), cy + r * 0.6 * math.sin(mid)
        layers.append(g.L(g.poly(*pts), g.radial(stops, mx - 4, my - 4, r * 0.9), outline=False))
    spokes = g.path(*[g.stroke([(cx, cy), (cx + r * math.cos(math.radians(a)), cy + r * math.sin(math.radians(a)))], 2.2, caps=False)
                      for a in (-90, 30, 150)])
    layers += [
        g.L(spokes, g.lin([(0, "#e8fff8"), (1, "#2a5a52")], 12, 12, 52, 54), outline=False),
        g.L(g.arc(cx, cy, r + 2, 200, 270, 1.4), g.solid("#ffffff", 0.6), outline=False, bevel=False),
        g.L(g.circle(cx, cy, 6.2, 28), g.radial([(0, "#ffffff"), (0.5, "#bff8ea"), (1, "#3a8a7c")], cx - 2, cy - 2, 8)),
    ]
    return layers


def flame_golem(g):
    basalt = [(0, "#6a5650"), (0.5, "#3a2c28"), (1, "#160e0c")]
    p, layers = _golem_layers(g, basalt, [(0, "#4e3e3a"), (1, "#120a08")])
    cracks = g.path(g.glyph.crack([(24, 24), (29, 31), (27, 38)], 2.0, 0.6), g.glyph.crack([(40, 23), (35, 30), (38, 39)], 2.0, 0.6),
                    g.glyph.crack([(9, 26), (10, 35)], 1.6, 0.6), g.glyph.crack([(55, 26), (54, 35)], 1.6, 0.6))
    layers = g.glyph.fire_layers(32, 16, 20, 15, lean=1) + layers + [
        g.L(cracks, g.solid("#ffa030"), outline=False, bevel=False, blend="add", alpha=0.95),
        g.L(g.circle(32, 30, 4.2, 20), g.radial(FIRE_ORB, 31, 29, 6), outline=False),
        g.L(g.path(g.rect(27, 13, 30.5, 15.2), g.rect(33.5, 13, 37, 15.2)), g.solid("#ffd060"), outline=False, bevel=False),
    ]
    return {"layers": layers, "glow": "#ff8a2a", "glow_strength": 0.6}


def earthen_wave(g):
    """Zawijajaca sie fala ziemi idaca w prawo (nie kolce - kolce skalne ma Titan)."""
    pts = g.bez((4, 57), (20, 50), (26, 18), (42, 13), n=16)
    pts += g.bez((42, 13), (53, 10), (60, 18), (57, 28), n=12)[1:]
    pts += g.bez((57, 28), (54, 21), (47, 21), (46, 28), n=10)[1:]
    pts += g.bez((46, 28), (45, 38), (52, 48), (60, 57), n=12)[1:]
    wave = g.poly(*pts)
    strata = g.path(g.stroke(g.bez((12, 54), (24, 46), (30, 26), (40, 19), n=12), 1.4, caps=False),
                    g.stroke(g.bez((22, 56), (32, 48), (34, 34), (42, 27), n=12), 1.3, caps=False),
                    g.stroke(g.bez((34, 57), (40, 50), (40, 42), (44, 36), n=10), 1.2, caps=False))
    hollow = g.poly(*(g.bez((47, 28), (48, 22), (54, 22), (56, 28), n=8) + g.bez((56, 28), (54, 33), (49, 33), (47, 28), n=8)[1:-1]))
    debris = []
    for x, y, r, a in ((30, 9, 2.4, 20), (52, 5, 2.0, 50), (21, 17, 1.8, 10), (61, 36, 1.6, 30), (37, 4, 1.4, 0)):
        debris += g.rotate(g.poly((x - r, y - r * 0.6), (x + r * 0.4, y - r), (x + r, y + r * 0.3), (x - r * 0.2, y + r)), a, x, y)
    return [
        g.L(g.rect(3, 55, 61, 61), g.solid("#e0b060", 0.35), outline=False, bevel=False, blend="add"),
        g.L(wave, g.lin([(0, "#f4e0b0"), (0.45, "#b08448"), (1, "#3e2610")], 30, 10, 44, 58)),
        g.L(strata, g.solid("#4a2e12", 0.7), outline=False, bevel=False),
        g.L(hollow, g.solid("#1e1208"), outline=False, bevel=False),
        g.L(g.stroke(g.bez((30, 22), (36, 14), (46, 12), (54, 15), n=10), 2.0, taper=(0.6, 2.4)), g.solid("#fff4d8", 0.7),
            outline=False, bevel=False),
        g.L(debris, g.vgrad(STONE, 2, 40)),
    ]


def stone_golem(g):
    p, layers = _golem_layers(g, STONE, [(0, "#bcae94"), (0.6, "#6a5c4a"), (1, "#2e261e")])
    cracks = g.path(g.glyph.crack([(22, 22), (27, 29)], 1.6, 0.5), g.glyph.crack([(43, 24), (37, 33), (40, 40)], 1.6, 0.5),
                    g.glyph.crack([(17, 30), (21, 36)], 1.3, 0.5))
    rune = g.poly((32, 25), (37.5, 34), (26.5, 34))
    return layers + [
        g.L(cracks, g.solid("#241c14", 0.9), outline=False, bevel=False),
        g.L(g.stroke([(32, 25), (37.5, 34), (26.5, 34), (32, 25)], 1.8), g.solid("#ffc860"), outline=False, bevel=False, blend="add"),
        g.L(rune, g.solid("#ffb040", 0.35), outline=False, bevel=False, blend="add"),
        g.L(g.path(g.rect(27, 12.5, 30.5, 14.6), g.rect(33.5, 12.5, 37, 14.6)), g.solid("#ffd070"), outline=False, bevel=False),
    ]


def cascade(g):
    centers = [(32, 23.5), (23.8, 38), (40.2, 38)]
    layers = [g.L(g.circle(32, 33, 6, 20), g.solid("#ffffff"), outline=False, bevel=False, blend="add", alpha=0.6)]
    rims = ([(0, "#ffe08a"), (0.5, "#ff7a1a"), (1, "#8a2006")], [(0, "#f4e8ff"), (0.5, "#a46cf4"), (1, "#3e1478")],
            [(0, "#fff0c8"), (0.5, "#c89048"), (1, "#4a2c0c")])
    for (x, y), stops in zip(centers, rims):
        layers.append(g.L(g.ring(x, y, 13.5, 9.5), g.lin(stops, x - 10, y - 10, x + 10, y + 12)))
        layers.append(g.L(g.arc(x, y, 11.5, 200, 270, 1.4), g.solid("#ffffff", 0.6), outline=False, bevel=False))
    return {"layers": layers, "glow_strength": 0.6}


def lightning_golem(g):
    crystal = [(0, "#f6eeff"), (0.45, "#a47ce8"), (1, "#3a1a72")]
    p, layers = _golem_layers(g, crystal, [(0, "#c8aef4"), (0.6, "#6a44b4"), (1, "#24104a")])
    facets = g.path(g.stroke([(15, 20), (32, 42)], 1.0, caps=False), g.stroke([(49, 20), (32, 42)], 1.0, caps=False),
                    g.stroke([(19.5, 27), (44.5, 27)], 0.9, caps=False))
    layers += [
        g.L(facets, g.solid("#ffffff", 0.35), outline=False, bevel=False),
        g.L(_bolt(g, 32.5, 31, 7, 9.5), g.lin(BOLT_FILL, 28, 22, 36, 40), outline=False),
        g.L(g.path(g.rect(27, 12.5, 30.5, 14.6), g.rect(33.5, 12.5, 37, 14.6)), g.solid("#fff6c0"), outline=False, bevel=False),
        _spark(g, 11.5, 49, 4.5, "#e6d2ff"), _spark(g, 52.5, 49, 4.5, "#e6d2ff"), _spark(g, 32, 4.5, 3.6, "#e6d2ff"),
    ]
    return {"layers": layers, "glow": "#b48cff", "glow_strength": 0.65}


def prismatic_shield(g):
    def hexp(r, cy=33):
        return [(32 + r * math.cos(math.radians(-90 + 60 * k)), cy + r * math.sin(math.radians(-90 + 60 * k))) for k in range(6)]
    outer = hexp(27)
    body = hexp(22)
    layers = [
        g.L(g.poly(*outer), g.solid("#9ff0dc", 0.18), outline=False, bevel=False, blend="add"),
        g.L(g.stroke(outer + [outer[0]], 1.4), g.solid("#bff8ea", 0.7), outline=False, bevel=False, blend="add"),
        g.L(g.poly(*body), g.lin(CRYSTAL, 14, 12, 50, 56)),
    ]
    tints = ("#ff8a2a", "#c79cff", "#e0b060", "#ff8a2a", "#c79cff", "#e0b060")
    for k in range(6):
        a, b = body[k], body[(k + 1) % 6]
        layers.append(g.L(g.poly((32, 33), a, b), g.solid(tints[k], 0.30 if k % 2 else 0.42), outline=False, bevel=False))
    spokes = g.path(*[g.stroke([(32, 33), p], 1.0, caps=False) for p in body])
    layers += [
        g.L(spokes, g.solid("#ffffff", 0.55), outline=False, bevel=False),
        g.L(g.poly(*hexp(9)), g.solid("#ffffff", 0.55), outline=False, bevel=False),
        g.L(g.poly(body[5], body[0], (32, 33)), g.solid("#ffffff", 0.35), outline=False, bevel=False),
    ]
    return layers


def confluence(g):
    layers = []
    for k, color in enumerate((FIRE_C, VOLT_C, EARTH_C)):
        pts = []
        for i in range(25):
            t = i / 24.0
            a = math.radians(-90 + k * 120 + t * 200)
            r = 25 - t * 21
            pts.append((32 + r * math.cos(a), 32 + r * math.sin(a)))
        layers.append(g.L(g.stroke(pts, 7, taper=(2.0, 8.5)), g.solid(color), outline=True))
        layers.append(g.L(g.stroke(pts, 2.4, taper=(0.6, 3.0)), g.solid("#ffffff", 0.55), outline=False, bevel=False))
    layers.append(g.L(g.circle(32, 32, 5, 20), g.radial([(0, "#ffffff"), (1, "#bff8ea")], 31, 31, 6), outline=False))
    return {"layers": layers, "glow_strength": 0.7}


def golem_onslaught(g):
    arm = g.rrect(4, 29, 28, 41, 4)
    fist = g.rrect(23, 22, 45, 46, 6)
    knuckles = g.path(g.circle(44.5, 26.5, 4.0, 18), g.circle(46, 32, 4.0, 18), g.circle(46, 37.5, 4.0, 18), g.circle(44.5, 42.5, 3.6, 18))
    thumb = g.rrect(25, 39, 41, 48, 4)
    runes = []
    for (x, y), color in zip(((44.5, 26.5), (46, 32), (46, 37.5)), (FIRE_C, VOLT_C, EARTH_C)):
        runes.append((g.circle(x, y, 1.9, 12), color))
    layers = [
        g.L(g.glyph.speed_lines(2, 20, (16, 24, 48, 56), 2.0), g.solid("#bff8ea"), outline=False, bevel=False, blend="add", alpha=0.8),
        g.L(arm, g.vgrad([(0, "#bcae94"), (1, "#3a3026")], 29, 41)),
        g.L(g.path(fist, knuckles), g.vgrad(STONE, 22, 48)),
        g.L(thumb, g.vgrad([(0, "#c8b89c"), (1, "#4a3e30")], 39, 48)),
        g.L(g.path(g.stroke([(31, 24), (31, 38)], 1.2, caps=False), g.stroke([(37, 23), (37, 38)], 1.2, caps=False)),
            g.solid("#2e2620", 0.8), outline=False, bevel=False),
    ]
    for pth, color in runes:
        layers.append(g.L(pth, g.solid(color), outline=False, bevel=False))
        layers.append(g.L(pth, g.solid(color), outline=False, bevel=False, blend="add", alpha=0.6))
    return {"layers": _rot_layers(g, layers, -32, 30, 34) + [
        g.L(g.glyph.burst(53, 15, 10, 3.5, 8, -70), g.solid("#fff0c8"), outline=False, bevel=False, blend="add", alpha=0.9)],
        "glow_strength": 0.6}


def golemsmith(g):
    heart = g.glyph.heart(32, 32, 1.45)
    veins = [
        (g.stroke([(32, 34), (25, 26), (18, 24)], 2.0, taper=(2.4, 1.0)), FIRE_C),
        (g.stroke([(32, 34), (40, 26), (47, 22)], 2.0, taper=(2.4, 1.0)), VOLT_C),
        (g.stroke([(32, 34), (31, 43), (33, 50)], 2.0, taper=(2.4, 1.0)), EARTH_C),
    ]
    layers = [
        g.L(heart, g.lin([(0, "#e8dcc4"), (0.5, "#8e7c64"), (1, "#3a3028")], 14, 12, 50, 56)),
        g.L(g.poly((14, 22), (26, 16), (30, 24), (20, 30)), g.solid("#ffffff", 0.22), outline=False, bevel=False),
    ]
    for pth, color in veins:
        layers.append(g.L(pth, g.solid(color, 0.55), outline=False, bevel=False, blend="add"))
        layers.append(g.L(pth, g.solid(color), outline=False, bevel=False))
    gem = g.poly((32, 27), (38, 34), (32, 41), (26, 34))
    layers += [
        g.L(gem, g.lin(CRYSTAL, 26, 27, 38, 41)),
        g.L(g.poly((32, 27), (38, 34), (32, 34)), g.solid("#ffffff", 0.6), outline=False, bevel=False),
    ]
    return layers


def elemental_avatar(g):
    body = g.bez((10, 60), (12, 48), (20, 42), (27, 40), n=10)
    body += [(37, 40)]
    body += g.bez((37, 40), (44, 42), (52, 48), (54, 60), n=10)[1:]
    layers = [
        g.L(g.glyph.burst(32, 30, 28, 12, 12, -90), g.solid("#7fe8d0"), outline=False, bevel=False, blend="add", alpha=0.35),
        g.L(g.poly(*body), g.vgrad([(0, "#dffff6"), (0.6, "#4aa896"), (1, "#0e3a34")], 38, 62)),
        g.L(g.rrect(28.5, 34, 35.5, 42, 2), g.vgrad([(0, "#bff8ea"), (1, "#3a8a7c")], 34, 42)),
        g.L(g.ellipse(32, 29, 8.5, 9.5, 0, 32), g.radial([(0, "#ffffff"), (0.6, "#bff8ea"), (1, "#4aa896")], 30, 26, 12)),
        g.L(g.path(g.poly((26.5, 28), (30.5, 29.5), (26.5, 31)), g.poly((37.5, 28), (33.5, 29.5), (37.5, 31))),
            g.solid("#0e3a34"), outline=False, bevel=False),
    ]
    for (x, y), stops in zip(((15, 15), (32, 9), (49, 15)), (FIRE_ORB, VOLT_ORB, EARTH_ORB)):
        layers += [_orb(g, x, y, 6.3, stops), _shine(g, x, y, 6.3)]
    return {"layers": layers, "glow_strength": 0.6}


# ---------------------------------------------------------------- Stormweaver

def spark(g):
    layers = []
    for k, (x1, y1) in enumerate(((10, 12), (54, 14), (52, 52), (12, 50))):
        layers += _arc_layers(g, _zigzag(32, 32, x1, y1, 4, 3.0, seed=k + 3), 2.0, outline=False, glow=0.35)
    layers += [
        g.L(g.glyph.burst(32, 32, 24, 5.5, 4, -90), g.lin(BOLT_FILL, 20, 12, 44, 52)),
        g.L(g.glyph.burst(32, 32, 13, 3.5, 4, -45), g.solid("#ffffff", 0.9), outline=False, bevel=False),
        g.L(g.circle(32, 32, 4, 20), g.solid("#ffffff"), outline=False, bevel=False),
    ]
    return {"layers": layers, "glow_strength": 0.8}


def static_field(g):
    boot = [(16, 9), (33, 9)]
    boot += g.bez((33, 9), (33, 20), (34, 28), (36, 33), n=8)[1:]
    boot += g.bez((36, 33), (44, 35), (53, 39), (56, 46), n=10)[1:]
    boot += g.bez((56, 46), (57, 50), (55, 52), (52, 52), n=6)[1:]
    boot += [(17, 52)]
    boot += g.bez((17, 52), (14, 46), (15, 36), (16, 28), n=8)[1:]
    cuff = g.rrect(13.5, 5, 35.5, 13, 3)
    sole = g.rrect(15, 50, 56, 56, 2.4)
    return {"layers": [
        g.L(g.glyph.speed_lines(1, 13, (20, 28, 36, 44), 2.0), g.solid("#9cc4ff"), outline=False, bevel=False, blend="add", alpha=0.9),
        g.L(g.poly(*boot), g.lin([(0, "#8a96cc"), (0.5, "#3e4a80"), (1, "#181e40")], 16, 8, 50, 56)),
        g.L(g.poly((19, 13), (24, 13), (23, 46), (19, 48)), g.solid("#ffffff", 0.18), outline=False, bevel=False),
        g.L(sole, g.vgrad([(0, "#5a5f7a"), (1, "#14162a")], 50, 56)),
        g.L(cuff, g.vgrad(BOLT_FILL, 5, 13)),
        g.L(_bolt(g, 26, 30, 8, 12, 10), g.lin(BOLT_FILL, 20, 18, 34, 44), outline=False),
        _spark(g, 57, 36, 5), _spark(g, 45, 26, 3.6), _spark(g, 7, 52, 3.4),
    ], "glow_strength": 0.6}


def chain_lightning(g):
    nodes = [(10, 12), (26, 40), (44, 18), (54, 50)]
    layers = []
    for k in range(3):
        (x0, y0), (x1, y1) = nodes[k], nodes[k + 1]
        layers += _arc_layers(g, _zigzag(x0, y0, x1, y1, 5, 3.2, seed=11 + k), 3.0)
    for x, y in nodes[1:]:
        layers.append(g.L(g.circle(x, y, 5.2, 24), g.radial([(0, "#ffffff"), (0.5, "#bfe0ff"), (1, "#4a6ad8")], x - 1, y - 1, 7)))
    layers.append(_spark(g, 10, 12, 6))
    return {"layers": layers, "glow_strength": 0.75}


def thunderhead(g):
    return {"layers": [
        g.L(_bolt(g, 31, 43, 10.5, 15), g.lin(BOLT_FILL, 24, 28, 38, 58)),
    ] + _cloud_layers(g, 32, 21, 1.4), "glow_strength": 0.7}


def storm_shield(g):
    arcs = []
    for k, (a0, a1) in enumerate(((200, 250), (300, 350), (20, 70), (110, 160))):
        p0 = (32 + 22 * math.cos(math.radians(a0)), 32 + 22 * math.sin(math.radians(a0)))
        p1 = (32 + 22 * math.cos(math.radians(a1)), 32 + 22 * math.sin(math.radians(a1)))
        arcs += _arc_layers(g, _zigzag(p0[0], p0[1], p1[0], p1[1], 4, 2.6, seed=20 + k), 1.8, outline=False, glow=0.5)
    return {"layers": [
        g.L(g.circle(32, 32, 23, 48), g.radial([(0, "#1a2260"), (0.75, "#3c5ac8"), (1, "#bfe0ff")], 32, 32, 23, 0.65), outline=False, bevel=False),
        g.L(g.ring(32, 32, 24, 21.5), g.lin([(0, "#ffffff"), (0.5, "#9cc4ff"), (1, "#3a5ad0")], 10, 10, 54, 54)),
        g.L(g.arc(32, 32, 17, 200, 260, 2.4), g.solid("#ffffff", 0.6), outline=False, bevel=False),
        g.L(_bolt(g, 33, 32, 9, 13), g.lin(BOLT_FILL, 26, 19, 40, 45)),
    ] + arcs, "glow_strength": 0.6}


def ball_lightning(g):
    layers = []
    for k in range(7):
        a = math.radians(-80 + k * 51)
        x1, y1 = 32 + 27 * math.cos(a), 32 + 27 * math.sin(a)
        layers += _arc_layers(g, _zigzag(32 + 10 * math.cos(a), 32 + 10 * math.sin(a), x1, y1, 4, 2.4, seed=30 + k), 1.6,
                              outline=False, glow=0.4)
    layers += [
        g.L(g.circle(32, 32, 14, 40), g.radial([(0, "#ffffff"), (0.35, "#dceeff"), (0.7, "#6a8cff"), (1, "#2a3a9a")], 29, 29, 17)),
        g.L(g.path(g.stroke(_zigzag(22, 30, 42, 34, 5, 3, 5), 1.4), g.stroke(_zigzag(30, 22, 34, 42, 5, 3, 6), 1.4)),
            g.solid("#ffffff"), outline=False, bevel=False, blend="add", alpha=0.85),
        _shine(g, 32, 32, 14, 0.6),
    ]
    return {"layers": layers, "glow_strength": 0.8}


def lightning_nova(g):
    layers = [
        g.L(g.ring(32, 32, 27, 24.5), g.solid("#9cc4ff"), outline=False, bevel=False, blend="add", alpha=0.75),
        g.L(g.ring(32, 32, 29, 23), g.solid("#4a6ad8"), outline=False, bevel=False, blend="add", alpha=0.3),
    ]
    for k in range(8):
        a = math.radians(-90 + k * 45)
        layers += _arc_layers(g, _zigzag(32 + 6 * math.cos(a), 32 + 6 * math.sin(a), 32 + 23 * math.cos(a), 32 + 23 * math.sin(a),
                                         3, 2.2, seed=40 + k), 2.2, outline=False, glow=0.45)
    layers += [
        g.L(g.glyph.burst(32, 32, 13, 5, 8, -90), g.lin(BOLT_FILL, 22, 22, 42, 42)),
        g.L(g.circle(32, 32, 4.5, 20), g.solid("#ffffff"), outline=False, bevel=False),
    ]
    return {"layers": layers, "glow_strength": 0.7}


def eye_of_the_storm(g):
    layers = []
    for k in range(2):
        pts = []
        for i in range(31):
            t = i / 30.0
            a = math.radians(k * 180 - 60 + t * 250)
            r = 7 + t * 20
            pts.append((32 + r * math.cos(a), 32 + r * math.sin(a)))
        layers.append(g.L(g.stroke(pts, 12, taper=(13.0, 2.0)), g.lin([(0, "#c8d0f0"), (0.5, "#5a64a0"), (1, "#20264a")], 12, 8, 52, 58)))
        layers.append(g.L(g.stroke(pts[:20], 2.0, taper=(2.4, 0.6)), g.solid("#ffffff", 0.45), outline=False, bevel=False))
    layers += [
        g.L(g.circle(32, 32, 6.5, 24), g.radial([(0, "#ffffff"), (0.6, "#bfe0ff"), (1, "#4a6ad8")], 31, 31, 8)),
        _spark(g, 50, 13, 4.5), _spark(g, 13, 52, 4.0),
    ]
    return {"layers": layers, "glow_strength": 0.55}


def thunderstorm(g):
    rain = []
    for x, y in ((13, 38), (21, 46), (41, 46), (49, 38), (29, 54), (52, 52)):
        rain += g.stroke([(x, y), (x - 3, y + 7)], 1.4)
    return {"layers": [
        g.L(rain, g.solid("#9cc4ff"), outline=False, bevel=False, blend="add", alpha=0.85),
        g.L(g.path(_bolt(g, 18, 44, 6, 10), _bolt(g, 45, 45, 6, 10)), g.lin(BOLT_FILL, 12, 34, 50, 56)),
        g.L(_bolt(g, 32, 46, 7.5, 13), g.lin(BOLT_FILL, 26, 34, 38, 60)),
    ] + _cloud_layers(g, 40, 15, 0.95, dark=True) + _cloud_layers(g, 28, 22, 1.25), "glow_strength": 0.7}


def tempest(g):
    rings = []
    for k in range(13):
        t = k / 12.0
        rings.append((32 + math.sin(t * 3.4) * 6 * t, 12 + t * 44, 26 * (1 - t) ** 1.25 + 2.5))
    left = [(cx - hw, y) for cx, y, hw in rings]
    right = [(cx + hw, y) for cx, y, hw in reversed(rings)]
    bands = []
    for cx, y, hw in rings[1:-2:2]:
        pts = [(cx + hw * math.cos(math.radians(a)), y + hw * 0.22 * math.sin(math.radians(a))) for a in range(8, 173, 12)]
        bands += g.stroke(pts, 1.5, caps=False)
    top = [(32 + 27 * math.cos(math.radians(a)), 12 + 5 * math.sin(math.radians(a))) for a in range(0, 360, 10)]
    layers = [
        g.L(g.poly(*(left + right)), g.lin([(0, "#d0d8f4"), (0.5, "#5a64a0"), (1, "#1a1e36")], 10, 8, 50, 58)),
        g.L(bands, g.solid("#ffffff", 0.45), outline=False, bevel=False),
        g.L(g.poly(*top), g.vgrad([(0, "#e0e6ff"), (1, "#5a64a0")], 7, 17)),
        g.L(g.ellipse(32, 12, 15, 2.2, 0, 24), g.solid("#14182c", 0.7), outline=False, bevel=False),
    ]
    layers += _arc_layers(g, _zigzag(10, 26, 54, 42, 5, 4, 50), 2.8)
    return {"layers": layers, "glow_strength": 0.6}


def stormcaller(g):
    staff = g.stroke([(12, 60), (39, 22)], 4.0)
    fork = g.path(g.stroke(g.bez((39, 22), (34, 14), (37, 7), n=8), 3.0, taper=(3.6, 1.4)),
                  g.stroke(g.bez((39, 22), (49, 20), (53, 12), n=8), 3.0, taper=(3.6, 1.4)))
    layers = _cloud_layers(g, 42, 11, 0.75)
    layers += [
        g.L(staff, g.lin([(0, "#d8c8a8"), (1, "#4a3a28")], 12, 60, 39, 22)),
        g.L(fork, g.lin([(0, "#e8f0ff"), (1, "#5a6ab0")], 34, 6, 52, 22)),
        g.L(g.circle(43, 16, 5.8, 24), g.radial([(0, "#ffffff"), (0.5, "#bfe0ff"), (1, "#4a6ad8")], 42, 15, 7)),
    ]
    layers += _arc_layers(g, _zigzag(44, 21, 52, 36, 3, 2.0, 61), 1.6, outline=False, glow=0.5)
    layers += _arc_layers(g, _zigzag(40, 21, 30, 32, 3, 2.0, 62), 1.6, outline=False, glow=0.5)
    return {"layers": layers, "glow_strength": 0.65}


def storm_incarnate(g):
    body = g.poly((25, 20), (39, 20), (37, 36), (33.5, 46), (32, 56), (30.5, 46), (27, 36))
    arms = g.path(g.stroke([(26, 22), (17, 17), (11, 7)], 4.2, taper=(4.6, 3.0)), g.stroke([(38, 22), (47, 17), (53, 7)], 4.2, taper=(4.6, 3.0)))
    layers = [
        g.L(g.glyph.burst(32, 30, 30, 12, 10, -90), g.solid("#6a8cff"), outline=False, bevel=False, blend="add", alpha=0.4),
        g.L(g.path(body, arms), g.lin([(0, "#ffffff"), (0.5, "#bfe0ff"), (1, "#3a5ad0")], 24, 8, 40, 58)),
        g.L(g.circle(32, 13.5, 5.6, 24), g.radial([(0, "#ffffff"), (1, "#9cc4ff")], 31, 12, 7)),
        g.L(g.path(g.rect(29.2, 12.6, 31, 14), g.rect(33, 12.6, 34.8, 14)), g.solid("#1a2260"), outline=False, bevel=False),
    ]
    layers += _arc_layers(g, _zigzag(11, 7, 4, 32, 3, 2.4, 71), 2.0, outline=False, glow=0.5)
    layers += _arc_layers(g, _zigzag(53, 7, 60, 32, 3, 2.4, 72), 2.0, outline=False, glow=0.5)
    layers += _arc_layers(g, _zigzag(32, 50, 20, 61, 3, 2.0, 73), 1.8, outline=False, glow=0.5)
    layers += _arc_layers(g, _zigzag(32, 50, 44, 61, 3, 2.0, 74), 1.8, outline=False, glow=0.5)
    return {"layers": layers, "glow_strength": 0.75}


# ---------------------------------------------------------------- Infernalist

def fireball(g):
    tail = _rot_layers(g, _hellfire(g, 40, 25, 24, 40, lean=0), -135, 40, 25)
    return tail + [
        g.L(g.circle(40, 25, 11.5, 36), g.radial([(0, "#fffbe0"), (0.35, "#ffc040"), (0.75, "#ff4a20"), (1, "#a00c20")], 37, 22, 14)),
        _shine(g, 40, 25, 11.5, 0.6),
        _spark(g, 55, 12, 3.6, "#ffd080"), _spark(g, 56, 36, 2.8, "#ffd080"),
    ]


def ember_skin(g):
    palm = g.rrect(20, 27, 44, 49, 7)
    fingers = g.path(g.stroke([(23.8, 30), (22.5, 14)], 5.6), g.stroke([(29.6, 29), (29.6, 9)], 5.8),
                     g.stroke([(35.4, 29), (36.2, 10)], 5.8), g.stroke([(41, 31), (43, 16)], 5.2))
    thumb = g.stroke([(22, 44), (15, 37), (11, 28)], 6.0)
    wrist = g.rrect(24, 46, 40, 61, 3)
    cracks = g.path(g.glyph.crack([(31, 33), (27, 39), (29, 46)], 1.8, 0.5), g.glyph.crack([(31, 33), (37, 37), (40, 44)], 1.6, 0.5),
                    g.glyph.crack([(29.6, 28), (29.6, 15)], 1.4, 0.5), g.glyph.crack([(36, 28), (36.4, 17)], 1.4, 0.5),
                    g.glyph.crack([(31, 52), (33, 59)], 1.4, 0.5))
    return [
        g.L(g.path(palm, fingers, thumb, wrist), g.lin([(0, "#6a3a3a"), (0.5, "#3a1a1e"), (1, "#16080c")], 14, 8, 46, 60)),
        g.L(cracks, g.solid("#ffa040"), outline=False, bevel=False, blend="add", alpha=1.0),
        g.L(cracks, g.solid("#ff4a20"), outline=False, bevel=False, blend="add", alpha=0.4),
        _spark(g, 50, 10, 3.6, "#ffb060"), _spark(g, 12, 14, 3.0, "#ffb060"), _spark(g, 52, 30, 2.6, "#ffb060"),
    ]


def flame_wall(g):
    layers = []
    for x, h, lean in ((10, 20, -1), (21, 29, 1), (32, 36, 0), (43, 29, -1), (54, 20, 1)):
        layers += _hellfire(g, x, 47, 13, h, lean=lean)
    wall = g.rrect(4, 45, 60, 58, 2)
    joints = g.path(g.stroke([(5, 51.5), (59, 51.5)], 0.9, caps=False),
                    *[g.stroke([(x, 45.5), (x, 51.5)], 0.9, caps=False) for x in (14, 28, 42, 54)],
                    *[g.stroke([(x, 51.5), (x, 57.5)], 0.9, caps=False) for x in (8, 21, 35, 48)])
    return layers + [
        g.L(wall, g.vgrad([(0, "#6a5050"), (1, "#22141a")], 45, 58)),
        g.L(joints, g.solid("#120608", 0.85), outline=False, bevel=False),
        g.L(g.rect(5, 45.2, 59, 46.6), g.solid("#ff8a40", 0.7), outline=False, bevel=False, blend="add"),
    ]


def summon_imp(g):
    head = g.ellipse(32, 36, 14.5, 13.5, 0, 40)
    ears = g.path(g.poly((19, 33), (3, 20), (8, 31), (18, 40)), g.poly((45, 33), (61, 20), (56, 31), (46, 40)))
    horns = g.path(g.glyph.horn(g.bez((25, 25), (22, 17), (24, 11), n=8), 4.6, 1.0), g.glyph.horn(g.bez((39, 25), (42, 17), (40, 11), n=8), 4.6, 1.0))
    eyes = g.path(g.poly((22.5, 31), (30, 33.5), (24, 35.5)), g.poly((41.5, 31), (34, 33.5), (40, 35.5)))
    mouth = g.bez((22, 41), (27, 49), (37, 49), (42, 41), n=12)
    mouth += g.bez((42, 41), (37, 44), (27, 44), (22, 41), n=12)[1:-1]
    teeth = g.path(*[g.poly((x, 43.6), (x + 2.4, 43.8), (x + 1.2, 46.5)) for x in (25.6, 29, 32.6, 36)])
    return [
        g.L(ears, g.vgrad(DEMON_SKIN, 20, 40)),
        g.L(horns, g.vgrad(HORN, 10, 26)),
        g.L(head + g.hole(g.poly(*mouth)), g.radial([(0, "#f0606e"), (0.55, "#a01632"), (1, "#3a0412")], 28, 30, 20)),
        g.L(g.poly(*mouth), g.solid("#1a0206"), outline=False, bevel=False),
        g.L(teeth, g.solid("#fff4e8"), outline=False, bevel=False),
        g.L(eyes, g.solid("#ffd040"), outline=False, bevel=False),
        g.L(eyes, g.solid("#ff9a20"), outline=False, bevel=False, blend="add", alpha=0.6),
    ]


def infernal_shield(g):
    outer = g.glyph.heater_shield(32, 33, 38, 46)
    inner = g.glyph.heater_shield(32, 32.5, 30, 38)
    return {"layers": [
        g.L(outer, g.lin([(0, "#8a7078"), (0.5, "#3a2830"), (1, "#120a0e")], 12, 10, 52, 58)),
        g.L(inner, g.radial([(0, "#6a1430"), (1, "#1e0410")], 32, 28, 24), outline=False),
        g.L(g.glyph.drop(32, 37, 8.5, 21), g.mat("blood", 16, 46), outline=False),
        g.L(g.ellipse(28.8, 34.5, 2.2, 3.6, 20, 16), g.solid("#ffffff", 0.7), outline=False, bevel=False),
        g.L(g.path(g.stroke(g.bez((14, 14), (13, 30), (20, 44), (32, 54), n=14), 1.6),
                   g.stroke(g.bez((50, 14), (51, 30), (44, 44), (32, 54), n=14), 1.6)), g.solid("#ff4a30"), outline=False,
            bevel=False, blend="add", alpha=0.8),
    ], "glow_strength": 0.65}


def meteor(g):
    tail = _rot_layers(g, _hellfire(g, 25, 41, 26, 42, lean=0), 45, 25, 41)
    rock = g.poly((15, 37), (20, 30), (29, 29), (35, 35), (35, 44), (28, 51), (18, 49), (14, 43))
    cracks = g.path(g.glyph.crack([(20, 34), (25, 40), (22, 46)], 1.6, 0.5), g.glyph.crack([(25, 40), (32, 41)], 1.4, 0.5))
    return tail + [
        g.L(rock, g.lin([(0, "#7a6460"), (0.5, "#3a2a2a"), (1, "#140a0a")], 15, 30, 34, 50)),
        g.L(cracks, g.solid("#ffb040"), outline=False, bevel=False, blend="add"),
        g.L(g.poly((20, 30), (29, 29), (26, 34), (18, 35)), g.solid("#ffb080", 0.35), outline=False, bevel=False),
        g.L(g.path(g.circle(8, 56, 2.0, 12), g.circle(40, 56, 1.6, 12), g.circle(12, 30, 1.4, 10)), g.solid("#ff8a40"),
            outline=False, bevel=False, blend="add"),
    ]


def demonic_pact(g):
    parch = [(0, "#f6e6c6"), (0.6, "#d2b488"), (1, "#8a6a42")]
    sheet = g.rect(15, 11, 49, 52)
    rolls = g.path(g.rrect(11, 7, 53, 15, 4), g.rrect(11, 48, 53, 56, 4))
    lines = g.path(*[g.stroke([(19, y), (x1, y)], 1.3, caps=False) for y, x1 in ((20, 45), (25, 43), (30, 45), (35, 36), (40, 30))])
    seal = g.star(41, 42, 9, 7.2, 12, -90)
    return [
        g.L(sheet, g.vgrad(parch, 10, 52)),
        g.L(lines, g.solid("#4a2a1a", 0.75), outline=False, bevel=False),
        g.L(rolls, g.vgrad([(0, "#fff4dc"), (0.5, "#c8a070"), (1, "#6a4a28")], 7, 56)),
        g.L(g.path(g.stroke([(41, 50), (40, 58)], 2.4), g.glyph.drop(40, 58.5, 1.8, 4)), g.mat("blood", 48, 60)),
        g.L(seal, g.radial([(0, "#ff5a5a"), (0.6, "#b0101e"), (1, "#4a0008")], 39, 39, 11)),
        g.L(g.path(g.glyph.horn([(37.5, 43), (35.5, 39), (35.5, 35.5)], 2.0, 0.7), g.glyph.horn([(44.5, 43), (46.5, 39), (46.5, 35.5)], 2.0, 0.7),
                   g.circle(41, 44.5, 2.2, 14)), g.solid("#ff9a8a", 0.8), outline=False, bevel=False),
    ]


def pact_of_embers(g):
    band = g.ellipse(32, 44, 20, 10, 0, 40) + g.hole(g.ellipse(32, 45.5, 15.5, 6.2, 0, 40))
    gem = g.poly((32, 20), (41, 26), (41, 35), (32, 41), (23, 35), (23, 26))
    return _hellfire(g, 32, 28, 20, 26, lean=1) + [
        g.L(band, g.lin([(0, "#fff3b8"), (0.42, "#f2c452"), (0.6, "#c98a22"), (1, "#5a3008")], 12, 34, 52, 54)),
        g.L(g.poly((24, 34), (40, 34), (37, 42), (27, 42)), g.mat("gold", 34, 44)),
        g.L(gem, g.radial([(0, "#fffbe0"), (0.35, "#ffb030"), (0.75, "#e0300c"), (1, "#6a0610")], 30, 27, 13)),
        g.L(g.poly((32, 20), (41, 26), (32, 30), (23, 26)), g.solid("#ffffff", 0.4), outline=False, bevel=False),
        g.L(g.path(g.stroke([(32, 30), (32, 41)], 0.9, caps=False), g.stroke([(23, 26), (32, 30), (41, 26)], 0.9, caps=False)),
            g.solid("#7a1408", 0.6), outline=False, bevel=False),
    ]


def firestorm(g):
    layers = [g.L(g.ellipse(32, 58, 30, 5, 0, 40), g.solid("#ff4a28", 0.5), outline=False, bevel=False, blend="add")]
    for x, y, s in ((48, 15, 0.8), (26, 13, 0.7), (37, 32, 1.0), (15, 33, 0.75), (55, 40, 0.65)):
        fl = _hellfire(g, x, y, 10 * s, 26 * s, lean=0)
        layers += _rot_layers(g, fl, 28, x, y)
        layers.append(g.L(g.circle(x, y, 3.6 * s + 0.6, 18), g.radial([(0, "#fffbe0"), (0.5, "#ffb040"), (1, "#e0300c")], x - 1, y - 1, 5 * s)))
    layers.append(g.L(g.ellipse(32, 58, 22, 2.2, 0, 32), g.solid("#ffc060"), outline=False, bevel=False, blend="add", alpha=0.8))
    return layers


def summon_demon(g):
    ring_o = g.ellipse(32, 35, 25, 24, 0, 48)
    ring_i = g.ellipse(32, 35, 19.5, 18.5, 0, 48)
    horns = g.path(g.glyph.horn(g.bez((25, 30), (18, 26), (14, 16), (19, 6), n=14), 5.5, 1.0),
                   g.glyph.horn(g.bez((39, 30), (46, 26), (50, 16), (45, 6), n=14), 5.5, 1.0))
    eyes = g.path(g.poly((22, 36), (30.5, 38.5), (24, 41)), g.poly((42, 36), (33.5, 38.5), (40, 41)))
    return {"layers": [
        g.L(ring_i, g.radial([(0, "#000000"), (0.7, "#2a0420"), (1, "#7a0a3a")], 32, 37, 18)),
        g.L(ring_o + g.hole(ring_i), g.lin([(0, "#ffe080"), (0.35, "#ff6a28"), (0.7, "#c8142e"), (1, "#5a0418")], 32, 58, 32, 12)),
        g.L(g.path(g.arc(32, 35, 21, 200, 330, 1.6)), g.solid("#fff0c0", 0.7), outline=False, bevel=False, blend="add"),
        g.L(horns, g.vgrad(HORN, 4, 32)),
        g.L(eyes, g.solid("#ffd040"), outline=False, bevel=False),
        g.L(eyes, g.solid("#ff7a20"), outline=False, bevel=False, blend="add", alpha=0.7),
    ], "glow": "#ff5a30", "glow_strength": 0.7}


def hellblood(g):
    return _hellfire(g, 32, 40, 34, 38, lean=2) + [
        g.L(g.glyph.drop(32, 43, 13.5, 30), g.mat("blood", 14, 58)),
        g.L(g.ellipse(27, 40, 3.2, 5.6, 20, 20), g.solid("#ffffff", 0.7), outline=False, bevel=False),
        g.L(g.glyph.ember(46, 12, 3.4), g.solid("#ffc060"), outline=False, bevel=False, blend="add"),
        g.L(g.glyph.ember(15, 16, 2.8), g.solid("#ffc060"), outline=False, bevel=False, blend="add"),
    ]


def archfiend(g):
    face = g.bez((20, 26), (20, 42), (26, 52), (32, 58), n=14)
    face += g.bez((32, 58), (38, 52), (44, 42), (44, 26), n=14)[1:]
    face += g.bez((44, 26), (42, 18), (22, 18), (20, 26), n=12)[1:-1]
    horns = g.path(g.glyph.horn(g.bez((23, 25), (10, 26), (3, 16), (10, 4), n=16), 7.0, 1.2),
                   g.glyph.horn(g.bez((41, 25), (54, 26), (61, 16), (54, 4), n=16), 7.0, 1.2))
    brow = g.path(g.poly((21, 31), (31, 34), (31, 36.5), (22, 34)), g.poly((43, 31), (33, 34), (33, 36.5), (42, 34)))
    eyes = g.path(g.poly((23.5, 35.5), (30, 37), (25, 39)), g.poly((40.5, 35.5), (34, 37), (39, 39)))
    return _hellfire(g, 32, 24, 22, 23, lean=0) + [
        g.L(horns, g.vgrad(HORN, 4, 30)),
        g.L(g.poly(*face), g.lin(DEMON_SKIN, 24, 20, 40, 58)),
        g.L(brow, g.solid("#2a0410"), outline=False, bevel=False),
        g.L(eyes, g.solid("#ffe060"), outline=False, bevel=False),
        g.L(eyes, g.solid("#ff8a20"), outline=False, bevel=False, blend="add", alpha=0.7),
        g.L(g.path(g.stroke([(27, 48), (32, 50), (37, 48)], 1.6)), g.solid("#2a0410"), outline=False, bevel=False),
    ]


ICONS = {
    1901: ("elementalist", prismatic_bolt), 1902: ("elementalist", elemental_ward), 1903: ("elementalist", flame_golem),
    1904: ("elementalist", earthen_wave), 1905: ("elementalist", stone_golem), 1906: ("elementalist", cascade),
    1907: ("elementalist", lightning_golem), 1908: ("elementalist", prismatic_shield), 1909: ("elementalist", confluence),
    1910: ("elementalist", golem_onslaught), 1911: ("elementalist", golemsmith), 1912: ("elementalist", elemental_avatar),
    2001: ("stormweaver", spark), 2002: ("stormweaver", static_field), 2003: ("stormweaver", chain_lightning),
    2004: ("stormweaver", thunderhead), 2005: ("stormweaver", storm_shield), 2006: ("stormweaver", ball_lightning),
    2007: ("stormweaver", lightning_nova), 2008: ("stormweaver", eye_of_the_storm), 2009: ("stormweaver", thunderstorm),
    2010: ("stormweaver", tempest), 2011: ("stormweaver", lightning_golem), 2012: ("stormweaver", storm_incarnate),
    2101: ("infernalist", fireball), 2102: ("infernalist", ember_skin), 2103: ("infernalist", flame_wall),
    2104: ("infernalist", summon_imp), 2105: ("infernalist", infernal_shield), 2106: ("infernalist", meteor),
    2107: ("infernalist", demonic_pact), 2108: ("infernalist", pact_of_embers), 2109: ("infernalist", firestorm),
    2110: ("infernalist", summon_demon), 2111: ("infernalist", hellblood), 2112: ("infernalist", archfiend),
}
