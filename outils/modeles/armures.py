"""Armures dures de VIGIE : composite (acier bleui, plaques boulonnées) et égide (céramique, réacteur dorsal).

Usage : python outils/modeles/armures.py <sortie> [noms...]            cuisson
        python outils/modeles/armures.py --apercu <sortie> [noms...]   image rapide
"""
import math
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: F401  (à charger avant atelier)

import atelier as A
import gravure as G
import soldats as S
from forge import boite, cylindre, ellipsoide, tore, tube
from soldats import COTES, MAT, Soldat, V, az_lat, coque_casque

AV, AR, HAUT, BAS = V((0, 0, -1)), V((0, 0, 1)), V((0, 1, 0)), V((0, -1, 0))


def matieres():
    S.matieres()
    ambre = A.srgb("#d9822b")
    MAT.update({
        "plaque": A.matiere("plaque", A.srgb("#4b5a66"), 0.44, 0.30, grain=0.25, usure=0.62, rayures=0.6, salete=0.75, terre=0.35, variation=0.10,
                            gravure=(A.srgb("#2a333c"), ambre)),
        "plaque2": A.matiere("plaque2", A.srgb("#272e36"), 0.48, 0.35, grain=0.3, usure=0.60, rayures=0.5, salete=0.6, terre=0.3,
                             gravure=(A.srgb("#4b5a66"), ambre)),
        "blanc": A.matiere("blanc", A.srgb("#a3a7a8"), 0.36, 0.0, grain=0.12, usure=0.42, usure_couleur=A.srgb("#4a4f56"), usure_metal=0.4, rayures=0.4,
                           salete=0.8, terre=0.3, variation=0.05, gravure=(A.srgb("#33383f"), ambre)),
        "sombre": A.matiere("sombre", A.srgb("#22262c"), 0.42, 0.45, grain=0.2, usure=0.55, rayures=0.4, salete=0.5, terre=0.3,
                            gravure=(A.srgb("#a3a7a8"), ambre)),
        "joint": A.matiere("joint", A.srgb("#15171a"), 0.78, grain=0.5, salete=0.4, eclaircir=0.15),
    })


def carre(r, p=3.6):
    """Déformation : ellipsoïde → coussin aux angles tendus."""
    def f(q):
        x, y, z = q.x / r[0], q.y / r[1], q.z / r[2]
        k = (abs(x) ** p + abs(y) ** p + abs(z) ** p) ** (1 / p)
        k = math.sqrt(x * x + y * y + z * z) / max(k, 1e-9)
        return V((q.x * k, q.y * k, q.z * k))
    return f


def poser(o, m):
    for v in o.data.vertices:
        v.co = A.B(m @ A.J(v.co))
    o.data.update()
    return o


class Armure(Soldat):
    def coque(self, r, m, garder, ep, mat, os_, couche, p=3.6, triangles=260, groupe="corps", grave=None):
        """Coque creuse et anguleuse, placée par la matrice m."""
        f = carre(r, p)
        hd = poser(A.remailler(coque_casque(r, (0, 0, 0), garder, ep, f, True), 0.0022, 5), m)
        ld = poser(A.alleger(coque_casque(r, (0, 0, 0), garder, ep, f, False), triangles), m)
        if grave is not None:
            G.graver(hd, **grave)
        self.o.piece(hd, ld, mat, os_, couche, groupe)
        return hd

    def caisson(self, taille, m, mat, couche, os_, biseau=0.008, groupe="corps", grave=None, simple=1):
        """Boîtier biseauté ; grave(m) → réglages de gravure."""
        l, h, e = taille
        hd = A.objet("k", *A.transformer(boite(taille, (0, 0, 0), biseau, 3), m))
        A.subdiviser(hd, 3, True)
        if grave is not None:
            o_ = m @ V((0, 0, 0))
            d = lambda v: (m.to_3x3() @ V(v))
            g = grave(o_, d) if callable(grave) else dict(grave)
            bords = g.pop("bords", [(m @ V((l / 2, 0, 0)), d((-1, 0, 0))), (m @ V((-l / 2, 0, 0)), d((1, 0, 0))), (m @ V((0, h / 2, 0)), d((0, -1, 0))), (m @ V((0, -h / 2, 0)), d((0, 1, 0)))])
            G.graver(hd, bords, **g)
        self.o.piece(hd, A.objet("kl", *A.transformer(boite(taille, (0, 0, 0), biseau * 0.75, simple), m)), mat, os_, couche, groupe)
        return hd

    def tige(self, pts, r, mat, os_, couche, groupe="corps", n=6):
        self.dur(tube(pts, r, 14), tube(pts, r, n), mat, couche, os_, groupe)

    def rond(self, r, h, m, mat, os_, couche, groupe="corps", n=14, biseau=0.003):
        f = lambda k, b: A.transformer(cylindre(r, r, h, (0, 0, 0), k, rot=(math.pi / 2, 0, 0), biseau=b), m)
        self.dur(f(48, biseau), f(n, biseau * 0.7), mat, couche, os_, groupe)

    def filet(self, ab, pts, larg, os_, ecart=0.0012, groupe="corps"):
        """Trait de lumière posé sur une pièce."""
        self.lueur(A.ruban(ab, pts, larg, 0.0016, 0.02, ecart), os_, groupe)


def armure(homme, egide=False):
    s = Armure("soldat_%s_%s" % ("egide" if egide else "composite", "h" if homme else "f"), homme, muscle=0.78 if homme else 0.68,
               poids=0.5 if homme else 0.48, taille=1.80 if homme else 1.71)
    matieres()
    j, ye, yt = s.j, s.ye, s.taille
    P, Q = (MAT["blanc"], MAT["sombre"]) if egide else (MAT["plaque"], MAT["plaque2"])
    e = 0.013 if egide else 0.010
    d0 = 0.018 if egide else 0.014
    s.uniforme(MAT["combi"] if egide else MAT["gris_tissu"], 0.045, 0.007, 2.5, 6000)
    s.gants(MAT["gant_noir"])
    s.bottes(MAT["cuir_noir"], 0.225)
    s.plaque([(V((0, yt - 0.03, 0)), HAUT), (V((0, ye - 0.12, 0)), BAS)], 0.012, 0.006, MAT["joint"], 1, lissage=30, triangles=320, ilot=(0, yt + 0.1, -0.2))
    la = 0.162 if homme else 0.146

    # --- Buste : plastron d'une pièce, dossard, bretelles, bloc central ---
    for z, dz in (("av", AV), ("ar", AR)):
        plans = [(V((la, 0, 0)), V((-1, 0, 0))), (V((-la, 0, 0)), V((1, 0, 0))), (V((la, ye - 0.080, 0)), V((-0.82, -0.57, 0))), (V((-la, ye - 0.080, 0)), V((0.82, -0.57, 0))),
                 (V((0, ye - 0.006, 0)), BAS), (V((0, ye - 0.225, 0)), V((0.38, 1, 0)).normalized()), (V((0, ye - 0.225, 0)), V((-0.38, 1, 0)).normalized())]
        droite = V((1, 0, 0)) if z == "av" else V((-1, 0, 0))
        n = -dz
        g = dict(inset=0.013, vis=0.027, traits=[(V((0.060, 0, 0)), V((1, 0, 0))), (V((-0.060, 0, 0)), V((1, 0, 0))), (V((0, ye - 0.120, 0)), HAUT)],
                 peint1=[[(V((0, ye - 0.150, 0)), BAS)]])
        dr = droite if z == "av" else droite
        if z == "av":
            g["marque"] = (G.NUMERO, V((-0.108, ye - 0.066, 0)), V((-1, 0, 0)), HAUT, 0.070)
        s.plaque(plans + [(V((0, 0, 0)), dz)], d0 + 0.012, e + 0.002, P, 3, "poitrine", 360, 70, ilot=(0.09, ye - 0.08, 0.2 * dz.z), grave=g, bords=plans)
        # Bloc central en relief.
        l2 = 0.050
        plans = [(V((l2, 0, 0)), V((-1, -0.12, 0)).normalized()), (V((-l2, 0, 0)), V((1, -0.12, 0)).normalized()), (V((0, ye - 0.028, 0)), BAS), (V((0, ye - 0.195, 0)), HAUT)]
        # Les flancs du trapèze passent par la hauteur des épaules.
        plans[0] = (V((l2, ye - 0.05, 0)), V((-1, 0.12, 0)).normalized())
        plans[1] = (V((-l2, ye - 0.05, 0)), V((1, 0.12, 0)).normalized())
        g = dict(inset=0.008, vis=0.0 if z == "av" else 0.017, fentes=(V((0, ye - 0.155, 0)), V((-dz.z * -1, 0, 0)) if False else (V((-1, 0, 0)) if z == "av" else V((1, 0, 0))), HAUT, 0.055, 0.052, 4))
        if egide and z == "av":
            g.pop("fentes")
        s.plaque(plans + [(V((0, 0, 0)), dz)], d0 + 0.024, e, Q, 4, "poitrine", 150, 70, ilot=(0, ye - 0.1, 0.2 * dz.z), grave=g, bords=plans)
        # Lames abdominales et lombaires.
        for k in range(3):
            y = yt + 0.014 + k * 0.057
            lx = 0.100 - 0.004 * k if z == "av" else 0.088
            plans = [(V((0, y, 0)), HAUT), (V((0, y + 0.053, 0)), BAS), (V((lx, y, 0)), V((-1, 0.25, 0)).normalized()), (V((-lx, y, 0)), V((1, 0.25, 0)).normalized())]
            s.plaque(plans + [(V((0, 0, 0)), dz)], d0 + 0.002 + 0.0035 * k, e * 0.8, P if (k == 1) != (z == "ar") else Q, 2, "colonne", 110, 34,
                     ilot=(0, y + 0.026, 0.2 * dz.z), grave=dict(inset=0.009, vis=0.016), bords=plans)
    for sx in (1, -1):
        cx = V((sx, 0, 0))
        # Bretelles : ce que l'on voit d'en haut.
        plans = [(V((0.066 * sx, 0, 0)), cx), (V((0.128 * sx, 0, 0)), -cx), (V((0, ye - 0.040, 0)), HAUT)]
        g = dict(inset=0.009, vis=0.0, traits=[(V((0, 0, 0.0)), AR)])
        if sx > 0:
            g["peint2"] = [[(V((0.083, 0, 0)), V((1, 0, 0))), (V((0.111, 0, 0)), V((-1, 0, 0)))]]
        s.plaque(plans, d0 + 0.016, e, P, 4, "poitrine", 190, 40, ilot=(0.097 * sx, ye + 0.06, 0), grave=g, bords=plans[:2])
        # Flancs : lames inclinées.
        for k in range(3):
            y = yt + 0.066 + k * 0.054
            plans = [(V((0.105 * sx, y, 0)), V((0.35 * sx, 1, 0)).normalized()), (V((0.105 * sx, y + 0.048, 0)), V((-0.35 * sx, -1, 0)).normalized()),
                     (V((0.106 * sx, 0, 0)), cx), (V((0, 0, 0.070)), AV), (V((0, 0, -0.085)), AR)]
            s.plaque(plans, d0, e * 0.8, Q, 2, "colonne" if k < 2 else "poitrine", 90, 22, ilot=(0.2 * sx, y + 0.05, -0.02), grave=dict(inset=0.008, vis=0.0), bords=plans[:2])
        # Bassines : protègent les hanches.
        plans = [(V((0.095 * sx, 0, 0)), V((sx, 0, -0.35)).normalized()), (V((0, yt - 0.060, 0)), BAS), (V((0, yt - 0.185, 0)), V((0.25 * sx, 1, 0)).normalized()), (V((0, 0, 0.075)), AV)]
        s.plaque(plans, d0 + 0.012, e, P, 3, "cuisse" + "DG"[sx < 0], 150, 34, ilot=(0.2 * sx, yt - 0.11, -0.02), grave=dict(inset=0.011, vis=0.023, peint1=[[(V((0, yt - 0.135, 0)), BAS)]]), bords=plans)
    # Col : gorgerin haut, doublé d'un joint.
    s.plaque([(V((0, ye + 0.020, 0)), V((0, 1, 0))), (V((0, ye + 0.120, 0)), BAS), (V((0.080, 0, 0)), V((-1, 0, 0))), (V((-0.080, 0, 0)), V((1, 0, 0)))],
             0.010, 0.006, MAT["joint"], 2, "poitrine", 200, 20, ilot=(0, ye + 0.08, -0.08))
    plans = [(V((0, ye + 0.022, 0)), V((0, 1, -0.10)).normalized()), (V((0, ye + (0.112 if egide else 0.096), 0)), V((0, -1, 0.10)).normalized()), (V((0.092, 0, 0)), V((-1, 0, 0))),
             (V((-0.092, 0, 0)), V((1, 0, 0)))]
    s.plaque(plans, d0 + 0.016, e, P if egide else Q, 3, "poitrine", 240, 26, ilot=(0, ye + 0.08, -0.08), grave=dict(inset=0.010, vis=0.0, traits=[(V((0.036, 0, 0)), V((1, 0, 0))), (V((-0.036, 0, 0)), V((1, 0, 0)))]), bords=plans[:2])

    for c, sx in COTES:
        bras, coude, main = j["bras" + c], j["avant" + c], j["main" + c]
        axe = (coude - bras).normalized()
        dehors = V((sx * 0.75, 0.66, 0))
        dehors = (dehors - axe * dehors.dot(axe)).normalized()
        # Épaulières : lames anguleuses qui se recouvrent.
        gros = 1.28 if egide else 1.04
        for k in range(3):
            base = bras + axe * (-0.006 + 0.050 * k) + dehors * (0.016 - 0.003 * k)
            r = V((0.060, 0.066, 0.084)) * gros * (1.0 - 0.075 * k)
            m = A.repere(base, V((0, 0, 1)), dehors)
            rebord = (base - dehors * (r.y * 0.10), dehors)
            g = dict(bords=[rebord], inset=0.013, vis=0.0, points=[(base + dehors * (r.y * 0.42) + V((0, 0, r.z * q_)), V((0, 0, q_))) for q_ in (-1, 1)])
            if k == 0:
                g["traits"] = [(base + V((0, 0, r.z * 0.52)), AR), (base - V((0, 0, r.z * 0.52)), AR)]
                if c == "D":
                    g["peint2"] = [[(base + V((0, 0, 0.024)), AV), (base - V((0, 0, 0.024)), AR)]]
                else:
                    haut_ = V((0, 0, -1))
                    g["marque"] = (G.NUMERO, base, haut_.cross(dehors), haut_, 0.074 * gros)
            hd = s.coque(tuple(r), m, lambda q: q.y > -0.10, e * 0.8, P if k != 1 else Q, "bras" + c, 5 - k, 3.4, 230, grave=g)
            if egide and k == 0:
                ab = A.arbre(hd)
                pts = [base + dehors * (r.y * 0.30) + V((0, 0, math.sin(a) * 0.2)) + axe * (math.cos(a) * 0.2) for a in [math.radians(-62 + 124 * q / 8) for q in range(9)]]
                pts = [s.pose(q, base + dehors * (r.y * 0.30) - q, 0.0, ab)[0] for q in pts]
                s.filet(ab, pts, 0.006, "bras" + c)
        dev = dehors + V((0, 0, -0.35))
        std = dict(inset=0.010, vis=0.020)
        s.plaque_membre("bras" + c, "avant" + c, 0.50, 0.86, dehors, 80, d0, e, Q, 2, "bras" + c, triangles=120, grave=std)
        s.plaque_membre("avant" + c, "main" + c, 0.12, 0.88, dev, 88, d0 + 0.002, e, P, 2, "avant" + c, triangles=210, arete=(0.008, 0.045),
                        grave=dict(inset=0.011, vis=0.021, peint1=lambda m_, d, co, ax: [[(m_ + ax * 0.045, ax)]]))
        s.plaque_membre("avant" + c, "main" + c, 0.24, 0.72, dev, 34, d0 + 0.016, e * 0.9, Q, 3, "avant" + c, triangles=100, arete=(0.008, 0.045),
                        grave=dict(inset=0.007, vis=0.0, fentes=lambda m_, d, co, ax: (m_ + ax * 0.02, ax, d.cross(ax), 0.050, 0.030, 3)))
        # Coudière anguleuse et vérin.
        arriere = V((sx * 0.35, 0.05, 0.95)).normalized()
        m = A.repere(coude + arriere * 0.026, arriere, -axe)
        s.coque((0.036, 0.052, 0.034), m, lambda q: q.z > -0.10, 0.006, Q, "avant" + c, 3, 3.0, 130,
                grave=dict(points=[(coude + arriere * 0.060, arriere)]))
        # Jambes.
        f = V((sx * 0.45, 0, -0.9))
        s.plaque_membre("cuisse" + c, "tibia" + c, 0.26, 0.82, f, 74, d0 + 0.001, e, P, 2, "cuisse" + c, triangles=240, arete=(0.010, 0.085),
                        grave=dict(inset=0.013, vis=0.026, traits=lambda m_, d, co, ax: [(m_ + ax * 0.055, ax)],
                                   peint1=(lambda m_, d, co, ax: [[(m_ + ax * 0.055, ax)]]) if not egide else (lambda m_, d, co, ax: [[(m_ + ax * 0.100, ax)]])))
        s.plaque_membre("cuisse" + c, "tibia" + c, 0.33, 0.60, f, 32, d0 + 0.017, e * 0.8, Q, 3, "cuisse" + c, triangles=100, arete=(0.010, 0.085),
                        grave=dict(inset=0.009, vis=0.018))
        s.plaque_membre("cuisse" + c, "tibia" + c, 0.36, 0.76, V((-sx * 0.1, 0, 1)), 52, d0 - 0.002, e * 0.7, Q, 2, "cuisse" + c, triangles=120, grave=std)
        s.plaque_membre("tibia" + c, "pied" + c, 0.15, 0.84, V((sx * 0.10, 0, -1)), 80, d0 + 0.006, e, P, 2, "tibia" + c, triangles=240, arete=(0.016, 0.050),
                        grave=dict(inset=0.012, vis=0.024, traits=lambda m_, d, co, ax: [(m_ - ax * 0.035, ax)], peint1=lambda m_, d, co, ax: [[(m_ + ax * 0.070, ax)]]))
        s.plaque_membre("tibia" + c, "pied" + c, 0.14, 0.66, V((sx * 0.2, 0, 1)), 68, d0 + 0.004, e, Q, 2, "tibia" + c, triangles=150,
                        grave=dict(inset=0.011, vis=0.022, fentes=lambda m_, d, co, ax: (m_ + ax * 0.01, -co, -ax, 0.050, 0.070, 5)))
        # Genouillère : deux lames.
        ge = j["tibia" + c]
        p, n = s.pose((ge.x, ge.y + 0.005, -0.5), (0, 0, 1), 0.012, s.ab_tenue)
        m = A.repere(p, V((0.12 * sx, 0.05, -1)))
        s.coque((0.056 * gros, 0.074 * gros, 0.036), m, lambda q: q.z > -0.05, 0.007, P, "tibia" + c, 3, 3.2, 200,
                grave=dict(bords=[(m @ V((0, 0, 0.002)), V((0.12 * sx, 0.05, -1)))], inset=0.007, vis=0.0,
                           traits=[(m @ V((0, -0.030, 0)), HAUT)], peint1=[[(m @ V((0, -0.030, 0)), BAS)]], points=[(m @ V((0.036 * q_, 0.045, 0.03)), AV) for q_ in (-1, 1)]))
        for dy in (0.055, -0.06):
            pts = [(ge.x + 0.09 * math.sin(a), ge.y + dy, ge.z - 0.09 * math.cos(a)) for a in [math.tau * i / 20 for i in range(21)]]
            s.dur(A.ruban(s.ab_tenue, pts, 0.024, 0.004, 0.03, 0.001), None, MAT["sangle_noire"], 2, "corps", bande=True)
        # Coup-de-pied et talon.
        ch = j["pied" + c]
        m = A.repere(V((ch.x + 0.003 * sx, 0.050, ch.z - 0.118)), V((0, 1, -0.42)), V((0, 0.42, -1)))
        s.coque((0.047, 0.066, 0.028), m, lambda q: q.z > -0.15, 0.006, Q, "pied" + c, 3, 3.2, 150, grave=dict(traits=[(m @ V((0, 0.018, 0)), m.to_3x3() @ V((0, 1, 0)))]))
        m = A.repere(V((ch.x, 0.105, ch.z - 0.052)), V((0, 0.55, -1)), V((0, 1, 0.5)))
        s.coque((0.044, 0.052, 0.026), m, lambda q: q.z > -0.15, 0.006, P, "pied" + c, 4, 3.0, 110, grave=dict(points=[(m @ V((0, 0, 0.03)), V((0, 0.55, -1)))]))
        if egide:
            renforts_egide(s, c, sx, e)

    s.ceinturon(MAT["cordura_noire"], MAT["sangle_noire"], not egide)
    s.etui(MAT["cordura_noire"], MAT["sangle_noire"])
    if egide:
        reacteur(s, d0, e)
        casque_egide(s)
        dorsale(s)
    else:
        # Chargeurs sur le ventre, lampe et radio sur le plastron.
        ab = A.arbre(s.o.pieces[-1]["hd"]) if False else s.ab_tenue
        for k in (-1, 0, 1):
            p, n = s.pose((0.066 * k, yt + 0.040, -0.6), (0, 0, 1), 0.040, ab)
            m = A.repere(p, V((0.25 * k, 0, -1)))
            s.caisson((0.056, 0.098, 0.034), m, MAT["polymere"], 4, "colonne", 0.006, grave=None)
            m2 = A.repere(p + V((0, 0.036, -0.002)), V((0.25 * k, 0, -1)))
            s.caisson((0.061, 0.034, 0.040), m2, MAT["cordura_noire"], 5, "colonne", 0.006)
        p, n = s.pose((-0.112, ye - 0.028, -0.6), (0, 0, 1), 0.042)
        m = A.repere(p + V((0, 0.012, 0)), AV)
        s.caisson((0.036, 0.030, 0.030), m, MAT["polymere"], 5, "poitrine", 0.005)
        s.lueur(A.transformer(boite((0.024, 0.018, 0.004), (0, 0, 0.016), 0.001, 1), m), "poitrine")
        p, n = s.pose((0.112, ye - 0.060, -0.6), (0, 0, 1), 0.044)
        m = A.repere(p, AV)
        s.caisson((0.046, 0.086, 0.028), m, MAT["polymere"], 5, "poitrine", 0.005)
        s.tige([p + V((0.014, 0.04, 0)), p + V((0.018, 0.13, 0.0)), p + V((0.026, 0.25, 0.012))], [0.0045, 0.003, 0.002], MAT["polymere"], "poitrine", 5, n=5)
        casque_composite(s)
        coffre(s)
    return s


def renforts_egide(s, c, sx, e):
    """Vérins, modules de cuisse et propulseurs de mollet."""
    P, Q, M = MAT["blanc"], MAT["sombre"], MAT["metal"]
    h, g, ch = s.j["cuisse" + c], s.j["tibia" + c], s.j["pied" + c]
    k, w = s.j["avant" + c], s.j["main" + c]
    # Module latéral de cuisse, avec sa fente de lumière.
    if c == "G":
        axe = (h - g).normalized()
        q = h.lerp(g, 0.42)
        p, n = s.pose((q.x + 0.4 * sx, q.y, q.z), (-sx, 0, 0), 0.050, s.ab_tenue)
        m = A.repere(p, V((sx, 0, 0)), axe)
        hd = s.caisson((0.090, 0.165, 0.040), m, P, 4, "cuisse" + c, 0.010, grave=lambda o_, d: dict(inset=0.010, vis=0.021, marque=(G.DANGER, o_ + d((0, -0.035, 0)), d((1, 0, 0)), d((0, 1, 0)), 0.050)), simple=2)
        s.lueur(A.transformer(boite((0.050, 0.007, 0.003), (0, 0.040, 0.0205), 0.001, 1), m), "cuisse" + c)
    # Propulseur au mollet.
    a = g.lerp(ch, 0.30) + V((0.0, 0, 0.100))
    b = g.lerp(ch, 0.62) + V((0.0, 0, 0.092))
    s.dur(tube([a, a.lerp(b, 0.5), b], [0.024, 0.028, 0.022], 24), tube([a, a.lerp(b, 0.5), b], [0.024, 0.028, 0.022], 8), Q, 3, "tibia" + c)
    d = (b - a).normalized()
    m = A.repere(b + d * 0.006, d)
    s.rond(0.026, 0.018, m, M, "tibia" + c, 4, n=10)
    s.lueur(A.transformer(cylindre(0.016, 0.016, 0.004, (0, 0, 0.010), 10, rot=(math.pi / 2, 0, 0), biseau=0.001), m), "tibia" + c)
    # Trait de lumière le long du tibia et de l'avant-bras.
    ab = A.arbre(next(p["hd"] for p in reversed(s.o.pieces) if p["poids"] == "tibia" + c and p["couche"] == 2 and p["hd"].name.startswith("membre")))
    # Bouclier d'avant-bras.
    axe = (w - k).normalized()
    deh = V((sx * 0.9, 0.35, -0.2))
    deh = (deh - axe * deh.dot(axe)).normalized()
    m = A.repere(k.lerp(w, 0.42) + deh * 0.066, deh, -axe)
    s.caisson((0.066, 0.175, 0.018), m, P, 4, "avant" + c, 0.007, grave=lambda o_, d: dict(inset=0.009, vis=0.019, peint2=[[(o_ + d((0, 0.055, 0)), d((0, 1, 0)))]] if c == "D" else ()), simple=2)
    s.lueur(A.transformer(boite((0.007, 0.080, 0.003), (0, -0.018, 0.0095), 0.001, 1), m), "avant" + c)


def reacteur(s, d0, e):
    """Cœur d'énergie au centre du plastron et traits de lumière."""
    ye = s.ye
    hd = s.o.pieces
    p, n = s.pose((0, ye - 0.095, -0.6), (0, 0, 1), d0 + 0.036)
    m = A.repere(p, AV)
    s.rond(0.038, 0.018, m, MAT["sombre"], "poitrine", 5, n=16)
    f = lambda a, b: A.transformer(tore(0.030, 0.006, (0, 0, 0.010), a, b, rot=(math.pi / 2, 0, 0)), m)
    s.dur(f(48, 12), f(16, 5), MAT["metal"], 6, "poitrine")
    s.lueur(A.transformer(cylindre(0.023, 0.023, 0.006, (0, 0, 0.010), 18, rot=(math.pi / 2, 0, 0), biseau=0.001), m), "poitrine")
    for sx in (1, -1):
        pts = []
        for k in range(6):
            q = V((sx * (0.062 + 0.017 * k), ye - 0.118 + 0.010 * k, -0.6))
            pts.append(s.pose(q, (0, 0, 1), 0.0)[0])
        pts = [q + V((0, 0, -(d0 + 0.028))) for q in pts]
        for a, b in zip(pts[:-1], pts[1:]):
            mi, l = (a + b) / 2, (b - a).length
            x = (b - a).normalized()
            z = AV - x * AV.dot(x)
            s.lueur(A.transformer(boite((l * 1.02, 0.006, 0.004), (0, 0, 0), 0.0008, 1), A.repere(mi, z, z.normalized().cross(x))), "poitrine")


def coffre(s):
    """Sac rigide de l'armure composite : lisible de dos et d'en haut."""
    ye = s.ye
    g = "sac"
    z = max(p[2] for p in s.c.v[:13380] if abs(p[1] - (ye - 0.15)) < 0.03 and abs(p[0]) < 0.1) + 0.050
    P, Q = MAT["plaque"], MAT["plaque2"]
    I = lambda x, y, z_: A.repere(V((x, y, z_)), AR)
    s.caisson((0.300, 0.350, 0.130), I(0, ye - 0.130, z + 0.065), P, 3, "poitrine", 0.026, g, simple=2,
              grave=lambda o_, d: dict(inset=0.022, vis=0.040, traits=[(o_ + V((0, 0.085, 0)), HAUT), (o_ + V((0, 0, 0.0)), AR)], peint1=[[(o_ + V((0, 0.085, 0)), HAUT)]],
                                       marque=(G.GRANDE, o_ + V((0, -0.055, 0)), V((-1, 0, 0)) if False else V((1, 0, 0)), HAUT, 0.170)))
    # Couvercle, poignée ambre.
    s.caisson((0.270, 0.050, 0.118), I(0, ye + 0.062, z + 0.062), Q, 4, "poitrine", 0.014, g, simple=2,
              grave=lambda o_, d: dict(inset=0.010, vis=0.0, traits=[(o_ + V((0.070, 0, 0)), V((1, 0, 0))), (o_ + V((-0.070, 0, 0)), V((1, 0, 0)))],
                                       peint2=[[(o_ + V((0.040, 0, 0)), V((-1, 0, 0))), (o_ + V((-0.040, 0, 0)), V((1, 0, 0)))]]))
    s.tige([(-0.045, ye + 0.086, z + 0.062), (-0.040, ye + 0.108, z + 0.062), (0.040, ye + 0.108, z + 0.062), (0.045, ye + 0.086, z + 0.062)], 0.0075, MAT["polymere"], "poitrine", 5, g)
    for sx in (1, -1):
        # Bonbonnes latérales cerclées, loquets.
        f = lambda n, b: cylindre(0.040, 0.040, 0.235, (0.186 * sx, ye - 0.150, z + 0.060), n, biseau=b)
        s.dur(f(40, 0.014), f(12, 0.012), Q, 4, "poitrine", g)
        for y in (-0.215, -0.090):
            f = lambda n, k: tore(0.041, 0.0055, (0.186 * sx, ye + y, z + 0.060), n, k)
            s.dur(f(40, 8), f(12, 4), MAT["ceramique_ambre"] if y > -0.1 and sx > 0 else MAT["metal"], 5, "poitrine", g)
        s.caisson((0.030, 0.052, 0.016), I(0.090 * sx, ye - 0.040, z + 0.136), MAT["polymere"], 4, "poitrine", 0.004, g)
    # Couverture roulée sous le coffre.
    c = (0, ye - 0.345, z + 0.060)
    s.o.piece(A.souple(cylindre(0.050, 0.050, 0.300, c, 36, rot=(0, 0, math.pi / 2), biseau=0.014), 0.004, 24, 5.0, 2),
              A.objet("rl", *cylindre(0.050, 0.050, 0.300, c, 14, rot=(0, 0, math.pi / 2), biseau=0.010)), MAT["gris_tissu"], "poitrine", 4, g)
    for x in (-0.095, 0.095):
        f = lambda n, k: tore(0.053, 0.005, (x, c[1], c[2]), n, k, rot=(0, 0, math.pi / 2))
        s.dur(f(28, 6), f(10, 4), MAT["sangle_noire"], 5, "poitrine", g)
    s.tige([(-0.125, ye + 0.03, z + 0.03), (-0.130, ye + 0.25, z + 0.04), (-0.145, ye + 0.46, z + 0.06)], [0.007, 0.004, 0.002], MAT["polymere"], "poitrine", 5, g, 5)


def dorsale(s):
    """Réacteur dorsal de l'Égide : colonne de lumière, tuyères, ailerons."""
    ye = s.ye
    g = "sac"
    z = max(p[2] for p in s.c.v[:13380] if abs(p[1] - (ye - 0.15)) < 0.03 and abs(p[0]) < 0.1) + 0.048
    P, Q, M = MAT["blanc"], MAT["sombre"], MAT["metal"]
    I = lambda x, y, z_, n=AR, h=HAUT: A.repere(V((x, y, z_)), V(n), V(h))
    s.caisson((0.230, 0.330, 0.090), I(0, ye - 0.095, z + 0.045), Q, 3, "poitrine", 0.022, g, simple=2, grave=lambda o_, d: dict(inset=0.018, vis=0.034))
    for sx in (1, -1):
        s.caisson((0.082, 0.300, 0.050), I(0.066 * sx, ye - 0.080, z + 0.108, (0.28 * sx, 0, 1)), P, 4, "poitrine", 0.014, g, simple=2,
                  grave=lambda o_, d: dict(inset=0.011, vis=0.023, traits=[(o_ + V((0, -0.050, 0)), HAUT)], peint1=[[(o_ + V((0, -0.050, 0)), BAS)]],
                                           marque=(G.NOTICE if sx > 0 else G.NUMERO, o_ + V((0, 0.060, 0)), d((1, 0, 0)), HAUT, 0.060)))
        # Tuyères orientées vers le bas.
        b = V((0.088 * sx, ye - 0.250, z + 0.092))
        d = V((0.18 * sx, -1, 0.42)).normalized()
        f = lambda n: tube([b - d * 0.05, b, b + d * 0.055, b + d * 0.085], [0.028, 0.040, 0.044, 0.036], n)
        s.dur(f(36), f(12), M, 5, "poitrine", g)
        m = A.repere(b + d * 0.086, d)
        s.lueur(A.transformer(cylindre(0.028, 0.028, 0.006, (0, 0, 0), 14, rot=(math.pi / 2, 0, 0), biseau=0.001), m), "poitrine", g)
        for k in range(3):
            q = b + d * (0.008 + 0.020 * k)
            s.detail(A.transformer(tore(0.0435, 0.0035, (0, 0, 0), 36, 8, rot=(math.pi / 2, 0, 0)), A.repere(q, d)), Q, 5, g)
        # Ailerons au-dessus des épaules, bout ambre.
        m = A.repere(V((0.120 * sx, ye + 0.075, z + 0.085)), V((sx, 0.35, 0)), V((0.35 * sx, 1, 0.55)))
        s.caisson((0.085, 0.190, 0.016), m, P, 5, "poitrine", 0.007, g, simple=2,
                  grave=lambda o_, d: dict(inset=0.010, vis=0.020, peint2=[[(o_ + d((0, 0.050, 0)), d((0, 1, 0)))]], traits=[(o_ + d((0, 0.050, 0)), d((0, 1, 0)))]))
        # Durites vers les épaules.
        s.tige([(0.085 * sx, ye + 0.045, z + 0.050), (0.112 * sx, ye + 0.085, z + 0.010), (0.108 * sx, ye + 0.085, z - 0.055)], 0.010, MAT["joint"], "poitrine", 5, g)
    # Colonne de lumière.
    s.caisson((0.044, 0.280, 0.020), I(0, ye - 0.080, z + 0.098), M, 4, "poitrine", 0.005, g)
    for k in range(6):
        s.lueur(boite((0.026, 0.030, 0.004), (0, ye - 0.185 + k * 0.042, z + 0.110), 0.002, 1), "poitrine", g)


# --- Casques -------------------------------------------------------------------------------------

def reglage(s, ecart, haut_):
    haut, (lx, zd, zf), _ = s.tete_repere()
    zc = (zd + zf) / 2 - 0.004
    return V((0, haut - haut_, zc)), (lx + ecart, haut_ + 0.034, (zf - zd) / 2 + ecart)


def piece_casque(s, r, c, garder, ep, mat, couche, forme, triangles, grave=None, arrondi=0.002):
    hd = coque_casque(r, c, garder, ep, forme, True)
    if arrondi:
        hd = A.remailler(hd, arrondi, 7)
    ld = A.alleger(A.copie(hd), triangles)
    if grave is not None:
        G.graver(hd, **grave)
    s.o.piece(hd, ld, mat, "tete", couche, "casque")
    return hd


def casque_composite(s):
    """Casque fermé à large visière, arcade saillante, filtres latéraux."""
    c, r = reglage(s, 0.037, 0.120)
    P, Q = MAT["plaque"], MAT["plaque2"]

    def forme(q):
        x, y, z = q.x / r[0], q.y / r[1], q.z / r[2]
        k = math.sqrt(x * x + y * y + z * z) / max((abs(x) ** 2.7 + abs(y) ** 2.7 + abs(z) ** 2.7) ** (1 / 2.7), 1e-9)
        q = V((q.x * k, q.y * k, q.z * k))
        if q.y < 0:  # la mâchoire se resserre et avance
            t = min(1.0, -q.y / r[1])
            q.x *= 1 - 0.30 * t * t
            if q.z < 0:
                q.z *= 1 - 0.05 * t
        q.y = max(q.y, -0.130)
        return q

    def fenetre(d, m=0.0):
        a, l = az_lat(d)
        a = abs(a)
        return a < 74 + m and -20 - m - max(0.0, 34 - a) * 0.35 < l < 13 + m
    piece_casque(s, r, c, lambda d: az_lat(d)[1] > -60 and not fenetre(d), 0.009, P, 1, forme, 720,
                 dict(traits=[(c + V((0.052, 0, 0)), V((1, 0, 0))), (c + V((-0.052, 0, 0)), V((1, 0, 0))), (c + V((0, 0, 0.020)), AR), (c + V((0, -0.060, 0)), HAUT)],
                      peint1=[[(c + V((0, -0.060, 0)), BAS)]], points=[(c + V((sx * 0.080, 0.105, zz)), V((sx * 0.6, 1, 0))) for sx in (1, -1) for zz in (-0.035, 0.065)]))
    piece_casque(s, tuple(x - 0.005 for x in r), c, lambda d: fenetre(d, 5.0), 0.004, MAT["verre"], 2, forme, 240, arrondi=0)
    r2 = tuple(x + 0.006 for x in r)
    # Arcade, crête peinte, menton ventilé, joues, nuque.
    piece_casque(s, tuple(x + 0.010 for x in r), c, lambda d: abs(az_lat(d)[0]) < 80 and 12 < az_lat(d)[1] < 25, 0.014, Q, 2, forme, 170, dict(traits=[(c, V((1, 0, 0)))]))
    piece_casque(s, r2, c, lambda d: abs(d.x) < 0.20 and az_lat(d)[1] > 27, 0.009, P, 2, forme, 150,
                 dict(peint2=[[(c + V((0.013, 0, 0)), V((-1, 0, 0))), (c + V((-0.013, 0, 0)), V((1, 0, 0)))]], bords=[(c + V((0.020, 0, 0)), V((-1, 0, 0))), (c + V((-0.020, 0, 0)), V((1, 0, 0)))], inset=0.002, vis=0.0))
    piece_casque(s, tuple(x + 0.008 for x in r), c, lambda d: abs(az_lat(d)[0]) < 40 and -56 < az_lat(d)[1] < -33, 0.014, Q, 2, forme, 160,
                 dict(fentes=(c + V((0, -0.098, 0)), V((-1, 0, 0)), HAUT, 0.072, 0.034, 3)))
    piece_casque(s, r2, c, lambda d: abs(az_lat(d)[0]) > 118 and -52 < az_lat(d)[1] < 6, 0.010, Q, 2, forme, 170,
                 dict(fentes=(c + V((0, -0.055, 0)), V((1, 0, 0)), HAUT, 0.080, 0.050, 4)))
    for sx in (1, -1):
        # Écouteur, filtre, lampe.
        m = A.repere(c + V((sx * (r[0] + 0.004), -0.020, 0.020)), V((sx, 0, 0)))
        s.caisson((0.066, 0.078, 0.026), m, Q, 3, "tete", 0.009, "casque", simple=2, grave=lambda o_, d: dict(inset=0.009, vis=0.018))
        d = V((sx * 0.75, -0.25, -0.62)).normalized()
        m = A.repere(c + V((sx * 0.066, -0.088, -0.076)), d)
        f = lambda n, b: A.transformer(cylindre(0.024, 0.021, 0.040, (0, 0, 0), n, rot=(math.pi / 2, 0, 0), biseau=b), m)
        s.dur(f(40, 0.004), f(12, 0.003), MAT["polymere"], 3, "tete", "casque")
        for k in range(3):
            s.detail(A.transformer(tore(0.0240, 0.0020, (0, 0, -0.012 + 0.011 * k), 36, 6, rot=(math.pi / 2, 0, 0)), m), MAT["metal"], 3, "casque")
        m = A.repere(c + V((sx * r[0] * 0.80, r[1] * 0.42, -r[2] * 0.62)), V((sx * 0.25, 0.08, -1)))
        s.caisson((0.036, 0.026, 0.046), m, MAT["polymere"], 3, "tete", 0.006, "casque")
        s.lueur(A.transformer(boite((0.024, 0.015, 0.004), (0, 0, 0.0235), 0.001, 1), m), "tete", "casque")
    q = c + V((r[0] + 0.012, 0.02, 0.045))
    s.tige([q, q + V((0.004, 0.08, 0.012)), q + V((0.008, 0.16, 0.03))], [0.0045, 0.003, 0.0018], MAT["polymere"], "tete", 3, "casque", 5)


def casque_egide(s):
    """Heaume de céramique : visière en Y, joues taillées, ailettes."""
    c, r = reglage(s, 0.044, 0.120)
    P, Q = MAT["blanc"], MAT["sombre"]

    def forme(q):
        x, y, z = q.x / r[0], q.y / r[1], q.z / r[2]
        k = math.sqrt(x * x + y * y + z * z) / max((abs(x) ** 2.8 + abs(y) ** 2.8 + abs(z) ** 2.8) ** (1 / 2.8), 1e-9)
        q = V((q.x * k, q.y * k, q.z * k))
        if q.y < 0:
            t = min(1.0, -q.y / r[1])
            q.x *= 1 - 0.34 * t * t
            if q.z < 0:
                q.z -= 0.016 * t
        elif q.z < 0:
            q.z += 0.030 * (q.y / r[1]) ** 2  # front fuyant
        if q.z < 0:  # étrave au milieu du visage
            q.z -= 0.012 * max(0.0, 1 - abs(q.x) / (r[0] * 0.8))
        q.y = max(q.y, -0.138)
        return q

    def fenetre(d, m=0.0):
        a, l = az_lat(d)
        a = abs(a)
        bas = -4 - max(0.0, 40 - a) * 0.10
        if a < 11:
            bas = -34
        elif a < 24:
            bas = -34 + (a - 11) * 2.2
        return a < 72 + m and bas - m < l < 14 + m - a * 0.06
    piece_casque(s, r, c, lambda d: az_lat(d)[1] > -60 and not fenetre(d), 0.013, P, 1, forme, 820,
                 dict(traits=[(c + V((0.048, 0, 0)), V((1, 0, -0.25))), (c + V((-0.048, 0, 0)), V((1, 0, 0.25))), (c + V((0, 0.0, 0.035)), V((0, 0.3, 1))), (c + V((0, -0.075, 0)), V((0, 1, 0.35)))]))
    piece_casque(s, tuple(x - 0.008 for x in r), c, lambda d: fenetre(d, 6.0), 0.004, MAT["verre"], 2, forme, 280, arrondi=0)
    r2 = tuple(x + 0.007 for x in r)
    for sx in (1, -1):
        piece_casque(s, r2, c, lambda d: 0.15 < d.x * sx < 0.60 and az_lat(d)[1] > 24, 0.011, P, 2, forme, 150,
                     dict(traits=[(c + V((0, 0, 0.02)), AR)], points=[(c + V((sx * 0.050, 0.15, -0.03)), HAUT)], peint2=[[(c + V((0, 0, 0.055)), AR)]] if sx > 0 else ()))
        piece_casque(s, tuple(x + 0.009 for x in r), c, lambda d: d.x * sx > 0 and -50 < az_lat(d)[1] < 8 and 66 < abs(az_lat(d)[0]) < 128, 0.014, Q, 2, forme, 170,
                     dict(traits=[(c + V((0, -0.045, 0)), HAUT)], points=[(c + V((sx * 0.13, -0.015, 0.02)), V((sx, 0, 0)))]))
        # Joue tranchante.
        piece_casque(s, tuple(x + 0.010 for x in r), c, lambda d: d.x * sx > 0 and 14 + max(0.0, -az_lat(d)[1] - 20) * 0.1 < abs(az_lat(d)[0]) < 60 and -55 < az_lat(d)[1] < -14 - max(0.0, 30 - abs(az_lat(d)[0])) * 0.9, 0.014, P, 3, forme, 150,
                     dict(fentes=(c + V((sx * 0.062, -0.082, 0)), V((-1, 0, 0)), V((0.3 * sx, 1, 0)), 0.034, 0.030, 3)))
        # Ailette arrière et trait de lumière.
        m = A.repere(c + V((sx * (r[0] + 0.012), 0.045, 0.045)), V((sx, 0.15, 0)), V((0, 1, 0.75)))
        s.caisson((0.034, 0.110, 0.014), m, P, 3, "tete", 0.005, "casque", simple=2, grave=lambda o_, d: dict(inset=0.007, vis=0.0, peint2=[[(o_ + d((0, 0.030, 0)), d((0, 1, 0)))]]))
        pts = []
        for k in range(10):
            a = 26 + k * 4.6
            l = math.radians(-6 - max(0.0, 40 - a) * 0.10)
            a = math.radians(a)
            d = V((math.sin(a) * math.cos(l) * sx, math.sin(l), -math.cos(a) * math.cos(l)))
            pts.append(forme(V((d.x * (r[0] + 0.001), d.y * (r[1] + 0.001), d.z * (r[2] + 0.001)))) + c)
        s.lueur(tube(pts, 0.0026, 5), "tete", "casque")
    piece_casque(s, tuple(x + 0.010 for x in r), c, lambda d: abs(d.x) < 0.11 and az_lat(d)[1] > 16, 0.012, Q, 3, forme, 130, dict(traits=[(c + V((0, 0, 0.03)), AR)]))
    piece_casque(s, r2, c, lambda d: abs(az_lat(d)[0]) > 128 and -52 < az_lat(d)[1] < 10, 0.012, Q, 2, forme, 170, dict(fentes=(c + V((0, -0.050, 0)), V((1, 0, 0)), HAUT, 0.080, 0.055, 4)))


def treillis(homme):
    """Tenue de base, avec les mêmes repères d'équipe que les armures : bande de casque et écusson de dos."""
    s = S.treillis(homme)
    matieres()
    MAT["ecusson"] = A.matiere("ecusson", A.srgb("#2b2f28"), 0.85, grain=0.5, salete=0.5, eclaircir=0.2, gravure=(A.srgb("#d9822b"), A.srgb("#d9822b")))
    sac_ = next(p for p in s.o.pieces if p["groupe"] == "sac")
    ab = A.arbre(sac_["hd"])
    p, n = s.pose((0, s.ye - 0.045, 1.0), (0, 0, -1), 0.004, ab)
    m = A.repere(p, V((0, 0.15, 1)))
    Armure.caisson(s, (0.150, 0.085, 0.008), m, MAT["ecusson"], 5, "poitrine", 0.003, "sac",
                   grave=lambda o_, d: dict(inset=0.006, vis=0.0, marque=(G.GRANDE, o_, d((1, 0, 0)), d((0, 1, 0)), 0.105)))
    casque = next(p for p in s.o.pieces if p["groupe"] == "casque")
    ab = A.arbre(casque["hd"])
    c, r = reglage(s, 0.03, 0.115)
    pts = [c + V((0, math.cos(a), math.sin(a))) * 0.3 for a in [math.radians(-28 + 118 * k / 14) for k in range(15)]]
    pts = [s.pose(q, c - q, 0.0, ab)[0] for q in pts]
    s.dur(A.ruban(ab, pts, 0.030, 0.003, 0.012, 0.001), A.ruban(ab, pts, 0.030, 0.003, 0.035, 0.001), MAT["ambre"], 3, "tete", "casque", bande=True)
    return s


for _s, _h in (("h", True), ("f", False)):
    S.TOUS["soldat_treillis_" + _s] = lambda h=_h: treillis(h)
    S.TOUS["soldat_composite_" + _s] = lambda h=_h: armure(h)
    S.TOUS["soldat_egide_" + _s] = lambda h=_h: armure(h, True)

if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    os.makedirs(args[0], exist_ok=True)
    for nom_ in (args[1:] or S.TOUS):
        s_ = S.TOUS[nom_]()
        if "--apercu" in sys.argv:
            from apercu import apercu
            for q_ in s_.o.nus:
                q_[0].data.materials.append(A.lumiere_apercu())
            apercu(s_.o.pieces + [{"hd": q_[0]} for q_ in s_.o.nus], os.path.join(args[0], nom_), 1.92)
        else:
            S.exporter(s_, args[0], int(os.environ.get("VIGIE_TAILLE", "2048")))
        print("fait :", nom_, flush=True)
