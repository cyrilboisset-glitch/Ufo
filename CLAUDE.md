# VIGIE

Le cahier des charges est dans `PROMPT.md` (export du document du 2026-12-23). Le lire en entier.
Une phase à la fois, puis attendre la validation. Parler en français simple.

## État
- Phase 0 : écrite et testée sur Linux avec rendu logiciel. Mesures sur le PC cible **en attente**
  (`resultats/diagnostic.md` produit par `LANCER_DIAGNOSTIC.bat`).

## Décisions
- Godot 4.8 stable, GDScript typé, Forward+ ; niveau Bas en Compatibilité (second lancement).
- Niveaux de qualité dans `data/qualite.json`.
- `preload` plutôt que `class_name` : le projet se lance sans étape d'import préalable.
- Phase 0 sans ressource externe : formes simples et textures de bruit 1K générées par code.
  Les vrais modèles (CC0) arrivent en phase 3.
- Exposition et lumière ambiante réglées par niveau (le mode Compatibilité est plus sombre).

## Commandes
- Tests : `godot --headless --path . -s tests/test_phase0.gd`
- Captures sans écran : `xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . ++ --diagnostic --chauffe=2 --duree=2 --sortie=/chemin`
