"""Previews of the UI art: a mock of the HUD composited onto the before-screenshots, at 1080 and 1440.

    python engine/slice/assets_src/ui/preview.py

Reads engine/slice/content/ui/ (frames.txt and the PNGs) and the screenshots in
engine/slice/out/compare/ui/before_{1080,1440}/; writes engine/slice/out/ui_art/.

The 9-slice is drawn by the rules of ui/core/nine.ctx: corners `border * texel * scale` pixels
(nearest, never 0 unless 0), shrunk to their shares in a rectangle too small for them; every piece a
whole-pixel rectangle; each pixel sampled from the whole picture with linear filtering at its centre
(straight alpha, clamped at the picture's edge, so a cut reads its neighbours as the GPU does), then
blended over the scene in sRGB. Text is Pillow's, in the real fonts, at the sizes of STYLE.md.

The old HUD is removed from the screenshots first: the four shots taken from one camera
(02 to 05) fill each other's HUD rectangles, and what none of them shows clean (the location line)
is filled from the rows and columns around it.
"""
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
SLICE = os.path.normpath(os.path.join(HERE, '..', '..'))
CONTENT = os.path.join(SLICE, 'content', 'ui')
BEFORE = os.path.join(SLICE, 'out', 'compare', 'ui')
OUT = os.path.join(SLICE, 'out', 'ui_art')
FONTS = os.path.normpath(os.path.join(SLICE, '..', 'third_party', 'alegreya-5026800'))

# STYLE.md, Palette
TEXT = (242, 234, 219)
DIM = (185, 174, 154)
ACCENT = (240, 182, 92)
TITLE = (246, 200, 120)
SHADOW = (11, 8, 6)

# ---------------------------------------------------------------- the pictures
def load_frames():
    frames = {}
    with open(os.path.join(CONTENT, 'frames.txt')) as f:
        for line in f:
            if not line.strip() or line.startswith('#'):
                continue
            t = line.split()
            img = np.asarray(Image.open(os.path.join(CONTENT, t[1])).convert('RGBA'), dtype=np.float64) / 255.0
            frames[t[0]] = dict(img=img, border=tuple(int(v) for v in t[2:6]), texel=float(t[6]),
                                edges=t[7], center=t[8], pad=tuple(float(v) for v in t[9:13]))
    return frames


def length(v):
    """The length rule: nearest pixel, never 0 unless 0."""
    if v <= 0:
        return 0
    return max(1, int(np.floor(v + 0.5)))


def sample(img, sx0, sy0, sx1, sy1, w, h):
    """The picture's texel rectangle drawn into w x h pixels: linear filtering at pixel centres."""
    H, W = img.shape[:2]
    u = sx0 + (np.arange(w) + 0.5) / w * (sx1 - sx0) - 0.5
    v = sy0 + (np.arange(h) + 0.5) / h * (sy1 - sy0) - 0.5
    x0 = np.floor(u).astype(int); fx = u - x0
    y0 = np.floor(v).astype(int); fy = v - y0
    xa, xb = np.clip(x0, 0, W - 1), np.clip(x0 + 1, 0, W - 1)
    ya, yb = np.clip(y0, 0, H - 1), np.clip(y0 + 1, 0, H - 1)
    fx = fx[None, :, None]; fy = fy[:, None, None]
    top = img[ya][:, xa] * (1 - fx) + img[ya][:, xb] * fx
    bot = img[yb][:, xa] * (1 - fx) + img[yb][:, xb] * fx
    return top * (1 - fy) + bot * fy


def blend(dst, src, x, y):
    """Straight-alpha src over dst (float rgb 0..1) at x, y, clipped."""
    h, w = src.shape[:2]
    H, W = dst.shape[:2]
    cx0, cy0 = max(0, x), max(0, y)
    cx1, cy1 = min(W, x + w), min(H, y + h)
    if cx1 <= cx0 or cy1 <= cy0:
        return
    s = src[cy0 - y:cy1 - y, cx0 - x:cx1 - x]
    a = s[..., 3:4]
    dst[cy0:cy1, cx0:cx1] = s[..., :3] * a + dst[cy0:cy1, cx0:cx1] * (1 - a)


def split(total, a, b):
    """Corner pixels across `total`: shrunk to their shares when they do not fit (left/top first)."""
    if a + b <= total:
        return a, b
    if a + b == 0:
        return 0, 0
    first = -(-total * a // (a + b))
    return first, total - first


def draw_nine(dst, fr, x, y, w, h, scale, tint=(1, 1, 1, 1)):
    img = fr['img'] * np.array(tint)
    l, t, r, b = fr['border']
    H, W = img.shape[:2]
    k = fr['texel'] * scale
    pl, pr = split(w, length(l * k), length(r * k))
    pt, pb = split(h, length(t * k), length(b * k))
    xs = [(0, l, x, pl), (l, W - r, x + pl, w - pl - pr), (W - r, W, x + w - pr, pr)]
    ys = [(0, t, y, pt), (t, H - b, y + pt, h - pt - pb), (H - b, H, y + h - pb, pb)]
    for (sy0, sy1, dy, dh) in ys:
        for (sx0, sx1, dx, dw) in xs:
            if dw <= 0 or dh <= 0 or sx1 <= sx0 or sy1 <= sy0:
                continue
            blend(dst, sample(img, sx0, sy0, sx1, sy1, dw, dh), dx, dy)


def draw_image(dst, fr, cx, cy, scale, tint=(1, 1, 1, 1)):
    """A plain picture at its own size, centred on cx, cy (pixels)."""
    img = fr['img'] * np.array(tint)
    H, W = img.shape[:2]
    w, h = length(W * fr['texel'] * scale), length(H * fr['texel'] * scale)
    blend(dst, sample(img, 0, 0, W, H, w, h), int(round(cx - w / 2)), int(round(cy - h / 2)))


# ---------------------------------------------------------------- text
_fonts = {}


def font(face, px):
    key = (face, px)
    if key not in _fonts:
        name = {'body': 'AlegreyaSans-Medium.ttf', 'bold': 'AlegreyaSans-Bold.ttf',
                'title': 'AlegreyaSC-Bold.ttf'}[face]
        _fonts[key] = ImageFont.truetype(os.path.join(FONTS, name), px)
    return _fonts[key]


def text_width(face, size_px, s):
    return font(face, size_px).getlength(s)


def draw_text(dst, s, x, y, face, size_px, colour, scale, shadow=0.0, outline=0.0, glow=0.0,
              glow_colour=ACCENT, anchor='ls'):
    """Text at baseline (x, y) in pixels. shadow/outline/glow are strengths (STYLE.md, Type)."""
    H, W = dst.shape[:2]
    f = font(face, size_px)
    mask = Image.new('L', (W, H), 0)
    ImageDraw.Draw(mask).text((x, y), s, font=f, fill=255, anchor=anchor)
    m = np.asarray(mask, dtype=np.float64) / 255.0

    def paint(col, a):
        a = np.clip(a, 0, 1)[..., None]
        dst[:] = np.array(col) / 255.0 * a + dst * (1 - a)

    if glow > 0:
        g = np.asarray(mask.filter(ImageFilter.GaussianBlur(0.22 * size_px)), dtype=np.float64) / 255.0
        paint(glow_colour, g * glow * 1.6)
    if shadow > 0:
        off = max(1, int(round(1.0 * scale)))
        sh = Image.new('L', (W, H), 0)
        ImageDraw.Draw(sh).text((x, y + off), s, font=f, fill=255, anchor=anchor,
                                stroke_width=max(1, int(round(0.6 * scale))), stroke_fill=255)
        sh = sh.filter(ImageFilter.GaussianBlur(0.9 * scale))
        paint(SHADOW, np.asarray(sh, dtype=np.float64) / 255.0 * shadow)
    if outline > 0:
        ol = Image.new('L', (W, H), 0)
        ImageDraw.Draw(ol).text((x, y), s, font=f, fill=255, anchor=anchor,
                                stroke_width=max(1, int(round(outline * scale))), stroke_fill=255)
        paint(SHADOW, np.asarray(ol, dtype=np.float64) / 255.0 * 0.92)
    paint(colour, m)


def wrap(s, face, px, width):
    words, lines, cur = s.split(), [], ''
    for wd in words:
        t = (cur + ' ' + wd).strip()
        if cur and text_width(face, px, t) > width:
            lines.append(cur)
            cur = wd
        else:
            cur = t
    if cur:
        lines.append(cur)
    return lines


# ---------------------------------------------------------------- clean plates
# The old HUD's rectangles in 1080 pixels (x0, y0, x1, y1), by shot.
LOC = (18, 20, 345, 82)
HINT = (300, 1014, 1640, 1072)
CROSS = (930, 512, 990, 568)
PROMPT = (676, 616, 1244, 680)
TOAST4 = (596, 266, 1324, 340)
QUEST4 = (1328, 26, 1894, 170)
DIALOG3 = (296, 684, 1624, 1040)
INV5 = (26, 470, 514, 610)
TOAST1 = (464, 266, 1456, 340)
SHOTS_A = [('02_prompt', [LOC, HINT, CROSS, PROMPT]),
           ('03_dialogue', [LOC, DIALOG3]),
           ('04_quest_tracker', [LOC, HINT, CROSS, PROMPT, TOAST4, QUEST4]),
           ('05_inventory_empty', [LOC, HINT, CROSS, PROMPT, TOAST4, QUEST4, INV5])]
SHOTS_C = [('01_start_toast', [LOC, HINT, CROSS, TOAST1])]


def inpaint(img, hole):
    """Fill each hole's column runs with the rows mirrored from above (top half) and below (bottom
    half), cross-faded over the middle: the scene's own texture, not a smear."""
    out = img.copy()
    H = hole.shape[0]
    for x in np.unique(np.nonzero(hole)[1]):
        col = hole[:, x]
        y = 0
        while y < H:
            if not col[y]:
                y += 1
                continue
            y1 = y
            while y1 < H and col[y1]:
                y1 += 1
            n = y1 - y
            k = np.arange(n)
            up = out[np.clip(y - 1 - k, 0, H - 1), x]          # mirrored from above
            dn = out[np.clip(y1 + (n - 1 - k), 0, H - 1), x]   # mirrored from below
            if y == 0:
                up = dn
            if y1 == H:
                dn = up
            t = np.clip((k + 0.5) / n * 2 - 0.5, 0, 1)[:, None]
            out[y:y1, x] = up * (1 - t) + dn * t
            y = y1
    return out


def clean_plate(size, shots):
    s = size / 1080.0
    imgs, masks = [], []
    for name, rects in shots:
        im = np.asarray(Image.open(os.path.join(BEFORE, f'before_{size}', name + '.png')).convert('RGB'),
                        dtype=np.float64) / 255.0
        m = np.zeros(im.shape[:2], bool)
        for (x0, y0, x1, y1) in rects:
            m[int(y0 * s):int(np.ceil(y1 * s)), int(x0 * s):int(np.ceil(x1 * s))] = True
        imgs.append(im); masks.append(m)
    out = imgs[0].copy()
    hole = masks[0].copy()
    for im, m in zip(imgs[1:], masks[1:]):
        take = hole & ~m
        out[take] = im[take]
        hole &= m
    return inpaint(out, hole)


# ---------------------------------------------------------------- HUD pieces (positions in units)
class Hud:
    def __init__(self, dst, frames, size):
        self.d = dst
        self.f = frames
        self.s = size / 720.0          # pixels a unit
        self.W = dst.shape[1] / self.s  # screen width in units

    def px(self, u):
        return int(round(u * self.s))

    def fs(self, units):
        return max(1, int(round(units * self.s)))

    def nine(self, name, x, y, w, h, tint=(1, 1, 1, 1)):
        draw_nine(self.d, self.f[name], self.px(x), self.px(y), self.px(x + w) - self.px(x),
                  self.px(y + h) - self.px(y), self.s, tint)

    def text(self, s, x, y, face, size, colour, **kw):
        draw_text(self.d, s, x * self.s, y * self.s, face, self.fs(size), colour, self.s, **kw)

    def tw(self, s, face, size):
        return text_width(face, self.fs(size), s) / self.s

    def keycap(self, label, x, y, size=13):
        """A key cap with its left at x and its top at y; returns its width in units."""
        fr = self.f['keycap']
        pl, pt, pr, pb = fr['pad']
        h = fr['img'].shape[0] * fr['texel']
        w = max(fr['img'].shape[1] * fr['texel'], self.tw(label, 'bold', size) + pl + pr + 2)
        self.nine('keycap', x, y, w, h)
        face_h = h - pt - pb
        self.text(label, x + w / 2, y + pt + face_h / 2 + 0.5, 'bold', size, (43, 29, 18), anchor='mm')
        return w

    def location(self, name, when):
        self.text(name, 22, 34, 'title', 19, TITLE, shadow=1.0)
        self.text(when, 22, 53, 'body', 14, (222, 212, 194), shadow=1.0)

    def toast(self, msg, cy=202):
        fr = self.f['toast']
        pl, pt, pr, pb = fr['pad']
        size = 17
        w = self.tw(msg, 'body', size) + pl + pr
        h = size * 1.25 + pt + pb
        x = (self.W - w) / 2
        y = cy - h / 2
        self.nine('toast', x, y, w, h)
        self.text(msg, self.W / 2, y + pt + size * 0.95, 'body', size, TEXT, anchor='ms')

    def crosshair(self, target):
        c = self.W / 2, 360.0
        tint = (ACCENT[0] / 255, ACCENT[1] / 255, ACCENT[2] / 255, 1) if target else (1, 1, 1, 1)
        draw_image(self.d, self.f['crosshair_dot'], c[0] * self.s, c[1] * self.s, self.s, tint)
        if target:
            o = 11
            for name, dx, dy in [('reticle_tl', -o, -o), ('reticle_tr', o, -o),
                                 ('reticle_bl', -o, o), ('reticle_br', o, o)]:
                draw_image(self.d, self.f[name], (c[0] + dx) * self.s, (c[1] + dy) * self.s, self.s, tint)

    def prompt(self, key, msg):
        fr = self.f['toast']
        pl, pt, pr, pb = fr['pad']
        size = 17
        kw = max(20, self.tw(key, 'bold', 13) + 12)
        w = kw + 8 + self.tw(msg, 'body', size) + pl + pr
        h = 22 + pt + pb
        x = (self.W - w) / 2
        y = 360 + 54 - h / 2
        self.nine('toast', x, y, w, h)
        self.keycap(key, x + pl, y + pt)
        self.text(msg, x + pl + kw + 8, y + pt + 16, 'body', size, TEXT)

    def hint(self, items):
        size = 13
        widths = [max(20, self.tw(k, 'bold', 13) + 12) + 5 + self.tw(lbl, 'body', size) for k, lbl in items]
        total = sum(widths) + 18 * (len(items) - 1)
        x = (self.W - total) / 2
        y = 720 - 20 - 22
        for (k, lbl), w in zip(items, widths):
            kw = self.keycap(k, x, y)
            self.text(lbl, x + kw + 5, y + 15.5, 'body', size, TEXT, shadow=1.0)
            x += w + 18

    def quest(self, title, objective):
        fr = self.f['panel']
        pl, pt, pr, pb = fr['pad']
        w = 300
        lines = wrap(objective, 'body', self.fs(15), (w - pl - pr) * self.s)
        h = pt + 12 + 6 + 22 + 4 + len(lines) * 20 + pb - 4
        x = self.W - 20 - w
        y = 20
        self.nine('panel', x, y, w, h)
        cy = y + pt + 10
        self.text('QUEST', x + pl, cy, 'title', 12, ACCENT)
        cy += 24
        self.text(title, x + pl, cy, 'title', 21, TITLE)
        cy += 8
        for ln in lines:
            cy += 20
            self.text(ln, x + pl, cy, 'body', 15, TEXT)

    def dialogue(self, speaker, line, choices, states):
        fr = self.f['panel']
        pl, pt, pr, pb = fr['pad']
        w = 860
        size = 17
        lead = size * 1.4
        lines = wrap(line, 'body', self.fs(size), (w - pl - pr) * self.s)
        row = 30
        h = pt + 26 + len(lines) * lead + 18 + len(choices) * (row + 3) + pb
        x = (self.W - w) / 2
        y = 720 - 20 - h
        self.nine('panel', x, y, w, h)
        cy = y + pt + 20
        self.text(speaker, x + pl, cy, 'title', 24, TITLE, shadow=0.6)
        cy += 6
        for ln in lines:
            cy += lead
            self.text(ln, x + pl, cy, 'body', size, TEXT)
        cy += 8
        self.nine('divider', x + pl - 4, cy, w - pl - pr + 8, 8)
        cy += 12
        for i, (c, st) in enumerate(zip(choices, states)):
            cfr = self.f['choice_' + st]
            cpl = cfr['pad'][0]
            self.nine('choice_' + st, x + pl - 6, cy, w - pl - pr + 12, row)
            kx = x + pl - 6 + cpl
            self.keycap(str(i + 1), kx, cy + (row - 22) / 2)
            colour = TEXT if st != 'normal' else (226, 218, 203)
            self.text(c, kx + 20 + 9, cy + row / 2 + 5.5, 'body', size, colour)
            cy += row + 3

    def inventory(self, items):
        fr = self.f['panel']
        pl, pt, pr, pb = fr['pad']
        w = 300
        row = 26
        h = pt + 30 + 12 + max(1, len(items)) * row + pb - 4
        x = 20
        y = 360 - h / 2
        self.nine('panel', x, y, w, h)
        cy = y + pt + 21
        self.text('Inventory', x + pl, cy, 'title', 24, TITLE, shadow=0.6)
        self.keycap('Tab', x + w - pr - 30, cy - 18)
        cy += 6
        self.nine('divider', x + pl - 4, cy, w - pl - pr + 8, 8)
        cy += 8
        if not items:
            cy += row
            self.text('Nothing yet', x + pl, cy - 7, 'body', 16, DIM)
        for name, count in items:
            cy += row
            bx, by = (x + pl + 3) * self.s, (cy - 12) * self.s
            r = 3.2 * self.s
            m = Image.new('L', (self.d.shape[1], self.d.shape[0]), 0)
            ImageDraw.Draw(m).polygon([(bx, by - r * 1.3), (bx + r, by), (bx, by + r * 1.3), (bx - r, by)], fill=255)
            a = np.asarray(m, dtype=np.float64)[..., None] / 255.0
            self.d[:] = np.array(ACCENT) / 255.0 * a + self.d * (1 - a)
            self.text(name, x + pl + 13, cy - 6.5, 'body', 16, TEXT)
            self.text(count, x + w - pr, cy - 6.5, 'bold', 16, ACCENT, anchor='rs')

    def banner(self, label, title, cy=150):
        fr = self.f['banner']
        pl, pt, pr, pb = fr['pad']
        size = 30
        h = fr['img'].shape[0] * fr['texel']
        w = max(fr['img'].shape[1] * fr['texel'], self.tw(title, 'title', size) + pl + pr + 16)
        x = (self.W - w) / 2
        y = cy - h / 2
        self.nine('banner', x, y, w, h)
        self.text(label, self.W / 2, y + pt + 9, 'title', 12, ACCENT, anchor='ms')
        self.text(title, self.W / 2, y + h - pb - 3, 'title', size, TITLE, outline=1.0, glow=0.35, anchor='ms')


# ---------------------------------------------------------------- scenes
CONTROLS = [('W A S D', 'move'), ('Shift', 'run'), ('Space', 'jump'), ('E', 'use'), ('Tab', 'items'),
            ('F5', 'save'), ('F9', 'load')]
LINE = ("Another traveller. Road's quiet tonight, but the old mine isn't. I lost my lantern in there "
        "when something in the dark woke up. Bring it back?")


def scene_explore(h):
    h.location("Warden's Outpost", 'Day 1, 06:07')
    h.quest('The Lost Lantern', "Find Mara's lantern in the old mine, west of the outpost.")
    h.toast('New quest: The Lost Lantern')
    h.crosshair(True)
    h.prompt('E', 'Talk to Warden Mara')
    h.hint(CONTROLS)


def scene_dialogue(h):
    h.location("Warden's Outpost", 'Day 1, 06:07')
    h.quest('The Lost Lantern', "Find Mara's lantern in the old mine, west of the outpost.")
    h.dialogue('Warden Mara', LINE, ["I'll bring it back.", "What's down there?", 'Not my problem.'],
               ['normal', 'hovered', 'pressed'])


def scene_items(h):
    h.location("Warden's Outpost", 'Day 1, 06:01')
    h.banner('QUEST COMPLETE', 'The Lost Lantern')
    h.inventory([('Old coin', 'x5'), ('Lantern oil', 'x2'), ("Mara's lantern", '')])
    h.crosshair(False)
    h.hint(CONTROLS[:5])


def scene_valley(h):
    h.location('The Valley', 'Day 1, 06:00')
    h.toast('Someone is by the fire at the outpost.')
    h.crosshair(False)
    h.dialogue('Warden Mara', "Fire's warm and the lantern's home. Sit a while, if you like. "
               "The valley keeps its own hours.", ['Goodnight, Warden.'], ['hovered'])


SCENES = [('explore', SHOTS_A, scene_explore), ('dialogue', SHOTS_A, scene_dialogue),
          ('items', SHOTS_A, scene_items), ('valley', SHOTS_C, scene_valley)]


def contact_sheet(frames):
    """Every small frame at 4x on a checkerboard; scenery has preview_menu.py."""
    pad, zoom = 24, 4
    tiles = []
    for name, fr in frames.items():
        if name.startswith('backdrop_') or name in ('lantern_glow', 'vignette'):
            continue
        im = Image.fromarray(np.clip(fr['img'] * 255 + 0.5, 0, 255).astype(np.uint8), 'RGBA')
        im = im.resize((im.width * zoom, im.height * zoom), Image.NEAREST)
        tiles.append((name, fr, im))
    W = 1400
    x = y = pad
    rowh = 0
    places = []
    for name, fr, im in tiles:
        if x + im.width + pad > W:
            x = pad; y += rowh + pad + 22; rowh = 0
        places.append((x, y, name, fr, im))
        x += im.width + pad
        rowh = max(rowh, im.height)
    H = y + rowh + pad + 22
    yy, xx = np.mgrid[0:H, 0:W]
    chk = np.where(((xx // 16) + (yy // 16)) % 2 == 0, 200, 150).astype(np.uint8)
    sheet = Image.fromarray(np.stack([chk] * 3, -1), 'RGB').convert('RGBA')
    d = ImageDraw.Draw(sheet)
    f = font('bold', 15)
    for (x, y, name, fr, im) in places:
        sheet.alpha_composite(im, (x, y + 20))
        l, t, r, b = fr['border']
        d.text((x, y), f"{name} {fr['img'].shape[1]}x{fr['img'].shape[0]} [{l} {t} {r} {b}]", font=f, fill=(20, 20, 20))
        # the cut lines
        for cx in (l, fr['img'].shape[1] - r):
            if 0 < cx < fr['img'].shape[1]:
                d.line([(x + cx * zoom, y + 20), (x + cx * zoom, y + 20 + im.height)], fill=(0, 160, 255, 160))
        for cy in (t, fr['img'].shape[0] - b):
            if 0 < cy < fr['img'].shape[0]:
                d.line([(x, y + 20 + cy * zoom), (x + im.width, y + 20 + cy * zoom)], fill=(0, 160, 255, 160))
    sheet.convert('RGB').save(os.path.join(OUT, 'contact_sheet.png'))


def stretch_test(frames):
    """Each frame at a few sizes (one smaller than its corners, to see them squeeze) on sand and
    on sky, at the 1080 and 1440 scales."""
    cases = [('panel', 140, 50), ('panel', 260, 120), ('toast', 220, 36), ('banner', 300, 80),
             ('choice_normal', 200, 30), ('choice_hovered', 200, 30), ('choice_pressed', 200, 30),
             ('keycap', 20, 22), ('keycap', 44, 22), ('divider', 260, 8)]
    for size in (1080, 1440):
        s = size / 720.0
        Wu, Hu = 600, 520
        d = np.zeros((int(Hu * s), int(Wu * s), 3))
        half = d.shape[1] // 2
        d[:, :half] = np.array([214, 168, 110]) / 255.0  # sand
        d[:, half:] = np.array([110, 150, 200]) / 255.0  # sky
        hud = Hud(d, frames, size)
        ys = [8, 8]
        for name, ww, hh in cases:
            for col in (0, 1):
                hud.nine(name, 8 + col * Wu / 2, ys[col], ww, hh)
            ys = [ys[0] + hh + 8, ys[1] + hh + 8]
            if ys[0] + 40 > Hu:
                break
        Image.fromarray(np.clip(d * 255 + 0.5, 0, 255).astype(np.uint8)).save(
            os.path.join(OUT, f'stretch_{size}.png'))


def main():
    os.makedirs(OUT, exist_ok=True)
    frames = load_frames()
    contact_sheet(frames)
    stretch_test(frames)
    plates = {}
    for size in (1080, 1440):
        for name, shots, fn in SCENES:
            key = (size, shots[0][0])
            if key not in plates:
                plates[key] = clean_plate(size, shots)
                Image.fromarray(np.clip(plates[key] * 255 + 0.5, 0, 255).astype(np.uint8)).save(
                    os.path.join(OUT, f'plate_{shots[0][0]}_{size}.png'))
            d = plates[key].copy()
            fn(Hud(d, frames, size))
            Image.fromarray(np.clip(d * 255 + 0.5, 0, 255).astype(np.uint8)).save(
                os.path.join(OUT, f'{name}_{size}.png'))
            print('wrote', name, size)


if __name__ == '__main__':
    main()
