# -*- coding: utf-8 -*-
"""
Wspolne glify ikon czarow (client/make-spell-icons.py, notes/28-czary-profesji.md).

Kazda metoda zwraca sciezke albo slownik czesci {nazwa: sciezka}, zeby ikona mogla
pomalowac czesci roznymi materialami (np. ostrze stal, rekojesc skora). Wspolrzedne
w ukladzie ikony 64x64, y w dol.

Ten plik zmienia tylko sesja glowna. Sesja profesji, ktorej brakuje ksztaltu, rysuje go
u siebie (w client/spell_icons/<profesja>.py) z prymitywow g.poly / g.bez / g.stroke.
"""

import math


def _unit(x0, y0, x1, y1):
    dx, dy = x1 - x0, y1 - y0
    length = math.hypot(dx, dy) or 1.0
    return dx / length, dy / length, length


class Glyphs:
    def __init__(self, g):
        self.g = g

    # ------------------------------------------------------------------ bron

    def sword(self, x0, y0, x1, y1, blade=7.0, grip=11.0, guard=19.0):
        """Miecz od glowicy (x0, y0) do sztychu (x1, y1)."""
        g = self.g
        ux, uy, length = _unit(x0, y0, x1, y1)
        nx, ny = -uy, ux
        gx, gy = x0 + ux * grip, y0 + uy * grip
        hb = blade / 2.0
        tip_len = blade * 1.1
        bx, by = x1 - ux * tip_len, y1 - uy * tip_len
        parts = {
            "blade": g.poly((gx + nx * hb, gy + ny * hb), (bx + nx * hb, by + ny * hb), (x1, y1),
                            (bx - nx * hb, by - ny * hb), (gx - nx * hb, gy - ny * hb)),
            "fuller": g.stroke([(gx + ux * 3, gy + uy * 3), (bx - ux * 2, by - uy * 2)], blade * 0.22),
            "guard": g.stroke([(gx + nx * guard / 2, gy + ny * guard / 2), (gx - nx * guard / 2, gy - ny * guard / 2)], 3.6),
            "grip": g.stroke([(x0 + ux * 2, y0 + uy * 2), (gx, gy)], 3.4, caps=False),
            "pommel": g.circle(x0, y0, 2.8, 20),
        }
        return parts

    def axe(self, x0, y0, x1, y1, size=1.0, side=1, double=False):
        """Topor: drzewce od (x0, y0) do (x1, y1), glownia przy (x1, y1) po stronie side (1/-1)."""
        g = self.g
        ux, uy, length = _unit(x0, y0, x1, y1)
        nx, ny = -uy * side, ux * side
        s = size

        def P(t, n):  # t wzdluz drzewca od czubka (ujemne = w dol), n w bok
            return (x1 + ux * t + nx * n, y1 + uy * t + ny * n)

        def head(sign):
            m = sign
            pts = [P(-3 * s, 0)]
            pts += [(x, y) for x, y in g.bez(P(-3 * s, 0), P(0, 5 * s * m), P(4 * s, 13 * s * m), n=8)][1:]
            pts += g.bez(P(4 * s, 13 * s * m), P(-4 * s, 17 * s * m), P(-17 * s, 15 * s * m), P(-20 * s, 12 * s * m), n=14)[1:]
            pts += g.bez(P(-20 * s, 12 * s * m), P(-15 * s, 6 * s * m), P(-14 * s, 0), n=8)[1:]
            return g.poly(*pts)
        parts = {
            "haft": g.stroke([(x0, y0), P(2 * s, 0)], 3.6 * s),
            "head": head(1) + (head(-1) if double else []),
            "edge": [],
        }
        edge = g.bez(P(4 * s, 13 * s), P(-4 * s, 17 * s), P(-17 * s, 15 * s), P(-20 * s, 12 * s), n=14)
        parts["edge"] = g.stroke(edge, 2.0 * s)
        if double:
            edge2 = g.bez(P(4 * s, -13 * s), P(-4 * s, -17 * s), P(-17 * s, -15 * s), P(-20 * s, -12 * s), n=14)
            parts["edge"] = parts["edge"] + g.stroke(edge2, 2.0 * s)
        return parts

    def hammer(self, x0, y0, x1, y1, head_w=22.0, head_h=12.0):
        """Mlot: trzonek od (x0, y0) do (x1, y1), obuch prostopadle przy (x1, y1)."""
        g = self.g
        ux, uy, length = _unit(x0, y0, x1, y1)
        nx, ny = -uy, ux
        hw, hh = head_w / 2.0, head_h / 2.0
        cx, cy = x1, y1
        corners = [(cx + nx * hw + ux * hh, cy + ny * hw + uy * hh), (cx - nx * hw + ux * hh, cy - ny * hw + uy * hh),
                   (cx - nx * hw - ux * hh, cy - ny * hw - uy * hh), (cx + nx * hw - ux * hh, cy + ny * hw - uy * hh)]
        bands = []
        for k in (-0.62, 0.62):
            bx, by = cx + nx * hw * k, cy + ny * hw * k
            bands += g.stroke([(bx + ux * hh, by + uy * hh), (bx - ux * hh, by - uy * hh)], 1.6, caps=False)
        return {
            "haft": g.stroke([(x0, y0), (cx, cy)], 3.8),
            "head": g.poly(*corners),
            "bands": bands,
        }

    # ------------------------------------------------------------------ obrona

    def heater_shield(self, cx, cy, w, h):
        g = self.g
        hw, top, bottom = w / 2.0, cy - h / 2.0, cy + h / 2.0
        pts = g.bez((cx - hw, top + 2), (cx, top - 3), (cx + hw, top + 2), n=12)
        pts += g.bez((cx + hw, top + 2), (cx + hw, cy + h * 0.15), (cx + hw * 0.55, cy + h * 0.38), (cx, bottom), n=14)[1:]
        pts += g.bez((cx, bottom), (cx - hw * 0.55, cy + h * 0.38), (cx - hw, cy + h * 0.15), (cx - hw, top + 2), n=14)[1:-1]
        return g.poly(*pts)

    def round_shield(self, cx, cy, r):
        g = self.g
        return {"rim": g.ring(cx, cy, r, r - 3.2), "face": g.circle(cx, cy, r - 3.2), "boss": g.circle(cx, cy, r * 0.28)}

    def helm(self, cx, cy, s=1.0):
        """Wielki helm: kopula, szczelina na oczy (dziura), otwory oddechowe."""
        g = self.g
        w, h = 30 * s, 34 * s
        x0, x1, y0, y1 = cx - w / 2, cx + w / 2, cy - h / 2, cy + h / 2
        dome = g.bez((x0, cy), (x0, y0 - 2 * s), (x1, y0 - 2 * s), (x1, cy), n=20)
        body = dome + [(x1, y1 - 3 * s), (cx, y1 + 1 * s), (x0, y1 - 3 * s)]
        slit = g.rect(x0 + 3 * s, cy - 2.2 * s, x1 - 3 * s, cy + 1.6 * s)
        nose = g.rect(cx - 1.6 * s, cy - 2.2 * s, cx + 1.6 * s, cy + 1.6 * s)
        holes = []
        for row in range(2):
            for col in range(3):
                holes += g.circle(cx + 5 * s + col * 3.4 * s, cy + 6 * s + row * 4 * s, 1.0 * s, 10)
        return {"helm": g.poly(*body) + g.hole(slit) + g.hole(holes), "nose": nose,
                "slit": slit, "ridge": g.stroke([(cx, y0 - 0.5 * s), (cx, cy - 2.5 * s)], 2.4 * s)}

    def anvil(self, cx, cy, s=1.0):
        g = self.g
        top = cy - 8 * s
        body = [(cx - 22 * s, top), (cx + 16 * s, top), (cx + 16 * s, top + 6 * s), (cx + 8 * s, top + 9 * s),
                (cx + 6 * s, cy + 8 * s), (cx + 13 * s, cy + 13 * s), (cx - 13 * s, cy + 13 * s),
                (cx - 6 * s, cy + 8 * s), (cx - 8 * s, top + 9 * s)]
        horn = g.bez((cx - 22 * s, top), (cx - 16 * s, top + 7 * s), (cx - 8 * s, top + 9 * s), n=10)
        return g.poly(*(body + list(reversed(horn))[1:-1]))

    # ------------------------------------------------------------------ zywioly

    def flame(self, cx, by, w, h, lean=0.0):
        """Plomien z podstawa w (cx, by) i czubkiem h wyzej (przesunietym o lean)."""
        g = self.g
        hw = w / 2.0
        tip = (cx + lean, by - h)
        right = g.bez((cx, by), (cx + hw * 1.25, by - 1), (cx + hw * 1.1, by - h * 0.42),
                      (cx + hw * 0.35 + lean * 0.4, by - h * 0.62), n=12)
        right += g.bez(right[-1], (cx + hw * 0.55 + lean * 0.7, by - h * 0.8), tip, n=8)[1:]
        left = g.bez(tip, (cx - hw * 0.15 + lean * 0.6, by - h * 0.72), (cx - hw * 0.7 + lean * 0.2, by - h * 0.55), n=8)
        left += g.bez(left[-1], (cx - hw * 1.3, by - h * 0.3), (cx - hw * 1.15, by), (cx, by), n=12)[1:-1]
        return g.poly(*(right + left[1:]))

    def fire(self, cx, by, w, h, lean=0.0):
        """Plomien w trzech warstwach: {outer, middle, core} - kazda inna barwa."""
        return {"outer": self.flame(cx, by, w, h, lean),
                "middle": self.flame(cx + lean * 0.1, by - h * 0.04, w * 0.66, h * 0.7, lean * 0.6),
                "core": self.flame(cx + lean * 0.05, by - h * 0.06, w * 0.34, h * 0.4, lean * 0.3)}

    def fire_layers(self, cx, by, w, h, lean=0.0, outline=True):
        g = self.g
        f = self.fire(cx, by, w, h, lean)
        top, bottom = by - h, by
        return [g.L(f["outer"], g.vgrad([(0, "#b8200a"), (0.5, "#f0500c"), (1, "#ff8a1c")], top, bottom), outline=outline),
                g.L(f["middle"], g.vgrad([(0, "#ff7a14"), (1, "#ffc040")], top + h * 0.3, bottom), outline=False),
                g.L(f["core"], g.vgrad([(0, "#ffd860"), (1, "#fffbe0")], top + h * 0.6, bottom), outline=False, bevel=False)]

    def drop(self, cx, cy, r, h=None):
        """Kropla: okragly dol w (cx, cy), czubek h nad srodkiem."""
        g = self.g
        h = h or r * 2.3
        pts = g.bez((cx, cy - h), (cx + r * 0.35, cy - h * 0.55), (cx + r, cy - r * 0.6), (cx + r, cy), n=12)
        pts += g.arcpts(cx, cy, r, 0, 180, 18)[1:]
        pts += g.bez((cx - r, cy), (cx - r, cy - r * 0.6), (cx - r * 0.35, cy - h * 0.55), (cx, cy - h), n=12)[1:-1]
        return g.poly(*pts)

    def heart(self, cx, cy, s=1.0):
        g = self.g
        pts = g.bez((cx, cy - 7 * s), (cx + 3 * s, cy - 15 * s), (cx + 16 * s, cy - 14 * s), (cx + 15 * s, cy - 3 * s), n=14)
        pts += g.bez((cx + 15 * s, cy - 3 * s), (cx + 14 * s, cy + 5 * s), (cx + 5 * s, cy + 10 * s), (cx, cy + 15 * s), n=14)[1:]
        pts += g.bez((cx, cy + 15 * s), (cx - 5 * s, cy + 10 * s), (cx - 14 * s, cy + 5 * s), (cx - 15 * s, cy - 3 * s), n=14)[1:]
        pts += g.bez((cx - 15 * s, cy - 3 * s), (cx - 16 * s, cy - 14 * s), (cx - 3 * s, cy - 15 * s), (cx, cy - 7 * s), n=14)[1:-1]
        return g.poly(*pts)

    def skull(self, cx, cy, s=1.0):
        """Czaszka z dziurami na oczy i nos; zeby jako szczeliny."""
        g = self.g
        cran = g.ellipse(cx, cy - 4 * s, 15 * s, 14 * s, n=40)
        jaw = g.rrect(cx - 9 * s, cy + 4 * s, cx + 9 * s, cy + 16 * s, 3 * s, n=4)
        cheeks = g.rrect(cx - 13 * s, cy, cx + 13 * s, cy + 8 * s, 4 * s, n=4)
        eyes = g.ellipse(cx - 6 * s, cy - 1 * s, 4.4 * s, 3.8 * s, -12, 20) + g.ellipse(cx + 6 * s, cy - 1 * s, 4.4 * s, 3.8 * s, 12, 20)
        nose = g.poly((cx, cy + 3 * s), (cx + 2.4 * s, cy + 7.5 * s), (cx - 2.4 * s, cy + 7.5 * s))
        teeth = []
        for k in (-4.5, -1.5, 1.5, 4.5):
            teeth += g.rect(cx + k * s - 0.5 * s, cy + 11 * s, cx + k * s + 0.5 * s, cy + 16.5 * s)
        return {"skull": g.path(cran, jaw, cheeks), "holes": g.path(eyes, nose, teeth)}

    def eye(self, cx, cy, w, h):
        g = self.g
        hw, hh = w / 2.0, h / 2.0
        top = g.bez((cx - hw, cy), (cx - hw * 0.4, cy - hh * 1.6), (cx + hw * 0.4, cy - hh * 1.6), (cx + hw, cy), n=16)
        bottom = g.bez((cx + hw, cy), (cx + hw * 0.4, cy + hh * 1.3), (cx - hw * 0.4, cy + hh * 1.3), (cx - hw, cy), n=16)
        return {"white": g.poly(*(top + bottom[1:-1])), "iris": g.circle(cx, cy, hh * 0.95, 28),
                "pupil": g.ellipse(cx, cy, hh * 0.28, hh * 0.8, 0, 20)}

    # ------------------------------------------------------------------ znaki

    def chevron(self, cx, cy, w, h, t):
        """Grot '>' o szerokosci w, wysokosci h, grubosci t (w poziomie)."""
        g = self.g
        return g.poly((cx - w / 2, cy - h / 2), (cx - w / 2 + t, cy - h / 2), (cx + w / 2, cy),
                      (cx - w / 2 + t, cy + h / 2), (cx - w / 2, cy + h / 2), (cx + w / 2 - t, cy))

    def burst(self, cx, cy, ro, ri, n=8, rot=-90.0):
        return self.g.star(cx, cy, ro, ri, n, rot)

    def crack(self, pts, w0=3.0, w1=0.6):
        return self.g.stroke(pts, w0, caps=True, taper=(w0, w1))

    def speed_lines(self, x0, x1, ys, w=1.6):
        g = self.g
        out = []
        for k, y in enumerate(ys):
            out += g.stroke([(x0 + (k % 2) * 4, y), (x1, y)], w, taper=(w * 0.3, w))
        return out

    def chain_link(self, cx, cy, rx, ry, t, rot=0.0):
        g = self.g
        return g.ellipse(cx, cy, rx, ry, rot, 32) + g.hole(g.ellipse(cx, cy, rx - t, ry - t, rot, 32))

    def horn(self, pts, w0, w1):
        """Rog: zakrzywiona, zwezajaca sie rura przez punkty pts (od ustnika do czary)."""
        return self.g.stroke(pts, w0, caps=True, taper=(w0, w1))

    def sound_waves(self, cx, cy, radii, a0=-40, a1=40, w=2.2):
        g = self.g
        out = []
        for r in radii:
            out += g.arc(cx, cy, r, a0, a1, w, 16)
        return out

    def totem(self, cx, top, w, h, faces=3):
        """Slup totemu z rzezbionymi twarzami: {pole, eyes, mouths}."""
        g = self.g
        hw = w / 2.0
        seg = h / float(faces)
        pole, eyes, mouths = [], [], []
        for k in range(faces):
            y0 = top + k * seg
            y1 = y0 + seg
            pole += g.rrect(cx - hw - (1.5 if k == 0 else 0), y0 + 0.6, cx + hw + (1.5 if k == 0 else 0), y1 - 0.6, 2.2, 3)
            ey = y0 + seg * 0.36
            eyes += g.poly((cx - hw * 0.72, ey - 1.6), (cx - hw * 0.12, ey), (cx - hw * 0.72, ey + 1.6))
            eyes += g.poly((cx + hw * 0.72, ey - 1.6), (cx + hw * 0.12, ey), (cx + hw * 0.72, ey + 1.6))
            mouths += g.rrect(cx - hw * 0.5, y0 + seg * 0.62, cx + hw * 0.5, y0 + seg * 0.8, 1.0, 2)
        return {"pole": pole, "eyes": eyes, "mouths": mouths}

    def mountain(self, cx, by, w, h, crater=0.0):
        g = self.g
        hw = w / 2.0
        cw = crater / 2.0
        return g.poly((cx - hw, by), (cx - cw - 2, by - h + 2), (cx - cw, by - h), (cx + cw, by - h),
                      (cx + cw + 2, by - h + 2), (cx + hw, by))

    def ember(self, cx, cy, r):
        return self.g.star(cx, cy, r, r * 0.42, 4, -90 + (cx * 7 + cy * 3) % 45)
