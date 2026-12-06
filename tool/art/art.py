"""Tiny pixel-art helper for drawing Bead Bloom levels as text.

Cells are addressed (x, y) with x = column, y = row; shapes test each
cell's centre (x + 0.5, y + 0.5). '.' is no cell.
"""
import json
import math
import os
import struct
import sys
import zlib

# The bead palette (lib/engine/palette.dart), for preview sheets.
RGB = {
    "K": 0x2B2B2E, "W": 0xF4F1EA, "E": 0x9AA0A6, "R": 0xE0443E,
    "O": 0xF28C28, "Y": 0xF6C443, "S": 0xF5C79F, "T": 0x8D5524,
    "G": 0x5DBB4C, "D": 0x2E7D32, "C": 0x5EC8F2, "B": 0x2F6FDB,
    "N": 0x1F2A6B, "P": 0x8E4FC2, "M": 0xEC6FAE,
}
PALETTE = set(RGB)


class Canvas:
    def __init__(self, w, h, bg="."):
        self.w, self.h = w, h
        self.px = [[bg] * w for _ in range(h)]

    def set(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.px[y][x] = c
        return self

    def fill_where(self, test, c):
        for y in range(self.h):
            for x in range(self.w):
                if test(x + 0.5, y + 0.5):
                    self.px[y][x] = c
        return self

    def rect(self, x0, y0, x1, y1, c):
        """Inclusive cell rectangle."""
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.set(x, y, c)
        return self

    def circle(self, cx, cy, r, c):
        return self.fill_where(lambda x, y: (x - cx) ** 2 + (y - cy) ** 2 <= r * r, c)

    def ellipse(self, cx, cy, rx, ry, c):
        return self.fill_where(
            lambda x, y: ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1, c
        )

    def poly(self, pts, c):
        def inside(x, y):
            n, ok = len(pts), False
            j = n - 1
            for i in range(n):
                xi, yi = pts[i]
                xj, yj = pts[j]
                if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi:
                    ok = not ok
                j = i
            return ok

        return self.fill_where(inside, c)

    def line(self, x0, y0, x1, y1, c):
        dx, dy = abs(x1 - x0), -abs(y1 - y0)
        sx, sy = (1 if x0 < x1 else -1), (1 if y0 < y1 else -1)
        err = dx + dy
        while True:
            self.set(x0, y0, c)
            if x0 == x1 and y0 == y1:
                break
            e2 = 2 * err
            if e2 >= dy:
                err += dy
                x0 += sx
            if e2 <= dx:
                err += dx
                y0 += sy
        return self

    def paste(self, x, y, rows):
        """Overlay text rows; spaces are see-through."""
        for j, row in enumerate(rows):
            for i, c in enumerate(row):
                if c != " ":
                    self.set(x + i, y + j, c)
        return self

    def replace(self, old, new, where=None):
        for y in range(self.h):
            for x in range(self.w):
                if self.px[y][x] == old and (where is None or where(x, y)):
                    self.px[y][x] = new
        return self

    def rows(self):
        return ["".join(r) for r in self.px]

    def show(self, title=""):
        counts = {}
        for r in self.px:
            for c in r:
                if c != ".":
                    counts[c] = counts.get(c, 0) + 1
        print(f"== {title} {self.w}x{self.h} cells={sum(counts.values())} {counts}")
        for r in self.rows():
            print("   " + " ".join(r))


def save(canvas, level_id, name, chapter, seed, chunk, out_dir):
    rows = canvas.rows()
    used = []
    for r in rows:
        for c in r:
            if c != "." and c not in used:
                used.append(c)
    bad = [c for c in used if c not in PALETTE]
    if bad:
        sys.exit(f"{level_id}: unknown colours {bad}")
    data = {
        "id": level_id,
        "name": name,
        "chapter": chapter,
        "w": canvas.w,
        "h": canvas.h,
        "palette": used,
        "rows": rows,
        "difficulty": {
            "chunkMin": chunk[0],
            "chunkMax": chunk[1],
            "traySize": 30,
            "parTaps": 0,
        },
        "seed": seed,
    }
    path = os.path.join(out_dir, f"{level_id}.json")
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(json.dumps(data, indent=2) + "\n")


def write_sheet(canvases, path, scale=10, per_row=5, gap=8):
    """A PNG of the pictures side by side, one square per cell."""
    side = max(max(c.w, c.h) for c in canvases) * scale
    rows = (len(canvases) + per_row - 1) // per_row
    width = per_row * (side + gap) + gap
    height = rows * (side + gap) + gap
    img = [bytearray([255] * (width * 3)) for _ in range(height)]
    for k, c in enumerate(canvases):
        ox = gap + (k % per_row) * (side + gap)
        oy = gap + (k // per_row) * (side + gap)
        for y in range(c.h):
            for x in range(c.w):
                if c.px[y][x] == ".":
                    continue
                rgb = RGB[c.px[y][x]].to_bytes(3, "big")
                for yy in range(scale - 1):
                    row = img[oy + y * scale + yy]
                    start = (ox + x * scale) * 3
                    row[start:start + (scale - 1) * 3] = rgb * (scale - 1)
    raw = b"".join(bytes([0]) + bytes(r) for r in img)  # filter 0 per row

    def chunk(tag, data):
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)

    with open(path, "wb") as f:
        f.write(bytes([137, 80, 78, 71, 13, 10, 26, 10]))  # PNG signature
        f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)))
        f.write(chunk(b"IDAT", zlib.compress(raw, 9)))
        f.write(chunk(b"IEND", b""))


class Chapter:
    """A chapter's pictures, added with the @chapter.level decorator.

    run() prints them; with an output folder it writes the level files
    (cNN_lMM.json), and with --sheet file.png a preview of all of them.
    """

    def __init__(self, number):
        self.number = number
        self.levels = []

    def level(self, n, name, seed, chunk=(4, 12)):
        def wrap(draw):
            self.levels.append((n, name, seed, chunk, draw()))
            return draw

        return wrap

    def run(self, argv=None):
        args = list(sys.argv[1:] if argv is None else argv)
        sheet = None
        if "--sheet" in args:
            i = args.index("--sheet")
            sheet = args[i + 1]
            del args[i:i + 2]
        out = args[0] if args else None
        levels = sorted(self.levels, key=lambda t: t[0])
        first = (self.number - 1) * 10
        for n, name, seed, chunk, canvas in levels:
            canvas.show(f"L{first + n} {name}")
            if out:
                save(canvas, f"c{self.number:02d}_l{n:02d}", name, self.number,
                     seed, chunk, out)
        if sheet:
            write_sheet([t[4] for t in levels], sheet)
