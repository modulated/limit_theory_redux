"""Item icons, rendered: every item in res/data/items.toml as a small lit 3D object,
packed into a single texture atlas (res/tex2d/item/atlas.png) with a Lua UV
manifest (script/UI/HmGui/Views/Gameplay/ItemIconAtlas.lua) for station lists,
badges and info panes. Standalone per-item PNGs (res/tex2d/item/<id>.png) can
optionally be emitted with --standalone.

Each item is a parametric model (tools/art/item_render/models.py) picked and
coloured by tools/art/item_render/catalogue.py from the item's name, group and,
for equipment, its entry in modules.toml (weapon or tool, main stat, gear line,
Mk II). A small ray marcher (item_render/rt.py) lights them in one studio rig,
with reflections, soft shadows and glow, on a transparent ground, and
item_render/palette.py gives them all one palette.

An item that shares another's picture (ITEM_ICON_ALIASES in StationFrame.lua) is
skipped; the run stops if the two no longer have the same model.

Needs numpy and Pillow. Run from the repo root:

    python3 tools/art/item_renders.py               render and pack atlas
    python3 tools/art/item_renders.py --pack-only   repack atlas from existing PNGs
    python3 tools/art/item_renders.py --standalone  also write per-item PNGs
    python3 tools/art/item_renders.py 6 243 Diamond only render these (ids or names)
    python3 tools/art/item_renders.py --sheet out.png   also a contact sheet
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
FRAME = os.path.join(ROOT, 'script/UI/HmGui/Views/Gameplay/StationFrame.lua')
SIZE, SS = 128, 2
GUTTER = 1


def load():
    items = tomllib.load(open(os.path.join(ROOT, 'res/data/items.toml'), 'rb'))['item']
    mods = {m['item']: m for m in tomllib.load(open(os.path.join(ROOT, 'res/data/modules.toml'), 'rb'))['module']}
    return items, mods


def parse_aliases():
    """Parse ITEM_ICON_ALIASES from StationFrame.lua."""
    with open(FRAME, encoding='utf-8') as f:
        table = re.search(r'ITEM_ICON_ALIASES = \{(.*?)\n\}', f.read(), re.S).group(1)
    return {int(a): int(b) for a, b in re.findall(r'\[(\d+)\] = (\d+)', table)}


def aliases(items, mods):
    """Item id -> the id whose picture it uses, checked to be the same model."""
    import catalogue
    pairs = parse_aliases()
    looks = {it['id']: catalogue.assign(it, mods.get(it['name']))[0] for it in items}
    wrong = [f'{a} -> {b}' for a, b in pairs.items() if looks[a] != looks[b]]
    if wrong:
        sys.exit('ITEM_ICON_ALIASES (StationFrame.lua) joins items with different models: ' + ', '.join(wrong))
    return pairs


def job(args):
    item, mod, out_dir = args
    import catalogue
    import models
    import palette
    from rt import render
    model, kw = catalogue.assign(item, mod)
    t0 = time.time()
    s = palette.apply(getattr(models, model)(catalogue.seed_of(item['name']), **kw), model)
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


def sheet(items, path, src_dir=OUT):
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


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('only', nargs='*', help='item ids or names')
    ap.add_argument('--sheet', help='write a contact sheet of every item here')
    ap.add_argument('--standalone', action='store_true', help='also write standalone res/tex2d/item/<id>.png files')
    ap.add_argument('--pack-only', action='store_true', help='pack existing PNGs into the atlas without rendering')
    ap.add_argument('--gutter', type=int, default=GUTTER, help='edge-clamped gutter pixels around each tile')
    ap.add_argument('--jobs', type=int, default=os.cpu_count())
    a = ap.parse_args()
    items, mods = load()
    shared = parse_aliases() if a.pack_only else aliases(items, mods)
    items = [it for it in items if it['id'] not in shared]
    os.makedirs(OUT, exist_ok=True)

    if a.pack_only:
        pack_atlas(items, OUT, gutter=a.gutter)
        if a.sheet:
            sheet(items, a.sheet, src_dir=OUT)
        return

    pick = [it for it in items if not a.only or str(it['id']) in a.only or it['name'] in a.only]
    write_standalone = a.standalone or bool(a.only)
    if write_standalone:
        render_dir = OUT
        with Pool(a.jobs) as pool:
            for iid, name, model, dt in pool.imap_unordered(
                job, [(it, mods.get(it['name']), render_dir) for it in pick]
            ):
                print(f'{iid:4d} {name:34s} {model:12s} {dt:5.1f}s', flush=True)
        pack_atlas(items, render_dir, gutter=a.gutter)
        if a.sheet:
            sheet(items, a.sheet, src_dir=render_dir)
    else:
        with tempfile.TemporaryDirectory(prefix='item_renders_') as tmp_dir:
            with Pool(a.jobs) as pool:
                for iid, name, model, dt in pool.imap_unordered(
                    job, [(it, mods.get(it['name']), tmp_dir) for it in pick]
                ):
                    print(f'{iid:4d} {name:34s} {model:12s} {dt:5.1f}s', flush=True)
            pack_atlas(items, tmp_dir, gutter=a.gutter)
            if a.sheet:
                sheet(items, a.sheet, src_dir=tmp_dir)


if __name__ == '__main__':
    main()
