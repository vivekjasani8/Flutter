"""Chapter 3 – Seaside (levels 21-30).

    python tool/art/ch3.py                      # print the pictures
    python tool/art/ch3.py assets/levels        # write c03_l01..c03_l10.json
    python tool/art/ch3.py --sheet preview.png  # a picture of all ten

After writing, run `dart run tool/validate_levels.dart --write-par`.
"""
import math

from art import Canvas, Chapter

chapter = Chapter(3)
level = chapter.level


def sea_and_sand(c, sea_top, sand_top, sky="C", sea="B", sand="S"):
    """Sky above, sea in the middle, sand below."""
    c.fill_where(lambda x, y: True, sky)
    c.rect(0, sea_top, c.w - 1, c.h - 1, sea)
    c.rect(0, sand_top, c.w - 1, c.h - 1, sand)
    return c


def wedges(c, cx, cy, test, colours, start=-math.pi / 2):
    """Colour the cells that pass `test` in equal slices around (cx, cy)."""
    n = len(colours)

    def pick(x, y):
        a = (math.atan2(y - cy, x - cx) - start) % (2 * math.pi)
        return colours[int(a / (2 * math.pi) * n) % n]

    for y in range(c.h):
        for x in range(c.w):
            if test(x + 0.5, y + 0.5):
                c.set(x, y, pick(x + 0.5, y + 0.5))
    return c


@level(7, "Beach Ball", 3102)
def _():
    c = sea_and_sand(Canvas(14, 14), 3, 8)
    c.ellipse(7.8, 12.8, 4.6, 0.9, "E")
    cx, cy, r = 7, 7.2, 5.1
    wedges(c, cx, cy, lambda x, y: (x - cx) ** 2 + (y - cy) ** 2 <= r * r,
           ["G", "G", "W", "R", "R", "W", "Y", "Y", "W"],
           start=-math.pi / 2 - math.pi / 3)
    c.circle(cx, cy, 1.0, "W")
    return c


@level(4, "Sailboat", 3208)
def _():
    c = sea_and_sand(Canvas(14, 14), 9, 14)
    for x, y in [(0, 10), (1, 10), (5, 12), (6, 12), (10, 11), (11, 11), (12, 13), (2, 13)]:
        c.set(x, y, "N")
    c.circle(12.3, 1.4, 1.9, "Y")
    c.ellipse(2.6, 2, 2.2, 0.9, "W")
    c.poly([(7, 1), (7, 8.6), (12.2, 8.6)], "W")
    c.poly([(6, 2.4), (6, 8.6), (2.2, 8.6)], "W")
    c.rect(8, 5, 9, 5, "R")
    c.rect(6, 0, 6, 9, "T")
    c.set(7, 0, "R")
    c.poly([(1.2, 8.9), (12.8, 8.9), (10.8, 11.2), (3.2, 11.2)], "R")
    return c


@level(1, "Lighthouse", 3303)
def _():
    c = sea_and_sand(Canvas(14, 16), 12, 16)
    for x, y in [(0, 13), (1, 13), (12, 13), (13, 13), (2, 15), (11, 15)]:
        c.set(x, y, "N")
    c.ellipse(7, 13.6, 5.2, 2.1, "E")
    c.poly([(9.2, 1.2), (14, 0), (14, 3.2)], "Y")
    c.poly([(4.8, 1.2), (0, 0), (0, 3.2)], "Y")
    c.poly([(5.1, 4), (8.9, 4), (9.7, 12.6), (4.3, 12.6)], "W")
    c.replace("W", "R", where=lambda x, y: 4 <= y <= 12 and (y // 2) % 2 == 0)
    c.rect(4, 3, 9, 3, "N")
    c.rect(5, 1, 8, 2, "Y")
    c.rect(6, 0, 7, 0, "R")
    c.rect(6, 10, 7, 11, "N")
    c.set(7, 6, "N")
    return c


@level(9, "Little Fish", 3404, chunk=(4, 11))
def _():
    c = Canvas(16, 12, "B")
    c.rect(0, 6, 15, 11, "N")
    c.rect(0, 10, 15, 11, "S")
    c.fill_where(lambda x, y: y > 6 and abs(x - 1.5 - 0.4 * math.sin(y)) < 0.6, "G")
    c.fill_where(lambda x, y: y > 4 and abs(x - 14 - 0.5 * math.sin(y * 1.3)) < 0.7, "G")
    c.ellipse(7, 5.6, 5, 3.1, "O")
    c.poly([(11, 5.6), (14.4, 2.6), (14.4, 8.6)], "O")
    c.rect(4, 3, 4, 8, "W")
    c.rect(9, 3, 9, 8, "W")
    c.paste(5, 1, [" YY", "YYYY"])
    c.set(3, 5, "N")
    for x, y in [(1, 1), (2, 3), (3, 0), (13, 0)]:
        c.set(x, y, "W")
    return c


@level(5, "Crab", 3511)
def _():
    c = Canvas(16, 14, "S")
    c.rect(0, 0, 15, 3, "B")
    c.fill_where(lambda x, y: 3 <= y <= 5 and y < 4.6 + 0.8 * math.sin(x * 1.1), "W")
    c.ellipse(8, 9.4, 4.8, 2.8, "R")
    for side in (-1, 1):
        cx = 8 + side * 5.6
        c.circle(cx, 5.6, 1.9, "R")
        c.set(int(cx + side * 0.4), 4, "S")
        c.set(int(cx + side * 0.4), 5, "S")
        c.line(int(8 + side * 3), 8, int(cx - side * 0.5), 7, "R")
        for k in range(3):
            c.line(int(8 + side * 3.4), 10 + k, int(8 + side * 6.4), 11 + k, "R")
        c.set(int(8 + side * 1.6), 6, "R")
        c.set(int(8 + side * 1.6), 5, "W")
    c.set(6, 5, "W").set(9, 5, "W")
    c.set(6, 4, "K").set(9, 4, "K")
    c.set(7, 10, "K").set(8, 10, "K").set(6, 9, "K").set(9, 9, "K")
    for x, y in [(6, 8), (10, 8), (8, 11)]:
        c.set(x, y, "O")
    return c


@level(2, "Seashell", 3606)
def _():
    c = Canvas(14, 14, "S")
    c.rect(0, 0, 13, 2, "B")
    c.fill_where(lambda x, y: 2 <= y <= 4 and y < 3.6 + 0.7 * math.sin(x * 0.9), "W")
    bx, by, r = 7, 12.2, 7.6

    def fan(x, y):
        a = math.atan2(y - by, x - bx)
        d = math.hypot(x - bx, y - by)
        edge = r - 0.45 * abs(math.sin(a * 9))
        return -math.pi * 0.86 < a < -math.pi * 0.14 and d <= edge

    wedges(c, bx, by, fan, ["O", "Y"] * 6, start=-math.pi)
    c.rect(5, 11, 9, 12, "O")
    c.circle(2.2, 11.6, 1.4, "M").set(2, 11, "W")
    c.set(12, 12, "M").set(11, 12, "M").set(12, 11, "M")
    return c


@level(8, "Beach Umbrella", 3708)
def _():
    c = sea_and_sand(Canvas(16, 14), 7, 10)
    c.circle(2, 1.6, 1.7, "Y")
    cx, cy = 8.5, 6.2
    wedges(c, cx, cy,
           lambda x, y: y < cy and ((x - cx) / 7) ** 2 + ((y - cy) / 4.6) ** 2 <= 1,
           ["R", "W"] * 3, start=math.pi)
    c.rect(8, 6, 8, 12, "T")
    return c


@level(3, "Starfish", 3808)
def _():
    c = Canvas(14, 14, "S")
    c.fill_where(lambda x, y: y < 7.5 - 0.5 * x + 0.7 * math.sin(x * 1.2), "C")
    c.fill_where(lambda x, y: y < 4.2 - 0.5 * x, "B")
    c.fill_where(
        lambda x, y: abs(y - (7.8 - 0.5 * x + 0.7 * math.sin(x * 1.2))) < 0.55, "W")
    cx, cy = 7.6, 8
    pts = []
    for k in range(10):
        a = -math.pi / 2 + k * math.pi / 5
        rad = 6.2 if k % 2 == 0 else 2.6
        pts.append((cx + rad * math.cos(a), cy + rad * math.sin(a)))
    c.poly(pts, "O")
    for x, y in [(7, 4), (7, 6), (5, 8), (9, 8), (4, 10), (11, 10), (7, 9)]:
        c.set(x, y, "Y")
    for x, y in [(1, 12), (2, 12), (12, 2), (12, 1), (13, 12)]:
        c.set(x, y, "E")
    return c


@level(6, "Whale", 3913)
def _():
    c = Canvas(18, 14, "C")
    c.rect(0, 7, 17, 13, "B")
    for x in range(0, 18, 4):
        c.set(x, 9, "W").set(x + 1, 9, "W")
        c.set(x + 2, 12, "W")
    c.circle(15.5, 1.5, 1.8, "Y")
    c.ellipse(8, 8.4, 6.6, 3.4, "N")
    c.poly([(13, 8), (15.6, 5.4), (17.6, 3.6), (17.2, 6.2), (14.4, 9)], "N")
    c.fill_where(lambda x, y: y > 9.6 and ((x - 8) / 6.2) ** 2 + ((y - 8.4) / 3.2) ** 2 <= 1, "W")
    c.set(4, 7, "W")
    c.rect(6, 2, 6, 4, "W")
    c.set(5, 1, "W").set(4, 2, "W").set(7, 1, "W").set(8, 2, "W").set(6, 1, "W")
    return c


@level(10, "Sandcastle", 4010, chunk=(4, 11))
def _():
    c = sea_and_sand(Canvas(18, 18), 7, 11)
    c.fill_where(lambda x, y: y > 10 and y < 11.6 + 0.6 * math.sin(x * 0.8), "W")
    c.ellipse(3.5, 2.2, 2.4, 0.9, "W")
    c.rect(3, 9, 14, 15, "Y")
    c.rect(2, 5, 5, 15, "Y")
    c.rect(12, 5, 15, 15, "Y")
    c.rect(7, 4, 10, 9, "Y")
    for x in (2, 4, 12, 14):
        c.set(x, 4, "Y")
    for x in (7, 9):
        c.set(x, 3, "Y")
    for x in (3, 5, 13, 15):
        c.set(x, 4, "C")
    c.rect(8, 12, 9, 15, "T")
    c.set(3, 8, "T").set(4, 8, "T").set(13, 8, "T").set(14, 8, "T").set(8, 6, "T")
    c.rect(10, 0, 10, 2, "T")
    c.rect(11, 0, 13, 1, "R")
    c.poly([(14.2, 13), (17.8, 13), (17.2, 17.4), (14.8, 17.4)], "R")
    for x, y in [(1, 16), (6, 17), (12, 17), (2, 17)]:
        c.set(x, y, "M")
    return c


chapter.run()
