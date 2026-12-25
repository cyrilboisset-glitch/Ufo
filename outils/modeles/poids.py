"""Poids du squelette calculés de l'intérieur du corps.

Un os n'agit sur un point que si l'on peut l'atteindre sans sortir de la chair : la main qui pend contre
la cuisse n'entraîne donc pas les plaques de hanche. Le reste se propage le long de la peau.
"""
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree


def _souder(pts):
    _, un, inv = np.unique(np.round(pts, 5), axis=0, return_index=True, return_inverse=True)
    return un, inv.reshape(-1)


def _composantes(n, ar):
    p = np.arange(n)
    while True:
        q = p.copy()
        np.minimum.at(q, ar[:, 0], p[ar[:, 1]])
        np.minimum.at(q, ar[:, 1], p[ar[:, 0]])
        q = q[q]
        if (q == p).all():
            return p
        p = q


def peser(pts, tris, segments, epais, passes=5, garder=None):
    """pts (n,3), tris (m,3), segments [(a, b)] : un os par colonne. Rend (n, os)."""
    pts, tris = np.asarray(pts, float), np.asarray(tris, int)
    un, inv = _souder(pts)
    p, t = pts[un], inv[tris]
    t = t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])]
    n, k = len(p), len(segments)
    nf = np.cross(p[t[:, 1]] - p[t[:, 0]], p[t[:, 2]] - p[t[:, 0]])
    no = np.zeros((n, 3))
    for c in range(3):
        np.add.at(no, t[:, c], nf)
    no /= np.linalg.norm(no, axis=1, keepdims=True) + 1e-12
    brut, pied = np.zeros((n, k)), np.zeros((n, k, 3))
    for i, (a, b) in enumerate(segments):
        ab = b - a
        u = np.clip(((p - a) @ ab) / max(float(ab @ ab), 1e-9), 0, 1)
        pied[:, i] = a + ab * u[:, None]
        brut[:, i] = 1.0 / (np.linalg.norm(p - pied[:, i], axis=1) / epais[i] + 0.012) ** 5
    arbre = BVHTree.FromPolygons([Vector(q) for q in p], t.tolist())
    vu = np.zeros((n, k), bool)
    base = p - no * 0.004
    for v, i in np.argwhere(brut > brut.max(axis=1, keepdims=True) * 0.002):
        d = pied[v, i] - base[v]
        l = float(np.linalg.norm(d))
        vu[v, i] = l < 0.006 or arbre.ray_cast(Vector(base[v]), Vector(d / l), l)[0] is None
    w = np.where(vu, brut, 0.0)
    # Un os vu de très loin ne vaut pas une réponse : ce point attend celle de ses voisins.
    sur = w.max(axis=1) > brut.max(axis=1) * 0.03
    w[~sur] = 0
    s = w.sum(axis=1, keepdims=True)
    w = np.divide(w, s, out=np.zeros_like(w), where=s > 0)
    ar = np.unique(np.sort(np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]]), axis=1), axis=0)
    groupe = _composantes(n, ar)
    a, b = ar[:, 0], ar[:, 1]

    def moyenne(x, m):
        s, c = np.zeros_like(x), np.zeros(n)
        np.add.at(s, a, x[b] * m[b, None]); np.add.at(c, a, m[b])
        np.add.at(s, b, x[a] * m[a, None]); np.add.at(c, b, m[a])
        return s, c
    connu = sur.copy()
    for _ in range(400):
        if connu.all():
            break
        s, c = moyenne(w, connu.astype(float))
        neuf = ~connu & (c > 0)
        if not neuf.any():
            break
        w[neuf] = s[neuf] / c[neuf, None]
        connu |= neuf
    # Les points devinés s'accordent, puis toute la peau s'assouplit un peu.
    for tour in range(30 + passes):
        s, c = moyenne(w, connu.astype(float))
        m = connu & (c > 0) & (~sur if tour < 30 else True)
        w[m] = 0.5 * w[m] + 0.5 * s[m] / c[m, None]
    # Pièces détachées sans os (griffes, dents) : rigides, accordées à la peau la plus proche.
    for g in np.unique(groupe[~connu]):
        q = np.flatnonzero(groupe == g)
        d = np.linalg.norm(p[connu][None] - p[q][:, None], axis=2)
        w[q] = w[connu][np.unravel_index(d.argmin(), d.shape)[1]]
    w[w < w.max(axis=1, keepdims=True) * 0.02] = 0
    return (w / w.sum(axis=1, keepdims=True))[inv]


def soudures(w, tris, noms):
    """Triangles qui relient un bras à une jambe : au repos, les deux se touchaient dans la glaise."""
    bras = w[:, [i for i, n in enumerate(noms) if n.startswith(("avant", "main", "doigt"))]].sum(axis=1)
    jambe = w[:, [i for i, n in enumerate(noms) if n.startswith(("cuisse", "tibia", "pied", "bassin"))]].sum(axis=1)
    return (bras[tris].max(axis=1) > 0.35) & (jambe[tris].max(axis=1) > 0.35)


def peser_et_couper(pts, tris, segments, epais, noms):
    """Rend (poids, triangles à retirer)."""
    tris = np.asarray(tris, int)
    w = peser(pts, tris, segments, epais)
    trop = soudures(w, tris, noms)
    if trop.any():
        # Une couronne de plus : ses sommets avaient reçu un peu des deux membres.
        trop |= np.isin(tris, np.unique(tris[trop])).sum(axis=1) >= 2
        w = peser(pts, tris[~trop], segments, epais)
    return w, trop
