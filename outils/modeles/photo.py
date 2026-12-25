"""Assemble et allège les modèles scannés (Poly Haven, CC0) pour le jeu.

Usage : python outils/modeles/photo.py <dossier_cache> <dossier_de_sortie> [noms...]
Le cache vient de « outils/banques.py <cache> modeles ». Puis :
godot --headless --path . -s outils/convertir.gd -- <dossier_de_sortie>
Repère des placements : celui du jeu (y en haut, -z devant), en mètres.
"""
import math
import os
import random
import sys

import bpy
import bmesh  # fourni par bpy : à importer après lui
from mathutils import Matrix, Vector

# matière : ressource (voir outils/banques.py)
RESSOURCES = {
    "caisse": "wooden_crate_02", "baril_a": "Barrel_02", "baril_b": "barrel_03",
    "roc": "rock_moss_set_02", "roc_bloc": "boulder_01",
    "roc_sable": "namaqualand_boulder_02", "roc_sable_bloc": "namaqualand_boulder_04",
    "fougere": "fern_02",
    "souche": "tree_stump_01", "tronc": "dead_tree_trunk", "barriere": "concrete_road_barrier",
    "reverbere": "street_lamp_01", "sac_poubelle": "trashbag", "pneu": "old_tyre", "coffret": "utility_box_01",
    "caisse_mili": "old_military_crate", "jerrican": "metal_jerrycan", "plaque": "water_manhole_cover",
    "borne": "fire_hydrant", "carton": "cardboard_box_01", "groupe": "portable_generator",
    "tonneau": "wine_barrel_01", "ciment": "cement_bag", "servante": "metal_tool_chest",
    "poubelle": "metal_trash_can", "commode": "painted_wooden_cabinet",
    "chaise": "WoodenChair_01", "biblio": "wooden_bookshelf_worn", "table": "WoodenTable_03",
}


def p(matiere, noeud, taille, pos=(0, 0, 0), lacet=0.0, tris=800):
    """Une pièce : nœud(s) du fichier, encombrement (l, h, p) ou None sur un axe."""
    return (matiere, noeud, taille, pos, lacet, tris)


def sacs_empiles():
    """Cinq rangs de sacs croisés, un peu affaissés."""
    rng = random.Random(12)
    pieces = []
    for rang in range(5):
        for k in range(3 if rang < 4 else 2):
            en_long = rang % 2 == 0
            pos = ((k - 1) * 0.44, rang * 0.172, 0.0) if en_long else (0.0, rang * 0.172, (k - 1) * 0.36)
            pieces.append(p("ciment", "cement_bag", (0.50, 0.20, 0.98) if en_long else (0.44, 0.20, 1.28),
                            (pos[0] + rng.uniform(-0.03, 0.03), pos[1], pos[2] + rng.uniform(-0.03, 0.03)),
                            (0.0 if en_long else math.pi / 2) + rng.uniform(-0.05, 0.05), 190))
    return pieces


def cailloux(matiere, noeuds, graine):
    rng = random.Random(graine)
    pieces = []
    for i in range(6):
        t = rng.uniform(0.06, 0.15)
        pieces.append(p(matiere, noeuds[i % len(noeuds)], (t, t * 0.55, t * rng.uniform(0.8, 1.3)),
                        (rng.uniform(-0.3, 0.3), -0.02, rng.uniform(-0.35, 0.35)), rng.uniform(0, 6.3), 60))
    return pieces


R = ["rock_moss_set_02_rock07", "rock_moss_set_02_rock08", "rock_moss_set_02_rock09",
     "rock_moss_set_02_rock10", "rock_moss_set_02_rock11", "rock_moss_set_02_rock12"]


def rocher_1(m, a, b, c):
    return [p(m, a, (1.2, 0.95, 1.05), (0, -0.08, 0), 0.4, 1100),
            p(m, b, (0.48, 0.38, 0.5), (0.45, -0.04, 0.35), 2.0, 300),
            p(m, c, (0.34, 0.26, 0.32), (-0.45, -0.03, -0.4), 4.0, 200)]


def rocher_2(m, a, b, c):
    return [p(m, a, (1.02, 1.12, 1.0), (-0.16, -0.1, 0.02), 2.2, 1100),
            p(m, b, (0.7, 0.6, 0.7), (0.38, -0.06, -0.18), 0.9, 500),
            p(m, c, (0.36, 0.24, 0.32), (0.12, -0.03, 0.48), 3.4, 200)]


def bloc(m, a, b, c):
    return [p(m, a, (1.42, 2.0, 1.34), (0, -0.12, 0), 0.6, 2000),
            p(m, b, (0.72, 0.95, 0.66), (0.44, -0.08, 0.36), 2.4, 600),
            p(m, c, (0.56, 0.55, 0.6), (-0.5, -0.05, -0.32), 4.4, 350)]


CAISSE = "wooden_crate_02"
MODELES = {
    "pile_caisses": [p("caisse", CAISSE, (0.94, 0.45, 0.45), (0, 0, -0.235), 0.02, 480),
                    p("caisse", CAISSE, (0.94, 0.45, 0.45), (-0.01, 0, 0.235), math.pi - 0.03, 480),
                    p("caisse", CAISSE, (0.84, 0.45, 0.47), (0.02, 0.452, 0.01), math.pi / 2 + 0.08, 480)],
    "barils": [p("baril_a", "Barrel_02", (None, 0.98, None), (-0.27, 0, -0.17), 0.3, 420),
                     p("baril_a", "Barrel_02", (None, 0.98, None), (0.28, 0, -0.15), 2.5, 420),
                     p("baril_b", "barrel_03", (None, 0.84, None), (0.02, 0, 0.27), 1.0, 420)],
    "roc_1": rocher_1("roc", R[0], R[2], R[4]),
    "roc_2": rocher_2("roc", R[3], R[1], R[5]),
    "roc_bloc": [p("roc_bloc", "boulder_01", (1.45, 2.05, 1.36), (0, -0.14, 0), 0.5, 2200),
                 p("roc", R[1], (0.72, 0.8, 0.66), (0.46, -0.08, 0.38), 2.4, 600),
                 p("roc", R[4], (0.56, 0.55, 0.6), (-0.52, -0.05, -0.32), 4.4, 350)],
    "roc_sable_1": rocher_1("roc_sable", *[""] * 3),
    "roc_sable_2": rocher_2("roc_sable", *[""] * 3),
    "roc_sable_bloc": bloc("roc_sable_bloc", *[""] * 3),
    "cailloux_p": cailloux("roc", R, 5),
    "cailloux_sable": cailloux("roc_sable", [""], 9),
    "fougere": [p("fougere", "fern_02_b", (0.95, 0.42, 0.95), tris=520)],
    "souche": [p("souche", "tree_stump_01", (None, 0.62, None), (0, -0.06, 0), 0.0, 1400)],
    "tronc": [p("tronc", "dead_tree_trunk", (2.8, None, None), (0, -0.04, 0), 0.0, 1400)],
    "barriere": [p("barriere", "", (1.5, 0.82, None), tris=500)],
    "reverbere": [p("reverbere", "street_lamp_01", (None, 3.55, None), tris=2600)],
    "sacs": [p("sac_poubelle", "trashbag", (None, 0.52, None), (-0.18, -0.02, 0.05), 0.4, 420),
             p("sac_poubelle", "trashbag", (None, 0.44, None), (0.22, -0.02, 0.12), 2.6, 380),
             p("sac_poubelle", "trashbag", (None, 0.36, None), (0.05, -0.02, -0.26), 4.4, 320)],
    "pneus": [p("pneu", "old_tyre", (None, 0.62, None), (0.05, -0.02, -0.18), 0.2, 500),
              p("pneu", "old_tyre", (None, 0.58, None), (-0.10, -0.02, 0.16), 2.9, 500)],
    "coffret": [p("coffret", "utility_box_01", (None, 1.12, None), tris=700)],
    "caisses_mili": [p("caisse_mili", "old_military_crate_a", (1.15, 0.42, 0.62), (0, 0, -0.33), 0.03, 700),
                     p("caisse_mili", "old_military_crate_a", (1.15, 0.42, 0.62), (0.02, 0, 0.33), math.pi - 0.04, 700),
                     p("caisse_mili", "old_military_crate_b", (1.12, 0.42, 0.62), (-0.04, 0.42, -0.10), 0.12, 700),
                     p("jerrican", "metal_jerrycan", (None, 0.46, None), (0.30, 0.42, 0.44), 0.7, 420),
                     p("jerrican", "metal_jerrycan", (None, 0.46, None), (0.05, 0.42, 0.45), 0.4, 420)],
    "plaque": [p("plaque", "water_manhole_cover", (0.72, 0.022, None), (0, -0.004, 0), tris=420)],
    "borne": [p("borne", "fire_hydrant_aged", (None, 0.82, None), tris=1300)],
    "cartons": [p("carton", "cardboard_box_01", (0.42, 0.40, 0.54), (-0.14, 0, 0.0), 0.3, 260),
                p("carton", "cardboard_box_01", (0.36, 0.30, 0.44), (0.28, 0, 0.12), 1.2, 260)],
    "groupe": [p("groupe", "portable_generator", (1.30, 0.98, 0.95), tris=2600)],
    "tonneaux": [p("tonneau", "wine_barrel_01", (None, 0.94, None), (-0.33, 0, -0.26), 0.3, 1100),
                 p("tonneau", "wine_barrel_01", (None, 0.94, None), (0.36, 0, -0.16), 2.1, 1100),
                 p("tonneau", "wine_barrel_01", (None, 0.80, None), (-0.05, 0, 0.36), 4.0, 900)],
    "sacs_ciment": sacs_empiles(),
    "outillage": [p("caisse", CAISSE, (0.98, 0.45, 0.46), (0, 0, -0.23), 0.03, 480),
                  p("caisse", CAISSE, (0.98, 0.45, 0.46), (0.02, 0, 0.24), math.pi - 0.05, 480),
                  p("servante", "metal_tool_chest", (0.74, 0.62, 0.46), (-0.10, 0.45, 0.02), 0.22, 1900),
                  p("jerrican", "metal_jerrycan", (None, 0.46, None), (0.62, 0, 0.10), 1.3, 420)],
    "poubelles": [p("poubelle", "metal_trash_can!rust", (None, 0.98, None), (-0.34, 0, 0.02), 0.2, 1200),
                  p("poubelle", "metal_trash_can!rust", (None, 0.98, None), (0.36, 0, -0.10), 1.9, 1200),
                  p("sac_poubelle", "trashbag", (None, 0.44, None), (0.05, -0.02, 0.42), 2.6, 380)],
    "commode": [p("commode", "painted_wooden_cabinet", (1.25, 1.02, 0.60), tris=1700)],
    "table": [p("table", "WoodenTable_03", (1.36, 0.88, 0.66), (0, 0, -0.10), 0.0, 1500),
              p("chaise", "WoodenChair_01", (0.44, 1.02, 0.46), (0.18, 0, 0.42), math.pi - 0.25, 1500)],
    "biblio": [p("biblio", "wooden_bookshelf_worn", (1.38, 2.02, 0.56), tris=2600)],
}


def importer(cache, ressource):
    avant = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(cache, ressource, ressource + ".gltf"))
    return [o for o in bpy.data.objects if o not in avant and o.type == "MESH"]


def piece(sources, spec, matiere):
    cle, noeud, taille, pos, lacet, tris = spec
    noeud, _, sauf = noeud.partition("!")  # « nom!mot » : sans les pièces qui contiennent ce mot
    choisis = [o for o in sources[RESSOURCES[cle]] if o.name.startswith(noeud) and not (sauf and sauf in o.name)]
    if not choisis:
        raise SystemExit(f"nœud introuvable : {noeud} dans {[o.name for o in sources[RESSOURCES[cle]]]}")
    copies = []
    for o in choisis:
        c = o.copy()
        c.data = o.data.copy()
        c.data.transform(o.matrix_world)
        c.parent = None
        c.matrix_world = Matrix.Identity(4)
        bpy.context.scene.collection.objects.link(c)
        copies.append(c)
    bpy.ops.object.select_all(action="DESELECT")
    for c in copies:
        c.select_set(True)
    bpy.context.view_layer.objects.active = copies[0]
    if len(copies) > 1:
        bpy.ops.object.join()
    objet = bpy.context.view_layer.objects.active
    donnees = objet.data
    # Verre et ampoule des réverbères : une surface lumineuse à part.
    allumees = [i for i, m in enumerate(donnees.materials) if m and m.name.split(".")[0].endswith(("_glass", "_bulb")) and "lamp" in m.name]
    indices = [1 if f.material_index in allumees else 0 for f in donnees.polygons]
    donnees.materials.clear()
    donnees.materials.append(matiere)
    if allumees:
        donnees.materials.append(bpy.data.materials.get("lampe") or bpy.data.materials.new("lampe"))
        donnees.polygons.foreach_set("material_index", indices)

    # Recentrer sur la base, puis amener à l'encombrement voulu (Blender : z en haut).
    xs, ys, zs = zip(*[v.co for v in donnees.vertices])
    mini, maxi = Vector((min(xs), min(ys), min(zs))), Vector((max(xs), max(ys), max(zs)))
    donnees.transform(Matrix.Translation((-(mini.x + maxi.x) / 2, -(mini.y + maxi.y) / 2, -mini.z)))
    dim = maxi - mini
    voulu = (taille[0], taille[2], taille[1])
    facteurs = [None if v is None else v / max(d, 1e-6) for v, d in zip(voulu, dim)]
    uniforme = next(f for f in (facteurs[2], facteurs[0], facteurs[1]) if f is not None)
    donnees.transform(Matrix.Diagonal([f if f is not None else uniforme for f in facteurs] + [1.0]))
    donnees.transform(Matrix.Rotation(lacet, 4, "Z"))
    donnees.transform(Matrix.Translation((pos[0], -pos[2], pos[1])))

    # Les coutures des fichiers glTF empêchent d'alléger : on ressoude les sommets.
    b = bmesh.new()
    b.from_mesh(donnees)
    bmesh.ops.remove_doubles(b, verts=b.verts, dist=1e-4)
    b.to_mesh(donnees)
    b.free()
    if donnees.has_custom_normals:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    donnees.shade_smooth()
    donnees.calc_loop_triangles()
    actuels = len(donnees.loop_triangles)
    if actuels > tris:
        m = objet.modifiers.new("alleger", "DECIMATE")
        m.ratio = tris / actuels
        m.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=m.name)
    return objet


def construire(cache, sortie, nom, specs):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sources = {}
    for spec in specs:
        r = RESSOURCES[spec[0]]
        if r not in sources:
            sources[r] = importer(cache, r)
    matieres = {}
    pieces = []
    for spec in specs:
        cle = spec[0]
        if cle not in matieres:
            matieres[cle] = bpy.data.materials.new("photo_" + cle)
        pieces.append(piece(sources, spec, matieres[cle]))
    for liste in sources.values():
        for o in liste:
            bpy.data.objects.remove(o)
    bpy.ops.object.select_all(action="DESELECT")
    for o in pieces:
        o.select_set(True)
    bpy.context.view_layer.objects.active = pieces[0]
    if len(pieces) > 1:
        bpy.ops.object.join()
    objet = bpy.context.view_layer.objects.active
    objet.name = nom
    for o in list(bpy.data.objects):
        if o != objet:
            bpy.data.objects.remove(o)
    objet.data.calc_loop_triangles()
    bpy.ops.export_scene.gltf(
        filepath=f"{sortie}/{nom}.glb", export_format="GLB", export_yup=True, export_apply=False,
        export_animations=False, export_materials="EXPORT", export_tangents=False)
    print(f"  {nom} : {len(objet.data.loop_triangles)} triangles", flush=True)


if __name__ == "__main__":
    cache, sortie, voulus = sys.argv[1], sys.argv[2], sys.argv[3:]
    os.makedirs(sortie, exist_ok=True)
    for nom, specs in MODELES.items():
        if not voulus or nom in voulus:
            construire(cache, sortie, nom, specs)
