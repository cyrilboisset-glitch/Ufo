"""Fiches des visages : morphologie (cibles MakeHuman, CC0) et particularités de la peau.

Dans `details`, « eyes/eye-… », « ears/ear-… » et « cheek/cheek-… » valent pour les deux côtés.
"""

VISAGES = {
    # Hommes
    "h1": dict(homme=True, vieux=0.22, origines={"caucasian": 1.0}, details={
        "head/head-square": 0.55, "chin/chin-width-incr": 0.5, "chin/chin-cleft-incr": 0.6, "chin/chin-prominent-incr": 0.35,
        "nose/nose-hump-incr": 0.45, "nose/nose-width1-incr": 0.3, "eyebrows/eyebrows-trans-down": 0.5,
        "eyes/eye-height2-decr": 0.15, "mouth/mouth-scale-horiz-incr": 0.35, "asym/asym-nose-1-l": 0.4},
        rougeur=0.55, rides=0.35, sourcils=1.1),
    "h2": dict(homme=True, vieux=0.05, origines={"african": 1.0}, details={
        "head/head-oval": 0.35, "nose/nose-width3-incr": 0.35, "mouth/mouth-lowerlip-volume-incr": 0.35,
        "cheek/cheek-bones-incr": 0.6, "chin/chin-jaw-drop-incr": 0.3, "ears/ear-scale-decr": 0.3, "eyes/eye-height2-decr": 0.25},
        rougeur=0.25, rides=0.05, sourcils=0.9),
    "h3": dict(homme=True, vieux=0.20, origines={"asian": 1.0}, details={
        "head/head-diamond": 0.3, "cheek/cheek-bones-incr": 0.7, "chin/chin-width-incr": 0.25, "nose/nose-scale-vert-incr": 0.35,
        "eyebrows/eyebrows-angle-up": 0.5, "chin/chin-bones-incr": 0.4, "mouth/mouth-scale-vert-decr": 0.3},
        rougeur=0.35, rides=0.2, sourcils=0.95),
    "h4": dict(homme=True, vieux=0.80, origines={"caucasian": 1.0}, details={
        "head/head-rectangular": 0.6, "head/head-fat-decr": 0.7, "cheek/cheek-volume-decr": 0.7, "cheek/cheek-bones-incr": 0.5,
        "nose/nose-scale-vert-incr": 0.4, "nose/nose-point-down": 0.35, "eyes/eye-bag-incr": 0.7, "ears/ear-scale-incr": 0.35,
        "mouth/mouth-upperlip-volume-decr": 0.6, "mouth/mouth-angles-down": 0.3, "eyes/eye-eyefold-down": 0.6},
        rougeur=0.8, rides=0.95, sourcils=1.0,
        cicatrices=[((-0.047, -0.020), (-0.030, -0.062), 0.0016)]),
    "h5": dict(homme=True, vieux=0.18, origines={"caucasian": 0.6, "african": 0.2, "asian": 0.2}, details={
        "head/head-oval": 0.4, "nose/nose-hump-incr": 0.8, "nose/nose-scale-depth-incr": 0.5, "nose/nose-point-down": 0.3,
        "eyebrows/eyebrows-trans-forward": 0.4, "eyes/eye-scale-incr": 0.35, "chin/chin-triangle": 0.3, "eyes/eye-bag-incr": 0.35},
        rougeur=0.3, rides=0.2, sourcils=1.35),
    "h6": dict(homme=True, vieux=0.0, origines={"caucasian": 1.0}, details={
        "head/head-invertedtriangular": 0.7, "head/head-fat-decr": 0.3, "chin/chin-width-decr": 0.4, "nose/nose-point-up": 0.45,
        "nose/nose-scale-horiz-decr": 0.3, "ears/ear-wing-incr": 0.7, "ears/ear-scale-incr": 0.2, "mouth/mouth-scale-horiz-decr": 0.25,
        "forehead/forehead-scale-vert-incr": 0.35, "eyes/eye-trans-out": 0.25},
        rougeur=0.9, rides=0.0, sourcils=0.75, rousseur=1.0),
    "h7": dict(homme=True, vieux=0.60, origines={"african": 1.0}, details={
        "head/head-square": 0.5, "head/head-fat-incr": 0.35, "nose/nose-volume-incr": 0.5, "nose/nose-nostrils-width-incr": 0.4,
        "forehead/forehead-nubian-incr": 0.35, "chin/chin-width-incr": 0.6, "eyes/eye-bag-incr": 0.6, "mouth/mouth-laugh-lines-in": 0.5,
        "neck/neck-double-incr": 0.3},
        rougeur=0.25, rides=0.75, sourcils=0.9,
        cicatrices=[((0.026, 0.052), (0.041, 0.008), 0.0015)]),
    "h8": dict(homme=True, vieux=0.30, origines={"caucasian": 0.5, "asian": 0.5}, details={
        "head/head-round": 0.7, "head/head-fat-incr": 0.55, "cheek/cheek-volume-incr": 0.5, "nose/nose-volume-incr": 0.35,
        "nose/nose-hump-decr": 0.4, "chin/chin-height-decr": 0.3, "neck/neck-double-incr": 0.4, "eyebrows/eyebrows-angle-down": 0.4,
        "mouth/mouth-lowerlip-volume-incr": 0.35},
        rougeur=0.6, rides=0.25, sourcils=1.15),
    # Femmes
    "f1": dict(homme=False, vieux=0.05, origines={"caucasian": 1.0}, details={
        "head/head-oval": 0.6, "chin/chin-width-decr": 0.3, "cheek/cheek-bones-incr": 0.4, "nose/nose-scale-horiz-decr": 0.25,
        "eyes/eye-scale-incr": 0.15, "mouth/mouth-upperlip-volume-incr": 0.25},
        rougeur=0.5, rides=0.0, sourcils=0.8),
    "f2": dict(homme=False, vieux=0.08, origines={"african": 1.0}, details={
        "head/head-diamond": 0.3, "cheek/cheek-bones-incr": 0.7, "nose/nose-scale-vert-incr": 0.2, "chin/chin-prominent-incr": 0.2,
        "eyes/eye-corner2-up": 0.5},
        rougeur=0.2, rides=0.0, sourcils=0.75),
    "f3": dict(homme=False, vieux=0.15, origines={"asian": 1.0}, details={
        "head/head-round": 0.45, "nose/nose-scale-depth-decr": 0.25, "cheek/cheek-volume-incr": 0.3, "mouth/mouth-scale-horiz-decr": 0.2,
        "eyebrows/eyebrows-trans-up": 0.3},
        rougeur=0.45, rides=0.0, sourcils=0.75),
    "f4": dict(homme=False, vieux=0.65, origines={"caucasian": 1.0}, details={
        "head/head-rectangular": 0.5, "head/head-fat-decr": 0.4, "cheek/cheek-bones-incr": 0.6, "nose/nose-hump-incr": 0.4,
        "nose/nose-scale-vert-incr": 0.3, "eyes/eye-bag-incr": 0.5, "mouth/mouth-upperlip-volume-decr": 0.4, "chin/chin-prominent-incr": 0.3,
        "eyes/eye-eyefold-down": 0.4},
        rougeur=0.55, rides=0.7, sourcils=0.75,
        cicatrices=[((0.050, -0.030), (0.022, -0.046), 0.0013)]),
    "f5": dict(homme=False, vieux=0.12, origines={"caucasian": 0.7, "african": 0.15, "asian": 0.15}, details={
        "head/head-oval": 0.3, "nose/nose-hump-incr": 0.7, "nose/nose-scale-depth-incr": 0.35, "eyes/eye-scale-incr": 0.35,
        "mouth/mouth-lowerlip-volume-incr": 0.4, "mouth/mouth-upperlip-volume-incr": 0.3, "chin/chin-triangle": 0.4,
        "eyebrows/eyebrows-angle-up": 0.3},
        rougeur=0.3, rides=0.05, sourcils=1.05),
    "f6": dict(homme=False, vieux=0.0, origines={"caucasian": 1.0}, details={
        "head/head-square": 0.5, "chin/chin-width-incr": 0.45, "chin/chin-cleft-incr": 0.3, "nose/nose-point-up": 0.5,
        "nose/nose-width3-incr": 0.2, "eyes/eye-trans-out": 0.35, "mouth/mouth-scale-horiz-incr": 0.35, "eyes/eye-height2-decr": 0.2},
        rougeur=0.8, rides=0.0, sourcils=0.7, rousseur=0.9),
    "f7": dict(homme=False, vieux=0.25, origines={"african": 0.6, "asian": 0.4}, details={
        "head/head-invertedtriangular": 0.4, "nose/nose-width3-incr": 0.2, "mouth/mouth-cupidsbow-incr": 0.6, "cheek/cheek-inner-decr": 0.4,
        "chin/chin-height-incr": 0.35, "forehead/forehead-nubian-incr": 0.2, "eyes/eye-bag-incr": 0.2},
        rougeur=0.25, rides=0.12, sourcils=0.9),
    "f8": dict(homme=False, vieux=0.45, origines={"asian": 0.6, "caucasian": 0.4}, details={
        "head/head-square": 0.35, "head/head-fat-incr": 0.35, "nose/nose-volume-incr": 0.3, "chin/chin-width-incr": 0.25,
        "eyes/eye-bag-incr": 0.4, "mouth/mouth-laugh-lines-in": 0.4, "eyebrows/eyebrows-trans-down": 0.3, "eyes/eye-eyefold-down": 0.3},
        rougeur=0.45, rides=0.45, sourcils=0.85),
}


def cibles(fiche):
    """Toutes les déformations d'une fiche, côtés gauche et droit écrits en toutes lettres."""
    r = {}
    for nom, p in fiche["details"].items():
        dossier, forme = nom.split("/")
        if dossier in ("eyes", "ears", "cheek"):
            for c in "lr":
                r["%s/%s-%s" % (dossier, c, forme)] = p
        else:
            r[nom] = p
    # Expression calme : paupières un peu tombantes, bouche fermée.
    o = max(fiche["origines"], key=fiche["origines"].get)
    for c in ("left", "right"):
        p = fiche.get("paupieres", 0.0)  # positif : tombantes ; négatif : grand ouvertes
        r["expression/units/%s/eye-%s-%s" % (o, c, "slit" if p > 0 else "opened-up")] = abs(p)
    r["expression/units/%s/mouth-compression" % o] = 0.12
    if fiche["homme"]:
        for c in ("left", "right"):
            r["expression/units/%s/eyebrows-%s-down" % (o, c)] = 0.15
    return r
