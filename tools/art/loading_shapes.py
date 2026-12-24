"""The loading screen's soft shapes (res/tex2d/ui/loading/*.png): white masks whose
alpha is the shape, tinted where they are drawn (script/UI/LoadingScreen.lua).

    glow         alpha falling evenly from the middle to nothing at the edge
    disc, ring   a crisp disc, and a thin ring
    planet-lit   the lit part of a planet lit from the upper left, drawn over
                 a disc of its dark colour
    star-corona, star-core   the star's two layers, corona first

Needs numpy and Pillow. Run from the repo root: python3 tools/art/loading_shapes.py
"""
import os

import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'res', 'tex2d', 'ui', 'loading')
SS = 4


def grid(size):
    """x, y and distance from the middle of each sample, -1..1 across the picture."""
    n = size * SS
    v = (np.arange(n) + 0.5) / n * 2 - 1
    x, y = np.meshgrid(v, v)
    return x, y, np.hypot(x, y)


def save(name, alpha):
    n = alpha.shape[0] // SS
    a = np.clip(alpha, 0, 1).reshape(n, SS, n, SS).mean(axis=(1, 3))
    out = np.full((n, n, 4), 255, np.uint8)
    out[..., 3] = (a * 255 + 0.5).astype(np.uint8)
    Image.fromarray(out, 'RGBA').save(os.path.join(OUT, name + '.png'), optimize=True)


def planet_lit(x, y, r):
    """1 at the highlight to 0 at the far limb: a gradient between the circle
    (-0.45, -0.45) of radius 0.1 and the planet's own, (0, 0) of radius 1."""
    fx, fy, r0 = -0.45, -0.45, 0.1
    dx, dy, dr = -fx, -fy, 1 - r0
    px, py = x - fx, y - fy
    a = dx * dx + dy * dy - dr * dr
    b = px * dx + py * dy + r0 * dr
    c = px * px + py * py - r0 * r0
    t = (b - np.sqrt(np.maximum(0, b * b - a * c))) / a
    return np.where(r <= 1, 1 - np.clip(t, 0, 1), 0)


def star(r):
    """The star's gradient split over two tints, the corona's and the core's."""
    stops = [0, 0.18, 0.45, 1]
    alpha = np.interp(r, stops, [1, 0.85, 0.22, 0])
    white = np.interp(r, stops, [1, 0.56, 0.12, 0])  # how far the colour is toward the core's
    core = alpha * white
    corona = np.where(core < 1, (alpha - core) / np.maximum(1 - core, 1e-6), 0)
    return corona, core


def main():
    os.makedirs(OUT, exist_ok=True)
    x, y, r = grid(256)
    save('glow', 1 - r)
    corona, core = star(r)
    save('star-corona', corona)
    save('star-core', core)
    x, y, r = grid(128)
    save('disc', (r <= 1).astype(float))
    save('planet-lit', planet_lit(x, y, r))
    save('ring', ((r <= 1) & (r >= 0.84)).astype(float))


if __name__ == '__main__':
    main()
