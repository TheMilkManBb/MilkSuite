"""Helpers for drawing the pinball art: pixel canvases, shading, outlines, atlases.

Screen space is the table in WoW pixels (396 x 550, y up). The art is drawn at
half that ("logical" pixels, y down) and every pixel is doubled when saved, so
it stays crisp pixel art in game.
"""
import math
import numpy as np
from PIL import Image, ImageDraw

W, H = 396, 550
S = 2                       # screen pixels per art pixel
LW, LH = W // S, H // S     # 198 x 275


def L(x, y):
    """screen (y up) -> logical (y down)"""
    return (x / S, (H - y) / S)


def rgb(c, a=255):
    return (int(c[0]), int(c[1]), int(c[2]), a)


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def shade(c, f):
    return tuple(max(0, min(255, int(v * f))) for v in c[:3])


BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16.0


def ramp_pick(ramp, t, x, y):
    """pick a colour from a dark->light ramp with ordered dithering between steps"""
    t = max(0.0, min(0.999, t))
    pos = t * (len(ramp) - 1)
    i = int(pos)
    frac = pos - i
    if i + 1 < len(ramp) and frac > BAYER[y % 4][x % 4]:
        i += 1
    return ramp[i]


class Hi:
    """A supersampled canvas: draw shapes in normalised coords, then reduce to pixels."""

    def __init__(self, w, h, f=4, view=(0, 0, 1, 1)):
        self.w, self.h, self.f = w, h, f
        self.img = Image.new("RGBA", (w * f, h * f), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.img)
        self.view = view

    def P(self, x, y):
        x0, y0, x1, y1 = self.view
        return ((x - x0) / (x1 - x0) * self.w * self.f, (y - y0) / (y1 - y0) * self.h * self.f)

    def poly(self, pts, c):
        self.d.polygon([self.P(*p) for p in pts], fill=rgb(c))

    def ell(self, cx, cy, rx, ry, c):
        a, b = self.P(cx - rx, cy - ry), self.P(cx + rx, cy + ry)
        self.d.ellipse([a, b], fill=rgb(c))

    def line(self, pts, c, w):
        self.d.line([self.P(*p) for p in pts], fill=rgb(c), width=max(1, int(w * self.w * self.f)))

    def rect(self, x0, y0, x1, y1, c):
        self.d.rectangle([self.P(x0, y0), self.P(x1, y1)], fill=rgb(c))

    def down(self, cover=0.45):
        return majority(self.img, self.f, cover)


def majority(hi, f, cover=0.45):
    a = np.array(hi)
    h, w = a.shape[0] // f, a.shape[1] // f
    a = a[:h * f, :w * f]
    blocks = a.reshape(h, f, w, f, 4).transpose(0, 2, 1, 3, 4).reshape(h, w, f * f, 4)
    codes = (blocks[..., 0].astype(np.uint32) << 16) | (blocks[..., 1].astype(np.uint32) << 8) | blocks[..., 2].astype(np.uint32)
    opaque = blocks[..., 3] > 0
    out = np.zeros((h, w, 4), np.uint8)
    for i in range(h):
        for j in range(w):
            m = opaque[i, j]
            if m.sum() < cover * f * f:
                continue
            vals, cnt = np.unique(codes[i, j][m], return_counts=True)
            v = int(vals[np.argmax(cnt)])
            out[i, j] = ((v >> 16) & 255, (v >> 8) & 255, v & 255, 255)
    return Image.fromarray(out, "RGBA")


def outline(img, col, diag=False):
    a = np.array(img)
    m = a[..., 3] > 0
    n = np.zeros_like(m)
    n[1:, :] |= m[:-1, :]
    n[:-1, :] |= m[1:, :]
    n[:, 1:] |= m[:, :-1]
    n[:, :-1] |= m[:, 1:]
    if diag:
        n[1:, 1:] |= m[:-1, :-1]
        n[:-1, :-1] |= m[1:, 1:]
        n[1:, :-1] |= m[:-1, 1:]
        n[:-1, 1:] |= m[1:, :-1]
    edge = n & ~m
    a[edge] = rgb(col)
    return Image.fromarray(a, "RGBA")


def pad(img, n=1):
    out = Image.new("RGBA", (img.width + 2 * n, img.height + 2 * n), (0, 0, 0, 0))
    out.paste(img, (n, n))
    return out


def shadow_of(layer, dx=1, dy=1, alpha=110):
    a = np.array(layer)
    s = np.zeros_like(a)
    m = a[..., 3] > 0
    s[m] = (0, 0, 0, alpha)
    sh = Image.fromarray(s, "RGBA")
    out = Image.new("RGBA", layer.size, (0, 0, 0, 0))
    out.paste(sh, (dx, dy))
    return out


def ascii_sprite(rows, pal):
    h = len(rows)
    w = max(len(r) for r in rows)
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = img.load()
    for y, r in enumerate(rows):
        for x, ch in enumerate(r):
            if ch in pal:
                px[x, y] = rgb(pal[ch])
    return img


def mirror_rows(rows):
    return [r + r[:-1][::-1] for r in rows]


def whiten(img, t=0.75):
    a = np.array(img).astype(float)
    m = a[..., 3] > 0
    a[m, :3] = a[m, :3] + (255 - a[m, :3]) * t
    return Image.fromarray(a.astype(np.uint8), "RGBA")


def tint(img, f):
    a = np.array(img).astype(float)
    a[..., :3] *= f
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA")


def paste_center(dst, src, cx, cy):
    """paste a logical sprite with its centre at logical (cx, cy)"""
    dst.alpha_composite(src, (int(round(cx - src.width / 2)), int(round(cy - src.height / 2))))


def sphere(img, cx, cy, r, ramp, light=(-0.55, -0.6, 0.58), rim=None):
    px = img.load()
    lx, ly, lz = light
    n = math.sqrt(lx * lx + ly * ly + lz * lz)
    lx, ly, lz = lx / n, ly / n, lz / n
    for y in range(int(cy - r - 1), int(cy + r + 2)):
        for x in range(int(cx - r - 1), int(cx + r + 2)):
            dx, dy = (x + 0.5 - cx) / r, (y + 0.5 - cy) / r
            d2 = dx * dx + dy * dy
            if d2 > 1 or not (0 <= x < img.width and 0 <= y < img.height):
                continue
            dz = math.sqrt(1 - d2)
            t = max(0, dx * lx + dy * ly + dz * lz)
            t = t ** 1.2
            c = ramp_pick(ramp, t, x, y)
            if rim and d2 > (1 - 1.6 / r) ** 2:
                c = rim
            px[x, y] = rgb(c)


FONT = {
    "A": "010101111101101", "B": "110101110101110", "C": "011100100100011", "D": "110101101101110", "E": "111100110100111",
    "F": "111100110100100", "G": "011100101101011", "H": "101101111101101", "I": "111010010010111", "J": "001001001101010",
    "K": "101101110101101", "L": "100100100100111", "M": "101111111101101", "N": "110101101101101", "O": "010101101101010",
    "P": "110101110100100", "Q": "010101101110011", "R": "110101110101101", "S": "011100010001110", "T": "111010010010010",
    "U": "101101101101111", "V": "101101101101010", "W": "101101111111101", "X": "101101010101101", "Y": "101101010010010",
    "Z": "111001010100111", "0": "111101101101111", "1": "010110010010111", "2": "110001010100111", "3": "110001010001110",
    "4": "101101111001001", "5": "111100110001110", "6": "011100110101010", "7": "111001010010010", "8": "010101010101010",
    "9": "010101011001110", "'": "010010000000000", "!": "010010010000010",
}


def text(img, s, cx, y, col, shadow=(0, 0, 0), scale=1):
    px = img.load()
    x0 = int(round(cx - (len(s) * 4 * scale - scale) / 2))
    for i, ch in enumerate(s):
        g = FONT.get(ch)
        if g:
            for r in range(5):
                for c in range(3):
                    if g[r * 3 + c] == "1":
                        for sy in range(scale):
                            for sx in range(scale):
                                X, Y = x0 + i * 4 * scale + c * scale + sx, y + r * scale + sy
                                if shadow is not None and 0 <= X + 1 < img.width and 0 <= Y + 1 < img.height:
                                    if px[X + 1, Y + 1][3] == 0 or px[X + 1, Y + 1][:3] != tuple(col[:3]):
                                        px[X + 1, Y + 1] = rgb(shadow)
                                if 0 <= X < img.width and 0 <= Y < img.height:
                                    px[X, Y] = rgb(col)


def double(img):
    return img.resize((img.width * S, img.height * S), Image.NEAREST)


class Atlas:
    """Packs sprites (already doubled to screen pixels) into one texture."""

    def __init__(self, w, h):
        self.img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        self.w, self.h = w, h
        self.x = self.y = self.row = 0
        self.map = {}

    def add(self, name, img):
        if self.x + img.width + 1 > self.w:
            self.x, self.y, self.row = 0, self.y + self.row + 1, 0
        if self.y + img.height > self.h:
            raise RuntimeError("atlas full adding " + name)
        self.img.paste(img, (self.x, self.y))
        self.map[name] = (self.x, self.y, img.width, img.height)
        self.x += img.width + 1
        self.row = max(self.row, img.height)

    def add_logical(self, name, img):
        self.add(name, double(img))

    def used_height(self):
        return self.y + self.row


def save_tga(img, path):
    img.save(path, format="TGA")


def lua_value(v, ind=""):
    if isinstance(v, dict):
        items = []
        for k in sorted(v.keys(), key=str):
            key = k if isinstance(k, str) and k.isidentifier() else "[%s]" % lua_value(k)
            items.append("%s  %s = %s" % (ind, key, lua_value(v[k], ind + "  ")))
        return "{\n" + ",\n".join(items) + "\n" + ind + "}"
    if isinstance(v, (list, tuple)):
        if all(isinstance(x, (int, float)) for x in v):
            return "{ " + ", ".join(lua_value(x) for x in v) + " }"
        return "{\n" + ",\n".join(ind + "  " + lua_value(x, ind + "  ") for x in v) + "\n" + ind + "}"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, float):
        return ("%.2f" % v).rstrip("0").rstrip(".")
    if isinstance(v, int):
        return str(v)
    if isinstance(v, str):
        return '"' + v.replace("\\", "\\\\").replace('"', '\\"') + '"'
    raise TypeError(v)
