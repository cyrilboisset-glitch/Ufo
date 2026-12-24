## Un joueur automatique mène une campagne entière : la preuve que le jeu se termine.
## godot --headless --path . -s tests/partie_complete.gd -- [difficulté] [graine] [--details]
extends SceneTree

const Campagne := preload("res://regles/campagne.gd")
const Combat := preload("res://regles/combat.gd")
const Soldats := preload("res://regles/soldats.gd")
const Donnees := preload("res://regles/donnees.gd")
const Bot := preload("res://tests/bot.gd")

var c: RefCounted
var details := false
var combats := 0
var gagnes := 0
var pertes := 0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var difficulte: String = args[0] if args.size() > 0 else "recrue"
	var graine := int(args[1]) if args.size() > 1 else 1
	details = "--details" in args
	c = Campagne.new()
	c.nouvelle(difficulte, false, graine)
	c.prendre_evenements()
	var jour := -1
	var mois := 1
	var garde := 0
	while c.s["fin"] == "" and c.s["t"] < 1000 * Campagne.JOUR and garde < 200000:
		garde += 1
		if not c.s["interception"].is_empty():
			_intercepter()
		var evenements: Array = c.avancer(240)
		for ev: Dictionary in evenements:
			if details and ev["texte"] != "" and ev["t"] != "ovni":
				print("      " + ev["texte"])
			if ev["t"] == "arrivee":
				_au_sol(ev["mission"], c.appareil(ev["appareil"])["soldats"].duplicate())
			elif ev["t"] == "defense":
				var defenseurs: Array = c.defenseurs()
				if not defenseurs.is_empty() and not c.mission(ev["id"]).is_empty():
					_au_sol(ev["id"], defenseurs)
		if c.s["fin"] != "":
			break
		if c.s["t"] / Campagne.JOUR != jour:
			jour = c.s["t"] / Campagne.JOUR
			_gerer()
		_missions()
		_chasser()
		if c.mois_de_jeu() != mois:
			mois = c.mois_de_jeu()
			print("Mois %2d : %5d k€, %2d soldats, combats %d (gagnés %d, morts %d), recherches %d, Gerfaut %d" % [
				mois - 1, c.s["argent"], c.s["soldats"].size(), combats, gagnes, pertes,
				c.s["recherche"]["faites"].size(),
				c.s["appareils"].filter(func(a: Dictionary) -> bool: return a["type"] == "gerfaut").size()])
	print("FIN : %s au mois %d — %s | combats %d, gagnés %d, soldats morts %d" % [
		c.s["fin"] if c.s["fin"] != "" else "aucune", c.mois_de_jeu(),
		c.s["journal"][-1] if not c.s["journal"].is_empty() else "", combats, gagnes, pertes])
	print("Recherches : ", ", ".join(c.s["recherche"]["faites"]))
	quit(0 if c.s["fin"] == "victoire" else 1)


func _intercepter() -> void:
	for i in 2000:
		var inter: Dictionary = c.s["interception"]
		if inter.is_empty():
			return
		inter["posture"] = "agressive"
		var a: Dictionary = c.appareil(inter["appareil"])
		if a["pv"] < 30:
			c.rompre()
			return
		c.tick_interception(0.25)
	c.rompre()


func _chasser() -> void:
	for o: Dictionary in c.s["ovnis"]:
		if not o["detecte"] or o["etat"] != "vol" or o["type"] == "cathedrale":
			continue
		for a: Dictionary in c.s["appareils"]:
			if c.def_appareil(a)["role"] == "intercepteur" and a["etat"] == "au_sol" \
					and a["pv"] >= int(c.def_appareil(a)["pv"]):
				if c.s["appareils"].any(func(x: Dictionary) -> bool: return x["cible"] == o["id"]):
					break
				c.intercepter(o["id"], a["id"])


func _missions() -> void:
	var priorite := {"fosse2": 0, "fosse1": 0, "ville": 1, "nid": 2, "pose": 3, "crash": 4}
	var liste: Array = c.s["missions"].filter(func(m: Dictionary) -> bool: return m["type"] != "defense")
	liste.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return priorite[a["type"]] < priorite[b["type"]])
	for m: Dictionary in liste:
		for a: Dictionary in c.s["appareils"]:
			if c.def_appareil(a)["role"] != "transport" or a["etat"] != "au_sol":
				continue
			var equipe := _equipe()
			var minimum := 10 if m["type"].begins_with("fosse") else 7
			if equipe.size() < minimum:
				continue
			# Pour la Fosse, on attend d'avoir de quoi protéger l'équipe.
			if m["type"] == "fosse1" and _proteges(equipe) < 8:
				continue
			for id: int in equipe:
				_equiper(id)
			c.envoyer(m["id"], a["id"], equipe)


func _proteges(equipe: Array) -> int:
	var portees: int = equipe.filter(func(id: int) -> bool: return c.soldat(id)["armure"] != "treillis").size()
	return portees + c.s["stock"]["composite"] + c.s["stock"]["egide"]


func _equipe() -> Array:
	var dispo: Array = c.soldats_disponibles()
	dispo.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _valeur(a) > _valeur(b))
	return dispo.slice(0, 10).map(func(f: Dictionary) -> int: return f["id"])


func _valeur(f: Dictionary) -> float:
	var st: Dictionary = f["stats"]
	return st["precision"] * 2.0 + st["reflexes"] + st["sang_froid"] + st["pv"] * 2.0 + st["pa"]


func _equiper(id: int) -> void:
	var f: Dictionary = c.soldat(id)
	var choix_armes := ["resonance", "electro", "fusil"]
	var choix_armures := ["egide", "composite", "treillis"]
	var objets := ["grenade", "trousse", "grenade"]
	if id % 3 == 0 and "interro_architecte" not in c.s["recherche"]["faites"]:
		objets = ["matraque", "trousse", "grenade"]
	for arme: String in choix_armes:
		if f["arme"] != arme and c.s["stock"].has(arme) and c.s["stock"][arme] <= 0:
			continue
		for armure: String in choix_armures:
			if f["armure"] != armure and c.s["stock"].has(armure) and c.s["stock"][armure] <= 0:
				continue
			var liste := objets.duplicate()
			while not liste.is_empty() and not Soldats.peut_porter(f, arme, armure, liste):
				liste.pop_back()
			if c.equiper(id, arme, armure, liste) == "" and not liste.is_empty():
				return


func _au_sol(mission_id: int, equipe: Array) -> void:
	var m: Dictionary = c.mission(mission_id)
	if m.is_empty() or equipe.is_empty():
		return
	for id: int in equipe:
		_equiper(id)
	var combat := Combat.new()
	combat.creer(c.config_combat(mission_id, equipe))
	var besoins: Array = []
	for espece: String in ["choeur", "architecte"]:
		if not c.faite("interro_" + espece) and espece not in c.s["specimens"] \
				and c.capacite("specimens") > c.s["specimens"].size():
			besoins.append(espece)
	var type: String = m["type"]
	Bot.jouer(combat, 100, besoins)
	if not combat.e["fini"]:
		combat._terminer("evacuation")
	var rapport: Dictionary = c.appliquer_bilan(mission_id, combat.bilan())
	combats += 1
	gagnes += 1 if rapport["victoire"] else 0
	pertes += rapport["morts"].size()
	if details:
		print("    %s [%s] : %s en %d tours, %d morts, captures %s" % [type, ",".join(combat.e["especes"]),
			combat.e["resultat"], combat.e["tour"], rapport["morts"].size(), rapport["captures"]])


func _construire(type: String, indice: int = 0) -> void:
	var cout := int(Donnees.lire("batiments")[type]["cout"])
	if c.s["argent"] < cout + 600 or c.s["bases"].size() <= indice:
		return
	var base: Dictionary = c.s["bases"][indice]
	for y in 5:
		for x in 7:
			if c.construire(base, Vector2i(x, y), type) == "":
				return


func _nombre(type: String) -> int:
	var n := 0
	for b: Dictionary in c.s["bases"]:
		for case_: Dictionary in b["cases"].values():
			if case_["type"] == type:
				n += 1
	return n


func _gerer() -> void:
	# Recherche : par ordre d'importance, puis les autopsies.
	if c.s["recherche"]["choix"] == "":
		var disponibles: Array = c.recherches_disponibles()
		for id: String in ["debris", "interro_architecte", "interro_choeur", "composite", "electro",
				"egide", "resonance", "propulsion"]:
			if id in disponibles:
				c.choisir_recherche(id)
				break
		if c.s["recherche"]["choix"] == "" and not disponibles.is_empty():
			c.choisir_recherche(disponibles[0])
	if _nombre("confinement") == 0:
		_construire("confinement")
	if _nombre("laboratoire") < 2:
		_construire("laboratoire")
	if _nombre("entrepot") < 2:
		_construire("entrepot")
	if _nombre("quartiers") < 3:
		_construire("quartiers")
	if _nombre("tourelle") < 2 and c.mois_de_jeu() >= 3:
		_construire("tourelle")
	# Une base de secours avec son radar, et un troisième hangar pour le Gerfaut.
	if c.s["bases"].size() < 2 and c.s["argent"] > 3000:
		c.nouvelle_base(5.0, -70.0)
	if c.s["bases"].size() >= 2 and c.s["bases"][1]["cases"].size() < 2:
		_construire("radar", 1)
	if c.faite("propulsion") and _nombre("hangar") < 3:
		_construire("hangar")
	while c.s["soldats"].size() < 18 and c.s["argent"] > 600 and c.recruter("soldats") == "":
		pass
	while c.s["scientifiques"] < c.capacite("scientifiques") and c.s["argent"] > 900 and c.recruter("scientifiques") == "":
		pass
	while c.s["ingenieurs"] < c.capacite("ingenieurs") and c.s["argent"] > 900 and c.recruter("ingenieurs") == "":
		pass
	for type: String in ["albatros", "faucon"]:
		if not c.s["appareils"].any(func(a: Dictionary) -> bool: return a["type"] == type):
			c.acheter(type)
	if c.s["fabrication"].is_empty():
		var porteurs := {}
		for f: Dictionary in c.s["soldats"]:
			porteurs[f["arme"]] = porteurs.get(f["arme"], 0) + 1
			porteurs[f["armure"]] = porteurs.get(f["armure"], 0) + 1
		var aGerfaut: bool = c.s["appareils"].any(func(a: Dictionary) -> bool: return a["type"] == "gerfaut")
		if not aGerfaut and c.fabriquer("gerfaut") == "":
			return
		for id: String in ["egide", "resonance", "composite", "electro"]:
			if c.s["stock"][id] + porteurs.get(id, 0) < 10 and c.fabriquer(id) == "":
				return
