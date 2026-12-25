"""Cheveux et barbes : bandes de mèches posées sur le crâne et couches de poils ras.

Usage : python outils/modeles/coiffures.py <sortie> [tete:coupe ...]
        python outils/modeles/coiffures.py --planches <sortie>
Écrit <sortie>/cheveux_<tête>_<coupe>.glb ; « --planches » dessine meches.png et ras.png.

Couleur de sommet : rouge = nuance de la mèche, vert = ombre (racines, dessous), bleu = brillance,
alpha = seuil de découpe.
"""
import math
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: F401  (fournit mathutils)
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

V = Vector
F = np.float32

# Planche : six colonnes de mèches (de la racine, en haut, à la pointe), puis barbe et cils.
COLONNES = {n: (k * 0.125 + 0.004, (k + 1) * 0.125 - 0.004) for k, n in enumerate(("dense", "dense2", "moyenne", "fine", "ondulee", "bouclee"))}
BARBE = (0.754, 0.004, 0.996, 0.496)
CILS = {"haut": (0.754, 0.520, 0.996, 0.690), "bas": (0.754, 0.720, 0.996, 0.840)}


def lisse(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# --- Crâne ------------------------------------------------------------------------------------------

class Crane:
    """Repère du cuir chevelu : azimut (0 devant, 180 derrière) et latitude, en degrés."""

    BORD_H = ((0, 25), (14, 25.5), (28, 28), (38, 25), (47, 17), (56, 5), (65, -9), (74, -13), (80, -6), (90, 4), (104, 5), (116, -9), (128, -27), (150, -41), (180, -43))
    BORD_F = ((0, 27), (14, 26.5), (28, 24.5), (40, 20), (50, 12), (59, 2), (68, -9), (75, -11), (81, -4), (90, 4), (104, 5), (116, -9), (128, -26), (150, -40), (180, -42))

    def __init__(self, v, faces, ey, homme, oz, avance=0.0):
        self.v = v
        self.ab = BVHTree.FromPolygons([V(p) for p in v], [tuple(q) for q in faces])
        haut = v[:, 1].max()
        h = v[v[:, 1] > haut - 0.075]
        self.haut, self.ey, self.homme, self.oz = float(haut), ey, homme, oz
        self.lx = float(np.abs(h[:, 0]).max())
        self.zd, self.zf = float(h[:, 2].min()), float(h[:, 2].max())
        self.centre = np.array([0, ey + 0.025, (self.zd + self.zf) / 2 + 0.005])
        t = np.array(self.BORD_H if homme else self.BORD_F, float)
        t[:3, 1] += avance
        self.table = t
        self.epi = np.array([0.012, haut + 0.02, self.zf - 0.045])  # tourbillon, derrière le sommet

    def limite(self, az):
        a = np.abs((np.asarray(az, float) + 180) % 360 - 180)
        t = self.table
        i = np.clip(np.searchsorted(t[:, 0], a) - 1, 0, len(t) - 2)
        k = (a - t[i, 0]) / (t[i + 1, 0] - t[i, 0])
        k = k * k * (3 - 2 * k)
        return t[i, 1] + (t[i + 1, 1] - t[i, 1]) * k

    def angles(self, P):
        d = np.asarray(P) - self.centre
        az = np.degrees(np.arctan2(d[..., 0], -d[..., 2]))
        return az, np.degrees(np.arctan2(d[..., 1], np.hypot(d[..., 0], d[..., 2])))

    def marge(self, P):
        """Degrés au-dessus du bord de la chevelure (négatif : peau nue)."""
        az, lat = self.angles(P)
        return lat - self.limite(az)

    def masque(self, P, bruit=0.0):
        return lisse(self.marge(P) + bruit * 60, -1.0, 5.0).astype(F)

    def sens(self, P):
        """Sens naturel des cheveux : ils partent du tourbillon."""
        d = np.asarray(P, float) - self.epi
        d[..., 1] *= 0.6
        return d / np.maximum(np.linalg.norm(d, axis=-1, keepdims=True), 1e-9)

    def point(self, az, lat):
        a, l = math.radians(az), math.radians(lat)
        d = V((math.sin(a) * math.cos(l), math.sin(l), -math.cos(a) * math.cos(l)))
        p, n, _, _ = self.ab.ray_cast(V(self.centre), d)
        if p is None:
            p, n, _, _ = self.ab.find_nearest(V(self.centre) + d * 0.1)
        return p, (n if n.dot(d) > 0 else -n)

    def racines(self, n, garde=None, graine=0):
        """Points répartis sur le cuir chevelu : (point, normale, azimut, latitude)."""
        r = []
        rng = np.random.default_rng(graine)
        for i in range(n * 3):
            z = 1 - 1.72 * (i + 0.5) / (n * 3)
            az = math.degrees((i * 2.39996323) % math.tau) - 180
            lat = math.degrees(math.asin(z)) + rng.normal(0, 1.2)
            az += rng.normal(0, 1.5) / max(0.2, math.cos(math.radians(min(lat, 80))))
            if lat < self.limite(az) + 1.0 or lat > 89:
                continue
            if garde is not None and not garde(az, lat):
                continue
            p, no = self.point(az, lat)
            r.append((p, no, az, lat))
        return r


    def lisiere(self, pas=2.6, garde=None, graine=0, large=(0.0, 3.5)):
        """Racines le long du bord de la chevelure, pour une naissance irrégulière et fine."""
        r = []
        rng = np.random.default_rng(100 + graine)
        az = -180.0
        while az < 180:
            a = az + rng.uniform(-1, 1)
            lat = float(self.limite(a)) + rng.uniform(*large)
            az += pas / max(0.45, math.cos(math.radians(lat)))
            if garde is None or garde(a, lat):
                p, n = self.point(a, lat)
                r.append((p, n, a, lat))
        return r


def tangent(d, n):
    d = d - n * d.dot(n)
    return d.normalized() if d.length > 1e-6 else d


# --- Assemblage -----------------------------------------------------------------------------------------

class Chevelure:
    def __init__(self, tete, graine=1):
        self.t = tete
        self.k = tete.crane
        self.rng = np.random.default_rng(graine)
        # Corps entier (épaules) pour les cheveux longs.
        v, f, _, _ = tete.c.partie(["body"])
        self.corps = BVHTree.FromPolygons([V(p) for p in v], [tuple(q) for q in f])
        self.s, self.n, self.uv, self.col, self.f, self.mat = [], [], [], [], [], []

    def u(self, a, b):
        return float(self.rng.uniform(a, b))

    def devant_visage(self, pts):
        """Vrai si la mèche passe devant les yeux ou la joue."""
        t = self.t
        return any(p.z < t.ez + 0.030 and abs(p.x) < 0.062 and p.y < t.ey + 0.030 for p in pts)

    # --- Bandes ---

    def guide(self, p, n, sens, champ, longueur, etapes=6, souleve=0.5, gravite=0.0, ecart=0.004, inertie=0.55, ondule=0.0, phase=0.0, fige=0.0):
        """Trajet d'une mèche, de la racine à la pointe, sans traverser la peau."""
        pas = longueur / etapes
        d = (tangent(sens, n) + n * souleve).normalized()
        pts, nor = [p - n * 0.0015], [n]
        q = p.copy()
        for k in range(etapes):
            t = (k + 1) / etapes
            proche, nn, _, dist = self.corps.find_nearest(q)
            if (q - proche).dot(nn) < 0 and dist > 0.02:
                nn = -nn
            c = champ(q, nn, t)
            d = (d * inertie + c * (1 - inertie) + V((0, -gravite * t, 0)) + nn * souleve * 0.35 * max(0.0, 1 - 1.6 * t)).normalized()
            q = q + d * pas
            if ondule:
                l = d.cross(nn).normalized()
                q = q + l * math.sin(phase + t * 11.0) * ondule * t + nn * math.cos(phase + t * 11.0) * ondule * 0.6 * t
            proche, nn, _, dist = self.corps.find_nearest(q)
            e = (q - proche).dot(nn)
            mini = ecart(t) if callable(ecart) else ecart
            if q.y < self.t.c.j["cou"][1] + 0.02 and abs(q.x) > 0.045:
                mini += 0.018  # au-dessus du vêtement
            if e < mini:
                q = proche + nn * mini
            elif fige and e > mini * 1.6:
                q = q.lerp(proche + nn * mini * 1.6, fige)
            pts.append(q.copy())
            nor.append(nn.copy())
        return pts, nor

    def bande(self, pts, nor, largeur, colonne, teinte=None, ombre=(0.35, 1.0), v0=0.0, v1=1.0, seuil=0.42, roulis=0.0, galbe=0.55, brillance=1.0, bout=0.75):
        x0, x1 = COLONNES[colonne]
        # Une bande étroite ne prend qu'une partie de la colonne : l'épaisseur des mèches reste juste.
        part = min(1.0, max(0.22, largeur / 0.017))
        x0 += (x1 - x0) * self.u(0, 1 - part)
        x1 = x0 + (COLONNES[colonne][1] - COLONNES[colonne][0]) * part
        if self.rng.random() < 0.5:
            x0, x1 = x1, x0
        teinte = self.u(0.25, 0.75) if teinte is None else teinte
        b = len(self.s)
        m = len(pts) - 1
        centre = V(self.k.centre)
        for k, (p, n) in enumerate(zip(pts, nor)):
            t = k / m
            d = (pts[min(k + 1, m)] - pts[max(k - 1, 0)]).normalized()
            l = d.cross(n)
            l = l.normalized() if l.length > 1e-6 else V((1, 0, 0))
            if roulis:
                l = (l * math.cos(roulis) + n * math.sin(roulis)).normalized()
            nn = l.cross(d).normalized()
            if nn.dot(n) < 0:
                nn = -nn
            # Normale douce : entre la bande et la forme générale du crâne.
            g = (p - centre)
            g = (g.normalized() * 0.55 + nn * 0.45 + n * 0.2).normalized()
            la = largeur * (0.80 + 0.20 * math.sin(math.pi * min(1.0, t * 1.5))) * (1 - (1 - bout) * t ** 3) / 2
            o = ombre[0] + (ombre[1] - ombre[0]) * min(1.0, t * 1.6) ** 0.8
            for s in (-1, 1):
                self.s.append(p + l * la * s)
                self.n.append((g + l * galbe * s).normalized())
                self.uv.append((x0 if s < 0 else x1, 1 - (v0 + (v1 - v0) * t)))
                self.col.append((teinte, o, brillance, seuil))
        for k in range(m):
            a = b + 2 * k
            self.f.append((a, a + 1, a + 3, a + 2))
            self.mat.append(0)

    def calotte(self, ep=0.004, ombre=0.45, rangs=9, seg=64, garde=None, marge=2.2, colonne="dense", v0=0.10):
        """Sous-couche opaque aux bords effilés, pour ne jamais voir le crâne."""
        k_ = self.k
        par = 4  # segments par colonne de la planche
        for bloc in range(seg // par):
            x0, x1 = COLONNES[colonne]
            b = len(self.s)
            t_ = self.u(0.35, 0.6)
            for r in range(rangs + 1):
                for i in range(par + 1):
                    az = 360 * (bloc * par + i) / seg
                    l0 = float(k_.limite(az)) + marge
                    if garde is not None:
                        l0 = max(l0, garde(az))
                    lat = l0 + (88.5 - l0) * (r / rangs) ** 1.5
                    p, n = k_.point(az, lat)
                    e = 0.0006 + ep * min(1.0, 2.6 * r / rangs) ** 0.8
                    self.s.append(p + n * e)
                    g = (p - V(k_.centre)).normalized()
                    self.n.append((n * 0.6 + g * 0.4).normalized())
                    self.uv.append((x0 + (x1 - x0) * i / par, 1 - (0.90 - (0.90 - v0) * (r / rangs) ** 0.9)))
                    self.col.append((t_, ombre * (0.8 + 0.2 * r / rangs), 0.4, 0.42))
            for r in range(rangs):
                for i in range(par):
                    a = b + r * (par + 1) + i
                    self.f.append((a, a + 1, a + par + 2, a + par + 1))
                    self.mat.append(0)

    # --- Poils ras : couches superposées ---

    def couches(self, epaisseur, nombre, densite, boucle=False, ombre=(0.35, 0.95), repete=20.0, couche0=0.0):
        """densite(P) -> 0..1 ; epaisseur en mètres (ou fonction des points)."""
        t = self.t
        idx = [k for k, q in enumerate(t.faces) if t.uv0_face[k][0] > 0.63 and t.uv0_face[k][1] > 0.13]
        P = t.v
        de = np.clip(densite(P), 0, 1)
        utiles = [k for k in idx if max(de[i] for i in t.faces[k]) > 0.02]
        ep = epaisseur(P) if callable(epaisseur) else np.full(len(P), epaisseur)
        dec = 0.0 if not boucle else 0.5
        for c in range(nombre):
            h = couche0 + (1 - couche0) * (c + 0.35) / nombre
            local = {}
            for k in utiles:
                q = []
                for i, uv in zip(t.faces[k], t.uv0_coin[k]):
                    cle = (i, round(uv[0], 4), round(uv[1], 4))
                    if cle not in local:
                        local[cle] = len(self.s)
                        n = V(t.n[i])
                        # Les poils penchent dans leur sens naturel.
                        s = tangent(V(self.k.sens(P[i])), n) if not boucle else V()
                        self.s.append(V(P[i]) + n * (ep[i] * h + 0.0002) + s * ep[i] * h * 0.7)
                        self.n.append(n)
                        self.uv.append(((uv[0] * repete), uv[1] * repete))
                        o = ombre[0] + (ombre[1] - ombre[0]) * h
                        self.col.append((0.5, o, 0.25, min(1.0, max(0.04, h * 0.9 + (1 - de[i]) * 1.05))))
                    q.append(local[cle])
                self.f.append(tuple(q))
                self.mat.append(2 if boucle else 1)
        return self

    # --- Sortie ---

    def exporter(self, chemin):

        import atelier as A
        o = A.objet("cheveux", self.s, self.f)
        me = o.data
        plat = np.array([i for p in me.polygons for i in p.vertices])
        c = me.uv_layers.new(name="UVMap")
        c.data.foreach_set("uv", np.array(self.uv, F)[plat].reshape(-1))
        k = me.color_attributes.new("couleur", "FLOAT_COLOR", "POINT")
        k.data.foreach_set("color", np.array(self.col, F).reshape(-1))
        me.normals_split_custom_set_from_vertices([A.B(n).normalized() for n in self.n])
        noms = ("meches", "ras", "boucles")
        utiles = sorted(set(self.mat))
        for m in utiles:
            me.materials.append(bpy.data.materials.new(noms[m]))
        me.polygons.foreach_set("material_index", [utiles.index(m) for m in self.mat])
        A.exporter_simple(chemin, [o])
        return sum(len(q) - 2 for q in self.f)


# --- Coupes --------------------------------------------------------------------------------------------------

def champ_epi(ch, avant=0.0, bas=0.35):
    """Du tourbillon vers les bords."""
    def f(q, n, t):
        d = V(ch.k.sens(np.array(q))) + V((0, -bas, -avant))
        return tangent(d, n)
    return f


def ras_cote(ch, haut=12.0, fondu=22.0, epaisseur=0.004, nombre=5, plein=0.92):
    """Côtés et nuque tondus, en dégradé vers le haut du crâne."""
    def densite(P):
        m = ch.k.marge(P)
        _, lat = ch.k.angles(P)
        return plein * lisse(m, -2, 14) * (1 - lisse(lat, haut + fondu, haut + fondu + 14)) * (P[:, 1] > ch.k.ey - 0.085)
    ch.couches(epaisseur, nombre, densite)


def coupe_ras(ch):
    ch.couches(0.0042, 7, lambda P: 0.95 * lisse(ch.k.marge(P), -2, 9))


def coupe_court(ch):
    """Court et ébouriffé dessus, côtés tondus."""
    ras_cote(ch, 16, 14, 0.006, 6)
    ch.calotte(0.006, 0.40, garde=lambda az: 18 + 12 * abs(math.sin(math.radians(az))) if abs((az + 180) % 360 - 180) > 38 else -90, v0=0.45)
    c = champ_epi(ch, 0.30, 0.05)
    for couche, (n, l, e) in enumerate(((330, 0.024, 0.004), (330, 0.029, 0.008), (200, 0.032, 0.011))):
        bord = ch.k.lisiere(1.5, lambda az, lat: abs(az) < 42, couche, (0.3, 5.0))
        for p, no, az, lat in ch.k.racines(n, lambda az, lat: lat > 24 + 12 * abs(math.sin(math.radians(az))) or abs(az) < 38, 3 + couche) + bord:
            haut = lisse(lat, 25, 60)
            s = V(ch.k.sens(np.array(p))) + V((ch.u(-0.35, 0.35), 0, ch.u(-0.35, 0.1)))
            pts, nor = ch.guide(p, no, s, c, l * (0.70 + 0.40 * haut) * ch.u(0.75, 1.2), 4, 0.40 + 0.35 * haut + ch.u(-0.1, 0.2), 0.05, e, 0.7)
            ch.bande(pts, nor, ch.u(0.007, 0.012), ("moyenne", "fine", "moyenne", "ondulee")[int(ch.u(0, 3.3))], ombre=(0.25 + 0.15 * couche, 1.0), roulis=ch.u(-0.45, 0.45), v0=ch.u(0.35, 0.5))


def coupe_raie(ch, cote=1.0):
    """Raie sur le côté, volume devant."""
    ras_cote(ch, 2, 16, 0.006, 5)
    xr = 0.030 * cote
    ch.calotte(0.007, 0.40, garde=lambda az: 4 if abs((az + 180) % 360 - 180) > 55 else -90)

    def champ(q, n, t):
        s = 1.0 if (q.x - xr) * cote > 0 else -1.0
        arr = 0.55 + 0.5 * lisse(q.z, ch.k.zd + 0.02, ch.k.zf)
        return tangent(V((s * cote, -0.25, arr)), n)
    for couche, (n, l, e) in enumerate(((300, 0.046, 0.004), (270, 0.050, 0.008), (140, 0.054, 0.011))):
        for p, no, az, lat in ch.k.racines(n, lambda az, lat: lat > 8 or abs(az) < 50, 11 + couche) + ch.k.lisiere(2.0, lambda az, lat: abs(az) < 52, 11 + couche):
            grand = (p.x - xr) * cote < 0  # côté le plus fourni
            haut = lisse(lat, 8, 50)
            s = champ(p, no, 0) + V((0, 0, -0.6 if lat < 50 and abs(az) < 40 else 0))
            long_ = l * (0.40 + 0.75 * haut) * (1.15 if grand else 0.72) * ch.u(0.8, 1.15)
            pts, nor = ch.guide(p, no, s, champ, long_, 6, 0.24 + (0.34 if grand and abs(az) < 60 else 0.12) * haut, 0.15, e * (0.45 + 0.55 * haut), 0.6, fige=0.3)
            ch.bande(pts, nor, ch.u(0.009, 0.014), ("dense", "moyenne", "fine")[min(2, couche + int(ch.u(0, 1.4)))], ombre=(0.32 + 0.12 * couche, 1.0), roulis=ch.u(-0.22, 0.22))


def coupe_arriere(ch, long_=0.075, tondu=True, leve=0.55, poids=0.12):
    """Coiffés en arrière."""
    if tondu:
        ras_cote(ch, 10, 14, 0.004, 5)
    ch.calotte(0.006, 0.40, garde=(lambda az: 18 if abs((az + 180) % 360 - 180) > 48 else -90) if tondu else None)

    def champ(q, n, t):
        return tangent(V((0.25 * q.x / 0.07, -0.30 - 0.5 * lisse(q.z, 0.0, 0.08), 1.0)), n)
    for couche, (n, l, e) in enumerate(((230, long_, 0.004), (210, long_, 0.009), (80, long_ * 1.05, 0.013))):
        for p, no, az, lat in ch.k.racines(n, (lambda az, lat: lat > 22 or abs(az) < 45) if tondu else None, 21 + couche) + ch.k.lisiere(1.8, lambda az, lat: abs(az) < (46 if tondu else 181), 21 + couche):
            devant = lisse(-abs(az), -60, -10)
            pts, nor = ch.guide(p, no, champ(p, no, 0), champ, l * ch.u(0.75, 1.1) * (0.6 if lat < 25 and abs(az) > 60 else 1.0), 7 if tondu else 10, (0.18 + 0.55 * devant) * leve, poids, e * (0.6 + 0.6 * devant), 0.6)
            ch.bande(pts, nor, ch.u(0.012, 0.018), ("dense", "moyenne", "fine")[min(2, couche + int(ch.u(0, 1.3)))], ombre=(0.34 + 0.12 * couche, 1.0), roulis=ch.u(-0.15, 0.15))


def coupe_boucle(ch, l=0.036, cotes=True, volume=1.0):
    """Boucles courtes."""
    if cotes:
        ras_cote(ch, 8, 16, 0.006, 5)
    ch.calotte(0.008, 0.36, garde=(lambda az: 12 if abs((az + 180) % 360 - 180) > 45 else -90) if cotes else None)
    c = champ_epi(ch, 0.2, 0.3)
    for couche, (n, e) in enumerate(((420, 0.005), (420, 0.010), (300, 0.015))):
        for p, no, az, lat in ch.k.racines(n, (lambda az, lat: lat > 14 or abs(az) < 45) if cotes else None, 31 + couche) + ch.k.lisiere(2.2, lambda az, lat: abs(az) < 45 or not cotes, 31 + couche):
            s = V((ch.u(-1, 1), ch.u(-0.6, 0.6), ch.u(-1, 1)))
            pts, nor = ch.guide(p, no, s, c, l * ch.u(0.7, 1.2), 6, 0.75 * volume, 0.30 / volume, e * volume, 0.75, ondule=0.0035, phase=ch.u(0, 6.28))
            ch.bande(pts, nor, ch.u(0.008, 0.013), "bouclee" if ch.u(0, 1) < 0.75 else "ondulee", ombre=(0.28 + 0.14 * couche, 1.0), roulis=ch.u(-0.6, 0.6), brillance=0.7, v0=ch.u(0, 0.3))


def coupe_couronne(ch):
    """Crâne dégarni : il ne reste que les côtés et la nuque."""
    def densite(P):
        az, lat = ch.k.angles(P)
        a = np.abs(az)
        haut = 10 + 16 * lisse(a, 70, 130)
        return 0.9 * lisse(ch.k.marge(P), -2, 10) * (1 - lisse(lat, haut - 4, haut + 14)) * lisse(a, 55, 72)
    ch.couches(0.0065, 7, densite)
    c = champ_epi(ch, -0.3, 0.7)
    for p, no, az, lat in ch.k.racines(420, lambda az, lat: abs(az) > 66 and lat < 6 + 16 * lisse(abs(az), 70, 130), 5):
        pts, nor = ch.guide(p, no, V((0, -0.5, 0.8)), c, 0.017 * ch.u(0.7, 1.2), 3, 0.25, 0.1, 0.003, 0.6)
        ch.bande(pts, nor, ch.u(0.009, 0.013), "fine", ombre=(0.45, 1.0), roulis=ch.u(-0.3, 0.3))


def tombant(ch, xr, cote, longueur, frange=False, ondule=0.0, arriere=0.35, pli=0.0, couches=3):
    """Cheveux longs qui tombent de part et d'autre d'une raie."""
    k_ = ch.k

    def champ(q, n, t):
        s = 1.0 if (q.x - xr) > 0 else -1.0
        sur = lisse(np.float64(q.y), k_.ey + 0.045, k_.haut - 0.01)
        vers_arr = arriere * (1 - 0.65 * lisse(abs(np.float64(q.x)), 0.03, 0.08)) + (0.5 if q.z < k_.zd + 0.045 and q.y > k_.ey + 0.03 else 0.0)
        return tangent(V((s * sur * 1.1, -0.25 - 1.3 * (1 - sur), vers_arr)), n)
    ch.calotte(0.004, 0.62)
    raie = []
    for i in range(34):  # deux rangs serrés de chaque côté de la raie
        z = k_.zd + 0.004 + (k_.zf - k_.zd - 0.05) * (i // 2) / 16
        p, no, _, _ = k_.ab.find_nearest(V((xr + (0.004 if i % 2 else -0.004), k_.haut + 0.01, z)))
        az, lat = k_.angles(np.array(p))
        if float(k_.marge(np.array(p))) > 0.5:
            raie.append((p, no, float(az), float(lat)))
    for couche, (n, e) in enumerate(((250, 0.004), (250, 0.009), (130, 0.013))[:couches]):
        for p, no, az, lat in k_.racines(n, None, 41 + couche) + k_.lisiere(1.7, None, 41 + couche) + raie:
            y_fin = longueur(az) + ch.u(-0.012, 0.010)
            l = max(0.05, (p.y - y_fin) * 1.05 + 0.055 * lisse(lat, 20, 80))
            dev = abs(az) < 46 and lat < 60
            if frange and dev:
                c2 = champ_epi(ch, 1.0, 0.8)
                pts, nor = ch.guide(p, no, V((-0.5 * cote, 0, -1)), c2, 0.055 * ch.u(0.85, 1.1), 6, 0.35, 0.3, 0.004 + 0.004 * couche, 0.6)
            else:
                def ecart(t, e=e, az=az):
                    # Un peu de volume sous les tempes, pointes rentrées.
                    return e * (0.6 + 1.0 * math.sin(math.pi * min(1.0, t * 1.1))) + 0.004 * (1 - pli) * t
                pres = lisse(abs(p.x - xr), 0.0, 0.03)
                pts, nor = ch.guide(p, no, champ(p, no, 0) + (V((0, 0, 0.9)) if abs(az) < 60 and lat < 45 else V()), champ, l, 11, 0.10 + 0.20 * pres, 0.9, ecart, 0.62, ondule=ondule * ch.u(0.6, 1.2), phase=ch.u(0, 6.28), fige=0.25)
            if not (frange and dev) and ch.devant_visage(pts):
                continue
            nom = ("dense", "moyenne", "fine")[min(2, couche + int(ch.u(0, 1.35)))]
            if ondule and ch.u(0, 1) < 0.6:
                nom = "ondulee"
            ch.bande(pts, nor, ch.u(0.015, 0.023), nom, ombre=(0.30 + 0.15 * couche, 0.95), roulis=ch.u(-0.18, 0.18), bout=0.6)


def coupe_carre(ch, cote=1.0):
    bas = ch.t.my - 0.022
    tombant(ch, 0.022 * cote, cote, lambda az: bas + 0.016 * lisse(abs(az), 90, 180), arriere=0.18, pli=1.0)


def coupe_frange(ch):
    bas = ch.t.my - 0.004
    tombant(ch, 0.0, 1.0, lambda az: bas + 0.010 * lisse(abs(az), 90, 180), frange=True, arriere=0.15, pli=1.0)


def coupe_long(ch, cote=-1.0):
    bas = ch.t.c.j["cou"][1] - 0.05
    tombant(ch, 0.012 * cote, cote, lambda az: bas - 0.03 * lisse(abs(az), 90, 180), ondule=0.0026, arriere=0.45)


def coupe_garconne(ch, cote=1.0):
    """Court, mèche balayée sur le front."""
    k_ = ch.k
    ch.calotte(0.007, 0.38)
    xr = 0.034 * cote

    def champ(q, n, t):
        s = 1.0 if (q.x - xr) * cote > 0 else -1.0
        dev = 1 - lisse(np.float64(q.z), k_.zd + 0.02, k_.zd + 0.09)
        return tangent(V((s * cote * (0.9 if q.y > k_.ey + 0.05 else 0.15), -0.45 - 0.7 * (q.y < k_.ey + 0.04), 0.75 * (1 - 1.35 * dev))), n)
    for couche, (n, l, e) in enumerate(((260, 0.048, 0.004), (240, 0.054, 0.009), (110, 0.060, 0.013))):
        for p, no, az, lat in k_.racines(n, None, 51 + couche) + k_.lisiere(2.2, None, 51 + couche):
            haut = lisse(lat, 0, 50)
            l_ = l * (0.42 + 0.85 * haut) * ch.u(0.8, 1.15)
            pts, nor = ch.guide(p, no, champ(p, no, 0), champ, l_, 6, 0.25 + 0.35 * haut, 0.2, e * (0.5 + 0.6 * haut), 0.6)
            ch.bande(pts, nor, ch.u(0.012, 0.018), ("dense", "moyenne", "fine")[min(2, couche + int(ch.u(0, 1.4)))], ombre=(0.32 + 0.13 * couche, 1.0), roulis=ch.u(-0.25, 0.25))


def tirer(ch, but, ep=0.004):
    """Cheveux tirés vers un point d'attache."""
    ch.calotte(ep * 0.5, 0.80, marge=5.5)

    def champ(q, n, t):
        return tangent(but - q, n)
    for couche, (n, e) in enumerate(((250, ep), (190, ep + 0.0025))):
        for p, no, az, lat in ch.k.racines(n, None, 61 + couche) + ch.k.lisiere(1.5, None, 61 + couche, (-0.3, 3.0)):
            l = (but - p).length
            l = min(l * 1.18, l + 0.03)
            pts, nor = ch.guide(p, no, champ(p, no, 0), champ, l, 9, 0.10, 0, lambda t, e=e: e * (0.4 + 0.6 * min(1, t * 4)) + 0.006 * lisse(t, 0.75, 1), 0.35, fige=0.6)
            ch.bande(pts, nor, ch.u(0.011, 0.016) * (1 if l > 0.06 else 0.8), ("dense", "moyenne")[int(ch.u(0, 1.5))], ombre=(0.70 + 0.15 * couche, 0.95), roulis=ch.u(-0.08, 0.08), bout=0.5)
    # Petits cheveux échappés aux tempes et à la nuque.
    for p, no, az, lat in ch.k.racines(240, lambda az, lat: lat < float(ch.k.limite(az)) + 5, 71):
        if ch.u(0, 1) < 0.5:
            pts, nor = ch.guide(p, no, V((ch.u(-0.4, 0.4), -0.6, ch.u(-0.3, 0.5))), lambda q, n, t: tangent(V((0, -1, 0.2)), n), ch.u(0.010, 0.022), 3, 0.35, 0.2, 0.002, 0.7)
            ch.bande(pts, nor, 0.006, "fine", ombre=(0.6, 1.0), v0=0.3)


def coupe_chignon(ch):
    but, n = ch.k.point(180, 16)
    but = but + n * 0.010
    tirer(ch, but)
    c = but + n * 0.020
    x = n.cross(V((0, 1, 0))).normalized()
    y = x.cross(n).normalized()
    r = 0.031
    for couche in range(3):
        for i in range(26):
            a0 = math.tau * i / 26 + couche * 0.4
            pts, nor = [], []
            for k in range(8):
                t = k / 7
                a = a0 + t * 2.3 * (1 if couche % 2 else -1)
                b = -0.5 + t * 1.85  # du bord de l'attache vers le dessus du chignon
                d = (x * math.cos(a) + y * math.sin(a)) * math.cos(b) + n * math.sin(b)
                pts.append(c + d * (r + 0.0018 * couche) * V((1, 1, 1)).length / math.sqrt(3))
                nor.append(d)
            ch.bande(pts, nor, 0.014, ("dense", "moyenne", "fine")[couche], ombre=(0.45 + 0.12 * couche, 0.95), galbe=0.4, bout=0.8, v0=0.1, v1=0.92)


def coupe_queue(ch, haute=24.0, longueur=0.20):
    but, n = ch.k.point(180, haute)
    but = but + n * 0.012
    tirer(ch, but)
    # Élastique.
    for i in range(10):
        a, b = math.tau * i / 10, math.tau * (i + 1) / 10
        x = n.cross(V((0, 1, 0))).normalized()
        y = x.cross(n).normalized()
        p = [but + n * 0.006 + (x * math.cos(q) + y * math.sin(q)) * 0.0105 for q in (a, (a + b) / 2, b)]
        ch.bande(p, [(q - but).normalized() for q in p], 0.010, "dense", teinte=0.05, ombre=(0.25, 0.25), v0=0.3, v1=0.5, brillance=0.2)
    for couche in range(3):
        for i in range(30):
            a = math.tau * i / 30 + couche
            r = (0.004, 0.007, 0.010)[couche]
            x = n.cross(V((0, 1, 0))).normalized()
            y = x.cross(n).normalized()
            d0 = (x * math.cos(a) + y * math.sin(a))
            q = but + n * 0.006 + d0 * r
            d = (n * 1.0 + d0 * 0.55 + V((0, 0.25, 0))).normalized()
            pts, nor = [q.copy()], [d0]
            L = longueur * ch.u(0.8, 1.05)
            for k in range(9):
                d = (d + V((0, -0.42, 0)) + d0 * (0.10 if k < 3 else -0.03)).normalized()
                q = q + d * L / 9
                pr, nn, _, _ = ch.corps.find_nearest(q)
                e = (q - pr).dot(nn)
                if e < 0.022:
                    q = pr + nn * 0.022
                pts.append(q.copy())
                nor.append((d0 - d * d0.dot(d)).normalized())
            ch.bande(pts, nor, ch.u(0.014, 0.020), ("dense", "moyenne", "fine")[couche], ombre=(0.45 + 0.15 * couche, 1.0), bout=0.45, galbe=0.5)


def natte(ch, axe, rayon_, tours, teinte=0.5, cotes=6, ombre=0.9, lat=None):
    """Tresse à trois brins le long d'un trajet [(point, normale)...]."""
    m = len(axe) - 1
    n_ = max(12, int(tours * 9))
    for brin in range(3):
        b = len(ch.s)
        centres = []
        for k in range(n_ + 1):
            t = k / n_
            u = t * m
            i = min(int(u), m - 1)
            p = axe[i][0].lerp(axe[i + 1][0], u - i)
            n = axe[i][1].lerp(axe[i + 1][1], u - i).normalized()
            d = (axe[i + 1][0] - axe[i][0]).normalized()
            l = d.cross(n).normalized()
            ph = math.tau * (t * tours + brin / 3)
            r = rayon_ * (1 - 0.45 * t ** 2)
            centres.append((p + l * math.sin(ph) * r * 1.0 + n * math.sin(2 * ph) * r * 0.5, r))
        x0, x1 = COLONNES["dense"]
        for k, (c, r) in enumerate(centres):
            d = (centres[min(k + 1, n_)][0] - centres[max(k - 1, 0)][0]).normalized()
            h = V((0, 0, 1)) if abs(d.z) < 0.9 else V((1, 0, 0))
            x = d.cross(h).normalized()
            y = d.cross(x).normalized()
            for i in range(cotes + 1):
                a = math.tau * i / cotes
                e = x * math.cos(a) + y * math.sin(a)
                ch.s.append(c + e * r * 0.80)
                ch.n.append(e)
                ch.uv.append((x0 + (x1 - x0) * i / cotes, 1 - (0.15 + 0.7 * ((k / 14.0) % 1.0))))
                ch.col.append((teinte, ombre, 0.8, 0.05))
        for k in range(n_):
            for i in range(cotes):
                a = b + k * (cotes + 1) + i
                ch.f.append((a, a + cotes + 1, a + cotes + 2, a + 1))
                ch.mat.append(0)


def coupe_tresse(ch):
    but, n = ch.k.point(180, 2)
    but = but + n * 0.010
    tirer(ch, but)
    axe = []
    q, d = but.copy(), (n + V((0, -0.6, 0))).normalized()
    for k in range(9):
        pr, nn, _, _ = ch.corps.find_nearest(q)
        axe.append((q.copy(), n.copy()))
        d = (d + V((0, -0.55, 0))).normalized()
        q = q + d * 0.026
        if (q - pr).dot(nn) < 0.026:
            pr, nn, _, _ = ch.corps.find_nearest(q)
            q = pr + nn * 0.026
    natte(ch, axe, 0.0115, 4.2)
    p, _ = axe[-1]
    for i in range(14):
        a = math.tau * i / 14
        e = V((math.cos(a), 0, math.sin(a)))
        pts = [p + e * 0.004 + V((0, -0.035 * k / 3, 0)) + e * 0.004 * math.sin(k) for k in range(4)]
        ch.bande(pts, [e] * 4, 0.010, "moyenne", ombre=(0.6, 1.0), v0=0.4)


def coupe_nattes(ch):
    """Nattes collées, du front à la nuque."""
    k_ = ch.k
    ch.couches(0.0016, 2, lambda P: 0.75 * lisse(k_.marge(P), -1, 8), ombre=(0.3, 0.5))
    for i in range(9):
        a = -64 + 16 * i  # inclinaison du plan de la natte autour de l'axe avant-arrière
        axe = []
        for j in range(15):
            t = j / 14
            b = math.radians(-6 + 186 * t)  # de l'avant vers la nuque, en passant par le haut
            d = V((math.sin(math.radians(a)) * (0.35 + 0.65 * math.sin(max(0.05, min(math.pi - 0.05, b)))), math.sin(b) * math.cos(math.radians(a)) + 0.02, -math.cos(b)))
            p, n, _, _ = k_.ab.ray_cast(V(k_.centre), d.normalized())
            if p is None or float(k_.marge(np.array(p))) < 1.5:
                continue
            axe.append((p + n * 0.0035, n))
        if len(axe) > 4:
            natte(ch, axe, 0.0052, len(axe) * 0.95, teinte=ch.u(0.35, 0.6), cotes=5)
            # Bout libre dans la nuque.
            p, n = axe[-1]
            q, d, suite = p.copy(), (n + V((0, -0.8, 0))).normalized(), []
            for j in range(5):
                suite.append((q.copy(), n))
                d = (d + V((0, -0.6, 0))).normalized()
                q = q + d * 0.017
                pr, nn, _, _ = ch.corps.find_nearest(q)
                if (q - pr).dot(nn) < 0.012:
                    q = pr + nn * 0.012
            natte(ch, suite, 0.0048, 4.5, teinte=0.45, cotes=5)


def coupe_afro(ch, l=0.040):
    ch.calotte(0.010, 0.25)

    def ep(P):
        return l * (0.35 + 0.65 * lisse(ch.k.marge(P), 0, 22))
    ch.couches(ep, 13, lambda P: 0.97 * lisse(ch.k.marge(P), -2, 7), boucle=True, ombre=(0.22, 1.0), repete=15.0, couche0=0.15)
    for p, no, az, lat in ch.k.racines(1100, None, 81):
        e = l * (0.35 + 0.65 * float(lisse(lat - ch.k.limite(az), 0, 22)))
        q = p + no * e * ch.u(0.70, 0.86)
        s = V((ch.u(-1, 1), ch.u(-1, 1), ch.u(-1, 1)))
        d = tangent(s, no)
        pts = [q + d * 0.009 * (k - 1.5) / 1.5 + no * (0.006 - 0.0030 * (k - 1.5) ** 2) for k in range(4)]
        ch.bande(pts, [no] * 4, 0.010, "bouclee", ombre=(0.75, 1.0), roulis=ch.u(-0.8, 0.8), brillance=0.35, v0=ch.u(0.35, 0.6), v1=1.0)


# --- Barbes ---------------------------------------------------------------------------------------------------

def profil_barbe(P, t, bord=0.0):
    """Joues d'une barbe (0 à 1) : la ligne monte de la bouche vers l'oreille, puis une patte étroite rejoint les tempes."""
    y, z = P[..., 1], P[..., 2]
    u = (z - t.mz) / (t.oz - t.mz)  # 0 au coin des lèvres, 1 devant l'oreille
    ligne = t.my - 0.004 + 0.80 * (t.ny - t.my) * lisse(u, 0.02, 0.58) + (t.ey + 0.022 - t.ny + 0.20 * (t.ny - t.my)) * lisse(u, 0.50, 0.82)
    joue = lisse(ligne + bord - y, -0.004, 0.013) * lisse(t.oz + 0.003 - z, 0, 0.007) * lisse(y - (t.menton - 0.030), 0, 0.024)
    # Sous la mâchoire, la barbe s'arrête avant le cou ; la patte est plus clairsemée que le menton.
    joue = joue * (1 - lisse(z - t.oz + 0.012, 0, 0.012) * lisse(t.my + 0.004 - y, 0, 0.022))
    return joue * (1 - 0.36 * lisse(y, t.ny - 0.004, t.ey + 0.010))


def zone_barbe(t, genre):
    """Densité de la barbe sur les sommets de la peau."""
    def f(P):
        x, y, z = np.abs(P[:, 0]), P[:, 1], P[:, 2]
        joue = profil_barbe(P, t)
        bouche = np.exp(-(np.hypot(x / (t.mx * 0.92), (y - (t.lh + t.lb) / 2) / ((t.lh - t.lb) / 2 + 0.0005))) ** 6)
        moustache = lisse(t.mx + 0.013 - x, 0, 0.006) * lisse(y - t.my + 0.006, 0, 0.004) * lisse(t.ny - 0.0055 - y - 0.10 * x, 0, 0.005) * (z < t.mz + 0.03)
        if genre == "moustache":
            return moustache * (1 - bouche)
        if genre == "bouc":
            r = lisse(t.mx + 0.006 - x, 0, 0.008) * lisse(t.my + 0.004 - y, 0, 0.006) * lisse(y - (t.menton - 0.012), 0, 0.012) * lisse(t.nz + 0.055 - z, 0, 0.01)
            return np.maximum(r, moustache) * (1 - bouche)
        return np.maximum(joue, moustache) * (1 - bouche)
    return f


def barbe(ch, genre, l=0.006):
    t = ch.t
    f = zone_barbe(t, genre)
    ch.couches(l * 0.75, 7, lambda P: 0.95 * f(P), ombre=(0.30, 0.95), repete=26.0)
    d = f(t.v)
    aires, faces = [], []
    for k, q in enumerate(t.faces):
        if t.uv0_face[k][0] > 0.63 and t.uv0_face[k][1] > 0.13 and np.mean(d[list(q)]) > 0.22:
            a, b, c = (V(t.v[i]) for i in q[:3])
            aires.append((b - a).cross(c - a).length * float(np.mean(d[list(q)])) ** 1.5)
            faces.append(q)
    aires = np.array(aires) / np.sum(aires)
    n = {"moustache": 420, "bouc": 640}.get(genre, 1250)
    for k in ch.rng.choice(len(faces), n, p=aires):
        q = faces[k]
        w = ch.rng.dirichlet(np.ones(len(q)))
        p = V(sum(t.v[i] * a for i, a in zip(q, w)))
        no = V(sum(t.n[i] * a for i, a in zip(q, w))).normalized()
        haut = p.y > t.my and abs(p.x) < t.mx + 0.012
        s = V((math.copysign(1.5 if haut else 0.12, p.x) + ch.u(-0.25, 0.25), -0.8 if haut else -1.0, -0.15 + ch.u(-0.2, 0.2)))
        l_ = l * ch.u(1.0, 1.9) * (0.62 if haut else 1.0 + 0.9 * lisse(np.float64(t.my - p.y), 0.0, 0.05))
        pts, nor = ch.guide(p, no, s, lambda q_, n_, t_, s=s: tangent(s, n_), l_, 3, 0.35, 0.15, 0.0015, 0.7)
        ch.bande(pts, nor, ch.u(0.0024, 0.0044), "fine" if ch.u(0, 1) < 0.5 else "moyenne", ombre=(0.45, 1.0), roulis=ch.u(-0.4, 0.4), brillance=0.5, v0=ch.u(0.4, 0.6))


COUPES = {
    "ras": coupe_ras, "court": coupe_court, "raie": coupe_raie, "arriere": coupe_arriere, "boucle": coupe_boucle,
    "couronne": coupe_couronne, "milong": lambda ch: coupe_arriere(ch, 0.120, False, 0.32, 0.55),
    "carre": coupe_carre, "frange": coupe_frange, "long": coupe_long, "garconne": coupe_garconne, "chignon": coupe_chignon,
    "queue": coupe_queue, "tresse": coupe_tresse, "nattes": coupe_nattes, "afro": coupe_afro,
    "frise": lambda ch: coupe_boucle(ch, 0.044, False, 0.75),
    "barbe": lambda ch: barbe(ch, "barbe"), "barbe_longue": lambda ch: barbe(ch, "barbe", 0.013),
    "bouc": lambda ch: barbe(ch, "bouc", 0.008), "moustache": lambda ch: barbe(ch, "moustache", 0.007),
}


# --- Planches dessinées ------------------------------------------------------------------------------------------

def planches(sortie):
    from PIL import Image, ImageDraw
    rng = np.random.default_rng(4)
    L, H, S = 2048, 1024, 2
    lum = Image.new("L", (L * S, H * S), 0)
    alpha = Image.new("L", (L * S, H * S), 0)
    dl, da = ImageDraw.Draw(lum), ImageDraw.Draw(alpha)

    def brin(pts, l0, l1, g, opaque=255):
        m = len(pts) - 1
        for k in range(m):
            t = k / m
            e = max(1, int(round(l0 + (l1 - l0) * t ** 1.6)))
            q = [pts[k], pts[k + 1]]
            dl.line(q, fill=int(g), width=e)
            da.line(q, fill=opaque, width=e)
            if e > 2:
                for d in (dl, da):
                    r = e / 2
                    d.ellipse([q[1][0] - r, q[1][1] - r, q[1][0] + r, q[1][1] + r], fill=int(g) if d is dl else opaque)

    def colonne(nom, n, touffes, epais, onde=0.0, periode=1.0, fin=(0.78, 1.0), etale=1.0, base=(0.0, 0.05)):
        x0, x1 = (a * L * S for a in COLONNES[nom])
        l = x1 - x0
        centres = np.sort(rng.uniform(0.10, 0.90, touffes))
        phases = rng.uniform(0, 6.28, touffes)
        haut = rng.uniform(*fin, touffes)
        ordre = rng.permutation(n)
        for i in range(n):
            u = (ordre[i] + rng.uniform(0, 1)) / n
            k = int(np.argmin(np.abs(centres - u) + rng.uniform(0, 0.08, touffes)))
            y1 = min(1.0, haut[k] + rng.normal(0, 0.035))
            y0 = rng.uniform(*base)
            serre = rng.uniform(0.35, 0.85)
            g = np.clip(rng.normal(150, 34) + 30 * (i / n - 0.5), 60, 250)
            pts = []
            a = rng.normal(0, 0.012)
            ph = phases[k] + rng.normal(0, 0.35)
            for j in range(61 if onde else 17):
                t = j / (60 if onde else 16)
                x = u + (centres[k] - u) * serre * t ** 1.7 + a * math.sin(t * 5)
                x = 0.5 + (x - 0.5) * (0.90 + 0.08 * etale * t)
                x += onde * math.sin(ph + t * periode * math.tau) * min(1, t * 3)
                pts.append((x0 + l * min(0.985, max(0.015, x)), (y0 + (y1 - y0) * t) * H * S))
            e = rng.uniform(*epais)
            brin(pts, e, 1.0, g)
    colonne("dense", 190, 9, (5, 9), fin=(0.88, 1.0))
    colonne("dense2", 170, 12, (5, 9), fin=(0.82, 1.0))
    colonne("moyenne", 80, 9, (4, 7), fin=(0.72, 1.0))
    colonne("fine", 34, 8, (3, 5), fin=(0.6, 1.0))
    colonne("ondulee", 110, 7, (4, 7), 0.055, 2.2, (0.80, 1.0))
    colonne("bouclee", 90, 6, (4, 7), 0.10, 4.5, (0.75, 1.0))
    # Barbe : poils courts en tous sens.
    x0, y0, x1, y1 = (a * b * S for a, b in zip(BARBE, (L, H, L, H)))
    for _ in range(900):
        x, y = rng.uniform(x0 + 20, x1 - 20), rng.uniform(y0 + 10, y1 - 130)
        a = rng.normal(math.pi / 2, 0.35)
        l = rng.uniform(60, 130)
        brin([(x + math.cos(a + 0.4 * t) * l * t, y + math.sin(a + 0.4 * t) * l * t) for t in np.linspace(0, 1, 6)], rng.uniform(3, 5), 1, np.clip(rng.normal(150, 35), 60, 250))
    # Cils : racine en haut de la case, groupés, courbes.
    for nom, n, long_, ep in (("haut", 62, (0.60, 0.95), 7), ("bas", 40, (0.35, 0.65), 5)):
        x0, y0, x1, y1 = (a * b * S for a, b in zip(CILS[nom], (L, H, L, H)))
        l, h = x1 - x0, y1 - y0
        for i in range(n):
            u = (i + rng.uniform(0.2, 0.8)) / n
            e = rng.uniform(*long_) * (0.55 + 0.45 * math.sin(math.pi * min(1, 0.18 + u * 0.75)))
            d = (u - 0.45) * 0.10 + rng.normal(0, 0.008)
            brin([(x0 + l * min(0.99, max(0.01, u + d * t * t)), y0 + h * e * t) for t in np.linspace(0, 1, 8)], ep, 1, 90)
        dl.rectangle([x0, y0, x1, y0 + 5], fill=90)
        da.rectangle([x0, y0, x1, y0 + 5], fill=230)
    a = np.asarray(alpha, F) / 255
    g = np.asarray(lum, F) / 255
    # Réduction sans bavure noire, puis nuance prolongée hors des brins.
    ap = a.reshape(H, S, L, S).mean(axis=(1, 3))
    gp = (g * a).reshape(H, S, L, S).mean(axis=(1, 3))
    g = np.where(ap > 0.01, gp / np.maximum(ap, 1e-3), 0)
    m = ap > 0.01
    for _ in range(16):
        s = np.zeros_like(g)
        n = np.zeros_like(g)
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            q = np.roll(m, (dx, dy), (0, 1))
            s += np.roll(g, (dx, dy), (0, 1)) * q
            n += q
        neuf = ~m & (n > 0)
        g[neuf] = s[neuf] / n[neuf]
        m |= neuf
    g[~m] = 0.55
    # Rouge : nuance ; vert : profondeur (creux entre les brins) ; alpha : couverture.
    from PIL import ImageFilter
    flou = np.asarray(Image.fromarray((ap * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(5)), F) / 255
    im = np.stack([g, np.clip(g * 0.6 + 0.4 * flou + 0.1, 0, 1), np.full_like(g, 0.5), ap], axis=2)
    Image.fromarray((np.clip(im, 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(sortie, "meches.png"))
    # Poils ras (rouge) et petites boucles (vert), répétables.
    T = 512
    yy, xx = np.mgrid[0:T, 0:T].astype(F)
    r = np.zeros((T, T), F)
    c = 46
    for i in range(c):
        for j in range(c):
            x, y = (i + rng.uniform(0, 1)) * T / c, (j + rng.uniform(0, 1)) * T / c
            h = rng.uniform(0.55, 1.0)
            dx, dy = (xx - x + T / 2) % T - T / 2, (yy - y + T / 2) % T - T / 2
            x_, y_ = int(x), int(y)
            v = slice(None)
            if 8 < x_ < T - 8 and 8 < y_ < T - 8:
                v = (slice(y_ - 7, y_ + 8), slice(x_ - 7, x_ + 8))
                r[v] = np.maximum(r[v], h * np.clip(1 - np.hypot(dx[v], dy[v]) / 5.6, 0, 1) ** 0.6)
            else:
                r = np.maximum(r, h * np.clip(1 - np.hypot(dx, dy) / 5.6, 0, 1) ** 0.6)
    spectre = np.fft.rfft2(rng.normal(size=(T, T)))
    fy, fx = np.fft.fftfreq(T)[:, None], np.fft.rfftfreq(T)[None]
    fr = np.hypot(fx, fy) * T
    vers = np.zeros((T, T))
    for f0, p in ((17, 1.0), (30, 0.55)):
        b = np.fft.irfft2(spectre * np.exp(-((fr - f0) / 4.5) ** 2) * np.exp(1j * f0), (T, T))
        vers += p * (1 - np.abs(b / b.std()))
    vers = np.clip((vers - vers.min()) / (vers.max() - vers.min()), 0, 1)
    vers = np.argsort(np.argsort(vers.reshape(-1))).reshape(T, T) / (T * T)
    im = np.stack([r, vers, np.zeros_like(r)], axis=2)
    Image.fromarray((np.clip(im, 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(sortie, "ras.png"))
    grain(sortie, rng)
    oeil(sortie, rng)


def grain(sortie, rng, T=512):
    """Grain de peau répétable : relief (rouge, vert) et creux des pores (bleu)."""
    from PIL import Image
    fy, fx = np.fft.fftfreq(T)[:, None] * T, np.fft.rfftfreq(T)[None] * T

    def bande(f0, l, etire=1.0):
        s = np.fft.rfft2(rng.normal(size=(T, T)))
        b = np.fft.irfft2(s * np.exp(-((np.hypot(fx * etire, fy) - f0) / l) ** 2), (T, T))
        return b / b.std()
    # Pores : petites cuvettes en désordre, d'inégale profondeur.
    h = np.zeros((T, T), F)
    yy, xx = np.mgrid[-6:7, -6:7]
    n = 52
    for i in range(n):
        for j in range(n):
            x, y = (i + rng.uniform(0, 1)) * T / n, (j + rng.uniform(0, 1)) * T / n
            r = rng.uniform(1.6, 3.4)
            ix, iy = int(x), int(y)
            c = rng.uniform(0.3, 1.0) * np.exp(-(((xx + ix - x) ** 2 + (yy + iy - y) ** 2) / r ** 2))
            np.add.at(h, ((yy + iy) % T, (xx + ix) % T), -c)
    # Fines lignes croisées entre les pores.
    lignes = -np.exp(-(bande(46, 12, 1.5) / 0.35) ** 2) * 0.35 - np.exp(-(bande(40, 12, 0.7) / 0.35) ** 2) * 0.30
    h = np.clip(h, -1.4, 0) + lignes + bande(24, 8) * 0.10
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / 2
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / 2
    im = np.stack([0.5 - gx * 0.55, 0.5 + gy * 0.55, np.clip(1.0 + h * 0.55, 0, 1)], axis=2)
    Image.fromarray((np.clip(im, 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(sortie, "grain_peau.png"))


def oeil(sortie, rng, T=512):
    """Blanc veiné, iris neutre (le jeu le colore) ; transparence = iris."""
    from PIL import Image
    yy, xx = (np.mgrid[0:T, 0:T] + 0.5) / T - 0.5
    a = np.hypot(xx, yy) * 3.2  # angle depuis l'axe, en radians
    b = np.arctan2(yy, xx)

    def fibres(n, g):
        k = np.linspace(0, 1, n * 2 + 1)
        v = np.random.default_rng(g).uniform(0, 1, n * 2 + 1)
        v[-1] = v[0]
        return np.interp((b / math.tau + 0.5 + 0.004 * np.sin(a * 60 + g)) % 1.0, k, v)
    t = np.clip((a - 0.17) / (0.50 - 0.17), 0, 1)
    f = 0.55 * fibres(130, 1) + 0.45 * fibres(47, 2)
    iris = 0.30 + 0.50 * f * (0.65 + 0.35 * np.sin(t * 9 + fibres(23, 3) * 5)) + 0.22 * np.exp(-((t - 0.30) / 0.14) ** 2)
    iris *= 1 - 0.80 * lisse(t, 0.74, 1.0)
    iris = iris * lisse(a, 0.155, 0.185) + 0.006
    s = np.fft.rfft2(rng.normal(size=(T, T)))
    fy, fx = np.fft.fftfreq(T)[:, None] * T, np.fft.rfftfreq(T)[None] * T
    v = np.fft.irfft2(s * np.exp(-((np.hypot(fx, fy) - 14) / 7) ** 2), (T, T))
    veines = np.exp(-(v / v.std() / 0.07) ** 2) * lisse(a, 0.62, 1.05) * 0.55
    blanc = np.stack([0.80 - 0.06 * lisse(a, 0.7, 1.4), 0.76 - 0.20 * lisse(a, 0.7, 1.4) - 0.42 * veines, 0.73 - 0.24 * lisse(a, 0.7, 1.4) - 0.42 * veines], axis=2)
    m = 1 - lisse(a, 0.475, 0.525)
    c = blanc * (1 - m[..., None]) + iris[..., None] * m[..., None]
    c = np.where(c <= 0.0031308, c * 12.92, 1.055 * np.maximum(c, 1e-6) ** (1 / 2.4) - 0.055)
    Image.fromarray((np.clip(np.dstack([c, m]), 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(sortie, "oeil.png"))


if __name__ == "__main__":
    if sys.argv[1] == "--planches":
        planches(sys.argv[2])
    else:
        from tetes import Tete
        os.makedirs(sys.argv[1], exist_ok=True)
        tetes_ = {}
        for demande in sys.argv[2:]:
            nom_, coupes = demande.split(":")
            for coupe in coupes.split(","):
                t_ = Tete(nom_)
                ch_ = Chevelure(t_, sum(map(ord, demande)))
                COUPES[coupe](ch_)
                tri = ch_.exporter(os.path.join(sys.argv[1], "cheveux_%s_%s.glb" % (nom_, coupe)))
                print("fait :", nom_, coupe, tri, "triangles", flush=True)
