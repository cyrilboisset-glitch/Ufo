# Prompt du jeu VIGIE, stratégie et tactique

## Mode d’emploi

1. Exporte ce document en Markdown.
2. Place le fichier dans un dossier vide et nomme-le `PROMPT.md`.
3. Ouvre Claude Code dans ce dossier et écris : « Lis PROMPT.md en entier. Réalise la phase 0, puis arrête-toi et attends ma validation. »
4. Teste chaque phase avant de demander la suivante.

Tout ce qui suit s’adresse à Claude Code.

## Rôle, objectif et règles de travail

Tu es directeur technique, game designer et directeur artistique. Crée **VIGIE** (nom de code), un jeu PC solo en français qui mêle stratégie mondiale et combat tactique au tour par tour contre une invasion extraterrestre.

Le jeu est entièrement original. Ne reprends aucun nom, visuel, son, carte ou texte d’un jeu existant.

**Machine cible :** PC Windows, 8 Go de RAM, disque dur mécanique. La carte graphique est à identifier en phase 0.

**Règles de travail**

- Avance par phases. Chaque phase doit se lancer et se jouer.
- À la fin d’une phase, arrête-toi. Dis ce qui marche, ce qui manque et comment tester.
- Ne déclare rien terminé sans l’avoir exécuté et vérifié par des tests ou des captures d’écran.
- Mets les données (armes, ennemis, bâtiments, recherches) dans des fichiers séparés, jamais en dur dans le code.
- Sépare les règles du jeu de l’affichage. Les règles se testent sans fenêtre, avec un hasard à graine fixe.
- Fais un commit Git à chaque étape et note les décisions dans `CLAUDE.md`.
- Ne m’interroge que si un choix change le jeu. Sinon, choisis et note-le.
- Vérifie la licence de chaque ressource et liste-la dans `CREDITS.md`.
- Parle-moi en français simple.

## Univers et direction artistique

En 2041, des vaisseaux inconnus sondent la Terre. Le joueur dirige VIGIE, une agence secrète financée par 12 régions du monde. Les envahisseurs, les Arrivants, pilotent leur invasion depuis la Fosse, enfouie sous la glace antarctique.

**Style :** réalisme stylisé et cinématographique, ambiance tendue, lisibilité avant tout.

- Humains : acier bleuté, toile usée, lampes ambrées.
- Arrivants : matières organiques, bioluminescence cyan et violette, géométries impossibles.
- Interface : holographique, sobre, contrastée.

**Décors de combat**

| Biome | Ambiance | Élément fort |
|---|---|---|
| Village alpin | Nuit, neige | Fenêtres éclairées, traces dans la neige |
| Forêt | Pluie, brume | Faisceaux de lampes entre les troncs |
| Désert | Crépuscule | Ombres longues, tempête de sable |
| Ville attaquée | Nuit, sirènes | Incendies, civils, vitres brisées |
| Zone industrielle | Néons | Passerelles, cuves explosives |
| La Fosse | Glace et organique | Architecture vivante qui pulse |

## Technique et graphismes

**Moteur :** Godot 4.8 (version stable du 10 décembre 2026), GDScript typé, moteur de rendu Forward+. Les effets avancés (SDFGI, SSIL, SSR, brouillard volumétrique) demandent Forward+.

**Exigences visuelles**

- Caméra 3D en perspective, rotation libre, zoom, plans cinématiques sur les tirs (désactivables).
- Matériaux PBR complets : couleur, relief, rugosité, métal.
- Soleil ou lune avec ombres en cascade, lumières dynamiques, lampes torches, éclairs de tir.
- Illumination globale SDFGI, SSIL, SSAO, reflets SSR sur sol mouillé.
- Brouillard volumétrique, halo lumineux, tonemapping AgX, étalonnage couleur par biome.
- Pluie avec surfaces mouillées, neige avec empreintes, cycle jour et nuit.
- Murs destructibles, débris physiques, feu qui se propage, fumée qui bloque la vue.
- Personnages à squelette : attente, marche, course, accroupi, tir, rechargement, blessure, mort, avec transitions fluides.
- Aliens : peau translucide, lueurs pulsantes, dissolution à la mort.
- Traçantes, étincelles, douilles, impacts et traces de brûlure persistants.
- Globe terrestre : limite jour et nuit, lumières des villes, nuages, atmosphère.
- Base vue en coupe 3D, avec personnel animé.

**Niveaux de qualité**

| Niveau | Rendu | Effets | Objectif (images/s) |
|---|---|---|---|
| Ultra | Forward+ | Tous | 30 minimum |
| Élevé | Forward+ | Sans SDFGI | 60 |
| Moyen | Forward+ | Ombres et SSAO, sans SSR ni volumétrique | 60 |
| Bas | Compatibility (au redémarrage) | Ombres simples | 60 |

**Mémoire et chargements**

- Textures 1K, 2K au maximum pour les éléments proches.
- Chargement en arrière-plan, niveaux de détail, instanciation, masquage des objets cachés.

**Ressources gratuites** (vérifier la licence de chaque fichier)

- Poly Haven : ciels HDRI, textures, modèles, en licence CC0.
- ambientCG : matériaux PBR CC0.
- Quaternius : modèles animés CC0.
- Kenney : interface, sons, modèles CC0.

Quand un modèle manque, génère-le par script (Blender en ligne de commande) et garde un style cohérent. Ne mélange pas des modèles très simplifiés avec des textures photo.

## Couche stratégique

### Globe et interception

- Temps en pause, normal ou accéléré. Tout incident met le jeu en pause.
- Les radars détectent les vaisseaux avec une probabilité, pas à coup sûr.
- L’interception se joue en temps réel : distance et posture prudente, normale ou agressive.
- Un vaisseau abattu crée un site de crash. Un vaisseau posé peut être attaqué intact.

| Appareil | Vitesse (km/h) | Rôle |
|---|---|---|
| Faucon (départ) | 2 200 | Intercepteur, 2 armes |
| Gerfaut (à rechercher) | 4 000 | Intercepteur avancé, 2 armes |
| Albatros (départ) | 900 | Transport de 10 soldats |
| Éclat (ennemi) | 1 800 | Petit éclaireur |
| Rôdeur (ennemi) | 2 100 | Source des cœurs de vaisseau |
| Porteur (ennemi) | 3 400 | Source des cristaux |
| Cathédrale (ennemi) | 1 500 | Énorme et très armé |

### Bases

Chaque base est une grille de 7 × 5 cases, avec 6 bases au maximum. Les salles doivent être reliées, et leur disposition devient la carte en cas d’attaque.

| Bâtiment | Coût (k€) | Jours | Entretien (k€/mois) | Effet |
|---|---|---|---|---|
| Puits d’accès | Fourni | 0 | 10 | Entrée obligatoire |
| Quartiers | 300 | 12 | 15 | 30 personnes |
| Laboratoire | 750 | 25 | 35 | 25 scientifiques |
| Atelier | 800 | 30 | 40 | 25 ingénieurs |
| Entrepôt | 200 | 10 | 5 | 50 unités |
| Hangar | 500 | 25 | 30 | 1 appareil |
| Radar | 400 | 15 | 15 | Portée 2 000 km |
| Confinement | 600 | 20 | 25 | 6 spécimens |
| Tourelle | 450 | 18 | 10 | Tire sur l’assaillant |

### Départ et économie

- Base de départ : puits, 2 quartiers, 1 laboratoire, 1 atelier, 1 entrepôt, 2 hangars, 1 radar.
- Effectif : 10 soldats, 20 scientifiques, 15 ingénieurs. Appareils : 1 Faucon, 1 Albatros.
- Trésorerie : 5 000 k€.
- Recrutement (k€) : soldat 40, scientifique 60, ingénieur 50.
- Salaires (k€/mois) : soldat 30, scientifique 30, ingénieur 25.
- Entretien (k€/mois) : Faucon 300, Albatros 200.
- Charges de départ : 1 970 k€ par mois.
- Recettes : 12 régions, de 150 à 700 k€ chacune, 4 200 k€ au total au départ.
- Versement mensuel par région = montant de base × satisfaction / 60.
- Satisfaction de 0 à 100, départ à 60. Mission réussie +5, échouée −10, vaisseau ignoré −3.
- Sous 20, la région pactise avec les Arrivants et ne paie plus.

### Recherche (coût en scientifiques × jours)

| Recherche | Coût | Prérequis | Débloque |
|---|---|---|---|
| Analyse des débris | 100 | Premier site récupéré | Alliage alien |
| Autopsie (par espèce) | 150 | Cadavre | Points faibles affichés |
| Armes électromagnétiques | 300 | Analyse des débris | Fusil électromagnétique |
| Blindage composite | 250 | Analyse des débris | Armure composite |
| Propulsion | 500 | Cœur de vaisseau | Gerfaut |
| Interrogatoire du Chœur | 400 | Chœur vivant, confinement | Position des nids |
| Armes à résonance | 600 | Armes électromagnétiques, cristal | Lance à résonance |
| Armure Égide | 700 | Blindage composite, cristal | Armure Égide |
| Interrogatoire de l’Architecte | 600 | Architecte vivant, confinement | Mission finale |

### Fabrication

Un ingénieur fournit 8 heures de travail par jour de jeu.

| Objet | Heures | Coût (k€) | Matériaux |
|---|---|---|---|
| Fusil électromagnétique | 400 | 60 | 4 alliages |
| Armure composite | 300 | 40 | 6 alliages |
| Lance à résonance | 700 | 150 | 4 alliages, 1 cristal |
| Armure Égide | 900 | 180 | 10 alliages, 2 cristaux |
| Gerfaut | 9 000 | 1 500 | 40 alliages, 1 cœur |

## Combat tactique

### Terrain et tour

- Grille de 40 × 40 à 60 × 60 cases de 1,5 m, sur 3 niveaux au maximum.
- Cartes assemblées à partir de modules conçus à la main, différentes à chaque mission.
- Ordre du tour : joueur, aliens, civils.
- Brouillard de guerre, ligne de vue réelle en 3D, sons directionnels des ennemis invisibles.

### Points d’action (PA)

| Action | Coût |
|---|---|
| Avancer d’une case | 4 PA (6 en diagonale) |
| Pivoter d’un cran | 1 PA |
| S’accroupir ou ouvrir une porte | 4 PA |
| Ramasser un objet | 6 PA |
| Recharger | 15 PA |
| Soigner | 20 PA |
| Lancer une grenade | 25 % des PA maximum |
| Tir au jugé (précision × 0,7) | 25 % des PA maximum |
| Rafale de 3 tirs (précision × 0,6) | 35 % des PA maximum |
| Tir visé (précision × 1,15) | 55 % des PA maximum |

### Toucher et blesser

Chance de toucher = précision du soldat × coefficient de l’arme × coefficient du mode + modificateurs. Le résultat reste entre 5 et 95 %.

| Situation | Modificateur (points) |
|---|---|
| Tireur accroupi | +10 |
| Tireur en hauteur | +10 |
| Cible à demi couverte | −20 |
| Cible très couverte | −40 |
| Nuit sans éclairage | −15 |
| Tireur blessé | −10 |
| Au-delà de la portée optimale | −3 par case |

Exemple : précision 60, fusil (× 1,0), tir visé, cible à demi couverte = 60 × 1,15 − 20 = 49 %.

- Un tir de flanc annule le couvert.
- Dégâts = dégâts de l’arme × hasard entre 0,75 et 1,25 − armure de la face touchée.
- Une blessure grave fait saigner de 2 PV par tour jusqu’aux soins.
- **Tir de réaction :** les PA gardés permettent de tirer pendant le tour adverse. Il se déclenche si réflexes × PA restants / PA maximum dépasse la même valeur chez l’ennemi.
- **Moral (0 à 100) :** −10 à la mort d’un équipier. Sous 50, risque de panique, de fuite ou de tir incontrôlé.
- **Capture :** les armes paralysantes cumulent des points. L’alien tombe quand ce total atteint ses PV restants.

### Missions

| Type | Objectif | Particularité |
|---|---|---|
| Site de crash | Neutraliser et récupérer | Épave fumante, matériel abîmé |
| Vaisseau posé | Prendre le vaisseau | Butin intact, forte défense |
| Attaque de ville | Sauver les civils | Urgence, forte pression politique |
| Nid | Détruire le noyau | Grande carte souterraine |
| Défense de base | Tenir | Carte issue de ta propre base |
| La Fosse | Détruire le cœur | Mission finale en deux étapes |

L’évacuation reste possible. Tout soldat hors du transport au départ est perdu.

### Intelligence des ennemis

États : patrouille, alerte, attaque, contournement, embuscade, repli. L’ennemi n’utilise que ce qu’il voit ou entend. Aucune triche.

### Confort de jeu

Affiche avant validation le trajet, le coût en PA, la ligne de vue et la chance de toucher.

## Soldats, armes et ennemis

Ces valeurs sont un premier équilibrage, à ajuster en jouant.

### Soldats

| Caractéristique | Départ | Maximum |
|---|---|---|
| Points d’action | 50 à 70 | 90 |
| Points de vie | 30 à 45 | 65 |
| Précision | 40 à 70 | 95 |
| Réflexes | 30 à 60 | 90 |
| Sang-froid | 30 à 60 | 90 |
| Force (charge portée) | 20 à 40 | 60 |

- Chaque caractéristique progresse quand elle est utilisée.
- Grades : recrue, caporal, sergent, lieutenant, capitaine, commandant.
- La mort est définitive. Les soldats sont renommables et ont un visage distinct.
- Inventaire à emplacements (mains, ceinture, sac, jambes) avec poids.

### Armes

| Arme | Dégâts | Coefficient | Portée (cases) | Chargeur |
|---|---|---|---|---|
| Pistolet | 20 | 0,9 | 8 | 12 |
| Fusil d’assaut | 30 | 1,0 | 15 | 30 |
| Fusil de précision (sans rafale) | 55 | 1,2 | 30 | 8 |
| Mitrailleuse | 30 | 0,8 | 15 | 60 |
| Lance-roquettes (zone) | 80 | 1,0 | 20 | 1 |
| Fusil électromagnétique | 50 | 1,05 | 18 | 24 |
| Lance à résonance | 80 | 1,1 | 20 | 20 |

Équipement : grenade (45 dégâts, rayon de 2 cases), fumigène, fusée éclairante, trousse de soins, détecteur de mouvement, matraque paralysante, explosif de brèche.

### Armures

| Armure | Avant | Côtés | Arrière |
|---|---|---|---|
| Treillis | 0 | 0 | 0 |
| Composite | 25 | 18 | 12 |
| Égide | 45 | 35 | 25 |

### Les Arrivants

| Espèce | PV | Armure avant / arrière | Comportement | Parade |
|---|---|---|---|---|
| Sondeur | 25 | 0 / 0 | Marque les soldats et reste loin | L’abattre vite |
| Arpenteur | 45 | 10 / 5 | Tire en groupe depuis les couverts | Prendre de flanc |
| Carapace | 110 | 60 / 10 | Charge au corps à corps | Tirer dans le dos, explosifs |
| Écho | 40 | 5 / 5 | Imite bruits et voix, crée de faux contacts | Fusées, contrôle visuel |
| Ravisseur | 70 | 20 / 10 | Emporte les soldats à terre | L’abattre libère le soldat |
| Essaim | 60 | 0 / 0 | Nuée qui masque la vue | Feu et explosifs |
| Chœur | 55 | 15 / 15 | Partage la vision entre aliens | L’éliminer coupe le lien |
| Architecte | 150 | 30 / 30 | Commande et sape le moral | Le capturer vivant |

## Campagne, interface et son

### Campagne

| Acte | Mois de jeu | Menace |
|---|---|---|
| 1. Signaux | 1 à 3 | Éclats, Sondeurs, Arpenteurs |
| 2. Invasion | 4 à 8 | Attaques de villes, Carapaces, Échos, Ravisseurs, nids |
| 3. La Fosse | 9 et après | Cathédrales, Chœurs, Architectes |

**Victoire :** détruire le cœur de la Fosse.

**Défaite :** 6 régions perdues, 2 mois de suite dans le rouge, ou dernière base détruite.

| Difficulté | PV ennemis | Financement |
|---|---|---|
| Recrue | × 0,8 | × 1,2 |
| Vétéran | × 1 | × 1 |
| Cauchemar | × 1,25 | × 0,85 |

Un mode « Acier » impose une sauvegarde unique, sans retour en arrière.

### Interface

- Tout se joue à la souris, avec des raccourcis clavier reconfigurables.
- Première mission guidée, infobulles, encyclopédie remplie par la recherche.
- Taille du texte réglable. Aucune information portée par la couleur seule.
- Sauvegarde libre entre deux actions et sauvegarde automatique à chaque tour.

### Son

- Son spatialisé, ambiances par biome, pas différents selon le sol.
- Musique adaptative : calme, tension, combat.
- Volumes séparés : musique, effets, voix, ambiance.

## Phases de développement et validation

| Phase | Contenu | Validée quand |
|---|---|---|
| 0. Diagnostic | Relever carte graphique, RAM et espace libre. Installer Godot. Créer une scène vitrine de nuit sous la pluie. | Images/s mesurées pour chaque niveau de qualité |
| 1. Prototype | Combat en volumes gris : déplacement, PA, ligne de vue, tir | Un combat 4 contre 4 se joue en entier |
| 2. Règles | Couvert, réaction, moral, destruction, capture, IA | Les tests des formules passent |
| 3. Vitrine graphique | Village alpin de nuit au niveau visuel final | J’approuve les captures et la fluidité |
| 4. Globe | Détection, interception, missions générées | D’une alerte au retour à la base sans bug |
| 5. Gestion | Bases, personnel, recherche, fabrication, économie | 3 mois de jeu cohérents |
| 6. Campagne | Toutes les espèces et missions, fin du jeu | Partie terminable du début à la fin |
| 7. Finition | Sons, tutoriel, équilibrage, export Windows | L’exécutable tourne sur mon PC |

**Commence par la phase 0, puis arrête-toi.** Si la machine ne permet pas le rendu visé, dis-le clairement et propose le meilleur compromis avec des captures comparatives.
