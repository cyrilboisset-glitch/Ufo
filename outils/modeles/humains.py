"""Soldats (trois armures) et civils, avec squelette."""
import math

from mathutils import noise

from forge import (Modele, boite, chaine, colonne, cylindre, ellipsoide, miroir, par_hauteur,
                   placer, rigide, tore, tube, vec)

COTES = (("D", 1.0), ("G", -1.0))


def points(s):
    """Articulations d'un côté (s = +1 à droite, -1 à gauche)."""
    return {
        "epaule": vec(0.205 * s, 1.455, 0.005), "coude": vec(0.262 * s, 1.178, 0.018),
        "poignet": vec(0.292 * s, 0.915, -0.004), "doigts": vec(0.300 * s, 0.815, -0.012),
        "hanche": vec(0.098 * s, 0.955, 0.0), "genou": vec(0.112 * s, 0.525, -0.012),
        "cheville": vec(0.122 * s, 0.098, 0.014), "orteil": vec(0.128 * s, 0.035, -0.155),
    }


def squelette(m):
    m.os_("bassin", (0, 0.97, 0), (0, 1.08, 0))
    m.os_("colonne", (0, 1.08, 0), (0, 1.26, 0), "bassin")
    m.os_("poitrine", (0, 1.26, 0), (0, 1.50, 0), "colonne")
    m.os_("cou", (0, 1.50, 0), (0, 1.60, 0), "poitrine")
    m.os_("tete", (0, 1.60, 0), (0, 1.83, 0), "cou")
    for c, s in COTES:
        p = points(s)
        m.os_("bras" + c, p["epaule"], p["coude"], "poitrine")
        m.os_("avant" + c, p["coude"], p["poignet"], "bras" + c)
        m.os_("main" + c, p["poignet"], p["doigts"], "avant" + c)
        m.os_("cuisse" + c, p["hanche"], p["genou"], "bassin")
        m.os_("tibia" + c, p["genou"], p["cheville"], "cuisse" + c)
        m.os_("pied" + c, p["cheville"], p["orteil"], "tibia" + c)


TRONC = par_hauteur([(1.0, "bassin"), (1.13, "colonne"), (1.24, "colonne"), (1.34, "poitrine")])


def plis(echelle=26.0, force=0.16):
    return lambda p: 1.0 - force * max(0.0, noise.noise(p * echelle) + 0.15)


def tete(m):
    def forme(p):
        q = p.copy()
        bas = max(0.0, -q.y / 0.118)
        q.x *= 1.0 - 0.34 * bas * bas
        if q.z > 0:
            q.z *= 1.0 - 0.25 * bas
        else:
            q.z *= 1.0 + 0.04 * bas
        return q

    centre = vec(0, 1.708, -0.004)
    T = rigide("tete")
    m.ajouter("peau", ellipsoide((0.086, 0.118, 0.100), centre, 24, 18, deforme=forme), T)
    m.ajouter("peau", colonne([(1.47, 0.078, 0.074, 0.01), (1.55, 0.063, 0.063, 0.008), (1.645, 0.062, 0.064, 0.006)], 14),
              par_hauteur([(1.5, "poitrine"), (1.54, "cou"), (1.62, "tete")]))
    # Nez, yeux, sourcils, bouche, oreilles.
    m.ajouter("peau", tube([(0, 1.725, -0.094), (0, 1.700, -0.112), (0, 1.678, -0.114), (0, 1.668, -0.098)],
                           [0.008, 0.011, 0.014, 0.006], 8), T)
    for c, s in COTES:
        m.ajouter("oeil_blanc", ellipsoide((0.0125, 0.0085, 0.007), (0.031 * s, 1.722, -0.089), 10, 6), T)
        m.ajouter("oeil", ellipsoide((0.0058, 0.0058, 0.004), (0.031 * s, 1.722, -0.0955), 8, 5), T)
        m.ajouter("cheveux", tube([(0.012 * s, 1.739, -0.097), (0.034 * s, 1.744, -0.093), (0.054 * s, 1.737, -0.081)],
                                  [0.0042, 0.0048, 0.0025], 6, aplat=0.6), T)
        m.ajouter("peau", tube([(0.014 * s, 1.732, -0.096), (0.032 * s, 1.734, -0.0955), (0.05 * s, 1.728, -0.086)],
                               0.0042, 6), T)
        m.ajouter("peau", ellipsoide((0.011, 0.028, 0.019), (0.087 * s, 1.705, 0.006), 10, 8), T)
    m.ajouter("levre", tube([(-0.026, 1.642, -0.083), (0, 1.645, -0.095), (0.026, 1.642, -0.083)],
                            [0.003, 0.0065, 0.003], 8, aplat=0.7), T)


def cheveux(m, long_=False, objet="cheveux"):
    def forme(p):
        q = p.copy()
        n = noise.noise(q * 60.0)
        q *= 1.0 + 0.05 * n
        return q
    T = rigide("tete")
    m.ajouter("cheveux", ellipsoide((0.096, 0.094, 0.108), (0, 1.752, 0.006), 24, 10, deforme=forme, bas=-0.05), T,
              objet=objet)
    m.ajouter("cheveux", ellipsoide((0.092, 0.095, 0.075), (0, 1.700, 0.040), 18, 10, deforme=forme), T, objet=objet)
    if long_:
        m.ajouter("cheveux", tube([(0, 1.74, 0.055), (0, 1.66, 0.085), (0, 1.55, 0.095), (0, 1.47, 0.11)],
                                  [0.092, 0.095, 0.075, 0.03], 12, aplat=0.55), T, objet=objet)


def jambes(m, matiere, large=1.0, bas=0.13):
    for c, s in COTES:
        p = points(s)
        poids = chaine([(0.05 * s, 1.06, 0), p["hanche"], p["genou"], p["cheville"], p["orteil"]],
                       ["bassin", "cuisse" + c, "tibia" + c, "pied" + c], 0.075)
        haut = p["hanche"] + vec(0, 0.07, 0)
        mi = p["hanche"].lerp(p["genou"], 0.45)
        sous = p["genou"].lerp(p["cheville"], 0.28)
        m.ajouter(matiere, tube([haut, p["hanche"] - vec(0, 0.03, 0), mi, p["genou"] + vec(0, 0.05, 0),
                                 p["genou"], sous, p["cheville"] + vec(0, bas, 0)],
                                [0.088 * large, 0.105 * large, 0.092 * large, 0.074 * large, 0.070 * large,
                                 0.074 * large, 0.058 * large], 14), poids, teinte=plis())


def botte(m, c, s, haute=True):
    p = points(s)
    x = p["cheville"].x
    T = rigide("pied" + c)
    m.ajouter("botte", colonne([(0.028, 0.058, 0.128, -0.045), (0.06, 0.063, 0.132, -0.043),
                                (0.095, 0.058, 0.10, -0.02), (0.135, 0.053, 0.064, 0.008)],
                               16, 2.6, centre=(x, 0.0)), T)
    m.ajouter("semelle", colonne([(0.0, 0.062, 0.135, -0.045), (0.012, 0.066, 0.14, -0.045),
                                  (0.034, 0.064, 0.137, -0.045)], 16, 2.8, centre=(x, 0.0)), T)
    if haute:
        m.ajouter("botte", colonne([(0.11, 0.058, 0.068, 0.012), (0.17, 0.060, 0.068, 0.010),
                                    (0.245, 0.064, 0.070, 0.006)], 14, 2.2, centre=(x, 0.0)), rigide("tibia" + c))
    for k in range(4):
        y = 0.105 + k * 0.026
        m.ajouter("sombre", tube([(x - 0.025, y, -0.05 - (3 - k) * 0.012), (x + 0.025, y, -0.05 - (3 - k) * 0.012)],
                                 0.004, 6), T if k < 2 else rigide("tibia" + c))


def bras(m, matiere, large=1.0, manches=True):
    for c, s in COTES:
        p = points(s)
        poids = chaine([(0.09 * s, 1.45, 0), p["epaule"], p["coude"], p["poignet"], p["doigts"]],
                       ["poitrine", "bras" + c, "avant" + c, "main" + c], 0.06)
        bout = p["poignet"] if manches else p["coude"].lerp(p["poignet"], 0.3)
        chemin = [vec(0.13 * s, 1.462, 0.005), p["epaule"], p["epaule"].lerp(p["coude"], 0.5),
                  p["coude"], p["coude"].lerp(p["poignet"], 0.35), bout]
        rayons = [0.066, 0.082 * large, 0.063 * large, 0.052 * large, 0.057 * large, 0.040 * large]
        m.ajouter(matiere, tube(chemin, rayons, 14), poids, teinte=plis(30))
        if not manches:
            m.ajouter("peau", tube([bout, p["poignet"]], [0.038, 0.030], 12), poids)


def main(m, c, s, matiere="gant"):
    """Main à demi fermée : paume, quatre doigts repliés et pouce."""
    p = points(s)
    w = p["poignet"]
    T = rigide("main" + c)
    paume = vec(w.x + 0.004 * s, w.y - 0.048, w.z - 0.006)
    m.ajouter(matiere, boite((0.036, 0.082, 0.074), paume, 0.014), T)
    for k in range(4):
        z = w.z - 0.033 + k * 0.0205
        m.ajouter(matiere, tube([(w.x + 0.010 * s, w.y - 0.078, z), (w.x + 0.006 * s, w.y - 0.108, z),
                                 (w.x - 0.014 * s, w.y - 0.116, z), (w.x - 0.026 * s, w.y - 0.100, z)],
                                [0.0105, 0.0102, 0.0095, 0.0085], 8), T)
    m.ajouter(matiere, tube([(w.x - 0.008 * s, w.y - 0.02, w.z - 0.025), (w.x - 0.026 * s, w.y - 0.052, w.z - 0.047),
                             (w.x - 0.032 * s, w.y - 0.083, w.z - 0.045)], [0.0155, 0.0125, 0.0095], 8), T)
    m.ajouter("sombre", tore(0.031, 0.008, (w.x, w.y + 0.004, w.z), 16, 6), T)


def torse(m, matiere, large=1.0):
    m.ajouter(matiere, colonne([
        (0.875, 0.11 * large, 0.092), (0.945, 0.170 * large, 0.122), (1.03, 0.175 * large, 0.124),
        (1.12, 0.160 * large, 0.114), (1.23, 0.180 * large, 0.126, -0.006),
        (1.36, 0.212 * large, 0.140, -0.012), (1.45, 0.205 * large, 0.120, -0.002),
        (1.505, 0.140 * large, 0.086, 0.004), (1.545, 0.075, 0.074, 0.006)], 24, 2.5), TRONC, teinte=plis(18, 0.2))
    for s in (-1, 1):  # trapèzes
        m.ajouter(matiere, tube([(0.02 * s, 1.575, 0.022), (0.085 * s, 1.525, 0.018), (0.19 * s, 1.475, 0.008)],
                                [0.040, 0.050, 0.040], 10, aplat=0.85), TRONC, teinte=plis(18, 0.15))


def ceinture(m, matiere="sombre", poches=True):
    B = rigide("bassin")
    m.ajouter(matiere, colonne([(0.995, 0.184, 0.133), (1.045, 0.182, 0.132)], 24, 2.5, ferme_bas=False,
                               ferme_haut=False), B)
    m.ajouter("metal", boite((0.062, 0.048, 0.018), (0, 1.02, -0.135), 0.006), B)
    if poches:
        for x, z, l in [(-0.147, -0.096, 0.075), (0.147, -0.096, 0.075), (-0.190, 0.01, 0.06),
                        (0.128, 0.12, 0.09)]:
            a = math.atan2(x, -z)
            m.ajouter(matiere, boite((l, 0.10, 0.045), (x, 0.985, z), 0.014, rot=(0, -a, 0)), B)
            m.ajouter(matiere, boite((l + 0.006, 0.022, 0.05), (x, 1.04, z), 0.008, rot=(0, -a, 0)), B)


def sac(m, grand=True):
    P = rigide("poitrine")
    m.ajouter("sangle", boite((0.27, 0.34 if grand else 0.26, 0.135), (0, 1.29, 0.185), 0.055, 3), P, objet="sac",
              teinte=plis(22))
    m.ajouter("sangle", boite((0.19, 0.17, 0.06), (0, 1.24, 0.265), 0.025, 2), P, objet="sac")
    for x in (-0.155, 0.155):
        m.ajouter("sangle", boite((0.06, 0.17, 0.085), (x, 1.22, 0.175), 0.025, 2), P, objet="sac")
    if grand:
        m.ajouter("tenue2", cylindre(0.055, 0.055, 0.30, (0, 1.50, 0.18), 14, rot=(0, 0, math.pi / 2)), P, objet="sac")
        for x in (-0.09, 0.09):
            m.ajouter("sombre", tore(0.058, 0.008, (x, 1.50, 0.18), 16, 5, rot=(0, 0, math.pi / 2)), P, objet="sac")
    # Antenne radio.
    m.ajouter("sombre", tube([(0.105, 1.42, 0.22), (0.11, 1.66, 0.23), (0.125, 1.88, 0.25)], [0.009, 0.004, 0.0025], 6),
              P, objet="sac")


def bretelles(m, matiere="sangle"):
    P = TRONC
    for x in (-0.095, 0.095):
        m.ajouter(matiere, tube([(x, 1.27, -0.150), (x, 1.42, -0.146), (x, 1.535, -0.078), (x, 1.555, 0.012),
                                 (x, 1.515, 0.105), (x, 1.40, 0.142)], 0.021, 8, 4.0, 0.34), P)


def casque_combat(m):
    T = rigide("tete")
    m.ajouter("armure", ellipsoide((0.112, 0.108, 0.128), (0, 1.752, 0.006), 28, 12, bas=-0.04), T, objet="casque")
    m.ajouter("armure", tore(0.114, 0.009, (0, 1.749, 0.006), 32, 6), T, objet="casque")
    for c, s in COTES:
        m.ajouter("armure", ellipsoide((0.028, 0.055, 0.062), (0.098 * s, 1.722, 0.022), 12, 8), T, objet="casque")
        m.ajouter("sombre", tube([(0.092 * s, 1.73, -0.035), (0.072 * s, 1.655, -0.058), (0.02 * s, 1.598, -0.074)],
                                 0.0055, 6), T, objet="casque")
    m.ajouter("sombre", boite((0.045, 0.032, 0.022), (0, 1.812, -0.118), 0.006), T, objet="casque")
    m.ajouter("visiere", boite((0.135, 0.036, 0.016), (0, 1.80, -0.103), 0.007, rot=(0.34, 0, 0)), T, objet="casque")
    m.ajouter("sombre", tube([(-0.11, 1.79, -0.03), (-0.08, 1.813, -0.09), (0, 1.822, -0.122), (0.08, 1.813, -0.09),
                              (0.11, 1.79, -0.03)], 0.006, 6), T, objet="casque")


def casque_composite(m):
    T = rigide("tete")
    O = "casque"
    m.ajouter("armure", ellipsoide((0.118, 0.142, 0.135), (0, 1.722, 0.006), 30, 18, bas=-0.56), T, objet=O)
    m.ajouter("visiere", ellipsoide((0.101, 0.038, 0.087), (0, 1.732, -0.058), 24, 10), T, objet=O)
    m.ajouter("lumiere", tube([(-0.072, 1.732, -0.124), (-0.03, 1.729, -0.1425), (0.03, 1.729, -0.1425),
                               (0.072, 1.732, -0.124)], 0.0035, 6), T, objet=O)
    m.ajouter("sombre", boite((0.09, 0.055, 0.045), (0, 1.645, -0.112), 0.018), T, objet=O)
    for k in (-0.024, 0, 0.024):
        m.ajouter("armure", boite((0.012, 0.042, 0.012), (k, 1.645, -0.138), 0.003), T, objet=O)
    for c, s in COTES:
        m.ajouter("sombre", cylindre(0.033, 0.03, 0.035, (0.118 * s, 1.71, 0.01), 14, rot=(0, 0, math.pi / 2)), T, objet=O)
    m.ajouter("sombre", tube([(0, 1.864, -0.04), (0, 1.874, 0.03), (0, 1.835, 0.11)], [0.012, 0.016, 0.01], 8), T, objet=O)


def casque_egide(m):
    T = rigide("tete")
    O = "casque"

    def museau(p):
        q = p.copy()
        if q.z < 0 and q.y < 0:
            q.z *= 1.0 + 0.16 * min(1.0, -q.y / 0.08)
            q.x *= 1.0 - 0.22 * min(1.0, -q.y / 0.12)
        return q

    m.ajouter("armure", ellipsoide((0.122, 0.15, 0.135), (0, 1.722, 0.004), 30, 20, deforme=museau, bas=-0.7), T, objet=O)
    for c, s in COTES:
        m.ajouter("visiere", tube([(0.098 * s, 1.752, -0.092), (0.052 * s, 1.728, -0.128), (0.004 * s, 1.714, -0.14)],
                                  [0.010, 0.018, 0.015], 8, aplat=0.55), T, objet=O)
        m.ajouter("lumiere", tube([(0.094 * s, 1.751, -0.103), (0.05 * s, 1.727, -0.1395), (0.006 * s, 1.713, -0.1525)],
                                  [0.002, 0.0055, 0.004], 6), T, objet=O)
        m.ajouter("armure", boite((0.022, 0.10, 0.085), (0.122 * s, 1.705, 0.018), 0.009, rot=(0.25, 0, 0)), T, objet=O)
        m.ajouter("lumiere", boite((0.005, 0.042, 0.010), (0.1345 * s, 1.708, 0.03), 0.002, rot=(0.25, 0, 0)), T, objet=O)
    m.ajouter("armure", tube([(0, 1.86, -0.07), (0, 1.888, 0.01), (0, 1.855, 0.10)], [0.008, 0.02, 0.008], 8, aplat=0.6),
              T, objet=O)


def genouilleres(m, gros=False):
    for c, s in COTES:
        g = points(s)["genou"]
        m.ajouter("armure", boite((0.095 if not gros else 0.115, 0.125, 0.045), (g.x, g.y, g.z - 0.068), 0.019, 3),
                  rigide("tibia" + c))
        m.ajouter("sombre", tore(0.074, 0.009, (g.x, g.y - 0.015, g.z), 16, 5), rigide("tibia" + c))


def soldat_treillis(nom="soldat_treillis"):
    m = Modele(nom)
    squelette(m)
    torse(m, "tenue")
    jambes(m, "tenue")
    bras(m, "tenue")
    for c, s in COTES:
        botte(m, c, s)
        main(m, c, s)
    tete(m)
    cheveux(m)
    casque_combat(m)
    # Gilet pare-balles léger et porte-chargeurs.
    m.ajouter("armure", colonne([(1.13, 0.185, 0.140, -0.004), (1.25, 0.198, 0.148, -0.008),
                                 (1.37, 0.220, 0.158, -0.013), (1.415, 0.205, 0.144, -0.008)], 28, 3.2,
                                ferme_bas=False, ferme_haut=False), TRONC, teinte=plis(34, 0.1))
    m.ajouter("tenue", tore(0.072, 0.020, (0, 1.545, 0.006), 24, 8), rigide("poitrine"))
    bretelles(m, "armure")
    for x in (-0.095, 0, 0.095):
        m.ajouter("sangle", boite((0.078, 0.125, 0.04), (x, 1.19, -0.168), 0.012), TRONC)
        m.ajouter("sangle", boite((0.082, 0.028, 0.048), (x, 1.258, -0.168), 0.008), TRONC)
    m.ajouter("sangle", boite((0.085, 0.06, 0.03), (-0.085, 1.345, -0.176), 0.01), rigide("poitrine"))
    ceinture(m)
    sac(m)
    genouilleres(m)
    for c, s in COTES:
        p = points(s)
        m.ajouter("sangle", boite((0.07, 0.09, 0.035), p["hanche"].lerp(p["genou"], 0.45) + vec(0.085 * s, 0, 0), 0.012,
                                  rot=(0, math.pi / 2, 0)), rigide("cuisse" + c))
    return m


def plaques_de_membres(m, gros):
    k = 1.15 if gros else 1.0
    for c, s in COTES:
        p = points(s)
        # Épaulières.
        e = p["epaule"] + vec(0.022 * s, 0.022, 0)
        m.ajouter("armure", ellipsoide((0.088 * k, 0.072 * k, 0.098 * k), e, 18, 12, rot=(0, 0, -0.42 * s), bas=-0.25),
                  rigide("bras" + c))
        m.ajouter("armure2", tore(0.084 * k, 0.008, e - vec(-0.008 * s, 0.022, 0), 24, 6, rot=(0, 0, -0.42 * s)),
                  rigide("bras" + c))
        # Canons d'avant-bras.
        a, b = p["coude"].lerp(p["poignet"], 0.16), p["coude"].lerp(p["poignet"], 0.92)
        m.ajouter("armure", tube([a, a.lerp(b, 0.3), b], [0.060 * k, 0.068 * k, 0.050 * k], 12, 2.8), rigide("avant" + c))
        # Cuissots et jambières.
        a, b = p["hanche"].lerp(p["genou"], 0.16), p["hanche"].lerp(p["genou"], 0.80)
        m.ajouter("armure", tube([a + vec(0.004 * s, 0, -0.016), a.lerp(b, 0.4) + vec(0.004 * s, 0, -0.018),
                                  b + vec(0, 0, -0.008)], [0.097 * k, 0.100 * k, 0.074 * k], 14, 3.0),
                  rigide("cuisse" + c))
        a, b = p["genou"].lerp(p["cheville"], 0.16), p["genou"].lerp(p["cheville"], 0.84)
        m.ajouter("armure", tube([a + vec(0, 0, -0.012), a.lerp(b, 0.3) + vec(0, 0, -0.014), b + vec(0, 0, -0.008)],
                                 [0.075 * k, 0.081 * k, 0.063 * k], 14, 2.8), rigide("tibia" + c))
    genouilleres(m, gros)


def soldat_composite():
    m = Modele("soldat_composite")
    squelette(m)
    torse(m, "tenue", 1.03)
    jambes(m, "tenue", 1.02)
    bras(m, "tenue", 1.04)
    for c, s in COTES:
        botte(m, c, s)
        main(m, c, s)
    tete(m)
    cheveux(m)
    casque_composite(m)
    P = rigide("poitrine")
    # Plastron et dosseret.
    m.ajouter("armure", colonne([(1.21, 0.190, 0.146, -0.006), (1.29, 0.216, 0.162, -0.012),
                                 (1.39, 0.242, 0.170, -0.016), (1.475, 0.214, 0.142, -0.006),
                                 (1.52, 0.12, 0.10, 0.0)], 28, 3.0), P)
    for c, s in COTES:
        m.ajouter("armure2", boite((0.125, 0.095, 0.035), (0.075 * s, 1.385, -0.172), 0.018, rot=(-0.12, 0.28 * s, 0.1 * s)), P)
    m.ajouter("lumiere", boite((0.04, 0.012, 0.008), (0, 1.33, -0.170), 0.003), P)
    # Ventre articulé.
    for k, y in enumerate((1.165, 1.105)):
        m.ajouter("armure", colonne([(y - 0.026, 0.176, 0.132), (y + 0.022, 0.184, 0.140)], 24, 3.0),
                  rigide("colonne"))
    m.ajouter("sombre", tore(0.088, 0.018, (0, 1.525, 0.004), 24, 8), P)
    ceinture(m, "sombre")
    m.ajouter("armure", boite((0.11, 0.12, 0.032), (0, 0.945, -0.118), 0.016, rot=(-0.1, 0, 0)), rigide("bassin"))
    plaques_de_membres(m, False)
    sac(m, False)
    return m


def soldat_egide():
    m = Modele("soldat_egide")
    squelette(m)
    torse(m, "tenue", 1.05)
    jambes(m, "tenue", 1.06)
    bras(m, "tenue", 1.1)
    for c, s in COTES:
        botte(m, c, s)
        main(m, c, s, "armure2")
    tete(m)
    casque_egide(m)
    P = rigide("poitrine")
    m.ajouter("armure", colonne([(1.20, 0.196, 0.152, -0.008), (1.29, 0.233, 0.177, -0.016),
                                 (1.40, 0.268, 0.187, -0.020), (1.49, 0.233, 0.152, -0.008),
                                 (1.53, 0.12, 0.10, 0.004)], 30, 2.8), P)
    for c, s in COTES:
        m.ajouter("armure2", tube([(0.02 * s, 1.31, -0.186), (0.10 * s, 1.40, -0.197), (0.17 * s, 1.455, -0.148)],
                                  [0.018, 0.032, 0.016], 10, 3.5, 0.45), P)
        m.ajouter("lumiere", tube([(0.03 * s, 1.295, -0.192), (0.105 * s, 1.372, -0.206), (0.18 * s, 1.425, -0.158)],
                                  0.0042, 6), P)
    m.ajouter("lumiere", ellipsoide((0.022, 0.022, 0.012), (0, 1.375, -0.194), 14, 8), P)
    m.ajouter("armure2", tore(0.032, 0.007, (0, 1.375, -0.192), 20, 6, rot=(math.pi / 2, 0, 0)), P)
    for y in (1.175, 1.12, 1.065):
        m.ajouter("armure", colonne([(y - 0.022, 0.178 + (y - 1.065) * 0.1, 0.134),
                                     (y + 0.022, 0.186 + (y - 1.065) * 0.1, 0.142)], 24, 3.0), rigide("colonne"))
    m.ajouter("sombre", tore(0.092, 0.022, (0, 1.528, 0.006), 24, 8), P)
    ceinture(m, "armure2", False)
    m.ajouter("armure", boite((0.14, 0.14, 0.04), (0, 0.94, -0.118), 0.018, rot=(-0.1, 0, 0)), rigide("bassin"))
    for c, s in COTES:
        m.ajouter("armure", boite((0.03, 0.15, 0.13), (0.182 * s, 0.945, 0.0), 0.012, rot=(0, 0, 0.14 * s)),
                  rigide("cuisse" + c))
    plaques_de_membres(m, True)
    # Bloc d'énergie dorsal.
    m.ajouter("armure", boite((0.30, 0.34, 0.12), (0, 1.33, 0.175), 0.04, 3), P, objet="sac")
    for x in (-0.085, 0.085):
        m.ajouter("armure2", cylindre(0.052, 0.044, 0.20, (x, 1.45, 0.235), 16), P, objet="sac")
        m.ajouter("lumiere", cylindre(0.030, 0.030, 0.012, (x, 1.556, 0.235), 14), P, objet="sac")
    for y in (1.24, 1.29, 1.34):
        m.ajouter("lumiere", boite((0.11, 0.012, 0.006), (0, y, 0.237), 0.002), P, objet="sac")
    return m


def civil():
    m = Modele("civil")
    squelette(m)
    torse(m, "tenue", 0.96)
    jambes(m, "tenue2", 0.96, 0.015)
    bras(m, "tenue", 0.95)
    for c, s in COTES:
        botte(m, c, s, False)
        main(m, c, s, "peau")
    tete(m)
    cheveux(m, False, "cheveux_courts")
    cheveux(m, True, "cheveux_longs")
    ceinture(m, "sombre", False)
    m.ajouter("tenue", tore(0.068, 0.018, (0, 1.525, 0.004), 24, 8), rigide("poitrine"))
    m.ajouter("sombre", boite((0.012, 0.40, 0.008), (0, 1.27, -0.136), 0.002, rot=(-0.05, 0, 0)), TRONC)
    for x in (-0.09, 0.09):
        m.ajouter("tenue", boite((0.085, 0.07, 0.016), (x, 1.13, -0.112), 0.006), TRONC, teinte=0.8)
    return m


TOUS = [soldat_treillis, soldat_composite, soldat_egide, civil]
