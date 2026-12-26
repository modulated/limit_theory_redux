"""The station menu's icons, each with a short movement of its own.

White on transparent (the menu tints them), one row an icon, one column a
frame of its movement: the first is the icon at rest, and the last runs back
into it.

    res/tex2d/ui/station_icons.png
    script/UI/HmGui/Views/Gameplay/StationTabs/StationIconSheet.lua   what is where

Flat, one colour: solid shapes and strokes of about 4 of the 48 units they are
drawn on, with a gap where one passes over another. No crosses (see
hotbar_marks.py). A movement starts and ends at rest, so it can be left to run
out when the cursor goes.

Needs Pillow. Run from the repo root:

    python3 tools/art/station_icons.py
    python3 tools/art/station_icons.py --look out.png   also some frames of each, large
"""
import argparse
import math
import os

from PIL import Image, ImageChops, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SHEET = os.path.join(ROOT, 'res', 'tex2d', 'ui', 'station_icons.png')
LUA = os.path.join(ROOT, 'script', 'UI', 'HmGui', 'Views', 'Gameplay', 'StationTabs', 'StationIconSheet.lua')
GRID, EDGE = 48, 4      # units: the icon, and the room its movement has round it
TILE, FRAMES, SS = 72, 40, 6

# ------------------------------------------------------------------ geometry


def rot(points, degrees, x, y):
    c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
    return [(x + (u - x) * c - (v - y) * s, y + (u - x) * s + (v - y) * c) for u, v in points]


def move(points, x, y):
    return [(u + x, v + y) for u, v in points]


def box(a, b, c, d):
    return [(a, b), (c, b), (c, d), (a, d)]


def fan(x, y, r, a, b, n=28):
    """Points round (x, y) from `a` to `b` degrees (0 up, clockwise)."""
    out = []
    for i in range(n + 1):
        t = math.radians(a + (b - a) * i / n)
        out.append((x + r * math.sin(t), y - r * math.cos(t)))
    return out


def span(t, a, b):
    return max(0.0, min(1.0, (t - a) / (b - a)))


def ease(x):
    return x * x * (3 - 2 * x)


def hump(t, a, b):
    """Up and back down again between `a` and `b`."""
    return 0.0 if t <= a or t >= b else math.sin(math.pi * (t - a) / (b - a))


def sway(t, n):
    """`n` swings, dying down."""
    return math.sin(2 * math.pi * n * t) * (1 - t)


def key(t, *keys):
    """(time, value), ... eased between."""
    for (a, u), (b, v) in zip(keys, keys[1:]):
        if t <= b:
            return u + (v - u) * ease(span(t, a, b))
    return keys[-1][1]


# ------------------------------------------------------------------ parts
# An icon is a function of `t` (0 at rest .. 1 at rest again) that returns
# parts: ('fill' or 'line', points, width, opacity).


def fill(points, o=1.0):
    return ('fill', points, 0, o)


def line(points, w=4.0, o=1.0):
    return ('line', points, w, o)


def dot(x, y, r, o=1.0):
    return fill(fan(x, y, r, 0, 360), o)


def sparks(x, y, t, a, b, ways):
    k = span(t, a, b)
    if k <= 0 or k >= 1:
        return []
    return [line([fan(x, y, 4 + 9 * k, w, w, 1)[0], fan(x, y, 7 + 11 * k, w, w, 1)[0]], 2.6, 1 - k) for w in ways]


# ------------------------------------------------------------------ icons


def market(t):
    """Scales: they tip and settle."""
    beam = rot([(8, 13), (40, 13)], sway(t, 2) * 13, 24, 13)
    out = [line([(24, 8), (24, 40)]), line([(15, 42), (33, 42)]), line(beam, 3.6)]
    for x, y in beam:
        out += [line([(x - 5.5, y + 13), (x, y + 1), (x + 5.5, y + 13)], 2.2), fill(fan(x, y + 14, 7.5, 90, 270))]
    return out


def nearby(t):
    """A radar: the sweep goes round, and what it passes lights up."""
    at = 40 + 360 * ease(t)
    out = [line(fan(24, 24, 20, 0, 360, 60), 3.4), line(fan(24, 24, 10.5, 0, 360, 40), 1.8, 0.55)]
    # The sweep: a bright edge and a tail that fades behind it
    steps, wide = 12, 84
    for i in range(steps):
        a = at - wide * (i + 1) / steps
        out.append(fill([(24, 24)] + fan(24, 24, 18.6, a, a + wide / steps + 0.8, 4), 0.72 * (1 - i / steps) ** 1.4))
    out.append(line([(24, 24), fan(24, 24, 18, at, at, 1)[0]], 2.6))
    for bearing, r, size in ((250, 13.6, 2.9), (128, 14.6, 2.3)):
        since = (at - bearing) % 360 if t > 0 else 170
        lit = max(0.35 if t > 0 else 1.0, 1 - since / 330)
        x, y = fan(24, 24, r, bearing, bearing, 1)[0]
        out.append(dot(x, y, size * (1 + 0.7 * max(0.0, 1 - since / 60)), lit))
    return out


def storage(t):
    """A crate: its lid lifts."""
    k = key(t, (0, 0), (.35, 1), (.6, 1), (.85, 0), (1, 0))
    lid = rot(move(box(5, 11, 43, 19), 0, -3.5 * k), -13 * k, 42, 18)
    return [fill(lid), fill(box(8, 22, 40, 27)), fill(box(8, 26, 18, 32)), fill(box(30, 26, 40, 32)),
            fill(box(8, 31, 40, 43))]


def fence(t):
    """A bag: a shake, and a coin hops out."""
    a, k = sway(t, 2.5) * 7, hump(t, .12, .8)
    body = [(17, 17.5), (31, 17.5), (39, 29), (40, 37), (36, 43), (12, 43), (8, 37), (9, 29)]
    neck = [(15, 5.5), (20, 8), (24, 5), (28, 8), (33, 5.5), (30, 14), (18, 14)]
    out = [fill(rot(body, a, 24, 43)), fill(rot(neck, a, 24, 43))]
    if k > 0:
        out.append(dot(40, 20 - 11 * k, 4.2, min(1, k * 3)))
    return out


def equity(t):
    """Bars: they grow, one after another."""
    out = []
    for i, (x, y) in enumerate(((7, 28), (20, 19), (33, 8))):
        k = 1 if t == 0 else key(span(t, i * .14, .55 + i * .14), (0, 1), (.25, .3), (.75, 1.06), (1, 1))
        out.append(fill(box(x, 43 - (43 - y) * k, x + 9, 43)))
    return out


def contracts(t):
    """A sheet: its lines are written and ticked."""
    out = [line([(30, 6), (10, 6), (10, 42), (38, 42), (38, 14), (30, 6)]), fill([(29, 6), (39, 15), (29, 15)])]
    for i, (x, y, to) in enumerate(((17, 20, 30), (17, 26.5, 31))):
        k = 1 if t == 0 else ease(span(t, .05 + i * .2, .35 + i * .2))
        if k > 0:
            out.append(line([(x, y), (x + (to - x) * k, y)], 3))
    k = 2 * (1 if t == 0 else span(t, .55, .85))
    if 0 < k < 1:
        out.append(line([(18, 33.5), (18 + 4 * k, 33.5 + 3.5 * k)], 3))
    elif k >= 1:
        out.append(line([(18, 33.5), (22, 37), (22 + 9 * (k - 1), 37 - 6 * (k - 1))], 3))
    return out


def bounties(t):
    """Crossed swords: they draw back and clash."""
    a = key(t, (0, 45), (.35, 66), (.5, 43), (.66, 49), (.82, 45), (1, 45))

    def sword(turn, under):
        def at(points):
            return rot(points, turn, 24, 24)
        if under:   # a gap where the other passes over it
            out = [fill(at([(24, 1), (27, 6), (27, 18.6), (21, 18.6), (21, 6)])), fill(at(box(21, 29.4, 27, 33)))]
        else:
            out = [fill(at([(24, 1), (27, 6), (27, 33), (21, 33), (21, 6)]))]
        x, y = at([(24, 44.5)])[0]
        return out + [line(at([(17, 34.5), (31, 34.5)]), 3.6), line(at([(24, 36), (24, 42)])), dot(x, y, 3)]
    return sword(a, False) + sword(-a, True) + sparks(24, 22, t, .48, .85, (-32, 0, 32))


def cartographics(t):
    """A map: the pin comes down on it."""
    y = key(t, (0, 0), (.25, -7), (.5, 0), (.64, -3), (.78, 0), (1, 0))
    r = 1.8 * hump(t, .48, .9)
    return [fill([(4, 31 + r), (15, 27), (15, 40), (4, 44 + r)]),
            fill([(17.5, 27), (30.5, 31 + r), (30.5, 44 + r), (17.5, 40)]),
            fill([(33, 31 + r), (44, 27), (44, 40), (33, 44 + r)]),
            line(fan(24, 11 + y, 6.2, 0, 360), 4.6), fill(move([(17, 15), (31, 15), (24, 26)], 0, y))]


def hangar(t):
    """A bay: the ship in it lifts and settles."""
    y, k = -key(t, (0, 0), (.35, 5), (.6, 5), (1, 0)), hump(t, .05, .95)
    ship = [(24, 17), (28, 26), (34, 33), (34, 37), (24, 34), (14, 37), (14, 33), (20, 26)]
    out = [line([(6, 42), (6, 18), (24, 7), (42, 18), (42, 42)]), fill(move(ship, 0, y + 1))]
    if k > 0:
        out += [line([(19, 39), (19, 39 + 4 * k)], 2.6, k), line([(29, 39), (29, 39 + 4 * k)], 2.6, k)]
    return out


def refit(t):
    """A wrench: it turns the nut and goes back for more."""
    a = key(t, (0, 0), (.35, 62), (.5, 62), (.75, 0), (1, 0))
    nut = key(t, (0, 0), (.35, 62)) if t < .42 else 62

    def at(points, turn=a):
        return rot(rot(points, turn, 24, 13), 38, 24, 24)
    return [line(at([(24, 25), (24, 42)]), 6.5), line(at(fan(24, 13, 8.6, 38, 322)), 5.4),
            fill(at(fan(24, 13, 4, 0, 360, 6), nut))]


def crew(t):
    """Two of them: they step up in turn."""
    a, b = -4.5 * hump(t, 0, .45), -4.5 * hump(t, .25, .75)
    return [dot(18, 15 + a, 7), fill(move(fan(18, 37, 13, -90, 90) + [(31, 41), (5, 41)], 0, a * .35)),
            dot(34.5, 18 + b, 5.4),
            fill(move(fan(33, 37.5, 11.2, 8, 90, 12) + [(44.2, 41), (34.5, 41), (34.5, 37)], 0, b * .35))]


def factory(t):
    """Hammer and anvil: a blow."""
    a = key(t, (0, 14), (.35, 26), (.5, 0), (.62, 9), (.72, 3), (1, 14))
    anvil = [(6, 31), (40, 31), (40, 35), (31, 36.5), (30, 40), (35, 41), (35, 45), (13, 45), (13, 41), (18, 40),
             (17, 37), (10, 36)]
    return [fill(anvil), line(rot([(22, 17), (42, 17)], a, 43, 17)),
            fill(rot([(12, 8), (23, 8), (23, 27), (12, 27)], a, 43, 17))] + sparks(17, 29, t, .49, .85, (-75, -45, 50, 78))


def logistics(t):
    """There and back."""
    out = []
    for way, y in ((1, 15), (-1, 34)):
        x = key(t, (0, 0), (.4, 7), (.75, -2), (1, 0)) * way

        def at(points, way=way, x=x):
            return [(24 + (u - 24) * way + x, v) for u, v in points]
        out += [line(at([(7, y), (31, y)]), 5), fill(at([(29, y - 9), (42, y), (29, y + 9)]))]
    return out


def factions(t):
    """A flag, in a wind."""
    e = math.sin(math.pi * t)

    def wave(x):
        return math.sin(x * .24 - t * math.pi * 4) * 3.2 * e * (x - 13) / 29 + math.sin(x * .24) * 1.3 * (1 - e)
    xs = [13.5 + 30 * i / 16 for i in range(17)]
    top, foot = [(x, 8 + wave(x)) for x in xs], [(x, 28 + wave(x)) for x in reversed(xs)]
    return [line([(8.5, 6), (8.5, 43)]), fill(top + [(37, 18 + wave(37))] + foot)]


def relief(t):
    """A heart held out: it beats."""
    k = 1 + .2 * hump(t, 0, .28) + .14 * hump(t, .34, .62)
    heart = []
    for i in range(60):
        a = 2 * math.pi * i / 60
        x = .78 * 16 * math.sin(a) ** 3
        y = .78 * (13 * math.cos(a) - 5 * math.cos(2 * a) - 2 * math.cos(3 * a) - math.cos(4 * a))
        heart.append((24 + x * k, 19 - (y + 1) * k))
    return [fill(heart), line([(6, 34), (15, 41), (33, 41), (42, 34)], 4.4)]


def research(t):
    """A flask: it bubbles."""
    s = sway(t, 2) * 2.2
    out = [line([(19, 7), (19, 18), (8.5, 38), (11, 42), (37, 42), (39.5, 38), (29, 18), (29, 7)], 3.8),
           line([(16, 6), (32, 6)], 3.8), fill([(16.6, 29 + s), (31.4, 29 - s), (36, 38.5), (12, 38.5)])]
    for x, d in ((21, 0), (27, .2), (24, .4)):
        k = span(t, d, d + .55)
        if 0 < k < 1:
            out.append(dot(x, 26 - 17 * k, 2.1, math.sin(math.pi * k)))
    return out


def academy(t):
    """A cap: tossed, its tassel swinging."""
    y, a = -4 * hump(t, 0, .55), sway(t, 2) * 32
    under = [(11, 26), (24, 32), (37, 26), (37, 35), (24, 41), (11, 35)]
    x0, y0 = rot([(42.5, 34 + y)], a, 42.5, 20 + y)[0]
    return [fill(move([(24, 8), (46, 18), (24, 28), (2, 18)], 0, y)), fill(move(under, 0, y * .4)),
            line(rot([(42.5, 21 + y), (42.5, 32 + y)], a, 42.5, 20 + y), 2.6), dot(x0, y0, 3)]


def conclave(t):
    """A telescope: it looks about, and a star lights as it finds it."""
    a, k = key(t, (0, 0), (.3, 24), (.62, 0), (1, 0)), hump(t, .55, 1)

    def at(points):
        return rot(points, a - 32, 23, 25)
    star, r = [], 4 + 2.4 * k
    for i in range(8):
        star += fan(41, 7, r if i % 2 == 0 else r * .42, i * 45, i * 45, 1)[:1]
    return [fill(at(box(6, 21.5, 12.5, 28.5))), fill(at(box(14.5, 20, 27, 30))), fill(at(box(29, 18, 39, 32))),
            line([(23, 33), (13, 44)]), line([(23, 33), (33, 44)]), line([(23, 33), (23, 40)], 3), fill(star)]


def undock(t):
    """The ship leaves its berth."""
    y, k = -key(t, (0, 0), (.2, -2), (.6, 7), (1, 0)), hump(t, .15, .95)
    ship = [(24, 4), (29, 16), (38, 25), (38, 30), (24, 26), (10, 30), (10, 25), (19, 16)]
    out = [fill(move(ship, 0, y + 2)), line([(8, 36), (8, 43), (40, 43), (40, 36)])]
    if k > 0:
        out += [line([(20, 31 + y), (20, 31 + y + 6 * k)], 2.8, k), line([(28, 31 + y), (28, 31 + y + 6 * k)], 2.8, k)]
    return out


# By the station's tab (`Copy.STATION_TABS`), and the way out
ICONS = [market, nearby, storage, fence, equity, contracts, bounties, cartographics, hangar, refit, crew, factory,
         logistics, factions, relief, research, academy, conclave, undock]

# ------------------------------------------------------------------ drawing


def draw(parts):
    """One frame: white, its shape in the alpha."""
    n = TILE * SS
    unit = n / (GRID + 2 * EDGE)
    total = Image.new('L', (n, n), 0)
    for kind, points, width, opacity in parts:
        layer = Image.new('L', (n, n), 0)
        pen, ink = ImageDraw.Draw(layer), round(255 * max(0.0, min(1.0, opacity)))
        at = [((x + EDGE) * unit, (y + EDGE) * unit) for x, y in points]
        if kind == 'fill':
            pen.polygon(at, fill=ink)
        else:
            r = width * unit / 2
            for (x1, y1), (x2, y2) in zip(at, at[1:]):
                long = math.hypot(x2 - x1, y2 - y1)
                if long > 0:
                    u, v = -(y2 - y1) / long * r, (x2 - x1) / long * r
                    pen.polygon([(x1 + u, y1 + v), (x2 + u, y2 + v), (x2 - u, y2 - v), (x1 - u, y1 - v)], fill=ink)
            for x, y in at:
                pen.ellipse([x - r, y - r, x + r, y + r], fill=ink)
        total = ImageChops.lighter(total, layer)
    alpha = total.resize((TILE, TILE), Image.LANCZOS)
    out = Image.new('RGBA', (TILE, TILE), (255, 255, 255, 0))
    out.putalpha(alpha)
    return out


def main():
    ask = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ask.add_argument('--look', help='also write some frames of each here, large')
    args = ask.parse_args()
    sheet = Image.new('RGBA', (TILE * FRAMES, TILE * len(ICONS)), (255, 255, 255, 0))
    for row, icon in enumerate(ICONS):
        for frame in range(FRAMES):
            sheet.paste(draw(icon(frame / FRAMES)), (frame * TILE, row * TILE))
    sheet.save(SHEET, optimize=True)
    lines = ['-- Written by tools/art/station_icons.py: do not edit.',
             '--- Where the station menu\'s icons are in their sheet (`StationIcon`).',
             '---@class (exact) StationIconSheet', '---@field texture string', '---@field frames integer',
             '---@field count integer', '---@field room number the tile\'s width over the icon\'s',
             '---@field rows table<string, integer> by the station\'s tab', 'local StationIconSheet = {',
             '    texture = "ui/station_icons",', f'    frames = {FRAMES},', f'    count = {len(ICONS)},',
             f'    room = {(GRID + 2 * EDGE) / GRID:.4f},', '    rows = {']
    lines += [f'        {icon.__name__} = {row},' for row, icon in enumerate(ICONS)]
    lines += ['    },', '}', '', 'return StationIconSheet', '']
    with open(LUA, 'w', encoding='utf-8', newline='\n') as f:
        f.write('\n'.join(lines))
    if args.look:
        shown = [0, 6, 12, 18, 22, 28, 34]
        look = Image.new('RGBA', (TILE * 14, TILE * ((len(ICONS) + 1) // 2)), (11, 15, 20, 255))
        for row in range(len(ICONS)):
            for i, frame in enumerate(shown):
                tile = sheet.crop((frame * TILE, row * TILE, (frame + 1) * TILE, (row + 1) * TILE))
                look.alpha_composite(tile, ((i + 7 * (row % 2)) * TILE, row // 2 * TILE))
        look.save(args.look)


if __name__ == '__main__':
    main()
