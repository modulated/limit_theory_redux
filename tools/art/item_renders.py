"""Item icons, rendered: every item in res/data/items.toml as a small lit 3D object,
packed into a single texture atlas (res/tex2d/item/atlas.png) with a Lua UV
manifest (script/UI/HmGui/Views/Gameplay/ItemIconAtlas.lua) for station lists,
badges and info panes. Optional standalone per-item PNGs (<id>.png) can be
emitted to an explicit directory outside res/tex2d/item/ with --standalone DIR.

Each item is a parametric model (tools/art/item_render/models.py) picked and
coloured by tools/art/item_render/catalogue.py from the item's name, group and,
for equipment, its entry in modules.toml (weapon or tool, main stat, gear line,
whether it is anointed). A small ray marcher (item_render/rt.py) lights them in one studio rig,
with reflections, soft shadows and glow, on a transparent ground, and
item_render/palette.py gives them all one palette.

Needs numpy and Pillow. Run from the repo root:

    python3 tools/art/item_renders.py                      render and pack atlas
    python3 tools/art/item_renders.py 6 243 Diamond        re-render only these and repack atlas
    python3 tools/art/item_renders.py --standalone DIR     also write per-item PNGs into DIR
    python3 tools/art/item_renders.py --pack-only DIR      repack atlas from PNGs in DIR
    python3 tools/art/item_renders.py --sheet out.png      also write a contact sheet
"""
import argparse
import math
import os
import re
import sys
import tempfile
import time
import tomllib
from multiprocessing import Pool

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, 'item_render'))
ROOT = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(ROOT, 'res', 'tex2d', 'item')
ATLAS_PATH = os.path.join(OUT, 'atlas.png')
MANIFEST_PATH = os.path.join(ROOT, 'script/UI/HmGui/Views/Gameplay/ItemIconAtlas.lua')
SIZE, SS = 128, 2
GUTTER = 1


def load():
    items = tomllib.load(open(os.path.join(ROOT, 'res/data/items.toml'), 'rb'))['item']
    mods = {m['item']: m for m in tomllib.load(open(os.path.join(ROOT, 'res/data/modules.toml'), 'rb'))['module']}
    return items, mods


def job(args):
    item, mod, out_dir = args
    import catalogue
    import models
    import palette
    from rt import render
    model, kw = catalogue.assign(item, mod)
    t0 = time.time()
    s = palette.apply(getattr(models, model)(catalogue.seed_of(item['name']), **kw), model)
    if item['name'].endswith(catalogue.ANOINTED):
        s = models.anointed(s)
    render(s, size=SIZE, ss=SS, name=os.path.join(out_dir, f"{item['id']}.png"))
    return item['id'], item['name'], model, time.time() - t0


def _paste_with_gutter(atlas, tile, x0, y0, gutter):
    """Paste `tile` at `(x0, y0)` and extrude its edges into a `gutter`-px border."""
    w, h = tile.size
    atlas.paste(tile, (x0, y0))
    if gutter <= 0:
        return
    top = tile.crop((0, 0, w, 1))
    bot = tile.crop((0, h - 1, w, h))
    left = tile.crop((0, 0, 1, h))
    right = tile.crop((w - 1, 0, w, h))
    tl = tile.crop((0, 0, 1, 1))
    tr = tile.crop((w - 1, 0, w, 1))
    bl = tile.crop((0, h - 1, 1, h))
    br = tile.crop((w - 1, h - 1, w, h))
    for g in range(1, gutter + 1):
        atlas.paste(top, (x0, y0 - g))
        atlas.paste(bot, (x0, y0 + h - 1 + g))
        atlas.paste(left, (x0 - g, y0))
        atlas.paste(right, (x0 + w - 1 + g, y0))
        for gy in range(1, gutter + 1):
            atlas.paste(tl, (x0 - g, y0 - gy))
            atlas.paste(tr, (x0 + w - 1 + g, y0 - gy))
            atlas.paste(bl, (x0 - g, y0 + h - 1 + gy))
            atlas.paste(br, (x0 + w - 1 + g, y0 + h - 1 + gy))


_MANIFEST_INT_RE = re.compile(r'^\s*(width|height|tileSize|padding)\s*=\s*(\d+)\s*,?\s*$', re.MULTILINE)
_MANIFEST_UV_RE = re.compile(
    r'\[\s*(\d+)\s*\]\s*=\s*\{\s*'
    r'([0-9.eE+-]+)\s*,\s*([0-9.eE+-]+)\s*,\s*([0-9.eE+-]+)\s*,\s*([0-9.eE+-]+)\s*'
    r'\}'
)


def parse_manifest(manifest_path=MANIFEST_PATH):
    """Parse atlas metadata (`width`, `height`, `tileSize`, `padding`, `uvs`)
    from `ItemIconAtlas.lua`."""
    if not os.path.exists(manifest_path):
        sys.exit(f'Item icon atlas manifest not found: {manifest_path}')
    with open(manifest_path, encoding='utf-8') as f:
        text = f.read()

    meta = {m.group(1): int(m.group(2)) for m in _MANIFEST_INT_RE.finditer(text)}
    missing_fields = [k for k in ('width', 'height', 'tileSize', 'padding') if k not in meta]
    if missing_fields:
        sys.exit(f'Manifest {manifest_path} is missing required field(s): {", ".join(missing_fields)}')

    uvs = {}
    for m in _MANIFEST_UV_RE.finditer(text):
        iid = int(m.group(1))
        uvs[iid] = (float(m.group(2)), float(m.group(3)), float(m.group(4)), float(m.group(5)))
    if not uvs:
        sys.exit(f'No UV entries found in manifest: {manifest_path}')

    return meta['width'], meta['height'], meta['tileSize'], meta['padding'], uvs


def extract_atlas_tiles(dst_dir, atlas_path=ATLAS_PATH, manifest_path=MANIFEST_PATH, skip_ids=None):
    """Losslessly extract unchanged item tiles from `atlas_path` into `dst_dir`
    using exact pixel bounds derived from `ItemIconAtlas.lua`."""
    from PIL import Image

    if not os.path.exists(atlas_path):
        sys.exit(f'Item icon atlas not found: {atlas_path}')

    width, height, tile_size, padding, uvs = parse_manifest(manifest_path)
    if width <= 0 or height <= 0 or tile_size <= 0 or padding < 0:
        sys.exit(
            f'Invalid atlas metadata in {manifest_path}: '
            f'width={width}, height={height}, tileSize={tile_size}, padding={padding}'
        )

    skip = set(skip_ids or ())
    os.makedirs(dst_dir, exist_ok=True)
    extracted = 0
    with Image.open(atlas_path) as im:
        atlas = im.convert('RGBA')
        if atlas.size != (width, height):
            sys.exit(
                f'Atlas size mismatch: {atlas_path} is {atlas.size[0]}x{atlas.size[1]} '
                f'but {manifest_path} declares {width}x{height}'
            )
        for iid, (u0, v0, u1, v1) in sorted(uvs.items()):
            if iid in skip:
                continue
            x0 = round(u0 * width)
            y0 = round(v0 * height)
            x1 = round(u1 * width)
            y1 = round(v1 * height)
            if (x1 - x0) != tile_size or (y1 - y0) != tile_size:
                sys.exit(
                    f'Unexpected tile bounds for item {iid} in {manifest_path}: '
                    f'({x0}, {y0}, {x1}, {y1}) does not match tileSize={tile_size}'
                )
            if x0 < 0 or y0 < 0 or x1 > width or y1 > height:
                sys.exit(
                    f'Out-of-bounds tile for item {iid} in {manifest_path}: '
                    f'({x0}, {y0}, {x1}, {y1}) outside {width}x{height}'
                )
            tile = atlas.crop((x0, y0, x1, y1))
            tile.save(os.path.join(dst_dir, f'{iid}.png'))
            extracted += 1
    return extracted


def _validate_external_dir(path, flag):
    """Ensure an optional standalone/pack-only directory is outside `res/tex2d/item/`."""
    resolved = os.path.realpath(path)
    out_real = os.path.realpath(OUT)
    try:
        inside = os.path.commonpath([resolved, out_real]) == out_real
    except ValueError:
        inside = False
    if inside:
        sys.exit(f'{flag} directory must be outside {os.path.relpath(OUT, ROOT)}: {path}')
    return resolved


def pack_atlas(items, src_dir, atlas_path=ATLAS_PATH, manifest_path=MANIFEST_PATH, gutter=GUTTER):
    """Pack rendered item PNGs into a single RGBA atlas with edge-clamped gutters
    and emit the Lua UV manifest."""
    from PIL import Image

    entries = []
    for it in sorted(items, key=lambda x: x['id']):
        p = os.path.join(src_dir, f"{it['id']}.png")
        if os.path.exists(p):
            entries.append((it['id'], p))
    if not entries:
        sys.exit(f'No item PNGs found in {src_dir} to pack into atlas.')

    count = len(entries)
    cols = math.ceil(math.sqrt(count))
    rows = (count + cols - 1) // cols
    cell = SIZE + 2 * gutter
    width = cols * cell
    height = rows * cell

    atlas = Image.new('RGBA', (width, height), (0, 0, 0, 0))
    uvs = {}
    for idx, (iid, path) in enumerate(entries):
        col = idx % cols
        row = idx // cols
        x0 = col * cell + gutter
        y0 = row * cell + gutter
        with Image.open(path) as im:
            tile = im.convert('RGBA')
            if tile.size != (SIZE, SIZE):
                tile = tile.resize((SIZE, SIZE), Image.LANCZOS)
            _paste_with_gutter(atlas, tile, x0, y0, gutter)
        uvs[iid] = (x0 / width, y0 / height, (x0 + SIZE) / width, (y0 + SIZE) / height)

    os.makedirs(os.path.dirname(atlas_path), exist_ok=True)
    atlas.save(atlas_path, optimize=True)

    lines = [
        '-- AUTO GENERATED by tools/art/item_renders.py. Do not edit by hand.',
        '',
        '---@class (exact) ItemIconAtlas',
        '---@field texture string',
        '---@field width integer',
        '---@field height integer',
        '---@field tileSize integer',
        '---@field padding integer',
        '---@field uvs table<integer, number[]>',
        'local ItemIconAtlas = {',
        '    texture = "item/atlas",',
        f'    width = {width},',
        f'    height = {height},',
        f'    tileSize = {SIZE},',
        f'    padding = {gutter},',
        '    uvs = {',
    ]
    for iid in sorted(uvs):
        u0, v0, u1, v1 = uvs[iid]
        lines.append(f'        [{iid}] = {{ {u0:.8f}, {v0:.8f}, {u1:.8f}, {v1:.8f} }},')
    lines.extend([
        '    },',
        '}',
        '',
        'return ItemIconAtlas',
        '',
    ])
    os.makedirs(os.path.dirname(manifest_path), exist_ok=True)
    with open(manifest_path, 'w', encoding='utf-8', newline='\n') as f:
        f.write('\n'.join(lines))

    print(
        f'Packed {count} icons into {os.path.relpath(atlas_path, ROOT)} '
        f'({width}x{height}, {cols}x{rows} grid, {gutter}px gutter) '
        f'and wrote {os.path.relpath(manifest_path, ROOT)}',
        flush=True,
    )


def sheet(items, path, src_dir):
    from PIL import Image, ImageDraw
    cols = 16
    rows = (len(items) + cols - 1) // cols
    s = 96
    im = Image.new('RGBA', (cols * s, rows * (s + 12)), (18, 24, 33, 255))
    d = ImageDraw.Draw(im)
    for i, it in enumerate(items):
        x, y = (i % cols) * s, (i // cols) * (s + 12)
        p = os.path.join(src_dir, f"{it['id']}.png")
        if os.path.exists(p):
            im.alpha_composite(Image.open(p).resize((s, s), Image.LANCZOS), (x, y))
        d.text((x + 3, y + s), it['name'][:16], fill=(150, 165, 180, 255))
    im.save(path)


def _render_and_pack(items, mods, pick, work_dir, jobs, gutter, sheet_path, is_partial):
    if is_partial:
        skip_ids = {it['id'] for it in pick}
        extracted = extract_atlas_tiles(work_dir, skip_ids=skip_ids)
        print(f'Extracted {extracted} unchanged tiles from {os.path.relpath(ATLAS_PATH, ROOT)}', flush=True)
    with Pool(jobs) as pool:
        for iid, name, model, dt in pool.imap_unordered(
            job, [(it, mods.get(it['name']), work_dir) for it in pick]
        ):
            print(f'{iid:4d} {name:34s} {model:12s} {dt:5.1f}s', flush=True)
    pack_atlas(items, work_dir, gutter=gutter)
    if sheet_path:
        sheet(items, sheet_path, src_dir=work_dir)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('only', nargs='*', help='item ids or names (re-renders only these and repacks existing atlas)')
    ap.add_argument('--sheet', help='write a contact sheet of every item here')
    ap.add_argument(
        '--standalone',
        metavar='DIR',
        help='also write standalone <id>.png files into DIR (must be outside res/tex2d/item/)',
    )
    ap.add_argument(
        '--pack-only',
        metavar='DIR',
        help='pack existing <id>.png files from DIR into the atlas without rendering (must be outside res/tex2d/item/)',
    )
    ap.add_argument('--gutter', type=int, default=GUTTER, help='edge-clamped gutter pixels around each tile')
    ap.add_argument('--jobs', type=int, default=os.cpu_count())
    a = ap.parse_args()
    items, mods = load()
    os.makedirs(OUT, exist_ok=True)

    if a.pack_only:
        src_dir = _validate_external_dir(a.pack_only, '--pack-only')
        pack_atlas(items, src_dir, gutter=a.gutter)
        if a.sheet:
            sheet(items, a.sheet, src_dir=src_dir)
        return

    pick = [it for it in items if not a.only or str(it['id']) in a.only or it['name'] in a.only]
    if a.only and not pick:
        sys.exit(f'No items matched: {", ".join(a.only)}')

    if a.standalone:
        standalone_dir = _validate_external_dir(a.standalone, '--standalone')
        os.makedirs(standalone_dir, exist_ok=True)
        _render_and_pack(items, mods, pick, standalone_dir, a.jobs, a.gutter, a.sheet, bool(a.only))
    else:
        with tempfile.TemporaryDirectory(prefix='item_renders_') as tmp_dir:
            _render_and_pack(items, mods, pick, tmp_dir, a.jobs, a.gutter, a.sheet, bool(a.only))


if __name__ == '__main__':
    main()
