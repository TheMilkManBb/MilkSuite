# Pictures for the app's pages, sized for the banner (one art pixel = 3 screen pixels):
#   char_<name>.webp   animated characters (see-through background)
#   banner_<scene>.gif animated scenes (made by banners.py)
#   banner_molten_front.gif  the lava strip that goes in front of Ragnaros
#   brick.png, frost.png  the sidebar's stone and the frosty edge along its top
#   python3 dev/art/app_assets.py
import os, sys, math, random
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
import banners, chars
from banners import load_frames, FR, S, BW, BH

OUT = banners.OUT


def save_webp(frames, path, ms=110):
    frames[0].save(path, save_all=True, append_images=frames[1:], duration=ms, loop=0, lossless=True, quality=100, method=4)


up3 = lambda fs: [f.resize((f.width * S, f.height * S), Image.NEAREST) for f in fs]
save_webp(up3(chars.frames(chars.ragnaros, 12)), f"{OUT}/char_ragnaros.webp", 90)
save_webp(up3(chars.frames(chars.murloc, 8)), f"{OUT}/char_murloc.webp", 120)
save_webp(up3(chars.frames(chars.goblin, 8)), f"{OUT}/char_goblin.webp", 110)
front = [banners.molten(i / FR).crop((0, 70, BW, BH)).resize((BW * S, (BH - 70) * S), Image.NEAREST) for i in range(FR)]
save_webp(front, f"{OUT}/banner_molten_front.webp")

# sidebar stone: frosted dark blue bricks, 48x48 logical, doubled
rnd = random.Random(4)
T = 48
img = Image.new("RGB", (T, T))
px = img.load()
for y in range(T):
    for x in range(T):
        row = y // 8
        off = 8 if row % 2 else 0
        bx, by = (x + off) % 16, y % 8
        mortar = by == 7 or bx == 15
        if mortar:
            c = (10, 14, 24)
        else:
            n = rnd.random()
            base = (30, 40, 60) if (row + (x + off) // 16) % 3 else (34, 46, 68)
            c = tuple(int(v * (0.9 + 0.2 * n)) for v in base)
            if by == 0 or bx == 0: c = tuple(min(255, v + 18) for v in c)      # lit top-left edge
            if by == 6 or bx == 14: c = tuple(int(v * 0.75) for v in c)        # shadowed bottom-right
        px[x, y] = c
img.resize((T * 2, T * 2), Image.NEAREST).save(f"{OUT}/brick.png")

# icicles hanging from the top of the sidebar
W2 = 96
ice = Image.new("RGBA", (W2, 14), (0, 0, 0, 0))  # 3 rows of rim + up to 10 of icicle
ip = ice.load()
for x in range(W2):
    ip[x, 0] = (230, 244, 255, 255); ip[x, 1] = (190, 220, 245, 255); ip[x, 2] = (150, 196, 236, 255)
for k in range(9):
    x = rnd.randint(2, W2 - 3); h = rnd.randint(4, 10)
    for y in range(3, 3 + h):
        w = max(0, int((1 - (y - 3) / h) * 2))
        for dx in range(-w, w + 1):
            ip[x + dx, y] = (210, 236, 255, 255) if dx <= 0 else (140, 190, 230, 255)
ice.resize((W2 * 2, 28), Image.NEAREST).save(f"{OUT}/frost.png")

# the window icon in the sidebar: the core's part icon
print("ok", sorted(os.listdir(OUT)))
