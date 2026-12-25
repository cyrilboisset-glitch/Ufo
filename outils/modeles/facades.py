"""Ce qui habille les toits et les façades : cheminées, climatiseurs, citerne, stores, tuyaux…

Repère d'une pièce murale : le mur est derrière (z = 0), la pièce avance vers +z.
"""
import math
import random

from forge import TAU, Modele, boite, bruiter, colonne, cylindre, ellipsoide, placer, subdiviser, tore, tube, vec
from decors import COUCHE_X, COUCHE_Z, cristal


# --- Sur les toits ----------------------------------------------------------------------

def clim():
    m = Modele("clim")
    m.ajouter("peint_blanc", boite((1.0, 0.72, 0.62), (0, 0.46, 0), 0.03), teinte=0.8)
    for x in (-0.38, 0.38):
        m.ajouter("acier_sombre", boite((0.08, 0.1, 0.66), (x, 0.05, 0), 0.01, 1))
    m.ajouter("acier_sombre", cylindre(0.27, 0.27, 0.03, (0, 0.835, 0), 22))
    m.ajouter("acier", tore(0.28, 0.025, (0, 0.85, 0), 26, 6))
    for i in range(5):
        a = TAU * i / 5
        m.ajouter("acier", boite((0.24, 0.012, 0.09), (math.cos(a) * 0.13, 0.862, math.sin(a) * 0.13), 0.003, 1, (0.35, -a, 0)))
    for i in range(7):
        m.ajouter("acier_sombre", boite((0.86, 0.022, 0.03), (0, 0.24 + i * 0.075, 0.312), 0.004, 1))
        m.ajouter("acier_sombre", boite((0.86, 0.022, 0.03), (0, 0.24 + i * 0.075, -0.312), 0.004, 1))
    m.ajouter("acier", tube([(0.5, 0.2, 0.1), (0.72, 0.18, 0.1), (0.78, 0.04, 0.12), (0.8, 0.02, 0.5)], 0.03, 7))
    return m


def extracteur():
    m = Modele("extracteur")
    m.ajouter("acier", cylindre(0.2, 0.2, 0.4, (0, 0.2, 0), 18))
    m.ajouter("acier_sombre", cylindre(0.3, 0.24, 0.08, (0, 0.04, 0), 18))
    for i in range(14):
        a = TAU * i / 14
        d = vec(math.cos(a), 0, math.sin(a))
        m.ajouter("acier", tube([d * 0.2 + vec(0, 0.42, 0), d * 0.33 + vec(0, 0.6, 0), d * 0.2 + vec(0, 0.8, 0)], 0.028, 5, aplat=0.35))
    m.ajouter("acier_sombre", ellipsoide((0.22, 0.2, 0.22), (0, 0.6, 0), 14, 8))
    m.ajouter("acier", ellipsoide((0.14, 0.05, 0.14), (0, 0.81, 0), 14, 6))
    return m


def souche_brique():
    """Cheminée de ville à trois mitrons."""
    m = Modele("souche_brique")
    m.ajouter("brique", boite((1.2, 1.25, 0.46), (0, 0.62, 0), 0.01, 1))
    m.ajouter("beton", boite((1.34, 0.12, 0.6), (0, 1.28, 0), 0.02))
    m.ajouter("acier_sombre", boite((1.24, 0.1, 0.5), (0, 0.06, 0), 0.01, 1))
    for x in (-0.38, 0, 0.38):
        m.ajouter("brique", cylindre(0.13, 0.1, 0.34, (x, 1.5, 0), 14), teinte=0.8)
    return m


def cheminee():
    """Cheminée de pierre d'un chalet ; la base descend dans le toit."""
    m = Modele("cheminee")
    rng = random.Random(4)
    m.ajouter("roche", bruiter(subdiviser(boite((0.62, 2.3, 0.62), (0, 0.35, 0), 0.03), 3), 0.03, 5, 3))
    for _ in range(26):
        a, y = rng.randrange(4) * TAU / 4, rng.uniform(-0.6, 1.35)
        l = rng.uniform(-0.22, 0.22)
        m.ajouter("roche", placer(bruiter(boite((rng.uniform(0.14, 0.26), rng.uniform(0.09, 0.16), 0.07), (0, 0, 0), 0.025), 0.02, 9, 1),
                                  (math.sin(a) * 0.31 + math.cos(a) * l, y, math.cos(a) * 0.31 - math.sin(a) * l), (0, a, 0)), teinte=rng.uniform(0.8, 1.1))
    m.ajouter("beton", boite((0.78, 0.09, 0.78), (0, 1.52, 0), 0.02))
    for x in (-0.24, 0.24):
        for z in (-0.24, 0.24):
            m.ajouter("beton", boite((0.12, 0.2, 0.12), (x, 1.66, z), 0.01, 1))
    m.ajouter("beton", boite((0.74, 0.07, 0.74), (0, 1.79, 0), 0.02))
    m.ajouter("braise", boite((0.3, 0.02, 0.3), (0, 1.575, 0), 0.004, 1))
    return m


def citerne():
    """Réservoir d'eau en bois sur pieds, au sommet des immeubles."""
    m = Modele("citerne")
    for x in (-0.62, 0.62):
        for z in (-0.62, 0.62):
            m.ajouter("acier_sombre", boite((0.11, 1.3, 0.11), (x, 0.65, z), 0.01, 1))
    for y in (0.45, 1.25):
        for s in (-0.62, 0.62):
            m.ajouter("acier_sombre", boite((1.35, 0.08, 0.08), (0, y, s), 0.01, 1))
            m.ajouter("acier_sombre", boite((0.08, 0.08, 1.35), (s, y, 0), 0.01, 1))
    for s in (-1, 1):
        m.ajouter("acier_sombre", tube([(-0.62, 0.45, s * 0.64), (0.62, 1.22, s * 0.64)], 0.02, 5))
        m.ajouter("acier_sombre", tube([(s * 0.64, 0.45, 0.62), (s * 0.64, 1.22, -0.62)], 0.02, 5))
    n = 26
    for i in range(n):
        a = TAU * i / n
        m.ajouter("bois_sombre", boite((0.24, 1.7, 0.05), (math.sin(a) * 0.93, 2.18, math.cos(a) * 0.93), 0.012, 1, (0, a, 0)), teinte=0.8 + 0.25 * ((i * 7) % 5) / 4)
    m.ajouter("bois_sombre", cylindre(0.95, 0.95, 0.08, (0, 1.33, 0), 26))
    for y in (1.5, 1.95, 2.4, 2.85):
        m.ajouter("acier_sombre", tore(0.965, 0.018, (0, y, 0), 34, 5))
    m.ajouter("acier_sombre", cylindre(1.12, 0.04, 0.62, (0, 3.34, 0), 26))
    m.ajouter("acier", tube([(0.98, 0.0, 0.25), (1.0, 1.5, 0.25), (0.98, 3.0, 0.2)], 0.022, 6))
    m.ajouter("acier", tube([(0.98, 0.0, -0.05), (1.0, 1.5, -0.05), (0.98, 3.0, -0.1)], 0.022, 6))
    for i in range(10):
        m.ajouter("acier", tube([(0.99, 0.2 + i * 0.29, 0.25), (0.99, 0.2 + i * 0.29, -0.07)], 0.013, 5))
    return m


def verriere():
    """Lanterneau vitré, éclairé de l'intérieur."""
    m = Modele("verriere")
    m.ajouter("acier_sombre", boite((2.0, 0.24, 1.3), (0, 0.12, 0), 0.02))
    for s in (-1, 1):
        for i in range(4):
            x = -0.72 + i * 0.48
            m.ajouter("vitre", placer(boite((0.44, 0.02, 0.76), (0, 0, 0), 0.003, 1), (x, 0.46, s * 0.31), (s * 0.62, 0, 0)))
        for i in range(5):
            x = -0.96 + i * 0.48
            m.ajouter("acier_sombre", tube([(x, 0.25, s * 0.62), (x, 0.70, 0)], 0.022, 5))
    for x in (-0.97, 0.97):
        m.ajouter("vitre", ([vec(x, 0.24, -0.6), vec(x, 0.24, 0.6), vec(x, 0.68, 0)], [(0, 1, 2), (2, 1, 0)]), lisse=False)
    m.ajouter("acier_sombre", tube([(-1.0, 0.70, 0), (1.0, 0.70, 0)], 0.03, 6))
    return m


def antenne():
    m = Modele("antenne")
    m.ajouter("acier", cylindre(0.03, 0.02, 2.4, (0, 1.2, 0), 7))
    for y, l in ((2.3, 0.9), (1.95, 0.7)):
        m.ajouter("acier", tube([(-l / 2, y, 0), (l / 2, y, 0)], 0.014, 5))
        for i in range(6):
            x = -l / 2 + l * i / 5
            k = 0.22 + 0.04 * i
            m.ajouter("acier", tube([(x, y, -k), (x, y, k)], 0.008, 4))
    for a in (0.3, 2.4, 4.5):
        m.ajouter("acier_sombre", tube([(0, 1.7, 0), (math.cos(a) * 0.9, 0.0, math.sin(a) * 0.9)], 0.006, 4))
    m.ajouter("voyant_rouge", ellipsoide((0.05, 0.05, 0.05), (0, 2.44, 0), 8, 6))
    return m


def parabole():
    m = Modele("parabole")
    m.ajouter("acier", cylindre(0.035, 0.035, 0.6, (0, 0.3, 0), 8))
    ss, ff = [], []
    n, r = 20, 6
    for j in range(r + 1):
        k = j / r
        for i in range(n):
            a = TAU * i / n
            ss.append(vec(math.cos(a) * 0.48 * k, math.sin(a) * 0.48 * k, 0.16 * k * k))
    for j in range(r):
        for i in range(n):
            q = (j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i)
            ff.append(q)
    m.ajouter("peint_blanc", placer((ss, ff), (0, 0.72, 0), (-0.75, 0, 0)))
    m.ajouter("peint_blanc", placer((ss, [f[::-1] for f in ff]), (0, 0.72, 0), (-0.75, 0, 0)))
    m.ajouter("acier_sombre", tube([(0, 0.4, 0.22), (0, 1.02, 0.5)], 0.013, 5))
    m.ajouter("acier_sombre", ellipsoide((0.05, 0.05, 0.05), (0, 1.02, 0.5), 8, 6))
    return m


def gaine():
    """Gaine de ventilation coudée qui court sur le toit."""
    m = Modele("gaine")
    m.ajouter("acier", boite((2.6, 0.42, 0.46), (0.2, 0.42, 0), 0.02))
    m.ajouter("acier", boite((0.5, 0.75, 0.46), (-1.1, 0.375, 0), 0.02))
    for x in (-0.7, 0.0, 0.7, 1.4):
        m.ajouter("acier_sombre", boite((0.05, 0.48, 0.52), (x, 0.42, 0), 0.008, 1))
        m.ajouter("acier_sombre", boite((0.06, 0.22, 0.4), (x, 0.11, 0), 0.008, 1))
    m.ajouter("acier_sombre", boite((0.03, 0.32, 0.36), (1.51, 0.42, 0), 0.006, 1))
    return m


def edicule():
    """Sortie de la cage d'escalier sur un toit plat."""
    m = Modele("edicule")
    m.ajouter("brique", boite((1.9, 2.1, 2.0), (0, 1.05, 0), 0.012, 1))
    m.ajouter("beton", boite((2.2, 0.14, 2.3), (0, 2.16, 0), 0.02))
    m.ajouter("acier_sombre", boite((0.98, 1.86, 0.08), (0.1, 0.95, 1.0), 0.012))
    m.ajouter("peint_vert", boite((0.86, 1.76, 0.06), (0.1, 0.92, 1.03), 0.01))
    m.ajouter("acier", ellipsoide((0.03, 0.03, 0.04), (0.42, 0.95, 1.08), 8, 6))
    m.ajouter("lampe", boite((0.22, 0.1, 0.1), (0.1, 2.0, 1.07), 0.01, 1))
    m.ajouter("acier", tube([(-0.97, 0.0, 0.5), (-0.97, 2.0, 0.5)], 0.04, 7))
    return m


# --- Sur les façades --------------------------------------------------------------------

def _auvent(nom, a, b):
    m = Modele(nom)
    n = 10
    for i in range(n):
        x0, x1 = -0.75 + 1.5 * i / n, -0.75 + 1.5 * (i + 1) / n
        ss = [vec(x0, 2.28, 0.18), vec(x1, 2.28, 0.18), vec(x1, 1.86, 1.02), vec(x0, 1.86, 1.02), vec(x1, 1.68, 1.03), vec((x0 + x1) / 2, 1.63, 1.03), vec(x0, 1.68, 1.03)]
        ff = [(0, 3, 2, 1), (3, 6, 5, 4, 2)]
        ff += [f[::-1] for f in ff]
        m.ajouter(a if i % 2 == 0 else b, (ss, ff), lisse=False)
    for x in (-0.73, 0.73):
        m.ajouter("acier_sombre", tube([(x, 1.7, 0.2), (x, 1.87, 1.0)], 0.016, 5))
        m.ajouter("acier_sombre", tube([(x, 2.26, 0.2), (x, 1.87, 1.0)], 0.016, 5))
    return m


def auvent_rouge():
    return _auvent("auvent_rouge", "tissu_rouge", "tissu_clair")


def auvent_bleu():
    return _auvent("auvent_bleu", "tissu_bleu", "tissu_clair")


def descente():
    """Tuyau de gouttière, avec son coude au pied."""
    m = Modele("descente")
    m.ajouter("acier_sombre", tube([(0, 3.0, 0.26), (0, 1.2, 0.26), (0, 0.18, 0.26), (0, 0.08, 0.36), (0, 0.06, 0.5)], 0.05, 9))
    for y in (0.5, 1.4, 2.2):
        m.ajouter("acier", tore(0.056, 0.012, (0, y, 0.26), 14, 5))
        m.ajouter("acier", boite((0.05, 0.03, 0.12), (0, y, 0.2), 0.004, 1))
    return m


def clim_murale():
    m = Modele("clim_murale")
    m.ajouter("peint_blanc", boite((0.78, 0.52, 0.3), (0, 1.86, 0.38), 0.03), teinte=0.85)
    m.ajouter("acier_sombre", cylindre(0.19, 0.19, 0.02, (-0.1, 1.86, 0.53), 20, rot=COUCHE_Z))
    m.ajouter("acier", tore(0.2, 0.014, (-0.1, 1.86, 0.54), 22, 5, rot=COUCHE_Z))
    for i in range(4):
        m.ajouter("acier", boite((0.38, 0.012, 0.012), (-0.1, 1.86, 0.545), 0.002, 1, (0, 0, TAU / 8 * i)))
    for x in (-0.3, 0.3):
        m.ajouter("acier_sombre", tube([(x, 1.58, 0.2), (x, 1.58, 0.52), (x, 1.35, 0.2)], 0.018, 5))
    m.ajouter("caoutchouc", tube([(0.34, 1.7, 0.3), (0.44, 1.4, 0.24), (0.42, 0.3, 0.22)], 0.02, 6))
    return m


def tuyaux_mur():
    """Faisceau de tuyaux industriels le long d'un mur."""
    m = Modele("tuyaux_mur")
    for y, r, mat in ((1.95, 0.09, "acier"), (1.72, 0.06, "peint_jaune"), (1.56, 0.05, "rouille")):
        m.ajouter(mat, tube([(-0.75, y, 0.32), (0, y, 0.32), (0.75, y, 0.32)], r, 10))
        m.ajouter("acier_sombre", tore(r * 1.25, 0.02, (0.3, y, 0.32), 16, 5, rot=COUCHE_X))
    m.ajouter("acier_sombre", boite((0.07, 0.62, 0.34), (-0.42, 1.75, 0.24), 0.01, 1))
    m.ajouter("peint_rouge", tore(0.11, 0.018, (0.02, 1.72, 0.47), 20, 6, rot=COUCHE_Z))
    m.ajouter("acier", tube([(0.02, 1.72, 0.34), (0.02, 1.72, 0.47)], 0.018, 6))
    return m


def projecteur_mur():
    m = Modele("projecteur_mur")
    m.ajouter("acier_sombre", tube([(0, 2.05, 0.16), (0, 2.2, 0.42), (0, 2.14, 0.6)], 0.022, 6))
    m.ajouter("acier_sombre", placer(cylindre(0.2, 0.08, 0.16, (0, 0, 0), 16), (0, 2.08, 0.62)))
    m.ajouter("lampe", placer(cylindre(0.15, 0.15, 0.015, (0, 0, 0), 16), (0, 1.995, 0.62)))
    return m


def gyrophare():
    m = Modele("gyrophare")
    m.ajouter("acier_sombre", cylindre(0.04, 0.04, 0.5, (0, 0.25, 0), 8))
    m.ajouter("acier_sombre", cylindre(0.1, 0.1, 0.05, (0, 0.5, 0), 12))
    m.ajouter("voyant_rouge", ellipsoide((0.085, 0.12, 0.085), (0, 0.56, 0), 12, 8))
    return m


def tas_bois():
    """Bûches rangées contre le mur, sous leur petit toit."""
    m = Modele("tas_bois")
    rng = random.Random(8)
    for j in range(6):
        for i in range(9 - j % 2):
            x = -0.62 + i * 0.152 + (j % 2) * 0.076
            r = rng.uniform(0.062, 0.078)
            y = 0.12 + j * 0.135
            z = 0.44 + rng.uniform(-0.03, 0.03)
            m.ajouter("ecorce", tube([(x, y, z - 0.2), (x, y, z + 0.2)], r, 9))
            m.ajouter("bois", cylindre(r * 0.88, r * 0.88, 0.012, (x, y, z + 0.203), 9, rot=COUCHE_Z), teinte=rng.uniform(0.85, 1.15))
    for x in (-0.72, 0.72):
        m.ajouter("bois_sombre", boite((0.07, 1.15, 0.07), (x, 0.57, 0.6), 0.01, 1))
        m.ajouter("bois_sombre", boite((0.07, 0.07, 0.5), (x, 0.04, 0.44), 0.01, 1))
    m.ajouter("bois_sombre", boite((1.62, 0.04, 0.7), (0, 1.14, 0.46), 0.01, 1, (0.2, 0, 0)))
    m.ajouter("neige", bruiter(subdiviser(boite((1.6, 0.11, 0.66), (0, 1.22, 0.46), 0.05, 2, (0.2, 0, 0)), 2), 0.03, 4, 2))
    return m


def glacons():
    """Frange de glaçons au bord d'un toit, sur 1,5 m."""
    m = Modele("glacons")
    rng = random.Random(12)
    x = -0.72
    while x < 0.74:
        l = rng.uniform(0.08, 0.2) + (rng.random() ** 3) * 0.42
        m.ajouter("glacon", tube([(x, 0.03, 0), (x, -l * 0.5, 0.003), (x + rng.uniform(-0.01, 0.01), -l, 0)], [0.026, 0.016, 0.002], 6))
        x += rng.uniform(0.05, 0.13)
    return m


def niche_volets():
    """Volets de bois ouverts de part et d'autre d'une fenêtre, et jardinière enneigée."""
    m = Modele("volets")
    for s in (-1, 1):
        for i in range(4):
            m.ajouter("peint_volet", boite((0.082, 0.98, 0.03), (s * (0.56 + i * 0.086), 1.42, 0.2), 0.006, 1))
        for y in (1.1, 1.74):
            m.ajouter("bois_sombre", boite((0.34, 0.06, 0.02), (s * 0.69, y, 0.225), 0.004, 1))
    return m


def linge():
    """Toile tendue entre deux perches, pour l'ombre du désert."""
    m = Modele("toile")
    n = 10
    ss, ff = [], []
    for j in range(n + 1):
        for i in range(n + 1):
            u, v = i / n, j / n
            creux = 0.42 * math.sin(u * math.pi) * math.sin(v * math.pi)
            ss.append(vec((u - 0.5) * 2.7, 2.35 - v * 0.5 - creux + 0.03 * math.sin(u * 19) * v, 0.2 + v * 2.3))
    for j in range(n):
        for i in range(n):
            q = (j * (n + 1) + i, j * (n + 1) + i + 1, (j + 1) * (n + 1) + i + 1, (j + 1) * (n + 1) + i)
            ff.append(q)
    m.ajouter("tissu_ocre", (ss, ff))
    m.ajouter("tissu_ocre", (ss, [f[::-1] for f in ff]))
    for x in (-1.33, 1.33):
        m.ajouter("bois", tube([(x, 0, 2.5), (x * 1.01, 1.0, 2.52), (x, 1.92, 2.48)], 0.045, 7))
        m.ajouter("sangle", tube([(x, 1.85, 2.5), (x * 1.2, 0.0, 3.2)], 0.01, 4))
    return m


def jarres():
    m = Modele("jarres")
    rng = random.Random(3)
    for x, z, k in ((-0.32, 0.5, 1.0), (0.2, 0.44, 0.72), (0.05, 0.86, 0.55)):
        m.ajouter("terre_cuite", placer(colonne([(0, 0.12, 0.12), (0.14, 0.24, 0.24), (0.36, 0.27, 0.27), (0.56, 0.17, 0.17), (0.62, 0.12, 0.12), (0.68, 0.15, 0.15)], 20), (x, 0, z), echelle=(k, k, k)), teinte=rng.uniform(0.8, 1.1))
        m.ajouter("acier_sombre", cylindre(0.11 * k, 0.11 * k, 0.01, (x, 0.675 * k, z), 14))
    return m


def bouche_egout():
    """Regard d'égout en fonte."""
    m = Modele("regard")
    m.ajouter("acier_sombre", cylindre(0.42, 0.42, 0.02, (0, 0.006, 0), 28))
    m.ajouter("acier_sombre", tore(0.40, 0.022, (0, 0.012, 0), 30, 5))
    for i in range(-3, 4):
        l = math.sqrt(max(0, 0.34 ** 2 - (i * 0.095) ** 2))
        m.ajouter("acier", boite((l * 2, 0.012, 0.03), (0, 0.02, i * 0.095), 0.004, 1))
    return m


def oeufs():
    """Grappe d'œufs translucides du nid."""
    m = Modele("oeufs")
    rng = random.Random(21)
    m.ajouter("chair_sombre", bruiter(ellipsoide((0.62, 0.12, 0.56), (0, 0, 0), 20, 8), 0.05, 6, 2))
    for i in range(7):
        a, d = TAU * i / 6, 0.0 if i == 6 else rng.uniform(0.26, 0.4)
        k = rng.uniform(0.8, 1.15)
        x, z = math.cos(a) * d, math.sin(a) * d
        h = 0.34 * k
        m.ajouter("oeuf", ellipsoide((0.145 * k, h, 0.145 * k), (x, h * 0.85, z), 14, 10, rot=(math.sin(a) * d * 0.7, 0, -math.cos(a) * d * 0.7)))
        for b in range(3):
            c = TAU * b / 3 + a
            m.ajouter("chair_sombre", tube([(x + math.cos(c) * 0.15 * k, 0.02, z + math.sin(c) * 0.15 * k), (x + math.cos(c) * 0.155 * k, h * 0.6, z + math.sin(c) * 0.155 * k),
                                            (x + math.cos(c) * 0.07 * k, h * 1.35, z + math.sin(c) * 0.07 * k)], [0.035, 0.022, 0.004], 6))
    return m


def liane():
    """Tendons qui montent du sol et passent par-dessus une paroi du nid."""
    m = Modele("tendons")
    rng = random.Random(33)
    voie = [(0.95, 0.02), (0.55, 0.05), (0.27, 0.16), (0.15, 0.62), (0.12, 1.15), (0.02, 1.68), (-0.24, 2.12), (-0.62, 2.28), (-1.05, 2.20)]
    for i in range(6):
        x = -0.62 + i * 0.25 + rng.uniform(-0.07, 0.07)
        k = rng.uniform(0.6, 1.25)
        coupe = rng.choice([9, 9, 8, 7])
        pts = [(x + rng.uniform(-0.09, 0.09) + (0.22 * (1 - j / 3) * (1 if i % 2 else -1) if j < 3 else 0), y + 0.02, z) for j, (z, y) in enumerate(voie[:coupe])]
        ep = [0.012, 0.05, 0.085, 0.075, 0.062, 0.058, 0.05, 0.036, 0.008][:coupe]
        ep[-1] = 0.008
        m.ajouter("chair_sombre", bruiter(tube(pts, [e * k for e in ep], 8), 0.018, 8, i), teinte=rng.uniform(0.75, 1.1))
    for x, h in ((-0.3, 0.42), (0.36, 0.30), (0.12, 0.62)):
        m.ajouter("oeuf", ellipsoide((0.075, 0.095, 0.075), (x, h, 0.24), 10, 8))
    return m


def cheminee_usine():
    m = Modele("cheminee_usine")
    m.ajouter("brique", colonne([(0, 1.5, 1.5), (6, 1.2, 1.2), (12, 0.95, 0.95), (17, 0.85, 0.85)], 24))
    for y in (15.2, 16.4):
        m.ajouter("peint_blanc", colonne([(y, 0.9, 0.9), (y + 0.6, 0.89, 0.89)], 24))
    m.ajouter("beton", colonne([(17, 1.0, 1.0), (17.3, 1.0, 1.0)], 24))
    for i in range(4):
        a = TAU * i / 4
        m.ajouter("voyant_rouge", ellipsoide((0.13, 0.13, 0.13), (math.cos(a) * 1.0, 16.9, math.sin(a) * 1.0), 8, 6))
    m.ajouter("beton", boite((3.8, 1.2, 3.8), (0, 0.6, 0), 0.05))
    return m


def tour():
    """Immeuble de bureaux de l'horizon, fenêtres éclairées par endroits."""
    m = Modele("tour")
    rng = random.Random(77)
    L, P, H = 7.5, 7.5, 24.0
    m.ajouter("beton", boite((L, H, P), (0, H / 2, 0), 0.05, 1), teinte=0.7)
    for f in range(4):
        a = TAU * f / 4
        for j in range(13):
            y = 1.5 + j * 1.72
            i = 0
            while i < 6:
                n = rng.choice([1, 1, 2, 3])
                n = min(n, 6 - i)
                x = -3.1 + (i + (n - 1) / 2) * 1.24
                mat = "fenetre_allumee" if rng.random() < 0.3 else "vitre"
                forme = boite((n * 1.24 - 0.16, 1.05, 0.06), (x, y, P / 2 + 0.01), 0.004, 1)
                m.ajouter(mat, placer(forme, (0, 0, 0), (0, a, 0)))
                i += n
    m.ajouter("beton", boite((L + 0.4, 0.5, P + 0.4), (0, H + 0.2, 0), 0.04))
    m.ajouter("acier_sombre", boite((2.6, 1.6, 2.0), (0.8, H + 1.1, 0.4), 0.05))
    m.ajouter("acier", cylindre(0.07, 0.03, 5.0, (-1.8, H + 2.8, -1.4), 8))
    m.ajouter("voyant_rouge", ellipsoide((0.16, 0.16, 0.16), (-1.8, H + 5.3, -1.4), 8, 6))
    return m


niche_volets.__name__ = "volets"
linge.__name__ = "toile"
bouche_egout.__name__ = "regard"
liane.__name__ = "tendons"

TOUS = [clim, extracteur, souche_brique, cheminee, citerne, verriere, antenne, parabole, gaine, edicule,
        auvent_rouge, auvent_bleu, descente, clim_murale, tuyaux_mur, projecteur_mur, gyrophare, tas_bois, glacons,
        niche_volets, linge, jarres, bouche_egout, oeufs, liane, cheminee_usine, tour]
