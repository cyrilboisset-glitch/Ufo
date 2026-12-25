"""Photographie des plantes scannées (Poly Haven, CC0) pour en faire des cartes de feuillage.

Usage : python outils/modeles/feuillages.py <dossier_cache>   (cache rempli par outils/banques.py)
Écrit textures/<nom>_a.img (couleur et découpe) et textures/<nom>_n.img (relief), tige en bas.
"""
import os
import sys

import bpy
import bmesh  # fourni par bpy : à importer après lui
import numpy as np
from mathutils import Vector
from PIL import Image

COTE = 512
RACINE = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

# nom : (ressource, objet, composition (« touffe ») ou None, direction de prise de vue, haut de l'image,
#        gain de lumière, dominante, part de la dominante)
CARTES = {
    "branche_sapin": ("fir_sapling", "fir_sapling_a", None, (0, 1, 0), (0, 0, 1), 0.95, (0.40, 0.55, 0.36), 0.5),
    "feuilles": ("island_tree_02", "island_tree_02_LOD0", "touffe", (0, 1, 0), (0, 0, 1), 1.0, (0.42, 0.54, 0.24), 0.45),
}


def matiere_plate(source, mode):
    """Remplace l'éclairage par la couleur brute ou par la direction de la surface vue de face."""
    arbre = source.node_tree
    pbr = next(n for n in arbre.nodes if n.type == "BSDF_PRINCIPLED")
    sortie = next(n for n in arbre.nodes if n.type == "OUTPUT_MATERIAL")
    emission = arbre.nodes.new("ShaderNodeEmission")
    if mode == "couleur":
        liens = pbr.inputs["Base Color"].links
        if liens:
            arbre.links.new(liens[0].from_socket, emission.inputs["Color"])
        else:
            emission.inputs["Color"].default_value = pbr.inputs["Base Color"].default_value
    else:
        geo = arbre.nodes.new("ShaderNodeNewGeometry")
        repere = arbre.nodes.new("ShaderNodeVectorTransform")
        repere.vector_type, repere.convert_from, repere.convert_to = "NORMAL", "WORLD", "CAMERA"
        arbre.links.new(geo.outputs["Normal"], repere.inputs["Vector"])
        echelle = arbre.nodes.new("ShaderNodeVectorMath")
        echelle.operation = "MULTIPLY_ADD"
        echelle.inputs[1].default_value = (0.5, 0.5, -0.5)
        echelle.inputs[2].default_value = (0.5, 0.5, 0.5)
        arbre.links.new(repere.outputs["Vector"], echelle.inputs[0])
        arbre.links.new(echelle.outputs["Vector"], emission.inputs["Color"])
    transparent = arbre.nodes.new("ShaderNodeBsdfTransparent")
    melange = arbre.nodes.new("ShaderNodeMixShader")
    alpha = pbr.inputs["Alpha"]
    if alpha.links:
        arbre.links.new(alpha.links[0].from_socket, melange.inputs[0])
    else:
        melange.inputs[0].default_value = 1.0
    arbre.links.new(transparent.outputs[0], melange.inputs[1])
    arbre.links.new(emission.outputs[0], melange.inputs[2])
    arbre.links.new(melange.outputs[0], sortie.inputs["Surface"])


def garder_touffe(objet):
    """Compose un bouquet serré : les feuilles (sans le gros bois) de plusieurs endroits de la couronne."""
    d = objet.data
    n = len(d.polygons)
    mat, centres = np.empty(n, np.int32), np.empty(n * 3, np.float32)
    d.polygons.foreach_get("material_index", mat)
    d.polygons.foreach_get("center", centres)
    centres = centres.reshape(-1, 3)
    bonnes = np.array(["leaves" in m.name for m in d.materials])[mat]
    feuilles = centres[bonnes]
    rng = np.random.default_rng(3)
    essais = feuilles[rng.choice(len(feuilles), 80, replace=False)]
    comptes = [(np.linalg.norm(feuilles - e, axis=1) < 0.3).sum() for e in essais]
    choisis = essais[np.argsort(comptes)[::-1][:12:2]]
    morceaux = []
    for k, c in enumerate(choisis):
        proche = bonnes & (np.linalg.norm(centres - c, axis=1) < 0.30)
        b = bmesh.new()
        copie = d.copy()
        b.from_mesh(copie)
        b.faces.ensure_lookup_table()
        bmesh.ops.delete(b, geom=[f for f, g in zip(b.faces, proche) if not g], context="FACES")
        bmesh.ops.delete(b, geom=[v for v in b.verts if not v.link_faces], context="VERTS")
        a = 2.4 * k
        r = 0.0 if k == 0 else 0.26
        cible = Vector((r * np.cos(a), 0.06 * k, r * 1.1 * np.sin(a)))
        for v in b.verts:
            v.co = v.co - Vector(c.tolist()) + cible
        b.to_mesh(copie)
        b.free()
        o = bpy.data.objects.new("m", copie)
        bpy.context.scene.collection.objects.link(o)
        morceaux.append(o)
    bpy.data.objects.remove(objet)
    bpy.ops.object.select_all(action="DESELECT")
    for o in morceaux:
        o.select_set(True)
    bpy.context.view_layer.objects.active = morceaux[0]
    bpy.ops.object.join()
    return bpy.context.view_layer.objects.active


def photographier(cache, nom):
    ressource, noeud, cadrage, vers, haut, gain, dominante, part = CARTES[nom]
    images = {}
    for mode in ("couleur", "relief"):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=os.path.join(cache, ressource, ressource + ".gltf"))
        for o in list(bpy.data.objects):
            if o.name != noeud:
                bpy.data.objects.remove(o)
        objet = bpy.data.objects[noeud]
        if cadrage == "touffe":
            objet = garder_touffe(objet)
        for m in objet.data.materials:
            matiere_plate(m, mode)
        bpy.context.view_layer.update()
        coins = [objet.matrix_world @ v.co for v in objet.data.vertices]
        mini = Vector([min(c[i] for c in coins) for i in range(3)])
        maxi = Vector([max(c[i] for c in coins) for i in range(3)])
        scene = bpy.context.scene
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
        scene.collection.objects.link(cam)
        scene.camera = cam
        cam.data.type = "ORTHO"
        dim = maxi - mini
        large = max(dim.x, dim.y)
        cam.data.ortho_scale = max(large, dim.z)
        cam.location = (mini + maxi) / 2 - Vector(vers) * 5
        cam.rotation_euler = Vector(vers).to_track_quat("-Z", "Y").to_euler()
        scene.render.engine = "CYCLES"
        scene.cycles.samples = 24
        scene.cycles.transparent_max_bounces = 32
        scene.cycles.use_denoising = False
        scene.render.film_transparent = True
        scene.render.resolution_x = scene.render.resolution_y = COTE
        # La plante remplit la carte en largeur comme en hauteur.
        scene.render.pixel_aspect_x = 1.0
        scene.view_settings.view_transform = "Standard" if mode == "couleur" else "Raw"
        scene.render.image_settings.file_format = "PNG"
        scene.render.image_settings.color_mode = "RGBA"
        chemin = os.path.join(bpy.app.tempdir, f"{nom}_{mode}.png")
        scene.render.filepath = chemin
        bpy.ops.render.render(write_still=True)
        images[mode] = Image.open(chemin).convert("RGBA")
        images[mode].load()
    boite = images["couleur"].getchannel("A").point(lambda x: 255 if x > 60 else 0).getbbox()
    a, n = (np.asarray(images[k].crop(boite).resize((COTE, COTE), Image.LANCZOS), np.float32) / 255 for k in ("couleur", "relief"))
    alpha = np.clip(a[..., 3] * 1.25, 0, 1)
    plein = alpha > 0.5
    couleur = np.clip(a[..., :3] * gain, 0, 1)
    lum = couleur @ np.array([0.3, 0.59, 0.11], np.float32)
    voulu = np.array(dominante, np.float32) / (np.array(dominante, np.float32) @ np.array([0.3, 0.59, 0.11], np.float32))
    couleur = couleur * (1 - part) + lum[..., None] * voulu * part
    # La couleur déborde sous la découpe : sinon les bords noircissent de loin.
    fond = couleur[plein].mean(0)
    couleur = np.where(plein[..., None], couleur, fond)
    relief = np.where(plein[..., None], n[..., :3], np.array([0.5, 0.5, 1.0], np.float32))
    for suffixe, t in (("a", np.dstack([couleur, alpha])), ("n", relief)):
        Image.fromarray((np.clip(t, 0, 1) * 255 + 0.5).astype(np.uint8)).save(
            os.path.join(RACINE, "textures", f"{nom}_{suffixe}.img"), "WEBP", quality=90, method=6, exact=True)
    print(nom, "couverture %.2f" % plein.mean(), "couleur", fond.round(2), flush=True)


if __name__ == "__main__":
    for nom in sys.argv[2:] or CARTES:
        photographier(sys.argv[1], nom)
