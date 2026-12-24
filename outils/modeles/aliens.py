"""Les huit Arrivants. Les bipèdes reprennent les noms d'os des humains."""
import math
import random

from mathutils import Vector

from forge import (TAU, Modele, boite, bruiter, chaine, colonne, cylindre, ellipsoide, par_hauteur,
                   placer, plan, rigide, subdiviser, tore, tube, vec)

COTES = (("D", 1.0), ("G", -1.0))


def courbe(points, n=4):
    """Adoucit un chemin (Catmull-Rom)."""
    p = [Vector(x) for x in points]
    p = [p[0] * 2 - p[1]] + p + [p[-1] * 2 - p[-2]]
    res = []
    for i in range(1, len(p) - 2):
        for k in range(n):
            t = k / n
            a, b, c, d = p[i - 1], p[i], p[i + 1], p[i + 2]
            res.append(0.5 * (2 * b + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t * t
                              + (-a + 3 * b - 3 * c + d) * t * t * t))
    res.append(p[-2])
    return res


def etirer(rayons, n):
    """Interpole des rayons pour accompagner `courbe(..., n)`."""
    res = []
    for a, b in zip(rayons, rayons[1:]):
        res += [a + (b - a) * k / n for k in range(n)]
    return res + [rayons[-1]]


def membre(m, matiere, points, rayons, poids, aplat=1.0, bosse=0.006, seg=12, graine=1):
    forme = tube(courbe(points), etirer(rayons, 4), seg, 2.0, aplat)
    if bosse:
        forme = bruiter(forme, bosse, 9.0, graine)
    m.ajouter(matiere, forme, poids)


def pointe(m, base, bout, rayon, poids, matiere="os", courbure=(0, 0, 0)):
    base, bout = Vector(base), Vector(bout)
    milieu = base.lerp(bout, 0.55) + Vector(courbure)
    membre(m, matiere, [base, milieu, bout], [rayon, rayon * 0.62, 0.002], poids, bosse=0, seg=8)


def squelette_bipede(m, pts, corps):
    """pts : articulations d'un côté droit ; corps : hauteurs et profondeurs du tronc."""
    b, c, p, cou, tete, sommet = [Vector(x) for x in corps]
    m.os_("bassin", b, c)
    m.os_("colonne", c, p, "bassin")
    m.os_("poitrine", p, cou, "colonne")
    m.os_("cou", cou, tete, "poitrine")
    m.os_("tete", tete, sommet, "cou")
    res = {}
    for k, s in COTES:
        j = {n: vec(v[0] * s, v[1], v[2]) for n, v in pts.items()}
        res[k] = j
        m.os_("bras" + k, j["epaule"], j["coude"], "poitrine")
        m.os_("avant" + k, j["coude"], j["poignet"], "bras" + k)
        m.os_("main" + k, j["poignet"], j["doigts"], "avant" + k)
        m.os_("cuisse" + k, j["hanche"], j["genou"], "bassin")
        m.os_("tibia" + k, j["genou"], j["cheville"], "cuisse" + k)
        m.os_("pied" + k, j["cheville"], j["orteil"], "tibia" + k)
    return res


def poids_bras(j, k):
    return chaine([j["epaule"] * 0.5 + vec(0, j["epaule"].y * 0.5, 0), j["epaule"], j["coude"], j["poignet"], j["doigts"]],
                  ["poitrine", "bras" + k, "avant" + k, "main" + k], 0.08)


def poids_jambe(j, k):
    haut = vec(j["hanche"].x * 0.3, j["hanche"].y + 0.08, j["hanche"].z)
    return chaine([haut, j["hanche"], j["genou"], j["cheville"], j["orteil"]],
                  ["bassin", "cuisse" + k, "tibia" + k, "pied" + k], 0.08)


def jambes_digitigrades(m, cotes, r=1.0, matiere="peau"):
    for k, j in cotes.items():
        w = poids_jambe(j, k)
        h, g, c, o = j["hanche"], j["genou"], j["cheville"], j["orteil"]
        membre(m, matiere, [h, h.lerp(g, 0.45), g], [0.085 * r, 0.070 * r, 0.038 * r], w, 0.85)
        membre(m, matiere, [g, g.lerp(c, 0.4), c], [0.042 * r, 0.040 * r, 0.026 * r], w)
        membre(m, matiere, [c, c.lerp(o, 0.6) + vec(0, 0.01, 0), o], [0.028 * r, 0.028 * r, 0.02 * r], w)
        m.ajouter("plaque", ellipsoide((0.045 * r, 0.075 * r, 0.04 * r), g + vec(0, 0, -0.03), 12, 8), rigide("tibia" + k))
        for dx in (-0.055, 0.0, 0.055):
            pointe(m, o + vec(dx * 0.5, 0.012, 0.01), o + vec(dx * 1.4 * r, -0.012, -0.10 * r), 0.016 * r, rigide("pied" + k))
        pointe(m, c + vec(0, -0.02, 0.01), c + vec(0, -0.12, 0.09), 0.015 * r, rigide("pied" + k))


def mains_griffues(m, cotes, r=1.0, longueur=0.14, lame=False):
    for k, j in cotes.items():
        w = rigide("main" + k)
        p, d = j["poignet"], j["doigts"]
        m.ajouter("peau", ellipsoide((0.028 * r, 0.055 * r, 0.04 * r), p.lerp(d, 0.3), 10, 8), w)
        for i in (-1, 0, 1):
            base = p.lerp(d, 0.45) + vec(0, 0, i * 0.026 * r)
            fin = d + vec(0, -0.02, i * 0.05 * r - 0.02)
            membre(m, "peau", [base, base.lerp(fin, 0.6) + vec(0, 0, -0.012), fin], [0.016 * r, 0.013 * r, 0.009 * r], w,
                   bosse=0, seg=8)
            pointe(m, fin, fin + vec(0, -longueur * 0.6, -longueur * 0.55), 0.010 * r, w, courbure=(0, 0, -0.025))
        if lame:
            pointe(m, p + vec(0, 0.05, -0.02), p + vec(0, -0.50, -0.42), 0.04, w, "os", (0, -0.02, -0.20))


def yeux(m, centre, ecart, rayon, poids, paires=2, dy=0.035, dz=0.015):
    for s in (-1, 1):
        for i in range(paires):
            r = rayon * (1.0 - 0.3 * i)
            m.ajouter("yeux", ellipsoide((r, r * 0.55, r * 0.6),
                                         (centre[0] + s * (ecart + i * rayon * 0.8), centre[1] + i * dy, centre[2] + i * dz),
                                         10, 6, rot=(0, 0, s * 0.45)), poids)


def arpenteur(nom="arpenteur", fin=1.0, canon=True, crane=True):
    m = Modele(nom)
    j = squelette_bipede(m, {
        "epaule": (0.235, 1.69, -0.01), "coude": (0.37, 1.32, 0.07), "poignet": (0.36, 0.95, -0.05),
        "doigts": (0.36, 0.81, -0.09), "hanche": (0.11, 1.16, 0.02), "genou": (0.175, 0.73, -0.19),
        "cheville": (0.15, 0.31, 0.15), "orteil": (0.17, 0.03, -0.10)},
        [(0, 1.17, 0.02), (0, 1.33, 0.05), (0, 1.52, 0.02), (0, 1.78, -0.09), (0, 1.91, -0.17), (0, 2.08, -0.14)])
    tronc = par_hauteur([(1.2, "bassin"), (1.33, "colonne"), (1.46, "colonne"), (1.58, "poitrine")])
    B, T, P = rigide("bassin"), rigide("tete"), rigide("poitrine")
    m.ajouter("peau", bruiter(ellipsoide((0.14 * fin, 0.11, 0.11), (0, 1.17, 0.02), 16, 10), 0.012, 8, 3), B)
    membre(m, "peau", [(0, 1.18, 0.04), (0, 1.33, 0.09), (0, 1.48, 0.085), (0, 1.66, 0.05), (0, 1.77, -0.05)],
           [0.062, 0.052, 0.058, 0.07, 0.045], tronc)
    for i in range(7):
        y = 1.22 + i * 0.075
        pointe(m, (0, y, 0.11 - max(0, y - 1.55) * 0.3), (0, y + 0.07, 0.22 - max(0, y - 1.5) * 0.35), 0.022, tronc, "plaque")
    # Cage ouverte autour du cœur lumineux.
    m.ajouter("coeur", bruiter(ellipsoide((0.075 * fin, 0.125, 0.065), (0, 1.54, -0.005), 14, 12), 0.008, 14, 5), P)
    for i, (y, l) in enumerate(((1.45, 0.13), (1.53, 0.165), (1.61, 0.185), (1.69, 0.17))):
        for s in (-1, 1):
            membre(m, "plaque", [(0.01 * s, y - 0.02, 0.10), (l * s * fin, y, 0.05), (l * 0.86 * s * fin, y - 0.005, -0.07),
                                 (0.035 * s, y - 0.035, -0.105)], [0.024, 0.021, 0.016, 0.008], P, 0.7, 0, 8)
    membre(m, "peau", [(-0.23 * fin, 1.69, 0), (0, 1.735, 0.03), (0.23 * fin, 1.69, 0)], [0.055, 0.075, 0.055], P, 0.75)
    for s in (-1, 1):
        m.ajouter("plaque", ellipsoide((0.11, 0.05, 0.10), (0.24 * s, 1.73, 0.0), 14, 8, rot=(0, 0, -0.45 * s)),
                  rigide("bras" + ("D" if s > 0 else "G")))
    membre(m, "peau", [(0, 1.73, -0.01), (0, 1.84, -0.08), (0, 1.91, -0.15)], [0.052, 0.038, 0.048],
           par_hauteur([(1.74, "poitrine"), (1.82, "cou"), (1.9, "tete")]))
    if crane:
        # Crâne allongé vers l'arrière.
        membre(m, "peau", [(0, 1.895, -0.27), (0, 1.93, -0.19), (0, 1.975, -0.07), (0, 2.03, 0.08), (0, 2.09, 0.22)],
               [0.035, 0.085, 0.105, 0.065, 0.008], T, 0.82, 0.008, 16)
        membre(m, "plaque", [(0, 1.985, -0.21), (0, 2.045, -0.08), (0, 2.095, 0.08), (0, 2.14, 0.24)],
               [0.012, 0.045, 0.032, 0.004], T, 0.5, 0, 10)
        yeux(m, (0, 1.925, -0.262), 0.042, 0.022, T, 2, 0.032, 0.028)
        for s in (-1, 1):
            pointe(m, (0.045 * s, 1.87, -0.23), (0.012 * s, 1.78, -0.27), 0.017, T, "os", (0.035 * s, -0.01, -0.01))
    for k, c in j.items():
        w = poids_bras(c, k)
        membre(m, "peau", [c["epaule"], c["epaule"].lerp(c["coude"], 0.5), c["coude"]], [0.052 * fin, 0.040 * fin, 0.028 * fin], w)
        membre(m, "peau", [c["coude"], c["coude"].lerp(c["poignet"], 0.35), c["poignet"]], [0.032 * fin, 0.042 * fin, 0.022 * fin], w)
        pointe(m, c["coude"], c["coude"] + vec(0.03 * (1 if k == "D" else -1), 0.10, 0.13), 0.022, w, "plaque")
    mains_griffues(m, j)
    if canon:
        c = j["D"]
        a, b = c["coude"].lerp(c["poignet"], 0.12), c["poignet"] + vec(0, -0.20, -0.02)
        membre(m, "plaque", [a, a.lerp(b, 0.35), a.lerp(b, 0.75), b], [0.04, 0.08, 0.072, 0.042], rigide("avantD"), 1.0, 0.012)
        m.ajouter("coeur", ellipsoide((0.033, 0.033, 0.033), b + vec(0, -0.012, 0), 10, 8), rigide("avantD"))
        for i in range(3):
            a2 = TAU * i / 3
            pointe(m, b + vec(math.cos(a2) * 0.04, 0.02, math.sin(a2) * 0.04),
                   b + vec(math.cos(a2) * 0.035, -0.09, math.sin(a2) * 0.035), 0.012, rigide("avantD"))
    jambes_digitigrades(m, j, fin)
    return m


def echo():
    m = arpenteur("echo", 0.82, False, False)
    T = rigide("tete")
    membre(m, "peau", [(0, 1.89, -0.25), (0, 1.935, -0.17), (0, 1.99, -0.09), (0, 2.02, 0.01)], [0.03, 0.085, 0.082, 0.03],
           T, 0.9, 0.006, 16)
    yeux(m, (0, 1.94, -0.245), 0.045, 0.026, T, 1)
    # Voiles sensoriels en éventail.
    for i in range(7):
        a = (i - 3) * 0.36
        base = vec(math.sin(a) * 0.06, 1.99 + math.cos(a) * 0.04, -0.06)
        bout = vec(math.sin(a) * 0.52, 2.02 + math.cos(a) * 0.40, 0.10)
        membre(m, "os", [base, base.lerp(bout, 0.55) + vec(0, 0, 0.03), bout], [0.014, 0.008, 0.002], T, bosse=0, seg=6)
        if i < 6:
            b2 = (i - 2) * 0.36
            base2 = vec(math.sin(b2) * 0.06, 1.99 + math.cos(b2) * 0.04, -0.06)
            bout2 = vec(math.sin(b2) * 0.46, 2.02 + math.cos(b2) * 0.34, 0.09)
            sommets = [base, bout, base.lerp(bout2, 0.55) * 0.5 + base.lerp(bout, 0.55) * 0.5 + vec(0, 0, 0.05), bout2, base2]
            m.ajouter("voile", (sommets, [(0, 1, 2), (0, 2, 4), (2, 3, 4)]), T, False)
    m.ajouter("coeur", ellipsoide((0.036, 0.05, 0.036), (0, 1.82, -0.135), 10, 8), rigide("cou"))
    for s in (-1, 1):
        m.ajouter("coeur", ellipsoide((0.022, 0.05, 0.022), (0.36 * s, 1.02, -0.045), 8, 6), rigide("avant" + ("D" if s > 0 else "G")))
    return m


def ravisseur():
    m = Modele("ravisseur")
    j = squelette_bipede(m, {
        "epaule": (0.33, 1.56, -0.30), "coude": (0.60, 1.10, -0.22), "poignet": (0.55, 0.66, -0.48),
        "doigts": (0.54, 0.50, -0.56), "hanche": (0.17, 1.03, 0.14), "genou": (0.26, 0.66, -0.14),
        "cheville": (0.22, 0.29, 0.24), "orteil": (0.24, 0.03, -0.04)},
        [(0, 1.04, 0.15), (0, 1.22, 0.04), (0, 1.42, -0.20), (0, 1.60, -0.45), (0, 1.60, -0.60), (0, 1.74, -0.66)])
    tronc = chaine([(0, 0.9, 0.2), (0, 1.22, 0.04), (0, 1.42, -0.20), (0, 1.60, -0.45)], ["bassin", "colonne", "poitrine"], 0.12)
    T = rigide("tete")
    membre(m, "peau", [(0, 1.02, 0.17), (0, 1.22, 0.07), (0, 1.43, -0.14), (0, 1.52, -0.33), (0, 1.55, -0.44)],
           [0.13, 0.135, 0.235, 0.18, 0.085], tronc, 0.9, 0.022, 18)
    m.ajouter("coeur", ellipsoide((0.075, 0.09, 0.05), (0, 1.30, -0.215), 12, 8, rot=(0.7, 0, 0)), rigide("poitrine"))
    for i in range(8):
        t = i / 7.0
        p = vec(0, 1.14 + 0.62 * t - 0.14 * t * t * t, 0.22 - 0.60 * t)
        pointe(m, p, p + vec(0, 0.20 - 0.05 * t, 0.14), 0.040, tronc, "plaque", (0, 0.03, -0.02))
    for s in (-1, 1):
        for i in range(3):
            membre(m, "plaque", [(0.05 * s, 1.52 - i * 0.11, 0.0 + i * 0.05), (0.23 * s, 1.44 - i * 0.11, -0.08 + i * 0.05),
                                 (0.14 * s, 1.31 - i * 0.1, -0.20 + i * 0.07)], [0.03, 0.027, 0.01], tronc, 0.6, 0, 8)
    # Tête basse et mâchoires.
    membre(m, "peau", [(0, 1.56, -0.44), (0, 1.62, -0.56), (0, 1.62, -0.68), (0, 1.575, -0.80)], [0.08, 0.115, 0.095, 0.035],
           par_hauteur([(1.3, "tete")]), 0.85, 0.01, 16)
    membre(m, "plaque", [(0, 1.69, -0.50), (0, 1.73, -0.64), (0, 1.66, -0.79)], [0.02, 0.075, 0.01], T, 0.55, 0, 12)
    membre(m, "peau", [(0, 1.50, -0.52), (0, 1.485, -0.66), (0, 1.50, -0.76)], [0.065, 0.055, 0.015], T, 0.7)
    for i in range(5):
        x = (i - 2) * 0.028
        pointe(m, (x, 1.555, -0.755 + abs(x) * 0.8), (x * 1.1, 1.505, -0.765 + abs(x) * 0.8), 0.009, T)
        pointe(m, (x, 1.505, -0.735 + abs(x) * 0.8), (x * 1.1, 1.552, -0.745 + abs(x) * 0.8), 0.008, T)
    yeux(m, (0, 1.655, -0.745), 0.05, 0.02, T, 3, 0.012, 0.035)
    for k, c in j.items():
        w = poids_bras(c, k)
        membre(m, "peau", [c["epaule"], c["epaule"].lerp(c["coude"], 0.45), c["coude"]], [0.10, 0.078, 0.048], w, graine=4)
        membre(m, "peau", [c["coude"], c["coude"].lerp(c["poignet"], 0.3), c["poignet"]], [0.052, 0.072, 0.036], w, graine=5)
        m.ajouter("plaque", ellipsoide((0.13, 0.09, 0.14), c["epaule"] + vec(0, 0.04, 0), 14, 8, rot=(0, 0, -0.5 if k == "D" else 0.5)),
                  rigide("bras" + k))
        pointe(m, c["coude"], c["coude"] + vec(0, 0.16, 0.20), 0.035, w, "plaque")
    mains_griffues(m, j, 1.5, 0.18, True)
    jambes_digitigrades(m, j, 1.35)
    return m


def carapace():
    m = Modele("carapace")
    j = squelette_bipede(m, {
        "epaule": (0.60, 1.55, -0.10), "coude": (0.83, 1.10, -0.10), "poignet": (0.76, 0.72, -0.40),
        "doigts": (0.75, 0.56, -0.50), "hanche": (0.27, 0.88, 0.04), "genou": (0.38, 0.50, -0.12),
        "cheville": (0.39, 0.16, 0.08), "orteil": (0.42, 0.04, -0.20)},
        [(0, 0.90, 0.05), (0, 1.10, 0.05), (0, 1.35, 0.02), (0, 1.62, -0.30), (0, 1.62, -0.46), (0, 1.78, -0.48)])
    tronc = par_hauteur([(0.92, "bassin"), (1.08, "colonne"), (1.22, "colonne"), (1.36, "poitrine")])
    P, T = rigide("poitrine"), rigide("tete")
    m.ajouter("peau", bruiter(colonne([(0.78, 0.16, 0.14), (0.92, 0.30, 0.26), (1.10, 0.31, 0.27), (1.32, 0.48, 0.38, -0.02),
                                       (1.55, 0.54, 0.40, -0.03), (1.74, 0.38, 0.30, 0.0), (1.82, 0.14, 0.14, 0.0)], 30, 2.3),
                              0.02, 6, 9), tronc)
    # Bouclier frontal et cuirasse en bandes.
    m.ajouter("plaque", bruiter(colonne([(1.14, 0.24, 0.07, -0.30), (1.36, 0.42, 0.13, -0.32), (1.55, 0.43, 0.13, -0.32),
                                         (1.63, 0.30, 0.07, -0.29)], 26, 2.6), 0.008, 10, 2), P)
    m.ajouter("coeur", boite((0.05, 0.22, 0.03), (0, 1.38, -0.458), 0.012), P)
    for i in range(5):
        y = 1.88 - i * 0.17
        z = 0.06 + i * 0.075 - (0.04 if i == 0 else 0)
        large = 0.36 + 0.11 * min(i, 2) - 0.07 * max(0, i - 2)
        m.ajouter("plaque", bruiter(ellipsoide((large, 0.15, 0.30), (0, y, z), 24, 8, rot=(-0.55 - i * 0.14, 0, 0), bas=0.0),
                                    0.012, 9, i), P if i < 4 else rigide("colonne"))
        for s in (-1, 1):
            pointe(m, (s * large * 0.66, y + 0.06, z + 0.16), (s * large * 0.8, y + 0.17, z + 0.34), 0.035, P, "os")
    for k, s in COTES:
        m.ajouter("plaque", bruiter(ellipsoide((0.27, 0.20, 0.27), (0.60 * s, 1.66, -0.08), 20, 10, rot=(0, 0, -0.35 * s),
                                              bas=-0.35), 0.014, 8, 6), rigide("bras" + k))
        pointe(m, (0.72 * s, 1.78, -0.05), (0.92 * s, 1.98, 0.02), 0.05, rigide("bras" + k), "os", (0, 0.04, 0))
    # Tête enfoncée.
    membre(m, "peau", [(0, 1.58, -0.33), (0, 1.63, -0.47), (0, 1.60, -0.58)], [0.11, 0.14, 0.07], T, 0.85, 0.01, 16)
    membre(m, "plaque", [(0, 1.70, -0.36), (0, 1.755, -0.50), (0, 1.66, -0.62)], [0.07, 0.12, 0.02], T, 0.5, 0, 14)
    yeux(m, (0, 1.625, -0.60), 0.05, 0.024, T, 2, 0.01, 0.03)
    for s in (-1, 1):
        pointe(m, (0.09 * s, 1.55, -0.52), (0.02 * s, 1.47, -0.68), 0.032, T, "os", (0.06 * s, -0.02, -0.02))
    for k, c in j.items():
        s = 1 if k == "D" else -1
        w = poids_bras(c, k)
        membre(m, "peau", [c["epaule"], c["epaule"].lerp(c["coude"], 0.5), c["coude"]], [0.17, 0.155, 0.11], w, seg=16, bosse=0.014)
        membre(m, "peau", [c["coude"], c["coude"].lerp(c["poignet"], 0.45), c["poignet"]], [0.12, 0.17, 0.11], w, seg=16, bosse=0.014)
        m.ajouter("plaque", bruiter(tube([c["coude"].lerp(c["poignet"], 0.1) + vec(0.07 * s, 0, 0),
                                          c["coude"].lerp(c["poignet"], 0.55) + vec(0.09 * s, 0, 0),
                                          c["poignet"] + vec(0.04 * s, 0, 0)], [0.07, 0.14, 0.09], 14, 2.6, 0.8), 0.01, 10, 3),
                  rigide("avant" + k))
        main = rigide("main" + k)
        p = c["poignet"]
        m.ajouter("plaque", ellipsoide((0.11, 0.12, 0.13), p + vec(0, -0.07, -0.03), 14, 10), main)
        membre(m, "plaque", [p + vec(0.06 * s, -0.07, -0.04), p + vec(0.11 * s, -0.27, -0.16), p + vec(0.01 * s, -0.42, -0.31)],
               [0.085, 0.07, 0.008], main, 0.8, 0.006)
        membre(m, "plaque", [p + vec(-0.06 * s, -0.09, -0.04), p + vec(-0.09 * s, -0.24, -0.20), p + vec(-0.01 * s, -0.33, -0.33)],
               [0.062, 0.048, 0.006], main, 0.8, 0.004)
        for i in range(3):
            q = p + vec(0.02 * s, -0.17 - i * 0.07, -0.12 - i * 0.05)
            pointe(m, q, q + vec(-0.06 * s, -0.03, -0.01), 0.018, main)
    for k, c in j.items():
        w = poids_jambe(c, k)
        h, g, a, o = c["hanche"], c["genou"], c["cheville"], c["orteil"]
        membre(m, "peau", [h, h.lerp(g, 0.5), g], [0.19, 0.155, 0.10], w, seg=16, bosse=0.014)
        membre(m, "peau", [g, g.lerp(a, 0.5), a], [0.11, 0.12, 0.085], w, seg=14, bosse=0.012)
        m.ajouter("plaque", ellipsoide((0.12, 0.17, 0.09), g + vec(0, -0.04, -0.07), 14, 10), rigide("tibia" + k))
        m.ajouter("peau", bruiter(colonne([(0.0, 0.14, 0.17, -0.06), (0.09, 0.13, 0.15, -0.04), (0.19, 0.085, 0.085, 0.04)],
                                          18, 2.4, centre=(a.x, a.z - 0.04)), 0.008, 12, 1), rigide("pied" + k))
        for dx in (-0.08, 0.02, 0.1):
            pointe(m, (a.x + dx * 0.6, 0.055, a.z - 0.18), (a.x + dx, 0.012, a.z - 0.33), 0.032, rigide("pied" + k))
    return m


def sondeur():
    m = Modele("sondeur")
    m.os_("poitrine", (0, 1.45, 0), (0, 1.75, 0))
    P = rigide("poitrine")
    m.ajouter("peau", bruiter(ellipsoide((0.27, 0.25, 0.27), (0, 1.47, 0), 28, 20), 0.012, 10, 2), P)
    # Coques de chitine en quartiers autour de l'œil.
    for i, (a, b) in enumerate(((0, 1.0), (1.9, 0.0), (-1.9, 0.0), (math.pi, 0.0))):
        m.ajouter("plaque", bruiter(ellipsoide((0.20, 0.07, 0.20), (math.sin(a) * 0.14 * (1 - b), 1.47 + 0.225 * b + 0.10 * (1 - b),
                                    math.cos(a) * 0.14 * (1 - b) + 0.02), 20, 8, rot=((1 - b) * math.cos(a) * 0.95, 0,
                                    -(1 - b) * math.sin(a) * 0.95), bas=-0.2), 0.008, 14, i), P)
    m.ajouter("plaque", tore(0.135, 0.028, (0, 1.47, -0.232), 32, 8, rot=(math.pi / 2, 0, 0)), P)
    m.ajouter("yeux", ellipsoide((0.11, 0.11, 0.05), (0, 1.47, -0.245), 24, 14), P)
    m.ajouter("plaque", ellipsoide((0.026, 0.072, 0.012), (0, 1.47, -0.297), 12, 10), P)
    for s in (-1, 1):
        pointe(m, (0.12 * s, 1.68, -0.02), (0.30 * s, 1.95, 0.05), 0.018, P, "os", (0.02 * s, 0.05, 0))
        m.ajouter("coeur", ellipsoide((0.02, 0.02, 0.02), (0.30 * s, 1.95, 0.05), 8, 6), P)
    for i in range(6):
        a = TAU * i / 6
        d = vec(math.cos(a), 0, math.sin(a))
        pts = [vec(0, 1.28, 0) + d * 0.13, vec(0, 1.08, 0) + d * 0.24, vec(0, 0.86, 0) + d * 0.22, vec(0, 0.66, 0) + d * 0.30]
        noms = []
        parent = "poitrine"
        for k in range(3):
            nom = f"t{i}_{k}"
            m.os_(nom, pts[k], pts[k + 1], parent)
            noms.append(nom)
            parent = nom
        membre(m, "peau", pts, [0.055, 0.038, 0.024, 0.006], chaine(pts, noms, 0.08), 1.0, 0.003, 10, i)
        for k in (1, 2):
            m.ajouter("coeur", ellipsoide((0.017, 0.017, 0.017), pts[k] + d * 0.028, 8, 6), rigide(noms[k]))
    return m


def choeur():
    m = Modele("choeur")
    m.os_("bassin", (0, 0.85, 0), (0, 1.15, 0))
    m.os_("poitrine", (0, 1.15, 0), (0, 1.55, 0), "bassin")
    B, P = rigide("bassin"), rigide("poitrine")

    def plis_(p):
        q = p.copy()
        a = math.atan2(q.z, q.x)
        k = max(0.0, min(1.0, (1.3 - q.y) / 1.0))
        r = 1.0 + 0.22 * k * math.sin(a * 9.0) + 0.1 * k * math.sin(a * 4.0 + 2.0)
        return vec(q.x * r, q.y - 0.09 * k * k * (0.5 + 0.5 * math.sin(a * 9.0 + 1.0)), q.z * r)

    sommets, faces = colonne([(0.30, 0.44, 0.40), (0.45, 0.36, 0.33), (0.65, 0.28, 0.26), (0.85, 0.20, 0.18), (1.05, 0.17, 0.15),
                              (1.25, 0.24, 0.18), (1.45, 0.29, 0.20), (1.56, 0.17, 0.14)], 54, 2.0, ferme_bas=False)
    m.ajouter("voile", ([plis_(p) for p in sommets], faces), par_hauteur([(0.9, "bassin"), (1.25, "poitrine")]))
    m.ajouter("peau", colonne([(0.75, 0.04, 0.04), (0.95, 0.10, 0.09), (1.15, 0.12, 0.11), (1.40, 0.19, 0.13),
                               (1.55, 0.14, 0.10)], 18), par_hauteur([(0.9, "bassin"), (1.25, "poitrine")]))
    for i, x in enumerate((-0.30, 0.0, 0.30)):
        haut = 0.0 if i == 1 else -0.13
        base = vec(x * 0.4, 1.50, 0)
        col = vec(x * 0.85, 1.70 + haut, 0.04)
        tete = vec(x, 1.90 + haut, -0.02)
        m.os_(f"cou{i}", base, col, "poitrine")
        m.os_(f"tete{i}", col, tete + vec(0, 0.12, 0), f"cou{i}")
        membre(m, "peau", [base, col, tete + vec(0, -0.05, 0.01)], [0.065, 0.036, 0.042], chaine([base, col, tete], [f"cou{i}", f"tete{i}"], 0.08))
        T = rigide(f"tete{i}")

        def ovale(p):
            q = p.copy()
            if q.y < 0:
                q.x *= 1.0 + q.y * 3.2
                q.z *= 1.0 + q.y * 2.2
            return q

        m.ajouter("os", ellipsoide((0.10, 0.145, 0.115), tete + vec(0, 0.02, 0), 22, 16, deforme=ovale), T)
        m.ajouter("yeux", boite((0.085, 0.014, 0.012), tete + vec(0, 0.035, -0.113), 0.005), T)
        m.ajouter("plaque", tube([tete + vec(0, 0.165, -0.02), tete + vec(0, 0.10, -0.105), tete + vec(0, 0.052, -0.118)],
                                 [0.004, 0.012, 0.003], 8), T)
    m.ajouter("coeur", tore(0.50, 0.016, (0, 1.86, 0.20), 48, 8, rot=(math.pi / 2, 0, 0)), P)
    for i in range(16):
        a = TAU * i / 16
        d = vec(math.cos(a), math.sin(a), 0)
        pointe(m, vec(0, 1.86, 0.20) + d * 0.52, vec(0, 1.86, 0.20) + d * (0.66 if i % 2 == 0 else 0.59), 0.016, P, "coeur")
    m.ajouter("coeur", ellipsoide((0.06, 0.09, 0.05), (0, 1.34, -0.155), 12, 10), P)
    for s in (-1, 1):
        membre(m, "peau", [(0.25 * s, 1.46, 0), (0.47 * s, 1.24, -0.04), (0.38 * s, 1.20, -0.30)], [0.042, 0.026, 0.02], P, seg=10)
        for i in (-1, 0, 1):
            pointe(m, (0.38 * s, 1.20 + i * 0.015, -0.30), (0.30 * s + i * 0.03, 1.25 + i * 0.05, -0.43), 0.012, P)
    return m


def architecte():
    m = Modele("architecte")
    j = {}
    m.os_("bassin", (0, 1.25, 0), (0, 1.55, 0))
    m.os_("poitrine", (0, 1.55, 0), (0, 2.20, 0), "bassin")
    m.os_("cou", (0, 2.20, 0), (0, 2.38, -0.03), "poitrine")
    m.os_("tete", (0, 2.38, -0.03), (0, 2.65, -0.03), "cou")
    B, P, T = rigide("bassin"), rigide("poitrine"), rigide("tete")
    for k, s in COTES:
        c = {"epaule": vec(0.40 * s, 2.08, 0), "coude": vec(0.66 * s, 1.55, 0.05), "poignet": vec(0.62 * s, 1.03, -0.14),
             "doigts": vec(0.62 * s, 0.84, -0.20)}
        j[k] = c
        m.os_("bras" + k, c["epaule"], c["coude"], "poitrine")
        m.os_("avant" + k, c["coude"], c["poignet"], "bras" + k)
        m.os_("main" + k, c["poignet"], c["doigts"], "avant" + k)
    tronc = par_hauteur([(1.45, "bassin"), (1.7, "poitrine")])
    membre(m, "peau", [(0, 1.18, 0), (0, 1.42, 0.04), (0, 1.66, 0.02), (0, 1.92, 0), (0, 2.12, 0), (0, 2.22, 0)],
           [0.07, 0.13, 0.11, 0.23, 0.22, 0.07], tronc, 0.78, 0.014, 22)
    m.ajouter("coeur", ellipsoide((0.095, 0.16, 0.07), (0, 1.93, -0.15), 16, 14), P)
    for s in (-1, 1):
        for i in range(4):
            y = 1.74 + i * 0.125
            membre(m, "plaque", [(0.0, y - 0.05, 0.17), (0.25 * s, y, 0.04), (0.19 * s, y + 0.01, -0.15), (0.045 * s, y - 0.02, -0.215)],
                   [0.03, 0.028, 0.022, 0.006], P, 0.6, 0, 8)
    membre(m, "peau", [(0, 2.16, 0), (0, 2.29, -0.02), (0, 2.40, -0.04)], [0.09, 0.055, 0.075],
           par_hauteur([(2.18, "poitrine"), (2.28, "cou"), (2.38, "tete")]))
    membre(m, "peau", [(0, 2.36, -0.09), (0, 2.44, -0.07), (0, 2.55, -0.03), (0, 2.64, 0.0)], [0.045, 0.13, 0.12, 0.03], T, 0.9, 0.008, 20)
    yeux(m, (0, 2.445, -0.19), 0.05, 0.028, T, 2, 0.045, 0.012)
    m.ajouter("yeux", ellipsoide((0.016, 0.038, 0.012), (0, 2.545, -0.142), 8, 8), T)
    for i in range(11):
        a = math.pi * (i / 10.0) * 1.7 - math.pi * 0.35
        d = vec(math.cos(a), math.sin(a), 0)
        base = vec(0, 2.50, 0.06) + d * 0.11
        bout = vec(0, 2.56, 0.16) + d * (0.52 if i % 2 == 0 else 0.36)
        pointe(m, base, bout, 0.026, T, "plaque", (0, 0.02, 0.05))
        m.ajouter("coeur", ellipsoide((0.013, 0.013, 0.013), bout, 6, 5), T)
    for k, c in j.items():
        s = 1 if k == "D" else -1
        w = poids_bras(c, k)
        membre(m, "peau", [c["epaule"], c["epaule"].lerp(c["coude"], 0.5), c["coude"]], [0.085, 0.052, 0.038], w)
        membre(m, "peau", [c["coude"], c["coude"].lerp(c["poignet"], 0.35), c["poignet"]], [0.042, 0.06, 0.026], w)
        m.ajouter("plaque", bruiter(ellipsoide((0.19, 0.10, 0.17), c["epaule"] + vec(0.03 * s, 0.07, 0), 18, 10,
                                              rot=(0, 0, -0.42 * s), bas=-0.3), 0.01, 9, 2), rigide("bras" + k))
        for i in range(3):
            base = c["epaule"] + vec((0.02 + i * 0.07) * s, 0.14 - i * 0.02, 0.02)
            pointe(m, base, base + vec(0.08 * s, 0.28 - i * 0.05, 0.10), 0.03, rigide("bras" + k), "plaque")
        pointe(m, c["coude"], c["coude"] + vec(0.06 * s, 0.22, 0.18), 0.03, w, "plaque")
    mains_griffues(m, j, 1.2, 0.22)
    rng = random.Random(8)
    for i in range(9):
        a = TAU * i / 9
        d = vec(math.cos(a), 0, math.sin(a))
        l = 0.8 + rng.random() * 0.3
        pts = [vec(0, 1.30, 0) + d * 0.08, vec(0, 1.0, 0.03) + d * 0.26, vec(0, 0.68, 0.08) + d * 0.29,
               vec(0, 1.30 - l, 0.16) + d * 0.42]
        noms = []
        parent = "bassin"
        for k in range(3):
            nom = f"t{i}_{k}"
            m.os_(nom, pts[k], pts[k + 1], parent)
            noms.append(nom)
            parent = nom
        membre(m, "peau" if i % 2 else "voile", pts, [0.06, 0.045, 0.026, 0.004], chaine(pts, noms, 0.1), 0.7, 0.004, 10, i)
    m.ajouter("coeur", tore(0.27, 0.01, (0, 1.36, 0), 40, 6), B)
    return m


def insecte():
    """Un élément de l'Essaim."""
    m = Modele("insecte")
    m.ajouter("plaque", ellipsoide((0.022, 0.020, 0.030), (0, 0, -0.012), 10, 6))
    m.ajouter("peau", ellipsoide((0.026, 0.024, 0.040), (0, -0.004, 0.044), 10, 8))
    for s in (-1, 1):
        m.ajouter("yeux", ellipsoide((0.008, 0.008, 0.008), (0.013 * s, 0.006, -0.035), 6, 4))
        m.ajouter("voile", ([vec(0.008 * s, 0.016, -0.01), vec(0.085 * s, 0.05, 0.005), vec(0.092 * s, 0.038, 0.055),
                             vec(0.012 * s, 0.014, 0.022)], [(0, 1, 2, 3)]), None, False)
        for dz in (-0.014, 0.008, 0.03):
            m.ajouter("plaque", tube([(0.014 * s, -0.012, dz), (0.04 * s, -0.016, dz), (0.052 * s, -0.045, dz + 0.012)], 0.0032, 4))
        pointe(m, (0.008 * s, -0.006, -0.042), (0.002 * s, -0.016, -0.07), 0.005, None)
    return m


TOUS = [arpenteur, echo, ravisseur, carapace, sondeur, choeur, architecte, insecte]
OPTIONS = {"insecte": {"sol": False, "portee": 0.05}}
