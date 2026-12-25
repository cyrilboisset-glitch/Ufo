"""Le transport VTOL « Albatros », entier (hangar, carte) et ouvert (vue en coupe, au combat).

Repère : nez vers -z. Soute : 6 m de large, 4,5 m de long, centrée sur l'origine.
"""
import math

from forge import Modele, TAU, V, boite, cylindre, ellipsoide, loft, orienter, tore, tube, vec

AXE_Z = (math.pi / 2, 0, 0)


def profile(points, tranches):
    """Peau tendue : le contour `points` (x, y) est répété à chaque tranche (z, ech_x, ech_y, dx, dy)."""
    anneaux = [[vec(x * ex + dx, y * ey + dy, z) for x, y in points] for z, ex, ey, dx, dy in tranches]
    return orienter(loft(anneaux))


def adoucir(points, r=0.12, n=3):
    """Arrondit les angles d'un contour fermé."""
    sortie = []
    for i, b in enumerate(points):
        a, c = V((*points[i - 1], 0)), V((*points[(i + 1) % len(points)], 0))
        b = V((*b, 0))
        ra, rc = min(r, (a - b).length * 0.45), min(r, (c - b).length * 0.45)
        p, q = b + (a - b).normalized() * ra, b + (c - b).normalized() * rc
        for k in range(n + 1):
            t = k / n
            m = p.lerp(b, t).lerp(b.lerp(q, t), t)
            sortie.append((m.x, m.y))
    return sortie


def _flanc(m, s, haut):
    """Caisson latéral : train, réservoirs, conduit de réacteur. `haut` : hauteur de la coupe."""
    contour = adoucir([(3.04, 0.16), (4.05, 0.16), (4.42, 0.55), (4.38, 1.05), (3.95, 1.42), (3.30, 1.55), (3.04, 1.55)], 0.16, 4)
    contour = [(x * s, y) for x, y in contour]
    ax = 3.45 * s
    m.ajouter("fuselage", profile(contour, [(-3.7, 0.98, 0.94, 0.02 * ax / 3.45, 0.03), (-3.2, 1, 1, 0, 0), (-1.0, 1, 1, 0, 0),
                                           (1.0, 1, 1, 0, 0), (2.0, 1, 1, 0, 0), (2.5, 0.965, 0.86, 0.05 * s, 0.10)]))
    # Plaques rapportées : l'écart entre elles dessine les lignes de tôle.
    for z0, z1 in ((-3.55, -2.35), (-2.29, -0.80), (-0.74, 0.72), (0.78, 2.05)):
        zc, l = (z0 + z1) / 2, z1 - z0
        m.ajouter("fuselage", boite((0.045, 0.46, l), (4.402 * s, 0.80, zc), 0.014, rot=(0, 0, 0.08 * s)))
        m.ajouter("fuselage2" if z0 > 0 else "fuselage", boite((0.60, 0.04, l), (3.72 * s, 1.475, zc), 0.013, rot=(0, 0, -0.20 * s)))
        for dz in (-l / 2 + 0.09, l / 2 - 0.09):
            for y in (0.62, 0.98):
                m.ajouter("acier_sombre", cylindre(0.016, 0.016, 0.012, (4.432 * s, y, zc + dz), 6, rot=(0, 0, math.pi / 2)))
    # Trappes, prises d'air, tuyère, feux.
    m.ajouter("acier_sombre", boite((0.05, 0.26, 0.50), (4.43 * s, 0.80, -1.55), 0.02))
    for k in range(5):
        m.ajouter("fuselage2", boite((0.07, 0.018, 0.46), (4.45 * s, 0.71 + 0.045 * k, -1.55), 0.004, 1, (0, 0, 0.5 * s)))
    m.ajouter("peint_orange", boite((0.012, 0.10, 0.62), (4.432 * s, 0.93, 1.40), 0.004, 1))
    m.ajouter("acier_sombre", cylindre(0.34, 0.30, 0.55, (3.78 * s, 0.84, 2.58), 24, rot=AXE_Z))
    m.ajouter("braise", cylindre(0.22, 0.22, 0.03, (3.78 * s, 0.84, 2.845), 20, rot=AXE_Z))
    for k in range(10):
        a = TAU * k / 10
        m.ajouter("acier", boite((0.10, 0.020, 0.16), (3.78 * s + math.cos(a) * 0.29, 0.84 + math.sin(a) * 0.29, 2.80), 0.005, 1, (0, 0, a + 1.571)))
    m.ajouter("voyant_rouge" if s < 0 else "voyant_vert", ellipsoide((0.045, 0.04, 0.08), (4.44 * s, 1.09, 2.1), 10, 6))
    # Patins et vérins.
    for z in (-2.6, 1.5):
        m.ajouter("acier_sombre", tube([(3.75 * s, 0.4, z), (3.95 * s, 0.06, z)], 0.075, 10))
        m.ajouter("acier_sombre", boite((0.50, 0.07, 0.78), (3.95 * s, 0.035, z), 0.03))
    # Dérive inclinée.
    der = [(1.25, 0.0), (2.42, 0.0), (2.98, 1.30), (2.42, 1.30)]
    anneaux = []
    for ep, g in ((-0.045, 0.94), (-0.07, 1.0), (0.07, 1.0), (0.045, 0.94)):
        cz, cy = 2.25, 0.6
        anneaux.append([vec((3.72 + 0.32 * (y / 1.3)) * s + ep, 1.42 + cy + (y - cy) * g, cz + (z - cz) * g) for z, y in der])
    m.ajouter("fuselage", orienter(loft(anneaux)), lisse=False)
    m.ajouter("peint_orange", boite((0.155, 0.16, 0.50), (4.00 * s, 2.52, 2.62), 0.01, 1, (0, 0, -0.24 * s)))


def _paroi(m, s, haut):
    """Paroi intérieure : couples, sièges rabattables, filet, éclairage."""
    x = 3.02 * s
    m.ajouter("fuselage2", boite((0.07, haut - 0.05, 4.5), (x, haut / 2, 0), 0.01, 1))
    for z in (-2.18, -1.10, 0.0, 1.10, 2.18):
        m.ajouter("acier_sombre", tube([(2.955 * s, 0.03, z), (2.95 * s, haut * 0.7, z), (2.91 * s, haut + 0.05, z)], 0.055, 6, 6.0))
        m.ajouter("coupe", boite((0.20, 0.018, 0.115), (2.95 * s, haut + 0.065, z), 0.004, 1))
    m.ajouter("coupe", boite((0.075, 0.018, 4.5), (x, haut - 0.012, 0), 0.004, 1))
    m.ajouter("lampe_soute", boite((0.03, 0.035, 4.1), (2.965 * s, 1.40, 0), 0.008, 1))
    m.ajouter("lampe_rouge", boite((0.03, 0.03, 4.1), (2.965 * s, 0.10, 0), 0.008, 1))
    for i in range(4):
        z = -1.64 + i * 1.10
        # Siège : assise relevée, dossier de sangles, harnais.
        m.ajouter("acier_sombre", tube([(2.93 * s, 0.42, z - 0.27), (2.80 * s, 0.42, z - 0.27), (2.80 * s, 0.42, z + 0.27), (2.93 * s, 0.42, z + 0.27)], 0.014, 6))
        m.ajouter("sangle", boite((0.05, 0.34, 0.46), (2.88 * s, 0.61, z), 0.02, rot=(0, 0, 0.12 * s)))
        m.ajouter("sangle", boite((0.035, 0.60, 0.44), (2.955 * s, 1.02, z), 0.014))
        for dz in (-0.12, 0.12):
            m.ajouter("sangle_orange", boite((0.014, 0.62, 0.045), (2.928 * s, 1.00, z + dz), 0.004, 1))
        m.ajouter("acier", boite((0.018, 0.06, 0.07), (2.922 * s, 0.80, z), 0.006, 1))


def _soute(m, haut):
    """Plancher, rampe, cloison avant."""
    m.ajouter("tole_sol", boite((6.0, 0.03, 4.6), (0, 0.012, 0), 0.004, 1))
    for x in (-2.0, -0.7, 0.7, 2.0):
        m.ajouter("acier_sombre", boite((0.10, 0.014, 4.4), (x, 0.030, 0), 0.004, 1))
        for z in (-1.8, -0.9, 0.0, 0.9, 1.8):
            m.ajouter("acier", tore(0.038, 0.009, (x, 0.040, z), 12, 5))
    for k in range(12):
        m.ajouter("peint_jaune" if k % 2 else "acier_sombre", boite((0.5, 0.012, 0.16), (-2.75 + k * 0.5, 0.031, 2.16), 0.002, 1, (0, 0.35, 0)))
    # Rampe abaissée.
    m.ajouter("acier_sombre", boite((5.7, 0.035, 1.35), (0, 0.010, 2.95), 0.01, 1))
    for k in range(7):
        m.ajouter("tole_sol", boite((5.4, 0.018, 0.10), (0, 0.032, 2.42 + k * 0.175), 0.006, 1))
    for s in (-1, 1):
        m.ajouter("acier", tube([(2.86 * s, 1.15, 2.22), (2.80 * s, 0.06, 3.35)], 0.035, 8))
        m.ajouter("acier_sombre", tube([(2.86 * s, 1.15, 2.22), (2.83 * s, 0.62, 2.77)], 0.052, 8))
        m.ajouter("lampe", boite((0.06, 0.03, 0.14), (2.72 * s, 0.045, 3.45), 0.01, 1))
    # Cloison avant : porte du poste, écrans, armoires.
    z = -2.27
    m.ajouter("fuselage2", boite((6.1, haut - 0.03, 0.12), (0, haut / 2, z), 0.01, 1))
    m.ajouter("coupe", boite((6.1, 0.018, 0.13), (0, haut, z), 0.004, 1))
    m.ajouter("acier_sombre", boite((1.12, haut - 0.12, 0.05), (0, haut / 2, z + 0.075), 0.03))
    m.ajouter("fuselage", boite((0.94, haut - 0.26, 0.05), (0, haut / 2 - 0.02, z + 0.10), 0.06, 3))
    m.ajouter("peint_orange", boite((0.30, 0.03, 0.03), (0, 0.86, z + 0.14), 0.01))
    for x, l, mat in ((-1.25, 0.72, "ecran"), (1.25, 0.72, "ecran")):
        m.ajouter("acier_sombre", boite((l + 0.10, 0.52, 0.07), (x, 1.12, z + 0.09), 0.02))
        m.ajouter(mat, boite((l, 0.40, 0.012), (x, 1.13, z + 0.13), 0.004, 1))
    for x in (-2.35, 2.35):
        m.ajouter("fuselage", boite((0.95, 1.25, 0.26), (x, 0.66, z + 0.18), 0.03))
        m.ajouter("acier_sombre", boite((0.03, 1.1, 0.02), (x, 0.66, z + 0.315), 0.004, 1))
        m.ajouter("peint_orange", boite((0.16, 0.16, 0.012), (x + 0.24, 1.05, z + 0.315), 0.004, 1))


def _nez(m):
    """Poste de pilotage, ailes avant et rotors carénés."""
    contour = adoucir([(-3.0, 0.30), (3.0, 0.30), (4.2, 0.62), (4.2, 1.10), (3.1, 1.75), (1.6, 2.05), (-1.6, 2.05), (-3.1, 1.75), (-4.2, 1.10), (-4.2, 0.62)], 0.35, 4)
    m.ajouter("fuselage", profile(contour, [(-2.32, 1.0, 0.80, 0, 0.02), (-3.0, 1.0, 1.0, 0, 0), (-4.3, 0.94, 1.0, 0, 0.0), (-5.6, 0.72, 0.97, 0, 0.0),
                                           (-7.0, 0.52, 0.84, 0, 0.06), (-8.2, 0.34, 0.60, 0, 0.18), (-8.9, 0.17, 0.34, 0, 0.34), (-9.1, 0.05, 0.12, 0, 0.50)]))
    # Verrière à facettes.
    verre = adoucir([(-1.35, 0.0), (1.35, 0.0), (1.10, 0.52), (0.62, 0.78), (-0.62, 0.78), (-1.10, 0.52)], 0.10, 3)
    m.ajouter("vitre_sombre", profile(verre, [(-5.15, 0.80, 0.55, 0, 1.62), (-5.7, 1.0, 1.0, 0, 1.52), (-6.6, 0.98, 1.02, 0, 1.38), (-7.5, 0.82, 0.80, 0, 1.22), (-8.15, 0.55, 0.30, 0, 1.12)]))
    for z, ex, ey, dy in ((-5.72, 1.02, 1.03, 1.52), (-6.62, 1.0, 1.05, 1.38), (-7.5, 0.84, 0.84, 1.22)):
        m.ajouter("acier_sombre", tube([(x * ex, y * ey + dy, z) for x, y in verre[4:-3]], 0.035, 6))
    m.ajouter("acier_sombre", tube([(0, 2.24, -5.2), (0, 2.33, -5.7), (0, 2.20, -6.6), (0, 1.88, -7.5), (0, 1.40, -8.15)], 0.035, 6))
    for s in (-1, 1):
        # Phares et capteurs.
        m.ajouter("acier_sombre", ellipsoide((0.20, 0.16, 0.24), (0.86 * s, 0.80, -8.18), 14, 10))
        m.ajouter("phare", ellipsoide((0.12, 0.10, 0.06), (0.88 * s, 0.80, -8.40), 12, 8))
        # Aile courte et rotor caréné.
        cx, cy, cz, r = 6.05 * s, 1.55, -7.0, 1.42
        aile = [(-6.2, 0.0), (-7.9, 0.0), (-7.5, 1.0), (-6.5, 1.0)]
        anneaux = []
        for ep, g in ((-0.05, 0.93), (-0.15, 1.0), (0.15, 1.0), (0.05, 0.93)):
            anneaux.append([vec((1.5 + 3.25 * t) * s, cy - 0.10 + 0.1 * t + ep, -7.0 + (z + 7.0) * g) for z, t in aile])
        m.ajouter("fuselage", orienter(loft(anneaux)), lisse=False)
        section = [(-0.10, -0.34), (0.07, -0.32), (0.14, 0.0), (0.12, 0.26), (0.02, 0.36), (-0.07, 0.30), (-0.05, 0.0)]
        anneaux = []
        for k in range(49):
            a = TAU * k / 48
            anneaux.append([vec(cx + math.cos(a) * (r + u), cy + v, cz + math.sin(a) * (r + u)) for u, v in section])
        m.ajouter("fuselage", orienter(loft(anneaux, ferme_bas=False, ferme_haut=False)))
        m.ajouter("peint_orange", tore(r + 0.145, 0.018, (cx, cy + 0.05, cz), 48, 6))
        m.ajouter("acier_sombre", cylindre(0.26, 0.17, 0.62, (cx, cy + 0.02, cz), 20, biseau=0.06))
        for k in range(3):
            a = TAU * k / 3 + 0.4
            m.ajouter("acier_sombre", tube([(cx, cy - 0.24, cz), (cx + math.cos(a) * r, cy - 0.24, cz + math.sin(a) * r)], 0.05, 6, aplat=0.5))
        for k in range(7):
            a = TAU * k / 7
            m.ajouter("pale", boite((r - 0.28, 0.022, 0.24), (cx + math.cos(a) * (r / 2 + 0.08), cy + 0.14, cz + math.sin(a) * (r / 2 + 0.08)), 0.008, 1, (0.42, -a, 0)))
        m.ajouter("voyant_rouge" if s < 0 else "voyant_vert", ellipsoide((0.05, 0.05, 0.09), (cx + (r + 0.15) * s, cy + 0.12, cz), 10, 6))
    # Train avant, lignes de tôle, antennes, ligne orange.
    m.ajouter("acier_sombre", tube([(0, 0.7, -6.9), (0, 0.08, -7.05)], 0.09, 10))
    m.ajouter("acier_sombre", boite((0.62, 0.08, 0.95), (0, 0.04, -7.05), 0.03))
    m.ajouter("acier_sombre", tube([(0.7, 2.0, -4.2), (0.78, 2.85, -3.9)], [0.022, 0.007], 6))
    m.ajouter("acier_sombre", ellipsoide((0.34, 0.16, 0.34), (-0.9, 2.06, -4.0), 18, 8))
    for x0, x1 in ((-2.6, -0.95), (-0.85, 0.85), (0.95, 2.6)):
        for z0, z1 in ((-3.62, -2.62), (-4.62, -3.70)):
            centre = abs(x0 + x1) < 1
            m.ajouter("fuselage2" if centre else "fuselage", boite((x1 - x0, 0.05, z1 - z0), ((x0 + x1) / 2, 2.075 if centre else 1.985, (z0 + z1) / 2), 0.016,
                      rot=(0, 0, 0 if centre else (-0.195 if x0 > 0 else 0.195))))
    m.ajouter("peint_orange", boite((0.9, 0.012, 0.10), (0, 2.105, -4.40), 0.002, 1))


def navette():
    """Vue en coupe : la soute est ouverte vers le haut."""
    m = Modele("navette")
    haut = 1.62
    for s in (-1, 1):
        _flanc(m, s, haut)
        _paroi(m, s, haut)
    _soute(m, haut)
    _nez(m)
    return m


def albatros():
    """Le même appareil, fermé."""
    m = Modele("albatros")
    for s in (-1, 1):
        _flanc(m, s, 1.62)
    _nez(m)
    toit = adoucir([(-3.1, 0.25), (3.1, 0.25), (3.1, 1.70), (1.6, 2.05), (-1.6, 2.05), (-3.1, 1.70)], 0.35, 4)
    m.ajouter("fuselage", profile(toit, [(-2.6, 1, 1, 0, 0), (0.0, 1, 1, 0, 0), (2.1, 1, 1, 0, 0), (3.0, 0.94, 0.62, 0, 0.70)]))
    for z0, z1 in ((-2.5, -0.9), (-0.82, 0.7), (0.78, 2.1)):
        for x0, x1 in ((-1.5, -0.05), (0.05, 1.5)):
            m.ajouter("fuselage2" if z0 < 0 else "fuselage", boite((x1 - x0, 0.035, z1 - z0), ((x0 + x1) / 2, 2.055, (z0 + z1) / 2), 0.012))
    m.ajouter("acier_sombre", boite((5.2, 1.1, 0.10), (0, 0.95, 2.72), 0.05, rot=(0.55, 0, 0)))
    return m


TOUS = [navette, albatros]
