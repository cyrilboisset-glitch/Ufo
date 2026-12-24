"""Boîte à outils des modèles 3D (Blender en module Python : pip install bpy).

Toutes les coordonnées sont celles de Godot : x à droite, y vers le haut,
-z vers l'avant. La conversion vers Blender se fait à la toute fin.

Un `Modele` accumule des pièces (sommets, faces, matière, os), puis les assemble,
cuit l'occlusion ambiante dans les couleurs des sommets et exporte en .glb.
"""
import math
import random

import bmesh
import bpy
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

V = Vector
TAU = math.tau


def vec(x, y, z):
    return Vector((x, y, z))


# --- Formes : chacune renvoie (sommets, faces) -----------------------------------------

def superellipse(n_points, rx, ry, exposant=2.0, phase=0.0):
    pts = []
    for i in range(n_points):
        a = TAU * i / n_points + phase
        c, s = math.cos(a), math.sin(a)
        pts.append((math.copysign(abs(c) ** (2 / exposant), c) * rx,
                    math.copysign(abs(s) ** (2 / exposant), s) * ry))
    return pts


def loft(anneaux, ferme_bas=True, ferme_haut=True, ferme=True):
    """Relie des anneaux de même taille par des quadrilatères."""
    n = len(anneaux[0])
    sommets = [p.copy() for a in anneaux for p in a]
    faces = []
    for k in range(len(anneaux) - 1):
        for i in range(n if ferme else n - 1):
            j = (i + 1) % n
            a, b = k * n + i, k * n + j
            c, d = (k + 1) * n + j, (k + 1) * n + i
            faces.append((a, b, c, d))
    for actif, k, inverse in ((ferme_bas, 0, True), (ferme_haut, len(anneaux) - 1, False)):
        if not actif:
            continue
        centre = sum(anneaux[k], Vector()) / n
        ci = len(sommets)
        sommets.append(centre)
        for i in range(n):
            j = (i + 1) % n
            f = (k * n + i, k * n + j, ci)
            faces.append(tuple(reversed(f)) if inverse else f)
    return sommets, faces


def colonne(profil, segments=16, exposant=2.0, centre=(0.0, 0.0), **k):
    """Solide vertical décrit par des tranches (y, rayon_x, rayon_z [, dz [, dx]])."""
    anneaux = []
    for tranche in profil:
        y, rx, rz = tranche[:3]
        dz = tranche[3] if len(tranche) > 3 else 0.0
        dx = tranche[4] if len(tranche) > 4 else 0.0
        anneaux.append([vec(centre[0] + dx + px, y, centre[1] + dz + pz)
                        for px, pz in superellipse(segments, rx, rz, exposant)])
    return orienter(loft(anneaux, **k))


def tube(chemin, rayons, segments=10, exposant=2.0, aplat=1.0, **k):
    """Tube le long d'un chemin ; `rayons` : un par point, `aplat` écrase une section."""
    chemin = [V(p) for p in chemin]
    if not isinstance(rayons, (list, tuple)):
        rayons = [rayons] * len(chemin)
    anneaux = []
    normale = None
    for i, p in enumerate(chemin):
        avant = chemin[min(i + 1, len(chemin) - 1)] - chemin[max(i - 1, 0)]
        avant.normalize()
        if normale is None:
            aide = vec(0, 0, 1) if abs(avant.z) < 0.9 else vec(1, 0, 0)
            normale = avant.cross(aide).normalized()
        else:
            normale = (normale - avant * normale.dot(avant)).normalized()
        binormale = avant.cross(normale)
        anneaux.append([p + normale * px + binormale * py
                        for px, py in superellipse(segments, rayons[i], rayons[i] * aplat, exposant)])
    return orienter(loft(anneaux, **k))


def orienter(forme):
    """Met toutes les normales vers l'extérieur."""
    sommets, faces = forme
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in sommets]
    for f in faces:
        try:
            bm.faces.new([vs[i] for i in f])
        except ValueError:
            pass
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.verts.index_update()
    res = ([v.co.copy() for v in bm.verts], [tuple(v.index for v in f.verts) for f in bm.faces])
    bm.free()
    return res


def boite(taille, centre=(0, 0, 0), biseau=0.02, segments=2, rot=None):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=taille, verts=bm.verts[:])
    b = min(biseau, min(taille) * 0.45)
    if b > 0:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=b, offset_type='OFFSET', segments=segments,
                        profile=0.6, affect='EDGES', clamp_overlap=True)
    bm.verts.index_update()
    sommets = [v.co.copy() for v in bm.verts]
    faces = [tuple(v.index for v in f.verts) for f in bm.faces]
    bm.free()
    return placer((sommets, faces), centre, rot)


def placer(forme, centre=(0, 0, 0), rot=None, echelle=None):
    """Déplace, tourne (angles x, y, z) et met à l'échelle une forme."""
    sommets, faces = forme
    m = Matrix.Identity(3)
    if rot:
        m = (Matrix.Rotation(rot[1], 3, 'Y') @ Matrix.Rotation(rot[0], 3, 'X')
             @ Matrix.Rotation(rot[2], 3, 'Z'))
    c = V(centre)
    res = []
    for p in sommets:
        q = V(p)
        if echelle:
            q = vec(q.x * echelle[0], q.y * echelle[1], q.z * echelle[2])
        res.append(m @ q + c)
    return res, faces


def ellipsoide(rayons, centre=(0, 0, 0), segments=16, rangs=10, deforme=None, rot=None,
               haut=1.0, bas=-1.0):
    """Sphère étirée ; `haut`/`bas` la tronquent (-1 à 1)."""
    anneaux = []
    a0, a1 = math.asin(bas), math.asin(haut)
    for k in range(rangs + 1):
        lat = a0 + (a1 - a0) * k / rangs
        r = max(math.cos(lat), 0.02)
        y = math.sin(lat)
        anneau = []
        for i in range(segments):
            a = TAU * i / segments
            p = vec(math.cos(a) * r * rayons[0], y * rayons[1], math.sin(a) * r * rayons[2])
            if deforme:
                p = deforme(p)
            anneau.append(p)
        anneaux.append(anneau)
    return placer(orienter(loft(anneaux)), centre, rot)


def cylindre(r_bas, r_haut, hauteur, centre=(0, 0, 0), segments=16, rot=None, biseau=0.012):
    h = hauteur / 2.0
    b = min(biseau, hauteur * 0.3, max(r_bas, r_haut) * 0.3)
    profil = [(-h, max(r_bas - b, 0.001), max(r_bas - b, 0.001)), (-h + b, r_bas, r_bas),
              (h - b, r_haut, r_haut), (h, max(r_haut - b, 0.001), max(r_haut - b, 0.001))]
    return placer(colonne(profil, segments), centre, rot)


def tore(rayon, epaisseur, centre=(0, 0, 0), segments=28, section=8, rot=None, arc=TAU):
    anneaux = []
    n = segments + (0 if arc >= TAU else 1)
    for k in range(n):
        a = arc * k / segments
        c = vec(math.cos(a) * rayon, 0, math.sin(a) * rayon)
        radial = c.normalized()
        anneaux.append([c + radial * px + vec(0, 1, 0) * py for px, py in
                        superellipse(section, epaisseur, epaisseur)])
    if arc >= TAU:
        anneaux.append(anneaux[0])
        return placer(orienter(loft(anneaux, False, False)), centre, rot)
    return placer(orienter(loft(anneaux)), centre, rot)


def plan(largeur, hauteur, centre=(0, 0, 0), rot=None, uv_inverse=False):
    """Carte plate (feuillage) dans le plan xz, avec ses UV."""
    w, h = largeur / 2, hauteur / 2
    sommets = [vec(-w, 0, h), vec(w, 0, h), vec(w, 0, -h), vec(-w, 0, -h)]
    return placer((sommets, [(0, 1, 2, 3)]), centre, rot)


def bruiter(forme, amplitude, frequence, graine=0, axe=None):
    """Bosselle une forme le long de ses normales approchées."""
    sommets, faces = forme
    centre = sum(sommets, Vector()) / len(sommets)
    decal = vec(graine * 7.31, graine * 3.77, graine * 5.13)
    normales = [Vector() for _ in sommets]
    for f in faces:
        a, b, c = sommets[f[0]], sommets[f[1]], sommets[f[2]]
        n = (b - a).cross(c - a)
        if n.length > 1e-9:
            n.normalize()
            for i in f:
                normales[i] += n
    res = []
    for p, n in zip(sommets, normales):
        direction = n.normalized() if n.length > 1e-6 else (p - centre).normalized()
        d = noise.fractal(p * frequence + decal, 1.0, 2.0, 3)
        q = p + direction * d * amplitude
        if axe:
            q = vec(q.x if 'x' in axe else p.x, q.y if 'y' in axe else p.y, q.z if 'z' in axe else p.z)
        res.append(q)
    return res, faces


def subdiviser(forme, coupes=1, lisse=0.0):
    sommets, faces = forme
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in sommets]
    for f in faces:
        try:
            bm.faces.new([vs[i] for i in f])
        except ValueError:
            pass
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=coupes, use_grid_fill=True, smooth=lisse)
    bm.verts.index_update()
    res = ([v.co.copy() for v in bm.verts], [tuple(v.index for v in f.verts) for f in bm.faces])
    bm.free()
    return res


def miroir(forme):
    sommets, faces = forme
    return [vec(-p.x, p.y, p.z) for p in sommets], [tuple(reversed(f)) for f in faces]


# --- Poids ------------------------------------------------------------------------

def rigide(os_):
    return lambda p: {os_: 1.0}


def chaine(points, noms, fondu=0.07):
    """Poids répartis le long d'une chaîne d'os : points[i] → points[i+1] = noms[i]."""
    points = [V(p) for p in points]

    def poids(p):
        meilleur, ecart, t_best = 0, 1e9, 0.0
        for i in range(len(noms)):
            a, b = points[i], points[i + 1]
            ab = b - a
            t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
            d = (p - (a + ab * t)).length
            if d < ecart:
                meilleur, ecart, t_best = i, d, t
        i = meilleur
        a, b = points[i], points[i + 1]
        long = (b - a).length
        s = t_best * long
        if i > 0 and s < fondu:
            k = 0.5 + 0.5 * s / fondu
            return {noms[i]: k, noms[i - 1]: 1 - k}
        if i < len(noms) - 1 and long - s < fondu:
            k = 0.5 + 0.5 * (long - s) / fondu
            return {noms[i]: k, noms[i + 1]: 1 - k}
        return {noms[i]: 1.0}
    return poids


def par_hauteur(paliers):
    """Poids selon y : paliers = [(y, os), ...] du bas vers le haut, fondus entre eux."""
    def poids(p):
        if p.y <= paliers[0][0]:
            return {paliers[0][1]: 1.0}
        for (y0, n0), (y1, n1) in zip(paliers, paliers[1:]):
            if p.y <= y1:
                t = (p.y - y0) / max(y1 - y0, 1e-6)
                return {n0: 1 - t, n1: t} if n0 != n1 else {n0: 1.0}
        return {paliers[-1][1]: 1.0}
    return poids


# --- Modèle -------------------------------------------------------------------------

class Modele:
    def __init__(self, nom):
        self.nom = nom
        self.pieces = []  # (objet, matière, sommets, faces, poids, lisse, teinte, uv)
        self.os = []  # (nom, tête, queue, parent)

    def os_(self, nom, tete, queue, parent=None):
        self.os.append((nom, V(tete), V(queue), parent))

    def ajouter(self, matiere, forme, poids=None, lisse=True, teinte=1.0, objet="corps", uv=None):
        sommets, faces = forme
        self.pieces.append((objet, matiere, sommets, faces, poids, lisse, teinte, uv))

    # -- assemblage ------------------------------------------------------------
    def _occlusion(self, rayons=20, portee=0.6, force=0.85, sol=True):
        tous, tris = [], []
        for _, matiere, sommets, faces, *_ in self.pieces:
            if matiere in ("sapin", "feuillage", "palme", "vitre"):
                continue
            base = len(tous)
            tous.extend(sommets)
            tris.extend([tuple(base + i for i in f) for f in faces])
        if sol and tous:
            y = min(p.y for p in tous) - 0.01
            base = len(tous)
            tous.extend([vec(-6, y, -6), vec(6, y, -6), vec(6, y, 6), vec(-6, y, 6)])
            tris.append((base, base + 3, base + 2, base + 1))
        arbre = BVHTree.FromPolygons(tous, tris) if tris else None
        rng = random.Random(7)
        directions = []
        while len(directions) < rayons:
            d = vec(rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))
            if 0.1 < d.length <= 1:
                directions.append(d.normalized())

        def calcul(p, n):
            if arbre is None:
                return 1.0
            touches = 0.0
            total = 0.0
            depart = p + n * 0.006
            for d in directions:
                c = d.dot(n)
                if c < 0:
                    d, c = -d, -c
                c = max(c, 0.15)
                total += c
                point, _, _, dist = arbre.ray_cast(depart, d, portee)
                if point is not None:
                    touches += c * (1.0 - dist / portee * 0.5)
            return max(0.0, 1.0 - force * touches / total)
        return calcul

    def construire(self, occlusion=True, portee=0.6, sol=True, angle_vif=38):
        """Crée les objets Blender. Renvoie la liste des objets à exporter."""
        calcul = self._occlusion(portee=portee, sol=sol) if occlusion else None
        armature = None
        if self.os:
            donnees = bpy.data.armatures.new("squelette")
            armature = bpy.data.objects.new("squelette", donnees)
            bpy.context.scene.collection.objects.link(armature)
            bpy.context.view_layer.objects.active = armature
            bpy.ops.object.mode_set(mode='EDIT')
            for nom, tete, queue, parent in self.os:
                o = donnees.edit_bones.new(nom)
                o.head = _bl(tete)
                o.tail = _bl(queue)
                if parent:
                    o.parent = donnees.edit_bones[parent]
            bpy.ops.object.mode_set(mode='OBJECT')
        objets = {}
        for piece in self.pieces:
            objets.setdefault(piece[0], []).append(piece)
        resultat = [armature] if armature else []
        for nom_objet, pieces in objets.items():
            sommets, faces, mats_f, lisses, couleurs, poids, uvs = [], [], [], [], [], [], []
            matieres = []
            for _, matiere, ss, ff, pds, lisse, teinte, uv in pieces:
                base = len(sommets)
                if matiere not in matieres:
                    matieres.append(matiere)
                normales = [Vector() for _ in ss]
                for f in ff:
                    n = (ss[f[1]] - ss[f[0]]).cross(ss[f[2]] - ss[f[0]])
                    if len(f) > 3:
                        n += (ss[f[2]] - ss[f[0]]).cross(ss[f[3]] - ss[f[0]])
                    for i in f:
                        normales[i] += n
                for p, n in zip(ss, normales):
                    n = n.normalized() if n.length > 1e-12 else vec(0, 1, 0)
                    ao = calcul(p, n) if calcul and matiere not in ("sapin", "feuillage", "palme", "vitre") else 1.0
                    t = teinte(p) if callable(teinte) else teinte
                    ao *= t
                    sommets.append(p)
                    couleurs.append(ao)
                    poids.append(pds(p) if pds else None)
                for fi, f in enumerate(ff):
                    faces.append(tuple(base + i for i in f))
                    mats_f.append(matieres.index(matiere))
                    lisses.append(lisse)
                    # Des UV communs, ou une liste par face.
                    uvs.append(uv[fi] if uv and isinstance(uv[0], list) else uv)
            me = bpy.data.meshes.new(nom_objet)
            me.from_pydata([_bl(p) for p in sommets], [], faces)
            me.update()
            for matiere in matieres:
                me.materials.append(_matiere(matiere))
            for i, f in enumerate(me.polygons):
                f.material_index = mats_f[i]
                f.use_smooth = lisses[i]
            me.set_sharp_from_angle(angle=math.radians(angle_vif))
            col = me.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT')
            for i, c in enumerate(couleurs):
                col.data[i].color = (c, c, c, 1.0)
            me.color_attributes.active_color_index = 0
            me.color_attributes.render_color_index = 0
            couche = me.uv_layers.new(name="UVMap")
            for i, f in enumerate(me.polygons):
                if uvs[i]:
                    for j, boucle in enumerate(f.loop_indices):
                        couche.data[boucle].uv = uvs[i][j]
                else:
                    # Projection sur la face la plus proche d'un cube, en mètres.
                    points = [sommets[v] for v in f.vertices]
                    n = (points[1] - points[0]).cross(points[2] - points[0])
                    ax = max(range(3), key=lambda k: abs(n[k]))
                    a, b = [(2, 1), (0, 2), (0, 1)][ax]
                    for j, boucle in enumerate(f.loop_indices):
                        couche.data[boucle].uv = (points[j][a], points[j][b])
            ob = bpy.data.objects.new(nom_objet, me)
            bpy.context.scene.collection.objects.link(ob)
            if armature and any(poids):
                groupes = {}
                for i, pds in enumerate(poids):
                    for os_nom, w in (pds or {}).items():
                        if w > 0.001:
                            if os_nom not in groupes:
                                groupes[os_nom] = ob.vertex_groups.new(name=os_nom)
                            groupes[os_nom].add([i], w, 'REPLACE')
                ob.parent = armature
                m = ob.modifiers.new("squelette", 'ARMATURE')
                m.object = armature
            resultat.append(ob)
        return resultat

    def exporter(self, dossier, **k):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        self.construire(**k)
        bpy.ops.export_scene.gltf(
            filepath=f"{dossier}/{self.nom}.glb", export_format='GLB', export_yup=True,
            export_skins=True, export_animations=False, export_apply=False,
            export_vertex_color='ACTIVE', export_materials='EXPORT', export_tangents=False)
        sommets = sum(len(p[2]) for p in self.pieces)
        print(f"  {self.nom} : {sommets} sommets", flush=True)


def _bl(p):
    return (p.x, -p.z, p.y)


def _matiere(nom):
    m = bpy.data.materials.get(nom)
    if m is None:
        m = bpy.data.materials.new(nom)
        m.use_nodes = True
    return m
