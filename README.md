# VIGIE (nom de code)

Jeu solo en français : stratégie mondiale et combat tactique au tour par tour contre une
invasion extraterrestre, en 2041. Fait avec Godot 4.8.

## Jouer sur un PC Windows

1. Décompresse `VIGIE_Windows.zip` (fourni à part, il n'est pas dans le dépôt).
2. Double-clique sur `VIGIE.exe`. Windows peut afficher un avertissement, car le programme
   n'est pas signé : « Informations complémentaires », puis « Exécuter quand même ».
3. Si le jeu est lent ou ne s'ouvre pas, lance `LANCER_JEU_BAS.bat` (rendu simplifié).

## Jouer sur Android

Installe `vigie.apk` (fourni à part). Android demande d'autoriser l'installation d'une
application inconnue. Téléphone ou tablette 64 bits.

## iPhone et iPad

La version web se construit et fonctionne dans un navigateur qui imite un iPhone, mais elle
n'est hébergée nulle part et n'a pas été essayée dans Safari.

## Comment on joue

- **Globe** : le temps avance avec ▶, ▶▶ ou ▶▶▶ et s'arrête à chaque incident. Les alertes
  permettent d'intercepter un vaisseau ou d'envoyer une équipe.
- **Base** : case « + » pour construire, salle pour la gérer. Les salles doivent se toucher.
- **Combat** : chaque action est d'abord montrée (chemin, coût en PA, vue, chances), puis
  confirmée. Garder des PA permet de tirer pendant le tour adverse.
- **Fiche d'un soldat** : fais glisser pour le tourner, touche-le pour voir son visage de près,
  « Casque » pour voir son armure complète. L'encyclopédie montre aussi Arrivants et armes en 3D.
- **But** : capturer un Chœur puis un Architecte vivants, descendre dans la Fosse et détruire
  le cœur.
- **Défaite** : six régions perdues, deux mois de suite dans le rouge ou plus aucune base.

| Action | Souris et clavier (modifiable) | Écran tactile |
|---|---|---|
| Choisir un soldat, une case, une cible | clic gauche | toucher |
| Confirmer | second clic, Entrée ou bouton | second toucher ou bouton |
| Déplacer la vue | ZQSD (WASD), glisser | un doigt |
| Tourner la vue | A et E (Q et E), clic droit glissé, ⟲ ⟳ | deux doigts, ⟲ ⟳ |
| Zoomer | molette | pincer |
| Soldat suivant, s'accroupir, recharger | Tab, C, R | boutons |
| Étage, fin du tour, pause | Page ▲▼, F, Espace | boutons |

## Lancer depuis les sources

    godot --path .

Voir la mise en page d'un téléphone sur ordinateur : `godot --path . ++ --tactile`.

## Refaire les textures et les modèles

Les fichiers de `textures/` et `modeles/` sont dans le dépôt : rien à refaire pour jouer.

    python3 outils/matieres.py textures              # il faut NumPy et Pillow
    # Ressources photographiées (Poly Haven, CC0), gardées dans un cache hors du dépôt :
    python3 -I outils/banques.py /tmp/cache textures
    python3 -I outils/banques.py /tmp/cache ciels
    python3 -I outils/banques.py /tmp/cache modeles
    python -I outils/modeles/photo.py /tmp/cache /tmp/glb   # Python avec le module bpy
    godot --headless --path . -s outils/convertir.gd -- /tmp/glb
    python -I outils/modeles/feuillages.py /tmp/cache       # rameaux et feuilles des arbres
    python outils/modeles/generer.py /tmp/glb        # armes, décors, véhicules (module bpy)
    godot --headless --path . -s outils/convertir.gd -- /tmp/glb
    # Effets, simulés (il faut aussi Numba ; quelques minutes) :
    python3 outils/effets/fluide.py textures explosion 128 256
    python3 outils/effets/fluide.py textures souffle 96 128
    python3 outils/effets/fluide.py textures fumee 96 192
    python3 outils/effets/fluide.py textures feu 88 192
    python3 outils/effets/marques.py textures

Personnages et Arrivants (sculptés finement, puis « cuits » sur un modèle léger ; deux à quatre
minutes chacun). Il faut les modules `bpy`, `numba`, `scikit-image`, `scipy` et `xatlas`, et le dossier `data/mpfb2` du paquet Python `anny` (MakeHuman, CC0) :

    export VIGIE_CORPS=/chemin/anny/data/mpfb2 VIGIE_CACHE=/tmp/cache_corps VIGIE_TAILLE=2048
    python outils/modeles/armures.py /tmp/persos soldat_egide_h   # et les autres noms de TOUS
    python outils/modeles/etres.py /tmp/persos arpenteur          # les huit Arrivants
    python outils/modeles/etres.py --apercu /tmp/apercus arpenteur   # image rapide, sans cuisson
    python3 outils/installer_textures.py /tmp/persos 2048 1024
    godot --headless --path . -s outils/convertir.gd -- /tmp/persos

Têtes, cheveux et barbes (mêmes variables) :

    python outils/modeles/tetes.py /tmp/tetes f1               # h1 à h8, f1 à f8
    python outils/modeles/coiffures.py /tmp/tetes f1:queue     # tête:coupe ou tête:barbe
    python3 outils/installer_tetes.py /tmp/tetes
    godot --headless --path . -s outils/convertir.gd -- /tmp/tetes

Globe (`bmng.jpg` du paquet `basemap-data`, `cities1000.json` du paquet `geonamescache`) :

    python3 -I outils/terre.py bmng.jpg cities1000.json textures

Textures du téléphone, compressées à l'avance (dossier `textures_mobiles/`, hors du dépôt). **À relancer
avant chaque export Android**, sinon l'APK garde les anciennes :

    godot --headless --path . -s outils/textures_mobiles.gd

## Tests

    godot --headless --path . -s tests/test_phase0.gd
    godot --headless --path . -s tests/test_combat.gd
    godot --headless --path . -s tests/test_campagne.gd
    godot --headless --path . -s tests/test_ressources.gd   # modèles et textures tous présents
    godot --headless --path . -s tests/test_cadence.gd      # réglage automatique de la finesse
    # Une campagne entière jouée par le programme (10 à 20 minutes) :
    godot --headless --path . -s tests/partie_complete.gd -- veteran 2
    # Essais de l'interface réelle, avec captures (il faut un écran ou xvfb) :
    godot --path . -s tests/essai_jeu.gd -- --photos=/chemin
    godot --path . -s tests/essai_strategie.gd -- --photos=/chemin
    godot --path . -s tests/essai_combats.gd -- --photos=/chemin
    # Photos pour juger l'image : une mission, la base, les personnages.
    godot --path . -s tests/photo_combat.gd -- --type=crash --biome=village --tout --sortie=/chemin/nom
    # (ajouter --especes pour voir un Arrivant de chaque sorte)
    godot --path . -s tests/photo_base.gd -- --sortie=/chemin/nom
    godot --path . -s tests/photo_modeles.gd -- --sortie=/chemin/nom
    godot --path . --fixed-fps 12 -s tests/photo_combat.gd -- --type=ville --effets --tout --sortie=/chemin/nom
    godot --path . -s tests/photo_ecrans.gd -- --sortie=/chemin --ecrans=titre,globe,fiche

## Tests et versions automatiques

À chaque modification de la branche principale et à chaque pull request, GitHub lance les tests rapides,
puis construit les versions web, Windows et Android (`.github/workflows/vigie.yml`). Elles se téléchargent
14 jours en bas de la page du build, dans l'onglet « Actions ». Rien n'est publié.

La campagne complète et les essais de l'interface se lancent à la main : « Actions », « VIGIE »,
« Run workflow », puis cocher la case.

L'APK d'une pull request est signé avec une clé temporaire : il ne met pas à jour un jeu déjà installé.
Sur la branche principale, il prend la vraie clé si ces secrets existent (« Settings », « Secrets and
variables », « Actions ») : `ANDROID_KEYSTORE_BASE64` (le fichier de clé en base64),
`ANDROID_KEYSTORE_USER` (l'alias) et `ANDROID_KEYSTORE_PASSWORD`.

## Mesurer les performances du PC

Double-clique sur `LANCER_DIAGNOSTIC.bat` (il télécharge Godot, environ 70 Mo), attends
environ 2 minutes, puis envoie `resultats/diagnostic.md` et les captures.
