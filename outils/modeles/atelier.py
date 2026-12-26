"""Atelier des personnages : pièces en haute définition, tissus simulés, plaques taillées sur le
corps, puis cuisson (normales, couleurs, matières) sur un maillage léger à texture unique.

Coordonnées du jeu partout (x à droite, y en haut, -z devant) ; la conversion vers Blender se fait
dans objet() et se défait dans lire().
"""
import math
import os
import time

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree


def B(p):
    return Vector((p[0], -p[2], p[1]))


def J(p):
    return Vector((p[0], p[2], -p[1]))


def raz():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def objet(nom, sommets, faces, lisse=True):
    me = bpy.data.meshes.new(nom)
    me.from_pydata([B(p) for p in sommets], [], [tuple(f) for f in faces])
    me.validate()
    if lisse:
        me.shade_smooth()
    o = bpy.data.objects.new(nom, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def lire(o):
    """Sommets (repère du jeu) et faces d'un objet."""
    n = len(o.data.vertices)
    c = np.empty(n * 3)
    o.data.vertices.foreach_get("co", c)
    c = c.reshape(-1, 3)
    return np.stack([c[:, 0], c[:, 2], -c[:, 1]], axis=1), [tuple(p.vertices) for p in o.data.polygons]


def copie(o, nom=None):
    q = o.copy()
    q.data = o.data.copy()
    if nom:
        q.name = nom
    bpy.context.scene.collection.objects.link(q)
    return q


def supprimer(*objets):
    for o in objets:
        bpy.data.objects.remove(o, do_unlink=True)


def appliquer(o):
    """Fige les modificateurs."""
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
    vieux = o.data
    o.modifiers.clear()
    o.data = me
    if vieux.users == 0:
        bpy.data.meshes.remove(vieux)
    return o


def mod(o, type_, **reglages):
    m = o.modifiers.new(type_, type_)
    for k, v in reglages.items():
        setattr(m, k, v)
    return m


def subdiviser(o, n=1, simple=False):
    mod(o, "SUBSURF", levels=n, render_levels=n, subdivision_type="SIMPLE" if simple else "CATMULL_CLARK")
    return appliquer(o)


def remailler(o, taille, lissage=0):
    mod(o, "REMESH", mode="VOXEL", voxel_size=taille, use_smooth_shade=True)
    if lissage:
        mod(o, "CORRECTIVE_SMOOTH" if False else "SMOOTH", factor=0.5, iterations=lissage)
    appliquer(o)
    o.data.shade_smooth()
    return o


def lisser(o, n, facteur=0.5):
    mod(o, "SMOOTH", factor=facteur, iterations=n)
    return appliquer(o)


def alleger(o, triangles):
    me = o.data
    me.calc_loop_triangles()
    n = len(me.loop_triangles)
    if n > triangles:
        mod(o, "DECIMATE", ratio=triangles / n, use_collapse_triangulate=True)
        appliquer(o)
    o.data.shade_smooth()
    return o


def deplacer(o, f):
    """Déplace chaque sommet : f(point, normale) -> point, en repère du jeu."""
    me = o.data
    pts = [f(J(v.co), J(v.normal)) for v in me.vertices]
    for v, p in zip(me.vertices, pts):
        v.co = B(p)
    me.update()
    return o


def gonfler(o, d):
    if callable(d):
        return deplacer(o, lambda p, n: p + n * d(p))
    return deplacer(o, lambda p, n: p + n * d)


def couper(o, plans):
    """Garde la part située du côté des normales : plans = [(point, normale), ...]."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    for p, n in plans:
        geo = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=geo, dist=1e-5, plane_co=B(p), plane_no=B(n), clear_inner=True)
    bm.to_mesh(o.data)
    bm.free()
    o.data.update()
    return o


def retirer(o, dedans):
    """Retire les sommets pour lesquels dedans(position) est vrai."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if dedans(J(v.co))], context="VERTS")
    bm.to_mesh(o.data)
    bm.free()
    o.data.update()
    return o


def ilot(o, point):
    """Ne garde que le morceau le plus proche d'un point."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    reste = set(bm.verts)
    ilots = []
    while reste:
        pile = [reste.pop()]
        groupe = set(pile)
        while pile:
            for e in pile.pop().link_edges:
                for v in e.verts:
                    if v not in groupe:
                        groupe.add(v)
                        reste.discard(v)
                        pile.append(v)
        ilots.append(groupe)
    c = B(point)
    if len(ilots) > 1:
        garde = min(ilots, key=lambda g: min((v.co - c).length for v in g))
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v not in garde], context="VERTS")
    bm.to_mesh(o.data)
    bm.free()
    return o


def arbre(o):
    dg = bpy.context.evaluated_depsgraph_get()
    return BVHTree.FromObject(o, dg)


def tissu(o, corps, epingles, ampleur=0.1, images=30, raideur=0.5, gravite=0.6, qualite=5, epaisseur=0.004):
    """Simule un vêtement : le tissu, trop grand, se plisse sur le corps. epingles(p) -> 0..1."""
    sc = bpy.context.scene
    g = o.vertex_groups.new(name="epingles")
    for v in o.data.vertices:
        w = epingles(J(v.co))
        if w > 0:
            g.add([v.index], w, "REPLACE")
    col = mod(corps, "COLLISION")
    corps.collision.thickness_outer = epaisseur
    corps.collision.cloth_friction = 12
    m = o.modifiers.new("tissu", "CLOTH")
    s = m.settings
    s.quality = qualite
    s.mass = 0.35
    s.tension_stiffness = s.compression_stiffness = 14
    s.shear_stiffness = 6
    s.bending_stiffness = raideur
    s.tension_damping = s.compression_damping = 8
    s.air_damping = 2.5
    s.shrink_min = -ampleur
    s.vertex_group_mass = "epingles"
    s.effector_weights.gravity = gravite
    m.collision_settings.distance_min = epaisseur
    m.collision_settings.collision_quality = 2
    m.collision_settings.use_self_collision = False
    m.point_cache.frame_start = 1
    m.point_cache.frame_end = images
    sc.frame_end = images
    for i in range(1, images + 1):
        sc.frame_set(i)
    appliquer(o)
    corps.modifiers.remove(col)
    o.vertex_groups.clear()
    return o


# --- Pièces d'équipement ------------------------------------------------------------------

def rayon(ab, origine, direction):
    """Premier point touché : (point, normale) en repère du jeu, ou None."""
    p, n, _, _ = ab.ray_cast(B(origine), B(direction).normalized())
    return (J(p), J(n)) if p is not None else None


def proche(ab, p):
    q, n, _, _ = ab.find_nearest(B(p))
    return J(q), J(n)


def repere(point, dehors, haut=(0, 1, 0)):
    """Matrice d'une pièce posée : x à droite, y en haut, z vers l'extérieur."""
    z = Vector(dehors).normalized()
    x = Vector(haut).cross(z).normalized()
    y = z.cross(x)
    m = Matrix((x, y, z)).transposed().to_4x4()
    m.translation = Vector(point)
    return m


def transformer(forme, m):
    s, f = forme
    return [m @ Vector(p) for p in s], f


def reunir(nom, formes):
    s, f = [], []
    for a, b in formes:
        k = len(s)
        s.extend(a)
        f.extend(tuple(i + k for i in q) for q in b)
    return objet(nom, s, f)


def coquille(source, plans, decal, epaisseur, arrondi=0.0022, lissage=12, triangles=260, nom="plaque", ilot_=None):
    """Plaque épousant le corps, découpée par des plans. Renvoie (haute définition, légère)."""
    o = copie(source, nom)
    if lissage:
        lisser(o, lissage)
    gonfler(o, decal)
    couper(o, plans)
    if ilot_ is not None:
        ilot(o, ilot_)
    mod(o, "SOLIDIFY", thickness=epaisseur, offset=1.0, use_even_offset=False)
    appliquer(o)
    ld = alleger(copie(o, nom + "_l"), triangles)
    hd = remailler(o, arrondi, 3)
    return hd, ld


def souple(forme, force=0.0016, frequence=38.0, graine=0.0, subdivisions=2):
    """Haute définition d'une pièce souple : gonflée et froissée."""
    o = objet("souple", *forme)
    subdiviser(o, subdivisions)
    dec = Vector((graine, graine * 1.7, -graine))

    def f(p, n):
        q = p * frequence + dec
        return p + n * (noise.noise(q) * force + noise.noise(q * 2.3) * force * 0.45)
    return deplacer(o, f)


def ruban(ab, points, largeur, epaisseur, pas=0.02, ecart=0.002, normale=None):
    """Sangle plaquée sur la surface `ab`, le long de points approximatifs."""
    pts = [Vector(p) for p in points]
    fins = []
    for a, b in zip(pts[:-1], pts[1:]):
        n = max(1, int((b - a).length / pas))
        fins += [a.lerp(b, k / n) for k in range(n)]
    fins.append(pts[-1])
    colles = []
    for p in fins:
        q, n = proche(ab, p)
        if (p - q).dot(n) < 0:
            n = n
        colles.append((q + n * ecart, n if normale is None else Vector(normale)))
    s, f = [], []
    for i, (p, n) in enumerate(colles):
        t = (colles[min(i + 1, len(colles) - 1)][0] - colles[max(i - 1, 0)][0]).normalized()
        d = t.cross(n).normalized() * largeur / 2
        s += [p - d, p + d, p + d + n * epaisseur, p - d + n * epaisseur]
    for i in range(len(colles) - 1):
        a, b = i * 4, i * 4 + 4
        for k in range(4):
            f.append((b + k, b + (k + 1) % 4, a + (k + 1) % 4, a + k))
    f.append((0, 1, 2, 3))
    k = len(s) - 4
    f.append((k + 3, k + 2, k + 1, k))
    return s, f


def sangle(base, dessus, points, largeur, epaisseur, pas=0.012, ecart=0.004, marge=0.075, garder=3):
    """Sangle large : elle suit le corps lissé `base` et passe au-dessus des plis de `dessus`.
    Renvoie (haute définition, légère) ; la légère garde un anneau sur `garder`."""
    pts = [Vector(p) for p in points]
    fins = []
    for a, b in zip(pts[:-1], pts[1:]):
        n = max(1, int((b - a).length / pas))
        fins += [a.lerp(b, k / n) for k in range(n)]
    fins.append(pts[-1])

    def adoucir(l, passes):
        for _ in range(passes):
            l = [l[0]] + [(l[i - 1] + l[i] * 2 + l[i + 1]) / 4 for i in range(1, len(l) - 1)] + [l[-1]]
        return l
    colles = [proche(base, p) for p in adoucir(fins, 6)]
    q = adoucir([c[0] for c in colles], 4)
    n = [v.normalized() for v in adoucir([c[1] for c in colles], 10)]
    m = len(q)
    d = [(q[min(i + 1, m - 1)] - q[max(i - 1, 0)]).normalized().cross(n[i]).normalized() for i in range(m)]
    d = [v.normalized() for v in adoucir(d, 6)]
    haut = []
    for i in range(m):
        h = 0.0
        for e in (-0.48, -0.24, 0.0, 0.24, 0.48):
            o = q[i] + d[i] * largeur * e
            r = rayon(dessus, o + n[i] * 0.12, -n[i])
            if r is not None and 0 < (r[0] - o).dot(n[i]) < marge:
                h = max(h, (r[0] - o).dot(n[i]))
        haut.append(h)
    haut = adoucir([max(haut[max(0, i - 2):i + 3]) for i in range(m)], 6)
    c = [q[i] + n[i] * (haut[i] + ecart) for i in range(m)]

    def forme(rangs):
        s, f = [], []
        for i in rangs:
            for e, k in ((-0.5, 0.0), (0.5, 0.0), (0.5, 0.75), (0.42, 1.0), (-0.42, 1.0), (-0.5, 0.75)):
                s.append(c[i] + d[i] * largeur * e + n[i] * epaisseur * k)
        for i in range(len(rangs) - 1):
            a, b = i * 6, i * 6 + 6
            for k in range(6):
                f.append((b + k, b + (k + 1) % 6, a + (k + 1) % 6, a + k))
        f.append(tuple(range(6)))
        k = len(s) - 6
        f.append(tuple(range(k + 5, k - 1, -1)))
        return s, f
    legers = list(range(0, m - 1, garder)) + [m - 1]
    return forme(range(m)), forme(legers)


def dome(rayons, centre, bas, segments=56, rangs=22, deforme=None):
    """Calotte de casque ; bas(azimut) donne la latitude du bord (0 : devant, pi : derrière)."""
    s, f = [], []
    for k in range(rangs + 1):
        for i in range(segments):
            a = math.tau * i / segments
            lat = bas(a) + (math.pi / 2 * 0.985 - bas(a)) * k / rangs
            p = Vector((math.sin(a) * math.cos(lat) * rayons[0], math.sin(lat) * rayons[1],
                        -math.cos(a) * math.cos(lat) * rayons[2]))
            if deforme:
                p = deforme(p)
            s.append(p + Vector(centre))
    for k in range(rangs):
        for i in range(segments):
            j = (i + 1) % segments
            f.append((k * segments + i, (k + 1) * segments + i, (k + 1) * segments + j, k * segments + j))
    s.append(sum(s[-segments:], Vector()) / segments)
    for i in range(segments):
        f.append((rangs * segments + i, len(s) - 1, rangs * segments + (i + 1) % segments))
    return s, f


# --- Matières de cuisson ----------------------------------------------------------------------

def _mode():
    g = bpy.data.node_groups.get("MODE")
    if g is None:
        g = bpy.data.node_groups.new("MODE", "ShaderNodeTree")
        g.interface.new_socket("mode", in_out="OUTPUT", socket_type="NodeSocketFloat")
        v = g.nodes.new("ShaderNodeValue")
        v.name = "v"
        s = g.nodes.new("NodeGroupOutput")
        g.links.new(v.outputs[0], s.inputs[0])
    return g


class Noeuds:
    """Écriture courte des réseaux de nœuds."""

    def __init__(self, nom):
        self.m = bpy.data.materials.new(nom)
        self.m.use_nodes = True
        self.t = self.m.node_tree
        self.t.nodes.clear()

    def n(self, type_, *entrees, sortie=0, **props):
        o = self.t.nodes.new("ShaderNode" + type_)
        nommees = {}
        for k, v in props.items():
            if hasattr(o, k):
                setattr(o, k, v)
            else:
                nommees[k] = v
        for k, v in list(enumerate(entrees)) + list(nommees.items()):
            if v is None:
                continue
            e = o.inputs[k.replace("_", " ") if isinstance(k, str) else k]
            if hasattr(v, "links"):
                self.t.links.new(v, e)
            else:
                e.default_value = (*v, 1.0) if isinstance(v, tuple) and len(v) == 3 and e.type == "RGBA" else v
        return o.outputs[sortie] if len(o.outputs) else o

    def math(self, op, a, b=0.0, c=0.0, borne=False):
        return self.n("Math", a, b, c, operation=op, use_clamp=borne)

    def lisse(self, x, a, b):
        """Passage progressif de 0 à 1 entre a et b."""
        return self.n("MapRange", x, a, b, 0.0, 1.0, interpolation_type="SMOOTHSTEP", clamp=True)

    def melange(self, f, a, b, mode="MIX"):
        o = self.t.nodes.new("ShaderNodeMix")
        o.data_type = "RGBA"
        o.blend_type = mode
        o.clamp_factor = True
        for e, v in ((o.inputs[0], f), (o.inputs[6], a), (o.inputs[7], b)):
            if hasattr(v, "links"):
                self.t.links.new(v, e)
            else:
                e.default_value = v if not isinstance(v, tuple) else (*v[:3], 1.0)
        return o.outputs[2]

    def bruit(self, echelle, detail=4.0, rugosite=0.55, vecteur=None, distorsion=0.0):
        if vecteur is None:
            vecteur = self.n("TexCoord", sortie=3)
        return self.n("TexNoise", vecteur, Scale=echelle, Detail=detail, Roughness=rugosite, Distortion=distorsion)


def srgb(h):
    """Couleur « #rrggbb » en valeurs linéaires."""
    c = [int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)


def fois(c, k):
    return tuple(x * k for x in c)


def matiere(nom, couleur, rugosite=0.6, metal=0.0, camo=None, camo_echelle=9.0, trame=0.0, trame_force=0.25,
            usure=0.0, usure_couleur=(0.42, 0.43, 0.45), usure_metal=1.0, salete=0.5, terre=0.0, rayures=0.0,
            grain=0.0, variation=0.12, eclaircir=0.0, extra=None, gravure=None):
    """Matière complète : couleur, camouflage, trame du tissu, usure des arêtes, crasse des creux."""
    if nom in bpy.data.materials:
        return bpy.data.materials[nom]
    k = Noeuds(nom)
    pos = k.n("TexCoord", sortie=3)
    coul = tuple(couleur)
    if camo:
        for i, (teinte, seuil) in enumerate(camo):
            dec = k.n("VectorMath", pos, (i * 7.3, i * 3.1, i * 5.7), operation="ADD")
            n = k.bruit(camo_echelle * (1 + 0.18 * i), 3.0, 0.62, dec, 0.6)
            coul = k.melange(k.lisse(n, seuil, seuil + 0.012), coul, teinte)
    grand = k.bruit(7.0, 5.0, 0.6)
    coul = k.melange(1.0, coul, k.n("CombineColor", *[k.n("MapRange", grand, 0.3, 0.7, 1 - variation, 1 + variation)] * 3),
                     "MULTIPLY")
    grave = None
    if gravure is not None:
        from gravure import noeuds
        coul, *grave = noeuds(k, coul, *gravure)
    occ = k.n("AmbientOcclusion", Distance=0.035, samples=3, sortie=1)
    creux = k.math("SUBTRACT", 1.0, occ, borne=True)
    rug = rugosite
    met = metal
    hauteur = None
    if trame:
        v = k.n("VectorMath", pos, (trame, trame, trame), operation="MULTIPLY")
        s = k.n("SeparateXYZ", v)
        x, y, z = s, s.node.outputs[1], s.node.outputs[2]
        a = k.math("SINE", k.math("ADD", x, k.math("MULTIPLY", y, 0.8)))
        b = k.math("SINE", k.math("ADD", z, k.math("MULTIPLY", y, 0.5)))
        hauteur = k.math("MULTIPLY", k.math("MULTIPLY", a, b), trame_force)
    if grain:
        g = k.math("MULTIPLY", k.bruit(260.0, 2.0), grain)
        hauteur = g if hauteur is None else k.math("ADD", hauteur, g)
    if grave:
        g = k.math("MULTIPLY", grave[1], 2.0)
        hauteur = g if hauteur is None else k.math("ADD", hauteur, g)
    if usure:
        geo = k.n("NewGeometry", sortie=1)
        rond = k.n("Bevel", samples=4, Radius=0.0045)
        arete = k.math("SUBTRACT", 1.0, k.n("VectorMath", geo, rond, operation="DOT_PRODUCT", sortie=1))
        n = k.bruit(45.0, 6.0, 0.7)
        force = k.math("MULTIPLY", k.lisse(arete, 0.004, 0.05), k.lisse(n, 0.62 - usure * 0.35, 0.72 - usure * 0.3))
        force = k.math("MULTIPLY", force, k.lisse(occ, 0.45, 0.8), borne=True)
        if rayures:
            v = k.n("Mapping", pos, (0, 0, 0), (0.6, 0.3, 0.9), (14, 160, 30))
            r = k.lisse(k.bruit(3.0, 2.0, 0.5, v), 0.70, 0.76)
            r = k.math("MULTIPLY", r, k.lisse(k.bruit(6.0, 3.0), 0.5, 0.65))
            force = k.math("MAXIMUM", force, k.math("MULTIPLY", r, rayures))
        coul = k.melange(force, coul, usure_couleur)
        rug = k.n("Mix", force, rug, 0.36) if False else k.math("ADD", rugosite, k.math("MULTIPLY", force, 0.33 - rugosite))
        met = k.math("ADD", metal, k.math("MULTIPLY", force, usure_metal - metal))
    if grave:
        coul = k.melange(k.math("MULTIPLY", grave[2], 0.75), coul, (0.20, 0.21, 0.22))
        met = k.math("MAXIMUM", met, k.math("MULTIPLY", grave[2], 0.8))
        coul = k.melange(k.math("MULTIPLY", grave[0], 0.86), coul, (0.012, 0.012, 0.013))
        rug = k.math("ADD", rug, k.math("MULTIPLY", grave[0], 0.25), borne=True)
    if eclaircir:
        # Arêtes et plis exposés, un peu délavés.
        geo = k.n("NewGeometry", sortie=7)
        coul = k.melange(k.math("MULTIPLY", k.lisse(geo, 0.505, 0.58), eclaircir), coul, (0.62, 0.62, 0.58))
    if salete:
        f = k.math("MULTIPLY", k.lisse(creux, 0.12, 0.7), salete)
        coul = k.melange(f, coul, k.melange(1.0, coul, (0.16, 0.14, 0.12), "MULTIPLY"))
        rug = k.math("ADD", rug, k.math("MULTIPLY", f, 0.18), borne=True)
    if terre:
        h = k.n("SeparateXYZ", pos)
        bas = k.lisse(h.node.outputs[2], 0.42, 0.02)
        f = k.math("MULTIPLY", k.math("MULTIPLY", bas, k.lisse(k.bruit(22.0, 6.0, 0.7), 0.38, 0.62)), terre)
        coul = k.melange(f, coul, (0.060, 0.047, 0.035))
        rug = k.math("ADD", rug, k.math("MULTIPLY", f, 0.3), borne=True)
    if extra:
        coul, rug, met = extra(k, coul, rug, met)
    large = k.n("AmbientOcclusion", Distance=0.22, samples=6, sortie=1)
    orm = k.n("CombineColor", large, rug, met)
    relief = k.n("Bump", Strength=0.5, Distance=0.0012, Height=hauteur) if hauteur is not None else None
    g = k.t.nodes.new("ShaderNodeGroup")
    g.node_tree = _mode()
    mode = g.outputs[0]
    e1 = k.n("Emission", coul, 1.0)
    e2 = k.n("Emission", orm, 1.0)
    p = k.n("BsdfPrincipled", coul, met, rug)
    if relief is not None:
        k.t.links.new(relief, p.node.inputs["Normal"])
    a = k.n("MixShader", k.math("GREATER_THAN", mode, 0.5), p, e1)
    b = k.n("MixShader", k.math("GREATER_THAN", mode, 1.5), a, e2)
    k.n("OutputMaterial", b)
    return k.m


def lumiere_apercu():
    """Matière lumineuse des aperçus (le jeu a la sienne)."""
    if "lumiere_apercu" in bpy.data.materials:
        return bpy.data.materials["lumiere_apercu"]
    k = Noeuds("lumiere_apercu")
    k.n("OutputMaterial", k.n("Emission", (1.0, 0.55, 0.18), 5.0))
    return k.m


# --- Assemblage et cuisson ------------------------------------------------------------------------

class Ouvrage:
    """Un personnage : pièces, squelette, atlas."""

    def __init__(self, nom, corps):
        self.nom = nom
        self.corps = corps
        self.pieces = []
        self.cage = (0.012, 0.03)  # portée de la cuisson autour du modèle léger
        self.amovibles = set()  # groupes que le jeu peut masquer : ils ne cachent rien aux autres
        self.nus = []  # pièces sans cuisson : (objet, matière du jeu, poids, groupe)
        if corps is None:
            return
        v, f, _, idx = corps.partie(["body", "helper-tights"])
        tri = [(q[0], q[1], q[2]) for q in f] + [(q[0], q[2], q[3]) for q in f if len(q) == 4]
        self._tri = np.array(tri)
        self._w = corps.w[idx]
        self._v = v
        self._bvh = BVHTree.FromPolygons([Vector(p) for p in v], tri)

    def piece(self, hd, ld, mat, poids="corps", couche=0, groupe="corps"):
        hd.data.materials.clear()
        hd.data.materials.append(mat)
        self.pieces.append({"hd": hd, "ld": ld, "poids": poids, "couche": couche, "groupe": groupe})
        return hd, ld

    def poids_en(self, p):
        q, n, i, d = self._bvh.find_nearest(Vector(p))
        t = self._tri[i]
        a, b, c = (Vector(self._v[k]) for k in t)
        n = (b - a).cross(c - a)
        s = n.length_squared or 1e-12
        u = (c - b).cross(q - b).dot(n) / s
        v = (a - c).cross(q - c).dot(n) / s
        u, v = max(0.0, min(1.0, u)), max(0.0, min(1.0, v))
        w = max(0.0, 1 - u - v)
        return self._w[t[0]] * u + self._w[t[1]] * v + self._w[t[2]] * w

    def _peser(self, o, poids, noms):
        pts, _ = lire(o)
        n = len(pts)
        if isinstance(poids, str) and poids == "corps" and hasattr(self, "poids_peau"):
            o.data.calc_loop_triangles()
            tr = [t.vertices[:] for t in o.data.loop_triangles]
            w, trop = self.poids_peau(pts, tr)
            if trop.any():
                de = {o.data.loop_triangles[int(i)].polygon_index for i in np.flatnonzero(trop)}
                bm = bmesh.new()
                bm.from_mesh(o.data)
                bm.faces.ensure_lookup_table()
                bmesh.ops.delete(bm, geom=[bm.faces[i] for i in de], context="FACES_ONLY")
                bm.to_mesh(o.data)
                bm.free()
        elif isinstance(poids, str) and poids == "corps":
            w = np.array([self.poids_en(p) for p in pts])
        elif isinstance(poids, str) and poids == "bloc":
            w = np.repeat(self.poids_en(pts.mean(axis=0))[None], n, axis=0)
        elif isinstance(poids, str):
            w = np.zeros((n, len(noms)))
            w[:, noms.index(poids)] = 1.0
        else:
            w = np.array([poids(Vector(p)) for p in pts])
        # Quatre os au plus.
        ordre = np.argsort(-w, axis=1)
        for k in range(4, w.shape[1]):
            w[np.arange(n), ordre[:, k]] = 0
        w /= np.maximum(w.sum(axis=1, keepdims=True), 1e-9)
        for k, nom in enumerate(noms):
            g = o.vertex_groups.new(name=nom)
            for i in np.nonzero(w[:, k] > 0.004)[0]:
                g.add([int(i)], float(w[i, k]), "REPLACE")

    def poser_nus(self, noms_os):
        """Surfaces sans texture (lueurs), un objet par groupe : « lueur_<groupe> »."""
        sorties = {}
        for o, mat, os_, groupe in self.nus:
            for n in noms_os:
                o.vertex_groups.new(name=n)
            o.vertex_groups[os_].add(list(range(len(o.data.vertices))), 1.0, "REPLACE")
            o.data.materials.clear()
            m = bpy.data.materials.get(mat) or bpy.data.materials.new(mat)
            o.data.materials.append(m)
            sorties.setdefault(groupe, []).append(o)
        faits = []
        for groupe, lot in sorties.items():
            bpy.ops.object.select_all(action="DESELECT")
            for o in lot:
                o.select_set(True)
            bpy.context.view_layer.objects.active = lot[0]
            if len(lot) > 1:
                bpy.ops.object.join()
            lot[0].name = "lueur_" + groupe
            faits.append(lot[0])
        return faits

    def cuire(self, noms_os, dossier, taille=2048, marge=0.003):
        """Déplie, cuit les trois textures et prépare les objets à exporter."""
        sc = bpy.context.scene
        groupes = sorted({p["groupe"] for p in self.pieces})
        couches = sorted({p["couche"] for p in self.pieces})
        for p in self.pieces:
            o = p["ld"]
            self._peser(o, p["poids"], noms_os)
            o.data.materials.clear()
            for nom in ("couche", "groupe"):
                a = o.data.attributes.new(nom, "INT", "FACE")
                v = p["couche"] if nom == "couche" else groupes.index(p["groupe"])
                a.data.foreach_set("value", [v] * len(o.data.polygons))
        bpy.ops.object.select_all(action="DESELECT")
        for p in self.pieces:
            p["ld"].select_set(True)
        tout = self.pieces[0]["ld"]
        bpy.context.view_layer.objects.active = tout
        if len(self.pieces) > 1:
            bpy.ops.object.join()
        tout.name = "tout"
        self._faces_cachees(tout, {i for i, g in enumerate(groupes) if g in self.amovibles})
        deplier(tout, taille)
        tout.data.shade_smooth()
        t0 = time.time()
        if os.environ.get("VIGIE_CHRONO"):
            print("sommets", sum(len(h.data.vertices) for p in self.pieces for h in [p["hd"]] + p.get("reliefs", [])), flush=True)
        sc.render.engine = "CYCLES"
        sc.cycles.use_denoising = False
        images = {}
        for passe, n_ech in (("n", 1), ("a", 4), ("o", 4)):
            im = bpy.data.images.new(self.nom + "_" + passe, taille, taille, alpha=True, float_buffer=True)
            im.colorspace_settings.name = "Non-Color"
            im.generated_color = (0, 0, 0, 0)
            im.pixels.foreach_set(np.zeros(taille * taille * 4, np.float32))
            images[passe] = (im, n_ech)
        cible_ = bpy.data.materials.new("cible")
        cible_.use_nodes = True
        noeud = cible_.node_tree.nodes.new("ShaderNodeTexImage")
        cible_.node_tree.nodes.active = noeud
        for o in sc.collection.objects:
            o.hide_render = True
        # Une seule source par couche : Blender relance sinon une cuisson par pièce.
        sources = {}
        groupes_de = {c: {p["groupe"] for p in self.pieces if p["couche"] == c} for c in couches}
        for c in couches:
            bpy.ops.object.select_all(action="DESELECT")
            lot = [h for p in self.pieces if p["couche"] == c for h in [p["hd"]] + p.get("reliefs", [])]
            for h in lot:
                h.hide_render = False
                h.select_set(True)
            bpy.context.view_layer.objects.active = lot[0]
            if len(lot) > 1:
                bpy.ops.object.join()
            sources[c] = lot[0]
        couche_de = {}
        for c in couches:
            o = copie(tout, "couche%d" % c)
            self._filtrer(o, "couche", c)
            o.data.materials.clear()
            o.data.materials.append(cible_)
            couche_de[c] = o
        for passe, (im, n_ech) in images.items():
            noeud.image = im
            _mode().nodes["v"].outputs[0].default_value = {"n": 0.0, "a": 1.0, "o": 2.0}[passe]
            sc.cycles.samples = n_ech
            for c in couches:
                bpy.ops.object.select_all(action="DESELECT")
                sources[c].select_set(True)
                # Une pièce amovible n'assombrit pas les autres (cheveux longs sur cheveux courts).
                for autre in couches:
                    sources[autre].hide_render = autre != c and groupes_de[autre] <= self.amovibles and groupes_de[autre] != groupes_de[c]
                o = couche_de[c]
                o.hide_render = False
                o.select_set(True)
                bpy.context.view_layer.objects.active = o
                bpy.ops.object.bake(type="NORMAL" if passe == "n" else "EMIT", use_selected_to_active=True,
                                    cage_extrusion=self.cage[0], max_ray_distance=self.cage[1], margin=0, use_clear=False,
                                    normal_space="TANGENT")
                o.hide_render = True
                if os.environ.get("VIGIE_CHRONO"):
                    print("cuisson", passe, c, round(time.time() - t0, 1), flush=True)
            a = np.empty(taille * taille * 4, np.float32)
            im.pixels.foreach_get(a)
            enregistrer(a.reshape(taille, taille, 4)[::-1], os.path.join(dossier, "m_%s_%s" % (self.nom, passe)), passe)
        supprimer(*couche_de.values())
        self.sorties = []
        for i, g in enumerate(groupes):
            o = copie(tout, g)
            self._filtrer(o, "groupe", i)
            o.data.materials.clear()
            m = bpy.data.materials.new("atlas")
            o.data.materials.append(m)
            m.name = "m_" + self.nom
            self.sorties.append(o)
        supprimer(tout)

    @staticmethod
    def _faces_cachees(o, amovibles, portee=0.35):
        """Retire les faces enfermées entre deux pièces : on ne les verra jamais."""
        bm = bmesh.new()
        bm.from_mesh(o.data)
        l = bm.faces.layers.int["groupe"]
        points = [v.co.copy() for v in bm.verts]
        bm.verts.index_update()

        def arbre_de(g):
            """Ce qui peut cacher une face du groupe g : les pièces fixes et celles de son groupe."""
            return BVHTree.FromPolygons(points, [[v.index for v in f.verts] for f in bm.faces if f[l] == g or f[l] not in amovibles])
        arbres = {g: arbre_de(g) for g in {f[l] for f in bm.faces}}
        # Assez de directions pour trouver aussi les fentes étroites, par exemple sous une bretelle.
        nd = 240
        dirs = [Vector((math.sin(math.acos(1 - 2 * (k + 0.5) / nd)) * math.cos(k * 2.39996), math.sin(math.acos(1 - 2 * (k + 0.5) / nd)) * math.sin(k * 2.39996),
                        1 - 2 * (k + 0.5) / nd)) for k in range(nd)]
        morts = []
        for f in bm.faces:
            c = f.calc_center_median()
            ab = arbres[f[l]]
            libres = 0
            for p in [c] + [c.lerp(v.co, 0.75) for v in f.verts]:
                if libres:
                    break
                for d in dirs:
                    if d.dot(f.normal) > 0.08 and ab.ray_cast(p + f.normal * 0.0008, d, portee)[0] is None:
                        libres += 1
                        break
            if not libres:
                morts.append(f)
        n = len(bm.faces)
        bmesh.ops.delete(bm, geom=morts, context="FACES")
        bm.to_mesh(o.data)
        bm.free()
        if os.environ.get("VIGIE_CHRONO"):
            print("faces cachées retirées", len(morts), "sur", n, flush=True)

    @staticmethod
    def _filtrer(o, attribut, valeur):
        bm = bmesh.new()
        bm.from_mesh(o.data)
        l = bm.faces.layers.int[attribut]
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f[l] != valeur], context="FACES")
        bm.to_mesh(o.data)
        bm.free()


def deplier(o, taille, marge=2):
    """Déplie en grandes surfaces continues : moins de morceaux, donc plus de détail pour la même image."""
    import xatlas
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.dissolve_degenerate(bm, dist=1e-6, edges=bm.edges[:])
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.to_mesh(o.data)
    bm.free()
    me = o.data
    while me.uv_layers:
        me.uv_layers.remove(me.uv_layers[0])
    me.uv_layers.new(name="UVMap")
    n, m = len(me.vertices), len(me.polygons)
    pts, tri = np.empty(n * 3, np.float32), np.empty(m * 3, np.int32)
    me.vertices.foreach_get("co", pts)
    me.loops.foreach_get("vertex_index", tri)
    pts, tri = pts.reshape(-1, 3), tri.reshape(-1, 3)
    poids = _importance(pts, tri)
    at = xatlas.Atlas()
    lots = [np.flatnonzero(poids == k) for k in np.unique(poids)]
    for l in lots:  # même forme, agrandie ou réduite selon ce qu'elle mérite
        at.add_mesh(pts * float(poids[l[0]]), tri[l].astype(np.uint32))
    c, q = xatlas.ChartOptions(), xatlas.PackOptions()
    c.max_cost, c.max_iterations = 12.0, 4
    c.normal_deviation_weight, c.normal_seam_weight, c.roundness_weight, c.straightness_weight = 0.6, 0.6, 0.01, 1.5
    q.resolution, q.padding, q.create_image, q.rotate_charts, q.bilinear = taille, marge, False, True, True
    # Le plus grand grossissement qui tient dans une seule image.
    bas, haut, bon = 100.0, 4000.0, None
    for _ in range(10):
        q.texels_per_unit = (bas + haut) / 2
        at.generate(c, q)
        if at.atlas_count == 1 and max(at.width, at.height) <= taille:
            bas = q.texels_per_unit
            bon = [(at[k][1].copy(), np.array(at[k][2], np.float32) * (at.width / taille, at.height / taille)) for k in range(len(lots))]
        else:
            haut = q.texels_per_unit
    uv = np.zeros((m, 3, 2), np.float32)
    for l, (ind, coin) in zip(lots, bon):
        uv[l] = coin[ind]
    me.uv_layers[0].data.foreach_set("uv", uv.reshape(-1))
    print("dépliage : %.2f pixels par mm sur le visible, %.2f en moyenne, %d morceaux" % (bas / 1000, densite(o, taille) / 1000, at.chart_count), flush=True)


def _importance(pts, tri):
    """Part de pixels de chaque face : peu pour l'intérieur des plaques et les semelles, plus pour ce qu'on voit d'en haut."""
    ab = BVHTree.FromPolygons([Vector(p) for p in pts], tri.tolist())
    a, b, c = pts[tri[:, 0]], pts[tri[:, 1]], pts[tri[:, 2]]
    nor = np.cross(b - a, c - a)
    nor /= np.linalg.norm(nor, axis=1, keepdims=True) + 1e-12
    cen = (a + b + c) / 3
    nd = 60
    z = 1 - 2 * (np.arange(nd) + 0.5) / nd
    an = np.arange(nd) * 2.39996
    dirs = np.stack([np.sqrt(1 - z * z) * np.cos(an), np.sqrt(1 - z * z) * np.sin(an), z], axis=1)
    dirs = dirs[z > -0.55]  # personne ne regarde un soldat depuis le sol
    vd = [Vector(d) for d in dirs]
    face = nor @ dirs.T
    libre = np.zeros(len(tri))
    for i in range(len(tri)):
        p = Vector(cen[i] + nor[i] * 0.001)
        for k in np.flatnonzero(face[i] > 0.05):
            if ab.ray_cast(p, vd[k], 0.6)[0] is None:
                libre[i] += face[i, k]
    libre /= len(dirs) / 4
    # Pièces séparées : celles du haut du corps comptent davantage.
    _, inv = np.unique(np.round(pts, 5), axis=0, return_inverse=True)
    t = inv.reshape(-1)[tri]
    g = np.arange(t.max() + 1)
    while True:
        q = g.copy()
        for u, v in ((0, 1), (1, 2), (2, 0)):
            np.minimum.at(q, t[:, u], g[t[:, v]])
            np.minimum.at(q, t[:, v], g[t[:, u]])
        q = q[q]
        if (q == g).all():
            break
        g = q
    gt = g[t[:, 0]]
    n = np.bincount(gt, minlength=len(g))
    h = np.bincount(gt, cen[:, 2], len(g)) / np.maximum(n, 1)
    haut = pts[:, 2].max()
    r = np.where((h > haut * 0.70)[gt], 1.3, 1.0)
    # Voisinage lissé, pour ne pas découper une plaque en confettis.
    for _ in range(3):
        som = np.bincount(t.reshape(-1), np.repeat(libre, 3), len(g)) / np.maximum(np.bincount(t.reshape(-1), minlength=len(g)), 1)
        libre = 0.4 * libre + 0.6 * som[t].mean(axis=1)
    return np.where(libre < 0.20, 0.45, r)


def densite(o, taille):
    """Pixels par mètre de surface."""
    me = o.data
    uv = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers[0].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 3, 2)
    a, b = uv[:, 1] - uv[:, 0], uv[:, 2] - uv[:, 0]
    s = np.empty(len(me.polygons), np.float32)
    me.polygons.foreach_get("area", s)
    return math.sqrt(float(np.abs(a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0]).sum()) / 2 / float(s.sum())) * taille


HALO = False  # Arrivants : la lueur (canal bleu) diffuse dans la peau voisine


def enregistrer(a, chemin, passe):
    """Bouche les vides autour des îlots et écrit une image."""
    from PIL import Image
    rgb, m = a[..., :3].astype(np.float32), a[..., 3] > 0.5
    for _ in range(12):
        s = np.zeros_like(rgb)
        n = np.zeros(m.shape, np.float32)
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1)):
            mm = np.roll(m, (dx, dy), (0, 1))
            s += np.roll(rgb, (dx, dy), (0, 1)) * mm[..., None]
            n += mm
        neuf = ~m & (n > 0)
        rgb[neuf] = s[neuf] / n[neuf][:, None]
        m = m | neuf
    rgb[~m] = (0.5, 0.5, 1.0) if passe == "n" else rgb[m].mean(axis=0) if m.any() else 0
    rgb = np.clip(rgb, 0, 1)
    if HALO and passe == "o":
        im = Image.fromarray((rgb[..., 2] * 255).astype(np.uint8))
        from PIL import ImageFilter
        k = rgb.shape[0] / 1024
        flou = np.asarray(im.filter(ImageFilter.GaussianBlur(5 * k)), np.float32) / 255 * 0.55
        flou += np.asarray(im.filter(ImageFilter.GaussianBlur(14 * k)), np.float32) / 255 * 0.55
        rgb[..., 2] = np.maximum(rgb[..., 2], np.clip(flou, 0, 1))
    if passe == "a":
        rgb = np.where(rgb <= 0.0031308, rgb * 12.92, 1.055 * rgb ** (1 / 2.4) - 0.055)
    Image.fromarray((rgb * 255 + 0.5).astype(np.uint8)).save(chemin + ".png")


def exporter(chemin, corps_, noms_os, parents, objets):
    """Écrit un .glb : squelette et maillages animés."""
    arm = bpy.data.armatures.new("squelette")
    s = bpy.data.objects.new("squelette", arm)
    bpy.context.scene.collection.objects.link(s)
    bpy.context.view_layer.objects.active = s
    bpy.ops.object.select_all(action="DESELECT")
    s.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for n in noms_os:
        e = arm.edit_bones.new(n)
        e.head, e.tail = B(corps_.j[n]), B(corps_.bouts[n])
    for n in noms_os:
        if n in parents:
            arm.edit_bones[n].parent = arm.edit_bones[parents[n]]
    bpy.ops.object.mode_set(mode="OBJECT")
    for o in objets:
        o.hide_render = False
        o.parent = s
        m = o.modifiers.new("squelette", "ARMATURE")
        m.object = s
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=chemin, export_format="GLB", export_yup=True, use_selection=True,
                              export_skins=True, export_animations=False, export_morph=True, export_morph_normal=True,
                              export_materials="EXPORT", export_image_format="NONE", export_tangents=False,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False)


def exporter_simple(chemin, objets):
    """Écrit un .glb sans squelette (cheveux : portés par l'os de la tête)."""
    bpy.ops.object.select_all(action="DESELECT")
    for o in objets:
        o.hide_render = False
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=chemin, export_format="GLB", export_yup=True, use_selection=True, export_animations=False,
                              export_materials="EXPORT", export_image_format="NONE", export_tangents=False,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False)
