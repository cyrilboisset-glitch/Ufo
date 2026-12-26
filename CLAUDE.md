# VIGIE

Le cahier des charges est dans `PROMPT.md` (export du document du 2026-12-23). Le lire en entier.
Une phase à la fois, puis attendre la validation. Parler en français simple.

## État
- Le 2026-12-23, l'utilisateur a demandé : « Code le jeu en entier ». La règle « une phase à la
  fois » de `PROMPT.md` est levée.
- Phases 1 à 7 codées et essayées sur Linux avec rendu logiciel. Lancé par l'utilisateur sur son
  téléphone Android ; **jamais sur Windows** : images/s, sons et commandes à vérifier.
- Le 2026-12-24, refonte des graphismes demandée (« Améliore les graphisme au max ») : modèles,
  textures, décors, effets, portraits. Le poids en images/s de ces ajouts n'est pas mesuré.
- Le 2026-12-25, tout refait (« Refais les graphismes »). Comparé à la version précédente, mêmes
  scènes : ville en Moyen 6,1 M de triangles (+37 %) et 569 Mo de mémoire graphique (291 avant) ;
  forêt en Moyen 2,3 M (−13 %) ; ville sur mobile 1,0 M (−17 %) et 243 Mo (116 avant).
- Le 2026-12-25, version 0.5 (« Améliore les visages et les cheveux des soldats ainsi que tous les
  graphismes. Pousse au maximum de ce que tu peux faire. ») : seize têtes, cheveux et barbes en
  mèches, tenues et Arrivants cuits en 2048, armes refaites, fiche et encyclopédie en 3D.
  Mesuré sur la même scène de ville, 0.4 puis 0.5 : Moyen 5,8 → 6,3 M de triangles, mémoire graphique
  438 → 396 Mo avec compression (790 sans) ; mobile 0,91 → 1,07 M et 143 → 188 Mo. La compression n'a
  tourné qu'en rendu logiciel : son gain sur une vraie carte graphique reste à constater.
- Le 2026-12-25, version 0.6 (« Améliore encore les graphismes des décors et des combats ») : effets
  simulés, murs qui cassent en morceaux, gravats, toits et étages, façades, nid et Fosse refaits.
  Mesuré sur les mêmes scènes, 0.5 puis 0.6 (textures non compressées) : ville en Moyen 7,3 → 8,3 M de
  triangles ; ville sur mobile 1,43 → 1,60 M ; forêt 2,6 → 2,7 M ; nid 14,8 → 9,7 M.
- Le 2026-12-25, version 0.7 (« Améliore encore les graphismes des personnages et des Arrivant. Les
  dernières améliorations ne sont pas visibles sur smartphone. ») : rendu du téléphone plus net, Arrivants,
  armures et civils refaits. Mesuré sur les
  mêmes scènes, 0.6 puis 0.7 : ville en Moyen 8,3 → 9,5 M de triangles ; ville sur mobile 1,59 → 1,67 M ;
  nid sur mobile 1,00 → 1,20 M. Textures chargées sur Android : 86 Mo en ville, 48 Mo dans le nid (calcul
  d'après les fichiers, pas mesuré sur un appareil). En Équilibré, la 3D passe de 720 à 1080 lignes.
- Le 2026-12-26, **la 0.7 a planté sur le téléphone de l'utilisateur** (« Il plente »). La trace Android
  qu'il a envoyée désigne le son : les boucles (musiques, ambiances) avaient `loop_end` égal au nombre
  d'échantillons, or il est compris dans la boucle. Le moteur lisait donc un échantillon hors du son.
  La faute datait de la première version. Corrigée en 0.7.2 ; à confirmer sur l'appareil.
  La 0.7.1 avait, à tort, accusé les graphismes : ses précautions (matières simples en Équilibré, pas de
  MSAA, globe réduit) restent en place tant que la 0.7.2 n'est pas confirmée.
- Le 2026-12-26, version 0.7.3 (« Revoi la mise en page pour que tout rentre sur smartphone ») : avant,
  à 800×360 unités, 8 écrans sur 37 débordaient (base et combat : les choix de tir sortaient de l'écran)
  et les grandes fenêtres passaient sous la caméra.
  Essayé sur ordinateur seulement ; à confirmer sur l'appareil.
- Mesures de la phase 0 sur le PC cible toujours attendues.

## Architecture
- `data/` : tous les chiffres (armes, aliens, bâtiments, recherches, cartes à modules…).
- `regles/` : règles sans affichage, hasard à graine, états en dictionnaires sauvegardables.
- `jeu/` : affichage et interface. `jeu/principal.gd` enchaîne les écrans.
- `tests/` : règles (`test_*.gd`), campagne jouée par un robot, essais de l'interface réelle.

## Cibles
- PC Windows (cahier des charges).
- Smartphone et tablette, demandé en plus le 2026-12-23. `PROMPT.md` ne le mentionne pas encore.
  Android : APK. iPhone/iPad : version web (pas encore hébergée) ; une application native
  demanderait un Mac et un compte développeur Apple.

## Décisions
- Mobile : niveaux Beau, Équilibré (par défaut) et Léger, objectifs 30, 30 et 60 images/s (choix
  provisoire). Pas de SDFGI, SSIL, SSAO, SSR ni brouillard volumétrique. La 3D est rendue en
  résolution réduite, l'interface reste nette. Sur le web, textures réduites pour charger vite.
- Android : moteur de rendu Mobile (Vulkan). Web : Compatibilité, sans threads.
- Le dépôt GitHub est public : n'y rien mettre de privé.
- Godot 4.8 stable, GDScript typé, Forward+ ; niveau Bas en Compatibilité (second lancement).
- Niveaux de qualité dans `data/qualite.json`.
- `preload` plutôt que `class_name` : le projet se lance sans étape d'import préalable.
- Ressources externes : textures photographiées, ciels HDRI et quelques objets scannés de
  Poly Haven (CC0, auteurs dans `CREDITS.md`), depuis le 2026-12-25. Le reste (vêtements,
  armures, Arrivants, véhicules, bâtiments, sons, musiques) est généré par code. Police de symboles
  tirée de DejaVu (`polices/`), car le web et Android n'ont pas ces signes.
- `outils/banques.py` télécharge et prépare (teintes recalées sur les anciennes textures pour
  garder l'éclairage) ; `outils/modeles/photo.py` assemble et allège les modèles scannés.
  Surfaces `photo_<nom>` → textures `textures/p_<nom>_{a,n,o}.img`. `matieres.py` n'écrase pas
  les textures photographiées.
- Essayés puis écartés : les touffes d'herbe scannées, invisibles à l'échelle du jeu.
- L'environnement cloud « ufo » autorise api.polyhaven.com et dl.polyhaven.org.
- Troisième refonte des graphismes, le 2026-12-25 (« Refais les graphismes »).
- Personnages : corps MakeHuman (CC0, paquet `anny`) habillés, sculptés puis cuits sur un modèle
  léger par `outils/modeles/{corps,atelier,soldats,armures,etres}.py` → surfaces et textures `m_*`
  (`outils/installer_textures.py`). Prénoms accordés au visage (visage impair : femme).
- Arrivants : sculptés en volume (`argile.py` : champ de distances, puis surface), espèces dans `etres.py`.
  `poids.py` : un os n'agit que s'il est visible de l'intérieur du corps, sinon la main qui pend contre
  la cuisse étire les plaques de hanche.
- Armures (`armures.py`) : lignes, vis, peinture et marquages (`gravure.py`) sont des distances portées par
  les sommets, dessinées par la matière. Deux pièces qui se recouvrent : couches et décalages différents.
- Dépliage des textures (`atelier.deplier`, avec xatlas) : peu de pixels pour les faces cachées, davantage
  pour le casque, les épaules et le sac, vus d'en haut.
- Civils : trois tenues (`civil_`, `civil2_` manteau, `civil3_` chantier), choisies d'après le numéro.
- Téléphone : sur Android, le jeu lit `textures_mobiles/*.etc` (ETC2 préparé par
  `outils/textures_mobiles.gd`), pas `textures/`. Oublier de le relancer donne des modèles neufs avec
  d'anciennes textures. `jeu/cadence.gd` baisse la finesse de la 3D si le téléphone rame.
- Têtes (`outils/modeles/tetes.py`, morphologies dans `visages.py`) : modèles `tete_<h|f><1-8>`,
  un par visage. Cheveux et barbes (`outils/modeles/coiffures.py`) : bandes de mèches et couches de
  poils ras, modèles `cheveux_<tête>_<coupe>`. Installation : `outils/installer_tetes.py`.
  `jeu/visages.gd` choisit tête, teint, coupe, barbe et yeux d'après un numéro ; les choix permis
  sont dans `data/visages.json`. Le contour d'une barbe (`profil_barbe`) sert aussi à l'ombre
  peinte sur la peau : changer l'un oblige à refaire les barbes et les têtes d'hommes.
- Shaders du jeu : `peau`, `cheveux`, `oeil`, `tenue`, `alien`, `decor` (textures projetées sur trois
  axes), `decor_photo`, `feuillage`. `surface.gdshaderinc` ajoute saleté, neige, sable et pluie selon
  le décor ; réglage par `Matieres.climat`.
- Lire une trace Android : le moteur exporté n'a pas de noms de fonctions. Vérifier que le « BuildId »
  est celui de l'APK, puis désassembler l'adresse #00 (`capstone`) et la comparer au code de Godot
  (étiquette `4.8-stable`). Le pilote son d'Android est `platform/android/audio_driver_opensl.cpp`.
- Fautes de mémoire dans le son : `valgrind godot --headless --path . -s tests/essai_son.gd`.
- Plantages sur téléphone : `scripts/garde.gd` pose un témoin tant que le jeu est à l'écran. S'il reste,
  niveau Léger et écran « Arrêt du jeu » (version, étape, appareil, dernières erreurs) ; au deuxième arrêt
  de suite, `user://override.cfg` fait démarrer en OpenGL. Actif sur mobile, ou avec `++ --garde`.
- Pour chercher une faute graphique de téléphone : SwiftShader (lit l'ETC2 tel quel) avec
  `outils/essais/surface_xlib.c` et `--gpu-validation`. Ses couleurs sont délavées : juger l'image avec
  lavapipe. MSAA et « alpha to coverage » déclenchaient des fautes : retirés sur Android.
- Après un redémarrage de la machine, Godot peut s'arrêter sur « Illegal instruction » : vieux cache
  Mesa. Lancer avec `MESA_SHADER_CACHE_DISABLE=true`.
- Captures du rendu Mobile sans carte graphique : passer par `outils/essais/sans_demi_precision.c`, sinon
  le pilote logiciel perd le soleil (constaté aussi sur une scène Godot vide). Avec elle, les réglages
  mobiles sont équilibrés de jour et de nuit.
- `jeu/compression_gpu.gd` : jamais chargé sur le web, où `RenderingDevice` n'existe pas (le jeu n'y
  démarrait plus). Après chaque export web, l'ouvrir dans un navigateur.
- Niveau Bas : textures limitées à 1024, car le mode Compatibilité ne compresse pas.
- `jeu/compression.gd` compresse les textures au chargement avec la carte graphique (BC7 et BC5),
  car un jeu exporté ne peut pas utiliser le compresseur de l'éditeur. Sans effet en rendu
  logiciel, sauf `Compression.forcer`.
- Tenues (`outils/modeles/soldats.py`) : `A.sangle` pose une bretelle sur le corps lissé ; toute bande
  fine passe par `bande=True`, sinon l'usure des bords la blanchit. `_faces_cachees` retire ce qui ne se
  voit pas : 240 rayons, car 40 laissaient des trous sous les bretelles.
- Fabrication en parallèle : deux ou trois cuissons à la fois au plus avec 15 Go de mémoire.
- Web : la couleur des visages reste en 1024, les autres textures de personnages en 512.
- Effets (`jeu/effets.gd`) : planches de 64 images calculées par un simulateur de gaz
  (`outils/effets/fluide.py` → `textures/fx_*.img` : chaleur, lumière du haut, lumière de droite, opacité)
  et éclairées par `jeu/fluide.gdshaderinc`. `Effets.simple` (mobile, web et niveau Bas) en réduit le nombre.
- Destruction : `carte["ruines"]` garde ce qui occupait la case ; `Decors._ruine` y pose les gravats
  (`outils/modeles/ruines.py`).
- Toits (`jeu/toits.gd`) : bâtiments repérés sur la carte, un seul maillage par toit (`jeu/assemblage.gd`).
  Un toit s'écarte s'il cache une unité visible, le curseur ou le centre de la vue ; il disparaît quand
  60 % de l'intérieur est exploré ou qu'un mur tombe. Fermé, il prend l'éclairage de ce qui l'entoure.
- Parois du nid et de la Fosse (`jeu/massif.gd`) : surface continue par morceaux de 8 cases, refaite
  autour d'un mur détruit. Au-dessus du rez-de-chaussée, les anciens murs par case servent encore.
- Façades : pièces de `outils/modeles/facades.py`, accrochées par `Decors._habiller` (mur à z = 0).
- Brume au sol (`jeu/nappe.gdshader`) et incendies lointains : absents si `Effets.simple`.
- `jeu/vitrine.gd` : personnage, Arrivant ou arme en 3D dans la fiche et l'encyclopédie.
- Étalonnage des couleurs par décor : « ombres » et « clairs » dans `data/biomes.json`.
- Les réverbères sont sur la couche 4, que leur propre lumière ignore, sinon leur cadre la découpe.
- Transport `navette` : vu en coupe pendant le combat ; `albatros`, fermé, sert au hangar.
- Gros objets : les cases voisines forment une seule voiture, un fourgon ou un conteneur
  (`_gros` dans `jeu/decors.gd`).
- Compatibilité (niveau Bas) : la lune y est réduite de moitié, car ce mode ajoute les lumières à
  ombres sans les compresser (`appliquer_qualite` dans `jeu/combat_vue.gd`).
- Vue de la base : creusée dans un relief de roche calculé (`_creer_roche` dans `jeu/base_vue.gd`).
- Écran de moins de 520 points de haut (`UI.petit`) : boutons serrés, icône au-dessus (`UI.compacter`),
  carte du soldat réduite, ennemis sur deux colonnes, la confirmation remplace les boutons d'action.
- Tout nouvel écran doit passer `tests/essai_mise_en_page.gd` à 800×360 (l'ajouter à son parcours).
- Caméra du téléphone : `UI.zone_sure` retire la même chose à gauche et à droite, pour les deux sens.
- Texte limité à hauteur/300 (« Grand » à 360 de haut, « Très grand » à partir de 420).
- Jour et nuit : lune, lumière d'appoint, ambiance et exposition par biome dans `data/biomes.json`.
- Globe : `outils/terre.py` (image satellite MIT, villes GeoNames CC BY). Les cartes de nuit de
  la NASA trouvées dans d'autres paquets sont écartées : origine non prouvée.
- Interface : thème dans `jeu/ui.gd`, icônes au trait dans `jeu/icones.gd`, police Barlow (OFL).
  Le nom d'une unité ne s'affiche que si elle est choisie ou survolée.
- Les noms de modèles sont parfois composés dans le code (`"roc_" + taille`) : avant de supprimer
  un fichier de `modeles/` ou `textures/`, lancer `tests/test_ressources.gd`.
- Quitter : toujours passer par `scripts/fermeture.gd`. Godot 4.8 se bloque sinon quand des
  matières sont encore en préparation (constaté 6 fois sur 6 juste après un chargement).
- Modèles : `outils/modeles/*.py` (Blender en module Python `bpy`) → fichiers glTF →
  `outils/convertir.gd` → `modeles/*.scn`. La couleur de sommet porte l'ombrage ambiant ; le nom
  de chaque surface désigne sa matière (`jeu/matieres.gd`). Repère : y en haut, -z devant.
- Textures : `outils/matieres.py` → `textures/*.img` (WebP ; l'extension évite l'import). Elles
  sont à inclure dans les exports (`include_filter`).
- Personnages : squelettes construits par ces scripts, animés par code (`jeu/personnage.gd`,
  cinématique inverse à deux os).
- Noms et barres de vie : dessinés à l'écran par `jeu/marqueurs.gd` (taille constante).
- Éclairage : garder faible la lumière des lampes, du feu et des tirs ; la neige sature vite.
- Équilibrage ajusté par le robot : dégâts des Arrivants × 1,15 à l'acte 2 et × 1,5 à l'acte 3
  et dans la Fosse ; frapper au contact coûte 45 % des PA ; l'équipement d'un soldat mort est
  récupéré après une victoire.
- Scène principale `scenes/jeu.tscn` ; avec `--diagnostic`, elle ouvre la vitrine de la phase 0.
- Exposition et lumière ambiante réglées par niveau (le mode Compatibilité est plus sombre).

## Commandes
- Export (dossier `build/`, ignoré par git ; modèles d'export 4.8 requis) :
  `godot --headless --path . --export-release Web build/web/index.html`
  `godot --headless --path . --export-release Android build/vigie.apk`
  `godot --headless --path . --export-release Windows build/windows/VIGIE.exe`
  Le zip Windows contient aussi `outils/windows/LANCER_JEU_BAS.bat` et les licences.
  Android : JDK 17, SDK avec `platform-tools/adb`, `build-tools/36.1.0/apksigner`, les dossiers
  `platforms/android-36` et `cmdline-tools/latest`, clé donnée par les variables
  `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`, `_USER`, `_PASSWORD`. La clé n'est pas dans le dépôt.
- Voir l'interface tactile sur PC : ajouter `-- --tactile`.
- Tests : voir `README.md`.
- Captures sans écran : `xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . ++ --diagnostic --chauffe=2 --duree=2 --sortie=/chemin`
