# VIGIE (nom de code)

Phase 0 : diagnostic de la machine et scène vitrine de nuit sous la pluie.

## Sur le PC Windows

1. Télécharge le dépôt (bouton **Code → Download ZIP** sur la branche de travail) et décompresse-le.
2. Double-clique sur `LANCER_DIAGNOSTIC.bat`. La première fois, il télécharge Godot 4.8 (environ 70 Mo).
3. Attends environ 2 minutes sans toucher à rien. La fenêtre s'ouvre deux fois.
4. Le dossier `resultats` s'ouvre : envoie `diagnostic.md` et les quatre captures.

## Regarder la scène

Lance `godot\Godot_v4.8-stable_win64.exe --path .` depuis le dossier du projet.
Touches 1 à 3 : Ultra, Élevé, Moyen. Glisser : tourner. Molette : zoom. F12 : capture.

Niveau Bas : ajoute `--rendering-method gl_compatibility`.

## Sur smartphone et tablette

**Android** : installe `vigie.apk` (fourni à part, il n'est pas dans le dépôt). Android demande
d'autoriser l'installation d'une application inconnue. Téléphone ou tablette 64 bits.

Un doigt : tourner. Deux doigts : zoomer. Boutons : Beau, Équilibré, Léger.
**Mesurer** dure environ 30 secondes, puis affiche un tableau : fais-en une capture d'écran.

**Web (iPhone, iPad)** : la version se construit, mais n'est hébergée nulle part pour l'instant.

## Tests

    godot --headless --path . -s tests/test_phase0.gd
