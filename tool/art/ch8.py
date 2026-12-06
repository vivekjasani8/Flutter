"""Chapter 8 – Night Sky (levels 71-80).

Shaped boards, as in chapters 4-7: the board follows the picture's
outline ('.' is not part of the board), and no colour may cover about half
of it. Chunks of 2-8, as from level 61.

    python tool/art/ch8.py                      # print the pictures
    python tool/art/ch8.py assets/levels        # write c08_l01..c08_l10.json
    python tool/art/ch8.py --sheet preview.png  # a picture of all ten

After writing, run `dart run tool/validate_levels.dart --write-par`.
"""
import math

from art import Canvas, Chapter

chapter = Chapter(8)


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


def star(cx, cy, outer, inner, rot=-90):
    """The corners of a five-pointed star."""
    pts = []
    for i in range(10):
        a = math.radians(rot + i * 36)
        d = outer if i % 2 == 0 else inner
        pts.append((cx + d * math.cos(a), cy + d * math.sin(a)))
    return pts


def drop(cx, base, w, h):
    """A flame tongue: round at the bottom (y = base), pointed at the top."""
    def test(x, y):
        t = (base - y) / h
        if t < 0 or t > 1:
            return False
        if t < 0.35:
            half = w * math.sqrt(max(0, 1 - ((0.35 - t) / 0.35) ** 2))
        else:
            half = w * (1 - t) / 0.65
        return abs(x - cx) <= half
    return test


@level(1, "Crescent Moon", 8101)
def _():
    c = Canvas(20, 22)
    c.fill_where(lambda x, y: ell(10, 11, 9.8, 10.6)(x, y)
                 and not ell(14.6, 8, 8.4, 9)(x, y), "Y")
    on(c, "Y", lambda x, y: math.hypot(x - 10, y - 11) > 8.2, "O")
    c.paste(2, 11, ["K  ", " KK"])
    dots(c, "YO", [(3, 15), (4, 15), (5, 15)], "M")
    c.paste(5, 17, ["K", " K"])
    for cx, cy, rx, ry in [(10, 19.6, 3.6, 2.2), (14.6, 19, 3.6, 2.6), (18, 20, 2, 1.8)]:
        c.fill_where(ell(cx, cy, rx, ry), "W")
    on(c, "W", lambda x, y: y > 20.4, "C")
    c.paste(13, 3, [" Y ", "YYY", " Y "])
    c.paste(16, 8, [" B ", "BWB", " B "])
    c.paste(12, 12, ["B"])
    return c


@level(2, "Shooting Star", 8204)
def _():
    c = Canvas(26, 22)
    for (ax, ay, bx, by), col in [((12, 6, 1.4, 14.2), "C"), ((13, 8.8, 2.4, 17.2), "P"),
                                   ((14, 11.6, 3.6, 20.4), "M")]:
        c.fill_where(lambda x, y, ax=ax, ay=ay, bx=bx, by=by: near(x, y, ax, ay, bx, by, 1.2), col)
    c.poly(star(17.4, 9.2, 8.8, 3.8), "Y")
    on(c, "Y", lambda x, y: (x - 17.4) + (y - 9.2) > 2.8, "O")
    c.set(16, 9, "K").set(19, 9, "K")
    c.set(17, 11, "K").set(18, 11, "K")
    c.set(15, 11, "M").set(20, 11, "M")
    c.set(6, 10, "W").set(5, 14, "W").set(8, 16, "W").set(3, 13, "W")
    return c


@level(6, "Paper Lantern", 8305)
def _():
    c = Canvas(16, 26)
    c.rect(7, 0, 8, 1, "E")
    c.fill_where(lambda x, y: 3.5 < y < 21.5 and ell(8, 12.5, 7.8, 8.8)(x, y), "R")
    on(c, "R", ell(8, 12.5, 4, 5.4), "O")
    on(c, "O", ell(8, 12.5, 2, 2.8), "Y")
    on(c, "RO", lambda x, y: int(y) % 3 == 0, "T")
    dots(c, "R", [(2, 8), (2, 11), (3, 14), (3, 17)], "W")
    c.rect(4, 2, 11, 3, "K").rect(4, 21, 11, 22, "K")
    c.set(4, 2, "Y").set(11, 2, "Y").set(4, 22, "Y").set(11, 22, "Y")
    c.rect(7, 23, 8, 23, "Y")
    c.rect(6, 24, 9, 25, "R")
    on(c, "R", lambda x, y: y > 24 and int(x) % 2 == 1, "O")
    return c


@level(3, "Telescope", 8404)
def _():
    c = Canvas(28, 24)
    for ax, bx in [(13, 6), (13, 13), (13, 20)]:
        c.fill_where(lambda x, y, bx=bx: near(x, y, ax, 12.5, bx, 22.6, 0.7), "T")
    c.rect(5, 23, 7, 23, "K").rect(12, 23, 14, 23, "K").rect(19, 23, 21, 23, "K")
    c.fill_where(ell(13, 12.5, 2, 1.6), "E")
    c.fill_where(lambda x, y: near(x, y, 4.5, 15.6, 20.5, 5.8, 2.5), "B")

    def along(x, y):
        return ((x - 4.5) * 16 + (y - 15.6) * -9.8) / (16 ** 2 + 9.8 ** 2)

    on(c, "B", lambda x, y: 0.42 < along(x, y) < 0.52 or along(x, y) < 0.08, "Y")
    on(c, "B", lambda x, y: (x - 13) * 0.6 + (y - 10.7) > 0, "N")
    c.fill_where(lambda x, y: near(x, y, 19, 6.8, 24.4, 3.4, 3.2), "N")
    c.fill_where(ell(25.2, 2.9, 1.5, 2.6), "C")
    c.set(25, 1, "W").set(25, 2, "W").set(24, 2, "W")
    c.fill_where(lambda x, y: near(x, y, 3.6, 16.2, 1, 17.8, 1.1), "K")
    c.poly(star(4, 4, 3.6, 1.5), "Y")
    return c


@level(10, "Ringed Planet", 8509)
def _():
    c = Canvas(28, 20)
    tilt = math.radians(-14)

    def ring_at(x, y):
        u = (x - 14) * math.cos(tilt) - (y - 10) * math.sin(tilt)
        v = (x - 14) * math.sin(tilt) + (y - 10) * math.cos(tilt)
        return (u / 13.8) ** 2 + (v / 3.8) ** 2, v

    def in_ring(x, y):
        d, _ = ring_at(x, y)
        return 0.5 <= d <= 1

    c.fill_where(in_ring, "P")
    planet = ell(14, 10, 8.2, 8.2)
    c.fill_where(lambda x, y: planet(x, y) and not (in_ring(x, y) and ring_at(x, y)[1] > 0), "O")
    on(c, "O", lambda x, y: (int(y) // 2) % 3 == 1, "Y")
    on(c, "O", lambda x, y: (int(y) // 2) % 3 == 2, "S")
    on(c, "P", lambda x, y: ring_at(x, y)[0] < 0.72, "M")
    dots(c, "OYS", [(10, 4), (11, 4), (18, 6), (19, 6)], "T")
    c.fill_where(ell(2.6, 2.6, 2.2, 2.2), "C")
    c.set(2, 1, "W").set(1, 2, "W").set(3, 3, "E").set(2, 3, "E").set(3, 2, "E")
    c.paste(23, 15, [" W ", "WWW", " W "])
    return c


@level(4, "Rocket", 8608)
def _():
    c = Canvas(18, 30)
    c.fill_where(lambda x, y: (y < 12 and ell(9, 12, 5.2, 11.4)(x, y))
                 or (12 <= y <= 22.6 and abs(x - 9) <= 5.2), "W")
    on(c, "W", lambda x, y: x > 11.6, "E")
    on(c, "WE", lambda x, y: y < 6.4, "R")
    on(c, "WE", lambda x, y: 18 <= y < 20, "R")
    c.fill_where(ring(9, 12, 1.7, 3.1), "N")
    c.fill_where(ell(9, 12, 1.8, 1.8), "C")
    c.set(8, 11, "W")
    for side in (-1, 1):
        c.poly([(9 + side * 4, 15), (9 + side * 4, 23), (9 + side * 8.9, 26.4),
                (9 + side * 8.9, 20)], "R")
    c.rect(6, 23, 11, 23, "K")
    c.fill_where(lambda x, y: y > 24 and ell(9, 25.6, 3.8, 4.2)(x, y), "O")
    on(c, "O", ell(9, 25.4, 1.8, 2.6), "Y")
    return c


@level(9, "Firefly Jar", 8709)
def _():
    c = Canvas(18, 24)
    c.rect(5, 0, 12, 1, "T")
    c.rect(4, 2, 13, 3, "E")
    c.fill_where(lambda x, y: 4 <= y and ell(9, 14, 8.2, 10.4)(x, y)
                 and (y < 22 or abs(x - 9) < 6.4), "N")
    on(c, "N", lambda x, y: y > 12, "B")
    on(c, "NB", lambda x, y: not ell(9, 14, 7, 9.2)(x, y) or y < 5, "C")
    on(c, "B", lambda x, y: y > 19.4 - math.sin(x * 1.3), "G")
    dots(c, "BG", [(4, 18), (7, 17), (11, 18), (14, 17)], "D")
    dots(c, "G", [(5, 21), (9, 20), (12, 21)], "D")
    for x, y in [(6, 8), (12, 7), (9, 12), (5, 15), (13, 14)]:
        c.paste(x - 1, y - 1, [" Y ", "YOY", " Y "])
    c.rect(3, 6, 3, 11, "W")
    return c


@level(8, "Flying Saucer", 8812)
def _():
    c = Canvas(28, 20)
    c.poly([(10, 12), (18, 12), (24.6, 19.9), (3.4, 19.9)], "Y")
    on(c, "Y", lambda x, y: y > 16.4, "W")
    c.fill_where(lambda x, y: y < 8 and ell(14, 8, 6, 6.4)(x, y), "C")
    c.fill_where(ell(14, 5.4, 2.4, 2.6), "G")
    c.set(14, 1, "D").set(14, 2, "G").set(12, 2, "D").set(16, 2, "D")
    c.set(13, 4, "K").set(15, 4, "K").set(14, 6, "K")
    c.set(10, 4, "W").set(11, 3, "W")
    c.fill_where(ell(14, 10, 13.6, 3.4), "E")
    on(c, "E", lambda x, y: 9 <= y < 11, "P")
    on(c, "P", lambda x, y: int(x) % 4 == 1, "Y")
    on(c, "P", lambda x, y: int(x) % 4 == 3, "M")
    on(c, "E", lambda x, y: y > 11, "N")
    return c


@level(7, "Campfire", 8910)
def _():
    c = Canvas(24, 20)
    for test, col in [(drop(12, 15, 5.6, 14.6), "R"), (drop(7.4, 15.4, 3.2, 9.4), "R"),
                      (drop(16.6, 15.4, 3.2, 9.4), "R"), (drop(12, 15, 3.8, 10.6), "O"),
                      (drop(8.4, 15, 2, 6), "O"), (drop(15.6, 15, 2, 6), "O"),
                      (drop(12, 15, 2.2, 6.4), "Y")]:
        c.fill_where(test, col)
    for ax, ay, bx, by in [(3, 15, 21, 11.4), (3, 11.4, 21, 15)]:
        c.fill_where(lambda x, y, ax=ax, ay=ay, bx=bx, by=by: near(x, y, ax, ay, bx, by, 1.3), "T")
    for x, y in [(3, 15), (21, 11.4), (3, 11.4), (21, 15)]:
        c.fill_where(ell(x, y, 1.4, 1.4), "S")
    for i, x in enumerate([1.6, 5.4, 9.2, 13, 16.8, 20.6]):
        c.fill_where(ell(x + 0.6, 18.2, 2, 1.6), "EK"[i % 2])
    c.set(4, 3, "Y").set(19, 2, "Y").set(21, 6, "O").set(2, 7, "O")
    c.paste(0, 14, ["G", "GG"]).paste(22, 16, [" G", "GG"])
    return c


@level(5, "Astronaut", 9015)
def _():
    c = Canvas(22, 26)
    c.fill_where(lambda x, y: 5 <= x <= 17 and 13.6 <= y <= 21.6, "W")
    c.fill_where(lambda x, y: near(x, y, 5.4, 15.4, 2.6, 21, 1.6), "W")
    c.fill_where(lambda x, y: near(x, y, 16.6, 15.4, 19.4, 9.6, 1.6), "W")
    c.fill_where(ell(2.6, 22, 1.5, 1.4), "O")
    c.fill_where(ell(19.6, 8.6, 1.5, 1.5), "O")
    c.rect(6, 22, 9, 23, "W").rect(12, 22, 15, 23, "W")
    c.rect(6, 24, 9, 24, "E").rect(12, 24, 15, 24, "E")
    c.rect(6, 25, 9, 25, "K").rect(12, 25, 15, 25, "K")
    on(c, "W", lambda x, y: x > 12.6 and y > 13, "C")
    c.rect(5, 20, 17, 20, "B")
    c.rect(8, 15, 12, 17, "E")
    c.set(9, 16, "R").set(10, 16, "O").set(11, 16, "B").set(6, 15, "R")
    c.fill_where(ell(11, 7, 6.4, 6.4), "W")
    on(c, "W", lambda x, y: ell(11, 7, 6.4, 6.4)(x, y) and x > 14.6, "E")
    c.fill_where(ell(11, 7.6, 4.4, 3.8), "N")
    on(c, "N", ell(13.2, 6.6, 1.8, 1.6), "B")
    c.set(13, 5, "W").set(14, 6, "W")
    c.rect(6, 13, 16, 13, "E")
    c.rect(16, 0, 16, 1, "E").set(16, 0, "R")
    return c


chapter.run()
