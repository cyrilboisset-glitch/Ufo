#!/usr/bin/env python3
"""Calcule les textures du jeu (couleur, relief, rugosité), toutes raccordables.

Usage : python3 outils/matieres.py textures [noms...]
Sortie : <nom>_a.img (couleur ; hauteur ou découpe dans l'alpha), <nom>_n.img
(relief), <nom>_o.img (R = occlusion, V = rugosité, B = métal). Ce sont des
fichiers WebP : l'extension .img évite l'import de Godot, le jeu les lit tels quels.
"""
import math
import sys

import numpy as np
from PIL import Image, ImageDraw

from banques import TEXTURES as PHOTOS  # textures photographiées : ne pas les écraser

N = 512
_Y, _X = np.mgrid[0:N, 0:N].astype(np.float32) / N


# --- Bruits périodiques ----------------------------------------------------------

def bruit(graine, pente=1.8, fmin=1.0, fmax=None, ex=1.0, ey=1.0):
    """Bruit fractal raccordable (synthèse de Fourier), entre 0 et 1."""
    rng = np.random.default_rng(graine)
    fx = np.fft.fftfreq(N) * N * ex
    fy = np.fft.fftfreq(N) * N * ey
    f = np.sqrt(fx[None, :] ** 2 + fy[:, None] ** 2)
    amp = np.where(f >= fmin, 1.0 / np.maximum(f, 1e-6) ** pente, 0.0)
    if fmax:
        amp *= np.exp(-(f / fmax) ** 2)
    spectre = amp * np.exp(2j * np.pi * rng.random((N, N)))
    champ = np.real(np.fft.ifft2(spectre)).astype(np.float32)
    champ -= champ.min()
    return champ / max(champ.max(), 1e-9)


def voronoi(graine, nombre, dx=0.0, dy=0.0):
    """Distances aux deux germes les plus proches (tore) et numéro de cellule."""
    rng = np.random.default_rng(graine)
    pts = rng.random((nombre, 2)).astype(np.float32)
    x = (_X + dx) % 1.0
    y = (_Y + dy) % 1.0
    d1 = np.full((N, N), 9.0, np.float32)
    d2 = np.full((N, N), 9.0, np.float32)
    ident = np.zeros((N, N), np.int32)
    for i, (px, py) in enumerate(pts):
        ax = np.abs(x - px)
        ay = np.abs(y - py)
        d = np.hypot(np.minimum(ax, 1 - ax), np.minimum(ay, 1 - ay))
        proche = d < d1
        d2 = np.where(proche, d1, np.minimum(d2, d))
        ident = np.where(proche, i, ident)
        d1 = np.where(proche, d, d1)
    return d1, d2, ident


def flou(h, rayon):
    fx = np.fft.fftfreq(N) * N
    f2 = fx[None, :] ** 2 + fx[:, None] ** 2
    noyau = np.exp(-2 * (np.pi * rayon / N) ** 2 * f2)
    return np.real(np.fft.ifft2(np.fft.fft2(h) * noyau)).astype(np.float32)


def lisse(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def aleas(graine, ident, a=0.0, b=1.0):
    rng = np.random.default_rng(graine)
    return (a + (b - a) * rng.random(int(ident.max()) + 1).astype(np.float32))[ident]


def melange(c1, c2, t):
    c1 = np.asarray(c1, np.float32)
    c2 = np.asarray(c2, np.float32)
    if c1.ndim == 1:
        c1 = np.broadcast_to(c1, (N, N, 3))
    return c1 + (c2 - c1) * t[..., None]


# --- Enregistrement ---------------------------------------------------------------

def enregistrer(dossier, nom, couleur, hauteur, rugosite, metal=0.0, relief=6.0, creux=1.0, alpha=None):
    if nom in PHOTOS:
        return
    hauteur = hauteur.astype(np.float32)
    dx = (np.roll(hauteur, -1, 1) - np.roll(hauteur, 1, 1)) * 0.5 * relief * N / 512.0
    dy = (np.roll(hauteur, -1, 0) - np.roll(hauteur, 1, 0)) * 0.5 * relief * N / 512.0
    n = np.dstack([-dx, dy, np.full_like(dx, 1.0)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    cavite = np.clip(1.0 + (hauteur - flou(hauteur, 6)) * 2.5 * creux, 0.35, 1.0)
    couleur = np.clip(couleur * (0.75 + 0.25 * cavite[..., None]), 0, 1)
    h = alpha if alpha is not None else np.clip(hauteur, 0, 1)
    _ecrire(f"{dossier}/{nom}_a.img", np.dstack([couleur, h]), "RGBA", 86)
    _ecrire(f"{dossier}/{nom}_n.img", n * 0.5 + 0.5, "RGB", 90)
    m = np.full_like(hauteur, metal) if np.isscalar(metal) else metal
    _ecrire(f"{dossier}/{nom}_o.img", np.dstack([cavite, np.clip(rugosite * np.ones_like(hauteur), 0, 1), m]), "RGB", 80)


def _ecrire(chemin, tableau, mode, qualite):
    Image.fromarray((np.clip(tableau, 0, 1) * 255 + 0.5).astype(np.uint8), mode).save(
        chemin, "WEBP", quality=qualite, method=5, exact=True)


def brins(graine, nombre, longueur, epaisseur, teintes, angle=None, ecart=math.pi):
    """Dessine des brins (herbe, paille) raccordables. Renvoie couleur, hauteur."""
    rng = np.random.default_rng(graine)
    s = 2
    img = Image.new("RGB", (N * s, N * s), (0, 0, 0))
    haut = Image.new("L", (N * s, N * s), 0)
    d, dh = ImageDraw.Draw(img), ImageDraw.Draw(haut)
    for i in range(nombre):
        x, y = rng.random() * N * s, rng.random() * N * s
        a = rng.random() * math.tau if angle is None else angle + (rng.random() - 0.5) * ecart
        L = longueur * s * (0.5 + rng.random())
        ex, ey = math.cos(a) * L, math.sin(a) * L
        t = teintes[rng.integers(len(teintes))]
        niveau = int(70 + 185 * i / nombre)
        for ox in (-N * s, 0, N * s):
            for oy in (-N * s, 0, N * s):
                if -L <= x + ox <= N * s + L and -L <= y + oy <= N * s + L:
                    d.line([(x + ox, y + oy), (x + ox + ex, y + oy + ey)], fill=t, width=epaisseur * s)
                    dh.line([(x + ox, y + oy), (x + ox + ex, y + oy + ey)], fill=niveau, width=epaisseur * s)
    img = np.asarray(img.resize((N, N), Image.LANCZOS), np.float32) / 255
    haut = np.asarray(haut.resize((N, N), Image.LANCZOS), np.float32) / 255
    return img, haut


# --- Sols -------------------------------------------------------------------------

def herbe(d):
    sol = melange((0.09, 0.075, 0.045), (0.17, 0.14, 0.08), bruit(1, 1.6))
    teintes = [(62, 88, 36), (84, 108, 44), (48, 72, 30), (110, 112, 56), (70, 96, 50)]
    vert, h = brins(2, 5200, 13, 2, teintes)
    touffes = lisse(0.3, 0.65, bruit(3, 2.0, 3))
    masque = lisse(0.05, 0.3, h) * (0.35 + 0.65 * touffes)
    couleur = melange(sol, vert, masque)
    hauteur = bruit(4, 2.2) * 0.45 + h * 0.55 * (0.4 + 0.6 * touffes)
    enregistrer(d, "herbe", couleur, hauteur, 0.92, relief=5)


def terre(d):
    c = melange((0.14, 0.10, 0.065), (0.29, 0.22, 0.14), bruit(11, 1.5))
    d1, d2, i = voronoi(12, 500)
    cailloux = lisse(0.016, 0.004, d1) * (aleas(13, i) > 0.55)
    c = melange(c, (0.36, 0.33, 0.29), cailloux)
    h = bruit(14, 2.0) * 0.6 + cailloux * 0.35 + bruit(15, 0.8, 30) * 0.08
    enregistrer(d, "terre", c, h, 0.85, relief=7)


def neige(d):
    base = bruit(21, 2.0, 4)
    grain = bruit(22, 0.4, 60)
    c = melange((0.80, 0.85, 0.92), (0.90, 0.92, 0.96), lisse(0.2, 0.8, base))
    c = c + (grain[..., None] - 0.5) * 0.05
    h = base * 0.8 + grain * 0.06 + bruit(23, 2.0, 8) * 0.14
    r = 0.62 - lisse(0.78, 0.9, grain) * 0.35
    enregistrer(d, "neige", c, h, r, relief=4, creux=0.4)


def sable(d):
    w = bruit(31, 2.0) * 3.5 + bruit(32, 1.7, 5) * 1.4
    vagues = 0.5 + 0.5 * np.sin((_X * 3 + _Y * 9 + w) * math.tau)
    vagues = vagues ** 1.6
    grain = bruit(33, 0.3, 80)
    vagues = vagues * lisse(0.3, 0.7, bruit(36, 2.0, 2))
    c = melange((0.63, 0.46, 0.28), (0.78, 0.61, 0.39), np.clip(vagues * 0.35 + bruit(34, 1.6) * 0.75, 0, 1))
    c = c + (grain[..., None] - 0.5) * 0.12
    enregistrer(d, "sable", c, vagues * 0.3 + grain * 0.1 + bruit(35, 2.2) * 0.35, 0.9, relief=6, creux=0.5)


def asphalte(d):
    d1, d2, i = voronoi(41, 1600)
    gravier = aleas(42, i, 0.0, 1.0)
    c = melange((0.075, 0.08, 0.09), (0.21, 0.215, 0.23), lisse(0.55, 1.0, gravier) * lisse(0.012, 0.003, d1))
    c = c * (0.82 + 0.36 * bruit(43, 1.8))[..., None]
    wx, wy = (bruit(44, 1.7, 3) - 0.5) * 0.16, (bruit(45, 1.7, 3) - 0.5) * 0.16
    a1, a2, _ = voronoi(46, 9, wx, wy)
    fente = lisse(0.006, 0.0, a2 - a1) * lisse(0.45, 0.62, bruit(47, 2.0, 2))
    c = melange(c, (0.02, 0.02, 0.025), fente)
    h = 0.55 + gravier * lisse(0.012, 0.0, d1) * 0.2 - fente * 0.45 + bruit(48, 2.0) * 0.15
    enregistrer(d, "asphalte", c, h, 0.62 - fente * 0.1, relief=6)


def plancher(d):
    nb = 8
    rang = np.floor(_X * nb).astype(np.int32)
    rng = np.random.default_rng(51)
    decal = rng.random(nb).astype(np.float32)[rang]
    bout = np.floor((_Y + decal) * 2).astype(np.int32) % 2
    ident = rang * 2 + bout
    fil = bruit(52, 1.3, 2, ex=1.0, ey=14.0)
    veines = 0.5 + 0.5 * np.sin((_X * nb * 2.2 + bruit(53, 2.0, 2, ey=5.0) * 3.5 + aleas(54, ident) * 5) * math.tau)
    c = melange((0.19, 0.11, 0.055), (0.42, 0.27, 0.14), np.clip(aleas(55, ident) * 0.55 + fil * 0.35 + veines * 0.18, 0, 1))
    bord = np.abs((_X * nb) % 1.0 - 0.5)
    joint = lisse(0.455, 0.49, bord)
    joint = np.maximum(joint, lisse(0.488, 0.497, np.abs(((_Y + decal) * 2) % 1.0 - 0.5)))
    c = melange(c, (0.035, 0.022, 0.012), joint * 0.92)
    h = 0.7 - joint * 0.55 + fil * 0.12 + veines * 0.04
    enregistrer(d, "plancher", c, h, 0.42 + fil * 0.25, relief=5)


def tole(d):
    u, v = (_X * 2) % 1.0, (_Y * 2) % 1.0
    bord = np.maximum(np.abs(u - 0.5), np.abs(v - 0.5))
    joint = lisse(0.475, 0.495, bord)
    # Relief antidérapant : petites barres croisées.
    k = 8
    iu, iv = np.floor(u * k).astype(np.int32), np.floor(v * k).astype(np.int32)
    fu, fv = (u * k) % 1.0 - 0.5, (v * k) % 1.0 - 0.5
    s = np.where((iu + iv) % 2 == 0, 1.0, -1.0)
    a, b = (fu + fv * s) * 0.707, (fu - fv * s) * 0.707
    barre = lisse(0.34, 0.24, np.abs(a)) * lisse(0.12, 0.05, np.abs(b)) * (bord < 0.4)
    rivet = lisse(0.028, 0.016, np.hypot(np.abs(u - 0.5) - 0.435, np.abs(v - 0.5) - 0.435))
    raye = bruit(61, 1.0, 4, ex=12.0, ey=1.0)
    usure = lisse(0.55, 0.8, bruit(62, 2.0, 2))
    c = melange((0.20, 0.23, 0.27), (0.34, 0.37, 0.42), np.clip(barre * 0.7 + usure * 0.4 + raye * 0.25, 0, 1))
    c = melange(c, (0.04, 0.045, 0.055), joint)
    c = melange(c, (0.55, 0.57, 0.6), rivet * 0.6)
    h = 0.55 + barre * 0.25 + rivet * 0.3 - joint * 0.5 + raye * 0.03
    enregistrer(d, "tole", c, h, 0.48 - usure * 0.18 + raye * 0.15, 0.65, relief=7)


def organique(d):
    wx, wy = (bruit(71, 1.8, 2) - 0.5) * 0.12, (bruit(72, 1.8, 2) - 0.5) * 0.12
    d1, d2, i = voronoi(73, 34, wx, wy)
    bosse = np.sqrt(np.clip((d2 - d1) * 9, 0, 1))
    veine = lisse(0.02, 0.002, d2 - d1)
    a1, a2, _ = voronoi(74, 140, wx * 0.6, wy * 0.6)
    fines = lisse(0.01, 0.001, a2 - a1) * (1 - veine)
    c = melange((0.13, 0.035, 0.10), (0.34, 0.11, 0.30), np.clip(bruit(75, 1.6) * 0.6 + bosse * 0.45, 0, 1))
    c = melange(c, (0.52, 0.20, 0.62), veine * 0.85)
    c = melange(c, (0.40, 0.08, 0.22), fines * 0.6)
    h = bosse * 0.6 + veine * 0.28 + fines * 0.1 + bruit(76, 1.4, 20) * 0.08
    enregistrer(d, "organique", c, h, 0.22 + bruit(77, 1.5) * 0.2, relief=8, creux=0.8)


def glace(d):
    wx, wy = (bruit(81, 1.6, 3) - 0.5) * 0.05, (bruit(82, 1.6, 3) - 0.5) * 0.05
    d1, d2, i = voronoi(83, 16, wx, wy)
    fente = lisse(0.007, 0.0, d2 - d1)
    fond = bruit(84, 2.1, 2)
    c = melange((0.20, 0.38, 0.52), (0.62, 0.80, 0.90), np.clip(fond * 0.8 + aleas(85, i, -0.15, 0.2), 0, 1))
    b1, _, bi = voronoi(86, 260)
    bulle = lisse(0.006, 0.002, b1) * (aleas(87, bi) > 0.6)
    c = melange(c, (0.85, 0.94, 1.0), np.clip(fente * 0.8 + bulle * 0.7, 0, 1))
    h = 0.6 + aleas(88, i, -0.06, 0.06) - fente * 0.15 + fond * 0.12
    enregistrer(d, "glace", c, h, 0.07 + lisse(0.6, 0.9, bruit(89, 2.0)) * 0.35 + fente * 0.3, relief=3, creux=0.3)


def beton(d):
    c = melange((0.25, 0.26, 0.27), (0.45, 0.45, 0.46), np.clip(bruit(91, 1.7) * 0.75 + bruit(92, 0.6, 40) * 0.3, 0, 1))
    taches = lisse(0.55, 0.8, bruit(93, 2.0, 2))
    c = melange(c, (0.17, 0.16, 0.14), taches * 0.55)
    d1, _, i = voronoi(94, 380)
    trou = lisse(0.007, 0.002, d1) * (aleas(95, i) > 0.7)
    u, v = (_X * 2) % 1.0, (_Y * 2) % 1.0
    joint = lisse(0.488, 0.498, np.maximum(np.abs(u - 0.5), np.abs(v - 0.5)))
    c = melange(c, (0.08, 0.08, 0.085), np.clip(joint * 0.9 + trou, 0, 1))
    h = 0.6 + bruit(96, 1.8) * 0.18 - joint * 0.45 - trou * 0.3
    enregistrer(d, "beton", c, h, 0.78 - taches * 0.2, relief=5)


# --- Murs et objets -----------------------------------------------------------------

def _appareillage(graine, rangs, colonnes, joint, decalage=0.5):
    """Maçonnerie : masque des joints, numéro de pierre et position dans la pierre."""
    wx = (bruit(graine, 1.8, 4) - 0.5) * 0.012
    wy = (bruit(graine + 1, 1.8, 4) - 0.5) * 0.012
    y = (_Y + wy) % 1.0
    r = np.floor(y * rangs).astype(np.int32)
    x = (_X + wx + (r % 2) * decalage / colonnes) % 1.0
    k = np.floor(x * colonnes).astype(np.int32)
    ex = np.minimum((x * colonnes) % 1.0, 1 - (x * colonnes) % 1.0) / colonnes
    ey = np.minimum((y * rangs) % 1.0, 1 - (y * rangs) % 1.0) / rangs
    e = np.minimum(ex, ey)
    return lisse(joint, joint * 0.35, e), r * colonnes + k, lisse(joint, joint * 3.5, e)


def brique(d):
    j, i, arrondi = _appareillage(101, 12, 4, 0.008)
    teinte = aleas(102, i)
    c = melange((0.30, 0.11, 0.075), (0.56, 0.27, 0.17), np.clip(teinte * 0.8 + bruit(103, 1.4) * 0.35, 0, 1))
    c = melange(c, (0.20, 0.09, 0.08), (aleas(104, i) > 0.85).astype(np.float32) * 0.7)
    c = melange(c, (0.52, 0.49, 0.44), j)
    h = 0.35 + arrondi * 0.35 + aleas(105, i, -0.05, 0.08) * (1 - j) + bruit(106, 1.2, 10) * 0.14 - j * 0.1
    enregistrer(d, "brique", c, h, 0.82, relief=7)


def gres(d):
    j, i, arrondi = _appareillage(111, 6, 3, 0.007)
    strates = bruit(112, 1.5, 2, ex=1.0, ey=5.0)
    c = melange((0.55, 0.37, 0.21), (0.80, 0.62, 0.40), np.clip(aleas(113, i) * 0.45 + strates * 0.6, 0, 1))
    c = melange(c, (0.38, 0.27, 0.17), j)
    h = 0.3 + arrondi * 0.4 + strates * 0.18 + bruit(114, 1.4, 16) * 0.14
    enregistrer(d, "gres", c, h, 0.9, relief=7)


def bois(d):
    fil = bruit(121, 1.3, 2, ex=12.0, ey=1.0)
    cernes = 0.5 + 0.5 * np.sin((_X * 14 + bruit(122, 2.0, 2, ex=4.0) * 5.0) * math.tau)
    noeud1, _, ni = voronoi(123, 5)
    noeud = lisse(0.022, 0.006, noeud1) * (aleas(124, ni) > 0.6)
    c = melange((0.20, 0.12, 0.06), (0.47, 0.32, 0.17), np.clip(fil * 0.6 + cernes * 0.35, 0, 1))
    c = melange(c, (0.11, 0.065, 0.03), noeud * 0.8)
    enregistrer(d, "bois", c, 0.5 + fil * 0.25 + cernes * 0.1 - noeud * 0.2, 0.62 + fil * 0.15, relief=5)


def ecorce(d):
    wx = (bruit(131, 1.8, 2) - 0.5) * 0.1
    d1, d2, i = voronoi(132, 90, wx, 0.0)
    cretes = bruit(133, 1.5, 3, ex=5.0, ey=1.0)
    sillon = lisse(0.45, 0.25, cretes)
    c = melange((0.07, 0.048, 0.033), (0.28, 0.20, 0.13), np.clip(cretes * 0.9 + bruit(134, 0.8, 30) * 0.25, 0, 1))
    enregistrer(d, "ecorce", c, cretes * 0.75 + bruit(135, 1.2, 12) * 0.2 - sillon * 0.1, 0.92, relief=10)


def roche(d):
    wx, wy = (bruit(141, 1.7, 2) - 0.5) * 0.2, (bruit(142, 1.7, 2) - 0.5) * 0.2
    d1, d2, i = voronoi(143, 26, wx, wy)
    facette = aleas(144, i)
    fente = lisse(0.012, 0.001, d2 - d1)
    grain = bruit(145, 1.1, 10)
    c = melange((0.21, 0.215, 0.23), (0.47, 0.46, 0.45), np.clip(bruit(146, 1.6) * 0.65 + facette * 0.35, 0, 1))
    c = c + (grain[..., None] - 0.5) * 0.14
    c = melange(c, (0.10, 0.10, 0.11), fente * 0.8)
    h = facette * 0.25 + bruit(147, 1.9, 3) * 0.55 + grain * 0.14 - fente * 0.2
    enregistrer(d, "roche", c, h, 0.86, relief=9)


def metal(d):
    """Métal peint clair : la couleur est donnée par la matière du jeu."""
    u, v = (_X * 2) % 1.0, (_Y * 2) % 1.0
    bord = np.maximum(np.abs(u - 0.5), np.abs(v - 0.5))
    joint = lisse(0.485, 0.497, bord)
    rivet = lisse(0.018, 0.01, np.hypot(np.abs(u - 0.5) - 0.445, np.abs(v - 0.5) - 0.445))
    taches = lisse(0.66, 0.78, bruit(151, 1.5, 3))
    coulures = lisse(0.55, 0.85, bruit(152, 1.6, 2, ex=8.0, ey=1.0)) * lisse(0.4, 0.7, bruit(153, 2.0, 2))
    raye = bruit(154, 0.9, 6, ex=1.0, ey=10.0)
    c = melange((0.70, 0.71, 0.73), (0.86, 0.87, 0.88), bruit(155, 1.8))
    c = melange(c, (0.36, 0.23, 0.14), taches * 0.8)
    c = melange(c, (0.42, 0.36, 0.30), coulures * 0.35)
    c = melange(c, (0.18, 0.18, 0.19), joint * 0.85)
    h = 0.6 + rivet * 0.3 - joint * 0.4 - taches * 0.05 + raye * 0.02
    enregistrer(d, "metal", c, h, 0.38 + taches * 0.4 + raye * 0.12, 0.55, relief=6)


def rouille(d):
    base = bruit(161, 1.5)
    c = melange((0.16, 0.07, 0.035), (0.50, 0.26, 0.11), np.clip(base * 0.8 + bruit(162, 0.8, 25) * 0.35, 0, 1))
    peinture = lisse(0.56, 0.62, bruit(163, 1.8, 3))
    c = melange(c, (0.25, 0.27, 0.28), peinture)
    h = base * 0.3 + bruit(164, 1.0, 20) * 0.2 + peinture * 0.2
    enregistrer(d, "rouille", c, h, 0.8 - peinture * 0.35, 0.35, relief=6)


def tissu(d):
    k = 64
    trame = (0.5 + 0.5 * np.sin(_X * k * math.tau)) * (0.5 + 0.5 * np.sin(_Y * k * math.tau))
    plis = bruit(171, 2.3, 2)
    c = melange((0.66, 0.66, 0.64), (0.88, 0.87, 0.84), np.clip(bruit(172, 1.4) * 0.7 + trame * 0.3, 0, 1))
    enregistrer(d, "tissu", c, plis * 0.8 + trame * 0.05, 0.95, relief=8, creux=0.3)


def blindage(d):
    j, i, arrondi = _appareillage(181, 3, 2, 0.006)
    c = melange((0.55, 0.58, 0.64), (0.72, 0.75, 0.80), np.clip(aleas(182, i) * 0.5 + bruit(183, 1.8) * 0.6, 0, 1))
    raye = bruit(184, 0.9, 6, ex=9.0, ey=1.0)
    c = melange(c, (0.15, 0.16, 0.18), j)
    rivet = np.zeros_like(j)
    for cx in (0.04, 0.46, 0.54, 0.96):
        for cy in (0.035, 0.298, 0.368, 0.63, 0.70, 0.965):
            rivet = np.maximum(rivet, lisse(0.011, 0.006, np.hypot(_X - cx, _Y - cy)))
    h = 0.35 + arrondi * 0.35 + rivet * 0.25 + raye * 0.02
    enregistrer(d, "blindage", c, h, 0.34 + raye * 0.2, 0.7, relief=7)


def camo(d):
    """Camouflage en niveaux de gris, à teinter par la couleur de l'uniforme."""
    k = 96
    trame = (0.5 + 0.5 * np.sin(_X * k * math.tau)) * (0.5 + 0.5 * np.sin(_Y * k * math.tau))
    c = np.full((N, N, 3), 0.80, np.float32)
    for graine, ton, seuil in ((191, (0.56, 0.55, 0.50), 0.56), (192, (1.0, 0.98, 0.88), 0.62), (193, (0.36, 0.36, 0.34), 0.66)):
        tache = lisse(seuil, seuil + 0.015, bruit(graine, 2.1, 2, 26))
        c = melange(c, ton, tache)
    c *= (0.93 + 0.07 * trame + 0.06 * (bruit(194, 0.8, 30) - 0.5))[..., None]
    enregistrer(d, "camo", c, bruit(195, 2.3, 2) * 0.8 + trame * 0.05, 0.95, relief=7, creux=0.25)


def armure(d):
    """Peinture d'armure claire, rayée et éraflée, à teinter."""
    j, i, arrondi = _appareillage(196, 2, 2, 0.004)
    c = melange((0.80, 0.81, 0.84), (0.93, 0.94, 0.96), bruit(197, 1.8))
    raye = np.maximum(lisse(0.72, 0.80, bruit(198, 0.9, 8, ex=10.0, ey=1.0)),
                      lisse(0.74, 0.82, bruit(199, 0.9, 8, ex=1.0, ey=10.0)))
    eclat = lisse(0.77, 0.79, bruit(200, 1.5, 6))
    c = melange(c, (1.0, 1.0, 1.0), raye * 0.7)
    c = melange(c, (0.45, 0.45, 0.48), eclat)
    c = melange(c, (0.40, 0.41, 0.44), j * 0.8)
    h = 0.55 - j * 0.3 - eclat * 0.08 - raye * 0.04
    enregistrer(d, "armure", c, h, 0.42 + eclat * 0.3 - raye * 0.12, 0.55, relief=5, creux=0.3)


# --- Feuillages découpés ----------------------------------------------------------

def _carte_vegetale(d, nom, dessin):
    s = 2
    img = Image.new("RGBA", (N * s, N * s), (0, 0, 0, 0))
    dessin(ImageDraw.Draw(img), N * s)
    a = np.asarray(img.resize((N, N), Image.LANCZOS), np.float32) / 255
    couleur, alpha = a[..., :3], a[..., 3]
    # La couleur est étalée sous les zones transparentes pour éviter les liserés.
    moy = (couleur * alpha[..., None]).sum((0, 1)) / max(alpha.sum(), 1)
    couleur = np.where(alpha[..., None] > 0.1, couleur, moy)
    enregistrer(d, nom, couleur, flou(alpha, 3) * 0.6, 0.85, relief=3, creux=0.0, alpha=alpha)


def branche_sapin(d):
    """Rameau de sapin vu de dessus : la tige part du bas de l'image."""
    rng = np.random.default_rng(191)

    def dessin(dr, T):
        def aiguilles(x0, y0, x1, y1, larg, n):
            for i in range(n):
                t = i / n
                x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
                base = math.atan2(y1 - y0, x1 - x0)
                for cote in (-1, 1):
                    a = base + cote * (0.75 + rng.random() * 0.45)
                    L = larg * (1.0 - t * 0.6) * (0.7 + rng.random() * 0.6)
                    v = rng.integers(0, 30)
                    dr.line([(x, y), (x + math.cos(a) * L, y + math.sin(a) * L)],
                            fill=(20 + v // 2, 52 + v, 34 + v // 2, 255), width=max(2, T // 220))
        dr.line([(T * 0.5, T * 0.99), (T * 0.5, T * 0.03)], fill=(48, 34, 22, 255), width=T // 70)
        for k in range(7):
            y = T * (0.86 - k * 0.115)
            L = T * (0.46 - k * 0.048)
            for cote in (-1, 1):
                x1 = T * 0.5 + cote * L
                y1 = y - L * (0.38 + rng.random() * 0.2)
                dr.line([(T * 0.5, y), (x1, y1)], fill=(52, 38, 24, 255), width=T // 150)
                aiguilles(T * 0.5, y, x1, y1, T * 0.085, 30)
        aiguilles(T * 0.5, T * 0.6, T * 0.5, T * 0.02, T * 0.09, 40)

    _carte_vegetale(d, "branche_sapin", dessin)


def feuilles(d):
    rng = np.random.default_rng(201)

    def dessin(dr, T):
        for i in range(620):
            r = math.sqrt(rng.random()) * T * 0.45
            a = rng.random() * math.tau
            x, y = T / 2 + math.cos(a) * r, T / 2 + math.sin(a) * r
            L = T * 0.042 * (0.7 + rng.random() * 0.6)
            o = rng.random() * math.tau
            pts = []
            for k in range(10):
                t = k / 10 * math.tau
                px, py = math.cos(t) * L, math.sin(t) * L * 0.48
                pts.append((x + px * math.cos(o) - py * math.sin(o), y + px * math.sin(o) + py * math.cos(o)))
            v = rng.integers(0, 40)
            dr.polygon(pts, fill=(34 + v, 66 + v + int(rng.integers(0, 18)), 28 + v // 2, 255))
            dr.line([(x - math.cos(o) * L, y - math.sin(o) * L), (x + math.cos(o) * L, y + math.sin(o) * L)],
                    fill=(88 + v, 112 + v, 56, 255), width=max(1, T // 500))

    _carte_vegetale(d, "feuilles", dessin)


def palme(d):
    rng = np.random.default_rng(211)

    def dessin(dr, T):
        dr.line([(T * 0.5, T), (T * 0.5, T * 0.05)], fill=(110, 92, 44, 255), width=T // 60)
        for i in range(34):
            t = i / 34
            y = T * (0.95 - t * 0.9)
            L = T * 0.46 * math.sin(math.pi * (0.12 + t * 0.85))
            for cote in (-1, 1):
                v = rng.integers(0, 30)
                bout = (T * 0.5 + cote * L, y - L * 0.55)
                dr.polygon([(T * 0.5, y), (T * 0.5 + cote * L * 0.55, y - L * 0.36), bout,
                            (T * 0.5, y - T * 0.02)], fill=(74 + v, 106 + v, 40, 255))

    _carte_vegetale(d, "palme", dessin)


def particules(d):
    """Images des effets : bouffée de fumée ou de feu, éclair de bouche, choc."""
    r = np.hypot(_X - 0.5, _Y - 0.5) * 2.0
    n = bruit(241, 2.0, 2) * 0.7 + bruit(242, 1.4, 8) * 0.3
    alpha = lisse(0.0, 0.75, 1.0 - r - (n - 0.5) * 1.1) * lisse(1.0, 0.8, r)
    ombre = np.clip(1.05 - _Y * 0.35 + (bruit(243, 1.8, 3) - 0.5) * 0.5, 0, 1)
    _petite(f"{d}/bouffee_a.img", np.dstack([ombre, ombre, ombre, alpha]))
    a = np.arctan2(_Y - 0.5, _X - 0.5)
    rayons = 0.34 + 0.6 * np.maximum(0, np.cos(a * 3.0)) ** 14 + 0.3 * np.maximum(0, np.cos(a * 5.0 + 1.3)) ** 20
    etoile = np.clip(1.0 - r / rayons, 0, 1) ** 1.4 + np.clip(1.0 - r / 0.32, 0, 1)
    blanc = np.ones_like(r)
    _petite(f"{d}/etoile_a.img", np.dstack([blanc, blanc, blanc, np.clip(etoile * 1.3, 0, 1)]))
    # Langue de feu : large en bas, pointue et déchirée en haut.
    t = np.clip((0.95 - _Y) / 0.9, 0, 1)
    tord = (bruit(244, 2.0, 2) - 0.5) * 0.34 * t + (bruit(245, 1.6, 6) - 0.5) * 0.16 * t
    large = 0.34 * np.clip(np.sin(np.clip(t * 0.86 + 0.14, 0, 1) * math.pi), 0, 1) ** 0.9 * (1.0 - t * 0.35)
    flamme = lisse(0.0, 0.55, 1.0 - np.abs(_X - 0.5 + tord) / np.maximum(large, 1e-3))
    flamme *= lisse(0.0, 0.08, t) * lisse(1.0, 0.7, t) * (1.0 - lisse(0.55, 0.9, t) * lisse(0.45, 0.65, bruit(246, 1.5, 7)))
    _petite(f"{d}/flamme_a.img", np.dstack([blanc, blanc, blanc, np.clip(flamme, 0, 1)]))
    choc = np.exp(-((r - 0.82) / 0.07) ** 2) + 0.25 * lisse(0.3, 0.82, r) * lisse(0.9, 0.82, r)
    _petite(f"{d}/choc_a.img", np.dstack([blanc, blanc, blanc, np.clip(choc * (0.7 + n * 0.6), 0, 1)]))


def _petite(chemin, tableau):
    Image.fromarray((np.clip(tableau, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").resize(
        (128, 128), Image.LANCZOS).save(chemin, "WEBP", quality=92, method=5, exact=True)


def nuances(d):
    """Trois bruits indépendants pour le sol (mélanges, flaques, teintes)."""
    img = np.dstack([bruit(221, 1.9, 3), bruit(222, 1.7, 4), bruit(223, 2.0, 2)])
    _ecrire(f"{d}/bruit.img", img, "RGB", 90)


TOUTES = [nuances, herbe, terre, neige, sable, asphalte, plancher, tole, organique, glace, beton,
          brique, gres, bois, ecorce, roche, metal, rouille, tissu, blindage, camo, armure,
          branche_sapin, feuilles, palme, particules]

if __name__ == "__main__":
    dossier = sys.argv[1]
    for f in TOUTES:
        if len(sys.argv) == 2 or f.__name__ in sys.argv[2:]:
            f(dossier)
            print(f.__name__, flush=True)
