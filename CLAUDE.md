# VIGIE

Le cahier des charges est dans `PROMPT.md` (export du document du 2026-12-23). Le lire en entier.
Une phase à la fois, puis attendre la validation. Parler en français simple.

## État
- Phase 0 : écrite et testée sur Linux avec rendu logiciel. Mesures sur le PC cible **en attente**
  (`resultats/diagnostic.md` produit par `LANCER_DIAGNOSTIC.bat`).

## Cibles
- PC Windows (cahier des charges).
- Smartphone et tablette, demandé en plus le 2026-12-23. `PROMPT.md` ne le mentionne pas encore.
  Android : APK. iPhone/iPad : version web (pas encore hébergée) ; une application native
  demanderait un Mac et un compte développeur Apple.

## Décisions
- Mobile : niveaux Beau, Équilibré (par défaut) et Léger, objectifs 30, 30 et 60 images/s (choix
  provisoire). Pas de SDFGI, SSIL, SSAO, SSR ni brouillard volumétrique. La 3D est rendue en
  résolution réduite, l'interface reste nette. Textures 512 partagées pour charger vite.
- Android : moteur de rendu Mobile (Vulkan). Web : Compatibilité, sans threads.
- Le dépôt GitHub est public : n'y rien mettre de privé.
- Godot 4.8 stable, GDScript typé, Forward+ ; niveau Bas en Compatibilité (second lancement).
- Niveaux de qualité dans `data/qualite.json`.
- `preload` plutôt que `class_name` : le projet se lance sans étape d'import préalable.
- Phase 0 sans ressource externe : formes simples et textures de bruit 1K générées par code.
  Les vrais modèles (CC0) arrivent en phase 3.
- Exposition et lumière ambiante réglées par niveau (le mode Compatibilité est plus sombre).

## Commandes
- Export (dossier `build/`, ignoré par git ; modèles d'export 4.8 requis) :
  `godot --headless --path . --export-release Web build/web/index.html`
  `godot --headless --path . --export-release Android build/vigie.apk`
  Android : JDK 17, SDK avec `platform-tools/adb`, `build-tools/36.1.0/apksigner`, les dossiers
  `platforms/android-36` et `cmdline-tools/latest`, clé donnée par les variables
  `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`, `_USER`, `_PASSWORD`. La clé n'est pas dans le dépôt.
- Voir l'interface tactile sur PC : ajouter `-- --tactile`.
- Tests : `godot --headless --path . -s tests/test_phase0.gd`
- Captures sans écran : `xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . ++ --diagnostic --chauffe=2 --duree=2 --sortie=/chemin`
