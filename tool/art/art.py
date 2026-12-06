"""Tiny pixel-art helper for drawing Bead Bloom levels as text.

Cells are addressed (x, y) with x = column, y = row; shapes test each
cell's centre (x + 0.5, y + 0.5). '.' is no cell.
"""
import json
import math
import os
import sys

PALETTE = set("KWERoOYSTGDCBNPM") - {"o"}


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
