"""Paints what record.lua wrote: a rough screenshot of an addon window.
    python3 dev/preview/preview.py scene.jsonl out.png art_png_dir [crop l,t,r,b]
Blizzard's own pictures (portraits, icons, borders) are drawn as plain stand-ins."""
import json, sys, os
from PIL import Image, ImageDraw, ImageFont

src, out, art = sys.argv[1], sys.argv[2], sys.argv[3]
crop = [float(v) for v in sys.argv[4].split(",")] if len(sys.argv) > 4 else None
items = [json.loads(l) for l in open(src) if l.strip()]
items.sort(key=lambda i: i["order"])
S = 2
img = Image.new("RGBA", (1280 * S, 720 * S), (28, 30, 36, 255))
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
FONTS = {"GameFontNormal": (12, (1, 0.82, 0)), "GameFontHighlight": (12, (1, 1, 1)), "GameFontNormalSmall": (10, (1, 0.82, 0)),
         "GameFontHighlightSmall": (10, (1, 1, 1)), "GameFontDisableSmall": (10, (0.5, 0.5, 0.5)), "GameFontNormalLarge": (15, (1, 0.82, 0)),
         "GameFontNormalHuge": (20, (1, 0.82, 0))}
cache = {}


def picture(path):
    if path in cache: return cache[path]
    im = None
    if path and "MilkTable\\Art\\" in path:
        p = os.path.join(art, path.split("\\")[-1] + ".png")
        if os.path.exists(p): im = Image.open(p).convert("RGBA")
    if im is None and path:
        im = Image.new("RGBA", (64, 64), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
        if "Icons" in path: d.rectangle((2, 2, 61, 61), fill=(150, 120, 80, 255), outline=(40, 30, 20, 255), width=3)
        elif "Classes" in path or "Portrait" in path: d.ellipse((2, 2, 61, 61), fill=(170, 60, 40, 255))
        else: d.rectangle((0, 0, 63, 63), fill=(120, 120, 120, 255))
    cache[path] = im
    return im


def rgba(c, a=1):
    return tuple(int(max(0, min(1, v)) * 255) for v in (c[0], c[1], c[2])) + (int(max(0, min(1, (c[3] if len(c) > 3 else 1) * a)) * 255),)


for it in items:
    l, t, r, b = it["rect"]
    w, h = int(round((r - l) * S)), int(round((b - t) * S))
    x, y = int(round(l * S)), int(round(t * S))
    a = it.get("alpha", 1)
    if a <= 0.01: continue
    if it["kind"] == "widget":
        d = ImageDraw.Draw(img)
        if it.get("backdrop"):
            c = it.get("bdcol") or [0.06, 0.06, 0.08, 0.97]
            d.rectangle((x, y, x + w, y + h), fill=rgba(c), outline=(200, 160, 60, 255), width=3 * S)
        elif it.get("button"):
            on = it.get("enabled", True)
            d.rounded_rectangle((x, y, x + w, y + h), 3 * S, fill=(130, 20, 15, 255) if on else (70, 50, 50, 255), outline=(220, 180, 80, 255) if on else (110, 100, 90, 255), width=S)
            f = ImageFont.truetype(FONT, 11 * S)
            tw = d.textlength(it.get("text") or "", font=f)
            d.text((x + (w - tw) / 2, y + (h - 12 * S) / 2), it.get("text") or "", font=f, fill=(255, 209, 0, 255) if on else (140, 140, 140, 255))
        elif it.get("input"):
            d.rectangle((x, y, x + w, y + h), fill=(10, 10, 10, 255), outline=(120, 120, 120, 255), width=S)
        elif it.get("check"):
            d.rectangle((x + 3 * S, y + 3 * S, x + w - 3 * S, y + h - 3 * S), fill=(20, 20, 20, 255), outline=(200, 170, 60, 255), width=S)
            if it.get("checked"): d.text((x + 6 * S, y + 2 * S), "x", fill=(255, 209, 0, 255), font=ImageFont.truetype(FONT, 14 * S))
        continue
    if it["kind"] == "text":
        size, col = FONTS.get(it.get("font") or "GameFontNormal", (12, (1, 1, 1)))
        if it.get("tcol"): col = it["tcol"]
        f = ImageFont.truetype(FONT, size * S)
        layer = Image.new("RGBA", img.size, (0, 0, 0, 0)); d = ImageDraw.Draw(layer)
        txt = it["text"]
        tw = d.textlength(txt, font=f)
        jh = it.get("jh") or "CENTER"
        tx = x if jh == "LEFT" else (x + w - tw if jh == "RIGHT" else x + (w - tw) / 2)
        ty = y + (h - size * S) / 2 - S
        d.text((tx + S, ty + S), txt, font=f, fill=(0, 0, 0, int(200 * a)))
        d.text((tx, ty), txt, font=f, fill=rgba(col, a))
        img = Image.alpha_composite(img, layer)
        continue
    if w < 1 or h < 1: continue
    if it.get("col"):
        pic = Image.new("RGBA", (w, h), rgba(it["col"], a))
    else:
        src_im = picture(it.get("tex"))
        if src_im is None: continue
        tc = it.get("tc")
        if tc and len(tc) == 4:
            L, R, T, B = tc
            sw, sh = src_im.size
            flipx = L > R
            box = (int(min(L, R) * sw), int(T * sh), max(int(min(L, R) * sw) + 1, int(max(L, R) * sw)), max(int(T * sh) + 1, int(B * sh)))
            src_im = src_im.crop(box)
            if flipx: src_im = src_im.transpose(Image.FLIP_LEFT_RIGHT)
        pic = src_im.resize((w, h), Image.LANCZOS)
        vc = it.get("vc") or [1, 1, 1, 1]
        px = pic.split()
        mult = [vc[0], vc[1], vc[2], (vc[3] if len(vc) > 3 else 1) * a]
        pic = Image.merge("RGBA", [ch.point(lambda v, m=m: int(v * m)) for ch, m in zip(px, mult)])
    if it.get("rot"):
        import math
        pic = pic.rotate(math.degrees(it["rot"]), resample=Image.BICUBIC, expand=True)
        x -= (pic.width - w) // 2; y -= (pic.height - h) // 2
    img.alpha_composite(pic, (max(0, x), max(0, y)), (max(0, -x), max(0, -y)))

if crop: img = img.crop(tuple(int(v * S) for v in crop))
img.save(out)
print("wrote", out, img.size)
