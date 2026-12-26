"""The loading screen's soft shapes (res/tex2d/ui/loading/*.png): white masks whose
alpha is the shape, tinted where they are drawn (script/UI/LoadingScreen.lua).

    glow         alpha falling evenly from the middle to nothing at the edge
    disc, ring   a crisp disc, and a thin ring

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


def main():
    os.makedirs(OUT, exist_ok=True)
    x, y, r = grid(256)
    save('glow', 1 - r)
    x, y, r = grid(128)
    save('disc', (r <= 1).astype(float))
    save('ring', ((r <= 1) & (r >= 0.84)).astype(float))


if __name__ == '__main__':
    main()
