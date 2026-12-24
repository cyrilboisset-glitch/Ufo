## Stratégie : économie, construction, recherche, fabrication, ovnis, sauvegarde.
extends "res://tests/base.gd"

const Campagne := preload("res://regles/campagne.gd")
const Sauvegarde := preload("res://regles/sauvegarde.gd")
const Soldats := preload("res://regles/soldats.gd")
const Donnees := preload("res://regles/donnees.gd")


func _neuve(graine: int = 4) -> RefCounted:
	var c := Campagne.new()
	c.nouvelle("veteran", false, graine)
	c.prendre_evenements()
	return c


func _init() -> void:
	_depart()
	_base()
	_recherche_et_fabrication()
	_mois()
	_vols()
	_sauvegarde()
	terminer()


func _depart() -> void:
	var c := _neuve()
	var s: Dictionary = c.s
	egal(s["argent"], 5000, "trésorerie de départ")
	egal(s["soldats"].size(), 10, "soldats")
	egal(s["scientifiques"], 20, "scientifiques")
	egal(s["ingenieurs"], 15, "ingénieurs")
	egal(s["appareils"].size(), 2, "Faucon et Albatros")
	egal(c.recettes(), 4200, "versements des 12 régions")
	egal(c.charges()["total"], 1970, "charges mensuelles de départ")
	egal(c.capacite("personnel"), 60, "lits")
	egal(c.texte_date(), "01/01/2041 08 h", "date de départ")
	egal(s["missions"].size(), 1, "mission guidée")
	egal(s["missions"][0]["type"], "crash", "mission guidée : crash")
	for f: Dictionary in s["soldats"]:
		verifier(Soldats.peut_porter(f, f["arme"], f["armure"], f["objets"]), "équipement de départ portable")
	egal(c.versement(0), 700, "versement à 60 de satisfaction")
	c.satisfaction(0, 30)
	egal(c.versement(0), 1050, "versement à 90")
	c.satisfaction(0, -75)
	verifier(s["regions"][0]["pacte"] and c.versement(0) == 0, "pacte sous 20")


func _base() -> void:
	var c := _neuve()
	var base: Dictionary = c.s["bases"][0]
	verifier(c.construire(base, Vector2i(0, 0), "laboratoire") != "", "case non reliée refusée")
	verifier(c.construire(base, Vector2i(3, 2), "radar") != "", "case occupée refusée")
	egal(c.construire(base, Vector2i(3, 4), "laboratoire"), "", "construction")
	egal(c.s["argent"], 5000 - 750, "coût du laboratoire")
	egal(c.capacite("scientifiques"), 25, "pas encore opérationnel")
	for i in 25:
		c._jour()
	egal(c.capacite("scientifiques"), 50, "opérationnel après 25 jours")
	verifier(c.demolir(base, Vector2i(3, 3)) != "", "l'atelier relie le labo : on ne le démolit pas")
	egal(c.demolir(base, Vector2i(3, 4)), "", "démolition")
	verifier(c.demolir(base, Vector2i(3, 2)) != "", "le puits reste")
	for i in 30:
		c.recruter("soldats")
	verifier(c.effectif() <= c.capacite("personnel"), "quartiers : limite respectée")
	egal(c.nouvelle_base(10, 10), "", "deuxième base")
	egal(c.s["bases"][1]["cases"].size(), 1, "elle commence par le puits")
	c.s["argent"] = 100000
	for i in 8:
		c.nouvelle_base(10, i * 20)
	egal(c.s["bases"].size(), 6, "six bases au plus")


func _recherche_et_fabrication() -> void:
	var c := _neuve()
	verifier("electro" not in c.recherches_disponibles(), "électro-armes bloquées avant les débris")
	verifier(c.fabrication_possible("electro") != "", "fabrication bloquée")
	c.s["drapeaux"]["site_recupere"] = true
	verifier("debris" in c.recherches_disponibles(), "analyse des débris disponible")
	c.choisir_recherche("debris")
	for i in 40:
		c._jour_recherche()
		if c.faite("debris"):
			break
	verifier(c.faite("debris"), "débris analysés")
	verifier("electro" in c.recherches_disponibles() and "composite" in c.recherches_disponibles(), "branches ouvertes")
	verifier("propulsion" not in c.recherches_disponibles(), "propulsion : il faut un cœur")
	c.s["stock"]["coeurs"] = 1
	verifier("propulsion" in c.recherches_disponibles(), "propulsion ouverte")
	c.s["cadavres"]["arpenteur"] = 1
	verifier("autopsie_arpenteur" in c.recherches_disponibles(), "autopsie ouverte")
	c.s["recherche"]["faites"].append("electro")
	c.s["stock"]["alliages"] = 10
	c.s["stock"]["cristaux"] = 4
	var argent: int = c.s["argent"]
	egal(c.fabriquer("electro"), "", "fabrication lancée")
	verifier(c.s["argent"] < argent and c.s["stock"]["alliages"] < 10, "coût et matériaux payés")
	c.annuler_fabrication(0)
	egal(c.s["argent"], argent, "annulation remboursée")
	c.fabriquer("electro")
	for i in 20:
		c._jour_fabrication()
	egal(c.s["stock"]["electro"], 1, "arme fabriquée")
	var id: int = c.s["soldats"][0]["id"]
	c.s["soldats"][0]["stats"]["force"] = 40
	egal(c.equiper(id, "electro", "treillis", ["grenade"]), "", "équiper l'arme")
	egal(c.s["stock"]["electro"], 0, "sortie du stock")
	verifier(c.equiper(c.s["soldats"][1]["id"], "electro", "treillis", []) != "", "plus de stock")
	c.equiper(id, "fusil", "treillis", ["grenade"])
	egal(c.s["stock"]["electro"], 1, "retour au stock")
	verifier(c.equiper(id, "mitrailleuse", "treillis", ["grenade", "grenade", "grenade", "grenade", "grenade",
		"grenade", "grenade", "grenade", "grenade"]) != "", "trop d'objets refusés")

	# Les interrogatoires ouvrent la fin du jeu.
	c.s["specimens"] = ["architecte"]
	c.s["recherche"]["faites"].append_array(["composite", "propulsion"])
	verifier("interro_architecte" in c.recherches_disponibles(), "interrogatoire de l'Architecte")
	c.choisir_recherche("interro_architecte")
	c.s["recherche"]["points"]["interro_architecte"] = 100000
	c._jour_recherche()
	verifier(c.s["missions"].any(func(m: Dictionary) -> bool: return m["type"] == "fosse1"), "la Fosse s'ouvre")


func _mois() -> void:
	var c := _neuve()
	c.s["missions"] = []
	var mois := 0
	var bornes := 0
	while mois < 3 and c.s["fin"] == "" and bornes < 2000:
		bornes += 1
		for ev: Dictionary in c.avancer(Campagne.JOUR):
			if ev["t"] == "mois":
				mois += 1
		c.s["interception"] = {}
	egal(mois, 3, "trois bilans mensuels")
	egal(c.date()["month"], 4, "avril")
	verifier(c.s["fin"] == "", "trois mois sans rien faire ne font pas perdre")
	verifier(c.s["rapport"]["recettes"] > 0, "rapport mensuel")
	# Deux mois dans le rouge : défaite.
	c = _neuve()
	c.s["missions"] = []
	c.s["argent"] = -100000
	c._fin_mois()
	c._fin_mois()
	c._verifier_fin()
	egal(c.s["fin"], "defaite", "faillite")


func _vols() -> void:
	var c := _neuve()
	var m: Dictionary = c.s["missions"][0]
	var albatros: Dictionary = c.s["appareils"][1]
	var equipe: Array = c.s["soldats"].slice(0, 8).map(func(f: Dictionary) -> int: return f["id"])
	verifier(c.envoyer(m["id"], c.s["appareils"][0]["id"], equipe) != "", "le Faucon ne transporte pas")
	egal(c.envoyer(m["id"], albatros["id"], equipe), "", "départ de l'Albatros")
	egal(c.soldats_disponibles().size(), 2, "les passagers sont pris")
	var arrive := false
	for i in 100:
		for ev: Dictionary in c.avancer(60):
			arrive = arrive or ev["t"] == "arrivee"
		if arrive:
			break
	verifier(arrive, "arrivée sur place")
	var cfg: Dictionary = c.config_combat(m["id"], equipe)
	egal(cfg["soldats"].size(), 8, "soldats au combat")
	egal(cfg["aliens"].size(), 3, "équipage de la mission guidée")

	# Interception : le Faucon abat un Éclat.
	c = _neuve(9)
	var o: Dictionary = c.creer_ovni("reconnaissance", "eclat")
	o["detecte"] = true
	o["lat"] = 46.0
	o["lon"] = 8.0
	o["dlat"] = 50.0
	o["dlon"] = 60.0
	var faucon: Dictionary = c.s["appareils"][0]
	egal(c.intercepter(o["id"], faucon["id"]), "", "décollage")
	for i in 200:
		c.avancer(10)
		if not c.s["interception"].is_empty():
			break
	verifier(not c.s["interception"].is_empty(), "interception engagée")
	c.s["interception"]["posture"] = "agressive"
	for i in 600:
		c.tick_interception(0.25)
		if c.s["interception"].is_empty():
			break
	verifier(c.s["interception"].is_empty(), "interception terminée")
	verifier(c.s["stats"]["abattus"] == 1 or c.appareil(faucon["id"]).is_empty(), "abattu ou perdu")
	var rodeur: Dictionary = c.creer_ovni("reconnaissance", "porteur")
	rodeur["detecte"] = true
	if not c.appareil(faucon["id"]).is_empty():
		c.appareil(faucon["id"])["etat"] = "au_sol"
		c.appareil(faucon["id"])["pv"] = 100
		verifier(c.intercepter(rodeur["id"], faucon["id"]) != "", "le Porteur sème le Faucon")

	# Radar : la détection est probabiliste.
	c = _neuve(11)
	var vus := 0
	for i in 200:
		var x: Dictionary = c.creer_ovni("reconnaissance", "eclat")
		x["lat"] = 46.0
		x["lon"] = 7.0
		c._detection()
		vus += 1 if x["detecte"] else 0
		c.s["ovnis"] = []
	verifier(vus > 40 and vus < 160, "détection ni sûre ni impossible (%d/200)" % vus)


func _sauvegarde() -> void:
	var c := _neuve()
	c.avancer(5 * Campagne.JOUR)
	verifier(Sauvegarde.ecrire("manuel3", c.etat_a_sauver()), "écriture")
	var d := Sauvegarde.lire("manuel3")
	var copie := Campagne.new()
	copie.charger(d["campagne"])
	egal(copie.s["t"], c.s["t"], "temps relu")
	egal(copie.s["bases"][0]["cases"].size(), 9, "base relue")
	c.avancer(20 * Campagne.JOUR)
	copie.avancer(20 * Campagne.JOUR)
	egal(copie.s["argent"], c.s["argent"], "même suite après chargement")
	egal(copie.s["ovnis"].size(), c.s["ovnis"].size(), "mêmes ovnis")
	verifier(Sauvegarde.liste().any(func(x: Dictionary) -> bool: return x["nom"] == "manuel3"), "listée")
	Sauvegarde.effacer("manuel3")
	egal(Sauvegarde.lire("manuel3"), {}, "effacée")
