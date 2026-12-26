"""Pixel art for the ability tickets in the ability shop.

    python Tools/card_art/gen_ability_icons.py

Writes Assets/Menu/Ability<Luck|Size|Speed>.png, 64x96: gold-rimmed gems, so
they can't be mistaken for the rectangular scratch cards. Each carries the same
sign as its foil pattern (Shaders/scratch_cover.gdshader).

Needs Pillow (pip install pillow).
"""

import os

import gen_card_art as art

OUT = os.path.join(art.ROOT, "Assets", "Menu")
C = (32, 48)


def gem(inset):
    """Tall hexagon, `inset` px smaller on every side."""
    x0, x1, y0, y1 = 3 + inset, 61 - inset, 3 + inset, 93 - inset
    return [(32, y0), (x1, y0 + 20), (x1, y1 - 20), (32, y1), (x0, y1 - 20), (x0, y0 + 20)]


def clover():
    def on(x, y):
        dx, dy = x + 0.5 - C[0], y + 0.5 - C[1] + 4
        leaf = (abs(dx) - 9) ** 2 + (abs(dy) - 9) ** 2 <= 64 and min(abs(dx), abs(dy)) > 1.5
        core = abs(dx) < 4 and abs(dy) < 4
        stem = 0 < dy < 25 and abs(dx - dy * 0.3) < 1.8
        return leaf or core or stem
    return art.mask_from(on, (12, 24, 52, 72))


def rings():
    def on(x, y):
        r = ((x + 0.5 - C[0]) ** 2 + (y + 0.5 - C[1]) ** 2) ** 0.5
        return r <= 4 or 7.5 <= r <= 11 or 15 <= r <= 19
    return art.mask_from(on, (12, 28, 52, 68))


def chevrons():
    def on(x, y):
        dy = abs(y + 0.5 - C[1])
        along = x + 0.5 + dy * 0.8
        return dy <= 16 and (28 <= along <= 36 or 42 <= along <= 50)
    return art.mask_from(on, (8, 28, 56, 68))


def draw(name, theme, sign):
    darkest, dark, mid, light, pale = theme
    cv = art.Canvas(64, 96)
    g = art.GOLD
    art.shade_mask(cv, art.poly_mask(gem(0)), *C, g["dark"], g["mid"], g["light"], g["hi"])
    body = art.poly_mask(gem(5))
    for (x, y) in body:  # facets: each side of the gem catches the light differently
        dx, dy = x + 0.5 - C[0], y + 0.5 - C[1]
        steep = abs(dy) > abs(dx) * 0.7 + 18
        if steep:
            c = light if dy < 0 and dx < 0 else mid if dy < 0 or dx < 0 else darkest
        else:
            c = mid if dx < 0 else dark
        cv.set(x, y, c)
    cv.mask_fill(art.edge_of(body), art.INK)
    art.shade_mask(cv, sign, *C, light, pale, art.WHITE)
    art.sparkle(cv, 15, 22, 3)
    art.sparkle(cv, 50, 76, 2)
    cv.img.save(os.path.join(OUT, "Ability%s.png" % name))


if __name__ == "__main__":
    draw("Luck", art.THEMES["Easy"][0], clover())
    draw("Size", art.THEMES["Medium"][0], rings())
    draw("Speed", art.THEMES["Square"][0], chevrons())
