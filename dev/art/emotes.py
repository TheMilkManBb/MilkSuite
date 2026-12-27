# Emote bar pictures: 32x32 black-and-white pixel art, doubled to 64x64,
# on an 8x4 sheet (addons/MilkSuite_Emotes/Media/Emotes.tga) plus
# addons/MilkSuite_Emotes/EmoteIcons.lua (token -> spot on the sheet).
# The first six were drawn in Microsprite. Every other emote uses the speech
# bubble; the game writes the emote's first letter on it.
#   python3 dev/art/emotes.py  (from the repo root)
import os, sys
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
from pin_core import double, save_tga

INK = {".": (0, 0, 0, 0), "k": (0, 0, 0, 255), "w": (255, 255, 255, 255)}
PICTURES = {
    "WAVE": [
        "...wwwwwwwwwwwwwwwwwwwwwwwwww...",
        "..wwwwwwwwwwwwwwwwwwwwwwwwwwww..",
        ".wkkkkkkkkkkkkkkkkkkkkkkkkkkkkw.",
        "wkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkwwkwwkkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkwkkwkkkkkkkkkkkkkkw",
        "wkkkkkkwkkwwkwwkwwkwwkkkkwkkkkkw",
        "wkkkkkwkkkwkkwwkwwkwkkkkkkwkkkkw",
        "wkkkkkwkkkwwkwwkwwkwwkkkkkwkkkkw",
        "wkkkkwkkkkwwkwwkwwkwwkkkkkkwkkkw",
        "wkkkkkkkkkwwkwwkwwkwwkkkkkkkkkkw",
        "wkkkkkkkkkwwkwwkwwkwwkkkkkkkkkkw",
        "wkkkkkkkwkwwkwwkwwkwwkkkwkkkkkkw",
        "wkkkkkkwkkwwwwwwwwwwwkkkkwkkkkkw",
        "wkkkkkkwkkwwwwwwwwwwkkkwwwkkkkkw",
        "wkkkkkwkkkwwwwwwwwwwkkwwwkwkkkkw",
        "wkkkkkkkkkwwwwwwwwwwkwwwkkkkkkkw",
        "wkkkkkkkkkwwwwwwwwwwkwwwkkkkkkkw",
        "wkkkkkkwkkwwwwwwwwwwkwwkkwkkkkkw",
        "wkkkkkwkkkwwwwwwwwwwkwkkkkwkkkkw",
        "wkkkkkwkkkwwwwwwwwwwkkkkkkwkkkkw",
        "wkkkkwkkkkwwwwwwwwwwwkkkkkkwkkkw",
        "wkkkkkkkkkkkwwwwwwwkkkkkkkkkkkkw",
        "wkkkkkkkkkkkwwwwwwwkkkkkkkkkkkkw",
        "wkkkkkkkkkkwwwwwwwwwkkkkkkkkkkkw",
        "wkkkkkkkkkkwwwwwwwwwkkkkkkkkkkkw",
        "wkkkkkkkkkkwwwwwwwwwkkkkkkkkkkkw",
        "wkkkkkkkkkkwwwwwwwwwkkkkkkkkkkkw",
        ".wkkkkkkkkkkkkkkkkkkkkkkkkkkkkw.",
        "..wkkkkkkkkkkkkkkkkkkkkkkkkkkw..",
        "...wwwwwwwwwwwwwwwwwwwwwwwwww...",
    ],
    "DANCE": [
        "...wwwwwwwwwwwwwwwwwwwwwwwwww...",
        "..wwwwwwwwwwwwwwwwwwwwwwwwwwww..",
        ".wkkkkkkkkkkkkkkkkkkkkkkkkkkkkw.",
        "wkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkkwwwkkkkkkkwwkkkkkw",
        "wkkkkkkkkkkkkwwwwwkkkkkkwkkkkkkw",
        "wkkkkkkkkwwkwwwwwwwkkkkkwkkkkkkw",
        "wkkkkkkkkwwwwwkwkwwkkkkwwkkkkkkw",
        "wkkkkkkkkkwwwwwwwwwkkkwwwkkkkkkw",
        "wkkkkkkkkkwwwwwwwwkkkkkwkkwwkkkw",
        "wkkkkkkkkkkwwwwwwkkkkkkkkkwkkkkw",
        "wkkkkkkkkkkwwwwwwwkkkkkkkkwkkkkw",
        "wkkkkkkkkkkkwwwwwwwkkkkkkwwkkkkw",
        "wkkkkkkkkkkkkwwwwwwwwkkkwwwkkkkw",
        "wkkkkkkkkkkkkwwwwwwwwwkkkwkkkkkw",
        "wkkkkkkkkkkkkwwwwwkwwwwkkkkkkkkw",
        "wkkkkkkkkkkkkwwwwwkkkwwkkkkkkkkw",
        "wkkkkkkkkkkkkwwwwwkkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkwwwwwkkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkkwwwwkkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkkwwwwwwkkkkkkkkkkkw",
        "wkkkkkkkkkkkkwwwkwwwwwkkkkkkkkkw",
        "wkkkkkkkkkkkkwwkkkkwwwwkkkkkkkkw",
        "wkkkkkkkkkkkkwwkkkkkkwwkkkkkkkkw",
        "wkkkkkkkkkkkkwwkkkkkkwwwkkkkkkkw",
        "wkkkkkkkkkkkwwwkkkkkkwwwkkkkkkkw",
        "wkkkkkkkkkkwwwkkkkkkkwwwkkkkkkkw",
        "wkkkkkkkkkkwwwkkkkkkkwwwkkkkkkkw",
        ".wkkkkkkkkkkkkkkkkkkkkkkkkkkkkw.",
        "..wkkkkkkkkkkkkkkkkkkkkkkkkkkw..",
        "...wwwwwwwwwwwwwwwwwwwwwwwwww...",
    ],
    "BOW": [
        "...wwwwwwwwwwwwwwwwwwwwwwwwww...",
        "..wwwwwwwwwwwwwwwwwwwwwwwwwwww..",
        ".wkkkkkkkkkkkkkkkkkkkkkkkkkkkkw.",
        "wkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkkkkkkkkkkkkwkkkkkkw",
        "wkkkkkkkkkkkkkkkkkkkkkkwkkkkkkkw",
        "wkkkkkkkkkkkkkkkkkkkkkkwkkkkkkkw",
        "wkkkkkkkkkkkkkkkkkkkkkwkkkkkkkkw",
        "wkkkkkkkwwwkkkkkkkkkkkkkkkwkkkkw",
        "wkkkkkkwwwwwwwkkkkkkkkkkwwkkkkkw",
        "wkkkkkwwwwwwwwwwkkkkkkkwkkkkkkkw",
        "wkkkkkwwwwwwwwwwwwkkkkkkkkkkkkkw",
        "wkkkkkwkwwwwwwwwwwwwwkkkkkkkkkkw",
        "wkkkkkkwwwwwkwwwwwwwwwkkkkkkkkkw",
        "wkkkkkkkwwwkkwwkwwwwwwkkkkkkkkkw",
        "wkkkkkkkkkkkkwwkkkwwwwkkkkkkkkkw",
        "wkkkkkkkkkkkkwwkkkwwwkkkkkkkkkkw",
        "wkkkkkkkkkkkkwwkkkwwwkkkkkkkkkkw",
        "wkkkkkkkkkkkkwwkkkwwwkkkkkkkkkkw",
        "wkkkkkkkkkkkkkkkkkwwwkkkkkkkkkkw",
        "wkkkkkkkkkkkkkkkkkwwwkkkkkkkkkkw",
        "wkkkkkkkkkkkkkkkkkwwwkkkkkkkkkkw",
        "wkkkkkkkkkkkkkkkkwwwwwkkkkkkkkkw",
        "wkkkkkkkkkkkkkkkkwwwwwkkkkkkkkkw",
        ".wkkkkkkkkkkkkkkkkkkkkkkkkkkkkw.",
        "..wkkkkkkkkkkkkkkkkkkkkkkkkkkw..",
        "...wwwwwwwwwwwwwwwwwwwwwwwwww...",
    ],
    "LAUGH": [
        "...wwwwwwwwwwwwwwwwwwwwwwwwww...",
        "..wwwwwwwwwwwwwwwwwwwwwwwwwwww..",
        ".wkkkkkkkkkkkkkkkkkkkkkkkkkkkkw.",
        "wkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkkkkkkkwkwkkkkkkkkkw",
        "wkkkkkkkkkwwwkkkkkkwwwkkkkkkkkkw",
        "wkkkkkkkkwwwwwkkkkkwkwkkkkkkkkkw",
        "wkkkkkkkwwkwkwwkkkkkkkkwkwkkkkkw",
        "wkkkkkkkwwwwwwwkkkkkkkkwwwkkkkkw",
        "wkkkkkkkwwkkkwwkkkkkkkkwkwkkkkkw",
        "wkkkkkkkkwkkkwkkkkkkwkwkkkkkkkkw",
        "wkkkkkkkkkwwwkkkkkkkwwwkkkkkkkkw",
        "wkkkkkkkkkkkkwwwwkkkwkwkkkkkkkkw",
        "wkkkkkkkkkkkkwwwwwkkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkwwwwwkkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkwwwwwkkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkwwwwwwwkkkkkkkkkkkw",
        "wkkkkkkkkkkkkkwwwwwwwkkkkkkkkkkw",
        "wkkkkkkkkkkkkkwwwwwwwkkkkkkkkkkw",
        "wkkkkkkkkkkkkkwwwwwwkkkkkkkkkkkw",
        "wkkkkkkkkkkkkkwwwwwwkkkkkkkkkkkw",
        "wkkkkkkkkkkkkkwwwwwwkkkkkkkkkkkw",
        "wkkkkkkkkkkkkkwwwwwwkkkkkkkkkkkw",
        "wkkkkkkkkkkkkkwwwwwwkkkkkkkkkkkw",
        "wkkkkkkkkkkkkkwwkkwwkkkkkkkkkkkw",
        "wkkkkkkkkkkkkkwwkkwwkkkkkkkkkkkw",
        "wkkkkkkkkkkkkwwwkkwwwkkkkkkkkkkw",
        "wkkkkkkkkkkkkwwwkkwwwkkkkkkkkkkw",
        ".wkkkkkkkkkkkkkkkkkkkkkkkkkkkkw.",
        "..wkkkkkkkkkkkkkkkkkkkkkkkkkkw..",
        "...wwwwwwwwwwwwwwwwwwwwwwwwww...",
    ],
    "CHEER": [
        "...wwwwwwwwwwwwwwwwwwwwwwwwww...",
        "..wwwwwwwwwwwwwwwwwwwwwwwwwwww..",
        ".wkkkkkkkkkkkkkkkkkkkkkkkkkkkkw.",
        "wkkkkwkkkkkkkkkkkkkkkkkkkkwkkkkw",
        "wkkkwwwkkkkkkkkkkkkkkkkkkwwwkkkw",
        "wkkkkwkkkkkkkkkkkkkkkkkkkkwkkkkw",
        "wkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkw",
        "wkkkkkkkwwkkkkkkkkkkkkkwwkkkkkkw",
        "wkkkkkkkwwwkkkkwwkkkkkwwwkkkkkkw",
        "wkkkkkkkkwwkkwwwwwwkkkwwkkkkkkkw",
        "wkkkkkkkkwwwkwwwwwwkkwwwkkkkkkkw",
        "wkkkkkkkkkwwkwkwwkwkkwwkkkkkkkkw",
        "wkkkkkkkkkwwwwwwwwwkwwwkkkkkkkkw",
        "wkkkwkkkkkkwwwwwwwwkwwkkkkkkkkkw",
        "wkkwwwkkkkkwwwkwwkkwwwkkkkkwkkkw",
        "wkkkwkkkkkkkwwwwwwwwwkkkkkwwwkkw",
        "wkkkkkkkkkkkwwwwwwwwwkkkkkkwkkkw",
        "wkkkkkkkkkkkkwwwwwwwkkkkkkkkkkkw",
        "wkkkkkkkkkkkkwwwwwwkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkwwwwwwkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkwwwwwwkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkwwwwwwkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkwwwwwwkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkwwkkwwkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkwwkkwwkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkwwkkwwkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkwwkkwwkkkkkkkkkkkkw",
        "wkkkkkkkkkkkwwwkkwwwkkkkkkkkkkkw",
        "wkkkkkkkkkkkwwwkkwwwkkkkkkkkkkkw",
        ".wkkkkkkkkkkkkkkkkkkkkkkkkkkkkw.",
        "..wkkkkkkkkkkkkkkkkkkkkkkkkkkw..",
        "...wwwwwwwwwwwwwwwwwwwwwwwwww...",
    ],
    "THANK": [
        "...wwwwwwwwwwwwwwwwwwwwwwwwww...",
        "..wwwwwwwwwwwwwwwwwwwwwwwwwwww..",
        ".wkkkkkkkkkkkkkkkkkkkkkkkkkkkkw.",
        "wkkkkkkkkkkkkwwkwwkkkkkkkkkkkkkw",
        "wkkkkkkkkkkkwwwwwwwkkkkkkkkkkkkw",
        "wkkkkkkkkkkkwwwwwwwkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkwwwwwkkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkkwwwkkkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkkkwkkkkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkkkwwkkkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkkwwwwkkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkkwwwwkkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkwwkwwwkkkkkkkkkkkkw",
        "wkkkkkkkkkkkkwwkwwwkkkkkkkkkkkkw",
        "wkkkkkkkkkkkwwwkwwwwkkkkkkkkkkkw",
        "wkkkkkkkkkkkwwwkwwwwkkkkkkkkkkkw",
        "wkkkkkkkkkkkwkwkwwkwkkkkkkkkkkkw",
        "wkkkkkkkkkkwwkwkwwkwwkkkkkkkkkkw",
        "wkkkkkkkkkkwwkwkwwkwwkkkkkkkkkkw",
        "wkkkkkkkkkkwwwwkwwwwwkkkkkkkkkkw",
        "wkkkkkkkkkkwwwwkwwwwwkkkkkkkkkkw",
        "wkkkkkkkkkwwwwwkwwwwwwkkkkkkkkkw",
        "wkkkkkkkkkwwwwwkwwwwwwkkkkkkkkkw",
        "wkkkkkkkkkkkkkkkwkkkkkkkkkkkkkkw",
        "wkkkkkkkkkwwwwwwwwwwwwkkkkkkkkkw",
        "wkkkkkkkkkwwwwwwwwwwwwkkkkkkkkkw",
        "wkkkkkkkkkwwwwwwwwwwwwkkkkkkkkkw",
        "wkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkw",
        ".wkkkkkkkkkkkkkkkkkkkkkkkkkkkkw.",
        "..wkkkkkkkkkkkkkkkkkkkkkkkkkkw..",
        "...wwwwwwwwwwwwwwwwwwwwwwwwww...",
    ],
}


def tile():
    """The black tile with its white rounded border, like every picture."""
    rows = PICTURES["WAVE"]
    return [[c if (y < 3 or y > 28 or x < 2 or x > 29) else ("k" if c != "." else ".")
             for x, c in enumerate(r)] for y, r in enumerate(rows)]


def bubble():
    g = tile()

    def put(x, y, c="w"):
        g[y][x] = c
    for y in range(7, 21):                       # the bubble, rounded corners
        for x in range(6, 26):
            if (y in (7, 20) and x in (6, 7, 24, 25)) or (y in (8, 19) and x in (6, 25)):
                continue
            put(x, y)
    for i in range(5):                           # its tail
        for y in range(21, 26 - i):
            put(10 + i, y)
    for y in range(9, 19):                       # hollow inside: room for the letter
        for x in range(8, 24):
            if y in (9, 18) and x in (8, 23):
                continue
            put(x, y, "k")
    return ["".join(r) for r in g]


ORDER = list(PICTURES) + ["BUBBLE"]


def image(rows):
    img = Image.new("RGBA", (32, 32))
    for y, r in enumerate(rows):
        for x, c in enumerate(r):
            img.putpixel((x, y), INK[c])
    return img


if __name__ == "__main__":
    here = os.path.dirname(os.path.abspath(__file__))
    root = os.path.abspath(os.path.join(here, "..", ".."))
    sheet = Image.new("RGBA", (512, 256), (0, 0, 0, 0))
    bs = "\\"
    lua = ["-- Made by dev/art/emotes.py: where each emote's picture is in Media" + bs + "Emotes.tga",
           "local _, EM = ...",
           'EM.PICTURES = { file = "Interface' + bs * 2 + "AddOns" + bs * 2 + "MilkSuite_Emotes" + bs * 2
           + "Media" + bs * 2 + 'Emotes",']
    for i, key in enumerate(ORDER):
        rows = bubble() if key == "BUBBLE" else PICTURES[key]
        cx, cy = (i % 8) * 64, (i // 8) * 64
        sheet.alpha_composite(double(image(rows)), (cx, cy))
        lua.append("    %s = { %.6f, %.6f, %.6f, %.6f }," % (key, cx / 512, (cx + 64) / 512, cy / 256, (cy + 64) / 256))
    lua.append("}")
    save_tga(sheet, os.path.join(root, "addons", "MilkSuite_Emotes", "Media", "Emotes.tga"))
    open(os.path.join(root, "addons", "MilkSuite_Emotes", "EmoteIcons.lua"), "w").write("\n".join(lua) + "\n")
    os.makedirs(os.path.join(here, "previews"), exist_ok=True)
    sheet.resize((1024, 512), Image.NEAREST).save(os.path.join(here, "previews", "emotes_preview.png"))
    print("ok")
