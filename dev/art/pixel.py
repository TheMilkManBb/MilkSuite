# Hand-placed pixel sprites: each is a grid of letters, one letter per pixel.
# Symmetric parts are drawn as a left half and mirrored; asymmetric details
# (weapons, earrings) are laid over with patch().
import os, sys
from PIL import Image


def grid(rows, pal, mirror=False):
    if mirror:
        rows = [r + r[::-1] for r in rows]
    w = max(len(r) for r in rows)
    img = Image.new("RGBA", (w, len(rows)), (0, 0, 0, 0))
    px = img.load()
    for y, r in enumerate(rows):
        for x, ch in enumerate(r):
            if ch != "." and ch != " ":
                if ch not in pal:
                    raise KeyError(f"colour '{ch}' at {x},{y}")
                c = pal[ch]
                px[x, y] = (c[0], c[1], c[2], 255)
    return img


def patch(img, x0, y0, rows, pal):
    px = img.load()
    for y, r in enumerate(rows):
        for x, ch in enumerate(r):
            if ch == ".":
                continue
            X, Y = x0 + x, y0 + y
            if 0 <= X < img.width and 0 <= Y < img.height:
                px[X, Y] = (0, 0, 0, 0) if ch == "_" else (*pal[ch], 255)
    return img


def canvas(img, w, h, x, y):
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    out.alpha_composite(img, (x, y))
    return out


def check(rows, w):
    for i, r in enumerate(rows):
        if len(r) != w:
            raise ValueError(f"row {i} is {len(r)} wide, not {w}: {r!r}")


class Regions:
    """Paint named areas at 1:1 (no smoothing), later shapes on top. Each area is
    cel-shaded with its own ramp (dark, shadow, base, light, shine) lit from the
    top-left, then the sprite gets one solid outline."""
    def __init__(self, w, h):
        from PIL import ImageDraw
        self.w, self.h = w, h
        self.lab = Image.new("I", (w, h), 0)
        self.d = ImageDraw.Draw(self.lab)
        self.info = {0: None}
        self.ids = {}

    def _id(self, name, ramp, edge, shine, bands):
        if name not in self.ids:
            i = len(self.ids) + 1
            self.ids[name] = i
            self.info[i] = (ramp, edge, shine, bands)
        return self.ids[name]

    def poly(self, name, pts, ramp, edge=True, shine=False, bands=1):
        self.d.polygon([(round(x), round(y)) for x, y in pts], fill=self._id(name, ramp, edge, shine, bands))

    def ell(self, name, cx, cy, rx, ry, ramp, edge=True, shine=False, bands=1):
        self.d.ellipse([round(cx - rx), round(cy - ry), round(cx + rx), round(cy + ry)], fill=self._id(name, ramp, edge, shine, bands))

    def rect(self, name, x0, y0, x1, y1, ramp, edge=True, shine=False, bands=1):
        self.d.rectangle([x0, y0, x1, y1], fill=self._id(name, ramp, edge, shine, bands))

    def line(self, name, pts, w, ramp, edge=True, shine=False, bands=1):
        self.d.line([(round(x), round(y)) for x, y in pts], fill=self._id(name, ramp, edge, shine, bands), width=w)

    def render(self, outline=(16, 10, 14)):
        import numpy as np
        L = np.array(self.lab)
        H, W = L.shape
        out = np.zeros((H, W, 4), np.uint8)
        def at(y, x):
            return L[y, x] if 0 <= y < H and 0 <= x < W else 0
        for y in range(H):
            for x in range(W):
                k = L[y, x]
                if not k:
                    continue
                ramp, edge, shine, bands = self.info[k]
                lvl = 2
                up, left = at(y - 1, x) != k, at(y, x - 1) != k
                down, right = at(y + 1, x) != k, at(y, x + 1) != k
                if up or left:
                    lvl = 4 if (shine and up and left) else 3
                elif bands > 1 and (at(y - 2, x) != k or at(y, x - 2) != k):
                    lvl = 3
                if down or right:
                    lvl = 1
                    # a line where this area meets another one below or to the right
                    if edge and ((down and at(y + 1, x)) or (right and at(y, x + 1))):
                        lvl = 0
                elif bands > 1 and (at(y + 2, x) != k or at(y, x + 2) != k):
                    lvl = 1
                c = ramp[lvl]
                out[y, x] = (c[0], c[1], c[2], 255)
        img = Image.fromarray(out, "RGBA")
        a = np.array(img)
        m = a[..., 3] > 0
        n = np.zeros_like(m)
        n[1:, :] |= m[:-1, :]; n[:-1, :] |= m[1:, :]; n[:, 1:] |= m[:, :-1]; n[:, :-1] |= m[:, 1:]
        a[n & ~m] = (*outline, 255)
        return Image.fromarray(a, "RGBA").copy()


def ramp5(dark, shadow, base, light, shine=None):
    return [dark, shadow, base, light, shine or light]
