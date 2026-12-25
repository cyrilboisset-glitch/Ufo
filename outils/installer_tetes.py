"""Range les textures des têtes et des cheveux (outils/modeles/tetes.py et coiffures.py) dans textures/.

Usage : python3 outils/installer_tetes.py <dossier>
"""
import glob
import os
import sys

from PIL import Image

ici = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "textures")


def ecrire(im, nom, **reglages):
    f = os.path.join(ici, nom + ".img")
    im.save(f, "WEBP", method=6, **reglages)
    print(nom, im.size, os.path.getsize(f) // 1024, "Ko")


def relief(im):
    # Directions sans perte ; le bleu se déduit du reste.
    r, v, _ = im.convert("RGB").split()
    return Image.merge("RGB", (r.point(lambda x: (x & 0xFC) | 2), v.point(lambda x: (x & 0xFC) | 2), Image.new("L", im.size, 255)))


for f in sorted(glob.glob(os.path.join(sys.argv[1], "m_tete_*.png"))):
    nom = os.path.basename(f)[:-4]
    im = Image.open(f)
    if nom.endswith("_a"):
        ecrire(im, nom, quality=82, alpha_quality=40, exact=True)
    else:
        if im.width > 1024:
            im = im.resize((1024, 1024), Image.BOX)
        if nom.endswith("_n"):
            ecrire(relief(im), nom, lossless=True, quality=100)
        else:
            ecrire(im, nom, quality=80)
for source, nom, r in (("meches", "cheveux", dict(quality=88, alpha_quality=90, exact=True)), ("ras", "ras", dict(quality=92)),
                       ("oeil", "oeil", dict(quality=92, alpha_quality=90, exact=True)), ("grain_peau", "grain_peau", dict(quality=94))):
    f = os.path.join(sys.argv[1], source + ".png")
    if os.path.exists(f):
        ecrire(Image.open(f), nom, **r)
