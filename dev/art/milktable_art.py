"""Draws MilkTable's pictures (all original) into extras/MilkTable/Art as .tga files
WoW can load (32-bit, uncompressed, power-of-two sizes).

    python3 dev/art/milktable_art.py [out dir] [preview dir]

Pictures drawn white are tinted in game (SetVertexColor); the rest are coloured here.
"""
import math, os, struct, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

SS = 4  # draw 4x bigger, then shrink: smooth edges

OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "../../extras/MilkTable/Art")
PREVIEW = sys.argv[2] if len(sys.argv) > 2 else None
os.makedirs(OUT, exist_ok=True)
if PREVIEW: os.makedirs(PREVIEW, exist_ok=True)


def save(img, name):
    img = img.convert("RGBA")
    w, h = img.size
    assert w & (w - 1) == 0 and h & (h - 1) == 0, name
    a = np.array(img)
    a = a[::-1, :, [2, 1, 0, 3]]  # bottom row first, BGRA
    with open(os.path.join(OUT, name + ".tga"), "wb") as f:
        f.write(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 8))
        f.write(a.tobytes())
    if PREVIEW: img.save(os.path.join(PREVIEW, name + ".png"))


def big(w, h): return Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
def small(img, w, h): return img.resize((w, h), Image.LANCZOS)


def grid(w, h):
    y, x = np.mgrid[0:h, 0:w].astype(float)
    return (x + 0.5) / w, (y + 0.5) / h


def shade(img, fn):
    """Multiply the colour by fn(x, y) (0..1 coordinates), alpha kept."""
    a = np.array(img).astype(float)
    x, y = grid(a.shape[1], a.shape[0])
    m = np.clip(fn(x, y), 0, 2)[..., None]
    a[..., :3] = np.clip(a[..., :3] * m, 0, 255)
    return Image.fromarray(a.astype(np.uint8))


def over(base, top):
    return Image.alpha_composite(base, top)


def c255(*c): return tuple(int(round(v * 255)) for v in c) + ((255,) if len(c) == 3 else ())


# ---------------------------------------------------------------- shapes
def disc():
    S = 64
    im = big(S, S); d = ImageDraw.Draw(im); k = SS
    d.ellipse((1 * k, 1 * k, 63 * k, 63 * k), fill=c255(0.62, 0.62, 0.62))         # rim
    d.ellipse((4 * k, 4 * k, 60 * k, 60 * k), fill=c255(1, 1, 1))                  # face
    d.ellipse((13 * k, 13 * k, 51 * k, 51 * k), fill=c255(0.84, 0.84, 0.84))       # groove
    d.ellipse((15 * k, 15 * k, 49 * k, 49 * k), fill=c255(0.97, 0.97, 0.97))
    im = small(im, S, S)
    im = shade(im, lambda x, y: 1.12 - 0.42 * np.clip((x + y) / 2 - 0.25, 0, 1))
    hi = big(S, S); ImageDraw.Draw(hi).ellipse((14 * k, 9 * k, 30 * k, 19 * k), fill=(255, 255, 255, 120))
    hi = small(hi.filter(ImageFilter.GaussianBlur(3 * k)), S, S)
    save(over(im, hi), "disc")


def glow():
    S = 64
    x, y = grid(S, S)
    r = np.hypot(x - 0.5, y - 0.5) * 2
    a = np.clip(1 - r, 0, 1) ** 1.8
    arr = np.zeros((S, S, 4), np.uint8); arr[..., :3] = 255; arr[..., 3] = (a * 255).astype(np.uint8)
    save(Image.fromarray(arr), "glow")


def ring():
    S = 64
    im = big(S, S); d = ImageDraw.Draw(im); k = SS
    d.ellipse((0, 0, 64 * k, 64 * k), fill=c255(0.55, 0.55, 0.55))
    d.ellipse((2 * k, 2 * k, 62 * k, 62 * k), fill=c255(1, 1, 1))
    d.ellipse((6 * k, 6 * k, 58 * k, 58 * k), fill=c255(0.5, 0.5, 0.5))
    d.ellipse((7 * k, 7 * k, 57 * k, 57 * k), fill=(0, 0, 0, 0))
    im = small(im, S, S)
    save(shade(im, lambda x, y: 1.15 - 0.45 * y), "ring")


def hole():
    """One cell of the Four in a Row board: blue with a see-through hole."""
    S = 64
    blue = (0.16, 0.36, 0.86)
    im = Image.new("RGBA", (S * SS, S * SS), c255(*blue)); d = ImageDraw.Draw(im); k = SS
    d.ellipse((7 * k, 7 * k, 57 * k, 57 * k), fill=c255(0.09, 0.2, 0.55))         # inner shadow lip
    d.ellipse((9 * k, 8 * k, 57 * k, 56 * k), fill=c255(0.3, 0.52, 1.0))           # lit lower-right lip
    d.ellipse((9 * k, 9 * k, 55 * k, 55 * k), fill=(0, 0, 0, 0))
    im = small(im, S, S)
    save(im, "hole")   # no shading: the cells sit side by side and must join without seams


def panel():
    """A white rounded panel with a bevel, tinted in game."""
    S = 128
    im = big(S, S); d = ImageDraw.Draw(im); k = SS
    d.rounded_rectangle((0, 0, S * k - 1, S * k - 1), 14 * k, fill=c255(0.55, 0.55, 0.55))
    d.rounded_rectangle((2 * k, 2 * k, (S - 2) * k, (S - 3) * k), 12 * k, fill=c255(1, 1, 1))
    d.rounded_rectangle((5 * k, 5 * k, (S - 5) * k, (S - 6) * k), 10 * k, fill=c255(0.86, 0.86, 0.86))
    im = small(im, S, S)
    save(shade(im, lambda x, y: 1.1 - 0.25 * y), "panel")


def xo():
    S = 64; k = SS
    im = big(S, S); d = ImageDraw.Draw(im)
    for a, b in (((12, 12), (52, 52)), ((52, 12), (12, 52))):
        d.line((a[0] * k, a[1] * k, b[0] * k, b[1] * k), fill=c255(0.6, 0.6, 0.6), width=13 * k)
    for (cx, cy) in ((12, 12), (52, 52), (52, 12), (12, 52)):
        d.ellipse(((cx - 6.5) * k, (cy - 6.5) * k, (cx + 6.5) * k, (cy + 6.5) * k), fill=c255(0.6, 0.6, 0.6))
    for a, b in (((12, 12), (52, 52)), ((52, 12), (12, 52))):
        d.line((a[0] * k, a[1] * k, b[0] * k, b[1] * k), fill=c255(1, 1, 1), width=9 * k)
    for (cx, cy) in ((12, 12), (52, 52), (52, 12), (12, 52)):   # rounded ends, as wide as the strokes
        d.ellipse(((cx - 4.5) * k, (cy - 4.5) * k, (cx + 4.5) * k, (cy + 4.5) * k), fill=c255(1, 1, 1))
    save(shade(small(im, S, S), lambda x, y: 1.1 - 0.3 * y), "x")
    im = big(S, S); d = ImageDraw.Draw(im)
    d.ellipse((7 * k, 7 * k, 57 * k, 57 * k), fill=c255(0.6, 0.6, 0.6))
    d.ellipse((9 * k, 9 * k, 55 * k, 55 * k), fill=c255(1, 1, 1))
    d.ellipse((18 * k, 18 * k, 46 * k, 46 * k), fill=c255(0.6, 0.6, 0.6))
    d.ellipse((20 * k, 20 * k, 44 * k, 44 * k), fill=(0, 0, 0, 0))
    save(shade(small(im, S, S), lambda x, y: 1.1 - 0.3 * y), "o")


# ---------------------------------------------------------------- dice
def die():
    S = 64; k = SS
    im = big(S, S); d = ImageDraw.Draw(im)
    d.rounded_rectangle((1 * k, 1 * k, 63 * k, 63 * k), 12 * k, fill=c255(0.62, 0.58, 0.5))
    d.rounded_rectangle((2 * k, 2 * k, 61 * k, 61 * k), 11 * k, fill=c255(0.99, 0.97, 0.9))
    d.rounded_rectangle((6 * k, 6 * k, 58 * k, 58 * k), 9 * k, fill=c255(0.95, 0.93, 0.86))
    im = small(im, S, S)
    save(shade(im, lambda x, y: 1.06 - 0.22 * np.clip((x + y) / 2, 0, 1)), "die")


def pip():
    S = 32; k = SS
    im = big(S, S); d = ImageDraw.Draw(im)
    d.ellipse((2 * k, 2 * k, 30 * k, 30 * k), fill=c255(0.1, 0.08, 0.08))
    d.ellipse((6 * k, 8 * k, 28 * k, 30 * k), fill=c255(0.3, 0.26, 0.24))  # light from the top: bottom of the dimple lit
    d.ellipse((5 * k, 5 * k, 27 * k, 27 * k), fill=c255(0.12, 0.1, 0.1))
    save(small(im, S, S), "pip")


def cup():
    """A leather dice cup, upright, its open mouth at the top."""
    S = 128; k = SS
    im = big(S, S); d = ImageDraw.Draw(im)
    top, bot = 22, 120
    body = [(22 * k, top * k), (106 * k, top * k), (96 * k, bot * k), (32 * k, bot * k)]
    d.polygon(body, fill=c255(0.42, 0.22, 0.11))
    d.ellipse((32 * k, (bot - 7) * k, 96 * k, (bot + 5) * k), fill=c255(0.42, 0.22, 0.11))
    # cylinder light
    im = shade(im, lambda x, y: 0.55 + 1.0 * np.exp(-((x - 0.38) / 0.2) ** 2) + 0.15 * (1 - y))
    d = ImageDraw.Draw(im)
    gold = c255(0.86, 0.66, 0.22); gold_dark = c255(0.55, 0.38, 0.1)
    for y0, x0, x1 in ((top + 6, 23, 105), (bot - 14, 30, 98)):           # bands
        d.rectangle((x0 * k, y0 * k, x1 * k, (y0 + 7) * k), fill=gold)
        d.rectangle((x0 * k, (y0 + 6) * k, x1 * k, (y0 + 7) * k), fill=gold_dark)
    for i in range(9):                                                     # stitches
        yy = top + 22 + i * 8
        xl = 24 + (yy - top) * 10 / (bot - top) + 6
        d.line(((xl) * k, yy * k, (xl + 2) * k, (yy + 4) * k), fill=c255(0.85, 0.7, 0.5), width=k)
        xr = 104 - (yy - top) * 10 / (bot - top) - 6
        d.line(((xr) * k, yy * k, (xr - 2) * k, (yy + 4) * k), fill=c255(0.85, 0.7, 0.5), width=k)
    # rim and the dark mouth
    d.ellipse((20 * k, (top - 9) * k, 108 * k, (top + 9) * k), fill=gold)
    d.ellipse((25 * k, (top - 6) * k, 103 * k, (top + 6) * k), fill=c255(0.1, 0.05, 0.03))
    d.ellipse((28 * k, (top - 2) * k, 100 * k, (top + 6) * k), fill=c255(0.2, 0.1, 0.05))
    im = small(im, S, S)
    save(im, "cup")


# ---------------------------------------------------------------- the card table
def noise(w, h, seed, amount):
    rng = np.random.default_rng(seed)
    n = rng.normal(0, 1, (h // 2, w // 2))
    n = np.array(Image.fromarray(((n * 40 + 128).clip(0, 255)).astype(np.uint8)).resize((w, h), Image.BILINEAR)).astype(float)
    return 1 + (n - 128) / 128 * amount


def felt():
    W, H = 512, 256; k = SS
    # wood rim
    im = big(W, H); d = ImageDraw.Draw(im)
    d.rounded_rectangle((0, 0, W * k - 1, H * k - 1), 70 * k, fill=c255(0.36, 0.2, 0.1))
    d.rounded_rectangle((3 * k, 3 * k, (W - 3) * k, (H - 3) * k), 67 * k, fill=c255(0.5, 0.29, 0.14))
    d.rounded_rectangle((15 * k, 15 * k, (W - 15) * k, (H - 15) * k), 56 * k, fill=c255(0.28, 0.15, 0.07))
    d.rounded_rectangle((18 * k, 18 * k, (W - 18) * k, (H - 18) * k), 53 * k, fill=c255(0.13, 0.42, 0.24))
    im = small(im, W, H)
    a = np.array(im).astype(float)
    x, y = grid(W, H)
    grain = 1 + 0.12 * np.sin(x * 90 + np.sin(y * 9) * 3) * np.sin(y * 7 + 1)
    felt_mask = (a[..., 1] > a[..., 0] * 1.5)
    n = noise(W, H, 3, 0.07)
    vign = 1.12 - 0.5 * np.hypot((x - 0.5) * 1.2, (y - 0.5) * 1.6)
    rim_light = 1.1 - 0.25 * y
    m = np.where(felt_mask, n * vign, grain * rim_light)
    a[..., :3] = np.clip(a[..., :3] * m[..., None], 0, 255)
    save(Image.fromarray(a.astype(np.uint8)), "felt")


def card_shapes():
    W, H = 64, 128; k = SS
    # the white card with a thin edge
    im = big(W, H); d = ImageDraw.Draw(im)
    d.rounded_rectangle((0, 0, W * k - 1, H * k - 1), 10 * k, fill=c255(0.55, 0.55, 0.58))
    d.rounded_rectangle((1 * k, 1 * k, (W - 1) * k, (H - 1) * k), 9 * k, fill=c255(1, 1, 1))
    save(small(im, W, H), "card")
    # the coloured face inside it (tinted)
    im = big(W, H); d = ImageDraw.Draw(im)
    d.rounded_rectangle((5 * k, 5 * k, (W - 5) * k, (H - 5) * k), 6 * k, fill=c255(1, 1, 1))
    save(shade(small(im, W, H), lambda x, y: 1.12 - 0.3 * y), "face")
    # card back
    im = big(W, H); d = ImageDraw.Draw(im)
    d.rounded_rectangle((0, 0, W * k - 1, H * k - 1), 10 * k, fill=c255(0.55, 0.55, 0.58))
    d.rounded_rectangle((1 * k, 1 * k, (W - 1) * k, (H - 1) * k), 9 * k, fill=c255(0.97, 0.95, 0.9))
    d.rounded_rectangle((5 * k, 5 * k, (W - 5) * k, (H - 5) * k), 6 * k, fill=c255(0.45, 0.08, 0.1))
    gold = c255(0.86, 0.66, 0.22)
    lattice = big(W, H); ld = ImageDraw.Draw(lattice)
    for i in range(-10, 20):
        ld.line(((i * 12) * k, 0, (i * 12 + 64) * k, H * k), fill=(220, 170, 60, 110), width=k)
        ld.line(((i * 12 + 64) * k, 0, (i * 12) * k, H * k), fill=(220, 170, 60, 110), width=k)
    mask = big(W, H); ImageDraw.Draw(mask).rounded_rectangle((8 * k, 8 * k, (W - 8) * k, (H - 8) * k), 4 * k, fill=(255, 255, 255, 255))
    lat = Image.composite(lattice, big(W, H), mask.split()[3])
    im = over(im, lat); d = ImageDraw.Draw(im)
    d.rounded_rectangle((8 * k, 8 * k, (W - 8) * k, (H - 8) * k), 4 * k, outline=gold, width=k)
    d.ellipse((14 * k, 46 * k, 50 * k, 82 * k), fill=c255(0.45, 0.08, 0.1), outline=gold, width=2 * k)
    # a milk bottle in the middle, for MilkTable
    d.rounded_rectangle((25 * k, 56 * k, 39 * k, 75 * k), 4 * k, fill=c255(0.97, 0.95, 0.9))
    d.rectangle((28 * k, 50 * k, 36 * k, 58 * k), fill=c255(0.97, 0.95, 0.9))
    d.rectangle((27 * k, 49 * k, 37 * k, 52 * k), fill=gold)
    d.rectangle((25 * k, 63 * k, 39 * k, 68 * k), fill=c255(0.25, 0.45, 0.9))
    save(small(im, W, H), "cardback")


def diamond():
    S = 64; k = SS
    im = big(S, S); d = ImageDraw.Draw(im)
    d.polygon([(32 * k, 2 * k), (58 * k, 32 * k), (32 * k, 62 * k), (6 * k, 32 * k)], fill=c255(1, 1, 1))
    save(small(im, S, S), "diamond")


def wild():
    S = 64; k = SS
    im = big(S, S); d = ImageDraw.Draw(im)
    d.ellipse((1 * k, 1 * k, 63 * k, 63 * k), fill=c255(1, 1, 1))
    cols = [(0.85, 0.2, 0.2), (0.2, 0.45, 0.9), (0.95, 0.8, 0.15), (0.2, 0.65, 0.3)]
    for i, c in enumerate(cols):
        d.pieslice((4 * k, 4 * k, 60 * k, 60 * k), -90 + i * 90 + 8, -90 + (i + 1) * 90 - 8 + 16, fill=c255(*c))
    for i, c in enumerate(cols):
        d.pieslice((4 * k, 4 * k, 60 * k, 60 * k), -90 + i * 90 + 4, -90 + (i + 1) * 90 - 4, fill=c255(*c))
    d.ellipse((24 * k, 24 * k, 40 * k, 40 * k), fill=c255(1, 1, 1))
    save(shade(small(im, S, S), lambda x, y: 1.1 - 0.25 * y), "wild")


def icons():
    S = 64; k = SS
    # skip: a circle with a slash
    im = big(S, S); d = ImageDraw.Draw(im)
    d.ellipse((8 * k, 8 * k, 56 * k, 56 * k), outline=c255(1, 1, 1), width=8 * k)
    d.line((17 * k, 47 * k, 47 * k, 17 * k), fill=c255(1, 1, 1), width=8 * k)
    save(small(im, S, S), "skip")
    # reverse: two arrows chasing round
    im = big(S, S); d = ImageDraw.Draw(im)
    for start, tip in ((200, 20), (20, 200)):
        d.arc((10 * k, 10 * k, 54 * k, 54 * k), start, start + 140, fill=c255(1, 1, 1), width=7 * k)
        a = math.radians(start + 140)
        cx, cy = 32 + 22 * math.cos(a), 32 + 22 * math.sin(a)
        t = (math.cos(a + math.pi / 2), math.sin(a + math.pi / 2))      # along the arc
        n = (math.cos(a), math.sin(a))                                 # out from the middle
        pts = [(cx + t[0] * 11, cy + t[1] * 11), (cx + n[0] * 9, cy + n[1] * 9), (cx - n[0] * 9, cy - n[1] * 9)]
        d.polygon([(px * k, py * k) for px, py in pts], fill=c255(1, 1, 1))
    save(small(im, S, S), "rev")


def bot():
    """The computer player's face: a little round clockwork head."""
    S = 64; k = SS
    im = big(S, S); d = ImageDraw.Draw(im)
    d.ellipse((2 * k, 2 * k, 62 * k, 62 * k), fill=c255(0.38, 0.42, 0.48))
    d.ellipse((5 * k, 5 * k, 59 * k, 59 * k), fill=c255(0.62, 0.67, 0.74))
    d.rectangle((29 * k, 0, 35 * k, 8 * k), fill=c255(0.38, 0.42, 0.48))            # antenna
    d.rounded_rectangle((12 * k, 20 * k, 52 * k, 38 * k), 8 * k, fill=c255(0.12, 0.14, 0.18))  # visor
    for ex in (22, 42):
        d.ellipse(((ex - 5) * k, 24 * k, (ex + 5) * k, 34 * k), fill=c255(0.35, 0.95, 1.0))
        d.ellipse(((ex - 2) * k, 26 * k, (ex + 1) * k, 29 * k), fill=c255(0.9, 1, 1))
    for i in range(5):                                                               # grille
        d.rectangle(((20 + i * 5) * k, 44 * k, (22 + i * 5) * k, 52 * k), fill=c255(0.25, 0.28, 0.33))
    im = small(im, S, S)
    save(shade(im, lambda x, y: 1.15 - 0.35 * y), "bot")


# ---------------------------------------------------------------- hands
SKIN = (0.96, 0.8, 0.64)
LINE = (0.42, 0.26, 0.16)


def hand(parts, name):
    """parts: list of ("cap", x1, y1, x2, y2, r) or ("rr", x1, y1, x2, y2, r) in 128px units,
    drawn in order, each with its outline, so later parts sit in front."""
    S = 128; k = SS
    im = big(S, S); d = ImageDraw.Draw(im)
    ow = 3.2
    for p in parts:
        kind = p[0]
        if kind == "cap":
            _, x1, y1, x2, y2, r = p
            for rad, col in ((r + ow, LINE), (r, SKIN)):
                d.line((x1 * k, y1 * k, x2 * k, y2 * k), fill=c255(*col), width=int(rad * 2 * k))
                for (x, y) in ((x1, y1), (x2, y2)):
                    d.ellipse(((x - rad) * k, (y - rad) * k, (x + rad) * k, (y + rad) * k), fill=c255(*col))
        elif kind == "rr":
            _, x1, y1, x2, y2, r = p
            d.rounded_rectangle(((x1 - ow) * k, (y1 - ow) * k, (x2 + ow) * k, (y2 + ow) * k), (r + ow) * k, fill=c255(*LINE))
            d.rounded_rectangle((x1 * k, y1 * k, x2 * k, y2 * k), r * k, fill=c255(*SKIN))
        elif kind == "crease":
            _, x1, y1, x2, y2 = p
            d.line((x1 * k, y1 * k, x2 * k, y2 * k), fill=c255(*LINE), width=int(2.2 * k))
    im = small(im, S, S)
    im = shade(im, lambda x, y: 1.08 - 0.22 * y + 0.06 * (0.5 - x))
    save(im, name)


def hands():
    # rock: a fist seen from the front, knuckles up
    rock = [("rr", 26, 44, 102, 112, 26)]
    for i, x in enumerate((30, 48, 66, 84)):
        rock.append(("rr", x, 34, x + 18, 72, 9))
    rock += [("crease", 39, 60, 39, 66), ("crease", 57, 60, 57, 66), ("crease", 75, 60, 75, 66), ("crease", 93, 60, 93, 66),
             ("cap", 24, 86, 72, 76, 10)]
    hand(rock, "rock")
    # paper: an open hand, fingers up
    paper = [("rr", 32, 60, 98, 118, 24)]
    for x, top in ((40, 16), (56, 8), (72, 12), (88, 24)):
        paper.append(("cap", x, top + 6, x, 70, 8))
    paper += [("cap", 34, 92, 14, 62, 9), ("crease", 50, 86, 72, 90)]
    hand(paper, "paper")
    # scissors: two fingers out in a V, the rest curled
    sc = [("rr", 28, 58, 100, 118, 24),
          ("cap", 56, 64, 40, 14, 8.5), ("cap", 70, 64, 84, 14, 8.5),
          ("rr", 76, 54, 94, 84, 8), ("rr", 90, 60, 106, 88, 8),
          ("cap", 30, 94, 66, 82, 10)]
    hand(sc, "scissors")


if __name__ == "__main__":
    disc(); glow(); ring(); hole(); panel(); xo()
    die(); pip(); cup()
    felt(); card_shapes(); diamond(); wild(); icons(); bot(); hands()
    print("drew", len([f for f in os.listdir(OUT) if f.endswith(".tga")]), "pictures in", os.path.abspath(OUT))
