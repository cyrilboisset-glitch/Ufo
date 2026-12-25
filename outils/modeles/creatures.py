"""Arrivants : anatomie étirée et sculptée, chitine en plaques, lueurs incrustées.

Usage : python outils/modeles/creatures.py <sortie> [noms...]   (VIGIE_CORPS : données MakeHuman)
Le bleu de la texture d'état (« _o ») donne la lueur, et non le métal.
"""
import math
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: F401
import numpy as np
from mathutils import Matrix, Vector, noise

import atelier as A
import corps as C
from forge import boite, ellipsoide, loft, orienter, tore, tube

V = Vector
COTES = (("D", 1.0), ("G", -1.0))


def m_(p, s):
    return V((p[0] * s, p[1], p[2]))


def courbe(points, n=8):
    """Courbe lisse passant par les points."""
    p = [V(q) for q in points]
    p = [p[0] * 2 - p[1]] + p + [p[-1] * 2 - p[-2]]
    r = []
    for i in range(1, len(p) - 2):
        a, b, c, d = p[i - 1:i + 3]
        for k in range(n):
            t = k / n
            r.append(0.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    r.append(p[-2])
    return r


def rayons(valeurs, n):
    """Interpole des rayons sur n points."""
    r = []
    for i in range(n):
        t = i / max(n - 1, 1) * (len(valeurs) - 1)
        k = min(int(t), len(valeurs) - 2)
        r.append(valeurs[k] + (valeurs[k + 1] - valeurs[k]) * (t - k))
    return r


def corde(points, r, seg=16, n=8, aplat=1.0):
    c = courbe(points, n)
    return tube(c, rayons(r, len(c)), seg, 2.0, aplat)


class Etre:
    def __init__(self, nom, os_, parents, epais=None):
        """os_ : nom -> (tête, queue)."""
        A.raz()
        self.nom = nom
        self.j = {n: np.array(V(a)) for n, (a, b) in os_.items()}
        self.bouts = {n: np.array(V(b)) for n, (a, b) in os_.items()}
        self.noms = list(os_)
        self.parents = parents
        self.epais = epais or {}
        self.o = A.Ouvrage(nom, None)
        self.o.poids_en = self.poids_en
        self.formes = []
        self.mat = {}
        self.ecailles = 62.0

    def poids_en(self, p):
        p = V(p)
        w = np.zeros(len(self.noms))
        for i, n in enumerate(self.noms):
            a, b = V(self.j[n]), V(self.bouts[n])
            ab = b - a
            t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
            d = (p - (a + ab * t)).length / self.epais.get(n, 1.0)
            w[i] = 1.0 / (d + 0.012) ** 5
        w[w < w.max() * 0.02] = 0
        return w / w.sum()

    def humain(self, rad, muscle=0.8, poids=0.4, homme=1.0, doigts=0.5, garder=None):
        """Corps humain réarticulé sur ce squelette ; rad : épaisseur par os."""
        c = C.Corps(homme=homme, muscle=muscle, poids=poids, taille=1.8, plie=doigts)
        v, f, _, idx = c.partie(["body"], garder)
        w = c.w[idx]
        s = np.zeros_like(v)
        for k, n in enumerate(C.NOMS_OS):
            a, b = c.j[n], c.bouts[n]
            a2, b2 = self.j[n], self.bouts[n]
            if n == "tete":  # le crâne humain disparaît dans celui de la créature
                b2 = a2 + (b2 - a2) * 0.45
            u, u2 = V(b - a), V(b2 - a2)
            rot = u.normalized().rotation_difference(u2.normalized()).to_matrix()
            e = u2.length / u.length
            r = rad.get(n, rad.get(n.rstrip("DG"), 1.0))
            axe = np.array(u.normalized())
            d = v - a
            le = d @ axe
            d = np.outer(le * e, axe) + (d - np.outer(le, axe)) * r
            s += (d @ np.array(rot).T + a2) * w[:, k:k + 1]
        return [V(p) for p in s], f

    def sculpter(self, formes, voxel=0.007, lissage=6, relief=0.004, fibre=26.0, mat="peau", triangles=6000, couche=0, subdiv=1):
        o = A.objet("masse", *([None, None] if False else self._fondre(formes)))
        A.remailler(o, voxel, lissage)
        self.masse = A.copie(o, "masse_ref")
        self.masse.hide_render = True
        self.ab = A.arbre(self.masse)
        self.tronc = self.ab
        if "coudeD" in self.j or "avantD" in self.j:
            x = (self.j["brasD"][0] + self.j["avantD"][0]) / 2 * 0.72
            t = A.copie(self.masse, "tronc")
            A.couper(t, [(V((x, 0, 0)), V((-1, 0, 0))), (V((-x, 0, 0)), V((1, 0, 0)))])
            self.tronc = A.arbre(t)
            A.supprimer(t)
        ld = A.alleger(A.copie(o, "l"), triangles)
        hd = A.subdiviser(o, subdiv)
        axes = [(V(self.j[n]), V(self.bouts[n])) for n in self.noms]

        def anatomie(p, n):
            # Fibres musculaires : bruit étiré le long de l'os le plus proche.
            meilleur, u = 1e9, V((0, 1, 0))
            for a, b in axes:
                ab = b - a
                t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
                d = (p - (a + ab * t)).length_squared
                if d < meilleur:
                    meilleur, u = d, ab.normalized()
            le = p.dot(u)
            q = (p - u * le) * fibre + u * le * fibre * 0.16
            g = 1.0 - abs(noise.noise(q)) * 2.2
            pli = noise.noise((p - u * le) * 9 + u * le * 60)
            fin = noise.noise(p * 95)
            # Écailles irrégulières, plus marquées sur le dos et l'extérieur des membres.
            d, _ = noise.voronoi(p * self.ecailles + V((fin, pli, g)) * 0.10)
            dos = 0.35 + 0.65 * max(0.0, min(1.0, 0.5 + n.z * 0.7 + n.y * 0.25))
            ecaille = min((d[1] - d[0]) * 2.6, 1.0) - 0.55
            return p + n * (relief * (g * 0.58 + pli * 0.20 + fin * 0.10 + ecaille * 0.42 * dos) - relief * 0.3)
        A.deplacer(hd, anatomie)
        self.o.piece(hd, ld, self.mat[mat], "corps", couche)
        return hd

    @staticmethod
    def _fondre(formes):
        s, f = [], []
        for a, b in formes:
            k = len(s)
            s.extend(a)
            f.extend(tuple(i + k for i in q) for q in b)
        return s, f

    def plaque(self, plans, decal, ep, couche=1, mat="chitine", triangles=160, lissage=16, ilot=None, stries=0.0025, freq=22.0, poids="corps"):
        """Plaque de chitine posée sur la masse, striée et bosselée."""
        hd, ld = A.coquille(self.masse, plans, decal, ep, 0.004, lissage, triangles, "plaque", ilot)

        def strier(p, n):
            q = V((p.x * freq * 0.7, p.y * freq * 2.2, p.z * freq * 0.7))
            return p + n * (stries * (abs(noise.noise(q)) * -1.6 + noise.noise(p * 70) * 0.35))
        hd.hide_render = ld.hide_render = False
        A.deplacer(hd, strier)
        self.o.piece(hd, ld, self.mat[mat], poids, couche)

    def forme(self, forme, mat="chitine", triangles=120, couche=1, poids="corps", rugueux=0.003, freq=30.0, sub=2, groupe="corps", fin=None):
        """Pièce libre (corne, lame, coque) : haute définition bruitée, légère décimée."""
        o = A.objet("f", *forme)
        ld = A.objet("fl", *fin) if fin else A.alleger(A.copie(o), triangles)
        hd = A.subdiviser(o, sub)
        A.deplacer(hd, lambda p, n: p + n * rugueux * (noise.noise(p * freq) - abs(noise.noise(V((p.x, p.y * 3.0, p.z)) * freq * 0.8)) * 0.8))
        self.o.piece(hd, ld, self.mat[mat], poids, couche, groupe)

    def sur(self, p, d, ecart=0.0):
        r = A.rayon(self.ab, p, d)
        if r is None:
            q, n = A.proche(self.ab, p)
        else:
            q, n = r
        return q + n * ecart, n

    def veine(self, points, r=0.004, couche=0, enfonce=0.2, tronc=False):
        """Ligne de lueur incrustée dans la peau."""
        pts = []
        for p in courbe(points, 5):
            q, n = A.proche(self.tronc if tronc else self.ab, p)
            pts.append(q + n * r * enfonce)
        ep = rayons([r * 0.35, r, r, r * 0.35], len(pts))
        # Épaisseur irrégulière : un vaisseau, pas un câble.
        ep = [x * (0.30 + 1.15 * abs(noise.noise(q * 17))) for x, q in zip(ep, pts)]
        self.relief(tube(pts, ep, 8), "lueur", couche)

    def nodules(self, points, r=0.010, couche=0):
        for i, p in enumerate(points):
            q, n = A.proche(self.ab, p)
            k = 1 - 0.35 * i / max(len(points), 1)
            self.relief(ellipsoide((r * k, r * k, r * k * 0.7), q, 14, 10), "lueur", couche)

    def relief(self, forme, mat, couche):
        q = A.objet("d", *forme)
        q.data.materials.append(self.mat[mat])
        self.o.pieces.append({"hd": q, "ld": None, "poids": "", "couche": couche, "groupe": "corps"})

    def oeil(self, centre, r, poids="tete", couche=2, orbite=True, aplat=0.8):
        c = V(centre)
        if orbite:
            self.forme(tore(r * 1.12, r * 0.36, c, 24, 8, (math.pi / 2, 0, 0)), "chitine", 60, couche, poids, 0.001, 60, 1)
        q = A.objet("oeil", *ellipsoide((r, r, r * aplat), c, 28, 18))
        self.o.piece(q, A.objet("ol", *ellipsoide((r, r, r * aplat), c, 9, 6)), self.mat["lueur"], poids, couche)

    def finir(self, sortie, taille):
        tous = self.o.pieces
        reliefs = [p for p in tous if p["ld"] is None]
        self.o.pieces = [p for p in tous if p["ld"] is not None]
        for r in reliefs:
            hote = next(p for p in self.o.pieces if p["couche"] == r["couche"])
            hote.setdefault("reliefs", []).append(r["hd"])
        A.HALO = True
        self.o.cuire(self.noms, sortie, taille)
        A.exporter(os.path.join(sortie, self.nom + ".glb"), self, self.noms, self.parents, self.o.sorties)


def motif(k, genre, pos):
    """Dessin de la peau, de 0 à 1 : il distingue les espèces d'un coup d'œil."""
    flou = k.bruit(5.0, 3.0, 0.6)
    if genre == "rayures":  # bandes en travers des membres
        y = k.n("SeparateXYZ", pos).node.outputs[2]
        onde = k.math("SINE", k.math("ADD", k.math("MULTIPLY", y, 58.0), k.math("MULTIPLY", flou, 17.0)))
        return k.lisse(onde, 0.10, 0.45)
    if genre == "ocelles":  # anneaux cerclés
        v = k.n("TexVoronoi", pos, Scale=13.0, Randomness=0.85)
        return k.math("MULTIPLY", k.lisse(v, 0.20, 0.25), k.math("SUBTRACT", 1.0, k.lisse(v, 0.36, 0.42)))
    if genre == "taches":
        v = k.n("TexVoronoi", pos, Scale=21.0, Randomness=1.0, feature="SMOOTH_F1")
        return k.math("SUBTRACT", 1.0, k.lisse(k.math("ADD", v, k.math("MULTIPLY", flou, 0.25)), 0.40, 0.47))
    if genre == "reseau":  # mailles claires, comme une peau de girafe
        v = k.n("TexVoronoi", k.n("VectorMath", pos, k.n("VectorMath", k.n("TexNoise", pos, Scale=9.0, sortie=1), (0.10, 0.10, 0.10), operation="MULTIPLY"), operation="ADD"),
                Scale=11.0, feature="DISTANCE_TO_EDGE")
        return k.math("SUBTRACT", 1.0, k.lisse(v, 0.035, 0.085))
    return k.lisse(k.bruit(3.4, 7.0, 0.66, None, 2.4), 0.52, 0.60)  # marbrures


def chair(nom, sombre, claire, ventre=None, rug=0.42, tache=8.0, genre="marbre", accent=None, force=0.75):
    """Peau humide : motif de l'espèce, écailles, veines sous la peau, creux sombres."""
    k = A.Noeuds(nom)
    pos = k.n("TexCoord", sortie=3)
    n = k.bruit(tache, 6.0, 0.62, None, 0.8)
    c = k.melange(k.lisse(n, 0.36, 0.66), sombre, claire)
    if ventre:
        ny = k.n("SeparateXYZ", k.n("NewGeometry", sortie=1)).node.outputs[1]
        av = k.math("MULTIPLY", ny, A.B((0, 0, -1)).y)
        c = k.melange(k.math("MULTIPLY", k.lisse(av, 0.15, 0.95), 0.55), c, ventre)
    dessin = motif(k, genre, pos)
    if accent:
        c = k.melange(k.math("MULTIPLY", dessin, force), c, accent)
    # Écailles : chaque cellule a sa nuance, les joints sont sombres.
    cel = k.n("TexVoronoi", pos, Scale=95.0, sortie=1)
    joint = k.n("TexVoronoi", pos, Scale=95.0, feature="DISTANCE_TO_EDGE")
    nuance = k.n("SeparateColor", cel)
    c = k.melange(0.55, c, k.melange(nuance, A.fois((1, 1, 1), 0.55), A.fois((1, 1, 1), 1.55)), "MULTIPLY")
    c = k.melange(k.math("MULTIPLY", k.math("SUBTRACT", 1.0, k.lisse(joint, 0.01, 0.10)), 0.45), c, A.fois(sombre, 0.35))
    veines = k.math("SUBTRACT", 1.0, k.lisse(k.math("ABSOLUTE", k.math("SUBTRACT", k.bruit(15.0, 4.0, 0.55, None, 1.4), 0.5)), 0.0, 0.028))
    c = k.melange(k.math("MULTIPLY", veines, 0.40), c, A.fois(claire, 1.9))
    pointe = k.n("NewGeometry", sortie=7)
    c = k.melange(k.math("MULTIPLY", k.lisse(pointe, 0.51, 0.60), 0.45), c, A.fois(claire, 2.4))
    occ = k.n("AmbientOcclusion", Distance=0.04, samples=4, sortie=1)
    c = k.melange(k.math("MULTIPLY", k.lisse(k.math("SUBTRACT", 1.0, occ), 0.1, 0.7), 0.85), c, A.fois(sombre, 0.18))
    # Mucus par plaques : brillant par endroits, mat ailleurs.
    humide = k.lisse(k.bruit(6.5, 5.0, 0.6, None, 1.0), 0.46, 0.60)
    r = k.n("MapRange", k.bruit(30.0, 4.0), 0.3, 0.7, rug + 0.10, rug + 0.30)
    r = k.math("SUBTRACT", r, k.math("MULTIPLY", humide, 0.34))
    r = k.math("ADD", r, k.math("MULTIPLY", dessin, 0.06))
    large = k.n("AmbientOcclusion", Distance=0.25, samples=6, sortie=1)
    return finir_matiere(k, c, k.n("CombineColor", large, r, 0.0), r)


def chitine(nom, base, arete, rug=0.30):
    k = A.Noeuds(nom)
    n = k.bruit(16.0, 6.0, 0.65)
    c = k.melange(k.lisse(n, 0.35, 0.7), base, A.fois(base, 1.9))
    pointe = k.n("NewGeometry", sortie=7)
    c = k.melange(k.math("MULTIPLY", k.lisse(pointe, 0.515, 0.60), 0.75), c, arete)
    occ = k.n("AmbientOcclusion", Distance=0.03, samples=4, sortie=1)
    c = k.melange(k.math("MULTIPLY", k.lisse(k.math("SUBTRACT", 1.0, occ), 0.15, 0.7), 0.8), c, A.fois(base, 0.15))
    r = k.n("MapRange", k.bruit(50.0, 4.0), 0.3, 0.7, rug - 0.12, rug + 0.16)
    large = k.n("AmbientOcclusion", Distance=0.25, samples=6, sortie=1)
    return finir_matiere(k, c, k.n("CombineColor", large, r, 0.0), r)


def eclat(nom, couleur):
    k = A.Noeuds(nom)
    return finir_matiere(k, couleur, k.n("CombineColor", 1.0, 0.35, 1.0), 0.35, 3.0)


def finir_matiere(k, c, orm, rug, lumiere=0.0):
    g = k.t.nodes.new("ShaderNodeGroup")
    g.node_tree = A._mode()
    p = k.n("Emission", c, lumiere) if lumiere else k.n("BsdfPrincipled", c, 0.0, rug)
    a = k.n("MixShader", k.math("GREATER_THAN", g.outputs[0], 0.5), p, k.n("Emission", c, 1.0))
    b = k.n("MixShader", k.math("GREATER_THAN", g.outputs[0], 1.5), a, k.n("Emission", orm, 1.0))
    k.n("OutputMaterial", b)
    return k.m


def palette(e, peau1, peau2, chit, arete, lueur, ventre=None, genre="marbre", accent=None, force=0.75, ecailles=62.0):
    h = A.srgb
    e.ecailles = ecailles
    e.mat = {"peau": chair("peau", h(peau1), h(peau2), h(ventre) if ventre else None, genre=genre, accent=h(accent) if accent else None, force=force), "chitine": chitine("chitine", h(chit), h(arete)),
             "os": chitine("os", h("#8d8578"), h("#d8d0be"), 0.45), "lueur": eclat("lueur", h(lueur))}


def bipede(b):
    """Squelette symétrique à partir des points d'un côté."""
    o = {"bassin": (b["bassin"], b["colonne"]), "colonne": (b["colonne"], b["poitrine"]), "poitrine": (b["poitrine"], b["cou"]),
         "cou": (b["cou"], b["tete"]), "tete": (b["tete"], b["sommet"])}
    for c, s in COTES:
        for n, a, z in (("bras", "epaule", "coude"), ("avant", "coude", "poignet"), ("main", "poignet", "doigts"),
                        ("cuisse", "hanche", "genou"), ("tibia", "genou", "cheville"), ("pied", "cheville", "orteil")):
            o[n + c] = (m_(b[a], s), m_(b[z], s))
    return {n: o[n] for n in C.NOMS_OS}


def orteils(b, r=0.034, lg=0.17):
    """Trois doigts de pied à plat, à souder à la masse."""
    f = []
    for _, s in COTES:
        o = V(m_(b["orteil"], s))
        for k in (-1, 0, 1):
            d = V((0.30 * k + 0.08 * s, 0, -1)).normalized()
            f.append(corde([o + V((0, 0.035, 0.035)), o + d * lg * 0.45 + V((0, -0.002, 0)), V((o.x + d.x * lg, 0.012, o.z + d.z * lg))], [r * 1.05, r * 0.85, r * 0.30], 12))
        f.append(corde([o + V((0, 0.03, 0.0)), V((o.x, 0.018, o.z + lg * 0.50))], [r * 0.9, r * 0.35], 12))
    return f


def griffes(e, longueur=0.07, r=0.010, mat="os"):
    """Griffes dans le prolongement des doigts."""
    for c, s in COTES:
        a, b = V(e.j["main" + c]), V(e.bouts["main" + c])
        axe = (b - a).normalized()
        for k in range(4):
            d = b + V((0, 0, -0.045 + 0.030 * k)) + axe * 0.05
            q, n = A.proche(e.ab, d)
            e.forme(corde([q - axe * 0.02, q + axe * longueur * 0.5 + V((-0.006 * s, 0, -0.012)), q + axe * longueur + V((-0.028 * s, 0, -0.02))], [r, r * 0.75, 0.001], 10, 5),
                    mat, 40, 2, "main" + c, 0.0008, 90, 1)


def crete(e, points, hauteurs, larg=0.018, mat="chitine", poids="corps", arriere=0.6, couche=2, triangles=46):
    """Épines dorsales."""
    for p, h in zip(points, hauteurs):
        q, n = e.sur(V(p) + V((0, 0, 0.5)), (0, 0, -1))
        bout = q + V((0, 0.55, arriere)).normalized() * h
        e.forme(corde([q - n * 0.02, q.lerp(bout, 0.5) + V((0, -0.01, 0.012)), bout], [larg, larg * 0.62, 0.0015], 10, 5, 0.6), mat, triangles, couche, poids, 0.0012, 60, 1)


# --- Espèces -------------------------------------------------------------------------------------

def arpenteur():
    b = {"bassin": (0, 1.12, 0.04), "colonne": (0, 1.24, 0.03), "poitrine": (0, 1.50, -0.02), "cou": (0, 1.72, -0.07), "tete": (0, 1.84, -0.14),
         "sommet": (0, 2.08, -0.18), "epaule": (0.235, 1.64, -0.03), "coude": (0.33, 1.23, 0.06), "poignet": (0.33, 0.86, -0.12), "doigts": (0.33, 0.74, -0.17),
         "hanche": (0.115, 1.10, 0.03), "genou": (0.165, 0.66, -0.15), "cheville": (0.150, 0.27, 0.12), "orteil": (0.155, 0.055, -0.03)}
    e = Etre("arpenteur", bipede(b), C.PARENTS)
    palette(e, "#1a2a30", "#41626a", "#10161c", "#5f7f8c", "#35e6ff", "#7f8f7c", "rayures", "#0c1418", 0.82, 58.0)
    rad = {"bassin": 0.80, "colonne": 0.72, "poitrine": 0.98, "cou": 0.85, "tete": 0.45, "bras": 0.82, "avant": 0.80, "main": 0.95, "cuisse": 0.92, "tibia": 0.72, "pied": 0.62}
    t = V(b["tete"])
    canon_a, canon_b = V(b["coude"]), V(b["poignet"])
    ax = (canon_b - canon_a).normalized()
    f = [e.humain(rad, 0.95, 0.30),
         ellipsoide((0.078, 0.100, 0.130), t + V((0, 0.085, -0.030)), 40, 26), ellipsoide((0.050, 0.055, 0.095), t + V((0, 0.020, -0.115)), 30, 20),
         corde([t + V((0, 0.10, 0.02)), t + V((0, 0.19, 0.13)), t + V((0, 0.23, 0.27)), t + V((0, 0.21, 0.38))], [0.075, 0.066, 0.042, 0.012], 20),
         # Canon organique, à la place de l'avant-bras droit.
         corde([canon_a, canon_a + ax * 0.12, canon_b, canon_b + ax * 0.20], [0.055, 0.082, 0.066, 0.050], 24)]
    f += orteils(b)
    e.sculpter(f, 0.0065, 7, 0.0055, 26, triangles=5200)
    # Tête : yeux en ligne oblique, mandibules.
    for c, s in COTES:
        for k in range(3):
            p, n = e.sur(t + V((s * (0.30), 0.090 + 0.028 * k, -0.115 + 0.030 * k)), (-s, 0, 0), 0.001)
            e.oeil(p, 0.0135 - 0.0022 * k)
        e.forme(corde([t + V((0.035 * s, 0.0, -0.13)), t + V((0.050 * s, -0.045, -0.20)), t + V((0.016 * s, -0.085, -0.225))], [0.017, 0.012, 0.002], 10), "os", 60, 2, "tete", 0.001)
        # Lame de crâne.
        e.veine([t + V((0.05 * s, 0.17, 0.02)), t + V((0.05 * s, 0.21, 0.12)), t + V((0.034 * s, 0.24, 0.25)), t + V((0.01 * s, 0.22, 0.37))], 0.005)
        # Épaulières, cuisses, tibias.
        ep = V(m_(b["epaule"], s))
        for k in range(3):
            e.forme(coque_ovale(ep + V((0.030 * s, 0.040 - 0.055 * k, 0.0)), (0.090 - 0.010 * k, 0.078 - 0.006 * k, 0.105 - 0.010 * k), s, 0.014), "chitine", 130, 3 - k, "bras" + c, 0.003, 26, 1)
        g, ch = V(m_(b["genou"], s)), V(m_(b["cheville"], s))
        ax2 = (ch - g).normalized()
        dv = V((0.2 * s, 0.25, -1)).normalized()
        dv = (dv - ax2 * dv.dot(ax2)).normalized()
        e.plaque([(g - ax2 * 0.05, ax2), (g.lerp(ch, 0.78), -ax2), (g, dv), (V((0.01 * s, 0, 0)), V((s, 0, 0)))], 0.006, 0.012, 1, triangles=130, ilot=g.lerp(ch, 0.4) + dv * 0.1, poids="tibia" + c)
        h_ = V(m_(b["hanche"], s))
        ax2 = (g - h_).normalized()
        dh = V((s, 0.1, -0.35))
        dh = (dh - ax2 * dh.dot(ax2)).normalized()
        e.plaque([(h_.lerp(g, 0.18), ax2), (h_.lerp(g, 0.74), -ax2), (h_ + dh * 0.02, dh), (V((0.236 * s, 0, 0)), V((-s, 0, 0)))], 0.006, 0.012, 1, triangles=130, ilot=h_.lerp(g, 0.45) + dh * 0.05, poids="cuisse" + c)
        e.veine([h_.lerp(g, 0.15) + V((0, 0, -0.2)), h_.lerp(g, 0.5) + V((-0.05 * s, 0, -0.2)), h_.lerp(g, 0.95) + V((-0.06 * s, 0, -0.2))], 0.0042)
        e.veine([V((0.10 * s, 1.60, -0.3)), V((0.12 * s, 1.46, -0.3)), V((0.07 * s, 1.32, -0.3)), V((0.09 * s, 1.18, -0.3))], 0.0052, tronc=True)
        for k in range(3):
            y = 1.44 - 0.055 * k
            e.veine([V((0.12 * s, y, -0.25)), V((0.19 * s, y + 0.02, -0.12)), V((0.20 * s, y + 0.045, 0.02))], 0.0034, tronc=True)
    # Dos en écailles.
    for k in range(5):
        y = 1.18 + k * 0.105
        e.plaque([(V((0, y, 0)), V((0, 1, -0.2)).normalized()), (V((0, y + 0.125, 0)), V((0, -1, 0.2)).normalized()), (V((0, 0, 0.0)), V((0, 0, 1))),
                  (V((0.10 + 0.012 * k, 0, 0)), V((-1, 0, 0))), (V((-0.10 - 0.012 * k, 0, 0)), V((1, 0, 0)))], 0.004 + 0.003 * k, 0.014, 1 + k % 2, triangles=110, ilot=(0, y + 0.06, 0.2))
    crete(e, [(0, y, 0) for y in (1.30, 1.42, 1.54, 1.65)], [0.07, 0.10, 0.12, 0.09], couche=3)
    # Canon : griffes, bobines et gueule.
    bouche = canon_b + ax * 0.20
    for k in range(3):
        a = math.tau * k / 3 + 0.5
        d = A.repere(V((0, 0, 0)), ax)
        o_ = d @ V((math.cos(a), math.sin(a), 0))
        e.forme(corde([canon_b - ax * 0.10 + o_ * 0.062, canon_b + ax * 0.12 + o_ * 0.070, bouche + ax * 0.075 + o_ * 0.026], [0.018, 0.017, 0.003], 10), "chitine", 80, 2, "avantD", 0.0015)
    e.relief(ellipsoide((0.040, 0.040, 0.040), bouche, 20, 14), "lueur", 0)
    for k in range(4):
        p = canon_a.lerp(canon_b, 0.30 + 0.22 * k)
        m = A.repere(p, ax)
        r = 0.079 if k < 2 else 0.068
        pts = [m @ V((math.cos(a) * r, math.sin(a) * r, 0)) for a in [math.tau * i / 20 for i in range(21)]]
        e.veine(pts, 0.0050)
    # Main gauche griffue seulement (la droite est le canon).
    griffes(e, 0.075)
    return e


def coque_ovale(c, r, s, ep):
    """Demi-coquille d'épaule ouverte vers le bas et l'intérieur."""
    c, seg, rg = V(c), 26, 10
    ext, inn = [], []
    for k in range(rg + 1):
        l = math.radians(-8 + 96 * k / rg)
        for i in range(seg):
            a = math.tau * i / seg
            d = V((math.cos(l) * math.cos(a), math.sin(l), math.cos(l) * math.sin(a)))
            d = V((d.x * 0.93 + 0.30 * s * d.y, d.y * 0.95 - 0.30 * s * d.x, d.z))
            ext.append(c + V((d.x * r[0], d.y * r[1], d.z * r[2])))
            inn.append(c + V((d.x * (r[0] - ep), d.y * (r[1] - ep), d.z * (r[2] - ep))))
    n = len(ext)
    f = []
    for k in range(rg):
        for i in range(seg):
            j = (i + 1) % seg
            f.append((k * seg + i, (k + 1) * seg + i, (k + 1) * seg + j, k * seg + j))
            f.append((n + k * seg + j, n + (k + 1) * seg + j, n + (k + 1) * seg + i, n + k * seg + i))
    for i in range(seg):
        j = (i + 1) % seg
        f.append((i, j, n + j, n + i))
    f.append(tuple(rg * seg + i for i in range(seg)))
    f.append(tuple(n + rg * seg + i for i in reversed(range(seg))))
    return ext + inn, f


def ravisseur():
    b = {"bassin": (0, 1.02, 0.08), "colonne": (0, 1.13, 0.07), "poitrine": (0, 1.36, -0.02), "cou": (0, 1.58, -0.16), "tete": (0, 1.65, -0.28),
         "sommet": (0, 1.80, -0.42), "epaule": (0.30, 1.53, -0.10), "coude": (0.47, 1.12, 0.03), "poignet": (0.44, 0.74, -0.18), "doigts": (0.43, 0.63, -0.25),
         "hanche": (0.14, 1.00, 0.06), "genou": (0.215, 0.58, -0.16), "cheville": (0.185, 0.24, 0.14), "orteil": (0.195, 0.055, -0.02)}
    e = Etre("ravisseur", bipede(b), C.PARENTS)
    palette(e, "#2a1318", "#6a2c34", "#140b11", "#8c5a6c", "#ff3fa8", "#9a6458", "rayures", "#120709", 0.85, 50.0)
    rad = {"bassin": 0.95, "colonne": 0.95, "poitrine": 1.30, "cou": 1.35, "tete": 0.45, "bras": 1.40, "avant": 1.45, "main": 1.35, "cuisse": 1.25, "tibia": 0.95, "pied": 0.8}
    t = V(b["tete"])
    av = (V(b["sommet"]) - t).normalized()
    f = [e.humain(rad, 1.0, 0.35), ellipsoide((0.085, 0.075, 0.130), t + V((0, 0.045, -0.03)), 36, 24),
         corde([t + V((0, 0.05, 0.06)), t + V((0, 0.115, 0.16)), t + V((0, 0.10, 0.27))], [0.085, 0.072, 0.02], 20), ellipsoide((0.055, 0.050, 0.085), t + V((0, 0.010, -0.115)), 30, 20)]
    for c, s in COTES:
        f.append(ellipsoide((0.175, 0.075, 0.120), m_((0.150, 1.540, 0.010), s), 26, 18))  # trapèzes
    f += orteils(b, 0.042, 0.20)
    e.sculpter(f, 0.007, 7, 0.0075, 22, triangles=5400)
    for c, s in COTES:
        # Mandibules en croix.
        for dy, lg in ((0.030, 0.13), (-0.030, 0.16)):
            e.forme(corde([t + V((0.050 * s, 0.02 + dy, -0.12)), t + V((0.095 * s, 0.01 + dy * 1.9, -0.12 - lg * 0.55)), t + V((0.022 * s, -0.005 + dy * 1.3, -0.13 - lg))], [0.022, 0.016, 0.002], 12), "os", 80, 2, "tete", 0.0015)
        for k in range(4):
            p, n = e.sur(t + V((0.3 * s, 0.055 + 0.018 * (k % 2), -0.105 + 0.032 * k)), (-s, 0, 0), 0.001)
            e.oeil(p, 0.0105 - 0.001 * k)
        # Grande lame d'avant-bras.
        co, po = V(m_(b["coude"], s)), V(m_(b["poignet"], s))
        ax = (po - co).normalized()
        ext = V((0.55 * s, 0, 0.45))
        base = co.lerp(po, 0.12) + ext * 0.045
        pts = [base, co.lerp(po, 0.62) + ext * 0.085, po + ax * 0.10 + ext * 0.085, po + ax * 0.36 + V((0.0, 0.02, -0.06))]
        e.forme(lame(pts, [0.055, 0.070, 0.052, 0.004], V((0.75 * -s, 0, 0.9))), "os", 170, 2, "avant" + c, 0.0018, 34)
        e.forme(corde([co + V((0.01 * s, 0.02, 0.02)), co + V((0.05 * s, 0.07, 0.10)), co + V((0.06 * s, 0.15, 0.19))], [0.030, 0.020, 0.002], 12), "chitine", 60, 2, "avant" + c)
        ep = V(m_(b["epaule"], s))
        for k in range(3):
            e.forme(coque_ovale(ep + V((0.045 * s, 0.050 - 0.070 * k, 0.0)), (0.125 - 0.012 * k, 0.105 - 0.01 * k, 0.140 - 0.014 * k), s, 0.018), "chitine", 140, 3 - k, "bras" + c, 0.005, 20, 1)
        g, ch, h_ = V(m_(b["genou"], s)), V(m_(b["cheville"], s)), V(m_(b["hanche"], s))
        ax2 = (ch - g).normalized()
        dv = V((0.3 * s, 0.25, -1)).normalized()
        dv = (dv - ax2 * dv.dot(ax2)).normalized()
        e.plaque([(g - ax2 * 0.06, ax2), (g.lerp(ch, 0.80), -ax2), (g, dv), (V((0.02 * s, 0, 0)), V((s, 0, 0)))], 0.008, 0.014, 1, triangles=130, ilot=g.lerp(ch, 0.4) + dv * 0.1, poids="tibia" + c)
        ax2 = (g - h_).normalized()
        dh = V((s, 0.1, -0.5))
        dh = (dh - ax2 * dh.dot(ax2)).normalized()
        e.plaque([(h_.lerp(g, 0.15), ax2), (h_.lerp(g, 0.76), -ax2), (h_ + dh * 0.03, dh)], 0.008, 0.014, 1, triangles=140, ilot=h_.lerp(g, 0.45) + dh * 0.07, poids="cuisse" + c)
        # Lueurs : flancs et gorge.
        for k in range(4):
            y = 1.45 - 0.075 * k
            e.veine([V((0.05 * s, y - 0.03, -0.4)), V((0.13 * s, y, -0.35)), V((0.24 * s, y + 0.03, -0.12))], 0.0052, tronc=True)
        e.veine([ep + V((0.1 * s, -0.10, -0.2)), ep.lerp(V(m_(b["coude"], s)), 0.6) + V((0.05 * s, 0, -0.2)), co + V((0, -0.03, -0.2)), co.lerp(po, 0.5) + V((0, 0, -0.2))], 0.0055)
    for k in range(5):
        y = 1.08 + k * 0.105
        e.plaque([(V((0, y, 0)), V((0, 1, -0.3)).normalized()), (V((0, y + 0.135, 0)), V((0, -1, 0.3)).normalized()), (V((0, 0, 0.02)), V((0, 0, 1))),
                  (V((0.12 + 0.02 * k, 0, 0)), V((-1, 0, 0))), (V((-0.12 - 0.02 * k, 0, 0)), V((1, 0, 0)))], 0.006 + 0.003 * k, 0.018, 1 + k % 2, triangles=120, ilot=(0, y + 0.06, 0.25))
    crete(e, [(0, y, 0) for y in (1.14, 1.26, 1.38, 1.50, 1.60)], [0.10, 0.15, 0.19, 0.20, 0.15], 0.026, couche=3)
    crete(e, [(x, 1.52, 0) for x in (0.13, -0.13)], [0.13, 0.13], 0.02, couche=3)
    griffes(e, 0.12, 0.014)
    return e


def lame(points, largeurs, travers):
    """Lame courbe à section en losange."""
    c = courbe(points, 8)
    la = rayons(largeurs, len(c))
    t = V(travers).normalized()
    an = []
    for i, (p, l) in enumerate(zip(c, la)):
        u = (c[min(i + 1, len(c) - 1)] - c[max(i - 1, 0)]).normalized()
        d = (t - u * t.dot(u)).normalized()
        n = u.cross(d)
        an.append([p + d * l, p + d * l * 0.35 + n * l * 0.20, p - d * l * 0.55 + n * l * 0.24, p - d * l * 0.75, p - d * l * 0.55 - n * l * 0.24, p + d * l * 0.35 - n * l * 0.20])
    return orienter(loft(an))


def carapace():
    b = {"bassin": (0, 0.92, 0.06), "colonne": (0, 1.03, 0.06), "poitrine": (0, 1.28, 0.0), "cou": (0, 1.52, -0.17), "tete": (0, 1.57, -0.28),
         "sommet": (0, 1.72, -0.40), "epaule": (0.39, 1.48, -0.05), "coude": (0.56, 1.03, 0.02), "poignet": (0.53, 0.64, -0.14), "doigts": (0.52, 0.52, -0.18),
         "hanche": (0.19, 0.90, 0.05), "genou": (0.265, 0.50, -0.09), "cheville": (0.255, 0.11, 0.05), "orteil": (0.27, 0.035, -0.12)}
    e = Etre("carapace", bipede(b), C.PARENTS)
    palette(e, "#1c1c26", "#45465a", "#151320", "#8a80a0", "#7a5cff", "#6a6058", "reseau", "#7c7668", 0.55, 40.0)
    rad = {"bassin": 1.55, "colonne": 1.55, "poitrine": 1.85, "cou": 1.8, "tete": 0.5, "bras": 1.95, "avant": 2.10, "main": 2.0, "cuisse": 1.75, "tibia": 1.75, "pied": 1.55}
    t = V(b["tete"])
    f = [e.humain(rad, 1.0, 0.65, doigts=0.9), ellipsoide((0.095, 0.085, 0.120), t + V((0, 0.03, -0.02)), 36, 24), ellipsoide((0.30, 0.24, 0.24), (0, 1.40, 0.10), 40, 26),
         ellipsoide((0.34, 0.27, 0.25), (0, 1.53, 0.11), 40, 26)]
    e.sculpter(f, 0.009, 7, 0.008, 18, triangles=5200)
    # Grande coque dorsale en quatre segments.
    for k in range(5):
        y = 1.68 - k * 0.165
        r = (0.47 - 0.030 * abs(k - 1), 0.17, 0.33 - 0.03 * abs(k - 1.5))
        e.forme(segment_dorsal((0, y - 0.02, 0.09 - 0.010 * k), (r[0], 0.23, r[2]) if k == 0 else r, 0.032, k == 0), "chitine", 260, 1 + (k % 2), "poitrine" if k < 3 else "colonne", 0.010, 9, 1)
        pts = [V((r[0] * 0.92 * math.sin(a), y - 0.115, 0.09 + r[2] * 0.92 * math.cos(a))) for a in [math.radians(-80 + 160 * i / 14) for i in range(15)]]
        e.relief(tube(pts, 0.011, 8), "lueur", 1 + (k % 2))
    # Casque osseux.
    e.forme(ellipsoide((0.115, 0.070, 0.135), t + V((0, 0.075, 0.0)), 34, 22, bas=-0.2), "chitine", 160, 2, "tete", 0.004, 26, 1)
    for c, s in COTES:
        e.oeil(t + V((0.040 * s, 0.012, -0.135)), 0.0155)
        e.oeil(t + V((0.074 * s, 0.022, -0.108)), 0.0105)
        e.forme(corde([t + V((0.045 * s, -0.03, -0.10)), t + V((0.075 * s, -0.065, -0.17)), t + V((0.02 * s, -0.09, -0.19))], [0.026, 0.018, 0.003], 12), "os", 70, 2, "tete", 0.0015)
        ep = V(m_(b["epaule"], s))
        for k in range(3):
            e.forme(coque_ovale(ep + V((0.055 * s, 0.06 - 0.095 * k, 0.0)), (0.185 - 0.014 * k, 0.150 - 0.012 * k, 0.200 - 0.016 * k), s, 0.028), "chitine", 170, 3 - k, "bras" + c, 0.009, 12, 1)
        crocs = [ep + V((0.16 * s, 0.13, z)) for z in (-0.09, 0.02, 0.12)]
        for q in crocs:
            e.forme(corde([q - V((0.05 * s, 0.05, 0)), q + V((0.02 * s, 0.03, 0)), q + V((0.05 * s, 0.13, 0.03))], [0.036, 0.024, 0.003], 12), "os", 60, 4 if False else 3, "bras" + c, 0.002)
        for h_, bas, os_, d, t0, t1, ec in (("coude", "poignet", "avant", V((s, 0.2, -0.3)), 0.12, 0.95, 0.012), ("hanche", "genou", "cuisse", V((s, 0.1, -0.6)), 0.25, 0.85, 0.012),
                                            ("genou", "cheville", "tibia", V((0.25 * s, 0.1, -1)), -0.05, 0.85, 0.012)):
            a, z = V(m_(b[h_], s)), V(m_(b[bas], s))
            ax = (z - a).normalized()
            dv = (d - ax * d.dot(ax)).normalized()
            for k in range(2):
                u0 = t0 + (t1 - t0) * k * 0.48
                e.plaque([(a.lerp(z, u0), ax), (a.lerp(z, u0 + (t1 - t0) * 0.56), -ax), (a - dv * 0.01, dv)] + ([(V((0.03 * s, 0, 0)), V((s, 0, 0)))] if os_ != "avant" else []),
                         ec + 0.010 * (1 - k), 0.024, 2 - k, triangles=150, ilot=a.lerp(z, u0 + 0.2) + dv * 0.2, poids=os_ + c, stries=0.006, freq=12)
        e.veine([V((0.06 * s, 1.44, -0.6)), V((0.16 * s, 1.36, -0.6)), V((0.11 * s, 1.20, -0.6)), V((0.15 * s, 1.05, -0.6))], 0.009, tronc=True)
        e.veine([ep.lerp(V(m_(b["coude"], s)), 0.62) + V((0.10 * s, 0, -0.2)), V(m_(b["coude"], s)) + V((0.03 * s, 0.05, -0.3)), V(m_(b["coude"], s)) + V((-0.03 * s, -0.12, -0.3))], 0.008)
    e.nodules([V((0, y, -0.6)) for y in (1.40, 1.30, 1.21, 1.13)], 0.024)
    return e


def segment_dorsal(c, r, ep, ferme=False):
    """Arc de carapace, recouvrant le dos et les flancs."""
    c = V(c)
    an = []
    for k in range(9):
        l = math.radians(-52 + (138 if ferme else 118) * k / 8)
        ligne = []
        for i in range(31):
            a = math.radians(-(80 if ferme else 104) + (160 if ferme else 208) * i / 30)
            bosse = 1 + 0.045 * math.cos(a * 6) * math.cos(l)
            h = math.cos(l) ** 0.6 if ferme and l > 0 else math.cos(l * 0.55)
            d = V((math.sin(a) * h, math.sin(l), math.cos(a) * h))
            ligne.append(c + V((d.x * r[0] * bosse, d.y * r[1], d.z * r[2] * bosse)))
        an.append(ligne)
    s = [p for l in an for p in l]
    n = len(s)
    s += [c + (p - c) * (1 - ep / max((p - c).length, 0.05)) for p in s]
    f = []
    for k in range(8):
        for i in range(30):
            q = (k * 31 + i, (k + 1) * 31 + i, (k + 1) * 31 + i + 1, k * 31 + i + 1)
            f += [q, tuple(n + x for x in reversed(q))]
    bord = [i for i in range(31)] + [k * 31 + 30 for k in range(1, 9)] + [8 * 31 + i for i in range(29, -1, -1)] + [k * 31 for k in range(7, 0, -1)]
    for i in range(len(bord)):
        a, b_ = bord[i], bord[(i + 1) % len(bord)]
        f.append((a, b_, n + b_, n + a))
    return orienter((s, f))


def eclats(e, centre, rayon, nombre, taille, poids, incline=0.0, couche=2, graine=0, mat="chitine"):
    """Éclats géométriques en lévitation : un anneau impossible."""
    for k in range(nombre):
        a = math.tau * k / nombre + graine
        d = V((math.sin(a), math.cos(a) * math.cos(incline), math.cos(a) * math.sin(incline)))
        p = V(centre) + d * rayon
        h = taille * (1.0 + 0.5 * math.sin(k * 2.4 + graine))
        tg = V((math.cos(a), -math.sin(a) * math.cos(incline), -math.sin(a) * math.sin(incline)))
        n = d.cross(tg)
        s = [p + d * h, p + tg * h * 0.30, p + n * h * 0.16, p - tg * h * 0.30, p - n * h * 0.16, p - d * h * 0.55]
        f = [(0, 1, 2), (0, 2, 3), (0, 3, 4), (0, 4, 1), (5, 2, 1), (5, 3, 2), (5, 4, 3), (5, 1, 4)]
        fo = orienter((s, f))
        o = A.objet("e", *fo)
        A.mod(o, "BEVEL", width=0.003, segments=2)
        A.appliquer(o)
        e.o.piece(o, A.objet("el", *fo, lisse=False) if "lisse" in A.objet.__code__.co_varnames else A.objet("el", *fo), e.mat[mat], poids, couche)
        e.relief(tube([p - d * h * 0.40 + n * h * 0.12, p + n * h * 0.155, p + d * h * 0.80 + n * h * 0.02], 0.0035, 6), "lueur", couche)


def echo():
    b = {"bassin": (0, 1.30, 0.02), "colonne": (0, 1.42, 0.02), "poitrine": (0, 1.70, 0.0), "cou": (0, 1.94, -0.02), "tete": (0, 2.10, -0.05),
         "sommet": (0, 2.36, -0.06), "epaule": (0.175, 1.86, 0.0), "coude": (0.255, 1.42, 0.05), "poignet": (0.265, 0.98, -0.06), "doigts": (0.265, 0.84, -0.09),
         "hanche": (0.085, 1.28, 0.02), "genou": (0.105, 0.70, -0.05), "cheville": (0.10, 0.13, 0.04), "orteil": (0.105, 0.035, -0.10)}
    e = Etre("echo", bipede(b), C.PARENTS)
    palette(e, "#3a3148", "#8f83a2", "#191426", "#9d8ac0", "#b46bff", "#b7a8b4", "marbre", "#2a1d3e", 0.70, 78.0)
    rad = {"bassin": 0.62, "colonne": 0.58, "poitrine": 0.72, "cou": 0.62, "tete": 0.40, "bras": 0.58, "avant": 0.60, "main": 0.90, "cuisse": 0.62, "tibia": 0.58, "pied": 0.75}
    t = V(b["tete"])

    def crane(q):
        q = q.copy()
        k = max(0.0, -q.y / 0.17)
        q.x *= 1 - 0.45 * k
        q.z -= 0.02 * k
        return q
    f = [e.humain(rad, 0.75, 0.20, 0.6), ellipsoide((0.078, 0.170, 0.095), t + V((0, 0.135, -0.02)), 40, 30, crane),
         corde([t + V((0, 0.20, 0.03)), t + V((0, 0.29, 0.12)), t + V((0, 0.33, 0.23))], [0.070, 0.052, 0.012], 20)]
    e.sculpter(f, 0.006, 8, 0.0042, 30, triangles=5000)
    # Visage lisse fendu d'une ligne de lumière.
    e.veine([t + V((0, 0.285, -0.3)), t + V((0, 0.20, -0.3)), t + V((0, 0.10, -0.3)), t + V((0, 0.03, -0.3))], 0.0060)
    for c, s in COTES:
        e.veine([t + V((0.012 * s, 0.165, -0.3)), t + V((0.040 * s, 0.185, -0.3)), t + V((0.062 * s, 0.215, -0.2))], 0.0062)
        # Couronne de lames.
        for k in range(3):
            a = 0.55 + 0.42 * k
            base = t + V((0.045 * s, 0.17 + 0.02 * k, 0.035))
            bout = t + V((s * math.sin(a) * 0.30, 0.20 + math.cos(a) * 0.36, 0.17))
            e.forme(lame([base, base.lerp(bout, 0.5) + V((0.035 * s, 0, 0.02)), bout], [0.024, 0.030, 0.003], V((0.6 * s, 0.1, 1))), "chitine", 70, 2, "tete", 0.0012, 40, 1)
            e.relief(tube([base.lerp(bout, 0.15) + V((0.01 * s, 0, -0.008)), base.lerp(bout, 0.5) + V((0.035 * s, 0, 0.010)), bout], [0.0035, 0.0035, 0.001], 6), "lueur", 2)
        ep = V(m_(b["epaule"], s))
        e.forme(lame([ep + V((-0.03 * s, 0.02, 0.02)), ep + V((0.08 * s, 0.10, 0.03)), ep + V((0.20 * s, 0.27, 0.08))], [0.050, 0.044, 0.003], V((0.2 * s, 0, 1))), "chitine", 90, 2, "poitrine", 0.002, 30, 1)
        e.veine([ep.lerp(V(m_(b["coude"], s)), 0.35) + V((0.08 * s, 0, -0.1)), ep.lerp(V(m_(b["coude"], s)), 0.7) + V((0, 0, -0.2)), V(m_(b["coude"], s)).lerp(V(m_(b["poignet"], s)), 0.4) + V((0, 0, -0.2)),
                 V(m_(b["poignet"], s)) + V((0, 0.03, -0.2))], 0.0036)
        e.veine([V((0.08 * s, 1.84, -0.3)), V((0.05 * s, 1.72, -0.3)), V((0.07 * s, 1.55, -0.3)), V((0.03 * s, 1.38, -0.3))], 0.0045, tronc=True)
        # Voiles de chair tombant des hanches.
        for z, lg, x0 in ((-0.055, 0.95, 0.055), (0.075, 1.05, 0.06), (0.01, 0.80, 0.105)):
            e.forme(voile(V((x0 * s, 1.34, z)), 0.085, lg, V((0.35 * s, 0, 1 if z > 0 else -1)) if abs(z) > 0.03 else V((s, 0, 0.1))), "peau", 260, 1, lambda p: poids_voile(e, p), 0.0012, 30, 1)
    q, n = e.sur((0, 1.76, -0.6), (0, 0, 1), -0.004)
    e.relief(ellipsoide((0.020, 0.030, 0.014), q, 20, 14), "lueur", 0)
    eclats(e, t + V((0, 0.17, 0.05)), 0.33, 9, 0.055, "tete", 0.25)
    griffes(e, 0.08, 0.007, "chitine")
    return e


def poids_voile(e, p):
    w = np.zeros(len(e.noms))
    t = max(0.0, min(1.0, (1.30 - p.y) / 0.6))
    c = "D" if p.x > 0 else "G"
    w[e.noms.index("bassin")] = 1 - 0.7 * t
    w[e.noms.index("cuisse" + c)] = 0.7 * t
    return w


def voile(haut, larg, longueur, dehors, n=16, m=11):
    """Lambeau de chair fin, plissé et effrangé."""
    d = V(dehors).normalized()
    x = V((0, 1, 0)).cross(d).normalized()
    s = []
    for cote in (0.5, -0.5):
        for k in range(n + 1):
            t = k / n
            for i in range(m):
                u = i / (m - 1) * 2 - 1
                l = larg * (1 + 0.25 * math.sin(t * 2.4)) * (1 - 0.72 * max(0.0, t - 0.55) / 0.45)
                y = -longueur * t * (1 - 0.10 * abs(u) + 0.07 * math.sin(i * 2.3))
                bombe = 0.10 * t * (1 - 0.3 * t) + 0.013 * math.sin(u * 9 + t * 5) * (0.3 + t)
                s.append(V(haut) + x * u * l + V((0, y, 0)) + d * (bombe + cote * 0.014 * (1 - 0.5 * t)))
    f = []
    N = (n + 1) * m
    for k in range(n):
        for i in range(m - 1):
            q = (k * m + i, k * m + i + 1, (k + 1) * m + i + 1, (k + 1) * m + i)
            f += [q, tuple(N + a for a in reversed(q))]
    bord = [i for i in range(m)] + [k * m + m - 1 for k in range(1, n + 1)] + [n * m + i for i in range(m - 2, -1, -1)] + [k * m for k in range(n - 1, 0, -1)]
    for i in range(len(bord)):
        a, b_ = bord[i], bord[(i + 1) % len(bord)]
        f.append((b_, a, N + a, N + b_))
    return orienter((s, f))


def tentacules(e_os, parents, nombre, base, r0, y0, y1, evase, parent, segments=5):
    """Ajoute des os de tentacules ; renvoie leurs chemins."""
    chemins = []
    for a in range(nombre):
        an = math.tau * (a + 0.5) / nombre
        pts = []
        for k in range(segments + 1):
            t = k / segments
            r = r0 + evase * math.sin(t * math.pi * 0.85)
            pts.append(V((math.sin(an) * r, y0 + (y1 - y0) * t + 0.05 * math.sin(a * 2.1) * t, math.cos(an) * r * 0.9 + 0.10 * t)) + V(base))
        for k in range(segments):
            n = "t%d_%d" % (a, k)
            e_os[n] = (pts[k], pts[k + 1])
            parents[n] = "t%d_%d" % (a, k - 1) if k else parent
        chemins.append(pts)
    return chemins


def sondeur():
    os_ = {"poitrine": ((0, 1.40, 0), (0, 1.75, 0))}
    par = {}
    ch = tentacules(os_, par, 7, (0, 0, 0.02), 0.10, 1.36, 0.35, 0.10, "poitrine")
    e = Etre("sondeur", os_, par, {"poitrine": 2.6})
    palette(e, "#14302f", "#3f7a68", "#101c1f", "#6f9c94", "#3dffd2", "#7c8f6a", "ocelles", "#b08a4a", 0.70, 66.0)
    f = [ellipsoide((0.215, 0.150, 0.235), (0, 1.53, 0.0), 44, 28), ellipsoide((0.135, 0.120, 0.120), (0, 1.47, -0.15), 34, 22), ellipsoide((0.12, 0.13, 0.12), (0, 1.40, 0.05), 30, 20)]
    for i, pts in enumerate(ch):
        f.append(corde(pts, [0.040, 0.030, 0.020, 0.005] if i % 2 else [0.030, 0.021, 0.013, 0.004], 14))
    e.sculpter(f, 0.006, 6, 0.006, 24, triangles=4200)
    # Coque supérieure en quatre écailles.
    for k in range(4):
        z = -0.13 + 0.105 * k
        r = (0.235 - 0.018 * abs(k - 1), 0.175 - 0.012 * abs(k - 1), 0.125)
        e.forme(ellipsoide(r, (0, 1.545, z + 0.02), 36, 22, bas=0.05), "chitine", 170, 1 + k % 2, "poitrine", 0.006, 16, 1)
        e.relief(tube([V((r[0] * 0.98 * math.sin(a), 1.55 + r[1] * 0.98 * math.cos(a), z + 0.075)) for a in [math.radians(-82 + 164 * i / 16) for i in range(17)]], 0.0055, 8), "lueur", 1 + k % 2)
    # Grand œil annelé.
    e.forme(tore(0.088, 0.026, (0, 1.475, -0.252), 40, 14, (math.pi / 2, 0, 0)), "chitine", 200, 2, "poitrine", 0.003, 40, 1)
    e.forme(tore(0.056, 0.011, (0, 1.475, -0.270), 34, 10, (math.pi / 2, 0, 0)), "os", 110, 3, "poitrine", 0.001, 60, 1)
    q = A.objet("oeil", *ellipsoide((0.050, 0.050, 0.030), (0, 1.475, -0.258), 32, 20))
    e.o.piece(q, A.objet("ol", *ellipsoide((0.050, 0.050, 0.030), (0, 1.475, -0.258), 14, 8)), e.mat["lueur"], "poitrine", 3)
    for c, s in COTES:
        for k in range(3):
            e.oeil((s * (0.098 + 0.026 * k), 1.545 + 0.018 * k, -0.232 + 0.040 * k), 0.013 - 0.002 * k, "poitrine", 3)
        # Nageoires.
        e.forme(lame([V((0.17 * s, 1.52, 0.02)), V((0.33 * s, 1.60, 0.06)), V((0.50 * s, 1.56, 0.20))], [0.085, 0.070, 0.005], V((0, -0.1, 1))), "peau", 110, 1, "poitrine", 0.003, 26, 1)
        e.forme(lame([V((0.14 * s, 1.46, 0.12)), V((0.24 * s, 1.44, 0.24)), V((0.30 * s, 1.36, 0.38))], [0.055, 0.045, 0.004], V((0, -0.3, 1))), "peau", 90, 1, "poitrine", 0.003, 26, 1)
    for pts in ch:
        for k in range(5):
            p = courbe(pts, 5)[4 + k * 4]
            e.nodules([p + V((0, 0, -0.05))], 0.0095 - 0.001 * k)
        e.nodules([pts[-1]], 0.013)
    return e


def choeur():
    os_ = {"bassin": ((0, 0.90, 0.02), (0, 1.15, 0.0)), "poitrine": ((0, 1.15, 0), (0, 1.55, -0.02))}
    par = {"poitrine": "bassin"}
    tetes = [((0.0, 1.62, -0.05), (0.0, 1.86, -0.12), (0.0, 2.14, -0.13)), ((0.10, 1.56, -0.02), (0.27, 1.74, -0.05), (0.33, 2.00, -0.07)),
             ((-0.10, 1.56, -0.02), (-0.27, 1.70, -0.03), (-0.34, 1.94, -0.05))]
    for i, (a, c, z) in enumerate(tetes):
        os_["cou%d" % (i + 1)] = (a, c)
        os_["tete%d" % (i + 1)] = (c, z)
        par["cou%d" % (i + 1)] = "poitrine"
        par["tete%d" % (i + 1)] = "cou%d" % (i + 1)
    ch = tentacules(os_, par, 6, (0, 0, 0.03), 0.09, 0.92, 0.12, 0.09, "bassin")
    e = Etre("choeur", os_, par, {"bassin": 1.5, "poitrine": 1.8})
    palette(e, "#3a3d4e", "#8a8d9e", "#171926", "#c7cbe0", "#9fc4ff", "#d0c8c0", "reseau", "#4c4766", 0.60, 82.0)
    f = [corde([(0, 0.88, 0.03), (0, 1.10, 0.01), (0, 1.36, 0.0), (0, 1.54, -0.02), (0, 1.66, -0.03)], [0.10, 0.115, 0.155, 0.135, 0.05], 30, 8, 0.85)]
    for (a, c, z) in tetes:
        f.append(corde([V((a[0] * 0.5, a[1] - 0.12, a[2] + 0.02)), a, c], [0.070, 0.044, 0.038], 18))

        def ovale(q):
            q = q.copy()
            k = max(0.0, -q.y / 0.15)
            q.x *= 1 - 0.42 * k
            q.z *= 1 - 0.20 * k
            return q
        cz = V(c)
        f.append(ellipsoide((0.082, 0.145, 0.098), cz + V((0, 0.115, -0.015)), 36, 28, ovale))
        f.append(corde([cz + V((0, 0.19, 0.04)), cz + V((0, 0.24, 0.12)), cz + V((0, 0.22, 0.22))], [0.060, 0.044, 0.010], 16))
    for i, pts in enumerate(ch):
        f.append(corde(pts, [0.050, 0.036, 0.022, 0.004], 14))
    e.sculpter(f, 0.0065, 7, 0.0052, 26, triangles=5600)
    for i, (a, c, z) in enumerate(tetes):
        n = "tete%d" % (i + 1)
        cz = V(c)
        # Bouche qui chante, yeux en fentes.
        bo, nn = e.sur(cz + V((0, 0.030, -0.5)), (0, 0, 1), 0.0)
        e.forme(tore(0.0245, 0.0080, bo, 26, 10, (math.pi / 2, 0, 0)), "peau", 70, 2, n, 0.0012, 60, 1)
        q = ellipsoide((0.0195, 0.027, 0.010), bo, 20, 14)
        e.o.piece(A.objet("b", *q), A.objet("bl", *ellipsoide((0.0195, 0.027, 0.010), bo, 9, 6)), e.mat["lueur"], n, 2)
        for s in (1, -1):
            for k in range(2):
                p, nn = e.sur(cz + V((0.031 * s, 0.105 + 0.048 * k, -0.4)), (0, 0, 1), -0.004)
                g_ = 1 - 0.30 * k
                # Orbite creuse et fente de lumière.
                e.o.piece(A.objet("c", *ellipsoide((0.021 * g_, 0.0135 * g_, 0.010), p, 22, 14, rot=(0, 0, 0.45 * s))), A.objet("cl", *ellipsoide((0.021 * g_, 0.0135 * g_, 0.010), p, 9, 6, rot=(0, 0, 0.45 * s))),
                          e.mat["chitine"], n, 2)
                e.relief(corde([p + nn * 0.0092 + V((-0.013 * s * g_, -0.006, 0)), p + nn * 0.0105, p + nn * 0.0092 + V((0.013 * s * g_, 0.006, 0))], [0.001, 0.0042 * g_, 0.001], 8), "lueur", 2)
            e.forme(lame([cz + V((0.055 * s, 0.17, 0.0)), cz + V((0.115 * s, 0.25, 0.04)), cz + V((0.11 * s, 0.37, 0.10))], [0.026, 0.024, 0.002], V((0.4 * s, 0, 1))), "chitine", 60, 2, n, 0.001, 40, 1)
        e.veine([cz + V((0, -0.01, -0.2)), V(a) + V((0, 0.03, -0.2)), V((a[0] * 0.6, 1.48, -0.3))], 0.0048)
    # Côtes ouvertes sur une lueur.
    for s in (1, -1):
        for k in range(5):
            y = 1.52 - 0.065 * k
            ch_ = [e.sur(q, V((0, q.y, 0)) - q, 0.006 + 0.012 * (i_ == 1))[0] for i_, q in enumerate((V((0.30 * s, y + 0.03, 0.30)), V((0.40 * s, y + 0.01, 0.0)), V((0.28 * s, y - 0.03, -0.30)), V((0.045 * s, y - 0.045, -0.40))))]
            e.forme(corde(ch_, [0.013, 0.015, 0.012, 0.003], 10), "os", 70, 2, "poitrine", 0.0012, 60, 1)
        for z, x0, lg in ((-0.07, 0.07, 0.72), (0.08, 0.08, 0.80), (0.0, 0.13, 0.62)):
            e.forme(voile(V((x0 * s, 1.16, z)), 0.095, lg, V((0.4 * s, 0, 1 if z > 0 else -1)) if abs(z) > 0.03 else V((s, 0, 0.1))), "peau", 240, 1, "bassin", 0.0012, 30, 1)
    e.nodules([V((0, y, -0.4)) for y in (1.42, 1.34, 1.26)], 0.026)
    return e


def architecte():
    b = {"bassin": (0, 1.32, 0.04), "colonne": (0, 1.46, 0.03), "poitrine": (0, 1.78, 0.0), "cou": (0, 2.10, -0.04), "tete": (0, 2.28, -0.09),
         "sommet": (0, 2.62, -0.10), "epaule": (0.33, 1.99, -0.01), "coude": (0.52, 1.48, 0.08), "poignet": (0.50, 0.98, -0.10), "doigts": (0.50, 0.80, -0.15)}
    os_ = {"bassin": (b["bassin"], b["colonne"]), "colonne": (b["colonne"], b["poitrine"]), "poitrine": (b["poitrine"], b["cou"]), "cou": (b["cou"], b["tete"]), "tete": (b["tete"], b["sommet"])}
    par = {"colonne": "bassin", "poitrine": "colonne", "cou": "poitrine", "tete": "cou"}
    for c, s in COTES:
        os_["bras" + c] = (m_(b["epaule"], s), m_(b["coude"], s))
        os_["avant" + c] = (m_(b["coude"], s), m_(b["poignet"], s))
        os_["main" + c] = (m_(b["poignet"], s), m_(b["doigts"], s))
        par.update({"bras" + c: "poitrine", "avant" + c: "bras" + c, "main" + c: "avant" + c})
    ch = tentacules(os_, par, 8, (0, 0, 0.06), 0.13, 1.30, 0.10, 0.20, "bassin")
    e = Etre("architecte", os_, par, {"poitrine": 1.5, "bassin": 1.3})
    palette(e, "#22122c", "#5e3a72", "#150a1d", "#b08a58", "#d24dff", "#8a6684", "reseau", "#1c0c26", 0.62, 64.0)
    # Jambes humaines écrasées dans le bassin, le bas du corps est fait de tentacules.
    for c, s in COTES:
        h_ = V((0.10 * s, 1.30, 0.04))
        for n, a, z in (("cuisse", h_, h_ - V((0, 0.10, 0))), ("tibia", h_ - V((0, 0.10, 0)), h_ - V((0, 0.15, 0))), ("pied", h_ - V((0, 0.15, 0)), h_ - V((0, 0.17, 0.02)))):
            e.j[n + c], e.bouts[n + c] = np.array(a), np.array(z)
    rad = {"bassin": 1.05, "colonne": 0.95, "poitrine": 1.38, "cou": 1.1, "tete": 0.55, "bras": 1.10, "avant": 1.10, "main": 1.45, "cuisse": 0.8, "tibia": 0.4, "pied": 0.2}
    corps_ = e.humain(rad, 0.95, 0.30, doigts=0.35)
    for c, _ in COTES:
        for n in ("cuisse", "tibia", "pied"):
            del e.j[n + c], e.bouts[n + c]
    t = V(b["tete"])

    def crane(q):
        q = q.copy()
        k = max(0.0, -q.y / 0.2)
        q.x *= 1 - 0.5 * k
        return q
    f = [corps_, ellipsoide((0.105, 0.200, 0.130), t + V((0, 0.16, -0.01)), 40, 30, crane), corde([(0, 1.38, 0.05), (0, 1.22, 0.06), (0, 1.02, 0.09)], [0.19, 0.17, 0.05], 26)]
    for i, pts in enumerate(ch):
        f.append(corde(pts, [0.085, 0.062, 0.038, 0.006], 16))
    e.sculpter(f, 0.0085, 7, 0.0075, 18, triangles=7200)
    # Masque et couronne.
    e.forme(ellipsoide((0.100, 0.165, 0.055), t + V((0, 0.145, -0.115)), 34, 26, crane), "chitine", 200, 2, "tete", 0.003, 24, 1)
    for s in (1, -1):
        for k in range(3):
            c_ = t + V((s * (0.032 + 0.016 * k), 0.120 + 0.050 * k, -0.166 + 0.010 * k))
            e.relief(corde([c_ + V((-0.020 * s, -0.008, 0.0)), c_, c_ + V((0.026 * s, 0.014, 0.012))], [0.002, 0.0085, 0.001], 8), "lueur", 2)
        for k in range(4):
            a = 0.25 + 0.38 * k
            base = t + V((0.06 * s, 0.23 - 0.02 * k, 0.03))
            bout = t + V((s * math.sin(a) * 0.46, 0.20 + math.cos(a) * 0.56, 0.12 + 0.03 * k))
            mi = base.lerp(bout, 0.5) + V((0.05 * s, 0, 0.03))
            e.forme(lame([base, mi, bout], [0.036, 0.046, 0.004], V((0.6 * s, 0.1, 1))), "chitine", 90, 2, "tete", 0.002, 30, 1)
            e.relief(tube([base.lerp(mi, 0.4) - V((0, 0, 0.012)), mi - V((0, 0, 0.012)), bout], [0.005, 0.005, 0.0015], 6), "lueur", 2)
        ep = V(m_(b["epaule"], s))
        for k in range(3):
            e.forme(coque_ovale(ep + V((0.05 * s, 0.055 - 0.085 * k, 0.0)), (0.150 - 0.014 * k, 0.125 - 0.010 * k, 0.165 - 0.014 * k), s, 0.020), "chitine", 150, 3 - k, "bras" + "DG"[s < 0], 0.006, 16, 1)
            e.forme(lame([ep + V((0.05 * s, 0.10, -0.08 + 0.09 * k)), ep + V((0.15 * s, 0.24, -0.08 + 0.10 * k)), ep + V((0.17 * s, 0.44 - 0.05 * k, -0.02 + 0.12 * k))], [0.038, 0.032, 0.003], V((0, 0, 1))), "chitine", 70, 4, "poitrine", 0.002, 30, 1)
        c = "DG"[s < 0]
        co, po = V(m_(b["coude"], s)), V(m_(b["poignet"], s))
        ax = (po - co).normalized()
        d = V((s, 0.1, 0.1))
        d = (d - ax * d.dot(ax)).normalized()
        e.plaque([(co.lerp(po, 0.08), ax), (co.lerp(po, 0.92), -ax), (co, d)], 0.008, 0.016, 1, triangles=170, ilot=co.lerp(po, 0.5) + d * 0.15, poids="avant" + c)
        e.veine([ep.lerp(co, 0.5) + V((0.08 * s, 0, -0.2)), co + V((0, 0.12, -0.3)), co.lerp(po, 0.4) + V((-0.02 * s, 0, -0.3)), po + V((0, 0.04, -0.3))], 0.0065)
        # Seconde paire de bras, repliée sur la poitrine.
        q = [V((0.07 * s, 1.70, 0.0)), V((0.22 * s, 1.70, -0.05)), V((0.34 * s, 1.52, -0.16)), V((0.24 * s, 1.44, -0.30)), V((0.09 * s, 1.52, -0.36))]
        e.forme(corde(q, [0.050, 0.044, 0.032, 0.025, 0.015], 14), "peau", 190, 1, "poitrine", 0.003, 30, 1)
        for k in range(3):
            e.forme(corde([q[4] + V((0.01 * s, 0, 0)), q[4] + V((-0.03 * s, 0.03 * (k - 1), -0.035)), q[4] + V((-0.055 * s, 0.045 * (k - 1), -0.02))], [0.010, 0.008, 0.001], 8), "os", 34, 2, "poitrine", 0.0008, 60, 1)
        for k in range(5):
            y = 1.92 - 0.082 * k
            e.veine([V((0.055 * s, y - 0.05, -0.5)), V((0.15 * s, y - 0.01, -0.5)), V((0.25 * s, y + 0.03, -0.2))], 0.0060, tronc=True)
    # Cœur, cage et anneaux d'éclats.
    q, n = e.sur((0, 1.80, -0.6), (0, 0, 1), -0.004)
    e.o.piece(A.objet("c", *ellipsoide((0.060, 0.075, 0.035), q, 30, 20)), A.objet("cl", *ellipsoide((0.060, 0.075, 0.035), q, 12, 8)), e.mat["lueur"], "poitrine", 2)
    e.forme(tore(0.076, 0.018, q, 34, 12, (math.pi / 2, 0, 0)), "chitine", 170, 3, "poitrine", 0.003, 40, 1)
    eclats(e, (0, 2.02, 0.26), 0.60, 13, 0.110, "poitrine", 0.12, 3)
    eclats(e, (0, 2.02, 0.30), 0.40, 9, 0.060, "poitrine", -0.10, 4, 0.4)
    for pts in ch:
        c = courbe(pts, 5)
        for k in range(5):
            e.nodules([c[3 + k * 4] + (c[3 + k * 4] - V((0, c[3 + k * 4].y, 0.06))).normalized() * 0.1], 0.0150 - 0.0015 * k)
    griffes(e, 0.15, 0.013, "os")
    return e


def insecte():
    os_ = {"corps": ((0, 0, 0.05), (0, 0, -0.05))}
    e = Etre("insecte", os_, {})
    palette(e, "#171a0e", "#46501f", "#0d1008", "#8a8040", "#c6ff2e", "#7c8430", "taches", "#0d0f07", 0.80, 70.0)
    f = [ellipsoide((0.022, 0.020, 0.030), (0, 0, -0.012), 24, 16), ellipsoide((0.018, 0.016, 0.018), (0, 0.002, -0.050), 20, 14), ellipsoide((0.024, 0.022, 0.044), (0, -0.004, 0.052), 24, 16)]
    e.sculpter(f, 0.0022, 3, 0.0012, 90, triangles=140)
    for s in (1, -1):
        e.forme(ellipsoide((0.009, 0.009, 0.009), (0.011 * s, 0.006, -0.060), 12, 8), "lueur", 20, 1, "corps", 0.0, 60, 1)
        for z, l, a in ((-0.02, 0.105, -0.25), (0.012, 0.085, 0.35)):
            e.forme(lame([V((0.012 * s, 0.016, z)), V((0.06 * s, 0.040, z + a * 0.06)), V((l * s, 0.035, z + a * 0.16))], [0.010, 0.020, 0.004], V((0, 0, 1))), "peau", 12, 1, "corps", 0.0004, 60, 1)
        for k in range(3):
            z = -0.030 + 0.020 * k
            e.forme(corde([V((0.015 * s, -0.010, z)), V((0.040 * s, -0.002, z + 0.006)), V((0.052 * s, -0.035, z + 0.012))], [0.0035, 0.003, 0.001], 5, 2), "chitine", 14, 1, "corps", 0.0, 60, 1)
    for k in range(3):
        e.relief(tore(0.0205 - 0.003 * k, 0.0030, (0, -0.004, 0.045 + 0.018 * k), 24, 8, (math.pi / 2, 0, 0)), "lueur", 0)
    return e


TOUS = {"arpenteur": arpenteur, "ravisseur": ravisseur, "carapace": carapace, "echo": echo, "sondeur": sondeur, "choeur": choeur,
        "architecte": architecte, "insecte": insecte}

if __name__ == "__main__":
    os.makedirs(sys.argv[1], exist_ok=True)
    for nom_, fabrique in TOUS.items():
        if len(sys.argv) < 3 or nom_ in sys.argv[2:]:
            fabrique().finir(sys.argv[1], 256 if nom_ == "insecte" else int(os.environ.get("VIGIE_TAILLE", "1024")))
            print("fait :", nom_, flush=True)
