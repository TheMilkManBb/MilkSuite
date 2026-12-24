# Banner scenes for the MilkSuite app (one art pixel = 3 screen pixels).
# Each scene is drawn per frame so the sky, snow, lava and sea move.
# Writes app/ui/img/banner_<name>.gif (scene only) and preview GIFs with the characters.
#   python3 dev/art/banners.py
import os, sys, math, random
import numpy as np
from PIL import Image, ImageSequence
sys.path.insert(0, os.path.dirname(__file__))
from pin_core import Hi, rgb, mix
import chars

BW, BH = 320, 80
S = 3
FR = 16
OUT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "app", "ui", "img"))


def vgrad(img, y0, y1, c0, c1, x0=0, x1=None):
    px = img.load()
    x1 = img.width if x1 is None else x1
    for y in range(y0, y1):
        c = mix(c0, c1, (y - y0) / max(1, y1 - y0 - 1))
        for x in range(x0, x1):
            px[x, y] = rgb(c)


def ridge(img, base, amp, freqs, col, seed, snow=None, snow_depth=2):
    """A mountain or hill line: sums of sines, filled below."""
    px = img.load()
    r = random.Random(seed)
    ph = [r.uniform(0, 6.28) for _ in freqs]
    tops = []
    for x in range(img.width):
        h = sum(a * math.sin(x * f + p) for (f, a), p in zip(freqs, ph))
        top = int(base - amp * h)
        tops.append(top)
        for y in range(max(0, top), img.height):
            c = col if not callable(col) else col(x, y, top)
            px[x, y] = rgb(c)
            if snow and y - top < snow_depth + (1 if (x * 7) % 5 == 0 else 0):
                px[x, y] = rgb(snow)
    return tops


def stars(img, n, seed, t, y1):
    px = img.load(); r = random.Random(seed)
    for i in range(n):
        x, y = r.randrange(img.width), r.randrange(y1)
        tw = 0.5 + 0.5 * math.sin(t * 6.28 * r.choice((1, 2)) + i)
        c = mix((90, 110, 150), (240, 248, 255), tw * r.uniform(0.4, 1))
        px[x, y] = rgb(c)


def particles(img, n, seed, t, col, speed=(4, 9), drift=1.5, up=False, y0=0):
    px = img.load(); r = random.Random(seed)
    for i in range(n):
        x0, ph, sp = r.uniform(0, img.width), r.random(), r.uniform(*speed)
        u = (t + ph) % 1
        y = (y0 + u * (img.height - y0) * sp / speed[1] * 1.6) % img.height
        if up: y = img.height - y
        x = int(x0 + drift * math.sin((t + ph) * 6.28 * 2)) % img.width
        c = col if not callable(col) else col(i)
        px[x, int(y)] = rgb(c)


def tree(px, x, ground, h, dark, snow):
    for k in range(h):
        y = ground - k
        half = int((h - k) * 0.42) + (1 if k % 3 == 0 else 0)
        for dx in range(-half, half + 1):
            if 0 <= x + dx < BW and 0 <= y < BH:
                px[x + dx, y] = rgb(snow if (k % 3 == 2 and abs(dx) < half) or (dx < 0 and k % 3 == 1 and dx == -half) else dark)


# ================================================================ ICECROWN
def icecrown(t):
    img = Image.new("RGBA", (BW, BH), (0, 0, 0, 255))
    vgrad(img, 0, BH, (6, 12, 34), (40, 74, 118))
    stars(img, 70, 1, t, 40)
    px = img.load()
    # aurora: two drifting curtains
    for band, (col, y0, amp) in enumerate((((60, 230, 160), 10, 5), ((90, 170, 255), 16, 4))):
        for x in range(BW):
            c = y0 + amp * math.sin(x * 0.035 + t * 6.28 + band * 2) + 2 * math.sin(x * 0.11 - t * 6.28 * 2)
            for k in range(14):
                y = int(c + k)
                if 0 <= y < BH:
                    a = (1 - k / 14) ** 1.6 * (0.55 + 0.45 * math.sin(x * 0.07 + t * 6.28 + band))
                    old = px[x, y][:3]
                    px[x, y] = rgb(mix(old, col, a * 0.55))
    # moon
    mx, my, mr = 250, 15, 9
    for y in range(my - mr - 4, my + mr + 5):
        for x in range(mx - mr - 4, mx + mr + 5):
            d = math.hypot(x - mx, y - my)
            if d <= mr:
                c = (226, 236, 246) if d < mr - 1 else (190, 206, 224)
                if (x - mx + 3) ** 2 + (y - my + 2) ** 2 < 6 or (x - mx - 3) ** 2 + (y - my - 3) ** 2 < 4 or (x - mx + 1) ** 2 + (y - my - 4) ** 2 < 2:
                    c = (180, 196, 214)
                px[x, y] = rgb(c)
            elif d < mr + 4:
                old = px[x, y][:3]; px[x, y] = rgb(mix(old, (200, 220, 255), 0.25 * (1 - (d - mr) / 4)))
    # far mountains
    ridge(img, 46, 8, [(0.021, 1.0), (0.07, 0.4), (0.16, 0.15)], (70, 96, 136), 2, snow=(200, 220, 240), snow_depth=3)
    # the citadel on its peak
    cx, base = 70, 44
    for x in range(cx - 30, cx + 31):
        top = base - int(10 * (1 - abs(x - cx) / 30) ** 1.4)
        for y in range(top, BH): px[x, y] = rgb((44, 62, 96))
    for (sx, sh, sw) in ((cx, 34, 3), (cx - 8, 24, 2), (cx + 8, 26, 2), (cx - 16, 16, 2), (cx + 15, 18, 2), (cx - 23, 10, 1), (cx + 22, 11, 1)):
        for k in range(sh):
            y = base - 6 - k
            w = max(0, int(sw * (1 - k / sh) + 0.5))
            for dx in range(-w, w + 1):
                px[sx + dx, y] = rgb((70, 96, 140) if dx < 0 else (36, 52, 84))
        px[sx, base - 6 - sh] = rgb((170, 220, 255))
    r = random.Random(3)
    for i in range(14):
        x = cx + r.randint(-20, 20); y = base - r.randint(8, 22)
        if px[x, y][:3] in ((70, 96, 140), (36, 52, 84)):
            px[x, y] = rgb((120, 220, 255) if (i + int(t * 4)) % 5 else (200, 245, 255))
    # nearer hills and pines
    ridge(img, 58, 4, [(0.03, 1.0), (0.09, 0.4)], (150, 176, 210), 4, snow=(226, 238, 250), snow_depth=2)
    rr = random.Random(5)
    for i in range(24):
        x = rr.randint(0, BW); h = rr.randint(7, 14)
        tree(px, x, 62 + rr.randint(-1, 2), h, (18, 36, 52), (200, 224, 244))
    # snowy ground with blue shadows
    for y in range(62, BH):
        for x in range(BW):
            v = math.sin(x * 0.08 + y * 0.6) * 0.5 + 0.5
            px[x, y] = rgb(mix((206, 222, 240), (150, 176, 214), v * 0.5 + (y - 62) / 20))
    # ice spikes
    for (x, h) in ((14, 10), (20, 6), (300, 12), (307, 7), (120, 5)):
        for k in range(h):
            w = int((h - k) / 3)
            for dx in range(-w, w + 1):
                px[x + dx, 66 - k] = rgb((170, 225, 255) if dx <= 0 else (90, 150, 210))
    particles(img, 90, 7, t, (240, 248, 255), speed=(3, 8), drift=2)
    return img


# ================================================================ MOLTEN CORE
def molten(t):
    img = Image.new("RGBA", (BW, BH), (0, 0, 0, 255))
    vgrad(img, 0, BH, (20, 6, 6), (70, 20, 10))
    px = img.load()
    # back wall: rock with glowing veins
    r = random.Random(1)
    for y in range(BH):
        for x in range(BW):
            v = math.sin(x * 0.13 + math.sin(y * 0.2) * 2) * math.sin(y * 0.17 + x * 0.03)
            if v > 0.82:
                px[x, y] = rgb(mix((255, 110, 20), (255, 200, 70), 0.5 + 0.5 * math.sin(t * 6.28 + x * 0.1)))
            elif v > 0.55:
                px[x, y] = rgb((96, 30, 14))
    # stalactites
    for i in range(30):
        x = r.randint(0, BW); h = r.randint(4, 16); w = r.randint(1, 3)
        for k in range(h):
            ww = int(w * (1 - k / h) + 0.5)
            for dx in range(-ww, ww + 1):
                if 0 <= x + dx < BW: px[x + dx, k] = rgb((40, 14, 12) if dx <= 0 else (24, 8, 8))
    # lava falls
    for fx in (36, 238, 290):
        for y in range(0, 60):
            for dx in range(-3, 4):
                ph = (y * 0.25 - t * 6.28 * 2 + dx)
                lvl = 3 if math.sin(ph) > 0.3 else 2
                if abs(dx) == 3: lvl = 1
                px[fx + dx, y] = rgb(chars.FIRE[lvl])
    # rock pillars, midground
    ridge(img, 56, 6, [(0.05, 1.0), (0.13, 0.5)], lambda x, y, top: (46, 18, 14) if y - top > 1 else (110, 44, 24), 3)
    for (x, w, h) in ((70, 9, 40), (120, 6, 28), (210, 8, 36), (262, 5, 24)):
        for y in range(BH - h - 10, BH):
            for dx in range(-w, w + 1):
                c = (60, 22, 16) if dx < -w // 3 else (38, 14, 12)
                if dx == -w: c = (120, 50, 26)
                px[x + dx, y] = rgb(c)
    # lava river in front
    for y in range(68, BH):
        for x in range(BW):
            v = 0.5 + 0.5 * math.sin(x * 0.12 - t * 6.28 + y * 0.9) * math.cos(x * 0.05 + y * 0.4 + t * 3.14)
            lvl = 4 if y == 68 else (3 if v > 0.72 else (2 if v > 0.3 else 1))
            px[x, y] = rgb(chars.FIRE[lvl])
    particles(img, 50, 9, t, lambda i: chars.FIRE[3 + i % 2], speed=(3, 7), drift=1, up=True, y0=20)
    return img


# ================================================================ GOBLIN COAST
def coast(t):
    img = Image.new("RGBA", (BW, BH), (0, 0, 0, 255))
    vgrad(img, 0, 40, (40, 22, 70), (236, 120, 70))
    px = img.load()
    stars(img, 25, 2, t, 14)
    # sun on the horizon
    sx, sy = 196, 40
    for y in range(sy - 12, sy + 1):
        for x in range(sx - 12, sx + 13):
            d = math.hypot(x - sx, y - sy)
            if d <= 11: px[x, y] = rgb(mix((255, 236, 150), (255, 150, 70), d / 11))
            elif d < 16: px[x, y] = rgb(mix(px[x, y][:3], (255, 180, 100), 0.3 * (1 - (d - 11) / 5)))
    # sea with the sun's path
    for y in range(40, BH):
        for x in range(BW):
            k = (y - 40) / 32
            wave = math.sin(x * 0.2 + y * 1.3 - t * 6.28 * 2) * 0.5 + 0.5
            c = mix((70, 60, 110), (20, 34, 70), k)
            if wave > 0.82: c = mix(c, (150, 130, 190), 0.6)
            if abs(x - sx) < 10 - k * 4 + 3 * math.sin(y * 2 + t * 12) and (y + int(t * 8)) % 2 == 0:
                c = mix((255, 210, 120), c, k)
            px[x, y] = rgb(c)
    # a cliff with a goblin shack, on the right
    ridge_c = lambda x, y, top: (52, 34, 40) if (x + y) % 7 else (70, 44, 46)
    for x in range(230, BW):
        top = int(26 + 6 * math.sin(x * 0.08) - (x - 230) * 0.08)
        for y in range(top, BH): px[x, y] = rgb(ridge_c(x, y, top))
        for y in range(top, top + 2): px[x, y] = rgb((70, 110, 50))
    for y in range(12, 24):
        for x in range(262, 290):
            c = (110, 70, 44) if (x - 262) % 5 else (80, 50, 32)
            if y < 15: c = (130, 40, 34) if (x + y) % 3 else (100, 30, 26)
            px[x, y] = rgb(c)
    for (x, y) in ((268, 18), (269, 18), (282, 18), (283, 18)):
        px[x, y] = rgb((255, 210, 90) if (int(t * 4) + x) % 7 else (255, 240, 160))
    # pier
    for x in range(150, 236):
        for y in (49, 50):
            px[x, y] = rgb((120, 80, 48) if (x % 6) else (80, 52, 32))
    for x in range(152, 236, 12):
        for y in range(51, 60): px[x, y] = rgb((60, 40, 26))
    # lantern on the pier
    lx = 226
    for y in range(36, 49): px[lx, y] = rgb((60, 40, 26))
    for y in range(36, 40):
        for x in range(lx - 1, lx + 3): px[x, y] = rgb((255, 220, 120) if 0.5 + 0.5 * math.sin(t * 6.28 * 3) > 0.3 else (255, 190, 80))
    # beach in front, with a palm
    for y in range(60, BH):
        for x in range(BW):
            px[x, y] = rgb(mix((214, 180, 120), (170, 130, 86), (y - 60) / 12 + 0.1 * math.sin(x * 0.3)))
    for x in range(BW):
        y = 60 + int(1.2 * math.sin(x * 0.15 - t * 6.28))
        px[x, y] = rgb((236, 236, 240)); px[x, y - 1] = rgb((150, 170, 220))
    tx = 120
    for k in range(34):
        x = tx + int(6 * math.sin(k / 34 * 1.6)); y = 66 - k
        px[x, y] = rgb((110, 76, 44)); px[x + 1, y] = rgb((80, 54, 32))
    top = (tx + 6, 32)
    for a in (-2.6, -2.0, -1.2, -0.5, 0.2):
        for k in range(18):
            x = int(top[0] + math.cos(a) * k * 1.1); y = int(top[1] + math.sin(a) * k * 0.6 + (k / 18) ** 2 * 7 + math.sin(t * 6.28 + a) * k * 0.05)
            for d in range(-1, 1):
                if 0 <= x < BW and 0 <= y + d < BH: px[x, y + d] = rgb((40, 110, 50) if d else (70, 150, 60))
    return img


SCENES = {"icecrown": icecrown, "molten": molten, "coast": coast}


def load_frames(path, scale, n_out, key=False):
    im = Image.open(path)
    fs = [f.convert("RGBA") for f in ImageSequence.Iterator(im)]
    if key:   # a solid background colour: make it see-through
        out = []
        for f in fs:
            a = np.array(f); bg = a[0, 0, :3].astype(int)
            near = np.abs(a[..., :3].astype(int) - bg).sum(axis=2) < 24
            a[near, 3] = 0
            out.append(Image.fromarray(a, "RGBA"))
        fs = out
    fs = [f.crop(f.getbbox()) for f in fs] if len(fs) == 1 else fs
    out = []
    for i in range(n_out):
        f = fs[i * len(fs) // n_out]
        out.append(f.resize((max(1, int(f.width * scale)), max(1, int(f.height * scale))), Image.NEAREST))
    return out


def preview(name, cast, path):
    frames = []
    for i in range(FR):
        bg = SCENES[name](i / FR).resize((BW * S, BH * S), Image.NEAREST)
        for (fs, x, ybottom) in cast:
            f = fs[i % len(fs)]
            bg.alpha_composite(f, (x, ybottom - f.height))
        if name == "molten":   # the lava river covers Ragnaros' waist
            lava = SCENES[name](i / FR).crop((0, 70, BW, BH)).resize((BW * S, (BH - 70) * S), Image.NEAREST)
            bg.alpha_composite(lava, (0, 70 * S))
        frames.append(bg.convert("RGB"))
    frames[0].save(path, save_all=True, append_images=frames[1:], duration=110, loop=0)


if __name__ == "__main__":
    os.makedirs(os.path.join(os.path.dirname(os.path.abspath(__file__)), "previews"), exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    for name, fn in SCENES.items():
        fs = [fn(i / FR).resize((BW * S, BH * S), Image.NEAREST).convert("RGB") for i in range(FR)]
        fs[0].save(f"{OUT}/banner_{name}.gif", save_all=True, append_images=fs[1:], duration=110, loop=0)
    up3 = lambda fs: [f.resize((f.width * S, f.height * S), Image.NEAREST) for f in fs]
    rag = up3(chars.frames(chars.ragnaros, FR))
    mur = up3(chars.frames(chars.murloc, FR))
    gob = up3(chars.frames(chars.goblin, FR))
    G = BH * S
    tmp = os.path.join(os.path.dirname(os.path.abspath(__file__)), "previews")
    preview("icecrown", [], f"{tmp}/scene_icecrown.gif")
    preview("molten", [(rag, 306, G + 96)], f"{tmp}/scene_molten.gif")
    preview("coast", [(mur, 190, G - 6), (gob, 600, G - 4)], f"{tmp}/scene_coast.gif")
    for n in ("icecrown", "molten", "coast"):
        Image.open(f"{tmp}/scene_{n}.gif").convert("RGB").save(f"{tmp}/scene_{n}.png")
    print("ok")
