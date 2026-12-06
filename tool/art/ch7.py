"""Chapter 7 – City Trip (levels 61-70).

Shaped boards, as in chapters 4-6: the board follows the picture's
outline ('.' is not part of the board), and no colour may cover about half
of it. From level 61 the plan allows 32x32 and chunks of 2-8; these boards
stay at 30 or less so the chapter doesn't jump in difficulty.

    python tool/art/ch7.py                      # print the pictures
    python tool/art/ch7.py assets/levels        # write c07_l01..c07_l10.json
    python tool/art/ch7.py --sheet preview.png  # a picture of all ten

After writing, run `dart run tool/validate_levels.dart --write-par`.
"""
import math

from art import Canvas, Chapter

chapter = Chapter(7)


def level(n, name, seed, chunk=(2, 8)):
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


def near(x, y, ax, ay, bx, by, width):
    """Within `width` of the segment from (ax, ay) to (bx, by)."""
    dx, dy = bx - ax, by - ay
    t = max(0, min(1, ((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy)))
    return math.hypot(x - (ax + t * dx), y - (ay + t * dy)) <= width


def ring(cx, cy, r_in, r_out):
    return lambda x, y: r_in <= math.hypot(x - cx, y - cy) <= r_out


@level(2, "Traffic Light", 7109)
def _():
    c = Canvas(14, 24)
    c.rect(5, 18, 8, 22, "E")
    c.rect(3, 23, 10, 23, "N")
    c.rect(2, 0, 11, 17, "Y")
    c.rect(2, 0, 11, 0, "N")
    for i, col in enumerate("ROG"):
        cy = 3.4 + i * 5.2
        c.fill_where(lambda x, y, cy=cy: y < cy and ell(6.5, cy, 3.8, 2.8)(x, y), "K")
        c.fill_where(ell(6.5, cy + 0.5, 2.6, 2.2), col)
        c.set(5, int(cy), "W")
    c.rect(0, 6, 1, 7, "N").rect(12, 6, 13, 7, "N")
    return c


@level(7, "Hot Dog", 7205)
def _():
    c = Canvas(26, 14)
    c.poly([(0.5, 8), (25.5, 8), (23, 13.9), (3, 13.9)], "W")
    on(c, "W", lambda x, y: (int(x) // 2) % 2 == 0, "R")
    c.fill_where(lambda x, y: y < 6.6 and ell(13, 6.2, 11.6, 3.8)(x, y), "S")
    c.fill_where(ell(13, 6.6, 12.8, 1.8), "T")
    c.fill_where(lambda x, y: y > 6.8 and ell(13, 7.6, 11.6, 2.6)(x, y), "O")
    on(c, "T", lambda x, y: int(y) == (6 if (int(x) // 2) % 2 == 0 else 7) and 2 < x < 24, "Y")
    dots(c, "S", [(6, 4), (11, 3), (16, 4), (20, 4)], "G")
    dots(c, "S", [(8, 4), (13, 4), (18, 3)], "G")
    return c


@level(6, "Suitcase", 7307)
def _():
    c = Canvas(22, 18)
    c.rect(8, 0, 13, 0, "K").rect(8, 1, 8, 2, "K").rect(13, 1, 13, 2, "K")
    body = lambda x, y: 1 <= x <= 21 and 3 <= y <= 15.6 and not (
        (x < 2 or x > 20) and (y < 4 or y > 14.6))
    c.fill_where(body, "B")
    on(c, "B", lambda x, y: int(x) % 4 in (2, 3), "C")
    on(c, "BC", lambda x, y: (x < 2.6 or x > 19.4) and (y < 5 or y > 13.6), "E")
    c.fill_where(ell(4.5, 16.8, 1.3, 1.2), "K")
    c.fill_where(ell(17.5, 16.8, 1.3, 1.2), "K")
    c.fill_where(ell(6, 7, 1.8, 1.8), "R")
    c.fill_where(ell(15.6, 6.4, 1.6, 1.6), "Y")
    c.paste(13, 10, ["MM MM", "MMMMM", " MMM ", "  M  "])
    c.rect(3, 11, 8, 13, "W")
    c.rect(4, 12, 7, 12, "N")
    c.set(17, 12, "G").set(18, 12, "G").set(18, 11, "G")
    return c


@level(4, "Camera", 7404)
def _():
    c = Canvas(22, 16)
    c.rect(7, 0, 14, 2, "E")
    c.rect(1, 3, 20, 5, "E")
    c.rect(8, 1, 9, 1, "C")
    c.rect(16, 1, 18, 2, "R")
    c.rect(2, 1, 5, 2, "W")
    c.fill_where(lambda x, y: 0 <= x <= 22 and 6 <= y <= 15.6 and not (
        (x < 1 or x > 21) and y > 14.6), "T")
    c.fill_where(ell(11, 10.6, 5.4, 5.2), "N")
    c.fill_where(ell(11, 10.6, 4, 3.9), "K")
    c.fill_where(ell(11, 10.6, 2.8, 2.7), "B")
    c.set(10, 9, "W").set(9, 10, "W").set(10, 10, "W")
    c.set(12, 12, "C").set(13, 11, "C").set(12, 11, "C")
    c.rect(2, 7, 4, 8, "Y")
    return c


@level(1, "Taxi", 7505)
def _():
    c = Canvas(26, 14)
    c.fill_where(lambda x, y: 6 <= y <= 10.6 and (1 <= x <= 25 or (x < 1 and 7 < y < 10)), "Y")
    c.poly([(5, 6.2), (21, 6.2), (18, 1.8), (8, 1.8)], "Y")
    c.poly([(6.8, 6), (12.4, 6), (12.4, 2.8), (8.8, 2.8)], "C")
    c.poly([(13.6, 6), (19.2, 6), (17, 2.8), (13.6, 2.8)], "C")
    c.rect(10, 0, 15, 1, "W")
    c.set(11, 0, "K").set(13, 0, "K").set(14, 1, "K").set(12, 1, "K")
    on(c, "Y", lambda x, y: int(y) == 8 and (int(x) // 2) % 2 == 0, "K")
    on(c, "Y", lambda x, y: int(y) == 8, "W")
    c.fill_where(ell(6.5, 11.4, 2.6, 2.6), "K")
    c.fill_where(ell(19.5, 11.4, 2.6, 2.6), "K")
    c.fill_where(ell(6.5, 11.4, 1.2, 1.2), "E")
    c.fill_where(ell(19.5, 11.4, 1.2, 1.2), "E")
    c.set(25, 7, "W").set(24, 7, "W").set(1, 7, "R").set(2, 7, "R").set(1, 8, "R")
    on(c, "Y", lambda x, y: int(y) == 10, "E")
    return c


@level(9, "Tram", 7606)
def _():
    c = Canvas(24, 16)
    c.rect(0, 15, 23, 15, "E")
    c.fill_where(lambda x, y: 0.5 <= x <= 23.5 and 3 <= y <= 13.6 and not (
        (x < 1.5 or x > 22.5) and y < 4), "G")
    on(c, "G", lambda x, y: y >= 9, "S")
    on(c, "GS", lambda x, y: int(y) == 8, "R")
    for x0 in (2, 6, 15, 19):
        c.rect(x0, 4, x0 + 2, 6, "C")
    c.rect(10, 8, 13, 13, "C")
    c.rect(11, 8, 12, 13, "N")
    c.rect(10, 4, 13, 5, "Y")
    c.rect(3, 2, 20, 2, "E")
    c.rect(9, 0, 14, 0, "K").rect(11, 1, 12, 1, "K")
    c.fill_where(ell(5.5, 14, 1.5, 1.3), "K")
    c.fill_where(ell(18.5, 14, 1.5, 1.3), "K")
    c.rect(0, 10, 0, 11, "Y").rect(23, 10, 23, 11, "Y")
    return c


@level(3, "Bicycle", 7716)
def _():
    c = Canvas(26, 16)
    for cx in (5.6, 20.4):
        c.fill_where(ring(cx, 10.4, 4.1, 5.3), "K")
        c.fill_where(lambda x, y, cx=cx: any(
            near(x, y, cx, 10.4, cx + 4.2 * math.cos(a), 10.4 + 4.2 * math.sin(a), 0.5)
            for a in [k * math.pi / 3 for k in range(6)]), "E")
        c.fill_where(ell(cx, 10.4, 1, 1), "Y")
    tubes = [(5.6, 10.4, 11.5, 10.4), (11.5, 10.4, 9.2, 4), (9.2, 4, 18, 4.4),
             (11.5, 10.4, 18, 4.4), (18, 4.4, 20.4, 10.4), (5.6, 10.4, 9.2, 4)]
    c.fill_where(lambda x, y: any(near(x, y, *t, 0.75) for t in tubes), "R")
    c.rect(7, 2, 10, 2, "T")
    c.rect(9, 3, 9, 3, "R")
    c.rect(17, 1, 19, 2, "K")
    c.rect(20, 3, 25, 6, "T")
    on(c, "T", lambda x, y: (int(x) + int(y)) % 2 == 0 and y > 3, "S")
    c.paste(20, 1, ["MMYYMM", "GMGYGM"])
    c.fill_where(ell(11.5, 10.4, 1.2, 1.2), "K")
    return c


@level(8, "Clock Tower", 7809)
def _():
    c = Canvas(14, 30)
    c.poly([(2.6, 8.2), (11.4, 8.2), (7, 0.2)], "N")
    c.set(6, 0, "Y").set(7, 0, "Y").set(6, 1, "Y")
    c.rect(1, 8, 12, 9, "E")
    c.rect(2, 10, 11, 18, "S")
    c.fill_where(ell(6.5, 14, 4.4, 4.4), "Y")
    c.fill_where(ell(6.5, 14, 3.4, 3.4), "W")
    c.rect(6, 11, 6, 14, "K")
    c.rect(7, 14, 8, 14, "K")
    c.rect(1, 19, 12, 20, "E")
    c.rect(3, 21, 10, 27, "S")
    on(c, "S", lambda x, y: (int(y) % 3 == 0 and y > 20) or (int(y) % 4 == 1 and y < 19 and (int(x) in (2, 11))), "T")
    c.fill_where(lambda x, y: 4.6 <= x <= 8.4 and 21.6 <= y <= 24.4 and (y > 22.4 or ell(6.5, 22.6, 1.9, 1.2)(x, y)), "C")
    c.rect(5, 25, 8, 27, "T")
    c.set(7, 26, "Y")
    c.rect(1, 28, 12, 29, "E")
    on(c, "E", lambda x, y: y >= 29, "K")
    return c


@level(5, "Ferris Wheel", 7914)
def _():
    c = Canvas(24, 24)
    cx, cy, r = 12, 10.4, 9.4
    c.fill_where(lambda x, y: near(x, y, cx, cy, 5, 22.6, 0.8) or near(x, y, cx, cy, 19, 22.6, 0.8), "N")
    c.rect(2, 23, 21, 23, "G")
    c.fill_where(ring(cx, cy, r - 1.1, r), "P")
    c.fill_where(lambda x, y: any(
        near(x, y, cx, cy, cx + r * math.cos(a), cy + r * math.sin(a), 0.5)
        for a in [k * math.pi / 4 for k in range(8)]), "E")
    c.fill_where(ell(cx, cy, 1.6, 1.6), "Y")
    for k, col in enumerate("RYBGMOCT"):
        a = k * math.pi / 4 + math.pi / 8
        px, py = cx + r * math.cos(a), cy + r * math.sin(a)
        c.fill_where(lambda x, y, px=px, py=py: abs(x - px) <= 1.6 and 0 <= y - py <= 2.6, col)
        c.set(int(px), int(py) + 1, "W")
    return c


@level(10, "City Skyline", 8010)
def _():
    c = Canvas(24, 17)
    buildings = [(0, 4, 7, "N"), (4, 9, 2, "B"), (9, 13, 8, "P"), (13, 19, 4, "T"), (19, 24, 9, "E")]
    for x0, x1, top, col in buildings:
        c.rect(x0, top, x1 - 1, 14, col)
        on(c, col, lambda x, y, x0=x0, x1=x1, top=top: x0 < int(x) < x1 - 1
           and (int(y) - top) % 3 == 1 and y < 13, "Y")
    c.rect(6, 0, 6, 1, "E")
    c.set(6, 0, "R")
    c.rect(15, 3, 17, 3, "T")
    c.set(16, 2, "R").set(16, 1, "R")
    c.rect(0, 15, 23, 16, "K")
    on(c, "K", lambda x, y: int(y) == 15 and int(x) % 4 == 1, "W")
    for tx in (2, 11, 21):
        c.fill_where(ell(tx + 0.5, 12.6, 1.6, 1.7), "G")
        c.set(tx, 14, "T")
    return c


chapter.run()
