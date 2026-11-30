"""Shared drawing kit for the UI's 9-slice art (STYLE.md in this folder).

Everything is drawn at SS samples a texel into premultiplied float RGBA, then box-filtered down to
texels, un-premultiplied, the colour bled into transparent texels (so linear filtering of straight
alpha never pulls in black), and saved as RGBA PNG. Only numpy and Pillow; no randomness, so the
same script gives the same bytes.

Seam rule every picture keeps: whatever lies between two border lines is the same along the
stretch direction (every shape there is defined per axis), and nothing that varies comes within
SEAM_GAP texels of a border line, so linear filtering at a cut never reads a different texel.
"""
import numpy as np
from PIL import Image, ImageDraw

SS = 8  # samples a texel, each way
SEAM_GAP = 3  # texels kept uniform on each side of a cut


def hex_rgb(h):
    h = h.lstrip('#')
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)], dtype=np.float64)


# The palette (STYLE.md, Palette). Names are the roles.
P = {
    'ink': hex_rgb('#140D08'),        # outlines and rims round every metal part
    'fill': hex_rgb('#17120E'),       # panel centre (smoked timber)
    'shadow': hex_rgb('#0B0806'),     # drop shadow
    'brass': hex_rgb('#B4843F'),      # frame metal, base
    'brass_hi': hex_rgb('#EDC57E'),   # frame metal, lit bevel
    'brass_lo': hex_rgb('#5C3F1A'),   # frame metal, shaded bevel
    'amber': hex_rgb('#F0B65C'),      # accent: lantern light
    'flame': hex_rgb('#FFD58A'),      # the flame motif's core
    'ochre': hex_rgb('#8C3324'),      # Redbrook red ochre: the banner's ribbon
    'ochre_hi': hex_rgb('#A8472F'),
    'ochre_lo': hex_rgb('#5E2017'),
    'parch': hex_rgb('#EBD6A6'),      # key cap face
    'parch_lo': hex_rgb('#A88A57'),   # key cap lip
    'text': hex_rgb('#F2EADB'),
}


class Canvas:
    """A w x h texel picture, held at SS samples a texel, premultiplied RGBA float."""

    def __init__(self, w, h):
        self.w, self.h = w, h
        self.W, self.H = w * SS, h * SS
        self.rgba = np.zeros((self.H, self.W, 4), dtype=np.float64)
        # sample centres in texel units
        self.x = (np.arange(self.W) + 0.5) / SS
        self.y = (np.arange(self.H) + 0.5) / SS

    # ---- masks (float 0..1 at sample resolution) ----
    def blank(self):
        return np.zeros((self.H, self.W), dtype=np.float64)

    def poly(self, pts):
        im = Image.new('L', (self.W, self.H), 0)
        ImageDraw.Draw(im).polygon([(px * SS, py * SS) for px, py in pts], fill=255)
        return np.asarray(im, dtype=np.float64) / 255.0

    def rect(self, x0, y0, x1, y1):
        """Axis-aligned box, exact to the sample (coverage by sample centre)."""
        mx = ((self.x >= x0) & (self.x < x1)).astype(np.float64)
        my = ((self.y >= y0) & (self.y < y1)).astype(np.float64)
        return np.outer(my, mx)

    def ring(self, x0, y0, x1, y1, t):
        return np.clip(self.rect(x0, y0, x1, y1) - self.rect(x0 + t, y0 + t, x1 - t, y1 - t), 0, 1)

    def rrect(self, x0, y0, x1, y1, r):
        """Rounded box by distance (smooth to the sample)."""
        X, Y = np.meshgrid(self.x, self.y)
        cx = np.clip(X, x0 + r, x1 - r)
        cy = np.clip(Y, y0 + r, y1 - r)
        d = np.hypot(X - cx, Y - cy) - r
        return np.clip(0.5 - d * SS, 0, 1)

    def disc(self, cx, cy, r):
        X, Y = np.meshgrid(self.x, self.y)
        d = np.hypot(X - cx, Y - cy) - r
        return np.clip(0.5 - d * SS, 0, 1)

    def diamond(self, cx, cy, rx, ry):
        return self.poly([(cx, cy - ry), (cx + rx, cy), (cx, cy + ry), (cx - rx, cy)])

    def mirror4(self, m):
        """A top-left mask repeated into all four corners (flipped)."""
        return np.maximum.reduce([m, m[:, ::-1], m[::-1, :], m[::-1, ::-1]])

    # ---- compositing ----
    def over(self, colour, mask, alpha=1.0):
        """Paint `colour` (rgb, or an H x W x 3 array) through `mask` at `alpha`, over what is there."""
        a = np.clip(mask * alpha, 0, 1)[..., None]
        c = colour if np.ndim(colour) == 3 else np.broadcast_to(colour, (self.H, self.W, 3))
        self.rgba[..., :3] = c * a + self.rgba[..., :3] * (1 - a)
        self.rgba[..., 3:] = a + self.rgba[..., 3:] * (1 - a)

    def under(self, colour, mask, alpha=1.0):
        """Paint behind what is there (shadows)."""
        a = np.clip(mask * alpha, 0, 1)[..., None]
        keep = 1 - self.rgba[..., 3:]
        self.rgba[..., :3] += colour * a * keep
        self.rgba[..., 3:] += a * keep

    # ---- output ----
    def to_image(self):
        h, w = self.h, self.w
        px = self.rgba.reshape(h, SS, w, SS, 4).mean(axis=(1, 3))
        a = px[..., 3]
        rgb = np.where(a[..., None] > 1e-6, px[..., :3] / np.maximum(a[..., None], 1e-6), 0.0)
        rgb = bleed(rgb, a > (0.5 / 255))
        out = np.concatenate([rgb, a[..., None]], axis=2)
        out = np.clip(np.floor(out * 255 + 0.5), 0, 255).astype(np.uint8)
        return Image.fromarray(out, 'RGBA')


def bleed(rgb, solid, rounds=64):
    """Give every transparent texel the mean colour of its solid neighbours, ring by ring."""
    rgb = rgb.copy()
    solid = solid.copy()
    for _ in range(rounds):
        if solid.all():
            break
        acc = np.zeros_like(rgb)
        n = np.zeros(solid.shape)
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                if dx == 0 and dy == 0:
                    continue
                s = np.roll(np.roll(solid, dy, 0), dx, 1)
                c = np.roll(np.roll(rgb, dy, 0), dx, 1)
                # no wrap-around: a rolled-in border row or column is not a neighbour
                if dy == 1: s[0, :] = False
                if dy == -1: s[-1, :] = False
                if dx == 1: s[:, 0] = False
                if dx == -1: s[:, -1] = False
                acc += c * s[..., None]
                n += s
        grow = (~solid) & (n > 0)
        rgb[grow] = acc[grow] / n[grow][:, None]
        solid = solid | grow
    return rgb


def blur(m, sigma_texels):
    """Separable gaussian, edge-replicated (seam-safe: a per-axis mask stays per-axis)."""
    s = sigma_texels * SS
    r = int(np.ceil(3 * s))
    k = np.exp(-0.5 * (np.arange(-r, r + 1) / s) ** 2)
    k /= k.sum()
    p = np.pad(m, ((0, 0), (r, r)), mode='edge')
    m = np.apply_along_axis(lambda row: np.convolve(row, k, mode='valid'), 1, p)
    p = np.pad(m, ((r, r), (0, 0)), mode='edge')
    m = np.apply_along_axis(lambda col: np.convolve(col, k, mode='valid'), 0, p)
    return m


def dilate(m, texels):
    return np.clip(blur(m, texels * 0.5) * 2.2, 0, 1) if texels > 0 else m


def outline(m, texels):
    """A rim `texels` wide round a mask: the mask grown, by distance (approximated by blur)."""
    g = blur(m, max(texels * 0.55, 0.3))
    return np.clip((g - 0.04) * 4.0, 0, 1)


def metal(c, mask, base, hi, lo, bevel=0.9, light=(-0.6, -0.8)):
    """Shade a metal mask as a bevelled plate lit from the top left (one light for every part)."""
    h = blur(mask, bevel)
    gy, gx = np.gradient(h)
    gx *= SS * bevel * 1.6
    gy *= SS * bevel * 1.6
    lam = np.clip(-(gx * light[0] + gy * light[1]), -1, 1)
    col = np.where(lam[..., None] >= 0,
                   base + (hi - base) * lam[..., None],
                   base + (base - lo) * lam[..., None])
    return col


def rivet(c, cx, cy, r):
    """A domed rivet: ink rim, brass dome with a highlight up-left."""
    c.over(P['ink'], c.disc(cx, cy, r + 0.9))
    X, Y = np.meshgrid(c.x, c.y)
    t = np.clip(1 - np.hypot(X - (cx - r * 0.35), Y - (cy - r * 0.35)) / (r * 1.4), 0, 1)
    col = P['brass_lo'] + (P['brass_hi'] - P['brass_lo']) * (t[..., None] ** 0.8)
    c.over(col, c.disc(cx, cy, r))


def flame(c, cx, cy, rx, ry, glow=0.0):
    """The lantern-flame motif: an amber diamond with a bright core and an optional soft halo."""
    if glow > 0:
        c.over(P['amber'], blur(c.diamond(cx, cy, rx * 1.2, ry * 1.2), max(rx, ry) * 0.6), glow)
    c.over(P['ink'], outline(c.diamond(cx, cy, rx, ry), 0.9))
    c.over(P['amber'], c.diamond(cx, cy, rx, ry))
    c.over(P['flame'], c.diamond(cx, cy - ry * 0.12, rx * 0.45, ry * 0.5))


# ---------------------------------------------------------------- menu raster kit
class Raster:
    """Fast script-painted scenery and small hard-edged ornaments, at 2 samples/texel.

    Pillow handles coverage; to_image bleeds straight-alpha RGB after reduction.
    Existing Canvas and its output are deliberately independent of this path.
    """
    def __init__(self, w, h, ss=2):
        self.w, self.h, self.ss = w, h, ss
        self.im = Image.new('RGBA', (w * ss, h * ss))
        self.draw = ImageDraw.Draw(self.im)

    def poly(self, pts, colour):
        self.draw.polygon([(round(x*self.ss), round(y*self.ss)) for x, y in pts], fill=colour)

    def rect(self, box, colour):
        x0, y0, x1, y1 = box
        self.draw.rectangle((round(x0*self.ss), round(y0*self.ss),
                             round(x1*self.ss)-1, round(y1*self.ss)-1), fill=colour)

    def line(self, pts, colour, width=2):
        self.draw.line([(round(x*self.ss), round(y*self.ss)) for x, y in pts],
                       fill=colour, width=max(1, round(width*self.ss)), joint='curve')

    def ellipse(self, box, colour, width=0):
        box = tuple(round(v*self.ss) for v in box)
        if width:
            self.draw.ellipse(box, outline=colour, width=round(width*self.ss))
        else:
            self.draw.ellipse(box, fill=colour)

    def plate(self, box, fill='#B4843F', rim=2):
        x0, y0, x1, y1 = box
        self.rect(box, '#140D08')
        self.rect((x0+rim, y0+rim, x1-rim, y1-rim), fill)
        self.line([(x0+rim,y1-rim-1), (x0+rim,y0+rim), (x1-rim-1,y0+rim)], '#EDC57E', 1.5)
        self.line([(x1-rim-1,y0+rim+2), (x1-rim-1,y1-rim-1), (x0+rim,y1-rim-1)], '#5C3F1A', 2)

    def diamond(self, x, y, rx=5, ry=7):
        self.poly([(x,y-ry-2),(x+rx+2,y),(x,y+ry+2),(x-rx-2,y)], '#140D08')
        self.poly([(x,y-ry),(x+rx,y),(x,y+ry),(x-rx,y)], '#F0B65C')
        self.poly([(x,y-ry*.6),(x+rx*.4,y),(x,y+ry*.4),(x-rx*.4,y)], '#FFD58A')

    def to_image(self):
        im = self.im.resize((self.w, self.h), Image.Resampling.LANCZOS)
        return raster_bleed(im)


def raster_bleed(im):
    """Full transparent-field colour extension using a small-to-large neighbour pyramid.

    Full-screen alpha layers have enormous empty interiors. Fill these at coarse scales,
    then use the original bleed on a thin native-resolution boundary. Only alpha-zero RGB
    changes; opaque paint and antialiased coverage remain untouched.
    """
    a = np.asarray(im, dtype=np.uint8).copy()
    solid = a[..., 3] > 0
    if solid.all() or not solid.any():
        return im
    # Premultiplied box reduction carries the nearest available surface colours up
    # the pyramid; coarse fill only supplies texels with no native solid neighbour.
    levels = [im]
    while max(levels[-1].size) > 8:
        w, h = levels[-1].size
        levels.append(levels[-1].resize((max(1,w//2),max(1,h//2)), Image.Resampling.BOX))
    coarse = levels[-1]
    ar = np.asarray(coarse).copy()
    rgb = bleed(ar[..., :3].astype(np.float32)/255, ar[...,3]>0, rounds=16)
    filled = Image.fromarray(np.uint8(np.clip(rgb*255+.5,0,255)), 'RGB')
    for level in reversed(levels[:-1]):
        native = np.asarray(level)
        up = np.asarray(filled.resize(level.size, Image.Resampling.NEAREST)).copy()
        keep = native[...,3]>0
        up[keep] = native[keep,:3]
        filled = Image.fromarray(up, 'RGB')
    a[~solid,:3] = np.asarray(filled)[~solid]
    # Immediate edge pixels use exactly the HUD's neighbour averaging convention.
    rgb = bleed(a[...,:3].astype(np.float32)/255, solid, rounds=2)
    a[...,:3] = np.uint8(np.clip(rgb*255+.5,0,255))
    return Image.fromarray(a, 'RGBA')
