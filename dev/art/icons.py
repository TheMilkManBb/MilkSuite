# MilkSuite part icons: 32x32 logical pixels, doubled to 64x64.
# Writes the game's atlas (addons/MilkSuite/Media/Parts.tga + Art in UI/PartIcons.lua)
# and PNGs for the desktop app (app/ui/img/icon_<key>.png).
#   python3 dev/art/icons.py  (from the repo root)
import os, sys, math
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
from pin_core import Hi, outline, rgb, mix, shade, double, save_tga

N = 32
GOLD = [(58, 38, 10), (128, 88, 26), (198, 152, 54), (246, 220, 140)]
FROST_BG = ((10, 18, 34), (30, 58, 96))


def bevel(img, hi=0.28, lo=0.38):
    """Light from the top-left: lighten each colour region's top-left edge, darken its bottom-right."""
    a = np.array(img).astype(np.int32)
    out = a.copy()
    h, w = a.shape[:2]
    def same(y, x, c):
        return 0 <= y < h and 0 <= x < w and a[y, x, 3] > 0 and abs(a[y, x, :3] - c).sum() < 30
    for y in range(h):
        for x in range(w):
            if a[y, x, 3] == 0:
                continue
            c = a[y, x, :3]
            if not same(y - 1, x, c) or not same(y, x - 1, c):
                out[y, x, :3] = c + (255 - c) * hi
            elif not same(y + 1, x, c) or not same(y, x + 1, c):
                out[y, x, :3] = c * (1 - lo)
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), "RGBA")


def frame(bg=FROST_BG):
    img = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    px = img.load()
    c0, c1 = bg
    for y in range(N):
        for x in range(N):
            d = math.hypot(x - 11, y - 10) / 26
            px[x, y] = rgb(mix(c1, c0, min(1, d)))
    for i in range(N):
        for (x, y) in ((i, 0), (i, N - 1), (0, i), (N - 1, i)):
            px[x, y] = rgb(GOLD[0])
        for (x, y) in ((i, 1), (1, i)):
            if 0 < i < N - 1: px[x, y] = rgb(GOLD[2])
        for (x, y) in ((i, N - 2), (N - 2, i)):
            if 0 < i < N - 1: px[x, y] = rgb(GOLD[1])
    for (x, y) in ((2, 2), (N - 3, 2), (2, N - 3), (N - 3, N - 3)):
        px[x, y] = rgb(GOLD[3])
    return img


def emblem(draw, cover=0.45):
    h = Hi(N, N, 6)
    draw(h)
    e = h.down(cover)
    e = bevel(e)
    return outline(e, (6, 8, 14))


def bag_px(img):
    px = img.load()
    for x in range(9, 23, 2):     # stitches along the flap
        px[x, 21] = rgb((214, 180, 120))
    for x in range(8, 24, 3):     # and the bottom seam
        px[x, 26] = rgb((90, 54, 28))


def journal_px(img):
    px = img.load()
    for k in range(4):
        y = 12 + k * 3
        for x in range(7, 14):
            px[x, y + (1 if x > 10 else 0)] = rgb((150, 116, 84))
        for x in range(18, 25):
            if x < 20 or x > 21: px[x, y + (1 if x < 21 else 0)] = rgb((150, 116, 84))


POST = {}


def compose(bg, draw, glow=None):
    img = frame(bg)
    if glow:
        g = Image.new("RGBA", (N, N), (0, 0, 0, 0)); gp = g.load()
        for y in range(N):
            for x in range(N):
                d = math.hypot(x - 16, y - 16) / 13
                if d < 1: gp[x, y] = rgb(glow, int(90 * (1 - d) ** 1.5))
        img.alpha_composite(g)
    e = emblem(draw).copy()
    if draw.__name__ in POST: POST[draw.__name__](e)
    img.alpha_composite(e)
    return img


# ---------------------------------------------------------------- emblems
def core(h):   # a milk bottle with a frosty label
    h.rect(0.42, 0.12, 0.58, 0.2, (150, 30, 24))            # red cap
    h.rect(0.43, 0.2, 0.57, 0.3, (228, 234, 244))
    h.poly([(0.43, 0.3), (0.57, 0.3), (0.72, 0.44), (0.72, 0.86), (0.28, 0.86), (0.28, 0.44)], (236, 241, 250))
    h.rect(0.28, 0.54, 0.72, 0.74, (70, 150, 230))
    h.poly([(0.36, 0.64), (0.5, 0.57), (0.64, 0.64), (0.5, 0.71)], (200, 236, 255))
    h.rect(0.33, 0.36, 0.38, 0.5, (255, 255, 255))


def threat(h):  # a red Horde shield with crossed axes behind
    for s in (1, -1):
        h.line([(0.5 - 0.34 * s, 0.14), (0.5 + 0.34 * s, 0.86)], (120, 84, 50), 0.05)
        h.poly([(0.5 - 0.34 * s, 0.1), (0.5 - 0.2 * s, 0.1), (0.5 - 0.26 * s, 0.26), (0.5 - 0.42 * s, 0.22)], (190, 196, 210))
    h.poly([(0.24, 0.24), (0.76, 0.24), (0.76, 0.56), (0.5, 0.88), (0.24, 0.56)], (150, 26, 20))
    h.poly([(0.3, 0.3), (0.7, 0.3), (0.7, 0.55), (0.5, 0.8), (0.3, 0.55)], (178, 40, 30))
    h.poly([(0.42, 0.38), (0.58, 0.38), (0.6, 0.5), (0.5, 0.66), (0.4, 0.5)], (40, 30, 30))   # an emblem
    h.rect(0.47, 0.32, 0.53, 0.7, (40, 30, 30))


def buffer(h):  # a curved war horn with bands and a sound wave
    pts = []
    for k in range(29):
        t = k / 28
        a = math.pi * (0.95 - 0.75 * t)
        pts.append((0.52 + 0.36 * math.cos(a), 0.7 - 0.5 * math.sin(a) * (0.6 + 0.4 * t), 0.035 + 0.13 * t ** 1.6))
    for x, y, r in pts:
        h.ell(x, y, r, r, (206, 176, 120))
    for x, y, r in pts:
        h.ell(x - r * 0.25, y - r * 0.3, r * 0.55, r * 0.55, (232, 212, 164))
    for k in (8, 15, 21):
        x, y, r = pts[k]
        h.ell(x, y, r * 1.12, r * 1.12, (120, 76, 34))
        h.ell(x, y, r * 0.8, r * 0.8, (206, 176, 120))
    x, y, r = pts[-1]
    h.ell(x, y, r, r * 0.9, (90, 56, 26))
    h.ell(x + 0.01, y + 0.01, r * 0.65, r * 0.55, (34, 20, 10))
    h.line([(0.12, 0.62), (0.3, 0.86)], (110, 70, 34), 0.03)     # strap


def manager(h):  # a sword over a cooldown dial
    h.ell(0.5, 0.5, 0.36, 0.36, (40, 60, 90))
    h.poly([(0.5, 0.5), (0.5, 0.14), (0.86, 0.5)], (90, 150, 220))
    h.poly([(0.5, 0.5), (0.86, 0.5), (0.5, 0.86), (0.14, 0.5)], (60, 100, 160))
    h.poly([(0.78, 0.14), (0.86, 0.22), (0.38, 0.7), (0.3, 0.62)], (214, 222, 236))
    h.line([(0.8, 0.18), (0.36, 0.64)], (250, 252, 255), 0.025)
    h.poly([(0.22, 0.58), (0.42, 0.78), (0.38, 0.82), (0.18, 0.62)], (200, 156, 50))
    h.line([(0.3, 0.7), (0.16, 0.84)], (90, 56, 30), 0.07)
    h.ell(0.14, 0.86, 0.04, 0.04, (220, 180, 70))


def journey(h):  # a map with a red trail and a skull for a death
    h.poly([(0.14, 0.22), (0.38, 0.16), (0.62, 0.24), (0.86, 0.18), (0.86, 0.8), (0.62, 0.86), (0.38, 0.78), (0.14, 0.84)], (214, 192, 140))
    h.poly([(0.38, 0.16), (0.62, 0.24), (0.62, 0.86), (0.38, 0.78)], (194, 170, 120))
    h.ell(0.3, 0.42, 0.08, 0.06, (120, 160, 100)); h.ell(0.7, 0.6, 0.1, 0.07, (110, 150, 200))
    h.line([(0.22, 0.72), (0.34, 0.58), (0.46, 0.62), (0.58, 0.44), (0.72, 0.36)], (160, 24, 18), 0.045)
    h.ell(0.76, 0.32, 0.06, 0.06, (236, 232, 220)); h.rect(0.74, 0.36, 0.78, 0.4, (236, 232, 220))


def meme(h):  # a war drum with a pink spark (sounds and pictures)
    h.ell(0.5, 0.62, 0.32, 0.22, (120, 64, 36))
    h.rect(0.18, 0.4, 0.82, 0.62, (150, 84, 46))
    for x in (0.26, 0.42, 0.58, 0.74):
        h.line([(x, 0.4), (x + 0.06, 0.8)], (230, 206, 160), 0.03)
    h.ell(0.5, 0.4, 0.32, 0.12, (232, 214, 176))
    h.line([(0.62, 0.06), (0.4, 0.36)], (130, 90, 50), 0.05)
    h.ell(0.62, 0.07, 0.06, 0.06, (236, 220, 180))
    h.poly([(0.82, 0.1), (0.86, 0.2), (0.96, 0.22), (0.86, 0.26), (0.82, 0.36), (0.78, 0.26), (0.68, 0.22), (0.78, 0.2)], (255, 120, 200))


def gold(h):  # a stack of gold coins
    for i, (x, y) in enumerate([(0.36, 0.72), (0.36, 0.62), (0.36, 0.52), (0.62, 0.74), (0.62, 0.64)]):
        h.ell(x, y + 0.04, 0.2, 0.08, (150, 100, 24))
        h.ell(x, y, 0.2, 0.08, (226, 178, 56))
    h.ell(0.58, 0.32, 0.2, 0.2, (176, 124, 30))
    h.ell(0.56, 0.3, 0.17, 0.17, (236, 190, 66))
    h.rect(0.53, 0.2, 0.59, 0.4, (176, 124, 30))


def whatsit(h):  # a glowing reagent flask and a herb
    h.rect(0.44, 0.12, 0.56, 0.3, (190, 210, 230))
    h.rect(0.42, 0.1, 0.58, 0.14, (120, 84, 50))
    h.ell(0.5, 0.6, 0.27, 0.27, (190, 210, 230))
    h.ell(0.5, 0.64, 0.22, 0.2, (90, 220, 140))
    h.rect(0.28, 0.58, 0.72, 0.62, (60, 180, 110))
    h.ell(0.42, 0.56, 0.05, 0.05, (210, 255, 220))
    h.line([(0.18, 0.88), (0.28, 0.66)], (70, 120, 50), 0.035)
    h.ell(0.22, 0.68, 0.06, 0.1, (90, 160, 60))


def frametune(h):  # a gnomish gear with a gauge needle
    for k in range(8):
        a = k * math.pi / 4
        h.poly([(0.5 + 0.4 * math.cos(a - 0.2), 0.5 + 0.4 * math.sin(a - 0.2)), (0.5 + 0.4 * math.cos(a + 0.2), 0.5 + 0.4 * math.sin(a + 0.2)),
                (0.5 + 0.28 * math.cos(a + 0.3), 0.5 + 0.28 * math.sin(a + 0.3)), (0.5 + 0.28 * math.cos(a - 0.3), 0.5 + 0.28 * math.sin(a - 0.3))], (150, 160, 176))
    h.ell(0.5, 0.5, 0.31, 0.31, (150, 160, 176))
    h.ell(0.5, 0.5, 0.21, 0.21, (24, 36, 56))
    h.poly([(0.5, 0.5), (0.46, 0.46), (0.68, 0.32), (0.54, 0.54)], (120, 220, 255))
    h.ell(0.5, 0.5, 0.05, 0.05, (220, 180, 70))


def bagsort(h):  # a leather bag with arrows
    h.poly([(0.22, 0.48), (0.78, 0.48), (0.86, 0.86), (0.14, 0.86)], (130, 80, 44))
    h.ell(0.5, 0.48, 0.28, 0.08, (160, 104, 60))
    h.poly([(0.36, 0.42), (0.64, 0.42), (0.58, 0.28), (0.42, 0.28)], (110, 66, 36))
    h.rect(0.36, 0.4, 0.64, 0.46, (200, 156, 50))
    h.line([(0.36, 0.28), (0.5, 0.12), (0.64, 0.28)], (110, 66, 36), 0.04)
    h.poly([(0.2, 0.48), (0.8, 0.48), (0.74, 0.64), (0.26, 0.64)], (156, 98, 56))   # flap
    h.rect(0.44, 0.58, 0.56, 0.7, (200, 156, 50))
    h.rect(0.47, 0.61, 0.53, 0.67, (90, 60, 20))


def journal(h):  # an open leather book with a red ribbon
    h.poly([(0.1, 0.24), (0.5, 0.3), (0.9, 0.24), (0.9, 0.8), (0.5, 0.86), (0.1, 0.8)], (100, 54, 30))
    h.poly([(0.14, 0.22), (0.49, 0.28), (0.49, 0.8), (0.14, 0.74)], (238, 222, 184))
    h.poly([(0.51, 0.28), (0.86, 0.22), (0.86, 0.74), (0.51, 0.8)], (226, 208, 166))
    for k in range(4):
        y = 0.38 + k * 0.09
        h.line([(0.2, y), (0.43, y + 0.03)], (150, 120, 90), 0.02)
        h.line([(0.57, y + 0.03), (0.8, y)], (150, 120, 90), 0.02)
    h.poly([(0.62, 0.22), (0.68, 0.22), (0.68, 0.92), (0.65, 0.88), (0.62, 0.92)], (160, 26, 20))


def finder(h):  # a magnifying glass over a small potion
    h.poly([(0.16, 0.5), (0.3, 0.5), (0.3, 0.42), (0.36, 0.42), (0.36, 0.5), (0.5, 0.5), (0.54, 0.84), (0.12, 0.84)], (150, 50, 160))
    h.rect(0.28, 0.36, 0.38, 0.44, (180, 130, 80))
    h.ell(0.3, 0.68, 0.1, 0.07, (210, 120, 220))
    h.line([(0.62, 0.62), (0.86, 0.86)], (110, 66, 36), 0.09)          # handle
    h.ell(0.56, 0.4, 0.26, 0.26, (200, 156, 50))                         # gold rim
    h.ell(0.56, 0.4, 0.2, 0.2, (90, 170, 220))                           # glass
    h.ell(0.49, 0.33, 0.06, 0.06, (220, 245, 255))                       # shine


def emotes(h):  # a speech bubble with a small waving hand in it
    h.poly([(0.14, 0.2), (0.86, 0.2), (0.86, 0.66), (0.44, 0.66), (0.26, 0.86), (0.3, 0.66), (0.14, 0.66)], (236, 236, 236))
    h.rect(0.4, 0.38, 0.6, 0.6, (242, 199, 154))                          # palm
    for k in range(4):                                                    # fingers
        x = 0.4 + k * 0.055
        h.rect(x, 0.26 + (0.02 if k in (0, 3) else 0), x + 0.04, 0.4, (242, 199, 154))
    h.line([(0.6, 0.5), (0.68, 0.4)], (242, 199, 154), 0.05)              # thumb
    h.line([(0.27, 0.3), (0.31, 0.38)], (120, 200, 255), 0.03)            # little wave marks
    h.line([(0.73, 0.3), (0.69, 0.38)], (120, 200, 255), 0.03)


POST.update(bagsort=bag_px, journal=journal_px)

ICONS = [
    ("core", core, FROST_BG, (120, 200, 255)),
    ("threat", threat, ((30, 8, 8), (90, 24, 18)), (255, 90, 60)),
    ("buffer", buffer, ((26, 16, 8), (84, 56, 26)), None),
    ("manager", manager, FROST_BG, (120, 200, 255)),
    ("journey", journey, ((14, 22, 14), (40, 66, 40)), None),
    ("meme", meme, ((30, 10, 30), (84, 30, 80)), (255, 120, 220)),
    ("gold", gold, ((26, 18, 4), (80, 56, 12)), (255, 210, 90)),
    ("whatsit", whatsit, ((8, 24, 18), (20, 70, 50)), (90, 255, 150)),
    ("frametune", frametune, FROST_BG, None),
    ("bagsort", bagsort, ((24, 16, 10), (70, 46, 26)), None),
    ("journal", journal, ((24, 12, 8), (74, 36, 22)), None),
    ("finder", finder, FROST_BG, (120, 200, 255)),
    ("emotes", emotes, ((30, 10, 30), (84, 30, 80)), (255, 120, 220)),
]

if __name__ == "__main__":
    os.makedirs(os.path.join(os.path.dirname(os.path.abspath(__file__)), "previews"), exist_ok=True)
    root = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
    atlas = Image.new("RGBA", (1024, 64), (0, 0, 0, 0))
    os.makedirs(f"{root}/app/ui/img", exist_ok=True)
    lua = ["-- Made by dev/art/icons.py: where each part's icon is in Media\\Parts.tga", "local Suite = MilkSuite",
           "Suite.PART_ICONS = { file = \"Interface\\\\AddOns\\\\MilkSuite\\\\Media\\\\Parts\","]
    for i, (key, fn, bg, glow) in enumerate(ICONS):
        big = double(compose(bg, fn, glow))
        atlas.alpha_composite(big, (i * 64, 0))
        big.resize((128, 128), Image.NEAREST).save(f"{root}/app/ui/img/icon_{key}.png")
        lua.append(f"    {key} = {{ {i * 64 / 1024:.6f}, {(i + 1) * 64 / 1024:.6f}, 0, 1 }},")
    lua.append("}")
    save_tga(atlas, f"{root}/addons/MilkSuite/Media/Parts.tga")
    open(f"{root}/addons/MilkSuite/UI/PartIcons.lua", "w").write("\n".join(lua) + "\n")
    atlas.resize((2048, 128), Image.NEAREST).save(os.path.join(os.path.dirname(os.path.abspath(__file__)), "previews", "icons_preview.png"))
    print("ok")
