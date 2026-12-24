"""The hotbar's marks: one solid cut shape for each thing the player presses.

White on transparent (the HUD tints them by what the slot is doing):

    res/tex2d/ui/weapon_<class>.png        a gun, by its class in res/data/weapons.toml,
                                           and `gun` for one with none
    res/tex2d/ui/mark/tool_<kind>.png      a harvesting tool, by its kind in modules.toml,
                                           and `tool` for any other
    res/tex2d/ui/mark/ability_<key>.png    a module or hull ability, by its key, and
                                           `module` for any other

They are seen about 24 pixels across, so a mark is one or two heavy shapes: no
part or gap thinner than about 3 of the 48 units they are drawn on.

No crosses: the game's faith has its own emblem, a flame (gatefire) in an open
ring (a gate). Where a cross would say "repair", use `flame`.

Needs Pillow. Run from the repo root:

    python3 tools/art/hotbar_marks.py
    python3 tools/art/hotbar_marks.py --sheet out.png   also all of them on dials
"""
import argparse
import math
import os
import re

from PIL import Image, ImageChops, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, 'res', 'tex2d', 'ui')
GRID, SIZE, SS = 48, 96, 8

# ------------------------------------------------------------------ shapes
# A shape is a list of closed outlines filled even-odd (one inside another is
# a hole). A mark is a list of shapes, each added to the ones before, or taken
# out of them (`cut`).


def path(d):
    """SVG path data: M L H V C Z, and the relative m l h v c."""
    out, pts, cmd, x, y, at = [], [], '', 0.0, 0.0, 0
    toks = re.findall(r'[A-Za-z]|-?\d*\.?\d+', d)

    def num():
        nonlocal at
        at += 1
        return float(toks[at - 1])
    while at < len(toks):
        if toks[at].isalpha():
            cmd = toks[at]
            at += 1
        rel, k = cmd.islower(), cmd.upper()
        ox, oy = (x, y) if rel else (0.0, 0.0)
        if k == 'Z':
            x, y = pts[0]
            out.append(pts)
            pts = []
            continue
        if k == 'M':
            x, y = ox + num(), oy + num()
            pts = [(x, y)]
            cmd = 'l' if rel else 'L'
        elif k == 'L':
            x, y = ox + num(), oy + num()
        elif k == 'H':
            x = ox + num()
        elif k == 'V':
            y = oy + num()
        elif k == 'C':
            p = [(ox + num(), oy + num()) for _ in range(3)]
            for i in range(1, 16):
                t, u = i / 16, 1 - i / 16
                w = (u ** 3, 3 * u * u * t, 3 * u * t * t, t ** 3)
                q = [(x, y), *p]
                pts.append(tuple(sum(a * b[n] for a, b in zip(w, q)) for n in (0, 1)))
            x, y = p[2]
        else:
            raise ValueError(f'path command {cmd}')
        if k != 'M':
            pts.append((x, y))
    return out + ([pts] if len(pts) > 2 else [])


def poly(*xy):
    return [list(zip(xy[::2], xy[1::2]))]


def arc(x, y, r, w, start, sweep):
    """Part of a ring `w` thick, its outside at `r`: from `start` degrees (0 up, clockwise)."""
    n = max(4, int(abs(sweep) / 4))
    a = [math.radians(start + sweep * i / n) for i in range(n + 1)]
    return [[(x + r * math.sin(t), y - r * math.cos(t)) for t in a]
            + [(x + (r - w) * math.sin(t), y - (r - w) * math.cos(t)) for t in reversed(a)]]


def disc(x, y, r):
    return [[(x + r * math.sin(math.radians(t)), y - r * math.cos(math.radians(t))) for t in range(0, 360, 5)]]


def ring(x, y, r, w):
    return disc(x, y, r) + disc(x, y, r - w)


def line(w, x1, y1, x2, y2):
    n = math.hypot(x2 - x1, y2 - y1)
    nx, ny = (y2 - y1) / n * w / 2, (x1 - x2) / n * w / 2
    return poly(x1 + nx, y1 + ny, x2 + nx, y2 + ny, x2 - nx, y2 - ny, x1 - nx, y1 - ny)


def flame(x, y, h):
    """Gatefire, the game's own emblem: a flame `h` tall about (x, y), its tip leaning."""
    k = h / 40
    d = path('M25 3C28 13 38 18 38 30C38 38 32 43 24 43C16 43 10 38 10 30C10 24 13 21 15 16C17 19 18 21 20 22C22 16 22 10 25 3z')
    return [[(x + (a - 24) * k, y + (b - 23) * k) for a, b in line] for line in d]


def diamond(x, y, r, tall=1.0):
    return poly(x, y - r * tall, x + r, y, x, y + r * tall, x - r, y)


def cut(shape):
    return ('cut', shape)


def dart(x, y):
    """A small rocket, nose up, its nose at (x, y)."""
    return [path(f'M{x} {y}c3 3 4 6 4 10v9h-8v-9c0-4 1-7 4-10z'), poly(x - 4, y + 13, x - 7, y + 23, x + 7, y + 23, x + 4, y + 13)]


SHIELD = path('M24 3l18 6v13c0 11-7 18-18 23C13 40 6 33 6 22V9z')
HEX = poly(24, 2, 43, 13, 43, 35, 24, 46, 5, 35, 5, 13)
DRILL = poly(19, 1, 29, 1, 29, 14, 37, 14, 24, 30, 11, 14, 19, 14)

# ------------------------------------------------------------------ marks

WEAPONS = {
    # an emitter, and where it lands
    'laser': [path('M4 17l12-5v24l-12-5z M18 20h12l3 2v4l-3 2h-12z'), path('M41 13L43.200 21.800L46 24L43.200 26.200L41 35L38.800 26.200L36 24L38.800 21.800z')],
    # three shots, growing
    'pulse_rifle': [disc(7, 24, 4), disc(20, 24, 6.5), disc(37, 24, 9)],
    # two rails and the slug between them
    'railgun': [path('M4 9h40v7H4z M4 32h40v7H4z'), path('M10 20.5h22l8 3.5-8 3.5H10z')],
    # two bolts, one behind the other
    'laser_bolt': [poly(3, 45, 5, 32, 21, 17, 19, 32), poly(19, 29, 21, 14, 45, 3, 42, 18)],
    'rocket': [*dart(24, 3), *dart(8, 19), *dart(40, 19)],
    'torpedo': [path('M13 27L27 13l8 8L21 35z M29 11l5-4c4-3 8-4 10-3c2 1 0 6-3 10l-4 5z M11 29l-2-9-6 5 2 6z M19 37l9 2-5 6-6-2z'),
                path('M10.500 31.500l6 6-10 5.500z')],
    # a burst: a shell and its shards
    'flak': [path('M21.5 3h5l-1 9h-3z M21.5 45h5l-1-9h-3z M3 21.5v5l9-1v-3z M45 21.5v5l-9-1v-3z M8 11l3-3 6 7-2 2z '
                  'M37 8l3 3-7 6-2-2z M8 37l3 3 6-7-2-2z M40 37l-3 3-6-7 2-2z'), path('M24 17l7 7-7 7-7-7z')],
    # a beam as wide as what it comes from
    'capital_beam': [poly(3, 5, 12, 9, 12, 39, 3, 43), poly(15, 18, 40, 18, 46, 24, 40, 30, 15, 30),
                     poly(15, 10, 36, 10, 36, 14, 15, 14), poly(15, 34, 36, 34, 36, 38, 15, 38)],
    # a plain sight
    'gun': [ring(24, 24, 16, 5.5), poly(21, 2, 27, 2, 27, 16, 21, 16), poly(21, 32, 27, 32, 27, 46, 21, 46),
            poly(2, 21, 16, 21, 16, 27, 2, 27), poly(32, 21, 46, 21, 46, 27, 32, 27)],
}

MARKS = {
    # a spanner
    'tool': [line(9, 7, 41, 29, 19), disc(33, 15, 12), cut(poly(33, 19, 28, 10, 40, -3, 51, 8, 38, 20))],
    # a cutting head and its spark
    'tool_mining': [path('M3 15l15 5v8L3 33z M20 21h12v6H20z'), path('M34 24l5-3 0-6 3 5 5 0-3 4 3 4-5 0-3 5 0-6z')],
    # a claw round a crate
    'tool_salvage': [arc(24, 25, 20, 6, 14, 146), arc(24, 25, 20, 6, 200, 146), poly(20, 1, 28, 1, 28, 12, 20, 12),
                     poly(16, 18, 32, 18, 32, 34, 16, 34)],
    # a funnel
    'tool_scoop': [poly(2, 5, 46, 5, 42, 12, 6, 12), poly(8, 16, 40, 16, 30, 28, 30, 44, 18, 40, 18, 28)],
    # a sun and the mirrors round it
    'tool_collector': [disc(24, 24, 9), *(arc(24, 24, 22, 7, a, 84) for a in (-42, 78, 198))],
    # a rake
    'tool_harrow': [path('M21 2h6v10h17v6H4v-6h17z'), *(poly(x, 21, x + 5, 21, x + 5, 35, x + 2.5, 44, x, 35) for x in (4, 12.75, 21.5, 30.25, 39))],
    # a drill over a moon
    'tool_moon': [DRILL, disc(24, 57, 23), cut(disc(16, 44, 3)), cut(disc(30, 41, 2.5))],
    # ... and over something wider
    'tool_planet': [DRILL, disc(24, 71, 38), cut(poly(0, 40, 48, 40, 48, 43, 0, 43))],
    # a rock cut through
    'tool_carve': [poly(19, 4, 37, 8, 45, 24, 36, 41, 15, 44, 3, 29, 7, 13), cut(line(5, 36, -2, 13, 50))],

    # a chip
    'module': [poly(12, 12, 36, 12, 36, 36, 12, 36), *(poly(x, y, x + 5, y, x + 5, y + 7, x, y + 7) for x in (15, 28) for y in (3, 38)),
               *(poly(x, y, x + 7, y, x + 7, y + 5, x, y + 5) for x in (3, 38) for y in (15, 28)), cut(diamond(24, 24, 6))],
    'ability_afterburner': [path('M4 8h9l15 16-15 16H4l12-16z'), path('M23 8h8l14 16-14 16h-8l13-16z')],
    'ability_shieldBoost': [SHIELD, cut(flame(24, 23.5, 27))],
    # a shield in plates
    'ability_damageBarrier': [SHIELD, cut(poly(0, 16, 48, 16, 48, 19.5, 0, 19.5)), cut(poly(0, 28, 48, 28, 48, 31.5, 0, 31.5))],
    'ability_repairPulse': [flame(24, 23, 27), arc(24, 24, 22, 5, 25, 310)],
    'ability_repairDrone': [poly(24, 2, 46, 43, 24, 36, 2, 43), cut(flame(24, 24.5, 16))],
    # a scan spreading from a corner
    'ability_surveyScan': [disc(10, 38, 6.5), arc(8, 40, 24, 6.5, 0, 90), arc(8, 40, 38, 6.5, 0, 90)],
    # foil thrown out behind
    'ability_chaff': [diamond(24, 41, 6), diamond(12, 28, 6), diamond(36, 28, 6), diamond(24, 23, 6), diamond(6, 11, 6), diamond(24, 6, 6), diamond(42, 11, 6)],
    # a ship with a broken outline
    'ability_cloakField': [diamond(24, 24, 9), *(arc(24, 24, 22, 5.5, a, 38) for a in range(11, 360, 60))],
    'ability_interdictPulse': [ring(24, 24, 22, 6.5), line(7, 11, 11, 37, 37)],
    # everything drawn in
    'ability_gravField': [poly(14, 2, 34, 2, 24, 15), poly(14, 46, 34, 46, 24, 33), poly(2, 14, 2, 34, 15, 24), poly(46, 14, 46, 34, 33, 24), disc(24, 24, 5.5)],
    'ability_gravTether': [diamond(12, 36, 11), diamond(36, 12, 11), line(5.5, 12, 36, 36, 12)],
    'ability_weaponOverclock': [poly(29, 1, 8, 27, 21, 27, 16, 47, 40, 19, 26, 19)],
    'ability_fireControl': [*(poly(*(v for px, py in ((3, 3), (17, 3), (17, 9), (9, 9), (9, 17), (3, 17)) for v in (px if a else 48 - px, py if b else 48 - py)))
                              for a in (0, 1) for b in (0, 1)), diamond(24, 24, 9)],
    'ability_barrowAnchor': [ring(24, 9, 8, 4.5), poly(21, 15, 27, 15, 27, 44, 21, 44), poly(12, 19, 36, 19, 36, 25, 12, 25),
                             arc(24, 25, 21, 6, 100, 160), poly(39, 17, 47, 31, 34, 31), poly(9, 17, 1, 31, 14, 31)],
    # a drop, taken by measure
    'ability_bloodprice': [path('M24 2c4 9 15 18 15 29 0 9-7 15-15 15c-8 0-15-6-15-15c0-11 11-20 15-29z'), cut(poly(0, 26, 48, 26, 48, 29.5, 0, 29.5)), cut(poly(0, 35, 48, 35, 48, 38.5, 0, 38.5))],
    'ability_balefulEye': [path('M1 24C10 6 38 6 47 24C38 42 10 42 1 24z'), cut(disc(24, 24, 10)), poly(24, 13, 29, 24, 24, 35, 19, 24)],
    'ability_overdueClock': [disc(24, 24, 22), cut(line(5, 24, 27, 24, 7)), cut(line(5, 24, 25, 13, 34))],
    # a heart with a fire in it
    'ability_foundryHeart': [path('M24 46L4 25C-1 17 3 5 13 4c5 0 9 3 11 7 2-4 6-7 11-7 10 1 14 13 9 21z'),
                             cut(path('M25 13c0 6 7 8 7 16 0 5-4 8-8 8c-4 0-8-3-8-8c0-4 2-6 3-9 2 1 3 2 3 4 2-3 3-7 3-11z'))],
    # a mask
    'ability_falseFace': [path('M5 4c12 4 26 4 38 0 2 18-3 34-19 42C8 38 3 22 5 4z'), cut(poly(11, 17, 21, 21, 20, 26, 12, 24)), cut(poly(37, 17, 27, 21, 28, 26, 36, 24)),
                          cut(poly(17, 33, 31, 33, 24, 37))],
    # a sound going flat
    'ability_silence': [*(poly(x, 24 - h, x + 5.5, 24 - h, x + 5.5, 24 + h, x, 24 + h) for x, h in ((2, 13), (10.5, 21), (19, 12), (27.5, 5))), poly(36, 21.5, 47, 21.5, 47, 26.5, 36, 26.5)],
    # two rings, linked
    'ability_conjoinedFate': [ring(16, 24, 15, 6), cut(arc(32, 24, 17.5, 11, 180, 180)), ring(32, 24, 15, 6), cut(arc(16, 24, 17.5, 2.5, 20, 60)), cut(arc(16, 24, 9, 2.5, 20, 60)), arc(16, 24, 15, 6, 20, 60)],
    # a barbed head on its line
    'ability_harpoon': [poly(24, 0, 38, 25, 28, 21, 28, 34, 20, 34, 20, 21, 10, 25), ring(24, 39, 9, 4.5)],
    # a hanging bowl
    'ability_censer': [path('M22.500 2h3L40 22h-4.500L24 7 12.500 22H8z'), path('M24 13c5 0 9 4 10.500 9h-21C15 17 19 13 24 13z'),
                       path('M7 31h34c0 7-5 11-10 12.500L34 47H14l3-3.500C12 42 7 38 7 31z'), path('M9 24h30v5H9z')],
    'ability_vesperBell': [path('M20 3h8v5h-8z M24 9c7 0 10 5 10.500 12 .5 8 3 11 8.500 15v3H5v-3c5.500-4 8-7 8.500-15C14 14 17 9 24 9z'), path('M19 41h10c0 3-2 5-5 5c-3 0-5-2-5-5z')],
    # a flask, half full
    'ability_cuttingStill': [poly(15, 2, 33, 2, 33, 8, 30, 8, 30, 18, 44, 41, 40, 46, 8, 46, 4, 41, 18, 18, 18, 8, 15, 8), cut(poly(20, 24, 28, 24, 32, 30, 16, 30))],
    # two fighters leaving
    'ability_launchBays': [poly(15, 2, 28, 28, 15, 22, 2, 28), poly(34, 18, 47, 44, 34, 38, 21, 44)],
    # an eye between two prongs
    'ability_familiar': [poly(3, 46, 3, 15, 14, 1, 14, 15, 9.5, 21, 9.5, 39.5, 38.5, 39.5, 38.5, 21, 34, 15, 34, 1, 45, 15, 45, 46),
                         disc(24, 24, 11), cut(disc(24, 24, 7)), disc(24, 24, 3.5)],
    # a crow, over what it found
    'ability_carrionDrones': [poly(0, 12, 14, 5, 24, 16, 34, 5, 48, 12, 36, 17, 29, 26, 24, 34, 19, 26, 12, 17), poly(6, 46, 17, 36, 24, 41, 31, 36, 42, 46)],
    # a horned head, over the edge it sits on
    'ability_grotesques': [poly(3, 1, 13, 9, 18, 5, 30, 5, 35, 9, 45, 1, 41, 19, 34, 33, 14, 33, 7, 19), cut(poly(13, 16, 21, 20, 14, 24)), cut(poly(35, 16, 27, 20, 34, 24)),
                           poly(2, 38, 46, 38, 46, 46, 2, 46)],
    # a bell, singing
    'ability_choir': [poly(18, 3, 30, 3, 34, 24, 40, 33, 8, 33, 14, 24), disc(24, 40, 5), arc(24, 18, 21, 5, 60, 60), arc(24, 18, 21, 5, 240, 60)],
    # a lantern
    'ability_lanterns': [arc(24, 11, 10, 4, 270, 180), poly(12, 11, 36, 11, 40, 18, 8, 18), poly(9, 21, 39, 21, 36, 40, 12, 40), cut(flame(24, 30.5, 16)), poly(9, 42.5, 39, 42.5, 39, 47, 9, 47)],
    # a casket on its handles
    'ability_pallbearers': [poly(17, 2, 31, 2, 37, 15, 31, 46, 17, 46, 11, 15), cut(flame(24, 21, 21)), poly(2, 12, 7, 12, 7, 38, 2, 38), poly(41, 12, 46, 12, 46, 38, 41, 38)],
    # a pick
    'ability_pickers': [path('M2 20C11 3 37 3 46 20C36 12 30 12 28 12h-8C18 12 12 12 2 20z'), poly(20.5, 15, 27.5, 15, 27.5, 46, 20.5, 46)],
    # a net on a pole
    'ability_gleaners': [disc(30, 18, 17), *(cut(poly(x, y, x + 7, y, x + 7, y + 7, x, y + 7)) for x in (21, 32) for y in (9, 20)), poly(15, 27, 21, 33, 8, 46, 2, 40)],
    # a spade
    'ability_gravediggers': [poly(13, 1, 35, 1, 35, 8, 27.5, 8, 27.5, 21, 38, 21, 38, 35, 24, 47, 10, 35, 10, 21, 20.5, 21, 20.5, 8, 13, 8)],
    # a drop, washed
    'ability_riftRefine': [path('M24 10c3 6 9 11 9 18 0 5-4 9-9 9c-5 0-9-4-9-9c0-7 6-12 9-18z'), arc(24, 24, 22, 5.5, 25, 130), arc(24, 24, 22, 5.5, 205, 130)],
    # a gun with its legs down
    'ability_siegeAnchors': [poly(20, 1, 28, 1, 28, 18, 34, 18, 34, 27, 14, 27, 14, 18, 20, 18), poly(12, 30, 19, 30, 11, 46, 2, 46), poly(36, 30, 29, 30, 37, 46, 46, 46), poly(21, 30, 27, 30, 27, 46, 21, 46)],
    # a serpent with its tail in its mouth
    'ability_closedRing': [arc(24, 26, 20, 7.5, 22, 300), poly(17, -1, 36, 7, 20, 20, 23, 10)],
    # a sun over a sail
    'ability_pressSunlight': [arc(24, 27, 13, 13, -90, 180), *(line(5, 24 + 16 * math.sin(a), 27 - 16 * math.cos(a), 24 + 24 * math.sin(a), 27 - 24 * math.cos(a)) for a in (-1.25, -0.63, 0, 0.63, 1.25)),
                              poly(2, 31, 46, 31, 36, 45, 12, 45)],
    # an open mouth, and the sound of it
    'ability_wail': [path('M24 7c6 0 8 8 8 17c0 9-2 17-8 17c-6 0-8-8-8-17c0-9 2-17 8-17z'), arc(24, 24, 22, 5.5, 48, 84), arc(24, 24, 22, 5.5, 228, 84)],
    # a flame on wings
    'ability_mend': [poly(24, 31, 1, 5, 3, 24, 11, 36, 24, 41, 37, 36, 45, 24, 47, 5), cut(flame(24, 24, 45)), flame(24, 24, 33)],
    # ore in, something better out
    'ability_onboardRefine': [HEX, cut(poly(20, 10, 28, 10, 28, 24, 35, 24, 24, 37, 13, 24, 20, 24))],
}


def draw(shapes):
    """A mark as an alpha mask, SIZE square."""
    n = SIZE * SS
    k = n / GRID
    out = Image.new('1', (n, n))
    for shape in shapes:
        taken = isinstance(shape, tuple)
        mask = Image.new('1', (n, n))
        for outline in shape[1] if taken else shape:
            one = Image.new('1', (n, n))
            ImageDraw.Draw(one).polygon([(x * k, y * k) for x, y in outline], fill=1)
            mask = ImageChops.logical_xor(mask, one)
        out = ImageChops.logical_and(out, ImageChops.invert(mask)) if taken else ImageChops.logical_or(out, mask)
    return out.convert('L').resize((SIZE, SIZE), Image.Resampling.BOX)


def files():
    """Path under res/tex2d/ui/ -> shapes, for every mark."""
    return {**{f'weapon_{k}.png': v for k, v in WEAPONS.items()}, **{f'mark/{k}.png': v for k, v in MARKS.items()}}


def sheet(masks, out):
    """Every mark on a dial, large and at the size it is in the game."""
    cols, w, h = 10, 130, 150
    im = Image.new('RGB', (cols * w, (len(masks) + cols - 1) // cols * h), (12, 18, 26))
    d = ImageDraw.Draw(im)
    for i, (name, mask) in enumerate(masks.items()):
        x, y = i % cols * w, i // cols * h
        for cx, cy, r, s in ((x + 42, y + 48, 38, 48), (x + 105, y + 48, 19, 24)):
            d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(8, 10, 13), outline=(230, 235, 240), width=max(2, r // 14))
            m = mask.resize((s, s), Image.Resampling.LANCZOS)
            im.paste((230, 235, 240), (cx - s // 2, cy - s // 2), m)
        d.text((x + 4, y + 98), name[:-4].split('/')[-1].replace('ability_', ''), fill=(150, 165, 180))
    im.save(out)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--sheet', help='write every mark on a dial here')
    a = ap.parse_args()
    os.makedirs(os.path.join(OUT, 'mark'), exist_ok=True)
    masks = {name: draw(shapes) for name, shapes in files().items()}
    for name, mask in masks.items():
        im = Image.new('RGBA', mask.size, (255, 255, 255, 0))
        im.putalpha(mask)
        im.save(os.path.join(OUT, name), optimize=True)
    print(f'wrote {len(masks)} marks')
    if a.sheet:
        sheet(masks, a.sheet)


if __name__ == '__main__':
    main()
