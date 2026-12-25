"""Les armes. Origine au centre de la poignée, canon vers -z."""
import math

from mathutils.geometry import tessellate_polygon

from forge import Modele, boite, cylindre, ellipsoide, loft, orienter, tore, tube, vec

AXE_Z = (math.pi / 2, 0, 0)  # couche un cylindre le long de z
AXE_X = (0, 0, math.pi / 2)


# --- Pièces communes ----------------------------------------------------------------------------

def profil(points, epaisseur, biseau=0.003, x=0.0):
    """Plaque découpée selon un contour (z, y) vu de côté, arêtes adoucies."""
    n = len(points)
    aire = sum(points[k][0] * points[(k + 1) % n][1] - points[(k + 1) % n][0] * points[k][1] for k in range(n))
    sens = 1.0 if aire > 0 else -1.0

    def retrait(d):
        r = []
        for k in range(n):
            a, b, c = points[k - 1], points[k], points[(k + 1) % n]
            u = (b[0] - a[0], b[1] - a[1])
            v = (c[0] - b[0], c[1] - b[1])
            lu, lv = math.hypot(*u) or 1, math.hypot(*v) or 1
            nu, nv = (-u[1] / lu * sens, u[0] / lu * sens), (-v[1] / lv * sens, v[0] / lv * sens)
            m = (nu[0] + nv[0], nu[1] + nv[1])
            k_ = 1.0 / max(0.35, (m[0] * m[0] + m[1] * m[1]) / 2)
            r.append((b[0] + m[0] * d * k_, b[1] + m[1] * d * k_))
        return r
    e = epaisseur / 2
    an = []
    for dx, d in ((-e, biseau), (-e + biseau, 0.0), (e - biseau, 0.0), (e, biseau)):
        an.append([vec(x + dx, y, z) for z, y in retrait(d)])
    sommets, faces = loft(an, False, False)
    # Contour parfois creux : les flancs sont découpés en triangles.
    for debut in (0, 3 * n):
        for t in tessellate_polygon([an[debut // n]]):
            faces.append(tuple(debut + i for i in t))
    return orienter((sommets, faces))


def _canon(m, rayon, z0, z1, y=0.058, matiere="arme", x=0.0, seg=16):
    m.ajouter(matiere, cylindre(rayon, rayon, z0 - z1, (x, y, (z0 + z1) / 2), seg, rot=AXE_Z, biseau=min(0.004, rayon * 0.25)))


def _frein(m, z0, z1, rayon, y=0.058, fentes=3):
    """Frein de bouche à fentes."""
    _canon(m, rayon, z0, z1, y)
    pas = (z0 - z1) / (fentes + 1)
    for k in range(fentes):
        m.ajouter("trou", boite((rayon * 2.06, rayon * 0.75, pas * 0.45), (0, y + rayon * 0.15, z0 - pas * (k + 1)), 0.001, 1))
    m.ajouter("trou", cylindre(rayon * 0.55, rayon * 0.55, 0.003, (0, y, z1 - 0.0005), 12, rot=AXE_Z, biseau=0.0005))


def _rail(m, z0, z1, y, largeur=0.021, matiere="arme"):
    m.ajouter(matiere, boite((largeur * 0.72, 0.008, z0 - z1), (0, y, (z0 + z1) / 2), 0.001, 1))
    n = int((z0 - z1) / 0.0165)
    for k in range(n):
        m.ajouter(matiere, boite((largeur, 0.0065, 0.0095), (0, y + 0.0062, z0 - 0.008 - k * 0.0165), 0.0012, 1))


def _axes(m, points, demi, rayon=0.0042, matiere="arme2"):
    """Goupilles et vis qui dépassent des deux côtés."""
    for z, y in points:
        m.ajouter(matiere, cylindre(rayon, rayon, demi * 2 + 0.003, (0, y, z), 10, rot=AXE_X, biseau=0.001))


def _poignee(m, z=0.012):
    pts = [(z - 0.020, 0.034), (z + 0.020, 0.034), (z + 0.026, 0.020), (z + 0.027, -0.008), (z + 0.036, -0.040), (z + 0.044, -0.074),
           (z + 0.036, -0.081), (z + 0.004, -0.078), (z - 0.001, -0.060), (z - 0.004, -0.042), (z - 0.013, -0.030), (z - 0.013, -0.008), (z - 0.020, 0.010)]
    m.ajouter("poignee", profil(pts, 0.031, 0.007))
    for k in range(5):  # stries
        y = -0.014 - k * 0.011
        m.ajouter("poignee", boite((0.0335, 0.0045, 0.026), (0, y, z + 0.012 - 0.30 * (y + 0.014)), 0.0015, 1, rot=(0.28, 0, 0)))
    m.ajouter("arme", tube([(0, 0.026, z - 0.020), (0, 0.004, z - 0.046), (0, -0.014, z - 0.056), (0, -0.018, z - 0.036), (0, -0.012, z - 0.010)], 0.0036, 6, 2.0, 1.6))
    m.ajouter("arme2", tube([(0, 0.022, z - 0.028), (0, 0.008, z - 0.034), (0, -0.004, z - 0.030)], 0.0034, 6))


def _lunette(m, z, long_, rayon=0.022, y=0.132):
    m.ajouter("arme", cylindre(rayon * 0.80, rayon * 0.80, long_, (0, y, z), 20, rot=AXE_Z, biseau=0.002))
    for zz, r, l in ((z - long_ * 0.42, rayon * 1.28, long_ * 0.26), (z + long_ * 0.44, rayon * 1.12, long_ * 0.16)):
        m.ajouter("arme", cylindre(r, r, l, (0, y, zz), 20, rot=AXE_Z, biseau=0.003))
    m.ajouter("arme2", tore(rayon * 1.16, 0.0022, (0, y, z + long_ * 0.40), 20, 5, rot=AXE_Z))
    m.ajouter("lentille", cylindre(rayon * 1.10, rayon * 1.10, 0.003, (0, y, z - long_ * 0.55 - 0.0005), 20, rot=AXE_Z, biseau=0.001))
    m.ajouter("lentille", cylindre(rayon * 0.92, rayon * 0.92, 0.003, (0, y, z + long_ * 0.52 + 0.0005), 20, rot=AXE_Z, biseau=0.001))
    m.ajouter("arme2", cylindre(0.011, 0.011, 0.016, (0, y + rayon * 0.98, z), 14, biseau=0.002))
    m.ajouter("arme2", cylindre(0.011, 0.011, 0.016, (rayon * 0.98, y, z), 14, rot=AXE_X, biseau=0.002))
    for dz in (-long_ * 0.20, long_ * 0.22):
        m.ajouter("arme", profil([(z + dz - 0.012, 0.108), (z + dz + 0.012, 0.108), (z + dz + 0.009, y - rayon * 0.5), (z + dz - 0.009, y - rayon * 0.5)], 0.026, 0.002))
        m.ajouter("arme", tore(rayon * 0.86, 0.0045, (0, y, z + dz), 20, 6, rot=AXE_Z))


def _point_rouge(m, z, y=0.112):
    """Viseur à point rouge : cadre, vitre et point."""
    m.ajouter("arme", boite((0.032, 0.012, 0.058), (0, y + 0.002, z), 0.003))
    for x in (-1, 1):
        m.ajouter("arme", profil([(z - 0.026, y + 0.006), (z + 0.020, y + 0.006), (z + 0.010, y + 0.040), (z - 0.022, y + 0.040)], 0.0045, 0.001, 0.0155 * x))
    m.ajouter("arme", boite((0.0355, 0.0045, 0.034), (0, y + 0.0405, z - 0.006), 0.0015, 1))
    m.ajouter("lentille", boite((0.027, 0.030, 0.0015), (0, y + 0.023, z - 0.016), 0.0005, 1))
    m.ajouter("viseur", boite((0.0030, 0.0030, 0.001), (0, y + 0.023, z - 0.0145), 0.0004, 1))
    m.ajouter("arme2", cylindre(0.006, 0.006, 0.012, (0.020, y + 0.010, z + 0.006), 10, rot=AXE_X, biseau=0.001))


def _crosse(m, z0=0.06, haut=0.112, long_=0.24):
    """Crosse ajourée : tube, corps creux, plaque de couche."""
    z1 = z0 + long_
    m.ajouter("arme", cylindre(0.0145, 0.0145, long_ * 0.72, (0, 0.056, z0 + long_ * 0.34), 14, rot=AXE_Z, biseau=0.002))
    for k in range(4):
        m.ajouter("arme2", tore(0.0148, 0.0014, (0, 0.056, z0 + 0.018 + k * 0.016), 14, 4, rot=AXE_Z))
    b = 0.074 - haut
    m.ajouter("poignee", profil([(z0 + long_ * 0.34, 0.078), (z1 - 0.012, 0.080), (z1 - 0.012, 0.050), (z0 + long_ * 0.34, 0.040)], 0.034, 0.007))
    m.ajouter("poignee", profil([(z0 + long_ * 0.38, 0.046), (z0 + long_ * 0.50, 0.046), (z1 - 0.030, b + 0.026), (z1 - 0.012, b + 0.022), (z1 - 0.012, b), (z1 - 0.040, b + 0.002)], 0.026, 0.005))
    m.ajouter("poignee", boite((0.028, 0.090, 0.016), (0, (0.080 + b) / 2, z1 - 0.018), 0.004))
    m.ajouter("poignee", boite((0.037, haut + 0.010, 0.017), (0, (0.082 + b) / 2, z1), 0.007))
    for k in range(5):
        m.ajouter("arme", boite((0.0375, 0.003, 0.0175), (0, b + 0.012 + k * (haut - 0.02) / 4, z1 + 0.0008), 0.0008, 1))
    m.ajouter("arme2", tore(0.009, 0.0018, (0, b + 0.006, z1 - 0.034), 14, 5, rot=AXE_X))


def _chargeur(m, z, long_=0.125, courbe=0.030, larg=0.0235, matiere="poignee"):
    haut, n = 0.024, 7
    av, ar = [], []
    for k in range(n + 1):
        t = k / n
        y = haut - long_ * t
        dz = -courbe * t * t
        av.append((z - 0.030 + dz, y))
        ar.append((z + 0.030 + dz, y))
    m.ajouter(matiere, profil(av + ar[::-1], larg, 0.004))
    for k in range(1, 6):  # nervures
        t = k / 6.3 + 0.05
        m.ajouter(matiere, boite((larg + 0.003, 0.0040, 0.050), (0, haut - long_ * t, z - courbe * t * t), 0.0012, 1, rot=(-0.5 * t * courbe / 0.03, 0, 0)))
    m.ajouter(matiere, boite((larg + 0.006, 0.012, 0.068), (0, haut - long_ + 0.002, z - courbe), 0.004, rot=(-0.42 * courbe / 0.03, 0, 0)))


def _garde_main(m, z0, z1, rx, ry, y=0.058, event=5, matiere="arme2"):
    """Garde-main à pans coupés, percé d'évents."""
    from forge import superellipse
    an = []
    for z, k in ((z0, 0.90), (z0 - 0.006, 1.0), (z1 + 0.010, 1.0), (z1, 0.86)):
        an.append([vec(p[0], y + p[1], z) for p in superellipse(16, rx * k, ry * k, 3.6)])
    m.ajouter(matiere, orienter(loft(an)))
    pas = (z0 - z1) / (event + 0.6)
    for k in range(event):
        z = z0 - pas * (k + 0.8)
        m.ajouter("trou", boite((rx * 2.02, 0.012, pas * 0.56), (0, y + ry * 0.16, z), 0.004, 2))
        m.ajouter("arme", boite((rx * 1.2, ry * 2.05, 0.005), (0, y - 0.0015, z - pas * 0.5), 0.0015, 1))


def _lampe(m, x, y, z):
    m.ajouter("arme", cylindre(0.0105, 0.0105, 0.062, (x, y, z), 14, rot=AXE_Z, biseau=0.002))
    m.ajouter("arme", cylindre(0.0135, 0.0120, 0.020, (x, y, z - 0.034), 14, rot=AXE_Z, biseau=0.002))
    m.ajouter("lentille", cylindre(0.0108, 0.0108, 0.002, (x, y, z - 0.0445), 14, rot=AXE_Z, biseau=0.0006))
    m.ajouter("arme2", boite((0.012, 0.016, 0.026), (x * 0.78, y, z + 0.004), 0.002, 1))


# --- Les armes -----------------------------------------------------------------------------------

def fusil():
    m = Modele("fusil")
    # Carcasse basse et boîte de culasse.
    m.ajouter("arme", profil([(0.066, 0.030), (0.066, 0.056), (-0.150, 0.056), (-0.150, 0.026), (-0.128, 0.008), (-0.058, 0.008), (-0.050, 0.022), (0.040, 0.022)], 0.040, 0.004))
    m.ajouter("arme", profil([(0.070, 0.054), (0.070, 0.080), (0.058, 0.094), (-0.152, 0.094), (-0.152, 0.054)], 0.044, 0.005))
    m.ajouter("trou", boite((0.004, 0.018, 0.062), (0.0212, 0.074, -0.075), 0.002, 1))
    m.ajouter("arme2", boite((0.004, 0.013, 0.050), (0.0218, 0.074, -0.070), 0.002, 1))
    m.ajouter("arme", profil([(-0.040, 0.066), (-0.028, 0.066), (-0.024, 0.084), (-0.036, 0.084)], 0.052, 0.002))
    m.ajouter("arme2", boite((0.058, 0.010, 0.012), (0, 0.084, 0.055), 0.003, 1))
    _axes(m, [(0.045, 0.036), (-0.020, 0.036), (-0.140, 0.040)], 0.020)
    m.ajouter("arme2", cylindre(0.008, 0.008, 0.046, (0, 0.050, -0.045), 12, rot=AXE_X, biseau=0.0015))
    _garde_main(m, -0.152, -0.372, 0.0265, 0.031)
    _rail(m, 0.060, -0.368, 0.096)
    _canon(m, 0.0098, -0.36, -0.505)
    m.ajouter("arme2", cylindre(0.0155, 0.0155, 0.024, (0, 0.058, -0.402), 14, rot=AXE_Z))
    m.ajouter("arme", tube([(0, 0.080, -0.36), (0, 0.080, -0.402)], 0.0045, 8))
    _frein(m, -0.498, -0.562, 0.0150)
    _chargeur(m, -0.094)
    _poignee(m)
    _crosse(m)
    _point_rouge(m, -0.050)
    # Poignée avant, lampe et guidon.
    m.ajouter("poignee", profil([(-0.268, 0.030), (-0.226, 0.030), (-0.232, 0.004), (-0.240, -0.020), (-0.258, -0.020), (-0.262, 0.004)], 0.025, 0.006))
    _lampe(m, 0.0385, 0.066, -0.320)
    m.ajouter("arme", profil([(-0.350, 0.104), (-0.330, 0.104), (-0.336, 0.134), (-0.344, 0.134)], 0.012, 0.0015))
    return m


def pistolet():
    m = Modele("pistolet")
    m.ajouter("arme2", profil([(0.046, 0.056), (0.046, 0.080), (0.038, 0.086), (-0.146, 0.086), (-0.152, 0.080), (-0.152, 0.056)], 0.029, 0.004))
    m.ajouter("arme", profil([(0.040, 0.030), (0.046, 0.058), (-0.140, 0.058), (-0.140, 0.044), (-0.066, 0.040), (-0.060, 0.026), (-0.010, 0.026)], 0.027, 0.003))
    for k in range(6):
        m.ajouter("trou", boite((0.0298, 0.020, 0.0022), (0, 0.071, 0.034 - k * 0.0052), 0.0005, 1))
    m.ajouter("trou", boite((0.012, 0.010, 0.038), (0.0095, 0.0795, -0.050), 0.002, 1))
    m.ajouter("laiton", cylindre(0.0068, 0.0068, 0.034, (0.0065, 0.0770, -0.050), 12, rot=AXE_Z, biseau=0.001))
    _canon(m, 0.0072, -0.140, -0.158, 0.070)
    m.ajouter("trou", cylindre(0.0044, 0.0044, 0.002, (0, 0.070, -0.1585), 10, rot=AXE_Z, biseau=0.0004))
    _canon(m, 0.0090, -0.150, -0.176, 0.070, "arme")
    _poignee(m, 0.014)
    m.ajouter("poignee", boite((0.034, 0.010, 0.052), (0, -0.069, 0.050), 0.003, 1, rot=(0.16, 0, 0)))
    m.ajouter("arme", boite((0.018, 0.018, 0.060), (0, 0.034, -0.104), 0.003))
    m.ajouter("viseur", boite((0.008, 0.008, 0.002), (0, 0.033, -0.135), 0.0008, 1))
    m.ajouter("arme", boite((0.020, 0.008, 0.007), (0, 0.089, 0.032), 0.0015, 1))
    m.ajouter("viseur", boite((0.0035, 0.005, 0.004), (0, 0.090, -0.140), 0.0008, 1))
    _axes(m, [(-0.018, 0.044), (0.020, 0.046)], 0.0135, 0.003)
    return m


def precision():
    m = Modele("precision")
    m.ajouter("arme", profil([(0.080, 0.034), (0.080, 0.088), (0.066, 0.098), (-0.175, 0.098), (-0.175, 0.030), (-0.060, 0.014), (-0.046, 0.024), (0.040, 0.024)], 0.042, 0.005))
    m.ajouter("trou", boite((0.004, 0.020, 0.085), (0.0202, 0.078, -0.070), 0.002, 1))
    m.ajouter("arme2", cylindre(0.0095, 0.0095, 0.078, (0.0135, 0.078, -0.068), 12, rot=AXE_Z))
    m.ajouter("arme2", tube([(0.018, 0.078, 0.010), (0.042, 0.066, 0.016), (0.052, 0.052, 0.018)], [0.005, 0.004, 0.004], 8))
    m.ajouter("poignee", ellipsoide((0.009, 0.009, 0.009), (0.054, 0.049, 0.018), 12, 8))
    # Fût long, ajouré.
    m.ajouter("poignee", profil([(-0.150, 0.024), (-0.150, 0.066), (-0.440, 0.066), (-0.440, 0.044), (-0.420, 0.034), (-0.200, 0.020)], 0.044, 0.008))
    for k in range(6):
        m.ajouter("trou", boite((0.0455, 0.011, 0.026), (0, 0.047, -0.215 - k * 0.038), 0.004, 2))
    _rail(m, 0.070, -0.170, 0.100)
    m.ajouter("arme", cylindre(0.0165, 0.0125, 0.36, (0, 0.074, -0.345), 18, rot=AXE_Z))
    _canon(m, 0.0112, -0.50, -0.780, 0.074)
    for k in range(6):  # cannelures
        a = math.tau * k / 6
        m.ajouter("trou", boite((0.003, 0.003, 0.20), (0.0108 * math.cos(a), 0.074 + 0.0108 * math.sin(a), -0.640), 0.001, 1))
    _frein(m, -0.770, -0.862, 0.0205, 0.074, 4)
    m.ajouter("poignee", boite((0.026, 0.066, 0.066), (0, -0.008, -0.105), 0.006))
    m.ajouter("poignee", boite((0.030, 0.008, 0.070), (0, -0.041, -0.105), 0.003, 1))
    _poignee(m)
    _crosse(m, 0.070, 0.124, 0.29)
    m.ajouter("poignee", profil([(0.200, 0.080), (0.330, 0.080), (0.322, 0.100), (0.208, 0.100)], 0.034, 0.007))
    _axes(m, [(0.240, 0.088), (0.290, 0.088)], 0.0170, 0.005)
    _lunette(m, -0.050, 0.30, 0.0235, 0.142)
    for x in (-1, 1):  # bipied replié
        m.ajouter("arme", tube([(0.016 * x, 0.024, -0.425), (0.022 * x, 0.014, -0.560), (0.023 * x, 0.010, -0.610)], [0.0065, 0.0052, 0.0046], 8))
        m.ajouter("poignee", ellipsoide((0.008, 0.008, 0.012), (0.023 * x, 0.010, -0.616), 10, 6))
    m.ajouter("arme2", boite((0.046, 0.014, 0.022), (0, 0.030, -0.424), 0.003))
    return m


def mitrailleuse():
    m = Modele("mitrailleuse")
    m.ajouter("arme", profil([(0.088, 0.014), (0.088, 0.086), (0.070, 0.098), (-0.215, 0.098), (-0.225, 0.088), (-0.225, 0.016), (-0.180, 0.004), (0.050, 0.004)], 0.062, 0.006))
    m.ajouter("arme2", profil([(0.060, 0.096), (0.052, 0.112), (-0.170, 0.112), (-0.186, 0.096)], 0.056, 0.004))
    for k in range(5):
        m.ajouter("trou", boite((0.030, 0.003, 0.018), (0, 0.1125, 0.028 - k * 0.030), 0.001, 1))
    # Caisse à munitions et bande.
    m.ajouter("peinture", boite((0.088, 0.112, 0.125), (-0.048, -0.030, -0.130), 0.008, 2))
    m.ajouter("arme2", boite((0.092, 0.010, 0.129), (-0.048, 0.020, -0.130), 0.003, 1))
    m.ajouter("arme2", boite((0.006, 0.030, 0.026), (-0.093, 0.004, -0.130), 0.002, 1))
    for k in range(7):
        a = 0.25 + k * 0.22
        c = (-0.062 + 0.034 * math.cos(math.pi - a), 0.030 + 0.044 * math.sin(a), -0.130)
        m.ajouter("laiton", cylindre(0.0058, 0.0050, 0.052, c, 8, rot=AXE_Z, biseau=0.001))
        m.ajouter("trou", cylindre(0.0064, 0.0064, 0.010, (c[0], c[1], c[2] + 0.010), 8, rot=AXE_Z, biseau=0.001))
    # Canon et manchon percé.
    m.ajouter("arme", cylindre(0.029, 0.029, 0.250, (0, 0.062, -0.345), 20, rot=AXE_Z))
    for k in range(6):
        for a in range(6):
            t = math.tau * (a + 0.5 * (k % 2)) / 6
            m.ajouter("trou", boite((0.010, 0.010, 0.020), (0.0265 * math.cos(t), 0.062 + 0.0265 * math.sin(t), -0.248 - k * 0.037), 0.003, 1, rot=(0, 0, t)))
    for z in (-0.226, -0.468):
        m.ajouter("arme2", tore(0.0300, 0.0045, (0, 0.062, z), 20, 6, rot=AXE_Z))
    _canon(m, 0.0145, -0.46, -0.660, 0.062)
    _frein(m, -0.640, -0.715, 0.0235, 0.062, 3)
    m.ajouter("arme", profil([(-0.470, 0.080), (-0.450, 0.080), (-0.456, 0.120), (-0.464, 0.120)], 0.010, 0.0015))
    m.ajouter("arme", tube([(0, 0.108, -0.090), (0, 0.160, -0.110), (0, 0.168, -0.150), (0, 0.160, -0.205), (0, 0.108, -0.215)], 0.0065, 8))
    m.ajouter("poignee", cylindre(0.012, 0.012, 0.074, (0, 0.1665, -0.158), 12, rot=AXE_Z))
    _axes(m, [(0.060, 0.030), (-0.050, 0.030), (-0.200, 0.030), (0.040, 0.076)], 0.031, 0.005)
    m.ajouter("arme2", tube([(0.032, 0.078, 0.020), (0.050, 0.078, 0.020)], 0.006, 8))
    _poignee(m)
    _crosse(m, 0.085, 0.118, 0.19)
    m.ajouter("poignee", profil([(-0.330, 0.034), (-0.288, 0.034), (-0.294, 0.000), (-0.302, -0.026), (-0.322, -0.026), (-0.326, 0.000)], 0.027, 0.006))
    return m


def roquettes():
    m = Modele("roquettes")
    y = 0.085
    m.ajouter("peinture", cylindre(0.064, 0.064, 0.70, (0, y, -0.10), 28, rot=AXE_Z))
    m.ajouter("arme", cylindre(0.080, 0.080, 0.075, (0, y, -0.470), 28, rot=AXE_Z, biseau=0.006))
    m.ajouter("arme", cylindre(0.072, 0.092, 0.100, (0, y, 0.300), 28, rot=(-math.pi / 2, 0, 0), biseau=0.005))
    m.ajouter("trou", cylindre(0.058, 0.058, 0.006, (0, y, -0.5075), 24, rot=AXE_Z, biseau=0.001))
    m.ajouter("trou", cylindre(0.074, 0.074, 0.006, (0, y, 0.3500), 24, rot=AXE_Z, biseau=0.001))
    # Ogive visible dans le tube.
    m.ajouter("laiton", ellipsoide((0.044, 0.044, 0.060), (0, y, -0.470), 20, 12))
    for z in (-0.37, -0.20, -0.02, 0.16):
        m.ajouter("arme2", tore(0.0655, 0.0060, (0, y, z), 28, 6, rot=AXE_Z))
        m.ajouter("arme", boite((0.024, 0.014, 0.022), (0, y + 0.071, z), 0.003, 1))
    m.ajouter("poignee", boite((0.074, 0.030, 0.150), (0, y + 0.060, 0.080), 0.012))
    # Bloc de visée.
    m.ajouter("arme", profil([(-0.150, 0.072), (-0.020, 0.072), (-0.016, 0.122), (-0.030, 0.160), (-0.140, 0.160), (-0.152, 0.140)], 0.036, 0.005, -0.086))
    m.ajouter("lentille", boite((0.026, 0.028, 0.003), (-0.086, 0.138, -0.150), 0.002, 1))
    m.ajouter("viseur", boite((0.006, 0.006, 0.002), (-0.076, 0.100, -0.017), 0.001, 1))
    m.ajouter("poignee", cylindre(0.017, 0.015, 0.026, (-0.086, 0.140, -0.010), 16, rot=AXE_Z, biseau=0.003))
    m.ajouter("arme2", boite((0.020, 0.020, 0.040), (-0.066, 0.092, -0.085), 0.003, 1))
    # Boîtier de tir, câbles.
    m.ajouter("arme", profil([(0.050, 0.020), (0.050, 0.040), (-0.300, 0.040), (-0.300, 0.018), (-0.270, 0.006), (0.030, 0.006)], 0.034, 0.004))
    for x in (-0.013, 0.013):
        m.ajouter("poignee", tube([(x, 0.012, -0.050), (x * 2.4, 0.004, -0.110), (x * 2.2, 0.010, -0.190), (x, 0.018, -0.230)], 0.0040, 6))
    m.ajouter("poignee", profil([(-0.272, 0.014), (-0.228, 0.014), (-0.232, -0.030), (-0.236, -0.066), (-0.262, -0.066), (-0.268, -0.030)], 0.030, 0.007))
    _axes(m, [(-0.020, 0.024), (-0.180, 0.024)], 0.017, 0.005)
    _poignee(m)
    return m


def electro():
    m = Modele("electro")
    m.ajouter("arme", profil([(0.075, 0.026), (0.075, 0.086), (0.050, 0.104), (-0.120, 0.104), (-0.165, 0.088), (-0.165, 0.024), (-0.120, 0.008), (0.040, 0.016)], 0.054, 0.008))
    m.ajouter("arme2", profil([(-0.150, 0.034), (-0.150, 0.080), (-0.350, 0.074), (-0.350, 0.042)], 0.034, 0.005))
    _canon(m, 0.0110, -0.34, -0.530)
    # Bobines, isolateurs et anneaux chargés.
    for k in range(5):
        z = -0.196 - k * 0.062
        m.ajouter("bobine", cylindre(0.030, 0.030, 0.026, (0, 0.058, z), 22, rot=AXE_Z, biseau=0.004))
        for d in (-0.009, 0.0, 0.009):
            m.ajouter("trou", tore(0.0302, 0.0011, (0, 0.058, z + d), 22, 4, rot=AXE_Z))
        m.ajouter("poignee", tore(0.0300, 0.0048, (0, 0.058, z + 0.0165), 22, 6, rot=AXE_Z))
        m.ajouter("energie", tore(0.0285, 0.0036, (0, 0.058, z - 0.0165), 22, 6, rot=AXE_Z))
    # Rails accélérateurs et pointes.
    for x in (-1, 1):
        m.ajouter("arme", profil([(-0.090, 0.098), (-0.090, 0.110), (-0.520, 0.110), (-0.545, 0.098), (-0.520, 0.094)], 0.011, 0.002, 0.026 * x))
        m.ajouter("laiton", boite((0.013, 0.004, 0.30), (0.026 * x, 0.1115, -0.300), 0.001, 1))
        m.ajouter("arme2", tube([(0.026 * x, 0.098, -0.525), (0.016 * x, 0.078, -0.545), (0.007 * x, 0.064, -0.562)], [0.006, 0.0045, 0.0015], 8))
        # Condensateurs et câbles.
        for k in range(3):
            m.ajouter("arme2", cylindre(0.0105, 0.0105, 0.030, (0.030 * x, 0.046 + 0.0, 0.045 - k * 0.034), 14, biseau=0.002))
            m.ajouter("energie", cylindre(0.0108, 0.0108, 0.004, (0.030 * x, 0.052, 0.045 - k * 0.034), 14, biseau=0.0008))
        m.ajouter("poignee", tube([(0.027 * x, 0.030, -0.080), (0.042 * x, 0.012, -0.130), (0.040 * x, 0.018, -0.200), (0.024 * x, 0.040, -0.240)], 0.0045, 7))
    m.ajouter("energie", boite((0.0565, 0.012, 0.074), (0, 0.082, -0.060), 0.004, 2))
    for k in range(5):
        m.ajouter("arme", boite((0.060, 0.018, 0.0045), (0, 0.082, -0.030 - k * 0.015), 0.0015, 1))
    _rail(m, 0.045, -0.115, 0.106)
    _point_rouge(m, -0.020, 0.120)
    m.ajouter("poignee", profil([(-0.272, 0.032), (-0.226, 0.032), (-0.232, 0.004), (-0.240, -0.022), (-0.260, -0.022), (-0.266, 0.004)], 0.027, 0.006))
    _poignee(m)
    _crosse(m)
    return m


def resonance():
    m = Modele("resonance")
    # Corps coulé d'un seul jet, côtes et veines lumineuses.
    m.ajouter("alliage", tube([(0, 0.058, 0.30), (0, 0.055, 0.20), (0, 0.056, 0.10), (0, 0.062, -0.02), (0, 0.061, -0.12), (0, 0.058, -0.28), (0, 0.058, -0.46)],
                              [0.010, 0.030, 0.045, 0.053, 0.047, 0.030, 0.015], 20, 2.5))
    for k in range(7):
        z = 0.115 - k * 0.036
        r = 0.052 - 0.0016 * abs(k - 3.2) ** 1.9
        m.ajouter("alliage", tore(r, 0.0040, (0, 0.060, z), 26, 6, rot=(math.pi / 2 + 0.22, 0, 0)))
    for x in (-1, 1):
        m.ajouter("alliage", tube([(0.020 * x, 0.082, -0.200), (0.040 * x, 0.088, -0.330), (0.054 * x, 0.076, -0.480), (0.034 * x, 0.064, -0.640), (0.005 * x, 0.058, -0.735)],
                                  [0.007, 0.013, 0.014, 0.008, 0.001], 10, 2.0, 0.55))
        m.ajouter("alliage", tube([(0.016 * x, 0.036, -0.220), (0.034 * x, 0.026, -0.360), (0.036 * x, 0.030, -0.500), (0.012 * x, 0.046, -0.620)],
                                  [0.006, 0.010, 0.008, 0.001], 8, 2.0, 0.6))
        m.ajouter("cristal_arme", tube([(0.046 * x, 0.072, 0.060), (0.051 * x, 0.078, -0.020), (0.044 * x, 0.078, -0.110), (0.028 * x, 0.074, -0.200)], [0.0010, 0.0032, 0.0030, 0.0008], 6))
    # Cristal taillé tenu entre les griffes, éclats en orbite.
    m.ajouter("cristal_arme", orienter(loft([[vec(r * math.cos(math.tau * i / 6 + t), 0.058 + r * math.sin(math.tau * i / 6 + t), z) for i in range(6)]
                                            for z, r, t in ((-0.455, 0.004, 0.0), (-0.490, 0.021, 0.15), (-0.560, 0.027, 0.3), (-0.630, 0.013, 0.45), (-0.665, 0.002, 0.5))])), lisse=False)
    for k in range(5):
        a = math.tau * k / 5
        m.ajouter("cristal_arme", ellipsoide((0.0035, 0.0035, 0.016), (0.036 * math.cos(a), 0.058 + 0.036 * math.sin(a), -0.40 - 0.012 * (k % 2)), 5, 4), lisse=False)
    for z in (-0.350, -0.295, -0.240):
        m.ajouter("cristal_arme", tore(0.0335 + (z + 0.35) * 0.10, 0.0028, (0, 0.058, z), 24, 5, rot=AXE_Z))
    _poignee(m)
    m.ajouter("alliage", tube([(0, 0.045, 0.13), (0, 0.000, 0.20), (0, -0.022, 0.27), (0, 0.010, 0.315), (0, 0.054, 0.305)], [0.008, 0.011, 0.012, 0.011, 0.007], 10, 2.0, 0.7))
    return m


def matraque():
    m = Modele("matraque")
    m.ajouter("poignee", cylindre(0.021, 0.021, 0.16, (0, 0.0, 0.02), 16, rot=AXE_Z))
    for k in range(8):
        m.ajouter("poignee", tore(0.0212, 0.0022, (0, 0, 0.088 - k * 0.018), 16, 5, rot=AXE_Z))
    m.ajouter("arme2", cylindre(0.027, 0.027, 0.018, (0, 0, -0.066), 18, rot=AXE_Z, biseau=0.003))
    m.ajouter("arme", cylindre(0.017, 0.017, 0.34, (0, 0.0, -0.23), 16, rot=AXE_Z))
    m.ajouter("arme2", cylindre(0.023, 0.023, 0.020, (0, 0, 0.108), 16, rot=AXE_Z, biseau=0.004))
    for k in range(5):
        m.ajouter("energie", tore(0.0195, 0.0034, (0, 0.0, -0.19 - k * 0.044), 18, 6, rot=AXE_Z))
        m.ajouter("bobine", tore(0.0185, 0.0042, (0, 0.0, -0.212 - k * 0.044), 18, 6, rot=AXE_Z))
    m.ajouter("energie", ellipsoide((0.013, 0.013, 0.012), (0, 0, -0.404), 12, 8))
    return m


TOUS = [fusil, pistolet, precision, mitrailleuse, roquettes, electro, resonance, matraque]
OPTIONS = {n: {"sol": False, "portee": 0.12} for n in
           ["fusil", "pistolet", "precision", "mitrailleuse", "roquettes", "electro", "resonance", "matraque"]}
