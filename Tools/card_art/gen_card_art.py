"""Hand-built pixel art for the portrait scratch-card screen.

Draws every card-screen asset procedurally, pixel by pixel, so the look can
be tweaked and regenerated in one go:

    python Tools/card_art/gen_card_art.py

Writes into Assets/Cards/:
    Frame<Theme>.png    270x480 card art (shown at 4x = 1080x1920)
    Under<Theme>.png    1280x1280 bland print that sits under the scratch cover
    Lights<A|B>.png     270x480 lit marquee bulbs, swapped to make them chase
    Socket*.png         slots on the card that fill with found prizes
    Ticket*.png         ticket-stub button

The layout constants below are mirrored in Scripts/card_frame.gd (as screen
px = art px * 4). Change both together.

Needs Pillow (pip install pillow).
"""

import math
import os
import random

from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "Assets", "Cards")

W, H = 270, 480  # art px; x4 on screen

# --- Layout (art px) -------------------------------------------------------
CARD = (2, 2, 267, 477)  # outer card rect (inclusive)
CARD_RADIUS = 10
BAND = 9  # marquee border band width
TRIM = 3  # gold trim inside the band
INNER = CARD[0] + 1 + BAND + TRIM  # first interior px (15)

BANNER = (34, 18, 236, 50)  # title ribbon (x0, y0, x1, y1)
EMBLEM_C = (135, 79)  # emblem center
EMBLEM_R = 22
PLAQUE = (62, 106, 208, 122)  # "WIN UP TO" plaque
PANEL = (22, 128, 248, 208)  # how-to-play panel
STRIP = (18, 211, 252, 221)  # "SCRATCH HERE" strip
WINDOW = (18, 224, 252, 444)  # scratch window (outer edge of its frame)
FOOTER = (18, 447, 252, 463)  # barcode + balance

# --- Palette ---------------------------------------------------------------
INK = (18, 12, 24)
CORNER_BG = (18, 12, 24)
GOLD = {
    "out": (58, 32, 8),
    "dark": (138, 90, 20),
    "mid": (216, 160, 48),
    "light": (248, 216, 96),
    "hi": (255, 244, 176),
}
CREAM = {
    "base": (244, 236, 216),
    "shade": (232, 220, 192),
    "deep": (214, 198, 164),
    "ink": (90, 70, 48),
}
WHITE = (255, 255, 255)

THEMES = {
    # name: (darkest, dark, mid, light, pale), emblem
    "Easy": ([(14, 40, 22), (29, 74, 42), (47, 143, 70), (88, 196, 106), (178, 236, 160)], "clover"),
    "Square": ([(14, 28, 60), (24, 58, 107), (47, 111, 208), (90, 166, 240), (178, 222, 255)], "diamond"),
    "Medium": ([(54, 22, 8), (107, 47, 16), (208, 102, 28), (245, 154, 42), (255, 214, 128)], "seven"),
    "Heart": ([(52, 8, 26), (94, 16, 40), (201, 40, 77), (240, 90, 122), (255, 186, 200)], "heart"),
    "Star": ([(32, 12, 56), (58, 22, 96), (122, 47, 192), (176, 96, 240), (228, 190, 255)], "star"),
    "Hard": ([(20, 6, 10), (40, 10, 18), (106, 16, 32), (168, 32, 58), (232, 120, 128)], "skull"),
    "Tutorial": ([(8, 36, 42), (15, 64, 72), (31, 138, 144), (60, 196, 192), (170, 240, 232)], "coin"),
}

BAYER4 = [
    [0, 8, 2, 10],
    [12, 4, 14, 6],
    [3, 11, 1, 9],
    [15, 7, 13, 5],
]


def dither(x, y, t):
    """True if a pixel at (x, y) should take the 'next' colour at mix t (0..1)."""
    return t * 16.0 > BAYER4[y % 4][x % 4] + 0.5


class Canvas:
    def __init__(self, w, h, fill=(0, 0, 0, 0)):
        self.w, self.h = w, h
        self.img = Image.new("RGBA", (w, h), fill)
        self.px = self.img.load()

    def set(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.px[x, y] = c if len(c) == 4 else c + (255,)

    def get(self, x, y):
        return self.px[x, y]

    def rect(self, x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.set(x, y, c)

    def hline(self, x0, x1, y, c):
        for x in range(x0, x1 + 1):
            self.set(x, y, c)

    def vline(self, x, y0, y1, c):
        for y in range(y0, y1 + 1):
            self.set(x, y, c)

    def frame(self, x0, y0, x1, y1, c):
        self.hline(x0, x1, y0, c)
        self.hline(x0, x1, y1, c)
        self.vline(x0, y0, y1, c)
        self.vline(x1, y0, y1, c)

    def mask_fill(self, mask, c):
        for (x, y) in mask:
            self.set(x, y, c)

    def save(self, name, scale=1):
        img = self.img
        if scale != 1:
            img = img.resize((self.w * scale, self.h * scale), Image.NEAREST)
        img.save(os.path.join(OUT, name))


# --- Shape masks -----------------------------------------------------------

def in_round_rect(x, y, r):
    x0, y0, x1, y1 = r[0], r[1], r[2], r[3]
    rad = r[4] if len(r) > 4 else 0
    if x < x0 or x > x1 or y < y0 or y > y1:
        return False
    cx = min(max(x, x0 + rad), x1 - rad)
    cy = min(max(y, y0 + rad), y1 - rad)
    return (x - cx) ** 2 + (y - cy) ** 2 <= rad * rad + rad * 0.8


def mask_from(fn, bounds):
    x0, y0, x1, y1 = bounds
    return {(x, y) for y in range(y0, y1 + 1) for x in range(x0, x1 + 1) if fn(x, y)}


def outline_of(mask):
    """Pixels just outside a mask (4-neighbour)."""
    out = set()
    for (x, y) in mask:
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            p = (x + dx, y + dy)
            if p not in mask:
                out.add(p)
    return out


def edge_of(mask):
    """Mask pixels touching the outside (4-neighbour)."""
    return {(x, y) for (x, y) in mask
            if any((x + dx, y + dy) not in mask for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))}


def point_in_poly(x, y, pts):
    inside = False
    j = len(pts) - 1
    for i in range(len(pts)):
        xi, yi = pts[i]
        xj, yj = pts[j]
        if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi:
            inside = not inside
        j = i
    return inside


def poly_mask(pts):
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    b = (int(min(xs)) - 1, int(min(ys)) - 1, int(max(xs)) + 1, int(max(ys)) + 1)
    return mask_from(lambda x, y: point_in_poly(x + 0.5, y + 0.5, pts), b)


def circle_mask(cx, cy, r):
    b = (int(cx - r) - 1, int(cy - r) - 1, int(cx + r) + 1, int(cy + r) + 1)
    return mask_from(lambda x, y: (x + 0.5 - cx) ** 2 + (y + 0.5 - cy) ** 2 <= r * r, b)


def shade_mask(cv, mask, cx, cy, dark, mid, light, hi=None, outline=INK):
    """Fills a mask with simple top-left lighting, then outlines it."""
    edge = edge_of(mask)
    ys = [p[1] for p in mask]
    xs = [p[0] for p in mask]
    span = max(max(xs) - min(xs), max(ys) - min(ys), 1)
    for (x, y) in mask:
        t = ((x - cx) + (y - cy)) / span  # -1 (top-left) .. 1 (bottom-right)
        if t < -0.28:
            c = light
        elif t > 0.3:
            c = dark
        elif t > 0.18 and dither(x, y, (t - 0.18) / 0.12):
            c = dark
        else:
            c = mid
        cv.set(x, y, c)
    # inner rim light on the top-left edge, shadow on the bottom-right
    for (x, y) in edge:
        if (x - cx) + (y - cy) < 0:
            cv.set(x, y, hi or light)
        else:
            cv.set(x, y, dark)
    if outline:
        cv.mask_fill(outline_of(mask), outline)


def sparkle(cv, x, y, size, c=WHITE, core=WHITE):
    """4-point twinkle."""
    for i in range(1, size + 1):
        a = c if i < size else GOLD["light"]
        cv.set(x + i, y, a)
        cv.set(x - i, y, a)
        cv.set(x, y + i, a)
        cv.set(x, y - i, a)
    if size >= 3:
        for dx, dy in ((1, 1), (-1, 1), (1, -1), (-1, -1)):
            cv.set(x + dx, y + dy, GOLD["hi"])
    cv.set(x, y, core)


# --- Tiny 3x5 font for the card's small print -------------------------------

FONT3 = {
    "A": ["010", "101", "111", "101", "101"], "B": ["110", "101", "110", "101", "110"],
    "C": ["011", "100", "100", "100", "011"], "D": ["110", "101", "101", "101", "110"],
    "E": ["111", "100", "110", "100", "111"], "F": ["111", "100", "110", "100", "100"],
    "G": ["011", "100", "101", "101", "011"], "H": ["101", "101", "111", "101", "101"],
    "I": ["111", "010", "010", "010", "111"], "J": ["001", "001", "001", "101", "010"],
    "K": ["101", "101", "110", "101", "101"], "L": ["100", "100", "100", "100", "111"],
    "M": ["101", "111", "111", "101", "101"], "N": ["110", "101", "101", "101", "101"],
    "O": ["010", "101", "101", "101", "010"], "P": ["110", "101", "110", "100", "100"],
    "Q": ["010", "101", "101", "110", "011"], "R": ["110", "101", "110", "101", "101"],
    "S": ["011", "100", "010", "001", "110"], "T": ["111", "010", "010", "010", "010"],
    "U": ["101", "101", "101", "101", "111"], "V": ["101", "101", "101", "101", "010"],
    "W": ["101", "101", "111", "111", "101"], "X": ["101", "101", "010", "101", "101"],
    "Y": ["101", "101", "010", "010", "010"], "Z": ["111", "001", "010", "100", "111"],
    "0": ["111", "101", "101", "101", "111"], "1": ["010", "110", "010", "010", "111"],
    "2": ["110", "001", "010", "100", "111"], "3": ["110", "001", "010", "001", "110"],
    "4": ["101", "101", "111", "001", "001"], "5": ["111", "100", "110", "001", "110"],
    "6": ["011", "100", "111", "101", "111"], "7": ["111", "001", "010", "010", "010"],
    "8": ["111", "101", "111", "101", "111"], "9": ["111", "101", "111", "001", "110"],
    ".": ["000", "000", "000", "000", "010"], "-": ["000", "000", "111", "000", "000"],
    "!": ["010", "010", "010", "000", "010"], "$": ["011", "110", "010", "011", "110"],
    "*": ["000", "101", "010", "101", "000"], " ": ["000", "000", "000", "000", "000"],
    "#": ["101", "111", "101", "111", "101"], ":": ["000", "010", "000", "010", "000"],
}


def text_width(s):
    return len(s) * 4 - 1


def text(cv, x, y, s, c):
    for ch in s.upper():
        g = FONT3.get(ch, FONT3[" "])
        for gy, row in enumerate(g):
            for gx, bit in enumerate(row):
                if bit == "1":
                    cv.set(x + gx, y + gy, c)
        x += 4


def text_center(cv, cx, y, s, c, shadow=None):
    x = cx - text_width(s) // 2
    if shadow:
        text(cv, x + 1, y + 1, s, shadow)
    text(cv, x, y, s, c)


# --- Emblems ---------------------------------------------------------------

def emblem_mask(kind, cx, cy, r):
    if kind == "star":
        pts = []
        for i in range(10):
            a = -math.pi / 2 + i * math.pi / 5
            rr = r if i % 2 == 0 else r * 0.45
            pts.append((cx + math.cos(a) * rr, cy + 2 + math.sin(a) * rr))
        return poly_mask(pts)
    if kind == "heart":
        def f(x, y):
            u = (x + 0.5 - cx) / (r * 0.95)
            v = -(y + 0.5 - cy - r * 0.1) / (r * 0.95)
            return (u * u + v * v - 1) ** 3 - u * u * v * v * v <= 0
        return mask_from(f, (cx - r - 2, cy - r - 2, cx + r + 2, cy + r + 2))
    if kind == "diamond":
        pts = [(cx - r * 0.55, cy - r * 0.55), (cx + r * 0.55, cy - r * 0.55),
               (cx + r * 0.95, cy - r * 0.15), (cx, cy + r * 0.95), (cx - r * 0.95, cy - r * 0.15)]
        return poly_mask(pts)
    if kind == "seven":
        s = r / 22.0
        pts = [(-15, -20), (16, -20), (16, -12), (2, 21), (-9, 21), (5, -11), (-15, -11)]
        return poly_mask([(cx + px * s, cy + py * s) for px, py in pts])
    if kind == "clover":
        m = set()
        rr = r * 0.42
        for dx, dy in ((0, -1), (1, 0), (0, 1), (-1, 0)):
            m |= circle_mask(cx + dx * rr * 0.95, cy - 2 + dy * rr * 0.95, rr)
        m |= poly_mask([(cx - 1, cy), (cx + 2, cy), (cx + r * 0.6, cy + r), (cx + r * 0.6 - 4, cy + r + 1)])
        return m
    if kind == "skull":
        m = circle_mask(cx, cy - r * 0.15, r * 0.82)
        m |= mask_from(lambda x, y: True, (int(cx - r * 0.5), int(cy + r * 0.3), int(cx + r * 0.5), int(cy + r * 0.85)))
        return m
    # coin
    return circle_mask(cx, cy, r * 0.9)


def draw_emblem(cv, kind, cx, cy, r, theme):
    darkest, dark, mid, light, pale = theme
    m = emblem_mask(kind, cx, cy, r)
    if kind in ("seven",):
        shade_mask(cv, m, cx, cy, (150, 10, 24), (222, 30, 40), (255, 96, 80), (255, 200, 160))
        # gold inline
        for (x, y) in edge_of(m):
            cv.set(x, y, GOLD["light"] if (x - cx) + (y - cy) < 0 else GOLD["dark"])
    elif kind == "diamond":
        shade_mask(cv, m, cx, cy, (40, 120, 200), (90, 190, 250), (170, 235, 255), WHITE)
        # facet lines
        for i in range(-int(r * 0.55), int(r * 0.55) + 1):
            cv.set(cx + i, int(cy - r * 0.15), (60, 150, 220))
        for t in range(0, int(r * 0.95)):
            cv.set(int(cx - r * 0.3 + t * 0.3), int(cy - r * 0.15) + t, (60, 150, 220))
            cv.set(int(cx + r * 0.3 - t * 0.3), int(cy - r * 0.15) + t, (60, 150, 220))
    elif kind == "clover":
        greens = ((20, 110, 40), (50, 170, 70), (120, 225, 110), (200, 255, 170))
        stem = poly_mask([(cx - 1, cy), (cx + 2, cy), (cx + r * 0.55, cy + r * 0.95), (cx + r * 0.55 - 3, cy + r * 0.95)])
        shade_mask(cv, stem, cx, cy, *greens)
        # four heart-shaped leaves, each outlined on its own so they read apart
        for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            d = (sx / math.sqrt(2), sy / math.sqrt(2))
            p = (-d[1], d[0])
            leaf = set()
            for side in (-1, 1):
                lx = cx + d[0] * r * 0.52 + p[0] * side * r * 0.2
                ly = cy + d[1] * r * 0.52 + p[1] * side * r * 0.2
                leaf |= circle_mask(lx, ly, r * 0.3)
            leaf |= poly_mask([(cx, cy), (cx + d[0] * r * 0.5 + p[0] * r * 0.42, cy + d[1] * r * 0.5 + p[1] * r * 0.42),
                               (cx + d[0] * r * 0.5 - p[0] * r * 0.42, cy + d[1] * r * 0.5 - p[1] * r * 0.42)])
            shade_mask(cv, leaf, cx + d[0] * r * 0.5, cy + d[1] * r * 0.5, *greens)
        cv.set(cx, cy, greens[0])
    elif kind == "heart":
        shade_mask(cv, m, cx, cy, (160, 10, 40), (230, 40, 80), (255, 110, 140), (255, 210, 220))
    elif kind == "star":
        shade_mask(cv, m, cx, cy, GOLD["dark"], GOLD["mid"], GOLD["light"], GOLD["hi"])
    elif kind == "skull":
        shade_mask(cv, m, cx, cy, (170, 160, 150), (226, 220, 206), (250, 246, 236), WHITE)
        for ex in (-1, 1):
            cv.mask_fill(circle_mask(cx + ex * r * 0.36, cy - r * 0.12, r * 0.22), INK)
        cv.mask_fill(poly_mask([(cx, cy + r * 0.15), (cx - 3, cy + r * 0.38), (cx + 3, cy + r * 0.38)]), INK)
        for tx in range(-2, 3):
            cv.vline(int(cx + tx * r * 0.2), int(cy + r * 0.55), int(cy + r * 0.85), (120, 110, 100))
    else:  # coin
        shade_mask(cv, m, cx, cy, GOLD["dark"], GOLD["mid"], GOLD["light"], GOLD["hi"])
        inner = circle_mask(cx, cy, r * 0.68)
        for (x, y) in edge_of(inner):
            cv.set(x, y, GOLD["dark"] if (x - cx) + (y - cy) < 0 else GOLD["hi"])
        # big embossed $
        glyph = ["...#...", ".#####.", "##.#...", "##.#...", ".#####.",
                 "...#.##", "...#.##", ".#####.", "...#..."]
        s = 2
        gx0 = cx - len(glyph[0]) * s // 2
        gy0 = cy - len(glyph) * s // 2
        for gy, row in enumerate(glyph):
            for gx, bit in enumerate(row):
                if bit == "#":
                    x, y = gx0 + gx * s, gy0 + gy * s
                    cv.rect(x + 1, y + 1, x + s, y + s, GOLD["hi"])
                    cv.rect(x, y, x + s - 1, y + s - 1, GOLD["dark"])


# --- The card --------------------------------------------------------------

def draw_card(name, theme, emblem):
    darkest, dark, mid, light, pale = theme
    cv = Canvas(W, H, CORNER_BG + (255,))
    rnd = random.Random(name)

    card = (CARD[0], CARD[1], CARD[2], CARD[3], CARD_RADIUS)
    band_in = (CARD[0] + 1 + BAND, CARD[1] + 1 + BAND, CARD[2] - 1 - BAND, CARD[3] - 1 - BAND, max(CARD_RADIUS - BAND, 2))
    inner = (INNER, INNER, W - 1 - INNER, H - 1 - INNER, 2)

    # 1) Border band with a subtle diagonal stripe
    for y in range(H):
        for x in range(W):
            if in_round_rect(x, y, card) and not in_round_rect(x, y, band_in):
                c = dark if ((x + y) // 3) % 2 == 0 else darkest
                cv.set(x, y, c)
    for (x, y) in outline_of(mask_from(lambda x, y: in_round_rect(x, y, card), (0, 0, W - 1, H - 1))):
        cv.set(x, y, INK)

    # 2) Gold trim
    trim_in = (band_in[0] + TRIM, band_in[1] + TRIM, band_in[2] - TRIM, band_in[3] - TRIM, 2)
    for y in range(H):
        for x in range(W):
            if in_round_rect(x, y, band_in) and not in_round_rect(x, y, trim_in):
                d = min(x - band_in[0], y - band_in[1], band_in[2] - x, band_in[3] - y)
                c = [GOLD["light"], GOLD["mid"], GOLD["dark"]][min(d, 2)]
                if d == 0 and (x == band_in[2] or y == band_in[3]):
                    c = GOLD["dark"]
                cv.set(x, y, c)

    # 3) Interior base
    cv.rect(inner[0], inner[1], inner[2], inner[3], mid)

    # 4) Sunburst over the top half, fading into the theme dark toward the edges
    sx, sy = EMBLEM_C[0], EMBLEM_C[1] - 4
    rays = 28
    top_end = STRIP[1]
    for y in range(inner[1], top_end):
        for x in range(inner[0], inner[2] + 1):
            a = math.atan2(y - sy, x - sx)
            ray = int((a + math.pi) / (2 * math.pi) * rays) % 2
            c = light if ray == 0 else mid
            d = math.hypot(x - sx, (y - sy) * 1.15)
            t = (d - 70) / 90.0
            if t > 0 and dither(x, y, min(t, 1.0)):
                c = mid if c == light else dark
            t2 = (d - 120) / 80.0
            if t2 > 0 and dither(x, y, min(t2, 1.0)):
                c = dark
            # warm glow core behind the emblem
            if d < 34:
                c = pale if d < 26 or dither(x, y, (34 - d) / 8.0) else c
            cv.set(x, y, c)

    # 5) Lower half (behind the scratch window) is calm: theme dark with a fine weave
    for y in range(top_end, inner[3] + 1):
        for x in range(inner[0], inner[2] + 1):
            c = dark if (x % 4 == 0 and y % 4 == 0) or ((x + 2) % 4 == 0 and (y + 2) % 4 == 0) else darkest
            cv.set(x, y, c)

    # 6) Sparkles scattered over the burst (kept off the banner and emblem)
    placed = 0
    tries = 0
    while placed < 16 and tries < 500:
        tries += 1
        x = rnd.randint(inner[0] + 4, inner[2] - 4)
        y = rnd.randint(inner[1] + 3, PANEL[1] - 4)
        if BANNER[0] - 6 <= x <= BANNER[2] + 6 and BANNER[1] - 4 <= y <= BANNER[3] + 6:
            continue
        if math.hypot(x - EMBLEM_C[0], y - EMBLEM_C[1]) < EMBLEM_R + 10:
            continue
        if PLAQUE[0] - 4 <= x <= PLAQUE[2] + 4 and PLAQUE[1] - 4 <= y:
            continue
        sparkle(cv, x, y, rnd.choice((2, 2, 3, 4)))
        placed += 1

    # 7) Emblem with a gold ring halo
    ring = circle_mask(EMBLEM_C[0], EMBLEM_C[1], EMBLEM_R + 5)
    ring_in = circle_mask(EMBLEM_C[0], EMBLEM_C[1], EMBLEM_R + 2)
    for (x, y) in ring - ring_in:
        a = math.atan2(y - EMBLEM_C[1], x - EMBLEM_C[0])
        cv.set(x, y, GOLD["light"] if math.sin(a * 12) > 0 else GOLD["mid"])
    cv.mask_fill(outline_of(ring), INK)
    cv.mask_fill(edge_of(ring_in), GOLD["dark"])
    cv.mask_fill(ring_in - edge_of(ring_in), darkest)
    disc = circle_mask(EMBLEM_C[0], EMBLEM_C[1], EMBLEM_R + 1)
    for (x, y) in disc:
        d = math.hypot(x - EMBLEM_C[0] + 4, y - EMBLEM_C[1] + 4)
        cv.set(x, y, dark if d > EMBLEM_R * 0.9 and dither(x, y, 0.6) else mid)
    draw_emblem(cv, emblem, EMBLEM_C[0], EMBLEM_C[1], EMBLEM_R - 3, theme)
    # little studs around the ring
    for i in range(12):
        a = i / 12 * 2 * math.pi
        x = int(round(EMBLEM_C[0] + math.cos(a) * (EMBLEM_R + 3.5)))
        y = int(round(EMBLEM_C[1] + math.sin(a) * (EMBLEM_R + 3.5)))
        cv.set(x, y, GOLD["hi"])

    # 8) Title ribbon: tails tucked behind, gold-edged main band
    bx0, by0, bx1, by1 = BANNER
    for side in (-1, 1):
        tx = bx0 - 12 if side < 0 else bx1 - 6
        tail = poly_mask([(tx, by0 + 8), (tx + 18, by0 + 8), (tx + 18, by1 + 7), (tx, by1 + 7),
                          (tx + (7 if side < 0 else 11), by0 + 8 + (by1 - by0) // 2 + 3)])
        shade_mask(cv, tail, tx + 9, by0 + 20, darkest, dark, mid)
    fold_l = poly_mask([(bx0 + 2, by1), (bx0 + 8, by1), (bx0 + 8, by1 + 6)])
    fold_r = poly_mask([(bx1 - 8, by1), (bx1 - 2, by1), (bx1 - 8, by1 + 6)])
    cv.mask_fill(fold_l | fold_r, darkest)
    ribbon = mask_from(lambda x, y: True, (bx0, by0, bx1, by1))
    for (x, y) in ribbon:
        v = (y - by0) / (by1 - by0)
        c = mid if v < 0.45 else dark
        if 0.38 < v < 0.52 and dither(x, y, (v - 0.38) / 0.14):
            c = dark
        cv.set(x, y, c)
    for x in range(bx0, bx1 + 1):
        cv.set(x, by0, GOLD["hi"])
        cv.set(x, by0 + 1, GOLD["light"])
        cv.set(x, by0 + 2, GOLD["mid"])
        cv.set(x, by1 - 2, GOLD["mid"])
        cv.set(x, by1 - 1, GOLD["dark"])
        cv.set(x, by1, GOLD["dark"])
    for y in range(by0, by1 + 1):
        for x in (bx0, bx0 + 1, bx1 - 1, bx1):
            cv.set(x, y, GOLD["mid"] if x in (bx0 + 1, bx1 - 1) else GOLD["dark"])
    cv.mask_fill(outline_of(ribbon), INK)
    # rivets along the ribbon
    for x in range(bx0 + 6, bx1 - 3, 10):
        cv.set(x, by0 + 4, GOLD["light"])
        cv.set(x, by1 - 4, GOLD["mid"])

    # 9) "WIN UP TO" plaque (text is a Label on top)
    px0, py0, px1, py1 = PLAQUE
    plaque = mask_from(lambda x, y: in_round_rect(x, y, (px0, py0, px1, py1, 4)), (px0, py0, px1, py1))
    for (x, y) in plaque:
        v = (y - py0) / (py1 - py0)
        cv.set(x, y, GOLD["light"] if v < 0.35 else GOLD["mid"])
    for (x, y) in edge_of(plaque):
        cv.set(x, y, GOLD["hi"] if y < (py0 + py1) / 2 else GOLD["dark"])
    cv.mask_fill(outline_of(plaque), INK)
    for x in (px0 + 4, px1 - 4):
        cv.set(x, (py0 + py1) // 2, GOLD["out"])  # screws

    # 10) How-to-play panel: printed cream inset
    draw_cream_panel(cv, PANEL, dark, darkest)
    tab_w = text_width("HOW TO PLAY") + 8
    tcx = (PANEL[0] + PANEL[2]) // 2
    tab = (tcx - tab_w // 2, PANEL[1] - 4, tcx + tab_w // 2, PANEL[1] + 4)
    cv.rect(tab[0], tab[1], tab[2], tab[3], dark)
    cv.frame(tab[0], tab[1], tab[2], tab[3], GOLD["mid"])
    cv.frame(tab[0] - 1, tab[1] - 1, tab[2] + 1, tab[3] + 1, INK)
    text_center(cv, tcx, tab[1] + 2, "HOW TO PLAY", GOLD["hi"])

    # 11) "SCRATCH HERE" strip with arrows
    sx0, sy0, sx1, sy1 = STRIP
    cv.rect(sx0, sy0, sx1, sy1, GOLD["mid"])
    cv.hline(sx0, sx1, sy0, GOLD["hi"])
    cv.hline(sx0, sx1, sy1, GOLD["dark"])
    cv.frame(sx0 - 1, sy0 - 1, sx1 + 1, sy1 + 1, INK)
    label = "SCRATCH HERE"
    text_center(cv, (sx0 + sx1) // 2, sy0 + 3, label, darkest)
    for ax in list(range(sx0 + 8, (sx0 + sx1) // 2 - 32, 14)) + list(range((sx0 + sx1) // 2 + 34, sx1 - 6, 14)):
        for i in range(4):
            cv.hline(ax - 3 + i, ax + 3 - i, sy0 + 3 + i, darkest)  # down arrows

    # 12) Scratch window: bland cream panel with a printed double border
    draw_window(cv, WINDOW, dark, darkest)

    # 13) Footer: barcode, serial, balance plate
    fx0, fy0, fx1, fy1 = FOOTER
    cv.rect(fx0, fy0, fx1, fy1, CREAM["base"])
    cv.frame(fx0 - 1, fy0 - 1, fx1 + 1, fy1 + 1, INK)
    bar = random.Random(name + "bar")
    x = fx0 + 4
    while x < fx0 + 66:
        w = bar.choice((1, 1, 2, 3))
        cv.rect(x, fy0 + 3, x + w - 1, fy1 - 5, INK)
        x += w + bar.choice((1, 2))
    serial = "NO.%06d" % bar.randint(0, 999999)
    text(cv, fx0 + 72, fy0 + 3, serial, CREAM["ink"])
    text(cv, fx0 + 72, fy0 + 9, "VOID IF TORN", CREAM["deep"])
    plate = (fx1 - 84, fy0 + 1, fx1 - 2, fy1 - 1)
    cv.rect(plate[0], plate[1], plate[2], plate[3], darkest)
    cv.frame(plate[0], plate[1], plate[2], plate[3], GOLD["mid"])
    text(cv, plate[0] + 3, plate[1] + 5, "BAL", GOLD["light"])

    # 14) Marquee bulb sockets (unlit) around the band
    for (x, y) in bulb_positions():
        draw_bulb(cv, x, y, lit=False)

    cv.save("Frame%s.png" % name)
    return cv


def draw_cream_panel(cv, r, dark, darkest):
    x0, y0, x1, y1 = r
    m = mask_from(lambda x, y: in_round_rect(x, y, (x0, y0, x1, y1, 3)), r)
    for (x, y) in m:
        c = CREAM["base"]
        if (x + y) % 6 == 0 and (x - y) % 6 == 0:
            c = CREAM["shade"]
        cv.set(x, y, c)
    e1 = edge_of(m)
    cv.mask_fill(e1, dark)
    e2 = edge_of(m - e1)
    cv.mask_fill(e2, GOLD["mid"])
    cv.mask_fill(outline_of(m), INK)
    # soft inner shadow under the top border
    for (x, y) in m - e1 - e2:
        if y == y0 + 2 or x == x0 + 2:
            cv.set(x, y, CREAM["shade"])


def draw_window(cv, r, dark, darkest):
    x0, y0, x1, y1 = r
    m = mask_from(lambda x, y: in_round_rect(x, y, (x0, y0, x1, y1, 4)), r)
    for (x, y) in m:
        c = CREAM["base"]
        # very faint microprint lattice (bland on purpose)
        if (x % 8 == 0 and y % 8 == 0) or (x % 8 == 4 and y % 8 == 4):
            c = CREAM["shade"]
        cv.set(x, y, c)
    e1 = edge_of(m)
    cv.mask_fill(e1, GOLD["dark"])
    e2 = edge_of(m - e1)
    cv.mask_fill(e2, GOLD["light"])
    e3 = edge_of(m - e1 - e2)
    cv.mask_fill(e3, dark)
    cv.mask_fill(outline_of(m), INK)
    # inner printed rule, 4px in
    inner = (x0 + 6, y0 + 6, x1 - 6, y1 - 6)
    for x in range(inner[0] + 3, inner[2] - 2):
        if x % 2 == 0:
            cv.set(x, inner[1], CREAM["deep"])
            cv.set(x, inner[3], CREAM["deep"])
    for y in range(inner[1] + 3, inner[3] - 2):
        if y % 2 == 0:
            cv.set(inner[0], y, CREAM["deep"])
            cv.set(inner[2], y, CREAM["deep"])
    # corner flourishes
    for cx, cy, sx, sy in ((inner[0], inner[1], 1, 1), (inner[2], inner[1], -1, 1),
                           (inner[0], inner[3], 1, -1), (inner[2], inner[3], -1, -1)):
        for i in range(5):
            cv.set(cx + sx * i, cy, dark)
            cv.set(cx, cy + sy * i, dark)
        cv.set(cx + sx * 2, cy + sy * 2, GOLD["mid"])


def bulb_positions():
    x0, y0, x1, y1 = CARD
    c = CARD[0] + 1 + BAND // 2  # band center line
    cx0, cy0, cx1, cy1 = c, c, W - 1 - c, H - 1 - c
    pts = []
    step = 15
    nx = int((cx1 - cx0) / step)
    ny = int((cy1 - cy0) / step)
    sxs = (cx1 - cx0) / nx
    sys_ = (cy1 - cy0) / ny
    for i in range(nx):
        pts.append((int(round(cx0 + i * sxs)), cy0))
    for i in range(ny):
        pts.append((cx1, int(round(cy0 + i * sys_))))
    for i in range(nx):
        pts.append((int(round(cx1 - i * sxs)), cy1))
    for i in range(ny):
        pts.append((cx0, int(round(cy1 - i * sys_))))
    return pts


def draw_bulb(cv, x, y, lit):
    m = circle_mask(x + 0.5, y + 0.5, 2.6)
    if lit:
        # glow halo
        for (gx, gy) in circle_mask(x + 0.5, y + 0.5, 4.2) - m:
            if dither(gx, gy, 0.5):
                cv.set(gx, gy, (255, 220, 120, 255))
        cv.mask_fill(m, (255, 236, 150))
        cv.mask_fill(edge_of(m), (255, 190, 70))
        cv.set(x - 1, y - 1, WHITE)
        cv.set(x, y - 1, WHITE)
        cv.set(x - 1, y, (255, 252, 230))
    else:
        cv.mask_fill(m, (120, 84, 40))
        cv.mask_fill(edge_of(m), (70, 44, 18))
        cv.set(x - 1, y - 1, (190, 150, 90))
        cv.mask_fill(outline_of(m), INK)


def draw_lights():
    pts = bulb_positions()
    for name, parity in (("A", 0), ("B", 1)):
        cv = Canvas(W, H)
        for i, (x, y) in enumerate(pts):
            if i % 2 == parity:
                draw_bulb(cv, x, y, lit=True)
        cv.save("Lights%s.png" % name)


def draw_under(name, theme):
    """The print under the scratch cover: almost plain, so the shiny prizes pop."""
    darkest, dark, mid, light, pale = theme
    n = 320  # art px, saved at 4x = 1280 (covers the largest card)
    cv = Canvas(n, n)
    base = CREAM["base"]
    # a whisper of the theme colour mixed into the cream
    tint = tuple(int(base[i] * 0.92 + pale[i] * 0.08) for i in range(3))
    dot = tuple(int(tint[i] * 0.95) for i in range(3))
    for y in range(n):
        for x in range(n):
            c = tint
            if (x % 10 == 0 and y % 10 == 0) or (x % 10 == 5 and y % 10 == 5):
                c = dot
            cv.set(x, y, c)
    cv.save("Under%s.png" % name, scale=4)


def draw_socket(name, rim_dark, rim_light, well):
    """A recessed slot on the card that a found prize drops into (24x24 art px)."""
    cv = Canvas(24, 24)
    m = circle_mask(12, 12, 11)
    cv.mask_fill(m, rim_light)
    for (x, y) in m:
        if (x - 12) + (y - 12) > 4:
            cv.set(x, y, rim_dark)
    hole = circle_mask(12, 12, 8.6)
    for (x, y) in hole:
        cv.set(x, y, well)
        if (x - 12) + (y - 12) < -6:  # inner shadow on the top-left of the hole
            cv.set(x, y, tuple(int(c * 0.8) for c in well))
    cv.mask_fill(outline_of(m), INK)
    cv.mask_fill(edge_of(hole), tuple(int(c * 0.7) for c in well))
    cv.save("Socket%s.png" % name)


TICKET_W, TICKET_H = 48, 18
TICKET_STUB = 13  # stub width; the 9-slice left margin in Scenes/UI/card_frame.tscn = (STUB + 1) * 4


def draw_ticket(name, body, body_dark, hi, press=0):
    """Ticket-stub button: red stub with a star, perforation, gold body,
    notched ends. 9-slice: margins left (STUB+1), right 4, top/bottom 5."""
    w, h = TICKET_W, TICKET_H
    cv = Canvas(w, h)
    cy = h / 2 - 0.5
    shape = set()
    for y in range(h):
        for x in range(w):
            if (x - 0) ** 2 + (y - cy) ** 2 < 9 or (x - (w - 1)) ** 2 + (y - cy) ** 2 < 9:
                continue  # half-round notches
            if (x in (0, w - 1)) and y in (0, h - 1):
                continue
            shape.add((x, y))
    inside = shape - edge_of(shape)
    stub = (200, 44, 52)
    stub_dark = (140, 22, 34)
    for (x, y) in inside:
        on_stub = x < TICKET_STUB
        top = y < h * 0.5 + press
        c = (stub if top else stub_dark) if on_stub else (body if top else body_dark)
        if y == 1 + press and not on_stub:
            c = hi
        cv.set(x, y, c)
    cv.mask_fill(edge_of(shape), INK)
    # perforation between stub and body
    for y in range(2, h - 2):
        cv.set(TICKET_STUB, y, CREAM["base"] if y % 2 == 0 else INK)
    # star on the stub
    sx, sy = TICKET_STUB // 2 + 1, h // 2 + press
    star = poly_mask([(sx + math.cos(-math.pi / 2 + i * math.pi / 5) * (4 if i % 2 == 0 else 1.8),
                       sy + math.sin(-math.pi / 2 + i * math.pi / 5) * (4 if i % 2 == 0 else 1.8)) for i in range(10)])
    cv.mask_fill(star, GOLD["light"])
    cv.save("Ticket%s.png" % name, scale=4)  # pre-scaled: StyleBoxTexture draws margins 1:1


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, (theme, emblem) in THEMES.items():
        draw_card(name, theme, emblem)
        draw_under(name, theme)
    draw_lights()
    draw_socket("Prize", GOLD["dark"], GOLD["light"], CREAM["shade"])
    draw_socket("Skull", (90, 14, 28), (200, 60, 70), CREAM["shade"])
    draw_ticket("Normal", GOLD["light"], GOLD["mid"], GOLD["hi"])
    draw_ticket("Hover", GOLD["hi"], GOLD["light"], WHITE)
    draw_ticket("Pressed", GOLD["mid"], GOLD["dark"], GOLD["light"], press=1)
    print("wrote", OUT)


if __name__ == "__main__":
    main()
