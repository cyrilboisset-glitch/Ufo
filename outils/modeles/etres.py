"""Arrivants : créatures sculptées en argile (champ de distance), peintes, puis cuites sur un modèle léger.

Usage : python outils/modeles/etres.py <sortie> [noms...]          cuisson complète
        python outils/modeles/etres.py --apercu <sortie> [noms...] image rapide de la sculpture
Le bleu de la texture d'état (« _o ») donne la lueur, et non le métal.
"""
import math
import os
import sys
import time

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy
import numpy as np
from mathutils import Vector

import atelier as A
import corps as C
from argile import BOSSE, CHITINE, CREUSE, LUEUR, OS, PEAU, SILLON, Argile, courbe, norme

COTES = (("D", 1.0), ("G", -1.0))
V = np.array


def m_(p, s):
    return V((p[0] * s, p[1], p[2]), float)


def entre(a, b, t, *d):
    """Point entre a et b, décalé de d."""
    r = V(a, float) + (V(b, float) - V(a, float)) * t
    return r + V(d, float) if d else r


def matiere_argile():
    """Peinture des sommets, plus le grain que le maillage ne porte pas."""
    k = A.Noeuds("argile")
    pos = k.n("TexCoord", sortie=3)
    teinte = k.n("Attribute", attribute_name="teinte")
    etat = k.n("SeparateColor", k.n("Attribute", attribute_name="etat"))
    rug, lum, chit = etat, etat.node.outputs[1], etat.node.outputs[2]
    peau = k.math("SUBTRACT", 1.0, chit)
    cel = k.n("TexVoronoi", pos, Scale=150.0, feature="DISTANCE_TO_EDGE")
    joint = k.lisse(cel, 0.0, 0.16)
    fin = k.bruit(140.0, 4.0, 0.6)
    c = k.melange(k.math("MULTIPLY", k.math("SUBTRACT", 1.0, joint), k.math("MULTIPLY", peau, 0.22)), teinte, k.melange(1.0, teinte, (0.30, 0.28, 0.30), "MULTIPLY"))
    c = k.melange(1.0, c, k.n("CombineColor", *[k.n("MapRange", fin, 0.3, 0.7, 0.86, 1.14)] * 3), "MULTIPLY")
    # Rayures fines et éclats sur la chitine.
    v = k.n("Mapping", pos, (0, 0, 0), (0.7, 0.4, 0.9), (20, 190, 36))
    raie = k.math("MULTIPLY", k.lisse(k.bruit(3.0, 2.0, 0.5, v), 0.68, 0.76), k.math("MULTIPLY", chit, k.lisse(k.bruit(7.0, 3.0), 0.48, 0.62)))
    c = k.melange(k.math("MULTIPLY", raie, 0.45), c, (0.45, 0.42, 0.44))
    r = k.math("ADD", rug, k.math("MULTIPLY", raie, 0.22))
    large = k.n("AmbientOcclusion", Distance=0.25, samples=6, sortie=1)
    orm = k.n("CombineColor", large, r, lum)
    haut = k.math("ADD", k.math("MULTIPLY", joint, peau), k.math("MULTIPLY", fin, 0.5))
    relief = k.n("Bump", Strength=0.55, Distance=0.0013, Height=haut)
    g = k.t.nodes.new("ShaderNodeGroup")
    g.node_tree = A._mode()
    p = k.n("BsdfPrincipled", c, 0.0, r)
    k.t.links.new(relief, p.node.inputs["Normal"])
    # Aperçu : la lueur brille.
    vrai = k.n("AddShader", p, k.n("Emission", teinte, k.math("MULTIPLY", k.math("POWER", lum, 2.0), 2.6)))
    a = k.n("MixShader", k.math("GREATER_THAN", g.outputs[0], 0.5), vrai, k.n("Emission", c, 1.0))
    b = k.n("MixShader", k.math("GREATER_THAN", g.outputs[0], 1.5), a, k.n("Emission", orm, 1.0))
    k.n("OutputMaterial", b)
    return k.m


def maillage(nom, v, f, coul, etat):
    """Objet Blender à partir de tableaux (rapide même avec un million de sommets)."""
    me = bpy.data.meshes.new(nom)
    me.vertices.add(len(v))
    me.vertices.foreach_set("co", np.stack([v[:, 0], -v[:, 2], v[:, 1]], axis=1).astype(np.float32).ravel())
    me.loops.add(len(f) * f.shape[1])
    me.loops.foreach_set("vertex_index", f.astype(np.int32).ravel())
    me.polygons.add(len(f))
    me.polygons.foreach_set("loop_start", np.arange(0, len(f) * f.shape[1], f.shape[1], dtype=np.int32))
    me.update(calc_edges=True)
    me.shade_smooth()
    for n, t in (("teinte", coul), ("etat", etat)):
        a = me.attributes.new(n, "FLOAT_COLOR", "POINT")
        a.data.foreach_set("color", np.concatenate([t, np.ones((len(t), 1))], axis=1).astype(np.float32).ravel())
    o = bpy.data.objects.new(nom, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def boudin(c, r, cotes, aplat=1.0, travers=(1, 0, 0)):
    """Tube à rayon variable : sommets, quadrilatères, avancement de chaque sommet."""
    tg = np.gradient(c, axis=0)
    tg /= np.linalg.norm(tg, axis=1, keepdims=True) + 1e-12
    u = np.tile(norme(travers), (len(c), 1))
    u = u - tg * (u * tg).sum(axis=1, keepdims=True)
    u /= np.linalg.norm(u, axis=1, keepdims=True) + 1e-12
    w = np.cross(tg, u)
    a = np.linspace(0, math.tau, cotes, endpoint=False)
    v = c[:, None] + r[:, None, None] * (u[:, None] * np.cos(a)[None, :, None] * aplat + w[:, None] * np.sin(a)[None, :, None])
    n = len(c)
    i = np.arange((n - 1) * cotes).reshape(n - 1, cotes)
    j = np.roll(i, -1, axis=1)
    f = np.stack([i, j, j + cotes, i + cotes], axis=2).reshape(-1, 4)
    return v.reshape(-1, 3), f, np.repeat(np.linspace(0, 1, n), cotes)


class Etre:
    def __init__(self, nom, os_, parents, epais=None):
        A.raz()
        self.nom = nom
        self.j = {n: V(a, float) for n, (a, b) in os_.items()}
        self.bouts = {n: V(b, float) for n, (a, b) in os_.items()}
        self.noms = list(os_)
        self.parents = parents
        self.epais = epais or {}
        self.o = A.Ouvrage(nom, None)
        self.o.poids_en = self.poids_en
        self.o.poids_peau = self.poids_peau
        self.o.cage = (0.009, 0.022)
        self.mat = matiere_argile()
        self.pointes = []
        self.t0 = time.time()

    def os_de(self):
        return [(self.j[n], self.bouts[n]) for n in self.noms]

    def poids_en(self, p):
        w = np.zeros(len(self.noms))
        p = np.asarray(p, float)
        for i, n in enumerate(self.noms):
            a, b = self.j[n], self.bouts[n]
            ab = b - a
            t = max(0.0, min(1.0, float((p - a) @ ab) / max(float(ab @ ab), 1e-9)))
            w[i] = 1.0 / (np.linalg.norm(p - (a + ab * t)) / self.epais.get(n, 1.0) + 0.012) ** 5
        w[w < w.max() * 0.02] = 0
        return w / w.sum()

    def poids_peau(self, pts, tris):
        import poids
        return poids.peser_et_couper([tuple(p) for p in pts], tris, self.os_de(), [self.epais.get(n, 1.0) for n in self.noms], self.noms)

    def masse(self, argile, palette, triangles, poids="corps", couche=0, **k):
        """Extrait la sculpture : version fine et version légère."""
        v, f, coul, etat = argile.extraire(self.os_de(), [A.srgb(c) for c in palette], **k)
        fin = maillage("fin", v, f, coul, etat)
        fin.data.materials.append(self.mat)
        print("  sculpture %s : %d sommets, %.0f s" % (self.nom, len(v), time.time() - self.t0), flush=True)
        self.fin = fin
        self.o.pieces.append({"hd": fin, "ld": None, "poids": poids, "couche": couche, "groupe": "corps", "triangles": triangles})

    def pointe(self, points, rayons, base="#2a2320", bout="#cfc4ae", poids="corps", couche=2, aplat=1.0, travers=(1, 0, 0), cotes=6, anneaux=3, lueur=0.0, rug=0.34, strie=0.03, sym=True, groupe="corps"):
        """Griffe, dent, corne ou épine : foncée à la racine, claire à la pointe. poids : os (« brasD » → symétrique)."""
        cb, cc = np.array(A.srgb(base)), np.array(A.srgb(bout))
        for s in ((1.0, -1.0) if sym else (1.0,)):
            pts = [m_(q, s) for q in points]
            for fin in (True, False):
                c = courbe(pts, 10 if fin else max(1, anneaux))
                if len(pts) == 2 and not fin:
                    c = np.array(pts)
                t = np.linspace(0, 1, len(c))
                r = np.interp(t, np.linspace(0, 1, len(rayons)), rayons)
                if fin:
                    r = r * (1 + strie * np.sin(t * 60) * (1 - t))
                v, f, av = boudin(c, r, 24 if fin else cotes, aplat, m_(travers, s))
                g = (0.5 - 0.5 * np.cos(np.pi * np.clip(av * 1.15 - 0.08, 0, 1)))[:, None]
                coul = cb + (cc - cb) * g
                etat = np.stack([rug + 0.2 * (1 - g[:, 0]), lueur * g[:, 0], np.zeros(len(v))], axis=1)
                o = maillage("pointe", v, f, coul, etat)
                if fin:
                    o.data.materials.append(self.mat)
                    hd = o
                else:
                    ld = o
            w = poids if s > 0 or not poids.endswith("D") else poids[:-1] + "G"
            self.o.pieces.append({"hd": hd, "ld": ld, "poids": w, "couche": couche, "groupe": groupe})

    def bille(self, centre, r, poids="tete", iris=None, pupille=0.30, vise=(0, 0, -1), couche=2, aplat=0.85, sym=True, lueur="#ffffff", fente=False):
        """Œil : globe lumineux, pupille sombre, bord éteint."""
        cl = np.array(A.srgb(iris or lueur))
        for s in ((1.0, -1.0) if sym else (1.0,)):
            for fin in (True, False):
                n, m = (48, 32) if fin else (8, 6)
                axe = norme(m_(vise, s))
                x = norme(np.cross((0, 1, 0), axe)) if abs(axe[1]) < 0.95 else V((1.0, 0, 0))
                y = np.cross(axe, x)
                th = np.linspace(0, np.pi, m + 1)
                ph = np.linspace(0, math.tau, n, endpoint=False)
                T, P = np.meshgrid(th, ph, indexing="ij")
                d = np.stack([np.sin(T) * np.cos(P), np.sin(T) * np.sin(P), np.cos(T)], axis=2).reshape(-1, 3)
                v = m_(centre, s) + r * (d[:, :1] * x + d[:, 1:2] * y + d[:, 2:3] * axe * aplat)
                i = np.arange(m * n).reshape(m, n)
                j = np.roll(i, -1, axis=1)
                f = np.stack([i, i + n, j + n, j], axis=2).reshape(-1, 4)
                a = np.hypot(d[:, 0] * (2.6 if fente else 1.0), d[:, 1] * (0.55 if fente else 1.0))
                a = np.where(d[:, 2] > 0, a, 2.0)
                ir = np.clip((a - pupille) / 0.07, 0, 1) * np.clip((1.02 - np.hypot(d[:, 0], d[:, 1])) / 0.22, 0, 1) * (d[:, 2] > 0)
                ang = np.arctan2(d[:, 1], d[:, 0])
                fibres = 0.78 + 0.13 * np.sin(ang * 23 + 2 * np.sin(ang * 5)) + 0.09 * np.sin(ang * 41 + 1.3)
                rr = np.clip((np.hypot(d[:, 0], d[:, 1]) - pupille) / (1 - pupille), 0, 1)
                rayon = fibres * (1.05 - 0.80 * rr ** 1.4)  # clair près de la pupille, sombre au bord
                coul = np.outer(ir * rayon, cl) + 0.006
                o = maillage("oeil", v, f, coul, np.stack([np.full(len(v), 0.10), ir * rayon, np.zeros(len(v))], axis=1))
                if fin:
                    o.data.materials.append(self.mat)
                    hd = o
                else:
                    ld = o
            self.o.pieces.append({"hd": hd, "ld": ld, "poids": poids, "couche": couche, "groupe": "corps"})

    def finir(self, sortie, taille):
        for p in self.o.pieces:
            if p["ld"] is None:
                p["ld"] = A.alleger(A.copie(p["hd"]), p["triangles"])
        A.HALO = True
        self.o.cuire(self.noms, sortie, taille)
        A.exporter(os.path.join(sortie, self.nom + ".glb"), self, self.noms, self.parents, self.o.sorties)
        n = sum(len(o.data.polygons) for o in self.o.sorties)
        print("fait : %s, %d faces, %.0f s" % (self.nom, n, time.time() - self.t0), flush=True)

    def apercu(self, chemin):
        from apercu import apercu
        apercu(self.o.pieces, chemin, float(self.v_max()))
        print("aperçu %s %.0f s" % (self.nom, time.time() - self.t0), flush=True)

    def v_max(self):
        return max(v.co.z for p in self.o.pieces if p["ld"] is None for v in p["hd"].data.vertices)


def bipede(b):
    """Squelette symétrique à partir des points d'un côté."""
    o = {"bassin": (b["bassin"], b["colonne"]), "colonne": (b["colonne"], b["poitrine"]), "poitrine": (b["poitrine"], b["cou"]),
         "cou": (b["cou"], b["tete"]), "tete": (b["tete"], b["sommet"])}
    for c, s in COTES:
        for n, a, z in (("bras", "epaule", "coude"), ("avant", "coude", "poignet"), ("main", "poignet", "doigts"),
                        ("cuisse", "hanche", "genou"), ("tibia", "genou", "cheville"), ("pied", "cheville", "orteil")):
            o[n + c] = (m_(b[a], s), m_(b[z], s))
    return {n: o[n] for n in C.NOMS_OS}


# --- Anatomie commune -----------------------------------------------------------------------------

def main_(g, e, s_, poignet, doigts, r=0.018, longueur=0.13, nb=3, griffe=0.07, ecart=0.034, cotes="DG", pouce=True, base="#171310", bout="#d8cfba"):
    """Main à longs doigts noueux et griffus. s_ : échelle de la paume."""
    for c, s in COTES:
        if c not in cotes:
            continue
        a, b = m_(poignet, s), m_(doigts, s)
        ax = norme(b - a)
        tr = norme(np.cross(ax, V((s, 0.0, 0.0))))  # d'un bord à l'autre de la main
        dv = np.cross(tr, ax)  # vers la paume ou le dos
        if dv[0] * s > 0:
            dv = -dv
        g.tube([entre(a, b, -0.10), entre(a, b, 0.55)], [r * 1.35, 0.026 * s_], fondu=0.014, sym=False)
        g.oeuf(entre(a, b, 0.62), (0.026 * s_, 0.062 * s_, 0.046 * s_), fondu=0.018, axe=ax, travers=dv, sym=False)
        for k in range(nb):
            u = (k - (nb - 1) / 2) * ecart * s_
            p0 = entre(a, b, 0.85) + tr * u * 0.8
            p1 = b + tr * u * 1.25 + ax * longueur * 0.28
            p2 = b + tr * u * 1.5 + ax * longueur * 0.62 + dv * longueur * 0.16
            p3 = b + tr * u * 1.5 + ax * longueur * 0.90 + dv * longueur * 0.42
            g.tube([p0, p1, p2, p3], [r * 0.9, r * 0.85, r * 1.12, r * 0.80, r * 1.05, r * 0.72, r * 0.6], fondu=0.010, sym=False, n=5)
            g.oeuf(p1 - dv * r * 0.5, (r * 0.9, r * 1.2, r), CHITINE, fondu=0.006, axe=ax, sym=False)
            d = norme(p3 - p2)
            e.pointe([p3 - d * 0.012, p3 + d * griffe * 0.5 + dv * griffe * 0.10, p3 + d * griffe * 0.9 + dv * griffe * 0.42], [r * 0.82, r * 0.55, 0.001], base, bout, "main" + c, 2, sym=False)
        if pouce:
            p0 = entre(a, b, 0.35) + V((0, 0, -0.03 * s_)) if tr[2] < 0 else entre(a, b, 0.35) + V((0, 0, -0.03 * s_))
            p1 = p0 + ax * longueur * 0.30 + V((0, 0, -0.042 * s_)) + dv * 0.012
            p2 = p1 + ax * longueur * 0.34 + V((0, 0, -0.012 * s_)) + dv * 0.020
            g.tube([p0, p1, p2], [r * 1.1, r * 0.95, r * 1.08, r * 0.65], fondu=0.012, sym=False, n=5)
            d = norme(p2 - p1)
            e.pointe([p2 - d * 0.010, p2 + d * griffe * 0.45, p2 + d * griffe * 0.75 + dv * griffe * 0.3], [r * 0.74, r * 0.5, 0.001], base, bout, "main" + c, 2, sym=False)


def pied(g, e, cheville, orteil, r=0.024, longueur=0.15, griffe=0.05, ouverture=0.42, base="#171310", bout="#cfc5ae"):
    """Pied de rapace : trois doigts devant, un ergot derrière."""
    a, b = V(cheville, float), V(orteil, float)
    g.tube([a, entre(a, b, 0.5, 0, 0.008, 0), b + V((0, 0.012, 0))], [r * 1.15, r * 0.95, r * 1.35], fondu=0.018)
    for k in (-1, 0, 1):
        d = norme((ouverture * k + 0.06, 0, -1))
        p1 = b + d * longueur * 0.45 + V((0, 0.012 - b[1] * 0.35, 0))
        p2 = b + d * longueur
        p2[1] = r * 0.62
        g.tube([b + V((0, 0.006, 0.01)), p1, p2], [r * 1.05, r * 0.86, r * 1.02, r * 0.70, r * 0.86, r * 0.55], fondu=0.016, n=5)
        g.oeuf(p1 + V((0, r * 0.5, 0)), (r * 0.8, r * 0.7, r * 1.2), CHITINE, fondu=0.008)
        e.pointe([p2 - d * 0.014 + V((0, r * 0.25, 0)), p2 + d * griffe * 0.55 + V((0, r * 0.35, 0)), p2 + d * griffe + V((0, -p2[1] + 0.003, 0))], [r * 0.68, r * 0.48, 0.001], base, bout, "piedD", 2)
    p = b + V((0, 0, longueur * 0.42))
    p[1] = r * 0.6
    g.tube([entre(a, b, 0.75), p], [r * 0.85, r * 0.5], fondu=0.014)
    e.pointe([p - V((0, 0, 0.01)), p + V((0, 0.004, griffe * 0.4)), p + V((0, -p[1] + 0.003, griffe * 0.75))], [r * 0.55, r * 0.4, 0.001], base, bout, "piedD", 2)


def jambe(g, b, r=1.0, plaques=True, ep=0.018):
    """Patte à jarret haut : cuisse puissante, tendons, tibia sec."""
    h, k, c = (V(b[n], float) for n in ("hanche", "genou", "cheville"))
    g.tube([h + V((0, 0.02, 0)), entre(h, k, 0.5), k], [0.082 * r, 0.070 * r, 0.044 * r], fondu=0.04)
    g.muscle(entre(h, k, -0.08, 0.01, 0, -0.02), entre(h, k, 1.0, -0.012, 0.01, -0.02), 0.050 * r, (-0.010, 0, -0.034 * r), fondu=0.014)
    g.muscle(entre(h, k, -0.05, 0.05, 0.02, 0.0), entre(h, k, 1.0, 0.020, 0.01, -0.005), 0.050 * r, (0.026 * r, 0, -0.010), fondu=0.014)
    g.muscle(entre(h, k, -0.05, 0.0, 0.0, 0.06), entre(h, k, 1.05, 0.0, -0.01, 0.026), 0.052 * r, (0.0, 0, 0.040 * r), fondu=0.014)
    g.muscle(entre(h, k, 0.0, -0.05, 0.0, 0.01), entre(h, k, 0.95, -0.024, 0, 0.005), 0.044 * r, (-0.018 * r, 0, 0.0), fondu=0.016)
    g.tube([k, entre(k, c, 0.5), c], [0.042 * r, 0.032 * r, 0.026 * r], fondu=0.02)
    g.muscle(entre(k, c, 0.0, 0.012, 0, 0.02), entre(k, c, 0.80, 0.004, 0, 0.012), 0.040 * r, (0.012 * r, 0.0, 0.034 * r), (0.4, 1.0, 0.85, 0.4, 0.2), fondu=0.012)
    g.muscle(entre(k, c, 0.0, -0.014, 0, 0.02), entre(k, c, 0.72, -0.004, 0, 0.012), 0.036 * r, (-0.012 * r, 0.0, 0.030 * r), (0.4, 1.0, 0.85, 0.4, 0.2), fondu=0.012)
    g.tube([entre(k, c, 0.55, 0, 0, 0.03 * r), entre(k, c, 1.0, 0, 0.0, 0.024 * r)], [0.012 * r, 0.014 * r], fondu=0.012)
    g.oeuf(k + V((0, 0.0, -0.016)), (0.040 * r, 0.052 * r, 0.040 * r), CHITINE, fondu=0.012, axe=h - c)
    if plaques:
        g.lamelles([entre(h, k, 0.02), entre(h, k, 0.92)], (1, 0.1, -0.45), (74, 60), 0.20 * r, 4, ep, feston=0.7)
        g.lamelles([entre(k, c, 0.06), entre(k, c, 0.94)], (0.18, 0.2, -1), (82, 64), 0.12 * r, 4, ep * 0.8, feston=0.7)


def bras(g, b, r=1.0, cotes=True, avant=True, plaques=True, ep=0.016):
    """Bras musclé ; sym=cotes : les deux côtés, sinon seulement le gauche pour l'avant-bras."""
    e_, k, p = (V(b[n], float) for n in ("epaule", "coude", "poignet"))
    g.oeuf(e_ + V((0.012, -0.012, 0)), (0.066 * r, 0.086 * r, 0.072 * r), fondu=0.030, axe=e_ - k)
    g.tube([e_, k], [0.046 * r, 0.032 * r], fondu=0.025)
    g.muscle(entre(e_, k, 0.02, -0.01, 0, -0.03), entre(e_, k, 0.98, -0.004, 0, -0.020), 0.040 * r, (-0.004, 0, -0.022 * r), fondu=0.010)
    g.muscle(entre(e_, k, 0.02, 0.01, 0, 0.035), entre(e_, k, 1.0, 0.004, 0, 0.022), 0.042 * r, (0.010 * r, 0, 0.026 * r), (0.4, 1.0, 0.95, 0.6, 0.3), fondu=0.010)
    g.oeuf(k + V((0, 0, 0.012)), (0.030 * r, 0.036 * r, 0.032 * r), CHITINE, fondu=0.012)
    if not avant:
        return
    lot = [True] if cotes else [False]
    f = -1.0
    pts = lambda *q: [V(x, float) if cotes else m_(x, f) for x in q]
    for sym in lot:
        g.tube(pts(k, entre(k, p, 0.4), p), [0.032 * r, 0.034 * r, 0.022 * r], fondu=0.018, sym=sym)
        for dx, dz, rr in ((0.016, -0.012, 0.030), (-0.014, -0.010, 0.028), (0.004, 0.020, 0.028)):
            a, z = pts(entre(k, p, -0.06, dx * 0.6 * r, 0, dz * 0.6 * r), entre(k, p, 0.90, dx * 0.4 * r, 0, dz * 0.4 * r))
            d = V((dx * 1.1 * r * (1 if cotes else f), 0, dz * 1.1 * r))
            g.muscle(a, z, rr * r, d, (0.45, 1.0, 0.85, 0.42, 0.22), fondu=0.008, sym=sym)
        if plaques:
            g.lamelles(pts(entre(k, p, 0.04), entre(k, p, 0.98)), (1 if cotes else f, 0.1, 0.35), (78, 62), 0.11 * r, 4, ep, feston=0.7, sym=sym)


def cotes_lueur(g, y0, pas, nb, x=0.15, z=0.0, r=0.010, prof=0.010, larg=0.75):
    """Fentes lumineuses entre les côtes."""
    for k in range(nb):
        y = y0 - pas * k
        g.lueur([(x * 0.42, y - 0.018, z - 0.13), (x * 0.95, y, z - 0.08), (x * 1.12, y + 0.022, z + 0.01)], [r * 0.35, r, r * 0.35], prof)


# --- Espèces --------------------------------------------------------------------------------------

def arpenteur():
    b = {"bassin": (0, 1.10, 0.06), "colonne": (0, 1.22, 0.07), "poitrine": (0, 1.46, 0.02), "cou": (0, 1.70, -0.08), "tete": (0, 1.83, -0.20),
         "sommet": (0, 2.04, -0.22), "epaule": (0.250, 1.61, -0.02), "coude": (0.365, 1.23, 0.08), "poignet": (0.360, 0.88, -0.13), "doigts": (0.355, 0.75, -0.18),
         "hanche": (0.125, 1.08, 0.05), "genou": (0.185, 0.67, -0.15), "cheville": (0.170, 0.29, 0.14), "orteil": (0.175, 0.055, -0.03)}
    e = Etre("arpenteur", bipede(b), C.PARENTS)
    g = Argile((-0.62, -0.01, -0.62), (0.62, 2.32, 0.50), 0.0036)
    t = V(b["tete"], float)
    # Tronc : taille étroite, cage large, dos voûté.
    g.oeuf((0, 1.10, 0.055), (0.125, 0.095, 0.100), fondu=0.04)
    g.tube([(0, 1.08, 0.06), (0, 1.24, 0.065), (0, 1.40, 0.035)], [0.095, 0.070, 0.10], fondu=0.05)
    g.oeuf((0, 1.52, 0.015), (0.158, 0.172, 0.128), fondu=0.05, axe=(0, 1, -0.22))
    g.oeuf((0.078, 1.585, -0.092), (0.092, 0.064, 0.028), fondu=0.018, axe=(0.25, 1, -0.1))
    g.muscle((0.165, 1.58, 0.06), (0.055, 1.20, 0.105), 0.056, (0.03, 0, 0.02), fondu=0.018)
    g.muscle((0.03, 1.76, -0.05), (0.235, 1.65, 0.0), 0.046, (0, 0.015, 0.02), fondu=0.02)
    g.muscle((0.125, 1.46, -0.02), (0.085, 1.12, 0.0), 0.040, (0.012, 0, -0.02), fondu=0.016)
    for k in range(4):
        g.oeuf((0.034, 1.405 - 0.068 * k, -0.052 + 0.016 * k), (0.033, 0.032, 0.026), fondu=0.010)
    for k in range(5):  # côtes
        y = 1.53 - 0.048 * k
        g.cordon([(0.06, y - 0.02, -0.12 + 0.012 * k), (0.135 - 0.006 * k, y, -0.06), (0.155 - 0.010 * k, y + 0.03, 0.04)], 0.014, 0.0055)
    # Cou à tendons.
    g.tube([(0, 1.64, -0.02), (0, 1.74, -0.09), t + V((0, 0.02, 0.02))], [0.085, 0.056, 0.058], fondu=0.04)
    for x in (0.018, 0.045):
        g.muscle((x * 1.6, 1.66, -0.10 + x * 0.6), t + V((x, -0.01, -0.01 + x * 0.5)), 0.018, (0.004, 0, -0.012), fondu=0.006)
    bras(g, b, 1.0, False, True)
    jambe(g, b, 1.02)
    pied(g, e, b["cheville"], b["orteil"], 0.025, 0.155, 0.055)
    main_(g, e, 1.0, b["poignet"], b["doigts"], 0.0155, 0.15, 3, 0.085, cotes="G")
    # Tête basse et longue, crâne rejeté en arrière.
    g.oeuf(t + V((0, 0.055, -0.005)), (0.070, 0.078, 0.115), fondu=0.03)
    g.tube([t + V((0, 0.095, 0.02)), t + V((0, 0.165, 0.13)), t + V((0, 0.195, 0.27)), t + V((0, 0.165, 0.42))], [0.072, 0.070, 0.046, 0.010], fondu=0.04, aplat=0.82)
    g.tube([t + V((0, 0.035, -0.07)), t + V((0, 0.008, -0.155)), t + V((0, -0.012, -0.205))], [0.052, 0.040, 0.024], fondu=0.03, aplat=1.15)
    g.muscle(t + V((0.030, 0.005, -0.17)), t + V((0.070, 0.045, 0.0)), 0.024, (0.014, -0.006, 0), fondu=0.012)  # pommettes
    g.tube([t + V((0, -0.030, -0.02)), t + V((0, -0.050, -0.10)), t + V((0, -0.045, -0.175))], [0.040, 0.028, 0.017], fondu=0.016, aplat=1.2)  # mâchoire
    g.creuser(t + V((0, -0.026, -0.165)), (0.034, 0.011, 0.060), fondu=0.008)
    g.oeuf(t + V((0, 0.020, -0.185)), (0.020, 0.012, 0.028), CHITINE, fondu=0.012)
    g.muscle(t + V((0.012, 0.062, -0.150)), t + V((0.086, 0.098, -0.010)), 0.021, (0.010, 0.014, -0.012), mat=CHITINE, fondu=0.010)  # arcade
    g.creuser(t + V((0.050, 0.046, -0.112)), (0.026, 0.017, 0.024), fondu=0.008)
    g.creuser(t + V((0.074, 0.058, -0.052)), (0.016, 0.012, 0.018), fondu=0.006)
    e.bille(t + V((0.044, 0.045, -0.100)), 0.0185, iris="#7df3ff", vise=(0.55, 0.05, -1), fente=True)
    e.bille(t + V((0.069, 0.058, -0.050)), 0.0125, iris="#7df3ff", vise=(1, 0.1, -0.5), pupille=0.2)
    g.lamelles([t + V((0, 0.06, -0.09)), t + V((0, 0.115, 0.06)), t + V((0, 0.150, 0.22)), t + V((0, 0.150, 0.41))], (0, 1, -0.1), (52, 74, 80, 88), 0.16, 7, 0.013, feston=1.0)
    g.lueur([t + V((0.066, 0.080, -0.01)), t + V((0.071, 0.120, 0.12)), t + V((0.048, 0.150, 0.26)), t + V((0.014, 0.150, 0.37))], [0.006, 0.0115, 0.010, 0.004], 0.012)
    for k in range(5):  # dents
        a = k / 4
        x = 0.030 - 0.022 * a
        z = -0.120 - 0.070 * a
        e.pointe([t + V((x, -0.010 - 0.004 * a, z)), t + V((x, -0.030, z - 0.004))], [0.0052, 0.0008], "#8a7a60", "#efe8d6", "tete", 2, cotes=4)
        e.pointe([t + V((x * 0.85, -0.046, z + 0.008)), t + V((x * 0.85, -0.027, z + 0.004))], [0.0046, 0.0008], "#8a7a60", "#efe8d6", "tete", 2, cotes=4)
    e.pointe([t + V((0.050, -0.030, -0.06)), t + V((0.082, -0.075, -0.150)), t + V((0.040, -0.110, -0.215))], [0.020, 0.014, 0.0015], poids="tete")
    # Dos et épaules cuirassés.
    g.lamelles([(0, 1.74, -0.06), (0, 1.56, 0.02), (0, 1.32, 0.05), (0, 1.02, 0.05)], (0, 0.15, 1), (58, 66, 60, 48), (0.20, 0.27, 0.24, 0.22), 8, 0.020, feston=1.1, joint=0.8)
    g.lamelles([(0.165, 1.69, -0.01), (0.262, 1.60, -0.01), (0.335, 1.36, 0.04)], (1, 0.55, 0), (96, 96, 70), (0.17, 0.15, 0.13), 4, 0.026, 0.3, feston=1.3, joint=0.7)
    for y, h in ((1.70, 0.09), (1.585, 0.13), (1.46, 0.12), (1.335, 0.09), (1.215, 0.065)):
        e.pointe([(0, y, 0.10 + (1.70 - y) * 0.09), (0, y + 0.02, 0.15 + (1.70 - y) * 0.09 + h * 0.3), (0, y + 0.02 + h * 0.4, 0.15 + h * 1.1 + (1.70 - y) * 0.09)], [0.026, 0.018, 0.001], "#0b1016", "#4fa7b5", aplat=0.5, sym=False)
    cotes_lueur(g, 1.506, 0.048, 4, 0.142, 0.0, 0.0115, 0.012)
    for f0 in (0.16, 0.42):  # veines des cuisses et des tibias
        h_, k_ = V(b["hanche"], float), V(b["genou"], float)
        g.lueur([entre(h_, k_, f0, -0.02, 0, -0.09), entre(h_, k_, f0 + 0.22, 0.03, 0, -0.08), entre(h_, k_, f0 + 0.40, 0.0, 0, -0.07)], [0.003, 0.0085, 0.003], 0.008)
    e.pointe([b["coude"], V(b["coude"]) + V((0.02, 0.02, 0.09)), V(b["coude"]) + V((0.03, 0.09, 0.19))], [0.030, 0.019, 0.001], "#0b1016", "#4fa7b5", "avantD")
    # Avant-bras droit : canon vivant.
    k_, p = V(b["coude"], float), V(b["poignet"], float)
    ax = norme(p - k_)
    fin = p + ax * 0.17
    g.tube([k_, entre(k_, p, 0.35), entre(k_, p, 0.8), fin], [0.042, 0.082, 0.078, 0.058, 0.060], fondu=0.02, sym=False)
    y_ = norme(np.cross(ax, (0, 0, 1)))
    w_ = np.cross(ax, y_)
    for q in range(6):
        a = math.tau * q / 6 + 0.3
        d = y_ * math.cos(a) + w_ * math.sin(a)
        g.muscle(entre(k_, p, 0.10) + d * 0.050, p + ax * 0.10 + d * 0.052, 0.024, d * 0.030, fondu=0.008, sym=False)
    g.creuser(fin + ax * 0.05, (0.040, 0.075, 0.040), fondu=0.010, axe=ax, canal=2, val=1.0, sym=False)
    for q in range(4):
        c = entre(k_, p, 0.34 + 0.24 * q)
        ray = (0.090, 0.092, 0.082, 0.066)[q]
        g.lueur([c + (y_ * math.cos(a) + w_ * math.sin(a)) * ray for a in np.linspace(0, math.tau, 13)], 0.0085, 0.010, sym=False, n=2)
    g.lamelles([entre(k_, p, 0.0), p + ax * 0.13], (1, 0.2, 0.5), 58, 0.16, 5, 0.018, sym=False)
    for q in range(3):
        a = math.tau * q / 3 + 0.9
        d = y_ * math.cos(a) + w_ * math.sin(a)
        e.pointe([p + ax * 0.06 + d * 0.062, fin + ax * 0.03 + d * 0.080, fin + ax * 0.115 + d * 0.040], [0.022, 0.019, 0.002], "#0b1016", "#4fa7b5", "avantD", sym=False)
    e.masse(g, ["#0d2731", "#24525a", "#5f857e", "#040c11", "#0a0f15", "#3d8d9b", "#cfc5ae", "#36e4ff", "#081318", "#56303a"], 9000, motif=1, force=0.85, frequence=52.0, relief=0.0042, fibre=30.0)
    return e


def ravisseur():
    b = {"bassin": (0, 1.00, 0.10), "colonne": (0, 1.12, 0.10), "poitrine": (0, 1.36, 0.0), "cou": (0, 1.57, -0.16), "tete": (0, 1.63, -0.31),
         "sommet": (0, 1.80, -0.44), "epaule": (0.315, 1.54, -0.09), "coude": (0.485, 1.13, 0.05), "poignet": (0.450, 0.76, -0.18), "doigts": (0.440, 0.65, -0.25),
         "hanche": (0.145, 0.98, 0.08), "genou": (0.225, 0.58, -0.15), "cheville": (0.195, 0.25, 0.16), "orteil": (0.205, 0.058, -0.02)}
    e = Etre("ravisseur", bipede(b), C.PARENTS)
    g = Argile((-0.80, -0.01, -0.85), (0.80, 2.05, 0.55), 0.0036)
    t = V(b["tete"], float)
    g.oeuf((0, 1.00, 0.09), (0.140, 0.100, 0.115), fondu=0.04)
    g.tube([(0, 0.98, 0.09), (0, 1.14, 0.10), (0, 1.30, 0.03)], [0.105, 0.085, 0.13], fondu=0.05)
    g.oeuf((0, 1.42, -0.01), (0.205, 0.185, 0.165), fondu=0.06, axe=(0, 1, -0.45))
    g.oeuf((0.110, 1.455, -0.150), (0.120, 0.080, 0.040), fondu=0.018, axe=(0.3, 1, -0.45))
    g.muscle((0.215, 1.46, 0.06), (0.07, 1.10, 0.15), 0.075, (0.035, 0, 0.03), fondu=0.02)
    g.muscle((0.02, 1.62, -0.06), (0.300, 1.58, -0.06), 0.085, (0, 0.045, 0.045), fondu=0.03)
    g.muscle((0.165, 1.34, -0.05), (0.100, 1.02, 0.02), 0.050, (0.016, 0, -0.02), fondu=0.016)
    for k in range(4):
        g.oeuf((0.042, 1.285 - 0.070 * k, -0.095 + 0.034 * k), (0.041, 0.034, 0.030), fondu=0.010)
    for k in range(4):
        y = 1.42 - 0.052 * k
        g.cordon([(0.08, y - 0.03, -0.17 + 0.02 * k), (0.185 - 0.008 * k, y, -0.09), (0.21 - 0.012 * k, y + 0.03, 0.04)], 0.016, 0.0065)
    # Cou de taureau, tendu vers l'avant.
    g.tube([(0, 1.50, -0.08), (0, 1.60, -0.18), t + V((0, 0.02, 0.03))], [0.125, 0.092, 0.080], fondu=0.05)
    for x in (0.025, 0.062):
        g.muscle((x * 1.8, 1.49, -0.17 + x * 0.6), t + V((x, -0.02, 0.0)), 0.026, (0.006, -0.008, -0.01), fondu=0.007)
    bras(g, b, 1.42, True, True, True, 0.020)
    jambe(g, b, 1.28, True, 0.022)
    pied(g, e, b["cheville"], b["orteil"], 0.032, 0.20, 0.085, bout="#d9cbb4", base="#1a0c0e")
    main_(g, e, 1.25, b["poignet"], b["doigts"], 0.020, 0.15, 3, 0.13, base="#1a0c0e", bout="#e2d5bf")
    # Tête en coin, gueule à quatre mandibules.
    g.oeuf(t + V((0, 0.040, 0.0)), (0.088, 0.072, 0.130), fondu=0.03, axe=(0, 1, -0.25))
    g.tube([t + V((0, 0.055, 0.06)), t + V((0, 0.110, 0.16)), t + V((0, 0.100, 0.29))], [0.082, 0.066, 0.014], fondu=0.04, aplat=1.1)
    g.tube([t + V((0, 0.030, -0.08)), t + V((0, 0.012, -0.165))], [0.060, 0.034], fondu=0.03, aplat=1.2)
    g.muscle(t + V((0.045, -0.005, -0.15)), t + V((0.090, 0.025, 0.02)), 0.032, (0.016, 0, 0), fondu=0.012)
    g.creuser(t + V((0, -0.012, -0.165)), (0.040, 0.030, 0.060), fondu=0.010, canal=2, val=0.75)
    g.muscle(t + V((0.014, 0.060, -0.155)), t + V((0.110, 0.090, 0.0)), 0.026, (0.010, 0.018, -0.016), mat=CHITINE, fondu=0.010)
    for x, y, z, r in ((0.050, 0.036, -0.128, 0.0165), (0.082, 0.045, -0.085, 0.0135), (0.098, 0.052, -0.035, 0.0105)):
        g.creuser(t + V((x, y, z)), (r * 1.35, r * 0.95, r * 1.35), fondu=0.006)
        e.bille(t + V((x * 0.90, y - 0.001, z + 0.008)), r, iris="#ff6a8e", vise=(x * 16, 0.05, -1.0), fente=True)
    for dy, lg, ec in ((0.012, 0.13, 0.075), (-0.040, 0.17, 0.095)):
        e.pointe([t + V((0.045, dy * 0.6, -0.125)), t + V((ec, dy * 1.9, -0.130 - lg * 0.55)), t + V((0.024, dy * 1.5, -0.135 - lg))], [0.025, 0.018, 0.0015], "#2a1212", "#eadfca", "tete", 2, cotes=7, anneaux=4)
    for k in range(4):
        x = 0.030 - 0.018 * (k % 2)
        z = -0.172 - 0.012 * (k // 2)
        e.pointe([t + V((x, 0.016, z)), t + V((x, -0.012, z - 0.006))], [0.0065, 0.0008], "#6a4a40", "#f0e6d4", "tete", 2, cotes=4)
        e.pointe([t + V((x, -0.044, z + 0.012)), t + V((x, -0.018, z + 0.004))], [0.0060, 0.0008], "#6a4a40", "#f0e6d4", "tete", 2, cotes=4)
    g.lamelles([t + V((0, 0.05, -0.12)), t + V((0, 0.095, 0.04)), t + V((0, 0.085, 0.28))], (0, 1, -0.1), (50, 78, 92), 0.17, 5, 0.018, feston=1.2, joint=0.8)
    # Dos en écailles, épaules hérissées.
    g.lamelles([(0, 1.62, -0.14), (0, 1.50, 0.02), (0, 1.28, 0.08), (0, 0.94, 0.08)], (0, 0.35, 1), (70, 78, 66, 50), (0.24, 0.32, 0.29, 0.24), 7, 0.028, feston=1.2, joint=1.0)
    g.lamelles([(0.215, 1.66, -0.08), (0.335, 1.55, -0.08), (0.440, 1.24, 0.02)], (1, 0.6, 0), (104, 104, 74), (0.22, 0.20, 0.17), 4, 0.036, 0.3, feston=1.4, joint=0.9)
    for y, z, h in ((1.61, 0.10, 0.13), (1.50, 0.18, 0.20), (1.37, 0.22, 0.21), (1.24, 0.24, 0.16), (1.12, 0.24, 0.11)):
        e.pointe([(0, y, z - 0.02), (0, y + h * 0.30, z + h * 0.35), (0, y + h * 0.42, z + h)], [0.036, 0.025, 0.001], "#16080a", "#d0697a", aplat=0.45, sym=False)
        if h > 0.12:
            e.pointe([(0.105, y - 0.02, z - 0.05), (0.13, y + h * 0.20, z + h * 0.22), (0.15, y + h * 0.28, z + h * 0.62)], [0.026, 0.018, 0.001], "#16080a", "#d0697a", aplat=0.6)
    ep = V(b["epaule"], float)
    for z, h in ((-0.07, 0.10), (0.01, 0.15), (0.08, 0.10)):
        e.pointe([ep + V((0.055, 0.075, z)), ep + V((0.10, 0.12 + h * 0.35, z + 0.01)), ep + V((0.11, 0.10 + h, z + 0.05))], [0.030, 0.021, 0.001], "#16080a", "#d0697a", "brasD")
    # Faux d'avant-bras.
    k_, p = V(b["coude"], float), V(b["poignet"], float)
    ax = norme(p - k_)
    ext = norme((0.72, 0.0, 0.62))
    e.pointe([entre(k_, p, -0.12) + ext * 0.030, entre(k_, p, 0.45) + ext * 0.100, p + ax * 0.12 + ext * 0.105, p + ax * 0.34 + ext * 0.040, p + ax * 0.52 - ext * 0.045],
             [0.045, 0.078, 0.066, 0.040, 0.001], "#1c0a0c", "#efe4cf", "avantD", 2, aplat=0.16, travers=np.cross(ax, ext), cotes=8, anneaux=4, rug=0.24)
    e.pointe([k_ + V((0.01, 0.02, 0.03)), k_ + V((0.04, 0.08, 0.13)), k_ + V((0.05, 0.19, 0.22))], [0.040, 0.026, 0.001], "#16080a", "#d0697a", "avantD")
    # Braises : flancs, gorge, bras.
    cotes_lueur(g, 1.394, 0.052, 3, 0.195, -0.02, 0.014, 0.013)
    g.lueur([(0.012, 1.50, -0.30), (0.030, 1.40, -0.28), (0.012, 1.28, -0.22)], [0.004, 0.013, 0.004], 0.012)
    g.lueur([entre(ep, k_, 0.35, 0, 0, -0.10), entre(ep, k_, 0.75, -0.02, 0, -0.08), entre(k_, p, 0.25, -0.01, 0, -0.08), entre(k_, p, 0.75, -0.01, 0, -0.06)], [0.004, 0.011, 0.011, 0.004], 0.010)
    h_, gn = V(b["hanche"], float), V(b["genou"], float)
    g.lueur([entre(h_, gn, 0.12, -0.03, 0, -0.12), entre(h_, gn, 0.5, 0.0, 0, -0.12), entre(h_, gn, 0.85, -0.02, 0, -0.09)], [0.004, 0.012, 0.004], 0.010)
    e.masse(g, ["#2c0a10", "#7a2026", "#a8604e", "#0c0305", "#12070a", "#9c3346", "#e2d5bf", "#ff3a5e", "#180609", "#c0392b"], 9500, motif=1, force=0.9, frequence=42.0, relief=0.0052, fibre=24.0)
    return e


def carapace():
    b = {"bassin": (0, 0.90, 0.06), "colonne": (0, 1.02, 0.06), "poitrine": (0, 1.28, 0.0), "cou": (0, 1.50, -0.20), "tete": (0, 1.53, -0.33),
         "sommet": (0, 1.68, -0.46), "epaule": (0.415, 1.47, -0.06), "coude": (0.600, 1.03, 0.02), "poignet": (0.565, 0.62, -0.15), "doigts": (0.555, 0.48, -0.20),
         "hanche": (0.200, 0.88, 0.05), "genou": (0.280, 0.50, -0.09), "cheville": (0.270, 0.12, 0.06), "orteil": (0.285, 0.050, -0.10)}
    e = Etre("carapace", bipede(b), C.PARENTS)
    g = Argile((-0.98, -0.01, -0.78), (0.98, 2.18, 0.72), 0.0044)
    t = V(b["tete"], float)
    g.oeuf((0, 0.92, 0.05), (0.250, 0.160, 0.190), fondu=0.06)
    g.oeuf((0, 1.14, 0.00), (0.290, 0.240, 0.230), fondu=0.08)
    g.oeuf((0, 1.42, 0.03), (0.370, 0.270, 0.270), fondu=0.09)
    g.oeuf((0, 1.50, 0.16), (0.400, 0.320, 0.300), fondu=0.09)  # bosse dorsale
    g.oeuf((0.165, 1.365, -0.205), (0.185, 0.095, 0.030), fondu=0.030, axe=(0.25, 1, -0.2))
    for k in range(3):  # ventre annelé
        g.oeuf((0, 1.205 - 0.105 * k, -0.150 + 0.030 * k), (0.205 - 0.012 * k, 0.062, 0.095), fondu=0.014, sym=False)
    g.tube([(0, 1.44, -0.12), t + V((0, 0.02, 0.05))], [0.165, 0.110], fondu=0.06)
    bras(g, b, 2.05, True, True, False)
    e_, k_, p = (V(b[n], float) for n in ("epaule", "coude", "poignet"))
    # Jambes en colonnes.
    h_, gn, ch = (V(b[n], float) for n in ("hanche", "genou", "cheville"))
    jambe(g, b, 1.95, False)
    g.tube([ch + V((0, 0.02, 0)), V(b["orteil"]) + V((0, 0.03, 0.0))], [0.082, 0.078], fondu=0.03)
    for q in (-1, 0, 1):
        d = norme((0.40 * q + 0.10, 0, -1))
        o_ = V(b["orteil"], float)
        g.tube([o_ + V((0, 0.015, 0.02)), o_ + d * 0.10 + V((0, 0.0, 0)), o_ + d * 0.145 + V((0, -0.012, 0))], [0.054, 0.048, 0.034], fondu=0.018)
        g.oeuf(o_ + d * 0.150 + V((0, 0.008, 0)), (0.034, 0.030, 0.036), OS, fondu=0.006)
    # Poings massifs.
    main_(g, e, 2.05, b["poignet"], b["doigts"], 0.040, 0.165, 3, 0.07, ecart=0.038, base="#17141f", bout="#b9b0a4")
    # Petite tête enfoncée, front bas, mâchoire en étau.
    g.oeuf(t + V((0, 0.030, 0.0)), (0.105, 0.085, 0.120), fondu=0.03)
    g.muscle(t + V((0.0, 0.055, -0.13)), t + V((0.130, 0.075, 0.0)), 0.040, (0.02, 0.02, -0.02), mat=CHITINE, fondu=0.012)
    g.tube([t + V((0.075, -0.030, 0.0)), t + V((0.070, -0.060, -0.08)), t + V((0.020, -0.062, -0.135))], [0.044, 0.040, 0.026], fondu=0.02)
    g.creuser(t + V((0, -0.030, -0.130)), (0.055, 0.016, 0.050), fondu=0.008)
    for x, y, z, r in ((0.042, 0.022, -0.118, 0.0170), (0.080, 0.030, -0.084, 0.0120)):
        g.creuser(t + V((x, y, z)), (r * 1.35, r, r * 1.3), fondu=0.007)
        e.bille(t + V((x * 0.92, y, z + 0.009)), r, iris="#a9a0ff", vise=(x * 11, 0.0, -1.0), pupille=0.22, fente=True)
    e.pointe([t + V((0.075, -0.050, -0.06)), t + V((0.120, -0.055, -0.155)), t + V((0.050, -0.020, -0.225))], [0.040, 0.029, 0.002], "#17141f", "#d8cdb9", "tete", 2, cotes=8, anneaux=4)
    for x in (0.014, 0.038):
        e.pointe([t + V((x, -0.050, -0.142)), t + V((x, -0.008, -0.152))], [0.010, 0.001], "#5a5048", "#e6dcc8", "tete", 2, cotes=5)
    # La grande coque : plaques épaisses, joints incandescents.
    g.lamelles([(0, 1.62, -0.24), (0, 1.62, 0.02), (0, 1.42, 0.16), (0, 1.10, 0.13), (0, 0.84, 0.08)], [(0, 1, 0.1), (0, 1, 0.5), (0, 0.3, 1), (0, 0, 1), (0, 0, 1)], (62, 88, 98, 92, 74), (0.30, 0.46, 0.50, 0.46, 0.36), 6, 0.040, 0.35, feston=1.0, fin=0.015, joint=1.0)
    g.lamelles([(0.285, 1.68, -0.05), (0.445, 1.52, -0.05), (0.580, 1.10, 0.02)], (1, 0.65, 0), (112, 112, 88), (0.33, 0.31, 0.26), 4, 0.058, 0.35, feston=1.2, joint=1.0)
    g.lamelles([entre(k_, p, -0.08), entre(k_, p, 0.98)], (1, 0.15, 0.1), (112, 96), 0.22, 3, 0.042, 0.35, feston=1.0, joint=0.9)
    g.lamelles([entre(h_, gn, 0.10), entre(h_, gn, 1.05)], (0.7, 0.1, -0.8), (92, 80), 0.24, 3, 0.036, 0.35, feston=1.0, joint=0.6)
    g.lamelles([entre(gn, ch, 0.02), entre(gn, ch, 0.95)], (0.3, 0.1, -1), (108, 96), 0.20, 3, 0.032, 0.35, feston=1.0, joint=0.6)
    for x, y, z, h in ((0.11, 1.86, 0.10, 0.12), (0.24, 1.80, 0.10, 0.15), (0.13, 1.76, 0.36, 0.15), (0.29, 1.66, 0.33, 0.14), (0.15, 1.50, 0.50, 0.14), (0.30, 1.40, 0.44, 0.11)):
        d = norme((x * 0.9, (y - 1.42) * 1.3, z - 0.02))
        o_ = V((x, y, z))
        q = g.coller([o_, o_ + V((0.0, 0.001, 0)), o_ + V((0, 0.002, 0))], 1, 0.16)[0]
        e.pointe([q - d * 0.03, q + d * h * 0.45, q + d * h + V((0, 0.02, 0.03))], [0.046, 0.030, 0.0015], "#14111d", "#7d73b8", "poitrine", cotes=7)
    for z, h in ((-0.12, 0.15), (0.01, 0.20), (0.13, 0.15)):
        e.pointe([e_ + V((0.10, 0.12, z)), e_ + V((0.155, 0.15 + h * 0.4, z)), e_ + V((0.170, 0.13 + h, z + 0.03))], [0.050, 0.034, 0.0015], "#14111d", "#d8cdb9", "brasD", cotes=7)
    # Plastron articulé, traversé de lave froide.
    g.lamelles([(0, 1.52, -0.02), (0, 1.36, 0.0), (0, 1.12, 0.0), (0, 0.84, 0.03)], (0, 0, -1), (40, 54, 56, 46), (0.40, 0.42, 0.36, 0.32), 5, 0.019, 0.35, feston=0.9, joint=1.0)
    for x, y in ((0.150, 1.40), (0.135, 1.27), (0.115, 1.14)):
        g.lueur([(x, y + 0.035, -0.34), (x + 0.045, y, -0.33), (x + 0.020, y - 0.045, -0.33)], [0.004, 0.013, 0.004], 0.012)
    g.oeuf((0, 1.40, -0.275), (0.036, 0.050, 0.030), LUEUR, fondu=0.012, sym=False)
    e.masse(g, ["#15151f", "#34344a", "#5f5a68", "#0b0b12", "#100e1a", "#5d53a0", "#cfc4b0", "#8474ff", "#0d0c14", "#3a2a5a"], 10500, motif=3, force=0.75, frequence=13.0, relief=0.0065, fibre=17.0, ecaille=42.0)
    return e


def poids_robe(e, depuis, long_, os_="bassin", jambes=True):
    """Voiles : tenus par le bassin, entraînés peu à peu par les cuisses."""
    def f(p):
        w = np.zeros(len(e.noms))
        t = max(0.0, min(1.0, (depuis - p[1]) / long_))
        k = 0.65 * t if jambes else 0.0
        d = 1.0 / (1.0 + math.exp(-p[0] / 0.035))
        w[e.noms.index(os_)] = 1 - k
        if jambes:
            w[e.noms.index("cuisseD")] = k * d
            w[e.noms.index("cuisseG")] = k * (1 - d)
        return w
    return f


def voiles(g, y0, y1, rayon, evase, nombre, larg, ep=0.10, decal=0.0, z0=0.0, plis=True):
    """Longs lambeaux de chair en cloche, repliés les uns sur les autres."""
    for k in range(nombre):
        a = math.tau * (k + decal) / nombre
        d = V((math.sin(a), 0, math.cos(a)))
        lg = y1 + 0.055 * math.sin(k * 2.7 + decal * 5) + 0.05 * (k % 2)
        r0, r1 = rayon, rayon + evase
        pts = [d * r0 * 0.75 + V((0, y0 + 0.03, z0)), d * (r0 + (r1 - r0) * 0.45) + V((0, y0 + (lg - y0) * 0.30, z0)), d * (r0 + (r1 - r0) * 0.85) + V((0, y0 + (lg - y0) * 0.68, z0)), d * r1 + V((0, lg, z0 + 0.02))]
        g.tube(pts, [larg * 0.7, larg * 1.05, larg * 1.12, larg * 0.85, larg * 0.16], aplat=ep, travers=d, fondu=0.012, sym=False)
        if plis:
            x = np.cross((0, 1, 0), d)
            for u in (-0.55, 0.0, 0.55):
                g.cordon([q + x * larg * u * (0.8 + 0.3 * i / 3) for i, q in enumerate(pts)], [0.016, 0.018, 0.016, 0.006], 0.010, sym=False)


def echo():
    b = {"bassin": (0, 1.30, 0.02), "colonne": (0, 1.42, 0.02), "poitrine": (0, 1.70, 0.0), "cou": (0, 1.94, -0.03), "tete": (0, 2.09, -0.08),
         "sommet": (0, 2.36, -0.09), "epaule": (0.190, 1.86, 0.0), "coude": (0.285, 1.43, 0.06), "poignet": (0.290, 0.99, -0.06), "doigts": (0.290, 0.84, -0.09),
         "hanche": (0.085, 1.28, 0.02), "genou": (0.105, 0.70, -0.05), "cheville": (0.10, 0.14, 0.05), "orteil": (0.105, 0.045, -0.07)}
    e = Etre("echo", bipede(b), C.PARENTS)
    g = Argile((-0.62, 0.0, -0.50), (0.62, 2.62, 0.48), 0.0036)
    t = V(b["tete"], float)
    # Corps décharné : bassin saillant, taille creuse, côtes à nu.
    g.oeuf((0, 1.31, 0.02), (0.105, 0.075, 0.075), fondu=0.03)
    g.tube([(0, 1.30, 0.025), (0, 1.45, 0.03), (0, 1.60, 0.015)], [0.070, 0.046, 0.075], fondu=0.04)
    g.oeuf((0, 1.735, 0.005), (0.118, 0.160, 0.088), fondu=0.04, axe=(0, 1, -0.10))
    for k in range(7):
        y = 1.825 - 0.036 * k
        r = 0.122 - 0.0055 * k
        g.cordon([(0.012, y - 0.030, -0.095 + 0.004 * k), (r * 0.72, y - 0.012, -0.070), (r * 1.02, y + 0.010, 0.0), (r * 0.6, y + 0.030, 0.075)], 0.0095, 0.0085)
    g.muscle((0.012, 1.90, -0.05), (0.195, 1.885, -0.015), 0.016, (0, 0.004, -0.012), fondu=0.008)  # clavicules
    g.muscle((0.02, 1.98, 0.0), (0.185, 1.88, 0.01), 0.030, (0, 0.0, 0.02), fondu=0.02)
    g.tube([(0, 1.86, 0.0), (0, 1.97, -0.03), t + V((0, 0.02, 0.0))], [0.052, 0.034, 0.036], fondu=0.03)
    for x in (0.012, 0.028):
        g.muscle((x * 1.4, 1.88, -0.045), t + V((x, 0.0, -0.01)), 0.011, (0.002, 0, -0.006), fondu=0.004)
    bras(g, b, 0.74, True, True, False)
    jambe(g, b, 0.72, False)
    pied(g, e, b["cheville"], b["orteil"], 0.019, 0.12, 0.05, base="#1c142c", bout="#b9a6dc")
    main_(g, e, 0.92, b["poignet"], b["doigts"], 0.0112, 0.235, 4, 0.10, ecart=0.022, base="#1c142c", bout="#c9b8ea")
    # Tête lisse et haute, masque fendu de lumière.
    g.oeuf(t + V((0, 0.140, -0.005)), (0.076, 0.165, 0.092), fondu=0.03, axe=(0, 1, 0.12))
    g.tube([t + V((0, 0.19, 0.03)), t + V((0, 0.285, 0.12)), t + V((0, 0.315, 0.25))], [0.072, 0.054, 0.010], fondu=0.04)
    g.tube([t + V((0, 0.06, -0.045)), t + V((0, -0.010, -0.060))], [0.044, 0.016], fondu=0.03)
    g.oeuf(t + V((0, 0.160, -0.062)), (0.066, 0.140, 0.040), CHITINE, fondu=0.010, axe=(0, 1, 0.06), sym=False)
    g.creuser(t + V((0.034, 0.128, -0.104)), (0.024, 0.011, 0.018), fondu=0.006, axe=(-0.42, 1, 0), canal=2, val=1.0)
    g.creuser(t + V((0.040, 0.176, -0.098)), (0.019, 0.0085, 0.016), fondu=0.005, axe=(-0.42, 1, 0), canal=2, val=1.0)
    g.creuser(t + V((0.040, 0.218, -0.086)), (0.014, 0.0065, 0.014), fondu=0.004, axe=(-0.42, 1, 0), canal=2, val=1.0)
    g.lueur([t + V((0, 0.270, -0.12)), t + V((0, 0.190, -0.14)), t + V((0, 0.080, -0.14)), t + V((0, 0.025, -0.12))], [0.003, 0.0075, 0.0060, 0.002], 0.008, sym=False)
    # Couronne de cornes en éventail et anneau brisé.
    for k in range(4):
        a = 0.30 + 0.44 * k
        o_ = t + V((0.040 + 0.012 * k, 0.215 - 0.028 * k, 0.045))
        bt = t + V((math.sin(a) * (0.36 - 0.02 * k), 0.17 + math.cos(a) * 0.40, 0.17))
        mi = (o_ + bt) / 2 + V((0.045, 0.0, 0.035))
        e.pointe([o_, mi, bt], [0.021, 0.0155, 0.001], "#1a1228", "#c49aff", "tete", 2, cotes=6, anneaux=4, lueur=0.55)
    for k in range(7):
        a = -1.2 + 2.4 * k / 6
        o_ = t + V((math.sin(a) * 0.33, 0.16 + math.cos(a) * 0.33, 0.10))
        d = V((math.sin(a), math.cos(a), 0.0))
        e.pointe([o_ - d * 0.030, o_, o_ + d * 0.050], [0.001, 0.0135, 0.001], "#6a3ec0", "#e2c8ff", "tete", 2, aplat=0.5, cotes=4, anneaux=1, lueur=0.9, sym=False)
    # Mantelet d'épaules.
    g.lamelles([(0.100, 1.945, 0.0), (0.200, 1.875, 0.0), (0.262, 1.62, 0.03)], (1, 0.6, 0.1), (118, 112, 76), (0.15, 0.14, 0.11), 5, 0.019, 0.25, feston=1.6, joint=0.8)
    g.lamelles([(0, 1.95, -0.02), (0, 1.74, 0.04), (0, 1.36, 0.03)], (0, 0.1, 1), (72, 72, 60), (0.15, 0.18, 0.16), 9, 0.013, feston=1.3, joint=0.9)
    for y0, h in ((1.90, 0.24), (1.84, 0.16)):
        e.pointe([(0.150, y0 - 0.01, 0.03), (0.235, y0 + h * 0.42, 0.06), (0.285, y0 + h, 0.13)], [0.026, 0.021, 0.001], "#1a1228", "#8b62d6", "poitrine", 2, aplat=0.4, travers=(0.3, 0, 1))
    g.oeuf((0, 1.800, -0.082), (0.022, 0.034, 0.018), LUEUR, fondu=0.008, sym=False)
    e_, k_, p = (V(b[n], float) for n in ("epaule", "coude", "poignet"))
    g.lueur([entre(e_, k_, 0.45, 0, 0, -0.06), entre(e_, k_, 0.85, 0, 0, -0.05), entre(k_, p, 0.35, 0, 0, -0.05), entre(k_, p, 0.9, 0, 0, -0.04)], [0.002, 0.0065, 0.0065, 0.002], 0.007)
    g.lueur([(0.035, 1.66, -0.11), (0.050, 1.55, -0.08), (0.025, 1.40, -0.07)], [0.002, 0.0075, 0.002], 0.008)
    pal = ["#2b2140", "#6b5c86", "#a895b0", "#170e28", "#140f20", "#7e5cc4", "#cbb9ea", "#b06cff", "#181026", "#6a3a78"]
    e.masse(g, pal, 8200, motif=4, force=0.75, frequence=9.0, relief=0.0030, fibre=38.0, ecaille=90.0)
    r = Argile((-0.46, 0.08, -0.42), (0.46, 1.46, 0.46), 0.0036)
    r.tube([(0, 1.385, 0.02), (0, 1.30, 0.02)], [0.100, 0.112], fondu=0.02, sym=False)
    voiles(r, 1.36, 0.26, 0.108, 0.150, 7, 0.092, 0.11, 0.0, 0.02)
    voiles(r, 1.38, 0.52, 0.125, 0.150, 6, 0.080, 0.12, 0.5, 0.02)
    r.creuser((0, 0.55, 0.02), (0.155, 0.62, 0.135), fondu=0.02, sym=False)
    for k in range(6):
        a = math.tau * (k + 0.5) / 6
        d = V((math.sin(a), 0, math.cos(a)))
        r.lueur([d * 0.16 + V((0, 1.24, 0.02)), d * 0.22 + V((0, 1.00, 0.02)), d * 0.27 + V((0, 0.72, 0.02))], [0.002, 0.0070, 0.002], 0.008, sym=False)
    e.masse(r, ["#241a38", "#4e3f6e", "#6f5a86", "#120a20", *pal[4:]], 5200, poids_robe(e, 1.34, 0.8), 1, motif=4, force=0.8, frequence=8.0, relief=0.0028, fibre=34.0, ecaille=90.0, pieds=0.0)
    return e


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


def tentacule(g, pts, r, centre, ventouses=True, lueurs=5, fondu=0.02):
    """Tentacule charnu : arête, ventouses vers l'intérieur, photophores dehors."""
    g.tube(pts, [r, r * 0.80, r * 0.56, r * 0.34, r * 0.10], fondu=fondu, sym=False)
    c = courbe(pts, 7)
    n = len(c)
    dehors = np.stack([norme(V((q[0] - centre[0], 0, q[2] - centre[2]))) for q in c])
    ra = np.interp(np.linspace(0, 1, n), np.linspace(0, 1, 5), [r, r * 0.80, r * 0.56, r * 0.34, r * 0.10])
    for s in (-1, 1):  # deux bourrelets le long du dos
        tr = np.stack([np.cross((0, 1, 0), d) for d in dehors])
        g.cordon((c + dehors * ra[:, None] * 0.75 + tr * ra[:, None] * 0.55 * s)[:-3], [r * 0.30, r * 0.22, r * 0.08], r * 0.16, n=1, sym=False)
    if ventouses:
        for k in range(4, n - 5, 2):
            q = c[k] - dehors[k] * ra[k] * 0.86
            g.oeuf(q, ra[k] * 0.42, fondu=0.004, sym=False)
            g.creuser(q - dehors[k] * ra[k] * 0.34, ra[k] * 0.24, fondu=0.003, sym=False)
    for k in range(lueurs):
        i = min(n - 2, 3 + k * (n - 5) // max(lueurs, 1))
        g.oeuf(c[i] + dehors[i] * ra[i] * 0.86, (ra[i] * 0.34, ra[i] * 0.62, ra[i] * 0.34), LUEUR, fondu=0.004, sym=False)


def sondeur():
    os_ = {"poitrine": ((0, 1.40, 0), (0, 1.75, 0))}
    par = {}
    ch = tentacules(os_, par, 7, (0, 0, 0.02), 0.10, 1.36, 0.35, 0.10, "poitrine")
    e = Etre("sondeur", os_, par, {"poitrine": 2.6})
    g = Argile((-0.62, 0.22, -0.46), (0.62, 1.86, 0.58), 0.0034)
    g.oeuf((0, 1.545, 0.015), (0.205, 0.150, 0.240), fondu=0.04, sym=False)
    g.oeuf((0, 1.480, -0.135), (0.135, 0.125, 0.125), fondu=0.05, sym=False)
    g.oeuf((0, 1.415, 0.055), (0.130, 0.110, 0.130), fondu=0.05, sym=False)
    for k in range(4):  # joues plissées
        g.cordon([(0.105 + 0.018 * k, 1.400, -0.20 + 0.05 * k), (0.150 + 0.018 * k, 1.470, -0.20 + 0.055 * k), (0.155 + 0.016 * k, 1.550, -0.16 + 0.055 * k)], 0.013, 0.010)
    # Œil unique : orbite, paupières épaisses, iris rayonnant.
    c = V((0, 1.482, -0.215))
    g.creuser(c + V((0, 0, -0.06)), (0.082, 0.078, 0.082), fondu=0.012, sym=False)
    for s, y0 in ((1, 0.052), (-1, -0.055)):
        g.tube([c + V((-0.100, 0.0, -0.005)), c + V((-0.055, y0 * 1.05, -0.050)), c + V((0, y0 * 1.38, -0.062)), c + V((0.055, y0 * 1.05, -0.050)), c + V((0.100, 0.0, -0.005))],
               [0.016, 0.026, 0.030, 0.026, 0.016], CHITINE if s > 0 else PEAU, fondu=0.012, sym=False)
    e.bille(c + V((0, 0.0, 0.010)), 0.078, "poitrine", iris="#6dffd8", pupille=0.34, sym=False, aplat=0.80, fente=False)
    for k, (x, y, z, r) in enumerate(((0.128, 1.560, -0.195, 0.0165), (0.160, 1.575, -0.140, 0.0130), (0.180, 1.585, -0.085, 0.0100))):
        g.creuser((x, y, z), (r * 1.3, r * 1.1, r * 1.3), fondu=0.006)
        e.bille((x * 0.95, y - 0.002, z + 0.006), r, "poitrine", iris="#6dffd8", vise=(1.0 + k * 0.5, 0.35, -1.0 + k * 0.4), pupille=0.3)
    g.lamelles([(0, 1.56, -0.22), (0, 1.57, 0.0), (0, 1.53, 0.26)], (0, 1, 0.02), (66, 92, 84), (0.20, 0.26, 0.24), 5, 0.027, 0.3, feston=1.2, joint=1.0, sym=False)
    # Nageoires membraneuses à rayons.
    for pts, l in (([(0.15, 1.53, 0.0), (0.33, 1.60, 0.05), (0.52, 1.565, 0.19)], [0.090, 0.085, 0.006]), ([(0.12, 1.46, 0.12), (0.25, 1.45, 0.25), (0.33, 1.37, 0.42)], [0.062, 0.056, 0.005])):
        g.tube(pts, l, aplat=0.12, travers=(0, 1, 0), fondu=0.018)
        for u in (-0.75, -0.25, 0.25, 0.75):
            g.cordon([V(q, float) + V((0, 0.0, l[0] * u * (1 - 0.35 * i) - 0.02 * i * u)) for i, q in enumerate(pts)], [0.012, 0.010, 0.003], 0.007)
    for i, pts in enumerate(ch):
        tentacule(g, pts, 0.044 if i % 2 else 0.034, (0, 0, 0.02))
    for k in range(3):
        g.lueur([(0.06 + 0.05 * k, 1.385 + 0.012 * k, -0.20 + 0.075 * k), (0.085 + 0.05 * k, 1.425 + 0.012 * k, -0.21 + 0.075 * k)], [0.009, 0.005], 0.009)
    e.masse(g, ["#0c2a28", "#1f6a58", "#7da07a", "#c07a2c", "#0b1716", "#3f9c86", "#cfc8a8", "#3dffcb", "#0c211f", "#7a3b46"], 9000, motif=2, force=0.85, frequence=22.0, relief=0.0040, fibre=26.0, ecaille=80.0, pieds=0.0)
    return e


def choeur():
    os_ = {"bassin": ((0, 0.90, 0.02), (0, 1.15, 0.0)), "poitrine": ((0, 1.15, 0), (0, 1.55, -0.02))}
    par = {"poitrine": "bassin"}
    tetes = [((0.0, 1.62, -0.05), (0.0, 1.86, -0.13), (0.0, 2.14, -0.14)), ((0.11, 1.55, -0.03), (0.29, 1.72, -0.08), (0.35, 1.98, -0.10)),
             ((-0.11, 1.55, -0.03), (-0.29, 1.68, -0.06), (-0.36, 1.92, -0.08))]
    for i, (a, c, z) in enumerate(tetes):
        os_["cou%d" % (i + 1)] = (a, c)
        os_["tete%d" % (i + 1)] = (c, z)
        par["cou%d" % (i + 1)] = "poitrine"
        par["tete%d" % (i + 1)] = "cou%d" % (i + 1)
    ch = tentacules(os_, par, 6, (0, 0, 0.03), 0.09, 0.92, 0.12, 0.09, "bassin")
    e = Etre("choeur", os_, par, {"bassin": 1.5, "poitrine": 1.8})
    g = Argile((-0.66, 0.02, -0.46), (0.66, 2.42, 0.44), 0.0036)
    g.tube([(0, 0.90, 0.03), (0, 1.08, 0.02), (0, 1.32, 0.0), (0, 1.52, -0.01), (0, 1.62, -0.03)], [0.095, 0.088, 0.150, 0.135, 0.070], fondu=0.04, sym=False)
    g.creuser((0, 1.335, -0.165), (0.070, 0.135, 0.090), fondu=0.030, canal=2, val=0.55, sym=False)  # poitrine ouverte
    g.oeuf((0, 1.345, -0.085), (0.046, 0.080, 0.040), LUEUR, fondu=0.012, sym=False)
    for k in range(6):  # côtes refermées sur la lueur
        y = 1.485 - 0.054 * k
        r = 0.158 - 0.006 * abs(k - 1.5)
        g.tube([(0.02, y + 0.035, 0.150), (r * 0.95, y + 0.025, 0.055), (r * 0.98, y, -0.065), (0.052 + 0.004 * k, y - 0.030, -0.158 + 0.004 * k), (0.014, y - 0.040, -0.150)], [0.013, 0.015, 0.0150, 0.0125, 0.004], OS, fondu=0.006)
    g.lamelles([(0, 1.60, 0.0), (0, 1.36, 0.02), (0, 0.98, 0.03)], (0, 0.1, 1), (66, 70, 70), (0.20, 0.24, 0.20), 8, 0.016, feston=1.2, joint=0.9, sym=False)
    pal = ["#161c34", "#4c587c", "#93909c", "#0e1226", "#0d1122", "#5b7cc4", "#d6cdb8", "#7db4ff", "#181c30", "#6a3f66"]
    for i, (a, c, z) in enumerate(tetes):
        n = "tete%d" % (i + 1)
        cz = V(c, float)
        inc = V((c[0] * 0.18, 0, 0))
        g.tube([V((a[0] * 0.4, a[1] - 0.12, a[2] + 0.03)), a, V(a) * 0.45 + cz * 0.55 + V((c[0] * 0.10, 0.0, 0.03)), cz + V((0, 0.03, 0.01))], [0.074, 0.050, 0.036, 0.038], fondu=0.03, sym=False)
        for s in (-1, 1):  # tendons du cou
            g.muscle(V(a) + V((0.030 * s, -0.05, -0.035)), cz + V((0.022 * s, 0.01, -0.030)), 0.013, (0, 0, -0.010), fondu=0.005, sym=False)
        for k in range(4):  # anneaux de trachée
            q = V(a) * (1 - (0.2 + 0.2 * k)) + cz * (0.2 + 0.2 * k)
            g.cordon([q + V((-0.026, 0.0, -0.030)), q + V((0, -0.004, -0.044)), q + V((0.026, 0.0, -0.030))], 0.009, 0.006, sym=False)
        # Visage tendu, orbites profondes, bouche grande ouverte.
        g.oeuf(cz + V((0, 0.135, -0.010)) + inc * 0.4, (0.078, 0.115, 0.098), fondu=0.03, sym=False)
        g.tube([cz + V((0, 0.19, 0.04)), cz + V((0, 0.245, 0.13)), cz + V((0, 0.215, 0.24))], [0.066, 0.048, 0.008], fondu=0.035, sym=False)
        g.tube([cz + V((0, 0.060, -0.055)), cz + V((0, 0.005, -0.072))], [0.046, 0.026], fondu=0.025, sym=False)
        for s in (-1, 1):
            g.muscle(cz + V((0.022 * s, 0.085, -0.098)), cz + V((0.070 * s, 0.125, -0.030)), 0.019, (0.008 * s, -0.006, -0.004), fondu=0.010, sym=False)
            g.creuser(cz + V((0.033 * s, 0.136, -0.104)), (0.027, 0.017, 0.040), fondu=0.010, axe=(-0.30 * s, 1, 0), sym=False)
            g.creuser(cz + V((0.033 * s, 0.134, -0.066)), (0.0145, 0.0060, 0.016), fondu=0.004, axe=(-0.30 * s, 1, 0), canal=2, val=0.95, sym=False)
            g.muscle(cz + V((0.008 * s, 0.150, -0.112)), cz + V((0.074 * s, 0.176, -0.040)), 0.016, (0.004 * s, 0.010, -0.010), mat=CHITINE, fondu=0.008, sym=False)
            g.sillon(g.coller([cz + V((0.046 * s, 0.112, -0.11)), cz + V((0.044 * s, 0.070, -0.10)), cz + V((0.028 * s, 0.030, -0.10))]), 0.006, 0.006, sym=False)
            e.pointe([cz + V((0.052 * s, 0.185, 0.0)), cz + V((0.120 * s, 0.265, 0.03)), cz + V((0.118 * s, 0.400, 0.11))], [0.026, 0.019, 0.001], "#181c2e", "#cfd8f2", n, 2, aplat=0.5, travers=(0.4 * s, 0, 1), sym=False, anneaux=4)
        g.lamelles([cz + V((0, 0.165, -0.095)), cz + V((0, 0.232, 0.0)), cz + V((0, 0.215, 0.22))], (0, 1, -0.05), (46, 66, 84), 0.13, 5, 0.014, feston=1.1, joint=0.8, sym=False)
        g.creuser(cz + V((0, 0.046, -0.112)), (0.0250, 0.0460, 0.060), fondu=0.008, sym=False)
        g.creuser(cz + V((0, 0.046, -0.062)), (0.0170, 0.0340, 0.020), fondu=0.006, canal=2, val=0.95, sym=False)
        for k in range(10):  # dents en couronne
            a_ = math.tau * k / 10
            q = cz + V((math.cos(a_) * 0.0245, 0.048 + math.sin(a_) * 0.0400, -0.108))
            e.pointe([q + V((math.cos(a_) * 0.004, math.sin(a_) * 0.004, 0.004)), q + V((-math.cos(a_) * 0.009, -math.sin(a_) * 0.013, -0.010))], [0.0048, 0.0006], "#8a7f78", "#f2ecdf", n, 2, cotes=4, sym=False)
    for i, pts in enumerate(ch):
        tentacule(g, pts, 0.050, (0, 0, 0.03), True, 4)
    e.masse(g, pal, 9500, motif=3, force=0.5, frequence=10.0, relief=0.0034, fibre=34.0, ecaille=85.0, pieds=0.0)
    r = Argile((-0.44, 0.24, -0.44), (0.44, 1.30, 0.48), 0.0036)
    r.tube([(0, 1.17, 0.02), (0, 1.08, 0.02)], [0.105, 0.118], fondu=0.02, sym=False)
    voiles(r, 1.15, 0.42, 0.112, 0.130, 7, 0.092, 0.11, 0.25, 0.02)
    voiles(r, 1.17, 0.66, 0.128, 0.120, 6, 0.078, 0.12, 0.0, 0.02)
    r.creuser((0, 0.55, 0.02), (0.150, 0.50, 0.140), fondu=0.02, sym=False)
    e.masse(r, ["#141a34", "#36426e", "#5f6788", "#0a0e20", *pal[4:]], 4800, poids_robe(e, 1.1, 0.7, jambes=False), 1, motif=4, force=0.7, frequence=8.0, relief=0.0028, fibre=32.0, ecaille=85.0, pieds=0.0)
    return e


def architecte():
    b = {"bassin": (0, 1.32, 0.04), "colonne": (0, 1.46, 0.03), "poitrine": (0, 1.78, 0.0), "cou": (0, 2.10, -0.06), "tete": (0, 2.27, -0.13),
         "sommet": (0, 2.62, -0.14), "epaule": (0.355, 2.00, -0.01), "coude": (0.560, 1.48, 0.09), "poignet": (0.540, 0.98, -0.10), "doigts": (0.535, 0.80, -0.15)}
    os_ = {"bassin": (b["bassin"], b["colonne"]), "colonne": (b["colonne"], b["poitrine"]), "poitrine": (b["poitrine"], b["cou"]), "cou": (b["cou"], b["tete"]), "tete": (b["tete"], b["sommet"])}
    par = {"colonne": "bassin", "poitrine": "colonne", "cou": "poitrine", "tete": "cou"}
    for c, s in COTES:
        os_["bras" + c] = (m_(b["epaule"], s), m_(b["coude"], s))
        os_["avant" + c] = (m_(b["coude"], s), m_(b["poignet"], s))
        os_["main" + c] = (m_(b["poignet"], s), m_(b["doigts"], s))
        par.update({"bras" + c: "poitrine", "avant" + c: "bras" + c, "main" + c: "avant" + c})
    ch = tentacules(os_, par, 8, (0, 0, 0.06), 0.13, 1.30, 0.10, 0.20, "bassin")
    e = Etre("architecte", os_, par, {"poitrine": 1.5, "bassin": 1.3})
    g = Argile((-0.98, -0.01, -0.66), (0.98, 2.80, 0.62), 0.0045)
    t = V(b["tete"], float)
    g.oeuf((0, 1.33, 0.05), (0.190, 0.130, 0.160), fondu=0.05)
    g.tube([(0, 1.30, 0.05), (0, 1.50, 0.05), (0, 1.68, 0.02)], [0.130, 0.095, 0.150], fondu=0.06)
    g.oeuf((0, 1.86, 0.01), (0.240, 0.235, 0.180), fondu=0.07, axe=(0, 1, -0.16))
    g.oeuf((0.125, 1.935, -0.150), (0.145, 0.090, 0.050), fondu=0.020, axe=(0.25, 1, -0.15))
    g.muscle((0.250, 1.95, 0.07), (0.080, 1.46, 0.13), 0.085, (0.045, 0, 0.03), fondu=0.025)
    g.muscle((0.03, 2.18, -0.03), (0.335, 2.05, 0.01), 0.070, (0, 0.03, 0.03), fondu=0.03)
    g.muscle((0.190, 1.76, -0.03), (0.120, 1.36, 0.0), 0.055, (0.02, 0, -0.03), fondu=0.02)
    for k in range(4):
        g.oeuf((0.050, 1.665 - 0.090 * k, -0.105 + 0.022 * k), (0.048, 0.043, 0.036), fondu=0.012)
    for k in range(5):
        y = 1.86 - 0.062 * k
        g.cordon([(0.10, y - 0.03, -0.17 + 0.014 * k), (0.205 - 0.010 * k, y, -0.09), (0.235 - 0.014 * k, y + 0.03, 0.05)], 0.018, 0.008)
    g.tube([(0, 2.02, -0.02), (0, 2.14, -0.09), t + V((0, 0.02, 0.01))], [0.125, 0.076, 0.070], fondu=0.05)
    for x in (0.022, 0.055):
        g.muscle((x * 1.8, 2.03, -0.12 + x * 0.6), t + V((x, 0.0, -0.01)), 0.023, (0.004, 0, -0.012), fondu=0.007)
    bras(g, b, 1.50, True, True, False)
    main_(g, e, 1.5, b["poignet"], b["doigts"], 0.0205, 0.27, 4, 0.16, ecart=0.027, base="#1a0c22", bout="#e6d2b0")
    e_, k_, p = (V(b[n], float) for n in ("epaule", "coude", "poignet"))
    # Bras intérieurs, joints devant le cœur.
    q = [(0.10, 1.72, -0.02), (0.260, 1.70, -0.08), (0.375, 1.52, -0.20), (0.260, 1.46, -0.345), (0.100, 1.55, -0.405)]
    g.tube(q, [0.062, 0.056, 0.036, 0.042, 0.034, 0.024, 0.018], fondu=0.03)
    g.oeuf(q[2], (0.042, 0.046, 0.042), CHITINE, fondu=0.012)
    for k in range(4):
        d = V((-0.35, 0.55 * (k - 1.5), -0.75))
        o_ = V(q[4], float)
        p1 = o_ + norme(d) * 0.055
        p2 = p1 + norme(d + V((-0.5, 0, 0.55))) * 0.050
        g.tube([o_, p1, p2], [0.013, 0.012, 0.007], fondu=0.008)
        e.pointe([p2 - norme(p2 - p1) * 0.008, p2 + norme(p2 - p1) * 0.03, p2 + norme(p2 - p1) * 0.05 + V((-0.012, 0, 0.012))], [0.0085, 0.006, 0.001], "#1a0c22", "#e6d2b0", "poitrine", cotes=5)
    # Tête royale : masque doré, front immense, six yeux.
    g.oeuf(t + V((0, 0.175, 0.0)), (0.105, 0.190, 0.125), fondu=0.04, axe=(0, 1, 0.12))
    g.tube([t + V((0, 0.24, 0.04)), t + V((0, 0.350, 0.15)), t + V((0, 0.370, 0.31))], [0.098, 0.076, 0.016], fondu=0.05)
    g.tube([t + V((0, 0.07, -0.060)), t + V((0, -0.015, -0.085))], [0.062, 0.026], fondu=0.035)
    g.oeuf(t + V((0, 0.185, -0.075)), (0.092, 0.165, 0.055), CHITINE, fondu=0.012, axe=(0, 1, 0.06), sym=False)
    g.muscle(t + V((0.006, 0.150, -0.140)), t + V((0.004, 0.045, -0.115)), 0.016, (0, 0, -0.012), mat=CHITINE, fondu=0.012)
    g.muscle(t + V((0.018, 0.050, -0.105)), t + V((0.085, 0.120, -0.055)), 0.022, (0.006, -0.010, -0.01), mat=CHITINE, fondu=0.012)
    for y, x, r in ((0.128, 0.042, 1.0), (0.182, 0.052, 0.85), (0.232, 0.052, 0.66)):
        g.creuser(t + V((x, y, -0.128 + (y - 0.128) * 0.15)), (0.032 * r, 0.0135 * r, 0.026), fondu=0.007, axe=(-0.40, 1, 0), canal=2, val=1.0)
    g.lueur([t + V((0, 0.335, -0.10)), t + V((0, 0.275, -0.14)), t + V((0, 0.205, -0.15))], [0.003, 0.0100, 0.003], 0.010, sym=False)
    g.creuser(t + V((0, 0.022, -0.110)), (0.030, 0.008, 0.030), fondu=0.005, sym=False)
    for k in range(5):
        a = 0.20 + 0.36 * k
        o_ = t + V((0.050 + 0.014 * k, 0.285 - 0.032 * k, 0.045))
        bt = t + V((math.sin(a) * (0.56 - 0.03 * k), 0.18 + math.cos(a) * 0.62, 0.20 + 0.02 * k))
        e.pointe([o_, (o_ + bt) / 2 + V((0.065, 0.0, 0.045)), bt], [0.034, 0.026, 0.0015], "#1c0e26", "#f0c878", "tete", 2, cotes=7, anneaux=4, lueur=0.35)
    # Cuirasse nervurée d'or, épaules en éventail.
    g.lamelles([(0, 2.13, -0.05), (0, 1.90, 0.05), (0, 1.60, 0.06), (0, 1.26, 0.05)], (0, 0.15, 1), (74, 80, 72, 62), (0.28, 0.38, 0.32, 0.28), 8, 0.030, feston=1.3, joint=1.0)
    g.lamelles([(0.240, 2.14, -0.01), (0.375, 2.03, -0.01), (0.500, 1.62, 0.06)], (1, 0.6, 0), (112, 112, 80), (0.26, 0.24, 0.20), 5, 0.040, 0.3, feston=1.6, joint=1.0)
    g.lamelles([entre(k_, p, 0.02), entre(k_, p, 0.97)], (1, 0.1, 0.3), (96, 78), 0.17, 5, 0.024, feston=1.0, joint=0.8)
    for z, h in ((-0.09, 0.26), (0.0, 0.38), (0.10, 0.30)):
        e.pointe([e_ + V((0.03, 0.10, z)), e_ + V((0.14, 0.16 + h * 0.42, z * 1.2)), e_ + V((0.17, 0.12 + h, z * 1.5 + 0.06))], [0.046, 0.036, 0.0015], "#1c0e26", "#e8b860", "brasD", 2, aplat=0.42, travers=(0.2, 0, 1), cotes=7, anneaux=4)
    # Cœur apparent dans une cage d'os.
    g.creuser((0, 1.80, -0.210), (0.078, 0.095, 0.070), fondu=0.022, canal=2, val=0.6, sym=False)
    g.oeuf((0, 1.80, -0.165), (0.056, 0.072, 0.048), LUEUR, fondu=0.012, sym=False)
    for k in range(4):
        y = 1.875 - 0.050 * k
        g.tube([(0.115, y + 0.02, -0.150), (0.078, y + 0.004, -0.222), (0.018, y - 0.012, -0.238)], [0.018, 0.0150, 0.005], OS, fondu=0.008)
    cotes_lueur(g, 1.83, 0.062, 4, 0.215, -0.01, 0.015, 0.014)
    g.lueur([entre(e_, k_, 0.45, 0, 0, -0.13), entre(e_, k_, 0.85, -0.02, 0, -0.10), entre(k_, p, 0.35, -0.02, 0, -0.10), entre(k_, p, 0.95, -0.01, 0, -0.08)], [0.004, 0.013, 0.012, 0.004], 0.012)
    for i, pts in enumerate(ch):
        tentacule(g, pts, 0.088, (0, 0, 0.06), True, 5, 0.03)
    for k in range(14):  # éclats en orbite
        a = math.tau * k / 14
        r = 0.66 if k % 2 else 0.48
        o_ = V((math.sin(a) * r, 2.06 + math.cos(a) * r * 0.80, 0.34))
        d = norme(V((math.sin(a), math.cos(a) * 0.8, 0.0)))
        l = 0.12 if k % 2 else 0.075
        e.pointe([o_ - d * l * 0.45, o_, o_ + d * l], [0.0015, 0.024 if k % 2 else 0.017, 0.0015], "#7a2bc8", "#f0d0ff", "poitrine", 2, aplat=0.45, cotes=4, anneaux=1, lueur=0.85, sym=False)
    e.masse(g, ["#25102f", "#57306e", "#8d5f86", "#160820", "#150a1e", "#b98a46", "#e6d2b0", "#cf5cff", "#1a0c22", "#8a2f6a"], 13000, motif=3, force=0.6, frequence=9.0, relief=0.0055, fibre=20.0, ecaille=58.0, pieds=0.0)
    return e


def insecte():
    e = Etre("insecte", {"corps": ((0, 0, 0.05), (0, 0, -0.05))}, {})
    g = Argile((-0.09, -0.06, -0.10), (0.09, 0.06, 0.12), 0.0010)
    g.oeuf((0, 0, -0.012), (0.020, 0.019, 0.026), fondu=0.006, sym=False)
    g.oeuf((0, 0.002, -0.050), (0.018, 0.015, 0.018), fondu=0.004, sym=False)
    g.oeuf((0, -0.004, 0.050), (0.023, 0.021, 0.046), fondu=0.006, sym=False)
    g.oeuf((0.012, 0.006, -0.060), 0.0085, LUEUR, fondu=0.002)
    g.lamelles([(0, 0.0, -0.035), (0, 0.0, 0.0), (0, -0.004, 0.095)], (0, 1, 0), (90, 96, 100), 0.05, 6, 0.0035, feston=0.8, joint=1.0, sym=False)
    e.pointe([(0.006, -0.004, -0.064), (0.012, -0.010, -0.082), (0.003, -0.014, -0.090)], [0.0040, 0.0028, 0.0004], poids="corps", cotes=4, anneaux=1)
    e.pointe([(0, -0.006, 0.090), (0, -0.010, 0.115), (0, -0.018, 0.128)], [0.0060, 0.0030, 0.0004], poids="corps", cotes=4, anneaux=1, sym=False)
    for z, l, a in ((-0.02, 0.110, -0.25), (0.012, 0.088, 0.35)):
        e.pointe([(0.012, 0.016, z), (0.060, 0.040, z + a * 0.06), (l, 0.036, z + a * 0.18)], [0.006, 0.021, 0.004], "#3a4a18", "#c8e07a", "corps", 1, aplat=0.05, travers=(0, 1, 0), cotes=4, anneaux=2, lueur=0.25, rug=0.2)
    for k in range(3):
        z = -0.030 + 0.020 * k
        e.pointe([(0.015, -0.010, z), (0.040, -0.002, z + 0.006), (0.052, -0.035, z + 0.012)], [0.0035, 0.0030, 0.0008], "#0d1008", "#4a5a20", "corps", 1, cotes=3, anneaux=1)
    e.o.cage = (0.003, 0.008)
    e.masse(g, ["#12180a", "#3a4a18", "#7c8430", "#0a0d06", "#0d1008", "#7f9a30", "#d0c89a", "#c6ff2e", "#0d1008", "#6a5a20"], 190, motif=2, force=0.7, frequence=90.0, relief=0.0006, fibre=140.0, ecaille=300.0, pieds=0.0)
    return e


TOUS = {"arpenteur": arpenteur, "ravisseur": ravisseur, "carapace": carapace, "echo": echo, "sondeur": sondeur, "choeur": choeur,
        "architecte": architecte, "insecte": insecte}

if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    os.makedirs(args[0], exist_ok=True)
    for nom_, fabrique in TOUS.items():
        if len(args) < 2 or nom_ in args[1:]:
            e_ = fabrique()
            if "--apercu" in sys.argv:
                e_.apercu(os.path.join(args[0], nom_))
            else:
                e_.finir(args[0], 256 if nom_ == "insecte" else int(os.environ.get("VIGIE_TAILLE", "2048")))
