"""Décors, obstacles, petits détails et appareils. Origine au sol, au centre de la case (1,5 m).

Les noms de surfaces sont ceux des matières de jeu/matieres.gd.
"""
import math
import random

from mathutils import Vector

from forge import (TAU, Modele, boite, bruiter, colonne, cylindre, ellipsoide, placer, subdiviser,
                   tore, tube, vec)

C = 1.5
COUCHE_X = (0, 0, math.pi / 2)  # couche un cylindre le long de x
COUCHE_Z = (math.pi / 2, 0, 0)


def cristal(m, matiere, base, direction, hauteur, rayon, pans=6):
    """Prisme pointu incliné."""
    d = Vector(direction).normalized()
    b = Vector(base)
    pts = [b, b + d * hauteur * 0.72, b + d * hauteur]
    m.ajouter(matiere, tube(pts, [rayon, rayon * 0.78, 0.004], pans), lisse=False)


def carte(m, matiere, base, bout, largeur, chute=0.12, segments=3, teinte=1.0, cote=None):
    """Rameau plat de la base vers le bout, qui retombe ; la tige est en bas de l'image."""
    base, bout = Vector(base), Vector(bout)
    axe = bout - base
    travers = Vector(cote) if cote else axe.cross(Vector((0, 1, 0)))
    if travers.length < 1e-4:
        travers = Vector((1, 0, 0))
    travers.normalize()
    sommets, faces, uvs = [], [], []
    for i in range(segments + 1):
        t = i / segments
        p = base + axe * t - Vector((0, chute * axe.length * (2 * t - 1) ** 2 - chute * axe.length, 0))
        sommets += [p - travers * largeur / 2, p + travers * largeur / 2]
    for i in range(segments):
        k = 2 * i
        faces.append((k, k + 1, k + 3, k + 2))
        v0, v1 = i / segments, (i + 1) / segments
        uvs.append([(0, v0), (1, v0), (1, v1), (0, v1)])
    m.ajouter(matiere, (sommets, faces), None, True, teinte, uv=uvs)


# --- Arbres -------------------------------------------------------------------------

def _sapin(nom, graine, haut, rayon, neige=False):
    m = Modele(nom)
    rng = random.Random(graine)
    m.ajouter("ecorce", colonne([(0, 0.23, 0.23), (0.12, 0.17, 0.17), (haut * 0.55, 0.11, 0.11), (haut, 0.015, 0.015)], 10))
    for a in range(5):  # racines
        ang = TAU * a / 5 + rng.random()
        m.ajouter("ecorce", tube([(math.cos(ang) * 0.12, 0.2, math.sin(ang) * 0.12),
                                  (math.cos(ang) * 0.36, -0.02, math.sin(ang) * 0.36)], [0.07, 0.02], 6))
    etages = 11
    for e in range(etages):
        t = e / (etages - 1)
        y = 0.85 + (haut - 1.15) * t
        r = rayon * (1.0 - t * 0.82) + 0.12
        n = 8 if t < 0.6 else 6
        for i in range(n):
            ang = TAU * (i + 0.5 * (e % 2)) / n + rng.uniform(-0.25, 0.25)
            long_ = r * rng.uniform(0.85, 1.15)
            base = (math.cos(ang) * 0.06, y + rng.uniform(-0.1, 0.1), math.sin(ang) * 0.06)
            bout = (math.cos(ang) * long_, base[1] - long_ * rng.uniform(0.18, 0.36), math.sin(ang) * long_)
            carte(m, "sapin", base, bout, long_ * 0.92, 0.14, 3, rng.uniform(0.75, 1.0) * (0.62 + 0.38 * t))
            if neige:
                milieu = Vector(base).lerp(Vector(bout), 0.62) + Vector((0, 0.07, 0))
                m.ajouter("neige", bruiter(ellipsoide((long_ * 0.17, 0.035, long_ * 0.30), milieu, 9, 5,
                                                      rot=(0.25, math.pi / 2 - ang, 0)), 0.02, 9, e * n + i))
    carte(m, "sapin", (0, haut - 0.45, 0), (0, haut + 0.25, 0), 0.42, 0.0, 1, 1.0, (1, 0, 0))
    carte(m, "sapin", (0, haut - 0.45, 0), (0, haut + 0.25, 0), 0.42, 0.0, 1, 1.0, (0, 0, 1))
    return m


def sapin_1():
    return _sapin("sapin_1", 1, 4.1, 1.15)


def sapin_2():
    return _sapin("sapin_2", 2, 3.3, 1.0)


def sapin_neige():
    return _sapin("sapin_neige", 3, 3.8, 1.1, True)


def feuillu():
    m = Modele("feuillu")
    rng = random.Random(4)
    m.ajouter("ecorce", colonne([(0, 0.25, 0.25), (0.15, 0.17, 0.17), (1.2, 0.13, 0.13, 0.02), (2.0, 0.09, 0.09, 0.06)], 10))
    centres = []
    for i in range(7):
        a = TAU * i / 7 + rng.random()
        depart = vec(0, rng.uniform(1.3, 2.1), 0.03)
        fin = vec(math.cos(a) * rng.uniform(0.5, 1.0), rng.uniform(2.3, 3.2), math.sin(a) * rng.uniform(0.5, 1.0))
        m.ajouter("ecorce", tube([depart, depart.lerp(fin, 0.5) + vec(0, 0.15, 0), fin], [0.07, 0.045, 0.012], 7))
        centres.append(fin)
    centres.append(vec(0, 3.4, 0))
    for c in centres:
        for _ in range(9):
            a, b = rng.random() * TAU, rng.uniform(-0.6, 1.0)
            d = vec(math.cos(a) * math.cos(b), math.sin(b), math.sin(a) * math.cos(b))
            p = c + d * rng.uniform(0.15, 0.5)
            carte(m, "feuillage", p - d * 0.3, p + d * 0.3, 0.62, 0.1, 1, rng.uniform(0.7, 1.0))
    return m


def arbre_mort():
    m = Modele("arbre_mort")
    rng = random.Random(8)

    def branche(a, d, long_, r, n):
        b = a + d * long_
        m.ajouter("ecorce", tube([a, a.lerp(b, 0.5) + vec(rng.uniform(-0.08, 0.08), 0.05, rng.uniform(-0.08, 0.08)), b],
                                 [r, r * 0.75, r * 0.45], 7), teinte=0.75)
        if n > 0:
            for _ in range(2):
                nd = (d + vec(rng.uniform(-0.9, 0.9), rng.uniform(0.0, 0.8), rng.uniform(-0.9, 0.9))).normalized()
                branche(a.lerp(b, rng.uniform(0.55, 1.0)), nd, long_ * 0.66, r * 0.5, n - 1)

    branche(vec(0, 0, 0), vec(0.05, 1, 0).normalized(), 1.7, 0.2, 3)
    return m


def palmier():
    m = Modele("palmier")
    rng = random.Random(12)
    chemin = [vec(0, 0, 0), vec(0.05, 0.9, 0), vec(0.2, 1.8, 0), vec(0.42, 2.7, 0), vec(0.62, 3.4, 0)]
    m.ajouter("ecorce", tube(chemin, [0.2, 0.14, 0.12, 0.11, 0.13], 10), teinte=1.0)
    for k in range(14):
        y = 0.25 + k * 0.22
        x = 0.62 * (y / 3.4) ** 2
        m.ajouter("ecorce", tore(0.135 - k * 0.002, 0.028, (x, y, 0), 14, 5), teinte=0.7)
    tete = vec(0.62, 3.4, 0)
    for i in range(11):
        a = TAU * i / 11 + rng.random() * 0.4
        d = vec(math.cos(a), 0, math.sin(a))
        bout = tete + d * rng.uniform(1.4, 1.9) + vec(0, rng.uniform(-0.7, 0.35), 0)
        carte(m, "palme", tete, bout, 0.75, 0.3, 5, rng.uniform(0.8, 1.0))
    for i in range(3):
        a = TAU * i / 3
        m.ajouter("bois_sombre", ellipsoide((0.1, 0.12, 0.1), tete + vec(math.cos(a) * 0.14, -0.14, math.sin(a) * 0.14), 10, 8))
    return m


def buisson():
    m = Modele("buisson")
    rng = random.Random(21)
    for _ in range(14):
        a, b = rng.random() * TAU, rng.uniform(0.1, 1.2)
        d = vec(math.cos(a) * math.cos(b), math.sin(b), math.sin(a) * math.cos(b))
        carte(m, "feuillage", d * 0.05, d * 0.42, 0.34, 0.1, 1, rng.uniform(0.7, 1.0))
    return m


def touffe():
    m = Modele("touffe")
    rng = random.Random(31)
    for _ in range(22):
        a, r = rng.random() * TAU, rng.random() * 0.12
        x, z = math.cos(a) * r, math.sin(a) * r
        h = rng.uniform(0.09, 0.26)
        dx, dz = x * rng.uniform(0.5, 1.6), z * rng.uniform(0.5, 1.6)
        sommets = [vec(x - 0.008, 0, z), vec(x + 0.008, 0, z), vec(x + dx, h, z + dz)]
        m.ajouter("brin", (sommets, [(0, 1, 2)]), lisse=False, teinte=rng.uniform(0.65, 1.15))
    return m


# --- Roches et reliefs -------------------------------------------------------------

def _roc(m, centre, rayons, graine, matiere="roche", rot=0.0):
    forme = ellipsoide(rayons, (0, 0, 0), 22, 14)
    forme = bruiter(forme, max(rayons) * 0.36, 2.4 / max(rayons), graine)
    forme = bruiter(forme, max(rayons) * 0.10, 8.0 / max(rayons), graine + 1)
    m.ajouter(matiere, placer(forme, centre, (0, rot, 0)), lisse=True)


def rocher_1():
    m = Modele("rocher_1")
    _roc(m, (0, 0.28, 0), (0.62, 0.48, 0.55), 1)
    _roc(m, (0.42, 0.12, 0.34), (0.22, 0.2, 0.24), 2)
    _roc(m, (-0.4, 0.08, -0.38), (0.16, 0.14, 0.18), 3)
    return m


def rocher_2():
    m = Modele("rocher_2")
    _roc(m, (-0.14, 0.34, 0.02), (0.5, 0.58, 0.5), 7)
    _roc(m, (0.36, 0.2, -0.16), (0.34, 0.34, 0.38), 8)
    _roc(m, (0.12, 0.08, 0.46), (0.18, 0.14, 0.16), 9)
    return m


def bloc_rocheux():
    m = Modele("bloc_rocheux")
    _roc(m, (0, 0.72, 0), (0.72, 1.05, 0.68), 11)
    _roc(m, (0.38, 0.38, 0.3), (0.4, 0.6, 0.38), 12)
    _roc(m, (-0.45, 0.22, -0.28), (0.32, 0.36, 0.36), 13)
    return m


def falaise():
    """Grand relief du paysage lointain."""
    m = Modele("falaise")
    _roc(m, (0, 1.6, 0), (3.2, 3.4, 2.6), 21)
    _roc(m, (2.4, 0.8, 0.8), (1.9, 2.2, 1.7), 22)
    _roc(m, (-2.2, 0.6, -0.6), (1.7, 1.5, 1.9), 23)
    return m


def cailloux():
    m = Modele("cailloux")
    rng = random.Random(41)
    for i in range(6):
        r = rng.uniform(0.025, 0.09)
        _roc(m, (rng.uniform(-0.4, 0.4), r * 0.4, rng.uniform(-0.4, 0.4)), (r, r * 0.7, r * rng.uniform(0.7, 1.3)), 40 + i)
    return m


def neige_tas():
    m = Modele("neige_tas")
    for c, r, g in [((0, 0, 0), (0.55, 0.17, 0.42), 1), ((0.3, 0, 0.2), (0.3, 0.12, 0.3), 2), ((-0.35, 0, -0.1), (0.25, 0.1, 0.22), 3)]:
        m.ajouter("neige", bruiter(ellipsoide(r, c, 16, 7, bas=-0.1), 0.035, 5, g))
    return m


def debris():
    m = Modele("debris")
    rng = random.Random(51)
    for i in range(7):
        t = (rng.uniform(0.05, 0.22), rng.uniform(0.015, 0.05), rng.uniform(0.04, 0.14))
        m.ajouter(rng.choice(["beton", "brique", "beton", "acier_sombre"]),
                  boite(t, (rng.uniform(-0.45, 0.45), t[1] / 2, rng.uniform(-0.45, 0.45)), 0.008, 1,
                        (rng.uniform(-0.2, 0.2), rng.random() * TAU, rng.uniform(-0.2, 0.2))))
    m.ajouter("rouille", tube([(-0.3, 0.02, 0.1), (0.05, 0.03, -0.05), (0.28, 0.1, -0.22)], 0.012, 6))
    return m


def champignons():
    m = Modele("champignons")
    rng = random.Random(61)
    for _ in range(5):
        x, z = rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3)
        h = rng.uniform(0.1, 0.34)
        m.ajouter("chair_sombre", tube([(x, 0, z), (x + 0.02, h * 0.6, z), (x + 0.03, h, z + 0.02)], [0.022, 0.014, 0.012], 6))
        m.ajouter("veine", ellipsoide((h * 0.22, h * 0.12, h * 0.22), (x + 0.03, h, z + 0.02), 12, 6, bas=-0.1))
    return m


def cristaux():
    m = Modele("cristaux")
    rng = random.Random(71)
    for _ in range(7):
        a = rng.random() * TAU
        r = rng.random() * 0.2
        cristal(m, "cristal", (math.cos(a) * r, -0.02, math.sin(a) * r),
                (math.cos(a) * 0.6, 1.0, math.sin(a) * 0.6), rng.uniform(0.15, 0.5), rng.uniform(0.02, 0.05))
    return m


def cristal_geant():
    m = Modele("cristal_geant")
    rng = random.Random(72)
    cristal(m, "glacon", (0, -0.2, 0), (0.08, 1, 0.02), 4.2, 0.62)
    for _ in range(7):
        a = rng.random() * TAU
        cristal(m, "glacon", (math.cos(a) * 0.5, -0.2, math.sin(a) * 0.5),
                (math.cos(a) * 0.5, 1.0, math.sin(a) * 0.5), rng.uniform(1.2, 2.8), rng.uniform(0.18, 0.36))
    _roc(m, (0, 0.05, 0), (1.1, 0.4, 1.0), 73, "glace")
    return m


def spire():
    """Flèche vivante des nids."""
    m = Modele("spire")
    rng = random.Random(81)
    for k in range(3):
        a0 = TAU * k / 3
        pts, rayons = [], []
        for i in range(12):
            t = i / 11
            a = a0 + t * 2.4
            r = 0.55 * (1 - t) + 0.05
            pts.append(vec(math.cos(a) * r, t * (3.4 + k * 0.4), math.sin(a) * r))
            rayons.append(0.34 * (1 - t) ** 0.8 + 0.02)
        m.ajouter("organique", bruiter(tube(pts, rayons, 12), 0.07, 3.0, 82 + k))
        for i in (3, 5, 8):
            m.ajouter("veine", ellipsoide((0.075, 0.1, 0.075), pts[i] + vec(rng.uniform(-0.2, 0.2), 0, rng.uniform(-0.2, 0.2)), 10, 8))
    return m


# --- Murs, fenêtres, portes --------------------------------------------------------

def _rondins(m, x0, x1, matiere="rondin", z=0.0):
    for i in range(8):
        y = 0.14 + i * 0.275
        r = 0.152 if i % 2 == 0 else 0.142
        forme = tube([(x0, y, z), ((x0 + x1) / 2, y, z), (x1, y, z)], r, 12)
        m.ajouter(matiere, forme, teinte=0.82 + 0.18 * ((i * 37) % 5) / 4)


def _mur_bois(m, x0, x1):
    _rondins(m, x0, x1)


def _poteau_bois(m):
    m.ajouter("bois_sombre", boite((0.42, 2.26, 0.42), (0, 1.13, 0), 0.045))
    m.ajouter("bois_sombre", boite((0.5, 0.09, 0.5), (0, 2.25, 0), 0.025))


def _briques(m, x0, x1, ep, matiere="brique"):
    xc, l = (x0 + x1) / 2, x1 - x0
    m.ajouter(matiere, boite((l, 2.0, ep), (xc, 1.12, 0), 0.012, 1))
    m.ajouter("beton", boite((l, 0.12, ep + 0.1), (xc, 0.06, 0), 0.02))
    m.ajouter("beton", boite((l, 0.1, ep + 0.08), (xc, 2.16, 0), 0.025))


def _mur_brique(m, x0, x1):
    _briques(m, x0, x1, 0.38)


def _poteau_brique(m):
    m.ajouter("brique", boite((0.5, 2.1, 0.5), (0, 1.1, 0), 0.015, 1))
    m.ajouter("beton", boite((0.62, 0.12, 0.62), (0, 0.06, 0), 0.02))
    m.ajouter("beton", boite((0.6, 0.12, 0.6), (0, 2.2, 0), 0.03))


def _mur_gres(m, x0, x1):
    xc, l = (x0 + x1) / 2, x1 - x0
    forme = subdiviser(boite((l, 2.14, 0.42), (xc, 1.07, 0), 0.06), 3)
    m.ajouter("gres", bruiter(forme, 0.028, 3.5, 5))
    m.ajouter("bois_sombre", cylindre(0.06, 0.06, 0.66, (xc, 1.92, 0), 10, rot=COUCHE_Z))


def _poteau_gres(m):
    forme = subdiviser(boite((0.52, 2.3, 0.52), (0, 1.15, 0), 0.1), 3)
    m.ajouter("gres", bruiter(forme, 0.035, 3.0, 6))


def _mur_acier(m, x0, x1):
    xc, l = (x0 + x1) / 2, x1 - x0
    m.ajouter("tole", boite((l, 2.0, 0.14), (xc, 1.1, 0), 0.008, 1))
    x = x0 + 0.06
    while x < x1:
        for z in (-0.085, 0.085):
            m.ajouter("tole", boite((0.07, 1.98, 0.05), (x, 1.1, z), 0.016))
        x += 0.14
    m.ajouter("acier_sombre", boite((l, 0.14, 0.3), (xc, 0.07, 0), 0.02))
    m.ajouter("acier_sombre", boite((l, 0.1, 0.24), (xc, 2.14, 0), 0.02))
    m.ajouter("peint_jaune", boite((l, 0.035, 0.26), (xc, 1.02, 0), 0.008))


def _poteau_acier(m):
    m.ajouter("acier_sombre", boite((0.34, 2.24, 0.34), (0, 1.12, 0), 0.03))
    for y in (0.3, 1.0, 1.7):
        for x, z in ((-0.172, 0), (0.172, 0), (0, -0.172), (0, 0.172)):
            m.ajouter("acier", cylindre(0.025, 0.025, 0.02, (x, y, z), 8, rot=COUCHE_X if x else COUCHE_Z))
    m.ajouter("peint_jaune", boite((0.4, 0.08, 0.4), (0, 2.26, 0), 0.02))


def _mur_beton(m, x0, x1):
    xc, l = (x0 + x1) / 2, x1 - x0
    m.ajouter("beton", boite((l, 2.14, 0.36), (xc, 1.07, 0), 0.02))
    for y in (0.72, 1.44):
        m.ajouter("acier_sombre", boite((l, 0.03, 0.375), (xc, y, 0), 0.006, 1))
    m.ajouter("acier", boite((l, 0.07, 0.42), (xc, 2.18, 0), 0.015))


def _poteau_beton(m):
    m.ajouter("beton", boite((0.52, 2.24, 0.52), (0, 1.12, 0), 0.04))
    m.ajouter("acier_sombre", boite((0.56, 0.1, 0.56), (0, 2.25, 0), 0.02))
    m.ajouter("neon", boite((0.03, 0.34, 0.532), (0, 1.85, 0), 0.004, 1))


def _mur_blindage(m, x0, x1):
    xc, l = (x0 + x1) / 2, x1 - x0
    m.ajouter("blindage", boite((l, 2.34, 0.54), (xc, 1.17, 0), 0.05))
    for z in (-0.29, 0.29):
        m.ajouter("acier_sombre", boite((l * 0.66, 1.5, 0.07), (xc, 1.15, z), 0.03))
    m.ajouter("acier", boite((l, 0.12, 0.66), (xc, 0.06, 0), 0.03))
    m.ajouter("acier", boite((l, 0.1, 0.62), (xc, 2.36, 0), 0.03))


def _poteau_blindage(m):
    m.ajouter("blindage", boite((0.72, 2.4, 0.72), (0, 1.2, 0), 0.09))
    m.ajouter("acier", boite((0.78, 0.12, 0.78), (0, 0.06, 0), 0.03))
    m.ajouter("acier_sombre", boite((0.62, 0.12, 0.62), (0, 2.45, 0), 0.03))
    for y in (1.7, 1.82, 1.94):
        m.ajouter("voyant_rouge", boite((0.05, 0.03, 0.734), (0, y, 0), 0.004, 1))


def _mur_organique(m, x0, x1):
    xc = (x0 + x1) / 2
    rng = random.Random(int((x0 + 2) * 97))
    n = max(2, int((x1 - x0) / 0.2))
    for i in range(n):
        x = x0 + (x1 - x0) * (i + 0.5) / n
        h = rng.uniform(1.85, 2.35)
        pts = [vec(x, 0, rng.uniform(-0.05, 0.05)), vec(x + rng.uniform(-0.07, 0.07), h * 0.5, rng.uniform(-0.07, 0.07)),
               vec(x + rng.uniform(-0.09, 0.09), h, rng.uniform(-0.08, 0.08))]
        m.ajouter("organique", bruiter(tube(pts, [0.19, 0.14, 0.05], 10), 0.04, 6, i))
    m.ajouter("chair_sombre", bruiter(subdiviser(boite((x1 - x0, 1.4, 0.24), (xc, 0.7, 0), 0.08), 2), 0.07, 4, 9))
    m.ajouter("veine", tube([(x0, 0.4, -0.19), (xc, 0.9 + 0.3 * rng.random(), -0.21), (x1, 0.55, -0.19)], 0.016, 6))
    m.ajouter("veine", tube([(x0, 0.55, 0.19), (xc, 0.4 + 0.5 * rng.random(), 0.21), (x1, 1.1, 0.19)], 0.016, 6))


def _poteau_organique(m):
    pts = [vec(0, 0, 0), vec(0.04, 0.8, 0.02), vec(-0.03, 1.6, -0.02), vec(0.02, 2.4, 0)]
    m.ajouter("organique", bruiter(tube(pts, [0.36, 0.26, 0.22, 0.07], 14), 0.08, 4, 3))
    m.ajouter("veine", ellipsoide((0.11, 0.15, 0.11), (0.05, 1.75, -0.19), 12, 10))


def _mur_glace(m, x0, x1):
    rng = random.Random(int((x0 + 2) * 131))
    xc = (x0 + x1) / 2
    m.ajouter("glace", bruiter(subdiviser(boite((x1 - x0, 1.6, 0.36), (xc, 0.8, 0), 0.08), 2), 0.07, 3, 4), lisse=False)
    n = max(2, int((x1 - x0) / 0.22))
    for i in range(n):
        x = x0 + (x1 - x0) * (i + 0.5) / n
        cristal(m, "glacon", (x, 1.0, rng.uniform(-0.08, 0.08)), (rng.uniform(-0.15, 0.15), 1, rng.uniform(-0.15, 0.15)),
                rng.uniform(0.8, 1.5), rng.uniform(0.11, 0.18))


def _poteau_glace(m):
    cristal(m, "glacon", (0, 0, 0), (0.03, 1, 0.02), 2.7, 0.34)
    for i in range(4):
        a = TAU * i / 4 + 0.5
        cristal(m, "glacon", (math.cos(a) * 0.2, 0, math.sin(a) * 0.2), (math.cos(a) * 0.2, 1, math.sin(a) * 0.2),
                1.1 + 0.2 * i, 0.15)
    _roc(m, (0, 0.05, 0), (0.42, 0.2, 0.42), 17, "glace")


def _mur_coque(m, x0, x1):
    xc, l = (x0 + x1) / 2, x1 - x0
    forme = colonne([(0, l / 2, 0.42), (0.55, l / 2, 0.36), (1.3, l / 2, 0.27), (2.0, l / 2, 0.18)], 24, 6.0, centre=(xc, 0))
    m.ajouter("coque", forme)
    for y, p in ((0.32, 0.40), (1.55, 0.243)):
        m.ajouter("cristal", boite((l, 0.022, p * 2 + 0.012), (xc, y, 0), 0.003, 1))
    m.ajouter("acier_sombre", boite((l, 0.07, 0.42), (xc, 2.01, 0), 0.02))


def _poteau_coque(m):
    m.ajouter("coque", colonne([(0, 0.46, 0.46), (0.5, 0.40, 0.40), (1.5, 0.3, 0.3), (2.1, 0.22, 0.22)], 24, 3.0))
    m.ajouter("acier_sombre", cylindre(0.24, 0.2, 0.12, (0, 2.15, 0), 16))
    m.ajouter("cristal", tore(0.405, 0.011, (0, 0.5, 0), 32, 6))


MURS = {
    "bois": (_poteau_bois, _mur_bois, "bois_sombre"),
    "brique": (_poteau_brique, _mur_brique, "peint_blanc"),
    "gres": (_poteau_gres, _mur_gres, "bois_sombre"),
    "acier": (_poteau_acier, _mur_acier, "acier_sombre"),
    "beton": (_poteau_beton, _mur_beton, "acier_sombre"),
    "blindage": (_poteau_blindage, _mur_blindage, "acier"),
    "organique": (_poteau_organique, _mur_organique, "chair_sombre"),
    "glace": (_poteau_glace, _mur_glace, "acier"),
    "coque": (_poteau_coque, _mur_coque, "acier"),
}


def _fenetre(nom, mur, cadre):
    """Mur sur la largeur d'une case, percé entre 0,8 et 1,75 m, le long de x."""
    m = Modele(nom)
    bas, haut = 0.8, 1.75
    if nom.endswith("bois"):
        for i in (0, 1, 2):
            y = 0.14 + i * 0.275
            m.ajouter("rondin", tube([(-0.75, y, 0), (0.75, y, 0)], 0.147, 12))
        for i in (6, 7):
            y = 0.14 + i * 0.275
            m.ajouter("rondin", tube([(-0.75, y, 0), (0.75, y, 0)], 0.147, 12))
    else:
        matiere = {"brique": "brique", "gres": "gres", "acier": "tole", "beton": "beton", "organique": "chair_sombre",
                   "glace": "glace", "blindage": "blindage", "coque": "coque"}[nom.split("_")[1]]
        m.ajouter(matiere, boite((1.5, bas, 0.36), (0, bas / 2, 0), 0.02))
        m.ajouter(matiere, boite((1.5, 2.18 - haut, 0.36), (0, (2.18 + haut) / 2, 0), 0.02))
    for x in (-0.66, 0.66):
        m.ajouter(cadre, boite((0.18, haut - bas, 0.34), (x, (bas + haut) / 2, 0), 0.02))
    m.ajouter(cadre, boite((1.2, 0.08, 0.44), (0, bas, 0), 0.02))
    m.ajouter(cadre, boite((1.2, 0.07, 0.36), (0, haut, 0), 0.02))
    m.ajouter(cadre, boite((0.05, haut - bas, 0.07), (0, (bas + haut) / 2, 0), 0.01))
    m.ajouter(cadre, boite((1.15, 0.045, 0.07), (0, (bas + haut) / 2, 0), 0.01))
    m.ajouter("vitre", boite((1.16, haut - bas, 0.018), (0, (bas + haut) / 2, 0), 0.002, 1))
    return m


def _fabrique(nom, dessin):
    def f():
        m = Modele(nom)
        dessin(m)
        return m
    f.__name__ = nom
    return f


# Un quart de case plein, pour l'intérieur des massifs : matière, hauteur, dessus.
PLEINS = {
    "bois": ("bois_sombre", 2.16, "planches"),
    "brique": ("brique", 2.12, "beton"),
    "gres": ("gres", 2.12, "gres"),
    "acier": ("tole", 2.12, "acier_sombre"),
    "beton": ("beton", 2.14, "beton"),
    "blindage": ("blindage", 2.32, "acier_sombre"),
    "organique": ("chair_sombre", 1.75, "organique"),
    "glace": ("glace", 1.65, "glace"),
    "coque": ("coque", 1.96, "acier_sombre"),
}


def _plein(m, style):
    matiere, h, dessus = PLEINS[style]
    if style in ("organique", "glace", "gres"):
        graine = len(style) * 7
        forme = subdiviser(boite((0.76, h, 0.76), (0, h / 2, 0), 0.08), 3)
        m.ajouter(matiere, bruiter(forme, 0.035 if style == "gres" else 0.07, 3.5, graine))
        if style == "organique":
            for k, (x, z, r) in enumerate(((-0.14, 0.1, 0.24), (0.17, -0.12, 0.2))):
                m.ajouter(dessus, bruiter(ellipsoide((r, r * 0.85, r), (x, h - 0.02, z), 14, 10), 0.04, 6, k))
        elif style == "glace":
            for k, (x, z) in enumerate(((-0.16, 0.12), (0.18, -0.14), (0.05, 0.2))):
                cristal(m, "glacon", (x, h - 0.1, z), (x * 0.6, 1, z * 0.6), 0.45 + 0.12 * k, 0.13)
        return
    m.ajouter(matiere, boite((0.76, h - 0.05, 0.76), (0, (h - 0.05) / 2, 0), 0.01, 1))
    m.ajouter(dessus, boite((0.74, 0.07, 0.74), (0, h - 0.035, 0), 0.012, 1))


def massif():
    """Roche jamais creusée, pour les cases hors des salles de la base."""
    m = Modele("massif")
    forme = subdiviser(boite((1.54, 2.45, 1.54), (0, 1.22, 0), 0.12), 3)
    m.ajouter("roche", bruiter(forme, 0.11, 2.2, 31), teinte=0.55)
    return m


FABRIQUES_MURS = []
for _nom, (_poteau, _bras, _cadre) in MURS.items():
    FABRIQUES_MURS.append(_fabrique("poteau_" + _nom, _poteau))
    FABRIQUES_MURS.append(_fabrique("bras_" + _nom, lambda m, f=_bras, n=_nom: f(m, 0.2 if n != "blindage" else 0.3, 0.75)))
    FABRIQUES_MURS.append(_fabrique("travee_" + _nom, lambda m, f=_bras: f(m, -0.75, 0.75)))
    FABRIQUES_MURS.append(_fabrique("plein_" + _nom, lambda m, n=_nom: _plein(m, n)))
    _f = (lambda n=_nom, c=_cadre, b=_bras: _fenetre("fenetre_" + n, b, c))
    _f.__name__ = "fenetre_" + _nom
    FABRIQUES_MURS.append(_f)


def neige_poteau():
    m = Modele("neige_poteau")
    m.ajouter("neige", bruiter(ellipsoide((0.3, 0.09, 0.3), (0, 0, 0), 18, 6, bas=-0.2), 0.025, 7, 1))
    return m


def neige_bras():
    m = Modele("neige_bras")
    m.ajouter("neige", bruiter(ellipsoide((0.36, 0.085, 0.2), (0.48, 0, 0), 20, 6, bas=-0.2), 0.025, 7, 2))
    return m


def _encadrement(nom, matiere, linteau):
    m = Modele(nom)
    for x in (-0.68, 0.68):
        m.ajouter(matiere, boite((0.14, 2.2, 0.5), (x, 1.1, 0), 0.025))
    m.ajouter(linteau, boite((1.5, 0.14, 0.54), (0, 2.18, 0), 0.03))
    return m


def encadrement_bois():
    return _encadrement("encadrement_bois", "bois_sombre", "bois_sombre")


def encadrement_pierre():
    return _encadrement("encadrement_pierre", "beton", "beton")


def encadrement_metal():
    m = _encadrement("encadrement_metal", "acier_sombre", "peint_jaune")
    m.ajouter("voyant_rouge", boite((0.1, 0.05, 0.56), (0, 2.18, 0), 0.01))
    return m


def porte_bois():
    """Battant, charnière à l'origine, le long de +x."""
    m = Modele("porte_bois")
    for i in range(6):
        m.ajouter("bois", boite((0.196, 2.05, 0.07), (0.1 + i * 0.2, 1.03, 0), 0.012), teinte=0.85 + 0.15 * (i % 3) / 2)
    for y in (0.35, 1.7):
        m.ajouter("acier_sombre", boite((1.16, 0.09, 0.095), (0.6, y, 0), 0.01))
    for z in (-0.06, 0.06):
        m.ajouter("acier", ellipsoide((0.035, 0.035, 0.03), (1.05, 1.02, z), 10, 8))
    return m


def porte_metal():
    m = Modele("porte_metal")
    m.ajouter("acier", boite((1.2, 2.05, 0.08), (0.6, 1.03, 0), 0.02))
    for y in (0.55, 1.5):
        m.ajouter("acier_sombre", boite((0.92, 0.62, 0.1), (0.6, y, 0), 0.03))
    m.ajouter("peint_jaune", boite((1.18, 0.07, 0.105), (0.6, 1.02, 0), 0.01))
    m.ajouter("ecran", boite((0.09, 0.06, 0.12), (1.05, 1.18, 0), 0.01))
    return m


# --- Obstacles ----------------------------------------------------------------------

def caisse_bois():
    m = Modele("caisse_bois")
    t, h = 0.94, 0.86
    m.ajouter("planches", boite((t - 0.08, h - 0.08, t - 0.08), (0, h / 2, 0), 0.01, 1), teinte=0.9)
    b = 0.085
    for x in (-1, 1):
        for z in (-1, 1):
            m.ajouter("bois", boite((b, h, b), (x * (t - b) / 2, h / 2, z * (t - b) / 2), 0.012))
    for y in (b / 2, h - b / 2):
        for s in (-1, 1):
            m.ajouter("bois", boite((t, b, b), (0, y, s * (t - b) / 2), 0.012))
            m.ajouter("bois", boite((b, b, t), (s * (t - b) / 2, y, 0), 0.012))
    diag = math.atan2(h - 2 * b, t - 2 * b)
    long_ = math.hypot(t - 2 * b, h - 2 * b)
    for s in (-1, 1):
        m.ajouter("bois", boite((long_, b * 0.8, 0.03), (0, h / 2, s * (t / 2 - 0.028)), 0.006, 1, (0, 0, diag * s)))
        m.ajouter("bois", boite((0.03, b * 0.8, long_), (s * (t / 2 - 0.028), h / 2, 0), 0.006, 1, (diag * s, 0, 0)))
    return m


def caisse_metal():
    m = Modele("caisse_metal")
    m.ajouter("peint_vert", boite((1.02, 0.6, 0.72), (0, 0.33, 0), 0.05))
    m.ajouter("peint_vert", boite((1.06, 0.14, 0.76), (0, 0.72, 0), 0.04))
    for x in (-0.36, 0.36):
        m.ajouter("acier_sombre", boite((0.08, 0.82, 0.79), (x, 0.41, 0), 0.015))
    for x in (-0.14, 0.14):
        m.ajouter("acier", boite((0.07, 0.12, 0.03), (x, 0.63, -0.39), 0.01))
    m.ajouter("peint_jaune", boite((0.3, 0.14, 0.008), (0, 0.36, -0.365), 0.002))
    m.ajouter("peint_vert", boite((0.5, 0.3, 0.45), (0.14, 0.94, 0.04), 0.035, rot=(0, 0.3, 0)))
    m.ajouter("ecran", boite((0.12, 0.02, 0.008), (-0.2, 0.5, -0.366), 0.002))
    return m


def cuve():
    m = Modele("cuve")
    m.ajouter("peint_rouge", colonne([(0.12, 0.42, 0.42), (0.22, 0.54, 0.54), (1.38, 0.54, 0.54), (1.52, 0.44, 0.44),
                                      (1.6, 0.2, 0.2)], 24))
    for y in (0.5, 1.16):
        m.ajouter("acier_sombre", tore(0.545, 0.028, (0, y, 0), 32, 6))
    m.ajouter("peint_jaune", colonne([(0.76, 0.548, 0.548), (0.93, 0.548, 0.548)], 24, ferme_bas=False, ferme_haut=False))
    for i in range(3):
        a = TAU * i / 3 + 0.4
        m.ajouter("acier_sombre", boite((0.09, 0.26, 0.09), (math.cos(a) * 0.4, 0.13, math.sin(a) * 0.4), 0.015))
    m.ajouter("acier", cylindre(0.09, 0.09, 0.14, (0, 1.66, 0), 12))
    m.ajouter("acier", tore(0.13, 0.018, (0, 1.76, 0), 16, 6))
    m.ajouter("acier", tube([(0.2, 1.54, 0), (0.45, 1.6, 0), (0.62, 1.4, 0), (0.62, 0.1, 0)], 0.035, 8))
    m.ajouter("voyant_rouge", ellipsoide((0.045, 0.045, 0.045), (0, 1.86, 0), 8, 6))
    return m


def voiture():
    """Berline le long de x. La caisse (surface « carrosserie ») prend la couleur voulue en jeu."""
    m = Modele("voiture")

    def profil(pts, largeur, matiere, biseau=0.07):
        """Extrude un profil (x, y) sur la largeur."""
        n = len(pts)
        sommets = [vec(x, y, -largeur / 2) for x, y in pts] + [vec(x, y, largeur / 2) for x, y in pts]
        faces = [tuple(range(n))[::-1], tuple(range(n, 2 * n))]
        faces += [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)]
        import bmesh
        bm = bmesh.new()
        vs = [bm.verts.new(p) for p in sommets]
        for f in faces:
            bm.faces.new([vs[i] for i in f])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        if biseau:
            bmesh.ops.bevel(bm, geom=bm.edges[:], offset=biseau, offset_type='OFFSET', segments=3, profile=0.6,
                            affect='EDGES', clamp_overlap=True)
        bm.verts.index_update()
        forme = ([v.co.copy() for v in bm.verts], [tuple(v.index for v in f.verts) for f in bm.faces])
        bm.free()
        m.ajouter(matiere, forme)

    profil([(-0.72, 0.3), (0.72, 0.3), (0.73, 0.62), (0.66, 0.74), (0.34, 0.8), (-0.70, 0.83), (-0.74, 0.55)], 0.98,
           "carrosserie")
    profil([(-0.55, 0.8), (0.30, 0.8), (0.08, 1.15), (-0.38, 1.17)], 0.88, "vitre", 0.04)
    profil([(-0.40, 1.14), (0.10, 1.13), (0.07, 1.20), (-0.37, 1.22)], 0.9, "carrosserie", 0.025)
    for x in (-0.47, 0.46):
        for z in (-0.47, 0.47):
            m.ajouter("caoutchouc", cylindre(0.21, 0.21, 0.17, (x, 0.21, z), 20, rot=COUCHE_Z, biseau=0.04))
            m.ajouter("acier", cylindre(0.11, 0.11, 0.185, (x, 0.21, z), 14, rot=COUCHE_Z, biseau=0.02))
            m.ajouter("caoutchouc", tore(0.245, 0.035, (x, 0.23, z * 1.04), 20, 6, rot=COUCHE_Z, arc=math.pi))
    for z in (-0.32, 0.32):
        m.ajouter("lampe", boite((0.035, 0.09, 0.18), (0.725, 0.56, z), 0.012))
        m.ajouter("voyant_rouge", boite((0.035, 0.08, 0.17), (-0.738, 0.64, z), 0.012))
    m.ajouter("acier_sombre", boite((0.12, 0.14, 1.0), (0.69, 0.38, 0), 0.035))
    m.ajouter("acier_sombre", boite((0.12, 0.14, 1.0), (-0.70, 0.38, 0), 0.035))
    return m


def conteneur():
    m = Modele("conteneur")
    m.ajouter("carrosserie", boite((1.38, 1.86, 1.24), (0, 0.97, 0), 0.02))
    x = -0.6
    while x <= 0.6:
        for z in (-0.63, 0.63):
            m.ajouter("carrosserie", boite((0.09, 1.66, 0.05), (x, 0.97, z), 0.018))
        x += 0.17
    for y in (0.06, 1.9):
        m.ajouter("acier_sombre", boite((1.44, 0.1, 1.32), (0, y, 0), 0.02))
    for z in (-0.3, -0.1, 0.1, 0.3):
        m.ajouter("acier", cylindre(0.016, 0.016, 1.7, (0.705, 0.97, z), 8))
    return m


def armoire():
    """Meuble technique : baie d'équipements."""
    m = Modele("armoire")
    m.ajouter("acier", boite((1.3, 1.85, 0.9), (0, 0.93, 0), 0.04))
    for x in (-0.33, 0.33):
        m.ajouter("acier_sombre", boite((0.56, 1.55, 0.04), (x, 0.95, -0.46), 0.012))
        for k in range(7):
            m.ajouter("caoutchouc", boite((0.44, 0.025, 0.02), (x, 0.4 + k * 0.07, -0.485), 0.005, 1))
        for k in range(3):
            m.ajouter("ecran" if k != 1 else "voyant_rouge", boite((0.05, 0.022, 0.012), (x - 0.15 + k * 0.1, 1.5, -0.485), 0.003, 1))
    m.ajouter("acier_sombre", boite((1.34, 0.09, 0.94), (0, 1.89, 0), 0.02))
    return m


def cloture_bois():
    m = Modele("cloture_bois")
    for x in (-0.68, 0.0, 0.68):
        m.ajouter("bois_sombre", colonne([(0, 0.062, 0.062), (1.02, 0.055, 0.055), (1.12, 0.012, 0.012)], 6, centre=(x, 0)))
    for y, i in ((0.42, 0), (0.82, 1)):
        m.ajouter("bois", boite((1.52, 0.11, 0.045), (0, y, -0.06), 0.012, rot=(0, 0, 0.015 - 0.03 * i)))
    for x in (-0.34, 0.34):
        m.ajouter("bois", boite((0.1, 0.86, 0.03), (x, 0.55, -0.085), 0.01, rot=(0, 0, x * 0.08)))
    return m


def cloture_metal():
    m = Modele("cloture_metal")
    for x in (-0.72, 0.72):
        m.ajouter("acier_sombre", cylindre(0.045, 0.045, 1.15, (x, 0.58, 0), 10))
    for y in (0.18, 0.62, 1.08):
        m.ajouter("acier", cylindre(0.024, 0.024, 1.5, (0, y, 0), 8, rot=COUCHE_X))
    x = -0.6
    while x <= 0.6:
        m.ajouter("acier", cylindre(0.011, 0.011, 0.92, (x, 0.63, 0), 6))
        x += 0.15
    return m


def lampadaire():
    m = Modele("lampadaire")
    m.ajouter("acier_sombre", colonne([(0, 0.2, 0.2), (0.1, 0.17, 0.17), (0.3, 0.09, 0.09), (1.2, 0.065, 0.065),
                                       (2.85, 0.05, 0.05)], 12))
    m.ajouter("acier_sombre", tore(0.075, 0.02, (0, 1.2, 0), 14, 6))
    m.ajouter("acier_sombre", cylindre(0.2, 0.15, 0.06, (0, 2.88, 0), 8, biseau=0.01))
    m.ajouter("lampe", colonne([(2.91, 0.11, 0.11), (3.2, 0.16, 0.16)], 8), lisse=False)
    for i in range(4):
        a = TAU * i / 4 + TAU / 8
        m.ajouter("acier_sombre", tube([(math.cos(a) * 0.12, 2.9, math.sin(a) * 0.12), (math.cos(a) * 0.17, 3.21, math.sin(a) * 0.17)],
                                       0.012, 6))
    m.ajouter("acier_sombre", colonne([(3.2, 0.21, 0.21), (3.3, 0.12, 0.12), (3.38, 0.025, 0.025)], 8), lisse=False)
    return m


def _escalier(nom, marche, limon):
    m = Modele(nom)
    for i in range(10):
        y = (i + 1) * 0.3
        z = 0.66 - i * 0.145
        m.ajouter(marche, boite((1.16, 0.07, 0.24), (0, y, z), 0.014), teinte=0.9 + 0.1 * (i % 2))
    for x in (-0.62, 0.62):
        m.ajouter(limon, tube([(x, 0.02, 0.82), (x, 3.02, -0.66)], 0.07, 4, 4.0, 0.6))
        m.ajouter(limon, cylindre(0.028, 0.028, 0.9, (x, 0.75, 0.64), 8))
        m.ajouter(limon, cylindre(0.028, 0.028, 0.9, (x, 2.25, -0.08), 8))
        m.ajouter(limon, tube([(x, 1.2, 0.66), (x, 2.7, -0.08), (x, 3.55, -0.5)], 0.028, 8))
    return m


def escalier_bois():
    return _escalier("escalier_bois", "planches", "bois_sombre")


def escalier_metal():
    return _escalier("escalier_metal", "acier", "acier_sombre")


def noyau():
    m = Modele("noyau")
    m.ajouter("organique", bruiter(colonne([(0, 0.72, 0.72), (0.2, 0.55, 0.55), (0.55, 0.36, 0.36), (0.75, 0.46, 0.46)], 22),
                                   0.09, 4, 2))
    m.ajouter("veine", bruiter(ellipsoide((0.5, 0.56, 0.5), (0, 1.18, 0), 28, 20), 0.07, 5, 6))
    for i in range(6):
        a = TAU * i / 6
        d = vec(math.cos(a), 0, math.sin(a))
        pts = [d * 0.55, d * 0.78 + vec(0, 0.75, 0), d * 0.68 + vec(0, 1.45, 0), d * 0.3 + vec(0, 1.95, 0)]
        m.ajouter("chair_sombre", bruiter(tube(pts, [0.16, 0.1, 0.075, 0.015], 10), 0.03, 7, i))
        m.ajouter("organique", tube([d * 0.55 + vec(0, 0.06, 0), d * 1.0 + vec(0, 0.02, 0)], [0.1, 0.025], 8))
    return m


def coeur_fosse():
    m = Modele("coeur_fosse")
    m.ajouter("organique", bruiter(colonne([(0, 0.95, 0.95), (0.25, 0.7, 0.7), (0.7, 0.42, 0.42), (0.95, 0.55, 0.55)], 24),
                                   0.12, 3, 4))
    m.ajouter("coeur", bruiter(ellipsoide((0.55, 0.78, 0.55), (0, 1.7, 0), 32, 24), 0.1, 4, 8))
    for i in range(8):
        a = TAU * i / 8 + 0.2
        d = vec(math.cos(a), 0, math.sin(a))
        pts = [d * 0.7, d * 1.0 + vec(0, 1.1, 0), d * 0.85 + vec(0, 2.3, 0), d * 0.3 + vec(0, 2.95, 0)]
        m.ajouter("chair_sombre", bruiter(tube(pts, [0.19, 0.12, 0.09, 0.012], 10), 0.04, 6, i))
        m.ajouter("veine", tube([d * 0.62 + vec(0, 0.9, 0), d * 0.72 + vec(0, 1.6, 0), d * 0.45 + vec(0, 2.2, 0)],
                                [0.03, 0.022, 0.008], 6))
    for y, r in ((1.35, 0.62), (2.05, 0.55)):
        m.ajouter("chair_sombre", tore(r, 0.035, (0, y, 0), 36, 6, rot=(0.25, 0, 0.12)))
    return m


def epave():
    m = Modele("epave")
    rng = random.Random(91)
    m.ajouter("coque", bruiter(subdiviser(boite((0.9, 0.09, 0.66), (0.05, 0.3, 0.05), 0.02, rot=(0.5, 0.4, 0.2)), 3), 0.07, 3, 1))
    m.ajouter("blindage", bruiter(subdiviser(boite((0.5, 0.06, 0.5), (-0.3, 0.14, -0.3), 0.015, rot=(-0.2, 1.1, 0.35)), 2), 0.05, 4, 2))
    for i in range(3):
        a = vec(rng.uniform(-0.5, 0.5), 0.02, rng.uniform(-0.5, 0.5))
        b = vec(rng.uniform(-0.4, 0.4), rng.uniform(0.3, 0.8), rng.uniform(-0.4, 0.4))
        m.ajouter("acier_sombre", tube([a, b], 0.035, 6))
    for i in range(9):
        t = (rng.uniform(0.08, 0.3), rng.uniform(0.04, 0.16), rng.uniform(0.07, 0.22))
        m.ajouter(rng.choice(["blindage", "rouille", "acier_sombre"]),
                  boite(t, (rng.uniform(-0.55, 0.55), t[1] / 2, rng.uniform(-0.55, 0.55)), 0.012, 1,
                        (rng.uniform(-0.4, 0.4), rng.random() * TAU, rng.uniform(-0.4, 0.4))))
    m.ajouter("ecran", boite((0.34, 0.012, 0.03), (0.1, 0.42, -0.02), 0.003, 1, (0.5, 0.4, 0.2)))
    return m


def console():
    m = Modele("console")
    m.ajouter("acier_sombre", boite((0.95, 0.74, 0.42), (0, 0.37, 0.08), 0.04))
    m.ajouter("acier", boite((1.2, 0.09, 0.66), (0, 0.8, 0), 0.03))
    m.ajouter("caoutchouc", boite((0.66, 0.025, 0.24), (0, 0.855, -0.12), 0.006, 1))
    for i in range(10):
        m.ajouter("ecran", boite((0.035, 0.008, 0.022), (-0.27 + i * 0.06, 0.872, -0.12 + 0.05 * ((i * 7) % 3 - 1)), 0.002, 1))
    for x, a in ((-0.33, 0.3), (0.33, -0.3)):
        m.ajouter("acier_sombre", boite((0.55, 0.38, 0.05), (x, 1.14, 0.14), 0.015, rot=(-0.14, a, 0)))
        m.ajouter("ecran", boite((0.48, 0.31, 0.008), (x - math.sin(a) * 0.03, 1.14, 0.14 - math.cos(a) * 0.03), 0.002, 1,
                                 (-0.14, a, 0)))
        m.ajouter("acier", cylindre(0.025, 0.025, 0.14, (x, 0.9, 0.17), 8))
    m.ajouter("caoutchouc", tube([(0.4, 0.8, 0.3), (0.55, 0.4, 0.42), (0.45, 0.02, 0.5), (0.1, 0.02, 0.62)], 0.022, 8))
    return m


def _organe(nom, graine):
    m = Modele(nom)
    rng = random.Random(graine)
    for i in range(5):
        a = TAU * i / 5 + rng.random()
        r = rng.uniform(0.1, 0.42)
        x, z = math.cos(a) * r, math.sin(a) * r
        h = rng.uniform(0.35, 1.25)
        gros = rng.uniform(0.17, 0.32)
        m.ajouter("chair_sombre", tube([(x * 0.4, 0, z * 0.4), (x, h * 0.6, z), (x, h, z)], [0.12, 0.08, 0.1], 8))
        m.ajouter("organique", bruiter(ellipsoide((gros, gros * 1.4, gros), (x, h + gros * 0.7, z), 16, 12), 0.04, 7, graine + i))
        if i % 2 == 0:
            m.ajouter("veine", ellipsoide((gros * 0.36, gros * 0.5, gros * 0.36), (x, h + gros * 1.9, z), 10, 8))
    m.ajouter("organique", bruiter(ellipsoide((0.66, 0.16, 0.66), (0, 0, 0), 24, 6, bas=-0.1), 0.07, 4, graine))
    return m


def organe_1():
    return _organe("organe_1", 101)


def organe_2():
    return _organe("organe_2", 202)


def bloc_glace():
    m = Modele("bloc_glace")
    rng = random.Random(111)
    cristal(m, "glacon", (0, 0, 0), (0.05, 1, 0.03), 2.2, 0.5)
    for i in range(6):
        a = TAU * i / 6 + rng.random() * 0.5
        cristal(m, "glacon", (math.cos(a) * 0.34, 0, math.sin(a) * 0.34), (math.cos(a) * 0.3, 1, math.sin(a) * 0.3),
                rng.uniform(0.7, 1.5), rng.uniform(0.14, 0.26))
    return m


def tourelle():
    m = Modele("tourelle")
    for i in range(3):
        a = TAU * i / 3
        d = vec(math.cos(a), 0, math.sin(a))
        m.ajouter("acier_sombre", tube([d * 0.55, d * 0.22 + vec(0, 0.55, 0), vec(0, 0.82, 0)], [0.05, 0.055, 0.075], 8))
        m.ajouter("acier", cylindre(0.085, 0.085, 0.04, d * 0.55 + vec(0, 0.02, 0), 10))
    m.ajouter("acier", cylindre(0.13, 0.11, 0.22, (0, 0.92, 0), 16))
    m.ajouter("peint_vert", boite((0.46, 0.34, 0.52), (0, 1.2, 0.03), 0.07, 3))
    m.ajouter("acier_sombre", boite((0.2, 0.26, 0.32), (-0.32, 1.18, 0.06), 0.035))
    m.ajouter("peint_jaune", boite((0.47, 0.04, 0.3), (0, 1.12, 0.05), 0.006))
    for x in (-0.07, 0.07):
        m.ajouter("acier_sombre", cylindre(0.032, 0.032, 0.72, (x, 1.22, -0.55), 10, rot=COUCHE_Z))
        m.ajouter("acier", cylindre(0.044, 0.044, 0.09, (x, 1.22, -0.9), 10, rot=COUCHE_Z))
    m.ajouter("acier", cylindre(0.05, 0.05, 0.1, (0.17, 1.4, -0.1), 12, rot=COUCHE_Z))
    m.ajouter("voyant_rouge", cylindre(0.032, 0.032, 0.012, (0.17, 1.4, -0.158), 10, rot=COUCHE_Z))
    return m


# --- Bâtiments du paysage -----------------------------------------------------------

def _immeuble(nom, graine, l, h, p, mur):
    m = Modele(nom)
    rng = random.Random(graine)
    m.ajouter(mur, boite((l, h, p), (0, h / 2, 0), 0.04, 1))
    m.ajouter("beton", boite((l + 0.3, 0.25, p + 0.3), (0, h + 0.1, 0), 0.05))
    etages = int((h - 1.0) / 1.9)
    colonnes = int(l / 1.4)
    for e in range(etages):
        y = 1.5 + e * 1.9
        for i in range(colonnes):
            x = -l / 2 + (i + 0.5) * l / colonnes
            for z, s in ((-p / 2, -1), (p / 2, 1)):
                m.ajouter("acier_sombre", boite((0.78, 1.14, 0.08), (x, y, z), 0.015, 1))
                allume = "fenetre_allumee" if rng.random() < 0.28 else "vitre"
                m.ajouter(allume, boite((0.66, 1.0, 0.04), (x, y, z + s * 0.035), 0.003, 1))
                m.ajouter("beton", boite((0.9, 0.09, 0.2), (x, y - 0.62, z + s * 0.05), 0.015, 1))
    for _ in range(3):
        m.ajouter("acier", boite((rng.uniform(0.5, 1.1), rng.uniform(0.3, 0.7), rng.uniform(0.5, 1.0)),
                                 (rng.uniform(-l / 3, l / 3), h + 0.5, rng.uniform(-p / 4, p / 4)), 0.04))
    return m


def immeuble_1():
    return _immeuble("immeuble_1", 1, 5.6, 7.0, 4.0, "brique")


def immeuble_2():
    return _immeuble("immeuble_2", 2, 4.2, 10.6, 4.0, "beton")


def chalet():
    m = Modele("chalet")
    rng = random.Random(5)
    for s in (-1, 1):
        for i in range(9):
            y = 0.16 + i * 0.29
            m.ajouter("rondin", tube([(-2.3, y, s * 1.7), (2.3, y, s * 1.7)], 0.155, 10))
            m.ajouter("rondin", tube([(s * 2.15, y + 0.14, -1.85), (s * 2.15, y + 0.14, 1.85)], 0.155, 10))
    for s in (-1, 1):
        m.ajouter("bois_sombre", boite((5.2, 0.14, 2.5), (0, 3.42, s * 0.98), 0.03, rot=(s * 0.62, 0, 0)))
        m.ajouter("neige", bruiter(subdiviser(boite((5.3, 0.2, 2.4), (0, 3.55, s * 0.98), 0.08, rot=(s * 0.62, 0, 0)), 3), 0.06, 3, 7 + s))
    m.ajouter("brique", boite((0.5, 1.4, 0.5), (1.4, 3.9, 0.4), 0.04))
    for s in (-1, 1):
        for x in (-1.1, 0.9):
            z = s * 1.87
            m.ajouter("bois_sombre", boite((0.86, 0.9, 0.08), (x, 1.45, z), 0.02))
            m.ajouter("fenetre_allumee" if rng.random() < 0.7 else "vitre", boite((0.7, 0.74, 0.04), (x, 1.45, z + s * 0.035), 0.003, 1))
            m.ajouter("bois_sombre", boite((0.05, 0.74, 0.03), (x, 1.45, z + s * 0.06), 0.008, 1))
            m.ajouter("bois_sombre", boite((0.7, 0.05, 0.03), (x, 1.45, z + s * 0.06), 0.008, 1))
    for i in (-1, 1):  # pignons
        sommets = [vec(i * 2.15, 2.7, -1.7), vec(i * 2.15, 2.7, 1.7), vec(i * 2.15, 4.0, 0)]
        m.ajouter("planches", (sommets, [(0, 1, 2)]), lisse=False)
    return m


def reservoir():
    m = Modele("reservoir")
    m.ajouter("peint_blanc", colonne([(0.6, 1.6, 1.6), (4.4, 1.6, 1.6), (4.9, 1.2, 1.2), (5.1, 0.3, 0.3)], 28))
    for y in (1.2, 2.6, 4.0):
        m.ajouter("acier_sombre", tore(1.62, 0.05, (0, y, 0), 40, 6))
    for i in range(6):
        a = TAU * i / 6
        m.ajouter("acier_sombre", boite((0.16, 0.7, 0.16), (math.cos(a) * 1.4, 0.35, math.sin(a) * 1.4), 0.02))
    m.ajouter("voyant_rouge", ellipsoide((0.09, 0.09, 0.09), (0, 5.2, 0), 8, 6))
    m.ajouter("acier", tube([(1.6, 0.0, 0.3), (1.75, 2.0, 0.3), (1.7, 4.4, 0.3), (1.2, 5.0, 0.2)], 0.08, 8))
    return m


# --- Appareils -----------------------------------------------------------------------

def _aile(m, matiere, pts, epaisseur):
    """Voilure plane définie par son contour (x, z) du côté droit, puis en miroir."""
    for s in (-1, 1):
        n = len(pts)
        sommets = [vec(x * s, y + epaisseur / 2, z) for x, y, z in pts] + [vec(x * s, y - epaisseur / 2, z) for x, y, z in pts]
        faces = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))]
        faces += [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)]
        from forge import orienter
        m.ajouter(matiere, orienter((sommets, faces)), lisse=False)


def albatros():
    """Transport à décollage vertical, nez vers -z."""
    m = Modele("albatros")
    AXE = (math.pi / 2, 0, 0)

    def fuselage(tranches, matiere, segments=28, exposant=2.6):
        anneaux = []
        from forge import loft, orienter, superellipse
        for z, rx, ry, y in tranches:
            anneaux.append([vec(px, y + py, z) for px, py in superellipse(segments, rx, ry, exposant)])
        m.ajouter(matiere, orienter(loft(anneaux)))

    fuselage([(-3.4, 0.12, 0.10, 1.35), (-3.0, 0.52, 0.42, 1.4), (-2.2, 0.82, 0.72, 1.5), (-0.6, 0.95, 0.86, 1.55),
              (1.4, 0.92, 0.82, 1.55), (2.4, 0.6, 0.55, 1.75), (3.6, 0.22, 0.24, 2.0)], "blindage")
    fuselage([(-3.05, 0.34, 0.14, 1.66), (-2.55, 0.62, 0.24, 1.9), (-1.9, 0.6, 0.22, 2.1), (-1.55, 0.3, 0.1, 2.2)], "vitre")
    _aile(m, "acier", [(0.6, 2.28, -0.7), (3.1, 2.34, -0.2), (3.1, 2.34, 0.55), (0.6, 2.28, 0.9)], 0.13)
    _aile(m, "blindage", [(0.15, 2.12, 2.7), (1.6, 2.3, 3.45), (1.6, 2.3, 3.85), (0.15, 2.05, 3.55)], 0.09)
    m.ajouter("blindage", boite((0.12, 0.95, 0.8), (0, 2.5, 3.25), 0.04, rot=(0.45, 0, 0)))
    for s in (-1, 1):
        x = s * 3.25
        m.ajouter("acier_sombre", tore(0.66, 0.16, (x, 2.32, 0.2), 36, 10))
        m.ajouter("acier", cylindre(0.14, 0.11, 0.42, (x, 2.32, 0.2), 14))
        for i in range(5):
            a = TAU * i / 5
            m.ajouter("caoutchouc", boite((0.52, 0.02, 0.15), (x + math.cos(a) * 0.3, 2.3, 0.2 + math.sin(a) * 0.3), 0.006, 1, (0.25, -a, 0)))
        m.ajouter("ecran", tore(0.52, 0.02, (x, 2.14, 0.2), 32, 6))
        m.ajouter("acier_sombre", cylindre(0.3, 0.24, 0.7, (s * 0.92, 1.95, 1.5), 16, rot=AXE))
        m.ajouter("ecran", cylindre(0.17, 0.17, 0.03, (s * 0.92, 1.95, 1.87), 16, rot=AXE))
        m.ajouter("acier_sombre", tube([(s * 0.75, 1.0, -0.8), (s * 1.05, 0.12, -0.9)], 0.08, 8))
        m.ajouter("acier_sombre", tube([(s * 0.75, 1.0, 1.2), (s * 1.05, 0.12, 1.3)], 0.08, 8))
        m.ajouter("acier", boite((0.24, 0.1, 3.0), (s * 1.06, 0.08, 0.2), 0.04))
        m.ajouter("lampe", boite((0.05, 0.12, 0.3), (s * 0.945, 1.5, -1.3), 0.012))
        m.ajouter("acier_sombre", boite((0.03, 1.0, 1.0), (s * 0.945, 1.4, 0.25), 0.012))
    m.ajouter("peint_jaune", boite((1.0, 0.04, 2.0), (0, 2.42, 0.2), 0.01))
    return m


def _chasseur(nom, envergure, double):
    m = Modele(nom)
    from forge import loft, orienter, superellipse
    AXE = (math.pi / 2, 0, 0)

    def fuselage(tranches, matiere, segments=24):
        anneaux = [[vec(px, y + py, z) for px, py in superellipse(segments, rx, ry, 2.4)] for z, rx, ry, y in tranches]
        m.ajouter(matiere, orienter(loft(anneaux)))

    fuselage([(-3.2, 0.03, 0.03, 0.9), (-2.4, 0.22, 0.2, 0.92), (-1.0, 0.42, 0.34, 0.95), (0.8, 0.5, 0.36, 0.95),
              (2.2, 0.36, 0.28, 0.98)], "blindage")
    fuselage([(-2.0, 0.1, 0.05, 1.12), (-1.4, 0.24, 0.2, 1.22), (-0.6, 0.22, 0.18, 1.28), (-0.1, 0.08, 0.05, 1.28)], "vitre")
    e = envergure
    _aile(m, "acier", [(0.35, 0.92, -0.9), (e, 0.9, 1.2), (e, 0.9, 1.6), (0.35, 0.92, 1.7)], 0.09)
    _aile(m, "blindage", [(0.3, 0.98, 1.4), (1.3, 1.02, 2.35), (1.3, 1.02, 2.6), (0.3, 0.98, 2.2)], 0.06)
    for s in (-1, 1):
        x = s * (0.34 if double else 0.0)
        if s < 0 and not double:
            continue
        m.ajouter("acier_sombre", cylindre(0.22, 0.2, 0.9, (x, 0.95, 2.0), 16, rot=AXE))
        m.ajouter("ecran", cylindre(0.15, 0.15, 0.03, (x, 0.95, 2.46), 16, rot=AXE))
    for s in (-1, 1):
        m.ajouter("blindage", boite((0.07, 0.8, 0.65), (s * 0.45, 1.45, 1.7), 0.025, rot=(0.4, 0, -s * 0.3)))
        m.ajouter("acier_sombre", cylindre(0.09, 0.09, 1.3, (s * e * 0.62, 0.74, 0.7), 10, rot=AXE))
        m.ajouter("peint_rouge", cylindre(0.092, 0.0, 0.24, (s * e * 0.62, 0.74, -0.07), 10, rot=(-math.pi / 2, 0, 0)))
        m.ajouter("acier_sombre", tube([(s * 0.3, 0.7, 0.6), (s * 0.55, 0.08, 0.6)], 0.045, 8))
        m.ajouter("caoutchouc", cylindre(0.1, 0.1, 0.09, (s * 0.55, 0.1, 0.6), 12, rot=COUCHE_X))
        m.ajouter("voyant_rouge" if s < 0 else "ecran", ellipsoide((0.05, 0.05, 0.05), (s * e, 0.9, 1.4), 8, 6))
    m.ajouter("acier_sombre", tube([(0, 0.66, -1.5), (0, 0.08, -1.55)], 0.04, 8))
    m.ajouter("caoutchouc", cylindre(0.09, 0.09, 0.08, (0, 0.1, -1.55), 12, rot=COUCHE_X))
    m.ajouter("peint_jaune", boite((0.3, 0.025, 1.4), (0, 1.32, 0.9), 0.006))
    return m


def faucon():
    return _chasseur("faucon", 2.3, False)


def gerfaut():
    return _chasseur("gerfaut", 2.8, True)


TOUS = [sapin_1, sapin_2, sapin_neige, feuillu, arbre_mort, palmier, buisson, touffe,
        rocher_1, rocher_2, bloc_rocheux, falaise, cailloux, neige_tas, debris, champignons, cristaux, cristal_geant,
        spire, neige_poteau, neige_bras, encadrement_bois, encadrement_pierre, encadrement_metal, porte_bois, porte_metal,
        caisse_bois, caisse_metal, cuve, voiture, conteneur, armoire, cloture_bois, cloture_metal, lampadaire,
        escalier_bois, escalier_metal, massif, noyau, coeur_fosse, epave, console, organe_1, organe_2, bloc_glace, tourelle,
        immeuble_1, immeuble_2, chalet, reservoir, albatros, faucon, gerfaut] + FABRIQUES_MURS

OPTIONS = {"immeuble_1": {"portee": 1.2}, "immeuble_2": {"portee": 1.2}, "chalet": {"portee": 0.8},
           "falaise": {"portee": 2.0}, "neige_poteau": {"sol": False}, "neige_bras": {"sol": False},
           "albatros": {"portee": 0.9}, "faucon": {"portee": 0.7}, "gerfaut": {"portee": 0.7}}
