"""Soldats en treillis et civils, hommes et femmes. Les armures dures sont dans armures.py.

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
from gravure import graver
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
                      triangles=200, nom="membre", arrondi=0.0022, lissage=14, centre=None, grave=None, arete=None):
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
        if arete:  # pli central, comme une tôle emboutie
            h_, l_ = arete
            for o in (hd, ld):
                A.deplacer(o, lambda p, n: p + d * h_ * max(0.0, 1 - abs((p - a - dec).dot(cote)) / l_) * max(0.0, (p - a).dot(d) > 0))
        if grave is not None:
            m_ = a.lerp(b, (t0 + t1) / 2)
            k_ = {c_: (v_(m_, d, cote, axe) if callable(v_) else v_) for c_, v_ in grave.items()}
            graver(hd, plans[:4], **k_)
        return self.o.piece(hd, ld, mat, os_, couche)

    def plaque(self, plans, decal, epaisseur, mat, couche, poids="corps", triangles=260, lissage=14, arrondi=0.0024,
               ilot=None, groupe="corps", grave=None, bords=None):
        hd, ld = A.coquille(self.buste, plans, decal, epaisseur, arrondi, lissage, triangles, "plaque", ilot)
        if grave is not None:
            graver(hd, plans if bords is None else bords, **grave)
        return self.o.piece(hd, ld, mat, poids, couche, groupe)

    def dur(self, forme_hd, forme_ld, mat, couche, poids="bloc", groupe="corps", lisse=True, bande=False):
        """`bande` : sangle, dont le dessus a besoin de sommets pour que l'usure reste sur les bords."""
        hd = A.objet("dur", *forme_hd, lisse=lisse)
        if bande:
            A.subdiviser(hd, 3, True)
        return self.o.piece(hd, A.objet("dur_l", *(forme_ld or forme_hd)), mat, poids, couche, groupe)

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
                     A.objet("p", *A.transformer(boite((l, h, e), (0, 0, 0), min(0.010, e * 0.33), 2), m)), mat, poids, couche, groupe)
        if rabat:
            hr = h * rabat
            forme = ((l + 0.005, hr, e + 0.007), (0, h / 2 - hr / 2 + 0.002, 0.0015))
            self.o.piece(A.souple(A.transformer(boite(*forme, 0.007, 3), m), 0.0012, 60, graine + 3),
                         A.objet("r", *A.transformer(boite(*forme, 0.006, 1), m)), mat, poids, couche + 1, groupe)
        if boucle:
            s = [boite((l * 0.26, h * 0.72, 0.004), (0, h * 0.10, e / 2 + 0.006), 0.0012, 2),
                 boite((l * 0.36, 0.016, 0.008), (0, -h * 0.02, e / 2 + 0.008), 0.0025, 2)]
            for k, f in enumerate(s):
                q = A.objet("s", *A.transformer(f, m))
                if k == 1:  # la boucle dépasse
                    petite = A.objet("sl", *A.transformer(boite((l * 0.36, 0.016, 0.008), (0, -h * 0.02, e / 2 + 0.008), 0.002, 1), m))
                    self.o.piece(q, petite, MAT["polymere"], poids, couche + 2, groupe)
                    continue
                q.data.materials.append(mat_sangle)
                self.o.pieces.append({"hd": q, "ld": None, "poids": poids, "couche": couche + 1, "groupe": groupe})

    def molle(self, ab, x0, x1, ys, z, mat, couche, largeur=0.022):
        """Sangles horizontales cousues tous les 38 mm."""
        for y in ys:
            pts = [self.pose((x0 + (x1 - x0) * k / 8, y, z * 3), (0, 0, -z), 0.0, ab)[0] for k in range(9)]
            q = A.subdiviser(A.reunir("molle", [A.ruban(ab, pts, largeur, 0.0024, 0.012, 0.0006)]), 2, True)
            q.data.materials.append(mat)
            self.o.pieces.append({"hd": q, "ld": None, "poids": "corps", "couche": couche, "groupe": "corps"})

    def detail(self, forme, mat, couche, groupe="corps", bande=False):
        """Relief présent seulement en haute définition."""
        q = A.objet("detail", *forme)
        if bande:
            A.subdiviser(q, 3, True)
        q.data.materials.append(mat)
        self.o.pieces.append({"hd": q, "ld": None, "poids": "", "couche": couche, "groupe": groupe})
        return q

    def lueur(self, forme, os_, groupe="corps"):
        """Petite surface lumineuse, sans texture."""
        self.o.nus.append((A.objet("lueur", *forme), "lumiere", os_, groupe))

    # --- Bases communes ---


    def uniforme(self, mat, ampleur=0.15, large=0.012, raideur=1.2, triangles=9500):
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
            ld = A.alleger(A.copie(g), 1300)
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
            ld = A.alleger(A.copie(p), 900)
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
                                     for a in [math.tau * k / 24 for k in range(25)]], 0.022, 0.005, 0.02, 0), MAT["sangle_noire"], 1, bande=True)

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
                self.dur(f, None, mat_sangle, 2, "corps", bande=True)

    def ceinturon(self, mat, mat_sangle, poches=True):
        y = self.taille - 0.01
        tour = [(0.26 * math.sin(a), y - 0.012 * math.cos(a), -0.26 * math.cos(a)) for a in [math.tau * i / 36 for i in range(37)]]
        f = A.ruban(self.ab_tenue, tour, 0.052, 0.008, 0.03, 0.003)
        self.dur(f, A.ruban(self.ab_tenue, tour, 0.052, 0.008, 0.06, 0.003), mat, 2, "corps", bande=True)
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
            self.dur(A.ruban(self.ab_tenue, pts, 0.030, 0.004, 0.03, 0.002), None, mat_sangle, 2, "corps", bande=True)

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
        "camo": A.matiere("camo", OLIVE, 0.92, grain=0.25, camo=[(KAKI, 0.54), (BRUN, 0.57), (NUIT, 0.64)], camo_echelle=15, salete=0.55, terre=0.5, eclaircir=0.18),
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
        "gilet": A.matiere("gilet", A.srgb("#e2601a"), 0.80, grain=0.6, salete=0.75, terre=0.2, eclaircir=0.15, variation=0.10),
        "reflet": A.matiere("reflet", A.srgb("#b9c0c4"), 0.34, 0.35, grain=0.3, salete=0.6),
        "laine": A.matiere("laine", A.srgb("#7a4a24"), 0.95, trame=900.0, trame_force=0.9, grain=0.6, salete=0.6, eclaircir=0.3, variation=0.18),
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
        s.dur(*A.sangle(s.ab, s.ab_tenue, pts, 0.060, 0.013), corde, 3, "corps", bande=True)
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
        s.detail(A.sangle(s.ab, s.ab_tenue, [p - axe * 0.026, p + axe * 0.026], 0.045, 0.003, 0.004, 0.002)[0], MAT["ambre"], 0, bande=True)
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
    s.o.piece(A.remailler(coque(96, 40, 0.010), 0.002, 3), A.alleger(coque(44, 15, 0.010), 1100), MAT["casque"], "tete", 1, G)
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
        s.dur(A.ruban(s.ab_peau, pts, 0.013, 0.003, 0.012, 0.002), A.ruban(s.ab_peau, pts, 0.013, 0.003, 0.03, 0.002), MAT["sangle"], 1, "tete", G, bande=True)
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
    s.dur(A.ruban(ab, sangle, 0.022, 0.003, 0.02, 0.001), A.ruban(ab, sangle, 0.022, 0.003, 0.06, 0.001), MAT["sangle_noire"], 2, "tete", G, bande=True)


def sac(s, mat, mat_sangle, petit=False):
    ye, yt = s.ye, s.taille
    G = "sac"
    z = max(p[2] for p in s.c.v[:13380] if abs(p[1] - (ye - 0.15)) < 0.03 and abs(p[0]) < 0.1) + 0.055
    for k, (t, c_, b) in enumerate((((0.27, 0.34, 0.13), (0, ye - 0.14, z + 0.06), 0.045), ((0.20, 0.17, 0.06), (0, ye - 0.21, z + 0.145), 0.024),
                                    ((0.075, 0.19, 0.085), (0.155, ye - 0.19, z + 0.055), 0.028), ((0.075, 0.19, 0.085), (-0.155, ye - 0.19, z + 0.055), 0.028))):
        s.o.piece(A.souple(boite(t, c_, b, 4), 0.006, 16, k * 3.0, 2), A.objet("sl", *boite(t, c_, b * 0.9, 2)), mat, "poitrine", 3 if k == 0 else 4, G)
    ab = A.arbre(s.o.pieces[-4]["hd"])
    for x in (-0.075, 0.075):
        pts = [(x, ye + 0.05, z + 0.02), (x, ye + 0.045, z + 0.13), (x, ye - 0.08, z + 0.2), (x, ye - 0.3, z + 0.2)]
        s.detail(A.ruban(ab, pts, 0.024, 0.003, 0.015, 0.001), mat_sangle, 3, G, bande=True)
        s.detail(boite((0.032, 0.022, 0.012), (x, ye - 0.06, z + 0.132), 0.003, 2), MAT["polymere"], 3, G)
    r = cylindre(0.052, 0.052, 0.29, (0, ye + 0.075, z + 0.055), 36, rot=(0, 0, math.pi / 2), biseau=0.014)
    s.o.piece(A.souple(r, 0.004, 24, 5.0, 2), A.objet("rl", *cylindre(0.052, 0.052, 0.29, (0, ye + 0.075, z + 0.055), 18, rot=(0, 0, math.pi / 2), biseau=0.01)), MAT["gris_tissu"],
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
    adoucir_bord(o, 14 if fin else 1)
    if epaisseur:
        A.mod(o, "SOLIDIFY", thickness=epaisseur, offset=-1.0)
        A.appliquer(o)
    return o


def adoucir_bord(o, passes):
    """Efface l'escalier laissé par le choix des faces."""
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(o.data)
    voisins = {}
    for a in bm.edges:
        if a.is_boundary:
            for v, w in (a.verts, reversed(a.verts)):
                voisins.setdefault(v, []).append(w)
    for _ in range(passes):
        neuf = {v: v.co * 0.5 + sum((w.co for w in l), V((0, 0, 0))) * (0.5 / len(l)) for v, l in voisins.items() if len(l) == 2}
        for v, c in neuf.items():
            v.co = c
    bm.to_mesh(o.data)
    bm.free()
    o.data.update()


def az_lat(d):
    """Azimut (0 devant) et latitude, en degrés."""
    return math.degrees(math.atan2(d.x, -d.z)), math.degrees(math.asin(max(-1.0, min(1.0, d.y))))




# --- Civils -------------------------------------------------------------------------------------------

def tour_taille(ab, y, n=48, ecart=0.0):
    """Tour du buste vu de l'intérieur : les manches ne gênent pas."""
    o = V((0, y, 0.012))
    l = []
    for i in range(n):
        a = math.tau * i / n
        d = V((math.sin(a), 0, -math.cos(a)))
        t = A.rayon(ab, o, d)
        l.append((t[0] - o).length if t else 0.16)
    for _ in range(2):
        l = [max(l[i], (l[i - 1] + l[i] * 2 + l[(i + 1) % n]) / 4) for i in range(n)]
    pts = [o + V((math.sin(math.tau * i / n), 0, -math.cos(math.tau * i / n))) * (l[i] + ecart) for i in range(n)]
    return pts


def bande_taille(ab, y, h, ep, ecart, n):
    """Bande fermée autour du buste : (sommets, faces)."""
    from forge import loft, orienter
    dehors = lambda i: V((math.sin(math.tau * i / n), 0, -math.cos(math.tau * i / n)))
    an = []
    base = [tour_taille(ab, y + dy, n) for dy in (-h / 2, h / 2)]
    for k, e_ in ((0, 0.0), (0, ecart + ep), (1, ecart + ep), (1, 0.0)):
        an.append([p + dehors(i) * e_ for i, p in enumerate(base[k])])
    return orienter(loft(an, False, False))


def manteau(s, veste, pantalon):
    """Pans du manteau : fendus devant, tombant à mi-cuisse, et grosse écharpe."""
    from forge import loft, orienter
    j, yt = s.j, s.taille
    y0, y1 = yt + 0.020, j["tibiaD"].y + 0.120
    ab_v, ab_p = A.arbre(veste), A.arbre(pantalon)

    def pans(n, rangs):
        an = []
        for k in range(rangs + 1):
            t = k / rangs
            y = y0 + (y1 - y0) * t
            l = []
            for i_ in range(n):
                a = 0.035 + (math.tau - 0.07) * i_ / (n - 1)
                d = V((math.sin(a), 0, -math.cos(a)))
                o = V((0, max(y, yt - 0.30), 0.012))
                # La veste est vue de l'intérieur (les manches gênent), le pantalon de l'extérieur.
                q = [(r_[0] - o).dot(d) for r_ in (A.rayon(ab_v, V((0, max(y, yt - 0.045), 0.012)), d), A.rayon(ab_p, o + d * 0.5, -d)) if r_]
                l.append(max(q) if q else 0.17)
            for _ in range(5 if t > 0.1 else 2):
                l = [l[0]] + [(l[i_ - 1] + l[i_] * 2 + l[i_ + 1]) / 4 for i_ in range(1, n - 1)] + [l[-1]]
            ligne = []
            for i_, r_ in enumerate(l):
                a = 0.035 + (math.tau - 0.07) * i_ / (n - 1)
                pli = math.sin(a * 9 + 1.3 * math.sin(a * 2)) * 0.011 * t + math.sin(a * 23) * 0.0025 * t
                r_ = r_ + 0.010 + 0.030 * t + pli
                ligne.append(V((math.sin(a) * r_, y + 0.010 * t * math.sin(a * 3), 0.012 - math.cos(a) * r_)))
            an.append(ligne)
        return loft(an, False, False, False)

    def poids(p):
        import numpy as np
        w = np.zeros(len(C.NOMS_OS))
        t = 0.97 * max(0.0, min(1.0, (yt - 0.05 - p.y) / 0.13))  # la cuisse levée emporte le pan
        d = 1 / (1 + math.exp(-p.x / 0.022))
        w[C.NOMS_OS.index("bassin")] = 1 - t
        w[C.NOMS_OS.index("cuisseD")] = t * d
        w[C.NOMS_OS.index("cuisseG")] = t * (1 - d)
        return w
    hd, ld = A.objet("pans", *pans(120, 30)), A.objet("pans_l", *pans(36, 7))
    A.subdiviser(hd, 1)
    for q in (hd, ld):
        A.mod(q, "SOLIDIFY", thickness=0.007, offset=1.0)
        A.appliquer(q)
    s.o.piece(hd, ld, MAT["veste"], poids, 2, "haut")
    # Ceinture nouée et boutons.
    ab = A.arbre(veste)
    s.dur(bande_taille(ab, yt + 0.030, 0.048, 0.007, 0.010, 72), bande_taille(ab, yt + 0.030, 0.048, 0.007, 0.010, 24), MAT["cotele"], 3, "corps", "haut", bande=True)
    for k in range(4):
        for sx in (1, -1):
            p, n = s.pose((0.045 * sx, yt + 0.10 + k * 0.075, -0.6), (0, 0, 1), 0.005, ab)
            m = A.repere(p, n)
            s.dur(A.transformer(cylindre(0.011, 0.011, 0.006, (0, 0, 0), 20, rot=(math.pi / 2, 0, 0), biseau=0.002), m),
                  A.transformer(cylindre(0.011, 0.011, 0.006, (0, 0, 0), 6, rot=(math.pi / 2, 0, 0), biseau=0.001), m), MAT["cotele"], 3, "corps", "haut")


def echarpe(s, rayon_cou, axe_col):
    """Deux tours de laine et un pan qui tombe sur la poitrine."""
    ab = s.ab_veste
    for k, (y, e_, r, ph) in enumerate(((-0.010, 0.030, 0.026, 0.0), (0.022, 0.024, 0.023, 1.3))):
        def tour(n, m, fin):
            pts = []
            for i_ in range(n + 1):
                a = math.pi + math.tau * i_ / n  # la couture est dans la nuque
                q = rayon_cou(a) + e_
                pts.append(axe_col + V((math.sin(a) * q, y - 0.030 * max(0.0, math.cos(a)) + 0.006 * math.sin(a * 3 + ph), -math.cos(a) * q)))
            f = tube(pts, [r * (1 + (0.10 * math.sin(i_ * math.tau / n * 7 + ph) if fin else 0)) for i_ in range(n + 1)], m)
            return f
        s.o.piece(A.souple(tour(48, 20, True), 0.0030, 42, k * 4.0, 1), A.objet("ec", *tour(18, 7, False)), MAT["laine"], "corps", 3 + k, "fixe")
    # Pan qui tombe sur la poitrine : profil lissé, pour ne pas suivre chaque pli.
    ys = [axe_col.y - 0.050 - 0.030 * k for k in range(12)]
    z = [s.pose((0.050, y, -0.6), (0, 0, 1), 0.0, ab)[0].z for y in ys]
    for _ in range(6):
        z = [z[0]] + [min(z[k], (z[k - 1] + z[k + 1]) / 2) for k in range(1, len(z) - 1)] + [z[-1]]

    def pan(n, m):
        pas = max(1, (len(ys) - 1) // n)
        an = []
        for k in range(0, len(ys), pas):
            l = 0.040 + 0.006 * math.sin(k * 0.9)
            c = V((0.045 + 0.003 * k, ys[k], z[k] - 0.016))
            an.append([c + V((math.cos(a) * l, 0, math.copysign(abs(math.sin(a)) ** 0.6, math.sin(a)) * 0.010 + 0.004 * math.sin(math.cos(a) * 6))) for a in [math.tau * q / m for q in range(m)]])
        from forge import loft, orienter
        return orienter(loft(an))
    s.o.piece(A.souple(pan(11, 24), 0.0025, 40, 9.0, 1), A.objet("pan", *pan(5, 8)), MAT["laine"], "corps", 3, "fixe")


def chantier(s, veste):
    """Gilet à haute visibilité, bandes réfléchissantes, radio et sacoches à outils."""
    j, ye, yt = s.j, s.ye, s.taille
    lg = 0.150 if s.homme else 0.136
    plans = [(V((0, yt - 0.060, 0)), V((0, 1, 0)))]
    for sx in (1, -1):
        plans += [(V((sx * (lg + 0.062), 0, 0)), V((-sx, 0, 0))), (V((sx * lg, ye - 0.020, 0)), V((-sx, -0.36, 0)).normalized())]
    hd, ld = A.coquille(veste, plans, 0.006, 0.005, 0.0026, 5, 1500, "gilet", (0, yt + 0.15, -0.2))
    s.o.piece(hd, ld, MAT["gilet"], "corps", 2, "fixe")
    ab = A.arbre(veste)
    for y in (yt + 0.010, yt + 0.110):
        s.dur(bande_taille(ab, y, 0.050, 0.002, 0.0135, 72), bande_taille(ab, y, 0.050, 0.002, 0.0195, 26), MAT["reflet"], 3, "corps", "fixe", bande=True)
    ab2 = A.arbre(hd)
    for sx in (1, -1):
        for z in (-1, 1):
            pts = [s.pose((0.088 * sx, y, 0.6 * z), (0, 0, -z), 0.0, ab2)[0] for y in [yt + 0.140 + 0.030 * k for k in range(int((ye - 0.01 - yt - 0.140) / 0.030) + 1)]]
            s.dur(A.ruban(ab2, pts, 0.045, 0.003, 0.015, 0.001), A.ruban(ab2, pts, 0.045, 0.003, 0.05, 0.001), MAT["reflet"], 4, "corps", "fixe", bande=True)
    p, n = s.pose((-0.085, ye - 0.115, -0.6), (0, 0, 1), 0.016, ab2)
    m = A.repere(p, n)
    s.dur(A.transformer(boite((0.050, 0.095, 0.026), (0, 0, 0), 0.006, 3), m), A.transformer(boite((0.050, 0.095, 0.026), (0, 0, 0), 0.004, 1), m), MAT["polymere"], 5, "bloc", "fixe")
    s.dur(tube([p + V((-0.014, 0.04, 0)), p + V((-0.016, 0.15, 0))], 0.0045, 8), None, MAT["polymere"], 5, "poitrine", "fixe")
    y = yt - 0.075
    s.dur(bande_taille(ab, y + 0.022, 0.046, 0.006, 0.012, 72), bande_taille(ab, y + 0.022, 0.046, 0.006, 0.018, 24), MAT["cuir"], 4, "corps", "fixe", bande=True)
    for k, (a, t) in enumerate(((1.25, (0.10, 0.15, 0.045)), (-1.15, (0.085, 0.12, 0.05)))):
        p, n = s.pose((0.6 * math.sin(a), y - 0.055, -0.6 * math.cos(a)), (-math.sin(a), 0, math.cos(a)), 0.022, s.ab_tenue)
        s.poche(p, V((n.x, 0, n.z)).normalized(), t, MAT["cuir"], MAT["sangle"], 5, 0.30, graine=k, groupe="fixe")


def civil(homme, genre=0):
    """genre : 0 blouson, 1 manteau et écharpe, 2 tenue de chantier."""
    s = Soldat("civil" + ("", "2", "3")[genre] + ("_h" if homme else "_f"), homme, muscle=0.78 if homme else 0.68, poids=0.5 if homme else 0.48, taille=1.80 if homme else 1.71)
    matieres()
    j, yt = s.j, s.taille
    cle = "h" if homme else "f"
    # Pantalon puis veste, simulés à part.
    pantalon = vetement(s.c, cle + "_civil_bas", s.peau, 0.10, 0.009, 1.6, bas=0.12)
    veste = vetement(s.c, cle + "_civil_haut", s.peau, 0.26, 0.026, 2.4, ceinture=False)
    s.ab_tenue = A.arbre(pantalon)
    ab = A.arbre(veste)
    s.ab_veste = ab
    cou_ = j["cou"]
    axe_col = V((0, cou_.y + 0.010, cou_.z + 0.004))

    def rayon_cou(a):
        r_ = A.rayon(s.ab_peau, axe_col, V((math.sin(a), 0, -math.cos(a))))
        return (r_[0] - axe_col).length if r_ else 0.07

    def baisse_col(a):
        return -0.012 - 0.030 * max(0.0, math.cos(a)) - 0.022 * max(0.0, math.cos(a)) ** 6

    def sous_col(q):
        """Tissu caché par le col : retiré, sinon il le traverse."""
        d = q - axe_col
        a = math.atan2(d.x, -d.z)
        return d.y > baisse_col(a) - 0.028 and math.hypot(d.x, d.z) < rayon_cou(a) + 0.030 + 0.030 * math.cos(a) ** 2
    veste = A.retirer(veste, sous_col)
    for o, plans, mat, n, couche, groupe in (
            (pantalon, [(V((0, yt - 0.078, 0)), V((0, -1, 0))), (V((0, 0.095, 0)), V((0, 1, 0)))], MAT["jean"], 4200, 0, "bas"),
            # La veste s'arrête sous l'ourlet, qui la recouvre.
            (veste, [(V((0, yt - 0.064, 0)), V((0, 1, 0)))], MAT["veste"], 6000, 1, "haut")):
        hd = A.subdiviser(A.copie(o, "hd"), 1)
        ld = A.alleger(A.copie(o, "ld"), n)
        for q in (hd, ld):
            A.couper(q, plans)
            A.mod(q, "SOLIDIFY", thickness=0.004, offset=1.0) if q is hd else None
            A.appliquer(q)
        s.o.piece(hd, ld, mat, "corps", couche, groupe)
        o.hide_render = True
    # Fermeture, col, bas de veste.
    pts = [s.pose((0.004, yt - 0.05 + k * (j["cou"].y - 0.03 - yt + 0.05) / 12, -0.6), (0, 0, 1), 0.002, ab)[0] for k in range(13)]
    s.detail(A.ruban(ab, pts, 0.012, 0.004, 0.02, 0.003), MAT["metal"], 1, "haut", bande=True)
    from forge import loft, orienter

    def ourlet(n):
        an = []
        for y, e_ in ((-0.112, -0.004), (-0.116, 0.005), (-0.104, 0.010), (-0.066, 0.009), (-0.054, 0.002), (-0.058, -0.004)):
            l = []
            for i_ in range(n):
                a = math.tau * i_ / n
                d = V((math.sin(a), 0, -math.cos(a)))
                # Le plus écarté de la veste et du pantalon.
                q = d * max([r_[0].dot(d) for t_ in (ab, s.ab_tenue) for h_ in (-0.095, -0.075) for r_ in [A.rayon(t_, V((0, yt + h_, 0)) + d * 0.5, -d)] if r_] or [0.18])
                l.append(q)
            for _ in range(2):
                l = [(l[i_ - 1] + l[i_] * 2 + l[(i_ + 1) % n]) / 4 for i_ in range(n)]
            an.append([V((q.x, yt + y, q.z)) + V((math.sin(math.tau * i_ / n), 0, -math.cos(math.tau * i_ / n))) * e_ for i_, q in enumerate(l)])
        return orienter(loft(an, False, False))
    if genre != 1:
        s.dur(ourlet(72), ourlet(24), MAT["cotele"], 2 if genre == 0 else 1, "corps", "haut")

    def col(n):
        an = []
        for dy, e_ in ((-0.045, 0.020), (-0.010, 0.016), (0.030, 0.019), (0.034, 0.025), (0.030, 0.030), (-0.010, 0.030), (-0.045, 0.036)):
            l = []
            for i_ in range(n):
                a = math.tau * i_ / n
                d = V((math.sin(a), 0, -math.cos(a)))
                h_ = dy + baisse_col(a)
                r = rayon_cou(a) + e_
                if e_ > 0.035:
                    # Le bas du col se pose sur la veste, sans la laisser dépasser.
                    t_ = A.rayon(ab, axe_col + d * 0.3 + V((0, h_ + 0.010, 0)), -d)
                    if t_ and abs(d.x) < 0.75:
                        r = max(r, min((V((t_[0].x, 0, t_[0].z)) - V((axe_col.x, 0, axe_col.z))).length + 0.006, r + 0.035))
                l.append((a, h_, r))
            for _ in range(2):
                l = [(a, h_, (l[i_ - 1][2] + r * 2 + l[(i_ + 1) % n][2]) / 4) for i_, (a, h_, r) in enumerate(l)]
            an.append([axe_col + V((math.sin(a) * r, h_, -math.cos(a) * r)) for a, h_, r in l])
        return orienter(loft(an, False, False))
    s.dur(col(60), col(18), MAT["cotele"], 2 if genre == 0 else 1, "corps", "haut")
    if genre == 1:
        manteau(s, veste, pantalon)
        echarpe(s, rayon_cou, axe_col)
    elif genre == 2:
        chantier(s, veste)
    for sx in (1, -1):
        p, n = s.pose((0.10 * sx, yt - 0.01, -0.6), (0, 0, 1), 0.002, ab)
        q, n2 = s.pose((0.135 * sx, yt + 0.09, -0.6), (0, 0, 1), 0.002, ab)
        s.detail(A.ruban(ab, [p, p.lerp(q, 0.5), q], 0.012, 0.004, 0.015, 0.001), MAT["cotele"], 1, "haut", bande=True)
    # Mains nues.
    for c, sx in COTES:
        m, a = j["main" + c], j["avant" + c]
        axe = (m - a).normalized()
        g = A.copie(s.peau, "main")
        A.couper(g, [(m - axe * 0.05, axe), (V((0.3 * sx, 0, 0)), V((sx, 0, 0)))])
        s.o.piece(A.subdiviser(A.copie(g), 1), A.alleger(g, 1600), MAT["peau_main"], "corps", 1, "peau")
        for q in s.o.pieces[-1:]:
            q["groupe"] = "peau"
    s.bottes(MAT["basket"], 0.115)
    return s


def exporter(s, sortie, taille=2048):
    s.finir(sortie, taille)
    A.exporter(os.path.join(sortie, s.nom + ".glb"), s.c, C.NOMS_OS, C.PARENTS, s.o.sorties + s.o.poser_nus(C.NOMS_OS))


TOUS = {}
for _s, _h in (("h", True), ("f", False)):
    TOUS["soldat_treillis_" + _s] = lambda h=_h: treillis(h)
    TOUS["civil_" + _s] = lambda h=_h: civil(h)
    TOUS["civil2_" + _s] = lambda h=_h: civil(h, 1)
    TOUS["civil3_" + _s] = lambda h=_h: civil(h, 2)

if __name__ == "__main__":
    os.makedirs(sys.argv[1], exist_ok=True)
    for nom_, fabrique in TOUS.items():
        if len(sys.argv) < 3 or nom_ in sys.argv[2:]:
            exporter(fabrique(), sys.argv[1], int(os.environ.get("VIGIE_TAILLE", "2048")))
            print("fait :", nom_, flush=True)
