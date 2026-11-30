"""Makes every UI picture in engine/slice/content/ui/ and its frames.txt (STYLE.md in this folder).

    python engine/slice/assets_src/ui/make_art.py

Deterministic: the same script gives the same bytes. Each picture is a function below; FRAMES is
the contract the programmers read (frames.txt is written from it, never by hand).
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from uiart import P, Canvas, blur, outline, metal, rivet, flame  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, '..', '..', 'content', 'ui'))

TEXEL = 0.5  # logical units a texel for every picture: 1 px at 1440 lines, 0.75 px at 1080


def brass_frame_line(c, x0, y0, x1, y1, t):
    """The frame's metal band: an ink rim outside and in, brass between, bevel-lit."""
    band = c.ring(x0, y0, x1, y1, t)
    c.over(P['ink'], c.ring(x0 - 1.5, y0 - 1.5, x1 + 1.5, y1 + 1.5, t + 3.0))
    c.over(metal(c, band, P['brass'], P['brass_hi'], P['brass_lo'], bevel=0.7), band)


def drop_shadow(c, x0, y0, x1, y1, sigma, alpha, dy=1.5):
    c.under(P['shadow'], blur(c.rect(x0, y0 + dy, x1, y1 + dy), sigma), alpha)


def axis_falloff(c, x0, y0, x1, y1, width):
    """1 at the box's sides, falling to 0 `width` texels in; per axis, so seam-safe."""
    gx = np.clip(1 - np.minimum(c.x - x0, x1 - c.x) / width, 0, 1) ** 2
    gy = np.clip(1 - np.minimum(c.y - y0, y1 - c.y) / width, 0, 1) ** 2
    return 1 - np.outer(1 - gy, 1 - gx)


# ---------------------------------------------------------------- panel
def panel():
    """Dialogue, inventory, quest tracker: smoked-timber dark, a brass band, bolted corner plates."""
    W = H = 160
    c = Canvas(W, H)
    o = 6  # the frame's outer edge, texels in from the picture's edge (the shadow lives outside)
    drop_shadow(c, o, o, W - o, H - o, 2.4, 0.55)
    # the centre: dark, a little darker against the frame
    inner = c.rect(o + 1, o + 1, W - o - 1, H - o - 1)
    fall = axis_falloff(c, o, o, W - o, H - o, 16)
    c.over(P['fill'], inner, 0.82)
    c.over(P['ink'], inner * fall, 0.35)
    # a faint warm hairline inside the band: lamp light caught on the inner lip
    c.over(P['amber'], c.ring(o + 9, o + 9, W - o - 9, H - o - 9, 1.0), 0.16)
    brass_frame_line(c, o + 2, o + 2, W - o - 2, H - o - 2, 3.0)
    # the corner plates: an L bracket with a chamfered nose and pointed arms
    tl = c.poly([(10, 3), (32, 3), (46, 10.5), (32, 18), (18, 18), (18, 32),
                 (10.5, 46), (3, 32), (3, 10)])
    plates = c.mirror4(tl)
    c.over(P['ink'], outline(plates, 1.5))
    c.over(metal(c, plates, P['brass'], P['brass_hi'], P['brass_lo'], bevel=1.2), plates)
    def at4(x, y):
        return [(x, y), (W - x, y), (x, H - y), (W - x, H - y)]
    for (cx, cy) in at4(10.5, 10.5):
        rivet(c, cx, cy, 3.0)
    for (cx, cy) in at4(28, 10.5) + at4(10.5, 28):
        rivet(c, cx, cy, 1.8)
    # the lantern flame tucked inside each corner
    for (cx, cy) in at4(25, 25):
        flame(c, cx, cy, 3.0, 4.4, glow=0.25)
    return c


# ---------------------------------------------------------------- toast
def toast():
    """Notices and the interaction prompt: lighter, a thin band and a brass stud at each corner."""
    W = H = 64
    c = Canvas(W, H)
    o = 4
    drop_shadow(c, o, o, W - o, H - o, 1.8, 0.45, dy=1.0)
    inner = c.rect(o + 1, o + 1, W - o - 1, H - o - 1)
    c.over(P['fill'], inner, 0.76)
    c.over(P['ink'], inner * axis_falloff(c, o, o, W - o, H - o, 8), 0.25)
    brass_frame_line(c, o + 1.5, o + 1.5, W - o - 1.5, H - o - 1.5, 2.0)
    studs = c.mirror4(c.diamond(7.5, 7.5, 5.0, 5.0))
    c.over(P['ink'], outline(studs, 1.1))
    c.over(metal(c, studs, P['brass'], P['brass_hi'], P['brass_lo'], bevel=0.9), studs)
    for (cx, cy) in [(7.5, 7.5), (W - 7.5, 7.5), (7.5, H - 7.5), (W - 7.5, H - 7.5)]:
        rivet(c, cx, cy, 1.4)
    return c


# ---------------------------------------------------------------- banner
BAN_W, BAN_H = 320, 160
BAN_L, BAN_T = 84, 78  # borders; the middle rows are 78..82 only: the banner is drawn at its own height


def banner():
    """Quest complete: a dark plaque with brass rules on a red-ochre ribbon with swallowtail ends."""
    W, H = BAN_W, BAN_H
    c = Canvas(W, H)
    px0, px1 = 46, W - 46          # the plaque's ends
    py0, py1 = 22, H - 22          # its top and bottom
    ry0, ry1 = 46, H - 46          # the ribbon's band
    mid0, mid1 = BAN_T, H - BAN_T  # rows that must be uniform
    # the ribbon: band with a swallowtail notch at each end, darker where it goes under the plaque
    tail = c.poly([(3, ry0), (px0 + 2, ry0), (px0 + 2, ry1), (3, ry1), (19, mid1), (19, mid0)])
    ribbon = np.maximum(tail, tail[:, ::-1])
    c.under(P['shadow'], np.roll(blur(ribbon, 2.0), 12, axis=0), 0.5)
    X = np.outer(np.ones(c.H), c.x)
    fold = np.clip((np.minimum(X, W - X) - (px0 - 14)) / 14, 0, 1)
    col = P['ochre'] + (P['ochre_lo'] - P['ochre']) * (fold[..., None] * 0.8)
    c.over(P['ink'], outline(ribbon, 1.2), 0.9)
    c.over(col, ribbon)
    # a lighter stripe along the ribbon's top and a darker one along its bottom (the cloth's turned edge)
    c.over(P['ochre_hi'], ribbon * c.rect(0, ry0 + 1.5, W, ry0 + 4.5), 0.8)
    c.over(P['ochre_lo'], ribbon * c.rect(0, ry1 - 4.5, W, ry1 - 1.5), 0.8)
    # the plaque
    drop_shadow(c, px0, py0, px1, py1, 2.6, 0.6, dy=2.0)
    inner = c.rect(px0 + 1, py0 + 1, px1 - 1, py1 - 1)
    c.over(P['fill'], inner, 0.9)
    c.over(P['ink'], inner * axis_falloff(c, px0, py0, px1, py1, 18), 0.35)
    brass_frame_line(c, px0 + 2, py0 + 2, px1 - 2, py1 - 2, 3.0)
    # a second, thinner rule inside, top and bottom only (the plaque's ends stay plain for the title)
    rule = c.rect(px0 + 16, py0 + 11, px1 - 16, py0 + 12.5) + c.rect(px0 + 16, py1 - 12.5, px1 - 16, py1 - 11)
    c.over(P['brass'], rule, 0.75)
    c.over(P['amber'], c.ring(px0 + 8, py0 + 8, px1 - 8, py1 - 8, 1.0) * (1 - rule), 0.10)
    # corner plates as the panel's, smaller, and the flame at the ends of each rule
    tl = c.poly([(px0 - 3, py0 + 4), (px0 + 4, py0 - 3), (px0 + 22, py0 - 3), (px0 + 31, py0 + 3.5),
                 (px0 + 22, py0 + 10), (px0 + 10, py0 + 10), (px0 + 10, py0 + 20), (px0 + 3.5, py0 + 27),
                 (px0 - 3, py0 + 20)])
    plates = c.mirror4(tl)
    c.over(P['ink'], outline(plates, 1.4))
    c.over(metal(c, plates, P['brass'], P['brass_hi'], P['brass_lo'], bevel=1.1), plates)
    for (cx, cy) in [(px0 + 3.5, py0 + 3.5), (px1 - 3.5, py0 + 3.5), (px0 + 3.5, py1 - 3.5), (px1 - 3.5, py1 - 3.5)]:
        rivet(c, cx, cy, 2.4)
    for (cx, cy) in [(px0 + 11, py0 + 11.75), (px1 - 11, py0 + 11.75),
                     (px0 + 11, py1 - 11.75), (px1 - 11, py1 - 11.75)]:
        flame(c, cx, cy, 2.4, 3.2, glow=0.25)
    return c


# ---------------------------------------------------------------- choice rows
CH_W, CH_H, CH_B = 64, 48, 14


def choice(state):
    """A dialogue choice's row: quiet when idle, lit and bracketed when hovered, sunk when pressed."""
    W, H = CH_W, CH_H
    c = Canvas(W, H)
    o = 3
    box = c.rrect(o, o, W - o, H - o, 4.0)
    if state == 'normal':
        # a faint wash and a rule under the row, so a list of choices reads as lines on a ledger
        c.over(P['text'], box, 0.035)
        c.over(P['brass'], c.rect(o + 6, H - o - 1.5, W - o - 6, H - o), 0.3)
        return c
    lit = state == 'hovered'
    ring = np.clip(box - c.rrect(o + 1.5, o + 1.5, W - o - 1.5, H - o - 1.5, 2.5), 0, 1)
    if lit:
        c.over(P['amber'], blur(box, 1.2) * (1 - box), 0.35)   # lamp glow just outside the row
        c.over(P['amber'], box, 0.22)
        c.over(metal(c, ring, P['brass_hi'], np.array([1.0, 0.92, 0.7]), P['brass'], bevel=0.6), ring)
    else:
        c.over(P['ink'], box, 0.55)
        c.over(P['amber'], box, 0.08)
        # a shadow along the top inside, as if the row sank under the finger
        c.over(P['ink'], box * np.outer(np.clip(1 - (c.y - o) / 7, 0, 1), np.ones(c.W)), 0.55)
        c.over(metal(c, ring, P['brass'], P['brass_hi'], P['brass_lo'], bevel=0.6) * 0.7, ring)
    # the lantern bar on the left: the selected row's tell
    bar = c.rrect(o + 4, o + 7, o + 7, H - o - 7, 1.2)
    c.over(P['amber'], blur(bar, 1.6), 0.5 if lit else 0.2)
    c.over(P['flame'] if lit else P['amber'] * 0.8, bar)
    return c


# ---------------------------------------------------------------- keycap
KC_W, KC_H = 40, 44


def keycap():
    """The little key a letter sits on: a parchment-ivory face, a darker lip below, an ink rim."""
    W, H = KC_W, KC_H
    c = Canvas(W, H)
    o = 2
    lip = c.rrect(o, o + 3, W - o, H - o, 6.0)
    face = c.rrect(o + 1.5, o + 1.5, W - o - 1.5, H - o - 6.5, 5.0)
    c.under(P['shadow'], blur(c.rrect(o, o + 4, W - o, H - o + 1, 6.0), 1.2), 0.45)
    c.over(P['ink'], outline(np.maximum(lip, face), 1.2))
    c.over(P['parch_lo'], lip)
    c.over(P['ink'], lip * np.outer(np.clip((c.y - (H - o - 7)) / 6, 0, 1), np.ones(c.W)), 0.35)
    c.over(P['parch'], face)
    # a lighter top edge on the face (worn, lit), per axis
    c.over(np.array([1.0, 0.96, 0.86]), face * np.outer(np.clip(1 - (c.y - (o + 1.5)) / 4, 0, 1), np.ones(c.W)), 0.45)
    return c


# ---------------------------------------------------------------- divider
DV_W, DV_H, DV_L = 192, 16, 56


def divider():
    """A 3-slice rule: a brass line that stretches, ending each side in a flame and a tapering tip."""
    W, H = DV_W, DV_H
    c = Canvas(W, H)
    cy = H / 2
    line = c.rect(0, cy - 1.0, W, cy + 1.0)
    # taper the line towards each tip (the ends only: x < 46 and x > W - 46 are inside the borders)
    X = np.outer(np.ones(c.H), c.x)
    reach = np.minimum(X, W - X)
    taper = np.clip((reach - 3) / 30, 0, 1)
    line = line * c.rect(0, 0, W, H)  # keep shape
    thick = c.poly([(3, cy), (33, cy - 1.0), (33, cy + 1.0)])
    thick = np.maximum(thick, thick[:, ::-1])
    line = np.where(reach < 33, thick, line)
    c.over(P['shadow'], np.roll(line, 8, axis=0), 0.55)
    c.over(P['brass'], line, 0.95)
    c.over(P['brass_hi'], line * c.rect(0, cy - 1.0, W, cy - 0.25), 0.6 * taper)
    for x in (24, W - 24):
        flame(c, x, cy, 3.2, 4.6, glow=0.3)
    for x in (37, W - 37):
        c.over(P['ink'], c.disc(x, cy, 2.2))
        c.over(P['brass_hi'], c.disc(x, cy, 1.3))
    return c


# ---------------------------------------------------------------- crosshair
def crosshair_dot():
    """The dot: a light core in a dark rim. Drawn with the HUD's tint: white idle, amber on a target."""
    c = Canvas(12, 12)
    c.over(P['ink'], c.disc(6, 6, 4.4), 0.75)
    c.over(np.array([1.0, 1.0, 1.0]), c.disc(6, 6, 2.4))
    return c


def reticle(corner):
    """One corner bracket shown round a target: a light L in a dark rim, tinted amber by the HUD."""
    c = Canvas(16, 16)
    L = np.maximum(c.rect(2.5, 2.5, 13.5, 5.5), c.rect(2.5, 2.5, 5.5, 13.5))
    if 'r' in corner:
        L = L[:, ::-1]
    if 'b' in corner:
        L = L[::-1, :]
    c.over(P['ink'], outline(L, 1.3), 0.8)
    c.over(np.array([1.0, 1.0, 1.0]), L)
    return c


# ---------------------------------------------------------------- the contract
# name, picture function, border left top right bottom (texels), texel (units), edges, center,
# content padding left top right bottom (units, from the picture's outer edge)
FRAMES = [
    ('panel', panel, (56, 56, 56, 56), TEXEL, 'stretch', 'stretch', (20, 16, 20, 16)),
    ('toast', toast, (20, 20, 20, 20), TEXEL, 'stretch', 'stretch', (14, 10, 14, 10)),
    ('banner', banner, (BAN_L, BAN_T, BAN_L, BAN_T), TEXEL, 'stretch', 'stretch', (34, 20, 34, 20)),
    ('choice_normal', lambda: choice('normal'), (CH_B, CH_B, CH_B, CH_B), TEXEL, 'stretch', 'stretch', (8, 4, 8, 4)),
    ('choice_hovered', lambda: choice('hovered'), (CH_B, CH_B, CH_B, CH_B), TEXEL, 'stretch', 'stretch', (8, 4, 8, 4)),
    ('choice_pressed', lambda: choice('pressed'), (CH_B, CH_B, CH_B, CH_B), TEXEL, 'stretch', 'stretch', (8, 4, 8, 4)),
    ('keycap', keycap, (14, 12, 14, 16), TEXEL, 'stretch', 'stretch', (5, 2, 5, 4)),
    ('divider', divider, (DV_L, 0, DV_L, 0), TEXEL, 'stretch', 'stretch', (0, 0, 0, 0)),
    ('crosshair_dot', crosshair_dot, (0, 0, 0, 0), TEXEL, 'stretch', 'stretch', (0, 0, 0, 0)),
    ('reticle_tl', lambda: reticle('tl'), (0, 0, 0, 0), TEXEL, 'stretch', 'stretch', (0, 0, 0, 0)),
    ('reticle_tr', lambda: reticle('tr'), (0, 0, 0, 0), TEXEL, 'stretch', 'stretch', (0, 0, 0, 0)),
    ('reticle_bl', lambda: reticle('bl'), (0, 0, 0, 0), TEXEL, 'stretch', 'stretch', (0, 0, 0, 0)),
    ('reticle_br', lambda: reticle('br'), (0, 0, 0, 0), TEXEL, 'stretch', 'stretch', (0, 0, 0, 0)),
]

HEADER = """\
# The UI's 9-slice pictures (engine/slice/assets_src/ui/STYLE.md; made by make_art.py, never edited by hand).
# One line a picture:
#   name file left top right bottom texel edges center pad_left pad_top pad_right pad_bottom
# left top right bottom: border widths in texels. texel: logical units a texel (1 unit = 1/720 of the
# screen height). edges: stretch|tile. center: stretch|tile|none. pad_*: where the content (text, key
# caps) starts, in logical units in from the picture's outer edge, for a nine drawn at this texel size.
# Pictures are sRGB, straight alpha, sampled linearly. Every picture's outer few texels are its soft
# shadow: the frame's visible edge is inside the rectangle (STYLE.md, Spacing).
# Borders 0 0 0 0 are plain images drawn at their own size (width x height texels times texel).
"""


def main():
    os.makedirs(OUT, exist_ok=True)
    lines = [HEADER]
    for name, fn, b, texel, edges, center, pad in FRAMES:
        im = fn().to_image()
        path = os.path.join(OUT, name + '.png')
        im.save(path, format='PNG', optimize=True)
        lines.append(f"{name} {name}.png {b[0]} {b[1]} {b[2]} {b[3]} {texel:g} {edges} {center} "
                     f"{pad[0]:g} {pad[1]:g} {pad[2]:g} {pad[3]:g}\n")
        print(f"{name}: {im.size[0]}x{im.size[1]}, {os.path.getsize(path)} bytes")
    with open(os.path.join(OUT, 'frames.txt'), 'w', newline='\n') as f:
        f.write(''.join(lines))


if __name__ == '__main__':
    main()
