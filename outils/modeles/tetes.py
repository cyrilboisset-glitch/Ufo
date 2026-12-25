"""Têtes des humains : forme MakeHuman (CC0), peau peinte point par point, yeux et cils.

Usage : python outils/modeles/tetes.py <sortie> [noms...]   (VIGIE_CORPS : données MakeHuman,
VIGIE_TAILLE : côté de la texture de couleur, 2048 par défaut)
Écrit <sortie>/tete_<nom>.glb et <sortie>/m_tete_<nom>_{a,n,o}.png :
  a : couleur neutre (le jeu la multiplie par le teint) ; transparence = barbe et cheveux ras
  n : relief (rides, lèvres, cicatrices)
  o : ombre des creux, rugosité, sourcils
Toutes les têtes ont le même dépliage : un motif (grain de peau) peut donc être commun.
"""
import math
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: F401
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from PIL import Image

import atelier as A
import corps as C
from coiffures import Crane, profil_barbe
from visages import VISAGES, cibles

V = Vector
F = np.float32


# --- Bruit ----------------------------------------------------------------------------------------

def _hache(i, j, k):
    h = (i * 374761393 + j * 668265263 + k * 2147483647) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    return h ^ (h >> 16)


GRADIENTS = np.array([[1, 1, 0], [-1, 1, 0], [1, -1, 0], [-1, -1, 0], [1, 0, 1], [-1, 0, 1], [1, 0, -1], [-1, 0, -1],
                      [0, 1, 1], [0, -1, 1], [0, 1, -1], [0, -1, -1], [1, 1, 0], [-1, 1, 0], [0, -1, 1], [0, -1, -1]], F)


def bruit(p, graine=0):
    """Bruit de Perlin (environ -1 à 1) aux points p (n, 3)."""
    b = np.floor(p).astype(np.int64)
    f = (p - b).astype(F)
    w = f * f * f * (f * (f * 6 - 15) + 10)
    r = np.zeros(len(p), F)
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                g = GRADIENTS[_hache(b[:, 0] + dx + graine * 57, b[:, 1] + dy, b[:, 2] + dz) & 15]
                d = g[:, 0] * (f[:, 0] - dx) + g[:, 1] * (f[:, 1] - dy) + g[:, 2] * (f[:, 2] - dz)
                r += d * (w[:, 0] if dx else 1 - w[:, 0]) * (w[:, 1] if dy else 1 - w[:, 1]) * (w[:, 2] if dz else 1 - w[:, 2])
    return r


def nuage(p, echelle, octaves=3, graine=0):
    r, a, t = 0.0, 1.0, 0.0
    for o in range(octaves):
        r = r + bruit(p * (echelle * 2.03 ** o), graine + o * 13) * a
        t += a
        a *= 0.5
    return r / t * 1.5


def lisse(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def bosse(d, r):
    return np.exp(-(d / r) ** 2)


# --- Forme ----------------------------------------------------------------------------------------

def deplier(uv):
    """Place la peau de la tête dans le carré de texture, le visage agrandi."""
    x, y = uv
    if x > 0.63 and 0.13 < y < 0.83:  # visage, crâne et cou
        t = (y - 0.484) / 0.338
        t = t * 1.9 / (1 + 0.9 * abs(t))
        return 0.5 + 0.496 * t, 1 - (0.006 + 0.885 * (x - 0.638) / 0.358)
    if y > 0.86:  # bas du cou, devant
        return 0.02 + (x - 0.235) / 0.30 * 0.58, 1 - (0.905 + (0.988 - y) / 0.125 * 0.085)
    if x > 0.5:  # intérieur de la bouche
        return 0.66 + (x - 0.755) / 0.17 * 0.13, 1 - (0.91 + min(1, max(0, (0.14 - y) / 0.14)) * 0.08)
    return 0.90, 1 - 0.95  # orbites


def trianguler(faces):
    t, coins = [], []
    k = 0
    for f in faces:
        for a in range(1, len(f) - 1):
            t.append((f[0], f[a], f[a + 1]))
            coins.append((k, k + a, k + a + 1))
        k += len(f)
    return np.array(t), np.array(coins)


def normales(v, tri):
    n = np.zeros_like(v)
    c = np.cross(v[tri[:, 1]] - v[tri[:, 0]], v[tri[:, 2]] - v[tri[:, 0]])
    for k in range(3):
        np.add.at(n, tri[:, k], c)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)


def tracer(uv, tri, attributs, taille):
    """Remplit la texture : attributs interpolés (h, w, k) et masque."""
    h = np.zeros((taille, taille, attributs.shape[2]), F)
    m = np.zeros((taille, taille), bool)
    p = np.stack([uv[..., 0] * taille - 0.5, (1 - uv[..., 1]) * taille - 0.5], axis=-1)
    for t in range(len(tri)):
        a, b, c = p[t]
        x0, y0 = np.floor(np.minimum(np.minimum(a, b), c)).astype(int)
        x1, y1 = np.ceil(np.maximum(np.maximum(a, b), c)).astype(int)
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, taille - 1), min(y1, taille - 1)
        d = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        if abs(d) < 1e-9 or x1 < x0 or y1 < y0:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
        w1 = ((gx - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (gy - a[1])) / d
        w2 = ((b[0] - a[0]) * (gy - a[1]) - (gx - a[0]) * (b[1] - a[1])) / d
        w0 = 1 - w1 - w2
        e = -0.02
        ok = (w0 >= e) & (w1 >= e) & (w2 >= e)
        if ok.any():
            q = attributs[t]
            val = w0[ok, None] * q[0] + w1[ok, None] * q[1] + w2[ok, None] * q[2]
            h[gy[ok], gx[ok]] = val
            m[gy[ok], gx[ok]] = True
    return h, m


class Tete:
    def __init__(self, nom, taille=2048):
        A.raz()
        self.nom = nom
        f = self.fiche = VISAGES[nom]
        self.homme = f["homme"]
        self.t = taille
        base = C.Corps(homme=1.0 if self.homme else 0.0, muscle=0.78 if self.homme else 0.68, poids=0.5 if self.homme else 0.48,
                       taille=1.80 if self.homme else 1.71)
        autre = C.Corps(homme=1.0 if self.homme else 0.0, muscle=0.7, poids=0.5, taille=1.80 if self.homme else 1.71,
                        vieux=f["vieux"], origines=f["origines"], details=cibles(f))
        # Même cou, même squelette : seule la tête change.
        w = base.w[:, C.NOMS_OS.index("tete")].copy()
        for q, g in zip(base.faces, base.groupes):
            if g.startswith("helper") and ("eye" in g or "lash" in g):
                w[q] = 1.0
        t = (w * w * (3 - 2 * w))[:, None]
        base.v = base.v + (autre.v + base.j["tete"] - autre.j["tete"] - base.v) * t
        self.c = base
        self.o = A.Ouvrage("tete_" + nom, base)
        col = base.j["cou"][1] - 0.035
        poids = base.w[:, C.NOMS_OS.index("tete")] + base.w[:, C.NOMS_OS.index("cou")]
        v, faces, uv, idx = base.partie(["body"], lambda q: all(base.v[i][1] > col - 0.012 and abs(base.v[i][0]) < 0.098 for i in q)
                                        and any(poids[i] > 0.02 for i in q))
        # Le fond de la bouche ne se voit jamais ; les épaules appartiennent au corps habillé.
        def epaule(q):
            m_ = v[q].mean(axis=0)
            if not self.homme and abs(m_[0]) > 0.046 and m_[1] < col + 0.036:
                return True # sinon la peau perce la tenue quand le bras se lève
            return -0.85 * (abs(m_[0]) - (0.070 if self.homme else 0.056)) + 0.53 * (m_[1] - col - 0.03) < 0
        garde = [k for k, (q, t) in enumerate(zip(faces, uv)) if not epaule(q) and not (0.74 < np.mean([p[0] for p in t]) < 0.94 and np.mean([p[1] for p in t]) < 0.135)
                 or v[q][:, 2].mean() < v[:, 2].min() + 0.045]
        faces, uv = [faces[k] for k in garde], [uv[k] for k in garde]
        utiles = sorted({i for q in faces for i in q})
        rang = {a: b for b, a in enumerate(utiles)}
        v, idx = v[utiles], idx[utiles]
        faces = [[rang[i] for i in q] for q in faces]
        if not self.homme:
            # Bas du cou, caché par le col : rentré d'un centimètre pour ne pas percer la tenue.
            k = lisse(col + 0.060 - v[:, 1], 0, 0.030) * lisse(np.abs(v[:, 0]), 0.040, 0.060)
            v = v.copy()
            v[:, 0] -= np.sign(v[:, 0]) * 0.014 * k
            v[:, 1] -= 0.012 * k
        self.v, self.faces, self.idx = v, faces, idx
        self.uv = np.array([deplier(p) for q in uv for p in q])
        self.tri, self.coins = trianguler(faces)
        self.n = normales(v, self.tri)
        self.uv0_coin = [[tuple(p) for p in q] for q in uv]
        self.uv0_face = [np.mean(q, axis=0) for q in self.uv0_coin]
        self._masques(uv)
        self._reperes()

    def _masques(self, uv):
        """Lèvres et oreilles, d'après les images fournies avec le maillage."""
        d = os.path.join(C.DONNEES, "textures/mpfb_%s.jpg")
        plat = np.array([p for q in uv for p in q])
        self.masque_coin = {}
        for nom in ("lips", "ears"):
            im = np.asarray(Image.open(d % nom).convert("L"), F) / 255
            x = np.clip((plat[:, 0] * im.shape[1]).astype(int), 0, im.shape[1] - 1)
            y = np.clip(((1 - plat[:, 1]) * im.shape[0]).astype(int), 0, im.shape[0] - 1)
            self.masque_coin[nom] = im[y, x]
        self.images = {nom: np.asarray(Image.open(d % nom).convert("L"), F) / 255 for nom in ("lips", "ears")}
        self.uv0 = plat

    def _reperes(self):
        v = self.v
        plat = np.array([i for q in self.faces for i in q])
        self.yeux = []
        for g in ("helper-r-eye", "helper-l-eye"):
            e, _, _, _ = self.c.partie([g])
            self.yeux.append(((e.max(axis=0) + e.min(axis=0)) / 2, (e[:, 0].max() - e[:, 0].min()) / 2))
        self.ex = float(np.mean([abs(y[0][0]) for y in self.yeux]))
        self.ey = float(np.mean([y[0][1] for y in self.yeux]))
        self.ez = float(np.mean([y[0][2] for y in self.yeux]))
        levres = v[plat[self.masque_coin["lips"] > 0.5]]
        self.mx = np.abs(levres[:, 0]).max()
        coin = levres[np.abs(levres[:, 0]) > self.mx - 0.004]
        self.my = coin[:, 1].mean()
        self.mz = float(coin[:, 2].mean())
        self.lh, self.lb = levres[:, 1].max(), levres[:, 1].min()
        face = v[(np.abs(v[:, 0]) < 0.012) & (v[:, 1] > self.my + 0.01) & (v[:, 1] < self.ey)]
        bout = face[face[:, 2].argmin()]
        self.ny, self.nz = float(bout[1]), float(bout[2])
        o = v[plat[self.masque_coin["ears"] > 0.5]]
        self.oz = float(o[:, 2].min())
        self.oy = float(o[:, 1].mean())
        menton = v[(np.abs(v[:, 0]) < 0.01) & (v[:, 1] < self.lb - 0.01) & (v[:, 2] < self.nz + 0.05)]
        self.menton = float(menton[:, 1].min()) if len(menton) else self.lb - 0.04
        self.crane = Crane(v, self.faces, self.ey, self.homme, self.oz, self.fiche.get("front", 0.0))

    def _occlusion(self):
        """Ombre des creux, à deux portées, par sommet."""
        s, f = [V(p) for p in self.v], [tuple(q) for q in self.faces]
        k = len(s)
        for c, r in self.yeux:
            from forge import ellipsoide
            es, ef = ellipsoide((r, r, r), V(c), 16, 10)
            s += es
            f += [tuple(i + k for i in q) for q in ef]
            k = len(s)
        ab = BVHTree.FromPolygons(s, f)
        dirs = []
        for i in range(48):
            z = 1 - 2 * (i + 0.5) / 48
            r = math.sqrt(1 - z * z)
            dirs.append(V((r * math.cos(i * 2.39996), z, r * math.sin(i * 2.39996))))
        court, long_ = np.zeros(len(self.v), F), np.zeros(len(self.v), F)
        for i, (p, n) in enumerate(zip(self.v, self.n)):
            n = V(n)
            p = V(p) + n * 0.0006
            t = c = l = 0.0
            for d in dirs:
                w = d.dot(n)
                if w > 0.05:
                    t += w
                    q = ab.ray_cast(p, d, 0.09)
                    if q[0] is None:
                        c += w
                        l += w
                    else:
                        c += w * min(1.0, q[3] / 0.014)
                        l += w * min(1.0, q[3] / 0.09)
            court[i], long_[i] = c / t, l / t
        self.ab = ab
        return court, long_

    # --- Peinture ----------------------------------------------------------------------------------

    def peindre(self):
        f, t = self.fiche, self.t
        court, long_ = self._occlusion()
        im = {k: i for k, i in self.images.items()}
        tri, coins = self.tri, self.coins
        att = np.concatenate([self.v[tri], self.n[tri], court[tri][..., None], long_[tri][..., None], self.uv0[coins]], axis=2)
        carte, m = tracer(self.uv[coins], tri, att, t)
        self.m = m
        P, N = carte[m][:, :3], carte[m][:, 3:6]
        N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
        ao, large = carte[m][:, 6], carte[m][:, 7]
        u0 = carte[m][:, 8:10]
        visage = (u0[:, 0] > 0.63) & (u0[:, 1] > 0.13)
        bouche = (u0[:, 0] > 0.5) & ~visage & (u0[:, 1] < 0.2)

        def lire(i):
            y, x = (1 - u0[:, 1]) * i.shape[0] - 0.5, u0[:, 0] * i.shape[1] - 0.5
            xi, yi = np.clip(x.astype(int), 0, i.shape[1] - 2), np.clip(y.astype(int), 0, i.shape[0] - 2)
            a, b = x - xi, y - yi
            return (i[yi, xi] * (1 - a) + i[yi, xi + 1] * a) * (1 - b) + (i[yi + 1, xi] * (1 - a) + i[yi + 1, xi + 1] * a) * b
        levres = lisse(lire(im["lips"]), 0.25, 0.75) * visage
        oreilles = lisse(lire(im["ears"]), 0.2, 0.8) * visage
        x, y, z = P[:, 0], P[:, 1], P[:, 2]
        ax = np.abs(x)
        ex, ey, mx, my, ny, nz = self.ex, self.ey, self.mx, self.my, self.ny, self.nz
        rides, homme = f["rides"], self.homme
        devant = lisse(-(z - (self.ez + 0.055)), 0.0, 0.03)  # 1 sur le visage, 0 derrière les tempes

        # Bruits.
        g0, g1, g2 = nuage(P, 28, 3, 1), nuage(P, 95, 3, 2), nuage(P, 330, 2, 3)
        gros = nuage(P, 11, 2, 9)

        def tache(cx, cy, rx, ry=None, cote=None):
            q = ax if cote is None else x * cote
            return bosse(np.hypot((q - cx) / rx, (y - cy) / (ry or rx)), 1.0) * devant

        # --- Relief, en mètres.
        def pli(points, large_, prof, bourrelet=0.35):
            """Sillon le long d'une courbe (repère : |x|, y), effacé à ses deux bouts."""
            q = np.array(points, float)
            for _ in range(3):  # arrondi des angles
                q = np.concatenate([q[:1]] + [np.stack([0.75 * a + 0.25 * b, 0.25 * a + 0.75 * b]) for a, b in zip(q[:-1], q[1:])] + [q[-1:]])
            d = np.full(len(x), 9.0, F)
            le_long = np.zeros(len(x), F)
            for k, (a, b) in enumerate(zip(q[:-1], q[1:])):
                ab = b - a
                s = np.clip(((ax - a[0]) * ab[0] + (y - a[1]) * ab[1]) / max(ab @ ab, 1e-12), 0, 1)
                e = np.hypot(ax - a[0] - s * ab[0], y - a[1] - s * ab[1])
                le_long = np.where(e < d, (k + s) / (len(q) - 1), le_long)
                d = np.minimum(d, e)
            force = np.sin(math.pi * np.clip(0.06 + 0.88 * le_long, 0, 1)) ** 0.7 * (0.8 + 0.35 * g0)
            return (-prof * bosse(d, large_) + prof * bourrelet * bosse(d - large_ * 2.4, large_ * 1.6)) * devant * force
        H = 0.00016 * g1 + 0.00030 * g0
        H += pli([(0.0165, ny + 0.010), (0.024, ny - 0.002), (mx + 0.007, my + 0.012), (mx + 0.011, my - 0.004)], 0.0022, 0.00018 + 0.0011 * rides)
        H += pli([(mx + 0.002, my - 0.001), (mx + 0.006, my - 0.010), (mx + 0.005, my - 0.018)], 0.0018, 0.0002 + 0.0007 * rides)
        for k in range(4):
            yl = ey + 0.041 + 0.0092 * k + 0.0022 * nuage(P * np.array([1, 0.1, 0.1], F), 26, 2, 20 + k)
            H -= (0.00004 + 0.00055 * rides) * bosse(y - yl, 0.0011) * lisse(0.052 - 0.004 * k - ax, 0.0, 0.02) * devant
        H += pli([(0.0065, ey + 0.012), (0.0075, ey + 0.022), (0.0060, ey + 0.031)], 0.0015, 0.0004 * rides + (0.00010 if homme else 0.0))
        for a, l in ((38, 0.013), (14, 0.017), (-10, 0.018), (-34, 0.015)):
            a = math.radians(a)
            o = (ex + 0.0185, ey - 0.002)
            H += pli([o, (o[0] + l * math.cos(a), o[1] + l * math.sin(a))], 0.0008, 0.00045 * rides, 0.2)
        H += pli([(ex - 0.012, ey - 0.0125), (ex, ey - 0.0165), (ex + 0.013, ey - 0.0145)], 0.0012, 0.0001 + 0.00045 * rides)
        for k in range(3):
            yc = self.menton - 0.028 - 0.014 * k
            H -= (0.00012 + 0.0006 * rides) * bosse(y - yc - 0.004 * np.cos(x * 40), 0.0012) * lisse(-(z - self.ez - 0.09), 0, 0.03)
        v_levre = nuage(P * np.array([1.0, 0.12, 0.3], F), 620, 2, 31)
        H += levres * (0.00016 * v_levre) + 0.0002 * bosse(levres - 0.35, 0.25) * (levres > 0.02)
        # Cicatrices : trait en creux, bord gonflé, plus clair.
        cicatrice = np.zeros(len(x), F)
        for (x0, y0), (x1, y1), l in f.get("cicatrices", []):
            a, b = np.array((x0, ey + y0), F), np.array((x1, ey + y1), F)
            ab = b - a
            s = np.clip(((x - a[0]) * ab[0] + (y - a[1]) * ab[1]) / (ab @ ab), 0, 1)
            d = np.hypot(x - a[0] - s * ab[0], y - a[1] - s * ab[1]) + 0.0006 * g1
            c = bosse(d, l) * devant * lisse(np.minimum(s, 1 - s), -0.02, 0.10)
            cicatrice = np.maximum(cicatrice, c)
            H += -0.0006 * c + 0.0004 * bosse(d - l * 1.8, l)
        H[~visage] = 0

        # --- Couleur (linéaire, neutre).
        couleur = np.full((len(x), 3), 0.80, F)

        def teinter(masque, r, v_, b):
            nonlocal couleur
            couleur *= 1 + np.clip(masque, 0, 1)[:, None] * (np.array([r, v_, b], F) - 1)
        rouge = tache(0.043, (ey + my) / 2 - 0.004, 0.026, 0.022) * 0.75 + tache(0, ny, 0.016, 0.012) * 0.9 + tache(0, self.menton + 0.016, 0.016, 0.010) * 0.4
        rouge = np.maximum(rouge, oreilles * 0.85) * (0.75 + 0.5 * g0 + 0.35 * g1)
        teinter(rouge * (0.35 + 0.55 * f["rougeur"]), 1.02, 0.70, 0.66)
        teinter(lisse(y, ey + 0.022, ey + 0.045) * devant * 0.6, 1.0, 0.965, 0.90)
        sous = bosse(np.hypot((ax - ex + 0.002) / 0.017, (y - ey + 0.0125) / 0.0075), 1.0) * devant
        teinter(sous * (0.35 + 0.5 * rides), 0.80, 0.70, 0.74)
        paupiere = bosse(np.hypot((ax - ex) / 0.019, (y - ey - 0.0085) / 0.0075), 1.0) * devant
        teinter(paupiere * 0.55, 0.88, 0.74, 0.70)
        teinter(bosse(np.hypot(ax - ex + 0.0165, y - ey + 0.002), 0.0045) * devant * 0.7, 0.95, 0.66, 0.62)
        # Barbe naissante : ombre bleutée.
        joue = profil_barbe(P, self, 0.004 * g1 + 0.004)
        moustache = lisse(mx + 0.007 - ax, 0, 0.005) * lisse(y - my + 0.002, 0, 0.003) * lisse(ny - 0.0095 - y + 0.12 * ax, 0, 0.004) * (z < self.mz + 0.03)
        barbe = np.maximum(joue, moustache) * (1 - levres) * (1 - 0.55 * bosse(np.hypot((ax - mx * 0.55) / 0.007, (y - self.lb + 0.004) / 0.004), 1)) * visage
        if homme:
            teinter(barbe * 0.55, 0.86, 0.88, 0.95)
        # Lèvres.
        if homme:
            teinter(levres * 0.85, 0.82, 0.62, 0.60)
        else:
            teinter(levres * 0.95, 0.80, 0.50, 0.50)
        teinter(levres * lisse(-v_levre, 0.1, 0.7) * 0.5, 0.80, 0.70, 0.70)
        fente = bosse(np.abs(y - my - 0.0018 * np.cos(x / mx * 3.0) * 0) / 0.0016, 1.0) * lisse(mx + 0.001 - ax, 0, 0.004) * devant
        teinter(fente * lisse(1 - ao, 0.25, 0.6) * 0.9, 0.35, 0.18, 0.17)
        # Taches de rousseur, grains de beauté.
        if f.get("rousseur"):
            zone = tache(0.022, ny + 0.012, 0.042, 0.024) + 0.35 * tache(0, ey + 0.045, 0.05, 0.03)
            for e, s in ((230, 0.34), (420, 0.36)):
                teinter(lisse(nuage(P, e, 1, 40 + int(e)) / 1.5, s, s + 0.14) * lisse(zone + 0.25 * g0, 0.18, 0.7) * f["rousseur"], 0.78, 0.56, 0.42)
        rng = np.random.default_rng(sum(map(ord, self.nom)) * 7919)
        proches = np.nonzero(visage & (devant > 0.9) & (levres < 0.1) & (ao > 0.85))[0]
        for i in rng.choice(proches, 5 + int(6 * rides), replace=False):
            r = rng.uniform(0.0006, 0.0013)
            teinter(lisse(-np.linalg.norm(P - P[i], axis=1), -r * 1.35, -r * 0.6) * rng.uniform(0.4, 0.85), 0.42, 0.27, 0.22)
        for i in rng.choice(proches, int(7 * rides), replace=False):  # taches de l'âge
            r = rng.uniform(0.002, 0.005)
            teinter(lisse(-np.linalg.norm(P - P[i], axis=1) + 0.0012 * g1, -r * 1.2, -r * 0.7) * 0.4, 0.80, 0.66, 0.56)
        teinter(cicatrice, 1.06, 0.92, 0.90)
        # Marbrures, puis ombre rougeâtre des creux.
        couleur *= (1 + 0.075 * g0 + 0.08 * g1 + 0.06 * g2 + 0.06 * gros)[:, None]
        couleur[:, 1:] *= (1 - 0.085 * nuage(P, 55, 3, 60) - 0.05 * nuage(P, 190, 2, 61))[:, None]
        creux = np.clip(1 - ao, 0, 1)[:, None]
        couleur *= 1 - creux * np.array([0.50, 0.72, 0.76], F)
        relief_ = np.clip(-H / 0.0007, 0, 1)[:, None]
        couleur *= 1 - relief_ * np.array([0.10, 0.20, 0.22], F)
        couleur[bouche] = np.array([0.10, 0.035, 0.032], F)
        orbite = ~visage & ~bouche & (u0[:, 1] < 0.86)
        couleur[orbite] = np.array([0.25, 0.10, 0.09], F)

        # --- Rugosité.
        gras = np.maximum(tache(0, ey + 0.045, 0.045, 0.026), np.maximum(tache(0, ny + 0.01, 0.014, 0.03), tache(0, self.menton + 0.014, 0.016, 0.012)))
        rug = 0.60 - 0.12 * gras - 0.10 * levres + 0.05 * barbe * homme + 0.05 * g1 + 0.03 * g2 + 0.05 * relief_[:, 0]

        # --- Poils : sourcils, barbe, cheveux ras.
        carte_p = np.zeros((t, t, 3), F)
        carte_p[m] = P
        self.P, self.carte_p = P, carte_p
        iy, ix = np.nonzero(m)
        self.iy, self.ix = iy, ix
        Pu = np.zeros((t, t, 3), F)
        Pv = np.zeros((t, t, 3), F)
        Pu[:, 1:-1] = (carte_p[:, 2:] - carte_p[:, :-2]) / 2
        Pv[1:-1] = (carte_p[2:] - carte_p[:-2]) / 2
        dedans = m.copy()
        for a in (0, 1):
            for s in (1, -1):
                dedans &= np.roll(m, s, a)
        dedans &= (np.linalg.norm(Pu, axis=2) < 0.003 * 2048 / t) & (np.linalg.norm(Pv, axis=2) < 0.003 * 2048 / t)
        self.Pu, self.Pv, self.dedans = Pu, Pv, dedans
        aire = np.linalg.norm(np.cross(Pu[m], Pv[m]), axis=1) * dedans[m]
        sourcils = np.zeros((t, t), F)
        crin = np.zeros((t, t), F)
        larg = t / 2048
        # Sourcils.
        s = np.clip((ax - (ex - 0.0165)) / 0.0445, 0, 1)
        arc = self.arc_sourcil(s) + f.get("haut_sourcil", 0.0)
        ep = (0.0056 if homme else 0.0040) * (0.55 + 0.45 * lisse(s, 0, 0.12)) * (1 - 0.72 * lisse(s, 0.45, 1.0)) * (0.7 + 0.3 * f["sourcils"])
        e = (y - arc) / ep
        zone = (np.abs(e) < 1) * (ax > ex - 0.0165) * (ax < ex + 0.028) * (devant > 0.5) * (1 - 0.6 * np.abs(e))
        n_ = int(1700 * f["sourcils"] * (1.0 if homme else 0.75))
        i = self._semer(zone * aire, n_, rng)
        si, ei, cote = s[i], e[i], np.sign(x[i])
        mont = np.clip(1.15 - 2.6 * si, -0.05, 1.2) - 0.55 * np.clip(ei, -1, 1) * lisse(si, 0.1, 0.5)
        d = np.stack([cote * (0.35 + 0.75 * lisse(si, 0, 0.35)), mont, 0.25 * np.ones(len(i))], axis=1)
        d += rng.normal(0, 0.16, d.shape)
        self._poils(sourcils, i, d, N, rng.uniform(0.0045, 0.0085, len(i)) * (1.0 if homme else 0.85), 1.0 * larg, rng.uniform(0.65, 1.0, len(i)))
        flou = 0.30 * np.clip(1 - np.abs(e), 0, 1) * (zone > 0) * lisse(s, 0, 0.1) * lisse(1 - s, 0, 0.15) * f["sourcils"]
        # Barbe rasée.
        if homme:
            i = self._semer(barbe * aire, 30000, rng)
            d = np.stack([0.15 * np.sign(x[i]), -np.ones(len(i)), 0.1 * np.ones(len(i))], axis=1) + rng.normal(0, 0.35, (len(i), 3))
            self._poils(crin, i, d, N, rng.uniform(0.0004, 0.0013, len(i)), 0.75 * larg, rng.uniform(0.35, 0.9, len(i)))
        # Cheveux ras, du bord de la chevelure au sommet.
        ras = self.crane.masque(P, 0.012 * g1) * (1 - oreilles) * visage
        i = self._semer(ras * aire, 70000, rng)
        d = self.crane.sens(P[i]) + rng.normal(0, 0.22, (len(i), 3))
        self._poils(crin, i, d, N, rng.uniform(0.0014, 0.0030, len(i)), 0.85 * larg, rng.uniform(0.35, 0.9, len(i)))
        crin_ = np.maximum(crin[m], 0.80 * ras * (1 + 0.2 * g1))
        if homme:
            crin_ = np.maximum(crin_, 0.20 * barbe)
        sourc = np.clip(np.maximum(sourcils[m], flou), 0, 1)
        H += 0.00010 * sourc

        # --- Images.
        a = np.zeros((t, t, 4), F)
        a[m, :3] = np.clip(couleur, 0, 1)
        a[m, 3] = np.clip(crin_, 0, 1)
        o = np.zeros((t, t, 3), F)
        o[m] = np.stack([0.35 * ao + 0.65 * large, np.clip(rug, 0.12, 0.95), sourc], axis=1)
        h = np.zeros((t, t), F)
        h[m] = H
        n = self._normales(h, m)
        self._combler([a, o, n], m)
        self.a, self.o_, self.n_ = a, o, n
        self.levres = levres
        return a, n, o

    def _semer(self, densite, n, rng):
        c = np.cumsum(np.maximum(densite, 0).astype(np.float64))
        return np.minimum(np.searchsorted(c, rng.uniform(0, c[-1], n)), len(densite) - 1)

    def _poils(self, image, i, sens, N, longueur, epaisseur, force):
        """Dessine des poils couchés sur la peau, à partir des points i."""
        t = self.t
        n = N[i]
        d = sens - n * (sens * n).sum(axis=1, keepdims=True)
        d /= np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-9)
        px, py = self.ix[i].astype(np.float64), self.iy[i].astype(np.float64)
        pas_ = 0.00012 * 2048 / t
        etapes = int(math.ceil(longueur.max() / pas_))
        fait = np.zeros(len(i))
        vivant = np.ones(len(i), bool)
        for k in range(etapes):
            a, b = np.clip(px.round().astype(int), 1, t - 2), np.clip(py.round().astype(int), 1, t - 2)
            vivant &= self.dedans[b, a] & (fait <= longueur)
            if not vivant.any():
                break
            q = np.nonzero(vivant)[0]
            Pu, Pv = self.Pu[b[q], a[q]], self.Pv[b[q], a[q]]
            fin = 1 - 0.75 * (fait[q] / longueur[q]) ** 1.5  # le poil s'affine
            x0, y0 = np.floor(px[q]).astype(int), np.floor(py[q]).astype(int)
            for dx in (0, 1, -1) if epaisseur > 0.8 else (0, 1):
                for dy in (0, 1, -1) if epaisseur > 0.8 else (0, 1):
                    r = np.hypot(x0 + dx - px[q], y0 + dy - py[q])
                    c = np.clip(epaisseur * fin + 0.35 - r, 0, 1) * force[q] * np.minimum(1, fin + 0.2)
                    np.maximum.at(image, (np.clip(y0 + dy, 0, t - 1), np.clip(x0 + dx, 0, t - 1)), c.astype(F))
            uu, uv, vv = (Pu * Pu).sum(1), (Pu * Pv).sum(1), (Pv * Pv).sum(1)
            du, dv = (Pu * d[q]).sum(1), (Pv * d[q]).sum(1)
            det = np.maximum(uu * vv - uv * uv, 1e-18)
            gu, gv = (du * vv - dv * uv) / det, (dv * uu - du * uv) / det
            # Un pas d'environ un demi-pixel.
            v_ = np.hypot(gu, gv)
            pas = np.minimum(pas_, 0.7 / np.maximum(v_, 1e-9))
            px[q] += gu * pas
            py[q] += gv * pas
            fait[q] += pas

    def _normales(self, h, m):
        t = self.t
        gx = np.zeros((t, t), F)
        gy = np.zeros((t, t), F)
        gx[:, 1:-1] = (h[:, 2:] - h[:, :-2]) / 2
        gy[1:-1] = (h[2:] - h[:-2]) / 2
        lu, lv = np.linalg.norm(self.Pu, axis=2), np.linalg.norm(self.Pv, axis=2)
        ok = self.dedans & (lu > 1e-7) & (lv > 1e-7)
        n = np.zeros((t, t, 3), F)
        n[..., 2] = 1
        n[ok, 0] = -gx[ok] / lu[ok]
        n[ok, 1] = gy[ok] / lv[ok]
        n[..., :2] = np.clip(n[..., :2], -1.2, 1.2)
        n /= np.linalg.norm(n, axis=2, keepdims=True)
        return n * 0.5 + 0.5

    @staticmethod
    def _combler(images, m):
        """Prolonge les couleurs autour des îlots."""
        m = m.copy()
        for _ in range(14):
            n = np.zeros(m.shape, F)
            s = [np.zeros_like(i) for i in images]
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1)):
                mm = np.roll(m, (dx, dy), (0, 1))
                n += mm
                for a, i in zip(s, images):
                    a += np.roll(i, (dx, dy), (0, 1)) * mm[..., None]
            neuf = ~m & (n > 0)
            for a, i in zip(s, images):
                i[neuf] = a[neuf] / n[neuf][:, None]
            m |= neuf
        for i in images:
            i[~m] = np.median(i[m].reshape(-1, i.shape[2])[::97], axis=0)

    # --- Maillages ----------------------------------------------------------------------------------

    def objet_peau(self):
        o = A.objet("peau", self.v, self.faces)
        c = o.data.uv_layers.new(name="UVMap")
        c.data.foreach_set("uv", self.uv.reshape(-1))
        # Couleur de sommet : rouge = zone de la barbe (sinon crâne), vert = peau fine que la lumière traverse.
        oreille = np.zeros(len(self.v), F)
        plat = np.array([i for q in self.faces for i in q])
        np.maximum.at(oreille, plat, self.masque_coin["ears"])
        x, y, z = self.v.T
        nez = np.exp(-(np.hypot(x / 0.016, (y - self.ny) / 0.014)) ** 2) * (z < self.nz + 0.03)
        bas = 1 - lisse(y - self.ey + 0.004, 0, 0.004) if self.homme else 0 * x
        arriere = lisse(z - (self.oz - 0.004), 0, 0.004)
        col = np.stack([np.clip(bas * (1 - arriere), 0, 1), np.clip(np.maximum(oreille, 0.6 * nez), 0, 1), 0 * x, 0 * x + 1], axis=1)
        k = o.data.color_attributes.new("couleur", "FLOAT_COLOR", "POINT")
        k.data.foreach_set("color", col.astype(F).reshape(-1))
        return o

    def objet_yeux(self):
        """Deux globes : cornée bombée, ombre des paupières en couleur de sommet."""
        ab = BVHTree.FromPolygons([V(p) for p in self.v], [tuple(q) for q in self.faces])
        s, f, uv, col = [], [], [], []
        angles = [0.0, 0.10, 0.17, 0.25, 0.33, 0.41, 0.48, 0.56, 0.68, 0.82, 1.0, 1.2, 1.45]
        seg = 28
        for (c, r), cote in zip(self.yeux, (1, -1)):
            c = V(c)
            k0 = len(s)
            axe = V((0.035 * cote * -1, -0.01, -1)).normalized()
            dx = V((0, 1, 0)).cross(axe).normalized() * -1
            dy = axe.cross(dx).normalized()
            dy = dy if dy.y > 0 else -dy
            for a in angles:
                bombe = 1 + 0.055 * max(0.0, 1 - (a / 0.52) ** 2)
                for i in range(1 if a == 0 else seg):
                    b = math.tau * i / seg
                    d = axe * math.cos(a) + (dx * math.cos(b) + dy * math.sin(b)) * math.sin(a)
                    p = c + d * r * bombe
                    s.append(p)
                    uv.append((0.5 + math.cos(b) * a / 3.2, 0.5 + math.sin(b) * a / 3.2))
                    # Ombre portée par les paupières et l'arcade.
                    libre = tot = 0.0
                    for e in range(40):
                        z = 1 - (e + 0.5) / 40
                        ra = math.sqrt(1 - z * z)
                        q = d * z + (d.cross(V((0, 1, 0))).normalized() * math.cos(e * 2.39996) + d.cross(d.cross(V((0, 1, 0)))).normalized() * math.sin(e * 2.39996)) * ra
                        w = z * (1.0 + 0.7 * q.y)
                        h = ab.ray_cast(p + d * 0.0003, q, 0.03)
                        tot += w
                        libre += w if h[0] is None else w * h[3] / 0.03
                    v_ = libre / tot
                    col.append((v_, v_, v_, 1))
            for i in range(seg):
                f.append((k0, k0 + 1 + (i + 1) % seg, k0 + 1 + i))
            for k in range(len(angles) - 2):
                a, b = k0 + 1 + k * seg, k0 + 1 + (k + 1) * seg
                for i in range(seg):
                    j = (i + 1) % seg
                    f.append((a + i, a + j, b + j, b + i))
        # Faces tournées vers l'extérieur.
        c0 = [V(self.yeux[0][0]), V(self.yeux[1][0])]
        g = []
        for q in f:
            m_ = sum((s[i] for i in q), V()) / len(q)
            n = (s[q[1]] - s[q[0]]).cross(s[q[2]] - s[q[0]])
            c = c0[0] if m_.x > 0 else c0[1]
            g.append(q if n.dot(m_ - c) > 0 else tuple(reversed(q)))
        o = A.objet("yeux", s, g)
        self._habiller(o, uv, col)
        return o

    def objet_cils(self):
        """Bandes de cils du maillage MakeHuman, posées sur la planche de mèches."""
        from coiffures import CILS
        s, f, uv, col = [], [], [], []
        for g in ("r-eyelashes-1", "r-eyelashes-2", "l-eyelashes-1", "l-eyelashes-2"):
            v, fa, t, _ = self.c.partie(["helper-" + g])
            haut = g.endswith("2")
            q = {}
            for a, b in zip(fa, t):
                for i, p in zip(a, b):
                    q[i] = p
            q = np.array([q[i] for i in range(len(v))])
            q = (q - q.min(axis=0)) / (q.max(axis=0) - q.min(axis=0))
            # La racine est du côté de l'œil : profondeur la plus grande.
            racine, bout = v[q[:, 1] < 0.3][:, 2].mean(), v[q[:, 1] > 0.7][:, 2].mean()
            l = q[:, 1] if racine > bout else 1 - q[:, 1]
            x0, y0, x1, y1 = CILS["haut" if haut else "bas"]
            k = len(s)
            s += [V(p) for p in v]
            f += [tuple(i + k for i in p) for p in fa]
            uv += [(x0 + (x1 - x0) * a, 1 - (y0 + (y1 - y0) * b)) for a, b in zip(q[:, 0], l)]
            col += [(0.0, 0.5, 0.3, 0.30)] * len(v)
        o = A.objet("cils", s, f)
        self._habiller(o, uv, col)
        return o

    def arc_sourcil(self, k):
        """Hauteur du sourcil à la fraction k (0 près du nez, 1 vers la tempe)."""
        return self.ey + 0.0172 + (0.0050 if self.homme else 0.0068) * np.sin(np.clip(k, 0, 1) ** 1.15 * 2.55) - 0.0012 * k

    def objet_sourcils(self):
        """Poils des sourcils en petites bandes, par-dessus ceux qui sont peints."""
        from coiffures import COLONNES
        s, f, uv, col = [], [], [], []
        rng = np.random.default_rng(sum(map(ord, self.nom)))
        ab = BVHTree.FromPolygons([V(p) for p in self.v], [tuple(q) for q in self.faces])
        force = self.fiche["sourcils"]
        for cote in (1, -1):
            for _ in range(int(95 * force * (1.0 if self.homme else 0.8))):
                k = rng.uniform(0.0, 0.93)
                ep = (0.0042 if self.homme else 0.0030) * (1 - 0.70 * max(0.0, k - 0.45) / 0.55)
                e = rng.uniform(-1, 0.7)
                x = (self.ex - 0.0155 + 0.0430 * k) * cote
                y = float(self.arc_sourcil(k)) + e * ep * 0.8
                p, n, _, _ = ab.ray_cast(V((x, y, self.nz - 0.05)), V((0, 0, 1)))
                if p is None:
                    continue
                mont = np.clip(1.15 - 2.6 * k, -0.10, 1.2) - 0.5 * e * min(1.0, k * 2.5) + rng.normal(0, 0.12)
                d = V((cote * (0.35 + 0.75 * min(1.0, k * 3)), mont, 0.35))
                d = (d - n * d.dot(n)).normalized()
                l = rng.uniform(0.0050, 0.0085) * (1.0 if self.homme else 0.85) * (1 - 0.25 * k)
                larg = rng.uniform(0.0011, 0.0018)
                t = d.cross(n).normalized() * larg / 2
                x0, x1 = COLONNES["fine" if rng.random() < 0.6 else "moyenne"]
                u0 = rng.uniform(x0, x1 - 0.016)
                b = len(s)
                for j in range(4):
                    q = p + d * (l * j / 3)
                    pr, nn, _, _ = ab.find_nearest(q)
                    q = pr + nn * (0.0003 + 0.0010 * math.sin(math.pi * min(1.0, j / 3 * 0.8)))
                    fin = 1 - 0.55 * j / 3
                    s += [q - t * fin, q + t * fin]
                    uv += [(u0, 1 - (0.30 + 0.66 * j / 3)), (u0 + 0.016, 1 - (0.30 + 0.66 * j / 3))]
                    v_ = rng.uniform(0.2, 0.8)
                    col += [(v_, 0.75, 0.15, 0.34)] * 2
                for j in range(3):
                    f.append((b + 2 * j, b + 2 * j + 1, b + 2 * j + 3, b + 2 * j + 2))
        o = A.objet("sourcils", s, f)
        self._habiller(o, uv, col)
        return o

    @staticmethod
    def _habiller(o, uv, col):
        c = o.data.uv_layers.new(name="UVMap")
        plat = np.array([i for p in o.data.polygons for i in p.vertices])
        c.data.foreach_set("uv", np.array(uv, F)[plat].reshape(-1))
        k = o.data.color_attributes.new("couleur", "FLOAT_COLOR", "POINT")
        k.data.foreach_set("color", np.array(col, F).reshape(-1))

    def exporter(self, sortie):
        objets = []
        for o, poids, mat in ((self.objet_peau(), "corps", "m_tete_" + self.nom), (self.objet_yeux(), "tete", "oeil"), (self.objet_cils(), "tete", "cils"),
                              (self.objet_sourcils(), "tete", "meches")):
            self.o._peser(o, poids, C.NOMS_OS)
            o.data.materials.append(bpy.data.materials.new(mat))
            objets.append(o)
        A.exporter(os.path.join(sortie, "tete_%s.glb" % self.nom), self.c, C.NOMS_OS, C.PARENTS, objets)

    def enregistrer(self, sortie):
        a, n, o = self.peindre()
        a = a.copy()
        a[..., :3] = np.where(a[..., :3] <= 0.0031308, a[..., :3] * 12.92, 1.055 * np.maximum(a[..., :3], 1e-6) ** (1 / 2.4) - 0.055)
        for nom, i in (("a", a), ("n", n), ("o", o)):
            Image.fromarray((np.clip(i, 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(sortie, "m_tete_%s_%s.png" % (self.nom, nom)), compress_level=1)


if __name__ == "__main__":
    os.makedirs(sys.argv[1], exist_ok=True)
    for nom_ in sys.argv[2:] or VISAGES:
        t_ = Tete(nom_, int(os.environ.get("VIGIE_TAILLE", "2048")))
        if os.environ.get("VIGIE_PEINDRE", "1") != "0":
            t_.enregistrer(sys.argv[1])
        t_.exporter(sys.argv[1])
        print("fait :", nom_, flush=True)
