import sys
from PIL import Image, ImageDraw, ImageFilter
src, out = sys.argv[1], sys.argv[2]
im = Image.open(src).convert("RGBA")
F = 512
hands = im.crop((F, F, 2 * F, 2 * F))          # the empty-hands (magic) frame
px = hands.load()
# keep the hands and sleeves; drop the coloured glow between them
for y in range(F):
    for x in range(F):
        r, g, b, a = px[x, y]
        bright = max(r, g, b)
        sat = bright - min(r, g, b)
        if a < 250 or (bright > 150 and sat > 60 and 150 < x < 360 and y < 360) or (bright > 225 and 150 < x < 360 and y < 360):
            px[x, y] = (0, 0, 0, 0)
def Pistol(dy=0, tilt=0, flash=False):
    S = 2
    L = Image.new("RGBA", (F * S, F * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(L)
    cx = 256 * S
    def P(pts): return [(cx + (x * S) + tilt * (y * S - 300 * S) * 0.0, (y + dy) * S) for x, y in pts]
    def shape(pts, fill, w=5):
        d.polygon(P(pts), fill=fill, outline=(14, 14, 18, 255), width=w * S)
    # grip, going down into the hands
    shape([(-26, 262), (26, 262), (34, 360), (-34, 360)], (46, 44, 50, 255))
    for k in range(4): d.line(P([(-20, 280 + k * 18), (20, 280 + k * 18)]), fill=(70, 68, 76, 255), width=3 * S)
    # trigger guard
    d.arc([cx - 30 * S, (240 + dy) * S, cx + 30 * S, (300 + dy) * S], 20, 160, fill=(14, 14, 18, 255), width=6 * S)
    # slide, narrowing as it points away
    shape([(-30, 268), (30, 268), (22, 150), (-22, 150)], (104, 108, 118, 255))
    shape([(-22, 150), (22, 150), (17, 132), (-17, 132)], (82, 86, 96, 255))
    for k in range(5): d.line(P([(-24 + k, 240 - k * 0), (-14, 240)]), fill=(60, 62, 70, 255), width=2 * S)
    d.line(P([(-8, 160), (-11, 262)]), fill=(150, 156, 168, 255), width=4 * S)          # shine
    for k in range(4): d.line(P([(10, 232 + k * 9), (24, 232 + k * 9)]), fill=(56, 58, 66, 255), width=3 * S)
    d.ellipse([cx - 7 * S, (132 + dy - 6) * S, cx + 7 * S, (132 + dy + 6) * S], fill=(10, 10, 12, 255))     # the muzzle
    d.rectangle([cx - 3 * S, (124 + dy) * S, cx + 3 * S, (132 + dy) * S], fill=(14, 14, 18, 255))           # front sight
    L = L.resize((F, F), Image.LANCZOS)
    if tilt:
        L = L.rotate(tilt, center=(256, 330), resample=Image.BICUBIC)
    return L
def Frame(dy, tilt, hdy):
    f = Image.new("RGBA", (F, F), (0, 0, 0, 0))
    f.alpha_composite(Pistol(dy + 78, tilt))
    h = Image.new("RGBA", (F, F), (0, 0, 0, 0))
    left, right = hands.crop((0, 0, 256, F)), hands.crop((256, 0, F, F))
    h.alpha_composite(left, (44, hdy))                 # both hands in round the grip
    h.alpha_composite(right, (256 - 44, hdy))
    f.alpha_composite(h)
    return f
sheet = Image.new("RGBA", (2 * F, 2 * F), (0, 0, 0, 0))
sheet.alpha_composite(Frame(0, 0, 0), (0, 0))          # holding it
sheet.alpha_composite(Frame(-14, 0, -12), (F, 0))      # the kick of a shot
sheet.alpha_composite(Frame(40, 35, 30), (0, F))       # reloading: tipped over and down
sheet.alpha_composite(im.crop((F, F, 2 * F, 2 * F)), (F, F))   # out of bullets: the class's own magic hands
sheet.save(out)
