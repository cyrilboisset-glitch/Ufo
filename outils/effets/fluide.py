"""Petit simulateur de gaz en 3D, puis rendu en planches d'images animées.

  python fluide.py <sortie> explosion|fumee|feu|souffle [taille de grille] [côté d'une image]

Chaque planche fait 8 × 8 images. Rouge : chaleur ; vert : lumière reçue d'en haut ;
bleu : lumière reçue de la droite ; alpha : opacité. Les couleurs sont choisies dans le jeu
(jeu/fluide.gdshader), si bien que la même explosion sert au feu et au plasma des Arrivants.
Demande numpy, numba et pillow.
"""
import sys
import time

import numpy as np
from numba import njit, prange
from PIL import Image

F = np.float32


@njit(parallel=True, fastmath=True, cache=True)
def _transporter(champ, u, v, w, dt):
    nx, ny, nz = champ.shape
    sortie = np.empty_like(champ)
    for i in prange(nx):
        for j in range(ny):
            for k in range(nz):
                x, y, z = i - dt * u[i, j, k], j - dt * v[i, j, k], k - dt * w[i, j, k]
                x0, y0, z0 = int(np.floor(x)), int(np.floor(y)), int(np.floor(z))
                fx, fy, fz = x - x0, y - y0, z - z0
                a, b, c = x0 % nx, y0 % ny, z0 % nz
                a1, b1, c1 = (a + 1) % nx, (b + 1) % ny, (c + 1) % nz
                sortie[i, j, k] = (
                    (1 - fx) * ((1 - fy) * ((1 - fz) * champ[a, b, c] + fz * champ[a, b, c1])
                                + fy * ((1 - fz) * champ[a, b1, c] + fz * champ[a, b1, c1]))
                    + fx * ((1 - fy) * ((1 - fz) * champ[a1, b, c] + fz * champ[a1, b, c1])
                            + fy * ((1 - fz) * champ[a1, b1, c] + fz * champ[a1, b1, c1])))
    return sortie


@njit(parallel=True, fastmath=True, cache=True)
def _corriger(champ, avant, arriere, u, v, w, dt):
    """Correction de MacCormack, bornée par les voisins : garde les détails fins."""
    nx, ny, nz = champ.shape
    sortie = np.empty_like(champ)
    for i in prange(nx):
        for j in range(ny):
            for k in range(nz):
                val = avant[i, j, k] + 0.5 * (champ[i, j, k] - arriere[i, j, k])
                a = int(np.floor(i - dt * u[i, j, k])) % nx
                b = int(np.floor(j - dt * v[i, j, k])) % ny
                c = int(np.floor(k - dt * w[i, j, k])) % nz
                bas, haut = 1e9, -1e9
                for d in range(8):
                    q = champ[(a + (d & 1)) % nx, (b + ((d >> 1) & 1)) % ny, (c + (d >> 2)) % nz]
                    bas, haut = min(bas, q), max(haut, q)
                sortie[i, j, k] = min(max(val, bas), haut)
    return sortie


def transporter(champ, u, v, w, dt, fin=True):
    avant = _transporter(champ, u, v, w, dt)
    if not fin:
        return avant
    return _corriger(champ, avant, _transporter(avant, u, v, w, -dt), u, v, w, dt)


class Gaz:
    """Vitesse en mailles par seconde ; `source` : dilatation (en 1/s) des gaz qui brûlent."""

    def __init__(self, n, haut):
        self.f = (n, n, haut)
        self.u, self.v, self.w = (np.zeros(self.f, F) for _ in range(3))
        self.fumee, self.chaleur, self.gaz = (np.zeros(self.f, F) for _ in range(3))
        k = [np.fft.fftfreq(m).astype(F) * 2 * np.pi for m in self.f[:2]] + [np.fft.rfftfreq(haut).astype(F) * 2 * np.pi]
        self.kx, self.ky, self.kz = k[0][:, None, None], k[1][None, :, None], k[2][None, None, :]
        self.k2 = self.kx ** 2 + self.ky ** 2 + self.kz ** 2
        # Les plus petites ondes sont adoucies, sinon la grille se voit.
        self.doux = np.exp(-(self.k2 / (0.8 * np.pi) ** 2) ** 4).astype(F)
        self.k2[0, 0, 0] = 1.0

    def projeter(self, source=None):
        a, b, c = (np.fft.rfftn(q) for q in (self.u, self.v, self.w))
        div = 1j * (self.kx * a + self.ky * b + self.kz * c)
        if source is not None:
            div = div - np.fft.rfftn(source)
        p = -div / self.k2
        p[0, 0, 0] = 0
        a, b, c = ((a - 1j * self.kx * p) * self.doux, (b - 1j * self.ky * p) * self.doux, (c - 1j * self.kz * p) * self.doux)
        self.u, self.v, self.w = (np.fft.irfftn(q, self.f, (0, 1, 2)).astype(F) for q in (a, b, c))

    def tourbillons(self, force, dt):
        g = lambda q, axe: 0.5 * (np.roll(q, -1, axe) - np.roll(q, 1, axe))
        x = g(self.w, 1) - g(self.v, 2)
        y = g(self.u, 2) - g(self.w, 0)
        z = g(self.v, 0) - g(self.u, 1)
        n = np.sqrt(x * x + y * y + z * z)
        a, b, c = g(n, 0), g(n, 1), g(n, 2)
        l = np.sqrt(a * a + b * b + c * c) + 1e-4
        a, b, c = a / l, b / l, c / l
        self.u += dt * force * (b * z - c * y)
        self.v += dt * force * (c * x - a * z)
        self.w += dt * force * (a * y - b * x)

    def avancer(self, dt, portance, confinement, refroidir, dissiper, combustion=0.0, dilater=0.0, frein=0.0):
        source = None
        if combustion > 0.0:
            brule = np.minimum(self.gaz, combustion * dt)
            self.gaz -= brule
            self.chaleur += brule * 2.4
            self.fumee += brule * 1.5
            source = brule / dt * dilater
        self.w += dt * portance * self.chaleur
        self.tourbillons(confinement, dt)
        if frein > 0.0:
            for q in (self.u, self.v, self.w):
                q *= np.exp(-frein * dt)
        self.projeter(source)
        u, v, w = self.u, self.v, self.w
        self.u, self.v, self.w = (transporter(q, u, v, w, dt) for q in (u, v, w))
        self.fumee = np.maximum(transporter(self.fumee, u, v, w, dt), 0) * np.exp(-dissiper * dt)
        self.chaleur = np.maximum(transporter(self.chaleur, u, v, w, dt), 0)
        self.chaleur *= np.exp(-refroidir * (0.35 + self.chaleur) * dt).astype(F)
        if combustion > 0.0:
            self.gaz = np.maximum(transporter(self.gaz, u, v, w, dt), 0)


def bruit(forme, echelle, graine):
    """Bruit lissé, centré et réduit, d'une taille de grain donnée en mailles."""
    r = np.random.default_rng(graine).standard_normal(forme).astype(F)
    k = [np.fft.fftfreq(m) for m in forme[:2]] + [np.fft.rfftfreq(forme[2])]
    k2 = k[0][:, None, None] ** 2 + k[1][None, :, None] ** 2 + k[2][None, None, :] ** 2
    q = np.fft.irfftn(np.fft.rfftn(r) * np.exp(-k2 * (echelle * 1.6) ** 2), forme, (0, 1, 2)).astype(F)
    return q / q.std()


@njit(parallel=True, fastmath=True, cache=True)
def _image(fumee, chaleur, haut, droite, cote, incl, dense, centre_z, cadre, seuil):
    """Projection oblique : `incl` est l'inclinaison de la caméra vers le bas, en radians."""
    nx, ny, nz = fumee.shape
    img = np.zeros((cote, cote, 4), np.float32)
    ci, si = np.cos(incl), np.sin(incl)
    long = int(1.5 * max(nx, nz))
    pas = 1.0
    for py in prange(cote):
        for px in range(cote):
            a = (px + 0.5) / cote - 0.5
            b = 0.5 - (py + 0.5) / cote
            opacite, feu, lh, ld = 0.0, 0.0, 0.0, 0.0
            passe = 1.0
            for s in range(long):
                t = (s - long / 2) * pas
                x = nx / 2 + a * cadre
                y = ny / 2 + t * ci + b * cadre * si
                z = centre_z - t * si + b * cadre * ci
                if x < 0 or y < 0 or z < 0 or x >= nx - 1 or y >= ny - 1 or z >= nz - 1:
                    continue
                i, j, k = int(x), int(y), int(z)
                fx, fy, fz = x - i, y - j, z - k
                d = c = h = r = 0.0
                for m in range(8):
                    mi, mj, mk = m & 1, (m >> 1) & 1, m >> 2
                    p = (fx if mi else 1 - fx) * (fy if mj else 1 - fy) * (fz if mk else 1 - fz)
                    d += p * fumee[i + mi, j + mj, k + mk]
                    c += p * chaleur[i + mi, j + mj, k + mk]
                    h += p * haut[i + mi, j + mj, k + mk]
                    r += p * droite[i + mi, j + mj, k + mk]
                ch = max(c - seuil, 0.0)
                total = d + ch * 0.9
                if total < 0.002:
                    continue
                o = 1.0 - np.exp(-total * dense * pas)
                feu += passe * o * min(ch * 1.1, 1.6)
                lh += passe * o * h
                ld += passe * o * r
                passe *= 1.0 - o
                if passe < 0.004:
                    break
            opacite = 1.0 - passe
            if opacite > 0.001:
                img[py, px, 0] = feu / opacite
                img[py, px, 1] = lh / opacite
                img[py, px, 2] = ld / opacite
                img[py, px, 3] = opacite
    return img


def rendre(g, cote, incl, dense, centre_z, cadre, ombre, seuil=0.05):
    masse = g.fumee * ombre
    haut = np.exp(-(np.cumsum(masse[:, :, ::-1], 2)[:, :, ::-1] - masse))
    droite = np.exp(-(np.cumsum(masse[::-1], 0)[::-1] - masse))
    return _image(g.fumee, g.chaleur, haut.astype(F), droite.astype(F), cote, incl, dense, centre_z, cadre, seuil)


def grille(n, haut):
    i, j, k = np.meshgrid(np.arange(n), np.arange(n), np.arange(haut), indexing="ij")
    return (i - n / 2).astype(F), (j - n / 2).astype(F), k.astype(F)


def explosion(n, cote):
    haut = int(n * 1.4)
    g = Gaz(n, haut)
    x, y, z = grille(n, haut)
    zc = haut * 0.32
    r = np.sqrt(x * x + y * y + (z - zc) ** 2)
    ang = bruit(g.f, n * 0.06, 3)
    rayon = n * (0.095 + 0.03 * ang)
    g.gaz = np.clip((rayon - r) / (n * 0.02), 0, 1) * (1.5 + 0.6 * bruit(g.f, n * 0.03, 5))
    g.gaz = np.maximum(g.gaz, 0).astype(F)
    # Quelques jets partent plus vite que le reste.
    for q, s in (("u", 7), ("v", 8), ("w", 9)):
        setattr(g, q, (bruit(g.f, n * 0.07, s) * n * 0.55 * (r < rayon * 1.6)).astype(F))
    images = []
    for i in range(64):
        t = i / 64
        for _ in range(3 if i < 8 else 2):
            dt = (0.007 if i < 8 else 0.012 if i < 24 else 0.017)
            g.avancer(dt, n * 1.15, 8.0, 1.9, 0.2 + 1.5 * t * t, 14.0, 1.9, 2.0)
        images.append(rendre(g, cote, 0.55, 13.0 / n * 4, haut * 0.41, n * 1.06, 7.5 / n * 2.4))
    return images


def fumee(n, cote):
    haut = n
    g = Gaz(n, haut)
    x, y, z = grille(n, haut)
    zc = haut * 0.4
    r = np.sqrt(x * x + y * y + (z - zc) ** 2)
    b = bruit(g.f, n * 0.1, 13)
    g.fumee = (np.clip((n * (0.17 + 0.06 * b) - r) / (n * 0.05), 0, 1) * 1.1).astype(F)
    g.chaleur = g.fumee * 0.6
    for q, s in (("u", 17), ("v", 18), ("w", 19)):
        setattr(g, q, (bruit(g.f, n * 0.12, s) * n * 0.6 * (r < n * 0.27)).astype(F))
    images = []
    for i in range(64):
        for _ in range(2):
            g.avancer(0.014, n * 1.9, 4.5, 0.7, 0.3 + 1.7 * (i / 64) ** 2, frein=0.5)
        chaud, g.chaleur = g.chaleur, np.zeros_like(g.chaleur)
        images.append(rendre(g, cote, 0.55, 12.0 / n * 4, haut * 0.5, n * 0.98, 8.0 / n * 2.4))
        g.chaleur = chaud
    return images


def feu(n, cote):
    """Foyer continu ; les seize premières images sont fondues dans la fin pour boucler."""
    haut = int(n * 1.5)
    g = Gaz(n, haut)
    x, y, z = grille(n, haut)
    base = haut * 0.1
    images = []
    for i in range(40 + 64 + 16):
        for s in range(2):
            b = bruit(g.f, n * 0.05, 100 + i * 2 + s)
            c2 = bruit(g.f, n * 0.09, 400 + i // 3)
            foyer = np.clip((n * (0.21 + 0.05 * c2) - np.sqrt(x * x + y * y)) / (n * 0.05), 0, 1) \
                * np.exp(-((z - base) / (n * 0.028)) ** 2)
            g.chaleur = np.maximum(g.chaleur, (foyer * (1.25 + 0.5 * b)).astype(F))
            g.fumee = np.maximum(g.fumee, (foyer * 0.12).astype(F))
            g.avancer(0.014, n * 4.2, 9.0, 3.1, 1.8, frein=1.3)
            # Le haut du domaine se vide : la fumée ne revient pas par le bas.
            for q in (g.fumee, g.chaleur, g.u, g.v, g.w):
                q[:, :, int(haut * 0.93):] *= 0.7
                q[:, :, :int(base * 0.4)] *= 0.7
        if i >= 40:
            images.append(rendre(g, cote, 0.32, 13.0 / n * 4, haut * 0.41, n * 1.05, 2.0 / n * 2.4, 0.16))
    boucle = images[:64]
    for i in range(16):
        k = (i + 0.5) / 16
        a, b = images[64 + i], images[i]
        m = np.zeros_like(a)
        m[..., 3] = a[..., 3] * (1 - k) + b[..., 3] * k
        m[..., :3] = (a[..., :3] * a[..., 3:] * (1 - k) + b[..., :3] * b[..., 3:] * k) / np.maximum(m[..., 3:], 1e-4)
        boucle[i] = m
    return boucle


def souffle(n, cote):
    """Anneau de poussière au ras du sol, vu d'en haut."""
    haut = n // 3
    g = Gaz(n, haut)
    x, y, z = grille(n, haut)
    zc = haut / 2
    r = np.sqrt(x * x + y * y)
    b = bruit(g.f, n * 0.05, 23)
    epais = np.exp(-((z - zc) / (n * 0.05)) ** 2)
    g.fumee = (np.clip((n * (0.12 + 0.03 * b) - r) / (n * 0.03), 0, 1) * epais * 1.7).astype(F)
    elan = np.exp(-(r / (n * 0.15)) ** 2) * epais * n * 4.6 * (1.0 + 0.45 * bruit(g.f, n * 0.09, 29))
    g.u, g.v = (x / (r + 1) * elan).astype(F), (y / (r + 1) * elan).astype(F)
    images = []
    for i in range(64):
        s = np.exp(-(r / (n * 0.09)) ** 2) * epais * 30.0 * max(0.0, 1.0 - i / 10)
        for _ in range(2):
            g.avancer(0.010, 0.0, 9.0, 1.0, 0.5 + 2.6 * (i / 64) ** 2, 1e-6, 0.0, 1.5)
            g.projeter(s.astype(F))
        g.fumee *= 1.0 - 0.10 * np.exp(-(r / (n * (0.05 + 0.24 * min(1.0, i / 26)))) ** 4)
        images.append(rendre(g, cote, np.pi / 2 - 0.001, 11.0 / n * 4, zc, n * 0.99, 4.0 / n * 2.4))
    return images


def planche(images, chemin):
    """Assemble 8 × 8 images ; la couleur est étendue sous les bords pour un filtrage propre."""
    cote = images[0].shape[0]
    p = np.zeros((cote * 8, cote * 8, 4), F)
    bord = np.ones(cote, F)
    m = max(2, cote // 32)
    bord[:m] = np.linspace(0, 1, m)
    bord[-m:] = np.linspace(1, 0, m)
    fenetre = bord[:, None] * bord[None, :]
    for i, im in enumerate(images):
        im = im.copy()
        plein = im[..., 3] > 0.02
        if plein.any():
            moyen = im[plein][:, :3].mean(0)
            k = np.clip(im[..., 3:] / 0.05, 0, 1)
            im[..., :3] = im[..., :3] * k + moyen * (1 - k)
        im[..., 3] *= fenetre
        p[i // 8 * cote:(i // 8 + 1) * cote, i % 8 * cote:(i % 8 + 1) * cote] = im
    p[..., 0] /= 1.6
    # Sans perte, sur moins de nuances : la compression habituelle mélange les trois canaux.
    pas = np.array([2, 4, 4, 2])
    q = np.round(np.clip(p, 0, 1) * 255 / pas) * pas
    q[q[..., 3] < 2] = 0
    Image.fromarray(np.minimum(q, 255).astype(np.uint8), "RGBA").save(chemin, "WEBP", lossless=True, quality=70, method=4)


if __name__ == "__main__":
    debut = time.time()
    dossier, quoi = sys.argv[1], sys.argv[2]
    n = int(sys.argv[3]) if len(sys.argv) > 3 else 128
    c = int(sys.argv[4]) if len(sys.argv) > 4 else 256
    suite = {"explosion": explosion, "fumee": fumee, "feu": feu, "souffle": souffle}[quoi](n, c)
    planche(suite, f"{dossier}/fx_{quoi}_a.img")
    print(quoi, round(time.time() - debut), "s")
