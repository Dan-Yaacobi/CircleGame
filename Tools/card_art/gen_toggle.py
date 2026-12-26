"""Pixel art for the menu's on/off switch.

    python Tools/card_art/gen_toggle.py

Writes Assets/Menu/Toggle<On|Off>.png: 22x12 art px, saved at 2x because
Godot draws a CheckButton's icon at its own size.

Needs Pillow (pip install pillow).
"""

import os

from PIL import Image

import gen_card_art as art

OUT = os.path.join(art.ROOT, "Assets", "Menu")
W, H = 22, 12
SCALE = 2


def pill(cv, x0, y0, x1, y1, c):
    """A box with its corners cut in two steps."""
    for y in range(y0, y1 + 1):
        edge = min(y - y0, y1 - y)
        cut = 2 if edge == 0 else 1 if edge == 1 else 0
        cv.hline(x0 + cut, x1 - cut, y, c)


def draw(name, track, track_light, knob_x, knob):
    dark, mid, light = knob
    cv = art.Canvas(W, H)
    pill(cv, 0, 0, W - 1, H - 1, art.INK)
    pill(cv, 1, 1, W - 2, H - 2, track)
    cv.hline(3, W - 4, H - 2, track_light)
    pill(cv, knob_x, 0, knob_x + 11, H - 1, art.INK)
    pill(cv, knob_x + 1, 1, knob_x + 10, H - 2, dark)
    pill(cv, knob_x + 1, 1, knob_x + 9, H - 3, mid)
    cv.hline(knob_x + 3, knob_x + 6, 2, light)
    cv.rect(knob_x + 2, 3, knob_x + 2, 5, light)
    cv.img.resize((W * SCALE, H * SCALE), Image.NEAREST).save(os.path.join(OUT, "Toggle%s.png" % name))


if __name__ == "__main__":
    g = art.GOLD
    draw("On", (47, 143, 70), (88, 196, 106), 10, (g["dark"], g["light"], g["hi"]))
    draw("Off", (44, 36, 60), (70, 58, 92), 0, ((84, 78, 100), (150, 144, 166), (214, 210, 226)))
