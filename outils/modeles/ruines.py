"""Ce qui reste après la destruction : gravats posés sur la case, éclats qui volent.

Un tas de gravats garde le pied du mur, déchiré, le long de l'axe x ; il reste assez bas
pour qu'on marche dessus sans que cela choque (35 cm au plus, sauf aux deux bouts).
"""
import math
import random

from mathutils import Vector

from forge import TAU, Modele, boite, bruiter, cylindre, ellipsoide, placer, subdiviser, tube, vec
from decors import cristal


def _bloc(rng, taille, centre, biseau=0.012, penche=0.5):
    return boite(taille, centre, biseau, 1, (rng.uniform(-penche, penche), rng.random() * TAU, rng.uniform(-penche, penche)))


def _eboulis(m, rng, n, tailles, matieres, etendue=0.62, haut=0.16, penche=0.5):
    """Blocs épars, plus serrés et plus hauts vers la ligne du mur."""
    for _ in range(n):
        x = rng.uniform(-0.7, 0.7)
        z = rng.gauss(0, 0.45) * etendue
        z = max(-0.72, min(0.72, z))
        t = rng.choice(tailles)
        k = rng.uniform(0.7, 1.25)
        t = tuple(c * k for c in t)
        y = min(t) / 2 + max(0.0, haut * (1 - abs(z) / 0.5)) * rng.random()
        m.ajouter(rng.choice(matieres), _bloc(rng, t, (x, y, z), min(t) * 0.12, penche), teinte=rng.uniform(0.75, 1.05))


def _tas(m, matiere, graine, rx=0.68, rz=0.42, h=0.13):
    """Petit talus de poussière et de miettes qui lie les blocs."""
    m.ajouter(matiere, bruiter(ellipsoide((rx, h, rz), (0, 0.0, 0), 20, 8), 0.06, 5, graine), teinte=0.8)


def _dents(rng, bas, haut):
    """Profil du mur déchiré : haut près des murs voisins, presque ras au milieu."""
    x, l = -0.75, []
    while x < 0.75:
        pas = rng.uniform(0.09, 0.2)
        b = min(0.75, x + pas)
        c = abs((x + b) / 2) / 0.75
        l.append((x, b, bas + (haut - bas) * c ** 2.6 * rng.uniform(0.75, 1.15) + rng.uniform(0, 0.05)))
        x = b
    return l


def gravats_brique():
    m = Modele("gravats_brique")
    rng = random.Random(301)
    for a, b, h in _dents(rng, 0.1, 0.85):
        m.ajouter("brique", boite((b - a, h, 0.38), ((a + b) / 2, h / 2, 0), 0.01, 1))
    m.ajouter("beton", boite((1.5, 0.12, 0.48), (0, 0.06, 0), 0.02))
    _tas(m, "beton", 3)
    _eboulis(m, rng, 46, [(0.21, 0.065, 0.10), (0.21, 0.065, 0.10), (0.12, 0.065, 0.10), (0.30, 0.16, 0.22)], ["brique", "brique", "brique", "beton"])
    m.ajouter("beton", _bloc(rng, (0.62, 0.1, 0.44), (0.12, 0.16, 0.42), 0.02, 0.25))
    return m


def gravats_beton():
    m = Modele("gravats_beton")
    rng = random.Random(302)
    for a, b, h in _dents(rng, 0.08, 0.8):
        m.ajouter("beton", boite((b - a, h, 0.36), ((a + b) / 2, h / 2, 0), 0.015, 1))
        if rng.random() < 0.7:
            x = (a + b) / 2
            m.ajouter("rouille", tube([(x, h - 0.05, 0.05), (x + rng.uniform(-0.05, 0.05), h + 0.18, 0.08),
                                       (x + rng.uniform(-0.16, 0.16), h + 0.32, 0.12 + rng.uniform(-0.2, 0.2))], 0.011, 5))
    _tas(m, "beton", 4)
    _eboulis(m, rng, 30, [(0.24, 0.14, 0.2), (0.15, 0.1, 0.12), (0.4, 0.13, 0.3), (0.09, 0.07, 0.08)], ["beton"])
    for i in range(4):
        x = rng.uniform(-0.5, 0.5)
        m.ajouter("rouille", tube([(x, 0.06, -0.3), (x + 0.1, 0.22, 0.0), (x + rng.uniform(-0.2, 0.3), 0.12, 0.45)], 0.011, 5))
    return m


def gravats_gres():
    m = Modele("gravats_gres")
    rng = random.Random(303)
    for a, b, h in _dents(rng, 0.1, 0.8):
        m.ajouter("gres", bruiter(subdiviser(boite((b - a + 0.03, h, 0.42), ((a + b) / 2, h / 2, 0), 0.04), 1), 0.02, 4, 5))
    _tas(m, "gres", 5, 0.7, 0.55, 0.17)
    for i in range(26):
        k = rng.uniform(0.05, 0.16)
        m.ajouter("gres", bruiter(ellipsoide((k, k * 0.7, k * 0.85), (rng.uniform(-0.65, 0.65), k * 0.5, rng.gauss(0, 0.33)), 8, 6), 0.03, 6, i),
                  lisse=False, teinte=rng.uniform(0.8, 1.05))
    m.ajouter("bois_sombre", tube([(-0.5, 0.08, 0.35), (0.3, 0.2, 0.1)], 0.05, 8))
    m.ajouter("bois_sombre", tube([(0.55, 0.05, -0.5), (0.1, 0.16, -0.05)], 0.045, 8))
    return m


def _eclisse(m, rng, matiere, a, b, r):
    """Rondin ou planche cassé net, avec ses échardes."""
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    m.ajouter(matiere, tube([a, a.lerp(b, 0.5), b], r, 9))
    for _ in range(4):
        o = vec(rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)) * r * 0.6
        m.ajouter("bois", tube([b + o - d * 0.04, b + o * 0.8 + d * rng.uniform(0.06, 0.2)], [r * 0.3, 0.003], 4), lisse=False)


def gravats_bois():
    m = Modele("gravats_bois")
    rng = random.Random(304)
    for i in range(3):  # rondins du bas, arrachés
        y = 0.14 + i * 0.275
        for s in (-1, 1):
            _eclisse(m, rng, "rondin", (0.75 * s, y, 0), (s * (0.18 + 0.2 * i + rng.uniform(-0.05, 0.12)), y - 0.01, 0), 0.146)
    _eclisse(m, rng, "rondin", (-0.55, 0.13, 0.5), (0.35, 0.12, 0.32), 0.12)
    _eclisse(m, rng, "rondin", (0.6, 0.12, -0.46), (-0.2, 0.2, -0.18), 0.11)
    for _ in range(22):
        t = (rng.uniform(0.15, 0.5), 0.022, rng.uniform(0.05, 0.11))
        m.ajouter(rng.choice(["bois", "bois_sombre", "planches"]),
                  _bloc(rng, t, (rng.uniform(-0.55, 0.55), rng.uniform(0.02, 0.2), rng.gauss(0, 0.33)), 0.004, 0.45))
    return m


def gravats_caisse():
    m = Modele("gravats_caisse")
    rng = random.Random(305)
    for _ in range(24):
        t = (rng.uniform(0.2, 0.62), 0.024, rng.uniform(0.08, 0.13))
        m.ajouter(rng.choice(["bois", "planches", "bois"]),
                  _bloc(rng, t, (rng.gauss(0, 0.3), rng.uniform(0.02, 0.16), rng.gauss(0, 0.3)), 0.004, 0.3), teinte=rng.uniform(0.75, 1.0))
    for _ in range(3):
        m.ajouter("tissu", bruiter(ellipsoide((0.17, 0.06, 0.12), (rng.gauss(0, 0.25), 0.05, rng.gauss(0, 0.25)), 10, 6), 0.03, 7, 3))
    return m


def _tole_pliee(m, rng, matiere, centre, l, p, cap):
    n = 4
    ss, ff = [], []
    y = [0.0]
    for _ in range(n):
        y.append(y[-1] + rng.uniform(-0.09, 0.12))
    for i in range(n + 1):
        for s in (-1, 1):
            ss.append(vec((i / n - 0.5) * l, 0.03 + max(0, y[i]) + rng.uniform(0, 0.02), s * p / 2 * rng.uniform(0.8, 1.1)))
    for i in range(n):
        k = 2 * i
        ff.append((k, k + 1, k + 3, k + 2))
        ff.append((k + 2, k + 3, k + 1, k))
    m.ajouter(matiere, placer((ss, ff), centre, (0, cap, 0)), lisse=False)


def gravats_acier():
    m = Modele("gravats_acier")
    rng = random.Random(306)
    m.ajouter("acier_sombre", boite((1.5, 0.14, 0.3), (0, 0.07, 0), 0.02))
    for a, b, h in _dents(rng, 0.05, 0.75):
        m.ajouter("tole", boite((b - a, h, 0.05), ((a + b) / 2, h / 2 + 0.1, rng.uniform(-0.04, 0.04)), 0.006, 1, (rng.uniform(-0.25, 0.25), 0, 0)))
    for _ in range(7):
        _tole_pliee(m, rng, rng.choice(["tole", "tole", "rouille", "acier_sombre"]), (rng.gauss(0, 0.32), 0, rng.gauss(0, 0.32)),
                    rng.uniform(0.35, 0.8), rng.uniform(0.2, 0.4), rng.random() * TAU)
    for _ in range(4):
        a = rng.random() * TAU
        m.ajouter("acier_sombre", tube([(math.cos(a) * 0.5, 0.05, math.sin(a) * 0.5), (0.05, 0.16, 0), (-math.cos(a) * 0.3, 0.08, -math.sin(a) * 0.4)], 0.022, 6))
    return m


def gravats_ferraille():
    """Restes d'une voiture, d'un conteneur ou d'une machine : châssis noirci, tôles, pneu."""
    m = Modele("gravats_ferraille")
    rng = random.Random(307)
    for s in (-0.42, 0.42):
        m.ajouter("acier_sombre", tube([(-0.7, 0.09, s), (0, 0.13, s * 0.9), (0.68, 0.07, s * 1.1)], 0.045, 6))
    for x in (-0.45, 0.35):
        m.ajouter("acier_sombre", tube([(x, 0.1, -0.5), (x + 0.05, 0.12, 0.5)], 0.035, 6))
    for _ in range(8):
        _tole_pliee(m, rng, rng.choice(["carrosserie", "carrosserie", "acier_sombre", "rouille"]), (rng.gauss(0, 0.34), 0.03, rng.gauss(0, 0.34)),
                    rng.uniform(0.35, 0.75), rng.uniform(0.25, 0.45), rng.random() * TAU)
    m.ajouter("caoutchouc", placer(tube([(math.cos(a) * 0.23, 0, math.sin(a) * 0.23) for a in [TAU * i / 16 for i in range(17)]], 0.085, 8),
                                   (0.42, 0.09, 0.4), (0.12, 0, 0.1)))
    m.ajouter("acier", _bloc(rng, (0.34, 0.2, 0.3), (-0.3, 0.13, -0.1), 0.03, 0.2))
    return m


def gravats_roc():
    m = Modele("gravats_roc")
    rng = random.Random(308)
    for i in range(24):
        k = rng.uniform(0.06, 0.2)
        m.ajouter("roche", bruiter(ellipsoide((k, k * 0.65, k * 0.85), (rng.gauss(0, 0.32), k * 0.4, rng.gauss(0, 0.32)), 8, 6), k * 0.3, 6, i), lisse=False)
    return m


def gravats_glace():
    m = Modele("gravats_glace")
    rng = random.Random(309)
    for i in range(18):
        a = rng.random() * TAU
        cristal(m, rng.choice(["glace", "glacon", "glace"]), (rng.gauss(0, 0.32), 0.03, rng.gauss(0, 0.3)),
                (math.cos(a), rng.uniform(-0.05, 0.4), math.sin(a)), rng.uniform(0.18, 0.5), rng.uniform(0.04, 0.1), 5)
    for s in (-1, 1):
        for _ in range(3):
            cristal(m, "glacon", (s * rng.uniform(0.5, 0.72), 0, rng.uniform(-0.1, 0.1)), (rng.uniform(-0.2, 0.2), 1, rng.uniform(-0.2, 0.2)), rng.uniform(0.35, 0.75), 0.12)
    return m


def gravats_organique():
    m = Modele("gravats_organique")
    rng = random.Random(310)
    m.ajouter("chair_sombre", bruiter(ellipsoide((0.72, 0.11, 0.5), (0, 0, 0), 22, 8), 0.06, 6, 11))
    for s in (-1, 1):
        for i in range(3):
            x = s * (0.42 + 0.14 * i)
            h = 0.25 + 0.2 * i
            m.ajouter("organique", bruiter(tube([(x, 0, 0), (x + rng.uniform(-0.08, 0.08), h * 0.6, 0.02), (x - s * 0.12, h, rng.uniform(-0.1, 0.1))], [0.17, 0.13, 0.05], 10), 0.04, 7, i))
    for i in range(9):
        k = rng.uniform(0.06, 0.15)
        m.ajouter(rng.choice(["organique", "chair_sombre"]), bruiter(ellipsoide((k * 1.3, k * 0.7, k), (rng.gauss(0, 0.33), k * 0.4, rng.gauss(0, 0.3)), 10, 7), 0.03, 8, i))
    m.ajouter("veine", tube([(-0.6, 0.12, 0.15), (-0.1, 0.13, -0.08), (0.5, 0.12, 0.2)], 0.014, 6))
    return m


def gravats_coque():
    m = Modele("gravats_coque")
    rng = random.Random(311)
    m.ajouter("chair_sombre", bruiter(boite((1.5, 0.22, 0.6), (0, 0.11, 0), 0.05), 0.03, 6, 3))
    for a, b, h in _dents(rng, 0.12, 0.7):
        m.ajouter("carapace", boite((b - a, h, 0.07), ((a + b) / 2, h / 2, 0.3), 0.02, 1, (-0.1, 0, 0)))
        m.ajouter("carapace", boite((b - a, h * 0.8, 0.07), ((a + b) / 2, h * 0.4, -0.3), 0.02, 1, (0.1, 0, 0)))
    for _ in range(9):
        m.ajouter("carapace", _bloc(rng, (rng.uniform(0.2, 0.42), 0.06, rng.uniform(0.15, 0.3)), (rng.gauss(0, 0.33), rng.uniform(0.05, 0.25), rng.gauss(0, 0.36)), 0.02, 0.5))
    m.ajouter("veine", tube([(-0.7, 0.24, 0.05), (0, 0.23, -0.05), (0.7, 0.24, 0.02)], 0.02, 6))
    return m


def gravats_verre():
    """Éclats de vitre sur un appui de fenêtre cassé."""
    m = Modele("gravats_verre")
    rng = random.Random(312)
    for _ in range(34):
        a, k = rng.random() * TAU, rng.uniform(0.03, 0.1)
        x, z = rng.uniform(-0.6, 0.6), rng.gauss(0, 0.35)
        y = rng.uniform(0.006, 0.02)
        ss = [vec(x + math.cos(a + t) * k * r, y + rng.uniform(0, 0.012), z + math.sin(a + t) * k * r) for t, r in ((0, 1), (2.0, 0.6), (3.9, 0.9))]
        m.ajouter("glacon", (ss, [(0, 1, 2), (2, 1, 0)]), lisse=False)
    return m


# --- Éclats qui volent : un seul morceau, centré ----------------------------------------

def _eclat(nom, dessin):
    def f():
        m = Modele(nom)
        dessin(m, random.Random(len(nom) * 7))
        return m
    f.__name__ = nom
    return f


def _pan_brique(m, rng):
    for i in range(3):
        for j in range(2 + i % 2):
            m.ajouter("brique", boite((0.2, 0.062, 0.1), ((j - 0.8 + 0.5 * (i % 2)) * 0.21, (i - 1) * 0.074, 0), 0.006, 1))
    m.ajouter("beton", boite((0.36, 0.17, 0.07), (0, 0, 0), 0.01, 1))


ECLATS = [
    _eclat("eclat_brique", lambda m, r: m.ajouter("brique", boite((0.21, 0.065, 0.10), (0, 0, 0), 0.008, 1))),
    _eclat("eclat_pan_brique", _pan_brique),
    _eclat("eclat_beton", lambda m, r: m.ajouter("beton", bruiter(subdiviser(boite((0.24, 0.17, 0.2), (0, 0, 0), 0.02), 1), 0.04, 6, 2), lisse=False)),
    _eclat("eclat_gres", lambda m, r: m.ajouter("gres", bruiter(ellipsoide((0.13, 0.09, 0.11), (0, 0, 0), 8, 6), 0.05, 6, 4), lisse=False)),
    _eclat("eclat_bois", lambda m, r: [_eclisse(m, r, "bois", (-0.28, 0, 0), (0.18, 0, 0), 0.035)]),
    _eclat("eclat_planche", lambda m, r: m.ajouter("planches", boite((0.52, 0.026, 0.11), (0, 0, 0), 0.004, 1))),
    _eclat("eclat_acier", lambda m, r: _tole_pliee(m, r, "tole", (0, -0.05, 0), 0.42, 0.26, 0.0)),
    _eclat("eclat_ferraille", lambda m, r: _tole_pliee(m, r, "carrosserie", (0, -0.05, 0), 0.5, 0.32, 0.0)),
    _eclat("eclat_roc", lambda m, r: m.ajouter("roche", bruiter(ellipsoide((0.14, 0.1, 0.12), (0, 0, 0), 8, 6), 0.05, 6, 6), lisse=False)),
    _eclat("eclat_glace", lambda m, r: cristal(m, "glace", (0, -0.15, 0), (0.1, 1, 0), 0.32, 0.075, 5)),
    _eclat("eclat_organique", lambda m, r: m.ajouter("organique", bruiter(ellipsoide((0.13, 0.08, 0.1), (0, 0, 0), 10, 7), 0.04, 8, 8))),
    _eclat("eclat_coque", lambda m, r: m.ajouter("carapace", boite((0.3, 0.05, 0.2), (0, 0, 0), 0.018, 2))),
]

TOUS = [gravats_brique, gravats_beton, gravats_gres, gravats_bois, gravats_caisse, gravats_acier, gravats_ferraille,
        gravats_roc, gravats_glace, gravats_organique, gravats_coque, gravats_verre] + ECLATS
