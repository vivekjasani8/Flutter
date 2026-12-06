"""Chapter 5 – Sweet Bakery (levels 41-50).

Shaped boards, as in chapter 4: the board follows the picture's outline
('.' is not part of the board), and no colour may cover about half of it.

    python tool/art/ch5.py                      # print the pictures
    python tool/art/ch5.py assets/levels        # write c05_l01..c05_l10.json
    python tool/art/ch5.py --sheet preview.png  # a picture of all ten

After writing, run `dart run tool/validate_levels.dart --write-par`.
"""
import math

from art import Canvas, Chapter

chapter = Chapter(5)


def level(n, name, seed, chunk=(3, 10)):
    return chapter.level(n, name, seed, chunk)


def ell(cx, cy, rx, ry):
    """Inside the ellipse centred on (cx, cy)."""
    return lambda x, y: ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1


def on(c, keys, test, colour):
    """Paint the cells that pass `test` and are already one of `keys`."""
    return c.fill_where(
        lambda x, y: c.px[int(y)][int(x)] in keys and test(x, y), colour)


def dots(c, keys, cells, colour):
    """Single cells, only where the picture already is one of `keys`."""
    for x, y in cells:
        if c.px[y][x] in keys:
            c.set(x, y, colour)
    return c


@level(5, "Croissant", 5110)
def _():
    c = Canvas(22, 15)
    c.fill_where(lambda x, y: y >= 11 and ell(11, 12.6, 10.8, 2.4)(x, y), "W")
    on(c, "W", lambda x, y: y > 13, "C")
    crescent = (lambda x, y: ell(11, 9.2, 10.8, 7.4)(x, y)
                and not ell(11, 14.2, 5.6, 4.4)(x, y) and y < 12.6)

    def lobe(x, y):
        t = (math.atan2(y - 13, x - 11) + math.pi) / math.pi * 7
        k = int(t)
        if k <= 0 or k >= 6:
            return "T"
        if t - k < 0.16:
            return "T"
        if not ell(11, 9.6, 9.4, 6.2)(x, y) and y < 8:
            return "S"
        return "Y" if k % 2 else "O"

    for y in range(c.h):
        for x in range(c.w):
            if crescent(x + 0.5, y + 0.5):
                c.set(x, y, lobe(x + 0.5, y + 0.5))
    return c


@level(3, "Donut", 5210)
def _():
    c = Canvas(20, 20)
    hole, outer = 3.3, 9.6

    def d(x, y):
        return math.hypot(x - 10, y - 10)

    c.fill_where(lambda x, y: hole < d(x, y) <= outer, "S")
    on(c, "S", lambda x, y: y > 11 and d(x, y) > 7.4, "O")

    def icing(x, y):
        edge = 7.6 + 0.9 * math.sin(math.atan2(y - 10, x - 10) * 7)
        return hole + 0.9 < d(x, y) <= edge

    on(c, "SO", icing, "M")
    on(c, "M", lambda x, y: d(x, y) < hole + 1.5 and y < 10, "T")
    dots(c, "M", [(6, 4), (12, 3), (15, 6), (16, 11), (4, 9), (5, 13), (13, 15), (9, 16)], "Y")
    dots(c, "M", [(9, 3), (14, 9), (3, 11), (8, 15), (15, 14)], "B")
    dots(c, "M", [(7, 6), (11, 5), (16, 8), (11, 16), (6, 16)], "W")
    return c


@level(6, "Cupcake", 5309)
def _():
    c = Canvas(18, 22)
    c.poly([(0.6, 13), (17.4, 13), (15, 21.9), (3, 21.9)], "C")

    def pleat(x, y):
        half = 8.4 - 2.4 * (y - 13) / 9
        return int(((x - 9) / half + 1) * 4) % 2 == 1

    on(c, "C", pleat, "B")
    for cx, cy, rx, ry, col in [(9, 12.4, 8.6, 2.4, "M"), (9, 9.4, 7, 2.6, "W"),
                                (9, 6.4, 5.2, 2.4, "M"), (9, 4, 3, 1.8, "W")]:
        c.fill_where(ell(cx, cy, rx, ry), col)
    c.fill_where(ell(10, 1.4, 1.5, 1.4), "R")
    c.set(11, 0, "T").set(12, 0, "T").set(10, 0, "T")
    dots(c, "MW", [(5, 11), (12, 12), (9, 8), (14, 10), (7, 5), (11, 5)], "Y")
    dots(c, "MW", [(10, 11), (3, 12), (12, 7), (6, 9), (8, 3)], "G")
    return c


@level(7, "Cake Slice", 5413)
def _():
    c = Canvas(22, 19)
    c.fill_where(lambda x, y: y >= 16 and ell(11, 17, 11, 2)(x, y), "C")
    c.poly([(4.6, 5), (21, 5), (21, 16), (1.4, 16)], "Y")
    on(c, "Y", lambda x, y: 9 <= y < 10, "R")
    on(c, "Y", lambda x, y: 10 <= y < 11, "W")
    on(c, "Y", lambda x, y: 14 <= y, "T")
    on(c, "Y", lambda x, y: y < 7 + (1 if int(x) % 4 == 1 else 0) - (1 if int(x) % 4 == 3 else 0), "M")
    c.fill_where(ell(16, 2.8, 2.6, 2.4), "R")
    c.paste(14, 0, ["GDDG", " DG "])
    dots(c, "R", [(15, 2), (17, 3), (16, 4)], "Y")
    dots(c, "Y", [(8, 7), (13, 12), (17, 8), (6, 12)], "S")
    return c


@level(8, "Macarons", 5505)
def _():
    c = Canvas(18, 22)
    for cy, shell, fill in [(3.6, "M", "W"), (10.8, "G", "Y"), (18, "P", "W")]:
        c.fill_where(lambda x, y, cy=cy: y < cy - 0.4 and ell(9, cy - 0.4, 8.2, 3.2)(x, y), shell)
        c.fill_where(lambda x, y, cy=cy: y > cy + 0.4 and ell(9, cy + 0.4, 8.2, 3.2)(x, y), shell)
        c.fill_where(lambda x, y, cy=cy: abs(y - cy) <= 0.6 and abs(x - 9) < 7.6, fill)
        c.set(5, int(cy) - 2, "W").set(6, int(cy) - 3, "W")
    dots(c, "G", [(4, 9), (13, 9)], "D")
    c.set(12, 8, "D")
    return c


@level(4, "Ice Cream", 5613)
def _():
    c = Canvas(16, 24)
    c.poly([(1.4, 12), (14.6, 12), (8, 23.9)], "O")
    on(c, "O", lambda x, y: (int(x) + int(y)) % 4 == 0 or (int(x) - int(y)) % 4 == 0, "T")
    scallop = lambda x, y: math.sin(x * 2.2) * 0.6
    c.fill_where(lambda x, y: ell(8, 10.6, 7.8, 3.4)(x, y) or (y < 13.6 + scallop(x, y) and ell(8, 11.4, 7.8, 3.4)(x, y)), "G")
    c.fill_where(ell(8, 7, 6.6, 3), "M")
    c.fill_where(ell(8, 3.6, 5, 2.6), "W")
    c.fill_where(ell(8, 0.9, 1.2, 1.1), "R")
    dots(c, "M", [(4, 7), (7, 6), (10, 8), (12, 6), (6, 8)], "Y")
    dots(c, "W", [(6, 3), (9, 2), (10, 4)], "T")
    dots(c, "G", [(4, 11), (11, 10), (8, 12)], "D")
    return c


@level(1, "Gingerbread", 5711)
def _():
    c = Canvas(20, 22)
    shape = [ell(10, 4.6, 4.2, 4.2), ell(10, 12, 5, 5.2), ell(3.6, 10.2, 3.6, 1.9),
             ell(16.4, 10.2, 3.6, 1.9), ell(6.8, 18.4, 2.5, 3.6), ell(13.2, 18.4, 2.5, 3.6)]
    inner = [ell(10, 4.6, 3, 3), ell(10, 12, 3.8, 4), ell(3.6, 10.2, 2.6, 0.9),
             ell(16.4, 10.2, 2.6, 0.9), ell(6.8, 18.4, 1.4, 2.6), ell(13.2, 18.4, 1.4, 2.6)]
    c.fill_where(lambda x, y: any(s(x, y) for s in shape), "T")
    on(c, "T", lambda x, y: any(s(x, y) for s in inner), "O")
    c.rect(8, 3, 8, 4, "K").rect(11, 3, 11, 4, "K")
    c.set(8, 6, "W").set(9, 7, "W").set(10, 7, "W").set(11, 6, "W")
    for x in (1, 2, 17, 18):
        c.set(x, 9 + x % 2, "W")
    for y, x0 in [(19, 5), (19, 12)]:
        c.set(x0, y, "W").set(x0 + 1, y + 1, "W").set(x0 + 2, y, "W")
    c.paste(8, 8, ["M  M", "MMMM", "M  M"])
    c.rect(9, 12, 10, 13, "R")
    c.rect(9, 15, 10, 16, "G")
    return c


@level(2, "Teapot", 5808)
def _():
    c = Canvas(24, 18)
    c.fill_where(ell(11, 11, 8, 6), "B")
    c.fill_where(lambda x, y: 2.6 ** 2 >= (x - 2.8) ** 2 + (y - 10.4) ** 2 >= 1.2 ** 2 or
                 (3.4 <= x <= 5 and 7.2 <= y <= 13.6 and abs(y - 10.4) > 1.6), "N")
    c.poly([(17, 9), (19, 12), (23.6, 4.4), (22.4, 3.6)], "N")
    c.fill_where(lambda x, y: y < 5.6 and ell(11, 5.6, 5.4, 1.8)(x, y), "N")
    c.fill_where(ell(11, 2.6, 1.3, 1.2), "Y")
    c.rect(6, 16, 16, 17, "N")
    on(c, "B", lambda x, y: 9 <= y < 13 and 4 < x < 19, "C")
    dots(c, "C", [(6, 10), (10, 11), (14, 10), (17, 11), (8, 12), (12, 12)], "M")
    dots(c, "C", [(7, 10), (11, 11), (15, 10), (5, 11), (9, 12), (13, 12)], "G")
    dots(c, "B", [(6, 7), (9, 6), (12, 7), (15, 6), (8, 14), (12, 15), (15, 14), (5, 14)], "W")
    return c


@level(9, "Cherry Pie", 5914)
def _():
    c = Canvas(22, 17)
    c.fill_where(lambda x, y: ell(11, 9.6, 10.8, 6.4)(x, y) and y > 8, "E")
    c.fill_where(ell(11, 7, 10.8, 6.4), "O")
    on(c, "O", ell(11, 7, 9, 5), "R")
    on(c, "R", lambda x, y: (int(x) + int(y)) % 5 < 2 or (int(x) - int(y)) % 5 < 2, "S")
    on(c, "E", lambda x, y: y > 14, "T")
    c.paste(9, 0, [" W  W", "W  W "])
    return c


@level(10, "Birthday Cake", 6011)
def _():
    c = Canvas(22, 24)
    c.fill_where(lambda x, y: y >= 21 and ell(11, 21.6, 10.8, 2)(x, y), "C")
    c.rect(9, 22, 12, 23, "E")
    c.rect(2, 14, 19, 21, "M")
    c.rect(5, 8, 16, 13, "Y")
    on(c, "M", lambda x, y: y < 15.6 + (1 if int(x) % 3 == 0 else 0), "W")
    on(c, "Y", lambda x, y: y < 9.6 + (1 if int(x) % 3 == 1 else 0), "W")
    for x in (7, 10, 13):
        c.rect(x, 3, x, 7, "B")
        c.set(x, 4, "W").set(x, 6, "W")
        c.set(x, 2, "Y").set(x, 1, "O")
    dots(c, "M", [(4, 18), (8, 19), (12, 17), (16, 19), (18, 17), (6, 17)], "Y")
    dots(c, "Y", [(7, 11), (12, 12), (14, 11)], "R")
    dots(c, "W", [(3, 14), (18, 14), (6, 8), (15, 8)], "R")
    return c


chapter.run()
