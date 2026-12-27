import sys
from PIL import Image, ImageDraw, ImageFilter
im = Image.open(sys.argv[1]).convert("RGBA")
F = 512
hands = im.crop((F, F, 2 * F, 2 * F))
px = hands.load()
for y in range(F):
    for x in range(F):
        r, g, b, a = px[x, y]
        bright = max(r, g, b); sat = bright - min(r, g, b)
        if a < 250 or (bright > 150 and sat > 60 and 150 < x < 360 and y < 360) or (bright > 225 and 150 < x < 360 and y < 360):
            px[x, y] = (0, 0, 0, 0)
def Glow(rad, power, cx=271, cy=306):
    g = Image.new("RGBA", (F, F), (0, 0, 0, 0))
    d = ImageDraw.Draw(g)
    for k in range(rad, 0, -2):
        t = 1 - k / rad
        a = int(255 * power * t ** 1.6)
        col = (int(70 + 120 * t), int(160 + 80 * t), 255, a)
        d.ellipse([cx - k, cy - k, cx + k, cy + k], fill=col)
    # a few frost shards round the middle
    for i, (ox, oy) in enumerate(((-1, -1), (1, -1), (0, -1.4), (-1.2, 0.2), (1.2, 0.2))):
        s = rad * 0.32
        x, y = cx + ox * s, cy + oy * s
        d.polygon([(x, y - 9), (x + 4, y), (x, y + 9), (x - 4, y)], fill=(235, 250, 255, int(220 * power)))
    return g.filter(ImageFilter.GaussianBlur(1.2))
def Frame(rad, power, lift):
    f = Image.new("RGBA", (F, F), (0, 0, 0, 0))
    f.alpha_composite(Glow(rad, power, cy=306 - lift))
    f.alpha_composite(hands, (0, -lift))
    return f
sheet = Image.new("RGBA", (2 * F, 2 * F), (0, 0, 0, 0))
sheet.alpha_composite(Frame(58, 0.75, 0), (0, 0))      # ready
sheet.alpha_composite(Frame(110, 1.0, 14), (F, 0))     # casting
sheet.alpha_composite(Frame(84, 0.9, 8), (0, F))       # letting go
sheet.alpha_composite(Frame(58, 0.75, 0), (F, F))
sheet.save(sys.argv[2])
