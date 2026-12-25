"""Sculpte tous les modèles du jeu et les exporte en .glb.

Usage : python outils/modeles/generer.py <dossier_de_sortie> [noms...]
Il faut le module bpy (Blender) : pip install bpy
Puis : godot --headless --path . -s outils/convertir.gd -- <dossier_de_sortie>
"""
import importlib
import os
import sys

import bpy  # noqa: F401  (rend mathutils disponible)

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.dont_write_bytecode = True

FAMILLES = ["armes", "decors", "vehicules", "ruines", "facades"]

if __name__ == "__main__":
    sortie = sys.argv[1]
    voulus = sys.argv[2:]
    os.makedirs(sortie, exist_ok=True)
    for famille in FAMILLES:
        try:
            module = importlib.import_module(famille)
        except ModuleNotFoundError as e:
            if e.name != famille:
                raise
            continue
        for fabrique in module.TOUS:
            nom = fabrique.__name__
            if voulus and nom not in voulus and famille not in voulus:
                continue
            fabrique().exporter(sortie, **getattr(module, "OPTIONS", {}).get(nom, {}))
