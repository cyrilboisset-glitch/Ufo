"""Prépare les images du globe.

  python3 outils/terre.py <bmng.jpg> <cities1000.json> [textures]

- bmng.jpg : « Blue Marble », tirée du paquet Python `basemap-data` (licence MIT).
- cities1000.json : villes de GeoNames (CC BY 4.0), tirées du paquet `geonamescache`.
- Sortie : globe.img (couleurs), globe_masques.img (R villes, V eau) et globe_nuages.img (gris).
"""
import json
import sys

import numpy as np
from PIL import Image, ImageFilter

L, H = 4096, 2048
Image.MAX_IMAGE_PIXELS = None


def bruit3(p, graine):
    """Bruit de gradient en 3D, sans couture sur la sphère."""
    rng = np.random.default_rng(graine)
    perm = np.concatenate([rng.permutation(256)] * 3)
    grad = rng.normal(size=(256, 3)).astype(np.float32)
    grad /= np.linalg.norm(grad, axis=1, keepdims=True)
    i = np.floor(p).astype(np.int32)
    f = (p - i).astype(np.float32)
    i &= 255
    u = f * f * f * (f * (f * 6 - 15) + 10)
    total = 0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                g = grad[perm[perm[perm[i[..., 0] + dx] + i[..., 1] + dy] + i[..., 2] + dz]]
                v = g[..., 0] * (f[..., 0] - dx) + g[..., 1] * (f[..., 1] - dy) + g[..., 2] * (f[..., 2] - dz)
                poids = (u[..., 0] if dx else 1 - u[..., 0]) * (u[..., 1] if dy else 1 - u[..., 1]) \
                    * (u[..., 2] if dz else 1 - u[..., 2])
                total = total + v * poids
    return total


def fbm(p, graine, octaves):
    s, a = 0, 0.5
    for k in range(octaves):
        s = s + a * bruit3(p * 2.03 ** k + 17.3 * k, graine + k)
        a *= 0.52
    return s


def flou(a, sigma):
    """Flou gaussien, en boucle sur la longitude."""
    n = int(np.ceil(sigma * 3))
    noyau = np.exp(-0.5 * (np.arange(-n, n + 1) / sigma) ** 2)
    noyau /= noyau.sum()
    a = sum(k * np.roll(a, d, 1) for d, k in zip(range(-n, n + 1), noyau))
    b = np.pad(a, ((n, n), (0, 0)))
    return sum(k * b[i:i + a.shape[0]] for i, k in enumerate(noyau)).astype(np.float32)


def nuages(l, h):
    lon = (np.arange(l) + 0.5) / l * 2 * np.pi - np.pi
    lat = np.pi / 2 - (np.arange(h) + 0.5) / h * np.pi
    lon, lat = np.meshgrid(lon.astype(np.float32), lat.astype(np.float32))
    p = np.stack([np.cos(lat) * np.sin(lon), np.sin(lat), np.cos(lat) * np.cos(lon)], -1)
    # Tourbillons : dépressions des latitudes moyennes et cyclones tropicaux.
    rng = np.random.default_rng(41)
    for _ in range(34):
        la = np.radians(rng.choice([-1, 1]) * rng.normal(46, 11))
        lo = rng.uniform(-np.pi, np.pi)
        c = np.array([np.cos(la) * np.sin(lo), np.sin(la), np.cos(la) * np.cos(lo)], np.float32)
        d = np.arccos(np.clip(p @ c, -1, 1))
        rayon = rng.uniform(0.10, 0.24)
        angle = np.sign(la) * 3.6 * np.exp(-(d / rayon) ** 2 * 2.2)
        ca, sa = np.cos(angle)[..., None], np.sin(angle)[..., None]
        p = p * ca + np.cross(np.broadcast_to(c, p.shape), p) * sa + c * (p @ c)[..., None] * (1 - ca)
    q = p * np.array([2.0, 3.4, 2.0], np.float32)
    deforme = np.stack([fbm(q * 1.2 + 9, 50, 3), fbm(q * 1.2 + 31, 60, 3), fbm(q * 1.2 + 57, 70, 3)], -1)
    n = fbm(q + deforme * 1.5, 80, 8)
    masses = fbm(p * 1.3 + 4, 95, 3)
    # Ceinture équatoriale et latitudes moyennes couvertes, tropiques dégagés.
    deg = np.degrees(np.abs(lat))
    ceinture = 0.10 * np.exp(-(deg / 9) ** 2) - 0.10 * np.exp(-((deg - 24) / 9) ** 2) + 0.07 * np.exp(-((deg - 55) / 13) ** 2)
    v = n * 1.15 + masses * 0.75 + ceinture
    v = np.clip((v - 0.02) / 0.34, 0, 1)
    return v ** 1.25


def main():
    source, villes_json = sys.argv[1:3]
    sortie = sys.argv[3] if len(sys.argv) > 3 else "textures"
    im = Image.open(source).convert("RGB").resize((L, H), Image.LANCZOS)
    a = np.asarray(im, np.float32) / 255
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    eau = np.clip((b - np.maximum(r, g) * 1.12 - 0.015) / 0.05, 0, 1) * (np.clip((0.75 - r) / 0.1, 0, 1))
    eau = np.asarray(Image.fromarray((eau * 255).astype(np.uint8)).filter(ImageFilter.MedianFilter(3)), np.float32) / 255
    # Terres moins vertes et plus contrastées ; mer profonde, fonds à peine lisibles.
    gris = (a @ np.array([0.3, 0.59, 0.11], np.float32))[..., None]
    terre = np.clip((gris + (a - gris) * 0.82) * np.array([1.06, 1.0, 0.98]), 0, 1) ** 0.92
    mer = np.array([0.012, 0.045, 0.095]) + gris * np.array([0.10, 0.30, 0.42])
    couleur = terre * (1 - eau[..., None]) + mer * eau[..., None]
    Image.fromarray((np.clip(couleur, 0, 1) * 255).astype(np.uint8)).save(sortie + "/globe.img", "WEBP", quality=86, method=6)

    lum = np.zeros((H, L), np.float32)
    large = np.zeros((H, L), np.float32)
    rng = np.random.default_rng(7)
    for v in json.load(open(villes_json)).values():
        pop = max(500, v["population"])
        x = (v["longitude"] + 180) / 360 * L
        y = (90 - v["latitude"]) / 180 * H
        etire = 1 / max(0.2, np.cos(np.radians(v["latitude"])))
        # Une grande ville : un cœur et des faubourgs épars.
        n = int(np.clip((pop / 9000) ** 0.62, 1, 260))
        ecart = 0.35 + (pop / 1e6) ** 0.42 * 1.7
        xs = np.round(x - 0.5 + rng.normal(size=n) * ecart * etire).astype(int) % L
        ys = np.clip(np.round(y - 0.5 + rng.normal(size=n) * ecart).astype(int), 0, H - 1)
        np.add.at(lum, (ys, xs), rng.uniform(0.12, 0.5, n) * (0.5 + min(1.0, pop / 4e5)))
        if pop > 2e5:
            large[int(np.clip(y, 0, H - 1)), int(x) % L] += (pop / 1e6) ** 0.7
    lum *= 1 - eau * 0.85
    halo = flou(large, 5.0) * 9
    fin = flou(lum, 0.6)
    villes = 1 - np.exp(-(fin * 1.9 + halo * 0.22))
    # À part et en gris : la compression ne doit pas y imprimer le trait des côtes.
    Image.fromarray((nuages(L // 2, H // 2) * 255).astype(np.uint8)).save(sortie + "/globe_nuages.img", "WEBP", quality=92, method=6)
    masques = np.stack([villes, eau, eau * 0], -1)
    Image.fromarray((np.clip(masques, 0, 1) * 255).astype(np.uint8)).save(sortie + "/globe_masques.img", "WEBP", quality=90, method=6)


if __name__ == "__main__":
    main()
