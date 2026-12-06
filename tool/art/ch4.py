"""Chapter 4 – Forest Friends (levels 31-40).

These boards have no background: the board's outline is the picture's own
outline ('.' is not part of the board). Without a background the animal is
the biggest colour, so each picture splits it into two tones to stay under
half the cells (the validator's 5% start-home rule).

    python tool/art/ch4.py                      # print the pictures
    python tool/art/ch4.py assets/levels        # write c04_l01..c04_l10.json
    python tool/art/ch4.py --sheet preview.png  # a picture of all ten

After writing, run `dart run tool/validate_levels.dart --write-par`.
"""
import math

from art import Canvas, Chapter

chapter = Chapter(4)


def level(n, name, seed, chunk=(3, 10)):
    """Chunks of 3-10 beads from level 31 on (docs/PLAN.md, difficulty
    knobs); chapters 2-3 used 4-12."""
    return chapter.level(n, name, seed, chunk)


def ell(cx, cy, rx, ry):
    """Inside the ellipse centred on (cx, cy)."""
    return lambda x, y: ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1


def on(c, keys, test, colour):
    """Paint the cells that pass `test` and are already one of `keys`."""
    return c.fill_where(
        lambda x, y: c.px[int(y)][int(x)] in keys and test(x, y), colour)


@level(2, "Toadstool", 4101)
def _():
    c = Canvas(18, 18)
    cap = lambda x, y: y < 10 and ((x - 9) / 9) ** 2 + ((y - 10) / 9.4) ** 2 <= 1
    c.fill_where(cap, "R")
    for sx, sy, r in [(4.5, 6, 1.7), (9.5, 3, 1.6), (14, 6.5, 1.6), (8.5, 8.4, 1.2),
                      (12.4, 2.4, 0.9), (1.8, 9, 0.8), (16.2, 9, 0.8), (6.2, 2.6, 0.8)]:
        on(c, "R", ell(sx, sy, r, r), "W")
    c.rect(1, 10, 16, 10, "S")
    c.fill_where(lambda x, y: 11 <= y < 16 and abs(x - 9) < 2.6 + 0.3 * (y - 11), "W")
    on(c, "W", lambda x, y: y > 11 and x > 10.2, "S")
    c.rect(1, 16, 16, 16, "G")
    c.rect(2, 17, 15, 17, "D")
    for x in (0, 2, 15, 17):
        c.set(x, 15, "G")
    c.set(1, 15, "G").set(16, 15, "G")
    return c


@level(4, "Ladybird", 4206)
def _():
    c = Canvas(20, 18)
    a = math.radians(35)

    def leaf(x, y):
        u = (x - 10) * math.cos(a) - (y - 9.5) * math.sin(a)
        v = (x - 10) * math.sin(a) + (y - 9.5) * math.cos(a)
        return abs(u) < 10.4 and abs(v) <= 6.4 * (1 - (u / 10.4) ** 2)

    def side(x, y):
        return (x - 10) * math.sin(a) + (y - 9.5) * math.cos(a) > 0

    c.fill_where(leaf, "G")
    on(c, "G", side, "D")
    c.line(0, 17, 3, 14, "T")
    c.fill_where(ell(10.6, 8.6, 4.6, 4.6), "R")
    c.fill_where(ell(13.6, 5.4, 2.4, 2.4), "K")
    c.line(12, 6, 8, 11, "K")
    for x, y in [(8, 7), (12, 10), (10, 12), (7, 10), (13, 8)]:
        on(c, "R", lambda px, py, x=x, y=y: int(px) == x and int(py) == y, "K")
    c.set(13, 4, "W").set(15, 5, "W").set(14, 6, "W")
    return c


@level(1, "Pine Tree", 4307)
def _():
    c = Canvas(20, 24)
    tiers = [(0, 6, 4), (3.5, 10.5, 6), (7.5, 15, 8), (11.5, 19.5, 9.6)]
    for top, base, half in tiers:
        tier = (lambda x, y, t=top, b=base, h=half:
                t <= y <= b + 0.6 and abs(x - 10) <= h * (y - t) / (b - t))
        c.fill_where(tier, "G")
        on(c, "G", lambda x, y, tier=tier, b=base: tier(x, y) and y > b - 1.1, "D")
    on(c, "G", lambda x, y: x > 12.5 + 0.3 * (y % 3), "D")
    c.fill_where(lambda x, y: y >= 21 and ell(10, 23.2, 9.6, 2.6)(x, y), "D")
    c.rect(8, 20, 11, 22, "T")
    for x, y in [(6, 12), (13, 7), (9, 16), (5, 17), (15, 16), (10, 9), (8, 4)]:
        c.set(x, y, "T")
    c.paste(14, 11, ["RR", "RRR"])
    c.paste(4, 8, ["YY", " YY"])
    c.rect(2, 21, 4, 21, "R").set(3, 21, "W").set(3, 22, "W")
    c.rect(15, 21, 17, 21, "R").set(16, 22, "W")
    return c


@level(10, "Owl", 4410)
def _():
    c = Canvas(16, 20)
    c.paste(0, 0, [
        ".TT..........TT.",
        ".TTT........TTT.",
        ".TTTTTTTTTTTTTT.",
        "TTSSSSSTTSSSSSTT",
        "TSSWWWSSSSWWWSST",
        "TSWWWWWSSWWWWWST",
        "TSWWKKWSSWKKWWST",
        "TSWWKKWSSWKKWWST",
        "TSSWWWSYYSWWWSST",
        "TTSSSSSYYSSSSSTT",
        "TTTTTTTTTTTTTTTT",
        "TTTSSSSSSSSSSTTT",
        "TTSSTSSSSSSTSSTT",
        "TTSSSSSTSSSSSSTT",
        "TTSSSSSSSSSSSSTT",
        "TTSTSSSSSSTSSSTT",
        ".TTSSSSSSSSSSTT.",
        "..TTTTTTTTTTTT..",
        "...OO.OO.OO.OO..",
        "GGDDDDDDDDDDDDGG",
    ])
    return c


@level(8, "Hedgehog", 4506)
def _():
    c = Canvas(24, 17)

    def body(x, y):
        a = math.atan2(y - 12, x - 11)
        spike = 1 + 0.12 * abs(((a * 9 / math.pi) % 2) - 1)
        return y <= 14.5 and ((x - 11) / (9.6 * spike)) ** 2 + ((y - 12) / (10 * spike)) ** 2 <= 1

    c.fill_where(body, "T")
    on(c, "T", lambda x, y: ((x - 11) / 8) ** 2 + ((y - 12) / 8.4) ** 2 > 1, "E")
    c.fill_where(lambda x, y: 8.4 <= y <= 14.5 and ell(18, 12, 5.6, 3.6)(x, y), "S")
    c.rect(4, 14, 17, 14, "S")
    c.set(23, 12, "K").set(22, 12, "K").set(22, 11, "K").set(19, 10, "K")
    c.set(17, 8, "S").set(17, 7, "S").set(16, 8, "S")
    for x in (5, 6, 14, 15):
        c.set(x, 15, "T").set(x, 16, "T")
    c.fill_where(ell(10, 3, 2.4, 2.2), "R")
    c.set(10, 0, "T").set(11, 0, "G").set(12, 0, "G").set(12, 1, "G")
    c.fill_where(ell(4.6, 6.8, 2, 1.2), "O")
    c.fill_where(ell(15.4, 4.6, 1.8, 1.2), "Y")
    c.set(2, 10, "O").set(3, 10, "O").set(3, 9, "O")
    return c


@level(5, "Frog", 4606)
def _():
    c = Canvas(20, 18)
    c.fill_where(ell(10, 15.8, 9.8, 2.2), "D")
    c.set(10, 17, ".").set(11, 17, ".").set(10, 16, ".")
    c.fill_where(ell(10, 10, 8.6, 5.6), "G")
    c.fill_where(ell(5.4, 4.6, 3, 3), "G")
    c.fill_where(ell(14.6, 4.6, 3, 3), "G")
    c.fill_where(ell(5.4, 4.6, 1.9, 1.9), "W")
    c.fill_where(ell(14.6, 4.6, 1.9, 1.9), "W")
    c.rect(5, 4, 6, 5, "K")
    c.rect(14, 4, 15, 5, "K")
    c.fill_where(ell(10, 12.4, 5, 3.2), "Y")
    for sx, sy in [(8.5, 6.8), (12, 6.4), (3.4, 11.6), (16.6, 11.6), (10.2, 15.6)]:
        on(c, "G", ell(sx, sy, 1.2, 1.1), "D")
    c.line(5, 9, 14, 9, "K")
    c.set(4, 8, "K").set(15, 8, "K")
    c.set(3, 10, "M").set(4, 10, "M").set(15, 10, "M").set(16, 10, "M")
    c.fill_where(ell(3.6, 14.4, 2.6, 1.3), "G")
    c.fill_where(ell(16.4, 14.4, 2.6, 1.3), "G")
    c.set(17, 15, "M").set(18, 15, "M").set(18, 14, "M")
    return c


@level(9, "Bunny", 4708)
def _():
    c = Canvas(18, 24)
    c.fill_where(lambda x, y: y >= 21 and ell(9, 23.4, 9, 2.6)(x, y), "G")
    on(c, "G", lambda x, y: y >= 23, "D")
    c.fill_where(ell(6, 4.4, 2, 4.6), "E")
    c.fill_where(ell(12, 4.4, 2, 4.6), "E")
    c.fill_where(ell(6, 4.6, 0.9, 3.4), "M")
    c.fill_where(ell(12, 4.6, 0.9, 3.4), "M")
    c.fill_where(ell(9, 16.6, 7, 5), "E")
    c.fill_where(ell(9, 10, 4.8, 4.2), "E")
    c.fill_where(ell(9, 17, 5.2, 4.4), "W")
    c.fill_where(ell(9, 12.2, 3.4, 1.7), "W")
    c.set(7, 9, "K").set(11, 9, "K").set(8, 11, "M").set(9, 11, "M")
    c.set(8, 12, "K").set(9, 12, "K")
    c.fill_where(ell(4.6, 20.8, 2.6, 1.2), "W")
    c.fill_where(ell(13.4, 20.8, 2.6, 1.2), "W")
    c.poly([(7.2, 14.2), (11, 14.2), (9.6, 20.2)], "O")
    c.set(8, 13, "G").set(9, 13, "G").set(10, 13, "G").set(9, 12, "G")
    for x, col in [(1, "Y"), (16, "Y"), (3, "M"), (15, "M")]:
        c.set(x, 22, col)
    c.set(1, 21, "Y").set(16, 21, "Y").set(3, 21, "M").set(15, 21, "M")
    return c


@level(7, "Squirrel", 4814)
def _():
    c = Canvas(20, 20)
    tail = lambda x, y: ell(6, 6.4, 5.6, 5.6)(x, y) or ell(5, 13, 3.8, 5.4)(x, y)
    c.fill_where(tail, "T")
    c.fill_where(lambda x, y: ell(6.4, 6.6, 3.2, 3.2)(x, y) or ell(5.2, 12.6, 1.8, 3.4)(x, y), "S")
    c.fill_where(ell(12.8, 13.4, 4.4, 5.4), "O")
    c.fill_where(ell(14.4, 6.6, 3.6, 3.4), "O")
    c.poly([(13, 4), (15.4, 0.4), (16.2, 4)], "O")
    c.fill_where(ell(14.6, 14, 2.4, 3.8), "S")
    c.fill_where(ell(17, 7.6, 1.6, 1.3), "S")
    c.set(15, 5, "K").set(15, 6, "K").set(18, 7, "K").set(14, 2, "S")
    c.fill_where(ell(17.6, 12.4, 1.6, 1.8), "Y")
    c.rect(16, 10, 19, 10, "T")
    c.set(17, 9, "T")
    c.rect(10, 18, 13, 19, "O")
    c.rect(15, 18, 17, 19, "O")
    return c


@level(6, "Honey Bear", 4909)
def _():
    c = Canvas(20, 22)
    for x in (4.6, 15.4):
        c.fill_where(ell(x, 3.6, 2.5, 2.5), "T")
        c.fill_where(ell(x, 3.6, 1.3, 1.3), "S")
    c.fill_where(ell(10, 16.4, 7.6, 5.6), "T")
    c.fill_where(ell(10, 7.6, 6, 5.2), "T")
    c.fill_where(ell(10, 9.8, 3.8, 2.4), "S")
    c.rect(9, 8, 10, 8, "K")
    c.set(7, 6, "K").set(12, 6, "K")
    on(c, "T", lambda x, y: 12 <= y < 14, "R")
    c.set(14, 14, "R").set(15, 15, "R").set(14, 15, "R")
    c.fill_where(ell(10, 17.6, 5, 4), "O")
    c.rect(6, 14, 13, 14, "Y")
    c.rect(7, 15, 7, 16, "Y")
    c.set(11, 15, "Y")
    c.fill_where(ell(3.8, 20.4, 2.4, 1.6), "S")
    c.fill_where(ell(16.2, 20.4, 2.4, 1.6), "S")
    return c


@level(3, "Fox", 5011)
def _():
    c = Canvas(22, 22)
    c.fill_where(lambda x, y: y >= 19.5 and ell(11, 21, 11, 2.4)(x, y), "G")
    on(c, "G", lambda x, y: y >= 21, "D")
    c.fill_where(lambda x, y: ell(16.6, 16.6, 4.8, 3.6)(x, y) and y < 20, "O")
    c.fill_where(ell(20, 14.8, 2.2, 2.2), "W")
    c.fill_where(lambda x, y: ell(10, 15.8, 5.8, 5)(x, y) and y < 20, "O")
    c.poly([(3, 0.2), (8.6, 4.4), (4.4, 7)], "O")
    c.poly([(17, 0.2), (11.4, 4.4), (15.6, 7)], "O")
    c.poly([(3, 0.2), (6, 2.4), (4, 3.6)], "K")
    c.poly([(17, 0.2), (14, 2.4), (16, 3.6)], "K")
    c.poly([(2.4, 4.4), (17.6, 4.4), (15, 9.4), (10, 13.4), (5, 9.4)], "O")
    c.poly([(2.4, 6), (8.4, 8.8), (10, 13.4), (5, 9.4)], "W")
    c.poly([(17.6, 6), (11.6, 8.8), (10, 13.4), (15, 9.4)], "W")
    c.set(9, 12, "K").set(10, 12, "K")
    c.set(6, 7, "K").set(13, 7, "K")
    c.fill_where(ell(10, 15.2, 3.2, 3.8), "W")
    c.rect(7, 17, 8, 19, "T")
    c.rect(11, 17, 12, 19, "T")
    c.rect(6, 19, 8, 19, "K")
    c.rect(11, 19, 13, 19, "K")
    return c


chapter.run()
