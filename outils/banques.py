#!/usr/bin/env python3
"""Télécharge les ressources photographiées de Poly Haven (CC0) et les prépare.

Usage : python3 -I outils/banques.py <dossier_cache> textures|modeles|ciels [noms...]
(puis outils/modeles/photo.py pour la géométrie des modèles)
Le cache reste hors du dépôt. Les textures sont recalées sur la teinte et la
rugosité moyennes des textures calculées qu'elles remplacent, pour ne pas
dérégler l'éclairage. Auteurs et licence : CREDITS.md.
"""
import io
import json
import os
import sys
import urllib.request
import zlib

import numpy as np
from PIL import Image

API = "https://api.polyhaven.com"
FICHIERS = "https://dl.polyhaven.org/"
AGENT = {"User-Agent": "cc0-asset-fetch-script/1.0"}
N = 512

# nom du jeu : (ressource, part de l'ancienne teinte, gris, couleur, rugosité, métal)
TEXTURES = {
    "herbe": ("forrest_ground_01", 0.45, False, (0.161, 0.174, 0.083), 0.92, 0.0),
    "neige": ("snow_02", 1.0, False, (0.838, 0.878, 0.932), 0.62, 0.0),
    "sable": ("sand_01", 0.45, False, (0.610, 0.480, 0.320), 0.90, 0.0),
    "asphalte": ("asphalt_02", 0.6, False, (0.082, 0.089, 0.094), 0.62, 0.0),
    "plancher": ("old_planks_02", 0.5, False, (0.290, 0.190, 0.105), 0.56, 0.0),
    "tole": ("metal_plate", 1.0, True, (0.216, 0.244, 0.286), 0.50, 0.65),
    "beton": ("brushed_concrete", 0.6, False, (0.327, 0.333, 0.338), 0.75, 0.0),
    "terre": ("brown_mud_dry", 0.4, False, (0.218, 0.166, 0.111), 0.85, 0.0),
    "roche": ("rock_face_03", 0.75, False, (0.321, 0.318, 0.315), 0.86, 0.0),
    "bois": ("wood_planks", 0.5, False, (0.327, 0.214, 0.111), 0.70, 0.0),
    "ecorce": ("pine_bark", 0.4, False, (0.186, 0.133, 0.086), 0.92, 0.0),
    "brique": ("red_brick_03", 0.3, False, (0.400, 0.230, 0.175), 0.82, 0.0),
    "gres": ("sandstone_blocks_05", 0.55, False, (0.600, 0.460, 0.300), 0.90, 0.0),
    "rouille": ("rust_coarse_01", 0.3, False, (0.325, 0.196, 0.124), 0.72, 0.35),
    "metal": ("blue_metal_plate", 1.0, True, (0.748, 0.753, 0.765), 0.46, 0.55),
    "tissu": ("hessian_230", 1.0, True, (0.751, 0.745, 0.721), 0.95, 0.0),
}


# Peinture d'origine trop vive, remplacée (le métal nu et la rouille sont gardés).
REPEINT = {"baril_a": (0.33, 0.38, 0.24), "baril_b": (0.34, 0.37, 0.40)}

# Couleurs trop vives pour l'ambiance : part de gris ajoutée.
TERNIR = {"ciment": 0.72}
# matière des modèles scannés : (ressource, carte de couleur, découpe par transparence)
MATIERES_MODELES = {
    "caisse": ("wooden_crate_02", "Diffuse", False),
    "baril_a": ("Barrel_02", "Diffuse", False),
    "baril_b": ("barrel_03", "Diffuse", False),
    "roc": ("rock_moss_set_02", "Diffuse", False),
    "roc_bloc": ("boulder_01", "Diffuse", False),
    "roc_sable": ("namaqualand_boulder_02", "Diffuse", False),
    "roc_sable_bloc": ("namaqualand_boulder_04", "Diffuse", False),
    "fougere": ("fern_02", "Diffuse", True),
    "souche": ("tree_stump_01", "Diffuse", False),
    "tronc": ("dead_tree_trunk", "Diffuse", False),
    "barriere": ("concrete_road_barrier", "Diffuse", False),
    "reverbere": ("street_lamp_01", "Diffuse", False),
    "sac_poubelle": ("trashbag", "Diffuse", False),
    "pneu": ("old_tyre", "Diffuse", False),
    "coffret": ("utility_box_01", "Diffuse", False),
    "caisse_mili": ("old_military_crate", "Diffuse", False),
    "jerrican": ("metal_jerrycan", "Diffuse", False),
    "plaque": ("water_manhole_cover", "Diffuse", False),
    "borne": ("fire_hydrant", "aged_diff", False),
    "carton": ("cardboard_box_01", "Diffuse", False),
    "groupe": ("portable_generator", "Diffuse", False),
    "tonneau": ("wine_barrel_01", "Diffuse", False),
    "ciment": ("cement_bag", "Diffuse", False),
    "servante": ("metal_tool_chest", "Diffuse", False),
    "poubelle": ("metal_trash_can", "Diffuse", False),
    "commode": ("painted_wooden_cabinet", "Diffuse", False),
    "chaise": ("WoodenChair_01", "Diffuse", False),
    "biblio": ("wooden_bookshelf_worn", "Diffuse", False),
    "table": ("WoodenTable_03", "Diffuse", False),
}


# biome : (ciel HDRI, luminance moyenne visée, teinte, part de la teinte)
CIELS = {
    "village": ("winter_evening", 0.13, (0.56, 0.66, 1.0), 0.7),
    "foret": ("misty_pines", 0.20, (0.68, 0.75, 0.78), 0.5),
    "desert": ("goegap", 0.26, (1.0, 0.70, 0.45), 0.4),
    "ville": ("cobblestone_street_night", 0.12, (0.50, 0.58, 0.95), 0.5),
    "industriel": ("kloppenheim_07", 0.16, (0.62, 0.70, 1.0), 0.6),
    "nid": ("small_cave", 0.11, (0.62, 0.47, 0.90), 0.8),
    "fosse": ("rogland_clear_night", 0.13, (0.45, 0.85, 1.0), 0.7),
}
L_CIEL, H_CIEL = 256, 128


def lire(url):
    if not url.startswith((API + "/", FICHIERS)):
        raise ValueError("adresse inattendue : " + url)
    with urllib.request.urlopen(urllib.request.Request(url, headers=AGENT), timeout=120) as r:
        return r.read()


def fiche(cache, ident):
    """Description et liste des fichiers d'une ressource, gardées dans le cache."""
    chemin = os.path.join(cache, ident + ".json")
    if not os.path.exists(chemin):
        d = {"info": json.loads(lire(f"{API}/info/{ident}")), "files": json.loads(lire(f"{API}/files/{ident}"))}
        with open(chemin, "w") as f:
            json.dump(d, f)
    with open(chemin) as f:
        return json.load(f)


def telecharger(cache, url):
    chemin = os.path.join(cache, os.path.basename(url.split("?")[0]))
    if not os.path.exists(chemin):
        donnees = lire(url)
        with open(chemin, "wb") as f:
            f.write(donnees)
    with open(chemin, "rb") as f:
        return f.read()


def image(cache, fichiers, cles, mode="RGB"):
    for cle in cles:
        if cle in fichiers:
            url = fichiers[cle]["1k"]["jpg"]["url"]
            i = Image.open(io.BytesIO(telecharger(cache, url))).convert(mode)
            return np.asarray(i.resize((N, N), Image.LANCZOS), np.float32) / 255
    return None


def ecrire(chemin, tableau, mode, qualite):
    Image.fromarray((np.clip(tableau, 0, 1) * 255 + 0.5).astype(np.uint8), mode).save(
        chemin, "WEBP", quality=qualite, method=5, exact=True)


def texture(cache, nom):
    ident, ancien, gris, teinte, rugosite, metal = TEXTURES[nom]
    f = fiche(cache, ident)["files"]
    couleur = image(cache, f, ["Diffuse", "diff", "col_1", "color"])
    if gris:
        lum = couleur @ np.array([0.299, 0.587, 0.114], np.float32)
        couleur = np.dstack([lum] * 3)
    moyenne = couleur.mean((0, 1))
    teinte = np.array(teinte, np.float32)
    rapport = float(teinte.mean() / max(moyenne.mean(), 1e-3))
    cible = ancien * teinte + (1.0 - ancien) * moyenne * rapport
    couleur = cible + (couleur - moyenne) * float(np.clip(rapport, 0.6, 1.35))

    hauteur = image(cache, f, ["Displacement", "disp"], "L")
    if hauteur is None:
        hauteur = couleur @ np.array([0.299, 0.587, 0.114], np.float32)
    bas, haut = np.percentile(hauteur, [2, 98])
    hauteur = np.clip((hauteur - bas) / max(haut - bas, 1e-3), 0, 1)

    normale = image(cache, f, ["nor_gl"]) * 2 - 1
    normale /= np.maximum(np.linalg.norm(normale, axis=2, keepdims=True), 1e-6)

    arm = image(cache, f, ["arm"])
    if arm is None:
        ao = image(cache, f, ["AO", "ao"], "L")
        rug = image(cache, f, ["Rough", "rough"], "L")
        arm = np.dstack([ao if ao is not None else np.ones((N, N), np.float32), rug, np.zeros((N, N), np.float32)])
    g = np.clip(arm[..., 1] - arm[..., 1].mean() + rugosite, 0.04, 1)
    b = np.clip(metal + (arm[..., 2] - arm[..., 2].mean()) * 0.4, 0, 1) if metal > 0 else np.zeros_like(g)

    ecrire(f"textures/{nom}_a.img", np.dstack([couleur, hauteur]), "RGBA", 88)
    ecrire(f"textures/{nom}_n.img", normale * 0.5 + 0.5, "RGB", 90)
    ecrire(f"textures/{nom}_o.img", np.dstack([arm[..., 0], g, b]), "RGB", 82)


def matiere_modele(cache, cle):
    ident, carte, decoupe = MATIERES_MODELES[cle]
    d = fiche(cache, ident)["files"]
    couleur = image(cache, d, [carte])
    if cle in TERNIR:
        lum = (couleur @ np.array([0.299, 0.587, 0.114], np.float32))[..., None]
        couleur = couleur + (lum * np.array([1.04, 1.0, 0.92], np.float32) - couleur) * TERNIR[cle]
    if cle in REPEINT:
        lum = couleur @ np.array([0.299, 0.587, 0.114], np.float32)
        # Peinture bleue : là où le bleu domine nettement le rouge.
        part = np.clip((couleur[..., 2] - couleur[..., 0] - 0.04) / 0.14, 0, 1)[..., None]
        neuf = np.array(REPEINT[cle], np.float32) * (lum / max(float(np.median(lum)), 1e-3))[..., None]
        couleur = couleur * (1 - part) + neuf * part
    if decoupe:
        alpha = image(cache, d, ["Alpha"], "L")
        # La couleur déborde sous la découpe : sinon les bords noircissent de loin.
        plein = alpha > 0.5
        couleur = np.where(plein[..., None], couleur, couleur[plein].mean(0))
        ecrire(f"textures/p_{cle}_a.img", np.dstack([couleur, alpha]), "RGBA", 90)
    else:
        ecrire(f"textures/p_{cle}_a.img", couleur, "RGB", 88)
    vieux = "aged_" if carte.startswith("aged_") else ""
    ecrire(f"textures/p_{cle}_n.img", image(cache, d, [vieux + "nor_gl"]), "RGB", 90)
    arm = image(cache, d, ["arm"]) if not vieux else None
    if arm is None:
        ao = image(cache, d, ["AO", "ao"], "L")
        rug = image(cache, d, ["Rough", "rough"], "L")
        un = np.ones((N, N), np.float32)
        arm = np.dstack([un if ao is None else ao, un * 0.85 if rug is None else rug, un * 0])
    ecrire(f"textures/p_{cle}_o.img", arm, "RGB", 82)


def geometrie(cache, ident):
    """Le modèle glTF et ses fichiers, rangés dans <cache>/<ressource>/."""
    g = fiche(cache, ident)["files"]["gltf"]["1k"]["gltf"]
    dossier = os.path.join(cache, ident)
    fichiers = {ident + ".gltf": g["url"]}
    fichiers.update({k: v["url"] for k, v in g.get("include", {}).items()})
    for relatif, url in fichiers.items():
        propre = os.path.normpath(relatif)
        if os.path.isabs(propre) or propre.startswith(".."):
            raise ValueError("chemin inattendu : " + relatif)
        chemin = os.path.join(dossier, propre)
        if not os.path.exists(chemin):
            os.makedirs(os.path.dirname(chemin), exist_ok=True)
            donnees = lire(url)
            with open(chemin, "wb") as f:
                f.write(donnees)


def radiance(donnees):
    """Décode une image Radiance .hdr (lignes compressées) en valeurs linéaires."""
    fin = donnees.index(b"\n\n") + 2
    debut = donnees.index(b"\n", fin) + 1
    _, h, _, l = donnees[fin:debut].split()
    h, l = int(h), int(l)
    brut = np.zeros((h, 4, l), np.uint8)
    i = debut
    for y in range(h):
        if donnees[i] != 2 or donnees[i + 1] != 2 or (donnees[i + 2] << 8 | donnees[i + 3]) != l:
            raise ValueError("format .hdr non géré")
        i += 4
        for canal in range(4):
            x = 0
            while x < l:
                code = donnees[i]
                i += 1
                if code > 128:
                    brut[y, canal, x:x + code - 128] = donnees[i]
                    i += 1
                    x += code - 128
                else:
                    brut[y, canal, x:x + code] = np.frombuffer(donnees, np.uint8, code, i)
                    i += code
                    x += code
    exposant = np.ldexp(1.0, brut[:, 3, :].astype(np.int32) - 136)
    return (brut[:, :3, :] * exposant[:, None, :]).transpose(0, 2, 1).astype(np.float32)


def ciel(cache, biome):
    ident, luminance, teinte, part = CIELS[biome]
    url = fiche(cache, ident)["files"]["hdri"]["1k"]["hdr"]["url"]
    image_ = radiance(telecharger(cache, url))
    h, l, _ = image_.shape
    image_ = image_.reshape(H_CIEL, h // H_CIEL, L_CIEL, l // L_CIEL, 3).mean((1, 3))
    # Moyenne pondérée par la surface sur la sphère, soleils et lampes écrêtés.
    poids = np.sin((np.arange(H_CIEL) + 0.5) / H_CIEL * np.pi)[:, None]
    lum = image_ @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    plafond = 12 * float(np.median(lum) + 1e-4)
    image_ *= np.minimum(1.0, plafond / np.maximum(lum, 1e-6))[..., None]
    lum = image_ @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    image_ *= luminance / float((lum * poids).sum() / (poids.sum() * L_CIEL))
    voile = np.array(teinte, np.float32)
    voile /= float(voile @ np.array([0.2126, 0.7152, 0.0722], np.float32))
    image_ *= 1.0 + (voile - 1.0) * part
    with open(f"textures/ciel_{biome}.img", "wb") as f:
        f.write(zlib.compress(image_.astype(np.float16).tobytes(), 9))


def auteurs(cache, ident):
    return ", ".join(fiche(cache, ident)["info"].get("authors", {}).keys())


if __name__ == "__main__":
    cache, genre, noms = sys.argv[1], sys.argv[2], sys.argv[3:]
    os.makedirs(cache, exist_ok=True)
    if genre == "textures":
        for nom in noms or TEXTURES:
            texture(cache, nom)
            print(f"{nom} : {TEXTURES[nom][0]} ({auteurs(cache, TEXTURES[nom][0])})", flush=True)
    elif genre == "modeles":
        for cle in noms or MATIERES_MODELES:
            ident = MATIERES_MODELES[cle][0]
            geometrie(cache, ident)
            matiere_modele(cache, cle)
            print(f"{cle} : {ident} ({auteurs(cache, ident)})", flush=True)
    elif genre == "ciels":
        for biome in noms or CIELS:
            ciel(cache, biome)
            print(f"{biome} : {CIELS[biome][0]} ({auteurs(cache, CIELS[biome][0])})", flush=True)
