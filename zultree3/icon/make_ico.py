# Puts PNGs into one Windows icon: make_ico.py OUT.ico PNG... The 256 pixel one stays a PNG, as Windows
# has them; the others are bitmaps, which everything that shows icons can read.
import io, struct, sys
from PIL import Image

out, entries, data = sys.argv[1], [], []
for path in sys.argv[2:]:
    im = Image.open(path).convert("RGBA")
    n = im.width
    if n == 256:
        buf = io.BytesIO()
        im.save(buf, "PNG", optimize=True)
        body = buf.getvalue()
    else:
        rows = im.transpose(Image.Transpose.FLIP_TOP_BOTTOM)
        mask = bytearray()
        stride = (n + 31) // 32 * 4
        for y in range(n):
            row = bytearray(stride)
            for x in range(n):
                if rows.getpixel((x, y))[3] == 0: row[x // 8] |= 0x80 >> (x % 8)
            mask += row
        body = struct.pack("<IiiHHIIiiII", 40, n, 2 * n, 1, 32, 0, 0, 0, 0, 0, 0) + rows.tobytes("raw", "BGRA") + bytes(mask)
    entries.append((n % 256, len(body)))
    data.append(body)
at = 6 + 16 * len(data)
with open(out, "wb") as f:
    f.write(struct.pack("<HHH", 0, 1, len(data)))
    for n, size in entries:
        f.write(struct.pack("<BBBBHHII", n, n, 0, 0, 1, 32, size, at))
        at += size
    for body in data: f.write(body)
