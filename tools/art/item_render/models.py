"""Parametric item models: each builds a Scene (signed distance parts and their
materials) from a few parameters, so one model serves many items (every ore, every
ingot, every turret) and a seed varies the details."""
import numpy as np
from rt import (Scene, box, cyl, fbm, norm, planes, rot, smin, sphere, torus, vnoise, xf)
from materials import c, clear, crystal, glow, metal, paint, rock

STEEL = (0.62, 0.64, 0.68)
GUNMETAL = (0.2, 0.21, 0.23)
BRASS = (0.95, 0.72, 0.38)
GOLD = (1.0, 0.78, 0.36)
COPPER = (0.95, 0.55, 0.36)


def scene(parts, cam=(0, 0.9, 3.4), glow_=1.0, overlay=None):
    """parts: [(sdf, material)]; parts sharing one material object share an id."""
    mats, ids, out = {}, {}, []
    for fn, m in parts:
        k = id(m)
        if k not in ids:
            ids[k] = len(ids)
            mats[ids[k]] = m
        out.append((fn, ids[k]))
    s = Scene(out, mats, cam=cam, target=(0, 0, 0), fov=32, glow=glow_)
    if overlay is not None:
        s.overlay = overlay
    return s


def union(*fs):
    def f(P):
        d = fs[0](P)
        for g in fs[1:]:
            d = np.minimum(d, g(P))
        return d
    return f


def along_x(Q):
    """Points turned so a y-axis primitive lies along x."""
    return Q @ rot('z', 90)


def along_z(Q):
    return Q @ rot('x', 90)


def rng(seed):
    return np.random.default_rng(seed)

# ======================================================================== raw materials


def ore(seed, matrix=(0.05, 0.045, 0.04), crystal_col=(0.36, 0.2, 0.08), habit='rhomb', metal_=0.6,
        emit=None, spots=(0.1, 0.04, 0.015), n=5):
    """A lump of host rock with crystals growing from its top."""
    R = rng(seed)
    Rm = rot('y', R.uniform(0, 360)) @ rot('x', R.uniform(-10, 10))
    base_n = [(0, 1, 0.15), (0.9, 0.5, 0.2), (-0.8, 0.6, 0.4), (0.3, 0.4, -1), (-0.2, 0.5, 1), (0.6, -1, 0.3),
              (-0.5, -1, -0.4), (1, 0, -0.6), (-1, 0, -0.3)]
    mn = [tuple(np.array(n) + R.normal(scale=0.15, size=3)) for n in base_n]
    md = [0.24] + list(R.uniform(0.5, 0.62, 8))

    def matrix_f(P):
        Q = xf(P, Rm, (0, -0.5, 0))
        return planes(Q * c(1, 1.3, 1), mn, md) / 1.3 - 0.03 * fbm(Q * 6, 2)

    def shape(Q):
        if habit == 'cube':
            return box(Q, (0.5, 0.5, 0.5), 0.02)
        if habit == 'prism':
            ns = [(np.cos(a), 0, np.sin(a)) for a in np.radians(np.arange(6) * 60)]
            ns += [(np.cos(a), 0.9, np.sin(a)) for a in np.radians(np.arange(6) * 60 + 30)]
            return planes(Q * c(1, 0.45, 1), ns + [(0, -1, 0)], [0.35] * 6 + [0.75] * 6 + [1.0]) * 0.8
        if habit == 'nugget':
            return sphere(Q * c(1, 1.3, 1), 0.5) / 1.3 - 0.08 * fbm(Q * 3 + 7, 3)
        ns = [(1, 0.35, 0), (-1, 0.35, 0), (0.5, 0.35, 0.87), (-0.5, 0.35, -0.87), (0.5, -0.35, -0.87), (-0.5, -0.35, 0.87)]
        return planes(Q * c(1, 1.25, 1), ns, [0.55] * 6) * 0.8

    spots_ = [((0.0, -0.1, 0.05), 0.5)]
    for _ in range(n - 1):
        a = R.uniform(0, 2 * np.pi)
        r = R.uniform(0.22, 0.42)
        spots_.append(((r * np.cos(a), R.uniform(-0.3, -0.2), r * np.sin(a)), R.uniform(0.24, 0.36)))
    Ms = [rot('x', R.uniform(-40, 40)) @ rot('y', R.uniform(0, 90)) @ rot('z', R.uniform(-40, 40)) for _ in spots_]

    def crys(P):
        d = None
        for (pos, s), M in zip(spots_, Ms):
            v = shape(xf(P, M, pos) / s) * s
            d = v if d is None else np.minimum(d, v)
        return d

    cm = crystal(crystal_col, metal_=metal_, rough=0.14, emit=emit)
    return scene([(matrix_f, rock(matrix, rough=0.6, spots=spots)), (crys, cm)], cam=(0, 1.4, 4.0), glow_=0.8)


def gem(seed, tint=(1.0, 1.0, 1.04)):
    M = rot('x', -24) @ rot('y', 12)
    ns, ds = [(0, 1, 0)], [0.296]

    def facet(theta, az, r=1.0, y=0.0, up=True):
        t = np.radians(theta)
        a = np.radians(az)
        n = np.array([np.sin(t) * np.cos(a), np.cos(t) if up else -np.cos(t), np.sin(t) * np.sin(a)])
        ns.append(tuple(n))
        ds.append(float(n @ np.array([r * np.cos(a), y, r * np.sin(a)])))
    for i in range(8):
        facet(34.5, i * 45, 1.0, 0.0)
        facet(22, i * 45 + 22.5, 0.78, 0.2)
        facet(40.8, i * 45, 1.0, -0.02, up=False)
    for i in range(16):
        facet(44, i * 22.5 + 11.25, 1.0, 0.02)
        facet(43, i * 22.5 + 11.25, 1.0, -0.03, up=False)
        facet(90, i * 22.5 + 11.25, 1.0, 0.0)
    nsn = [norm(np.array(n, float)) for n in ns]

    def g(P):
        return planes(xf(P, M) / 0.66, ns, ds) * 0.66

    def facets(p):
        Q = xf(p, M) / 0.66
        idx = np.argmax(np.stack([Q @ n - d for n, d in zip(nsn, ds)], -1), -1)
        h = np.stack([np.sin(idx * 12.9898 + k * 78.233) for k in range(3)], -1)
        return norm(h * 1.3 + 0.9 * np.sin(Q[:, [2, 0, 1]] * 9))
    return scene([(g, clear(tint, ior=2.42, dispersion=0.07, facets=facets, trans=1.5, spots=True))], cam=(0, 1.15, 3.1), glow_=0.6)


def cluster(seed, tint=(1.0, 0.85, 0.95), base=(0.08, 0.07, 0.07), n=6):
    """Clear prisms with pointed tips, splayed from a small rock."""
    R = rng(seed)
    ns = [(np.cos(a), 0, np.sin(a)) for a in np.radians(np.arange(6) * 60)]
    ns += [(np.cos(a), 0.7, np.sin(a)) for a in np.radians(np.arange(6) * 60)]
    Ms, ts, ss = [], [], []
    for i in range(n):
        Ms.append(rot('z', R.uniform(-35, 35) if i else 0) @ rot('x', R.uniform(-35, 35) if i else 0))
        ts.append((R.uniform(-0.25, 0.25) if i else 0, -0.35, R.uniform(-0.25, 0.25) if i else 0))
        ss.append(R.uniform(0.6, 0.9) if i else 1.15)

    def prisms(P):
        d = None
        for M, t, s in zip(Ms, ts, ss):
            Q = xf(P, M.T @ np.eye(3), t)
            Q = Q - c(0, 0.45 * s, 0)
            v = planes(Q / s, ns + [(0, -1, 0)], [0.12] * 6 + [0.42] * 6 + [0.5]) * s
            d = v if d is None else np.minimum(d, v)
        return d

    def base_f(P):
        return sphere((P - c(0, -0.45, 0)) * c(1, 2.2, 1), 0.42) / 2.2 - 0.04 * fbm(P * 6, 2)
    return scene([(prisms, dict(clear(tint, ior=1.45, spots=True, trans=1.1), fire=False)),
                  (base_f, rock(base, rough=0.7))], cam=(0, 0.9, 3.6), glow_=0.6)


def spore(seed, col=(0.25, 1.0, 0.65)):
    R = rng(seed)
    pods = [tuple(R.uniform(-0.85, 0.85, 3) * c(1, 0.9, 0.6)) for _ in range(6)]
    pods = [(p, R.uniform(0.05, 0.1)) for p in pods if np.linalg.norm(p) > 0.7] or [((0.72, 0.38, 0.35), 0.1)]
    colv = c(*col)

    def body(P):
        return sphere(P, 0.62) - 0.05 * fbm(P * 5, 3) - 0.025 * np.sin(P[:, 0] * 22) * np.sin(P[:, 1] * 21) * np.sin(P[:, 2] * 23)

    def small(P):
        return union(*[(lambda Q, p=p, r=r: sphere(Q - c(*p), r)) for p, r in pods])(P)

    def stalk(P):
        Q = P - c(0, -0.75, 0)
        return cyl(Q, 0.09 - 0.05 * np.clip(Q[:, 1] + 0.3, 0, 1), 0.3, 0.03)

    def mbody(p, n, v):
        t = fbm(p * 6 + 3, 4)
        veins = np.abs(np.sin(fbm(p * 3, 3) * 18)) < 0.25
        rim = (1 - np.clip(np.sum(n * v, -1), 0, 1)) ** 2.5
        sss = colv * (0.35 + 0.9 * t)[:, None] * 1.4 + (colv * 0.5 + 0.5) * veins[:, None] * 0.9
        return dict(albedo=colv * 0.12, metal=0, rough=0.3, emit=sss * (0.22 + 0.8 * rim)[:, None])
    return scene([(body, mbody), (small, glow(colv * 1.1, 1.0)), (stalk, rock((0.15, 0.13, 0.09)))], glow_=0.7)


def organic(seed, col=(0.32, 0.45, 0.12)):
    """Biomass: glossy lumps."""
    R = rng(seed)
    blobs = [(tuple(R.uniform(-0.45, 0.45, 3) * c(1, 0.5, 1)), R.uniform(0.25, 0.4)) for _ in range(6)]

    def f(P):
        d = None
        for p, r in blobs:
            v = sphere(P - c(*p), r)
            d = v if d is None else smin(d, v, 0.15)
        return d - 0.03 * fbm(P * 7, 3)
    m = crystal(col, metal_=0.0, rough=0.25, emit=tuple(c(*col) * 0.25))
    return scene([(f, m)])


def containment(seed, core=(0.4, 0.8, 2.0), dark=False, swirl=6.0):
    """A sealed capsule: steel end caps, rails, a glass sleeve and an energetic core."""
    M = rot('z', -14) @ rot('x', 8)

    def caps(P):
        Q = xf(P, M)
        a = cyl(Q - c(0, 0.55, 0), 0.36, 0.1, 0.03)
        b = cyl(Q + c(0, 0.55, 0), 0.36, 0.1, 0.03)
        ring = cyl(Q - c(0, 0.68, 0), 0.16, 0.05, 0.02)
        rails = None
        for i in range(4):
            ang = np.radians(i * 90 + 45)
            v = cyl(Q - c(0.33 * np.cos(ang), 0, 0.33 * np.sin(ang)), 0.03, 0.5, 0.01)
            rails = v if rails is None else np.minimum(rails, v)
        return np.minimum.reduce([a, b, ring, rails])

    def core_f(P):
        Q = xf(P, M)
        return sphere(Q * c(1, 0.6, 1), 0.2) / 0.6 + 0.03 * fbm(Q * 5, 2)
    corev = c(*core)

    def mcore(p, n, v):
        t = fbm(xf(p, M) * swirl + 1.5, 4)
        rim = 1 - np.clip(np.sum(n * v, -1), 0, 1)
        if dark:
            e = corev * (rim ** 2 * 1.6 + 0.1 * t)[:, None]
        else:
            e = corev * (0.5 + 1.2 * t)[:, None] + c(1, 1, 1) * np.clip((t - 0.55) * 3, 0, 1)[:, None] ** 2
        return dict(albedo=c(0.01, 0.01, 0.01), metal=0, rough=0.2, emit=e * 0.7)
    return scene([(caps, metal(STEEL, 0.28)), (core_f, mcore)], cam=(0, 0.7, 3.5), glow_=1.3,
                 overlay=(lambda P: cyl(xf(P, M), 0.3, 0.46, 0.02), dict(tint=tuple(0.75 + 0.25 * c(*core) / max(core)))))

# ======================================================================== refined materials


def ingots(seed, col=(0.56, 0.57, 0.6), rough=0.22, metal_=1.0, shape='trapezoid', count=3, grain=0.12):
    R = rng(seed)

    def ingot(Q):
        if shape == 'block':
            return box(Q, (0.5, 0.16, 0.26), 0.03)
        if shape == 'bar':
            return cyl(along_x(Q), 0.12, 0.6, 0.03)
        w = 0.62 - 0.08 * (Q[:, 1] + 0.14) / 0.28
        q = Q.copy()
        q[:, 0] = Q[:, 0] / np.maximum(w, 0.3) * 0.62
        return box(q, (0.62, 0.14, 0.24), 0.035) * 0.9

    poses = [((0.0, -0.36, 0.22), rot('y', 8)), ((-0.08, -0.36, -0.32), rot('y', -4)), ((0.05, -0.06, -0.05), rot('y', -22))]
    if shape == 'bar':
        poses = [((0, -0.3, z), rot('y', R.uniform(-6, 6))) for z in (-0.3, 0, 0.3)] + [((0, -0.08, -0.15), rot('y', 4)), ((0, -0.08, 0.15), rot('y', -4))]
    poses = poses[:max(count, 1) + (2 if shape == 'bar' else 0)]

    def f(P):
        return union(*[(lambda Q, t=t, M=M: ingot(xf(Q, M, t))) for t, M in poses])(P)
    if metal_ > 0.5:
        m = metal(col, rough, grain=grain, brush=(4, 220, 220))
    else:
        m = paint(col, rough, grain=grain, metal_=metal_)
    return scene([(f, m)], cam=(0.3, 1.3, 3.0))


def sheets(seed, col=(0.85, 0.85, 0.8), edge=(0.3, 0.6, 0.9), rough=0.35, n=5):
    R = rng(seed)
    offs = [(R.uniform(-0.05, 0.05), i * 0.09, R.uniform(-0.05, 0.05), R.uniform(-8, 8)) for i in range(n)]

    def f(P):
        return union(*[(lambda Q, o=o: box(xf(Q, rot('y', o[3]), (o[0], o[1] - 0.25, o[2])), (0.62, 0.035, 0.45), 0.012)) for o in offs])(P)
    ec = c(*edge)
    cc = c(*col)

    def m(p, n, v):
        side = np.abs(n[:, 1]) < 0.5
        t = fbm(p * 20, 2)
        weave = (np.sin(p[:, 0] * 70) * np.sin(p[:, 2] * 70) > 0) * 0.08
        return dict(albedo=np.where(side[:, None], ec, cc * (0.92 + 0.1 * t - weave)[:, None]), metal=0.0, rough=rough)
    return scene([(f, m)], cam=(0.3, 1.5, 3.0))


def wafer(seed, col=(0.12, 0.14, 0.2)):
    def disc(P):
        return cyl(xf(P, rot('x', -12), (0, -0.2, 0)), 0.75, 0.02, 0.01)

    def stand(P):
        return box(P - c(0, -0.33, 0.2), (0.5, 0.08, 0.12), 0.03)

    def m(p, n, v):
        Q = xf(p, rot('x', -12), (0, -0.2, 0))
        g = (np.abs(np.sin(Q[:, 0] * 30)) < 0.12) | (np.abs(np.sin(Q[:, 2] * 30)) < 0.12)
        irid = 0.5 + 0.5 * np.sin(np.stack([Q[:, 0] * 4 + k * 2.1 for k in range(3)], -1) + Q[:, 2:3] * 3)
        alb = c(*col) * 0.6 + irid * 0.18
        return dict(albedo=np.where(g[:, None], c(0.5, 0.5, 0.55), alb), metal=0.9, rough=0.08)
    return scene([(disc, m), (stand, paint((0.1, 0.1, 0.11), 0.5))], cam=(0, 1.4, 3.2))


def chunks(seed, col=(0.3, 0.3, 0.32), metal_=0.3, rough=0.4, n=7):
    R = rng(seed)
    pieces = []
    for i in range(n):
        a = R.uniform(0, 2 * np.pi)
        r = 0 if i == 0 else R.uniform(0.25, 0.55)
        pieces.append(((r * np.cos(a), -0.3 + (0.15 if i == 0 else 0), r * np.sin(a)), R.uniform(0.18, 0.3) * (1.5 if i == 0 else 1),
                       rot('x', R.uniform(0, 90)) @ rot('y', R.uniform(0, 90))))
    nsr = [tuple(np.array(a) + R.normal(scale=0.35, size=3)) for a in
           ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1), (1, 1, 1), (-1, 1, -1), (1, -1, -1), (-1, -1, 1))]

    def f(P):
        return union(*[(lambda Q, p=p, s=s, M=M: planes(xf(Q, M, p) / s, nsr, [0.7] * 10) * s) for p, s, M in pieces])(P)
    return scene([(f, crystal(col, metal_=metal_, rough=rough))], cam=(0, 1.3, 3.4))


def roll(seed, col=(0.12, 0.12, 0.13), sheen=(0.4, 0.45, 0.5)):
    M = rot('y', 30)

    def f(P):
        Q = along_z(xf(P, M, (0, -0.1, 0)))
        r = cyl(Q, 0.42, 0.62, 0.03)
        tail = box(xf(P, M, (0.0, -0.48, 0.0)) - c(0.0, 0, 0.55), (0.55, 0.015, 0.3), 0.01)
        return np.minimum(r, tail)

    def core(P):
        Q = along_z(xf(P, M, (0, -0.1, 0)))
        return cyl(Q, 0.12, 0.68, 0.02)

    def m(p, n, v):
        Q = xf(p, M)
        w = (np.sin(Q[:, 0] * 90) * np.sin(Q[:, 1] * 90 + Q[:, 2] * 90) > 0)
        return dict(albedo=np.where(w[:, None], c(*col), c(*sheen) * 0.6), metal=0.6, rough=np.where(w, 0.3, 0.18))
    return scene([(f, m), (core, metal(STEEL, 0.3))], cam=(0, 1.1, 3.3))


def lattice(seed, col=(0.6, 0.62, 0.7), node=(0.6, 1.2, 2.4)):
    M = rot('y', 35) @ rot('x', 25)

    def rods(P):
        Q = xf(P, M)
        q = Q - 0.3 * np.clip(np.round(Q / 0.3), -1, 1)
        inside = box(Q, (0.42, 0.42, 0.42))
        a = np.hypot(q[:, 1], q[:, 2]) - 0.025
        b = np.hypot(q[:, 0], q[:, 2]) - 0.025
        cc = np.hypot(q[:, 0], q[:, 1]) - 0.025
        return np.maximum(np.minimum.reduce([a, b, cc]), inside)

    def nodes(P):
        Q = xf(P, M)
        q = Q - 0.3 * np.clip(np.round(Q / 0.3), -1, 1)
        return np.maximum(np.linalg.norm(q, axis=-1) - 0.06, box(Q, (0.4, 0.4, 0.4)))
    return scene([(rods, metal(col, 0.2)), (nodes, glow(node, 1.2))], glow_=1.2)


def barrel(seed, col=(0.6, 0.15, 0.1), band=(0.85, 0.75, 0.2), drip=None):
    R = rng(seed)
    M = rot('z', R.uniform(-6, 6))

    def f(P):
        Q = xf(P, M)
        b = cyl(Q, 0.42, 0.6, 0.04)
        ribs = np.minimum(cyl(Q - c(0, 0.22, 0), 0.435, 0.025), cyl(Q + c(0, 0.22, 0), 0.435, 0.025))
        rim = torus(Q - c(0, 0.6, 0), 0.38, 0.025)
        bung = cyl(Q - c(0.2, 0.6, 0.1), 0.06, 0.03)
        return np.minimum.reduce([b, ribs, rim, bung])
    cc, bb = c(*col), c(*band)

    def m(p, n, v):
        Q = xf(p, M)
        t = fbm(p * 10, 3)
        lab = (np.abs(Q[:, 1]) < 0.1)
        alb = np.where(lab[:, None], bb, cc) * (0.8 + 0.3 * t)[:, None]
        rust = fbm(p * 5 + 4, 3) > 0.62
        alb = np.where(rust[:, None], c(0.25, 0.1, 0.04), alb)
        out = dict(albedo=alb, metal=0.3, rough=np.where(rust, 0.8, 0.35))
        if drip is not None:
            gl = (fbm(c(1, 0.2, 1) * p * 8, 2) > 0.6) & (Q[:, 1] > 0.3)
            out['emit'] = gl[:, None] * c(*drip)
        return out
    return scene([(f, m)], cam=(0, 1.0, 3.4))


def tank(seed, band=(0.05, 0.25, 0.75), body=(0.82, 0.83, 0.85), frost=False, valve=BRASS):
    def tank_f(P):
        Q = P - c(0, -0.15, 0)
        shoulder = sphere((Q - c(0, 0.22, 0)) * c(1, 1.35, 1), 0.46) / 1.35
        base = sphere((Q + c(0, 0.22, 0)) * c(1, 1.8, 1), 0.46) / 1.8
        d = smin(smin(cyl(Q, 0.46, 0.25), shoulder, 0.05), base, 0.05)
        return np.maximum(d, cyl(Q, 0.5, 0.74))

    def band_f(P):
        return cyl(P - c(0, 0.03, 0), 0.465, 0.09, 0.005)

    def neck(P):
        Q = P - c(0, 0.62, 0)
        return np.minimum(cyl(Q, 0.11, 0.1, 0.02), cyl(Q + c(0, 0.08, 0), 0.16, 0.025, 0.01))

    def valve_f(P):
        Q = P - c(0, 0.8, 0)
        b = box(Q, (0.1, 0.1, 0.1), 0.02)
        out = cyl(along_x(Q - c(0.14, -0.02, 0)), 0.04, 0.08, 0.01)
        wheel = torus(Q - c(0, 0.16, 0), 0.13, 0.022)
        spokes = np.minimum(box(Q - c(0, 0.16, 0), (0.13, 0.012, 0.016)), box(Q - c(0, 0.16, 0), (0.016, 0.012, 0.13)))
        stem = cyl(Q - c(0, 0.1, 0), 0.025, 0.07)
        return np.minimum.reduce([b, out, wheel, spokes, stem])
    bodyv = c(*body)

    def mtank(p, n, v):
        t = vnoise(p * c(3, 70, 3))
        f = fbm(p * 9, 4)
        alb = bodyv * (0.9 + 0.1 * t)[:, None]
        if frost:
            fr = f > 0.55
            return dict(albedo=np.where(fr[:, None], c(0.85, 0.92, 1.0), alb), metal=0.0, rough=np.where(fr, 0.75, 0.2))
        return dict(albedo=alb, metal=0.0, rough=0.18 + 0.25 * (f > 0.6))
    return scene([(tank_f, mtank), (band_f, paint(band, 0.25)), (neck, metal(STEEL, 0.3)), (valve_f, metal(valve, 0.25))],
                 cam=(0, 0.75, 3.5))


def crate(seed, col=(0.75, 0.45, 0.1), stripe=(0.1, 0.1, 0.1), size=(0.7, 0.42, 0.45), light=None, extra=None):
    """A cargo container: ribbed walls, corner castings, a coloured band; `light` a glowing
    status strip, `extra` another part [(sdf, material)]."""
    R = rng(seed)
    M = rot('y', 25 + R.uniform(-10, 10))
    sx, sy, sz = size

    def body(P):
        Q = xf(P, M)
        b = box(Q, (sx, sy, sz), 0.02)
        rib = np.abs(np.sin(Q[:, 0] * 40)) * 0.008
        return b + np.where(np.abs(Q[:, 2]) > sz - 0.03, rib, 0)

    def corners(P):
        Q = np.abs(xf(P, M)) - c(sx, sy, sz)
        return box(Q, (0.06, 0.06, 0.06), 0.01)
    cc, ss = c(*col), c(*stripe)

    def m(p, n, v):
        Q = xf(p, M)
        t = fbm(p * 12, 3)
        st = np.abs(Q[:, 1] - sy * 0.45) < sy * 0.12
        alb = np.where(st[:, None], ss, cc) * (0.8 + 0.3 * t)[:, None]
        scuff = fbm(p * 7 + 2, 3) > 0.66
        alb = np.where(scuff[:, None], c(0.3, 0.3, 0.3), alb)
        out = dict(albedo=alb, metal=np.where(scuff, 1.0, 0.1), rough=np.where(scuff, 0.35, 0.5))
        if light is not None:
            lt = (np.abs(Q[:, 1] + sy * 0.4) < 0.025) & (np.abs(Q[:, 0]) < sx * 0.6) & (Q[:, 2] > sz - 0.01)
            out['emit'] = lt[:, None] * c(*light)
        return out
    parts = [(body, m), (corners, metal(GUNMETAL, 0.35))]
    if extra:
        parts += [(lambda P, f=f: f(xf(P, M)), mm) for f, mm in extra]
    return scene(parts, cam=(0, 1.2, 3.4))


def scrap(seed, col=(0.4, 0.42, 0.45), rust=(0.35, 0.15, 0.06)):
    R = rng(seed)
    plates = [((R.uniform(-0.35, 0.35), -0.35 + i * 0.08, R.uniform(-0.3, 0.3)),
               rot('x', R.uniform(-30, 30)) @ rot('y', R.uniform(0, 180)) @ rot('z', R.uniform(-30, 30)),
               (R.uniform(0.25, 0.45), 0.025, R.uniform(0.15, 0.3)), R.uniform(2, 5)) for i in range(7)]

    def f(P):
        def plate(Q, t, M, s, k):
            q = xf(Q, M, t)
            q[:, 1] = q[:, 1] - 0.08 * np.sin(q[:, 0] * k)
            return box(q, s, 0.01) * 0.8
        return union(*[(lambda Q, a=a: plate(Q, *a)) for a in plates])(P)
    cc, rr = c(*col), c(*rust)

    def m(p, n, v):
        t = fbm(p * 8, 4)
        ru = t > 0.55
        return dict(albedo=np.where(ru[:, None], rr * (0.6 + 0.6 * t)[:, None], cc), metal=np.where(ru, 0.0, 1.0), rough=np.where(ru, 0.85, 0.3))
    return scene([(f, m)], cam=(0, 1.3, 3.4))

# ======================================================================== components & data


def board(seed, pcb=(0.14, 0.05, 0.22), die=(1.3, 0.4, 2.4), chip=(0.035, 0.035, 0.04), broken=False):
    M = rot('y', 30) @ rot('z', 6 if broken else 0)

    def board_f(P):
        Q = xf(P, M, (0, -0.32, 0))
        d = box(Q, (0.68, 0.035, 0.68), 0.01)
        if broken:
            d = np.maximum(d, -(Q @ norm(c(1, 0, 0.6)) - 0.45))
        return d

    def chip_f(P):
        return box(xf(P, M, (0, -0.32, 0)) - c(0, 0.09, 0), (0.36, 0.055, 0.36), 0.015)

    def pins(P):
        Q = xf(P, M, (0, -0.32, 0))
        q = Q.copy()
        q[:, 0] = Q[:, 0] - 0.09 * np.clip(np.round(Q[:, 0] / 0.09), -3, 3)
        q[:, 2] = Q[:, 2] - 0.09 * np.clip(np.round(Q[:, 2] / 0.09), -3, 3)
        a = box(np.stack([q[:, 0], Q[:, 1] - 0.05, np.abs(Q[:, 2]) - 0.42], -1), (0.018, 0.012, 0.07), 0.004)
        b = box(np.stack([np.abs(Q[:, 0]) - 0.42, Q[:, 1] - 0.05, q[:, 2]], -1), (0.07, 0.012, 0.018), 0.004)
        return np.minimum(a, b)

    def die_f(P):
        return box(xf(P, M, (0, -0.32, 0)) - c(0, 0.15, 0), (0.15, 0.012, 0.15), 0.005)
    pc = c(*pcb)

    def mboard(p, n, v):
        Q = xf(p, M, (0, -0.32, 0))
        tx = (np.abs(np.sin(Q[:, 0] * 40)) < 0.12) & (np.sin(Q[:, 2] * 7 + np.floor(Q[:, 0] * 6)) > 0.2)
        tz = (np.abs(np.sin(Q[:, 2] * 40)) < 0.12) & (np.sin(Q[:, 0] * 7 + np.floor(Q[:, 2] * 6)) > 0.4)
        tr = (tx | tz) & (n[:, 1] > 0.5)
        return dict(albedo=np.where(tr[:, None], c(*GOLD) * 0.95, pc), metal=np.where(tr, 1.0, 0.0), rough=np.where(tr, 0.25, 0.3))
    dv = c(*die)

    def mdie(p, n, v):
        Q = xf(p, M, (0, -0.32, 0))
        grid = (np.abs(np.sin(Q[:, 0] * 120)) > 0.85) | (np.abs(np.sin(Q[:, 2] * 120)) > 0.85)
        k = 0.15 if broken else 1.0
        return dict(albedo=dv * 0.05, metal=0, rough=0.1, emit=dv * (0.6 + 0.8 * grid)[:, None] * k)
    return scene([(board_f, mboard), (chip_f, paint(chip, 0.45)), (pins, metal(GOLD, 0.2)), (die_f, mdie)], cam=(0, 1.55, 2.7), glow_=1.3)


def cell(seed, core=(1.3, 0.75, 0.08), caps=(0.5, 0.52, 0.56), sleeve=(1.0, 0.92, 0.7), slim=1.0):
    M = rot('z', -18) @ rot('x', 10)

    def caps_f(P):
        Q = xf(P, M) / c(slim, 1, slim)
        top = cyl(Q - c(0, 0.5, 0), 0.3, 0.12, 0.04)
        bot = cyl(Q + c(0, 0.5, 0), 0.3, 0.12, 0.04)
        term = cyl(Q - c(0, 0.66, 0), 0.11, 0.06, 0.02)
        ribs = np.maximum(cyl(Q - c(0, 0.5, 0), 0.315, 0.1), np.abs(np.sin(Q[:, 1] * 70)) - 0.4)
        rails = None
        for i in range(3):
            ang = np.radians(i * 120 + 30)
            v = cyl(Q - c(0.27 * np.cos(ang), 0, 0.27 * np.sin(ang)), 0.03, 0.42, 0.01)
            rails = v if rails is None else np.minimum(rails, v)
        return np.minimum.reduce([top, bot, term, rails, np.maximum(ribs, top - 0.02)]) * slim

    def core_f(P):
        return cyl(xf(P, M) / c(slim, 1, slim), 0.15, 0.4, 0.02) * slim
    cv = c(*core)

    def mcore(p, n, v):
        t = fbm(xf(p, M) * 9 + 2, 3)
        rim = 1 - np.clip(np.sum(n * v, -1), 0, 1)
        e = cv * (0.5 + 0.9 * t)[:, None] + (cv * 0.5 + 0.4) * ((1 - rim) ** 4)[:, None] * 0.5
        return dict(albedo=c(0, 0, 0), emit=e)
    return scene([(caps_f, metal(caps, 0.3, brush=(60, 3, 60))), (core_f, mcore)], cam=(0, 0.6, 3.3), glow_=1.3,
                 overlay=(lambda P: cyl(xf(P, M) / c(slim, 1, slim), 0.25, 0.4, 0.01) * slim, dict(tint=sleeve)))


def vials(seed, liquid=(1.6, 0.15, 0.2)):
    def rack(P):
        Q = P - c(0, -0.35, 0)
        base = box(Q, (0.62, 0.08, 0.22), 0.03)
        holes = None
        for x in (-0.38, 0, 0.38):
            v = cyl(Q - c(x, 0.05, 0), 0.13, 0.12)
            holes = v if holes is None else np.minimum(holes, v)
        return np.maximum(base, -holes)

    def caps(P):
        return union(*[(lambda Q, x=x: cyl(Q - c(x, 0.42, 0), 0.115, 0.06, 0.02)) for x in (-0.38, 0, 0.38)])(P)

    def liq(P):
        return union(*[(lambda Q, x=x: cyl(Q - c(x, -0.02, 0), 0.085, 0.3, 0.06)) for x in (-0.38, 0, 0.38)])(P)

    def tubes(P):
        return union(*[(lambda Q, x=x: cyl(Q - c(x, 0.02, 0), 0.105, 0.38, 0.08)) for x in (-0.38, 0, 0.38)])(P)
    return scene([(rack, paint((0.15, 0.15, 0.17), 0.4)), (caps, metal(STEEL, 0.25)), (liq, glow(liquid, 0.8))],
                 cam=(0, 0.9, 3.4), glow_=1.0, overlay=(tubes, dict(tint=(0.95, 0.95, 1.0))))


def coil(seed, wire=COPPER, flange=STEEL):
    Mi = rot('x', -15) @ rot('y', 30) @ rot('z', 90)

    def winding(P):
        Q = xf(P, Mi)
        r = np.hypot(Q[:, 0], Q[:, 2])
        ripple = 0.018 * np.abs(np.sin(Q[:, 1] * 62))
        return np.maximum(np.abs(r - 0.42) - 0.13, np.abs(Q[:, 1]) - 0.55) - ripple * 0.5 + 0.009

    def flange_f(P):
        Q = xf(P, Mi)
        a = cyl(Q - c(0, 0.6, 0), 0.62, 0.05, 0.015)
        b = cyl(Q + c(0, 0.6, 0), 0.62, 0.05, 0.015)
        bore = cyl(Q, 0.26, 0.8)
        core = cyl(Q, 0.3, 0.66, 0.01)
        bolts = None
        for i in range(6):
            ang = np.radians(i * 60)
            for s in (0.66, -0.66):
                v = cyl(Q - c(0.52 * np.cos(ang), s, 0.52 * np.sin(ang)), 0.035, 0.02, 0.008)
                bolts = v if bolts is None else np.minimum(bolts, v)
        return np.minimum(np.maximum(np.minimum.reduce([a, b, core]), -bore), bolts)
    wv = c(*wire)

    def mw(p, n, v):
        t = vnoise(xf(p, Mi) * c(2, 120, 2))
        fr = fbm(p * 9, 4) > 0.74
        alb = np.where(fr[:, None], c(0.8, 0.88, 0.95), wv * (0.85 + 0.2 * t)[:, None])
        return dict(albedo=alb, metal=np.where(fr, 0.0, 1.0), rough=np.where(fr, 0.7, 0.18))
    return scene([(winding, mw), (flange_f, metal(flange, 0.32))], cam=(0, 0.9, 4.1))


def reactor(seed, core=(0.25, 0.55, 1.6), cage=STEEL, ring=True):
    def plasma(P):
        return sphere(P, 0.28 + 0.04 * fbm(P * 6, 3))

    def cage_f(P):
        a = torus(P @ rot('x', 90).T, 0.5, 0.035)
        b = torus(P @ (rot('y', 90) @ rot('x', 90)).T, 0.5, 0.035)
        parts = [a, b]
        if ring:
            Qr = P @ rot('x', 18).T @ rot('z', -12).T
            parts.append(torus(Qr, 0.82, 0.08))
            for i in range(4):
                Q = (P @ rot('x', 18).T) @ rot('y', -i * 90 - 45).T
                parts.append(box(Q - c(0.66, 0, 0), (0.17, 0.025, 0.04), 0.01))
        return np.minimum.reduce(parts)
    cv = c(*core)

    def mplasma(p, n, v):
        t = fbm(p * 7 + 1.5, 4)
        e = cv * (0.6 + 1.5 * t)[:, None] + (cv * 0.4 + 1.0) * np.clip((t - 0.35) * 3, 0, 1)[:, None] ** 2
        return dict(albedo=c(0, 0, 0), rough=0.5, emit=e * 0.65)
    return scene([(plasma, mplasma), (cage_f, metal(cage, 0.28))], cam=(0, 0.7, 3.4), glow_=1.5,
                 overlay=(lambda P: sphere(P, 0.48), dict(tint=(0.7, 0.85, 1.0))))


def drive(seed, core=(0.4, 0.9, 2.2), housing=GUNMETAL, accent=STEEL, spokes=6):
    """A drive core: a heavy ring housing round a glowing inner ring, on a block."""
    M = rot('x', 62) @ rot('z', 20)

    def housing_f(P):
        Q = xf(P, M)
        r = np.hypot(Q[:, 0], Q[:, 2])
        ring = np.maximum(np.abs(r - 0.6) - 0.14, np.abs(Q[:, 1]) - 0.16)
        ring = smin(ring, box(Q, (0.06, 0.12, 0.6), 0.02), 0.02) if spokes else ring
        hub = cyl(Q, 0.16, 0.2, 0.04)
        return np.minimum(ring - 0.01, hub)

    def accent_f(P):
        Q = xf(P, M)
        a = np.arctan2(Q[:, 2], Q[:, 0])
        k = 2 * np.pi / max(spokes, 1)
        aa = a - k * np.round(a / k)
        r = np.hypot(Q[:, 0], Q[:, 2])
        q = np.stack([r * np.cos(aa) - 0.6, Q[:, 1], r * np.sin(aa)], -1)
        return box(q, (0.16, 0.19, 0.04), 0.01)

    def inner(P):
        Q = xf(P, M)
        return torus(Q, 0.42, 0.05)
    return scene([(housing_f, metal(housing, 0.32)), (accent_f, metal(accent, 0.25)), (inner, glow(core, 1.3))],
                 cam=(0, 0.9, 3.5), glow_=1.4)


def shard(seed, col=(0.03, 0.025, 0.04), glyph=(2.2, 0.35, 1.4), tall=1.0):
    R = rng(seed)
    M = rot('y', 28 + R.uniform(-15, 15)) @ rot('z', 8)
    ns = [(1, 0.1, 0.2), (-1, 0.15, 0.1), (0.3, 0.05, 1), (-0.2, 0.1, -1), (0.4, 1, 0.1), (-0.5, 0.9, -0.3), (0.2, -1, 0), (0.8, 0.2, -0.7), (-0.7, 0.2, 0.8)]
    ds = [0.25, 0.27, 0.2, 0.21, 0.72 * tall, 0.68 * tall, 0.7, 0.3, 0.29]

    def f(P):
        return planes(xf(P, M), ns, ds) - 0.006
    gv = c(*glyph)

    def m(p, n, v):
        Q = xf(p, M)
        u = Q[:, 1] * 9
        w = (Q[:, 0] + Q[:, 2]) * 9
        r = np.modf(np.abs(np.sin((np.floor(u) * 7.1 + np.floor(w) * 3.3 + seed) * 91.3) * 43758.5))[0]
        fu, fw = u - np.floor(u), w - np.floor(w)
        # A letter a cell, none of them a cross: a flame, a stroke, a stroke
        # leaning, a gable; some cells are left blank
        a, b = np.abs(fw - 0.5), fu - 0.12
        fire = (a < 0.25 * np.sqrt(np.clip(b * 2.2, 0, 1)) * np.clip((0.9 - fu) * 1.6, 0, 1)) & (b > 0)
        stroke = np.select([r < 0.3, r < 0.5, r < 0.65, r < 0.85],
                           [fire, a < 0.07, np.abs(fu - fw) < 0.08, np.abs(fu + a * 1.1 - 0.75) < 0.07], False)
        g = stroke & (np.abs(fu - 0.5) < 0.38) & (np.abs(fw - 0.5) < 0.38) & (np.abs(Q[:, 1]) < 0.5)
        t = fbm(p * 7, 4)
        return dict(albedo=c(*col) * (0.7 + 0.6 * t)[:, None], metal=0.0, rough=0.07 + 0.1 * t,
                    emit=g[:, None] * gv * (0.7 + 0.6 * t)[:, None])
    return scene([(f, m)], glow_=1.2)


def entangler(seed, a=(0.5, 1.0, 2.4), b=(2.0, 0.6, 2.2)):
    def ra(P):
        return torus((P - c(-0.25, 0, 0)) @ rot('x', 70).T, 0.42, 0.04)

    def rb(P):
        return torus((P - c(0.25, 0, 0)) @ rot('z', 70).T @ rot('x', 10).T, 0.42, 0.04)

    def sa(P):
        return sphere(P - c(-0.25, 0, 0), 0.16)

    def sb(P):
        return sphere(P - c(0.25, 0, 0), 0.16)
    return scene([(union(ra, rb), metal(STEEL, 0.2)), (sa, glow(a, 1.1)), (sb, glow(b, 1.1))], glow_=1.4)


def blackbox(seed, col=(0.95, 0.42, 0.05)):
    M = rot('y', 30)

    def f(P):
        Q = xf(P, M)
        b = box(Q, (0.5, 0.32, 0.32), 0.05)
        handle = np.maximum(torus(along_z(Q - c(0, 0.36, 0)), 0.16, 0.03), -(Q[:, 1] - 0.36))
        return np.minimum(b, handle)

    def ribs(P):
        Q = xf(P, M)
        return np.minimum(box(Q - c(0.3, 0, 0), (0.035, 0.34, 0.34), 0.01), box(Q + c(0.3, 0, 0), (0.035, 0.34, 0.34), 0.01))
    cv = c(*col)

    def m(p, n, v):
        Q = xf(p, M)
        st = (np.sin((Q[:, 0] + Q[:, 1]) * 22) > 0.4) & (np.abs(Q[:, 1]) < 0.1)
        t = fbm(p * 10, 3)
        return dict(albedo=np.where(st[:, None], c(0.95, 0.95, 0.9), cv) * (0.8 + 0.3 * t)[:, None], metal=0.0, rough=0.45)
    return scene([(f, m), (ribs, metal(GUNMETAL, 0.35))])


def fragment(seed, core=(2.0, 0.9, 0.3)):
    R = rng(seed)
    cuts = [norm(R.normal(size=3)) for _ in range(6)]

    def f(P):
        d = sphere(P, 0.55) - 0.03 * fbm(P * 6, 2)
        for k, n in enumerate(cuts[:4]):
            d = np.maximum(d, P @ n - (0.3 + 0.1 * k))
        return d

    def m(p, n, v):
        crack = np.abs(np.sin(fbm(p * 4, 3) * 20)) < 0.12
        t = fbm(p * 8, 3)
        flat = np.max(np.stack([np.abs(n @ cc) for cc in cuts[:4]], -1), -1) > 0.97
        e = c(*core) * ((crack * 1.0 + flat * 0.9) * (0.6 + 0.6 * t))[:, None]
        return dict(albedo=c(0.08, 0.07, 0.07), metal=0.6, rough=0.35, emit=e)
    return scene([(f, m)], glow_=1.3)


def truss(seed, col=STEEL, accent=(0.85, 0.5, 0.1), length=0.75):
    M = rot('y', 32) @ rot('x', 12)

    def f(P):
        Q = xf(P, M)
        q = Q.copy()
        q[:, 0] = Q[:, 0] - 0.25 * np.clip(np.round(Q[:, 0] / 0.25), -3, 3)
        chord = None
        for y in (-0.18, 0.18):
            for z in (-0.18, 0.18):
                v = cyl(along_x(Q - c(0, y, z)), 0.035, length + 0.04, 0.01)
                chord = v if chord is None else np.minimum(chord, v)
        diag = box(np.stack([q[:, 0] - q[:, 1] * 0.7, q[:, 1], np.abs(q[:, 2]) - 0.18], -1), (0.018, 0.2, 0.018))
        diag2 = box(np.stack([q[:, 0] - q[:, 2] * 0.7, np.abs(q[:, 1]) - 0.18, q[:, 2]], -1), (0.018, 0.018, 0.2))
        ring = np.maximum(box(q, (0.02, 0.21, 0.21)), -box(q, (0.03, 0.16, 0.16)))
        return np.maximum(np.minimum.reduce([chord, diag, diag2, ring]), np.abs(Q[:, 0]) - length - 0.04)

    def ends(P):
        Q = np.abs(xf(P, M)) - c(length, 0, 0)
        return box(Q, (0.04, 0.24, 0.24), 0.02)
    return scene([(f, metal(col, 0.3)), (ends, paint(accent, 0.4))], cam=(0, 1.1, 3.6))


def plates(seed, col=(0.35, 0.37, 0.4), accent=None, hexes=True, n=3):
    R = rng(seed)
    offs = [(R.uniform(-0.12, 0.12), -0.3 + i * 0.13, R.uniform(-0.12, 0.12), R.uniform(-15, 15)) for i in range(n)]

    def plate(Q):
        if hexes:
            ns = [(np.cos(a), 0, np.sin(a)) for a in np.radians(np.arange(6) * 60)]
            return np.maximum(planes(Q, ns + [(0, 1, 0), (0, -1, 0)], [0.55] * 6 + [0.05, 0.05]), -0.0) - 0.012
        return box(Q, (0.62, 0.05, 0.44), 0.02)

    def f(P):
        return union(*[(lambda Q, o=o: plate(xf(Q, rot('y', o[3]), o[:3]))) for o in offs])(P)

    def bolts(P):
        o = offs[-1]
        Q = xf(P, rot('y', o[3]), o[:3])
        r = 0.4 if hexes else 0.5
        bs = [cyl(Q - c(r * np.cos(a), 0.055, r * np.sin(a) * (1 if hexes else 0.7)), 0.035, 0.02, 0.008) for a in np.radians(np.arange(6) * 60 + 30)]
        return np.minimum.reduce(bs)
    cv = c(*col)
    av = c(*accent) if accent is not None else None

    def m(p, n, v):
        t = fbm(p * 10, 4)
        alb = cv * (0.75 + 0.4 * t)[:, None]
        if av is not None:
            o = offs[-1]
            Q = xf(p, rot('y', o[3]), o[:3])
            stripe = (np.abs(Q[:, 0] + Q[:, 2] * 0.3) < 0.08) & (n[:, 1] > 0.6) & (Q[:, 1] > 0.02)
            alb = np.where(stripe[:, None], av, alb)
        scratch = vnoise(p * c(60, 3, 6)) > 0.8
        return dict(albedo=np.where(scratch[:, None], c(0.7, 0.7, 0.72), alb), metal=np.where(scratch, 1.0, 0.45), rough=np.where(scratch, 0.2, 0.42))
    return scene([(f, m), (bolts, metal(STEEL, 0.25))], cam=(0, 1.6, 3.2))


def keel(seed, col=(0.33, 0.35, 0.38), accent=(0.85, 0.3, 0.05)):
    M = rot('y', 30)

    def f(P):
        Q = xf(P, M)
        w = 0.25 - 0.08 * np.clip(Q[:, 1], -1, 1)
        beam = box(Q / c(1, 1, 1), (0.85, 0.2, 0.2), 0.03)
        beam = np.maximum(beam, np.abs(Q[:, 2]) - w)
        ridge = box(Q - c(0, 0.24, 0), (0.8, 0.05, 0.06), 0.02)
        fins = np.maximum(box(Q + c(0, 0.05, 0), (0.86, 0.17, 0.28), 0.02), np.abs(Q[:, 0] - 0.2 * np.round(Q[:, 0] / 0.2)) - 0.025)
        return np.minimum.reduce([beam, ridge, fins])
    cv, av = c(*col), c(*accent)

    def m(p, n, v):
        Q = xf(p, M)
        t = fbm(p * 12, 3)
        st = (np.abs(Q[:, 0] + 0.6) < 0.05)
        return dict(albedo=np.where(st[:, None], av, cv * (0.8 + 0.3 * t)[:, None]), metal=0.85, rough=0.35)
    return scene([(f, m)], cam=(0, 1.2, 3.4))

# ======================================================================== equipment


LINE_SCHEMES = {
    # body, trim, glow
    None: ((0.09, 0.095, 0.105), STEEL, (0.4, 1.2, 2.2)),
    'bulwark': ((0.05, 0.1, 0.22), (0.75, 0.78, 0.85), (0.5, 1.2, 2.6)),
    'lance': ((0.7, 0.7, 0.68), (0.75, 0.1, 0.08), (2.4, 0.5, 0.3)),
    'vanguard': ((0.6, 0.24, 0.04), GUNMETAL, (2.4, 1.2, 0.3)),
    'reaver': ((0.25, 0.035, 0.025), (0.25, 0.22, 0.2), (2.4, 0.6, 0.2)),
    'shade': ((0.035, 0.035, 0.045), (0.2, 0.18, 0.25), (1.5, 0.4, 2.6)),
    'corsair': ((0.04, 0.16, 0.14), BRASS, (0.4, 2.2, 1.4)),
    'sovereign': ((0.75, 0.72, 0.64), GOLD, (2.2, 1.7, 0.7)),
    'blackmarket': ((0.08, 0.08, 0.09), (0.55, 0.12, 0.1), (2.4, 0.3, 0.2)),
}


def housing_mats(line, mk2):
    body, trim, gl = LINE_SCHEMES.get(line, LINE_SCHEMES[None])
    if mk2:
        trim = GOLD
    bm = paint(body, 0.35, metal_=0.4)
    tm = metal(trim, 0.24)
    return bm, tm, gl


def turret(seed, line=None, mk2=False, barrels=1, length=0.75, bore=0.07, beam=(2.4, 0.5, 0.3), heavy=False, flak=False):
    """A turret: a ring base, a rounded head, and one or more barrels ending in an emitter."""
    bm, tm, _ = housing_mats(line, mk2)
    M = rot('y', 30)
    sp = 0.12 if barrels > 1 else 0
    offs = [((i - (barrels - 1) / 2) * sp * 1.6, 0) for i in range(barrels)] if barrels <= 3 else \
        [((i % 2 - 0.5) * sp * 1.6, (i // 2 - 0.5) * sp * 1.6) for i in range(barrels)]
    hs = 1.25 if heavy else 1.0

    def base(P):
        Q = xf(P, M, (0, -0.42, 0))
        return np.minimum(cyl(Q, 0.42 * hs, 0.06, 0.02), cyl(Q - c(0, 0.08, 0), 0.32 * hs, 0.04, 0.02))

    def head(P):
        Q = xf(P, M, (-0.15, -0.12, 0))
        h = box(Q, (0.3 * hs, 0.2 * hs, 0.26 * hs), 0.09)
        h = smin(h, cyl(Q + c(0, 0.18, 0), 0.22 * hs, 0.1, 0.03), 0.05)
        return h

    def barrels_f(P):
        Q = xf(P, M, (-0.15, -0.12, 0))
        d = None
        for oy, oz in offs:
            q = Q - c(0.3 * hs + length / 2, oz, oy)
            v = cyl(along_x(q), bore * (1.6 if flak else 1), length / 2, 0.01)
            sleeve = cyl(along_x(q + c(length * 0.25, 0, 0)), bore * 1.5, length * 0.15, 0.015)
            v = np.minimum(v, sleeve)
            if not flak:
                fx = q[:, 0] - 0.06 * np.round(q[:, 0] / 0.06)
                fins = np.maximum(cyl(along_x(q - c(length * 0.1, 0, 0)), bore * 1.7, length * 0.16), np.abs(fx) - 0.012)
                v = np.minimum(v, fins)
            d = v if d is None else np.minimum(d, v)
        return d

    def tips(P):
        Q = xf(P, M, (-0.15, -0.12, 0))
        d = None
        for oy, oz in offs:
            q = Q - c(0.3 * hs + length + 0.01, oz, oy)
            v = sphere(q * c(2.2, 1, 1), bore * (1.4 if flak else 1.05)) / 2.2
            d = v if d is None else np.minimum(d, v)
        return d

    def trim_f(P):
        Q = xf(P, M, (-0.15, -0.12, 0))
        return box(Q - c(0, 0, 0.27 * hs), (0.22, 0.05, 0.02), 0.01)
    return scene([(base, metal(GUNMETAL, 0.35)), (head, bm), (barrels_f, metal(STEEL if not mk2 else (0.7, 0.68, 0.62), 0.25)),
                  (tips, glow(beam, 1.4)), (trim_f, tm)], cam=(0, 1.0, 3.6), glow_=1.4)


def rail(seed, line=None, mk2=False, beam=(0.5, 1.4, 2.6), length=0.9):
    bm, tm, _ = housing_mats(line, mk2)
    M = rot('y', 32) @ rot('z', 8)

    def body(P):
        Q = xf(P, M, (-0.3, -0.15, 0))
        return box(Q, (0.32, 0.2, 0.24), 0.06)

    def rails(P):
        Q = xf(P, M, (-0.3, -0.15, 0))
        a = box(Q - c(length / 2 + 0.2, 0.09, 0), (length / 2, 0.04, 0.08), 0.015)
        b = box(Q - c(length / 2 + 0.2, -0.09, 0), (length / 2, 0.04, 0.08), 0.015)
        return np.minimum(a, b)

    def coils(P):
        Q = xf(P, M, (-0.3, -0.15, 0))
        q = Q - c(0.35, 0, 0)
        fx = q[:, 0] - 0.16 * np.clip(np.round(q[:, 0] / 0.16), 0, int(length / 0.16) - 1)
        return box(np.stack([fx, Q[:, 1], Q[:, 2]], -1), (0.025, 0.17, 0.11), 0.01)

    def slot(P):
        Q = xf(P, M, (-0.3, -0.15, 0))
        return box(Q - c(length / 2 + 0.2, 0, 0), (length / 2, 0.02, 0.03), 0.005)
    return scene([(body, bm), (rails, metal(STEEL, 0.22)), (coils, tm), (slot, glow(beam, 1.4))], cam=(0, 1.0, 3.6), glow_=1.3)


def pod(seed, line=None, mk2=False, rows=2, cols=3, tip=(0.85, 0.12, 0.08), big=False):
    bm, tm, gl = housing_mats(line, mk2)
    M = rot('y', 58) @ rot('x', -10)
    pitch = 0.3 if big else 0.2
    sx, sy = cols * pitch / 2 + 0.06, rows * pitch / 2 + 0.06

    def body(P):
        Q = xf(P, M)
        b = box(Q, (0.42, sy, sx), 0.04)
        q = Q.copy()
        q[:, 1] = Q[:, 1] - pitch * (np.clip(np.round(Q[:, 1] / pitch - (rows - 1) / 2), -(rows - 1), 0) + (rows - 1) / 2)
        q[:, 2] = Q[:, 2] - pitch * (np.clip(np.round(Q[:, 2] / pitch - (cols - 1) / 2), -(cols - 1), 0) + (cols - 1) / 2)
        holes = cyl(along_x(q - c(0.42, 0, 0)), pitch * 0.38, 0.1)
        return np.maximum(b, -holes)

    def tips(P):
        Q = xf(P, M)
        q = Q.copy()
        q[:, 1] = Q[:, 1] - pitch * (np.clip(np.round(Q[:, 1] / pitch - (rows - 1) / 2), -(rows - 1), 0) + (rows - 1) / 2)
        q[:, 2] = Q[:, 2] - pitch * (np.clip(np.round(Q[:, 2] / pitch - (cols - 1) / 2), -(cols - 1), 0) + (cols - 1) / 2)
        return sphere((q - c(0.36, 0, 0)) * c(0.8, 1, 1), pitch * 0.3) / 1.0

    def trim_f(P):
        Q = xf(P, M)
        return box(Q + c(0.3, 0, 0), (0.04, sy + 0.02, sx + 0.02), 0.015)
    return scene([(body, bm), (tips, paint(tip, 0.3)), (trim_f, tm)], cam=(0, 1.0, 3.5))


def lance(seed, beam=(2.2, 1.0, 2.6), coils=STEEL, body=(0.035, 0.04, 0.05), stripe=(0.85, 0.3, 0.05), scale=1.0):
    M = rot('y', -18) @ rot('z', 22)

    def f(P):
        Q = xf(P, M, (0.0, -0.05, 0)) / scale
        base = box(Q + c(0.55, 0.0, 0), (0.25, 0.19, 0.22), 0.04)
        barrel = cyl(along_x(Q - c(0.35, 0, 0)), 0.075, 0.55, 0.01)
        sleeve = cyl(along_x(Q - c(0.05, 0, 0)), 0.12, 0.35, 0.02)
        muzzle = cyl(along_x(Q - c(0.86, 0, 0)), 0.12, 0.06, 0.02)
        return np.minimum.reduce([base, barrel, sleeve, muzzle]) * scale

    def fins(P):
        Q = xf(P, M, (0.0, -0.05, 0)) / scale
        fx = Q[:, 0] - 0.05
        fx = fx - 0.1 * np.round(fx / 0.1)
        d = np.maximum(cyl(along_x(Q), 0.2, 0.34), np.abs(fx) - 0.012)
        return np.maximum(d, np.abs(Q[:, 0] - 0.05) - 0.33) * scale

    def lens(P):
        Q = xf(P, M, (0.0, -0.05, 0)) / scale
        return sphere((Q - c(0.93, 0, 0)) * c(2.0, 1, 1), 0.09) / 2.0 * scale
    bv, sv = c(*body), c(*stripe)

    def mb(p, n, v):
        Q = xf(p, M, (0.0, -0.05, 0)) / scale
        paint_ = Q[:, 0] < -0.3
        alb = np.where(paint_[:, None], bv, c(0.55, 0.56, 0.6))
        alb = np.where((paint_ & (np.abs(Q[:, 2]) < 0.03))[:, None], sv, alb)
        return dict(albedo=alb, metal=np.where(paint_, 0.0, 1.0), rough=np.where(paint_, 0.35, 0.22))
    return scene([(f, mb), (fins, metal(coils, 0.22)), (lens, glow(beam, 1.2))], cam=(0, 1.0, 3.4), glow_=1.4)


def tractor(seed, line=None, mk2=False, beam=(0.4, 1.4, 2.6)):
    bm, tm, _ = housing_mats(line, mk2)
    M = rot('y', -30) @ rot('z', 20)

    def body(P):
        Q = xf(P, M)
        return smin(cyl(along_x(Q + c(0.25, 0, 0)), 0.22, 0.3, 0.05), box(Q + c(0.55, 0, 0), (0.1, 0.25, 0.25), 0.04), 0.05)

    def prongs(P):
        Q = xf(P, M)
        d = None
        for k in range(3):
            q = (Q - c(0.25, 0, 0)) @ rot('x', k * 120).T
            v = box((q - c(0.18, 0.24, 0)) @ rot('z', -25).T, (0.22, 0.035, 0.05), 0.015)
            d = v if d is None else np.minimum(d, v)
        return d

    def ring(P):
        Q = xf(P, M)
        return torus(along_x(Q - c(0.1, 0, 0)), 0.2, 0.03)

    def orb(P):
        return sphere(xf(P, M) - c(0.42, 0, 0), 0.07)
    return scene([(body, bm), (prongs, tm), (ring, glow(beam, 1.0)), (orb, glow(beam, 1.4))], glow_=1.4)


def scoop(seed, line=None, mk2=False, glow_col=(0.5, 1.6, 2.2)):
    bm, tm, _ = housing_mats(line, mk2)
    M = rot('y', -30) @ rot('z', -70)

    def funnel(P):
        Q = xf(P, M)
        r = np.hypot(Q[:, 0], Q[:, 2])
        prof = 0.12 + 0.35 * np.clip((Q[:, 1] + 0.1) / 0.6, 0, 1) ** 1.5
        shell = np.abs(r - prof) - 0.02
        return np.maximum(shell * 0.7, np.abs(Q[:, 1] - 0.2) - 0.32)

    def body(P):
        Q = xf(P, M)
        return cyl(Q + c(0, 0.3, 0), 0.16, 0.22, 0.04)

    def ribs(P):
        Q = xf(P, M)
        a = np.arctan2(Q[:, 2], Q[:, 0])
        aa = a - (np.pi / 4) * np.round(a / (np.pi / 4))
        r = np.hypot(Q[:, 0], Q[:, 2])
        q = np.stack([r * np.cos(aa), Q[:, 1], r * np.sin(aa)], -1)
        prof = 0.12 + 0.35 * np.clip((Q[:, 1] + 0.1) / 0.6, 0, 1) ** 1.5
        return np.maximum(np.maximum(np.abs(q[:, 2]) - 0.015, np.abs(q[:, 0] - prof) - 0.035), np.abs(Q[:, 1] - 0.2) - 0.32)

    def inner(P):
        Q = xf(P, M)
        return cyl(Q + c(0, 0.05, 0), 0.1, 0.03)
    return scene([(funnel, bm), (body, metal(GUNMETAL, 0.3)), (ribs, tm), (inner, glow(glow_col, 1.2))], glow_=1.2)


def collector(seed, line=None, mk2=False):
    bm, tm, _ = housing_mats(line, mk2)

    def panels(P):
        d = None
        for k in range(5):
            Q = (P - c(0, -0.2, 0)) @ rot('y', -60 + k * 30).T @ rot('x', -30).T
            v = box(Q - c(0, 0.0, 0.45), (0.13, 0.012, 0.32), 0.01)
            d = v if d is None else np.minimum(d, v)
        return d

    def hub(P):
        Q = P - c(0, -0.2, 0)
        return np.minimum(cyl(Q, 0.2, 0.12, 0.04), sphere(Q - c(0, 0.15, 0), 0.12))

    def m(p, n, v):
        cells = (np.abs(np.sin(p[:, 0] * 40)) < 0.92) & (np.abs(np.sin(p[:, 2] * 40)) < 0.92)
        top = n[:, 1] > 0.3
        alb = np.where((cells & top)[:, None], c(0.05, 0.08, 0.25), c(*GOLD) * 0.9)
        return dict(albedo=alb, metal=np.where(cells & top, 0.3, 1.0), rough=np.where(cells & top, 0.08, 0.25))
    return scene([(panels, m), (hub, bm)], cam=(0, 1.5, 3.2))


def rod(P, a, b, r):
    """A round bar from a to b."""
    ab = b - a
    t = np.clip(((P - a) @ ab) / (ab @ ab), 0, 1)[:, None]
    return sphere(P - a - t * ab, r)


def harrow(seed, line=None, mk2=False, rows=1):
    """Long hooked tines on a yoke; `rows` 2 for the pair of them."""
    bm, tm, _ = housing_mats(line, mk2)
    M = rot('y', -38) @ rot('z', 14)
    at = [0.0] if rows == 1 else [-0.17, 0.17]
    xs = [-0.42, -0.21, 0.0, 0.21, 0.42]

    def body(P):
        Q = xf(P, M)
        return smin(cyl(along_z(Q + c(0, 0, 0.62)), 0.17, 0.2, 0.05), box(Q + c(0, 0, 0.36), (0.13, 0.12, 0.14), 0.04), 0.05)

    def yoke(P):
        Q = xf(P, M)
        return np.minimum.reduce([box(Q - c(0, y, -0.2), (0.52, 0.055, 0.06), 0.03) for y in at])

    def tines(P):
        Q = xf(P, M)
        return np.minimum.reduce([f for y in at for x in xs for f in (
            rod(Q, c(x, y, -0.18), c(x, y + 0.05, 0.52), 0.026),
            rod(Q, c(x, y + 0.05, 0.52), c(x, y - 0.12, 0.70), 0.018))])

    def tips(P):
        Q = xf(P, M)
        return np.minimum.reduce([sphere(Q - c(x, y + 0.05, 0.52), 0.036) for y in at for x in xs])
    return scene([(body, bm), (yoke, metal(GUNMETAL, 0.3)), (tines, tm), (tips, glow((1.5, 0.9, 2.8), 1.2))], glow_=1.2)


def thruster(seed, line=None, mk2=False, flame=(2.4, 1.1, 0.35), nozzles=1, big=False):
    """A bell nozzle (or a cluster) on a housing, its throat glowing."""
    bm, tm, gl = housing_mats(line, mk2)
    M = rot('x', 112) @ rot('y', 25)
    offs = [(0, 0)] if nozzles == 1 else [(np.cos(a) * 0.28, np.sin(a) * 0.28) for a in np.radians(np.arange(nozzles) * 360 / nozzles + 45)]
    s = 0.6 if nozzles > 1 else 1.0

    def bells(P):
        Q = xf(P, M)
        d = None
        for ox, oz in offs:
            q = (Q - c(ox, 0, oz)) / s
            r = np.hypot(q[:, 0], q[:, 2])
            prof = 0.16 + 0.22 * np.clip((-q[:, 1]) / 0.55, 0, 1) ** 1.6
            shell = np.maximum(np.abs(r - prof) - 0.025, np.abs(q[:, 1] + 0.27) - 0.28)
            v = shell * 0.7 * s
            d = v if d is None else np.minimum(d, v)
        return d

    def housing(P):
        Q = xf(P, M)
        h = cyl(Q - c(0, 0.22, 0), 0.38 if nozzles == 1 else 0.5, 0.2, 0.06)
        ring = cyl(Q - c(0, 0.48, 0), 0.25, 0.07, 0.03)
        return np.minimum(h, ring)

    def trim_f(P):
        Q = xf(P, M)
        return torus(Q - c(0, 0.08, 0), 0.38 if nozzles == 1 else 0.5, 0.03)

    def throat(P):
        Q = xf(P, M)
        return union(*[(lambda q, o=o: cyl((q - c(o[0], -0.05 * s, o[1])), 0.15 * s, 0.03 * s)) for o in offs])(Q)
    return scene([(bells, metal((0.4, 0.38, 0.36), 0.3)), (housing, bm), (trim_f, tm), (throat, glow(flame, 1.6))],
                 cam=(0, 1.0, 3.5), glow_=1.4)


def shield(seed, line=None, mk2=False, field=(0.4, 1.2, 2.6), projector=False):
    bm, tm, gl = housing_mats(line, mk2)

    def base(P):
        Q = P - c(0, -0.4, 0)
        return np.minimum(cyl(Q, 0.55, 0.08, 0.03), cyl(Q - c(0, 0.1, 0), 0.45, 0.04, 0.02))

    def emitters(P):
        Q = P - c(0, -0.3, 0)
        a = np.arctan2(Q[:, 2], Q[:, 0])
        aa = a - (np.pi / 3) * np.round(a / (np.pi / 3))
        r = np.hypot(Q[:, 0], Q[:, 2])
        q = np.stack([r * np.cos(aa) - 0.48, Q[:, 1], r * np.sin(aa)], -1)
        return box(q @ rot('z', 25).T - c(0, 0.12, 0), (0.05, 0.16, 0.05), 0.02)

    def dome(P):
        Q = P - c(0, -0.3, 0)
        if projector:
            return np.minimum(cyl(Q - c(0, 0.25, 0), 0.08, 0.25, 0.03), sphere(Q - c(0, 0.55, 0), 0.16))
        return np.maximum(sphere(Q, 0.4), -Q[:, 1])
    gv = c(*field)

    def mdome(p, n, v):
        Q = p - c(0, -0.3, 0)
        u = np.arctan2(Q[:, 2], Q[:, 0]) * 3
        w = Q[:, 1] * 9
        hexg = (np.abs(np.sin(u * 2 + np.floor(w) * 1.5)) < 0.15) | (np.abs(np.sin(w * np.pi)) < 0.12)
        rim = (1 - np.clip(np.sum(n * v, -1), 0, 1)) ** 2
        return dict(albedo=c(0.02, 0.03, 0.05), metal=0.2, rough=0.08,
                    emit=gv * (0.12 + 0.9 * hexg + 0.6 * rim)[:, None] * 0.6)
    return scene([(base, bm), (emitters, tm), (dome, mdome)], cam=(0, 1.1, 3.4), glow_=1.3)


def dish(seed, line=None, mk2=False, lamp=(0.4, 2.2, 1.2), array=False):
    bm, tm, gl = housing_mats(line, mk2)
    M = rot('x', -35) @ rot('y', -25)

    def bowl(P):
        Q = xf(P, M, (0, 0.05, 0))
        r = np.hypot(Q[:, 0], Q[:, 2])
        prof = 0.6 * (r / 0.55) ** 2 * 0.35 - 0.1
        shell = np.maximum(np.abs(Q[:, 1] - prof) - 0.025, r - 0.55)
        return shell * 0.8

    def mast(P):
        Q = xf(P, M, (0, 0.05, 0))
        feed = cyl(Q - c(0, 0.17, 0), 0.015, 0.2)
        legs = None
        for k in range(3):
            q = Q @ rot('y', k * 120).T
            v = cyl((q - c(0.25, 0.08, 0)) @ rot('z', 52).T, 0.012, 0.3)
            legs = v if legs is None else np.minimum(legs, v)
        yoke = cyl(P - c(0, -0.45, 0), 0.08, 0.3, 0.02)
        base = cyl(P - c(0, -0.72, 0), 0.32, 0.05, 0.02)
        return np.minimum.reduce([feed, legs, yoke, base])

    def lamp_f(P):
        Q = xf(P, M, (0, 0.05, 0))
        return sphere(Q - c(0, 0.38, 0), 0.05)
    parts = [(bowl, bm), (mast, tm), (lamp_f, glow(lamp, 1.4))]
    if array:
        def fins(P):
            Q = P - c(0, -0.55, 0)
            return np.minimum(box(Q - c(0.4, 0.1, 0), (0.02, 0.22, 0.12), 0.01), box(Q + c(0.4, -0.1, 0), (0.02, 0.22, 0.12), 0.01))
        parts.append((fins, tm))
    return scene(parts, cam=(0, 0.9, 3.6), glow_=1.2)


def computer(seed, line=None, mk2=False, lamp=(0.4, 1.4, 2.4), lens=False):
    """A sealed electronics module: a box with a heat sink, a lit status strip and a port."""
    bm, tm, gl = housing_mats(line, mk2)
    M = rot('y', 30)

    def body(P):
        Q = xf(P, M)
        return box(Q, (0.55, 0.22, 0.4), 0.05)

    def sink(P):
        Q = xf(P, M) - c(0, 0.28, 0)
        fx = Q[:, 0] - 0.07 * np.clip(np.round(Q[:, 0] / 0.07), -6, 6)
        return box(np.stack([fx, Q[:, 1], Q[:, 2]], -1), (0.012, 0.07, 0.32), 0.005)

    def strip(P):
        Q = xf(P, M)
        if lens:
            return sphere((Q - c(0, 0, 0.41)) * c(1, 1, 2.5), 0.14) / 2.5
        return box(Q - c(-0.1, -0.05, 0.4), (0.3, 0.025, 0.02), 0.01)

    def port(P):
        Q = xf(P, M)
        bezel = cyl(along_z(Q - c(0, 0, 0.4)), 0.17, 0.04, 0.02) if lens else box(Q - c(0.38, 0.06, 0.4), (0.08, 0.06, 0.03), 0.01)
        return bezel
    return scene([(body, bm), (sink, metal(STEEL, 0.3)), (strip, glow(lamp, 1.3)), (port, tm)], cam=(0, 1.2, 3.4), glow_=1.2)


def antenna(seed, line=None, mk2=False, lamp=(2.2, 1.4, 0.4)):
    bm, tm, gl = housing_mats(line, mk2)

    def base(P):
        return box(xf(P, rot('y', 30), (0, -0.55, 0)), (0.35, 0.12, 0.3), 0.04)

    def mast(P):
        Q = P - c(0, -0.1, 0)
        m = cyl(Q, 0.035, 0.45, 0.01)
        bars = None
        for y, w in ((0.05, 0.35), (0.2, 0.26), (0.33, 0.18)):
            v = cyl(along_x(Q - c(0, y, 0)) @ rot('x', 30).T, 0.015, w)
            bars = v if bars is None else np.minimum(bars, v)
        dsh = np.maximum(np.abs(sphere(Q - c(0.18, -0.12, 0.1), 0.22)) - 0.012, (Q - c(0.18, -0.12, 0.1)) @ norm(c(-1, 0, -0.5)) + 0.05)
        return np.minimum.reduce([m, bars, dsh])

    def lamp_f(P):
        return sphere(P - c(0, 0.38, 0), 0.05)
    return scene([(base, bm), (mast, tm), (lamp_f, glow(lamp, 1.6))], glow_=1.3)

# ======================================================================== constructs


def hull(seed, col=(0.42, 0.44, 0.47), accent=(0.75, 0.25, 0.08), length=1.0, width=1.0, engines=2, wings=0.0, engine=(0.6, 1.4, 2.6)):
    R = rng(seed)
    M = rot('y', 35) @ rot('x', -6)
    nose = R.uniform(0.35, 0.55)

    def body(P):
        Q = xf(P, M) / c(length, 1, 1)
        e = sphere(Q * c(0.45, 2.1 / width, 1.05 / width), 0.42) / 2.1
        e = smin(e, sphere((Q - c(nose, 0, 0)) * c(0.38, 2.6, 1.6), 0.3) / 2.6, 0.05)
        fin = np.maximum(box((Q - c(-0.2, 0.25, 0)) @ rot('z', -18), (0.32, 0.12, 0.015), 0.01), -(Q[:, 1] - 0.18))
        d = np.minimum(e, fin)
        if wings > 0:
            wg = box((Q - c(-0.25, -0.02, 0)) @ rot('y', 0).T, (0.25, 0.018, 0.45 * wings), 0.01)
            wg = np.maximum(wg, (Q[:, 0] + 0.25) + np.abs(Q[:, 2]) * 0.5 - 0.3)
            d = np.minimum(d, wg)
        zs = [0] if engines == 1 else list(np.linspace(-0.27, 0.27, engines) * width)
        nac = None
        for z in zs:
            v = cyl(along_x(Q - c(-0.62, -0.02, z)), 0.08, 0.28, 0.03)
            nac = v if nac is None else np.minimum(nac, v)
        return smin(d, nac, 0.06) * min(length, 1)

    def eng(P):
        Q = xf(P, M) / c(length, 1, 1)
        zs = [0] if engines == 1 else list(np.linspace(-0.27, 0.27, engines) * width)
        return union(*[(lambda q, z=z: cyl(along_x(q - c(-0.9, -0.02, z)), 0.055, 0.01)) for z in zs])(Q) * min(length, 1)
    cv, av = c(*col), c(*accent)

    def m(p, n, v):
        Q = xf(p, M) / c(length, 1, 1)
        panel = np.floor(Q[:, 0] * 9) + np.floor(Q[:, 2] * 7) * 3.1 + np.floor(Q[:, 1] * 6) * 1.7
        h = np.modf(np.abs(np.sin(panel * 12.989 + seed) * 4375.5))[0]
        t = fbm(p * 16, 3)
        alb = cv * (0.75 + 0.3 * h + 0.15 * t)[:, None]
        alb = np.where(((np.abs(Q[:, 2]) < 0.025) & (Q[:, 1] > 0))[:, None], av, alb)
        alb = alb * np.where(np.abs(np.sin(Q[:, 0] * 18)) < 0.09, 0.45, 1.0)[:, None]
        return dict(albedo=alb, metal=0.85, rough=0.3 + 0.15 * h)
    return scene([(body, m), (eng, glow(engine, 1.6))], cam=(0, 0.95, 3.3), glow_=1.2)


def drone(seed, col=(0.3, 0.32, 0.36), eye=(2.4, 0.4, 0.2)):
    def body(P):
        return sphere(P * c(1, 1.4, 1), 0.32) / 1.4

    def arms(P):
        d = None
        for k in range(4):
            Q = P @ rot('y', 45 + k * 90).T
            arm = box(Q - c(0.35, 0, 0), (0.22, 0.03, 0.04), 0.015)
            rotor = cyl(Q - c(0.6, 0.02, 0), 0.18, 0.02, 0.01)
            rotor = np.maximum(rotor, -cyl(Q - c(0.6, 0.02, 0), 0.15, 0.05))
            d = np.minimum(arm, rotor) if d is None else np.minimum.reduce([d, arm, rotor])
        gun = cyl(along_x((P - c(0.2, -0.2, 0)) @ rot('y', -30).T), 0.03, 0.25, 0.01)
        return np.minimum(d, gun)

    def eye_f(P):
        return sphere((P - c(0.24, 0.02, 0.14)) * c(2, 1, 1), 0.08) / 2
    return scene([(body, paint(col, 0.3, metal_=0.5)), (arms, metal(STEEL, 0.3)), (eye_f, glow(eye, 1.6))], cam=(0, 1.2, 3.4), glow_=1.2)


def familiar(seed, col=(0.16, 0.14, 0.2), eye=(2.6, 0.3, 1.0)):
    """One great eye held between two prongs."""
    M = rot('y', -34) @ rot('x', 12)

    def body(P):
        Q = xf(P, M)
        ball = smin(sphere(Q, 0.3), cyl(along_z(Q + c(0, 0, 0.36)), 0.15, 0.2, 0.05), 0.08)
        return np.maximum(ball, -sphere(Q - c(0, 0, 0.3), 0.2))

    def prongs(P):
        Q = xf(P, M)
        Q = np.stack([np.abs(Q[:, 0]), Q[:, 1], Q[:, 2]], axis=1)
        knee = c(0.5, 0.04, 0.1)
        return union(lambda A: rod(A, c(0.2, 0, -0.3), knee, 0.065), lambda A: rod(A, knee, c(0.3, 0, 0.72), 0.045))(Q)

    def eye_f(P):
        return sphere(xf(P, M) - c(0, 0, 0.2), 0.15)
    return scene([(body, paint(col, 0.3, metal_=0.6)), (prongs, metal(STEEL, 0.28)), (eye_f, glow(eye, 1.6))],
                 cam=(0, 0.8, 3.4), glow_=1.4)


def crows(seed, col=(0.05, 0.05, 0.06), eye=(2.4, 1.4, 0.2)):
    """Three winged drones in a flock."""
    flock = [(c(-0.52, 0.02, 0.1), -20, 0.8), (c(0.42, 0.42, -0.35), -32, 0.72), (c(0.45, -0.38, 0.35), -12, 0.95)]

    def each(shape):
        def f(P):
            return np.minimum.reduce([shape(xf(P - at, rot('y', turn) @ rot('x', 24)) / size) * size for at, turn, size in flock])
        return f

    def bird(Q):
        Q = np.stack([np.abs(Q[:, 0]), Q[:, 1], Q[:, 2]], axis=1)
        trunk = sphere(Q * c(1, 1.1, 0.5), 0.12)
        elbow = c(0.3, 0.15, 0.06)
        wing = np.minimum(rod(Q * c(1, 2.4, 0.45), c(0, 0, 0), elbow * c(1, 2.4, 0.45), 0.055) / 2.4,
                          rod(Q * c(1, 2.4, 0.45), elbow * c(1, 2.4, 0.45), c(0.56, 0, -0.1), 0.035) / 2.4)
        return smin(trunk, wing, 0.04)

    def beak(Q):
        return rod(Q, c(0, 0.0, 0.2), c(0, -0.06, 0.4), 0.03)

    def eyes(Q):
        Q = np.stack([np.abs(Q[:, 0]), Q[:, 1], Q[:, 2]], axis=1)
        return sphere(Q - c(0.06, 0.07, 0.16), 0.032)
    return scene([(each(bird), paint(col, 0.35, metal_=0.6)), (each(beak), metal(BRASS, 0.3)), (each(eyes), glow(eye, 1.6))],
                 cam=(0, 0.9, 3.4), glow_=1.2)


def lamps(seed, lamp=(1.5, 1.9, 2.3)):
    """Two hooded lights in iron cages."""
    at = [(c(-0.36, 0.16, -0.1), 0.95), (c(0.4, -0.16, 0.15), 1.1)]

    def each(shape):
        def f(P):
            return np.minimum.reduce([shape(xf(P - p, rot('z', 8) @ rot('x', 10)) / size) * size for p, size in at])
        return f

    def hood(Q):
        r = np.hypot(Q[:, 0], Q[:, 2])
        wide = 0.06 + 0.24 * np.clip((0.44 - Q[:, 1]) / 0.2, 0, 1)
        return np.maximum((r - wide) * 0.65, np.abs(Q[:, 1] - 0.33) - 0.11)

    def cage(Q):
        a = np.arctan2(Q[:, 2], Q[:, 0])
        k = np.pi / 3
        a = (a + k / 2) % k - k / 2
        r = np.hypot(Q[:, 0], Q[:, 2])
        B = np.stack([r * np.cos(a), Q[:, 1], r * np.sin(a)], axis=1)
        bars = rod(B, c(0.24, 0.22, 0), c(0.2, -0.3, 0), 0.02)
        foot = np.maximum(r - 0.25, np.abs(Q[:, 1] + 0.33) - 0.035)
        hook = np.hypot(np.hypot(Q[:, 0], Q[:, 1] - 0.5) - 0.07, Q[:, 2]) - 0.018
        return np.minimum(np.minimum(bars, foot), hook)

    def light(Q):
        return sphere((Q - c(0, -0.04, 0)) * c(1, 0.7, 1), 0.11)
    return scene([(each(hood), metal((0.16, 0.16, 0.17), 0.45)), (each(cage), metal(BRASS, 0.35)), (each(light), glow(lamp, 1.8))],
                 cam=(0, 0.3, 3.4), glow_=1.4)


def casket(seed, eye=(2.4, 1.5, 0.6)):
    """A dark casket carried between two bearers."""
    R = rot('y', 38) @ rot('x', -30)
    # its outline from above, head to foot: (z, half width)
    plan = ((-0.95, 0.24), (-0.4, 0.4), (0.95, 0.2))

    def half(z):
        return np.interp(z, [p[0] for p in plan], [p[1] for p in plan])

    def slab(P, y, tall, grow):
        Q = xf(P, R)
        side = (np.abs(Q[:, 0]) - half(Q[:, 2]) - grow) * 0.92
        return np.maximum(np.maximum(side, np.abs(Q[:, 2]) - 0.95 - grow), np.abs(Q[:, 1] - y) - tall)

    def wood(P): return np.minimum(slab(P, -0.06, 0.2, 0), slab(P, 0.2, 0.05, 0.05)) - 0.01

    def brass(P):
        Q = xf(P, R)
        z = (0.45 - Q[:, 2]) / 1.05 - 0.02  # a flame laid along the lid, foot to head
        wide = 0.24 * np.sqrt(np.clip(z * 3.2, 0, 1)) * np.clip((1 - z) * 1.35, 0, 1) ** 1.3
        seal = np.maximum((np.abs(Q[:, 0]) - wide) * 0.6, np.maximum(np.abs(Q[:, 1] - 0.265) - 0.02, (np.abs(z - 0.45) - 0.45) * 0.6))
        A = np.stack([np.abs(Q[:, 0]), Q[:, 1], Q[:, 2]], axis=1)
        bars = np.minimum.reduce([rod(A, c(0.3, 0, z), c(0.62, 0.02, z), 0.032) for z in (-0.5, 0.0, 0.5)])
        return np.minimum(seal, bars)

    def bearers(P):
        Q = xf(P, R)
        A = np.stack([np.abs(Q[:, 0]), Q[:, 1], Q[:, 2]], axis=1)
        return box(A - c(0.7, 0.04, 0), c(0.09, 0.12, 0.78)) - 0.02

    def eyes(P):
        Q = xf(P, R)
        A = np.stack([np.abs(Q[:, 0]), Q[:, 1], np.abs(Q[:, 2])], axis=1)
        return box(A - c(0.7, 0.05, 0.8), c(0.05, 0.05, 0.02))
    return scene([(wood, metal((0.13, 0.11, 0.10), 0.4)), (brass, metal(BRASS, 0.3)), (bearers, metal((0.3, 0.31, 0.33), 0.45)),
                  (eyes, glow(eye, 1.5))], cam=(0, 0.3, 3.9), glow_=0.8)


def workers(seed, kind='pick', many=False):
    """Harvesting drones: a pair, or six racked in rows. Each has a pick, a net or a spade."""
    body_col, trim_col, lamp = {
        'pick': ((0.62, 0.36, 0.07), STEEL, (2.6, 1.3, 0.35)),
        'net': ((0.32, 0.4, 0.47), BRASS, (0.8, 1.5, 2.6)),
        'spade': ((0.12, 0.125, 0.13), BRASS, (0.4, 2.2, 1.9)),
    }[kind]
    # (the picks show from above)
    turn = rot('x', 62) @ rot('y', -24) if kind == 'pick' else rot('y', -32) @ rot('x', 20)
    if many:
        at = [(c(x, y, -0.05 * i), 0.62) for i, (x, y) in enumerate([(-0.62, 0.36), (0, 0.36), (0.62, 0.36), (-0.62, -0.36), (0, -0.36), (0.62, -0.36)])]
    else:
        at = [(c(-0.4, 0.2, -0.1), 1.0), (c(0.4, -0.2, 0.15), 1.0)]

    def each(shape):
        def f(P):
            return np.minimum.reduce([shape(xf(P - p, turn) / size) * size for p, size in at])
        return f

    def mirrored(Q):
        return np.stack([np.abs(Q[:, 0]), Q[:, 1], Q[:, 2]], axis=1)

    def hull(Q):
        if kind == 'spade':
            return box(Q - c(0, 0.02, -0.14), c(0.17, 0.13, 0.26), 0.04)
        if kind == 'net':
            return sphere(Q - c(0, 0, -0.2), 0.24)
        return sphere((Q - c(0, 0, -0.1)) * c(1.1, 1.4, 0.8), 0.25) * 0.72

    def tool(Q):
        if kind == 'spade':
            blade = box(xf(Q - c(0, -0.1, 0.32), rot('x', 18)), c(0.21, 0.018, 0.16), 0.015)
            pole = rod(Q, c(0.1, 0.14, 0), c(0.1, 0.36, 0.08), 0.02)
            return np.minimum(np.minimum(blade, rod(Q, c(0, 0, 0.05), c(0, -0.08, 0.3), 0.035)), pole)
        if kind == 'net':
            ring = np.hypot(np.hypot(Q[:, 0], Q[:, 1]) - 0.33, Q[:, 2] - 0.26) - 0.03
            M = np.abs(Q)
            ribs = rod(np.stack([M[:, 0], M[:, 1], Q[:, 2]], axis=1), c(0.12, 0.12, -0.05), c(0.233, 0.233, 0.26), 0.018)
            return np.minimum(ring, ribs)
        M = mirrored(Q)
        return np.minimum(rod(M, c(0.14, 0, 0.05), c(0.33, 0.04, 0.2), 0.045), rod(M, c(0.33, 0.04, 0.2), c(0.13, -0.02, 0.48), 0.025))

    def eye(Q):
        if kind == 'spade':
            return sphere(Q - c(0.1, 0.38, 0.09), 0.055)
        return sphere(Q - (c(0, 0, 0.05) if kind == 'net' else c(0, 0.02, 0.18)), 0.075)
    return scene([(each(hull), paint(body_col, 0.5, metal_=0.3)), (each(tool), metal(trim_col, 0.35)), (each(eye), glow(lamp, 1.6))],
                 cam=(0, 0.5, 3.4), glow_=1.2)


def grotesques(seed, col=(0.2, 0.19, 0.18), eye=(2.6, 0.7, 0.2)):
    """Two eared stone heads, side by side, on one plinth."""
    heads = [(c(-0.4, 0.04, 0.02), -12), (c(0.4, 0.04, 0.02), 12)]

    def each(shape):
        def f(P):
            return np.minimum.reduce([shape(xf(P - at, rot('y', turn) @ rot('x', 8))) for at, turn in heads])
        return f

    def head(Q):
        Q = np.stack([np.abs(Q[:, 0]), Q[:, 1], Q[:, 2]], axis=1)
        skull = smin(sphere(Q * c(1, 0.95, 1), 0.23), box(Q - c(0, -0.15, 0.13), c(0.13, 0.09, 0.16), 0.05), 0.07)
        mouth = rod(Q, c(0, -0.17, 0.32), c(0.15, -0.13, 0.22), 0.022)
        skull = np.maximum(skull, -mouth)
        brow = rod(Q, c(0.02, 0.05, 0.25), c(0.21, 0.16, 0.12), 0.05)
        ear = np.minimum(rod(Q, c(0.2, 0.1, -0.02), c(0.33, 0.24, -0.04), 0.07), rod(Q, c(0.33, 0.24, -0.04), c(0.39, 0.4, -0.04), 0.035))
        horn = np.minimum(ear, rod(Q, c(0.08, 0.2, 0.08), c(0.11, 0.36, 0.04), 0.045))
        neck = rod(Q, c(0, -0.1, -0.1), c(0, -0.42, -0.12), 0.17)
        return smin(np.minimum(smin(skull, brow, 0.03), horn), neck, 0.06)

    def plinth(P):
        return box(P - c(0, -0.5, -0.04), c(0.78, 0.1, 0.3), 0.03)

    def eyes(Q):
        Q = np.stack([np.abs(Q[:, 0]), Q[:, 1], Q[:, 2]], axis=1)
        return sphere(Q - c(0.1, 0.0, 0.225), 0.042)
    return scene([(each(head), paint(col, 0.85)), (plinth, metal(STEEL, 0.4)), (each(eyes), glow(eye, 1.6))],
                 cam=(0, 0.6, 3.4), glow_=1.2)


def choir(seed, col=(0.62, 0.48, 0.22), voice=(0.6, 2.2, 1.8)):
    """Four small bells hung together, each lit from inside."""
    bells = [(c(-0.42, 0.22, -0.1), 0.62), (c(0.36, 0.3, -0.2), 0.7), (c(-0.2, -0.3, 0.2), 0.78), (c(0.5, -0.26, 0.1), 0.6)]

    def each(shape):
        def f(P):
            return np.minimum.reduce([shape(xf(P - at, rot('x', 22) @ rot('z', 10)) / size) * size for at, size in bells])
        return f

    def bell_(Q):
        r = np.hypot(Q[:, 0], Q[:, 2])
        lip = 0.16 + 0.2 * np.clip((0.3 - Q[:, 1]) / 0.6, 0, 1) ** 1.6
        shell = np.abs(r - lip) - 0.025
        return np.maximum(shell * 0.7, np.abs(Q[:, 1]) - 0.3)

    def cap(Q):
        return smin(sphere((Q - c(0, 0.3, 0)) * c(1, 1.6, 1), 0.17), sphere(Q - c(0, 0.44, 0), 0.06), 0.03)

    def tongue(Q):
        return sphere(Q - c(0, -0.26, 0), 0.1)
    return scene([(each(bell_), metal(col, 0.3)), (each(cap), metal(col, 0.3)), (each(tongue), glow(voice, 1.6))],
                 cam=(0, 0.5, 3.4), glow_=1.3)


def station(seed, col=(0.6, 0.62, 0.66), lights=(2.2, 1.5, 0.6)):
    M = rot('x', 22) @ rot('z', 10)

    def ring(P):
        Q = xf(P, M)
        r = torus(Q, 0.62, 0.08)
        spokes = None
        for k in range(4):
            q = Q @ rot('y', k * 45).T
            v = box(q, (0.62, 0.025, 0.025), 0.01)
            spokes = v if spokes is None else np.minimum(spokes, v)
        hub = cyl(Q, 0.16, 0.32, 0.05)
        arm = box(Q - c(0, 0.0, 0), (0.05, 0.05, 0.05))
        return np.minimum.reduce([r, spokes, hub, arm])

    def lamps(P):
        Q = xf(P, M)
        a = np.arctan2(Q[:, 2], Q[:, 0])
        aa = a - (np.pi / 6) * np.round(a / (np.pi / 6))
        r = np.hypot(Q[:, 0], Q[:, 2])
        return np.linalg.norm(np.stack([r * np.cos(aa) - 0.62, Q[:, 1] - 0.07, r * np.sin(aa)], -1), axis=-1) - 0.022
    return scene([(ring, metal(col, 0.3)), (lamps, glow(lights, 1.6))], glow_=1.2)


def kit(seed, col=(0.75, 0.45, 0.1), accent=(0.1, 0.1, 0.1), lamp=(2.2, 1.4, 0.3), tower='refinery'):
    """An outpost kit: a crate with the outpost's top folded on it."""
    def tow(Q):
        if tower == 'refinery':
            return np.minimum(cyl(Q - c(-0.3, 0.6, 0), 0.12, 0.2, 0.02), cyl(Q - c(-0.05, 0.56, 0.1), 0.09, 0.15, 0.02))
        return box(Q - c(-0.2, 0.56, 0), (0.25, 0.14, 0.2), 0.03)

    def lamp_f(Q):
        return sphere(Q - c(0.45, 0.5, 0.2), 0.05)

    def mast(Q):
        return cyl(Q - c(0.45, 0.45, 0.2), 0.02, 0.05)
    return crate(seed, col, accent, size=(0.7, 0.4, 0.45), light=lamp,
                 extra=[(tow, metal(STEEL, 0.3)), (lamp_f, glow(lamp, 1.5)), (mast, metal(STEEL, 0.3))])


def coin(seed, col=GOLD):
    M = rot('x', 65) @ rot('z', 15)

    def f(P):
        Q = xf(P, M)
        d = cyl(Q, 0.6, 0.06, 0.03)
        groove = np.abs(np.hypot(Q[:, 0], Q[:, 2]) - 0.45) - 0.02
        return np.maximum(d, -np.maximum(groove, -(np.abs(Q[:, 1]) - 0.045)))

    def m(p, n, v):
        Q = xf(p, M)
        edge = np.abs(Q[:, 1]) < 0.05
        knurl = (np.sin(np.arctan2(Q[:, 2], Q[:, 0]) * 90) > 0) & edge
        return dict(albedo=c(*col) * np.where(knurl, 0.7, 1.0)[:, None], metal=1.0, rough=0.18)
    return scene([(f, m)], cam=(0, 1.0, 3.3))

# ======================================================================== the lore's own things

IRON = (0.10, 0.11, 0.125)
SLATE = (0.075, 0.095, 0.125)
OLD_BRASS = (0.62, 0.43, 0.2)
BRIGHT_BRASS = (0.9, 0.68, 0.36)
FIRE = (2.6, 2.35, 1.95)


def slate(rough=0.16):
    """Remnant: wet slate."""
    return crystal(SLATE, metal_=0.35, rough=rough)


def turned(P, radius, lo, hi):
    """A solid turned on the y axis: `radius(y)` between heights `lo` and `hi`."""
    y = P[:, 1]
    return np.maximum((np.hypot(P[:, 0], P[:, 2]) - radius(y)) * 0.6, np.maximum(lo - y, y - hi))


def bar(P, a, b, r):
    return rod(P, np.array(a, float), np.array(b, float), r)


def rough_block(seed, n, r):
    """A lump cut by `n` planes facing every way, about `r` from its middle."""
    R = rng(seed)
    ns = [tuple(v) for v in R.normal(size=(n, 3))]
    ds = r * (0.86 + 0.2 * R.random(n))
    return lambda P: planes(P, ns, ds)


def bell(seed):
    """A brass bell with a lit clapper."""
    def radius(y):
        return 0.36 + 0.40 * np.exp(-(y + 0.62) * 4.6)

    def body(P):
        crown = np.maximum(sphere(P - c(0, 0.34, 0), 0.40), 0.34 - P[:, 1])
        d = np.minimum(turned(P, radius, -0.62, 0.36), crown)
        return np.maximum(d, -turned(P, lambda y: radius(y) - 0.07, -1, 0.3))

    def bands(P):
        return np.minimum(torus(P - c(0, -0.36, 0), 0.505, 0.028), torus(P - c(0, 0.22, 0), 0.375, 0.024))

    def yoke(P):
        return np.minimum(torus(along_z(P - c(0, 0.86, 0)), 0.13, 0.045), cyl(P - c(0, 0.72, 0), 0.12, 0.04, 0.02))

    def clapper(P):
        return np.minimum(sphere(P - c(0, -0.70, 0), 0.15), cyl(P - c(0, -0.3, 0), 0.03, 0.35))
    return scene([(body, metal(OLD_BRASS, 0.26, 0.25)), (bands, metal(BRIGHT_BRASS, 0.18)), (yoke, metal(IRON, 0.4)),
                  (clapper, glow(FIRE, 0.9, 0.1))], cam=(0.5, -0.15, 3.4))


def censer(seed):
    """A pierced brass bowl on three chains, lit inside."""
    mid = c(0, -0.32, 0)

    def bowl(P):
        Q = P - mid
        return np.maximum(np.maximum(sphere(Q, 0.52), Q[:, 1] + 0.03), -sphere(Q, 0.45))

    def lid(P):
        Q = P - mid
        d = np.maximum(np.maximum(sphere(Q * c(1, 0.85, 1), 0.5), 0.03 - Q[:, 1]), -sphere(Q * c(1, 0.85, 1), 0.44))
        step = np.pi / 4
        a = (np.arctan2(Q[:, 2], Q[:, 0]) + step / 2) % step - step / 2
        hole = np.hypot(a * np.hypot(Q[:, 0], Q[:, 2]) * 1.5, (Q[:, 1] - 0.24) * 0.75) - 0.105
        return np.maximum(d, -hole) * 0.8

    def trim(P):
        return np.minimum(torus(P - mid, 0.52, 0.04),
                          np.minimum(cyl(P - mid - c(0, -0.56, 0), 0.2, 0.05, 0.02), sphere(P - c(0, 0.27, 0), 0.075)))

    def chains(P):
        d = torus(along_z(P - c(0, 0.93, 0)), 0.09, 0.03)
        for t in (0.5, 2.6, 4.7):
            d = np.minimum(d, bar(P, (0.52 * np.cos(t), -0.32, 0.52 * np.sin(t)), (0, 0.86, 0), 0.022))
        return d

    def fire(P):
        return sphere(P - mid - c(0, 0.02, 0), 0.36)
    brass = metal(OLD_BRASS, 0.28, 0.2)
    return scene([(bowl, brass), (lid, brass), (trim, metal(BRIGHT_BRASS, 0.18)), (chains, metal(IRON, 0.35)),
                  (fire, glow(FIRE, 0.8, 0.5))], cam=(0.4, 0.5, 3.4))


def coal(seed, crack=1.0, bands=False, fire=FIRE):
    """An ember: gatefire sealed in a lump of remnant, showing at the cracks.
    `bands` binds it in brass."""
    lump = rough_block(11, 22, 0.74)

    def shell(P):
        w = 0.05 * crack * (1 + 0.9 * np.sin(P[:, 0] * 4 + 1) * np.sin(P[:, 1] * 5))
        a = np.abs(P @ norm(c(0.8, 0.55, 0.35)) + 0.10 * np.sin(P[:, 1] * 6)) - w
        b = np.abs(P @ norm(c(-0.45, 0.8, 0.3)) - 0.12 + 0.08 * np.sin(P[:, 0] * 7)) - w * 0.8
        d = np.abs(P @ norm(c(0.2, -0.5, 0.9)) - 0.38 + 0.06 * np.sin(P[:, 0] * 8)) - w * 0.6
        return np.maximum(lump(P), -np.minimum(np.minimum(a, b), d)) * 0.8

    def core(P):
        return lump(P) + 0.045
    parts = [(shell, slate(0.2)), (core, glow(fire, 1.0, 0.5))]
    if bands:
        M = rot('z', 18)

        def straps(P):
            Q = P @ M
            return np.maximum(lump(P) - 0.03, np.minimum(np.abs(Q[:, 1] - 0.2) - 0.05, np.abs(Q[:, 1] + 0.24) - 0.05)) * 0.8
        parts.append((straps, metal(BRIGHT_BRASS, 0.2)))
    return scene(parts)


def slabs(seed, n=2, light=(1.2, 1.7, 2.0), bands=False, rough=0.12):
    """Remnant: slabs of wet slate leaning together, a thin light where they
    meet. `bands` binds them in brass."""
    lean = [((-0.27, 0, 0), (0.17, 0.72, 0.36), -13, 24, 3), ((0.27, -0.08, 0.05), (0.14, 0.62, 0.33), 15, -12, 4),
            ((0.02, -0.34, 0.42), (0.30, 0.34, 0.12), 34, 30, 7)][:n]
    parts = []
    for at, half, tilt, turn, s in lean:
        M = rot('z', tilt) @ rot('y', turn)
        cut = rough_block(s, 10, 0.95)
        parts.append(lambda P, M=M, at=at, half=half, cut=cut: np.maximum(box(xf(P, M, at), half, 0.02), cut(P - c(*at)) - 0.02))

    def seam(P):
        return np.maximum(parts[0](P), parts[1](P)) - 0.055
    stone = slate(rough)
    out = [(f, stone) for f in parts] + [(seam, glow(light, 0.9, 0.3))]
    if bands:
        def hoop(y):
            return lambda P: np.maximum(np.minimum(parts[0](P), parts[1](P)) - 0.035, np.abs(P[:, 1] - y) - 0.045)
        out.append((union(hoop(0.18), hoop(-0.34)), metal(BRIGHT_BRASS, 0.2)))
    return scene(out)


def candles(seed, col=(0.78, 0.73, 0.60)):
    """A thick candle, run and burning."""
    def body(P):
        a = np.arctan2(P[:, 2], P[:, 0])
        y = P[:, 1]
        d = np.hypot(P[:, 0], P[:, 2]) - 0.40 - 0.03 * np.sin(a * 7) * (y > -0.6)
        d = np.maximum(d, np.maximum(-0.66 - y, y - 0.18 - 0.10 * np.sin(a * 2 + 0.6)))
        for t, run in ((0.6, 0.5), (1.6, 0.75), (2.5, 0.4), (4.6, 0.6)):
            x, z = np.cos(t), np.sin(t)
            d = smin(d, bar(P, (0.41 * x, 0.1, 0.41 * z), (0.43 * x, 0.1 - run, 0.43 * z), 0.055), 0.07)
        pool = box(P - c(0, -0.66, 0), (0.62, 0.05, 0.62), 0.04) + 0.02 * np.sin(a * 5)
        return smin(d, pool, 0.12) * 0.7

    def wick(P):
        return bar(P, (0, 0.1, 0), (0.02, 0.36, 0), 0.02)

    def flame(P):
        Q = P - c(0.01, 0.52, 0)
        y = Q[:, 1]
        d = np.hypot(np.hypot(Q[:, 0], Q[:, 2]), np.minimum(y, 0)) - 0.12 * np.clip(1 - y / 0.36, 0, 1)
        return np.maximum(d * 0.6, y - 0.33)
    return scene([(body, paint(col, 0.35, 0.15)), (wick, paint((0.02, 0.02, 0.02))), (flame, glow(FIRE, 1.0, 0.1))])


def lantern(seed):
    """Gatefire: a tall white flame in an iron basket."""
    def flame(P):
        Q = P - c(0, -0.12, 0)
        y = Q[:, 1]
        r = np.hypot(Q[:, 0] + 0.07 * np.sin(y * 5), Q[:, 2])
        return np.maximum((np.hypot(r, np.minimum(y, 0)) - 0.30 * np.clip(1 - y / 0.95, 0, 1) ** 0.8) * 0.5, y - 0.9)

    def basket(P):
        d = np.minimum(cyl(P - c(0, -0.66, 0), 0.36, 0.06, 0.02), cyl(P - c(0, -0.52, 0), 0.2, 0.1, 0.02))
        for t in np.arange(6) * np.pi / 3 + 0.3:
            x, z = np.cos(t), np.sin(t)
            d = np.minimum(d, bar(P, (0.24 * x, -0.62, 0.24 * z), (0.5 * x, -0.18, 0.5 * z), 0.035))
            d = np.minimum(d, bar(P, (0.5 * x, -0.18, 0.5 * z), (0.42 * x, 0.28, 0.42 * z), 0.03))
        return d

    def rings(P):
        return np.minimum(torus(P - c(0, -0.18, 0), 0.5, 0.04), torus(P - c(0, 0.28, 0), 0.42, 0.03))
    return scene([(flame, glow(FIRE, 1.0, 0.15)), (basket, metal(IRON, 0.35)), (rings, metal(OLD_BRASS, 0.25))])


def torpedo(seed, nose=None, trim=OLD_BRASS, crown=False):
    """One torpedo, climbing. `nose` colours the warhead (slate without);
    `crown` rings it with points."""
    M = rot('y', -32) @ rot('z', 24)

    def turn(f):
        return lambda P: f(P @ M.T)

    def body(P):
        return np.maximum(np.hypot(P[:, 1], P[:, 2]) - 0.24, np.abs(P[:, 0] + 0.12) - 0.62)

    def warhead(P):
        Q = P - c(0.5, 0, 0)
        return np.maximum(np.linalg.norm(Q * c(0.5, 1, 1), axis=-1) - 0.24, -Q[:, 0]) * 0.7

    def rings(P):
        d = np.minimum(torus(along_x(P - c(0.42, 0, 0)), 0.245, 0.03), torus(along_x(P - c(-0.45, 0, 0)), 0.245, 0.03))
        if crown:
            for t in np.arange(7) * 2 * np.pi / 7:
                y, z = np.cos(t), np.sin(t)
                d = np.minimum(d, bar(P, (0.42, 0.25 * y, 0.25 * z), (0.66, 0.31 * y, 0.31 * z), 0.028))
        return d

    def fins(P):
        x = P[:, 0]
        blade = np.minimum(np.abs(P[:, 1]), np.abs(P[:, 2])) - 0.025
        span = np.hypot(P[:, 1], P[:, 2]) - 0.52 + 0.55 * np.clip(x + 0.62, 0, 1)
        return np.maximum(np.maximum(blade, span), np.maximum(-0.86 - x, x + 0.35)) * 0.7

    def jet(P):
        return cyl(along_x(P - c(-0.8, 0, 0)), 0.16, 0.05)
    return scene([(turn(body), metal((0.3, 0.32, 0.36), 0.32)), (turn(warhead), metal(nose, 0.25) if nose else slate()),
                  (turn(rings), metal(trim, 0.22)), (turn(fins), metal(IRON, 0.35)), (turn(jet), glow(FIRE, 0.9, 0.1))])


def rockets(seed, nose=(0.7, 0.12, 0.08), trim=OLD_BRASS):
    """Three small rockets side by side in a clip, noses up."""
    M = rot('z', -40) @ rot('x', 60)
    at = (-0.42, 0.0, 0.42)

    def each(f):
        def d(P):
            Q = P @ M.T
            out = None
            for i, z in enumerate(at):
                e = f(Q - c(0.12 * (i == 1), 0, z))
                out = e if out is None else np.minimum(out, e)
            return out
        return d

    def body(P):
        return np.maximum(np.hypot(P[:, 1], P[:, 2]) - 0.14, np.abs(P[:, 0]) - 0.55)

    def warhead(P):
        Q = P - c(0.55, 0, 0)
        return np.maximum(np.linalg.norm(Q * c(0.42, 1, 1), axis=-1) - 0.14, -Q[:, 0]) * 0.6

    def fins(P):
        blade = np.minimum(np.abs(P[:, 1]), np.abs(P[:, 2])) - 0.018
        span = np.hypot(P[:, 1], P[:, 2]) - 0.2
        return np.maximum(np.maximum(blade, span), np.maximum(-0.66 - P[:, 0], P[:, 0] + 0.4)) * 0.7

    def clip(P):
        Q = P @ M.T
        return box(Q - c(-0.05, 0, 0), (0.07, 0.19, 0.62), 0.04)
    return scene([(each(body), metal((0.34, 0.35, 0.36), 0.35)), (each(warhead), metal(nose, 0.3)),
                  (each(fins), metal(IRON, 0.35)), (clip, metal(trim, 0.28))])


def ledger(seed, col=(0.02, 0.02, 0.024)):
    """A thick clasped book, a wax seal on its cover."""
    M = rot('x', -48) @ rot('y', -22)

    def at(f):
        return lambda P: f(P @ M.T)

    def cover(P):
        lids = np.minimum(box(P - c(0, 0.2, 0), (0.62, 0.035, 0.8), 0.02), box(P - c(0, -0.2, 0), (0.62, 0.035, 0.8), 0.02))
        return np.minimum(lids, box(P - c(-0.62, 0, 0), (0.05, 0.235, 0.8), 0.04))

    def pages(P):
        return box(P - c(-0.02, 0, 0), (0.57, 0.17, 0.74), 0.01)

    def clasps(P):
        Q = np.abs(P)
        corners = np.maximum(box(P - c(0, 0.205, 0), (0.64, 0.045, 0.82), 0.02), 1.24 - Q[:, 0] - Q[:, 2])
        straps = box(np.stack([P[:, 0] - 0.55, P[:, 1], Q[:, 2] - 0.4], -1), (0.12, 0.26, 0.05), 0.02)
        return np.minimum(corners, straps)

    def seal(P):
        return cyl(P - c(0, 0.25, 0), 0.2, 0.03, 0.02)
    return scene([(at(cover), paint(col, 0.35)), (at(pages), paint((0.6, 0.55, 0.42), 0.7, 0.3)),
                  (at(clasps), metal(OLD_BRASS, 0.25)), (at(seal), paint((0.4, 0.03, 0.03), 0.25))])


def writ(seed, wax=(0.45, 0.02, 0.03), paper=(0.62, 0.56, 0.42)):
    """A signed contract: a rolled sheet tied with a cord, under a wax seal."""
    M = rot('z', 28) @ rot('y', 24)

    def at(f):
        return lambda P: f(P @ M.T)

    def roll_(P):
        r = np.hypot(P[:, 1], P[:, 2])
        a = np.arctan2(P[:, 2], P[:, 1])
        d = np.maximum(r - 0.27 - 0.03 * a / np.pi, np.abs(P[:, 0]) - 0.86)
        groove = np.abs((r - 0.03 * a / np.pi) % 0.09 - 0.045) - 0.012
        return np.maximum(d, -np.maximum(np.maximum(groove, 0.82 - np.abs(P[:, 0])), r - 0.25)) * 0.7

    def cord(P):
        return np.minimum(torus(along_x(P - c(0.07, 0, 0)), 0.305, 0.025), torus(along_x(P - c(-0.07, 0, 0)), 0.305, 0.025))

    def seal(P):
        Q = along_z(P - c(0, 0.02, 0.32))
        a = np.arctan2(Q[:, 2], Q[:, 0])
        d = cyl(Q, 0.25, 0.045, 0.03) - 0.02 * np.sin(a * 5 + 1)
        return np.maximum(d, -np.maximum(np.abs(np.hypot(Q[:, 0], Q[:, 2]) - 0.15) - 0.02, 0.03 - np.abs(Q[:, 1]))) * 0.7
    return scene([(at(roll_), paint(paper, 0.7, 0.3)), (at(cord), metal(OLD_BRASS, 0.3)), (at(seal), paint(wax, 0.22))])


def crown(seed):
    """An iron crown, brass at the rim, a light where a head would be."""
    def wall(P):
        a = np.arctan2(P[:, 2], P[:, 0])
        y = P[:, 1]
        step = 2 * np.pi / 7
        tip = np.abs((a % step) / step - 0.5) * 2
        r = np.hypot(P[:, 0], P[:, 2]) - 0.56 - 0.12 * (y + 0.4)
        return np.maximum(np.maximum(np.abs(r) - 0.035, -0.42 - y), y - 0.55 + 0.62 * (1 - tip)) * 0.6

    def rims(P):
        return np.minimum(torus(P - c(0, -0.40, 0), 0.565, 0.055), torus(P - c(0, -0.16, 0), 0.60, 0.028))

    def light(P):
        return sphere(P - c(0, -0.22, 0), 0.13)
    return scene([(wall, metal(IRON, 0.3)), (rims, metal(OLD_BRASS, 0.22)), (light, glow(FIRE, 0.9, 0.2))], cam=(0, 1.2, 3.6))


def pearl(seed):
    """A dark pearl in a ring of old brass, a thread of light round it."""
    def ball(P):
        return np.maximum(sphere(P, 0.62), 0.012 - np.abs(P @ norm(c(0.35, 0.9, 0.1)) - 0.16))

    def light(P):
        return sphere(P, 0.595)

    def ring(P):
        return torus(P - c(0, -0.62, 0), 0.34, 0.06)
    return scene([(ball, slate(0.06)), (light, glow((1.2, 1.7, 2.0), 1.0, 0.2)), (ring, metal(OLD_BRASS, 0.25))])


def eye(seed, mk2=False, iris=FIRE, slit=False):
    """A watching lens: a pale ball in a hooded iron socket. `slit` narrows the pupil."""
    look = norm(c(0.25, 0.18, 1.0))

    def aim(P):
        """Along the gaze, and the distance across it, sideways and up."""
        side = norm(np.cross(c(0, 1, 0), look))
        return P @ look, P @ side, P @ np.cross(look, side)

    def ball(P):
        return sphere(P, 0.5)

    def iris_f(P):
        a, x, y = aim(P)
        return np.maximum(np.maximum(sphere(P, 0.52), np.hypot(x, y) - 0.27), 0.2 - a)

    def pupil(P):
        a, x, y = aim(P)
        return np.maximum(np.maximum(sphere(P, 0.54), np.hypot(x * (3.2 if slit else 1), y * (0.75 if slit else 1)) - 0.14), 0.2 - a)

    def lids(P):
        a, x, y = aim(P)
        gap = 0.40 - 0.42 * x * x - np.abs(y)
        return np.maximum(np.maximum(sphere(P, 0.63), -sphere(P, 0.54)), np.minimum(gap, a + 0.05)) * 0.7

    def socket(P):
        a, x, y = aim(P)
        r = np.hypot(x, y)
        rim = np.hypot(r - 0.63, a + 0.02) - 0.055
        return np.minimum(rim, np.minimum(cyl(P - c(0, -0.76, 0), 0.34, 0.05, 0.02), cyl(P - c(0, -0.68, 0), 0.12, 0.1, 0.02)))
    return scene([(ball, paint((0.62, 0.6, 0.55), 0.12, 0.1)), (iris_f, glow(iris, 0.8, 0.5)), (pupil, paint((0.004, 0.004, 0.005), 0.08)),
                  (lids, metal(IRON, 0.3)), (socket, metal(BRIGHT_BRASS if mk2 else GUNMETAL, 0.25))], cam=(0, 0.5, 3.4))


def grip(seed):
    """An iron gauntlet closed round a gun's recoil cylinder."""
    M = rot('z', 16) @ rot('y', -20)

    def at(f):
        return lambda P: f(P @ M.T)

    def cylinder(P):
        return cyl(along_x(P), 0.21, 0.92, 0.03)

    def collars(P):
        return cyl(along_x(np.stack([np.abs(P[:, 0]) - 0.84, P[:, 1], P[:, 2]], -1)), 0.27, 0.07, 0.02)

    def curl(P, x, a0, a1, wide):
        """A finger round the cylinder, jointed, from angle a0 to a1 (0 front, 90 up)."""
        d = None
        turns = np.radians(np.linspace(a0, a1, 4))
        pts = [np.array([x, 0.335 * np.sin(t), 0.335 * np.cos(t)]) for t in turns]
        for a, b in zip(pts, pts[1:]):
            v = rod(P, a, b, wide)
            d = v if d is None else np.minimum(d, v)
        return d

    def fingers(P):
        d = None
        for x in (-0.36, -0.12, 0.12, 0.36):
            v = curl(P, x, 125, -65, 0.112)
            d = v if d is None else np.minimum(d, v)
        return np.minimum(d, bar(P, (0.52, -0.28, 0.1), (0.2, -0.36, 0.26), 0.11))

    def hand(P):
        back = box(P - c(0, 0.36, -0.26), (0.48, 0.14, 0.24), 0.08)
        return smin(back, box(P - c(0, 0.62, -0.5), (0.36, 0.24, 0.2), 0.08), 0.1)

    def cuff(P):
        knuckles = None
        for x in (-0.36, -0.12, 0.12, 0.36):
            v = sphere(P - c(x, 0.36, 0.13), 0.115)
            knuckles = v if knuckles is None else np.minimum(knuckles, v)
        return np.minimum(knuckles, box(P - c(0, 0.86, -0.6), (0.44, 0.08, 0.28), 0.05))
    return scene([(at(cylinder), metal((0.5, 0.52, 0.56), 0.2)), (at(collars), metal(OLD_BRASS, 0.22)), (at(fingers), metal(IRON, 0.3)),
                  (at(hand), metal(IRON, 0.32)), (at(cuff), metal(OLD_BRASS, 0.25))], cam=(0, 0.7, 3.7))


def runed(seed, light=FIRE, caps=GUNMETAL):
    """A six-sided core of slate between brass caps, a lit rune cut in each face."""
    M = rot('y', 12) @ rot('z', -8)
    sides = [norm(c(np.sin(a), 0, np.cos(a))) for a in np.radians(np.arange(6) * 60)]
    # strokes on a face, across and up
    runes = [(((0, -0.34), (0, 0.34)), ((0, 0.34), (0.17, 0.14)), ((0, 0.06), (0.17, -0.14))),
             (((-0.14, -0.34), (-0.14, 0.34)), ((0.14, -0.34), (0.14, 0.34)), ((-0.14, 0.12), (0.14, -0.12))),
             (((0, -0.34), (0, 0.34)), ((-0.17, 0.12), (0, 0.32)), ((0.17, 0.12), (0, 0.32)))]

    def column(P):
        return np.maximum(planes(P, sides, [0.46] * 6), np.abs(P[:, 1]) - 0.52)

    def cut_runes(P):
        d = np.full(len(P), 9.0)
        for i, side in enumerate(sides):
            u, w = P @ np.cross(c(0, 1, 0), side), P[:, 1]
            near = P @ side
            for (ax, ay), (bx, by) in runes[i % 3]:
                t = np.clip(((u - ax) * (bx - ax) + (w - ay) * (by - ay)) / ((bx - ax) ** 2 + (by - ay) ** 2), 0, 1)
                stroke = np.hypot(u - ax - t * (bx - ax), w - ay - t * (by - ay)) - 0.034
                d = np.minimum(d, np.maximum(stroke, 0.36 - near))
        return d

    def at(f):
        return lambda P: f(P @ M.T)

    def body(P):
        return np.maximum(column(P), -cut_runes(P)) * 0.8

    def ends(P):
        Q = np.stack([P[:, 0], np.abs(P[:, 1]) - 0.62, P[:, 2]], -1)
        return np.minimum(cyl(Q, 0.56, 0.08, 0.03), cyl(Q - c(0, 0.13, 0), 0.3, 0.06, 0.02))
    return scene([(at(body), slate(0.2)), (at(lambda P: column(P) + 0.04), glow(light, 1.0, 0.2)), (at(ends), metal(caps, 0.25))])


def spindle(seed, wire=(0.45, 0.62, 0.85)):
    """A drop spindle: a tapered shaft, wound thick, over a brass whorl."""
    M = rot('z', -26)

    def at(f):
        return lambda P: f(P @ M.T)

    def shaft(P):
        return np.maximum(np.hypot(P[:, 0], P[:, 2]) - 0.075 * np.clip(1.05 - np.abs(P[:, 1]) / 1.05, 0.15, 1), np.abs(P[:, 1]) - 0.98) * 0.8

    def wound(P):
        y = P[:, 1] - 0.12
        a = np.arctan2(P[:, 2], P[:, 0])
        thread = 0.018 * np.sin((y * 13 + a / (2 * np.pi)) * 2 * np.pi)
        return np.maximum(np.hypot(P[:, 0], P[:, 2]) - 0.09 - 0.30 * np.clip(1 - (y / 0.5) ** 2, 0, 1) - thread, np.abs(y) - 0.48) * 0.5

    def whorl(P):
        return np.minimum(cyl(P - c(0, -0.46, 0), 0.44, 0.06, 0.03), cyl(P - c(0, -0.56, 0), 0.2, 0.06, 0.02))

    def tip(P):
        return sphere(P - c(0, 0.96, 0), 0.075)
    return scene([(at(shaft), metal(STEEL, 0.25)), (at(wound), metal(wire, 0.22)), (at(whorl), metal(OLD_BRASS, 0.25)), (at(tip), glow(FIRE, 1.0, 0.1))])


def impeller(seed, blades=7):
    """A shrouded wheel of swept, wing-shaped blades."""
    M = rot('x', -62) @ rot('z', -20)

    def at(f):
        return lambda P: f(P @ M.T)

    def shroud(P):
        r = np.hypot(P[:, 0], P[:, 2])
        return np.maximum(np.abs(r - 0.78) - 0.045, np.abs(P[:, 1]) - 0.17)

    def vanes(P):
        r = np.hypot(P[:, 0], P[:, 2])
        step = 2 * np.pi / blades
        a = (np.arctan2(P[:, 2], P[:, 0]) + 0.9 * r + step / 2) % step - step / 2
        along = a * r
        blade = np.abs(P[:, 1] + 0.42 * along) - 0.022
        return np.maximum(np.maximum(blade, np.abs(along) - 0.05 - 0.22 * r), r - 0.75) * 0.5

    def hub(P):
        return np.maximum(sphere(P * c(1, 0.75, 1), 0.24), -P[:, 1] - 0.15)

    def rims(P):
        return np.minimum(torus(P - c(0, 0.17, 0), 0.78, 0.045), torus(P - c(0, 0.02, 0), 0.25, 0.03))

    def core(P):
        return cyl(P - c(0, -0.24, 0), 0.5, 0.02)
    return scene([(at(shroud), metal(GUNMETAL, 0.3)), (at(vanes), metal(STEEL, 0.22)), (at(hub), metal(IRON, 0.3)), (at(rims), metal(OLD_BRASS, 0.22)),
                  (at(core), glow(FIRE, 0.7, 0.4))])


def winged(seed, mk2=False):
    """A steering nozzle between two spread wings, its throat to the viewer."""
    M = rot('x', 48)

    def at(f):
        return lambda P: f(P @ M.T)

    def nozzle(P):
        r = np.hypot(P[:, 0], P[:, 2])
        prof = 0.17 + 0.24 * np.clip((0.12 - P[:, 1]) / 0.7, 0, 1) ** 1.5
        return np.maximum(np.abs(r - prof) - 0.03, np.abs(P[:, 1] + 0.22) - 0.36) * 0.7

    def housing(P):
        return np.minimum(cyl(P - c(0, 0.26, 0), 0.27, 0.16, 0.05), sphere(P - c(0, 0.44, 0), 0.19))

    def wings(P):
        x = np.abs(P[:, 0])
        d = np.full(len(P), 9.0)
        for i, (reach, rise) in enumerate(((1.08, 0.72), (1.02, 0.36), (0.88, 0.04))):
            root = np.array([0.2, 0.30 - 0.12 * i, 0.0])
            tip = np.array([reach, rise, 0.0])
            ab = tip - root
            Q = np.stack([x, P[:, 1], P[:, 2]], -1)
            t = np.clip(((Q - root) @ ab) / (ab @ ab), 0, 1)
            off = Q - root - t[:, None] * ab
            wide = 0.115 * (1 - t) ** 0.6 + 0.012
            feather = np.maximum(np.hypot(off[:, 0], off[:, 1]) - wide, np.abs(off[:, 2] + 0.03 * i) - 0.03)
            d = np.minimum(d, feather)
        return d * 0.8

    def trim(P):
        return np.minimum(torus(P - c(0, 0.12, 0), 0.27, 0.035), torus(P - c(0, -0.58, 0), 0.41, 0.03))

    def throat(P):
        return cyl(P - c(0, -0.38, 0), 0.24, 0.03)
    return scene([(at(nozzle), metal((0.4, 0.38, 0.36), 0.3)), (at(housing), metal(GUNMETAL, 0.3)), (at(wings), metal(BRIGHT_BRASS if mk2 else STEEL, 0.22)),
                  (at(trim), metal(OLD_BRASS, 0.22)), (at(throat), glow(FIRE, 1.2, 0.1))], cam=(0.6, 0.6, 3.6))


def cased_lattice(seed, light=(0.5, 1.4, 2.2)):
    """A small lit lattice locked in a clamped frame."""
    M = rot('y', 32) @ rot('x', 18)

    def at(f):
        return lambda P: f(P @ M.T)

    def frame(P):
        q = np.sort(np.abs(P), axis=-1)
        edge = np.maximum(np.abs(q[:, 2] - 0.62) - 0.07, np.abs(q[:, 1] - 0.62) - 0.07)
        return np.maximum(edge, q[:, 0] - 0.69)

    def corners(P):
        return box(np.abs(P) - 0.62, (0.12, 0.12, 0.12), 0.02)

    def rods(P):
        q = P - 0.3 * np.clip(np.round(P / 0.3), -1, 1)
        d = np.minimum.reduce([np.hypot(q[:, 1], q[:, 2]), np.hypot(q[:, 0], q[:, 2]), np.hypot(q[:, 0], q[:, 1])]) - 0.022
        return np.maximum(d, box(P, (0.4, 0.4, 0.4)))

    def nodes(P):
        return sphere(P - 0.3 * np.clip(np.round(P / 0.3), -1, 1), 0.06)

    def lock(P):
        return cyl(along_z(P - c(0, 0.62, 0.70)), 0.15, 0.05, 0.02)
    return scene([(at(frame), metal(GUNMETAL, 0.3)), (at(corners), metal(IRON, 0.35)), (at(rods), metal(STEEL, 0.2)), (at(nodes), glow(light, 1.0, 0.1)),
                  (at(lock), metal(OLD_BRASS, 0.2))], cam=(0, 0.9, 3.9))


def slag(seed):
    """Dross skimmed from a smelter: a lumped, bubbled crust with an anodised sheen."""
    def lumps(P):
        d = None
        R = rng(seed)
        for _ in range(8):
            v = sphere(P * c(1, 1.25, 1) - c(R.uniform(-0.42, 0.42), R.uniform(-0.55, 0.02), R.uniform(-0.35, 0.35)), R.uniform(0.24, 0.4))
            d = v if d is None else smin(d, v, 0.07)
        pits = 0.07 * fbm(P * 5 + 3, 3) + 0.035 * vnoise(P * 11)
        return np.maximum(d - pits + 0.03, -0.62 - P[:, 1]) * 0.6

    def sheen(p, n, v):
        t = fbm(p * 1.6 + 1.7, 2) * 1.1 + 0.7 * (1 - np.clip(np.sum(n * v, -1), 0, 1))
        hue = 0.5 + 0.5 * np.cos(2 * np.pi * (t[:, None] + c(0.55, 0.38, 0.12)))
        burnt = (vnoise(p * 7) > 0.55)[:, None]
        return dict(albedo=np.where(burnt, c(0.05, 0.045, 0.045), 0.10 + 0.26 * hue), metal=np.where(burnt[:, 0], 0.0, 0.9), rough=0.24 + 0.25 * burnt[:, 0])
    return scene([(lumps, sheen)], cam=(0, 1.2, 3.4))


# ======================================================================== the older gear, in the lore's hand


def ringed(P, k):
    """Each point turned into the first of `k` equal slices round the y axis."""
    step = 2 * np.pi / k
    a = np.arctan2(P[:, 2], P[:, 0])
    a = a - step * np.round(a / step)
    r = np.hypot(P[:, 0], P[:, 2])
    return np.stack([r * np.cos(a), P[:, 1], r * np.sin(a)], -1)


def lesser_familiar(seed, tint=(0.62, 0.3, 0.07)):
    """A dim eye in a block of amber, held by four brass claws."""
    M = rot('y', 28)

    def block(P):
        Q = xf(P, M)
        return np.maximum(box(Q, (0.42, 0.5, 0.42), 0.1), -(np.linalg.norm(Q - c(0, 0.05, 0.46), axis=-1) - 0.24))

    def mind(P):
        return sphere(xf(P, M) - c(0, 0.05, 0.33), 0.13)

    def claws(P):
        Q = ringed(xf(P, M) @ rot('y', 45).T, 4)
        return np.minimum(np.minimum(bar(Q, (0.66, -0.62, 0), (0.62, 0.12, 0), 0.055), bar(Q, (0.62, 0.12, 0), (0.5, 0.3, 0), 0.05)),
                          cyl(P - c(0, -0.64, 0), 0.7, 0.05, 0.02))
    return scene([(block, crystal(tint, metal_=0.1, rough=0.08)), (mind, glow(FIRE, 0.8, 0.4)), (claws, metal(OLD_BRASS, 0.25))],
                 cam=(0, 0.7, 3.5))


def spires(seed, col=(0.5, 0.56, 0.68)):
    """A crystal grown like a cathedral: one tall spire and its lesser ones."""
    at = [(0, 0, 0.21, 1.15)] + [(0.36 * np.cos(t), 0.36 * np.sin(t), 0.14, 0.62) for t in np.arange(4) * np.pi / 2 + 0.5] \
        + [(0.6 * np.cos(t), 0.6 * np.sin(t), 0.1, 0.34) for t in np.arange(6) * np.pi / 3 + 0.2]

    def tower(P, grow):
        d = None
        for x, z, r, h in at:
            Q = P - c(x, -0.6, z)
            wide = r * np.clip((h - Q[:, 1]) / (0.55 * h), 0, 1) + grow
            v = np.maximum((np.maximum(np.maximum(np.abs(Q[:, 0]), np.abs(Q[:, 2])), (np.abs(Q[:, 0]) + np.abs(Q[:, 2])) * 0.75) - wide) * 0.6, np.maximum(-Q[:, 1], Q[:, 1] - h))
            d = v if d is None else np.minimum(d, v)
        return d

    def light(P):
        y = P[:, 1] * 6.5
        return np.maximum(tower(P, 0.006), np.abs(y - np.round(y)) - 0.13)

    def base(P):
        return cyl(P - c(0, -0.65, 0), 0.78, 0.06, 0.02)
    return scene([(lambda P: tower(P, 0), crystal(col, metal_=0.4, rough=0.12)), (light, glow((1.5, 1.7, 2.1), 0.5, 0.2)),
                  (base, metal(OLD_BRASS, 0.25))], cam=(0, 0.75, 3.8))


def gimbal(seed, core=None, moons=0):
    """Rings within rings round something held still; `moons` sit on them as an orrery's."""
    turns = [rot('x', 78) @ rot('z', 15), rot('x', 25) @ rot('z', -30), rot('z', 62) @ rot('x', 10)]
    sizes = [0.8, 0.62, 0.45]

    def ring(i):
        return lambda P: np.maximum(np.abs(np.hypot(xf(P, turns[i])[:, 0], xf(P, turns[i])[:, 2]) - sizes[i]) - 0.035,
                                    np.abs(xf(P, turns[i])[:, 1]) - 0.075)

    def pins(P):
        d = None
        for i in range(3):
            Q = xf(P, turns[i])
            v = sphere(np.stack([np.abs(Q[:, 0]) - sizes[i], Q[:, 1], Q[:, 2]], -1), 0.075)
            d = v if d is None else np.minimum(d, v)
        return d

    def held(P):
        return sphere(P, 0.22)

    def balls(P):
        d = None
        for i in range(3):
            t = 0.4 + i * 1.3
            v = sphere(xf(P, turns[i]) - c(sizes[i] * np.cos(t), 0, sizes[i] * np.sin(t)), 0.19 - 0.035 * i)
            d = v if d is None else np.minimum(d, v)
        return d
    parts = [(ring(0), metal(IRON, 0.3)), (ring(1), metal(OLD_BRASS, 0.24)), (ring(2), metal(STEEL, 0.22)),
             (pins, metal(BRIGHT_BRASS, 0.2)), (held, slate(0.05) if core is None else glow(core, 0.9, 0.3))]
    if moons:
        parts.append((balls, paint((0.55, 0.5, 0.42), 0.3)))
    return scene(parts, cam=(0, 0.6, 3.5))


def top(seed):
    """A spinning top, tipped, light at its waist."""
    M = rot('z', 16) @ rot('x', 8)

    def body(P):
        Q = xf(P, M)
        d = turned(Q, lambda y: np.where(y > 0, 0.72 * np.sqrt(np.clip(1 - (y / 0.42) ** 2, 0, 1)), 0.72 * np.clip(1 + y / 0.85, 0, 1) ** 0.8), -0.85, 0.42)
        return np.maximum(d, 0.03 - np.abs(Q[:, 1] - 0.02)) * 0.8

    def light(P):
        return cyl(xf(P, M) - c(0, 0.02, 0), 0.64, 0.05)

    def brass(P):
        Q = xf(P, M)
        return np.minimum.reduce([cyl(Q - c(0, 0.56, 0), 0.06, 0.2, 0.02), sphere(Q - c(0, 0.78, 0), 0.095), torus(Q - c(0, 0.26, 0), 0.57, 0.035),
                                  torus(Q + c(0, 0.4, 0), 0.43, 0.035), sphere(Q + c(0, 0.84, 0), 0.06)])
    return scene([(body, metal(IRON, 0.26)), (light, glow(FIRE, 0.9, 0.1)), (brass, metal(OLD_BRASS, 0.22))], cam=(0, 0.7, 3.5))


def ferry(seed):
    """A long low boat with a lamp hung from its prow."""
    M = rot('y', 38)

    def side(Q, w):
        x = Q[:, 0]
        keel_ = 0.42 * np.abs(x / 0.95) ** 3
        beam = w * np.sqrt(np.clip(1 - (x / 0.98) ** 2, 0, 1))
        y = Q[:, 1] + 0.42 - keel_
        return np.maximum(np.maximum(np.abs(Q[:, 2]) - beam * np.clip(0.45 + y * 1.3, 0, 1), -y), np.abs(x) - 0.98), y

    def hull_(P):
        Q = xf(P, M)
        out, y = side(Q, 0.36)
        inn, _ = side(Q - c(0, 0.06, 0), 0.30)
        return np.maximum(np.maximum(out, y - 0.32), -inn) * 0.6

    def brass(P):
        Q = xf(P, M)
        d = np.minimum(bar(Q, (0.86, 0.1, 0), (0.98, 0.72, 0), 0.04), bar(Q, (0.98, 0.72, 0), (0.7, 0.8, 0), 0.03))
        return np.minimum(d, np.minimum(torus(Q - c(0.7, 0.62, 0), 0.1, 0.022), torus(Q - c(0.7, 0.4, 0), 0.1, 0.022)))

    def lamp(P):
        return sphere((xf(P, M) - c(0.7, 0.51, 0)) * c(1, 0.8, 1), 0.105)

    def oar(P):
        Q = xf(P, M)
        return np.minimum(bar(Q, (-0.35, 0.62, -0.1), (-0.75, -0.6, 0.5), 0.03), box(xf(Q, rot('z', -18), (-0.76, -0.62, 0.52)), (0.07, 0.2, 0.02), 0.01))
    return scene([(hull_, metal(IRON, 0.34)), (brass, metal(OLD_BRASS, 0.22)), (lamp, glow(FIRE, 1.1, 0.1)), (oar, metal(STEEL, 0.3))], cam=(0, 0.95, 3.6))


def probe(seed):
    """A small lamp on fins, with a long thin feeler."""
    M = rot('z', -24) @ rot('y', 20)

    def body(P):
        Q = xf(P, M)
        cage = np.minimum(torus(Q - c(0, 0.3, 0), 0.3, 0.035), torus(Q - c(0, -0.28, 0), 0.3, 0.05))
        R = ringed(Q, 5)
        return np.minimum(np.minimum(cage, bar(R, (0.3, -0.28, 0), (0.3, 0.3, 0), 0.025)), turned(Q, lambda y: 0.28 + 0.4 * (y + 0.3), -0.62, -0.3))

    def fins(P):
        Q = ringed(xf(P, M), 3)
        return np.maximum(box(Q - c(0.36, -0.5, 0), (0.24, 0.2, 0.015)), Q[:, 0] * 0.7 + Q[:, 1] * 0.7 - 0.0)

    def feeler(P):
        Q = xf(P, M)
        return np.minimum(bar(Q, (0, 0.3, 0), (0, 0.95, 0), 0.02), sphere(Q - c(0, 0.36, 0), 0.12))

    def lamp(P):
        return sphere(xf(P, M), 0.21)
    return scene([(body, metal(IRON, 0.3)), (fins, metal(STEEL, 0.3)), (feeler, metal(BRIGHT_BRASS, 0.2)), (lamp, glow(FIRE, 1.0, 0.2))])


def halo(seed, field=(1.3, 1.7, 2.2)):
    """An upright emitter ring with a lit membrane, on a foot."""
    def ring(P):
        Q = xf(P, rot('x', 90) @ rot('y', -28), (0, 0.12, 0))
        teeth = box(ringed(Q, 10) - c(0.68, 0, 0), (0.07, 0.11, 0.05), 0.01)
        return np.minimum(torus(Q, 0.58, 0.075), teeth)

    def skin(P):
        Q = xf(P, rot('x', 90) @ rot('y', -28), (0, 0.12, 0))
        r = np.hypot(Q[:, 0], Q[:, 2])
        rings = np.abs(r * 9 - np.round(r * 9)) / 9 - 0.018
        return np.maximum(np.maximum(np.abs(Q[:, 1]) - 0.012, r - 0.53), rings)

    def foot(P):
        return np.minimum(cyl(P - c(0, -0.72, 0), 0.42, 0.06, 0.02), cyl(P - c(0, -0.6, 0), 0.16, 0.12, 0.02))
    return scene([(ring, metal(STEEL, 0.25)), (skin, glow(field, 0.7, 0.2)), (foot, metal(IRON, 0.3))], cam=(0, 0.4, 3.5))


def augur(seed):
    """A forked divining rod with a lit crystal where the fork meets."""
    M = rot('z', 28) @ rot('y', 18)

    def fork(P):
        Q = xf(P, M)
        Q = np.stack([np.abs(Q[:, 0]), Q[:, 1], Q[:, 2]], -1)
        return np.minimum(np.minimum(bar(Q, (0.04, 0.12, 0), (0.24, -0.25, 0), 0.055), bar(Q, (0.24, -0.25, 0), (0.44, -0.9, 0), 0.05)),
                          bar(Q, (0, 0.1, 0), (0, 0.5, 0), 0.06))

    def bands(P):
        Q = xf(P, M)
        Q = np.stack([np.abs(Q[:, 0]), Q[:, 1], Q[:, 2]], -1)
        return np.minimum(sphere(Q - c(0.44, -0.9, 0), 0.085), np.minimum(cyl(Q - c(0, 0.12, 0), 0.12, 0.07, 0.02), cyl(Q - c(0, 0.48, 0), 0.1, 0.05, 0.02)))

    def stone(P):
        Q = xf(P, M) - c(0, 0.74, 0)
        return np.maximum((np.abs(Q[:, 0]) + np.abs(Q[:, 2]) - 0.15) * 0.7, (np.abs(Q[:, 1]) + np.hypot(Q[:, 0], Q[:, 2]) - 0.27) * 0.7)
    return scene([(fork, metal(IRON, 0.3)), (bands, metal(OLD_BRASS, 0.22)), (stone, glow(FIRE, 0.7, 0.5))], cam=(0, 0.3, 3.5))


def lash(seed):
    """A whip, coiled, with a brass-bound handle."""
    def coils(P):
        d = None
        for i, (r, y, t) in enumerate([(0.62, -0.4, 4), (0.58, -0.28, -6), (0.6, -0.16, 7), (0.55, -0.04, -4)]):
            v = torus(xf(P, rot('z', t), (0.03 * i, y, 0)), r, 0.066 - 0.008 * i)
            d = v if d is None else np.minimum(d, v)
        return d * 0.9

    def handle(P):
        return bar(P, (-0.3, 0.02, 0.45), (0.45, 0.62, 0.2), 0.085)

    def bands(P):
        a, b = c(-0.3, 0.02, 0.45), c(0.45, 0.62, 0.2)
        return np.minimum.reduce([sphere(P - (a + (b - a) * t), r) for t, r in ((0, 0.115), (0.5, 0.1), (1, 0.125))])

    def tip(P):
        return np.minimum(sphere(P - c(0.72, 0.1, 0.34), 0.055), bar(P, (0.58, -0.04, 0.05), (0.72, 0.1, 0.34), 0.03))
    return scene([(coils, paint((0.09, 0.07, 0.06), 0.35)), (handle, paint((0.16, 0.1, 0.07), 0.4)), (bands, metal(OLD_BRASS, 0.24)),
                  (tip, glow(FIRE, 0.6, 0.2))], cam=(0, 1.2, 3.5))


def sheaf(seed):
    """Pipes bound in a sheaf, open at the top."""
    at = [(0.0, 0.0, 0.95)] + [(0.25 * np.cos(t), 0.25 * np.sin(t), 0.85) for t in np.arange(6) * np.pi / 3]

    def each(P, r, cut):
        d = None
        for x, z, h in at:
            Q = P - c(0, -0.1, 0)
            lean = 1 + 1.1 * np.maximum(np.abs(Q[:, 1] + 0.05) - 0.1, 0)
            q = np.hypot(Q[:, 0] - x * lean, Q[:, 2] - z * lean)
            v = np.maximum(np.abs(q - r) - 0.022 if cut else q - r, np.maximum(-0.75 - Q[:, 1], Q[:, 1] - h + 0.1)) * 0.65
            d = v if d is None else np.minimum(d, v)
        return d

    def band(P):
        return np.minimum(torus(P - c(0, -0.08, 0), 0.38, 0.05), torus(P - c(0, -0.2, 0), 0.38, 0.05))

    def lit(P):
        return np.maximum(each(P, 0.085, False), P[:, 1] - 0.5)
    return scene([(lambda P: each(P, 0.105, True), metal(STEEL, 0.25)), (band, metal(OLD_BRASS, 0.22)), (lit, glow(FIRE, 0.6, 0.3))], cam=(0, 1.0, 3.5))


def racks(seed):
    """A wall of niches, some of them filled."""
    M = rot('y', 26)
    pitch = c(0.42, 0.4)

    def wall(P):
        Q = xf(P, M)
        cx = Q[:, 0] - pitch[0] * np.clip(np.round(Q[:, 0] / pitch[0]), -1, 1)
        cy = Q[:, 1] - pitch[1] * np.clip(np.round(Q[:, 1] / pitch[1]), -1, 1)
        arch = np.maximum(np.minimum(np.hypot(cx, cy - 0.02) - 0.15, np.maximum(np.abs(cx) - 0.15, np.abs(cy + 0.07) - 0.09)), 0.02 - Q[:, 2])
        return np.maximum(box(Q, (0.68, 0.64, 0.26), 0.02), -arch)

    def goods(P):
        Q = xf(P, M)
        d = None
        for x, y in ((-1, 1), (0, 0), (1, 0), (-1, -1), (1, -1), (0, 1)):
            v = box(Q - c(x * pitch[0], y * pitch[1] - 0.08, 0.12), (0.1, 0.07, 0.1), 0.02)
            d = v if d is None else np.minimum(d, v)
        return d

    def lamp(P):
        return sphere(xf(P, M) - c(0, -pitch[1] - 0.07, 0.12), 0.075)

    def frame_(P):
        Q = xf(P, M)
        return np.minimum(box(Q - c(0, 0.68, 0), (0.74, 0.045, 0.31), 0.01), box(Q - c(0, -0.68, 0), (0.74, 0.045, 0.31), 0.01))
    return scene([(wall, paint((0.2, 0.21, 0.24), 0.45, 0.2)), (goods, metal(STEEL, 0.35)), (lamp, glow(FIRE, 1.0, 0.2)), (frame_, metal(OLD_BRASS, 0.28))],
                 cam=(0, 0.6, 3.6))


def candelabra(seed):
    """Three lamps on one stand, each lit from the last."""
    at = [(-0.52, 0.18), (0.0, 0.52), (0.52, 0.18)]

    def stand(P):
        d = np.minimum(cyl(P - c(0, -0.72, 0), 0.34, 0.06, 0.02), bar(P, (0, -0.7, 0), (0, 0.3, 0), 0.05))
        d = np.minimum(d, np.maximum(torus(along_z(P - c(0, 0.0, 0)), 0.52, 0.04), P[:, 1]))
        for x, y in at:
            d = np.minimum(d, np.minimum(bar(P, (x, y - 0.2, 0), (x, y - 0.12, 0), 0.04), cyl(P - c(x, y - 0.1, 0), 0.15, 0.035, 0.01)))
        return d

    def flames(P):
        d = None
        for x, y in at:
            Q = P - c(x, y + 0.06, 0)
            v = np.maximum((np.hypot(np.hypot(Q[:, 0], Q[:, 2]), np.minimum(Q[:, 1], 0)) - 0.11 * np.clip(1 - Q[:, 1] / 0.34, 0, 1) ** 0.8) * 0.5, Q[:, 1] - 0.33)
            d = v if d is None else np.minimum(d, v)
        return d
    return scene([(stand, metal(OLD_BRASS, 0.25)), (flames, glow(FIRE, 1.0, 0.1))], cam=(0, 0.5, 3.6))


def idol(seed, robe=(0.3, 0.33, 0.38), face=FIRE, veil=False):
    """A seated, hooded figure. `veil` hangs cloth over what would be the face."""
    def body(P):
        a = np.arctan2(P[:, 2], P[:, 0])
        fold = 0.022 * np.cos(a * 11) * np.clip(0.2 - P[:, 1], 0, 0.6)
        lap = box(P - c(0, -0.42, 0.2), (0.46, 0.2, 0.36), 0.14)
        trunk = turned(P, lambda y: 0.36 - 0.22 * (y + 0.2), -0.72, 0.3) - 0.03
        d = smin(smin(trunk, lap, 0.16), sphere((P - c(0, 0.42, 0)) * c(1, 0.86, 0.95), 0.27), 0.12) - fold
        hood = -np.linalg.norm((P - c(0, 0.4, 0.26)) * c(1, 0.8, 1), axis=-1) + 0.17
        return (d if veil else np.maximum(d, hood)) * 0.8

    def light(P):
        return sphere(P - c(0, 0.4, 0.1), 0.08) if not veil else torus(along_z(P - c(0, 0.46, -0.2)), 0.44, 0.022)

    def plinth(P):
        return box(P - c(0, -0.76, 0.05), (0.56, 0.07, 0.52), 0.02)
    return scene([(body, paint(robe, 0.42, 0.2)), (light, glow(face, 0.8, 0.2)), (plinth, metal(OLD_BRASS if not veil else IRON, 0.28))], cam=(1.1, 0.5, 3.3))


def collar(seed):
    """A spiked iron collar with a run of chain."""
    M = rot('x', 24) @ rot('z', 8)

    def band(P):
        Q = xf(P, M)
        return np.maximum(np.abs(np.hypot(Q[:, 0], Q[:, 2]) - 0.58) - 0.035, np.abs(Q[:, 1]) - 0.15)

    def studs(P):
        Q = ringed(xf(P, M), 9)
        x = Q[:, 0] - 0.6
        return np.maximum((np.hypot(Q[:, 1], Q[:, 2]) - 0.085 * np.clip(1 - x / 0.22, 0, 1)) * 0.6, np.maximum(-x, x - 0.22))

    def chain(P):
        d = None
        for i in range(4):
            Q = P - c(0.12 + 0.17 * i, -0.36 - 0.12 * i, 0.62 - 0.02 * i)
            v = torus(Q @ (rot('x', 90 if i % 2 else 20)).T, 0.105, 0.03)
            d = v if d is None else np.minimum(d, v)
        return d

    def lamp(P):
        return sphere(xf(P, M) - c(0, 0, 0.62), 0.09)
    return scene([(band, metal(IRON, 0.3)), (studs, metal(BRIGHT_BRASS, 0.22)), (chain, metal(STEEL, 0.25)), (lamp, glow(FIRE, 0.8, 0.2))], cam=(0, 1.0, 3.5))


def telescope(seed, short=False):
    """A brass glass on three legs; `short` is a gunner's sight, all lens."""
    tubes = [(-0.42, 0.34, 0.2), (0.0, 0.26, 0.26), (0.36, 0.2, 0.34)] if short else [(-0.62, 0.13, 0.28), (-0.12, 0.18, 0.3), (0.48, 0.24, 0.36)]

    def at(P):
        return xf(P, rot('z', 90 if short else 68) @ rot('y', 35), (0, 0.18, 0))

    def tube(P):
        Q = at(P)
        d = None
        for y, r, h in tubes:
            v = cyl(Q + c(0, y, 0), r, h, 0.02)
            d = v if d is None else np.minimum(d, v)
        return np.maximum(d, -cyl(Q + c(0, 0.86 if not short else -0.66, 0), 0.19 if not short else 0.28, 0.1))

    def rims(P):
        Q = at(P)
        return np.minimum.reduce([torus(Q + c(0, y + s * h, 0), r, 0.03) for y, r, h in tubes for s in (-1, 1)])

    def lens(P):
        return cyl(at(P) + c(0, 0.79 if not short else -0.58, 0), 0.19 if not short else 0.28, 0.02)

    def legs(P):
        d = None
        for t in (0.4, 2.5, 4.6):
            v = bar(P, (0, 0.05, 0), (0.5 * np.cos(t), -0.82, 0.5 * np.sin(t)), 0.03)
            d = v if d is None else np.minimum(d, v)
        return d
    return scene([(tube, metal(IRON if short else OLD_BRASS, 0.26)), (rims, metal(BRIGHT_BRASS, 0.2)), (lens, glow(FIRE, 0.7, 0.2)), (legs, metal(IRON, 0.35))],
                 cam=(0, 0.4, 3.7))


def skimstone(seed):
    """A flat stone over the rings it has left on the surface."""
    def stone(P):
        Q = xf(P, rot('z', 14) @ rot('x', 10), (0.1, 0.3, 0))
        return (np.linalg.norm(Q * c(1, 3.4, 1.15), axis=-1) - 0.52 + 0.03 * vnoise(Q * 4)) * 0.3

    def rings(P):
        r = np.hypot(P[:, 0], P[:, 2])
        d = None
        for R in (0.26, 0.52, 0.8):
            v = np.hypot(r - R, P[:, 1] + 0.38) - 0.024
            d = v if d is None else np.minimum(d, v)
        return d

    def band(P):
        Q = xf(P, rot('z', 14) @ rot('x', 10), (0.1, 0.3, 0))
        return np.maximum((np.linalg.norm(Q * c(1, 3.4, 1.15), axis=-1) - 0.545) * 0.3, np.abs(Q[:, 0] - 0.12) - 0.045)
    return scene([(stone, slate(0.12)), (band, metal(OLD_BRASS, 0.22)), (rings, glow((1.4, 1.75, 2.1), 0.9, 0.2))], cam=(0, 1.35, 3.4))


def ribs(seed, col=(0.72, 0.69, 0.6)):
    """A small bird's rib cage, a spine and pairs of hollow bones."""
    M = rot('y', 35) @ rot('z', 12)

    def bones(P):
        Q = xf(P, M)
        d = bar(Q, (-0.8, 0.34, 0), (0.8, 0.34, 0), 0.06)
        for i in range(6):
            x, r = -0.6 + 0.24 * i, 0.50 - 0.05 * abs(i - 2.2)
            q = Q - c(x, 0.34 - r, 0)
            lean = q - c(0, 0, 0)
            ring = np.hypot(np.hypot(lean[:, 1], lean[:, 2] * 1.25) - r, lean[:, 0] + 0.15 * lean[:, 1]) - 0.04
            d = np.minimum(d, np.maximum(ring, -(np.abs(q[:, 2]) - 0.08 + np.maximum(q[:, 1], 0) * 4)) * 0.75)
        return d

    def joints(P):
        Q = xf(P, M)
        x = Q[:, 0] + 0.6 - 0.24 * np.clip(np.round((Q[:, 0] + 0.6) / 0.24), 0, 5)
        return sphere(np.stack([x, Q[:, 1] - 0.34, Q[:, 2]], -1), 0.085)
    return scene([(bones, paint(col, 0.35, 0.15)), (joints, metal(OLD_BRASS, 0.24))], cam=(0, 0.5, 3.6))


def cloister(seed):
    """A ring of columns round one still light."""
    def stone(P):
        Q = ringed(P, 8)
        d = np.minimum(cyl(Q - c(0.6, -0.08, 0), 0.06, 0.42, 0.01), box(Q - c(0.6, 0.32, 0), (0.09, 0.04, 0.09), 0.01))
        ring = np.maximum(np.abs(np.hypot(P[:, 0], P[:, 2]) - 0.6) - 0.12, np.abs(P[:, 1] - 0.43) - 0.07)
        return np.minimum(np.minimum(d, ring), cyl(P - c(0, -0.56, 0), 0.82, 0.07, 0.02))

    def light(P):
        return sphere(P - c(0, -0.2, 0), 0.2)

    def trim(P):
        return np.minimum(torus(P - c(0, 0.52, 0), 0.7, 0.03), torus(P - c(0, -0.48, 0), 0.76, 0.025))
    return scene([(stone, paint((0.42, 0.45, 0.5), 0.5, 0.2)), (light, glow(FIRE, 1.0, 0.2)), (trim, metal(OLD_BRASS, 0.24))], cam=(0, 1.0, 3.6))


def cracked(seed, col=(0.34, 0.33, 0.31)):
    """A breastplate-thick slab, broken through, with nothing behind it."""
    M = rot('y', 30) @ rot('x', -12)

    def slab(P):
        Q = xf(P, M)
        d = box(Q, (0.62, 0.72, 0.13), 0.05)
        zig = np.abs(Q[:, 0] - 0.12 * np.sin(Q[:, 1] * 9) - 0.18 * Q[:, 1]) - 0.035
        side = np.abs(Q[:, 1] - 0.1 - 0.5 * Q[:, 0]) - 0.022
        return np.maximum(d, -np.minimum(zig, np.maximum(side, 0.05 - Q[:, 0]))) * 0.8

    def pins(P):
        Q = xf(P, M)
        return cyl(along_z(np.stack([np.abs(Q[:, 0]) - 0.5, np.abs(Q[:, 1]) - 0.6, Q[:, 2] - 0.13], -1)), 0.055, 0.03, 0.01)
    return scene([(slab, paint(col, 0.42, 0.25, 0.5)), (pins, metal(OLD_BRASS, 0.22))], cam=(0, 0.6, 3.5))


def drill(seed):
    """A bore head: a spiral cone on a heavy collar."""
    M = rot('z', -118) @ rot('y', 25)

    def cone(P):
        Q = xf(P, M)
        y = Q[:, 1]
        a = np.arctan2(Q[:, 2], Q[:, 0])
        r = 0.46 * np.clip((0.95 - y) / 1.05, 0, 1)
        ridge = 0.055 * np.abs(((a / (2 * np.pi) + y * 3.2) % 1) - 0.5) * 2
        return np.maximum((np.hypot(Q[:, 0], Q[:, 2]) - r - ridge) * 0.5, np.maximum(-0.08 - y, y - 0.95))

    def body(P):
        Q = xf(P, M)
        return np.minimum(cyl(Q + c(0, 0.36, 0), 0.4, 0.24, 0.03), box(ringed(Q, 6) - c(0.4, -0.36, 0), (0.09, 0.17, 0.07), 0.02))

    def ring(P):
        return torus(xf(P, M) + c(0, 0.1, 0), 0.5, 0.05)

    def lamp(P):
        return cyl(xf(P, M) + c(0, 0.62, 0), 0.2, 0.05)
    return scene([(cone, metal(STEEL, 0.25)), (body, metal(IRON, 0.32)), (ring, metal(OLD_BRASS, 0.22)), (lamp, glow(FIRE, 0.8, 0.2))], cam=(0, 0.6, 3.5))


def bellows(seed):
    """Leather bellows between two boards, a lit nozzle at the end."""
    M = rot('y', 32)

    def leather(P):
        Q = xf(P, M)
        t = np.clip((Q[:, 0] + 0.6) / 1.1, 0, 1)
        tall = 0.10 + 0.36 * t
        fold = 0.045 * np.abs((Q[:, 1] / np.maximum(tall, 0.05) * 2.5) % 1 - 0.5) * 2
        return np.maximum(np.maximum(np.abs(Q[:, 1]) - tall, np.abs(Q[:, 2]) - (0.16 + 0.24 * t) + fold), np.abs(Q[:, 0] + 0.05) - 0.55 + fold) * 0.6

    def boards(P):
        Q = xf(P, M)
        Q = np.stack([Q[:, 0], np.abs(Q[:, 1]), Q[:, 2]], -1)
        q = xf(Q, rot('z', -18), (-0.05, 0.31, 0))
        wide = 0.2 + 0.24 * np.clip((q[:, 0] + 0.6) / 1.1, 0, 1)
        return np.minimum(np.maximum(np.abs(q[:, 1]) - 0.035, np.maximum(np.abs(q[:, 0]) - 0.6, np.abs(q[:, 2]) - wide)), bar(q, (0.55, 0, 0), (0.86, 0, 0), 0.05)) * 0.8

    def nozzle(P):
        Q = xf(P, M)
        return np.minimum(bar(Q, (-0.6, 0, 0), (-0.95, 0, 0), 0.07), sphere(Q - c(-0.62, 0, 0), 0.14))

    def breath(P):
        return sphere(xf(P, M) - c(-1.02, 0, 0), 0.075)
    return scene([(leather, paint((0.2, 0.1, 0.07), 0.55, 0.2)), (boards, paint((0.13, 0.12, 0.12), 0.4, 0.2)), (nozzle, metal(OLD_BRASS, 0.24)),
                  (breath, glow(FIRE, 1.1, 0.1))], cam=(0, 0.6, 3.6))


def hook(seed):
    """A ragpicker's hook and the sack it fills."""
    def steel(P):
        Q = P - c(0.32, 0.16, 0.2)
        ring = torus(along_z(Q - c(-0.23, -0.42, 0)), 0.23, 0.05)
        ring = np.maximum(ring, np.minimum(Q[:, 1] + 0.42, -Q[:, 0] - 0.23) * 1.0)
        return np.minimum(bar(Q, (0, 0.62, 0), (0, -0.42, 0), 0.05), ring) * 0.9

    def grip_(P):
        return np.minimum(bar(P, (0.12, 0.8, 0.2), (0.52, 0.8, 0.2), 0.075), sphere(P - c(0.32, 0.8, 0.2), 0.1))

    def sack(P):
        Q = P - c(-0.18, -0.3, -0.18)
        body = np.linalg.norm(Q * c(1, 1.08, 1.05), axis=-1) - 0.5 + 0.05 * vnoise(Q * 5)
        neck = turned(Q, lambda y: 0.13 + 0.5 * np.maximum(y - 0.56, 0), 0.4, 0.74)
        return smin(body, neck, 0.12) * 0.75

    def tie(P):
        return torus(P - c(-0.18, 0.26, -0.18), 0.15, 0.035)
    return scene([(steel, metal(STEEL, 0.22)), (grip_, metal(OLD_BRASS, 0.25)), (sack, paint((0.2, 0.18, 0.15), 0.6, 0.3)), (tie, metal(BRIGHT_BRASS, 0.25))],
                 cam=(0.3, 0.5, 3.7))


def millstone(seed):
    """A grooved stone wheel on its edge, light in the eye of it."""
    M = rot('x', 72) @ rot('z', 22)

    def stone(P):
        Q = xf(P, M)
        r = np.hypot(Q[:, 0], Q[:, 2])
        R = ringed(Q, 12)
        groove = np.maximum(np.abs(R[:, 2] - 0.18 * (R[:, 0] - 0.4)) - 0.02, 0.14 - np.abs(Q[:, 1]))
        return np.maximum(np.maximum(cyl(Q, 0.8, 0.19, 0.04), 0.2 - r), -groove) + 0.006 * vnoise(Q * 14)

    def rim(P):
        Q = xf(P, M)
        return np.minimum(np.maximum(np.abs(np.hypot(Q[:, 0], Q[:, 2]) - 0.81) - 0.025, np.abs(Q[:, 1]) - 0.07), torus(np.stack([Q[:, 0], np.abs(Q[:, 1]) - 0.18, Q[:, 2]], -1), 0.23, 0.035))

    def light(P):
        return cyl(xf(P, M), 0.16, 0.1)
    return scene([(stone, rock((0.3, 0.31, 0.33), 0.6)), (rim, metal(OLD_BRASS, 0.24)), (light, glow(FIRE, 0.8, 0.2))], cam=(0, 0.5, 3.5))


def brazier(seed):
    """A watch fire in an iron basket, up a pole."""
    def iron(P):
        R = ringed(P, 8)
        d = np.minimum(bar(P, (0, -0.9, 0), (0, 0.02, 0), 0.05), bar(R, (0.12, 0.04, 0), (0.42, 0.42, 0), 0.03))
        d = np.minimum(d, np.minimum(torus(P - c(0, 0.42, 0), 0.42, 0.035), torus(P - c(0, 0.2, 0), 0.25, 0.028)))
        S = ringed(P, 3)
        return np.minimum(np.minimum(d, bar(S, (0, -0.6, 0), (0.42, -0.94, 0), 0.04)), cyl(P - c(0, 0.04, 0), 0.15, 0.04, 0.01))

    def fire(P):
        Q = P - c(0, 0.36, 0)
        y = Q[:, 1]
        wob = np.hypot(Q[:, 0] + 0.08 * np.sin(y * 7), Q[:, 2] + 0.05 * np.cos(y * 9))
        return np.maximum((np.hypot(wob, np.minimum(y, 0) * 1.3) - 0.29 * np.clip(1 - y / 0.72, 0, 1) ** 0.7) * 0.5, y - 0.7)
    return scene([(iron, metal(IRON, 0.32)), (fire, glow(FIRE, 1.0, 0.35))], cam=(0, 0.6, 3.8))


def shut_door(seed):
    """An arched door, barred from this side, with light under it."""
    M = rot('y', 24)

    def arch(P, w, h, t):
        Q = xf(P, M)
        top = np.maximum(np.hypot(Q[:, 0], Q[:, 1] - h) - w, -(Q[:, 1] - h))
        low = np.maximum(np.abs(Q[:, 0]) - w, np.maximum(Q[:, 1] - h, -0.76 - Q[:, 1]))
        return np.maximum(np.minimum(top, low), np.abs(Q[:, 2]) - t)

    def frame_(P):
        return np.maximum(arch(P, 0.62, 0.16, 0.17), -arch(P, 0.44, 0.16, 0.3))

    def leaf(P):
        Q = xf(P, M)
        seam = np.abs(np.abs(Q[:, 0]) - 0.22) - 0.008
        return np.maximum(np.maximum(arch(P, 0.43, 0.16, 0.07), -np.maximum(seam, 0.05 - Q[:, 2])), -0.68 - Q[:, 1])

    def bars(P):
        Q = xf(P, M)
        d = np.minimum(box(Q - c(0, 0.08, 0.15), (0.56, 0.06, 0.05), 0.015), box(Q - c(0, -0.36, 0.15), (0.56, 0.06, 0.05), 0.015))
        return np.minimum(d, torus(along_z(Q - c(0.12, -0.12, 0.12)), 0.09, 0.024))

    def light(P):
        Q = xf(P, M)
        return box(Q - c(0, -0.72, 0.04), (0.43, 0.03, 0.09))
    return scene([(frame_, paint((0.3, 0.32, 0.36), 0.5, 0.25)), (leaf, metal(IRON, 0.4)), (bars, metal(OLD_BRASS, 0.24)), (light, glow(FIRE, 1.2, 0.1))],
                 cam=(0, 0.3, 3.6))


def keep_tower(seed, wide=False):
    """A round tower with battlements, lit within. `wide` is a gatehouse of two."""
    def tower(P):
        a = np.arctan2(P[:, 2], P[:, 0])
        r = np.hypot(P[:, 0], P[:, 2])
        body = turned(P, lambda y: 0.40 + 0.12 * np.clip(-0.3 - y, 0, 1), -0.8, 0.36)
        head = np.maximum(np.abs(r - 0.44) - 0.07, np.abs(P[:, 1] - 0.46) - 0.12)
        gap = np.maximum(np.abs((a * 8 / (2 * np.pi)) % 1 - 0.5) - 0.2, 0.5 - P[:, 1]) * 0.35
        d = np.minimum(np.minimum(body, np.maximum(head, -gap)), cyl(P - c(0, 0.33, 0), 0.5, 0.05, 0.01))
        slit = np.maximum(np.abs(((a - 0.9) * 5 / (2 * np.pi)) % 1 - 0.5) * 1.2 * np.maximum(r, 0.1) - 0.045, np.maximum(np.abs(P[:, 1] + 0.12) - 0.15, 0.33 - r))
        return np.maximum(d, -slit) * 0.8

    def light(P):
        return np.minimum(cyl(P - c(0, -0.12, 0), 0.32, 0.2), sphere(P - c(0, 0.46, 0), 0.17))

    def bands(P):
        return np.minimum(torus(P - c(0, 0.26, 0), 0.405, 0.03), torus(P - c(0, -0.44, 0), 0.425, 0.03))
    return scene([(tower, paint((0.3, 0.33, 0.38), 0.5, 0.25)), (light, glow(FIRE, 0.9, 0.2)), (bands, metal(OLD_BRASS, 0.24))], cam=(0, 0.75, 3.7))


def hammer(seed):
    """A siege mason's maul: a slab of a head, lit at the split."""
    M = rot('z', -32) @ rot('y', 24)

    def head(P):
        Q = xf(P, M, (0, 0.05, 0)) - c(0, 0.42, 0)
        return np.maximum(box(Q, (0.62, 0.27, 0.27), 0.06), 0.02 - np.abs(np.abs(Q[:, 0]) - 0.2))

    def light(P):
        return box(xf(P, M, (0, 0.05, 0)) - c(0, 0.42, 0), (0.24, 0.245, 0.245), 0.04)

    def haft(P):
        return bar(xf(P, M, (0, 0.05, 0)), (0, 0.2, 0), (0, -0.95, 0), 0.07)

    def bands(P):
        Q = xf(P, M, (0, 0.05, 0))
        return np.minimum(np.minimum(sphere(Q - c(0, -0.97, 0), 0.11), cyl(Q - c(0, 0.1, 0), 0.115, 0.05, 0.01)),
                          box(np.stack([np.abs(Q[:, 0]) - 0.56, Q[:, 1] - 0.42, Q[:, 2]], -1), (0.035, 0.29, 0.29), 0.03))
    return scene([(head, metal(IRON, 0.34)), (light, glow(FIRE, 0.8, 0.2)), (haft, paint((0.14, 0.1, 0.08), 0.4)), (bands, metal(OLD_BRASS, 0.24))], cam=(0, 0.6, 3.8))


def world_shield(seed):
    """A heater shield with brass round its edge, and a small whole world set in the middle of it."""
    M = rot('y', 26) @ rot('z', -7) @ rot('x', -6)
    heart = c(0, 0.12, 0)

    def outline(Q, grow=0.0):
        """How far outside the shield's outline: square shoulders, and sides that curve in to a point."""
        x, y = np.abs(Q[:, 0]), Q[:, 1]
        side = np.hypot(x + 0.62, np.minimum(y - 0.15, 0)) - 1.24
        return np.maximum(side, y - 0.74 + 0.10 * np.cos(x * 5.0)) - grow

    def front(Q):
        """The face bows out towards the middle."""
        return Q[:, 2] + 0.34 * (Q[:, 0] ** 2 + 0.35 * Q[:, 1] ** 2) - 0.08

    def plate(P):
        Q = xf(P, M)
        d = np.maximum(outline(Q, -0.03), np.abs(front(Q)) - 0.05)
        seam = np.maximum(np.minimum(np.abs(Q[:, 0]), np.abs(Q[:, 1] - 0.12)) - 0.012, 0.03 - front(Q))
        return np.maximum(np.maximum(d, -seam), 0.36 - np.linalg.norm((Q - heart)[:, :2], axis=-1)) * 0.7

    def trim(P):
        Q = xf(P, M)
        rim = np.maximum(np.abs(outline(Q)) - 0.045, np.abs(front(Q)) - 0.085)
        eye_ = np.maximum(np.abs(np.linalg.norm((Q - heart)[:, :2], axis=-1) - 0.38) - 0.035, np.abs(front(Q)) - 0.09)
        return np.minimum(rim, eye_) * 0.7

    def world(P):
        return sphere(xf(P, M) - heart - c(0, 0, 0.08), 0.29)

    def mworld(p, n, v):
        land = np.clip((fbm(xf(p, M) * 5.0 + 3.7, 4) - 0.47) * 14, 0, 1)
        rim_ = 1 - np.clip(np.sum(n * v, -1), 0, 1)
        return dict(albedo=c(0.05, 0.05, 0.06), metal=0, rough=0.35, emit=c(*FIRE) * (0.22 + 0.5 * land + 0.7 * rim_ ** 2)[:, None])
    return scene([(plate, metal(IRON, 0.32)), (trim, metal(OLD_BRASS, 0.24)), (world, mworld)], cam=(0, 0.5, 3.8))


def crucible(seed):
    """A foundry pot on a trivet, brim-full."""
    def radius(y):
        return 0.36 + 0.24 * np.clip(y + 0.5, 0, 1)

    def pot(P):
        d = np.maximum(turned(P, radius, -0.5, 0.42), -turned(P, lambda y: radius(y) - 0.09, -0.4, 1.0))
        lip = np.maximum(np.linalg.norm(P - c(0.55, 0.36, 0.2), axis=-1) - 0.17, -(np.linalg.norm(P - c(0.55, 0.44, 0.2), axis=-1) - 0.13))
        return np.minimum(d, lip) * 0.9

    def melt(P):
        return turned(P, lambda y: radius(y) - 0.08, 0.1, 0.33)

    def iron(P):
        S = ringed(P, 3)
        return np.minimum(np.minimum(torus(P - c(0, -0.2, 0), 0.47, 0.045), bar(S, (0.46, -0.2, 0), (0.62, -0.86, 0), 0.045)), torus(P - c(0, 0.42, 0), 0.545, 0.04))
    return scene([(pot, rock((0.16, 0.155, 0.16), 0.6)), (melt, glow((2.8, 1.9, 1.0), 1.0, 0.6)), (iron, metal(IRON, 0.3))], cam=(0, 1.3, 3.5))


def chair(seed):
    """A high-backed seat of iron and brass. Nobody is in it."""
    M = rot('y', 30)

    def frame_(P):
        Q = xf(P, M)
        S = np.stack([np.abs(Q[:, 0]), Q[:, 1], Q[:, 2]], -1)
        d = np.minimum(box(Q - c(0, -0.28, 0.06), (0.38, 0.06, 0.34), 0.02), np.maximum(box(Q - c(0, 0.28, -0.28), (0.36, 0.62, 0.05), 0.02), Q[:, 1] + np.abs(Q[:, 0]) * 0.9 - 0.94))
        d = np.minimum(d, np.minimum(box(S - c(0.36, -0.55, 0.36), (0.045, 0.3, 0.045), 0.01), box(S - c(0.36, -0.55, -0.26), (0.045, 0.3, 0.045), 0.01)))
        return np.minimum(d, np.minimum(box(S - c(0.38, 0.02, 0.06), (0.05, 0.035, 0.34), 0.01), box(S - c(0.38, -0.12, 0.36), (0.04, 0.14, 0.04), 0.01)))

    def light(P):
        Q = xf(P, M)
        q = Q - c(0, 0.46, -0.22)
        return np.maximum(np.abs(np.hypot(q[:, 0], q[:, 1]) - 0.15) - 0.018, np.abs(q[:, 2]) - 0.02)

    def trim(P):
        Q = xf(P, M)
        S = np.stack([np.abs(Q[:, 0]), Q[:, 1], Q[:, 2]], -1)
        return np.minimum(np.minimum(sphere(S - c(0.36, 0.68, -0.28), 0.075), sphere(Q - c(0, 1.0, -0.28), 0.085)), sphere(S - c(0.38, 0.03, 0.4), 0.07))
    return scene([(frame_, metal(IRON, 0.3)), (light, glow(FIRE, 0.9, 0.1)), (trim, metal(OLD_BRASS, 0.22))], cam=(0, 0.6, 3.7))


def anchor(seed):
    """A ship's anchor whose eye holds something heavy."""
    M = rot('y', 26) @ rot('z', 10)

    def iron(P):
        Q = xf(P, M)
        S = np.stack([np.abs(Q[:, 0]), Q[:, 1], Q[:, 2]], -1)
        arc = np.maximum(torus(along_z(Q - c(0, -0.12, 0)), 0.58, 0.07), Q[:, 1] + 0.3)
        d = np.minimum(np.minimum(bar(Q, (0, 0.4, 0), (0, -0.68, 0), 0.07), arc), bar(Q, (-0.36, 0.3, 0), (0.36, 0.3, 0), 0.05))
        fluke = np.maximum((np.abs(S[:, 2]) - 0.16 * np.clip((0.02 - S[:, 1]) / 0.34, 0, 1)) * 0.7, np.maximum(np.abs(S[:, 0] - 0.56) - 0.035, np.abs(S[:, 1] + 0.16) - 0.18))
        return np.minimum(d, fluke)

    def eye_(P):
        return torus(along_z(xf(P, M) - c(0, 0.64, 0)), 0.21, 0.05)

    def weight(P):
        return sphere(xf(P, M) - c(0, 0.64, 0), 0.12)
    return scene([(iron, metal(IRON, 0.3)), (eye_, metal(OLD_BRASS, 0.22)), (weight, glow(FIRE, 0.9, 0.1))], cam=(0, 0.4, 3.7))


def buckler(seed):
    """A round shield, bossed and rimmed, turned a little toward you."""
    M = rot('x', -62) @ rot('z', 24)

    def dish_(P):
        Q = xf(P, M)
        cap = np.abs(np.linalg.norm(Q + c(0, 1.0, 0), axis=-1) - 1.28) - 0.03
        return np.maximum(np.maximum(cap, np.hypot(Q[:, 0], Q[:, 2]) - 0.76), -Q[:, 1] - 0.05)

    def brass(P):
        Q = xf(P, M)
        rim = torus(Q - c(0, 0.03, 0), 0.76, 0.05)
        R = ringed(Q, 8)
        return np.minimum(np.minimum(rim, sphere(R - c(0.6, 0.15, 0), 0.05)), torus(Q - c(0, 0.27, 0), 0.24, 0.035))

    def boss(P):
        return sphere(xf(P, M) - c(0, 0.24, 0), 0.17)
    return scene([(dish_, metal(IRON, 0.3)), (brass, metal(OLD_BRASS, 0.22)), (boss, glow(FIRE, 0.8, 0.3))], cam=(0, 0.4, 3.5))


def astrolabe(seed):
    """A star-taker: a brass plate and its pointer, hung inside turning rings."""
    M = rot('x', -58) @ rot('z', 20)
    tilts = [rot('x', 30) @ rot('z', 24), rot('x', 74) @ rot('z', -18)]

    def plate(P):
        Q = xf(P, M)
        disc = cyl(Q, 0.5, 0.035)
        cut = np.minimum(np.abs(np.hypot(Q[:, 0], Q[:, 2]) - 0.36) - 0.03, 0.1)
        return np.maximum(disc, -np.maximum(cut, 0.02 - Q[:, 1]))

    def rings_(P):
        return np.minimum.reduce([torus(xf(P, m), r, w) for m, r, w in zip([M, *tilts], (0.6, 0.78, 0.94), (0.05, 0.04, 0.035))])

    def pointer(P):
        Q = xf(P, M @ rot('y', 34)) - c(0, 0.075, 0)
        return np.minimum(box(Q, (0.56, 0.018, 0.045), 0.01), cyl(Q, 0.09, 0.04))

    def stars(P):
        found = [sphere(xf(P, M) - c(0.42 * np.cos(a), 0.05, 0.42 * np.sin(a)), 0.035) for a in (0.4, 1.7, 2.5, 3.9, 5.3)]
        beads = [sphere(xf(P, m) - c(r, 0, 0), 0.075) for m, r in zip(tilts, (0.78, -0.94))]
        return np.minimum.reduce(found + beads)
    return scene([(plate, metal(IRON, 0.25)), (rings_, metal(OLD_BRASS, 0.2)), (pointer, metal(OLD_BRASS, 0.15)),
                  (stars, glow((0.7, 1.4, 2.4), 0.9, 0.1))], cam=(0, 0.5, 3.5))


def colossus(seed):
    """The Giant's Grip in stone, much older."""
    s = grip(seed)
    s.mats = {0: metal(IRON, 0.3), 1: metal(OLD_BRASS, 0.25), 2: paint((0.46, 0.47, 0.48), 0.6, 0.3), 3: paint((0.42, 0.43, 0.45), 0.6, 0.3),
              4: paint((0.5, 0.5, 0.5), 0.55, 0.3)}
    return s


# ======================================================================== the anointed


def anointed(s):
    """A thin dark coat of remnant poured over whatever this is: it lies on
    what faces up, runs down in drips, and shines."""
    coat = np.array([0.045, 0.058, 0.08])

    def coated(material):
        def m(p, n, v):
            q = dict(material(p, n, v) if callable(material) else material)
            if q.get('glass') or q.get('emit') is not None:
                return q
            drip = 0.55 * vnoise(p * np.array([7.0, 0.9, 7.0])) + 0.2 * vnoise(p * np.array([17.0, 1.6, 17.0]))
            k = np.clip((0.55 * n[:, 1] + 0.7 * p[:, 1] + drip - 0.42) * 9, 0, 1)
            edge = np.clip(1 - np.abs(k - 0.5) * 2, 0, 1)
            own = np.broadcast_to(np.asarray(q.get('albedo', (0.5, 0.5, 0.5)), float), p.shape)
            q['albedo'] = own * (1 - k)[:, None] + coat * k[:, None] + edge[:, None] * np.array([0.10, 0.12, 0.14])
            rough = np.broadcast_to(np.asarray(q.get('rough', 0.4), float), k.shape)
            q['rough'] = rough * (1 - k) + 0.1 * k
            q['metal'] = np.broadcast_to(np.asarray(q.get('metal', 0.0), float), k.shape) * (1 - k) + 0.5 * k
            return q
        return m
    s.mats = {i: coated(m) for i, m in s.mats.items()}
    return s
