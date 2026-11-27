# -*- coding: utf-8 -*-
"""
Ikony czarow Rangera (id 1001-1212) - motywy z notes/28-czary-ranger.md, kolumna "Ikona".

    python3 client/make-spell-icons.py --only ranger [--preview plik.png]

Deadeye: chlodny turkus i zloto; Warden: zielen lasu, drewno, futro; Pathfinder: fiolet alchemii
i jadowita zielen. Luk, strzala, flaszka i zwierzeta rysowane tu z prymitywow (glyphs.py ich nie ma).
"""

import math

PALETTES = {
    "deadeye": {"dark": "#081416", "mid": "#24525a", "glow": "#9ff4ea", "rim": "#a6d8d2"},
    "warden": {"dark": "#071207", "mid": "#28481c", "glow": "#9cff78", "rim": "#a8d090"},
    "pathfinder": {"dark": "#110818", "mid": "#3c2250", "glow": "#b8ff5a", "rim": "#c6a6e0"},
}

LEAF = [(0, "#d6ffa8"), (0.45, "#62bc3c"), (1, "#1c5212")]
VINE = [(0, "#a6dc6e"), (0.5, "#4e9230"), (1, "#1e4a12")]
POISON = [(0, "#f0ffb0"), (0.35, "#a8e83a"), (1, "#2c660a")]
WOLF = [(0, "#f2f4f6"), (0.5, "#a0a6ae"), (1, "#3c424a")]
BEAR = [(0, "#dca474"), (0.5, "#8c5a30"), (1, "#3a2210")]
GLASS = [(0, "#f4f0ff"), (0.5, "#b8b0d8"), (1, "#5a5078")]


def _unit(x0, y0, x1, y1):
    dx, dy = x1 - x0, y1 - y0
    length = math.hypot(dx, dy) or 1.0
    return dx / length, dy / length, length


def _spark(g, cx, cy, r, color="#fff4d0", alpha=0.95):
    return g.L(g.glyph.burst(cx, cy, r, r * 0.3, 4, -90), g.solid(color), outline=False, bevel=False,
               blend="add", alpha=alpha)


# ---------------------------------------------------------------- ksztalty

def _arrow(g, x0, y0, x1, y1, head=9.0, hw=5.0, shaft=2.6, fl=9.0, fw=3.8):
    """Strzala od lotek (x0, y0) do grotu (x1, y1): {shaft, head, fletch}."""
    ux, uy, length = _unit(x0, y0, x1, y1)
    nx, ny = -uy, ux

    def P(t, n):  # od grotu wstecz (t ujemne)
        return (x1 + ux * t + nx * n, y1 + uy * t + ny * n)

    def T(t, n):  # od lotek do przodu
        return (x0 + ux * t + nx * n, y0 + uy * t + ny * n)
    head_p = g.poly(P(0, 0), P(-head, hw), P(-head + 2.8, shaft * 0.5), P(-head + 2.8, -shaft * 0.5), P(-head, -hw))
    fletch = []
    for s in (1, -1):
        fletch += g.poly(T(0.5, s * shaft * 0.35), T(fl, s * shaft * 0.35), T(fl * 0.45, s * fw), T(-1.5, s * fw))
    return {"shaft": g.stroke([(x0, y0), P(-head + 3.2, 0)], shaft, caps=False), "head": head_p, "fletch": fletch}


def _arrow_layers(g, x0, y0, x1, y1, head_paint=None, shaft_paint=None, fletch_paint=None, **kw):
    a = _arrow(g, x0, y0, x1, y1, **kw)
    lo, hi = min(y0, y1) - 4, max(y0, y1) + 4
    return [
        g.L(a["shaft"], shaft_paint or g.mat("wood", lo, hi)),
        g.L(a["fletch"], fletch_paint or g.vgrad([(0, "#ffffff"), (1, "#c84a3a")], lo, hi)),
        g.L(a["head"], head_paint or g.mat("steel", lo, hi)),
    ]


def _bow(g, top, bottom, bend, w=4.2, nock=None):
    """Luk: ramiona od top do bottom wygiete o bend (w strone normalnej), cieciwa do nock."""
    (tx, ty), (bx, by) = top, bottom
    ux, uy, length = _unit(tx, ty, bx, by)
    nx, ny = -uy, ux
    mx, my = (tx + bx) / 2.0, (ty + by) / 2.0
    ctrl = (mx + nx * bend * 2, my + ny * bend * 2)
    pts = g.bez(top, ctrl, bottom, n=24)
    limb = g.stroke(pts[:13], w, taper=(1.3, w)) + g.stroke(pts[12:], w, taper=(w, 1.3))
    tips = g.stroke([top, (tx - nx * 2.6 - ux * 1.6, ty - ny * 2.6 - uy * 1.6)], 1.6) + \
        g.stroke([bottom, (bx - nx * 2.6 + ux * 1.6, by - ny * 2.6 + uy * 1.6)], 1.6)
    string = g.stroke([top, nock, bottom] if nock else [top, bottom], 0.9)
    return {"limb": limb + tips, "grip": g.stroke([pts[10], pts[14]], w + 1.6), "string": string, "mid": pts[12]}


def _leaf(g, x0, y0, x1, y1, w):
    ux, uy, length = _unit(x0, y0, x1, y1)
    nx, ny = -uy, ux
    mx, my = x0 + ux * length * 0.42, y0 + uy * length * 0.42
    a = g.bez((x0, y0), (mx + nx * w * 1.25, my + ny * w * 1.25), (x1, y1), n=14)
    b = g.bez((x1, y1), (mx - nx * w * 1.25, my - ny * w * 1.25), (x0, y0), n=14)
    return g.poly(*(a + b[1:-1]))


def _leaf_layers(g, x0, y0, x1, y1, w, outline=True):
    lo, hi = min(y0, y1) - w, max(y0, y1) + w
    ux, uy, length = _unit(x0, y0, x1, y1)
    return [g.L(_leaf(g, x0, y0, x1, y1, w), g.vgrad(LEAF, lo, hi), outline=outline),
            g.L(g.stroke([(x0, y0), (x1 - ux * length * 0.18, y1 - uy * length * 0.18)], 0.8), g.solid("#1a4a10", 0.8),
                outline=False, bevel=False)]


def _thorns(g, pts, every=3, size=2.6, side=1):
    """Kolce wzdluz linii pts (co `every` punkt, naprzemiennie albo po jednej stronie)."""
    out = []
    for i in range(1, len(pts) - 1, every):
        (xa, ya), (xb, yb) = pts[i - 1], pts[i + 1]
        ux, uy, _ = _unit(xa, ya, xb, yb)
        nx, ny = -uy, ux
        s = side if side else (1 if (i // every) % 2 == 0 else -1)
        x, y = pts[i]
        out += g.poly((x - ux * size * 0.6, y - uy * size * 0.6), (x + nx * s * size * 1.5 + ux * size * 0.4,
                                                                    y + ny * s * size * 1.5 + uy * size * 0.4),
                      (x + ux * size * 0.6, y + uy * size * 0.6))
    return out


def _moon(g, cx, cy, r, dx, dy, r2):
    """Sierp ksiezyca: kolo (cx, cy, r) bez kola przesunietego o (dx, dy) o promieniu r2."""
    d = math.hypot(dx, dy)
    phi = math.degrees(math.atan2(dy, dx))
    t0 = math.degrees(math.acos(max(-1, min(1, (r * r + d * d - r2 * r2) / (2 * r * d)))))
    p0 = math.degrees(math.acos(max(-1, min(1, (r * r - r2 * r2 - d * d) / (2 * r2 * d)))))
    outer = g.arcpts(cx, cy, r, phi + t0, phi + 360 - t0, 32)
    inner = g.arcpts(cx + dx, cy + dy, r2, phi + 360 - p0, phi + p0, 32)
    return g.poly(*(outer + inner[1:-1]))


def _paw(g, cx, cy, s=1.0, claws=False, rot=0.0):
    pad = g.path(g.ellipse(cx, cy + 5 * s, 9.5 * s, 7.2 * s, 0, 32), g.circle(cx - 5 * s, cy + 8.5 * s, 5 * s, 24),
                 g.circle(cx + 5 * s, cy + 8.5 * s, 5 * s, 24))
    toes, claw = [], []
    for tx, ty, a in ((-11, -3.5, -28), (-4.2, -10, -8), (4.2, -10, 8), (11, -3.5, 28)):
        x, y = cx + tx * s, cy + ty * s
        toes += g.ellipse(x, y, 3.5 * s, 4.6 * s, a, 24)
        if claws:
            ux, uy, _ = _unit(cx, cy + 4 * s, x, y)
            claw += g.stroke(g.bez((x + ux * 3.4 * s, y + uy * 3.4 * s), (x + ux * 8 * s, y + uy * 8 * s),
                                   (x + ux * 10 * s + uy * 2 * s, y + uy * 10 * s - ux * 2 * s), n=8), 2.6 * s,
                             taper=(2.6 * s, 0.5 * s))
    if rot:
        pad, toes, claw = g.rotate(pad, rot, cx, cy), g.rotate(toes, rot, cx, cy), g.rotate(claw, rot, cx, cy) if claw else []
    return {"pad": pad, "toes": toes, "claws": claw}


def _flask(g, cx, cy, r, level=0.15, neck=6.0, neck_h=9.0):
    """Okragla flaszka: {glass, liquid, neck, cork, shine}; level = poziom plynu (-1 pelna .. 1 pusta)."""
    top = cy - r * 0.92
    glass = g.path(g.circle(cx, cy, r, 40), g.rect(cx - neck / 2, top - neck_h, cx + neck / 2, top + 2))
    rim = g.rrect(cx - neck / 2 - 1.6, top - neck_h - 1.2, cx + neck / 2 + 1.6, top - neck_h + 2.2, 1.0, 2)
    cork = g.rrect(cx - neck / 2 + 0.6, top - neck_h - 6, cx + neck / 2 - 0.6, top - neck_h, 1.2, 2)
    ri = r - 2.2
    yl = cy + ri * level
    a = math.degrees(math.asin(max(-1, min(1, (yl - cy) / ri))))
    liquid = g.poly(*g.arcpts(cx, cy, ri, a, 180 - a, 30))
    shine = g.ellipse(cx - r * 0.42, cy - r * 0.35, r * 0.18, r * 0.36, 30, 16)
    return {"glass": glass, "rim": rim, "cork": cork, "liquid": liquid, "shine": shine, "level": yl}


def _flask_layers(g, f, liquid, top, bottom, glow=None):
    out = [g.L(f["glass"], g.vgrad([(0, "#e8e4f4"), (1, "#6a6488")], top, bottom, alpha=0.55)),
           g.L(f["liquid"], liquid, outline=False)]
    if glow:
        out.append(g.L(f["liquid"], g.solid(glow), outline=False, bevel=False, blend="add", alpha=0.25))
    out += [g.L(f["rim"], g.mat("bronze", top - 14, top)),
            g.L(f["cork"], g.mat("wood", top - 18, top - 6)),
            g.L(f["shine"], g.solid("#ffffff", 0.7), outline=False, bevel=False)]
    return out


def _wolf(g):
    head = g.poly((12, 5), (25, 18), (32, 16), (39, 18), (52, 5), (51, 24), (58, 33), (50, 37), (46, 47), (37, 57),
                  (32, 59), (27, 57), (18, 47), (14, 37), (6, 33), (13, 24))
    ears = g.path(g.poly((15, 11), (23, 20), (16, 24)), g.poly((49, 11), (41, 20), (48, 24)))
    blaze = g.poly((32, 20), (37, 30), (38, 44), (35, 53), (32, 55), (29, 53), (26, 44), (27, 30))
    eyes = g.path(g.poly((18.5, 30.5), (28, 33.5), (25.5, 37.5), (20, 35.5)), g.poly((45.5, 30.5), (36, 33.5), (38.5, 37.5), (44, 35.5)))
    nose = g.poly((27.5, 48), (36.5, 48), (34.5, 52.5), (32, 54), (29.5, 52.5))
    ruff = g.path(g.stroke([(9, 33), (15, 36)], 1.2), g.stroke([(55, 33), (49, 36)], 1.2),
                  g.stroke([(13, 27), (18, 31)], 1.0), g.stroke([(51, 27), (46, 31)], 1.0))
    return {"head": head, "ears": ears, "blaze": blaze, "eyes": eyes, "nose": nose, "ruff": ruff}


def _bear(g):
    head = g.path(g.circle(15, 16, 8, 28), g.circle(49, 16, 8, 28), g.ellipse(32, 35, 22, 20, 0, 48),
                  g.ellipse(32, 44, 16, 13, 0, 40))
    inner_ears = g.path(g.circle(15.5, 16.5, 4.2, 20), g.circle(48.5, 16.5, 4.2, 20))
    muzzle = g.ellipse(32, 45, 10.5, 8.5, 0, 36)
    nose = g.ellipse(32, 40.5, 5, 3.4, 0, 24)
    eyes = g.path(g.circle(23.5, 31, 2.6, 16), g.circle(40.5, 31, 2.6, 16))
    mouth = g.path(g.stroke([(32, 43), (32, 47)], 1.3), g.arc(28.5, 47, 3.5, 10, 120, 1.2), g.arc(35.5, 47, 3.5, 60, 170, 1.2))
    return {"head": head, "ears": inner_ears, "muzzle": muzzle, "nose": nose, "eyes": eyes, "mouth": mouth}


# ---------------------------------------------------------------- Deadeye

def power_shot(g):
    nock = (15, 32)
    b = _bow(g, (37, 6), (37, 58), -5.5, w=5.6, nock=nock)
    a = _arrow(g, 13, 32, 60, 32, head=10, hw=5.2, shaft=2.8, fl=9, fw=4.2)

    def R(p):
        return g.rotate(p, -40, 32, 32)
    return [
        g.L(R(g.glyph.burst(57, 32, 9, 3, 6, 0)), g.solid("#e0fff8"), outline=False, bevel=False, blend="add", alpha=0.8),
        g.L(R(b["string"]), g.solid("#f0ece0"), outline=False, bevel=False),
        g.L(R(b["limb"]), g.mat("wood", 6, 58)),
        g.L(R(b["grip"]), g.mat("leather", 24, 40)),
        g.L(R(a["shaft"]), g.mat("wood", 20, 44)),
        g.L(R(a["fletch"]), g.vgrad([(0, "#ffffff"), (1, "#3aa0a0")], 30, 58)),
        g.L(R(a["head"]), g.mat("steel", 4, 26)),
    ]


def hunters_mark(g):
    tris = g.path(*[g.rotate(g.poly((32, 21), (26.5, 5), (37.5, 5)), k * 90, 32, 32) for k in range(4)])
    return {"layers": [
        g.L(g.ring(32, 32, 18, 14), g.lin([(0, "#ff8a7a"), (0.5, "#d0202a"), (1, "#5a0810")], 14, 14, 50, 50)),
        g.L(tris, g.mat("gold", 4, 60)),
        g.L(g.rotate(g.rect(28.5, 28.5, 35.5, 35.5), 45, 32, 32), g.radial([(0, "#fff0e0"), (0.5, "#ff4030"), (1, "#8a0a10")], 32, 32, 6)),
    ], "glow": "#ff8070", "glow_strength": 0.5}


def split_arrow(g):
    sx, sy = 27, 37
    layers = [g.L(g.glyph.burst(sx, sy, 9, 3, 8, -90), g.solid("#d8fff6"), outline=False, bevel=False, blend="add", alpha=0.8)]
    main = _arrow(g, 7, 57, sx + 3, sy - 3, head=0.01, hw=0.01, shaft=2.8, fl=9, fw=4.2)
    layers += [g.L(main["shaft"], g.mat("wood", 34, 58)),
               g.L(main["fletch"], g.vgrad([(0, "#ffffff"), (1, "#3aa0a0")], 44, 60))]
    for ang in (-73, -45, -17):
        x1, y1 = sx + 30 * math.cos(math.radians(ang)), sy + 30 * math.sin(math.radians(ang))
        a = _arrow(g, sx, sy, x1, y1, head=8.5, hw=4.6, shaft=2.2, fl=0.01, fw=0.01)
        layers += [g.L(a["shaft"], g.mat("wood", 6, 40)), g.L(a["head"], g.mat("steel", 4, 30))]
    layers.append(g.L(g.circle(sx, sy, 3.2, 20), g.mat("gold", 33, 41), outline=False))
    return layers


def piercing_shot(g):
    boards = []
    for t in (0.34, 0.52, 0.7):
        x, y = 6 + (58 - 6) * t, 58 + (6 - 58) * t
        boards += g.ellipse(x, y, 3.4, 11, -45, 28)
    a = _arrow(g, 5, 59, 60, 4, head=9, hw=5, shaft=2.6, fl=8, fw=3.8)
    holes = g.path(*[g.circle(6 + 52 * t, 58 - 52 * t, 2.6, 14) for t in (0.34, 0.52, 0.7)])
    return [
        g.L(g.stroke([(5, 59), (60, 4)], 7), g.solid("#a0fff0"), outline=False, bevel=False, blend="add", alpha=0.35),
        g.L(boards, g.lin([(0, "#e8c898"), (0.5, "#a8703a"), (1, "#4a2a10")], 10, 10, 54, 54)),
        g.L(holes, g.solid("#140804"), outline=False, bevel=False),
        g.L(a["shaft"], g.mat("wood", 4, 60)),
        g.L(a["fletch"], g.vgrad([(0, "#ffffff"), (1, "#3aa0a0")], 46, 62)),
        g.L(a["head"], g.mat("steel", 2, 16)),
        _spark(g, 6 + 52 * 0.52 + 3, 58 - 52 * 0.52 - 3, 5),
    ]


def eagle_eye(g):
    head = g.poly((12, 62), (11, 46), (14, 33), (19, 23), (27, 15), (37, 11), (46, 12), (52, 17), (54, 21),
                  (51, 30), (46, 34), (42, 40), (40, 48), (39, 56), (40, 62), (34, 57), (29, 62), (24, 57), (19, 62),
                  (15, 57))
    beak = g.path(g.poly(*([(49, 17), (55, 18)] + g.bez((55, 18), (62, 21), (62, 31), (59, 37), n=10)[1:] +
                           [(57, 33), (56, 30), (51, 30.5)])),
                  g.poly((51, 30.5), (56.5, 30.5), (54.5, 34), (49, 34)))
    brow = g.poly((34, 18.5), (49, 19), (47, 23), (37, 22.5))
    feathers = g.path(g.stroke([(18, 40), (26, 36)], 1.1), g.stroke([(20, 48), (30, 44)], 1.1), g.stroke([(17, 30), (24, 26)], 1.1),
                      g.stroke([(28, 52), (34, 48)], 1.1))
    return [
        g.L(head, g.lin([(0, "#ffffff"), (0.55, "#d8dce0"), (1, "#7a8088")], 20, 10, 40, 62)),
        g.L(feathers, g.solid("#8a9098", 0.8), outline=False, bevel=False),
        g.L(beak, g.mat("gold", 16, 38)),
        g.L(g.circle(42.5, 25, 3.8, 24), g.radial([(0, "#fff4a0"), (0.6, "#f0a820"), (1, "#8a5008")], 42, 24, 4.5)),
        g.L(g.circle(43, 25, 1.7, 14), g.solid("#0a0806"), outline=False, bevel=False),
        g.L(brow, g.solid("#4a5058"), outline=False),
        g.L(g.circle(41.6, 23.8, 0.8, 8), g.solid("#ffffff"), outline=False, bevel=False),
    ]


def ricochet(g):
    path_pts = [(5, 50), (19, 16), (34, 47), (58, 8)]
    trail = []
    for (xa, ya), (xb, yb) in zip(path_pts[:2], path_pts[1:3]):
        for k in range(4):
            t0, t1 = k / 4.0 + 0.04, k / 4.0 + 0.17
            trail += g.stroke([(xa + (xb - xa) * t0, ya + (yb - ya) * t0), (xa + (xb - xa) * t1, ya + (yb - ya) * t1)], 2.4)
    a = _arrow(g, 34, 47, 58, 8, head=9.5, hw=5.2, shaft=2.6, fl=8, fw=3.8)
    return [
        g.L(trail, g.solid("#b8fff4"), outline=False, bevel=False, blend="add", alpha=0.9),
        g.L(g.path(g.circle(19, 16, 4.5, 20), g.circle(34, 47, 4.5, 20), g.circle(5, 50, 3.5, 16)),
            g.radial([(0, "#ff9a8a"), (1, "#8a1a1a")], 20, 30, 24)),
        _spark(g, 19, 16, 8.5, "#fff6d0"), _spark(g, 34, 47, 8.5, "#fff6d0"),
        g.L(a["shaft"], g.mat("wood", 8, 48)),
        g.L(a["fletch"], g.vgrad([(0, "#ffffff"), (1, "#3aa0a0")], 36, 50)),
        g.L(a["head"], g.mat("steel", 4, 20)),
    ]


def barrage(g):
    layers = []
    ux, uy = 0.7071, -0.7071
    nx, ny = 0.7071, 0.7071
    for k, off in enumerate((-12.5, 0, 12.5)):
        lag = (1 - k) * 4
        x0, y0 = 8 + nx * off - ux * lag, 56 + ny * off - uy * lag
        x1, y1 = x0 + ux * 40, y0 + uy * 40
        layers.append(g.L(g.stroke([(x0 - ux * 6, y0 - uy * 6), (x0 - ux * 1, y0 - uy * 1)], 1.6, taper=(0.3, 1.8)),
                          g.solid("#a8fff0"), outline=False, bevel=False, blend="add", alpha=0.8))
        layers += _arrow_layers(g, x0, y0, x1, y1, head=8.5, hw=4.6, shaft=2.4, fl=7.5, fw=3.4,
                                fletch_paint=g.vgrad([(0, "#ffffff"), (1, "#3aa0a0")], y1, y0 + 6))
    return layers


def far_shot(g):
    tx, ty = 50, 15
    target = [g.L(g.circle(tx, ty, 10, 32), g.solid("#e8e0d0")),
              g.L(g.ring(tx, ty, 7.6, 5.2, 32), g.solid("#c8202a"), outline=False),
              g.L(g.circle(tx, ty, 2.8, 20), g.solid("#c8202a"), outline=False)]
    dashes = []
    for t0 in (0.0, 0.16, 0.3):
        xa, ya = 4 + 30 * t0, 62 - 30 * t0
        dashes += g.stroke([(xa, ya), (xa + 3.6, ya - 3.6)], 2.0)
    a = _arrow(g, 15, 51, 40, 26, head=8.5, hw=4.8, shaft=2.4, fl=7, fw=3.4)
    return target + [
        g.L(dashes, g.solid("#b8fff4"), outline=False, bevel=False, blend="add", alpha=0.85),
        g.L(a["shaft"], g.mat("wood", 24, 52)),
        g.L(a["fletch"], g.vgrad([(0, "#ffffff"), (1, "#3aa0a0")], 42, 56)),
        g.L(a["head"], g.mat("steel", 20, 34)),
    ]


def rocket_bomb(g):
    # rakieta leci z lewej gory w prawy dol (jak efekt 1873), pod nosem rozblysk wybuchu
    def rot(pth):
        return g.rotate(pth, -40, 32, 32)
    body = rot(g.path(g.poly((26, 18), (38, 18), (38, 40), (26, 40))))
    nose = rot(g.path(g.poly(*(g.bez((26, 40), (26, 50), (30, 55), (32, 57), n=10) + g.bez((32, 57), (34, 55), (38, 50), (38, 40), n=10)[1:]))))
    band = rot(g.path(g.poly((26, 34), (38, 34), (38, 38), (26, 38))))
    fins = rot(g.path(g.poly((26, 26), (17, 14), (20, 12), (26, 16)), g.poly((38, 26), (47, 14), (44, 12), (38, 16))))
    flame_o = rot(g.path(g.poly((27, 18), (37, 18), (35, 8), (32, -4), (29, 8))))
    flame_i = rot(g.path(g.poly((29.5, 18), (34.5, 18), (33.5, 11), (32, 4), (30.5, 11))))
    shine = rot(g.path(g.poly((28, 20), (30.5, 20), (30.5, 48), (28, 44))))
    return {"layers": [
        g.L(g.circle(47, 50, 13, 28), g.radial([(0, "#fff6c0"), (0.45, "#ff9a30"), (1, "#c02808")], 47, 50, 13), outline=False, bevel=False, blend="add", alpha=0.85),
        g.L(flame_o, g.solid("#ff7a20"), outline=False, bevel=False, blend="add"),
        g.L(flame_i, g.solid("#fff2b0"), outline=False, bevel=False, blend="add"),
        g.L(fins, g.mat("red", 10, 30)),
        g.L(body, g.mat("steel", 14, 50)),
        g.L(nose, g.mat("red", 30, 60)),
        g.L(band, g.mat("gold", 20, 44)),
        g.L(shine, g.solid("#ffffff", 0.35), outline=False, bevel=False),
        g.L(g.glyph.ember(54, 36, 2.6), g.solid("#ffd060"), outline=False, bevel=False, blend="add"),
        g.L(g.glyph.ember(36, 57, 2.2), g.solid("#ffd060"), outline=False, bevel=False, blend="add"),
    ], "glow": "#ff6a28", "glow_strength": 0.55}


def rain_of_arrows(g):
    layers = []
    for x, top, ln in ((10, 4, 24), (21, 12, 26), (32, 2, 30), (43, 12, 26), (54, 4, 24)):
        x0, y0 = x - 4, top
        x1, y1 = x + 2, top + ln
        layers += _arrow_layers(g, x0, y0, x1, y1, head=9, hw=4.8, shaft=2.8, fl=6.5, fw=3.4,
                                fletch_paint=g.vgrad([(0, "#ffffff"), (1, "#3aa0a0")], y0, y0 + 8))
    ground = g.path(*[g.ellipse(x + 2.5, 56, 4.5, 1.6, 0, 16) for x in (10, 21, 32, 43, 54)])
    return [g.L(ground, g.solid("#c8fff0"), outline=False, bevel=False, blend="add", alpha=0.6)] + layers


def fletchers_craft(g):
    a = _arrow(g, 52, 56, 10, 8, head=9, hw=5, shaft=2.6, fl=0.01, fw=0.01)
    qx0, qy0, qx1, qy1 = 14, 58, 50, 8
    ux, uy, length = _unit(qx0, qy0, qx1, qy1)
    nx, ny = -uy, ux
    vane_r = g.bez((qx0 + ux * 10, qy0 + uy * 10), (qx0 + ux * 22 + nx * 13, qy0 + uy * 22 + ny * 13),
                   (qx0 + ux * 48 + nx * 6, qy0 + uy * 48 + ny * 6), (qx1, qy1), n=18)
    vane_l = g.bez((qx1, qy1), (qx0 + ux * 46 - nx * 8, qy0 + uy * 46 - ny * 8),
                   (qx0 + ux * 22 - nx * 10, qy0 + uy * 22 - ny * 10), (qx0 + ux * 10, qy0 + uy * 10), n=18)
    vane = g.poly(*(vane_r + vane_l[1:-1]))
    notches = []
    for t, side, d in ((0.42, 1, 9), (0.62, -1, 7), (0.3, -1, 7)):
        x, y = qx0 + ux * length * t, qy0 + uy * length * t
        notches += g.stroke([(x + nx * side * (d - 3.5), y + ny * side * (d - 3.5)),
                             (x + nx * side * (d + 2) + ux * 2.2, y + ny * side * (d + 2) + uy * 2.2)], 1.4)
    return [
        g.L(a["shaft"], g.mat("wood", 8, 58)),
        g.L(a["head"], g.mat("steel", 4, 20)),
        g.L(g.path(vane, g.hole(notches)), g.lin([(0, "#ffffff"), (0.5, "#bfeee8"), (1, "#2a8a8a")], 14, 52, 50, 10)),
        g.L(g.stroke([(qx0, qy0), (qx1 - ux * 3, qy1 - uy * 3)], 1.6, taper=(2.2, 0.8)), g.solid("#f4f0e0"), outline=False),
    ]


def perfect_aim(g):
    e = g.glyph.eye(32, 33, 50, 20)
    cross = g.path(g.stroke([(32, 21), (32, 45)], 1.4, caps=False), g.stroke([(20, 33), (44, 33)], 1.4, caps=False))
    return {"layers": [
        g.L(g.glyph.burst(32, 33, 31, 12, 12, -90), g.solid("#ffe6a0"), outline=False, bevel=False, blend="add", alpha=0.4),
        g.L(e["white"], g.lin([(0, "#fffdf0"), (1, "#c0b088")], 0, 20, 0, 46)),
        g.L(e["iris"], g.radial([(0, "#fff2a0"), (0.5, "#f0b020"), (1, "#7a4a06")], 32, 33, 10), outline=False),
        g.L(g.ring(32, 33, 6.4, 5.0, 28), g.solid("#2a1a04"), outline=False, bevel=False),
        g.L(cross, g.solid("#2a1a04"), outline=False, bevel=False),
        g.L(g.circle(32, 33, 1.8, 12), g.solid("#ff3020"), outline=False, bevel=False),
    ], "glow": "#ffd060", "glow_strength": 0.6}


# ---------------------------------------------------------------- Warden

def thorn_shot(g):
    x0, y0, x1, y1 = 7, 57, 58, 6
    ux, uy, length = _unit(x0, y0, x1, y1)
    nx, ny = -uy, ux
    vine = []
    for i in range(41):
        t = 9 + (length - 22) * i / 40.0
        o = 4.2 * math.sin(i / 40.0 * 3.4 * math.pi)
        vine.append((x0 + ux * t + nx * o, y0 + uy * t + ny * o))
    layers = _arrow_layers(g, x0, y0, x1, y1, head=10, hw=5.4, shaft=2.6, fl=9, fw=4,
                           fletch_paint=g.vgrad([(0, "#e8ffd0"), (1, "#3a8a2a")], 44, 62))
    layers += [g.L(g.path(g.stroke(vine, 2.8), _thorns(g, vine, 4, 2.3, 0)), g.vgrad(VINE, 10, 56))]
    layers += _leaf_layers(g, vine[12][0], vine[12][1], vine[12][0] - 9, vine[12][1] - 7, 3.4)
    layers += _leaf_layers(g, vine[28][0], vine[28][1], vine[28][0] + 9, vine[28][1] + 6, 3.2)
    return layers


def call_of_the_wild(g):
    w = _wolf(g)
    return [
        g.L(_moon(g, 50, 13, 10, -5, 4, 9), g.vgrad([(0, "#fffbe0"), (1, "#d8c890")], 3, 23), outline=False),
        g.L(w["head"], g.vgrad(WOLF, 6, 60)),
        g.L(w["ears"], g.solid("#3a3236"), outline=False, bevel=False),
        g.L(w["blaze"], g.solid("#ffffff", 0.45), outline=False, bevel=False),
        g.L(w["ruff"], g.solid("#4a5058", 0.9), outline=False, bevel=False),
        g.L(w["eyes"], g.solid("#d8ff60"), outline=False, bevel=False),
        g.L(w["eyes"], g.solid("#a8ff40"), outline=False, bevel=False, blend="add", alpha=0.6),
        g.L(w["nose"], g.solid("#141012"), outline=False),
    ]


def entangle(g):
    pts = g.bez((14, 62), (16, 46), (36, 44), (40, 32), n=16)
    spiral = []
    for i in range(1, 40):
        t = i / 39.0
        ang = math.radians(180 + 400 * t)
        r = 9.5 * (1 - t) + 2.0
        spiral.append((33 + r * math.cos(ang) + 7 * (1 - t), 28 + r * math.sin(ang)))
    vine = pts + spiral
    second = g.bez((44, 62), (42, 52), (50, 46), (54, 36), n=12)
    layers = [
        g.L(g.ellipse(30, 60, 26, 5, 0, 32), g.vgrad([(0, "#5a3a1e"), (1, "#24160a")], 55, 65)),
        g.L(g.stroke(second, 3.0, taper=(4, 1.2)), g.vgrad(VINE, 36, 62)),
        g.L(g.path(g.stroke(vine, 4.6, taper=(6.0, 1.6)), _thorns(g, pts, 3, 2.4, 0)), g.vgrad(VINE, 14, 62)),
    ]
    layers += _leaf_layers(g, 22, 50, 8, 42, 4.2)
    layers += _leaf_layers(g, 38, 38, 52, 30, 4.0)
    layers += _leaf_layers(g, 51, 42, 58, 30, 2.8)
    return layers


def pounce(g):
    p = _paw(g, 36, 34, 1.25, claws=True, rot=28)
    arcs = g.path(g.arc(36, 34, 25, 160, 215, 2.2), g.arc(36, 34, 29, 165, 205, 1.8))
    return [
        g.L(arcs, g.solid("#c8ffb0"), outline=False, bevel=False, blend="add", alpha=0.8),
        g.L(p["claws"], g.mat("bone", 4, 30)),
        g.L(g.path(p["pad"], p["toes"]), g.vgrad([(0, "#6a6066"), (1, "#1e1a1c")], 14, 56)),
        g.L(g.path(p["pad"]), g.solid("#a08890", 0.25), outline=False, bevel=False),
    ]


def healing_grove(g):
    trunk = g.path(g.stroke([(32, 58), (32, 40), (31, 30)], 4.0, taper=(5.0, 2.6)),
                   g.stroke([(32, 44), (40, 34)], 2.2, taper=(2.6, 1.2)), g.stroke([(31.5, 38), (24, 30)], 2.0, taper=(2.4, 1.0)))
    layers = [
        g.L(g.circle(32, 32, 24, 40), g.radial([(0, "#c8ff9a"), (0.6, "#4ab03a"), (1, "#0a2a08")], 32, 32, 24),
            outline=False, bevel=False, blend="add", alpha=0.45),
        g.L(g.ellipse(32, 58, 18, 4.5, 0, 28), g.vgrad([(0, "#6a4a26"), (1, "#2a1a0a")], 53, 63)),
        g.L(trunk, g.mat("wood", 28, 58)),
    ]
    for x0, y0, x1, y1, w in ((31, 30, 31, 10, 6.5), (24, 30, 10, 20, 5.5), (40, 34, 54, 22, 5.5), (32, 40, 18, 42, 4.2),
                              (36, 40, 48, 44, 4.0)):
        layers += _leaf_layers(g, x0, y0, x1, y1, w)
    layers += [_spark(g, 12, 50, 4, "#e8ffc0"), _spark(g, 54, 52, 3.5, "#e8ffc0"), _spark(g, 50, 10, 3.5, "#e8ffc0")]
    return layers


def primal_growth(g):
    layers = []
    for cx, cy, s, rot in ((13, 53, 0.42, 30), (27, 38, 0.6, 30), (45, 20, 0.86, 30)):
        p = _paw(g, cx, cy, s, rot=rot)
        layers.append(g.L(g.path(p["pad"], p["toes"]), g.vgrad([(0, "#d8b088"), (1, "#5a3a1c")], cy - 12 * s, cy + 14 * s)))
    return [g.L(g.stroke([(8, 60), (26, 42), (52, 12)], 9, taper=(3, 12)), g.solid("#8aff6a"), outline=False, bevel=False,
                blend="add", alpha=0.25)] + layers


def strangling_briars(g):
    spikes = []
    thorns = []
    for bx, h, lean, w in ((11, 36, 9, 7.0), (25, 50, -7, 8.5), (39, 44, 8, 8.0), (53, 32, -9, 6.5)):
        pts = g.bez((bx, 60), (bx - lean * 0.4, 60 - h * 0.5), (bx + lean, 60 - h * 0.8), (bx + lean * 1.6, 60 - h), n=14)
        spikes += g.stroke(pts, w, taper=(w, 0.8))
        thorns += _thorns(g, pts[:12], 2, 2.8, 0)
    return [
        g.L(g.rect(2, 56, 62, 64), g.vgrad([(0, "#4a3018"), (1, "#1a1008")], 56, 64)),
        g.L(g.path(spikes, thorns), g.vgrad([(0, "#e0ff9a"), (0.45, "#78b038"), (1, "#2e4a18")], 8, 60)),
        g.L(g.path(g.glyph.crack([(25, 58), (18, 62)], 1.6, 0.5), g.glyph.crack([(38, 58), (46, 62)], 1.6, 0.5)),
            g.solid("#0a0604"), outline=False, bevel=False),
    ]


def natures_ward(g):
    sh = g.glyph.heater_shield(32, 33, 40, 48)
    inner = g.glyph.heater_shield(32, 32.5, 33, 40)
    bark = g.path(*[g.stroke([(x, 16 + (x % 5)), (x + 1.5, 46 - (x % 7))], 1.0, caps=False) for x in (17, 23, 41, 47)])
    oak = g.poly(*(g.bez((32, 50), (26, 46), (22, 40), (25, 36), n=6) + g.bez((25, 36), (19, 34), (20, 28), (25, 27), n=6)[1:] +
                   g.bez((25, 27), (21, 22), (25, 16), (30, 18), n=6)[1:] + g.bez((30, 18), (31, 13), (33, 13), (34, 18), n=4)[1:] +
                   g.bez((34, 18), (39, 16), (43, 22), (39, 27), n=6)[1:] + g.bez((39, 27), (44, 28), (45, 34), (39, 36), n=6)[1:] +
                   g.bez((39, 36), (42, 40), (38, 46), (32, 50), n=6)[1:-1]))
    return [
        g.L(sh, g.mat("wood", 9, 57)),
        g.L(inner, g.lin([(0, "#7a5230"), (1, "#3a220e")], 0, 12, 0, 54), outline=False),
        g.L(bark, g.solid("#2a1608", 0.7), outline=False, bevel=False),
        g.L(oak, g.vgrad(LEAF, 13, 50), outline=False),
        g.L(g.stroke([(32, 49), (32, 20)], 1.0), g.solid("#1a4a10"), outline=False, bevel=False),
        g.L(g.stroke([(32, 54), (32, 50)], 1.8), g.mat("wood", 48, 56), outline=False),
    ]


def spirit_bear(g):
    b = _bear(g)
    swirls = g.path(g.arc(32, 36, 26, 200, 250, 1.8), g.arc(32, 36, 26, 290, 340, 1.8), g.arc(32, 36, 28, 20, 60, 1.6),
                    g.arc(32, 36, 28, 120, 160, 1.6))
    return {"layers": [
        g.L(swirls, g.solid("#b8fff0"), outline=False, bevel=False, blend="add", alpha=0.85),
        g.L(b["head"], g.vgrad([(0, "#f0fffc"), (0.5, "#8ae0d0"), (1, "#2a7a74")], 8, 58), alpha=0.95),
        g.L(b["ears"], g.solid("#3a9a90", 0.8), outline=False, bevel=False),
        g.L(b["muzzle"], g.solid("#ffffff", 0.5), outline=False, bevel=False),
        g.L(b["nose"], g.solid("#1a3a3a"), outline=False),
        g.L(b["mouth"], g.solid("#1a3a3a", 0.9), outline=False, bevel=False),
        g.L(b["eyes"], g.solid("#ffffff"), outline=False, bevel=False),
        g.L(g.path(g.circle(23.5, 31, 4.5, 16), g.circle(40.5, 31, 4.5, 16)), g.solid("#80fff0"), outline=False, bevel=False,
            blend="add", alpha=0.6),
    ], "glow": "#80fff0", "glow_strength": 0.85}


def wild_fury(g):
    upper = g.poly(*(g.bez((6, 30), (8, 10), (56, 10), (58, 30), n=20) + [(50, 28), (44, 24), (32, 23), (20, 24), (14, 28)]))
    lower = g.poly(*(g.bez((10, 38), (12, 58), (52, 58), (54, 38), n=20)[::-1] + [(16, 40), (24, 43), (32, 44), (40, 43), (48, 40)][::-1]))
    mouth = g.ellipse(32, 33, 22, 10, 0, 40)
    fangs = g.path(g.poly((16, 26), (21, 25), (19, 40)), g.poly((48, 26), (43, 25), (45, 40)),
                   g.poly((22, 43), (27, 44), (24.5, 30)), g.poly((42, 43), (37, 44), (39.5, 30)))
    teeth = g.path(*[g.poly((x, 24), (x + 3, 24), (x + 1.5, 28.5)) for x in (25, 29.5, 34)] +
                   [g.poly((x, 43.5), (x + 3, 43.5), (x + 1.5, 39.5)) for x in (28, 32.5)])
    return {"layers": [
        g.L(mouth, g.radial([(0, "#ff4030"), (0.6, "#8a0a10"), (1, "#2a0204")], 32, 34, 20)),
        g.L(g.path(upper, lower), g.vgrad([(0, "#a09088"), (1, "#3a2e2a")], 10, 58)),
        g.L(g.path(fangs, teeth), g.mat("bone", 22, 46)),
    ], "glow": "#c0ff70", "glow_strength": 0.5}


def deep_roots(g):
    trunk = g.poly((24, 4), (40, 4), (41, 24), (44, 32), (20, 32), (23, 24))
    roots = []
    for pts, w in ((g.bez((26, 30), (18, 36), (12, 40), (4, 52), n=12), 4.6), (g.bez((30, 31), (26, 42), (22, 50), (18, 62), n=12), 4.0),
                   (g.bez((35, 31), (38, 42), (42, 50), (44, 62), n=12), 4.0), (g.bez((39, 30), (46, 36), (52, 40), (60, 50), n=12), 4.6),
                   (g.bez((22, 44), (16, 50), (12, 54), (8, 62), n=8), 2.0), (g.bez((48, 44), (52, 50), (54, 56), (58, 62), n=8), 2.0)):
        roots += g.stroke(pts, w, taper=(w, 0.8))
    rings = g.path(g.stroke([(27, 8), (27.5, 26)], 1.0, caps=False), g.stroke([(32, 6), (32, 28)], 1.0, caps=False),
                   g.stroke([(37, 8), (37.5, 26)], 1.0, caps=False))
    return [
        g.L(g.rect(2, 34, 62, 64), g.vgrad([(0, "#3a2612"), (1, "#140c04")], 34, 64), outline=False),
        g.L(g.stroke([(2, 34), (62, 34)], 1.4), g.solid("#7aaa4a"), outline=False, bevel=False),
        g.L(g.path(trunk, roots), g.mat("wood", 4, 62)),
        g.L(rings, g.solid("#2a1608", 0.7), outline=False, bevel=False),
        g.L(g.path(*[g.circle(x, y, 1.6, 10) for x, y in ((10, 46), (24, 56), (50, 54), (40, 44))]), g.solid("#a8ff7a"),
            outline=False, bevel=False, blend="add", alpha=0.8),
    ]


def heart_of_the_forest(g):
    heart = g.glyph.heart(32, 33, 1.3)
    vine1 = [(32 + 18 * math.cos(math.radians(a)), 33 + 14 * math.sin(math.radians(a)) + 2) for a in range(200, 345, 8)]
    vine2 = [(32 + 15 * math.cos(math.radians(a)), 30 + 12 * math.sin(math.radians(a)) + 6) for a in range(20, 160, 8)]
    layers = [
        g.L(heart, g.radial([(0, "#e8ffb8"), (0.45, "#6ac03a"), (1, "#1a4a10")], 28, 26, 26)),
        g.L(g.glyph.heart(32, 31, 0.6), g.solid("#f0ffc0"), outline=False, bevel=False, blend="add", alpha=0.45),
        g.L(g.path(g.stroke(vine1, 2.4), g.stroke(vine2, 2.2)), g.mat("wood", 14, 52)),
    ]
    layers += _leaf_layers(g, 15, 22, 5, 12, 3.6)
    layers += _leaf_layers(g, 49, 22, 59, 12, 3.6)
    layers += _leaf_layers(g, 32, 52, 32, 62, 3.0)
    return {"layers": layers, "glow": "#a8ff70", "glow_strength": 0.75}


# ---------------------------------------------------------------- Pathfinder

def toxic_arrow(g):
    return [
        g.L(g.glyph.burst(51, 14, 11, 3.5, 7, -90), g.solid("#c8ff60"), outline=False, bevel=False, blend="add", alpha=0.6),
    ] + _arrow_layers(g, 7, 57, 56, 9, head=11, hw=6, shaft=2.8, fl=9, fw=4.2,
                      head_paint=g.vgrad(POISON, 6, 24), fletch_paint=g.vgrad([(0, "#f0e0ff"), (1, "#6a3a9a")], 44, 62)) + [
        g.L(g.glyph.drop(47, 31, 3.0, 7.5), g.vgrad(POISON, 23, 34)),
        g.L(g.glyph.drop(53, 41, 2.2, 5.5), g.vgrad(POISON, 35, 44)),
    ]


def herbal_draught(g):
    f = _flask(g, 31, 38, 18, level=-0.1, neck=8, neck_h=9)
    return _flask_layers(g, f, g.vgrad([(0, "#c8ff80"), (1, "#2a7a10")], f["level"], 56), 11, 56, glow="#9aff40") + [
        g.L(g.path(g.circle(25, 44, 2.0, 12), g.circle(33, 49, 1.5, 10), g.circle(37, 42, 1.2, 10)), g.solid("#f0ffd0", 0.7),
            outline=False, bevel=False),
    ] + _leaf_layers(g, 41, 14, 56, 6, 4.4) + _leaf_layers(g, 42, 16, 52, 24, 3.4)


def venom_coat(g):
    b = _bow(g, (22, 5), (46, 59), -7, w=6.0)
    coat = g.stroke(g.bez((22, 5), (14, 30), (46, 59), n=24)[3:21], 2.8)
    drops = g.path(g.glyph.drop(15, 34, 3.2, 8), g.glyph.drop(22, 48, 2.8, 7), g.glyph.drop(10, 52, 2.6, 6.5),
                   g.glyph.drop(32, 58, 2.4, 6))
    return [
        g.L(b["string"], g.solid("#e8e0d0"), outline=False, bevel=False),
        g.L(b["limb"], g.mat("wood", 6, 58)),
        g.L(b["grip"], g.mat("leather", 24, 40)),
        g.L(coat, g.vgrad(POISON, 6, 58), outline=False),
        g.L(drops, g.vgrad(POISON, 26, 58)),
        g.L(g.path(g.circle(36, 20, 2.2, 12), g.circle(42, 28, 1.5, 10), g.circle(38, 12, 1.2, 10)), g.solid("#c8ff60"),
            outline=False, bevel=False, blend="add", alpha=0.8),
    ]


def swift_stride(g):
    boot = g.poly(*([(22, 10), (36, 10), (36, 34)] + g.bez((36, 34), (46, 36), (56, 40), (57, 47), n=10)[1:] +
                    [(57, 52), (20, 52), (19, 40)]))
    sole = g.rect(19, 50, 58, 55)
    cuff = g.rrect(20, 8, 38, 14, 2)
    wing = g.path(_leaf(g, 24, 22, 3, 6, 4.6), _leaf(g, 24, 25, 2, 17, 4.2), _leaf(g, 24, 28, 5, 28, 3.6))
    quills = g.path(g.stroke([(24, 22), (8, 10)], 0.8), g.stroke([(24, 25), (6, 18)], 0.8), g.stroke([(24, 28), (9, 28)], 0.8))
    return [
        g.L(g.glyph.speed_lines(1, 15, (38, 45, 52), 2.2), g.solid("#d8ff90"), outline=False, bevel=False, blend="add", alpha=0.85),
        g.L(wing, g.vgrad([(0, "#ffffff"), (1, "#b8a0d8")], 4, 32)),
        g.L(quills, g.solid("#8a78a8", 0.8), outline=False, bevel=False),
        g.L(g.path(boot, sole), g.mat("leather", 8, 56)),
        g.L(sole, g.solid("#2a1608"), outline=False),
        g.L(cuff, g.mat("bronze", 8, 14), outline=False),
        g.L(g.path(g.stroke([(36, 22), (30, 24)], 1.0), g.stroke([(36, 28), (30, 30)], 1.0)), g.solid("#f0d8a0"), outline=False, bevel=False),
    ]


def alchemists_flask(g):
    f = _flask(g, 38, 34, 16.5, level=-0.15, neck=7, neck_h=8)
    parts = {k: (g.rotate(v, 35, 38, 34) if k != "level" else v) for k, v in f.items()}
    trail = []
    for k in range(4):
        a0 = 196 + k * 13
        trail += g.arc(46, 70, 42, a0, a0 + 8, 3.0, taper=(1.2, 3.2))
    return [
        g.L(trail, g.solid("#e0ff9a"), outline=False, bevel=False, blend="add", alpha=0.9),
        g.L(parts["glass"], g.vgrad([(0, "#e8e4f4"), (1, "#6a6488")], 10, 52, alpha=0.55)),
        g.L(parts["liquid"], g.vgrad([(0, "#ff8a8a"), (1, "#8a0a18")], 26, 52), outline=False),
        g.L(parts["rim"], g.mat("bronze", 6, 24)),
        g.L(parts["cork"], g.mat("wood", 4, 20)),
        g.L(parts["shine"], g.solid("#ffffff", 0.7), outline=False, bevel=False),
        _spark(g, 10, 22, 5, "#e8ffb0"), _spark(g, 58, 56, 4.5, "#e8ffb0"),
    ]


def caustic_cloud(g):
    cloud = g.path(g.circle(20, 36, 11, 32), g.circle(33, 27, 14, 36), g.circle(46, 35, 11, 32), g.rrect(10, 34, 56, 47, 6),
                   g.circle(28, 42, 8, 24))
    bubbles = g.path(g.ring(24, 30, 3.0, 1.8, 16), g.ring(38, 24, 2.4, 1.4, 14), g.ring(44, 39, 2.8, 1.7, 16),
                     g.ring(31, 39, 1.8, 1.0, 12))
    return {"layers": [
        g.L(cloud, g.radial([(0, "#e8ffa0"), (0.5, "#88c830"), (1, "#2e5a0c")], 30, 24, 30)),
        g.L(bubbles, g.solid("#f4ffd0", 0.85), outline=False, bevel=False),
        g.L(g.path(g.glyph.drop(20, 55, 2.4, 6), g.glyph.drop(34, 58, 2.6, 6.5), g.glyph.drop(46, 54, 2.0, 5)), g.vgrad(POISON, 48, 60)),
    ], "glow_strength": 0.65}


def poison_spray(g):
    ox, oy = 19, 45
    cone = g.poly(*([(ox, oy)] + g.arcpts(ox, oy, 44, -86, -4, 20)))
    drops = []
    for r, n, s in ((17, 3, 2.0), (28, 4, 2.6), (39, 5, 3.2)):
        for i in range(n):
            ang = -78 + 70 * (i + 0.5) / n + (r % 7) - 3
            a = math.radians(ang)
            x, y = ox + r * math.cos(a), oy + r * math.sin(a)
            drops += g.circle(x, y, s, 16)
            drops += g.stroke([(x - math.cos(a) * s * 3.2, y - math.sin(a) * s * 3.2), (x, y)], s * 1.4, taper=(0.2, s * 1.6))
    return [
        g.L(cone, g.lin([(0, g.hexc("#d8ff80", 0.5)), (1, g.hexc("#3a7a10", 0.0))], ox, oy, ox + 32, oy - 32),
            outline=False, bevel=False, blend="add"),
        g.L(drops, g.lin([(0, "#f0ffb0"), (0.5, "#a8e83a"), (1, "#3a7a10")], ox, oy, ox + 34, oy - 34)),
    ] + _vial(g, 14, 50, 225, g.vgrad(POISON, 42, 58))


def trailblazer(g):
    def foot(px, py, s, rot, left):
        # lewa stopa palcami w gore: podusznica, pieta, zewnetrzna krawedz i piec palcow
        P = lambda x, y: (px + x * s, py + y * s)  # noqa: E731
        sole = g.path(g.ellipse(*P(0, -3.5), 5.2 * s, 5.6 * s, 0, 28), g.ellipse(*P(0.8, 7.2), 3.7 * s, 4.2 * s, 0, 24),
                      g.poly(P(0.6, -2), P(4.9, -2.5), P(4.2, 7.5), P(1.2, 8)))
        toes = []
        for tx, ty, tr in ((-2.6, -11.8, 2.5), (1.3, -12.6, 1.9), (4.0, -11.5, 1.7), (6.1, -9.6, 1.5), (7.3, -7.1, 1.3)):
            toes += g.circle(*P(tx, ty), tr * s, 14)
        shape = g.path(sole, toes)
        if not left:
            shape = g.flipx(shape, px)
        return g.rotate(shape, rot, px, py)
    dots = g.path(*[g.circle(x, y, r, 10) for x, y, r in ((8, 60, 1.6), (14, 57, 1.2), (50, 8, 1.4), (56, 4, 1.2))])
    prints = g.path(foot(18, 46, 1.12, 30, True), foot(45, 22, 1.12, 30, False))
    return [
        g.L(g.path(g.ellipse(18, 47, 10, 6, 30 + 90, 24), g.ellipse(45, 23, 10, 6, 30 + 90, 24)), g.solid("#a8ff50"), outline=False,
            bevel=False, blend="add", alpha=0.2),
        g.L(dots, g.solid("#c8ff70"), outline=False, bevel=False, blend="add", alpha=0.8),
        g.L(prints, g.lin([(0, "#f0ffb0"), (0.5, "#9ae03a"), (1, "#3a7a10")], 10, 10, 54, 54)),
    ]


def plague_arrow(g):
    spores = [(48, 37, 5.6), (27, 12, 5.0), (57, 53, 4.2), (12, 29, 4.0)]
    links = []
    for x, y, r in spores:
        links += g.stroke([(44, 20), (x, y)], 1.7)
    layers = [g.L(links, g.solid("#c8ff70"), outline=False, bevel=False, blend="add", alpha=0.7)]
    layers += _arrow_layers(g, 6, 58, 48, 16, head=12, hw=6.6, shaft=3.2, fl=9, fw=4.4,
                            head_paint=g.vgrad([(0, "#e8d0ff"), (1, "#5a2a8a")], 10, 26),
                            fletch_paint=g.vgrad([(0, "#f0e0ff"), (1, "#6a3a9a")], 44, 62))
    for x, y, r in spores:
        layers.append(g.L(g.circle(x, y, r, 20), g.radial([(0, "#f0ffb0"), (0.5, "#8ad030"), (1, "#2a5a0a")], x - 1, y - 1, r * 1.3)))
        layers.append(g.L(g.path(*[g.circle(x + r * 0.45 * math.cos(a), y + r * 0.45 * math.sin(a), r * 0.2, 8) for a in (0.5, 2.6, 4.4)]),
                          g.solid("#2a4a08", 0.8), outline=False, bevel=False))
    return {"layers": layers, "glow_strength": 0.6}


def _vial(g, cx, cy, rot, liquid, s=1.0):
    body = g.rrect(cx - 4.5 * s, cy - 7 * s, cx + 4.5 * s, cy + 9 * s, 4 * s, 4)
    neck = g.rect(cx - 2.2 * s, cy - 12 * s, cx + 2.2 * s, cy - 6 * s)
    cork = g.rrect(cx - 2.8 * s, cy - 15.5 * s, cx + 2.8 * s, cy - 11.5 * s, 1 * s, 2)
    liq = g.rrect(cx - 3 * s, cy - 1 * s, cx + 3 * s, cy + 7.5 * s, 2.6 * s, 4)
    R = lambda p: g.rotate(p, rot, cx, cy)  # noqa: E731
    return [g.L(R(g.path(body, neck)), g.vgrad([(0, "#f0ecf8"), (1, "#6a6488")], cy - 12 * s, cy + 10 * s, alpha=0.6)),
            g.L(R(liq), liquid, outline=False),
            g.L(R(cork), g.mat("wood", cy - 16 * s, cy - 11 * s)),
            g.L(R(g.ellipse(cx - 2 * s, cy - 1 * s, 0.9 * s, 2.8 * s, 0, 10)), g.solid("#ffffff", 0.7), outline=False, bevel=False)]


def hail_of_vials(g):
    layers = []
    for x, y in ((13, 21), (33, 13), (52, 25)):
        layers.append(g.L(g.path(g.stroke([(x - 5, y - 17), (x - 1.5, y - 9)], 2.0, taper=(0.3, 2.2)),
                                 g.stroke([(x + 3, y - 19), (x + 5, y - 12)], 1.5, taper=(0.3, 1.7))),
                          g.solid("#e0ff9a"), outline=False, bevel=False, blend="add", alpha=0.85))
    for x, y, rot in ((13, 30, 160), (33, 26, 175), (52, 36, 195)):
        layers += _vial(g, x, y, rot, g.vgrad(POISON, y - 10, y + 10), s=1.3)
    layers.append(g.L(g.path(g.glyph.burst(23, 57, 9, 3, 7, -90), g.glyph.burst(44, 58, 7, 2.5, 6, -70)), g.solid("#c8ff60"),
                      outline=False, bevel=False, blend="add", alpha=0.8))
    return layers


def virulence(g):
    outer = g.bez((14, 8), (24, 10), (44, 18), (44, 46), n=16)
    inner = g.bez((44, 46), (36, 30), (28, 24), (12, 22), n=16)
    fang = g.poly(*(outer + inner[1:]))
    gum = g.poly(*(g.bez((4, 4), (20, 2), (26, 10), (22, 24), n=10) + [(8, 26), (2, 18)]))
    return {"layers": [
        g.L(gum, g.vgrad([(0, "#8a5a7a"), (1, "#3a1a30")], 2, 26)),
        g.L(fang, g.lin([(0, "#fffbea"), (0.6, "#e0d4b4"), (1, "#8c7c5a")], 14, 10, 44, 46)),
        g.L(g.stroke(g.bez((18, 13), (30, 16), (40, 26), (42, 40), n=12), 1.4), g.solid("#a8e83a", 0.8), outline=False, bevel=False),
        g.L(g.glyph.drop(46, 57, 4.2, 9.5), g.vgrad(POISON, 47, 61)),
        g.L(g.ellipse(44.5, 55, 1.2, 2.2, 0, 10), g.solid("#ffffff", 0.75), outline=False, bevel=False),
    ], "glow_strength": 0.65}


def rain_of_toxic_arrows(g):
    # deszcz zatrutych strzal: piec strzal spada ukosnie (jak w Rain of Arrows Deadeye'a), ale groty
    # sa jadowicie zielone, lotki fioletowe, a na ziemi rozlewa sie trujaca kaluza
    layers = []
    for x, top, ln in ((11, 4, 24), (22, 15, 25), (33, 2, 30), (44, 15, 25), (55, 4, 24)):
        x0, y0 = x - 5, top
        x1, y1 = x + 2, top + ln
        layers += _arrow_layers(g, x0, y0, x1, y1, head=11, hw=6.2, shaft=2.8, fl=7, fw=3.8,
                                head_paint=g.vgrad(POISON, y1 - 11, y1 + 1),
                                fletch_paint=g.vgrad([(0, "#f0e0ff"), (1, "#6a3a9a")], y0, y0 + 8))
    pool = g.path(g.ellipse(32, 57, 25, 4.2, 0, 32), g.ellipse(14, 54, 7, 2.2, 0, 16), g.ellipse(50, 54, 7, 2.2, 0, 16))
    drops = g.path(g.glyph.drop(13, 37, 2.4, 6), g.glyph.drop(57, 37, 2.4, 6))
    return {"layers": [
        g.L(g.ellipse(32, 56, 29, 8, 0, 32), g.solid("#b8ff5a"), outline=False, bevel=False, blend="add", alpha=0.35),
        g.L(pool, g.vgrad(POISON, 51, 62), outline=False),
    ] + layers + [
        g.L(drops, g.vgrad(POISON, 31, 44)),
    ], "glow": "#b8ff5a", "glow_strength": 0.6}


ICONS = {
    1001: ("deadeye", power_shot), 1002: ("deadeye", hunters_mark), 1003: ("deadeye", split_arrow),
    1004: ("deadeye", piercing_shot), 1005: ("deadeye", eagle_eye), 1006: ("deadeye", ricochet),
    1007: ("deadeye", barrage), 1008: ("deadeye", far_shot), 1009: ("deadeye", rocket_bomb),
    1010: ("deadeye", rain_of_arrows), 1011: ("deadeye", fletchers_craft), 1012: ("deadeye", perfect_aim),
    1101: ("warden", thorn_shot), 1102: ("warden", call_of_the_wild), 1103: ("warden", entangle),
    1104: ("warden", pounce), 1105: ("warden", healing_grove), 1106: ("warden", primal_growth),
    1107: ("warden", strangling_briars), 1108: ("warden", natures_ward), 1109: ("warden", spirit_bear),
    1110: ("warden", wild_fury), 1111: ("warden", deep_roots), 1112: ("warden", heart_of_the_forest),
    1201: ("pathfinder", toxic_arrow), 1202: ("pathfinder", herbal_draught), 1203: ("pathfinder", venom_coat),
    1204: ("pathfinder", swift_stride), 1205: ("pathfinder", alchemists_flask), 1206: ("pathfinder", caustic_cloud),
    1207: ("pathfinder", poison_spray), 1208: ("pathfinder", trailblazer), 1209: ("pathfinder", plague_arrow),
    1210: ("pathfinder", hail_of_vials), 1211: ("pathfinder", virulence), 1212: ("pathfinder", rain_of_toxic_arrows),
}
