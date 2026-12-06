"""Chapter 6 – Winter Village (levels 51-60).

Shaped boards, as in chapters 4-5: the board follows the picture's
outline ('.' is not part of the board), and no colour may cover about half
of it. Snow is split into white and light blue.

    python tool/art/ch6.py                      # print the pictures
    python tool/art/ch6.py assets/levels        # write c06_l01..c06_l10.json
    python tool/art/ch6.py --sheet preview.png  # a picture of all ten

After writing, run `dart run tool/validate_levels.dart --write-par`.
"""
import math

from art import Canvas, Chapter

chapter = Chapter(6)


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


@level(4, "Mitten", 6102)
def _():
    c = Canvas(18, 22)
    body = lambda x, y: ell(10, 6.8, 6.4, 6.4)(x, y) or (6.8 <= y <= 16 and 3.6 <= x <= 16.4)
    c.fill_where(body, "R")
    c.fill_where(ell(3.2, 11, 2.4, 3.6), "R")
    on(c, "R", lambda x, y: 8 <= y < 11 and x > 4, "W")
    dots(c, "W", [(6, 9), (9, 9), (12, 9), (15, 9)], "G")
    on(c, "R", lambda x, y: 12 <= y < 14 and x > 4, "W")
    dots(c, "W", [(5, 12), (8, 13), (11, 12), (14, 13)], "Y")
    dots(c, "R", [(7, 3), (12, 3), (10, 5), (7, 13), (13, 13), (10, 15), (15, 5)], "W")
    c.rect(3, 16, 17, 21, "W")
    on(c, "W", lambda x, y: y >= 16 and int(x) % 2 == 0, "E")
    return c


@level(2, "Snowman", 6205)
def _():
    c = Canvas(18, 24)
    balls = [(9, 18.4, 7.2, 5.4), (9, 11.2, 5.4, 4.2), (9, 5.8, 4, 3.6)]
    for b in balls:
        c.fill_where(ell(*b), "W")
    for cx, cy, rx, ry in balls:
        on(c, "W", lambda x, y, cx=cx, cy=cy, rx=rx, ry=ry:
           ell(cx, cy, rx, ry)(x, y) and not ell(cx - 2.2, cy - 1.8, rx, ry)(x, y), "C")
    c.rect(6, 0, 11, 2, "K")
    c.rect(4, 3, 13, 3, "K")
    c.rect(6, 2, 11, 2, "R")
    c.set(7, 5, "K").set(10, 5, "K")
    c.rect(9, 6, 11, 6, "O")
    c.set(7, 7, "K").set(8, 8, "K").set(10, 8, "K")
    on(c, "WC", lambda x, y: 9 <= y < 10.2, "R")
    on(c, "R", lambda x, y: int(x) % 3 == 0, "M")
    c.rect(11, 10, 12, 13, "R")
    c.set(9, 12, "K").set(9, 14, "K").set(9, 16, "K")
    c.line(4, 10, 0, 6, "T").set(1, 5, "T")
    c.line(13, 10, 17, 6, "T").set(16, 5, "T")
    return c


@level(5, "Penguin", 6307)
def _():
    c = Canvas(18, 22)
    c.fill_where(ell(9, 12.6, 7.2, 9), "N")
    c.fill_where(ell(2, 13.4, 1.7, 4.2), "N")
    c.fill_where(ell(16, 13.4, 1.7, 4.2), "N")
    c.fill_where(ell(9, 14.8, 4.8, 6.2), "W")
    c.fill_where(ell(7, 7.6, 2.1, 1.9), "W")
    c.fill_where(ell(11, 7.6, 2.1, 1.9), "W")
    c.rect(7, 6, 7, 7, "K").rect(11, 6, 11, 7, "K")
    c.paste(8, 9, ["OOO", " O "])
    c.rect(4, 9, 5, 9, "M").rect(13, 9, 14, 9, "M")
    c.fill_where(lambda x, y: y < 5 and ell(9, 5, 5.8, 4.2)(x, y), "B")
    on(c, "B", lambda x, y: y >= 4, "W")
    c.fill_where(ell(9, 0.9, 1.3, 1.1), "W")
    on(c, "NW", lambda x, y: 11 <= y < 12.2 and 2 < x < 16, "R")
    c.rect(12, 12, 13, 15, "R")
    on(c, "R", lambda x, y: int(x) % 3 == 1 and y < 12.2, "Y")
    c.fill_where(ell(6, 21.4, 2.2, 1), "O")
    c.fill_where(ell(12, 21.4, 2.2, 1), "O")
    return c


@level(3, "Hot Cocoa", 6411)
def _():
    c = Canvas(22, 20)
    c.fill_where(lambda x, y: y >= 17 and ell(10, 18, 10, 2)(x, y), "E")
    on(c, "E", lambda x, y: y < 18, "W")
    c.fill_where(lambda x, y: (2.5 <= x <= 16.5 and 7 <= y <= 17) or ell(9.5, 17, 7, 1.2)(x, y), "R")
    c.fill_where(lambda x, y: x > 16 and 1.6 ** 2 <= (x - 17.4) ** 2 + (y - 11.6) ** 2 <= 3.6 ** 2, "R")
    c.fill_where(ell(9.5, 7.2, 7, 1.3), "T")
    on(c, "R", lambda x, y: 10 <= y < 14 and x < 16.6, "W")
    on(c, "R", lambda x, y: y >= 16 and x < 16.6, "W")
    dots(c, "W", [(4, 12), (7, 12), (10, 12), (13, 12), (16, 12)], "G")
    dots(c, "W", [(5, 11), (8, 13), (11, 11), (14, 13), (6, 10), (12, 10)], "R")
    c.rect(5, 5, 6, 6, "W")
    c.rect(9, 4, 10, 5, "M")
    c.rect(12, 5, 13, 6, "W")
    c.set(9, 3, "W").set(10, 2, "W").set(9, 1, "W").set(10, 0, "W")
    c.set(13, 4, "W").set(14, 3, "W").set(13, 2, "W")
    return c


@level(1, "Snowflake", 6509)
def _():
    c = Canvas(22, 22)
    cx, cy = 11, 11

    def near(x, y, ax, ay, bx, by, width):
        dx, dy = bx - ax, by - ay
        t = max(0, min(1, ((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy)))
        return math.hypot(x - (ax + t * dx), y - (ay + t * dy)) <= width

    arms, branches, tips = [], [], []
    for k in range(6):
        a = math.pi / 2 + k * math.pi / 3
        ex, ey = cx + 10.4 * math.cos(a), cy + 10.4 * math.sin(a)
        arms.append((cx, cy, ex, ey))
        bx, by = cx + 6 * math.cos(a), cy + 6 * math.sin(a)
        for s in (-1, 1):
            b = a + s * math.pi / 3.2
            branches.append((bx, by, bx + 3.6 * math.cos(b), by + 3.6 * math.sin(b)))
        tips.append((cx + 9.6 * math.cos(a), cy + 9.6 * math.sin(a)))
    c.fill_where(lambda x, y: any(near(x, y, *s, 1.0) for s in arms), "W")
    c.fill_where(lambda x, y: any(near(x, y, *s, 0.8) for s in branches), "C")
    c.fill_where(lambda x, y: any(math.hypot(x - tx, y - ty) <= 1.3 for tx, ty in tips), "B")
    c.fill_where(lambda x, y: math.hypot(x - cx, y - cy) <= 3.2, "B")
    c.fill_where(lambda x, y: math.hypot(x - cx, y - cy) <= 1.8, "P")
    c.set(11, 11, "W").set(10, 11, "W").set(11, 10, "W")
    return c


@level(7, "Winter Tree", 6607)
def _():
    c = Canvas(20, 24)
    tiers = [(2, 7, 3.6), (5, 11, 5.6), (9, 15.5, 7.4), (13, 19.5, 9)]
    for top, base, half in tiers:
        tier = (lambda x, y, t=top, b=base, h=half:
                t <= y <= b + 0.6 and abs(x - 10) <= h * (y - t) / (b - t))
        c.fill_where(tier, "G")
        on(c, "G", lambda x, y, tier=tier, b=base: tier(x, y) and y > b - 0.4, "W")
    on(c, "G", lambda x, y: x > 10.4 + 0.3 * (y % 3), "D")
    c.paste(9, 0, [" Y", "YYY", " Y"])
    dots(c, "GD", [(8, 6), (12, 9), (7, 10), (10, 13), (14, 14), (5, 16), (9, 17), (15, 18)], "R")
    dots(c, "GD", [(11, 5), (8, 12), (12, 15), (6, 18), (13, 11)], "B")
    dots(c, "GD", [(10, 8), (5, 14), (11, 18), (16, 16)], "Y")
    c.rect(9, 20, 10, 21, "T")
    c.rect(2, 20, 6, 23, "R")
    c.rect(4, 20, 4, 23, "Y")
    c.rect(2, 21, 6, 21, "Y")
    c.rect(13, 20, 17, 23, "B")
    c.rect(15, 20, 15, 23, "W")
    c.rect(13, 21, 17, 21, "W")
    return c


@level(9, "Log Cabin", 6707)
def _():
    c = Canvas(24, 22)
    c.fill_where(lambda x, y: y >= 18.6 and ell(12, 21, 12, 2.8)(x, y), "W")
    on(c, "W", lambda x, y: y >= 20.6, "C")
    c.rect(4, 11, 19, 18, "T")
    on(c, "T", lambda x, y: (int(y) // 2) % 2 == 0, "O")
    c.rect(16, 2, 18, 7, "E")
    c.rect(16, 2, 18, 2, "W")
    c.set(17, 1, "E").set(18, 0, "E").set(19, 0, "E")
    c.poly([(0.4, 12), (23.6, 12), (12, 1.4)], "W")
    c.poly([(2.6, 11), (21.4, 11), (12, 3.6)], "R")
    for x in range(2, 22, 3):
        c.set(x, 12, "C")
    c.rect(6, 13, 8, 15, "Y")
    c.rect(15, 13, 17, 15, "Y")
    c.set(7, 14, "T").set(16, 14, "T")
    c.rect(10, 14, 13, 18, "R")
    c.set(12, 16, "Y")
    c.paste(10, 13, [" GG ", "G  G"])
    return c


@level(8, "Sled", 6814)
def _():
    c = Canvas(24, 17)
    c.rect(0, 16, 23, 16, "W")
    c.rect(1, 15, 22, 15, "C")
    c.rect(2, 14, 20, 14, "E")
    c.fill_where(lambda x, y: x > 19.5 and 1.4 ** 2 <= (x - 20) ** 2 + (y - 11.6) ** 2 <= 2.6 ** 2, "E")
    for x in (5, 11, 17):
        c.rect(x, 11, x, 13, "T")
    c.rect(3, 9, 19, 10, "R")
    on(c, "R", lambda x, y: int(x) % 4 == 2, "Y")
    c.rect(4, 3, 9, 8, "G")
    c.rect(6, 3, 7, 8, "R")
    c.paste(5, 1, ["R  R", " RR "])
    c.rect(11, 5, 15, 8, "Y")
    c.rect(13, 5, 13, 8, "M")
    c.rect(11, 6, 15, 6, "M")
    c.rect(16, 2, 19, 8, "B")
    c.rect(17, 2, 17, 8, "W")
    c.set(16, 1, "W").set(18, 1, "W")
    return c


@level(6, "Ice Skate", 6916)
def _():
    c = Canvas(20, 21)
    c.rect(4, 2, 11, 15, "W")
    c.fill_where(lambda x, y: 10 <= y <= 15.6 and (x <= 15 or ell(15, 13, 3.6, 2.7)(x, y)), "W")
    on(c, "W", lambda x, y: x < 6, "C")
    on(c, "W", lambda x, y: y > 13.2 and x > 6, "C")
    c.rect(3, 0, 12, 2, "P")
    on(c, "P", lambda x, y: int(x) % 2 == 1 and y < 1, "M")
    c.fill_where(ell(13.6, 3.6, 1.2, 1.2), "M")
    c.fill_where(ell(14.4, 6, 1.2, 1.2), "M")
    c.set(12, 3, "M")
    for y in range(3, 12):
        c.set(9 if y % 2 else 10, y, "R")
    c.rect(4, 16, 17, 16, "N")
    for x in (6, 14):
        c.rect(x, 17, x, 18, "E")
    c.rect(3, 19, 18, 19, "E")
    c.set(19, 18, "E").set(19, 17, "E").set(2, 19, "E")
    return c


@level(10, "Snow Globe", 7019)
def _():
    c = Canvas(22, 24)
    c.fill_where(ell(11, 10.4, 9.6, 9.6), "B")
    on(c, "B", lambda x, y: not ell(11, 10.4, 8.3, 8.3)(x, y), "C")
    on(c, "C", lambda x, y: 3 < x < 9 and y < 6, "W")
    on(c, "B", lambda x, y: y > 14.6 + 0.8 * math.sin(x * 0.7), "W")
    c.rect(6, 10, 11, 14, "T")
    c.poly([(5, 10.6), (12.4, 10.6), (8.7, 6.6)], "R")
    dots(c, "R", [(8, 7), (9, 7), (7, 8)], "W")
    c.set(7, 12, "Y").set(8, 12, "Y").set(10, 12, "Y").set(10, 13, "Y")
    c.poly([(13.4, 13.6), (17.6, 13.6), (15.5, 6.4)], "D")
    on(c, "D", lambda x, y: x < 15.4, "G")
    c.set(15, 14, "T").set(15, 15, "T").set(16, 15, "T")
    dots(c, "B", [(5, 4), (9, 3), (13, 3), (16, 5), (4, 8), (18, 9), (12, 6), (3, 12)], "W")
    c.poly([(4.6, 19.2), (17.4, 19.2), (19.4, 23.9), (2.6, 23.9)], "T")
    c.rect(8, 21, 13, 22, "Y")
    return c


chapter.run()
