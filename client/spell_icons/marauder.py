# -*- coding: utf-8 -*-
"""
Ikony czarow Maraudera (id 101-312) - motywy z notes/28-czary-marauder.md, kolumna "Ikona".

    python3 client/make-spell-icons.py --only marauder [--preview plik.png]

Juggernaut: stal i chlodny blekit; Chieftain: drewno, kosc i ogien; Berserker: krew i czerwien.
"""

import math

PALETTES = {
    "juggernaut": {"dark": "#0d1218", "mid": "#34485e", "glow": "#80b4ff", "rim": "#a9c3e0"},
    "chieftain": {"dark": "#160704", "mid": "#5c2410", "glow": "#ff8a2a", "rim": "#e2a070"},
    "berserker": {"dark": "#150305", "mid": "#581018", "glow": "#ff2a2a", "rim": "#d88080"},
}


def _slash(g, x0, y0, x1, y1, width, bend):
    """Slad ciecia: sierp od (x0, y0) do (x1, y1), najszerszy w srodku."""
    dx, dy = x1 - x0, y1 - y0
    length = math.hypot(dx, dy)
    nx, ny = -dy / length, dx / length
    mx, my = (x0 + x1) / 2 + nx * bend, (y0 + y1) / 2 + ny * bend
    outer = g.bez((x0, y0), (mx + nx * width, my + ny * width), (x1, y1), n=18)
    inner = g.bez((x1, y1), (mx - nx * width * 0.2, my - ny * width * 0.2), (x0, y0), n=18)
    return g.poly(*(outer + inner[1:-1]))


def _spark(g, cx, cy, r, color="#fff0c0", alpha=0.95):
    return g.L(g.glyph.burst(cx, cy, r, r * 0.3, 4, -90), g.solid(color), outline=False, bevel=False,
               blend="add", alpha=alpha)


# ---------------------------------------------------------------- Juggernaut

def crushing_blow(g):
    h = g.glyph.hammer(60, 14, 25, 30, head_w=31, head_h=18)
    return [
        g.L(g.glyph.burst(31, 51, 15, 5, 9, -80), g.solid("#ffe2a8"), outline=False, bevel=False, blend="add", alpha=0.85),
        g.L(g.path(g.glyph.crack([(31, 52), (20, 55), (10, 60)], 2.6, 0.6), g.glyph.crack([(31, 52), (44, 56), (55, 60)], 2.6, 0.6)),
            g.solid("#0a0d12"), outline=False, bevel=False),
        g.L(h["haft"], g.mat("wood", 14, 36)),
        g.L(h["head"], g.mat("steel", 16, 46)),
        g.L(h["bands"], g.mat("iron", 16, 46), outline=False),
    ]


def iron_skin(g):
    body = g.bez((24, 12), (28, 18), (36, 18), (40, 12), n=10)
    body += g.bez((40, 12), (47, 13), (53, 15), (53, 19), n=8)[1:]
    body += g.bez((53, 19), (46, 22), (45, 29), (47, 34), n=8)[1:]
    body += g.bez((47, 34), (47, 44), (45, 50), (32, 54), n=10)[1:]
    body += g.bez((32, 54), (19, 50), (17, 44), (17, 34), n=10)[1:]
    body += g.bez((17, 34), (19, 29), (18, 22), (11, 19), n=8)[1:]
    body += g.bez((11, 19), (11, 15), (17, 13), (24, 12), n=8)[1:-1]
    rivets = []
    for x, y in ((15, 17), (49, 17), (21, 22), (43, 22)):
        rivets += g.circle(x, y, 1.4, 12)
    lames = g.path(g.stroke(g.bez((19, 41), (32, 45), (45, 41), n=10), 1.4), g.stroke(g.bez((21, 47), (32, 51), (43, 47), n=10), 1.4))
    return [
        g.L(g.poly(*body), g.mat("steel", 12, 54)),
        g.L(g.stroke([(32, 20), (32, 52)], 1.8), g.lin([(0, "#ffffff"), (1, "#5a6878")], 0, 20, 0, 52), outline=False),
        g.L(lames, g.solid("#3a4656"), outline=False, bevel=False),
        g.L(rivets, g.mat("gold", 14, 24), outline=False),
    ]


def shield_bash(g):
    outer = g.rotate(g.glyph.heater_shield(26, 34, 32, 38), -14, 26, 34)
    inner = g.rotate(g.glyph.heater_shield(26, 33.5, 25, 30), -14, 26, 34)
    boss = g.circle(26.5, 31, 4.2, 24)
    return [
        g.L(g.glyph.burst(52, 22, 14, 4.5, 8, -70), g.solid("#ffe8b8"), outline=False, bevel=False, blend="add", alpha=0.9),
        g.L(g.glyph.speed_lines(2, 11, (22, 30, 38, 46)), g.solid("#a8c4e8"), outline=False, bevel=False, blend="add", alpha=0.8),
        g.L(outer, g.mat("iron", 15, 53)),
        g.L(inner, g.mat("steel", 18, 50), outline=False),
        g.L(boss, g.mat("gold", 27, 35), outline=False),
    ]


def ground_slam(g):
    arm = g.rrect(25, 2, 39, 22, 3)
    fist = g.path(g.rrect(18, 17, 46, 37, 6), *[g.circle(x, 37, 4.3, 20) for x in (22.4, 28.8, 35.2, 41.6)])
    thumb = g.rrect(13, 20, 23, 33, 4)
    knuckles = g.path(*[g.stroke([(x, 31), (x, 40)], 1.3, caps=False) for x in (25.6, 32, 38.4)])
    debris = []
    for x, y, r, a in ((10, 44, 3.0, 10), (54, 42, 2.6, 40), (6, 52, 2.0, 70), (58, 50, 2.2, 20)):
        debris += g.rotate(g.rect(x - r, y - r, x + r, y + r), a, x, y)
    return [
        g.L(g.path(g.crescent(32, 70, 30, 205, 250, 5), g.crescent(32, 70, 30, 290, 335, 5)), g.solid("#bcd8ff"),
            outline=False, bevel=False, blend="add", alpha=0.85),
        g.L(g.path(g.glyph.crack([(32, 44), (22, 52), (12, 62)], 3, 0.6), g.glyph.crack([(32, 44), (36, 54), (33, 63)], 3, 0.6),
                   g.glyph.crack([(32, 44), (44, 51), (56, 60)], 3, 0.6)), g.solid("#06080b"), outline=False, bevel=False),
        g.L(arm, g.mat("iron", 2, 24)),
        g.L(g.path(fist, thumb), g.mat("steel", 17, 42)),
        g.L(knuckles, g.solid("#46505e"), outline=False, bevel=False),
        g.L(debris, g.mat("stone", 38, 56)),
    ]


def stone_hide(g):
    rock = g.poly((14, 26), (22, 14), (36, 10), (49, 16), (55, 30), (51, 46), (38, 55), (21, 53), (11, 41))
    facet = g.poly((22, 16), (36, 12), (40, 26), (26, 30))
    cracks = g.path(g.glyph.crack([(36, 12), (40, 26), (48, 34)], 1.8, 0.5), g.glyph.crack([(40, 26), (30, 38), (33, 52)], 1.8, 0.5),
                    g.glyph.crack([(30, 38), (16, 40)], 1.5, 0.5))
    return [
        g.L(rock, g.lin([(0, "#c4bcae"), (0.55, "#7c766c"), (1, "#3c3833")], 14, 12, 50, 54)),
        g.L(facet, g.solid("#e8e2d6", 0.35), outline=False, bevel=False),
        g.L(cracks, g.solid("#1d1b18"), outline=False, bevel=False),
        g.L(g.path(g.stroke([(17, 30), (24, 22)], 1.2), g.stroke([(44, 46), (50, 38)], 1.2)), g.solid("#a8c8ff"),
            outline=False, bevel=False, blend="add", alpha=0.5),
    ]


def immovable(g):
    wall = g.rect(14, 22, 50, 56)
    merlons = g.path(g.rect(12, 12, 21, 24), g.rect(27.5, 12, 36.5, 24), g.rect(43, 12, 52, 24))
    gate = g.path(g.rect(26, 44, 38, 57), g.circle(32, 44, 6, 24))
    bricks = []
    for y in (30, 38, 46):
        bricks += g.stroke([(15, y), (49, y)], 0.9, caps=False)
    for x, y0, y1 in ((22, 22, 30), (40, 22, 30), (30, 30, 38), (18, 38, 46), (46, 38, 46)):
        bricks += g.stroke([(x, y0), (x, y1)], 0.9, caps=False)
    return [
        g.L(g.path(wall, merlons, g.hole(gate)), g.mat("stone", 12, 56)),
        g.L(bricks, g.solid("#2a2824", 0.8), outline=False, bevel=False),
        g.L(gate, g.solid("#0a0c10"), outline=False, bevel=False),
    ]


def earthquake(g):
    left = g.poly((2, 40), (18, 36), (24, 40), (28, 46), (25, 52), (30, 62), (2, 62))
    right = g.poly((33, 44), (36, 38), (32, 32), (46, 28), (62, 30), (62, 62), (36, 62), (38, 54))
    rocks = []
    for x, y, r, a in ((30, 22, 4.2, 15), (40, 13, 3.0, 50), (22, 14, 2.4, 30), (47, 20, 2.0, 0), (33, 8, 1.8, 20)):
        rocks += g.rotate(g.poly((x - r, y - r * 0.6), (x + r * 0.4, y - r), (x + r, y + r * 0.3), (x - r * 0.2, y + r)), a, x, y)
    strata = g.path(g.stroke([(4, 49), (22, 46)], 1.0, caps=False), g.stroke([(4, 56), (26, 55)], 1.0, caps=False),
                    g.stroke([(40, 40), (60, 38)], 1.0, caps=False), g.stroke([(40, 50), (60, 47)], 1.0, caps=False))
    return [
        g.L(g.stroke([(30, 62), (26, 52), (30, 45), (31, 38)], 6), g.solid("#a6c8ff"), outline=False, bevel=False, blend="add", alpha=0.7),
        g.L(left, g.mat("stone", 36, 62)),
        g.L(right, g.mat("stone", 28, 62)),
        g.L(strata, g.solid("#2c2924", 0.8), outline=False, bevel=False),
        g.L(rocks, g.mat("stone", 6, 26)),
    ]


def unbreakable(g):
    return [
        _spark(g, 20, 14, 6), _spark(g, 34, 9, 4.5), _spark(g, 46, 15, 5.5),
        g.L(g.glyph.anvil(33, 36, 1.15), g.mat("iron", 24, 52)),
        g.L(g.rect(12, 26.8, 51.5, 28.4), g.solid("#ffffff", 0.55), outline=False, bevel=False),
    ]


def iron_will(g):
    h = g.glyph.helm(32, 33, 1.12)
    return [
        g.L(h["helm"], g.mat("steel", 12, 54)),
        g.L(h["ridge"], g.mat("gold", 12, 32), outline=False),
        g.L(h["slit"], g.solid("#9cc8ff"), outline=False, bevel=False, blend="add", alpha=0.9),
        g.L(h["nose"], g.mat("steel", 28, 36), outline=False),
    ]


def unstoppable_charge(g):
    puffs = g.path(g.circle(9, 47, 4.5), g.circle(15, 51, 3.5), g.circle(6, 41, 3.2), g.circle(12, 17, 3.0), g.circle(7, 22, 2.4))
    return [
        g.L(g.glyph.speed_lines(2, 26, (16, 24, 32, 40, 48), 2.0), g.solid("#9cc4ff"), outline=False, bevel=False, blend="add", alpha=0.85),
        g.L(puffs, g.solid("#c8c0b0", 0.45), outline=False, bevel=False),
        g.L(g.glyph.chevron(33, 32, 20, 38, 8), g.mat("iron", 13, 51)),
        g.L(g.glyph.chevron(47, 32, 20, 38, 8), g.mat("steel", 13, 51)),
    ]


def indomitable(g):
    layers = [g.L(g.ring(32, 33, 18, 16), g.solid("#9cc4ff"), outline=False, bevel=False, blend="add", alpha=0.7)]
    for x, y in ((32, 15), (16.5, 42), (47.5, 42)):
        layers.append(g.L(g.circle(x, y, 9.5, 36), g.radial([(0, "#fff4d0"), (0.35, "#ffb040"), (0.75, "#d04010"), (1, "#6a1408")],
                                                        x - 3, y - 3, 13)))
        layers.append(g.L(g.ellipse(x - 2.8, y - 3.2, 3.2, 2.2, -30, 16), g.solid("#ffffff", 0.75), outline=False, bevel=False))
    return {"layers": layers, "glow": "#ffb060", "glow_strength": 0.6}


def colossus(g):
    h = g.glyph.helm(32, 36, 1.0)
    horns = g.path(g.glyph.horn(g.bez((19, 28), (8, 26), (6, 12), (12, 4), n=14), 6, 1.2),
                   g.glyph.horn(g.bez((45, 28), (56, 26), (58, 12), (52, 4), n=14), 6, 1.2))
    return [
        g.L(g.glyph.burst(32, 34, 30, 12, 12, -90), g.solid("#7fb2ff"), outline=False, bevel=False, blend="add", alpha=0.45),
        g.L(horns, g.mat("bone", 4, 30)),
        g.L(h["helm"], g.mat("iron", 16, 56)),
        g.L(h["ridge"], g.mat("gold", 16, 34), outline=False),
        g.L(h["slit"], g.solid("#fff6d8"), outline=False, bevel=False, blend="add", alpha=1.0),
        g.L(g.path(g.ellipse(32, 35.6, 14, 4, 0, 24)), g.solid("#ffd080"), outline=False, bevel=False, blend="add", alpha=0.45),
        g.L(h["nose"], g.mat("iron", 30, 40), outline=False),
    ]


# ---------------------------------------------------------------- Chieftain

def flame_strike(g):
    s = g.glyph.sword(13, 53, 51, 13, blade=7.5, grip=11, guard=18)
    return g.glyph.fire_layers(38, 48, 26, 42, lean=8) + [
        g.L(s["blade"], g.lin([(0, "#fff8e8"), (0.5, "#d0c8c0"), (1, "#6a5a50")], 26, 36, 36, 46)),
        g.L(s["fuller"], g.solid("#ff9a3a", 0.8), outline=False, bevel=False),
        g.L(s["grip"], g.mat("leather", 40, 56)),
        g.L(s["guard"], g.mat("bronze", 34, 46)),
        g.L(s["pommel"], g.mat("bronze", 50, 56)),
    ]


def ancestral_ward(g):
    face = g.ellipse(32, 33, 17, 23, 0, 48)
    eyes = g.path(g.poly((19, 27), (29, 25), (28, 31), (21, 32)), g.poly((45, 27), (35, 25), (36, 31), (43, 32)))
    mouth = g.rrect(22, 42, 42, 49, 3)
    teeth = g.path(*[g.poly((x, 42), (x + 2.6, 42), (x + 1.3, 46)) for x in (23, 27, 31, 35, 39)])
    spikes = g.path(g.poly((20, 16), (17, 3), (25, 12)), g.poly((28, 11), (32, 0), (36, 11)), g.poly((44, 16), (47, 3), (39, 12)))
    stripes = g.path(g.stroke([(18, 37), (25, 38)], 2.2), g.stroke([(46, 37), (39, 38)], 2.2), g.stroke([(32, 14), (32, 22)], 2.4))
    return [
        g.L(spikes, g.mat("bone", 0, 16)),
        g.L(g.path(face, g.hole(eyes), g.hole(mouth)), g.mat("wood", 10, 56)),
        g.L(eyes, g.solid("#ffb040"), outline=False, bevel=False, blend="add", alpha=0.9),
        g.L(mouth, g.solid("#1a0804"), outline=False, bevel=False),
        g.L(teeth, g.mat("bone", 42, 46), outline=False),
        g.L(stripes, g.solid("#e8e0c8"), outline=False),
    ]


def molten_strike(g):
    h = g.glyph.hammer(10, 58, 26, 33, head_w=22, head_h=13)
    balls, trails = [], []
    for (x, y, r) in ((40, 14, 5.2), (53, 25, 4.6), (52, 42, 4.2)):
        balls.append((x, y, r))
        trails += g.stroke(g.bez((30, 30), ((30 + x) / 2 - 2, min(30, y) - 8), (x, y), n=12), 3.2, taper=(0.6, 3.6))
    layers = [
        g.L(trails, g.solid("#ff8a2a"), outline=False, bevel=False, blend="add", alpha=0.75),
        g.L(h["haft"], g.mat("wood", 34, 58)),
        g.L(h["head"], g.lin([(0, "#3a2a24"), (0.6, "#7a3a1c"), (1, "#ff8a2a")], 18, 22, 32, 44)),
        g.L(h["bands"], g.solid("#ffb040", 0.9), outline=False),
    ]
    for x, y, r in balls:
        layers.append(g.L(g.circle(x, y, r, 28), g.radial([(0, "#fff4b0"), (0.4, "#ffa020"), (1, "#a01c04")], x - 1.5, y - 1.5, r * 1.4)))
    return layers


def searing_totem(g):
    t = g.glyph.totem(32, 26, 17, 34, faces=2)
    return g.glyph.fire_layers(32, 26, 18, 24, lean=2) + [
        g.L(t["pole"], g.mat("wood", 26, 60)),
        g.L(t["eyes"], g.solid("#ffb03a"), outline=False, bevel=False, blend="add", alpha=0.95),
        g.L(t["mouths"], g.solid("#1c0904"), outline=False, bevel=False),
    ]


def ancestral_guard(g):
    sh = g.glyph.round_shield(32, 33, 25)
    spiral = []
    for i in range(60):
        t = i / 59.0 * 3.2 * math.pi
        r = 2.0 + t * 1.6
        spiral.append((32 + r * math.cos(t), 33 + r * math.sin(t)))
    return [
        g.L(sh["face"], g.mat("wood", 10, 56)),
        g.L(sh["rim"], g.mat("bronze", 8, 58)),
        g.L(g.stroke(spiral, 2.6), g.solid("#f0e6cc"), outline=False),
        g.L(g.path(*[g.circle(32 + 22.3 * math.cos(a), 33 + 22.3 * math.sin(a), 1.1, 10) for a in
                     [k * math.pi / 4 for k in range(8)]]), g.solid("#3a2008"), outline=False, bevel=False),
    ]


def infernal_cry(g):
    pts = g.bez((10, 52), (22, 56), (36, 48), (44, 24), n=20)
    horn = g.glyph.horn(pts, 3.5, 15)
    bands = g.path(g.stroke([(19.5, 50.5), (21, 56.5)], 2.0), g.stroke([(35, 41.5), (40.5, 45.5)], 2.6))
    return g.glyph.fire_layers(48, 24, 16, 22, lean=7) + [
        g.L(horn, g.mat("bone", 18, 58)),
        g.L(bands, g.mat("bronze", 38, 58), outline=False),
        g.L(g.ellipse(44.5, 24, 7, 3, -25, 20), g.solid("#2a0c04"), outline=False, bevel=False),
        g.L(g.glyph.sound_waves(44, 20, (16, 21), -80, -10, 1.8), g.solid("#ffb060"), outline=False, bevel=False, blend="add", alpha=0.7),
    ]


def warchief_totem(g):
    head = g.rrect(17, 18, 47, 58, 5)
    horns = g.path(g.glyph.horn(g.bez((20, 24), (8, 22), (5, 10), (10, 2), n=14), 6.5, 1.2),
                   g.glyph.horn(g.bez((44, 24), (56, 22), (59, 10), (54, 2), n=14), 6.5, 1.2))
    brow = g.rect(17, 28, 47, 31.5)
    eyes = g.path(g.poly((21, 33), (30, 35), (21, 38)), g.poly((43, 33), (34, 35), (43, 38)))
    mouth = g.rrect(22, 45, 42, 53, 2.5)
    teeth = g.path(*[g.poly((x, 45), (x + 3.2, 45), (x + 1.6, 49.5)) for x in (23, 27.4, 31.8, 36.2)])
    return [
        g.L(horns, g.mat("bone", 2, 26)),
        g.L(g.path(head, g.hole(mouth)), g.mat("wood", 18, 58)),
        g.L(brow, g.mat("bronze", 28, 32), outline=False),
        g.L(eyes, g.solid("#ffc050"), outline=False, bevel=False, blend="add", alpha=1.0),
        g.L(mouth, g.solid("#200a04"), outline=False, bevel=False),
        g.L(teeth, g.mat("bone", 45, 50), outline=False),
    ]


def ancestral_bond(g):
    left = g.glyph.totem(17, 28, 12, 30, faces=2)
    right = g.glyph.totem(47, 28, 12, 30, faces=2)
    return [
        g.L(g.arc(32, 36, 17, 200, 340, 3.2), g.solid("#ffc060"), outline=False, bevel=False, blend="add", alpha=0.95),
        g.L(g.arc(32, 36, 17, 200, 340, 7.5), g.solid("#ff7a20"), outline=False, bevel=False, blend="add", alpha=0.35),
        g.L(g.path(left["pole"], right["pole"]), g.mat("wood", 26, 60)),
        g.L(g.path(left["eyes"], right["eyes"]), g.solid("#ffb03a"), outline=False, bevel=False, blend="add", alpha=0.95),
        g.L(g.path(left["mouths"], right["mouths"]), g.solid("#1c0904"), outline=False, bevel=False),
        _spark(g, 32, 19, 5.5, "#fff0b0"),
    ]


def blazing_fury(g):
    layers = [g.L(g.ring(32, 33, 21, 20), g.solid("#ff9a40"), outline=False, bevel=False, blend="add", alpha=0.5)]
    layers += g.glyph.fire_layers(32, 47, 20, 30, lean=0)
    for k in range(5):
        a = math.radians(-90 + k * 72)
        x, y = 32 + 20.5 * math.cos(a), 33 + 20.5 * math.sin(a)
        layers.append(g.L(g.circle(x, y, 4.6, 24), g.radial([(0, "#fffbe0"), (0.45, "#ffc040"), (1, "#d04008")], x - 1, y - 1, 6)))
    return layers


def volcanic_fissure(g):
    slab = g.poly((3, 30), (58, 20), (62, 58), (2, 61))
    crack = [(6, 58), (18, 48), (24, 50), (34, 38), (42, 40), (56, 24)]
    return [
        g.L(slab, g.lin([(0, "#6a5a52"), (1, "#2a201c")], 0, 20, 0, 62)),
        g.L(g.stroke(crack, 11), g.solid("#ff6a10"), outline=False, bevel=False, blend="add", alpha=0.55),
        g.L(g.stroke(crack, 5.5, taper=(6.5, 2.5)), g.lin([(0, "#ffe080"), (1, "#ff5a08")], 6, 58, 56, 24), outline=False),
        g.L(g.stroke(crack, 2.0, taper=(2.6, 0.8)), g.solid("#fffbe0"), outline=False, bevel=False),
    ] + g.glyph.fire_layers(34, 38, 9, 16, lean=1, outline=False) + g.glyph.fire_layers(18, 48, 7, 12, lean=-1, outline=False)


def pyre_keeper(g):
    logs = g.path(g.rotate(g.rrect(8, 50, 56, 56, 3), -14, 32, 53), g.rotate(g.rrect(8, 50, 56, 56, 3), 14, 32, 53),
                  g.rrect(12, 54, 52, 60, 3))
    rings = g.path(g.circle(10.2, 46.5, 2.2, 14), g.circle(53.8, 46.5, 2.2, 14), g.circle(12.5, 57, 2.2, 14), g.circle(51.5, 57, 2.2, 14))
    return g.glyph.fire_layers(32, 50, 28, 44, lean=3) + [
        g.L(logs, g.mat("wood", 44, 60)),
        g.L(rings, g.solid("#e8c08a"), outline=False),
    ]


def living_volcano(g):
    mountain = g.glyph.mountain(32, 60, 60, 26, crater=12)
    streams = g.path(g.stroke([(28, 35), (25, 44), (21, 52)], 2.6, taper=(3.0, 1.2)),
                     g.stroke([(36, 35), (40, 46), (38, 55)], 2.6, taper=(3.0, 1.2)))
    blobs = g.path(g.circle(16, 14, 3.0, 20), g.circle(50, 12, 2.6, 20), g.circle(44, 5, 2.0, 16), g.circle(22, 6, 1.8, 16))
    return g.glyph.fire_layers(32, 36, 22, 34, lean=0) + [
        g.L(mountain, g.lin([(0, "#5a4038"), (1, "#1e1410")], 0, 34, 0, 60)),
        g.L(streams, g.lin([(0, "#fff0a0"), (1, "#ff4a08")], 0, 34, 0, 56), outline=False),
        g.L(blobs, g.radial([(0, "#fff0a0"), (1, "#ff5a10")], 32, 10, 24)),
    ]


# ---------------------------------------------------------------- Berserker

def rage_strike(g):
    a = g.glyph.axe(20, 58, 40, 9, size=1.05, side=1)
    return {"layers": [
        g.L(g.crescent(30, 34, 26, 150, 260, 6), g.solid("#ff4040"), outline=False, bevel=False, blend="add", alpha=0.7),
        g.L(a["haft"], g.mat("wood", 10, 58)),
        g.L(a["head"], g.mat("steel", 8, 32)),
        g.L(a["edge"], g.solid("#fff4f0"), outline=False, bevel=False),
    ], "glow_strength": 0.8}


def blood_rage(g):
    return [
        g.L(g.glyph.burst(32, 36, 29, 11, 9, -90), g.lin([(0, "#8a1010"), (1, "#3a0406")], 0, 6, 0, 64)),
        g.L(g.glyph.drop(32, 41, 13, 30), g.mat("blood", 11, 54)),
        g.L(g.ellipse(27, 38, 3.2, 5.5, 20, 20), g.solid("#ffffff", 0.7), outline=False, bevel=False),
    ]


def frenzy(g):
    slashes = g.path(*[_slash(g, 18 + k * 11, 8 + k * 2, 8 + k * 11, 54 - k * 2, 5.5, -6) for k in range(3)])
    cores = g.path(*[_slash(g, 18 + k * 11, 10 + k * 2, 9 + k * 11, 52 - k * 2, 2.0, -5) for k in range(3)])
    return {"layers": [
        g.L(slashes, g.lin([(0, "#ff6060"), (1, "#a00a10")], 10, 8, 40, 56)),
        g.L(cores, g.solid("#fff0f0"), outline=False, bevel=False),
    ], "glow_strength": 0.75}


def cleave(g):
    a = g.glyph.axe(30, 58, 50, 24, size=0.95, side=1)
    return [
        g.L(g.crescent(32, 46, 28, 185, 330, 10), g.lin([(0, "#ffffff"), (0.5, "#ff9a9a"), (1, "#c01818")], 6, 30, 58, 30),
            outline=False, bevel=False, blend="add", alpha=0.85),
        g.L(a["haft"], g.mat("wood", 24, 58)),
        g.L(a["head"], g.mat("steel", 14, 44)),
        g.L(a["edge"], g.solid("#ffffff"), outline=False, bevel=False),
    ]


def battle_cry(g):
    head = g.bez((12, 40), (6, 26), (12, 10), (28, 8), n=12)
    head += g.bez((28, 8), (38, 8), (42, 16), (42, 22), n=8)[1:]
    head += [(46, 30), (42, 31), (45, 34), (37, 38), (44, 43), (41, 48)]
    head += g.bez((41, 48), (36, 51), (30, 51), (28, 52), n=6)[1:]
    head += [(28, 60), (12, 60)]
    helmet = g.bez((9, 26), (10, 10), (24, 4), (38, 10), n=14)
    helmet += [(41, 17), (24, 15), (10, 27)]
    horn = g.glyph.horn(g.bez((20, 10), (16, 2), (8, 2), (4, 6), n=12), 5, 1.2)
    return [
        g.L(g.glyph.sound_waves(44, 38, (8, 13.5, 19), -45, 45, 2.4), g.solid("#ffd0c0"), outline=False, bevel=False, blend="add", alpha=0.9),
        g.L(g.poly(*head), g.lin([(0, "#d89a80"), (1, "#5a2418")], 10, 10, 40, 58)),
        g.L(horn, g.mat("bone", 2, 12)),
        g.L(g.poly(*helmet), g.mat("iron", 4, 26)),
        g.L(g.poly((37, 38), (44, 43), (41, 40)), g.solid("#2a0406"), outline=False, bevel=False),
    ]


def bloodlust(g):
    bowl = g.bez((15, 14), (15, 30), (24, 35), (32, 35), n=12)
    bowl += g.bez((32, 35), (40, 35), (49, 30), (49, 14), n=12)[1:-1]
    return [
        g.L(g.poly(*bowl), g.mat("gold", 12, 36)),
        g.L(g.rect(30, 34, 34, 47), g.mat("gold", 34, 48)),
        g.L(g.ellipse(32, 41, 4.5, 2.4, 0, 16), g.mat("gold", 38, 44), outline=False),
        g.L(g.ellipse(32, 51, 13, 4.2, 0, 28), g.mat("gold", 46, 56)),
        g.L(g.ellipse(32, 14.5, 16.4, 3.8, 0, 32), g.lin([(0, "#ff4848"), (1, "#7a0008")], 0, 11, 0, 18)),
        g.L(g.path(g.stroke([(46, 16), (47, 24)], 3.2), g.glyph.drop(47.5, 30, 3.0, 7)), g.mat("blood", 16, 34)),
        g.L(g.glyph.drop(18, 30, 2.4, 6), g.mat("blood", 24, 33)),
    ]


def whirlwind(g):
    blades = []
    for k in range(3):
        blades += g.rotate(g.crescent(32, 32, 24, -20, 70, 9, 20), k * 120, 32, 32)
    return {"layers": [
        g.L(g.path(*[g.rotate(g.arc(32, 32, 14, 0, 80, 1.6), k * 120 + 40, 32, 32) for k in range(3)]), g.solid("#ff9090"),
            outline=False, bevel=False, blend="add", alpha=0.8),
        g.L(blades, g.radial([(0, "#a04040"), (0.6, "#e8e0e0"), (1, "#ffffff")], 32, 32, 25)),
        g.L(g.circle(32, 32, 4.5, 24), g.mat("iron", 27, 37)),
    ], "glow_strength": 0.7}


def unbound_fury(g):
    links = g.path(g.glyph.chain_link(11, 50, 8.5, 5.2, 2.6, -40), g.glyph.chain_link(20, 42, 8.5, 5.2, 2.6, 50),
                   g.glyph.chain_link(44, 22, 8.5, 5.2, 2.6, 50), g.glyph.chain_link(53, 14, 8.5, 5.2, 2.6, -40))
    broken = g.path(g.rotate(g.arc(27, 36, 5.6, 90, 250, 2.6), -40, 27, 36), g.rotate(g.arc(37, 28, 5.6, -90, 70, 2.6), -40, 37, 28))
    return [
        g.L(g.glyph.burst(32, 32, 17, 5, 10, -80), g.solid("#ff7040"), outline=False, bevel=False, blend="add", alpha=0.85),
        g.L(g.glyph.burst(32, 32, 9, 3, 6, -60), g.solid("#fff0c0"), outline=False, bevel=False, blend="add", alpha=0.9),
        g.L(g.path(links, broken), g.mat("iron", 6, 58)),
    ]


def blood_frenzy(g):
    pulse = [(3, 36), (16, 36), (20, 28), (25, 45), (30, 22), (35, 41), (39, 36), (61, 36)]
    return [
        g.L(g.glyph.heart(32, 34, 1.2), g.mat("blood", 14, 54)),
        g.L(g.ellipse(23, 26, 3.5, 2.4, -35, 16), g.solid("#ffffff", 0.6), outline=False, bevel=False),
        g.L(g.stroke(pulse, 2.4), g.solid("#fff0e0"), outline=False, bevel=False, blend="add", alpha=1.0),
        g.L(g.path(g.glyph.drop(9, 52, 2.6, 6.5), g.glyph.drop(55, 54, 2.2, 5.5), g.glyph.drop(52, 14, 2.0, 5)), g.mat("blood", 8, 58)),
    ]


def rampage(g):
    s = g.glyph.skull(32, 30, 1.25)
    return {"layers": [
        g.L(g.path(s["skull"], g.hole(s["holes"])), g.mat("bone", 10, 52)),
        g.L(s["holes"], g.solid("#ff2020"), outline=False, bevel=False, blend="add", alpha=0.9),
        g.L(g.path(g.glyph.drop(22, 58, 2.0, 5), g.glyph.drop(41, 57, 1.8, 4.5)), g.mat("blood", 50, 60)),
    ], "glow_strength": 0.7}


def red_mist(g):
    e = g.glyph.eye(32, 35, 40, 16)
    brows = g.path(g.poly((10, 22), (31, 27), (31, 30.5), (12, 26)), g.poly((54, 22), (33, 27), (33, 30.5), (52, 26)))
    mist = g.path(g.ellipse(14, 48, 12, 4, -8, 24), g.ellipse(48, 50, 13, 4, 6, 24), g.ellipse(32, 14, 16, 3.6, 0, 24))
    return {"layers": [
        g.L(mist, g.solid("#ff3030"), outline=False, bevel=False, blend="add", alpha=0.35),
        g.L(e["white"], g.lin([(0, "#ffe0d0"), (1, "#c06050")], 0, 26, 0, 46)),
        g.L(e["iris"], g.radial([(0, "#ffd060"), (0.4, "#ff2010"), (1, "#5a0004")], 32, 35, 8), outline=False),
        g.L(e["pupil"], g.solid("#0c0000"), outline=False, bevel=False),
        g.L(brows, g.mat("iron", 20, 32)),
    ], "glow_strength": 0.7}


def berserk(g):
    a1 = g.glyph.axe(13, 58, 45, 12, size=0.92, side=1)
    a2 = g.glyph.axe(51, 58, 19, 12, size=0.92, side=-1)
    fire = g.glyph.fire_layers(32, 54, 34, 50, lean=0)
    fire[0]["paint"] = g.vgrad([(0, "#7a0606"), (0.5, "#d81a10"), (1, "#ff5a1c")], 4, 54)
    fire[1]["paint"] = g.vgrad([(0, "#ff3a10"), (1, "#ff9a30")], 18, 54)
    return fire + [
        g.L(g.path(a1["haft"], a2["haft"]), g.mat("wood", 10, 58)),
        g.L(g.path(a1["head"], a2["head"]), g.mat("steel", 4, 34)),
        g.L(g.path(a1["edge"], a2["edge"]), g.solid("#ffffff"), outline=False, bevel=False),
    ]


ICONS = {
    101: ("juggernaut", crushing_blow), 102: ("juggernaut", iron_skin), 103: ("juggernaut", shield_bash),
    104: ("juggernaut", ground_slam), 105: ("juggernaut", stone_hide), 106: ("juggernaut", immovable),
    107: ("juggernaut", earthquake), 108: ("juggernaut", unbreakable), 109: ("juggernaut", iron_will),
    110: ("juggernaut", unstoppable_charge), 111: ("juggernaut", indomitable), 112: ("juggernaut", colossus),
    201: ("chieftain", flame_strike), 202: ("chieftain", ancestral_ward), 203: ("chieftain", molten_strike),
    204: ("chieftain", searing_totem), 205: ("chieftain", ancestral_guard), 206: ("chieftain", infernal_cry),
    207: ("chieftain", warchief_totem), 208: ("chieftain", ancestral_bond), 209: ("chieftain", blazing_fury),
    210: ("chieftain", volcanic_fissure), 211: ("chieftain", pyre_keeper), 212: ("chieftain", living_volcano),
    301: ("berserker", rage_strike), 302: ("berserker", blood_rage), 303: ("berserker", frenzy),
    304: ("berserker", cleave), 305: ("berserker", battle_cry), 306: ("berserker", bloodlust),
    307: ("berserker", whirlwind), 308: ("berserker", unbound_fury), 309: ("berserker", blood_frenzy),
    310: ("berserker", rampage), 311: ("berserker", red_mist), 312: ("berserker", berserk),
}
