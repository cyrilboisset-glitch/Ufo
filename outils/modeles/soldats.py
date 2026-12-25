"""Soldats de VIGIE (treillis, composite, égide) et civils, hommes et femmes.

Usage : python outils/modeles/soldats.py <sortie> [noms...]   (VIGIE_CORPS : données MakeHuman)
Écrit <sortie>/<nom>.glb et <sortie>/m_<nom>_{a,n,o}.png.
"""
import math
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: F401
import numpy as np
from mathutils import Vector, noise

import atelier as A
import corps as C
from forge import boite, cylindre, ellipsoide, tore, tube

V = Vector
COTES = (("D", 1.0), ("G", -1.0))
CACHE = os.environ.get("VIGIE_CACHE", "")

# --- Palette ---------------------------------------------------------------------------------
OLIVE, KAKI, BRUN, NUIT = (A.srgb(h) for h in ("#4a5047", "#666553", "#35352d", "#1f2320"))
SANGLE = A.srgb("#45473b")
CUIR = A.srgb("#3a2f25")
GOMME = A.srgb("#17181a")
NOIR = A.srgb("#1d2024")
ACIER = A.srgb("#4f5d69")
ACIER_SOMBRE = A.srgb("#262c33")
CERAMIQUE = A.srgb("#8d9194")
AMBRE = A.srgb("#e08a2c")


def fichier_cache(nom):
    return os.path.join(CACHE, nom + ".npz") if CACHE else ""


def vetement(c, nom, corps_o, ampleur=0.15, large=0.012, raideur=1.2, ceinture=True, cou=0.0, bas=None, garder=None):
    """Vêtement simulé sur le corps. Renvoie l'objet haute définition."""
    f = fichier_cache(nom)
    v, fc, _, _ = c.partie(["helper-tights"], garder)
    o = A.objet(nom, v, fc)
    j = c.j
    taille = j["bassin"][1] + 0.075
    A.gonfler(o, lambda p: large if p.y < taille else large * 0.75)
    A.subdiviser(o, 2)
    if f and os.path.exists(f):
        s = np.load(f)["v"]
        if len(s) == len(o.data.vertices):
            for a, p in zip(o.data.vertices, s):
                a.co = A.B(p)
            o.data.update()
            return o
    poignets = [V(j["mainD"]), V(j["mainG"])]
    y_bas = bas if bas is not None else 0.17
    y_cou = j["cou"][1] - 0.02 + cou

    def tenir(p):
        if p.y < y_bas or p.y > y_cou or min((p - q).length for q in poignets) < 0.055:
            return 1.0
        if ceinture and abs(p.y - taille) < 0.022 and abs(p.x) < 0.24:
            return 1.0
        return 0.0
    A.tissu(o, corps_o, tenir, ampleur=ampleur, images=26, raideur=raideur, qualite=5)
    if f:
        np.savez(f, v=np.array([A.J(a.co) for a in o.data.vertices]))
    return o


def leger_de(hd, triangles):
    return A.alleger(A.copie(hd), triangles)


class Soldat:
    def __init__(self, nom, homme, **morpho):
        A.raz()
        self.nom = nom
        self.c = C.Corps(homme=1.0 if homme else 0.0, **morpho)
        self.homme = homme
        self.j = {k: V(p) for k, p in self.c.j.items()}
        self.o = A.Ouvrage(nom, self.c)
        self.o.amovibles = {"casque", "sac", "cheveux_courts", "cheveux_longs"}
        v, f, _, _ = self.c.partie(["body"])
        self.peau = A.objet("peau", v, f)
        v, f, _, _ = self.c.partie(["helper-tights"])
        self.buste = A.objet("buste", v, f)
        A.subdiviser(self.buste, 2)
        A.lisser(self.buste, 6)
        self.ab = A.arbre(self.buste)
        self.ab_peau = A.arbre(self.peau)
        self.taille = self.j["bassin"].y + 0.075
        self.ye = self.j["brasD"].y

    # --- Repères ---

    def membre(self, haut, bas):
        """Repère d'un membre : (origine, axe vers le bas, devant, dehors)."""
        a, b = self.j[haut], self.j[bas]
        axe = (b - a).normalized()
        return a, b, axe

    def plaque_membre(self, haut, bas, t0, t1, devant, demi_angle, decal, epaisseur, mat, couche, os_, incline=(0, 0),
                      triangles=200, nom="membre", arrondi=0.0022, lissage=14, centre=None):
        """Plaque autour d'un membre entre les fractions t0 et t1, centrée sur une direction."""
        a, b, axe = self.membre(haut, bas)
        d = V(devant)
        d = (d - axe * d.dot(axe)).normalized()
        cote = axe.cross(d)
        plans = [(a.lerp(b, t0), (axe + d * incline[0]).normalized()), (a.lerp(b, t1), (-axe + d * incline[1]).normalized())]
        dec = V((0, 0, 0)) if centre is None else V(centre)
        if demi_angle < 89:
            r = math.radians(demi_angle)
            plans += [(a + dec, (cote * math.cos(r) + d * math.sin(r))), (a + dec, (-cote * math.cos(r) + d * math.sin(r)))]
        elif demi_angle < 179:
            plans.append((a + dec - d * 0.03 * (demi_angle - 90) / 90, d))
        # Le torse et l'autre jambe sont écartés d'abord.
        s = 1 if a.x > 0 else -1
        if haut.startswith("cuisse") or haut.startswith("tibia"):
            plans.append((V((0.004 * s, 0, 0)), V((s, 0, 0))))
        hd, ld = A.coquille(self.buste, plans, decal, epaisseur, arrondi, lissage, triangles, nom,
                            ilot_=a.lerp(b, (t0 + t1) / 2) + d * 0.08)
        return self.o.piece(hd, ld, mat, os_, couche)

    def plaque(self, plans, decal, epaisseur, mat, couche, poids="corps", triangles=260, lissage=14, arrondi=0.0024,
               ilot=None, groupe="corps"):
        hd, ld = A.coquille(self.buste, plans, decal, epaisseur, arrondi, lissage, triangles, "plaque", ilot)
        return self.o.piece(hd, ld, mat, poids, couche, groupe)

    def dur(self, forme_hd, forme_ld, mat, couche, poids="bloc", groupe="corps", lisse=True):
        return self.o.piece(A.objet("dur", *forme_hd, lisse=lisse), A.objet("dur_l", *(forme_ld or forme_hd)), mat, poids, couche, groupe)

    def bloc(self, taille, centre, mat, couche, rot=None, biseau=0.004, poids="bloc", groupe="corps", mou=0.0):
        b = min(biseau, min(taille) * 0.4)
        hd = A.souple(boite(taille, centre, b, 3, rot), mou) if mou else A.objet("b", *boite(taille, centre, b, 3, rot))
        return self.o.piece(hd, A.objet("bl", *boite(taille, centre, b * 0.7, 1, rot)), mat, poids, couche, groupe)

    def pose(self, origine, direction, ecart=0.0, sur=None):
        """Point et normale lissée du corps, vus de l'extérieur."""
        r = A.rayon(sur or self.ab, origine, direction)
        if r is None:
            p, n = A.proche(sur or self.ab, origine)
        else:
            p, n = r
        return p + n * ecart, n

    def poche(self, point, normale, taille, mat, mat_sangle, couche=3, rabat=0.32, haut=(0, 1, 0), boucle=True, graine=0,
              poids="bloc", groupe="corps", penche=None):
        """Poche à rabat, avec sa sangle et sa boucle."""
        l, h, e = taille
        n = V(penche) if penche is not None else V(normale)
        m = A.repere(V(point) + V(normale) * (e / 2 - 0.004), n, haut)
        corps_ = A.transformer(boite((l, h, e), (0, 0, 0), min(0.011, e * 0.35), 3), m)
        self.o.piece(A.souple(corps_, 0.0022, 42, graine),
                     A.objet("p", *A.transformer(boite((l, h, e), (0, 0, 0), min(0.008, e * 0.3), 1), m)), mat, poids, couche, groupe)
        details = []
        if rabat:
            hr = h * rabat
            details.append(A.transformer(boite((l + 0.005, hr, e + 0.007), (0, h / 2 - hr / 2 + 0.002, 0.0015), 0.007, 3), m))
        hd = [A.souple(d, 0.0012, 60, graine + 3) for d in details]
        for d in hd:
            d.data.materials.append(mat)
            self.o.pieces.append({"hd": d, "ld": None, "poids": poids, "couche": couche, "groupe": groupe})
        if boucle:
            s = [boite((l * 0.26, h * 0.72, 0.004), (0, h * 0.10, e / 2 + 0.006), 0.0012, 2),
                 boite((l * 0.36, 0.016, 0.008), (0, -h * 0.02, e / 2 + 0.008), 0.0025, 2)]
            for k, f in enumerate(s):
                q = A.objet("s", *A.transformer(f, m))
                q.data.materials.append(mat_sangle if k == 0 else MAT["polymere"])
                self.o.pieces.append({"hd": q, "ld": None, "poids": poids, "couche": couche, "groupe": groupe})

    def molle(self, ab, x0, x1, ys, z, mat, couche, largeur=0.022):
        """Sangles horizontales cousues tous les 38 mm."""
        for y in ys:
            pts = [self.pose((x0 + (x1 - x0) * k / 8, y, z * 3), (0, 0, -z), 0.0, ab)[0] for k in range(9)]
            q = A.reunir("molle", [A.ruban(ab, pts, largeur, 0.0024, 0.012, 0.0006)])
            q.data.materials.append(mat)
            self.o.pieces.append({"hd": q, "ld": None, "poids": "corps", "couche": couche, "groupe": "corps"})

    def detail(self, forme, mat, couche, groupe="corps"):
        """Relief présent seulement en haute définition."""
        q = A.objet("detail", *forme)
        q.data.materials.append(mat)
        self.o.pieces.append({"hd": q, "ld": None, "poids": "", "couche": couche, "groupe": groupe})
        return q

    def lueur(self, forme, os_, groupe="corps"):
        """Petite surface lumineuse, sans texture."""
        self.o.nus.append((A.objet("lueur", *forme), "lumiere", os_, groupe))

    # --- Bases communes ---


    def uniforme(self, mat, ampleur=0.15, large=0.012, raideur=1.2, triangles=4200):
        cle = "%s_%s_%.3f_%.3f" % ("h" if self.homme else "f", self.nom.split("_")[1], ampleur, large)
        o = vetement(self.c, cle, self.peau, ampleur, large, raideur)
        self.ab_tenue = A.arbre(o)
        hd = A.subdiviser(A.copie(o, "tenue"), 1)
        ld = A.alleger(A.copie(o, "tenue_l"), triangles)
        for q in (hd, ld):
            A.couper(q, [(V((0, 0.17, 0)), V((0, 1, 0)))])
        self.o.piece(hd, ld, mat, "corps", 0)
        self.tenue = o
        return o

    def gants(self, mat, mat_dos=None):
        for c, s in COTES:
            m, a = self.j["main" + c], self.j["avant" + c]
            axe = (m - a).normalized()
            g = A.copie(self.peau, "gant")
            A.couper(g, [(m - axe * 0.045, axe), (V((0.3 * s, 0, 0)), V((s, 0, 0)))])
            A.gonfler(g, 0.0032)
            ld = A.alleger(A.copie(g), 620)
            hd = A.subdiviser(g, 2)

            def plisser(p, n):
                return p + n * (0.0007 * noise.noise(p * 130) + 0.0008 * noise.noise(p * 55))
            A.deplacer(hd, plisser)
            self.o.piece(hd, ld, mat, "corps", 1)
            r = tore(0.034, 0.006, (0, 0, 0), 28, 8)
            mt = A.repere(m - axe * 0.03, V((0, 0, 1)), axe)
            self.dur(A.transformer(r, mt), A.transformer(tore(0.034, 0.006, (0, 0, 0), 12, 4), mt), MAT["sangle_noire"], 1, "avant" + c)

    def bottes(self, mat, haut=0.225, renfort=None):
        for c, s in COTES:
            ch = self.j["pied" + c]
            p = A.copie(self.buste, "botte")
            A.couper(p, [(V((0.02 * s, 0, 0)), V((s, 0, 0))), (V((0, haut + 0.03, 0)), V((0, -1, 0)))])
            A.lisser(p, 10)
            A.gonfler(p, lambda q: 0.008 + 0.003 * max(0.0, 1 - q.y / 0.08))

            def aplatir(q, n):
                q = q.copy()
                q.y = max(q.y, 0.022)
                return q
            A.deplacer(p, aplatir)
            A.couper(p, [(V((0, haut, 0)), V((0, -1, 0)))])
            ab = A.arbre(p)
            ld = A.alleger(A.copie(p), 420)
            hd = A.subdiviser(p, 1)

            def cuir(q, n):
                pli = max(0.0, 1 - abs(q.y - 0.12) / 0.05) * 0.0022 * noise.noise(V((q.x * 18, q.y * 95, q.z * 18)))
                return q + n * (pli + 0.0007 * noise.noise(q * 60))
            A.deplacer(hd, cuir)
            self.o.piece(hd, ld, mat, "corps", 1)
            # Semelle : la silhouette du pied, élargie et crantée.
            pts, _ = A.lire(ld)
            bas = pts[pts[:, 1] < 0.05]
            centre = V((bas[:, 0].mean(), 0, bas[:, 2].mean()))
            contour = []
            for k in range(40):
                a = math.tau * k / 40
                d = V((math.sin(a), 0, -math.cos(a)))
                r = max(float((bas[i][0] - centre.x) * d.x + (bas[i][2] - centre.z) * d.z)
                        for i in range(len(bas)) if (V((bas[i][0], 0, bas[i][2])) - centre).angle(d, 3.0) < 0.22) \
                    if any((V((b[0], 0, b[2])) - centre).length > 1e-4 and (V((b[0], 0, b[2])) - centre).angle(d) < 0.22 for b in bas) else 0.05
                contour.append(centre + d * (r + 0.002))
            for _ in range(4):
                contour = [(contour[k - 1] + contour[k] * 2 + contour[(k + 1) % 40]) / 4 for k in range(40)]

            def semelle(niveaux, crans):
                from forge import loft, orienter
                an = []
                for y, e, cr in niveaux:
                    an.append([centre + (q - centre) * (1 + e - (0.03 if cr and crans and (k // 2) % 2 else 0)) + V((0, y, 0))
                               for k, q in enumerate(contour)])
                return orienter(loft(an))
            self.dur(semelle([(0.0, -0.03, 1), (0.012, 0.0, 1), (0.014, 0.012, 0), (0.030, 0.012, 0), (0.034, -0.01, 0)], True),
                     semelle([(0.0, -0.02, 0), (0.032, 0.008, 0)], False), MAT["gomme"], 1, "pied" + c)
            # Lacets, langue et col.
            for k in range(7):
                y = 0.085 + k * 0.019
                z0 = -0.30
                gauche, _ = self.pose((ch.x - 0.020, y, z0), (0, 0, 1), 0.0025, ab)
                droite, _ = self.pose((ch.x + 0.020, y + 0.004, z0), (0, 0, 1), 0.0025, ab)
                milieu, _ = self.pose((ch.x, y + 0.002, z0), (0, 0, 1), 0.004, ab)
                self.detail(tube([gauche, milieu, droite], 0.0028, 8), MAT["lacet"], 1)
            self.detail(A.ruban(ab, [(ch.x + 0.075 * math.sin(a), haut - 0.012, ch.z - 0.075 * math.cos(a))
                                     for a in [math.tau * k / 24 for k in range(25)]], 0.022, 0.005, 0.02, 0), MAT["sangle_noire"], 1)

    def genoux(self, mat, mat_sangle, couche=3, gros=1.0):
        for c, s in COTES:
            g = self.j["tibia" + c]
            p, n = self.pose((g.x, g.y + 0.005, -0.5), (0, 0, 1), 0.016, self.ab_tenue)
            m = A.repere(p, V((0.12 * s, 0.05, -1)))
            for k, (r, e) in enumerate((((0.062 * gros, 0.078 * gros, 0.030), 0.0), ((0.046 * gros, 0.055 * gros, 0.026), 0.011))):
                def bomber(q):
                    q = q.copy()
                    q.x = math.copysign(abs(q.x / r[0]) ** 0.8, q.x) * r[0]
                    q.y = math.copysign(abs(q.y / r[1]) ** 0.8, q.y) * r[1]
                    return q
                hd = ellipsoide(r, (0, 0, e), 40, 24, bomber)
                ld = ellipsoide(r, (0, 0, e), 12, 7, bomber)
                self.dur(A.transformer(hd, m), A.transformer(ld, m) if k == 0 else A.transformer(ld, m), mat, couche + k, "tibia" + c)
            for dy in (0.045, -0.05):
                pts = [(g.x + 0.09 * math.sin(a), g.y + dy, g.z - 0.09 * math.cos(a)) for a in [math.tau * i / 20 for i in range(21)]]
                f = A.ruban(self.ab_tenue, pts, 0.026, 0.004, 0.03, 0.001)
                self.dur(f, None, mat_sangle, 2, "corps")

    def ceinturon(self, mat, mat_sangle, poches=True):
        y = self.taille - 0.01
        tour = [(0.26 * math.sin(a), y - 0.012 * math.cos(a), -0.26 * math.cos(a)) for a in [math.tau * i / 36 for i in range(37)]]
        f = A.ruban(self.ab_tenue, tour, 0.052, 0.008, 0.03, 0.003)
        self.dur(f, A.ruban(self.ab_tenue, tour, 0.052, 0.008, 0.06, 0.003), mat, 2, "corps")
        p, n = self.pose((0, y, -0.6), (0, 0, 1), 0.012, self.ab_tenue)
        m = A.repere(p, n)
        self.dur(A.transformer(boite((0.062, 0.046, 0.012), (0, 0, 0), 0.004, 3), m), A.transformer(boite((0.062, 0.046, 0.012), (0, 0, 0), 0.003, 1), m),
                 MAT["polymere"], 3)
        if poches:
            for k, (a, t) in enumerate(((0.75, (0.06, 0.10, 0.036)), (-0.72, (0.075, 0.12, 0.045)), (2.35, (0.10, 0.12, 0.05)),
                                        (-2.45, (0.085, 0.10, 0.045)), (-1.45, (0.05, 0.13, 0.04)))):
                p, n = self.pose((0.6 * math.sin(a), y - 0.03, -0.6 * math.cos(a)), (-math.sin(a), 0, math.cos(a)), 0.012, self.ab_tenue)
                n = V((n.x, 0, n.z)).normalized()
                self.poche(p, n, t, mat, mat_sangle, 3, graine=k)

    def etui(self, mat, mat_sangle):
        """Étui de pistolet sur la cuisse droite."""
        a, b = self.j["cuisseD"], self.j["tibiaD"]
        q = a.lerp(b, 0.30)
        p, n = self.pose((0.6, q.y, q.z), (-1, 0, 0), 0.012, self.ab_tenue)
        axe = (a - b).normalized()
        m = A.repere(p, n, axe)
        self.dur(A.transformer(boite((0.10, 0.17, 0.014), (0, 0, 0), 0.006, 3), m), A.transformer(boite((0.10, 0.17, 0.014), (0, 0, 0), 0.004, 1), m), mat, 3, "cuisseD")
        self.dur(A.transformer(boite((0.055, 0.15, 0.036), (0, -0.01, 0.022), 0.010, 3), m), A.transformer(boite((0.055, 0.15, 0.036), (0, -0.01, 0.022), 0.006, 1), m), MAT["polymere"], 4, "cuisseD")
        self.dur(A.transformer(boite((0.030, 0.075, 0.028), (-0.012, 0.085, 0.024), 0.007, 3, rot=(0, 0, -0.3)), m),
                 A.transformer(boite((0.030, 0.075, 0.028), (-0.012, 0.085, 0.024), 0.004, 1, rot=(0, 0, -0.3)), m), MAT["metal"], 4, "cuisseD")
        for t in (0.24, 0.40):
            o = a.lerp(b, t)
            pts = [o + V((0.13 * math.sin(k), 0, -0.13 * math.cos(k))) for k in [math.tau * i / 22 for i in range(23)]]
            self.dur(A.ruban(self.ab_tenue, pts, 0.030, 0.004, 0.03, 0.002), None, mat_sangle, 2, "corps")

    def tete_repere(self):
        v = self.c.v[:13380]
        w = self.c.w[:13380, C.NOMS_OS.index("tete")]
        t = v[w > 0.95]
        oreilles = t[np.abs(t[:, 1] - (t[:, 1].max() - 0.115)) < 0.03]
        crane = t[t[:, 1] > t[:, 1].max() - 0.075]
        self.haut = t[:, 1].max()
        self.crane = (np.abs(crane[:, 0]).max(), crane[:, 2].min(), crane[:, 2].max())
        self.oreille = np.abs(oreilles[:, 0]).max()
        self.nez = t[:, 2].min()
        return self.haut, self.crane, self.oreille

    def finir(self, sortie, taille):
        # Les reliefs seuls n'ont pas de maillage léger.
        pieces = self.o.pieces
        self.o.cuire(C.NOMS_OS, sortie, taille) if all(p["ld"] for p in pieces) else self._cuire(sortie, taille)

    def _cuire(self, sortie, taille):
        o = self.o
        tous = o.pieces
        reliefs = [p for p in tous if p["ld"] is None]
        o.pieces = [p for p in tous if p["ld"] is not None]
        # Les reliefs sont fondus dans une pièce de leur couche pour la cuisson.
        for r in reliefs:
            hote = next(p for p in o.pieces if p["couche"] == r["couche"])
            hote.setdefault("reliefs", []).append(r["hd"])
        o.cuire(C.NOMS_OS, sortie, taille)


MAT = {}


def matieres():
    MAT.clear()
    MAT.update({
        "camo": A.matiere("camo", OLIVE, 0.92, grain=0.25, camo=[(KAKI, 0.54), (BRUN, 0.57), (NUIT, 0.64)], camo_echelle=11, salete=0.55, terre=0.5, eclaircir=0.18),
        "cordura": A.matiere("cordura", SANGLE, 0.88, salete=0.6, terre=0.2, eclaircir=0.30, variation=0.16),
        "sangle": A.matiere("sangle", A.fois(SANGLE, 0.72), 0.85, salete=0.5, eclaircir=0.25),
        "sangle_noire": A.matiere("sangle_noire", A.fois(NOIR, 0.9), 0.85, salete=0.4, eclaircir=0.2),
        "gant": A.matiere("gant", A.srgb("#33352c"), 0.8, salete=0.5, eclaircir=0.25),
        "cuir": A.matiere("cuir", CUIR, 0.55, grain=0.7, salete=0.7, terre=1.0, eclaircir=0.25, variation=0.2),
        "gomme": A.matiere("gomme", GOMME, 0.9, salete=0.4, terre=1.0),
        "lacet": A.matiere("lacet", A.srgb("#23201b"), 0.9, salete=0.2, terre=0.6),
        "polymere": A.matiere("polymere", NOIR, 0.55, grain=0.4, usure=0.35, usure_couleur=(0.16, 0.17, 0.18), usure_metal=0.0, salete=0.4),
        "metal": A.matiere("metal", (0.09, 0.095, 0.10), 0.42, 0.9, usure=0.6, salete=0.4),
        "casque": A.matiere("casque", A.srgb("#565c46"), 0.72, grain=0.5, usure=0.35, usure_couleur=A.srgb("#2b2c26"), usure_metal=0.1, salete=0.5,
                            camo=[(KAKI, 0.56), (BRUN, 0.60)], camo_echelle=12),
        "coque_genou": A.matiere("coque_genou", A.srgb("#3a3d34"), 0.6, grain=0.4, usure=0.7, usure_couleur=A.srgb("#6d6b5a"), usure_metal=0.0, salete=0.5, terre=0.5),
        "verre": A.matiere("verre", (0.02, 0.025, 0.03), 0.08, 0.6, salete=0.0, variation=0.02),
        "ambre": A.matiere("ambre", AMBRE, 0.6, salete=0.3),
        "gris_tissu": A.matiere("gris_tissu", A.srgb("#2e3338"), 0.9, salete=0.5, terre=0.4, eclaircir=0.15),
        "acier": A.matiere("acier", ACIER, 0.42, 0.35, grain=0.25, usure=0.75, rayures=0.6, salete=0.65, terre=0.35, variation=0.1),
        "acier_sombre": A.matiere("acier_sombre", ACIER_SOMBRE, 0.45, 0.4, grain=0.25, usure=0.65, rayures=0.4, salete=0.5, terre=0.3),
        "ceramique": A.matiere("ceramique", CERAMIQUE, 0.38, 0.0, grain=0.12, usure=0.45, usure_couleur=A.srgb("#54585e"), usure_metal=0.4, rayures=0.35,
                               salete=0.7, terre=0.3, variation=0.05),
        "combi": A.matiere("combi", A.srgb("#1e2125"), 0.72, grain=0.3, salete=0.4, terre=0.3, eclaircir=0.12),
        "gant_noir": A.matiere("gant_noir", A.srgb("#1b1d20"), 0.7, grain=0.3, salete=0.4, eclaircir=0.2),
        "cuir_noir": A.matiere("cuir_noir", A.srgb("#1f1f20"), 0.5, grain=0.6, salete=0.6, terre=0.9, eclaircir=0.25),
        "cordura_noire": A.matiere("cordura_noire", A.srgb("#2a2d31"), 0.88, grain=0.5, salete=0.5, terre=0.2, eclaircir=0.25),
        "jean": A.matiere("jean", (0.62, 0.62, 0.62), 0.9, grain=0.6, salete=0.7, terre=0.35, eclaircir=0.5, variation=0.15),
        "veste": A.matiere("veste", (0.66, 0.66, 0.66), 0.75, grain=0.4, salete=0.7, eclaircir=0.35, variation=0.10),
        "cotele": A.matiere("cotele", (0.40, 0.40, 0.40), 0.9, grain=0.8, salete=0.5),
        "peau_main": A.matiere("peau_main", (0.80, 0.70, 0.66), 0.5, grain=0.2, salete=0.7, variation=0.08),
        "basket": A.matiere("basket", A.srgb("#3a3532"), 0.7, grain=0.4, salete=0.6, terre=0.8, eclaircir=0.3),
        "ceramique_ambre": A.matiere("ceramique_ambre", A.srgb("#c9792a"), 0.45, 0.0, usure=0.6, usure_couleur=A.srgb("#54585e"), usure_metal=0.4, salete=0.6),
    })


def treillis(homme):
    s = Soldat("soldat_treillis_" + ("h" if homme else "f"), homme, muscle=0.78 if homme else 0.68, poids=0.5 if homme else 0.48,
               taille=1.80 if homme else 1.71)
    matieres()
    j, ye, yt = s.j, s.ye, s.taille
    s.uniforme(MAT["camo"], 0.17, 0.013, 1.6)
    s.gants(MAT["gant"])
    s.bottes(MAT["cuir"])
    corde, sg = MAT["cordura"], MAT["sangle"]
    # Gilet : tour de taille souple, plaque devant et derrière.
    s.plaque([(V((0, yt + 0.075, 0)), V((0, 1, 0))), (V((0, ye - 0.115, 0)), V((0, -1, 0)))], 0.022, 0.012, corde, 1, lissage=30,
             triangles=420, ilot=(0, yt + 0.12, -0.2))
    for z, haut_, bas_ in ((-1, ye - 0.005, yt + 0.085), (1, ye + 0.01, yt + 0.08)):
        dz = V((0, 0, z))
        plans = [(V((0, bas_, 0)), V((0, 1, 0))), (V((0, haut_, 0)), V((0, -1, 0))), (V((0, 0, 0)), dz)]
        for sx in (1, -1):
            plans += [(V((0.142 * sx, 0, 0)), V((-sx, 0, 0))), (V((0.142 * sx, haut_ - 0.095, 0)), V((-sx, -0.62, 0)).normalized())]
        s.plaque(plans, 0.028, 0.026, corde, 2, lissage=40, triangles=300, ilot=(0, (haut_ + bas_) / 2, 0.2 * z))
    # Surface du gilet, pour y coudre le reste.
    hd = [p["hd"] for p in s.o.pieces if p["couche"] == 2]
    devant, dos = A.arbre(hd[0]), A.arbre(hd[1])
    s.molle(devant, -0.12, 0.12, [yt + 0.115 + k * 0.042 for k in range(6)], -0.35, sg, 2)
    s.molle(dos, -0.12, 0.12, [yt + 0.115 + k * 0.042 for k in range(6)], 0.35, sg, 2)
    for sx in (1, -1):
        pts = [(0.088 * sx, ye - 0.035, -0.22), (0.092 * sx, ye + 0.03, -0.13), (0.096 * sx, ye + 0.085, -0.02), (0.094 * sx, ye + 0.06, 0.09),
               (0.090 * sx, ye - 0.02, 0.19)]
        s.dur(A.ruban(s.ab_tenue, pts, 0.062, 0.016, 0.02, 0.006), A.ruban(s.ab_tenue, pts, 0.062, 0.016, 0.05, 0.006), corde, 3, "corps")
    # Porte-chargeurs, poche radio, trousse.
    for k, x in enumerate((-0.088, 0.0, 0.088)):
        p, n = s.pose((x, yt + 0.145, -0.8), (0, 0, 1), 0, devant)
        s.poche(p, V((n.x, 0, n.z)).normalized(), (0.076, 0.135, 0.040), corde, sg, 3, graine=k * 2.0)
    p, n = s.pose((-0.07, ye - 0.095, -0.8), (0, 0, 1), 0, devant)
    s.poche(p, n, (0.105, 0.075, 0.026), corde, sg, 3, boucle=False, graine=8)
    p, n = s.pose((0.10, ye - 0.085, -0.8), (0, 0, 1), 0, devant)
    s.poche(p, n, (0.052, 0.10, 0.034), corde, sg, 3, graine=9, rabat=0.0)
    s.dur(tube([p + V((0.012, 0.05, -0.02)), p + V((0.02, 0.14, -0.015)), p + V((0.035, 0.27, 0.0))], [0.005, 0.0035, 0.002], 8), None, MAT["polymere"], 4, "poitrine")
    for sx in (1, -1):
        p, n = s.pose((0.8 * sx, yt + 0.13, 0.02), (-sx, 0, 0), 0.034)
        s.poche(p, V((n.x, 0, n.z)).normalized(), (0.10, 0.13, 0.048), corde, sg, 3, graine=11 + sx)
    # Écusson ambre à l'épaule : signe de VIGIE.
    for c, sx in COTES:
        q = j["bras" + c].lerp(j["avant" + c], 0.32)
        p, n = s.pose(q + V((0.4 * sx, 0.3, -0.05)), V((-0.4 * sx, -0.3, 0.05)), 0.0, s.ab_tenue)
        axe = (j["avant" + c] - j["bras" + c]).normalized()
        s.detail(A.ruban(s.ab_tenue, [p - axe * 0.026, p + axe * 0.026], 0.045, 0.004, 0.006, 0.003), MAT["ambre"], 0)
    s.ceinturon(corde, sg)
    s.etui(corde, sg)
    s.genoux(MAT["coque_genou"], sg)
    casque_treillis(s)
    sac(s, corde, sg)
    return s


def casque_treillis(s):
    haut, (lx, zd, zf), oreille = s.tete_repere()
    G = "casque"
    zc = (zd + zf) / 2 + 0.004
    cy = haut - 0.095
    r = (lx + 0.026, 0.095 + 0.028, (zf - zd) / 2 + 0.030)

    def bord(a):
        # Devant au-dessus des sourcils, haut sur l'oreille, plus bas derrière.
        d = math.cos(a)
        return 0.34 * max(0.0, d) ** 0.7 + 0.12 * (1 - abs(d)) - 0.32 * max(0.0, -d) ** 0.8

    def coupe(p):
        q = p.copy()
        q.x *= 1.0 + 0.03 * (1 - min(1.0, abs(q.y) / 0.1))
        return q

    def coque(seg, rangs, ep):
        o = A.objet("coque", *A.dome(r, (0, cy, zc), bord, seg, rangs, coupe))
        A.mod(o, "SOLIDIFY", thickness=ep, offset=-1.0)
        return A.appliquer(o)
    s.o.piece(A.remailler(coque(96, 40, 0.010), 0.002, 3), A.alleger(coque(28, 9, 0.010), 520), MAT["casque"], "tete", 1, G)
    ab = A.arbre(s.o.pieces[-1]["hd"])
    # Rebord, rails, platine de vision nocturne.
    rim = []
    for k in range(65):
        a = math.tau * k / 64
        lat = bord(a) + 0.02
        rim.append(coupe(V((math.sin(a) * math.cos(lat) * r[0], math.sin(lat) * r[1], -math.cos(a) * math.cos(lat) * r[2]))) + V((0, cy, zc)))
    s.detail(tube(rim, 0.0042, 8), MAT["polymere"], 1, G)
    p, n = s.pose((0, cy + 0.072, -0.6), (0, 0, 1), 0.004, ab)
    m = A.repere(p, n)
    s.dur(A.transformer(boite((0.042, 0.050, 0.012), (0, 0, 0), 0.004, 3), m), A.transformer(boite((0.042, 0.05, 0.012), (0, 0, 0), 0.003, 1), m), MAT["polymere"], 2, "tete", G)
    s.dur(A.transformer(boite((0.026, 0.022, 0.020), (0, -0.008, 0.012), 0.003, 3), m), A.transformer(boite((0.026, 0.022, 0.02), (0, -0.008, 0.012), 0.002, 1), m), MAT["metal"], 3, "tete", G)
    for c, sx in COTES:
        p, n = s.pose((0.5 * sx, cy + 0.045, zc - 0.01), (-sx, 0, 0), 0.003, ab)
        m = A.repere(p, n)
        s.dur(A.transformer(boite((0.105, 0.020, 0.010), (0, 0, 0), 0.003, 3), m), A.transformer(boite((0.105, 0.02, 0.01), (0, 0, 0), 0.002, 1), m), MAT["polymere"], 2, "tete", G)
        for k in range(5):
            s.detail(A.transformer(boite((0.006, 0.022, 0.004), (-0.04 + k * 0.02, 0, 0.006), 0.001, 1), m), MAT["polymere"], 2, G)
        # Casque antibruit et arceau.
        e = V((oreille * sx, cy - 0.020, zc + 0.012))
        m = A.repere(e + V((0.012 * sx, 0, 0)), V((sx, 0, 0)))
        s.dur(A.transformer(boite((0.062, 0.076, 0.036), (0, 0, 0), 0.016, 4), m), A.transformer(boite((0.062, 0.076, 0.036), (0, 0, 0), 0.012, 2), m), MAT["coque_genou"], 2, "tete", G)
        s.detail(A.transformer(boite((0.040, 0.050, 0.006), (0, 0, 0.020), 0.003, 3), m), MAT["polymere"], 2, G)
        # Jugulaire.
        menton = V((0, haut - 0.225, s.nez + 0.055))
        pts = [e + V((-0.006 * sx, 0.03, -0.045)), e + V((-0.012 * sx, -0.045, -0.052)), menton + V((0.03 * sx, 0.0, 0.0)), menton]
        s.dur(A.ruban(s.ab_peau, pts, 0.013, 0.003, 0.012, 0.002), A.ruban(s.ab_peau, pts, 0.013, 0.003, 0.03, 0.002), MAT["sangle"], 1, "tete", G)
    # Lunettes relevées sur le casque.
    def lunette(seg, ry, ep, a_max=1.02):
        pts, f = [], []
        for i in range(seg + 1):
            a = -a_max + 2 * a_max * i / seg
            creux = 0.010 * math.exp(-(a / 0.16) ** 2)
            for h, dr in ((-ry + creux, ep * 0.4), (-ry * 0.5, ep), (ry * 0.5, ep), (ry, ep * 0.35)):
                lat = 0.62 + h / r[1]
                pts.append(V((math.sin(a) * math.cos(lat) * (r[0] + dr), math.sin(lat) * r[1], -math.cos(a) * math.cos(lat) * (r[2] + dr))) + V((0, cy, zc)))
        for i in range(seg):
            for k in range(3):
                a, b = i * 4 + k, (i + 1) * 4 + k
                f.append((a, b, b + 1, a + 1))
        return pts, f
    s.o.piece(A.objet("l", *lunette(48, 0.031, 0.0165)), A.objet("ll", *lunette(20, 0.031, 0.0170)), MAT["polymere"], "tete", 3, G)
    verre = A.objet("lv", *lunette(48, 0.024, 0.0180, 0.94))
    verre.data.materials.append(MAT["verre"])
    s.o.pieces.append({"hd": verre, "ld": None, "poids": "", "couche": 3, "groupe": G})
    sangle = [V((math.sin(a) * math.cos(0.6) * (r[0] + 0.02), math.sin(0.6) * r[1], -math.cos(a) * math.cos(0.6) * (r[2] + 0.02))) + V((0, cy, zc))
              for a in [0.95 + (math.tau - 1.9) * k / 20 for k in range(21)]]
    s.dur(A.ruban(ab, sangle, 0.022, 0.003, 0.02, 0.001), A.ruban(ab, sangle, 0.022, 0.003, 0.06, 0.001), MAT["sangle_noire"], 2, "tete", G)


def sac(s, mat, mat_sangle, petit=False):
    ye, yt = s.ye, s.taille
    G = "sac"
    z = max(p[2] for p in s.c.v[:13380] if abs(p[1] - (ye - 0.15)) < 0.03 and abs(p[0]) < 0.1) + 0.055
    for k, (t, c_, b) in enumerate((((0.27, 0.34, 0.13), (0, ye - 0.14, z + 0.06), 0.045), ((0.20, 0.17, 0.06), (0, ye - 0.21, z + 0.145), 0.024),
                                    ((0.075, 0.19, 0.085), (0.155, ye - 0.19, z + 0.055), 0.028), ((0.075, 0.19, 0.085), (-0.155, ye - 0.19, z + 0.055), 0.028))):
        s.o.piece(A.souple(boite(t, c_, b, 4), 0.006, 16, k * 3.0, 2), A.objet("sl", *boite(t, c_, b * 0.8, 1)), mat, "poitrine", 3 if k == 0 else 4, G)
    ab = A.arbre(s.o.pieces[-4]["hd"])
    for x in (-0.075, 0.075):
        pts = [(x, ye + 0.05, z + 0.02), (x, ye + 0.045, z + 0.13), (x, ye - 0.08, z + 0.2), (x, ye - 0.3, z + 0.2)]
        s.detail(A.ruban(ab, pts, 0.024, 0.003, 0.015, 0.001), mat_sangle, 3, G)
        s.detail(boite((0.032, 0.022, 0.012), (x, ye - 0.06, z + 0.132), 0.003, 2), MAT["polymere"], 3, G)
    r = cylindre(0.052, 0.052, 0.29, (0, ye + 0.075, z + 0.055), 36, rot=(0, 0, math.pi / 2), biseau=0.014)
    s.o.piece(A.souple(r, 0.004, 24, 5.0, 2), A.objet("rl", *cylindre(0.052, 0.052, 0.29, (0, ye + 0.075, z + 0.055), 10, rot=(0, 0, math.pi / 2), biseau=0.01)), MAT["gris_tissu"],
              "poitrine", 4, G)
    for x in (-0.09, 0.09):
        s.dur(tore(0.055, 0.005, (x, ye + 0.075, z + 0.055), 28, 6, rot=(0, 0, math.pi / 2)), tore(0.055, 0.005, (x, ye + 0.075, z + 0.055), 10, 4, rot=(0, 0, math.pi / 2)), mat_sangle, 4, "poitrine", G)
    s.dur(tube([(0.125, ye - 0.05, z + 0.03), (0.13, ye + 0.22, z + 0.04), (0.145, ye + 0.46, z + 0.06)], [0.007, 0.004, 0.002], 8), None, MAT["polymere"], 4, "poitrine", G)



# --- Armures dures -------------------------------------------------------------------------------

def coque_casque(r, centre, garder, epaisseur, deforme=None, fin=True):
    """Morceau d'ellipsoïde creux ; garder(direction) choisit les faces."""
    seg, rangs = (220, 130) if fin else (30, 18)
    s_, f_ = ellipsoide((1, 1, 1), (0, 0, 0), seg, rangs)
    garde = []
    for q in f_:
        c_ = V((0, 0, 0))
        for i_ in q:
            c_ += V(s_[i_])
        if garder(c_.normalized()):
            garde.append(q)
    pts = []
    for p in s_:
        p = V(p)
        q = V((p.x * r[0], p.y * r[1], p.z * r[2]))
        pts.append((deforme(q) if deforme else q) + V(centre))
    utiles = sorted({i_ for q in garde for i_ in q})
    n = {a: b for b, a in enumerate(utiles)}
    o = A.objet("cc", [pts[i_] for i_ in utiles], [tuple(n[i_] for i_ in q) for q in garde])
    if epaisseur:
        A.mod(o, "SOLIDIFY", thickness=epaisseur, offset=-1.0)
        A.appliquer(o)
    return o


def az_lat(d):
    """Azimut (0 devant) et latitude, en degrés."""
    return math.degrees(math.atan2(d.x, -d.z)), math.degrees(math.asin(max(-1.0, min(1.0, d.y))))


def morceau(s, r, centre, garder, ep, mat, couche, deforme=None, triangles=300, lisse_=True, groupe="casque", arrondi=0.002):
    hd = coque_casque(r, centre, garder, ep, deforme, True)
    if arrondi:
        hd = A.remailler(hd, arrondi, 9)
    ld = A.alleger(A.copie(hd), triangles)
    return s.o.piece(hd, ld, mat, "tete", couche, groupe)


def armure(homme, egide=False):
    s = Soldat("soldat_%s_%s" % ("egide" if egide else "composite", "h" if homme else "f"), homme, muscle=0.78 if homme else 0.68,
               poids=0.5 if homme else 0.48, taille=1.80 if homme else 1.71)
    matieres()
    j, ye, yt = s.j, s.ye, s.taille
    P, Q = (MAT["ceramique"], MAT["acier_sombre"]) if egide else (MAT["acier"], MAT["acier_sombre"])
    T = MAT["combi"] if egide else MAT["gris_tissu"]
    e = 0.013 if egide else 0.007  # épaisseur des plaques
    d0 = 0.020 if egide else 0.015  # écart au corps
    s.uniforme(T, 0.045, 0.007, 2.5, 3400)
    s.gants(MAT["gant_noir"])
    s.bottes(MAT["cuir_noir"], 0.225)
    # Ceinture abdominale souple.
    s.plaque([(V((0, yt - 0.03, 0)), V((0, 1, 0))), (V((0, ye - 0.12, 0)), V((0, -1, 0)))], 0.012, 0.006, MAT["cordura_noire"], 1, lissage=30,
             triangles=360, ilot=(0, yt + 0.1, -0.2))
    av, ar = V((0, 0, -1)), V((0, 0, 1))
    larg = 0.165 if homme else 0.150
    for sx in (1, -1):
        cx = V((sx, 0, 0))
        # Pectoraux, séparés par un sillon.
        s.plaque([(V((0.005 * sx, 0, 0)), cx), (V((larg * sx, 0, 0)), -cx), (V((0, 0, 0)), av), (V((0, ye - 0.155, 0)), V((0.18 * sx, 1, 0)).normalized()),
                  (V((0, ye + 0.012, 0)), V((0, -1, 0))), (V((larg * sx, ye - 0.085, 0)), V((-0.9 * sx, -0.5, 0)).normalized())],
                 d0 + 0.010, e + 0.004, P, 3, "poitrine", 200, 26, ilot=(0.09 * sx, ye - 0.08, -0.2))
        # Omoplates.
        s.plaque([(V((0.004 * sx, 0, 0)), cx), (V((larg * sx, 0, 0)), -cx), (V((0, 0, 0)), ar), (V((0, ye - 0.20, 0)), V((-0.25 * sx, 1, 0)).normalized()),
                  (V((0, ye + 0.02, 0)), V((0, -1, 0)))], d0 + 0.004, e, P, 3, "poitrine", 180, 26, ilot=(0.09 * sx, ye - 0.08, 0.2))
        # Côtes, en lames inclinées.
        for k in range(3):
            y = yt + 0.075 + k * 0.052
            s.plaque([(V((0.105 * sx, y, 0)), V((0.35 * sx, 1, 0)).normalized()), (V((0.105 * sx, y + 0.046, 0)), V((-0.35 * sx, -1, 0)).normalized()),
                      (V((0.100 * sx, 0, 0)), cx), (V((0, 0, 0.075)), av)], d0, e * 0.8, Q, 2, "colonne" if k < 2 else "poitrine", 90, 22, ilot=(0.2 * sx, y + 0.05, -0.02))
    # Abdomen en lames.
    for k in range(3):
        y = yt + 0.018 + k * 0.058
        s.plaque([(V((0, y, 0)), V((0, 1, 0))), (V((0, y + 0.052, 0)), V((0, -1, 0))), (V((0, 0, 0)), av),
                  (V((0.098, 0, 0)), V((-1, 0, 0))), (V((-0.098, 0, 0)), V((1, 0, 0)))], d0 + 0.003 + 0.002 * k, e, P if k != 1 else Q, 2, "colonne", 110, 26,
                 ilot=(0, y + 0.026, -0.2))
        s.plaque([(V((0, y, 0)), V((0, 1, 0))), (V((0, y + 0.050, 0)), V((0, -1, 0))), (V((0, 0, 0)), ar),
                  (V((0.080, 0, 0)), V((-1, 0, 0))), (V((-0.080, 0, 0)), V((1, 0, 0)))], d0 + 0.002, e, Q, 2, "colonne", 90, 26, ilot=(0, y + 0.026, 0.2))
    # Gorgerin.
    s.plaque([(V((0, ye + 0.035, 0)), V((0, 1, -0.10)).normalized()), (V((0, ye + 0.115, 0)), V((0, -1, 0.05)).normalized()), (V((0.085, 0, 0)), V((-1, 0, 0))),
              (V((-0.085, 0, 0)), V((1, 0, 0)))], d0 + 0.012, e, Q, 3, "poitrine", 220, 20, ilot=(0, ye + 0.08, -0.08))
    for c, sx in COTES:
        axe = (j["avant" + c] - j["bras" + c]).normalized()
        dehors = V((sx * 0.75, 0.66, 0))
        dehors = (dehors - axe * dehors.dot(axe)).normalized()
        # Épaulières : deux lames bombées.
        for k in range(3 if egide else 2):
            base = j["bras" + c] + axe * (0.004 + 0.052 * k) + dehors * 0.012
            g = 1.18 if egide else 1.0
            r = V((0.076 * g, 0.074 * g, 0.082 * g)) * (1.0 - 0.07 * k)
            m = A.repere(base, V((0, 0, 1)), dehors)

            def garder(q, k=k):
                return q.y > -0.12 and (q.x * sx * (1 if True else 0)) > -0.75
            hd = A.remailler(coque_casque(r, (0, 0, 0), garder, e, None, True), 0.0022, 4)
            ld = A.alleger(coque_casque(r, (0, 0, 0), garder, e, None, False), 170)
            for o in (hd, ld):
                for v_ in o.data.vertices:
                    v_.co = A.B(m @ A.J(v_.co))
                o.data.update()
            s.o.piece(hd, ld, P if k != 1 else Q, "bras" + c, 4 - k, "corps")
            if k == 0:
                # Bande de reconnaissance, d'un seul côté.
                ab_ = A.arbre(hd)
                pts = [m @ (V((math.sin(a), math.cos(a), 0)) * 0.2) for a in [math.radians(-80 + 160 * q / 12) for q in range(13)]]
                pts = [s.pose(q_, base - q_, 0.0, ab_)[0] for q_ in pts]
                if c == "D":
                    s.detail(A.ruban(ab_, pts, 0.016, 0.0012, 0.012, 0.0004), MAT["ambre"], 4)
        s.plaque_membre("bras" + c, "avant" + c, 0.50, 0.86, dehors, 86, d0, e, P, 2, "bras" + c, triangles=110)
        s.plaque_membre("avant" + c, "main" + c, 0.14, 0.86, dehors + V((0, 0, -0.35)), 100, d0 - 0.002, e, P, 2, "avant" + c, triangles=190)
        s.plaque_membre("avant" + c, "main" + c, 0.30, 0.74, dehors + V((0, 0, -0.35)), 38, d0 + 0.006, e, Q, 3, "avant" + c, triangles=90)
        # Coudière.
        cou_ = j["avant" + c]
        arriere = V((sx * 0.35, 0.05, 0.95)).normalized()
        m = A.repere(cou_ + arriere * 0.030, arriere, -axe)
        s.dur(A.transformer(ellipsoide((0.042, 0.050, 0.030), (0, 0, 0), 36, 20), m), A.transformer(ellipsoide((0.042, 0.05, 0.03), (0, 0, 0), 10, 6), m), Q, 3, "avant" + c)
        # Jambes.
        f = V((sx * 0.45, 0, -0.9))
        s.plaque_membre("cuisse" + c, "tibia" + c, 0.03, 0.27, V((sx, 0, -0.25)), 62, d0 + 0.008, e, P, 3, "cuisse" + c, triangles=130)
        s.plaque_membre("cuisse" + c, "tibia" + c, 0.24, 0.80, f, 74, d0, e, P, 2, "cuisse" + c, triangles=220)
        s.plaque_membre("cuisse" + c, "tibia" + c, 0.30, 0.66, f, 30, d0 + 0.006, e * 0.8, Q, 3, "cuisse" + c, triangles=80)
        s.plaque_membre("tibia" + c, "pied" + c, 0.13, 0.80, V((sx * 0.12, 0, -1)), 82, d0 + 0.004, e, P, 2, "tibia" + c, triangles=220)
        s.plaque_membre("tibia" + c, "pied" + c, 0.20, 0.62, V((sx * 0.2, 0, 1)), 66, d0 + 0.002, e, Q, 2, "tibia" + c, triangles=130)
        # Dessus du pied.
        ch = j["pied" + c]
        m = A.repere(V((ch.x + 0.004 * sx, 0.062, ch.z - 0.115)), V((0, 1, -0.55)), V((0, 0.5, -1)))
        r = (0.050, 0.075, 0.030)
        s.dur(A.transformer(ellipsoide(r, (0, 0, 0), 36, 20), m), A.transformer(ellipsoide(r, (0, 0, 0), 12, 6), m), P, 3, "pied" + c)
        # Lampe d'épaule ambrée.
        if c == "G":
            p = V((0.115 * sx, ye - 0.005, -0.10))
            p, n = s.pose(p + V((0, 0, -0.4)), (0, 0, 1), 0.030)
            m = A.repere(p, V((n.x * 0.3, 0, -1)))
            s.dur(A.transformer(boite((0.040, 0.026, 0.030), (0, 0, 0), 0.005, 3), m), A.transformer(boite((0.04, 0.026, 0.03), (0, 0, 0), 0.003, 1), m), MAT["polymere"], 4, "poitrine")
            s.lueur(A.transformer(boite((0.026, 0.014, 0.004), (0, 0, 0.016), 0.001, 1), m), "poitrine")
    # Écusson de poitrine, bandes de repérage.
    for c, sx in COTES:
        q = j["bras" + c]
        if egide:
            p, n = s.pose((0.075 * sx, ye - 0.05, -0.8), (0, 0, 1), 0.032)
            m = A.repere(p, n)
            s.lueur(A.transformer(boite((0.050, 0.005, 0.003), (0, 0, 0), 0.001, 1, rot=(0, 0, 0.35 * sx)), m), "poitrine")
    s.genoux(P, MAT["sangle_noire"], 3, 1.1 if egide else 1.0)
    s.ceinturon(MAT["cordura_noire"], MAT["sangle_noire"], True)
    s.etui(MAT["cordura_noire"], MAT["sangle_noire"])
    if egide:
        casque_egide(s)
        dorsale(s)
    else:
        casque_composite(s)
        sac(s, MAT["cordura_noire"], MAT["sangle_noire"])
    return s


def casque_composite(s):
    haut, (lx, zd, zf), oreille = s.tete_repere()
    zc = (zd + zf) / 2 - 0.004
    c = V((0, haut - 0.118, zc))
    r = (lx + 0.036, 0.152, (zf - zd) / 2 + 0.036)

    def menton(q):
        q = q.copy()
        if q.y < 0:
            t = min(1.0, -q.y / r[1])
            q.x *= 1 - 0.30 * t * t
            if q.z < 0:
                q.z *= 1 - 0.10 * t
        q.y = max(q.y, -0.128)
        return q

    def coque(d):
        a, l = az_lat(d)
        return l > -58 and not (abs(a) < 66 - max(0.0, -l) * 0.6 and -24 < l < 16)

    def visiere(d):
        a, l = az_lat(d)
        return abs(a) < 72 and -29 < l < 21
    morceau(s, r, c, coque, 0.009, MAT["acier"], 1, menton, 700)
    morceau(s, tuple(x - 0.004 for x in r), c, visiere, 0.004, MAT["verre"], 2, menton, 260, arrondi=0)
    # Crête, renforts, mentonnière.
    r2 = tuple(x + 0.004 for x in r)
    morceau(s, r2, c, lambda d: abs(d.x) < 0.17 and az_lat(d)[1] > 24, 0.008, MAT["acier_sombre"], 2, menton, 150)
    morceau(s, r2, c, lambda d: az_lat(d)[1] < -30 and az_lat(d)[1] > -52 and abs(az_lat(d)[0]) < 50, 0.010, MAT["acier_sombre"], 2, menton, 150)
    for sx in (1, -1):
        m = A.repere(c + V((sx * (r[0] - 0.002), -0.012, 0.022)), V((sx, 0, 0)))
        s.dur(A.transformer(cylindre(0.034, 0.030, 0.020, (0, 0, 0), 40, rot=(math.pi / 2, 0, 0), biseau=0.005), m),
              A.transformer(cylindre(0.034, 0.03, 0.02, (0, 0, 0), 12, rot=(math.pi / 2, 0, 0), biseau=0.004), m), MAT["acier_sombre"], 3, "tete", "casque")
        m2 = A.repere(c + V((sx * r[0] * 0.66, r[1] * 0.52, -r[2] * 0.66)), V((sx * 0.4, 0.25, -1)))
        s.dur(A.transformer(boite((0.034, 0.022, 0.026), (0, 0, 0), 0.005, 3), m2), A.transformer(boite((0.034, 0.022, 0.026), (0, 0, 0), 0.003, 1), m2), MAT["polymere"], 3, "tete", "casque")
        s.lueur(A.transformer(boite((0.022, 0.012, 0.004), (0, 0, 0.0135), 0.001, 1), m2), "tete", "casque")


def casque_egide(s):
    haut, (lx, zd, zf), oreille = s.tete_repere()
    zc = (zd + zf) / 2 - 0.004
    c = V((0, haut - 0.115, zc))
    r = (lx + 0.044, 0.162, (zf - zd) / 2 + 0.046)

    def forme(q):
        q = q.copy()
        if q.y < 0:
            t = min(1.0, -q.y / r[1])
            q.x *= 1 - 0.28 * t * t
            if q.z < 0:
                q.z -= 0.012 * t
        q.y = max(q.y, -0.135)
        # Arêtes tendues : la courbe se rapproche d'un prisme.
        q.x = math.copysign(min(abs(q.x), r[0] * 0.93), q.x)
        return q

    def v_(a, l, m=0.0):
        """Visière en V."""
        b = abs(a)
        return b < 70 + m and -6 - m - max(0.0, 32 - b) * 0.75 < l < 17 + m - b * 0.10
    morceau(s, r, c, lambda d: az_lat(d)[1] > -58 and not v_(*az_lat(d)), 0.013, MAT["ceramique"], 1, forme, 760)
    morceau(s, tuple(x - 0.007 for x in r), c, lambda d: v_(*az_lat(d), 6.0), 0.004, MAT["verre"], 2, forme, 260, arrondi=0)
    r2 = tuple(x + 0.005 for x in r)
    for sx in (1, -1):
        morceau(s, r2, c, lambda d: 0.16 < d.x * sx < 0.62 and az_lat(d)[1] > 26, 0.010, MAT["ceramique"], 2, forme, 130)
        morceau(s, r2, c, lambda d: d.x * sx > 0.55 and -44 < az_lat(d)[1] < 14 and abs(az_lat(d)[0]) > 74 and abs(az_lat(d)[0]) < 140, 0.012, MAT["acier_sombre"], 2, forme, 130)
        # Fente lumineuse sous la visière.
        pts = []
        for k in range(9):
            a = math.radians(14 + k * 6.5)
            l = math.radians(-9 - max(0.0, 32 - math.degrees(a)) * 0.75)
            d = V((math.sin(a) * math.cos(l) * sx, math.sin(l), -math.cos(a) * math.cos(l)))
            pts.append(forme(V((d.x * (r[0] + 0.0015), d.y * (r[1] + 0.0015), d.z * (r[2] + 0.0015)))) + c)
        s.lueur(tube(pts, 0.0022, 5), "tete", "casque")
    morceau(s, r2, c, lambda d: abs(d.x) < 0.10 and az_lat(d)[1] > 20, 0.008, MAT["acier_sombre"], 2, forme, 120)
    morceau(s, r2, c, lambda d: -54 < az_lat(d)[1] < -36 and abs(az_lat(d)[0]) < 42, 0.012, MAT["acier_sombre"], 2, forme, 130)


def dorsale(s):
    """Unité d'énergie de l'armure Égide."""
    ye = s.ye
    z = max(p[2] for p in s.c.v[:13380] if abs(p[1] - (ye - 0.15)) < 0.03 and abs(p[0]) < 0.1) + 0.045
    G = "sac"
    s.dur(boite((0.21, 0.30, 0.075), (0, ye - 0.10, z + 0.045), 0.022, 4), boite((0.21, 0.30, 0.075), (0, ye - 0.1, z + 0.045), 0.016, 1), MAT["ceramique"], 3, "poitrine", G)
    s.dur(boite((0.10, 0.22, 0.035), (0, ye - 0.09, z + 0.095), 0.010, 4), boite((0.10, 0.22, 0.035), (0, ye - 0.09, z + 0.095), 0.007, 1), MAT["acier_sombre"], 4, "poitrine", G)
    for sx in (1, -1):
        f = lambda n, b: cylindre(0.032, 0.032, 0.25, (0.115 * sx, ye - 0.11, z + 0.060), n, biseau=b)
        s.dur(f(36, 0.010), f(10, 0.008), MAT["acier_sombre"], 4, "poitrine", G)
        for k in range(3):
            f = lambda n, m: tore(0.033, 0.004, (0.115 * sx, ye - 0.18 + k * 0.07, z + 0.060), n, m)
            s.detail(f(36, 8), MAT["metal"], 4, G)
        s.dur(tube([(0.115 * sx, ye + 0.01, z + 0.06), (0.12 * sx, ye + 0.075, z + 0.02), (0.10 * sx, ye + 0.09, z - 0.06)], 0.009, 10),
              tube([(0.115 * sx, ye + 0.01, z + 0.06), (0.12 * sx, ye + 0.075, z + 0.02), (0.10 * sx, ye + 0.09, z - 0.06)], 0.009, 5), MAT["sangle_noire"], 4, "poitrine", G)
    for k in range(4):
        s.lueur(boite((0.060, 0.010, 0.004), (0, ye - 0.155 + k * 0.042, z + 0.1135), 0.001, 1), "poitrine", G)


# --- Civils -------------------------------------------------------------------------------------------

def civil(homme):
    s = Soldat("civil_" + ("h" if homme else "f"), homme, muscle=0.78 if homme else 0.68, poids=0.5 if homme else 0.48, taille=1.80 if homme else 1.71)
    matieres()
    j, yt = s.j, s.taille
    cle = "h" if homme else "f"
    # Pantalon puis veste, simulés à part.
    pantalon = vetement(s.c, cle + "_civil_bas", s.peau, 0.10, 0.009, 1.6, bas=0.12)
    veste = vetement(s.c, cle + "_civil_haut", s.peau, 0.26, 0.026, 2.4, ceinture=False)
    s.ab_tenue = A.arbre(pantalon)
    for o, plans, mat, n, couche, groupe in (
            (pantalon, [(V((0, yt + 0.02, 0)), V((0, -1, 0))), (V((0, 0.095, 0)), V((0, 1, 0)))], MAT["jean"], 1700, 0, "bas"),
            (veste, [(V((0, yt - 0.10, 0)), V((0, 1, 0)))], MAT["veste"], 2600, 1, "haut")):
        hd = A.subdiviser(A.copie(o, "hd"), 1)
        ld = A.alleger(A.copie(o, "ld"), n)
        for q in (hd, ld):
            A.couper(q, plans)
            A.mod(q, "SOLIDIFY", thickness=0.004, offset=1.0) if q is hd else None
            A.appliquer(q)
        s.o.piece(hd, ld, mat, "corps", couche, groupe)
        o.hide_render = True
    ab = A.arbre(veste)
    # Fermeture, col, bas de veste.
    pts = [s.pose((0.004, yt - 0.05 + k * (j["cou"].y - 0.03 - yt + 0.05) / 12, -0.6), (0, 0, 1), 0.002, ab)[0] for k in range(13)]
    s.detail(A.ruban(ab, pts, 0.012, 0.004, 0.02, 0.003), MAT["metal"], 1, "haut")
    from forge import loft, orienter

    def ourlet(n):
        an = []
        for y, e_ in ((-0.112, -0.004), (-0.114, 0.004), (-0.104, 0.007), (-0.066, 0.007), (-0.056, 0.002), (-0.058, -0.004)):
            l = []
            for i_ in range(n):
                a = math.tau * i_ / n
                d = V((math.sin(a), 0, -math.cos(a)))
                r_ = A.rayon(ab, V((0, yt - 0.075, 0)) + d * 0.5, -d)
                q = r_[0] if r_ else d * 0.18
                l.append(V((q.x, yt + y, q.z)) + d * e_)
            an.append(l)
        return orienter(loft(an, False, False))
    s.dur(ourlet(72), ourlet(24), MAT["cotele"], 2, "corps", "haut")
    cou_ = j["cou"]

    def col(n):
        an = []
        for dy, e_ in ((-0.045, 0.020), (-0.010, 0.016), (0.030, 0.019), (0.034, 0.025), (0.030, 0.030), (-0.010, 0.029), (-0.045, 0.034)):
            l = []
            for i_ in range(n):
                a = math.tau * i_ / n
                d = V((math.sin(a), 0, -math.cos(a)))
                c_ = V((0, cou_.y + 0.010, cou_.z + 0.004))
                r_ = A.rayon(s.ab_peau, c_, d)
                q = c_ + d * ((r_[0] - c_).length if r_ else 0.07)
                ouvert = max(0.0, math.cos(a)) ** 6
                l.append(q + d * e_ + V((0, dy - 0.012 - 0.030 * max(0.0, math.cos(a)) - 0.022 * ouvert, 0)))
            an.append(l)
        return orienter(loft(an, False, False))
    s.dur(col(60), col(18), MAT["cotele"], 2, "corps", "haut")
    for sx in (1, -1):
        p, n = s.pose((0.10 * sx, yt - 0.01, -0.6), (0, 0, 1), 0.002, ab)
        q, n2 = s.pose((0.135 * sx, yt + 0.09, -0.6), (0, 0, 1), 0.002, ab)
        s.detail(A.ruban(ab, [p, p.lerp(q, 0.5), q], 0.012, 0.004, 0.015, 0.001), MAT["cotele"], 1, "haut")
    # Mains nues.
    for c, sx in COTES:
        m, a = j["main" + c], j["avant" + c]
        axe = (m - a).normalized()
        g = A.copie(s.peau, "main")
        A.couper(g, [(m - axe * 0.05, axe), (V((0.3 * sx, 0, 0)), V((sx, 0, 0)))])
        s.o.piece(A.subdiviser(A.copie(g), 1), A.alleger(g, 620), MAT["peau_main"], "corps", 1, "peau")
        for q in s.o.pieces[-1:]:
            q["groupe"] = "peau"
    s.bottes(MAT["basket"], 0.115)
    return s


# --- Têtes -------------------------------------------------------------------------------------------------

VISAGES = {
    "h1": (True, {"head/head-square": 0.5, "chin/chin-width-incr": 0.4, "nose/nose-hump-incr": 0.35}, 0.25, {"caucasian": 1.0}),
    "h2": (True, {"head/head-oval": 0.7, "nose/nose-width3-incr": 0.3, "mouth/mouth-lowerlip-volume-incr": 0.3}, 0.10, {"african": 1.0}),
    "h3": (True, {"head/head-rectangular": 0.6, "chin/chin-prominent-incr": 0.3}, 0.55, {"asian": 0.6, "caucasian": 0.4}),
    "f1": (False, {"head/head-oval": 0.5, "chin/chin-width-decr": 0.3}, 0.08, {"caucasian": 1.0}),
    "f2": (False, {"head/head-diamond": 0.4, "cheek/l-cheek-bones-incr": 0.5, "cheek/r-cheek-bones-incr": 0.5}, 0.10, {"african": 1.0}),
    "f3": (False, {"head/head-round": 0.4, "nose/nose-scale-depth-decr": 0.3}, 0.35, {"asian": 1.0}),
}


def tete(nom):
    homme, details, vieux, origines = VISAGES[nom]
    s = Soldat("tete_" + nom, homme, muscle=0.78 if homme else 0.68, poids=0.5 if homme else 0.48, taille=1.80 if homme else 1.71)
    matieres()
    base = s.c
    autre = C.Corps(homme=1.0 if homme else 0.0, muscle=0.7, poids=0.5, taille=1.80 if homme else 1.71, vieux=vieux, origines=origines, details=details)
    # Même cou, même squelette : seule la tête change.
    w = base.w[:, C.NOMS_OS.index("tete")].copy()
    noms = base.groupes
    for f, g in zip(base.faces, noms):
        if g.startswith("helper"):
            w[f] = 1.0 if ("eye" in g or "lash" in g) else w[f]
    dec = base.j["tete"] - autre.j["tete"]
    t = w * w * (3 - 2 * w)
    base.v = base.v + (autre.v + dec - base.v) * t[:, None]
    v, f, _, _ = base.partie(["body"])
    A.supprimer(s.peau)
    s.peau = A.objet("peau", v, f)
    s.ab_peau = A.arbre(s.peau)
    haut, (lx, zd, zf), oreille = s.tete_repere()
    # Repères du visage.
    yeux = []
    for g in ("helper-r-eye", "helper-l-eye"):
        ve, _, _, _ = base.partie([g])
        yeux.append(((ve.max(axis=0) + ve.min(axis=0)) / 2, (ve[:, 0].max() - ve[:, 0].min()) / 2))
    s.yeux = yeux
    oy = float(yeux[0][0][1])
    ox = abs(float(yeux[0][0][0]))
    col = s.j["cou"].y - 0.035
    tete_ = A.copie(s.peau, "tete")
    A.couper(tete_, [(V((0, col, 0)), V((0, 1, 0))), (V((0.074, col + 0.03, 0)), V((-0.85, 0.53, 0))), (V((-0.074, col + 0.03, 0)), V((0.85, 0.53, 0)))])
    ld = A.alleger(A.copie(tete_), 3000)
    hd = A.subdiviser(tete_, 2)

    def grain(p, n):
        return p + n * (0.00022 * noise.noise(p * 520) + 0.00025 * noise.noise(p * 210) + 0.0003 * noise.noise(V((p.x * 60, p.y * 260, p.z * 60))) * vieux)
    A.deplacer(hd, grain)
    bouche = None
    s.o.piece(hd, ld, matiere_peau("peau_" + nom, homme, haut, oy, ox, s.nez, vieux), "corps", 0, "peau")
    for (centre, r), sx in zip(yeux, (1, -1)):
        centre = V(centre)
        f_ = lambda a, b: ellipsoide((r, r, r), centre, a, b)
        s.o.piece(A.objet("o", *f_(48, 32)), A.objet("ol", *f_(12, 8)), matiere_oeil("oeil_%d" % sx, centre, r), "tete", 1, "yeux")
    cheveux(s, homme, haut, lx, zd, zf, oy)
    return s


def matiere_peau(nom, homme, haut, oy, ox, nez, vieux):
    """Teint neutre : le jeu le multiplie par la couleur de peau."""
    k = A.Noeuds(nom)
    geo = k.n("SeparateXYZ", k.n("TexCoord", sortie=3))
    # Repère de Blender : x inchangé, y = -z du jeu (voir atelier.B), z = hauteur.
    bx, by, bz = (geo.node.outputs[i] for i in range(3))
    x = k.math("ABSOLUTE", bx)
    signe = A.B((0, 0, -1)).y
    av = k.math("MULTIPLY", by, signe)  # positif devant
    c = (0.80, 0.78, 0.76)

    def tache(cx, cy, cz, r, ry=None):
        d = k.n("VectorMath", k.n("CombineXYZ", k.math("DIVIDE", k.math("SUBTRACT", x, cx), r), k.math("DIVIDE", k.math("SUBTRACT", bz, cy), ry or r),
                                  k.math("DIVIDE", k.math("SUBTRACT", av, cz), r * 1.6)), operation="LENGTH", sortie=1)
        return k.math("SUBTRACT", 1.0, k.lisse(d, 0.35, 1.0))
    avant = -nez
    rouge = k.math("ADD", k.math("MULTIPLY", tache(ox * 1.15, oy - 0.038, avant - 0.03, 0.036), 0.55), k.math("MULTIPLY", tache(0, oy - 0.040, avant, 0.020), 0.6), borne=True)
    rouge = k.math("ADD", rouge, k.math("MULTIPLY", tache(0.078, oy - 0.01, avant - 0.11, 0.04), 0.6), borne=True)
    c = k.melange(k.math("MULTIPLY", rouge, k.n("MapRange", k.bruit(60.0, 4.0), 0.3, 0.7, 0.6, 1.0)), c, (0.84, 0.58, 0.52))
    # Lèvres.
    levre = tache(0.0, oy - 0.073, avant - 0.012, 0.026, 0.0095)
    c = k.melange(k.math("MULTIPLY", levre, 0.85 if not homme else 0.55), c, (0.70, 0.36, 0.33) if not homme else (0.70, 0.46, 0.42))
    # Cernes et paupières.
    c = k.melange(k.math("MULTIPLY", tache(ox, oy - 0.004, avant - 0.03, 0.021, 0.015), 0.30 + 0.3 * vieux), c, (0.52, 0.38, 0.38))
    if homme:
        barbe = k.math("MULTIPLY", tache(0.0, oy - 0.095, avant - 0.035, 0.072, 0.050), k.math("SUBTRACT", 1.0, k.math("MULTIPLY", levre, 1.0)))
        poils = k.lisse(k.bruit(900.0, 2.0, 0.8), 0.45, 0.62)
        c = k.melange(k.math("MULTIPLY", barbe, k.math("ADD", 0.22, k.math("MULTIPLY", poils, 0.42))), c, (0.17, 0.14, 0.13))
    # Sourcils : traits fins et inclinés.
    arc = k.math("ADD", oy + 0.0175, k.math("MULTIPLY", k.math("SUBTRACT", x, ox), 0.09))
    arc = k.math("SUBTRACT", arc, k.math("MULTIPLY", k.math("POWER", k.math("DIVIDE", k.math("SUBTRACT", x, ox * 1.05), 0.022), 2.0), 0.0032))
    dy = k.math("ABSOLUTE", k.math("SUBTRACT", bz, arc))
    ep = 0.0048 if homme else 0.0040
    masque = k.math("MULTIPLY", k.math("SUBTRACT", 1.0, k.lisse(dy, ep * 0.45, ep * 1.25)), k.math("MULTIPLY", k.lisse(x, ox - 0.021, ox - 0.013), k.math("SUBTRACT", 1.0, k.lisse(x, ox + 0.016, ox + 0.028))))
    masque = k.math("MULTIPLY", masque, k.lisse(av, avant - 0.075, avant - 0.06))
    v = k.n("Mapping", k.n("TexCoord", sortie=3), (0, 0, 0), (0, 0.9, 0.0), (1100, 200, 300))
    masque = k.math("MULTIPLY", masque, k.math("ADD", 0.45, k.math("MULTIPLY", k.lisse(k.bruit(1.0, 2.0, 0.5, v), 0.35, 0.6), 0.55)))
    c = k.melange(k.math("MULTIPLY", masque, 0.92), c, (0.075, 0.055, 0.045))
    # Ligne des cils.
    cils = k.math("SUBTRACT", tache(ox, oy, avant - 0.03, 0.0165, 0.0085), 0.0, borne=True)
    creux = k.math("SUBTRACT", 1.0, k.n("AmbientOcclusion", Distance=0.008, samples=8, sortie=1), borne=True)
    c = k.melange(k.math("MULTIPLY", k.math("MULTIPLY", cils, 1.6, borne=True), k.lisse(creux, 0.30, 0.65)), c, (0.05, 0.035, 0.03))
    # Cuir chevelu : naissance des cheveux.
    h_ = k.math("ADD", k.math("MULTIPLY", k.math("SUBTRACT", bz, oy + 0.066), 0.80), k.math("MULTIPLY", k.math("SUBTRACT", avant - 0.022, av), 0.60))
    cote_ = k.math("MULTIPLY", k.lisse(k.math("SUBTRACT", avant - 0.088, av), 0.0, 0.012), k.lisse(k.math("SUBTRACT", bz, oy + 0.004), 0.0, 0.012))
    nuque = k.math("MULTIPLY", k.lisse(k.math("SUBTRACT", avant - 0.135, av), 0.0, 0.015), k.lisse(k.math("SUBTRACT", bz, oy - 0.058), 0.0, 0.015))
    ras = k.math("MAXIMUM", k.lisse(h_, -0.004, 0.012), k.math("MAXIMUM", cote_, nuque))
    ras = k.math("MULTIPLY", ras, k.math("SUBTRACT", 1.0, k.math("MULTIPLY", k.lisse(x, 0.074, 0.078), k.lisse(k.math("SUBTRACT", oy + 0.03, bz), 0.0, 0.01))))
    c = k.melange(k.math("MULTIPLY", ras, k.math("ADD", 0.35, k.math("MULTIPLY", k.lisse(k.bruit(800.0, 2.0, 0.8), 0.4, 0.62), 0.45))), c, (0.12, 0.09, 0.08))
    # Marbrures, grains de beauté.
    c = k.melange(1.0, c, k.n("CombineColor", *[k.n("MapRange", k.bruit(35.0, 5.0, 0.65), 0.3, 0.7, 0.90, 1.08)] * 3), "MULTIPLY")
    c = k.melange(k.math("MULTIPLY", k.lisse(k.bruit(170.0, 1.0), 0.76, 0.80), 0.5), c, (0.30, 0.18, 0.14))
    c = k.melange(k.math("MULTIPLY", k.lisse(creux, 0.2, 0.9), 0.55), c, (0.42, 0.20, 0.17))
    large = k.n("AmbientOcclusion", Distance=0.10, samples=8, sortie=1)
    rug = k.n("MapRange", k.bruit(90.0, 3.0), 0.3, 0.7, 0.42, 0.60)
    rug = k.math("SUBTRACT", rug, k.math("MULTIPLY", levre, 0.12))
    return fin_matiere(k, c, k.n("CombineColor", large, rug, 0.0), rug)


def matiere_oeil(nom, centre, r):
    k = A.Noeuds(nom)
    p = k.n("VectorMath", k.n("TexCoord", sortie=3), tuple(A.B(centre)), operation="SUBTRACT")
    d = k.n("VectorMath", k.n("VectorMath", p, operation="NORMALIZE"), tuple(A.B((0, 0, -1))), operation="DOT_PRODUCT", sortie=1)
    a = k.math("ARCCOSINE", d)
    c = k.melange(k.lisse(k.bruit(400.0, 3.0), 0.55, 0.7), (0.72, 0.70, 0.68), (0.66, 0.50, 0.47))
    iris = k.melange(k.n("MapRange", k.bruit(900.0, 2.0), 0.3, 0.7, 0.0, 1.0), (0.10, 0.065, 0.035), (0.24, 0.16, 0.085))
    c = k.melange(k.math("SUBTRACT", 1.0, k.lisse(a, 0.47, 0.51)), c, (0.03, 0.022, 0.018))
    c = k.melange(k.math("SUBTRACT", 1.0, k.lisse(a, 0.40, 0.46)), c, iris)
    c = k.melange(k.math("SUBTRACT", 1.0, k.lisse(a, 0.17, 0.20)), c, (0.004, 0.004, 0.005))
    return fin_matiere(k, c, (0.9, 0.12, 0.0, 1.0), 0.12)


def fin_matiere(k, c, orm, rug):
    g = k.t.nodes.new("ShaderNodeGroup")
    g.node_tree = A._mode()
    if isinstance(orm, tuple):
        orm = k.n("RGB") if False else k.n("CombineColor", *orm[:3])
    p = k.n("BsdfPrincipled", c, 0.0, rug)
    a = k.n("MixShader", k.math("GREATER_THAN", g.outputs[0], 0.5), p, k.n("Emission", c, 1.0))
    b = k.n("MixShader", k.math("GREATER_THAN", g.outputs[0], 1.5), a, k.n("Emission", orm, 1.0))
    k.n("OutputMaterial", b)
    return k.m


def matiere_cheveux():
    k = A.Noeuds("cheveux")
    att = k.n("Attribute", sortie=0, attribute_name="meche")
    occ = k.n("AmbientOcclusion", Distance=0.012, samples=6, sortie=1)
    c = k.melange(att, (0.42, 0.42, 0.42), (1.0, 1.0, 1.0))
    c = k.melange(k.lisse(occ, 0.85, 0.35), c, (0.18, 0.18, 0.18))
    return fin_matiere(k, c, k.n("CombineColor", occ, 0.52, 0.0), 0.5)


def meches(o, sommet, force, bords=None, finesse=1.0):
    """Creuse des mèches qui partent du sommet du crâne."""
    import numpy as np_
    teintes = []

    def f(p, n):
        d = p - sommet
        a = math.atan2(d.x, d.z)
        q = V((math.sin(a) * 26 * finesse, math.cos(a) * 26 * finesse, d.length * 9))
        w = noise.noise(q) * 0.55 + noise.noise(q * 2.7) * 0.3 + noise.noise(q * 7.0) * 0.25
        teintes.append(max(0.0, min(1.0, 0.5 + w * 0.8)))
        i_ = len(teintes) - 1
        return p + n * w * force * (bords[i_] if bords and i_ < len(bords) else 1.0)
    A.deplacer(o, f)
    a = o.data.attributes.new("meche", "FLOAT", "POINT")
    a.data.foreach_set("value", teintes)
    return o


def cheveux(s, homme, haut, lx, zd, zf, oy):
    mat = matiere_cheveux()
    sommet = V((0, haut, (zd + zf) / 2 + 0.03))
    centre = V((0, oy + 0.025, (zd + zf) / 2 + 0.005))
    ab = A.arbre(s.peau)
    # Bord de la chevelure : azimut (0 devant) -> latitude, en degrés.
    bord = ((0, 30), (30, 29), (48, 21), (60, 8), (72, -14), (82, -16), (90, 2), (112, 0), (124, -24), (150, -40), (180, -42))

    def limite(a):
        a = abs((a + 180) % 360 - 180)
        for (a0, l0), (a1, l1) in zip(bord[:-1], bord[1:]):
            if a <= a1:
                t = (a - a0) / (a1 - a0)
                return l0 + (l1 - l0) * t * t * (3 - 2 * t)
        return bord[-1][1]

    def calotte(ep, seg, rangs, pente=4.0, marge=0.0):
        pts, fc = [], []
        for k in range(rangs + 1):
            for i_ in range(seg):
                a = 360 * i_ / seg
                l0 = limite(a) + (2.0 * math.sin(a * 0.9) + 1.2 * math.sin(a * 0.37)) * (1 if seg > 60 else 0)
                l = math.radians(l0 + (89.0 - l0) * k / rangs)
                d = V((math.sin(math.radians(a)) * math.cos(l), math.sin(l), -math.cos(math.radians(a)) * math.cos(l)))
                r_ = A.rayon(ab, centre, d)
                p = r_[0] if r_ else centre + d * 0.1
                p = V((max(-lx, min(lx, p.x)), p.y, p.z))
                t = min(1.0, k / rangs * pente)
                pts.append(p + d * (0.0006 + ep * t * (2 - t) + marge * t))
        for k in range(rangs):
            for i_ in range(seg):
                b = (i_ + 1) % seg
                fc.append((k * seg + i_, (k + 1) * seg + i_, (k + 1) * seg + b, k * seg + b))
        fc.append(tuple(rangs * seg + i_ for i_ in range(seg)))
        o = A.objet("calotte", pts, fc)
        # Le maillage léger se tasserait en le lissant : le crâne passerait au travers.
        return A.lisser(o, 3) if seg > 60 else o
    ep = 0.008 if homme else 0.010
    fondu = [min(1.0, 0.12 + (i_ // 300) / 110 * 3.0) for i_ in range(300 * 111)]
    s.o.piece(meches(calotte(ep, 300, 110, 2.4), sommet, 0.0020, fondu, 2.2), calotte(ep, 48, 14, 2.4, 0.0025), mat, "tete", 2, "cheveux_courts")
    # Cheveux longs : carré pour les femmes, coupe dense pour les hommes.
    s.o.piece(meches(calotte(0.016, 300, 110, 2.2), sommet, 0.0040, fondu, 1.6), calotte(0.016, 44, 13, 2.2, 0.0025), mat, "tete", 3, "cheveux_longs")
    if not homme:
        def carre(n, m_, ep):
            an = []
            for k in range(m_ + 1):
                t = k / m_
                y = oy + 0.060 - t * 0.185
                an.append([V((math.sin(a) * (lx - 0.002 + 0.019 * min(1.0, t * 4) ** 0.7 + 0.006 * math.sin(math.pi * t) - 0.006 * t), y + 0.012 * math.cos(a) * t,
                              centre.z + 0.004 - math.cos(a) * ((zf - zd) / 2 - 0.003 + 0.018 * min(1.0, t * 4) ** 0.7 - 0.014 * t)))
                           for a in [math.radians(74 + 212 * i_ / n) for i_ in range(n + 1)]])
            pts = [p for l in an for p in l]
            fc = [(k * (n + 1) + i_, (k + 1) * (n + 1) + i_, (k + 1) * (n + 1) + i_ + 1, k * (n + 1) + i_ + 1) for k in range(m_) for i_ in range(n)]
            o = A.objet("carre", pts, fc)
            A.mod(o, "SOLIDIFY", thickness=ep, offset=0.0)
            A.appliquer(o)
            return o
        s.o.piece(meches(carre(260, 70, 0.010), sommet, 0.0045, None, 1.6), carre(22, 7, 0.010), mat, lambda p: poids_carre(s, p), 3, "cheveux_longs")


def poids_carre(s, p):
    w = np.zeros(len(C.NOMS_OS))
    w[C.NOMS_OS.index("tete")] = 1.0
    return w


def exporter(s, sortie, taille=2048):
    s.finir(sortie, taille)
    A.exporter(os.path.join(sortie, s.nom + ".glb"), s.c, C.NOMS_OS, C.PARENTS, s.o.sorties + s.o.poser_nus(C.NOMS_OS))


TOUS = {}
for _s, _h in (("h", True), ("f", False)):
    TOUS["soldat_treillis_" + _s] = lambda h=_h: treillis(h)
    TOUS["soldat_composite_" + _s] = lambda h=_h: armure(h)
    TOUS["soldat_egide_" + _s] = lambda h=_h: armure(h, True)
    TOUS["civil_" + _s] = lambda h=_h: civil(h)
for _n in VISAGES:
    TOUS["tete_" + _n] = lambda n=_n: tete(n)

if __name__ == "__main__":
    os.makedirs(sys.argv[1], exist_ok=True)
    for nom_, fabrique in TOUS.items():
        if len(sys.argv) < 3 or nom_ in sys.argv[2:]:
            exporter(fabrique(), sys.argv[1], int(os.environ.get("VIGIE_TAILLE", "2048")))
            print("fait :", nom_, flush=True)
