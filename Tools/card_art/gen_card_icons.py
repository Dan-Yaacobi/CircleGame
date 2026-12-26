"""The shop's card icons for every difficulty and shape.

    uv run --with pillow python Tools/card_art/gen_card_icons.py

Assets/Menu/Card<Easy|Medium|Hard>.png are the round cards. This swaps their
scratch window for another shape and writes Card<Difficulty><Shape>.png.

Needs Pillow (pip install pillow).
"""

import math
import os

from PIL import Image

import gen_card_art as art

OUT = os.path.join(art.ROOT, "Assets", "Menu")
INK = (16, 12, 20)
PALE, MID, DARK = (208, 208, 212), (178, 178, 180), (78, 78, 82)

# Per difficulty: the round window to paint over (center x, y, radius), with
# what color, the color of its shadow, and the radius of the shape drawn in its place.
WINDOWS = {
    "Easy": ((32, 48, 17.5), (62, 213, 83), (19, 129, 68), 19),
    "Medium": ((31.5, 45, 21), (253, 210, 53), (151, 55, 0), 21),
    "Hard": ((32, 46, 14.5), (28, 28, 52), None, 14),
}


def points(shape, cx, cy, r):
    if shape == "Square":
        h = r * 0.8
        return [(cx - h, cy - h), (cx + h, cy - h), (cx + h, cy + h), (cx - h, cy + h)]
    if shape == "Star":
        return [(cx + math.sin(i * math.pi / 5) * (r if i % 2 == 0 else r * 0.52),
                 cy + r * 0.08 - math.cos(i * math.pi / 5) * (r if i % 2 == 0 else r * 0.52)) for i in range(10)]
    heart = []
    for i in range(60):
        t = i / 60 * math.tau
        x = 16 * math.sin(t) ** 3
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        heart.append((cx + x / 17 * r, cy - (y + 2.5) / 17 * r))
    return heart


def draw(difficulty, shape):
    (wx, wy, wr), fill, shadow, r = WINDOWS[difficulty]
    cv = art.Canvas(64, 96)
    cv.img = Image.open(os.path.join(OUT, "Card%s.png" % difficulty)).convert("RGBA")
    cv.px = cv.img.load()
    cv.mask_fill(art.circle_mask(wx, wy, wr), fill)
    if shadow:  # what is left of the round window's shadow
        for (x, y) in art.circle_mask(wx, wy, wr + 4):
            if max(abs(a - b) for a, b in zip(cv.get(x, y), shadow)) < 12:
                cv.set(x, y, fill)
    mask = art.poly_mask(points(shape, wx, wy, r))
    for (x, y) in mask:  # shaded on the right and at the bottom, like the round windows
        shaded = (x + 2, y) not in mask or (x, y + 2) not in mask
        cv.set(x, y, DARK if shaded else MID)
    glint = art.circle_mask(wx - r * 0.3, wy - r * 0.25, r * 0.2)
    cv.mask_fill(glint & mask, art.WHITE)
    cv.mask_fill(art.outline_of(mask), INK)
    cv.img.save(os.path.join(OUT, "Card%s%s.png" % (difficulty, shape)))


if __name__ == "__main__":
    for difficulty in WINDOWS:
        for shape in ("Square", "Heart", "Star"):
            draw(difficulty, shape)
