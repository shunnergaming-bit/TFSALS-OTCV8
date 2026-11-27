# -*- coding: utf-8 -*-
"""
Ikony czarow Witch (id 1601-1812) - motywy z notes/28-czary-witch.md, kolumna "Ikona".

    python3 client/make-spell-icons.py --only witch [--preview plik.png]

Necromancer: kosc i trupia zielen; Occultist: fiolet i czern otchlani; Lich: lod i blekit duszy.
Brakujace ksztalty (kosc, dlon, duch, krysztal lodu...) rysowane tu z prymitywow - glyphs.py zmienia
tylko sesja glowna.
"""

import math

PALETTES = {
    "necromancer": {"dark": "#07110a", "mid": "#22432a", "glow": "#8cff7a", "rim": "#9cc8a0"},
    "occultist": {"dark": "#0d0516", "mid": "#3a1656", "glow": "#c46aff", "rim": "#b894d8"},
    "lich": {"dark": "#04101a", "mid": "#15485e", "glow": "#7aeeff", "rim": "#a6dcf0"},
}

# Gradienty wlasne (stopnie jak w MATERIALS generatora)
ICE = [(0, "#ffffff"), (0.35, "#c8f4ff"), (0.7, "#5cc0e8"), (1, "#1a5a86")]
ROT = [(0, "#d6f0a0"), (0.5, "#7aa848"), (1, "#2c4a18")]
CLOTH = [(0, "#6e3e90"), (0.5, "#3a1856"), (1, "#12051c")]
SPECTRAL = [(0, "#ffffff"), (0.45, "#c4f6ff"), (1, "#3aa6d0")]
COLD_BONE = [(0, "#f4fbff"), (0.6, "#b8ccd8"), (1, "#5a7084")]
EARTH = [(0, "#4a3c2a"), (1, "#120c06")]
GREEN_FIRE = ([(0, "#155a10"), (0.5, "#36b820"), (1, "#8cff50")], [(0, "#66ff3c"), (1, "#c8ff80")],
              [(0, "#e4ffb8"), (1, "#ffffff")])
SOUL_FIRE = ([(0, "#0a4a8a"), (0.5, "#2aa8e8"), (1, "#7ae8ff")], [(0, "#7ae0ff"), (1, "#c8f8ff")],
             [(0, "#e8ffff"), (1, "#ffffff")])


# ---------------------------------------------------------------- pomocnicze ksztalty

def _add(g, pth, color, alpha=0.8):
    """Swiecaca warstwa bez obrysu (poswiaty, iskry, smugi)."""
    return g.L(pth, g.solid(color), outline=False, bevel=False, blend="add", alpha=alpha)


def _bone(g, x0, y0, x1, y1, w=4.0, knob=None):
    """Kosc: trzon od (x0, y0) do (x1, y1) z dwiema kulkami na kazdym koncu."""
    knob = knob or w * 0.62
    dx, dy = x1 - x0, y1 - y0
    length = math.hypot(dx, dy) or 1.0
    ux, uy = dx / length, dy / length
    nx, ny = -uy, ux
    out = g.stroke([(x0, y0), (x1, y1)], w, caps=False)
    for x, y, s in ((x0, y0, -1), (x1, y1, 1)):
        for side in (-1, 1):
            out += g.circle(x + nx * side * knob * 0.78 + ux * s * knob * 0.35,
                            y + ny * side * knob * 0.78 + uy * s * knob * 0.35, knob, 16)
    return out


def _skull(g, cx, cy, s):
    """Czaszka z glyphs.py jako (cala z dziurami, same dziury)."""
    sk = g.glyph.skull(cx, cy, s)
    return g.path(sk["skull"], g.hole(sk["holes"])), sk["holes"]


def _fire(g, cx, by, w, h, lean, colors, outline=True):
    """Plomien z glyphs.fire w innych barwach (zielony, blekit duszy)."""
    f = g.glyph.fire(cx, by, w, h, lean)
    top = by - h
    outer, middle, core = colors
    return [g.L(f["outer"], g.vgrad(outer, top, by), outline=outline),
            g.L(f["middle"], g.vgrad(middle, top + h * 0.3, by), outline=False),
            g.L(f["core"], g.vgrad(core, top + h * 0.6, by), outline=False, bevel=False)]


def _wisp(g, cx, cy, r, h, rot):
    """Ognik duszy: kropla z ogonem obrocona o rot (0 = ogon w gore)."""
    return g.rotate(g.glyph.drop(cx, cy, r, h), rot, cx, cy)


def _crystal(g, bx, by, tx, ty, hw, shoulder=0.72):
    """Krysztal lodu od podstawy (bx, by) do czubka (tx, ty): (caly, jasna polowa)."""
    dx, dy = tx - bx, ty - by
    length = math.hypot(dx, dy) or 1.0
    ux, uy = dx / length, dy / length
    nx, ny = -uy, ux
    sx, sy = bx + dx * shoulder, by + dy * shoulder
    full = g.poly((bx + nx * hw * 0.8, by + ny * hw * 0.8), (sx + nx * hw, sy + ny * hw), (tx, ty),
                  (sx - nx * hw, sy - ny * hw), (bx - nx * hw * 0.8, by - ny * hw * 0.8))
    light = g.poly((bx + nx * hw * 0.8, by + ny * hw * 0.8), (sx + nx * hw, sy + ny * hw), (tx, ty), (bx, by))
    return full, light


def _finger(g, pts, w0, w1):
    return g.stroke(pts, w0, taper=(w0, w1))


def _claw(g, x0, y0, x1, y1, length=5.0, w=2.6):
    """Szpon na koncu palca: trojkat w kierunku (x0, y0) -> (x1, y1)."""
    dx, dy = x1 - x0, y1 - y0
    d = math.hypot(dx, dy) or 1.0
    ux, uy = dx / d, dy / d
    nx, ny = -uy, ux
    return g.poly((x1 + nx * w / 2, y1 + ny * w / 2), (x1 + ux * length, y1 + uy * length), (x1 - nx * w / 2, y1 - ny * w / 2))


def _sparkle(g, cx, cy, r, color="#ffffff", alpha=0.95):
    return _add(g, g.star(cx, cy, r, r * 0.28, 4, -90), color, alpha)


# ---------------------------------------------------------------- Necromancer

def raise_skeleton(g):
    arm = g.path(g.stroke([(27.4, 63), (28.2, 38)], 3.8, caps=False), g.stroke([(35.4, 63), (35, 38)], 3.8, caps=False))
    wrist = g.path(g.circle(28.2, 37.5, 3.0, 16), g.circle(35, 37.5, 3.0, 16))
    palm = g.path(*[g.stroke([(a, 36), (b, c)], 3.2) for a, b, c in ((28.5, 24.5, 27), (30.5, 30, 25), (33.5, 35.5, 25.5), (35.5, 40, 28.5))])
    fingers, joints = [], []
    for pts in (((24.5, 27), (20.5, 17.5), (18, 9.5)), ((30, 25), (29, 14.5), (28.5, 6)),
                ((35.5, 25.5), (37.5, 15), (39, 7.5)), ((40, 28.5), (44.5, 20.5), (47.5, 14.5)),
                ((26.5, 33.5), (19, 29.5), (13.5, 23.5))):
        fingers += g.stroke(list(pts), 3.4)
        joints += g.circle(pts[0][0], pts[0][1], 2.4, 12) + g.circle(pts[1][0], pts[1][1], 2.1, 12)
    mound = g.ellipse(32, 63, 29, 12, 0, 40)
    clods = g.path(g.circle(12, 50.5, 2.2, 12), g.circle(52, 51, 2.6, 12), g.circle(46, 47, 1.5, 10), g.circle(18, 46.5, 1.4, 10))
    return {"layers": [
        _add(g, g.ellipse(31, 26, 15, 18, 0, 32), "#4aa83a", 0.2),
        g.L(g.path(arm, wrist, palm, fingers, joints), g.mat("bone", 6, 60)),
        g.L(mound, g.vgrad(EARTH, 51, 64)),
        _add(g, g.path(g.glyph.crack([(20, 55), (26, 58), (31, 56)], 2.2, 0.6), g.glyph.crack([(36, 56), (42, 58), (48, 55)], 2.2, 0.6)),
             "#9cff7a", 0.9),
        g.L(clods, g.vgrad(EARTH, 44, 54)),
    ], "glow_strength": 0.6}


def bone_armor(g):
    vertebrae = g.path(*[g.rrect(29.4, y, 34.6, y + 4.4, 1.4, 3) for y in range(11, 56, 6)])
    ribs = []
    for y, spread in ((15, 19), (23, 20), (31, 19), (39, 15.5)):
        left = g.bez((30.5, y), (30.5 - spread * 0.72, y - 5.5), (30.5 - spread * 1.08, y + 3), (30.5 - spread * 0.74, y + 11), n=14)
        ribs += g.stroke(left, 3.6, taper=(4.2, 2.2))
        ribs += g.flipx(g.stroke(left, 3.6, taper=(4.2, 2.2)))
    collar = g.stroke(g.bez((31, 11), (24, 7.5), (13, 9.5), n=10), 2.8, taper=(3.4, 2.2))
    collar += g.flipx(collar)
    return [
        _add(g, g.ellipse(32, 30, 9, 12, 0, 24), "#6aff5a", 0.55),
        g.L(g.path(ribs, collar), g.mat("bone", 6, 52)),
        g.L(vertebrae, g.mat("bone", 10, 58)),
    ]


def corpse_explosion(g):
    skull, holes = _skull(g, 32, 34, 0.92)
    crack = [(30, 15), (35, 21), (29.5, 27), (33.5, 31)]
    shards = []
    for x, y, r, a in ((9, 14, 3.4, 20), (55, 11, 3.0, 70), (7, 44, 2.8, 50), (57, 46, 3.2, 10), (47, 4, 2.0, 30)):
        shards += g.rotate(g.poly((x - r, y), (x + r * 0.3, y - r * 0.7), (x + r, y + r * 0.4), (x - r * 0.2, y + r * 0.8)), a, x, y)
    return {"layers": [
        _add(g, g.glyph.burst(32, 32, 31, 11, 12, -75), "#c8ff6a", 0.75),
        _add(g, g.glyph.burst(32, 32, 20, 7, 9, -60), "#ffffd0", 0.6),
        g.L(skull, g.mat("bone", 14, 52)),
        _add(g, holes, "#8cff50", 0.95),
        g.L(g.glyph.crack(crack, 2.8, 0.8), g.solid("#0c1408"), outline=False, bevel=False),
        _add(g, g.glyph.crack(crack, 1.2, 0.4), "#d8ff9a", 0.9),
        g.L(shards, g.mat("bone", 2, 50)),
    ], "glow_strength": 0.6}


def raise_zombie(g):
    head = g.path(g.ellipse(32, 30, 17, 19.5, 0, 44), g.rrect(21, 32, 43, 50, 7, 5))
    mouth = g.poly((22.5, 41), (27, 38.8), (31, 41.5), (35.5, 38.8), (40.5, 41), (39, 46.5), (33, 44.5), (28, 47.5), (23.5, 45))
    socket = g.ellipse(40.5, 28.5, 5, 4, 8, 20)
    stitch = g.stroke([(17.5, 21), (36, 13)], 1.6)
    for t in (0.15, 0.4, 0.65, 0.9):
        x, y = 17.5 + 18.5 * t, 21 - 8 * t
        stitch += g.stroke([(x - 1.2, y - 2.6), (x + 1.2, y + 2.6)], 1.3)
    neck = g.rect(26, 47, 38, 58)
    collar = g.poly((10, 64), (15, 55), (24, 52), (32, 57), (40, 52), (49, 55), (54, 64))
    return [
        g.L(neck, g.vgrad(ROT, 30, 70)),
        g.L(collar, g.mat("leather", 50, 64)),
        g.L(g.path(head, g.hole(mouth), g.hole(socket)), g.vgrad(ROT, 10, 56)),
        g.L(g.ellipse(43, 39, 4, 3, 20, 16), g.solid("#2c4a18", 0.55), outline=False, bevel=False),
        g.L(mouth, g.solid("#140a04"), outline=False, bevel=False),
        g.L(g.path(g.rect(26.6, 39.5, 28.8, 43), g.rect(34, 39.6, 36.2, 43.4)), g.mat("bone", 38, 44), outline=False),
        g.L(socket, g.solid("#0c0a04"), outline=False, bevel=False),
        _add(g, g.circle(41, 29, 1.6, 12), "#e8ff60", 1.0),
        g.L(g.circle(24, 27.5, 5.8, 24), g.lin([(0, "#ffffff"), (1, "#c8c8a0")], 0, 22, 0, 34)),
        g.L(g.circle(25.4, 28.6, 2.4, 16), g.solid("#1a1406"), outline=False, bevel=False),
        g.L(stitch, g.solid("#1a2a0c"), outline=False, bevel=False),
    ]


def bone_spear(g):
    shaft = g.stroke([(10, 32), (38, 32)], 7.4, caps=False)
    knobs = g.path(g.circle(7, 28, 4.8, 18), g.circle(7, 36, 4.8, 18))
    head = g.poly((36, 24.5), (44, 22.5), (43, 27.5), (51, 26.5), (50.5, 29.4), (63, 32), (50.5, 34.6), (51, 37.5),
                  (43, 36.5), (44, 41.5), (36, 39.5))
    lines = g.glyph.speed_lines(1, 13, (25, 39), 1.8)
    spear = g.rotate(g.path(shaft, knobs, head), -42, 32, 32)
    return [
        _add(g, g.rotate(g.stroke([(0, 32), (30, 32)], 9, taper=(1, 9)), -42, 32, 32), "#6aff5a", 0.45),
        _add(g, g.rotate(lines, -42, 32, 32), "#c8ffb0", 0.85),
        g.L(spear, g.lin([(0, "#fffbea"), (0.6, "#e0d4b4"), (1, "#8c7c5a")], 20, 10, 44, 54)),
        g.L(g.rotate(g.stroke([(12, 30), (37, 30)], 1.6, caps=False), -42, 32, 32), g.solid("#ffffff", 0.6), outline=False, bevel=False),
    ]


def restless_dead(g):
    outline = [(23, 5), (41, 5), (48.5, 18), (42, 60), (22, 60), (15.5, 18)]
    box = g.poly(*outline)
    inner = g.scale(box, 0.78, 0.86, 32, 33)
    lid = g.rotate(g.move(g.poly(*outline), 11, 1), 9, 32, 34)
    bands = g.rotate(g.move(g.path(g.stroke([(19, 22), (45, 22)], 2.0, caps=False), g.stroke([(21, 46), (43, 46)], 2.0, caps=False)), 11, 1), 9, 32, 34)
    rays = g.path(*[g.stroke([(27, 30), (27 - 14 * math.cos(math.radians(a)), 30 - 14 * math.sin(math.radians(a)))], 2.2, taper=(3, 0.4))
                    for a in (-20, 10, 40, 160)])
    return {"layers": [
        g.L(g.path(box, g.hole(inner)), g.mat("wood", 5, 60)),
        g.L(inner, g.radial([(0, "#e8ffc0"), (0.35, "#6aff40"), (1, "#0a2a08")], 27, 30, 26)),
        _add(g, rays, "#b8ff8a", 0.7),
        g.L(lid, g.lin([(0, "#b07a48"), (0.55, "#6e4422"), (1, "#2e1808")], 20, 6, 52, 62)),
        g.L(bands, g.mat("iron", 20, 50), outline=False),
    ], "glow_strength": 0.7}


def skeletal_mage(g):
    skull, holes = _skull(g, 32, 43, 0.82)
    brim = g.ellipse(32, 29, 23, 4.8, -4, 36)
    cone = g.bez((21, 28), (25, 17), (30, 11), (34, 7), n=10)
    cone += g.bez((34, 7), (40, 2.5), (47, 3.5), (51, 9), n=10)[1:]
    cone += g.bez((51, 9), (45, 8), (41, 10), (39, 14), n=8)[1:]
    cone += g.bez((39, 14), (40.5, 20), (42, 24), (43, 28), n=8)[1:]
    band = g.poly((22.4, 23.6), (41.6, 23.6), (42.6, 27.6), (21.4, 27.6))
    return {"layers": [
        g.L(skull, g.mat("bone", 24, 58)),
        _add(g, holes, "#8cff50", 0.95),
        g.L(g.poly(*cone), g.lin([(0, "#3a5a3a"), (0.5, "#1e3020"), (1, "#0a140a")], 20, 4, 44, 30)),
        g.L(brim, g.lin([(0, "#3a5a3a"), (1, "#0e180e")], 0, 24, 0, 34)),
        g.L(band, g.solid("#7ad84a"), outline=False),
        _add(g, g.circle(32, 25.6, 1.8, 12), "#e8ffb0", 1.0),
    ], "glow_strength": 0.6}


def bone_prison(g):
    bars = []
    for dx in (-18, -9, 0, 9, 18):
        bars += g.stroke(g.bez((32 + dx, 55), (32 + dx * 1.14, 35), (32 + dx * 0.7, 16), (32, 10), n=16), 3.8)
    band = g.stroke([(32 + 20.2 * math.cos(math.radians(a)), 34 + 4.4 * math.sin(math.radians(a))) for a in range(0, 181, 10)], 2.6)
    base = g.ellipse(32, 55, 22, 6, 0, 36) + g.hole(g.ellipse(32, 54, 16.5, 3.4, 0, 36))
    return [
        g.L(g.ellipse(32, 41, 11, 12, 0, 28), g.solid("#050a04", 0.85), outline=False, bevel=False),
        _add(g, g.path(g.ellipse(27.5, 39, 3.2, 1.8, 14, 12), g.ellipse(36.5, 39, 3.2, 1.8, -14, 12)), "#ff4a20", 1.0),
        _add(g, g.path(g.circle(27.8, 39, 0.9, 8), g.circle(36.2, 39, 0.9, 8)), "#ffffd0", 1.0),
        g.L(g.path(bars, g.circle(32, 9, 3.8, 20)), g.mat("bone", 6, 58)),
        g.L(band, g.mat("bone", 28, 40), outline=False),
        g.L(base, g.mat("bone", 48, 62)),
    ]


def army_of_the_dead(g):
    back_l, holes_l = _skull(g, 16.5, 27, 0.62)
    back_r, holes_r = _skull(g, 47.5, 27, 0.62)
    front, holes_f = _skull(g, 32, 38, 0.86)
    return {"layers": [
        _add(g, g.ellipse(32, 58, 30, 7, 0, 32), "#6aff5a", 0.45),
        g.L(g.path(back_l, back_r), g.lin([(0, "#e0d4b4"), (1, "#6a5c40")], 0, 14, 0, 40)),
        _add(g, g.path(holes_l, holes_r), "#6aff40", 0.85),
        g.L(front, g.mat("bone", 20, 56)),
        _add(g, holes_f, "#a8ff60", 1.0),
    ], "glow_strength": 0.65}


def desecrate(g):
    stone = g.poly(*(g.arcpts(32, 25, 14, 180, 360, 20) + [(46, 57), (18, 57)]))
    crack = [(37, 11.5), (31, 21), (35.5, 29), (29, 39), (33.5, 49)]
    ground = g.ellipse(32, 62, 30, 8, 0, 36)
    return {"layers": [
        _add(g, g.ellipse(32, 30, 24, 26, 0, 32), "#5ad040", 0.45),
        g.L(stone, g.mat("stone", 11, 57)),
        g.L(g.path(g.stroke([(23, 46), (41, 46)], 1.2, caps=False), g.stroke([(25, 50.5), (39, 50.5)], 1.2, caps=False)),
            g.solid("#2c2a26", 0.8), outline=False, bevel=False),
        _add(g, g.stroke(crack, 6.5, taper=(5, 7)), "#6aff40", 0.55),
        g.L(g.glyph.crack(crack, 3.4, 1.4), g.solid("#0a1406"), outline=False, bevel=False),
        _add(g, g.glyph.crack(crack, 1.6, 0.6), "#e0ffb0", 0.95),
        g.L(ground, g.vgrad(EARTH, 54, 64)),
        _add(g, g.path(g.circle(14, 55, 1.2, 8), g.circle(50, 54, 1.4, 8), g.circle(44, 58, 1.0, 8)), "#9cff7a", 0.9),
    ], "glow_strength": 0.6}


def charnel_house(g):
    return [
        _add(g, g.glyph.burst(32, 32, 26, 9, 8, -90), "#5ad040", 0.4),
        g.L(_bone(g, 13, 51, 51, 13, 6.2, 3.8), g.mat("bone", 8, 56)),
        g.L(_bone(g, 13, 13, 51, 51, 6.2, 3.8), g.mat("bone", 8, 56)),
        g.L(g.path(g.stroke([(17, 48), (47, 18)], 1.2, caps=False), g.stroke([(17, 16), (47, 46)], 1.2, caps=False)),
            g.solid("#ffffff", 0.5), outline=False, bevel=False),
    ]


def lord_of_the_dead(g):
    skull, holes = _skull(g, 37, 23, 0.74)
    horns = g.path(g.glyph.horn(g.bez((28.5, 16), (21, 13), (20, 5), (24.5, 0.5), n=12), 4.2, 1.0),
                   g.glyph.horn(g.bez((45.5, 16), (53, 13), (54, 5), (49.5, 0.5), n=12), 4.2, 1.0))
    staff = g.stroke([(11, 63), (31, 34)], 4.2)
    ring = g.stroke([(24.5, 42), (31, 46)], 2.8)
    return {"layers": _fire(g, 37, 42, 38, 42, 0, GREEN_FIRE) + [
        g.L(staff, g.lin([(0, "#3a2a1a"), (1, "#7a5a3a")], 11, 63, 31, 34)),
        g.L(ring, g.mat("iron", 40, 48), outline=False),
        g.L(horns, g.mat("bone", 0, 18)),
        g.L(skull, g.mat("bone", 8, 36)),
        _add(g, holes, "#d8ff60", 1.0),
    ], "glow_strength": 0.7}


# ---------------------------------------------------------------- Occultist

def chaos_bolt(g):
    trail = g.stroke(g.bez((6, 58), (14, 46), (24, 36), (34, 27), n=14), 10, taper=(1, 13))
    swirl = g.path(g.arc(40, 24, 6.5, 120, 330, 1.6), g.arc(40, 24, 3.2, -60, 150, 1.4))
    return {"layers": [
        _add(g, trail, "#b050ff", 0.7),
        _add(g, g.stroke(g.bez((10, 54), (17, 45), (26, 36), (34, 28), n=12), 3, taper=(0.5, 4)), "#9cff7a", 0.8),
        g.L(g.circle(40, 24, 11.5, 36), g.radial([(0, "#fbeaff"), (0.35, "#c070ff"), (0.75, "#6a1aa8"), (1, "#2a0848")], 37, 21, 15)),
        _add(g, swirl, "#a8ff80", 0.85),
        _sparkle(g, 52, 40, 4.2, "#e0b0ff"), _sparkle(g, 22, 18, 3.2, "#c0ffa0"), _sparkle(g, 54, 10, 2.6, "#ffffff"),
    ], "glow_strength": 0.75}


def dark_shroud(g):
    hood = g.bez((32, 4), (46, 5), (54, 21), (53.5, 40), n=14)
    hood += g.bez((53.5, 40), (54.5, 50), (57, 56), (61, 61), n=10)[1:]
    hood += [(3, 61)]
    hood += g.bez((3, 61), (7, 56), (9.5, 50), (10.5, 40), n=10)
    hood += g.bez((10.5, 40), (10, 21), (18, 5), (32, 4), n=14)[1:-1]
    face = g.ellipse(32, 34, 11.5, 15, 0, 36)
    folds = g.path(g.stroke(g.bez((17, 22), (13, 38), (14, 58), n=10), 1.4), g.stroke(g.bez((47, 22), (51, 38), (50, 58), n=10), 1.4),
                   g.stroke(g.bez((32, 7), (29, 12), (28, 18), n=8), 1.2))
    return {"layers": [
        g.L(g.path(g.poly(*hood), g.hole(face)), g.lin(CLOTH, 20, 4, 44, 62)),
        g.L(folds, g.solid("#0c0414", 0.7), outline=False, bevel=False),
        g.L(face, g.radial([(0, "#1c0a2a"), (1, "#020004")], 32, 30, 16), outline=False, bevel=False),
        _add(g, g.path(g.ellipse(27, 33, 3.6, 1.6, 18, 16), g.ellipse(37, 33, 3.6, 1.6, -18, 16)), "#e070ff", 1.0),
        _add(g, g.path(g.ellipse(27, 33, 1.6, 0.8, 18, 12), g.ellipse(37, 33, 1.6, 0.8, -18, 12)), "#ffffff", 1.0),
    ], "glow_strength": 0.6}


def hex_doll(g):
    body = g.path(g.circle(32, 17, 10, 32), g.rrect(23, 25, 41, 47, 5),
                  g.stroke([(26, 30), (12, 24.5)], 8), g.stroke([(38, 30), (52, 24.5)], 8),
                  g.stroke([(27.5, 44), (22.5, 57)], 8), g.stroke([(36.5, 44), (41.5, 57)], 8))
    stitches = []
    for cx in (28, 36):
        stitches += g.stroke([(cx - 2.3, 14.5), (cx + 2.3, 19.3)], 1.5) + g.stroke([(cx + 2.3, 14.5), (cx - 2.3, 19.3)], 1.5)
    stitches += g.stroke([(27, 22.5), (37, 22.5)], 1.1)
    for x in (28.5, 31, 33.5, 36):
        stitches += g.stroke([(x, 21.2), (x, 23.8)], 0.9)
    stitches += g.stroke([(32, 28), (32, 45)], 1.1)
    for y in (30.5, 34, 37.5, 41):
        stitches += g.stroke([(30.6, y), (33.4, y)], 0.9)
    pins = g.path(g.stroke([(49, 8), (37, 30)], 1.6), g.stroke([(9, 44), (25.5, 37)], 1.6))
    return {"layers": [
        g.L(body, g.vgrad([(0, "#ecd09c"), (0.5, "#b08a58"), (1, "#5a3e22")], 6, 58)),
        g.L(stitches, g.solid("#2a1608"), outline=False, bevel=False),
        g.L(pins, g.mat("steel", 8, 44)),
        g.L(g.circle(49.5, 7.5, 3.6, 20), g.radial([(0, "#ffd8ff"), (0.5, "#c040ff"), (1, "#4a0a6a")], 48, 6, 5)),
        g.L(g.circle(8.5, 44.5, 3.6, 20), g.radial([(0, "#e8ffd0"), (0.5, "#5ad040"), (1, "#143a0a")], 7.5, 43.5, 5)),
        _add(g, g.path(g.circle(37, 30, 2.2, 12), g.circle(25.5, 37, 2.2, 12)), "#d070ff", 0.9),
    ], "glow_strength": 0.6}


def vulnerability(g):
    shield = g.glyph.heater_shield(32, 33, 36, 44)
    crack = [(31, 10), (35.5, 18), (29.5, 26), (36, 34), (30, 43), (33, 56)]
    shards = g.path(g.rotate(g.poly((46, 50), (51, 48), (49, 54)), 20, 48, 51), g.rotate(g.poly((53, 56), (57, 55), (55, 60)), -30, 55, 57),
                    g.rotate(g.poly((14, 52), (18, 51), (16, 56)), 15, 16, 53))
    return {"layers": [
        g.L(shield, g.lin([(0, "#dccfe8"), (0.45, "#8a7aa0"), (1, "#2e2440")], 0, 10, 0, 56)),
        g.L(g.glyph.heater_shield(32, 33, 28, 36), g.lin([(0, "#6a4a8a"), (1, "#24123a")], 0, 14, 0, 52), outline=False),
        _add(g, g.stroke(crack, 7, taper=(6, 9)), "#c050ff", 0.55),
        g.L(g.glyph.crack(crack, 3.6, 1.2), g.solid("#08020e"), outline=False, bevel=False),
        _add(g, g.glyph.crack(crack, 1.4, 0.5), "#f4d0ff", 1.0),
        g.L(shards, g.lin([(0, "#dccfe8"), (1, "#5a4a70")], 0, 48, 0, 60)),
    ], "glow_strength": 0.6}


def abyssal_mantle(g):
    cloak = g.bez((20, 12), (12, 24), (9, 44), (6, 58), n=12)
    cloak += [(14, 55), (22, 59.5), (32, 55.5), (42, 59.5), (50, 55)]
    cloak += g.bez((58, 58), (55, 44), (52, 24), (44, 12), n=12)
    cloak += g.bez((44, 12), (38, 16.5), (26, 16.5), (20, 12), n=10)[1:-1]
    lining = g.poly((27, 17), (37, 17), (44, 56.5), (32, 53.5), (20, 56.5))
    stars = g.path(*[g.star(x, y, r, r * 0.3, 4) for x, y, r in ((30, 30, 1.8), (35, 40, 2.2), (28, 47, 1.5), (37, 25, 1.2), (33, 50, 1.2))])
    collar = g.path(g.poly((20, 12), (13, 1.5), (27, 15)), g.poly((44, 12), (51, 1.5), (37, 15)))
    return {"layers": [
        g.L(g.poly(*cloak), g.lin([(0, "#a874cc"), (0.45, "#5a2a80"), (1, "#1c0a2a")], 14, 8, 50, 62)),
        g.L(g.path(g.stroke(g.bez((14, 30), (11, 44), (10, 56), n=8), 1.3), g.stroke(g.bez((50, 30), (53, 44), (54, 56), n=8), 1.3)),
            g.solid("#12051c", 0.7), outline=False, bevel=False),
        g.L(lining, g.radial([(0, "#4a1a7a"), (0.6, "#1a0630"), (1, "#05010a")], 32, 36, 24), outline=False),
        _add(g, g.path(g.stroke([(27, 17), (20, 56.5)], 1.6), g.stroke([(37, 17), (44, 56.5)], 1.6)), "#c46aff", 0.9),
        _add(g, stars, "#f0d0ff", 1.0),
        g.L(collar, g.lin([(0, "#b884dc"), (1, "#3a1656")], 0, 0, 0, 18)),
        g.L(g.circle(32, 16.5, 3.6, 20), g.mat("gold", 13, 20)),
    ], "glow_strength": 0.55}


def dark_totem(g):
    # ciemny slup z rzezbiona twarza i fioletowym zarem (totem z efektow 2550/2551)
    pillar = g.poly((21, 12), (43, 12), (46, 54), (18, 54))
    cap = g.poly((16, 6), (48, 6), (45, 14), (19, 14))
    base = g.poly((13, 53), (51, 53), (54, 60), (10, 60))
    eyes = g.path(g.poly((23.5, 23), (30, 26), (24.5, 29)), g.poly((40.5, 23), (34, 26), (39.5, 29)))
    mouth = g.path(g.poly((25, 37), (39, 37), (37, 45), (27, 45)))
    teeth = g.path(g.poly((28, 37), (30.5, 37), (29.2, 40.5)), g.poly((33.5, 37), (36, 37), (34.8, 40.5)))
    stone = [(0, "#6a5a86"), (0.5, "#3a2c52"), (1, "#160c24")]
    return {"layers": [
        g.L(g.ellipse(32, 58, 26, 5, 0, 36), g.solid("#a040ff", 0.55), outline=False, bevel=False, blend="add"),
        g.L(g.path(pillar), g.lin(stone, 20, 12, 46, 54)),
        g.L(g.path(cap), g.lin(stone, 16, 4, 48, 16)),
        g.L(g.path(base), g.lin(stone, 10, 52, 54, 62)),
        g.L(g.path(eyes, mouth), g.solid("#0c0414"), outline=False, bevel=False),
        g.L(eyes, g.solid("#d070ff"), outline=False, bevel=False, blend="add"),
        g.L(g.path(g.circle(27, 26, 4.5, 16), g.circle(37, 26, 4.5, 16)), g.solid("#b040ff", 0.5), outline=False, bevel=False, blend="add"),
        g.L(mouth, g.solid("#7a20c0", 0.6), outline=False, bevel=False, blend="add"),
        g.L(teeth, g.solid("#cfc4e0"), outline=False, bevel=False),
        g.L(g.path(g.stroke([(22, 17), (42, 17)], 1.0, caps=False), g.stroke([(21, 49), (43, 49)], 1.0, caps=False)), g.solid("#0c0414", 0.7), outline=False, bevel=False),
    ], "glow": "#a040ff", "glow_strength": 0.6}


def void_sphere(g):
    arms = []
    cores = []
    for k in range(3):
        a0 = k * 120
        pts = [(32 + (27 - 15 * t) * math.cos(math.radians(a0 + 210 * t)), 32 + (27 - 15 * t) * math.sin(math.radians(a0 + 210 * t)))
               for t in [i / 20.0 for i in range(21)]]
        arms += g.stroke(pts, 4, taper=(0.8, 6.5))
        cores += g.stroke(pts, 1.4, taper=(0.3, 2.2))
    dust = g.path(*[g.circle(32 + r * math.cos(math.radians(a)), 32 + r * math.sin(math.radians(a)), s, 10)
                    for r, a, s in ((24, 20, 1.3), (21, 150, 1.1), (26, 265, 1.2), (17, 320, 0.9), (19, 85, 1.0))])
    return {"layers": [
        _add(g, arms, "#a040ff", 0.8),
        _add(g, cores, "#f0c8ff", 0.9),
        _add(g, dust, "#e0b0ff", 0.9),
        _add(g, g.ring(32, 32, 14.5, 11.5, 40), "#d080ff", 0.8),
        g.L(g.circle(32, 32, 12, 40), g.radial([(0, "#000000"), (0.78, "#10031c"), (1, "#5a1a98")], 32, 32, 12.5)),
    ], "glow_strength": 0.7}


def profane_bloom(g):
    petals, inner = [], []
    for k in range(6):
        a = math.radians(k * 60 - 90)
        petals += g.ellipse(32 + 11.5 * math.cos(a), 29 + 11.5 * math.sin(a), 10.5, 5.6, k * 60 - 90, 24)
        b = math.radians(k * 60 - 60)
        inner += g.ellipse(32 + 6 * math.cos(b), 29 + 6 * math.sin(b), 6, 3.4, k * 60 - 60, 20)
    stem = g.stroke(g.bez((32, 40), (29, 50), (34, 56), (31, 63), n=12), 3.0, taper=(3.4, 2.2))
    leaf = g.ellipse(39, 52, 6, 2.4, -30, 16)
    thorns = g.path(g.poly((30, 48), (25.5, 46.5), (30.4, 50.5)), g.poly((33, 56.5), (37, 59.5), (32.6, 58.6)))
    return {"layers": [
        g.L(g.path(stem, leaf, thorns), g.vgrad([(0, "#3a6a2a"), (1, "#0a1a06")], 40, 64)),
        g.L(petals, g.radial([(0, "#ff8ae8"), (0.45, "#8a2ab0"), (1, "#1e0428")], 32, 29, 22)),
        g.L(inner, g.radial([(0, "#ffd0f8"), (0.6, "#c04ad8"), (1, "#5a127a")], 32, 29, 12), outline=False),
        g.L(g.circle(32, 29, 4.4, 24), g.radial([(0, "#ffffff"), (0.4, "#d8ff80"), (1, "#4aa020")], 31, 28, 5)),
        _add(g, g.path(g.circle(12, 12, 1.4, 10), g.circle(52, 10, 1.2, 10), g.circle(55, 44, 1.5, 10), g.circle(9, 42, 1.1, 10)), "#e8a0ff", 0.95),
    ], "glow_strength": 0.6}


def bond_of_agony(g):
    left = g.rotate(g.glyph.heart(18.5, 30, 0.76), -14, 18.5, 30)
    right = g.rotate(g.glyph.heart(45.5, 30, 0.76), 14, 45.5, 30)
    thread = []
    for y in (22, 29.5, 37):
        thread += g.stroke([(26, y - 2.8), (38, y + 2.8)], 1.9) + g.stroke([(26, y + 2.8), (38, y - 2.8)], 1.9)
    tail = g.stroke(g.bez((38, 40), (40, 52), (46, 57), (52, 54), n=12), 1.6)
    needle = g.stroke([(48, 58), (59, 47)], 2.0, taper=(0.6, 2.6))
    return {"layers": [
        _add(g, g.ellipse(32, 30, 24, 14, 0, 28), "#ff3a8a", 0.25),
        g.L(g.path(left, right), g.vgrad([(0, "#ff8aa8"), (0.4, "#c0186a"), (1, "#4a0428")], 12, 52)),
        g.L(g.path(g.ellipse(11.5, 21.5, 3.2, 2.0, -40, 12), g.ellipse(39.5, 20.5, 3.2, 2.0, -20, 12)), g.solid("#ffffff", 0.6),
            outline=False, bevel=False),
        g.L(g.path(thread, tail), g.solid("#f4e6cc"), outline=False),
        g.L(needle, g.mat("steel", 44, 56)),
    ], "glow_strength": 0.6}


def malediction(g):
    seal = g.circle(32, 32, 20, 48)
    lip = g.ring(32, 32, 20, 16.8, 48)
    emboss = g.ring(32, 32, 11, 8.6, 40)
    cracks = [[(32, 32), (26, 27.5), (21.5, 29.5), (11, 20)], [(32, 32), (37.5, 38.5), (43, 36.5), (53, 45)],
              [(32, 32), (35.5, 24), (41, 19.5)], [(32, 32), (27, 40), (24, 46)]]
    dark = g.path(*[g.glyph.crack(c, 4.0, 1.2) for c in cracks])
    light = g.path(*[g.glyph.crack(c, 1.8, 0.5) for c in cracks])
    glow = g.path(*[g.stroke(c, 7, taper=(9, 3)) for c in cracks])
    rays = []
    for c in cracks:
        dx, dy = c[-1][0] - 32, c[-1][1] - 32
        d = math.hypot(dx, dy)
        rays += g.stroke([(32 + dx / d * 16, 32 + dy / d * 16), (32 + dx / d * 31, 32 + dy / d * 31)], 6, taper=(7, 1))
    return {"layers": [
        _add(g, rays, "#c060ff", 0.55),
        g.L(seal, g.radial([(0, "#c47af0"), (0.65, "#6a2aa0"), (1, "#2a0a46")], 27, 26, 27)),
        g.L(lip, g.solid("#1e0632", 0.55), outline=False, bevel=False),
        g.L(emboss, g.solid("#2a0a46", 0.7), outline=False, bevel=False),
        _add(g, glow, "#d070ff", 0.55),
        g.L(dark, g.solid("#060008"), outline=False, bevel=False),
        _add(g, light, "#ffe8ff", 1.0),
        _add(g, g.circle(32, 32, 3.2, 16), "#ffffff", 0.9),
    ], "glow_strength": 0.65}


def black_grimoire(g):
    pages = g.rrect(19, 12, 51, 58, 2)
    cover = g.rrect(14, 8, 47, 55, 3)
    spine = g.rrect(12, 8, 18, 55, 2)
    moon = g.circle(30.5, 29, 9, 32) + g.hole(g.circle(34.5, 26.5, 8, 32))
    caps = g.path(g.poly((47, 8), (47, 14), (41, 8)), g.poly((47, 55), (47, 49), (41, 55)))
    clasp = g.rrect(43, 27, 52, 36, 1.6)
    rot = -9
    return [
        g.L(g.rotate(pages, rot), g.lin([(0, "#fff6dc"), (1, "#a89870")], 40, 12, 52, 58)),
        g.L(g.rotate(g.path(g.stroke([(48.5, 16), (48.5, 54)], 0.8, caps=False), g.stroke([(46.5, 15), (46.5, 56)], 0.8, caps=False)), rot),
            g.solid("#6a5a40", 0.7), outline=False, bevel=False),
        g.L(g.rotate(cover, rot), g.lin([(0, "#5a3a6a"), (0.5, "#2a1436"), (1, "#0e0614")], 14, 8, 47, 55)),
        g.L(g.rotate(spine, rot), g.lin([(0, "#3a2246"), (1, "#0a0410")], 0, 8, 0, 55)),
        g.L(g.rotate(moon, rot), g.mat("steel", 20, 38)),
        g.L(g.rotate(g.star(38, 38, 3.6, 1.4, 4), rot), g.mat("steel", 34, 42), outline=False),
        g.L(g.rotate(caps, rot), g.mat("steel", 8, 56), outline=False),
        g.L(g.rotate(clasp, rot), g.mat("steel", 27, 36)),
        _add(g, g.rotate(g.circle(47.5, 31.5, 1.6, 12), rot), "#e070ff", 1.0),
    ]


def void_gaze(g):
    e = g.glyph.eye(32, 32, 52, 22)
    lid = g.stroke(g.bez((6, 32), (18, 14), (46, 14), (58, 32), n=16), 2.6)
    return {"layers": [
        g.L(g.glyph.burst(32, 32, 31, 13, 12, -90), g.radial([(0, "#3a1060"), (1, "#0a0212")], 32, 32, 31), outline=False, bevel=False),
        _add(g, g.glyph.burst(32, 32, 30, 8, 12, -75), "#a040ff", 0.45),
        g.L(e["white"], g.lin([(0, "#f8eaff"), (1, "#8a6aa8")], 0, 20, 0, 44)),
        g.L(e["iris"], g.radial([(0, "#ffd8ff"), (0.35, "#c040ff"), (1, "#30065a")], 32, 32, 11), outline=False),
        g.L(g.ellipse(32, 32, 2.4, 9, 0, 20), g.solid("#050008"), outline=False, bevel=False),
        g.L(g.ellipse(28.5, 28.5, 2.2, 1.6, -30, 12), g.solid("#ffffff", 0.85), outline=False, bevel=False),
        g.L(lid, g.solid("#1a0828"), outline=False, bevel=False),
    ], "glow_strength": 0.7}


# ---------------------------------------------------------------- Lich

def frost_bolt(g):
    full = g.poly((61, 32), (46, 23), (19, 26), (6, 32), (19, 38), (46, 41))
    light = g.poly((61, 32), (46, 23), (19, 26), (6, 32))
    trail = g.glyph.speed_lines(0, 13, (26, 38), 1.8)
    r = -40
    return {"layers": [
        _add(g, g.rotate(g.stroke([(0, 32), (28, 32)], 10, taper=(1, 10)), r), "#7ae8ff", 0.45),
        _add(g, g.rotate(trail, r), "#d8faff", 0.9),
        g.L(g.rotate(full, r), g.lin(ICE, 18, 46, 50, 12)),
        g.L(g.rotate(light, r), g.solid("#ffffff", 0.45), outline=False, bevel=False),
        g.L(g.rotate(g.stroke([(13, 32), (54, 32)], 1.0, caps=False), r), g.solid("#ffffff", 0.7), outline=False, bevel=False),
        _sparkle(g, 14, 22, 3.6), _sparkle(g, 46, 50, 3.0), _sparkle(g, 26, 52, 2.2, "#bff6ff"),
    ], "glow_strength": 0.65}


def soul_ward(g):
    layers = [_add(g, g.ring(32, 33, 19, 17.4, 48), "#7ae8ff", 0.6),
              _add(g, g.circle(32, 33, 6.5, 24), "#c8f8ff", 0.35)]
    for a in (-90, 30, 150):
        x, y = 32 + 18 * math.cos(math.radians(a)), 33 + 18 * math.sin(math.radians(a))
        wisp = _wisp(g, x, y, 7.6, 18, a)
        layers.append(g.L(wisp, g.radial([(0, "#ffffff"), (0.5, "#bff6ff"), (1, "#3aa6d0")], x - 1, y - 1, 12)))
        ex, ey = x, y - 0.6
        layers.append(g.L(g.path(g.ellipse(ex - 2.3, ey, 1.1, 1.7, 0, 10), g.ellipse(ex + 2.3, ey, 1.1, 1.7, 0, 10),
                                 g.ellipse(ex, ey + 3.2, 1.2, 1.5, 0, 10)), g.solid("#0a3a5a"), outline=False, bevel=False))
    return {"layers": layers, "glow_strength": 0.7}


def chilling_touch(g):
    palm = g.poly((21, 62), (43, 62), (44.5, 43), (40.5, 36), (24, 36), (19.5, 45))
    fingers = []
    claws = []
    for pts in (((25, 38), (21.5, 25), (19.5, 15)), ((30, 36), (29.2, 21), (29, 10)), ((35, 36.5), (37, 22), (38.2, 12)),
                ((40, 39), (44, 29), (46.5, 21)), ((22, 47), (15.5, 41), (12, 34))):
        fingers += _finger(g, list(pts), 5.4, 3.4)
        claws += _claw(g, pts[1][0], pts[1][1], pts[2][0], pts[2][1], 6.0, 3.0)
    flake = []
    for k in range(6):
        a = math.radians(k * 60)
        flake += g.stroke([(30, 5), (30 + 6 * math.cos(a), 5 + 6 * math.sin(a))], 1.4)
    return {"layers": [
        _add(g, g.ellipse(32, 26, 20, 22, 0, 32), "#5ad8ff", 0.35),
        g.L(g.path(palm, fingers), g.lin(ICE, 20, 10, 44, 64)),
        g.L(claws, g.solid("#ffffff")),
        g.L(g.path(g.stroke([(27, 46), (31, 54)], 1.2), g.stroke([(36, 44), (34, 52)], 1.2)), g.solid("#2a7aa8", 0.7), outline=False, bevel=False),
        _add(g, flake, "#ffffff", 0.95),
        _sparkle(g, 50, 12, 3.4), _sparkle(g, 9, 24, 2.8),
    ], "glow_strength": 0.6}


def wailing_soul(g):
    body = g.path(g.circle(37, 23, 14, 40),
                  g.poly(*(g.bez((24, 28), (20, 42), (13, 50), (4, 61), n=12) + g.bez((4, 61), (14, 55), (21, 57), (27, 51), n=10)[1:] +
                           g.bez((27, 51), (35, 47), (43, 41), (48, 31), n=12)[1:])))
    eyes = g.path(g.ellipse(31.5, 20, 2.8, 3.8, -10, 16), g.ellipse(41.5, 19, 2.8, 3.8, 10, 16))
    mouth = g.ellipse(37, 30, 3.8, 5.4, 0, 20)
    return {"layers": [
        _add(g, g.glyph.sound_waves(46, 28, (12, 16.5), -40, 30, 2.0), "#bff6ff", 0.8),
        g.L(g.path(body, g.hole(eyes), g.hole(mouth)), g.lin([(0, "#ffffff"), (0.5, "#bff2ff"), (1, "#2a8ab8")], 44, 10, 8, 60)),
        g.L(g.path(eyes, mouth), g.solid("#03121e"), outline=False, bevel=False),
        _add(g, g.path(g.circle(31.5, 20.6, 0.9, 8), g.circle(41.5, 19.6, 0.9, 8)), "#7aeeff", 1.0),
    ], "glow_strength": 0.8}


def phylactery(g):
    glass = g.path(g.circle(32, 43, 15, 40), g.rect(27, 17, 37, 31))
    lip = g.rrect(25, 13.5, 39, 18.5, 1.5)
    stopper = g.rrect(27.5, 6, 36.5, 14.5, 2)
    cord = g.arc(32, 15, 13.5, 205, 335, 1.8)
    return {"layers": [
        _add(g, cord, "#a6dcf0", 0.9),
        g.L(glass, g.radial([(0, "#123c50"), (1, "#04121c")], 32, 43, 16)),
    ] + _fire(g, 32, 54, 17, 30, 0, SOUL_FIRE, outline=False) + [
        g.L(g.circle(32, 43, 15, 40), g.lin([(0, "#ffffff"), (1, "#7ae8ff")], 20, 30, 44, 58), outline=False, bevel=False, alpha=0.18),
        _add(g, g.arc(32, 43, 11.5, 150, 235, 2.2), "#ffffff", 0.75),
        _add(g, g.stroke([(29.2, 19), (29.2, 29)], 1.4), "#ffffff", 0.6),
        g.L(lip, g.mat("steel", 13, 19)),
        g.L(stopper, g.mat("bone", 5, 15)),
    ], "glow_strength": 0.7}


def frozen_soul(g):
    top = g.poly((32, 5), (55, 16.5), (32, 28), (9, 16.5))
    left = g.poly((9, 16.5), (32, 28), (32, 59), (9, 47.5))
    right = g.poly((32, 28), (55, 16.5), (55, 47.5), (32, 59))
    heart = g.glyph.heart(32, 33, 0.72)
    edges = g.path(g.stroke([(32, 28), (32, 59)], 1.2), g.stroke([(9, 16.5), (32, 28), (55, 16.5)], 1.2),
                   g.stroke([(32, 5), (55, 16.5)], 0.9), g.stroke([(32, 5), (9, 16.5)], 0.9))
    return {"layers": [
        g.L(heart, g.vgrad([(0, "#ff7a8a"), (0.5, "#c0182a"), (1, "#4a0410")], 20, 46)),
        g.L(top, g.lin([(0, "#ffffff"), (1, "#a8ecff")], 9, 5, 55, 28), alpha=0.55, bevel=False),
        g.L(left, g.lin([(0, "#bff4ff"), (1, "#3a9ac8")], 9, 16, 32, 59), alpha=0.5, bevel=False),
        g.L(right, g.lin([(0, "#7ad4f0"), (1, "#1a5a86")], 32, 16, 55, 59), alpha=0.55, bevel=False),
        _add(g, heart, "#ff4a5a", 0.3),
        _add(g, edges, "#ffffff", 0.85),
        _add(g, g.path(g.glyph.crack([(14, 30), (20, 34), (19, 40)], 1.2, 0.4), g.glyph.crack([(48, 40), (43, 44), (45, 50)], 1.2, 0.4)), "#ffffff", 0.7),
    ], "glow_strength": 0.6}


def death_coil(g):
    pts = []
    for i in range(90):
        t = i / 89.0 * 2.7 * math.pi
        r = 25 - t * 2.5
        pts.append((32 + r * math.cos(t + 2.2), 32 + r * math.sin(t + 2.2)))
    return {"layers": [
        _add(g, g.stroke(pts, 9, taper=(10, 4)), "#3affc0", 0.35),
        g.L(g.stroke(pts, 6, taper=(7, 2.6)), g.radial([(0, "#eaffff"), (0.45, "#5af0c0"), (1, "#0a5a4a")], 32, 32, 26)),
        _add(g, g.stroke(pts, 1.6, taper=(2.2, 0.6)), "#ffffff", 0.8),
        g.L(g.circle(32, 32, 5, 24), g.radial([(0, "#ffffff"), (0.5, "#9affe0"), (1, "#1a8a6a")], 31, 31, 6)),
        _add(g, g.path(g.circle(10, 12, 1.4, 8), g.circle(54, 52, 1.6, 8), g.circle(56, 14, 1.2, 8)), "#bfffe8", 0.9),
    ], "glow_strength": 0.75}


def deathly_chill(g):
    arms = []
    for k in range(6):
        a = math.radians(k * 60 - 90)
        ca, sa = math.cos(a), math.sin(a)
        arms += g.stroke([(32 + 4 * ca, 32 + 4 * sa), (32 + 26 * ca, 32 + 26 * sa)], 3.6, taper=(4.2, 2.4))
        for rr, ln in ((12.5, 7.5), (19, 5.5)):
            bx, by = 32 + rr * ca, 32 + rr * sa
            for side in (-1, 1):
                b = a + side * math.radians(48)
                arms += g.stroke([(bx, by), (bx + ln * math.cos(b), by + ln * math.sin(b))], 2.6, taper=(3.0, 1.6))
    return {"layers": [
        g.L(g.path(arms, g.star(32, 32, 7.5, 5.2, 6, -90)), g.radial(ICE, 32, 32, 28)),
        g.L(g.star(32, 32, 4, 2.6, 6, -90), g.solid("#0a4a6a"), outline=False, bevel=False),
        _add(g, g.circle(32, 32, 1.8, 12), "#ffffff", 1.0),
    ], "glow_strength": 0.7}


def soul_harvest(g):
    handle = g.stroke([(47, 61), (27, 7)], 3.8)
    blade = g.bez((27, 7), (13, 3), (3, 12), (5, 27), n=14)
    blade += g.bez((5, 27), (9, 19), (16, 14), (29, 14.5), n=12)[1:]
    edge = g.stroke(g.bez((5, 26), (9, 18.5), (16, 14.5), (27, 14.5), n=12), 1.4)
    grips = g.path(g.stroke([(40.5, 44), (43.5, 42.5)], 1.6), g.stroke([(38.8, 39.5), (41.8, 38)], 1.6))
    layers = [
        g.L(handle, g.lin([(0, "#7a5a3a"), (1, "#2a1a0c")], 27, 7, 47, 61)),
        g.L(grips, g.solid("#a6dcf0"), outline=False),
        g.L(g.poly(*blade), g.lin([(0, "#ffffff"), (0.5, "#a8d0e0"), (1, "#3a5a70")], 10, 4, 22, 26)),
        _add(g, edge, "#ffffff", 0.9),
    ]
    for x, y, rot in ((44, 22, -60), (52, 34, -40), (36, 32, -75)):
        layers.append(g.L(_wisp(g, x, y, 4.2, 11, rot + 180), g.radial(SPECTRAL, x - 1, y - 1, 7)))
    return {"layers": layers, "glow_strength": 0.65}


def glacial_tomb(g):
    layers = [_add(g, g.ellipse(32, 60, 30, 6, 0, 32), "#bff6ff", 0.6)]
    for bx, by, tx, ty, hw in ((14, 61, 5, 36, 4.6), (50, 61, 60, 34, 4.6), (22, 60, 12, 16, 6.2), (42, 60, 52, 14, 6.2)):
        full, light = _crystal(g, bx, by, tx, ty, hw)
        layers.append(g.L(full, g.lin(ICE, tx, ty, bx, by)))
        layers.append(g.L(light, g.solid("#ffffff", 0.35), outline=False, bevel=False))
    full, light = _crystal(g, 32, 61, 32, 4, 10.5, 0.75)
    layers.append(g.L(full, g.lin([(0, "#ffffff"), (0.4, "#bff4ff"), (1, "#3a8ab8")], 0, 4, 0, 61)))
    silhouette = g.path(g.circle(32, 25, 4.4, 20), g.poly((26.5, 30.5), (37.5, 30.5), (38.5, 48), (25.5, 48)))
    layers.append(g.L(silhouette, g.solid("#0a2a44", 0.75), outline=False, bevel=False))
    layers.append(g.L(light, g.solid("#ffffff", 0.3), outline=False, bevel=False))
    layers.append(_sparkle(g, 26, 12, 3.2))
    return {"layers": layers, "glow_strength": 0.6}


def permafrost(g):
    ledge = [(5, 7), (59, 7), (59, 15)]
    for x in range(56, 6, -6):
        ledge.append((x, 17.5 if x % 12 else 15.5))
    ledge.append((5, 15))
    snow = g.path(g.rrect(4, 4, 60, 10, 3), g.circle(15, 9, 3.4, 16), g.circle(44, 9.5, 3.2, 16))
    icicles = []
    for x, ln, w in ((13, 22, 7), (24, 36, 9), (35, 46, 10.5), (46, 30, 8), (54, 17, 6)):
        icicles += g.poly(*(g.bez((x - w / 2, 15), (x - w * 0.32, 15 + ln * 0.5), (x - w * 0.05, 15 + ln * 0.9), (x, 15 + ln), n=10) +
                            g.bez((x, 15 + ln), (x + w * 0.05, 15 + ln * 0.9), (x + w * 0.32, 15 + ln * 0.5), (x + w / 2, 15), n=10)[1:]))
    return {"layers": [
        g.L(g.path(g.poly(*ledge), icicles), g.lin(ICE, 0, 8, 0, 62)),
        g.L(g.path(*[g.stroke([(x - 1.2, 18), (x - 0.4, 15 + ln * 0.7)], 1.0) for x, ln in ((24, 36), (35, 46), (46, 30))]),
            g.solid("#ffffff", 0.7), outline=False, bevel=False),
        g.L(snow, g.lin([(0, "#ffffff"), (1, "#c8e8f8")], 0, 4, 0, 13)),
        g.L(g.glyph.drop(35, 61.5, 1.8, 4.5), g.radial(ICE, 35, 60, 3)),
    ], "glow_strength": 0.6}


def eternal_lich(g):
    skull, holes = _skull(g, 32, 41, 0.92)
    band = g.poly((16.5, 27.5), (47.5, 27.5), (46.5, 21), (17.5, 21))
    spikes = []
    for x, h in ((19.5, 8), (25.5, 12.5), (32, 17.5), (38.5, 12.5), (44.5, 8)):
        spikes += g.poly((x - 3, 21.5), (x, 21.5 - h), (x + 3, 21.5))
    gems = g.path(g.circle(25, 24.3, 1.6, 12), g.circle(32, 24.3, 2.0, 12), g.circle(39, 24.3, 1.6, 12))
    return {"layers": [
        _add(g, g.ellipse(32, 58, 26, 6, 0, 28), "#bff6ff", 0.45),
        g.L(skull, g.vgrad(COLD_BONE, 22, 58)),
        _add(g, holes, "#7aeeff", 1.0),
        _add(g, g.path(g.circle(26.5, 40, 1.3, 10), g.circle(37.5, 40, 1.3, 10)), "#ffffff", 1.0),
        g.L(g.path(spikes, band), g.lin(ICE, 0, 2, 0, 28)),
        _add(g, gems, "#7aeeff", 1.0),
    ], "glow_strength": 0.7}


ICONS = {
    1601: ("necromancer", raise_skeleton), 1602: ("necromancer", bone_armor), 1603: ("necromancer", corpse_explosion),
    1604: ("necromancer", raise_zombie), 1605: ("necromancer", bone_spear), 1606: ("necromancer", restless_dead),
    1607: ("necromancer", skeletal_mage), 1608: ("necromancer", bone_prison), 1609: ("necromancer", army_of_the_dead),
    1610: ("necromancer", desecrate), 1611: ("necromancer", charnel_house), 1612: ("necromancer", lord_of_the_dead),
    1701: ("occultist", chaos_bolt), 1702: ("occultist", dark_shroud), 1703: ("occultist", hex_doll),
    1704: ("occultist", vulnerability), 1705: ("occultist", abyssal_mantle), 1706: ("occultist", dark_totem),
    1707: ("occultist", void_sphere), 1708: ("occultist", profane_bloom), 1709: ("occultist", bond_of_agony),
    1710: ("occultist", malediction), 1711: ("occultist", black_grimoire), 1712: ("occultist", void_gaze),
    1801: ("lich", frost_bolt), 1802: ("lich", soul_ward), 1803: ("lich", chilling_touch),
    1804: ("lich", wailing_soul), 1805: ("lich", phylactery), 1806: ("lich", frozen_soul),
    1807: ("lich", death_coil), 1808: ("lich", deathly_chill), 1809: ("lich", soul_harvest),
    1810: ("lich", glacial_tomb), 1811: ("lich", permafrost), 1812: ("lich", eternal_lich),
}
