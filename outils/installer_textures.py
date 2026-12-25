"""Convertit les textures cuites (m_*.png) en WebP dans textures/ (extension .img).

Usage : python3 outils/installer_textures.py <dossier> [taille_couleur] [taille_matiere]
"""
import glob
import os
import sys

from PIL import Image

ici = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "textures")
taille = int(sys.argv[2]) if len(sys.argv) > 2 else 1024
petite = int(sys.argv[3]) if len(sys.argv) > 3 else 512
for f in sorted(glob.glob(os.path.join(sys.argv[1], "m_*.png"))):
    nom = os.path.basename(f)[:-4]
    t = petite if nom.endswith("_o") else taille
    im = Image.open(f).convert("RGB")
    if im.width > t:
        im = im.resize((t, t), Image.LANCZOS)
    sortie = os.path.join(ici, nom + ".img")
    if nom.endswith("_n"):
        # Relief sans perte : la compression habituelle abîme les directions. Le bleu se déduit du reste.
        r, v, _ = im.split()
        im = Image.merge("RGB", (r.point(lambda x: x & 0xFE | 1 if x > 1 else x), v.point(lambda x: x & 0xFE | 1 if x > 1 else x), Image.new("L", im.size, 255)))
        im.save(sortie, "WEBP", lossless=True, quality=100, method=6)
    else:
        im.save(sortie, "WEBP", quality=88, method=6)
    print(nom, t, os.path.getsize(os.path.join(ici, nom + ".img")) // 1024, "Ko")
