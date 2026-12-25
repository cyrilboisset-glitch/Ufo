"""Gravure des pièces dures : lignes de panneaux, vis, fentes d'aération, peinture et marquages.

Chaque sommet reçoit des distances (au bord de la plaque, à la vis la plus proche…). La matière en tire
des traits nets, bien plus fins que le maillage.
"""
import os
import tempfile

import numpy as np

import atelier as A

# Planche des marquages : 4 × 4 cases.
VIGIE, NUMERO, EMBLEME, CHEVRONS, DANGER, RAYURES, NOTICE, FLECHE, CODE, SANG, GRADE, GRANDE = range(12)
_planche = None


def _unitaire(v):
    v = np.array(v, float)
    return v / (np.linalg.norm(v) + 1e-12)


def _dist(p, plan):
    return (p - np.array(plan[0], float)) @ _unitaire(plan[1])


def graver(o, bords=(), inset=0.012, vis=0.024, traits=(), points=(), fentes=None, marque=None, peint1=(), peint2=()):
    """bords : plans de découpe (intérieur du côté de la normale). peint1, peint2 : zones, chacune une liste de plans.
    fentes : (centre, droite, haut, largeur, hauteur, nombre). marque : (case, centre, droite, haut, largeur).
    points : vis isolées (centre, axe)."""
    me = o.data
    n = len(me.vertices)
    c = np.empty(n * 3, np.float32)
    me.vertices.foreach_get("co", c)
    c = c.reshape(n, 3).astype(float)
    p = np.stack([c[:, 0], c[:, 2], -c[:, 1]], axis=1)
    me.vertices.foreach_get("normal", (q := np.empty(n * 3, np.float32)))
    q = q.reshape(n, 3)
    nor = np.stack([q[:, 0], q[:, 2], -q[:, 1]], axis=1)
    gb = np.ones((n, 3))
    gv = np.ones((n, 3))
    gf = np.zeros((n, 3))
    gd = np.zeros((n, 3))
    gp = np.full((n, 3), -1.0)
    D = [_dist(p, b) for b in bords]
    if D and inset:
        gb[:, 0] = np.min(D, axis=0) - inset
    for t in traits:
        d = _dist(p, t)
        gb[:, 1] = np.where(np.abs(d) < np.abs(gb[:, 1]), d, gb[:, 1])
    mieux = np.full(n, 1e9)
    if vis:
        for i in range(len(D)):
            for j in range(i):
                if abs(_unitaire(bords[i][1]) @ _unitaire(bords[j][1])) > 0.85:
                    continue
                a, b = D[i] - vis, D[j] - vis
                r = a * a + b * b
                k = r < mieux
                mieux = np.where(k, r, mieux)
                gv[k, 0], gv[k, 1] = a[k], b[k]
    for centre, axe in points:
        axe = _unitaire(axe)
        u = _unitaire(np.cross(axe, (0.3, 1, 0.2)))
        w = np.cross(axe, u)
        e = p - np.array(centre, float)
        a, b = e @ u, e @ w
        r = a * a + b * b + (e @ axe) ** 2 * 0.25
        k = r < mieux
        mieux = np.where(k, r, mieux)
        gv[k, 0], gv[k, 1] = a[k], b[k]
    if fentes:
        ce, u, w, la, ha, nb = fentes
        u, w = _unitaire(u), _unitaire(w)
        e = p - np.array(ce, float)
        gf[:, 0] = (e @ u) / (la / 2)
        gf[:, 1] = ((e @ w) / ha + 0.5) * nb
        gf[:, 2] = np.where(nor @ np.cross(u, w) > 0.1, 1.0 + nb, 0.0)
    if marque:
        case, ce, u, w, la = marque
        u, w = _unitaire(u), _unitaire(w)
        e = p - np.array(ce, float)
        gd[:, 0] = (e @ u) / la + 0.5
        gd[:, 1] = (e @ w) / la + 0.5
        gd[:, 2] = np.where(nor @ np.cross(u, w) > 0.1, 1.0 + case, 0.0)
    for k, zones in enumerate((peint1, peint2)):
        for z in zones:
            gp[:, k] = np.maximum(gp[:, k], np.min([_dist(p, b) for b in z], axis=0))
    for nom, t in (("gb", gb), ("gv", gv), ("gf", gf), ("gd", gd), ("gp", gp)):
        if nom in me.attributes:
            me.attributes.remove(me.attributes[nom])
        a = me.attributes.new(nom, "FLOAT_VECTOR", "POINT")
        a.data.foreach_set("vector", t.astype(np.float32).ravel())
    return o


def planche():
    """Dessine les marquages (blanc ou ambre sur fond transparent)."""
    global _planche
    if _planche and os.path.exists(_planche):
        return _planche
    from PIL import Image, ImageDraw, ImageFont
    T = 512
    im = Image.new("RGBA", (T * 4, T * 4), (255, 255, 255, 0))
    police = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "polices", "barlow_condensed_600.police")
    f = lambda t: ImageFont.truetype(police, t)
    B, O = (236, 238, 236, 255), (238, 140, 44, 255)

    def case(k):
        c = Image.new("RGBA", (T, T), (255, 255, 255, 0))
        return c, ImageDraw.Draw(c)

    def poser(k, c):
        im.paste(c, ((k % 4) * T, (k // 4) * T))

    def texte(k, t, taille, coul=B, y=T // 2):
        c, d = case(k)
        d.text((T // 2, y), t, font=f(taille), fill=coul, anchor="mm")
        poser(k, c)
    texte(VIGIE, "VIGIE", 236)
    texte(NUMERO, "07", 400)
    c, d = case(EMBLEME)
    d.regular_polygon((256, 256, 220), 6, 30, outline=B, width=26)
    d.ellipse((120, 176, 392, 336), outline=B, width=26)
    d.ellipse((206, 206, 306, 306), fill=O)
    poser(EMBLEME, c)
    c, d = case(CHEVRONS)
    for k in range(3):
        y = 90 + 120 * k
        d.polygon([(70, y + 110), (256, y), (442, y + 110), (442, y + 170), (256, y + 60), (70, y + 170)], fill=O)
    poser(CHEVRONS, c)
    c, d = case(DANGER)
    d.polygon([(256, 60), (470, 430), (42, 430)], outline=O, fill=None, width=34)
    d.polygon([(256, 170), (288, 330), (224, 330)], fill=O)
    d.ellipse((232, 352, 280, 400), fill=O)
    poser(DANGER, c)
    c, d = case(RAYURES)
    for k in range(-3, 6):
        x = k * 128
        d.polygon([(x, 340), (x + 64, 340), (x + 236, 172), (x + 172, 172)], fill=O)
    d.rectangle((0, 0, T, 172), fill=(255, 255, 255, 0))
    d.rectangle((0, 340, T, T), fill=(255, 255, 255, 0))
    d.rectangle((0, 0, 12, T), fill=(255, 255, 255, 0))
    d.rectangle((T - 12, 0, T, T), fill=(255, 255, 255, 0))
    poser(RAYURES, c)
    c, d = case(NOTICE)
    for k, l in enumerate(("NE PAS OUVRIR", "SOUS TENSION", "VIGIE  ·  LOT 41")):
        d.text((40, 130 + k * 100), l, font=f(78), fill=B)
    d.rectangle((40, 100, 470, 112), fill=B)
    d.rectangle((40, 430, 470, 442), fill=B)
    poser(NOTICE, c)
    c, d = case(FLECHE)
    d.polygon([(60, 210), (300, 210), (300, 120), (460, 256), (300, 392), (300, 302), (60, 302)], fill=O)
    poser(FLECHE, c)
    c, d = case(CODE)
    x = 50
    for k, l in enumerate((9, 5, 14, 5, 5, 18, 7, 5, 11, 5, 16, 5, 9, 14, 5, 7, 18, 5, 9, 5, 12, 5)):
        if k % 2 == 0:
            d.rectangle((x, 130, x + l * 2, 330), fill=B)
        x += l * 2 + 2
    d.text((50, 350), "VG-41-07", font=f(90), fill=B)
    poser(CODE, c)
    texte(SANG, "O+", 300)
    c, d = case(GRADE)
    for k in range(3):
        d.rectangle((90, 130 + k * 100, 422, 180 + k * 100), fill=O)
    poser(GRADE, c)
    c, d = case(GRANDE)
    d.text((256, 200), "VIGIE", font=f(210), fill=B, anchor="mm")
    d.rectangle((40, 318, 472, 336), fill=O)
    d.text((256, 400), "ÉQUIPE 07", font=f(104), fill=B, anchor="mm")
    poser(GRANDE, c)
    _planche = os.path.join(tempfile.gettempdir(), "vigie_marques_%d.png" % os.getpid())
    im.save(_planche)
    return _planche


def noeuds(k, coul, couleur2, couleur3):
    """Peinture et marquages, puis (assombrissement, hauteur, vis) pour la matière."""
    import bpy

    def lire(nom):
        s = k.n("SeparateXYZ", k.n("Attribute", attribute_name=nom, sortie=1))
        return s, s.node.outputs[1], s.node.outputs[2]
    bx, by, bz = lire("gb")
    vx, vy, vz = lire("gv")
    fx, fy, fz = lire("gf")
    dx, dy, dz = lire("gd")
    px, py, _ = lire("gp")
    pose = k.math("GREATER_THAN", bz, 0.5)
    if couleur2 is not None:
        coul = k.melange(k.lisse(px, 0.0, 0.0008), coul, couleur2)
    coul = k.melange(k.lisse(py, 0.0, 0.0008), coul, couleur3)
    # Marquages.
    case = k.math("ROUND", k.math("SUBTRACT", dz, 1.0))
    dedans = k.math("MULTIPLY", k.math("MULTIPLY", k.math("GREATER_THAN", dx, 0.0), k.math("LESS_THAN", dx, 1.0)),
                    k.math("MULTIPLY", k.math("GREATER_THAN", dy, 0.0), k.math("LESS_THAN", dy, 1.0)))
    dedans = k.math("MULTIPLY", dedans, k.math("GREATER_THAN", dz, 0.5))
    u = k.math("DIVIDE", k.math("ADD", k.math("MODULO", case, 4.0), dx), 4.0)
    v = k.math("SUBTRACT", 1.0, k.math("DIVIDE", k.math("ADD", k.math("FLOOR", k.math("DIVIDE", case, 4.0)), k.math("SUBTRACT", 1.0, dy)), 4.0))
    im = bpy.data.images.load(planche(), check_existing=True)
    t = k.n("TexImage", k.n("CombineXYZ", u, v, 0.0), image=im, extension="CLIP")
    ecaille = k.lisse(k.bruit(60.0, 5.0, 0.7), 0.30, 0.40)
    coul = k.melange(k.math("MULTIPLY", k.math("MULTIPLY", t.node.outputs[1], dedans), k.math("MULTIPLY", ecaille, 0.9)), coul, t)
    # Rainures parallèles aux bords, lignes de panneaux.
    r1 = k.lisse(k.math("ABSOLUTE", bx), 0.0024, 0.0011)
    r2 = k.lisse(k.math("ABSOLUTE", by), 0.0024, 0.0011)
    rainure = k.math("MULTIPLY", k.math("MAXIMUM", r1, r2), pose)
    # Vis : tête bombée, gorge, empreinte.
    r = k.math("SQRT", k.math("ADD", k.math("MULTIPLY", vx, vx), k.math("MULTIPLY", vy, vy)))
    tete = k.math("MULTIPLY", k.lisse(r, 0.0052, 0.0044), pose)
    gorge = k.math("MULTIPLY", k.lisse(k.math("ABSOLUTE", k.math("SUBTRACT", r, 0.0062)), 0.0016, 0.0006), pose)
    trou = k.math("MULTIPLY", k.lisse(r, 0.0026, 0.0018), pose)
    # Fentes d'aération.
    nb = k.math("SUBTRACT", fz, 1.0)
    cadre = k.math("MULTIPLY", k.lisse(k.math("ABSOLUTE", fx), 1.0, 0.96), k.math("MULTIPLY", k.math("GREATER_THAN", fy, 0.0), k.math("LESS_THAN", fy, nb)))
    cadre = k.math("MULTIPLY", cadre, k.math("GREATER_THAN", fz, 0.5))
    fente = k.math("MULTIPLY", cadre, k.lisse(k.math("ABSOLUTE", k.math("SUBTRACT", k.math("FRACT", fy), 0.5)), 0.36, 0.24))
    creux = k.math("MAXIMUM", k.math("MAXIMUM", rainure, k.math("MULTIPLY", gorge, 0.8)), k.math("MAXIMUM", k.math("MULTIPLY", trou, 0.8), fente))
    rainure = k.math("MAXIMUM", rainure, k.math("MULTIPLY", tete, 0.0))
    hauteur = k.math("SUBTRACT", k.math("MULTIPLY", tete, 1.0), k.math("ADD", k.math("ADD", k.math("MULTIPLY", rainure, 1.6), gorge), k.math("ADD", k.math("MULTIPLY", trou, 1.2), k.math("MULTIPLY", fente, 3.0))))
    return coul, creux, hauteur, tete
