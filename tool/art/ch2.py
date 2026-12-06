"""Chapter 2 – Fruit Garden (levels 11-20).

    python tool/art/ch2.py                 # print the pictures
    python tool/art/ch2.py assets/levels   # write c02_l01..c02_l10.json

After writing, run `dart run tool/validate_levels.dart --write-par`.
"""
import sys

from art import Canvas, save

OUT = sys.argv[1] if len(sys.argv) > 1 else None
levels = []


def level(n, name, seed, chunk=(4, 12)):
    def wrap(fn):
        levels.append((n, name, seed, chunk, fn()))
        return fn

    return wrap


@level(7, "Strawberry", 2101)
def _():
    c = Canvas(12, 12, "W")
    c.fill_where(lambda x, y: (int(x) // 2 + int(y) // 2) % 2 == 0, "M")
    c.ellipse(6, 5.6, 5.3, 3.4, "R")
    c.poly([(0.9, 5.5), (11.1, 5.5), (6, 12)], "R")
    for x, y in [(3, 4), (6, 4), (9, 4), (2, 6), (5, 6), (8, 6), (4, 8), (7, 8), (6, 10), (9, 7)]:
        c.set(x, y, "Y")
    c.paste(3, 0, ["  DD  ", " DGGD ", "DGGGGD"])
    return c


@level(6, "Cherries", 2202)
def _():
    c = Canvas(12, 12, "C")
    c.fill_where(lambda x, y: int(y) % 4 >= 2, "W")
    c.paste(0, 0, [
        "        GG  ",
        "       GGG  ",
        "      TTG   ",
        "     T  T   ",
        "    T    T  ",
        "   T     T  ",
        "  RTR    T  ",
        " RWRRR  RTR ",
        " RWRRR RRRRR",
        " RRRRR RWRRR",
        "  RRR  RRRRR",
        "        RRR ",
    ])
    return c


@level(2, "Watermelon", 2303)
def _():
    c = Canvas(16, 8)
    for r, col in [(8.2, "D"), (7.3, "G"), (6.4, "W"), (5.6, "R")]:
        c.fill_where(lambda x, y, r=r: (x - 8) ** 2 + y ** 2 <= r * r, col)
    for x, y in [(4, 1), (8, 1), (12, 1), (6, 3), (10, 3), (8, 4)]:
        c.set(x, y, "K")
    return c


@level(1, "Pear", 2404)
def _():
    c = Canvas(12, 14, "C")
    c.rect(0, 11, 11, 13, "T")
    c.rect(0, 11, 11, 11, "S")
    c.circle(6, 9.6, 4.4, "G")
    c.circle(6, 5.6, 2.7, "G")
    c.poly([(3.4, 5.5), (8.6, 5.5), (10.2, 9.5), (1.8, 9.5)], "G")
    c.set(4, 6, "Y").set(3, 8, "Y").set(3, 9, "Y").set(4, 10, "Y")
    c.paste(5, 0, ["  DD", " TDD", " T  "])
    c.paste(5, 0, [" T"])
    return c


@level(4, "Carrot", 2505)
def _():
    c = Canvas(12, 14, "C")
    c.rect(0, 5, 11, 13, "T")
    c.rect(0, 5, 11, 5, "G")
    c.poly([(2.2, 5.0), (9.8, 5.0), (6.0, 13.95)], "O")
    for x, y in [(4, 6), (7, 8), (5, 10), (6, 12)]:
        c.set(x, y, "T")
    c.paste(3, 0, ["D  G  ", "DG GG D", " DGGGD ", "  DGD  ", "   G   "])
    for x, y in [(1, 8), (10, 10), (2, 12), (9, 7)]:
        c.set(x, y, "K")
    c.set(9, 2, "Y").set(10, 1, "Y").set(10, 2, "Y")
    return c


@level(3, "Lemon", 2606)
def _():
    c = Canvas(14, 12, "B")
    c.rect(0, 9, 13, 11, "W")
    c.ellipse(7, 6.4, 5.6, 4.2, "Y")
    c.set(0, 6, "Y").set(13, 6, "Y")
    c.set(4, 4, "W").set(5, 3, "W").set(3, 5, "W")
    c.paste(7, 0, ["  GGG", " GGDG", "  DD "])
    return c


@level(5, "Grapes", 2707)
def _():
    c = Canvas(12, 14, "C")
    c.fill_where(lambda x, y: y > 13 - 0.6 * x, "G")
    for cx, cy in [(3.5, 5), (6, 5), (8.5, 5), (4.7, 7.2), (7.3, 7.2), (3.5, 9.4),
                   (6, 9.4), (8.5, 9.4), (4.8, 11.6), (7.2, 11.6)]:
        c.circle(cx, cy, 1.45, "P")
    for x, y in [(3, 4), (8, 4), (6, 7), (3, 9), (8, 9), (5, 11)]:
        c.set(x, y, "M")
    c.paste(5, 0, ["T  GGD", "TT GDD", " TGGD ", "  T   "])
    return c


@level(9, "Pineapple", 2808)
def _():
    c = Canvas(12, 16, "C")
    c.rect(0, 13, 11, 15, "S")
    c.ellipse(6, 10.4, 4.6, 5.2, "Y")
    for y in range(6, 16):
        for x in range(12):
            if c.px[y][x] == "Y" and (x + y) % 3 == 0:
                c.set(x, y, "O")
    c.paste(2, 0, [
        "  D  D  ",
        " DG GGD ",
        "  DGGD  ",
        " DGGGGD ",
        "  DGGD  ",
        "   DD   ",
    ])
    c.set(0, 2, "W").set(1, 2, "W").set(1, 1, "W").set(10, 4, "W").set(11, 4, "W")
    return c


@level(8, "Apple Tree", 2909)
def _():
    c = Canvas(14, 14, "C")
    c.rect(0, 12, 13, 13, "G")
    c.rect(6, 8, 7, 12, "T")
    c.ellipse(7, 5, 6.2, 4.6, "D")
    c.ellipse(6.4, 4.4, 4.8, 3.4, "G")
    for x, y in [(3, 4), (6, 2), (9, 4), (5, 6), (10, 7), (2, 7), (8, 5)]:
        c.set(x, y, "R")
    c.set(11, 12, "R").set(2, 12, "Y").set(3, 12, "Y").set(9, 12, "Y")
    return c


@level(10, "Fruit Basket", 3010)
def _():
    c = Canvas(16, 14, "W")
    c.circle(4.5, 6.2, 2.6, "R")
    c.circle(11.5, 6.2, 2.6, "O")
    c.circle(8, 5, 2.6, "Y")
    c.circle(6.3, 7.6, 1.6, "G").circle(9.6, 7.6, 1.6, "G")
    c.set(8, 2, "T").set(4, 3, "T").set(12, 3, "G").set(13, 3, "G").set(13, 2, "G")
    c.poly([(0.6, 8), (15.4, 8), (13.2, 13.8), (2.8, 13.8)], "T")
    for y in range(9, 14):
        for x in range(16):
            if c.px[y][x] == "T" and (x + 2 * y) % 4 == 0:
                c.set(x, y, "S")
    c.rect(0, 8, 15, 8, "T")
    c.replace("T", "S", where=lambda x, y: y == 8 and x % 2 == 0)
    return c


for n, name, seed, chunk, canvas in sorted(levels):
    canvas.show(f"L{10 + n} {name}")
    if OUT:
        save(canvas, f"c02_l{n:02d}", name, 2, seed, chunk, OUT)
