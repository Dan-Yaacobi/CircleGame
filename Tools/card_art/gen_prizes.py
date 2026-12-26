"""Hand-built pixel art for the symbols under the scratch foil and the pot.

    python Tools/card_art/gen_prizes.py

Writes:
    Assets/Prizes.png      6 frames of 32x32: 7, diamond, skull, cherry, star,
                           coal. The first three are kept as they are in the
                           existing file; only the last three are drawn here.
    Assets/Cards/Pot.png   3 frames of 44x40: empty, some coins, overflowing.

Needs Pillow (pip install pillow).
"""

import math
import os

from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
INK = (30, 18, 28)
S = 32


def hex_(s):
    return tuple(int(s[i:i + 2], 16) for i in (0, 2, 4))


def in_poly(x, y, pts):
    inside = False
    j = len(pts) - 1
    for i in range(len(pts)):
        (xi, yi), (xj, yj) = pts[i], pts[j]
        if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi:
            inside = not inside
        j = i
    return inside


class Canvas:
    def __init__(self, w, h):
        self.w, self.h, self.px = w, h, {}

    def set(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.px[(x, y)] = c

    def poly(self, pts, c):
        for y in range(self.h):
            for x in range(self.w):
                if in_poly(x + 0.5, y + 0.5, pts):
                    self.set(x, y, c)

    def outline(self, c=INK):
        edge = {(x + dx, y + dy) for (x, y) in self.px
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))} - set(self.px)
        for x, y in edge:
            self.set(x, y, c)

    def image(self):
        im = Image.new("RGBA", (self.w, self.h), (0, 0, 0, 0))
        for p, c in self.px.items():
            im.putpixel(p, c + (255,))
        return im


def ball(cv, cx, cy, r, tones):
    """tones: dark, shade, mid, light."""
    for y in range(cv.h):
        for x in range(cv.w):
            dx, dy = x + 0.5 - cx, y + 0.5 - cy
            if dx * dx + dy * dy > r * r:
                continue
            lit = (-dx * 0.6 - dy * 0.8) / r
            cv.set(x, y, tones[0] if lit < -0.62 else tones[1] if lit < -0.2
                   else tones[2] if lit < 0.5 else tones[3])


def cherry():
    red = [hex_("7a0a24"), hex_("b5122d"), hex_("e8233a"), hex_("ff5a5f")]
    cv = Canvas(S, S)
    stem, stem_hi = hex_("4d7a1f"), hex_("86b83a")
    for i in range(60):  # two stems meeting at the top
        t = i / 59
        for x1, y1, bend in ((10, 18, -1.5), (22, 20, 3.0)):
            x = 17 + (x1 - 17) * t + math.sin(t * math.pi) * bend
            y = 5 + (y1 - 5) * t
            cv.set(int(x), int(y), stem_hi)
            cv.set(int(x) + 1, int(y), stem)
    cv.poly([(17, 6), (20, 2.5), (25, 2), (29, 5), (26, 8.5), (21, 9)], hex_("4fae3a"))
    cv.poly([(17, 6), (29, 5), (26, 8.5), (21, 9)], hex_("2f7d2f"))
    ball(cv, 9.5, 21.5, 6.6, red)
    back = dict(cv.px)
    front = Canvas(S, S)
    ball(front, 21.5, 22.5, 6.6, red)
    front.outline()
    back.update(front.px)
    cv.px = back
    for cx, cy in ((9, 21), (21, 22)):  # glints
        for x, y in ((-3, -3), (-2, -3), (-3, -2), (-4, -2)):
            cv.set(cx + x, cy + y, (255, 226, 220))
    cv.outline()
    return cv.image()


def star():
    cv = Canvas(S, S)
    c = (16.0, 17.0)
    tip = [(c[0] + 14 * math.cos(-math.pi / 2 + i * math.tau / 5),
            c[1] + 14 * math.sin(-math.pi / 2 + i * math.tau / 5)) for i in range(5)]
    notch = [(c[0] + 6.8 * math.cos(-math.pi / 2 + (i + 0.5) * math.tau / 5),
              c[1] + 6.8 * math.sin(-math.pi / 2 + (i + 0.5) * math.tau / 5)) for i in range(5)]
    hi, light, mid, dark = hex_("fff3a0"), hex_("ffd93b"), hex_("f7ae1c"), hex_("cc6f12")
    # Two facets per arm, lit from the top-left.
    for i in range(5):
        for side, other in ((notch[i - 1], tip[i]), (notch[i], tip[i])):
            mx = (side[0] + other[0]) / 2 - c[0]
            my = (side[1] + other[1]) / 2 - c[1]
            lit = (-mx * 0.6 - my * 0.8) / math.hypot(mx, my)
            facet = hi if lit > 0.8 else light if lit > 0.1 else mid if lit > -0.6 else dark
            cv.poly([c, side, other], facet)
    for x in range(S):  # close pinholes between facets
        for y in range(S):
            if (x, y) not in cv.px and sum((x + dx, y + dy) in cv.px for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))) >= 3:
                cv.set(x, y, light)
    for x, y in ((14, 9), (14, 10), (13, 11)):
        cv.set(x, y, (255, 255, 255))
    cv.outline()
    return cv.image()


def coal():
    cv = Canvas(S, S)
    body = [(4, 20), (6, 12), (12, 6), (20, 5), (27, 11), (29, 19), (25, 26), (15, 28), (7, 26)]
    cv.poly(body, hex_("3a3d4d"))
    cv.poly([(6, 12), (12, 6), (15, 13), (9, 18)], hex_("6d7289"))
    cv.poly([(12, 6), (20, 5), (21, 11), (15, 13)], hex_("8d93ab"))
    cv.poly([(20, 5), (27, 11), (23, 17), (21, 11)], hex_("565a70"))
    cv.poly([(15, 13), (21, 11), (23, 17), (17, 21), (9, 18)], hex_("4a4d61"))
    cv.poly([(27, 11), (29, 19), (25, 26), (23, 17)], hex_("2c2e3b"))
    cv.poly([(17, 21), (23, 17), (25, 26), (15, 28)], hex_("252631"))
    cv.poly([(4, 20), (9, 18), (17, 21), (15, 28), (7, 26)], hex_("333543"))
    for x, y in ((13, 8), (14, 7), (15, 7), (14, 8), (8, 13), (8, 14)):
        cv.set(x, y, hex_("d5d9ea"))
    cv.outline(hex_("14121c"))
    return cv.image()


def pot(level):
    w, h = 44, 40
    cv = Canvas(w, h)
    cx, rim_y = 22, 15
    gold = [hex_("a8620f"), hex_("f0a81e"), hex_("ffd84a"), hex_("fff3a8")]
    coins = {0: [], 1: [(12, 14), (31, 14), (18, 12), (26, 12), (22, 13)],
             2: [(9, 14), (35, 14), (14, 10), (30, 10), (22, 9), (18, 6), (26, 6), (22, 4),
                 (12, 13), (32, 13), (18, 12), (26, 12)]}[level]
    iron = [hex_("1f2233"), hex_("2f344b"), hex_("4a5170"), hex_("7a83a6")]
    for y in range(rim_y, h - 4):  # belly
        t = (y - rim_y) / (h - 5 - rim_y)
        half = 14.5 + 4.0 * math.sin(min(t * 1.15, 1.0) * math.pi) - 6.0 * max(0.0, t - 0.7) / 0.3
        for x in range(w):
            d = (x + 0.5 - cx) / half
            if abs(d) <= 1:
                cv.set(x, y, iron[3] if -0.72 < d < -0.5 and 0.15 < t < 0.6 else iron[2] if d < -0.25
                       else iron[1] if d < 0.45 else iron[0])
    for fx in (12, 30):  # feet
        for x in range(fx - 2, fx + 3):
            for y in range(h - 5, h - 2):
                cv.set(x, y, iron[0])
    for y in range(rim_y - 1, rim_y + 4):  # rim
        for x in range(4, 40):
            cv.set(x, y, iron[3] if y == rim_y - 1 else iron[2] if x < 26 else iron[1])
    if level == 0:
        for x in range(8, 36):
            cv.set(x, rim_y - 1, hex_("12131e"))
            cv.set(x, rim_y, hex_("12131e"))
    pile = Canvas(w, h)
    for x0, y0 in coins:  # coins lying flat, stacked back to front
        coin = Canvas(w, h)
        for y in range(h):
            for x in range(w):
                d = ((x + 0.5 - x0) / 5.2) ** 2 + ((y + 0.5 - y0) / 3.4) ** 2
                if d <= 1:
                    coin.set(x, y, gold[2] if d < 0.45 else gold[1])
        coin.set(x0 - 2, y0 - 1, gold[3])
        coin.set(x0 - 1, y0 - 1, gold[3])
        coin.outline(gold[0])
        pile.px.update(coin.px)
    for (x, y), c in pile.px.items():
        if y < rim_y + 1:
            cv.set(x, y, c)
    cv.outline()
    return cv.image()


def main():
    path = os.path.join(ROOT, "Assets", "Prizes.png")
    old = Image.open(path).convert("RGBA").crop((0, 0, S * 3, S))
    sheet = Image.new("RGBA", (S * 6, S), (0, 0, 0, 0))
    sheet.paste(old, (0, 0))
    for i, im in enumerate((cherry(), star(), coal())):
        sheet.paste(im, (S * (3 + i), 0))
    sheet.save(path)
    pots = Image.new("RGBA", (44 * 3, 40), (0, 0, 0, 0))
    for i in range(3):
        pots.paste(pot(i), (44 * i, 0))
    pots.save(os.path.join(ROOT, "Assets", "Cards", "Pot.png"))


if __name__ == "__main__":
    main()
