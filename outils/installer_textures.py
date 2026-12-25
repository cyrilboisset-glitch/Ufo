"""Convertit les textures cuites (m_*.png) en WebP dans textures/ (extension .img).

Usage : python3 outils/installer_textures.py <dossier> [taille_couleur] [taille_matiere]
"""
import glob
import os
import sys
from multiprocessing import Pool

from PIL import Image

ici = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "textures")
taille = int(sys.argv[2]) if len(sys.argv) > 2 else 1024
petite = int(sys.argv[3]) if len(sys.argv) > 3 else 512


def convertir(f):
    nom = os.path.basename(f)[:-4]
    t = petite if nom.endswith("_o") else taille
    im = Image.open(f).convert("RGB")
    if im.width > t:
        im = im.resize((t, t), Image.BOX if im.width == 2 * t else Image.LANCZOS)
    sortie = os.path.join(ici, nom + ".img")
    if nom.endswith("_n"):
        # Relief sans perte : la compression habituelle abîme les directions. Le bleu se déduit du reste.
        pas = 0xFC if im.width > 1024 else 0xFE  # en pleine taille, un pas un peu plus grand suffit
        r, v, _ = im.split()
        r, v = (c.point(lambda x: x & pas | (2 if pas == 0xFC else 1) if x > 1 else x) for c in (r, v))
        Image.merge("RGB", (r, v, Image.new("L", im.size, 255))).save(sortie, "WEBP", lossless=True, quality=80, method=4)
    else:
        im.save(sortie, "WEBP", quality=86, method=4)
    return "%s %d %d Ko" % (nom, im.width, os.path.getsize(sortie) // 1024)


if __name__ == "__main__":
    with Pool(4) as p:
        for ligne in p.imap(convertir, sorted(glob.glob(os.path.join(sys.argv[1], "m_*.png")))):
            print(ligne)
