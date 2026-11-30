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


# ---------------------------------------------------------------- title scenery and menu controls
# New art uses the light raster kit; the legacy Canvas recipes above stay untouched.
from PIL import Image, ImageFilter
from uiart import Raster

LANTERN_AT = (1580, 530)  # source texels in backdrop_near; also written beside lantern_glow


class ImageAsset:
    def __init__(self, im):
        self.im = im

    def to_image(self):
        return self.im


def backdrop_sky():
    w, h = 1280, 720
    stops = np.array([0, .27, .47, .62, .80, 1.0])
    colours = np.array([[27,27,48],[48,43,65],[104,77,88],[196,137,105],
                        [117,82,74],[58,47,49]])
    y = np.linspace(0,1,h)
    rgb = np.stack([np.interp(y,stops,colours[:,i]) for i in range(3)],axis=1)
    rgb = np.broadcast_to(rgb[:,None,:],(h,w,3)).copy()
    # The last light is concentrated over the valley, leaving the menu's sky quiet.
    xx, yy = np.meshgrid(np.linspace(0,1,w),y)
    haze = np.exp(-((xx-.71)/.34)**2-((yy-.61)/.18)**2)
    rgb += haze[...,None]*np.array([15,10,5])
    shade = (1-np.clip(xx/.50,0,1)) * np.exp(-((yy-.65)/.27)**2)
    rgb *= (1-.30*shade[...,None])
    im = Image.fromarray(np.uint8(np.clip(rgb+.5,0,255)),'RGB').convert('RGBA')
    c = Raster(w,h,ss=1)
    c.poly([(640,256),(761,247),(875,251),(956,246),(1103,258),(1180,266),
            (1037,267),(902,261),(775,263)],(148,111,112,48))
    c.poly([(823,276),(944,272),(1071,279),(1151,281),(1072,284),(940,280)],(219,160,119,42))
    im.alpha_composite(c.im.filter(ImageFilter.GaussianBlur(2.4)))
    stars = Raster(w,h,ss=1)
    for x, sy, r in [(98,62,.8),(251,118,.7),(426,48,1),(603,98,.8),(870,54,.9),
                     (1078,104,.7),(1171,35,.8),(776,151,.7),(993,193,.6)]:
        stars.ellipse((x-r,sy-r,x+r,sy+r),(201,185,163,64))
    im.alpha_composite(stars.im.filter(ImageFilter.GaussianBlur(.45)))
    return ImageAsset(im)


def backdrop_land():
    c = Raster(1920,1080)
    # Four broad silhouettes, cooler and paler with distance. Deliberately few marks.
    far = [(-70,650),(60,632),(130,587),(217,583),(237,537),(351,533),(371,550),
           (408,551),(436,606),(544,634),(672,642),(758,602),(801,601),(816,559),
           (931,555),(948,583),(983,584),(1017,620),(1115,629),(1190,610),
           (1250,547),(1324,544),(1340,507),(1456,505),(1474,532),(1515,535),
           (1555,591),(1664,611),(1742,564),(1850,557),(1990,613)]
    c.poly(far+[(1990,1120),(-70,1120)], '#8D7376')
    c.poly([(805,601),(816,563),(927,559),(945,583),(920,581),(892,604)], '#9F807D')
    c.poly([(1260,551),(1328,549),(1342,511),(1453,510),(1468,533),(1414,531),(1395,580)], '#A48681')
    # Broad erosional shelves, kept to the valley's right and softened by distance.
    c.poly([(1343,539),(1404,542),(1416,535),(1468,537),(1485,550),
            (1423,548),(1403,556),(1350,552)], '#92777A')
    c.poly([(825,581),(890,579),(920,585),(895,587),(835,588)], '#A18581')
    c.im = c.im.convert('RGBa').filter(ImageFilter.GaussianBlur(1.5*c.ss)).convert('RGBA')
    from PIL import ImageDraw
    c.draw = ImageDraw.Draw(c.im)
    mid = [(-70,735),(90,680),(180,661),(305,665),(387,704),(521,725),(673,718),
           (817,692),(910,700),(1000,689),(1086,646),(1127,634),(1145,589),(1230,587),
           (1249,612),(1292,616),(1327,664),(1448,683),(1581,656),(1643,619),
           (1760,612),(1830,642),(1990,692)]
    c.poly(mid+[(1990,1120),(-70,1120)], '#65565E')
    c.poly([(1140,641),(1148,594),(1226,592),(1239,614),(1213,614),(1194,663)], '#796166')
    c.poly([(1190,630),(1206,622),(1262,629),(1289,646),(1240,640),(1213,641)], '#6E595E')
    c.poly([(1627,650),(1651,627),(1743,620),(1771,634),(1718,632),(1675,639)], '#716067')
    floor = [(-70,832),(170,790),(430,809),(652,775),(830,763),(986,740),
             (1120,731),(1260,741),(1430,719),(1642,747),(1800,736),(1990,766)]
    c.poly(floor+[(1990,1120),(-70,1120)], '#514444')
    # A broad dry wash draws the eye toward Redbrook, never across the text column.
    c.poly([(1302,742),(1281,786),(1205,812),(1145,842),(1107,873),(1091,903),
            (1107,922),(1144,944),(1247,990),(1265,1030),(1229,1080),(1340,1080),
            (1335,1020),(1290,980),(1170,927),(1150,910),(1142,892),(1158,865),
            (1188,843),(1264,808),(1318,764)], '#5E4D46')
    c.poly([(995,811),(1103,799),(1200,811),(1128,817),(1015,824)], '#564746')
    c.poly([(1383,815),(1502,803),(1634,812),(1715,838),(1567,827)], '#574846')
    # Tiny low adobe/timber buildings. Five warm windows, not a sprawling city.
    houses = [(1150,754,42,23),(1206,740,52,29),(1278,759,46,25),
              (1347,736,53,27),(1411,752,39,23)]
    for i,(x,y,w,h) in enumerate(houses):
        c.rect((x,y,x+w,y+h),'#3B3333')
        c.rect((x,y,x+w*.68,y+h),'#746057')
        c.poly([(x-4,y),(x+7,y-10),(x+w-7,y-10),(x+w+4,y),(x+w,y+3),(x,y+3)], '#3A3031')
        c.line([(x+7,y-10),(x+w-7,y-10)],'#8C7060',2)
        c.rect((x+w*.73,y+h-12,x+w*.73+6,y+h),'#302C2D')
        c.rect((x+10,y+7,x+17,y+14),'#271F1B')
        c.rect((x+11,y+8,x+16,y+13),'#F0B65C')
        c.rect((x+11,y+8,x+13,y+12),'#FFD58A')
    # Water tower: cross-braced timber, a small tank and a shallow hood.
    for x in (1467,1487):
        c.line([(x,747),(x-3 if x<1480 else x+3,790)],'#332D2C',3)
    c.line([(1465,763),(1490,785),(1466,785),(1489,763)],'#443A35',2)
    c.rect((1460,720,1495,748),'#5B4A42')
    c.rect((1460,720,1468,746),'#7D6555')
    c.line([(1459,725),(1496,725)],'#342D2C',3)
    c.line([(1459,743),(1496,743)],'#342D2C',3)
    c.poly([(1457,720),(1478,710),(1498,720)],'#393033')
    # Warm near rise, low contrast on the entire left two fifths.
    c.poly([(-70,713),(83,701),(242,727),(388,757),(539,809),(697,847),(838,896),
            (986,947),(1112,985),(1250,1041),(1514,1100),(-70,1120)], '#302C30')
    c.poly([(-70,866),(145,857),(339,881),(572,922),(796,969),(1007,1047),
            (1110,1120),(-70,1120)], '#2D2829')
    # Quiet the menu side without flattening the glow on the valley's right.
    a=np.asarray(c.im).copy()
    factor=.64+.36*np.clip(np.arange(a.shape[1])/(940*c.ss),0,1)
    a[...,:3]=np.uint8(a[...,:3]*factor[None,:,None]+.5)
    c.im=Image.fromarray(a,'RGBA')
    return c


def backdrop_near():
    c = Raster(1920,1080)
    c.poly([(-70,1041),(122,1022),(269,1032),(438,1012),(611,1033),(782,1020),
            (964,1043),(1121,1011),(1267,1021),(1380,982),(1517,994),(1642,966),
            (1795,981),(1990,955),(1990,1150),(-70,1150)], '#171516')
    # Faceted rocks: restrained up-left faces, warm dark underside.
    for x,y,w,h in [(900,1032,124,41),(1280,1033,110,62),(1510,1025,185,91),
                     (1810,1002,134,65),(247,1058,103,34)]:
        c.poly([(x-w/2,y),(x-w*.35,y-h*.73),(x+w*.05,y-h),(x+w*.45,y-h*.53),
                (x+w/2,y+10)],'#211D1D')
        c.poly([(x-w/2,y),(x-w*.35,y-h*.73),(x+w*.05,y-h),(x-w*.07,y-h*.24)],'#302728')
    # Wind-leaning bunchgrass and branching desert scrub; nothing near the cut edges.
    for j,(x,y,s) in enumerate([(127,1040,.8),(613,1038,.6),(1011,1044,.8),
                               (1355,1015,1),(1631,1007,1.3),(1815,1003,1.1)]):
        for k in range(7):
            dx=(k-3)*7*s
            c.line([(x,y),(x+dx*.55,y-(25+(k*17+j*7)%23)*s),
                    (x+dx-9*s,y-(42+(k*13)%31)*s)],'#181616',2.4*s)
    for x,y,s in [(1130,1033,1),(1438,1004,.9),(1865,1004,1.2)]:
        c.line([(x,y),(x-5*s,y-42*s),(x+13*s,y-74*s)],'#1C1817',4*s)
        c.line([(x-3*s,y-33*s),(x-30*s,y-55*s),(x-37*s,y-70*s)],'#1C1817',3*s)
        c.line([(x-2*s,y-44*s),(x+29*s,y-50*s),(x+39*s,y-64*s)],'#1C1817',3*s)
        for dx,dy in [(-32,-62),(31,-55),(12,-69)]:
            c.poly([(x+(dx-11)*s,y+dy*s),(x+(dx-5)*s,y+(dy-7)*s),
                    (x+(dx+7)*s,y+(dy-10)*s),(x+(dx+12)*s,y+(dy-2)*s)],'#1C1817')
    # Old post and bracket. Its meaningful silhouette sits well inside the 3% crop.
    c.poly([(1726,267),(1771,258),(1786,1043),(1735,1055)],'#171314')
    c.poly([(1726,267),(1738,271),(1751,1046),(1735,1055)],'#493A2C')
    c.poly([(1740,273),(1760,266),(1776,1040),(1756,1044)],'#2D251E')
    for x,top,bot in [(1747,304,595),(1759,636,977),(1736,713,904)]:
        c.line([(x,top),(x+3,(top+bot)/2),(x+2,bot)],'#171312',2)
    for y in (681,914):
        c.poly([(1734,y),(1779,y-5),(1779,y+9),(1734,y+14)],'#171615')
        c.line([(1735,y),(1778,y-5)],'#4E4435',2)
        c.ellipse((1740,y+2,1745,y+7),'#69513A')
    c.poly([(1570,307),(1768,297),(1770,320),(1569,330)],'#211B18')
    c.line([(1570,307),(1768,297)],'#66503A',3)
    c.poly([(1634,326),(1729,423),(1730,399),(1651,325)],'#33291F')
    for x,y in [(1749,309),(1748,399)]:
        c.ellipse((x-5,y-5,x+5,y+5),'#100E0D')
        c.ellipse((x-3,y-4,x+2,y+1),'#6F573A')
    c.line([(1580,325),(1580,425)],'#171314',5)
    c.line([(1578,329),(1578,418)],'#65503A',1.5)
    c.ellipse((1569,418,1591,443),'#171314',4)
    # Hooded iron lantern: amber glazing, framing and a suspended flame diamond.
    c.poly([(1540,470),(1552,452),(1571,441),(1589,441),(1608,452),(1620,470)],'#171414')
    c.line([(1544,467),(1556,452),(1572,445),(1588,445)],'#7B6240',3)
    c.poly([(1548,475),(1612,475),(1604,586),(1556,586)],'#120F0D')
    c.poly([(1554,479),(1606,479),(1599,580),(1561,580)],'#AF7839')
    c.poly([(1557,480),(1580,480),(1580,579),(1563,578)],'#D6A158')
    c.poly([(1582,480),(1603,480),(1597,577),(1582,579)],'#96602D')
    c.poly([(1569,563),(1565,548),(1573,535),(1579,509),(1587,534),(1593,547),(1588,562)],'#F0B65C')
    c.poly([(1576,560),(1573,548),(1580,532),(1586,548),(1584,560)],'#FFD58A')
    c.line([(1549,475),(1557,587)],'#24201B',5)
    c.line([(1611,475),(1603,587)],'#181514',6)
    c.line([(1563,482),(1567,525)],'#EDC57E',2)
    c.plate((1539,469,1621,478),'#55432D',2)
    c.poly([(1553,582),(1607,582),(1615,597),(1545,597)],'#1C1815')
    c.line([(1554,585),(1605,585)],'#725637',3)
    return c


def lantern_glow():
    y,x = np.mgrid[:256,:256]
    r = np.hypot((x-127.5)/128,(y-127.5)/128)
    alpha = np.maximum(0,1-r)**2 * .46
    core = np.exp(-(r/.19)**2)
    rgb = np.array([240,182,92])+core[...,None]*np.array([15,31,46])
    a = np.concatenate([rgb,alpha[...,None]*255],axis=2)
    return ImageAsset(Image.fromarray(np.uint8(np.clip(a+.5,0,255)),'RGBA'))


def vignette():
    y,x = np.mgrid[:288,:512]
    r = np.sqrt(((x-255.5)/300)**2+((y-143.5)/181)**2)
    alpha = np.clip((r-.40)/.83,0,1)**1.8*.83
    a=np.empty((288,512,4),np.uint8); a[:,:,:3]=(11,8,6); a[:,:,3]=np.uint8(alpha*255+.5)
    return ImageAsset(Image.fromarray(a,'RGBA'))


def emblem():
    c=Raster(112,112,ss=3)
    c.ellipse((6,6,106,106),'#140D08',7)
    c.ellipse((9,9,103,103),'#B4843F',3)
    c.line([(20,28),(33,16),(54,10)],'#EDC57E',2)
    for x,y in [(56,10),(10,56),(102,56),(56,102)]: c.diamond(x,y,3,4)
    c.ellipse((48,22,64,39),'#140D08',5)
    c.ellipse((49,23,63,38),'#B4843F',2)
    c.poly([(30,48),(40,36),(72,36),(82,48)],'#140D08')
    c.poly([(35,45),(42,38),(70,38),(77,45)],'#B4843F')
    c.line([(36,44),(43,38),(69,38)],'#EDC57E',2)
    c.plate((34,47,78,83),'#654422',3)
    c.rect((41,53,71,77),'#35251A')
    c.diamond(56,64,7,13)
    c.line([(39,50),(41,80)],'#EDC57E',2)
    c.plate((31,81,81,89),'#B4843F',2)
    return c


def title_rule():
    c=Raster(320,24)
    c.rect((32,9,288,15),'#140D08'); c.rect((32,11,288,13),'#B4843F')
    for x in (24,296): c.diamond(x,12,5,8)
    for x in (43,277):
        c.ellipse((x-3,9,x+3,15),'#140D08'); c.ellipse((x-1.5,10,x+1.5,13),'#EDC57E')
    c.line([(5,12),(15,12)],'#B4843F',2)
    c.line([(305,12),(315,12)],'#B4843F',2)
    return c


def menu_row(state):
    c=Raster(112,88)
    if state=='normal': return c
    lit=state=='hovered'
    c.rect((5,4,107,84),(240,182,92,21) if lit else (20,13,8,150))
    c.rect((29,78,104,83),'#140D08')
    c.rect((29,79,104,81),'#EDC57E' if lit else '#7D592B')
    c.diamond(17,43,6,10)
    if not lit:
        c.poly([(17,33),(23,43),(17,53),(11,43)],'#A77A36')
        c.poly([(17,37),(19.4,43),(17,47),(14.6,43)],'#C99D57')
        c.rect((5,4,107,8),(11,8,6,160))
    return c


def slot(state):
    c=Raster(96,80)
    c.rect((3,3,93,77),'#140D08')
    c.rect((5,5,91,75),'#B4843F' if state=='normal' else '#EDC57E')
    c.rect((7,7,89,73),(23,18,14,224) if state=='normal' else (52,37,22,237))
    c.line([(8,8),(88,8)],'#342619',2)
    c.line([(6,71),(6,6),(88,6)],'#B4843F' if state=='normal' else '#EDC57E',1.5)
    c.line([(89,9),(89,73),(9,73)],'#5C3F1A',2)
    if state=='selected':
        c.rect((9,10,14,70),'#140D08'); c.rect((10,10,13,70),'#FFD58A')
        c.rect((16,9,18,71),(240,182,92,30))
    return c


def tab(state):
    c=Raster(80,72)
    if state=='normal':
        c.rect((5,6,75,70),(23,18,14,80))
    elif state=='hovered':
        c.rect((5,6,75,70),(240,182,92,28))
        c.rect((8,66,72,68),'#B4843F')
    else:
        c.rect((3,4,77,72),'#140D08')
        c.rect((5,6,75,72),'#B4843F')
        c.rect((7,8,73,72),'#17120E')
        c.rect((7,7,73,9),'#EDC57E')
        c.rect((9,11,71,14),(240,182,92,25))
    return c


def arrow(right=False):
    c=Raster(48,48,ss=3)
    pts=[(29,8),(13,24),(29,40),(34,35),(23,24),(34,13)]
    if right: pts=[(48-x,y) for x,y in pts]
    c.line(pts+[pts[0]],'#140D08',5)
    c.poly(pts,'#B4843F')
    c.line(pts[:3],'#EDC57E',2)
    return c


def dropdown_box(hovered=False):
    """Inset field, drawn at 260 x 30 units; the separate chevron lives in pad_right."""
    W, H = 96, 60
    c = Canvas(W, H)
    inner = c.rect(6, 6, W - 6, H - 6)
    c.over(P['fill'], inner, 0.90)
    c.over(P['ink'], inner * axis_falloff(c, 6, 6, W - 6, H - 6, 8), 0.40)
    if hovered:
        c.over(P['amber'], inner, 0.08)
    band = c.ring(4, 4, W - 4, H - 4, 2)
    c.over(P['ink'], c.ring(2.5, 2.5, W - 2.5, H - 2.5, 5))
    c.over(metal(c, band, P['brass_hi'] if hovered else P['brass'],
                 P['flame'] if hovered else P['brass_hi'], P['brass_lo'], bevel=0.6), band)
    return c


def dropdown_list():
    """Solid toast-family frame; small corner studs stay outside the stretch cuts."""
    W = H = 64
    c = Canvas(W, H)
    drop_shadow(c, 4, 4, W - 4, H - 4, 1.8, 0.55, dy=1)
    inner = c.rect(5, 5, W - 5, H - 5)
    c.over(P['fill'], inner, 1.0)
    c.over(P['ink'], inner * axis_falloff(c, 4, 4, W - 4, H - 4, 8), 0.25)
    brass_frame_line(c, 5.5, 5.5, W - 5.5, H - 5.5, 2.5)
    studs = c.mirror4(c.diamond(7.5, 7.5, 5, 5))
    c.over(P['ink'], outline(studs, 1.1))
    c.over(metal(c, studs, P['brass'], P['brass_hi'], P['brass_lo'], bevel=0.9), studs)
    for x, y in ((7.5, 7.5), (56.5, 7.5), (7.5, 56.5), (56.5, 56.5)):
        rivet(c, x, y, 1.3)
    return c


def chevron_down():
    c = Raster(28, 20, ss=3)
    pts = [(4, 4), (14, 12), (24, 4), (26, 7), (14, 17), (2, 7)]
    c.line(pts + [pts[0]], '#140D08', 3)
    c.poly(pts, '#B4843F')
    c.line(pts[:3], '#EDC57E', 2)
    return c


def groove(fill=False,progress=False):
    h=28 if progress else 24
    c=Raster(96,h)
    c.plate((2,3,94,h-3),'#17120E',2)
    c.rect((9,7,87,h-7),'#312315' if not fill else '#B77B31')
    if fill:
        c.rect((9,8,87,h-9),'#F0B65C')
        c.rect((9,8,87,10),'#FFD58A')
    for x in (4,88):
        c.rect((x,3,x+4,h-3),'#140D08')
        c.rect((x+1,4,x+3,h-5),'#B4843F')
    return c


def knob():
    c=Raster(44,44,ss=3)
    c.poly([(12,3),(32,3),(41,12),(41,32),(32,41),(12,41),(3,32),(3,12)],'#140D08')
    c.poly([(13,6),(31,6),(38,13),(38,31),(31,38),(13,38),(6,31),(6,13)],'#B4843F')
    c.line([(8,28),(8,14),(14,8),(29,8)],'#EDC57E',2)
    c.line([(36,16),(36,30),(30,36),(16,36)],'#5C3F1A',3)
    c.diamond(22,22,4,7)
    return c


def toggle(on):
    c=Raster(88,48,ss=3)
    c.plate((3,9,85,39),'#17120E',2)
    c.rect((9,15,79,33),'#9B692E' if on else '#271C14')
    if on: c.rect((12,17,76,20),'#F0B65C')
    x=63 if on else 25
    c.plate((x-16,5,x+16,43),'#B4843F',3)
    c.line([(x-3,16),(x-3,32)],'#5C3F1A',2)
    c.line([(x+3,16),(x+3,32)],'#EDC57E',2)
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

MENU_FRAMES = [
    ('backdrop_sky',backdrop_sky,(0,0,0,0),(0,0,0,0)),
    ('backdrop_land',backdrop_land,(0,0,0,0),(0,0,0,0)),
    ('backdrop_near',backdrop_near,(0,0,0,0),(0,0,0,0)),
    ('lantern_glow',lantern_glow,(0,0,0,0),(0,0,0,0)),
    ('vignette',vignette,(0,0,0,0),(0,0,0,0)),
    ('emblem',emblem,(0,0,0,0),(0,0,0,0)),
    ('title_rule',title_rule,(64,0,64,0),(0,0,0,0)),
    *[('menu_'+s,lambda s=s:menu_row(s),(36,0,16,0),(24,5,8,5)) for s in ('normal','hovered','pressed')],
    *[('slot_'+s,lambda s=s:slot(s),(24,20,20,20),(14,10,12,10)) for s in ('normal','hovered','selected')],
    *[('tab_'+s,lambda s=s:tab(s),(20,20,20,0),(10,6,10,4)) for s in ('normal','hovered','selected')],
    ('arrow_left',arrow,(0,0,0,0),(0,0,0,0)),
    ('arrow_right',lambda:arrow(True),(0,0,0,0),(0,0,0,0)),
    ('slider_track',groove,(20,0,20,0),(5,4,5,4)),
    ('slider_fill',lambda:groove(True),(20,0,20,0),(5,4,5,4)),
    ('slider_knob',knob,(0,0,0,0),(0,0,0,0)),
    ('toggle_off',lambda:toggle(False),(0,0,0,0),(0,0,0,0)),
    ('toggle_on',lambda:toggle(True),(0,0,0,0),(0,0,0,0)),
    ('progress_track',lambda:groove(False,True),(20,0,20,0),(5,4,5,4)),
    ('progress_fill',lambda:groove(True,True),(20,0,20,0),(5,4,5,4)),
]
FRAMES += [(name,fn,b,TEXEL,'stretch','stretch',pad) for name,fn,b,pad in MENU_FRAMES]
FRAMES += [
    ('dropdown_box', dropdown_box, (20,20,20,20), TEXEL, 'stretch', 'stretch', (10,5,30,5)),
    ('dropdown_hovered', lambda: dropdown_box(True), (20,20,20,20), TEXEL, 'stretch', 'stretch', (10,5,30,5)),
    ('dropdown_list', dropdown_list, (20,20,20,20), TEXEL, 'stretch', 'stretch', (8,8,8,8)),
    ('chevron_down', chevron_down, (0,0,0,0), TEXEL, 'stretch', 'stretch', (0,0,0,0)),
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
        # Preserve historical PNG bytes across Pillow/zlib versions when the pixels
        # are identical. Every recipe still executes; this is not a render cache.
        unchanged = False
        if os.path.exists(path):
            with Image.open(path) as old:
                unchanged = old.mode == 'RGBA' and old.size == im.size and old.tobytes() == im.tobytes()
        if not unchanged:
            im.save(path, format='PNG', optimize=True)
        if name == 'lantern_glow':
            lines.append(f'# lantern_at {LANTERN_AT[0]} {LANTERN_AT[1]}\n')
        lines.append(f"{name} {name}.png {b[0]} {b[1]} {b[2]} {b[3]} {texel:g} {edges} {center} "
                     f"{pad[0]:g} {pad[1]:g} {pad[2]:g} {pad[3]:g}\n")
        print(f"{name}: {im.size[0]}x{im.size[1]}, {os.path.getsize(path)} bytes")
    with open(os.path.join(OUT, 'frames.txt'), 'w', newline='\n') as f:
        f.write(''.join(lines))


if __name__ == '__main__':
    main()
