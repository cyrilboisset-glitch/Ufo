"""Les armes. Origine au centre de la poignée, canon vers -z."""
import math

from forge import Modele, boite, colonne, cylindre, ellipsoide, placer, tore, tube, vec

AXE_Z = (math.pi / 2, 0, 0)  # couche un cylindre le long de z


def _canon(m, rayon, z0, z1, y=0.058, matiere="arme", x=0.0):
    m.ajouter(matiere, cylindre(rayon, rayon, z0 - z1, (x, y, (z0 + z1) / 2), 14, rot=AXE_Z))


def _poignee(m, z=0.012):
    m.ajouter("poignee", boite((0.034, 0.108, 0.048), (0, -0.022, z), 0.012, rot=(-0.28, 0, 0)))
    m.ajouter("arme", tube([(0, 0.026, -0.022), (0, -0.012, -0.05), (0, -0.016, -0.02), (0, -0.004, 0.0)], 0.0045, 6))
    m.ajouter("arme", tube([(0, 0.02, -0.022), (0, -0.002, -0.028)], 0.004, 6))


def _lunette(m, z, long_, rayon=0.022, y=0.128):
    m.ajouter("arme", cylindre(rayon, rayon, long_, (0, y, z), 14, rot=AXE_Z))
    m.ajouter("arme", cylindre(rayon * 1.3, rayon * 1.3, 0.04, (0, y, z - long_ / 2), 14, rot=AXE_Z))
    m.ajouter("arme", cylindre(rayon * 1.2, rayon * 1.2, 0.03, (0, y, z + long_ / 2), 14, rot=AXE_Z))
    m.ajouter("lentille", cylindre(rayon, rayon, 0.004, (0, y, z - long_ / 2 - 0.021), 14, rot=AXE_Z))
    for dz in (-long_ * 0.28, long_ * 0.28):
        m.ajouter("arme", boite((0.018, 0.035, 0.022), (0, y - 0.03, z + dz), 0.004))


def _crosse(m, z0=0.06, haut=0.085, long_=0.24):
    m.ajouter("poignee", tube([(0, 0.052, z0), (0, 0.048, z0 + long_ * 0.6), (0, 0.04, z0 + long_)],
                              [0.020, 0.022, 0.022], 10, 3.0, 1.4))
    m.ajouter("poignee", boite((0.036, haut, 0.035), (0, 0.022, z0 + long_), 0.012))


def fusil():
    m = Modele("fusil")
    m.ajouter("arme", boite((0.052, 0.078, 0.22), (0, 0.055, -0.045), 0.012))
    m.ajouter("arme2", boite((0.056, 0.064, 0.20), (0, 0.058, -0.255), 0.02, 3))
    for k in range(5):
        m.ajouter("arme", boite((0.060, 0.012, 0.016), (0, 0.058, -0.19 - k * 0.033), 0.003))
    m.ajouter("arme", boite((0.026, 0.014, 0.36), (0, 0.101, -0.17), 0.003))
    _canon(m, 0.0115, -0.35, -0.50)
    _canon(m, 0.018, -0.49, -0.555)
    m.ajouter("poignee", tube([(0, 0.025, -0.092), (0, -0.045, -0.102), (0, -0.105, -0.128)],
                              [0.019, 0.019, 0.018], 10, 4.0, 1.75))
    _poignee(m)
    _crosse(m)
    m.ajouter("arme", boite((0.03, 0.038, 0.062), (0, 0.128, -0.06), 0.008))
    m.ajouter("viseur", boite((0.006, 0.006, 0.006), (0, 0.132, -0.028), 0.001))
    m.ajouter("arme", boite((0.01, 0.03, 0.012), (0, 0.122, -0.33), 0.002))
    return m


def pistolet():
    m = Modele("pistolet")
    m.ajouter("arme", boite((0.034, 0.042, 0.19), (0, 0.045, -0.055), 0.008))
    m.ajouter("arme2", boite((0.036, 0.022, 0.19), (0, 0.072, -0.055), 0.006))
    _canon(m, 0.008, -0.14, -0.165, 0.06)
    _poignee(m, 0.014)
    m.ajouter("viseur", boite((0.006, 0.008, 0.006), (0, 0.087, 0.03), 0.001))
    return m


def precision():
    m = Modele("precision")
    m.ajouter("arme", boite((0.05, 0.07, 0.24), (0, 0.055, -0.05), 0.012))
    m.ajouter("arme2", boite((0.048, 0.05, 0.26), (0, 0.048, -0.29), 0.02, 3))
    _canon(m, 0.012, -0.42, -0.78)
    _canon(m, 0.019, -0.76, -0.85)
    m.ajouter("poignee", boite((0.03, 0.07, 0.07), (0, -0.01, -0.095), 0.008))
    _poignee(m)
    _crosse(m, 0.06, 0.11, 0.30)
    m.ajouter("poignee", boite((0.036, 0.028, 0.14), (0, 0.082, 0.22), 0.01))
    _lunette(m, -0.07, 0.26)
    for x in (-0.018, 0.018):
        m.ajouter("arme", tube([(x, 0.02, -0.40), (x * 1.3, 0.012, -0.56)], 0.006, 6))
    return m


def mitrailleuse():
    m = Modele("mitrailleuse")
    m.ajouter("arme", boite((0.072, 0.096, 0.30), (0, 0.055, -0.07), 0.016))
    m.ajouter("arme2", boite((0.11, 0.115, 0.11), (-0.035, -0.02, -0.13), 0.022))
    m.ajouter("laiton", boite((0.03, 0.02, 0.07), (-0.05, 0.062, -0.13), 0.004))
    m.ajouter("arme", cylindre(0.032, 0.032, 0.26, (0, 0.062, -0.34), 14, rot=AXE_Z))
    for k in range(6):
        m.ajouter("arme2", tore(0.033, 0.006, (0, 0.062, -0.245 - k * 0.04), 16, 5, rot=AXE_Z))
    _canon(m, 0.016, -0.46, -0.66, 0.062)
    _canon(m, 0.024, -0.64, -0.70, 0.062)
    _poignee(m)
    _crosse(m, 0.08, 0.11, 0.18)
    m.ajouter("arme", tube([(0, 0.105, -0.12), (0, 0.165, -0.14), (0, 0.165, -0.21), (0, 0.105, -0.23)], 0.008, 8))
    return m


def roquettes():
    m = Modele("roquettes")
    y = 0.085
    m.ajouter("peinture", cylindre(0.068, 0.068, 0.72, (0, y, -0.10), 20, rot=AXE_Z))
    m.ajouter("arme", cylindre(0.085, 0.085, 0.07, (0, y, -0.47), 20, rot=AXE_Z))
    m.ajouter("arme", cylindre(0.078, 0.092, 0.09, (0, y, 0.30), 20, rot=(-math.pi / 2, 0, 0)))
    m.ajouter("trou", cylindre(0.06, 0.06, 0.012, (0, y, -0.503), 20, rot=AXE_Z))
    for z in (-0.36, -0.02, 0.18):
        m.ajouter("arme2", tore(0.070, 0.008, (0, y, z), 24, 6, rot=AXE_Z))
    m.ajouter("viseur", boite((0.012, 0.012, 0.012), (-0.10, 0.15, -0.06), 0.002))
    m.ajouter("arme", boite((0.035, 0.07, 0.09), (-0.085, 0.115, -0.08), 0.008))
    m.ajouter("poignee", boite((0.03, 0.09, 0.04), (0, -0.02, -0.25), 0.012))
    _poignee(m)
    return m


def electro():
    m = Modele("electro")
    m.ajouter("arme", boite((0.062, 0.09, 0.24), (0, 0.058, -0.05), 0.022, 3))
    m.ajouter("arme2", boite((0.04, 0.05, 0.22), (0, 0.058, -0.25), 0.015))
    _canon(m, 0.012, -0.35, -0.54)
    for k in range(5):
        z = -0.19 - k * 0.062
        m.ajouter("bobine", tore(0.030, 0.0085, (0, 0.058, z), 22, 7, rot=AXE_Z))
        m.ajouter("energie", tore(0.031, 0.003, (0, 0.058, z - 0.012), 22, 5, rot=AXE_Z))
    for x in (-0.028, 0.028):
        m.ajouter("arme", boite((0.012, 0.014, 0.42), (x, 0.098, -0.30), 0.004))
    m.ajouter("energie", boite((0.066, 0.016, 0.10), (0, 0.062, -0.02), 0.004))
    _poignee(m)
    _crosse(m)
    return m


def resonance():
    m = Modele("resonance")
    m.ajouter("alliage", tube([(0, 0.058, 0.30), (0, 0.055, 0.12), (0, 0.062, -0.06), (0, 0.058, -0.30),
                               (0, 0.058, -0.46)], [0.012, 0.045, 0.052, 0.030, 0.016], 16, 2.6))
    for x in (-1, 1):
        m.ajouter("alliage", tube([(0.022 * x, 0.075, -0.28), (0.052 * x, 0.07, -0.48), (0.03 * x, 0.062, -0.64),
                                   (0.006 * x, 0.058, -0.72)], [0.012, 0.014, 0.008, 0.002], 8, 2.0, 0.6))
    m.ajouter("cristal_arme", ellipsoide((0.026, 0.026, 0.085), (0, 0.058, -0.55), 8, 6))
    for z in (-0.36, -0.30, -0.24):
        m.ajouter("cristal_arme", tore(0.036, 0.0035, (0, 0.058, z), 22, 5, rot=AXE_Z))
    _poignee(m)
    m.ajouter("alliage", tube([(0, 0.045, 0.14), (0, -0.005, 0.24), (0, 0.035, 0.30)], 0.012, 8))
    return m


def matraque():
    m = Modele("matraque")
    m.ajouter("poignee", cylindre(0.022, 0.022, 0.16, (0, 0.0, 0.02), 12, rot=AXE_Z))
    m.ajouter("arme", cylindre(0.018, 0.018, 0.34, (0, 0.0, -0.23), 12, rot=AXE_Z))
    for k in range(4):
        m.ajouter("energie", tore(0.021, 0.004, (0, 0.0, -0.20 - k * 0.05), 16, 5, rot=AXE_Z))
    return m


TOUS = [fusil, pistolet, precision, mitrailleuse, roquettes, electro, resonance, matraque]
OPTIONS = {n: {"sol": False, "portee": 0.12} for n in
           ["fusil", "pistolet", "precision", "mitrailleuse", "roquettes", "electro", "resonance", "matraque"]}
