"""Renders the place icons from poi-icons.svg into textures PoiIcons tints.

Each icon is a group on a 24 x 24 grid, one every 32 units along the row, in the order of ICONS. Unlike the
map icons they are not cropped to their shapes: the whole grid square is drawn, so every icon keeps its size
and centre. Written to res/tex2d/poi-icon/<name>.png, 128 x 128 with the grid's 24 units over 120 pixels,
white with the shape in the alpha channel.

Run from the repository root: python -I tools/ui-icons/make_poi_icons.py   (needs numpy and Pillow)
"""
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import svgshapes  # noqa: E402
from make_map_icons import fill_coverage, stroke_coverage, save, shapes_for, SS  # noqa: E402

SVG = os.path.join(HERE, 'poi-icons.svg')
OUT = os.path.join(HERE, '..', '..', 'res', 'tex2d', 'poi-icon')

SIZE, GRID, STEP, FILL = 128, 24, 32, 120

ICONS = ['star', 'planet', 'moon', 'station', 'gate', 'belt', 'asteroid', 'ship', 'anomaly', 'gas',
         'radiation', 'salvage', 'cache', 'signal']


def render(shapes, index):
    n = SIZE * SS
    scale = FILL * SS / GRID
    ox, oy = (n - FILL * SS) / 2 - index * STEP * scale, (n - FILL * SS) / 2
    alpha = np.zeros((n, n), dtype=np.float32)
    for s in shapes:
        subs = [([(x * scale + ox, y * scale + oy) for x, y in p], c) for p, c in s['subpaths']]
        cover = np.zeros((n, n), dtype=np.float32)
        if s['fill'] != 'none':
            cover = fill_coverage(subs, s['fill_rule'], n) * s['fill_opacity']
        if s['stroke'] != 'none':
            cover = np.maximum(cover, stroke_coverage(subs, s['stroke_width'] * scale, n))
        alpha = alpha + cover * s['opacity'] * (1 - alpha)
    return alpha.reshape(SIZE, SS, SIZE, SS).mean(axis=(1, 3))


def main():
    _, shapes = svgshapes.read(SVG)
    os.makedirs(OUT, exist_ok=True)
    for i, name in enumerate(ICONS):
        save(render(shapes_for(shapes, [name]), i), os.path.join(OUT, f'{name}.png'))
        print(name)


if __name__ == '__main__':
    main()
