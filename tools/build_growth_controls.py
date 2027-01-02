"""Bake the travel bar's transparent 128 px emblems with build_growth_art's brushes."""
from PIL import Image, ImageFilter

from build_growth_art import Brush, OUT


INK = "#102c32"
GOLD = "#ecb967"
LIGHT = "#fff1bd"
PAPER = "#fff9dc"
RUST = "#925128"
JADE = "#67d6b8"
SEA = "#20635e"
RED = "#cf422c"


def shape(b, points, fill, edge=INK, width=1.6):
    b.poly(points, fill)
    b.line(points + [points[0]], edge, width)


def curve(a, b, c, d):
    def point(t):
        u = 1 - t
        return tuple(u**3*w + 3*t*u*u*x + 3*t*t*u*y + t**3*z for w, x, y, z in zip(a, b, c, d))
    return [point(i / 24) for i in range(25)]


def sparkle(b, x, y, r, color):
    b.poly([(x, y-r), (x+r*.25, y-r*.25), (x+r*.84, y), (x+r*.25, y+r*.23),
            (x, y+r), (x-r*.25, y+r*.23), (x-r*.84, y), (x-r*.25, y-r*.25)], color)


def atlas(b):
    # A folded route; the cinnabar pennant sits just beyond the last ridge.
    folds = [(6, 18), (23, 10), (40, 16), (55, 10)]
    feet = [(3, 54), (22, 48), (40, 55), (60, 47)]
    for i, paper in enumerate([LIGHT, "#d7ae6b", "#ffe7aa"]):
        face = [folds[i], folds[i+1], feet[i+1], feet[i]]
        shape(b, face, paper, RUST, 2.8)
        b.line(face + [face[0]], PAPER, 1.6)
    b.poly([(7, 47), (9, 36), (14, 27), (17, 29), (25, 17), (37, 36), (45, 25),
            (54, 33), (56, 44), (40, 51), (22, 44)], "#51998a")
    b.poly([(7, 47), (14, 27), (11, 40), (25, 17), (21, 37), (29, 30), (36, 40),
            (46, 25), (41, 41), (51, 34), (56, 44), (40, 51), (22, 44)], SEA)
    b.poly([(19, 26), (25, 17), (31, 27), (25, 22), (23, 26), (24, 22)], PAPER)
    b.poly([(10, 45), (25, 34), (37, 41), (46, 32), (39, 44), (25, 40)], JADE)
    b.line([(23, 12), (22, 47)], "#ffe7ac", 1.15)
    b.line([(40, 17), (40, 53)], "#f9d996", 1.1)
    b.dot(14, 22, 3.5, 3.5, RED)
    b.line(curve((13, 47), (30, 32), (27, 59), (49, 33)), LIGHT, 2.5)
    b.line([(46, 34), (43, 5)], RUST, 4)
    b.line([(46, 34), (43, 5)], LIGHT, 1.6)
    shape(b, [(43, 6), (60, 12), (45, 20)], RED, LIGHT, 1.5)
    b.poly([(45, 8), (55, 12), (46, 12)], "#ff9255")


def scroll(b):
    # Lacquered rollers, silk brocade, rolled paper and knotted red ribbon.
    shape(b, [(6, 17), (17, 17), (44, 42), (41, 56), (35, 59), (6, 29)], "#49988e", LIGHT)
    b.line([(9, 24), (38, 54)], "#85d6b4", 4)
    b.line([(12, 20), (42, 50)], SEA, 3)
    shape(b, [(8, 30), (31, 7), (52, 22), (49, 41), (34, 56)], LIGHT, RUST)
    b.poly([(12, 30), (32, 10), (43, 20), (22, 40)], PAPER)
    b.poly([(21, 40), (43, 18), (48, 39), (34, 54)], "#d5a75d")
    for x, y in [(16, 31), (20, 34), (24, 38)]:
        b.line([(x, y), (x+10, y-10)], RUST, 1.5)
    for start, end in [((22, 5), (59, 42)), ((5, 22), (42, 59))]:
        b.line([start, end], INK, 8)
        b.line([start, end], GOLD, 5)
        b.line([start, end], LIGHT, 2)
    shape(b, [(23, 14), (35, 4), (58, 27), (48, 39)], "#dfa44d", RUST)
    b.line([(27, 12), (50, 35)], LIGHT, 7)
    b.line([(30, 9), (53, 32)], PAPER, 3)
    b.dot(53, 33, 8, 8, LIGHT)
    b.dot(53, 33, 5.4, 5.4, RUST)
    b.dot(53, 33, 2.8, 2.8, GOLD)
    b.line([(10, 27), (37, 54)], SEA, 9)
    b.line([(9, 27), (37, 55)], JADE, 4)
    b.dot(38, 54, 6.5, 6.5, GOLD)
    b.dot(38, 54, 4.1, 4.1, SEA)
    b.dot(38, 54, 2, 2, LIGHT)
    b.line([(14, 44), (44, 13)], "#8d2921", 8)
    b.line([(14, 44), (44, 13)], "#f35236", 5)
    b.line([(14, 43), (43, 13)], "#ffab6d", 1.6)
    shape(b, [(24, 35), (17, 49), (4, 56), (12, 56), (10, 61), (22, 54), (29, 37)], RED, GOLD, 1.2)
    b.dot(26, 35, 6, 6, GOLD)
    b.dot(26, 35, 4.2, 4.2, RED)
    b.dot(25, 34, 1.9, 1.9, PAPER)


def tea(b):
    for x, y, h in [(23, 23, 14), (31, 20, 18), (40, 20, 11)]:
        b.poly(curve((x, y), (x-14, y-h*.6), (x+6, y-h*.67), (x, y-h))
               + curve((x, y-h), (x+11, y-h*.7), (x-6, y-h*.42), (x, y)), LIGHT)
    b.dot(32, 50, 29, 8, RUST)
    b.dot(32, 48, 29, 8, GOLD)
    b.dot(32, 47, 27, 6, SEA)
    b.dot(32, 48, 20, 4, INK)
    b.dot(32, 48, 13, 4, LIGHT)
    shape(b, [(8, 29), (56, 29)] + curve((56, 29), (52, 57), (10, 57), (8, 29)), SEA, GOLD, 2)
    b.poly(curve((9, 29), (19, 38), (38, 35), (50, 31))
           + curve((50, 31), (45, 49), (14, 54), (9, 29)), JADE)
    b.poly(curve((12, 32), (22, 36), (25, 34), (31, 33))
           + curve((31, 33), (33, 41), (20, 52), (12, 32)), "#d2f3d3")
    b.dot(32, 28, 25, 7.7, LIGHT)
    b.dot(32, 28, 21, 5, RUST)
    b.dot(31, 29, 18, 3.6, "#cb7b2c")
    b.dot(23, 29, 6.2, 1, "#ffe796")
    b.poly([(27, 41), (35, 36), (32, 41), (39, 39), (32, 44)], SEA)
    sparkle(b, 52, 15, 6, GOLD)


def dash(b):
    # Swept feather with three trailing brush marks.
    for x, y, n in [(6, 28, 19), (1, 37, 20), (5, 46, 13)]:
        b.poly([(x, y), (x+n, y-4), (x+n-2, y+1)], GOLD)
    shape(b, [(14, 49), (21, 29), (35, 16), (34, 21), (43, 13), (61, 6),
              (55, 25), (39, 34), (51, 31), (43, 41), (26, 45), (34, 47)], GOLD, LIGHT)
    b.poly([(16, 46), (22, 30), (35, 16), (33, 23), (44, 14), (60, 7), (46, 24)], PAPER)
    b.poly([(17, 47), (49, 19), (29, 41), (39, 39)], RUST)
    b.line(curve((8, 56), (21, 44), (43, 29), (56, 12)), LIGHT, 2.4)
    sparkle(b, 19, 16, 7, LIGHT)


def swap(b):
    for flip, col in [(1, JADE), (-1, GOLD)]:
        def turn(p):
            return [(32 + x*flip, 32 + y*flip) for x, y in p]
        arc = curve((-25, 5), (-29, -18), (-5, -33), (14, -21))
        arrow = [(14, -28), (24, -10), (4, -12), (11, -16)]
        shape(b, turn(arc + arrow + curve((11, -16), (-4, -24), (-20, -13), (-25, 5))), col, LIGHT, 1)
        b.poly(turn([(1, -3), (6, -10), (15, -7), (10, 1), (4, 3), (1, 7)]), col)
    b.line([(27, 23), (36, 41)], LIGHT, 3.8)
    b.dot(27, 23, 3, 3, PAPER)


def hand(b):
    shape(b, [(5, 43), (15, 37), (24, 32), (39, 34), (41, 38), (25, 39), (36, 43),
              (48, 37), (56, 29), (60, 32), (52, 44), (35, 53), (19, 52), (10, 57)], LIGHT, GOLD)
    b.poly([(12, 44), (26, 48), (37, 49), (52, 42), (35, 53), (22, 52), (11, 57)], "#d38c44")
    shape(b, [(3, 41), (13, 38), (21, 54), (10, 59)], SEA, GOLD)
    b.line([(8, 40), (16, 56)], JADE, 3)
    sparkle(b, 34, 16, 15, LIGHT)
    sparkle(b, 34, 16, 7, GOLD)
    sparkle(b, 16, 22, 6, JADE)
    sparkle(b, 50, 10, 5, JADE)


def cancel(b):
    for side in [-1, 1]:
        b.poly([(32 + x*side, y) for x, y in [(-21, 9), (-11, 13), (21, 54), (14, 51), (-21, 19)]], LIGHT)
    b.dot(32, 32, 6, 6, GOLD)
    b.dot(32, 32, 4, 4, RED)


if __name__ == "__main__":
    stamps = [atlas, scroll, tea, dash, swap, hand, cancel]
    sheet = Image.new("RGBA", (128 * len(stamps), 128))
    for i, draw in enumerate(stamps):
        brush = Brush(64, 64)
        draw(brush)
        icon = brush.finish()
        shadow = Image.new("RGBA", icon.size, INK)
        shadow.putalpha(icon.getchannel("A").filter(ImageFilter.GaussianBlur(3)))
        sheet.alpha_composite(shadow, (128 * i, 3))
        sheet.alpha_composite(icon, (128 * i, 0))
    sheet.save(OUT / "controls.png", optimize=True)
