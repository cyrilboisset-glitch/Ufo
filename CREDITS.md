# Crédits et licences

| Élément | Origine | Licence |
|---|---|---|
| Godot Engine 4.8 (non inclus dans le dépôt) | godotengine.org | MIT |
| Modèles 3D (`modeles/`) : tenues, armures, Arrivants, armes, appareils, véhicules, la plupart des décors | construits par les scripts `outils/modeles/` | œuvre du projet |
| Corps et visages humains (base des soldats, des civils et de la carrure des Arrivants) | maillage et morphologies MakeHuman / MPFB2, tirés du paquet Python `anny` 0.6.2 (dossier `data/mpfb2`) | CC0 1.0 |
| Image de la Terre (`textures/globe.img`) | « Blue Marble », tirée du paquet Python `basemap-data` 2.0.0, © 2011 Jeffrey Whitaker ; retouchée par `outils/terre.py` | MIT, voir `textures/LICENCE_globe.txt` |
| Lumières des villes (`textures/globe_masques.img`) | dessinées d'après la liste des villes de GeoNames (geonames.org), tirée du paquet Python `geonamescache` 3.0.2 | données CC BY 4.0, paquet MIT |
| Nuages, icônes, repères du globe | dessinés par `outils/terre.py`, `jeu/icones.gd` et `jeu/globe.gd` | œuvre du projet |
| Polices Barlow et Barlow Condensed (`polices/barlow_*.police`) | © 2017 The Barlow Project Authors, github.com/jpt/barlow | SIL OFL 1.1, voir `polices/LICENCE_Barlow.txt` |
| Caisses, barils, rochers, fougères, souches, barrières, réverbères, objets de rue, tonneaux, meubles | Poly Haven, allégés par `outils/modeles/photo.py` (détail ci-dessous) | CC0 |
| Textures photographiées et ciels (liste ci-dessous) | Poly Haven, préparés par `outils/banques.py` | CC0 |
| Autres textures (`textures/`) | calculées par `outils/matieres.py` | œuvre du projet |
| Shaders, portraits | générés par le code de ce dépôt | œuvre du projet |
| Blender 5.3 (module `bpy`), Pillow, NumPy, Numba, SciPy, scikit-image, xatlas | outils de fabrication seulement, non distribués | GPL, MIT-CMU, BSD, MIT |
| Bruitages, ambiances et musiques | synthétisés par `jeu/audio.gd` | œuvre du projet |
| Textes, noms, cartes, règles | écrits pour ce projet | œuvre du projet |
| Icône `icon.svg` | dessinée pour ce projet | œuvre du projet |
| `polices/symboles.police` (renommée « VigieSymboles ») | extrait de DejaVu Sans | Bitstream Vera / DejaVu, voir `polices/LICENCE_DejaVu.txt` |

Les versions exportées (Windows, Android, web) embarquent le moteur Godot, sa police par
défaut et ses bibliothèques (licences : godotengine.org/license).

## Ressources Poly Haven (polyhaven.com), licence CC0

La licence CC0 n'impose aucune mention ; les auteurs sont cités par reconnaissance. Elle a été
vérifiée dans les conditions de l'API publiées par Poly Haven
(github.com/Poly-Haven/Public-API, `ToS.md`), la page polyhaven.com/license n'étant pas
accessible depuis le serveur de fabrication. Les textures sont réduites et recalées en teinte,
deux barils sont repeints, les modèles sont allégés.

| Ressource | Auteurs | Emploi |
|---|---|---|
| forrest_ground_01, snow_02, sand_01, asphalt_02 | Rob Tuytel | herbe, neige, sable, asphalte |
| old_planks_02, metal_plate, red_brick_03, sandstone_blocks_05, blue_metal_plate | Rob Tuytel | plancher, tôle, brique, grès, métal peint |
| brown_mud_dry | Rob Tuytel | terre |
| brushed_concrete | Dario Barresi, Dimitrios Savva | béton |
| rock_face_03 | Dario Barresi, Rico Cilliers | roche |
| wood_planks | Amal Kumar | bois |
| pine_bark | Dimitrios Savva | écorce |
| rust_coarse_01 | Dimitrios Savva, Rico Cilliers | rouille |
| hessian_230 | colormass, Rico Cilliers | tissu |
| wooden_crate_02 | James Ray Cock, Jurita Burger | caisses |
| Barrel_02 | Jorge Camacho | barils |
| barrel_03 | Serhii Khromov | barils |
| rock_moss_set_02 | Kless Gyzen | rochers, cailloux |
| boulder_01 | Rico Cilliers | gros rochers |
| street_lamp_01 | Josh Dean | réverbères |
| old_military_crate | Jack Mavar | caisses militaires |
| metal_jerrycan | Sean Buckley | jerricans |
| cardboard_box_01 | Rahul Chaudhary | cartons |
| portable_generator, utility_box_01 | James Ray Cock | groupe électrogène, coffret |
| old_tyre | MP | pneus |
| trashbag | Benny Weimer | sacs poubelle |
| water_manhole_cover | Raunox | plaques d'égout |
| fire_hydrant | Gonçalo Felício | bornes d'incendie |
| fir_sapling, island_tree_02 | Rob Tuytel, Rico Cilliers | rameaux de sapin et feuilles (photographiés en 2D) |
| namaqualand_boulder_02 | Greg Zaal, Rico Cilliers | rochers du désert |
| namaqualand_boulder_04 | Jenelle van Heerden | gros rochers du désert |
| fern_02 | Rob Tuytel, Rico Cilliers | fougères |
| tree_stump_01, dead_tree_trunk | Rob Tuytel | souches, troncs |
| concrete_road_barrier | Amal Kumar | barrières |
| wine_barrel_01 | James Ray Cock | tonneaux |
| cement_bag | PierreB3D | sacs de ciment |
| metal_tool_chest | Yann Kervran, John Hutcheson | coffre à outils |
| metal_trash_can | GurJas Studios | poubelles |
| painted_wooden_cabinet | Kirill Sannikov | commodes |
| WoodenChair_01 | Jake Mobley | chaises |
| wooden_bookshelf_worn | Ulan Cabanilla | bibliothèques |
| WoodenTable_03 | Gabriel Radić | tables |
| winter_evening | Sergej Majboroda | ciel du village |
| misty_pines, goegap, kloppenheim_07, rogland_clear_night | Greg Zaal | ciels : forêt, désert, zone industrielle, Fosse |
| cobblestone_street_night | Greg Zaal, Jenelle van Heerden | ciel de la ville |
| small_cave | Andreas Mischok | ciel du nid |
