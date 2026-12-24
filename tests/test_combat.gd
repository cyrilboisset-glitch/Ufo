## Règles du combat : formules, ligne de vue, PA, tir, moral, destruction, capture.
extends "res://tests/base.gd"

const Combat := preload("res://regles/combat.gd")
const Carte := preload("res://regles/carte.gd")
const Formules := preload("res://regles/formules.gd")
const Soldats := preload("res://regles/soldats.gd")
const Generateur := preload("res://regles/generateur.gd")
const Donnees := preload("res://regles/donnees.gd")
const Bot := preload("res://tests/bot.gd")


func _init() -> void:
	_formules()
	_carte()
	_actions()
	_blessures()
	_cartes_generees()
	_sauvegarde()
	_parties()
	terminer()


func _formules() -> void:
	# Exemple du cahier des charges : 60 × 1,0 × 1,15 − 20 = 49 %.
	egal(Formules.chance_toucher(60, 1.0, 1.15, Formules.somme(Formules.modificateurs({"couvert": 1}))), 49, "exemple 49 %")
	egal(Formules.chance_toucher(100, 1.2, 1.15, 40), 95, "plafond 95")
	egal(Formules.chance_toucher(10, 0.8, 0.6, -60), 5, "plancher 5")
	var m := Formules.modificateurs({"accroupi": true, "hauteur": true, "couvert": 2, "obscurite": true,
		"blesse": true, "cases_au_dela": 2})
	egal(Formules.somme(m), 10 + 10 - 40 - 15 - 10 - 6, "tous les modificateurs")
	egal(Formules.degats(30, 1.0, 25), 5, "dégâts moins armure")
	egal(Formules.degats(20, 0.75, 45), 0, "armure plus forte")
	egal(Formules.face(Vector2(0, -1), Vector2(0, -3)), "avant", "face avant")
	egal(Formules.face(Vector2(0, -1), Vector2(3, 0)), "cotes", "côté")
	egal(Formules.face(Vector2(0, -1), Vector2(0, 3)), "arriere", "dos")
	egal(Formules.cout_pa(60, 0.25), 15, "25 % de 60")
	egal(Formules.cout_pa(62, 0.55), 35, "55 % de 62, arrondi haut")
	verifier(Formules.valeur_reaction(50, 60, 60) > Formules.valeur_reaction(60, 30, 60), "réaction : PA gardés")
	egal(Formules.chance_panique(60, 30), 0, "pas de panique au-dessus de 50")
	verifier(Formules.chance_panique(30, 30) > Formules.chance_panique(30, 90), "sang-froid protège")


func _plan(w: int = 20, h: int = 20, n: int = 2) -> Dictionary:
	var c := Carte.creer(w, h, n)
	for y in h:
		for x in w:
			c["sol"][Carte.index(c, Vector3i(x, y, 0))] = 1
	return c


func _carte() -> void:
	var c := _plan()
	var cible := Vector3i(10, 10, 0)
	Carte.poser(c, Vector3i(10, 9, 0), Carte.Obj.CAISSE)
	egal(Carte.couvert_contre(c, cible, Vector3i(10, 2, 0)), 1, "caisse entre les deux")
	egal(Carte.couvert_contre(c, cible, Vector3i(10, 18, 0)), 0, "tir de flanc sans couvert")
	Carte.poser(c, Vector3i(9, 10, 0), Carte.Obj.MUR)
	egal(Carte.couvert_contre(c, cible, Vector3i(2, 10, 0)), 2, "mur : très couverte")

	verifier(Carte.ligne_de_vue(c, Vector3i(10, 2, 0), cible), "on voit par-dessus une caisse")
	verifier(not Carte.ligne_de_vue(c, Vector3i(2, 10, 0), cible), "le mur coupe la vue")
	Carte.poser(c, Vector3i(9, 10, 0), Carte.Obj.FENETRE)
	verifier(Carte.ligne_de_vue(c, Vector3i(2, 10, 0), cible), "on voit par la fenêtre")
	for x in [12, 13]:
		c["fumee"][Carte.index(c, Vector3i(x, 10, 0))] = 3
	verifier(not Carte.ligne_de_vue(c, Vector3i(17, 10, 0), cible), "la fumée coupe la vue")
	c["sol"][Carte.index(c, Vector3i(5, 5, 1))] = 5
	verifier(not Carte.ligne_de_vue(c, Vector3i(5, 5, 1), Vector3i(5, 5, 0)), "le plancher coupe la vue")

	var p := _plan()
	var zone := Carte.couts(p, Vector3i(5, 5, 0), 100, {})
	egal(zone[Vector3i(8, 5, 0)][0], 12, "4 PA par case")
	egal(zone[Vector3i(7, 7, 0)][0], 12, "6 PA en diagonale")
	Carte.poser(p, Vector3i(6, 5, 0), Carte.Obj.MUR)
	zone = Carte.couts(p, Vector3i(5, 5, 0), 100, {})
	egal(zone[Vector3i(6, 6, 0)][0], 8, "pas de coin coupé")
	for y in 20:
		Carte.poser(p, Vector3i(8, y, 0), Carte.Obj.MUR)
	Carte.poser(p, Vector3i(8, 5, 0), Carte.Obj.PORTE)
	zone = Carte.couts(p, Vector3i(7, 5, 0), 100, {})
	egal(zone[Vector3i(8, 5, 0)][0], 8, "porte : 4 PA de plus")
	Carte.poser(p, Vector3i(2, 2, 0), Carte.Obj.ESCALIER)
	p["sol"][Carte.index(p, Vector3i(2, 2, 1))] = 5
	zone = Carte.couts(p, Vector3i(2, 3, 0), 100, {})
	verifier(zone.has(Vector3i(2, 2, 1)), "l'escalier monte")
	verifier(Carte.couts(p, Vector3i(2, 2, 1), 100, {}).has(Vector3i(2, 3, 0)), "et descend")


## Combat contrôlé : carte vide, un soldat en (5,10), un alien en (12,10).
func _duel(espece: String = "arpenteur") -> RefCounted:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var c := Combat.new()
	c.creer({"type": "crash", "biome": "desert", "graine": 5,
		"soldats": [Soldats.nouveau(rng, 0), Soldats.nouveau(rng, 1)], "aliens": [espece, "sondeur"]})
	c.e["carte"] = _plan()
	c.e["lampes"] = []
	c.e["objectifs"] = []
	c.e["transport"] = [Vector3i(1, 1, 0)]
	var places := [Vector3i(5, 10, 0), Vector3i(5, 12, 0), Vector3i(12, 10, 0), Vector3i(0, 11, 0)]
	for i in 4:
		var u: Dictionary = c.unite(i)
		u["p"] = places[i]
		u["dir"] = 2 if i < 2 else 6
		u["pa_max"] = 60
		u["pa"] = 60
		u["reflexes"] = 40
	# Les Arrivants ne réagissent pas pendant ces essais.
	c.unite(2)["pa"] = 0
	c.unite(3)["pa"] = 0
	c.maj_vision()
	c.prendre_evenements()
	return c


func _actions() -> void:
	var c := _duel()
	var s: Dictionary = c.unite(0)
	verifier(c.e["vus"].has(2), "l'alien devant est vu")
	verifier(not c.e["vus"].has(3), "l'alien hors de l'arc n'est pas vu")
	c.pivoter(0, 4)
	egal(s["pa"], 58, "deux crans = 2 PA")
	c.pivoter(0, 2)
	c.accroupir(0)
	egal(s["pa"], 52, "s'accroupir = 4 PA")
	c.accroupir(0)
	s["pa"] = 60
	c.deplacer(0, Vector3i(5, 7, 0))
	egal(s["pa"], 48, "trois cases = 12 PA")
	egal(s["dir"], 0, "le soldat regarde où il va")
	s["pa"] = 60
	s["munitions"] = 0
	verifier(not c.tirer(0, Vector3i(12, 10, 0), "juge"), "arme vide")
	c.recharger(0)
	egal(s["pa"], 45, "recharger = 15 PA")
	egal(s["munitions"], 30, "chargeur plein")
	s["pa"] = 60
	c.tirer(0, Vector3i(12, 10, 0), "rafale")
	egal(s["pa"], 60 - 21, "rafale = 35 % des PA")
	egal(s["munitions"], 27, "rafale = 3 cartouches")
	s["pa"] = 60
	c.tirer(0, Vector3i(12, 10, 0), "vise")
	egal(s["pa"], 60 - 33, "tir visé = 55 % des PA")

	# Réaction : l'alien qui a gardé ses PA tire quand le soldat bouge.
	c = _duel()
	c.unite(2)["pa"] = 60
	c.unite(2)["reflexes"] = 90
	c.unite(0)["pv"] = 500
	c.deplacer(0, Vector3i(7, 10, 0))
	verifier(c.prendre_evenements().any(func(ev: Dictionary) -> bool: return ev["t"] == "reaction"), "tir de réaction")

	# Évacuation : hors du transport, on est perdu.
	c = _duel()
	c.e["transport"] = [c.unite(0)["p"]]
	verifier(c.evacuer(), "évacuation")
	egal(c.e["resultat"], "evacuation", "résultat d'évacuation")
	var bilan: Dictionary = c.bilan()
	egal(bilan["soldats"].map(func(x: Dictionary) -> bool: return x["vivant"]), [true, false], "seul le transport est sauvé")


func _blessures() -> void:
	var c := _duel()
	var s: Dictionary = c.unite(0)
	var moral: int = c.unite(1)["moral"]
	c._blesser(s, s["pv_max"] * 0.5, c.unite(2)["p"], c.unite(2))
	verifier(s["saigne"], "blessure grave : saignement")
	var pv: int = s["pv"]
	c.fin_tour()
	verifier(s["pv"] <= pv - 2, "saigne 2 PV par tour")

	c = _duel()
	s = c.unite(0)
	c._blesser(s, s["pv"] + 3, c.unite(2)["p"], c.unite(2))
	verifier(s["a_terre"] and not s["mort"], "à terre")
	var medecin: Dictionary = c.unite(1)
	medecin["p"] = s["p"] + Vector3i(0, 1, 0)
	var k: int = medecin["objets"].map(func(o: Dictionary) -> String: return o["id"]).find("trousse")
	medecin["pa"] = 60
	verifier(c.utiliser(1, k, s["p"]), "soigner un soldat à terre")
	egal(medecin["pa"], 40, "soigner = 20 PA")
	verifier(not s["a_terre"] and s["pv"] == 8, "relevé")
	c._blesser(s, 200, c.unite(2)["p"], c.unite(2))
	verifier(s["mort"], "mort")
	verifier(medecin["moral"] <= moral - 10, "moral −10 à la mort d'un équipier")

	# Destruction et cuve explosive.
	c = _duel()
	var carte: Dictionary = c.e["carte"]
	Carte.poser(carte, Vector3i(9, 5, 0), Carte.Obj.MUR)
	c._endommager(Vector3i(9, 5, 0), 200, {})
	verifier(Carte.objet(carte, Vector3i(9, 5, 0)) != Carte.Obj.MUR, "le mur s'écroule")
	Carte.poser(carte, Vector3i(9, 5, 0), Carte.Obj.MUR_FORT)
	c._endommager(Vector3i(9, 5, 0), 999, {})
	egal(Carte.objet(carte, Vector3i(9, 5, 0)), Carte.Obj.MUR_FORT, "le mur renforcé tient")
	var alien: Dictionary = c.unite(2)
	var avant: int = alien["pv"]
	Carte.poser(carte, Vector3i(13, 10, 0), Carte.Obj.CUVE)
	c._endommager(Vector3i(13, 10, 0), 50, {})
	verifier(alien["pv"] < avant, "la cuve explose et blesse")

	# Capture à la matraque : la paralysie atteint les PV restants.
	c = _duel()
	s = c.unite(0)
	alien = c.unite(2)
	s["p"] = alien["p"] + Vector3i(-1, 0, 0)
	s["precision"] = 95
	s["objets"] = [{"id": "matraque", "charges": 99, "sac": false}]
	for i in 6:
		s["pa"] = 60
		c.utiliser(0, 0, alien["p"])
		if alien["capture"]:
			break
	verifier(alien["capture"], "capture vivant")
	egal(c.e["captures"], ["arpenteur"], "capture notée")


func _cartes_generees() -> void:
	var cas := [["crash", "village"], ["crash", "foret"], ["pose", "desert"], ["ville", "ville"],
		["crash", "industriel"], ["nid", "nid"], ["fosse1", "fosse"], ["fosse2", "fosse"]]
	var rng := RandomNumberGenerator.new()
	for paire: Array in cas:
		for graine in 12:
			rng.seed = graine * 97 + 1
			var plan := Generateur.generer({"type": paire[0], "biome": paire[1], "nb_soldats": 10,
				"nb_aliens": 12, "nb_civils": 8 if paire[0] == "ville" else 0}, rng)
			var c: Dictionary = plan["carte"]
			var nom := "%s/%s/%d" % [paire[0], paire[1], graine]
			verifier(c["w"] >= 40 and c["w"] <= 60 and c["h"] >= 40 and c["h"] <= 60, nom + " taille")
			egal(plan["transport"].size() >= 10, true, nom + " transport")
			egal(plan["aliens"].size(), 12, nom + " aliens placés")
			var zone := Carte.couts(c, plan["transport"][0], 6000, {})
			verifier(plan["aliens"].all(func(p: Vector3i) -> bool: return zone.has(p)), nom + " accessibles")
	var base := {}
	for case_: Array in [[3, 2, "puits"], [2, 2, "quartiers"], [3, 1, "laboratoire"], [3, 3, "tourelle"]]:
		base[Vector2i(case_[0], case_[1])] = {"type": case_[2], "reste": 0}
	var plan := Generateur.generer({"type": "defense", "biome": "base", "base": base, "nb_soldats": 10, "nb_aliens": 11}, rng)
	egal(plan["aliens"].size(), 11, "défense : aliens")
	verifier(plan["transport"].size() >= 10, "défense : soldats")
	egal(plan["tourelles"].size(), 1, "défense : tourelle")


func _sauvegarde() -> void:
	var c := _duel()
	c.fin_tour()
	var octets := var_to_bytes(c.etat_a_sauver())
	var copie := Combat.new()
	copie.charger(bytes_to_var(octets))
	for combat: RefCounted in [c, copie]:
		combat.unite(0)["pa"] = 60
		combat.tirer(0, combat.unite(2)["p"], "juge")
	egal(copie.unite(2)["pv"], c.unite(2)["pv"], "même graine, même résultat après chargement")
	egal(copie.rng.state, c.rng.state, "état du hasard")


func _parties() -> void:
	# Phase 1 : un combat 4 contre 4 se joue en entier.
	var rng := RandomNumberGenerator.new()
	for graine in 6:
		rng.seed = graine
		var soldats: Array = []
		for i in 4:
			soldats.append(Soldats.nouveau(rng, i))
		var c := Combat.new()
		c.creer({"type": "crash", "biome": "foret", "graine": graine, "soldats": soldats,
			"aliens": ["arpenteur", "arpenteur", "arpenteur", "sondeur"]})
		var resultat := Bot.jouer(c, 150)
		verifier(resultat in ["victoire", "defaite"], "4 contre 4 n° %d terminé (%s, tour %d)" % [graine, resultat, c.e["tour"]])
