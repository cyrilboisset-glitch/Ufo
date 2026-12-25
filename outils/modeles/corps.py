"""Corps humains réalistes, tirés du maillage de base MakeHuman (CC0, paquet Python `anny`).

Repère du jeu : x à droite du personnage, y en haut, -z devant, en mètres.
Le dossier des données (anny/data/mpfb2) est donné par la variable VIGIE_CORPS.
"""
import gzip
import json
import os

import numpy as np

DONNEES = os.environ.get("VIGIE_CORPS", "")

# Os du jeu et os d'origine dont ils reprennent les poids.
OS = {
    "bassin": ["Root", "pelvis"], "colonne": ["spine_01", "spine_02"], "poitrine": ["spine_03"],
    "cou": ["neck_01"], "tete": ["head"],
}
for _c, _s in (("D", "r"), ("G", "l")):
    OS["poitrine"] = OS["poitrine"] + ["clavicle_" + _s]
    OS["bras" + _c] = ["upperarm_" + _s]
    OS["avant" + _c] = ["lowerarm_" + _s]
    OS["main" + _c] = ["hand_" + _s] + [d + "_0%d_" % k + _s for d in ("thumb", "index", "middle", "ring", "pinky")
                                        for k in (1, 2, 3)]
    OS["cuisse" + _c] = ["thigh_" + _s]
    OS["tibia" + _c] = ["calf_" + _s]
    OS["pied" + _c] = ["foot_" + _s, "ball_" + _s]
NOMS_OS = list(OS)
PARENTS = {"colonne": "bassin", "poitrine": "colonne", "cou": "poitrine", "tete": "cou"}
for _c in "DG":
    PARENTS.update({"bras" + _c: "poitrine", "avant" + _c: "bras" + _c, "main" + _c: "avant" + _c,
                    "cuisse" + _c: "bassin", "tibia" + _c: "cuisse" + _c, "pied" + _c: "tibia" + _c})

_cache = {}


def _lire_base():
    if "base" in _cache:
        return _cache["base"]
    v, vt, faces, uvs, groupes = [], [], [], [], []
    g = ""
    with open(os.path.join(DONNEES, "3dobjs/base.obj")) as f:
        for l in f:
            if l.startswith("v "):
                v.append([float(a) for a in l.split()[1:4]])
            elif l.startswith("vt "):
                vt.append([float(a) for a in l.split()[1:3]])
            elif l.startswith("g "):
                g = l.split()[1]
            elif l.startswith("f "):
                p = [q.split("/") for q in l.split()[1:]]
                faces.append([int(q[0]) - 1 for q in p])
                uvs.append([int(q[1]) - 1 if len(q) > 1 and q[1] else 0 for q in p])
                groupes.append(g)
    _cache["base"] = (np.array(v), np.array(vt), faces, uvs, groupes)
    return _cache["base"]


def cible(chemin):
    """Une déformation : (indices, décalages)."""
    if chemin not in _cache:
        i, d = [], []
        with gzip.open(os.path.join(DONNEES, "targets", chemin + ".target.gz"), "rt") as f:
            for l in f:
                p = l.split()
                if len(p) == 4 and not l.startswith("#"):
                    i.append(int(p[0]))
                    d.append([float(a) for a in p[1:]])
        _cache[chemin] = (np.array(i, int), np.array(d).reshape(-1, 3))
    return _cache[chemin]


def _paire(x, bas, milieu, haut):
    """Mélange de trois réglages autour de 0,5."""
    if x < 0.5:
        return [(bas, 1 - 2 * x), (milieu, 2 * x)]
    return [(milieu, 2 - 2 * x), (haut, 2 * x - 1)]


class Corps:
    """Un corps complet, avec articulations et poids."""

    def __init__(self, homme=1.0, muscle=0.7, poids=0.5, vieux=0.0, taille=1.80, origines=None, details=None,
                 plie=1.0):
        base, self.vt, self.faces, self.uvs, self.groupes = _lire_base()
        v = base.copy()
        genre = [("male", homme), ("female", 1 - homme)]
        age = [("young", 1 - vieux), ("old", vieux)]
        for gn, gp in genre:
            for an, ap in age:
                for on, op in (origines or {"caucasian": 1.0}).items():
                    self._ajouter(v, "macrodetails/%s-%s-%s" % (on, gn, an), gp * ap * op)
                for mn, mp in _paire(muscle, "minmuscle", "averagemuscle", "maxmuscle"):
                    for wn, wp in _paire(poids, "minweight", "averageweight", "maxweight"):
                        self._ajouter(v, "macrodetails/universal-%s-%s-%s-%s" % (gn, an, mn, wn), gp * ap * mp * wp)
        for nom, p in (details or {}).items():
            self._ajouter(v, nom, p)
        v = v * np.array([-1.0, 1.0, -1.0])
        with open(os.path.join(DONNEES, "mesh_metadata/basemesh_vertex_groups.json")) as f:
            self.vgroupes = json.load(f)
        corps = v[:13380]
        k = taille / (corps[:, 1].max() - corps[:, 1].min())
        v = (v - np.array([0, corps[:, 1].min(), 0])) * k
        self.v = v
        self._articulations()
        self._poids()
        dz = self.j["bassin"][2]
        self.v[:, 2] -= dz
        for n in self.j:
            self.j[n] = self.j[n] - np.array([0, 0, dz])
        for n in self.bouts:
            self.bouts[n] = self.bouts[n] - np.array([0, 0, dz])
        if plie:
            self._plier_doigts(plie)

    def _ajouter(self, v, chemin, p):
        if p > 0.0005:
            i, d = cible(chemin)
            v[i] += d * p

    def _cube(self, nom):
        idx = self.vgroupes[nom]
        plats = []
        for a in idx:
            if isinstance(a, (list, tuple)):
                plats.extend(range(a[0], a[1] + 1))
            else:
                plats.append(a)
        return self.v[plats].mean(axis=0)

    def _articulations(self):
        with open(os.path.join(DONNEES, "rigs/standard/rig.game_engine.json")) as f:
            rig = json.load(f)
        self.orig = {}
        for n, o in rig.items():
            def bout(b):
                if b["strategy"] == "CUBE":
                    return self._cube(b["cube_name"])
                return self.v[b["vertex_indices"]].mean(axis=0)
            self.orig[n] = (bout(o["head"]), bout(o["tail"]))
        o = self.orig
        self.j = {"bassin": o["pelvis"][0], "colonne": o["spine_01"][0], "poitrine": o["spine_03"][0],
                  "cou": o["neck_01"][0], "tete": o["head"][0]}
        self.bouts = {"bassin": o["pelvis"][1], "colonne": o["spine_03"][0], "poitrine": o["neck_01"][0],
                      "cou": o["head"][0], "tete": o["head"][1]}
        for c, s in (("D", "r"), ("G", "l")):
            self.j["bras" + c], self.bouts["bras" + c] = o["upperarm_" + s]
            self.j["avant" + c], self.bouts["avant" + c] = o["lowerarm_" + s]
            self.j["main" + c], self.bouts["main" + c] = o["hand_" + s][0], o["middle_01_" + s][0]
            self.j["cuisse" + c], self.bouts["cuisse" + c] = o["thigh_" + s]
            self.j["tibia" + c], self.bouts["tibia" + c] = o["calf_" + s]
            self.j["pied" + c], self.bouts["pied" + c] = o["foot_" + s]
        self.j = {k: np.array(a) for k, a in self.j.items()}
        self.bouts = {k: np.array(a) for k, a in self.bouts.items()}

    def _poids(self):
        with open(os.path.join(DONNEES, "rigs/standard/weights.game_engine.json")) as f:
            w = json.load(f)["weights"]
        n = len(self.v)
        self.w = np.zeros((n, len(NOMS_OS)))
        self.w_orig = w
        for k, os_ in enumerate(NOMS_OS):
            for o in OS[os_]:
                for i, p in w.get(o, []):
                    self.w[i, k] += p
        s = self.w.sum(axis=1, keepdims=True)
        self.w = np.where(s > 0, self.w / np.maximum(s, 1e-9), 0)
        self.w[s[:, 0] <= 0, 0] = 1.0

    def _plier_doigts(self, force):
        """Main à demi fermée, prête à tenir une arme."""
        for s in "rl":
            signe = 1.0 if s == "r" else -1.0
            main = self.orig["hand_" + s][0]
            index, petit = self.orig["index_01_" + s][0], self.orig["pinky_01_" + s][0]
            travers = petit - index
            travers /= np.linalg.norm(travers)
            for d, angles in (("index", (0.75, 0.85, 0.5)), ("middle", (0.95, 0.95, 0.6)), ("ring", (1.0, 1.0, 0.6)),
                              ("pinky", (1.0, 1.0, 0.6)), ("thumb", (0.15, 0.35, 0.35))):
                for k in (1, 2, 3):
                    os_ = ["%s_0%d_%s" % (d, a, s) for a in range(k, 4)]
                    pivot = self.orig["%s_0%d_%s" % (d, k, s)][0].copy()
                    axe = travers
                    if d == "thumb":
                        long_ = self.orig["thumb_03_" + s][1] - pivot
                        axe = np.cross(long_, self.orig["middle_02_" + s][0] - pivot)
                        axe /= max(np.linalg.norm(axe), 1e-9)
                        a = angles[k - 1] * force
                    else:
                        a = angles[k - 1] * force * signe * -1.0
                    r = rotation(axe, a)
                    w = np.zeros(len(self.v))
                    for o in os_:
                        for i, p in self.w_orig.get(o, []):
                            w[i] += p
                    m = w > 0
                    q = (self.v[m] - pivot) @ r.T + pivot
                    self.v[m] += (q - self.v[m]) * np.minimum(w[m], 1.0)[:, None]
                    for o in os_:
                        h, t = self.orig[o]
                        self.orig[o] = ((h - pivot) @ r.T + pivot, (t - pivot) @ r.T + pivot)

    def partie(self, groupes, garder=None):
        """Sous-maillage : (sommets, faces, uv par coin, indices d'origine)."""
        faces, uv = [], []
        for f, t, g in zip(self.faces, self.uvs, self.groupes):
            if g in groupes and (garder is None or garder(f)):
                faces.append(f)
                uv.append(t)
        utiles = sorted({i for f in faces for i in f})
        n = {a: b for b, a in enumerate(utiles)}
        return self.v[utiles], [[n[i] for i in f] for f in faces], [[self.vt[i] for i in t] for t in uv], np.array(utiles)


def rotation(axe, a):
    x, y, z = axe
    c, s = np.cos(a), np.sin(a)
    t = 1 - c
    return np.array([[t * x * x + c, t * x * y - s * z, t * x * z + s * y],
                     [t * x * y + s * z, t * y * y + c, t * y * z - s * x],
                     [t * x * z - s * y, t * y * z + s * x, t * z * z + c]])
