"""Bake the landscape brushes for 江底有天. Run with Python 3, Pillow and numpy.

The PNGs are shipped with the game. No procedural rasterization at load time.
All lengths in the brush functions are in world units, before supersampling.
"""
from math import cos, pi, sin
from pathlib import Path
from random import Random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageOps


ART = Path(__file__).resolve().parents[1] / "art" / "mod"
OUT = ART / "growth"
S = 4
R = Random(8143)
U = R.uniform
V = np.random.default_rng(6372)


def rgb(hex_color):
    return tuple(bytes.fromhex(hex_color))


def mix(a, b, t):
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))


def points(vertices):
    return [(round(x * S), round(y * S)) for x, y in vertices]


class Brush:
    def __init__(self, w, h):
        self.image = Image.new("RGBA", (w * S, h * S))
        self.pen = ImageDraw.Draw(self.image)

    def poly(self, vertices, color):
        self.pen.polygon(points(vertices), color)

    def line(self, vertices, color, width):
        self.pen.line(points(vertices), color, max(1, round(width * S)), joint="curve")

    def dot(self, x, y, w, h, color):
        self.pen.ellipse(points([(x - w, y - h), (x + w, y + h)]), color)

    def finish(self):
        # Uneven pigment and fine dry-brush grain, with no noise in the alpha.
        im = self.image.resize(tuple(d // 2 for d in self.image.size), Image.Resampling.LANCZOS)
        rgba = np.array(im)
        h, w = rgba.shape[:2]
        grit = V.normal(0, 4, (h, w)) + noise(w, h, 9, 21) * 4
        rgba[:, :, :3] = np.clip(rgba[:, :, :3] + grit[:, :, None], 0, 255)
        rgba[rgba[:, :, 3] < 3] = 0
        rgba[:, :2] = rgba[:, -2:] = 0
        return Image.fromarray(rgba)


def noise(w, h, cols, rows):
    samples = V.standard_normal((rows, cols)).astype("f")
    return np.array(Image.fromarray(samples).resize((w, h), Image.Resampling.BICUBIC))


def wash(dst, x, y, w, h, color, strength):
    """Radial wash with a soft, transparent edge."""
    layer = Image.new("RGBA", (int(w * 2), int(h * 2)), color)
    layer.putalpha(ImageOps.invert(Image.radial_gradient("L")).point(
        lambda v: round(strength * (v / 255) ** 1.8)).resize(layer.size))
    dst.alpha_composite(layer, (round(x - w), round(y - h)))


# shadow, shade, half-tone, sunward, crest, reflected light
STONE = [
    "0c2327 193234 2a4846 426157 778568 c8c586",  # moss
    "101a2c 1d2a3d 323e53 475771 77849a b4c8c0",  # shale
    "091b28 0f2c39 184354 326070 528384 9bc9b7",  # submerged slate
    "301f27 603728 965339 ba7945 e3a359 ffd88c",  # brittle seam
]
STONE = [list(map(rgb, colors.split())) for colors in STONE]
LEAVES = [
    "16352c 2d5942 537542 8eab50 d8d67c",
    "413b2e 755c37 a28441 d6ae54 fce29c",
    "292945 514476 7865b2 b6a6ec ffe3ff",
    "0e4045 146573 3ca4ab 7ae4d8 d6fff4",
]
LEAVES = [list(map(rgb, colors.split())) for colors in LEAVES]


def chip(b, x, y, w, h, palette):
    shade, mid, light = palette[0], R.choice(palette[1:4]), R.choice(palette[3:5])
    b.poly([(x-w, y), (x-w*.5, y-h), (x+w*.65, y-h*.8), (x+w, y),
            (x+w*.4, y+h*.55), (x-w*.7, y+h*.4)], shade)
    b.poly([(x-w, y), (x-w*.45, y-h), (x+w*.6, y-h*.8), (x+w*.9, y-h*.1), (x, y+h*.2)], mid)
    b.line([(x-w, y), (x-w*.4, y-h), (x+w*.4, y-h*.9)], light, min(.95, w*.3))


def grass(b, x, y, length, palette, count, reeds=False):
    for i in range(count):
        side = U(-.9, 1.4)
        start = x + U(-length*.28, length*.28)
        tip = start + side * length
        top = y - length * U(.48, 1.25) / (1 + abs(side)*.45)
        width = U(.055, .15) * length
        mid = (start + (tip-start)*.36, top + (y-top)*.36)
        color = palette[R.choice([1, 2, 3, 4]) if i > count//2 else R.choice([0, 1, 2])]
        b.poly([(start, y), (mid[0]-width*.4, mid[1]), (tip, top),
                (mid[0]+width*.45, mid[1]+width*.3), (start+width*.3, y)], color)
        if reeds and i % 6 == 0:
            end = (tip+length*.19, top-length*.28)
            b.line([(start, y), (tip, top), end], palette[3], .8)
            for j in range(10):
                b.line([(tip+(end[0]-tip)*j/10, top+(end[1]-top)*j/10),
                        (tip+(end[0]-tip)*j/10+U(-1, 4), top+(end[1]-top)*j/10-2)],
                       R.choice(palette[2:]), 1.2)


def crystal(b, x, y, h, slant, colors):
    w = h * U(.11, .22)
    tip = (x+slant, y-h)
    a, m, d = (x+slant-w, y-h*.78), (x+slant*.92, y-h*.66), (x+slant+w, y-h*.8)
    b.poly([(x-w*.8, y), a, tip, d, (x+w, y)], colors[0])
    b.poly([(x-w*.8, y), a, m, (x+.5, y)], colors[2])
    b.poly([(x+.5, y), m, d, (x+w*.7, y)], colors[1])
    b.poly([a, tip, d, m], colors[3])
    b.line([(x-w*.8, y), a, tip, m, (x, y-h*.1)], colors[4], .7)
    b.line([a, m, d], colors[4], .6)
    b.line([(x-w*.6+slant*.4, y-h*.4), (x+slant*.35, y-h*.28)], colors[3], .8)


def ledge(b, x, y, w, h, palette, weak=False):
    """One broken cliff, with a leaning crown, strata, chipped lip and talus."""
    dark, shadow, mid, lit, top, glint = palette
    lean = w*U(-.19, .16)
    y0 = y - h
    a = (x-w*.5, y-h*.13)
    z = (x+w*.51, y-h*U(.12, .29))
    c = (x+lean-w*U(.41, .51), y0+h*.15)
    d = (x+lean-w*U(.23, .36), y0)
    e = (x+lean+w*.14, y0+U(-.04, .08)*h)
    f = (x+lean+w*.38, y0+h*U(.09, .25))
    g = (x+lean+w*.45, y0+h*.32)
    toe = (x+w*.08, y)
    b.poly([a, c, d, e, f, g, z, toe], dark)
    ridge = [c, (x+lean-w*.29, y0+h*.33), (x+lean, y0+h*U(.3, .48)),
             (x+lean+w*.09, y0+h*.34), (x+lean+w*.3, y0+h*.37), g]
    foot = [a, (x-w*.36, y-h*.11), (x-w*.1, y-h*.06), (x+w*.08, y-h*.03),
            (x+w*.23, y-h*.11), z]
    for i in range(5):
        face = mix([mid, lit, shadow, mid, shadow][i], shadow, U(0, .45))
        v, u, l, r = ridge[i], ridge[i+1], foot[i], foot[i+1]
        b.poly([v, u, r, l], face)
        b.poly([v, l, r], mix(face, dark, U(.18, .45)))
        for _ in range(int(w*.12)):
            t = U(.04, .9)
            px, py = v[0]+(u[0]-v[0])*t, v[1]+(u[1]-v[1])*t
            b.line([(px, py), (px+U(-.02, .02)*w, py+h*.09),
                    (px+(l[0]-v[0])*.48, py+h*U(.14, .45))], mix(face, R.choice([dark, lit]), U(.24, .7)), U(.3, 1.3))
    b.poly([d, e, f, *reversed(ridge)], mix(lit, top, U(.1, .72)))
    b.poly([d, e, ridge[3], ridge[1], c], mix(top, glint, U(0, .13)))
    b.poly([e, f, g, ridge[3]], lit)
    b.line([ridge[1], c, d, e], glint, U(.55, 1.2))
    b.line(ridge[1:5], top, 1)
    for _ in range(int(w * .26)):
        rx, ry = x+lean+U(-.29, .24)*w, y0+U(.08, .3)*h
        b.line([(rx, ry), (rx+U(.4, .14*w), ry+U(-.8, 1.2))], R.choice([lit, top, glint]), U(.3, .9))
    split = [(d[0]+w*.1, d[1]), (ridge[2][0]+w*.03, ridge[2][1]-h*.18),
             (ridge[2][0]-w*.08, ridge[2][1]-h*.1), ridge[2],
             (x-w*.04, y-h*.45), (x+w*.03, y-h*.31), foot[2]]
    b.line(split, dark, 2 if weak else .96)
    b.line([split[2], ridge[1], (x-w*.24, y-h*.48)], shadow, 1.2)
    if weak:
        b.line([(px+1.5, py-.65) for px, py in split[1:-1]], rgb("ffce66"), 1.45)
        b.line([split[2], ridge[3], f], rgb("fff1ae"), .98)
        b.line([split[4], (x+w*.19, y-h*.6), (x+w*.36, y-h*.46)], rgb("ffc065"), 1.1)


def crag(row, variant):
    b = Brush(96, 112)
    pal = STONE[row]
    # Several offset scales break the rhythm of consecutive 64-unit cells.
    wash(b.image, 49*S, 81*S, 49*S, 32*S, pal[0], 240)
    b.poly([(7, 72), (16, 44), (64, 39), (88, 56), (85, 90), (64, 102), (16, 96)], pal[0])
    weak = row == 3
    for i in range(3):
        ledge(b, 24+i*23+U(-3, 3), U(73, 88), U(26, 38), U(39, 68), pal)
    if variant in (1, 4, 7):
        ledge(b, 46, 94, 71, U(58, 85), pal, weak)
        ledge(b, R.choice([25, 70]), 95, U(27, 36), U(24, 51), pal, weak)
    else:
        for i in range(2):
            ledge(b, 30+i*36, U(89, 98), U(35, 48), U(40, 72), pal, weak)
    for _ in range(6):
        ledge(b, U(14, 82), U(90, 102), U(9, 21), U(7, 23), pal)
    for _ in range(22):
        chip(b, U(6, 88), U(96, 105), U(.8, 4.4), U(1, 3.6), pal)
    if row == 0:
        for _ in range(14):
            x, y = U(14, 75), U(29, 65)
            for _ in range(26):
                b.dot(x+U(-10, 10), y+U(-4, 4), U(.4, 3), U(.25, 1.2), R.choice(LEAVES[0][1:4]))
            grass(b, x, y, U(4, 15), LEAVES[0], 12)
    elif row < 3 and variant % 4 == 0:
        for _ in range(6):
            crystal(b, 42+U(-13, 13), 43+U(-4, 5), U(8, 32), U(-12, 11), LEAVES[row+1])
    if weak:
        for x0 in (26, 61):
            vein = [(x0, U(24, 37))]
            for _ in range(7):
                px, py = vein[-1]
                vein.append((max(13, min(81, px+U(-10, 10))), py+U(3, 9)))
            b.line(vein, rgb("4c271e"), 3.2)
            b.line([(x+.7, y) for x, y in vein], rgb("ffad39"), 2)
            b.line(vein[:-1], rgb("fff1b0"), .83)
        for _ in range(36):
            b.dot(U(14, 82), U(38, 91), U(.25, 1.6), U(.35, 1.45), rgb("ffcf67"))
        wash(b.image, 50*S, 55*S, 42*S, 49*S, rgb("ffa638"), 48)
    return weather(b.finish(), weak)


def weather(im, weak):
    """Disturb cut edges and run the ink down the faults on the vertical faces."""
    rgba = np.asarray(im)
    w, h = im.size
    y, x = np.mgrid[:h, :w]
    grain = noise(w, h, 17, 24)
    # Wind-cut ledges are wider than they are tall. The stone grain below
    # them is vertical, with a little ochre reflected up from the floor.
    dx = noise(w, h, 13, 22)*1.9 + noise(w, h, 45, 39)*.83
    dy = noise(w, h, 16, 21)*2.2 + noise(w, h, 37, 68)*.77
    px = np.clip(np.rint(x+dx).astype(int), 0, w-1)
    py = np.clip(np.rint(y+dy).astype(int), 0, h-1)
    pixels = rgba[py, px].astype("f")
    wash_layer = noise(w, h, 5, 6)*10 + grain*5
    streaks = np.abs(noise(w, h, 77, 11))**1.6
    wash_layer -= np.clip(streaks*7, 0, 32)*np.clip((y-80)/56, 0, 1)
    pigment = np.array([1, .91, .60] if weak else [.82, 1, 1])
    pixels[:, :, :3] += wash_layer[:, :, None]*pigment
    # Faint edge wash keeps the fractured silhouette readable at 3/4 size.
    alpha = pixels[:, :, 3]
    blur = np.asarray(Image.fromarray(alpha.astype("uint8")).filter(ImageFilter.GaussianBlur(2.2)))
    pixels[:, :, :3] -= np.maximum(alpha-blur, 0)[:, :, None]*.21
    pixels[:, :, 3] *= np.clip(np.minimum.reduce((x, y, w-1-x, h-1-y))*.26, 0, 1)
    pixels[pixels[:, :, 3] < 2] = 0
    return Image.fromarray(np.clip(pixels, 0, 255).astype("uint8"))


def sprig(row, variant):
    b = Brush(96, 112)
    x, y = 48, 87
    wash(b.image, x*S, y*S, 44*S, 14*S, rgb("041626"), 212)
    if row == 4:
        for i in range(16):
            chip(b, U(14, 82), y+U(-9, 9), U(1, 5), U(1, 4), STONE[3])
        return b.finish()
    palette = LEAVES[row]
    if row < 2:
        for i in range(7):
            size = U(6, 23)
            grass(b, x+U(-17, 17), y+U(-4, 3), size, palette, 16, row == 1)
        if row == 0 and variant < 4:
            for i in range(3):
                base = x+U(-12, 12)
                slope = U(-.24, .24)
                for j in range(1, R.randint(5, 7)):
                    start, end = (base+(j-1)*slope*11, y-(j-1)*11), (base+j*slope*11, y-j*11)
                    b.line([start, end], palette[0], 3.2)
                    b.line([start, end], palette[2], 1.4)
                    b.line([(end[0]-1.4, end[1]), (end[0]+1, end[1])], palette[4], .8)
                    direction = R.choice([-1, 1])
                    stem = end[0]+U(9, 18)*direction, end[1]-U(3, 8)
                    b.line([end, stem], palette[1], .8)
                    for k in range(8):
                        px, py = stem[0]+U(-7, 6), stem[1]+U(-3, 3)
                        dx, dy = U(3, 13)*direction, U(-2, 14)
                        b.poly([(px, py), (px+dx*.5, py+dy*.28-1.9),
                                (px+dx, py+dy), (px+dx*.36, py+dy*.42+1)], R.choice(palette))
        if row == 0 and variant >= 4:
            for _ in range(14):
                px, py = x+U(-24, 24), y+U(-17, 0)
                for i in range(5):
                    b.dot(px+cos(i*1.256)*1.6, py+sin(i*1.256)*1.2, 1, .9, R.choice([rgb("ffd7c8"), rgb("e48787")]))
                b.dot(px, py, .8, .8, rgb("fff8af"))
    else:
        wash(b.image, 48*S, 67*S, 44*S, 45*S, palette[2], 82)
        for i in range(9):
            crystal(b, x+U(-13, 13), y+U(-5, 2), U(12, 50) if i < 5 else U(7, 20), U(-20, 27), palette)
    for _ in range(10):
        chip(b, U(19, 78), y+U(-3, 5), U(.8, 3.6), U(1, 3), STONE[min(row, 2)])
    return b.finish()


def sheet(name, builder, rows):
    im = Image.new("RGBA", (8*192, rows*224))
    for row in range(rows):
        for i in range(8):
            im.paste(builder(row, i), (192*i, 224*row))
    im.save(OUT / name)


def banks():
    # Four cardinal bits, then four inner corner bits in a separate set.
    # The 12-pixel paint allowance extends onto the dry bed on exposed sides.
    size = 152
    atlas = Image.new("RGBA", (4*size, 8*size))
    y, x = np.mgrid[:size, :size] - 11.5
    for mask in range(1, 32):
        if mask == 16:
            continue
        distances = []
        for side, (d, t) in enumerate([(y, x), (128-x, y), (128-y, 128-x), (x, 128-y)]):
            if mask & (1 << side):
                if mask > 16:
                    distances.append(np.hypot(t, d))
                else:
                    phase = t * pi / 64
                    wave = np.sin(phase*3)*2 + np.sin(phase*7)*1.2 + np.sin(phase+side)*4.8
                    distances.append(d - (wave+noise(size, size, 7, 6)*1.8)*np.sin(phase*.5))
        a = -6*np.log(np.exp(-np.array(distances)/6).sum(axis=0))
        grit = noise(size, size, 78, 70)
        a += grit*.85
        rim = np.zeros((size, size, 4), np.float32)
        rim[:, :, :3] = rgb("74ebc2")
        rim[:, :, 3] = np.clip(100-a*2.38, 0, 105)
        # Discontinuous beads of foam rather than a solid white outline.
        foam = np.clip(.72 + noise(size, size, 7, 13)*.41, .1, 1)
        for cutoff, c, opacity in [(25, "cef3cb", 92), (23, "0d4d57", 118),
                                   (16, "b2f7db", 222), (13, "174252", 225),
                                   (9, "23333a", 255), (6, "686b5e", 255),
                                   (2, "afab7d", 255), (-1, "5f604c", 236), (-4, "19323c", 152)]:
            rim[a < cutoff] = (*rgb(c), opacity)
        rim[:, :, 3] *= np.where((a >= 13) & (a < 16) | (a >= 23) & (a < 25), foam, 1)
        rim[:, :, :3] += grit[:, :, None]*11
        rim[:, :, 3] *= np.clip((a+9+noise(size, size, 12, 14)*2)/5, 0, 1)
        tile = Image.fromarray(np.clip(rim, 0, 255).astype("uint8"))
        pen = ImageDraw.Draw(tile)
        for _ in range(710):
            px, py = R.randrange(6, size-6), R.randrange(6, size-6)
            if -4 < a[py, px] < 11:
                r = R.randint(1, 5)
                pen.ellipse((px-r, py-r//2, px+r, py+r), "#263338")
                pen.ellipse((px-r, py-r//2, px+r-1, py+r-1), R.choice(["#83785e", "#586364", "#494c41"]))
                pen.line((px-r, py, px+1, py-r//2), "#dbc68f")
            elif 12 <= a[py, px] < 23 and R.random() < .38:
                pen.ellipse((px-1, py-1, px+1, py+1), "#dcffef")
        rgba = np.array(tile)
        rgba[:, :, 3] = rgba[:, :, 3]*np.clip((np.minimum.reduce([x, y, 128-x, 128-y])+11)/10, 0, 1)
        rgba[rgba[:, :, 3] == 0] = 0
        atlas.paste(Image.fromarray(rgba), (mask % 4 * size, mask // 4 * size))
    # The zero masks of each group have no coastline. Store eight separate
    # dry-brush glints there to draw in the same pass as the shore.
    for i in range(8):
        b = Brush(76, 19)
        x, y = 37, 9
        for j in range(7):
            start = U(-17, 2)
            stroke = []
            for k in range(19):
                u = start+k*1.72
                v = y+(j-3)*1.52 + .8*sin(u*.34+i) + .038*u
                stroke.append((x+u, v+U(-.45, .45)))
            if j in (2, 3):
                b.line(stroke, (180, 255, 242, 210), U(.8, 1.68))
                b.line(stroke[2:9], (255, 251, 211, 246), .82)
            else:
                b.line(stroke[3:14], (168, 242, 239, R.randint(42, 132)), .85)
        for _ in range(12):
            b.dot(U(6, 69), U(4, 15), U(.3, 1.32), .53, (253, 251, 216, R.randint(108, 216)))
        atlas.paste(b.finish(), (0, (i // 4)*4*size+(i % 4)*38))
    atlas.save(OUT / "banks.png")


def caustics():
    """Refract a parallel bundle through a periodic surface onto the bed."""
    count = 1024
    y, x = np.mgrid[:count, :count].astype("f")
    field = np.zeros_like(x)
    for _ in range(26):
        kx, ky = R.randint(-11, 11), R.randint(3, 17)
        field += np.sin((kx*x+ky*y)*(2*pi/count) + U(0, 2*pi)) / (kx*kx + ky*ky)
    def bend(axis):
        return (np.roll(field, 1, axis=axis)-np.roll(field, -1, axis=axis))*610
    tx, ty = (x+bend(1)) % count, (y+bend(0)) % count
    bins = np.bincount((ty.astype(int)*count+tx.astype(int)).ravel(), minlength=count**2)
    beam = Image.fromarray(np.uint8(np.clip(bins.reshape(count, count)*26, 0, 255)))
    edge = np.pad(np.asarray(beam), 16, mode="wrap")
    glow = Image.fromarray(edge).filter(ImageFilter.GaussianBlur(2.2))
    glow = glow.crop((16, 16, count+16, count+16)).resize((512, 512), Image.Resampling.LANCZOS)
    return np.clip((np.asarray(glow).astype("f")-14)/84, 0, 1)


def water():
    # A continuous repeating caustic field, tinted in game for each depth.
    y, x = np.mgrid[:512, :512] * (2*pi/512)
    u = x+.07*np.sin(5*y+4*x)+.026*np.cos(21*y-3*x)
    v = y+.11*np.cos(3*x-3*y)+.02*np.sin(16*x+14*y)
    r = np.sin(6*u+4*v)+np.cos(8*v-4*u)+.76*np.sin(9*u+11*v)+.45*np.sin(19*v)
    caustic = .24*np.exp(-np.abs(r)*4)+caustics()
    shade = 12*np.sin(2*u+3*v)+9*np.cos(6*u-8*v)+3*np.sin(25*x+35*v)
    pixels = np.array([22, 110, 124]) + shade[:, :, None]*np.array([.56, 1, 1])
    pixels += caustic[:, :, None]*np.array([79, 124, 86])
    silk = np.sin(19*v+3*u+np.sin(15*u-6*v)) + .32*np.cos(44*v+u)
    specular = np.maximum(silk-1.07, 0)*np.maximum(0, np.cos(3*u+4*v))
    pixels += specular[:, :, None]*np.array([300, 357, 282])
    pixels += V.normal(0, 2, (512, 512, 1))
    # Two periods let every projected cell use one continuous UV interval
    # with the default clamp sampler, including when the current wraps.
    im = Image.fromarray(np.uint8(np.clip(pixels, 0, 255)))
    repeated = Image.new("RGB", (1024, 1024))
    for i in range(4):
        repeated.paste(im, (i % 2 * 512, i // 2 * 512))
    repeated.save(OUT / "current.png")
    halo = ImageOps.invert(Image.radial_gradient("L")).point(lambda i: round(255*(i/255)**2))
    glow = Image.new("RGBA", halo.size, "white")
    glow.putalpha(halo)
    glow.save(OUT / "wash.png")


def survey():
    """Small woodcuts for the atlas. Group relief by material, not by tile."""
    paper = ["80ac88", "405f5d", "d39b55", "3e8c92", "a4d3d8", "576899", "b55328"]
    atlas = Image.new("RGB", (96*len(paper), 96*4))
    for i, tone in enumerate(paper):
        for j in range(4):
            b = Brush(48, 48)
            b.image.paste(rgb(tone), (0, 0, 192, 192))
            if i in (0, 1):
                # Distant ink hatching and short strokes of pine.
                for _ in range(16):
                    x, y = U(1, 46), U(1, 46)
                    b.line([(x-4, y), (x, y-1), (x+3, y)], rgb("afc397" if not i else "668175"), .8)
                if i:
                    for x in (12, 33):
                        y, w = U(5, 21), U(9, 18)
                        b.poly([(x-w, 43), (x-5, y+8), (x, y), (x+5, y+12), (x+w, 43)], rgb("243e45"))
                        b.poly([(x-w, 43), (x-5, y+8), (x, y), (x+2, y+9), (x-3, y+14),
                                (x+3, 37)], rgb("799384"))
                        b.line([(x-w, 43), (x-5, y+8), (x, y), (x+4, y+8)], rgb("c4c19c"), 1.2)
                        for k in range(5):
                            b.line([(x-3, y+8+k*3), (x-7, y+12+k*3)], rgb("3f655b"), .8)
                else:
                    for _ in range(j):
                        x, y = U(9, 39), U(12, 38)
                        b.line([(x-4, y-4), (x, y), (x+4, y-6)], rgb("477c59"), 1.3)
            elif i in (2, 6):
                for _ in range(11):
                    chip(b, U(4, 44), U(3, 45), U(2, 6), U(1, 4), STONE[3])
                if i == 2:
                    line = [(11+j*3, 0), (23, 17), (14, 27), (29, 31), (36-j*2, 48)]
                    b.line([(x+3, y) for x, y in line], rgb("ffe7a9"), 3.5)
                    b.line(line, rgb("703c27"), 4.5)
                    b.line([(15, 27), (10, 22), (1, 24)], rgb("703c27"), 2)
                else:
                    b.line([(2, 10), (15, 24), (3, 38)], rgb("ffe586"), 4)
                    b.line([(45, 10), (32, 24), (45, 38)], rgb("ffe586"), 4)
            else:
                for k in range(4):
                    offset = k*12+6
                    curve = [(x, offset + 3*sin(x*pi/12+k*pi)) for x in range(49)]
                    b.line(curve, rgb("d3e9bc" if i == 3 else "d3eaff"), 1.85 if k % 2 else .92)
                if i == 4:
                    b.line([(6, 35), (26, 24), (17, 4)], rgb("437690"), 2)
                    b.line([(39, 39), (26, 24), (38, 14)], rgb("f5ffff"), 3)
                elif i == 5:
                    b.poly([(27, 1), (10, 28), (23, 26), (17, 46), (39, 19), (26, 21)], rgb("ffe3a3"))
            atlas.paste(b.finish().convert("RGB"), (i*96, j*96))
    atlas.save(OUT / "survey.png")


def vistas():
    """Soft dry-brush miniatures from the existing southern landscape scroll."""
    source = Image.open(ART / "scenery" / "south.png").convert("RGB")
    w, h = 384, 240
    plate = Image.new("RGBA", (3*w, h))
    y, x = np.mgrid[-1:1:240j, -1:1:384j]
    for i in range(3):
        x0, y0 = (i % 2)*768, (i // 2)*512
        im = source.crop((x0+14, y0+18, x0+754, y0+494)).resize((w, h), Image.Resampling.LANCZOS)
        ink = ImageOps.colorize(ImageOps.grayscale(im), "#183632", "#f8e5ae")
        im = Image.blend(im, ink, .48)
        edge = np.hypot(x*.97, y) + noise(w, h, 7, 36)*.037 + noise(w, h, 21, 104)*.018
        alpha = np.clip((.98-edge)*1.9, 0, 1) * np.clip((1-np.maximum(abs(x), abs(y)))*9, 0, 1)
        im.putalpha(Image.fromarray(np.uint8(alpha*242)))
        plate.paste(im, (i*w, 0))
    plate.save(OUT / "vistas.png")


def landings():
    """Three weathered stone aprons: well, landing, and ladder in the deep."""
    atlas = Image.new("RGBA", (3*384, 384))
    for i, colors in enumerate(("283b30 5a6551 889272 b2ad7e cfd399",
                                "302e31 69533c 977951 c5a573 e7ce90",
                                "102834 2c4f5e 466c76 649392 9bd1be")):
        b = Brush(192, 192)
        palette = list(map(rgb, colors.split()))
        wash(b.image, 96*S, 96*S, 94*S, 88*S, palette[0], 200)
        for depth, count, radius in ((0, 22, 67), (1, 17, 50), (2, 15, 35)):
            for n in range(count):
                if depth == 0 and R.random() < .56:
                    continue
                a = (n+.13*depth)*2*pi/count
                v = a+2*pi/count
                r1, r2 = radius+U(-1, 2), radius+U(10, 16)
                verts = []
                for r, theta in ((r1, a+.028), (r2-3, a+.008), (r2, a+.057), (r2, v-.028),
                                 (r2-4, v-.012), (r1, v-.043)):
                    verts.append((96+r*cos(theta), 96+r*sin(theta)))
                b.poly([(x, y+3) for x, y in verts], palette[0])
                color = mix(palette[1], palette[3], U(.14, .95))
                b.poly(verts, color)
                for j in range(6):
                    p, q = verts[j-1], verts[j]
                    if q[0]-p[0] < q[1]-p[1]:
                        b.line([p, q], palette[4], 1)
                for _ in range(7):
                    t, r = U(a+.05, v-.05), U(r1, r2)
                    b.dot(96+r*cos(t), 96+r*sin(t), U(.5, 2), .53, R.choice(palette[1:4]))
                if n % 4 == 0:
                    b.line([verts[0], (96+(r1+7)*cos(a+.12), 96+(r1+7)*sin(a+.12)),
                            verts[2]], palette[0], .8)
        for _ in range(78):
            t, r = U(0, 2*pi), U(44, 89)
            x, y = 96+r*cos(t), 96+r*sin(t)
            chip(b, x, y, U(.8, 2.8), U(.4, 1.8), palette)
            if i < 2 and R.random() < .37:
                grass(b, x, y, U(3, 10), LEAVES[i], 9)
        for n in range(4):
            a = n*pi*.5
            for j in range(4):
                r = 37 + j*4
                b.dot(96+r*cos(a), 96+r*sin(a), 1.3, 1.3, palette[4])
        atlas.paste(b.finish(), (384*i, 0))
    atlas.save(OUT / "landings.png")


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    sheet("crags.png", crag, 4)
    sheet("sprigs.png", sprig, 5)
    banks()
    water()
    survey()
    vistas()
    landings()
