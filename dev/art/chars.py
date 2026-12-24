# Animated character sprites for the MilkSuite app: Ragnaros, a murloc and a goblin.
# (one art pixel = 4 screen pixels). Writes app/ui/img/<name>.gif and a preview.
#   python3 dev/art/chars.py
import os, sys, math, random
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
from pin_core import Hi, rgb, mix

SCALE = 4
M = (255, 255, 255)   # fill for a Part shape (the Part picks the real colours)
import pin_core
_rgb = pin_core.rgb
pin_core.rgb = lambda c, a=255: _rgb(M if isinstance(c, int) else c, a)


# ------------------------------------------------------------------ shading
def _erode(m):
    e = m.copy()
    e[1:, :] &= m[:-1, :]; e[:-1, :] &= m[1:, :]; e[:, 1:] &= m[:, :-1]; e[:, :-1] &= m[:, 1:]
    return e


LIGHT = np.array([-0.55, -0.7, 0.75]); LIGHT = LIGHT / np.linalg.norm(LIGHT)


class Part:
    """One shape on its own layer. Shaded as a rounded surface (a 'pillow' built from
    the distance to its edge) lit from the top-left, then reduced to a 5-tone ramp."""
    def __init__(self, w, h, ramp, round_px=4, f=6, tex=0.0, seed=1, rim=True, flat=0.0):
        self.f = f
        self.h = Hi(w, h, f, (0, 0, w, h))
        self.ramp = ramp       # deep, shadow, base, light, shine
        self.R = max(1, round_px) * f
        self.tex, self.seed, self.rim, self.flat = tex, seed, rim, flat

    def render(self):
        f = self.f
        a = np.array(self.h.img)
        m = a[..., 3] > 0
        d = np.zeros(m.shape, np.float32)
        cur = m.copy()
        for k in range(self.R):
            if not cur.any(): break
            d += cur
            cur = _erode(cur)
        t = np.clip(d / self.R, 0, 1)
        hgt = np.sqrt(1 - (1 - t) ** 2) * self.R
        gy, gx = np.gradient(hgt)
        nz = np.ones_like(gx) * (1.0 + self.flat * 4)
        n = np.sqrt(gx * gx + gy * gy + nz * nz)
        lit = (-gx * LIGHT[0] - gy * LIGHT[1] + nz * LIGHT[2]) / n
        H, W = m.shape[0] // f, m.shape[1] // f
        mb = m[:H * f, :W * f].reshape(H, f, W, f).mean(axis=(1, 3))
        lb = (lit * m)[:H * f, :W * f].reshape(H, f, W, f).sum(axis=(1, 3)) / np.maximum(1, m[:H * f, :W * f].reshape(H, f, W, f).sum(axis=(1, 3)))
        rnd = np.random.RandomState(self.seed)
        noise = rnd.rand(H, W) - 0.5
        out = np.zeros((H, W, 4), np.uint8)
        keep = mb >= 0.5
        # edge pixels facing down-right get a cool rim (reads as reflected light)
        for y in range(H):
            for x in range(W):
                if not keep[y, x]: continue
                v = lb[y, x] + self.tex * noise[y, x]
                lvl = 0 if v < 0.42 else 1 if v < 0.62 else 2 if v < 0.8 else 3 if v < 0.92 else 4
                out[y, x] = rgb(self.ramp[lvl])
        return Image.fromarray(out, "RGBA")


def ramp(base, warm=(255, 236, 200), cool=(10, 8, 20)):
    return [mix(base, cool, 0.62), mix(base, cool, 0.32), base, mix(base, warm, 0.28), mix(base, warm, 0.55)]


def outline_sel(img, k=0.28):
    """Modern selective outline: each edge pixel outside the sprite takes a very dark
    version of the sprite colour next to it (not flat black)."""
    a = np.array(img).astype(np.int32)
    H, W = a.shape[:2]
    m = a[..., 3] > 0
    out = a.copy()
    for y in range(H):
        for x in range(W):
            if m[y, x]:
                continue
            for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
                yy, xx = y + dy, x + dx
                if 0 <= yy < H and 0 <= xx < W and m[yy, xx]:
                    c = a[yy, xx, :3]
                    out[y, x] = [int(c[0] * k) + 4, int(c[1] * k) + 3, int(c[2] * k) + 8, 255]
                    break
    return Image.fromarray(out.astype(np.uint8), "RGBA").copy()


def stack(w, h, layers):
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    for l in layers:
        img.alpha_composite(l.render() if isinstance(l, Part) else l)
    return img


def pix(w, h):
    return Image.new("RGBA", (w, h), (0, 0, 0, 0))


def glow_layer(w, h, spots, col):
    g = pix(w, h); px = g.load()
    for (cx, cy, r, a) in spots:
        for y in range(max(0, int(cy - r)), min(h, int(cy + r) + 1)):
            for x in range(max(0, int(cx - r)), min(w, int(cx + r) + 1)):
                d = math.hypot(x + 0.5 - cx, y + 0.5 - cy) / r
                if d < 1:
                    old = px[x, y][3]
                    px[x, y] = rgb(col, max(old, int(a * (1 - d) ** 1.4)))
    return g


# ------------------------------------------------------------------ fire
FIRE = [(110, 18, 8), (196, 50, 12), (244, 110, 20), (255, 186, 50), (255, 244, 170)]


def flame_field(w, h, seed, t, x0, y0, x1, y1, base_y, power=1.0):
    """Rising flame tongues in a box: a cheap value-noise heat field, quantised to FIRE."""
    img = pix(w, h); px = img.load()
    rnd = random.Random(seed)
    cols = [(rnd.uniform(0, 6.28), rnd.uniform(0.6, 1.3)) for _ in range(x1 - x0 + 1)]
    for x in range(x0, x1 + 1):
        ph, amp = cols[x - x0]
        reach = (base_y - y0) * (0.45 + 0.55 * (0.5 + 0.5 * math.sin(ph + t * 2 * math.pi + x * 0.7))) * amp * power
        for y in range(y0, y1 + 1):
            up = base_y - y
            if up < 0:
                heat = 1.0
            else:
                heat = 1 - up / max(1, reach)
            heat += 0.18 * math.sin(x * 1.7 + y * 0.9 + t * 6.28 * 2)
            if heat <= 0.05:
                continue
            lvl = min(4, int(heat * 4.6))
            px[x, y] = rgb(FIRE[lvl])
    return img



def tongue(img, x, y, length, width, angle, t, seed, down=False, cols=FIRE):
    """One flame tongue drawn in nested layers (red edge, orange, yellow core)."""
    w, h = img.size
    hi = Hi(w, h, 6, (0, 0, w, h))
    sgn = 1 if down else -1
    for k, (c, sc) in enumerate(((cols[1], 1.0), (cols[2], 0.72), (cols[3], 0.45), (cols[4], 0.2))):
        pts_l, pts_r = [], []
        n = 10
        for i in range(n + 1):
            u = i / n
            wob = math.sin(u * 5 + t * 6.28 * 2 + seed) * 1.4 * u
            cx = x + math.sin(angle) * length * u + wob
            cy = y + sgn * math.cos(angle) * length * u * sc ** 0.15
            half = width * sc * (1 - u) ** 0.9 * (0.6 + 0.4 * math.sin(u * 3.14 + 0.3))
            pts_l.append((cx - half, cy)); pts_r.append((cx + half, cy))
        hi.poly(pts_l + pts_r[::-1], c)
    img.alpha_composite(hi.down(0.5))


# ================================================================== RAGNAROS
def ragnaros(t):
    W, H = 116, 116
    ph = t * 2 * math.pi
    bob = round(1.6 * math.sin(ph))
    ROCK = ramp((84, 46, 34), warm=(255, 170, 90), cool=(14, 4, 8))
    PLATE = ramp((58, 32, 28), warm=(255, 140, 70), cool=(8, 2, 6))
    HORN = ramp((92, 74, 64), warm=(255, 226, 180), cool=(10, 6, 10))
    STEEL = ramp((70, 60, 64), warm=(255, 200, 150), cool=(6, 4, 10))
    cx = 60
    by = bob
    img = pix(W, H)
    # the fire mane: tongues rising from his head and shoulders
    for k in range(13):
        a = -0.9 + k * 0.15
        tongue(img, cx + math.sin(a) * 22, 30 + by - math.cos(a) * 6, 26 + 6 * math.sin(k * 1.7 + ph), 6, a * 1.1, t, k)
    for s in (-1, 1):
        for k in range(4):
            tongue(img, cx + s * (24 + k * 5), 46 + by, 14 + 3 * k, 5, s * (0.4 + k * 0.12), t, 20 + k + s)

    body = []
    # Sulfuras: shaft and head, held up on his right (our left)
    hx = 22
    shaft = Part(W, H, ramp((104, 64, 32), warm=(255, 220, 150)), round_px=1)
    shaft.h.poly([(hx - 1.5, 26 + by), (hx + 1.5, 26 + by), (hx + 2.5, 96 + by), (hx - 0.5, 96 + by)], M)
    body.append(shaft)
    # arms
    arm = Part(W, H, ROCK, round_px=6, tex=0.22, seed=3)
    arm.h.poly([(cx - 26, 46 + by), (cx - 34, 56 + by), (hx + 6, 72 + by), (hx + 2, 80 + by), (hx + 10, 84 + by), (cx - 22, 66 + by)], M)
    arm.h.poly([(cx + 26, 46 + by), (cx + 36, 56 + by), (cx + 38, 76 + by), (cx + 30, 88 + by), (cx + 24, 84 + by), (cx + 28, 70 + by), (cx + 22, 60 + by)], M)
    body.append(arm)
    fists = Part(W, H, PLATE, round_px=4, tex=0.2, seed=4)
    fists.h.ell(hx + 4, 76 + by, 7, 7, M)
    fists.h.ell(cx + 28, 88 + by, 7, 6, M)
    body.append(fists)
    # torso, narrowing into the lava
    tor = Part(W, H, ROCK, round_px=10, tex=0.25, seed=5)
    tor.h.poly([(cx - 22, 42 + by), (cx + 22, 42 + by), (cx + 26, 58 + by), (cx + 18, 80 + by), (cx + 12, 100), (cx - 12, 100), (cx - 18, 80 + by), (cx - 26, 58 + by)], M)
    body.append(tor)
    # pauldrons of black rock
    pd = Part(W, H, PLATE, round_px=6, tex=0.2, seed=6)
    for s in (-1, 1):
        pd.h.poly([(cx + s * 14, 40 + by), (cx + s * 30, 38 + by), (cx + s * 40, 48 + by), (cx + s * 36, 58 + by), (cx + s * 22, 54 + by)], M)
    body.append(pd)
    # abdomen plates
    ab = Part(W, H, PLATE, round_px=3, tex=0.15, seed=7)
    for k in range(4):
        y0 = 64 + k * 7 + by
        ab.h.poly([(cx - 12 + k, y0), (cx + 12 - k, y0), (cx + 10 - k, y0 + 5), (cx - 10 + k, y0 + 5)], M)
    body.append(ab)
    # head: heavy jaw and brow
    head = Part(W, H, ROCK, round_px=7, tex=0.2, seed=8)
    head.h.poly([(cx - 11, 18 + by), (cx + 11, 18 + by), (cx + 15, 30 + by), (cx + 10, 42 + by), (cx - 10, 42 + by), (cx - 15, 30 + by)], M)
    body.append(head)
    brow = Part(W, H, PLATE, round_px=2, seed=9)
    brow.h.poly([(cx - 15, 25 + by), (cx, 30 + by), (cx + 15, 25 + by), (cx + 14, 29 + by), (cx, 34 + by), (cx - 14, 29 + by)], M)
    brow.h.poly([(cx - 3, 14 + by), (cx + 3, 14 + by), (cx + 2, 30 + by), (cx - 2, 30 + by)], M)
    body.append(brow)
    # horns: thick, ridged, sweeping out and up
    horn = Part(W, H, HORN, round_px=3, tex=0.1, seed=10)
    for s in (-1, 1):
        for k in range(26):
            u = k / 25
            a = math.pi * (0.0 + 0.62 * u)
            x = cx + s * (12 + 22 * math.sin(a) + 4 * u)
            y = 26 + by - 8 * u - 18 * u * u
            r = 5.5 * (1 - u) ** 0.8 + 0.6
            horn.h.ell(x, y, r, r, M)
    body.append(horn)
    # the hammer head
    hh = Part(W, H, STEEL, round_px=3, tex=0.1, seed=11)
    hh.h.poly([(hx - 16, 12 + by), (hx + 16, 12 + by), (hx + 18, 28 + by), (hx - 18, 28 + by)], M)
    hh.h.poly([(hx - 18, 14 + by), (hx - 26, 10 + by), (hx - 24, 30 + by), (hx - 18, 26 + by)], M)
    hh.h.poly([(hx + 18, 14 + by), (hx + 26, 10 + by), (hx + 24, 30 + by), (hx + 18, 26 + by)], M)
    hh.h.poly([(hx - 4, 12 + by), (hx, 2 + by), (hx + 4, 12 + by)], M)
    body.append(hh)
    for p in body:
        img.alpha_composite(p.render())
    px = img.load()
    pulse = 0.5 + 0.5 * math.sin(ph * 2)
    hot = FIRE[4] if pulse > 0.5 else FIRE[3]
    def seam(pts, col):
        for (a, b) in zip(pts, pts[1:]):
            n = int(max(abs(b[0] - a[0]), abs(b[1] - a[1]))) + 1
            for i in range(n + 1):
                x = int(round(a[0] + (b[0] - a[0]) * i / n)); y = int(round(a[1] + (b[1] - a[1]) * i / n))
                if 0 <= x < W and 0 <= y < H and px[x, y][3]: px[x, y] = rgb(col)
    # lava seams through the rock
    for pts in ([(cx - 4, 44), (cx - 8, 52), (cx - 5, 60)], [(cx + 6, 44), (cx + 9, 53), (cx + 6, 61)],
                [(cx - 20, 58), (cx - 16, 66)], [(cx + 21, 58), (cx + 17, 68)], [(cx, 62), (cx, 92)],
                [(cx - 30, 58), (cx - 36, 66)], [(cx + 32, 62), (cx + 34, 74)], [(cx - 8, 36), (cx - 5, 40)], [(cx + 8, 36), (cx + 5, 40)]):
        seam([(x, y + by) for x, y in pts], FIRE[2])
    for pts in ([(cx - 6, 50), (cx - 6, 54)], [(cx + 8, 50), (cx + 8, 54)], [(cx, 70), (cx, 84)]):
        seam([(x, y + by) for x, y in pts], hot)
    # eyes: burning slits
    for s in (-1, 1):
        for d in range(4):
            x = cx + s * (4 + d); y = 31 + by - (d // 2)
            px[x, y] = rgb(FIRE[4]); px[x, y + 1] = rgb(FIRE[3])
    # hammer runes
    for x in range(hx - 14, hx + 15, 2):
        px[x, 20 + by] = rgb(FIRE[3] if (x + int(t * 12)) % 4 else FIRE[4])
    img = outline_sel(img, 0.22)
    haze = glow_layer(W, H, [(cx, 52 + by, 54, 60)], (255, 70, 10))
    haze.alpha_composite(img); img = haze
    # eye glow and hammer flames on top
    img.alpha_composite(glow_layer(W, H, [(cx - 6, 32 + by, 6, 120), (cx + 6, 32 + by, 6, 120), (hx, 20 + by, 18, 60 + 30 * pulse)], (255, 180, 60)))
    for k in range(5):
        tongue(img, hx - 14 + k * 7, 12 + by, 8 + 3 * math.sin(ph + k), 3, -0.1 + 0.05 * k, t, 40 + k)
    # the flame beard, hanging from his jaw
    for k in range(7):
        x = cx - 9 + k * 3
        tongue(img, x, 40 + by, 14 + 8 * math.sin(k * 1.3) ** 2 + 2 * math.sin(ph + k), 3.2, (k - 3) * 0.05, t, 60 + k, down=True)
    # the lava pool
    pool = pix(W, H); pp = pool.load()
    for y in range(94, H):
        for x in range(4, W - 4):
            dx = (x - W / 2) / (W / 2 - 4)
            top = 96 + 8 * dx * dx + 1.2 * math.sin(x * 0.45 + ph)
            if y >= top:
                v = 0.5 + 0.5 * math.sin(x * 0.31 - ph + y * 0.7) * math.cos(x * 0.11 + y * 0.35 + ph * 0.5)
                d = y - top
                lvl = 4 if d < 1 else (3 if v > 0.74 else (2 if v > 0.35 else 1))
                if d > 10: lvl = max(0, lvl - 1)
                pp[x, y] = rgb(FIRE[lvl])
    # a crust of dark rock on the pool
    rr = random.Random(2)
    for i in range(26):
        x = int(rr.uniform(8, W - 8)); y = int(rr.uniform(101, H - 2))
        if pp[x, y][3]:
            for dx in range(rr.randint(2, 5)):
                if x + dx < W and pp[x + dx, y][3]: pp[x + dx, y] = rgb((60, 20, 14))
    img.alpha_composite(glow_layer(W, H, [(cx, 100, 40, 80)], (255, 140, 40)))
    img.alpha_composite(pool)
    op = img.load()
    er = random.Random(5)
    for i in range(14):
        x0 = er.uniform(10, W - 10); ph2 = er.random(); sp = er.uniform(30, 70)
        y = 96 - ((t + ph2) % 1) * sp
        x = int(x0 + 2 * math.sin((t + ph2) * 12))
        if 0 <= int(y) < H: op[x, int(y)] = rgb(FIRE[4] if i % 2 else FIRE[3])
    return img


# ================================================================== MURLOC
def murloc(t):
    W, H = 72, 64
    ph = t * 2 * math.pi
    bob = round(1.0 * math.sin(ph))
    SKIN = ramp((44, 102, 92), warm=(200, 255, 210), cool=(2, 10, 22))
    BELLY = ramp((150, 156, 100), warm=(250, 246, 200), cool=(26, 22, 16))
    FIN = ramp((168, 56, 40), warm=(255, 200, 150), cool=(26, 4, 12))
    WOOD = ramp((100, 70, 44), cool=(14, 8, 8))
    BONE = ramp((214, 206, 180), cool=(30, 26, 30))
    MOUTH = ramp((90, 18, 26), cool=(10, 0, 6))
    y = 26 + bob
    img = pix(W, H)
    parts = []
    # spear: held in the back hand, angled forward
    sx = 54
    sp = Part(W, H, WOOD, round_px=1)
    sp.h.poly([(sx + 6, 62), (sx + 8, 62), (sx - 3, 12 + bob), (sx - 5, 12 + bob)], M)
    parts.append(sp)
    tip = Part(W, H, ramp((120, 128, 140), cool=(8, 12, 26)), round_px=1)
    tip.h.poly([(sx - 6, 1 + bob), (sx - 2, 9 + bob), (sx - 3, 15 + bob), (sx - 6, 15 + bob), (sx - 8, 9 + bob)], M)
    tip.h.rect(sx - 6, 14 + bob, sx - 2, 16 + bob, M)
    parts.append(tip)
    # crest: a tall spiked fin from brow down the back
    fin = Part(W, H, FIN, round_px=2, seed=2)
    pts = [(20, y - 10)]
    for k in range(7):
        x = 22 + k * 4.2
        pts += [(x + 1, y - 22 + k * 1.6 - (3 if k % 2 else 0)), (x + 3, y - 12 + k * 1.2)]
    pts += [(52, y + 10), (40, y - 4)]
    fin.h.poly(pts, M)
    fin.h.poly([(12, y + 4), (4, y - 2), (6, y + 6), (2, y + 12), (12, y + 12)], M)   # cheek fin
    parts.append(fin)
    # legs, crouched
    leg = Part(W, H, SKIN, round_px=4, tex=0.12, seed=3)
    leg.h.poly([(24, y + 22), (34, y + 20), (34, y + 30), (28, 61), (16, 61), (22, y + 30)], M)
    leg.h.poly([(40, y + 20), (50, y + 22), (54, y + 30), (56, 61), (42, 61), (44, y + 30)], M)
    parts.append(leg)
    # body: hunched forward
    body = Part(W, H, SKIN, round_px=9, tex=0.14, seed=4)
    body.h.ell(38, y + 12, 16, 15, M)
    body.h.ell(28, y - 2, 15, 13, M)
    parts.append(body)
    belly = Part(W, H, BELLY, round_px=6, tex=0.1, seed=5)
    belly.h.ell(33, y + 15, 9, 10, M)
    parts.append(belly)
    # mouth: wide open, jagged
    mouth = Part(W, H, MOUTH, round_px=3)
    mouth.h.poly([(12, y - 2), (34, y - 6), (40, y + 2), (36, y + 8), (16, y + 8)], M)
    parts.append(mouth)
    # arms: front claw reaching, back hand on the spear
    arm = Part(W, H, SKIN, round_px=3, tex=0.1, seed=6)
    arm.h.poly([(24, y + 6), (30, y + 8), (22, y + 18), (12, y + 22), (10, y + 18), (18, y + 14)], M)
    arm.h.poly([(46, y + 4), (52, y + 4), (sx + 2, y + 14), (sx - 2, y + 18), (48, y + 12)], M)
    parts.append(arm)
    for p in parts:
        img.alpha_composite(p.render())
    px = img.load()
    # eye: one big round eye high on the head, an angry brow ridge over it
    for dy in range(-3, 4):
        for dx in range(-3, 4):
            if dx * dx + dy * dy <= 10: px[30 + dx, y - 10 + dy] = rgb((230, 214, 96) if dy > -2 else (250, 240, 150))
    for dy in range(-2, 3): px[31, y - 10 + dy] = rgb((12, 8, 6))
    px[29, y - 12] = rgb((255, 255, 240))
    for dx in range(-4, 5):
        px[30 + dx, y - 14 + (1 if dx > 1 else 0) + (1 if dx > 3 else 0)] = rgb((24, 60, 56))
    # teeth, top and bottom
    for x in range(14, 36, 2):
        ty = int(round(y - 2 - (x - 12) * 0.18)) + 1
        px[x, ty] = rgb((244, 238, 214)); px[x, ty + 1] = rgb((196, 190, 170))
        bt = y + 7
        if x % 4 == 0: px[x + 1, bt] = rgb((244, 238, 214)); px[x + 1, bt - 1] = rgb((214, 206, 180))
    # spots and gills
    r = random.Random(7)
    for i in range(22):
        x, yy = r.randint(20, 52), r.randint(y - 8, y + 24)
        if px[x, yy][3] and px[x, yy][:3] in [tuple(c) for c in SKIN[1:4]]:
            px[x, yy] = rgb(SKIN[0])
    for g in range(3):
        for k in range(3): px[38 + g * 2, y - 2 + k] = rgb((18, 50, 46))
    # claws
    for (x, yy) in ((9, y + 18), (9, y + 21), (11, y + 23)):
        px[x, yy] = rgb((240, 232, 210))
    img = outline_sel(img, 0.22)
    wp = img.load()
    for k in range(12):
        x = 10 + k * 4 + round(math.sin(ph + k))
        yy = 62 - (k + int(t * 6)) % 2
        if 0 <= x < W - 1: wp[x, yy] = rgb((150, 210, 255)); wp[x + 1, 63] = rgb((70, 140, 200))
    return img


# ================================================================== GOBLIN
def goblin(t):
    W, H = 84, 76
    ph = t * 2 * math.pi
    bob = round(0.8 * math.sin(ph))
    SKIN = ramp((92, 140, 48), warm=(236, 255, 190), cool=(8, 18, 6))
    LEATH = ramp((100, 62, 36), warm=(255, 210, 160), cool=(14, 6, 8))
    CLOTH = ramp((120, 34, 30), cool=(16, 2, 8))
    PANTS = ramp((62, 58, 60), cool=(8, 6, 14))
    MET = ramp((140, 146, 158), warm=(255, 255, 255), cool=(8, 12, 24))
    BRASS = ramp((186, 136, 46), warm=(255, 240, 180), cool=(24, 12, 4))
    BOMB = ramp((40, 42, 52), warm=(190, 200, 230), cool=(4, 4, 10))
    cx = 40
    y = 28 + bob
    img = pix(W, H)
    parts = []
    # big wrench resting on his shoulder (our left)
    wr = Part(W, H, MET, round_px=2, seed=1)
    wr.h.poly([(16, y + 30), (19, y + 32), (32, y + 2), (29, y), ], M)
    wr.h.poly([(30, y - 12), (40, y - 8), (38, y - 2), (34, y - 4), (32, y + 2), (26, y - 2), (28, y - 8)], M)
    parts.append(wr)
    # legs and pointed boots
    leg = Part(W, H, PANTS, round_px=3)
    leg.h.poly([(cx - 9, y + 26), (cx - 1, y + 26), (cx - 2, y + 40), (cx - 9, y + 40)], M)
    leg.h.poly([(cx + 1, y + 26), (cx + 9, y + 26), (cx + 10, y + 40), (cx + 3, y + 40)], M)
    parts.append(leg)
    boot = Part(W, H, LEATH, round_px=3, seed=2)
    boot.h.poly([(cx - 10, y + 38), (cx - 1, y + 38), (cx - 1, 74), (cx - 18, 74), (cx - 16, 71)], M)
    boot.h.poly([(cx + 2, y + 38), (cx + 11, y + 38), (cx + 18, 71), (cx + 20, 74), (cx + 2, 74)], M)
    parts.append(boot)
    # torso: shirt, leather vest, scrap pauldron, belt
    shirt = Part(W, H, CLOTH, round_px=5)
    shirt.h.poly([(cx - 11, y + 8), (cx + 11, y + 8), (cx + 12, y + 28), (cx - 12, y + 28)], M)
    parts.append(shirt)
    vest = Part(W, H, LEATH, round_px=3, seed=3)
    vest.h.poly([(cx - 12, y + 8), (cx - 3, y + 8), (cx - 2, y + 28), (cx - 13, y + 28)], M)
    vest.h.poly([(cx + 3, y + 8), (cx + 12, y + 8), (cx + 13, y + 28), (cx + 2, y + 28)], M)
    parts.append(vest)
    arm = Part(W, H, SKIN, round_px=3, tex=0.08, seed=4)
    arm.h.poly([(cx - 12, y + 10), (cx - 8, y + 12), (cx - 14, y + 22), (22, y + 24), (19, y + 20), (cx - 16, y + 14)], M)
    arm.h.poly([(cx + 9, y + 12), (cx + 13, y + 10), (cx + 18, y + 18), (cx + 20, y + 26), (cx + 16, y + 28), (cx + 13, y + 20)], M)
    parts.append(arm)
    pad = Part(W, H, MET, round_px=4, tex=0.12, seed=5)
    pad.h.poly([(cx + 6, y + 6), (cx + 16, y + 6), (cx + 20, y + 14), (cx + 12, y + 16), (cx + 6, y + 12)], M)
    parts.append(pad)
    belt = Part(W, H, ramp((56, 36, 24)), round_px=1)
    belt.h.rect(cx - 13, y + 24, cx + 13, y + 28, M)
    belt.h.rect(cx + 6, y + 26, cx + 12, y + 33, M)    # a pouch
    parts.append(belt)
    buckle = Part(W, H, BRASS, round_px=1)
    buckle.h.rect(cx - 3, y + 23, cx + 3, y + 29, M)
    parts.append(buckle)
    # bomb in the right hand, hand over the wrench
    bomb = Part(W, H, BOMB, round_px=6)
    bomb.h.ell(cx + 22, y + 30, 7, 7, M)
    bomb.h.rect(cx + 20, y + 21, cx + 24, y + 24, M)
    parts.append(bomb)
    hands = Part(W, H, SKIN, round_px=3)
    hands.h.ell(21, y + 22, 3.5, 3.5, M)
    hands.h.ell(cx + 17, y + 28, 3.5, 3.5, M)
    parts.append(hands)
    # head: angular skull, long ears, hooked nose
    head = Part(W, H, SKIN, round_px=7, tex=0.08, seed=6)
    head.h.poly([(cx - 10, y - 14), (cx + 10, y - 14), (cx + 12, y - 2), (cx + 7, y + 8), (cx - 7, y + 8), (cx - 12, y - 2)], M)
    head.h.poly([(cx - 10, y - 8), (cx - 34, y - 22), (cx - 30, y - 16), (cx - 26, y - 14), (cx - 10, y + 0)], M)
    head.h.poly([(cx + 10, y - 8), (cx + 34, y - 24), (cx + 30, y - 16), (cx + 26, y - 14), (cx + 10, y + 0)], M)
    parts.append(head)
    nose = Part(W, H, SKIN, round_px=2, seed=7)
    nose.h.poly([(cx - 2, y - 6), (cx + 3, y - 6), (cx + 6, y + 2), (cx + 3, y + 4), (cx + 1, y + 2)], M)
    parts.append(nose)
    strap = Part(W, H, ramp((54, 36, 26)), round_px=1)
    strap.h.rect(cx - 12, y - 12, cx + 12, y - 9, M)
    parts.append(strap)
    gog = Part(W, H, BRASS, round_px=2)
    gog.h.ell(cx - 5, y - 12, 4.5, 4.5, M); gog.h.ell(cx + 5, y - 12, 4.5, 4.5, M)
    parts.append(gog)
    for p in parts:
        img.alpha_composite(p.render())
    px = img.load()
    # lenses
    for ox in (-5, 5):
        for dx in range(-2, 3):
            for dy in range(-2, 3):
                if dx * dx + dy * dy <= 5: px[cx + ox + dx, y - 12 + dy] = rgb((40, 120, 170) if dy > -1 else (120, 200, 240))
        px[cx + ox - 1, y - 13] = rgb((240, 255, 255))
    # narrow eyes under a furrowed brow
    for s in (-1, 1):
        ex = cx + s * 5
        px[ex - 1, y - 4] = rgb((250, 220, 60)); px[ex, y - 4] = rgb((250, 220, 60)); px[ex + s, y - 4] = rgb((20, 10, 0))
        for d in range(4): px[ex - 2 + d, y - 6 + (d if s < 0 else 3 - d) // 2] = rgb((40, 70, 20))
    # a sly, toothy grin with a gold tooth
    for x in range(cx - 6, cx + 7):
        my = y + 5 - (1 if x > cx + 3 else 0) - (1 if x < cx - 4 else 0)
        px[x, my] = rgb((36, 14, 10))
    for x in (cx - 4, cx - 1, cx + 2):
        px[x, y + 6] = rgb((240, 236, 210))
    px[cx + 4, y + 5] = rgb((255, 210, 70))
    # ear notches and rivets
    px[cx - 26, y - 17] = (0, 0, 0, 0); px[cx + 27, y - 18] = (0, 0, 0, 0)
    for (x, yy) in ((cx + 9, y + 9), (cx + 14, y + 9), (cx + 17, y + 13)):
        px[x, yy] = rgb((230, 236, 245))
    img = outline_sel(img, 0.22)
    sp = img.load()
    r = random.Random(int(t * 16))
    sp[cx + 22, y + 20] = rgb((120, 90, 60)); sp[cx + 23, y + 19] = rgb((120, 90, 60))
    for i in range(6):
        x = cx + 24 + r.randint(-2, 3); yy = y + 16 + r.randint(-3, 1)
        if 0 <= x < W and 0 <= yy < H: sp[x, yy] = rgb([(255, 250, 200), (255, 200, 60), (255, 120, 30)][i % 3])
    img.alpha_composite(glow_layer(W, H, [(cx + 24, y + 17, 5, 110)], (255, 200, 80)))
    return img


def frames(fn, n):
    return [fn(i / n) for i in range(n)]


def save_gif(fs, path, ms):
    big = [f.resize((f.width * SCALE, f.height * SCALE), Image.NEAREST) for f in fs]
    big[0].save(path, save_all=True, append_images=big[1:], duration=ms, loop=0, disposal=2, transparency=0, optimize=False)


if __name__ == "__main__":
    os.makedirs(os.path.join(os.path.dirname(os.path.abspath(__file__)), "previews"), exist_ok=True)
    root = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
    out = f"{root}/app/ui/img"
    os.makedirs(out, exist_ok=True)
    sets = {"ragnaros": (frames(ragnaros, 12), 90), "murloc": (frames(murloc, 8), 120), "goblin": (frames(goblin, 8), 110)}
    out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "previews")   # previews only; the app uses app_assets.py
    for name, (fs, ms) in sets.items():
        save_gif(fs, f"{out}/{name}.gif", ms)
    # a still preview on a dark backdrop: first frame of each, plus frame strip
    pv = Image.new("RGBA", (W := 1100, 520), (18, 22, 34, 255))
    x = 20
    for name, (fs, ms) in sets.items():
        f = fs[0].resize((fs[0].width * SCALE, fs[0].height * SCALE), Image.NEAREST)
        pv.alpha_composite(f, (x, 500 - f.height))
        x += f.width + 30
    pv.convert("RGB").save(os.path.join(os.path.dirname(os.path.abspath(__file__)), "previews", "chars_preview.png"))
    print("ok")
