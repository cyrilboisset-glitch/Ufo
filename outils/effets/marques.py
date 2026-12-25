"""Images fixes des combats : brûlures, éclaboussures, impacts, semelles, flammes de canon.

  python marques.py <sortie>      (numpy et pillow)

Les planches de quatre images (2 × 2) donnent des variantes : le jeu en tire une au hasard.
"""
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter


def lisse(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def bruit(n, grain, graine, octaves=4):
    r = np.random.default_rng(graine)
    s, p, tot = np.zeros((n, n)), 1.0, 0.0
    for o in range(octaves):
        c = max(2, int(grain * 2 ** o))
        im = Image.fromarray(r.random((c + 3, c + 3)).astype(np.float32), "F")
        s += p * np.asarray(im.resize((n, n), Image.BICUBIC, box=(1, 1, c + 1, c + 1)))
        tot, p = tot + p, p * 0.5
    return s / tot


def polaire(n):
    y, x = (np.mgrid[0:n, 0:n] + 0.5) / n * 2 - 1
    return x, y, np.hypot(x, y), np.arctan2(y, x)


def rayons(a, nombre, graine, fin=6.0):
    """Somme de pics autour du cercle : longueur de chaque giclée, de 0 à 1."""
    r = np.random.default_rng(graine)
    s = np.zeros_like(a)
    for _ in range(nombre):
        d = np.angle(np.exp(1j * (a - r.uniform(-np.pi, np.pi))))
        s = np.maximum(s, r.uniform(0.3, 1.0) * np.exp(-(d * fin * r.uniform(1.0, 3.2)) ** 2))
    return s


def ecrire(chemin, rgb, alpha):
    a = np.clip(alpha, 0, 1)
    p = np.dstack([np.clip(rgb, 0, 1), a])
    Image.fromarray((p * 255 + 0.5).astype(np.uint8), "RGBA").save(chemin, "WEBP", quality=90, alpha_quality=92, method=5, exact=True)


def quatre(f):
    v = [f(i) for i in range(4)]
    rgb = np.concatenate([np.concatenate([v[0][0], v[1][0]], 1), np.concatenate([v[2][0], v[3][0]], 1)], 0)
    al = np.concatenate([np.concatenate([v[0][1], v[1][1]], 1), np.concatenate([v[2][1], v[3][1]], 1)], 0)
    return rgb, al


def gris(v):
    return np.repeat(v[..., None], 3, 2)


def brulure(d):
    n = 512
    x, y, r, a = polaire(n)
    b = bruit(n, 5, 1, 6)
    g = rayons(a + (b - 0.5) * 0.5, 34, 2, 5.0)
    coeur = 1 - lisse(0.18, 0.72, r + (b - 0.5) * 0.7)
    jets = (1 - lisse(0.12 + 0.55 * g, 0.45 + 0.62 * g, r + (b - 0.5) * 0.4)) * (0.2 + 0.9 * lisse(0.35, 0.7, bruit(n, 14, 4, 4)))
    al = np.maximum(coeur * 0.96, jets) * lisse(1.0, 0.86, r)
    cendre = lisse(0.5, 0.75, bruit(n, 9, 3, 5)) * (1 - lisse(0.1, 0.5, r))
    ecrire(f"{d}/fx_brulure_a.img", gris(0.018 + 0.05 * b + 0.10 * cendre) * np.array([1.0, 0.94, 0.88]), al)


def sang(d):
    n = 256

    def un(i):
        x, y, r, a = polaire(n)
        b = bruit(n, 5, 40 + i, 4)
        g = rayons(a + (b - 0.5) * 0.8, 9, 50 + i, 3.6)
        forme = 1 - lisse(0.22 + 0.30 * g, 0.27 + 0.33 * g, r + (b - 0.5) * 0.55)
        im = Image.new("L", (n * 2, n * 2), 0)
        dr = ImageDraw.Draw(im)
        rr = np.random.default_rng(60 + i)
        for _ in range(46):
            t, l = rr.uniform(0, 2 * np.pi), rr.uniform(0.35, 0.9)
            s = rr.uniform(1.5, 9) * (1.15 - l)
            cx, cy = n + np.cos(t) * l * n, n + np.sin(t) * l * n
            dr.line([(cx, cy), (cx + np.cos(t) * s * 3, cy + np.sin(t) * s * 3)], fill=255, width=max(1, int(s)))
            dr.ellipse([cx - s, cy - s, cx + s, cy + s], fill=255)
        gouttes = np.asarray(im.resize((n, n), Image.LANCZOS)) / 255.0
        al = np.maximum(forme, gouttes) * lisse(1.0, 0.93, r)
        epais = 1 - lisse(0.0, 0.5, r)
        return gris(0.62 + 0.38 * b - 0.25 * epais), al

    ecrire(f"{d}/fx_sang_a.img", *quatre(un))


def trou(d):
    """Impact de balle dans un mur : trou, éclat clair autour, fissures."""
    n = 128

    def hauteur(i):
        x, y, r, a = polaire(n)
        b = bruit(n, 5, 70 + i, 4)
        g = rayons(a, 7, 80 + i, 14.0)
        e = 0.40 + 0.22 * b + 0.12 * rayons(a, 5, 90 + i, 3.0)
        cuvette = 1 - lisse(e - 0.10, e, r)
        centre = 1 - lisse(0.10, 0.17, r + (b - 0.5) * 0.08)
        fente = (1 - lisse(0.02, 0.05, np.abs(np.sin(a * 2.5 + b * 3 + i)) * r)) * (1 - lisse(0.5, 0.95, r)) * (g > 0.2)
        return cuvette, centre, fente, b, r

    def un(i):
        cuvette, centre, fente, b, r = hauteur(i)
        ton = 0.62 + 0.3 * b
        ton = ton * (1 - centre) + 0.02 * centre
        ton = ton * (1 - fente * 0.8)
        suie = (1 - lisse(0.3, 0.98, r)) * 0.35
        al = np.clip(np.maximum(np.maximum(cuvette, fente * 0.8), suie), 0, 1)
        ton = np.where(cuvette > suie, ton, 0.08)
        return gris(ton), al

    def relief(i):
        cuvette, centre, fente, b, r = hauteur(i)
        h = -(cuvette * (0.5 + 0.3 * b) + centre * 1.2 + fente * 0.4) * 7
        gy, gx = np.gradient(h)
        nn = np.dstack([-gx, gy, np.ones_like(h)])
        nn /= np.linalg.norm(nn, axis=2, keepdims=True)
        return nn * 0.5 + 0.5, np.clip(np.maximum(cuvette, fente), 0, 1)

    ecrire(f"{d}/fx_trou_a.img", *quatre(un))
    rgb, al = quatre(relief)
    ecrire(f"{d}/fx_trou_n.img", rgb, al)


def semelle(d):
    n = 256
    im = Image.new("L", (n, n), 0)
    dr = ImageDraw.Draw(im)
    e = n / 100
    dr.ellipse([33 * e, 6 * e, 68 * e, 56 * e], fill=255)
    dr.polygon([(36 * e, 36 * e), (66 * e, 36 * e), (62 * e, 66 * e), (39 * e, 66 * e)], fill=235)
    dr.ellipse([36 * e, 62 * e, 65 * e, 95 * e], fill=255)
    for k in range(9): # crans
        y = (11 + k * 9.6) * e
        if 55 < 11 + k * 9.6 < 68:
            continue
        dr.line([(30 * e, y + 3 * e), (50 * e, y - 1.5 * e), (71 * e, y + 3 * e)], fill=60, width=int(2.6 * e))
    a = np.asarray(im.filter(ImageFilter.GaussianBlur(1.6))) / 255.0
    a = a * (0.65 + 0.5 * bruit(n, 8, 120, 3))
    ecrire(f"{d}/fx_pas_a.img", gris(np.full((n, n), 0.5)), a)


def bouche(d):
    """Flamme de canon vue de côté : elle sort par la gauche."""
    n = 256

    def un(i):
        y, x = (np.mgrid[0:n, 0:n] + 0.5) / n
        y = y * 2 - 1
        b = bruit(n, 4, 130 + i, 5)
        c = bruit(n, 10, 140 + i, 4)
        long = [0.92, 0.80, 0.70, 0.98][i]
        t = x / long
        large = 0.05 + 0.33 * np.sin(np.clip(t, 0, 1) * np.pi) ** 0.8 * (1 - 0.45 * t)
        q = np.abs(y + (b - 0.5) * 0.55 * t) / np.maximum(large, 1e-3)
        corps = (1 - lisse(0.35, 1.0, q + (c - 0.5) * 0.9 * (0.3 + t))) * (1 - lisse(0.55, 1.0, t + (c - 0.5) * 0.4))
        # Deux petites langues de côté, au niveau du frein de bouche.
        for s in (-1, 1):
            dd = np.abs(y - s * (0.15 + 1.5 * x)) / 0.13
            corps = np.maximum(corps, (1 - lisse(0.2, 1.0, dd + (c - 0.5) * 0.6)) * (1 - lisse(0.14, 0.36, x)) * 0.8)
        coeur = np.exp(-(q * 1.5) ** 2) * (1 - lisse(0.1, 0.75, t))
        al = np.clip(corps * lisse(0.0, 0.03, x), 0, 1)
        return np.dstack([np.ones_like(al), 0.45 + 0.55 * coeur, 0.12 + 0.75 * coeur]), al

    ecrire(f"{d}/fx_bouche_a.img", *quatre(un))


def etoile(d):
    n = 128

    def un(i):
        x, y, r, a = polaire(n)
        g = rayons(a, 9, 150 + i, 8.0)
        b = bruit(n, 5, 160 + i, 4)
        e = np.clip(1 - r / (0.30 + 0.66 * g), 0, 1) ** 1.3 * (0.7 + 0.6 * b)
        c = np.exp(-(r / 0.24) ** 2)
        al = np.clip(e * 1.5 + c, 0, 1) * lisse(1.0, 0.85, r)
        return np.dstack([np.ones_like(al), 0.5 + 0.5 * c, 0.16 + 0.8 * c]), al

    ecrire(f"{d}/fx_etoile_a.img", *quatre(un))


def trait(d):
    """Traînée d'un projectile : tête à droite, queue effilée à gauche."""
    h, w = 64, 256
    y, x = np.mgrid[0:h, 0:w]
    x, y = (x + 0.5) / w, (y + 0.5) / h * 2 - 1
    large = 0.10 + 0.72 * x ** 2.2
    a = np.exp(-(y / large) ** 2 * 2.2) * x ** 1.6 * lisse(1.0, 0.93, x)
    coeur = np.exp(-(y / (large * 0.36)) ** 2) * x ** 1.2 * lisse(1.0, 0.94, x)
    a = np.clip(a * 0.75 + coeur, 0, 1)
    ecrire(f"{d}/fx_trait_a.img", gris(coeur), a)


if __name__ == "__main__":
    for f in (brulure, sang, trou, semelle, bouche, etoile, trait):
        f(sys.argv[1])
