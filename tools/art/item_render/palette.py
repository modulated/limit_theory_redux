"""The look every item shares: slate, cold iron and old brass, lit by one pale
flame. `grade` takes a model's own material and returns it in that palette.

`keep` (0 to 1) is how much of the item's own colour is left. Goods told apart
by colour (gases, ores, metals) keep about half of theirs; fittings, told apart
by shape, keep less."""
import numpy as np

COLD = np.array([0.72, 0.86, 1.0])    # what plain metal and paint lean to
BRASS = np.array([0.60, 0.42, 0.20])  # what yellow and red metal leans to
FIRE = np.array([1.0, 0.90, 0.74])    # the one light

KEEP = 0.32  # fittings
GOODS = 0.55
KEEP_BY_MODEL = {
    # told apart by colour
    **dict.fromkeys(('ore', 'ingots', 'containment', 'tank', 'barrel', 'cell', 'cluster', 'gem', 'vials', 'organic',
                     'chunks', 'sheets', 'roll', 'spore', 'crate', 'board', 'wafer', 'coin', 'lattice'), GOODS),
    'hull': 0.5,
    # drawn in this palette to begin with
    **dict.fromkeys(('bell', 'censer', 'coal', 'slabs', 'lantern', 'torpedo', 'pearl',
                     'grip', 'runed', 'impeller', 'winged'), 0.12),
    'candles': 0.45, 'crown': 0.12, 'writ': 0.8, 'ledger': 0.6, 'eye': 0.4, 'spindle': 0.6, 'cased_lattice': 0.4, 'slag': 0.6,
}


def keep_of(model):
    return KEEP_BY_MODEL.get(model, KEEP)


def grade(material, keep):
    """`material` (a function, or a plain dict of properties) in the palette."""
    def graded(p, n, v):
        q = dict(material(p, n, v) if callable(material) else material)
        if q.get('glass'):
            tint = np.array(q.get('tint', (1, 1, 1)), float)
            q['tint'] = tuple(tint * (0.5 + 0.5 * keep) + 0.35 * (1 - keep))
            return q
        own = np.broadcast_to(np.asarray(q.get('albedo', (0.5, 0.5, 0.5)), float), p.shape)
        light = own @ np.array([0.3, 0.6, 0.1])
        metal = np.broadcast_to(np.asarray(q.get('metal', 0.0), float), light.shape)
        warm = (own[:, 0] > own[:, 2] * 1.7) & (metal > 0.5)
        cold = COLD * (0.10 + 0.50 * light)[:, None]
        brass = BRASS * (0.35 + 0.9 * light)[:, None]
        q['albedo'] = np.where(warm[:, None], brass, cold) * (1 - keep) + own * keep
        q['rough'] = np.clip(np.asarray(q.get('rough', 0.5)) * 0.8, 0.1, 1)
        if q.get('emit') is not None:
            e = np.broadcast_to(np.asarray(q['emit'], float), p.shape)
            q['emit'] = e.max(-1)[:, None] * FIRE * (1 - keep) + e * keep
        return q
    return graded


def apply(scene, model):
    keep = keep_of(model)
    scene.mats = {i: grade(m, keep) for i, m in scene.mats.items()}
    scene.glow *= 0.8
    return scene
