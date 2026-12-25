"""Image rapide d'une sculpture : devant, dos vu du ciel, tête."""
import math
import os

import bpy
from mathutils import Vector

import atelier as A


def apercu(pieces, chemin, haut, vues=((-28, 6, 1.0, 0.5), (150, 38, 1.0, 0.5), (-20, 2, 0.34, 0.86)), l=440, h=640):
    """Trois vues : devant, dos vu du ciel, tête."""
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = int(os.environ.get("VIGIE_ECHANTILLONS", "8"))
    sc.render.use_persistent_data = True
    sc.cycles.max_bounces = 3
    sc.cycles.use_denoising = True
    sc.render.resolution_x, sc.render.resolution_y = l, h
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.exposure = 0.5
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.035, 0.042, 0.055, 1)
    A._mode().nodes["v"].outputs[0].default_value = 0.0
    for o in sc.collection.objects:
        o.hide_render = o.type == "MESH"
    for p in pieces:
        p["hd"].hide_render = False
    for coul, e, rx, rz in (((1, 0.93, 0.84), 3.0, 48, 212), ((0.45, 0.62, 1.0), 3.4, 62, 25), ((0.5, 0.6, 0.8), 0.9, 60, 110)):
        s = bpy.data.objects.new("soleil", bpy.data.lights.new("s", "SUN"))
        s.data.color, s.data.energy, s.data.angle = coul, e, 0.12
        s.rotation_euler = (math.radians(rx), 0, math.radians(rz))
        sc.collection.objects.link(s)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.angle = math.radians(24)
    sc.collection.objects.link(cam)
    sc.camera = cam
    images = []
    for i, (cap, site, part, vise) in enumerate(vues):
        r = haut * 1.14 * part / 2 / math.tan(math.radians(12))
        c = A.B((0, haut * vise, 0))
        a, b = math.radians(cap), math.radians(site)
        cam.location = c + Vector((math.sin(a) * math.cos(b), math.cos(a) * math.cos(b), math.sin(b))) * r
        cam.rotation_euler = (c - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = chemin + "_%d.png" % i
        bpy.ops.render.render(write_still=True)
        images.append(sc.render.filepath)
    from PIL import Image
    g = Image.new("RGB", (l * len(images), h))
    for i, f in enumerate(images):
        g.paste(Image.open(f).convert("RGB"), (i * l, 0))
        os.remove(f)
    g.save(chemin + ".png")
