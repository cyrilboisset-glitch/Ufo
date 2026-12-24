## Couche stratégique : temps, ovnis, bases, personnel, recherche, fabrication,
## économie et missions. L'état `s` est un dictionnaire sauvegardable tel quel.
extends RefCounted

const Donnees := preload("res://regles/donnees.gd")
const Soldats := preload("res://regles/soldats.gd")

const JOUR := 1440
const PAS := 10 # minutes par pas de simulation
const RAYON_TERRE := 6371.0
const INFINI := 1 << 60

var s: Dictionary = {}
var rng := RandomNumberGenerator.new()
var evenements: Array = []


# --- Création et sauvegarde ----------------------------------------------------

func nouvelle(difficulte: String = "veteran", acier: bool = false, graine: int = 1) -> void:
	rng.seed = graine
	var eco: Dictionary = Donnees.lire("economie")
	var regions: Array = []
	for r: Dictionary in eco["regions"]:
		regions.append({"satisfaction": int(eco["satisfaction"]["depart"]), "pacte": false})
	s = {
		"difficulte": difficulte, "acier": acier, "t": 8 * 60, "argent": int(eco["tresorerie"]),
		"regions": regions, "bases": [], "scientifiques": int(eco["effectif"]["scientifiques"]),
		"ingenieurs": int(eco["effectif"]["ingenieurs"]), "soldats": [], "morts": [], "prochain_id": 1,
		"appareils": [], "stock": {"alliages": 0, "cristaux": 0, "coeurs": 0, "electro": 0,
		"composite": 0, "resonance": 0, "egide": 0, "gerfaut": 0}, "specimens": [], "cadavres": {},
		"recherche": {"choix": "", "points": {}, "faites": []}, "fabrication": [], "ovnis": [],
		"missions": [], "drapeaux": {}, "mois_rouges": 0, "journal": [], "rapport": {},
		"interception": {}, "fin": "", "acte": 0, "rng": 0,
		"stats": {"missions": 0, "victoires": 0, "abattus": 0},
	}
	var depart: Dictionary = eco["base_depart"]
	var base := _nouvelle_base(depart["nom"], depart["lat"], depart["lon"])
	for c: Array in depart["cases"]:
		base["cases"][Vector2i(int(c[0]), int(c[1]))] = {"type": c[2], "reste": 0}
	s["bases"].append(base)
	for i in int(eco["effectif"]["soldats"]):
		s["soldats"].append(Soldats.nouveau(rng, _id()))
	for type: String in eco["appareils"]:
		_ajouter_appareil(type, 0)
	_mission_guidee()
	_journal("Bienvenue à VIGIE. Des vaisseaux inconnus sondent la Terre.")


func charger(etat: Dictionary) -> void:
	s = etat
	rng.state = s["rng"]


func etat_a_sauver() -> Dictionary:
	s["rng"] = rng.state
	return s


func prendre_evenements() -> Array:
	var resultat := evenements
	evenements = []
	return resultat


func _evt(t: String, texte: String = "", pause: bool = false, donnees: Dictionary = {}) -> void:
	donnees["t"] = t
	donnees["texte"] = texte
	donnees["pause"] = pause
	evenements.append(donnees)
	if texte != "":
		_journal(texte)


func _journal(texte: String) -> void:
	s["journal"].append("%s — %s" % [texte_date(), texte])
	if s["journal"].size() > 60:
		s["journal"].pop_front()


func _id() -> int:
	s["prochain_id"] += 1
	return s["prochain_id"] - 1


# --- Temps et géographie ----------------------------------------------------------

static func debut_unix() -> int:
	return Time.get_unix_time_from_datetime_dict({"year": 2041, "month": 1, "day": 1, "hour": 0,
		"minute": 0, "second": 0})


func date(t: int = -1) -> Dictionary:
	return Time.get_datetime_dict_from_unix_time(debut_unix() + (s["t"] if t < 0 else t) * 60)


func texte_date() -> String:
	var d := date()
	return "%02d/%02d/%d %02d h" % [d["day"], d["month"], d["year"], d["hour"]]


## Mois de jeu, en commençant à 1.
func mois_de_jeu() -> int:
	var d := date()
	return (d["year"] - 2041) * 12 + d["month"]


func indice_acte() -> int:
	var actes: Array = Donnees.lire("campagne")["actes"]
	var resultat := 0
	for i in actes.size():
		if mois_de_jeu() >= int(actes[i]["debut_mois"]):
			resultat = i
	return resultat


func acte() -> Dictionary:
	return Donnees.lire("campagne")["actes"][indice_acte()]


## Heure solaire locale : nuit avant 6 h et à partir de 19 h.
func nuit_a(lon: float) -> bool:
	var heure := fposmod(s["t"] / 60.0 + lon / 15.0, 24.0)
	return heure < 6.0 or heure >= 19.0


static func vecteur(lat: float, lon: float) -> Vector3:
	var a := deg_to_rad(lat)
	var o := deg_to_rad(lon)
	return Vector3(cos(a) * sin(o), sin(a), cos(a) * cos(o))


static func coordonnees(v: Vector3) -> Vector2:
	v = v.normalized()
	return Vector2(rad_to_deg(asin(clampf(v.y, -1.0, 1.0))), rad_to_deg(atan2(v.x, v.z)))


static func distance_km(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
	return vecteur(lat1, lon1).angle_to(vecteur(lat2, lon2)) * RAYON_TERRE


## Déplace {lat, lon} vers (lat, lon) de `km`. Renvoie vrai à l'arrivée.
func _avancer_vers(objet: Dictionary, lat: float, lon: float, km: float) -> bool:
	var a := vecteur(objet["lat"], objet["lon"])
	var b := vecteur(lat, lon)
	var angle := a.angle_to(b)
	if angle * RAYON_TERRE <= km or angle < 0.0001:
		objet["lat"] = lat
		objet["lon"] = lon
		return true
	var q := coordonnees(a.slerp(b, km / RAYON_TERRE / angle))
	objet["lat"] = q.x
	objet["lon"] = q.y
	return false


func region_de(lat: float, lon: float) -> int:
	var regions: Array = Donnees.lire("economie")["regions"]
	var meilleure := 0
	var distance := INF
	for i in regions.size():
		var d := distance_km(lat, lon, regions[i]["lat"], regions[i]["lon"])
		if d < distance:
			distance = d
			meilleure = i
	return meilleure


func nom_region(i: int) -> String:
	return Donnees.lire("economie")["regions"][i]["nom"]


func _point_dans(region: int, dispersion: float = 8.0) -> Vector2:
	var r: Dictionary = Donnees.lire("economie")["regions"][region]
	return Vector2(clampf(r["lat"] + rng.randf_range(-dispersion, dispersion), -70.0, 70.0),
		wrapf(r["lon"] + rng.randf_range(-dispersion, dispersion), -180.0, 180.0))


# --- Bases ------------------------------------------------------------------------

func _nouvelle_base(nom: String, lat: float, lon: float) -> Dictionary:
	return {"id": _id(), "nom": nom, "lat": lat, "lon": lon, "cases": {}}


func base_par_id(id: int) -> Dictionary:
	for b: Dictionary in s["bases"]:
		if b["id"] == id:
			return b
	return {}


## Cases reliées au puits d'accès.
static func connectees(base: Dictionary, sans: Vector2i = Vector2i(-1, -1)) -> Dictionary:
	var cases: Dictionary = base["cases"]
	var resultat := {}
	var file: Array = []
	for c: Vector2i in cases:
		if cases[c]["type"] == "puits" and c != sans:
			file.append(c)
			resultat[c] = true
	while not file.is_empty():
		var c: Vector2i = file.pop_back()
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var v := c + d
			if cases.has(v) and v != sans and not resultat.has(v):
				resultat[v] = true
				file.append(v)
	return resultat


## Somme d'une propriété des bâtiments terminés (toutes les bases, ou une seule).
func capacite(propriete: String, base: Dictionary = {}) -> int:
	var batiments: Dictionary = Donnees.lire("batiments")
	var total := 0
	for b: Dictionary in ([base] if not base.is_empty() else s["bases"]):
		for c: Dictionary in b["cases"].values():
			if c["reste"] <= 0:
				total += int(batiments[c["type"]].get(propriete, 0))
	return total


## Renvoie "" si la construction est lancée, sinon la raison du refus.
func construire(base: Dictionary, case_: Vector2i, type: String) -> String:
	var def: Dictionary = Donnees.lire("batiments")[type]
	if def.get("unique", false):
		return "Un seul puits par base."
	if case_.x < 0 or case_.y < 0 or case_.x >= 7 or case_.y >= 5:
		return "Hors de la base."
	if base["cases"].has(case_):
		return "Case occupée."
	var reliees := connectees(base)
	var voisine := false
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		voisine = voisine or reliees.has(case_ + d)
	if not voisine:
		return "La salle doit toucher une salle reliée au puits."
	if s["argent"] < int(def["cout"]):
		return "Pas assez d'argent."
	s["argent"] -= int(def["cout"])
	base["cases"][case_] = {"type": type, "reste": int(def["jours"])}
	return ""


func demolir(base: Dictionary, case_: Vector2i) -> String:
	if not base["cases"].has(case_):
		return "Rien à démolir."
	if base["cases"][case_]["type"] == "puits":
		return "Le puits d'accès ne se démolit pas."
	if connectees(base, case_).size() != base["cases"].size() - 1:
		return "Cette salle relie d'autres salles."
	var type: String = base["cases"][case_]["type"]
	if type == "quartiers" and effectif() > capacite("personnel") - 30:
		return "Le personnel n'aurait plus de lit."
	if type == "hangar" and base["cases"][case_]["reste"] <= 0 \
			and appareils_de(base["id"]).size() > capacite("appareils", base) - 1:
		return "Le hangar est occupé."
	base["cases"].erase(case_)
	return ""


func nouvelle_base(lat: float, lon: float) -> String:
	var eco: Dictionary = Donnees.lire("economie")
	if s["bases"].size() >= int(eco["bases_max"]):
		return "Six bases au maximum."
	if s["argent"] < int(eco["cout_nouvelle_base"]):
		return "Il faut %d k€." % int(eco["cout_nouvelle_base"])
	s["argent"] -= int(eco["cout_nouvelle_base"])
	var noms := ["Vigie Alpha", "Vigie Bravo", "Vigie Cyrus", "Vigie Delta", "Vigie Écho", "Vigie Fanal"]
	var pris: Array = s["bases"].map(func(b: Dictionary) -> String: return b["nom"])
	var nom: String = noms.filter(func(n: String) -> bool: return not n in pris)[0]
	var base := _nouvelle_base(nom, lat, lon)
	base["cases"][Vector2i(3, 2)] = {"type": "puits", "reste": 0}
	s["bases"].append(base)
	return ""


# --- Personnel et soldats ------------------------------------------------------

func effectif() -> int:
	return s["soldats"].size() + s["scientifiques"] + s["ingenieurs"]


## type : soldats, scientifiques ou ingenieurs.
func recruter(type: String) -> String:
	var cout := int(Donnees.lire("economie")["recrutement"][type])
	if effectif() >= capacite("personnel"):
		return "Les quartiers sont pleins."
	if s["argent"] < cout:
		return "Pas assez d'argent."
	s["argent"] -= cout
	if type == "soldats":
		s["soldats"].append(Soldats.nouveau(rng, _id()))
	else:
		s[type] += 1
	return ""


func renvoyer(type: String, id: int = -1) -> String:
	if type == "soldats":
		var fiche := soldat(id)
		if fiche.is_empty() or en_vol(id):
			return "Ce soldat n'est pas disponible."
		_rendre_equipement(fiche)
		s["soldats"].erase(fiche)
	elif s[type] > 0:
		s[type] -= 1
	return ""


func soldat(id: int) -> Dictionary:
	for f: Dictionary in s["soldats"]:
		if f["id"] == id:
			return f
	return {}


func en_vol(id: int) -> bool:
	for a: Dictionary in s["appareils"]:
		if id in a["soldats"]:
			return true
	return false


func soldats_disponibles() -> Array:
	return s["soldats"].filter(func(f: Dictionary) -> bool:
		return f["blessure_jours"] <= 0 and not en_vol(f["id"]))


func _rendre_equipement(fiche: Dictionary) -> void:
	if s["stock"].has(fiche["arme"]):
		s["stock"][fiche["arme"]] += 1
	if s["stock"].has(fiche["armure"]):
		s["stock"][fiche["armure"]] += 1


## Change l'équipement d'un soldat. Les objets fabriqués viennent du stock.
func equiper(id: int, arme: String, armure: String, objets: Array) -> String:
	var fiche := soldat(id)
	if fiche.is_empty() or en_vol(id):
		return "Ce soldat n'est pas disponible."
	if not Soldats.peut_porter(fiche, arme, armure, objets):
		return "Trop lourd (%d / %d)." % [Soldats.poids(arme, armure, objets), int(fiche["stats"]["force"])]
	for paire: Array in [[arme, fiche["arme"]], [armure, fiche["armure"]]]:
		if paire[0] != paire[1] and s["stock"].has(paire[0]) and s["stock"][paire[0]] <= 0:
			return "Aucun exemplaire en stock."
	for paire: Array in [[arme, fiche["arme"]], [armure, fiche["armure"]]]:
		if paire[0] == paire[1]:
			continue
		if s["stock"].has(paire[0]):
			s["stock"][paire[0]] -= 1
		if s["stock"].has(paire[1]):
			s["stock"][paire[1]] += 1
	fiche["arme"] = arme
	fiche["armure"] = armure
	fiche["objets"] = objets.duplicate()
	return ""


# --- Appareils -------------------------------------------------------------------

func _ajouter_appareil(type: String, indice_base: int) -> void:
	var base: Dictionary = s["bases"][indice_base]
	var def: Dictionary = Donnees.lire("appareils")["joueur"][type]
	var nombre: int = s["appareils"].filter(func(a: Dictionary) -> bool: return a["type"] == type).size()
	s["appareils"].append({"id": _id(), "type": type, "nom": "%s %d" % [def["nom"], nombre + 1],
		"base": base["id"], "lat": base["lat"], "lon": base["lon"], "etat": "au_sol", "cible": -1,
		"pv": int(def["pv"]), "soldats": [], "duree": 0})


func appareil(id: int) -> Dictionary:
	for a: Dictionary in s["appareils"]:
		if a["id"] == id:
			return a
	return {}


func def_appareil(a: Dictionary) -> Dictionary:
	return Donnees.lire("appareils")["joueur"][a["type"]]


func appareils_de(base_id: int) -> Array:
	return s["appareils"].filter(func(a: Dictionary) -> bool: return a["base"] == base_id)


func base_avec_hangar_libre() -> int:
	for i in s["bases"].size():
		var b: Dictionary = s["bases"][i]
		if appareils_de(b["id"]).size() < capacite("appareils", b):
			return i
	return -1


func acheter(type: String) -> String:
	var def: Dictionary = Donnees.lire("appareils")["joueur"][type]
	if not def.has("achat"):
		return "Cet appareil se fabrique."
	var i := base_avec_hangar_libre()
	if i < 0:
		return "Aucun hangar libre."
	if s["argent"] < int(def["achat"]):
		return "Pas assez d'argent."
	s["argent"] -= int(def["achat"])
	_ajouter_appareil(type, i)
	return ""


# --- Recherche -------------------------------------------------------------------

func faite(id: String) -> bool:
	return id in s["recherche"]["faites"]


func info_recherche(id: String) -> Dictionary:
	if id.begins_with("autopsie_"):
		var espece := id.trim_prefix("autopsie_")
		var d: Dictionary = Donnees.lire("aliens")[espece]
		return {"nom": "Autopsie : " + d["nom"], "cout": 150, "debloque": "Points faibles affichés",
			"texte": "%s Parade : %s" % [d["description"], d["parade"]]}
	return Donnees.lire("recherches")[id]


func recherches_disponibles() -> Array:
	var resultat: Array = []
	var donnees: Dictionary = Donnees.lire("recherches")
	for id: String in donnees:
		var r: Dictionary = donnees[id]
		if faite(id):
			continue
		if not r["prerequis"].all(func(p: String) -> bool: return faite(p)):
			continue
		var condition: Dictionary = r.get("condition", {})
		if condition.has("drapeau") and not s["drapeaux"].get(condition["drapeau"], false):
			continue
		if condition.has("stock") and s["stock"][condition["stock"]] <= 0:
			continue
		if condition.has("vivant") and not condition["vivant"] in s["specimens"]:
			continue
		resultat.append(id)
	for espece: String in Donnees.lire("aliens"):
		var id := "autopsie_" + espece
		if not faite(id) and s["cadavres"].get(espece, 0) > 0:
			resultat.append(id)
	return resultat


func choisir_recherche(id: String) -> void:
	s["recherche"]["choix"] = id if id in recherches_disponibles() else ""


func scientifiques_actifs() -> int:
	return mini(s["scientifiques"], capacite("scientifiques"))


func ingenieurs_actifs() -> int:
	return mini(s["ingenieurs"], capacite("ingenieurs"))


func _jour_recherche() -> void:
	var r: Dictionary = s["recherche"]
	var id: String = r["choix"]
	if id == "":
		return
	r["points"][id] = r["points"].get(id, 0) + scientifiques_actifs()
	var info := info_recherche(id)
	if r["points"][id] < int(info["cout"]):
		return
	r["faites"].append(id)
	r["choix"] = ""
	_evt("recherche", "Recherche terminée : %s. %s" % [info["nom"], info.get("texte", "")], true, {"id": id})
	if id == "interro_choeur":
		for i in 2:
			_creer_mission("nid", _point_dans(rng.randi() % s["regions"].size()))
		_evt("mission", "Deux nids sont localisés.", true)
	elif id == "interro_architecte":
		_creer_mission("fosse1", Vector2(-78.0, 0.0))
		_evt("mission", "La Fosse est localisée sous l'Antarctique. La mission finale est ouverte.", true)


# --- Fabrication et stock ------------------------------------------------------

func stock_utilise() -> int:
	var total := 0
	for cle: String in s["stock"]:
		if cle != "gerfaut":
			total += s["stock"][cle]
	return total


func stock_max() -> int:
	return capacite("stock")


## "" si la fabrication est possible, sinon la raison.
func fabrication_possible(id: String) -> String:
	var f: Dictionary = Donnees.lire("fabrications")[id]
	if not faite(f["recherche"]):
		return "Recherche requise : " + Donnees.lire("recherches")[f["recherche"]]["nom"]
	if s["argent"] < int(f["cout"]):
		return "Pas assez d'argent."
	for m: String in f["materiaux"]:
		if s["stock"][m] < int(f["materiaux"][m]):
			return "Il manque des matériaux (%s)." % m
	if f["type"] == "appareil" and base_avec_hangar_libre() < 0:
		return "Aucun hangar libre."
	if ingenieurs_actifs() <= 0:
		return "Il faut un atelier et des ingénieurs."
	return ""


func fabriquer(id: String) -> String:
	var raison := fabrication_possible(id)
	if raison != "":
		return raison
	var f: Dictionary = Donnees.lire("fabrications")[id]
	s["argent"] -= int(f["cout"])
	for m: String in f["materiaux"]:
		s["stock"][m] -= int(f["materiaux"][m])
	s["fabrication"].append({"id": id, "reste": int(f["heures"])})
	return ""


func annuler_fabrication(i: int) -> void:
	if i < 0 or i >= s["fabrication"].size():
		return
	var f: Dictionary = Donnees.lire("fabrications")[s["fabrication"][i]["id"]]
	for m: String in f["materiaux"]:
		s["stock"][m] += int(f["materiaux"][m])
	s["argent"] += int(f["cout"])
	s["fabrication"].remove_at(i)


func _jour_fabrication() -> void:
	var heures := ingenieurs_actifs() * 8
	while heures > 0 and not s["fabrication"].is_empty():
		var item: Dictionary = s["fabrication"][0]
		var fait := mini(heures, item["reste"])
		item["reste"] -= fait
		heures -= fait
		if item["reste"] > 0:
			break
		var id: String = item["id"]
		var f: Dictionary = Donnees.lire("fabrications")[id]
		if f["type"] == "appareil":
			var i := base_avec_hangar_libre()
			if i < 0:
				item["reste"] = 1
				break
			_ajouter_appareil(id, i)
		elif stock_utilise() >= stock_max():
			item["reste"] = 1
			break
		else:
			s["stock"][id] += 1
		s["fabrication"].pop_front()
		_evt("fabrication", "Fabrication terminée : %s." % f["nom"], true, {"id": id})


# --- Économie ---------------------------------------------------------------------

func charges() -> Dictionary:
	var eco: Dictionary = Donnees.lire("economie")
	var salaires: int = s["soldats"].size() * int(eco["salaires"]["soldats"]) \
		+ s["scientifiques"] * int(eco["salaires"]["scientifiques"]) \
		+ s["ingenieurs"] * int(eco["salaires"]["ingenieurs"])
	var entretien := 0
	var batiments: Dictionary = Donnees.lire("batiments")
	for b: Dictionary in s["bases"]:
		for c: Dictionary in b["cases"].values():
			if c["reste"] <= 0:
				entretien += int(batiments[c["type"]]["entretien"])
	for a: Dictionary in s["appareils"]:
		entretien += int(def_appareil(a)["entretien"])
	return {"salaires": salaires, "entretien": entretien, "total": salaires + entretien}


## Versement mensuel = montant de base × satisfaction / 60.
func versement(i: int) -> int:
	var r: Dictionary = s["regions"][i]
	if r["pacte"]:
		return 0
	var base: float = Donnees.lire("economie")["regions"][i]["base"]
	var financement: float = Donnees.lire("campagne")["difficultes"][s["difficulte"]]["financement"]
	return roundi(base * r["satisfaction"] / 60.0 * financement)


func recettes() -> int:
	var total := 0
	for i in s["regions"].size():
		total += versement(i)
	return total


func satisfaction(i: int, points: int) -> void:
	var r: Dictionary = s["regions"][i]
	if r["pacte"]:
		return
	r["satisfaction"] = clampi(r["satisfaction"] + points, 0, 100)
	if r["satisfaction"] < int(Donnees.lire("economie")["satisfaction"]["pacte"]):
		r["pacte"] = true
		_evt("pacte", "%s pactise avec les Arrivants et ne paie plus." % nom_region(i), true)


func _fin_mois() -> void:
	var rentrees := recettes()
	var depenses := charges()
	s["argent"] += rentrees - depenses["total"]
	s["mois_rouges"] = s["mois_rouges"] + 1 if s["argent"] < 0 else 0
	s["rapport"] = {"recettes": rentrees, "salaires": depenses["salaires"],
		"entretien": depenses["entretien"], "argent": s["argent"]}
	var texte := "Bilan du mois : %+d k€ (recettes %d, dépenses %d)." % [
		rentrees - depenses["total"], rentrees, depenses["total"]]
	if s["mois_rouges"] == 1:
		texte += " Attention : un second mois dans le rouge fermera l'agence."
	_evt("mois", texte, true)


# --- Temps qui passe -----------------------------------------------------------

## Fait passer `minutes`, et s'arrête au premier événement qui met en pause.
func avancer(minutes: int) -> Array:
	var ecoule := 0
	while ecoule < minutes and s["fin"] == "" and s["interception"].is_empty():
		var avant: int = s["t"]
		var debut := evenements.size()
		s["t"] += PAS
		ecoule += PAS
		_appareils(PAS)
		_ovnis(PAS)
		if avant / 60 != s["t"] / 60:
			_heure()
		if avant / JOUR != s["t"] / JOUR:
			_jour()
			if date(avant)["month"] != date()["month"]:
				_fin_mois()
		_verifier_fin()
		var stop := false
		for i in range(debut, evenements.size()):
			stop = stop or evenements[i]["pause"]
		if stop:
			break
	return prendre_evenements()


func _heure() -> void:
	var a := indice_acte()
	if a > s["acte"]:
		s["acte"] = a
		_evt("acte", "Acte %d : %s. La menace change." % [a + 1, acte()["nom"]], true)
	if rng.randf() < float(acte()["ovnis_par_mois"]) / (30.0 * 24.0) and s["t"] > 2 * JOUR:
		creer_ovni()
	_detection()
	for m: Dictionary in s["missions"].duplicate():
		if m["expire"] <= s["t"] and not _mission_visee(m["id"]):
			_mission_expiree(m)


func _jour() -> void:
	for b: Dictionary in s["bases"]:
		for c: Dictionary in b["cases"].values():
			if c["reste"] > 0:
				c["reste"] -= 1
				if c["reste"] == 0:
					_evt("construction", "%s : %s opérationnel." % [b["nom"],
						Donnees.lire("batiments")[c["type"]]["nom"]])
	for f: Dictionary in s["soldats"]:
		f["blessure_jours"] = maxi(0, f["blessure_jours"] - 1)
	for a: Dictionary in s["appareils"]:
		if a["etat"] == "au_sol":
			var maximum := int(def_appareil(a)["pv"])
			a["pv"] = mini(maximum, a["pv"] + maximum / 5)
	_jour_recherche()
	_jour_fabrication()


# --- Ovnis et missions ----------------------------------------------------------

func _tirer_poids(poids: Dictionary) -> String:
	var total := 0.0
	for v: float in poids.values():
		total += v
	var x := rng.randf() * total
	for cle: String in poids:
		x -= poids[cle]
		if x <= 0.0:
			return cle
	return poids.keys()[-1]


func def_ovni(o: Dictionary) -> Dictionary:
	return Donnees.lire("appareils")["ovnis"][o["type"]]


func ovni(id: int) -> Dictionary:
	for o: Dictionary in s["ovnis"]:
		if o["id"] == id:
			return o
	return {}


func creer_ovni(intention: String = "", type: String = "") -> Dictionary:
	if type == "":
		type = _tirer_poids(acte()["ovnis"])
	if intention == "":
		intention = _tirer_poids(acte()["intentions"])
	var region: int = rng.randi() % s["regions"].size()
	var destination := _point_dans(region)
	if intention == "attaque_base" and not s["bases"].is_empty():
		var b: Dictionary = s["bases"][rng.randi() % s["bases"].size()]
		destination = Vector2(b["lat"], b["lon"])
		if type == "eclat" or type == "rodeur":
			type = "porteur"
	var depart := Vector2(clampf(destination.x + rng.randf_range(-25, 25), -75.0, 75.0),
		wrapf(destination.y + rng.randf_range(20, 45) * (1.0 if rng.randf() < 0.5 else -1.0), -180.0, 180.0))
	var o := {"id": _id(), "type": type, "lat": depart.x, "lon": depart.y, "dlat": destination.x,
		"dlon": destination.y, "intention": intention, "detecte": false, "etat": "vol",
		"pv": int(Donnees.lire("appareils")["ovnis"][type]["pv"]), "expire": INFINI}
	s["ovnis"].append(o)
	return o


func nom_ovni(o: Dictionary) -> String:
	return "%s n° %d" % [def_ovni(o)["nom"], o["id"]]


func _portee_radar(lat: float, lon: float) -> int:
	var nombre := 0
	for b: Dictionary in s["bases"]:
		for c: Dictionary in b["cases"].values():
			if c["type"] == "radar" and c["reste"] <= 0 and distance_km(lat, lon, b["lat"], b["lon"]) <= 2000.0:
				nombre += 1
	return nombre


## Les radars détectent avec une probabilité, jamais à coup sûr.
func _detection() -> void:
	for o: Dictionary in s["ovnis"]:
		if o["detecte"]:
			continue
		var radars := _portee_radar(o["lat"], o["lon"])
		var chance_ := 1.0 - pow(0.6, radars)
		# Réseau d'observateurs civils : faible, mais partout.
		chance_ = 1.0 - (1.0 - chance_) * 0.95
		if o["etat"] == "pose":
			chance_ *= 0.3
		if rng.randf() < chance_:
			o["detecte"] = true
			_evt("ovni", "Contact : %s au-dessus de la zone « %s »." % [nom_ovni(o),
				nom_region(region_de(o["lat"], o["lon"]))], true, {"id": o["id"]})


func _ovnis(minutes: int) -> void:
	for o: Dictionary in s["ovnis"].duplicate():
		if o["etat"] != "vol":
			continue
		if not s["interception"].is_empty() and s["interception"]["ovni"] == o["id"]:
			continue
		var km: float = def_ovni(o)["vitesse"] * 0.25 * minutes / 60.0
		if _avancer_vers(o, o["dlat"], o["dlon"], km):
			_arrivee_ovni(o)


func _arrivee_ovni(o: Dictionary) -> void:
	var region := region_de(o["lat"], o["lon"])
	var position_ := Vector2(o["lat"], o["lon"])
	match o["intention"]:
		"atterrissage":
			o["etat"] = "pose"
			if o["detecte"]:
				var m := _creer_mission("pose", position_, o["type"])
				m["ovni"] = o["id"]
				_evt("mission", "%s s'est posé : %s." % [nom_ovni(o), nom_region(region)], true, {"id": m["id"]})
			else:
				_retirer_ovni(o["id"])
		"attaque_ville":
			var m := _creer_mission("ville", position_, o["type"])
			_evt("mission", "Une ville est attaquée : %s." % nom_region(region), true, {"id": m["id"]})
			_retirer_ovni(o["id"])
		"nid":
			if o["detecte"] or rng.randf() < 0.5:
				var m := _creer_mission("nid", position_, o["type"])
				_evt("mission", "Un nid se développe : %s." % nom_region(region), true, {"id": m["id"]})
			_retirer_ovni(o["id"])
		"attaque_base":
			for b: Dictionary in s["bases"]:
				if distance_km(o["lat"], o["lon"], b["lat"], b["lon"]) < 50.0:
					var m := _creer_mission("defense", Vector2(b["lat"], b["lon"]), o["type"])
					m["base"] = b["id"]
					_evt("defense", "La base %s est attaquée !" % b["nom"], true, {"id": m["id"]})
					break
			_retirer_ovni(o["id"])
		_:
			_ignorer(o)


func _ignorer(o: Dictionary) -> void:
	var region := region_de(o["lat"], o["lon"])
	var sat: Dictionary = Donnees.lire("economie")["satisfaction"]
	if o["detecte"]:
		satisfaction(region, int(sat["ignore"]))
		_evt("ignore", "%s est reparti sans être inquiété (%s mécontente)." % [nom_ovni(o), nom_region(region)])
	else:
		satisfaction(region, -1)
	_retirer_ovni(o["id"])


func _retirer_ovni(id: int) -> void:
	s["ovnis"] = s["ovnis"].filter(func(o: Dictionary) -> bool: return o["id"] != id)
	for a: Dictionary in s["appareils"]:
		if a["etat"] == "en_route" and a["cible"] == id:
			_rentrer(a)


func equipage(type: String, type_ovni: String) -> Array:
	var i := indice_acte()
	var taille := 4
	match type:
		"crash":
			taille = maxi(3, int(Donnees.lire("appareils")["ovnis"][type_ovni]["equipage"]) - 1)
		"pose":
			taille = int(Donnees.lire("appareils")["ovnis"][type_ovni]["equipage"])
		"ville":
			taille = 6 + i
		"nid":
			taille = 7 + i
		"defense":
			taille = 8 + i
		"fosse1":
			taille = 10
		"fosse2":
			taille = 9
	var especes: Dictionary = acte()["especes"].duplicate()
	if type == "fosse1" or type == "fosse2":
		especes = Donnees.lire("campagne")["actes"][2]["especes"].duplicate()
	var resultat: Array = []
	var garanties: Dictionary = Donnees.lire("campagne")["garanties"]
	if type == "fosse2":
		resultat = ["architecte", "architecte", "choeur"]
	elif i >= 2 and type_ovni == "cathedrale":
		resultat = garanties["cathedrale"].duplicate()
	elif i >= 2 and type == "nid":
		resultat = garanties["nid_acte3"].duplicate()
	while resultat.size() < taille:
		var espece := _tirer_poids(especes)
		if espece == "architecte" and resultat.count("architecte") >= 1:
			continue
		if espece == "choeur" and resultat.count("choeur") >= 2:
			continue
		resultat.append(espece)
	return resultat


func _biome(type: String, region: int) -> String:
	match type:
		"ville":
			return "ville"
		"nid":
			return "nid"
		"defense":
			return "base"
		"fosse1", "fosse2":
			return "fosse"
	var biomes: Array = Donnees.lire("economie")["regions"][region]["biomes"]
	return biomes[rng.randi() % biomes.size()]


func _creer_mission(type: String, position_: Vector2, type_ovni: String = "rodeur") -> Dictionary:
	var durees := {"crash": 72, "pose": 36, "ville": 24, "nid": 240, "defense": 1, "fosse1": -1}
	var region := region_de(position_.x, position_.y)
	var m := {"id": _id(), "type": type, "lat": position_.x, "lon": position_.y, "region": region,
		"ovni_type": type_ovni, "ovni": -1, "base": -1, "biome": _biome(type, region),
		"equipage": equipage(type, type_ovni),
		"expire": INFINI if durees[type] < 0 else s["t"] + durees[type] * 60}
	s["missions"].append(m)
	return m


## Première mission guidée : un Éclat s'écrase près de la base.
func _mission_guidee() -> void:
	var base: Dictionary = s["bases"][0]
	var m := _creer_mission("crash", Vector2(base["lat"] + 1.2, base["lon"] + 1.8), "eclat")
	m["equipage"] = ["arpenteur", "arpenteur", "sondeur"]
	m["biome"] = "village"
	m["guidee"] = true
	_evt("mission", "Un petit vaisseau s'est écrasé près de la base. Envoie une équipe avec l'Albatros.",
		true, {"id": m["id"]})


func mission(id: int) -> Dictionary:
	for m: Dictionary in s["missions"]:
		if m["id"] == id:
			return m
	return {}


func nom_mission(m: Dictionary) -> String:
	var noms := {"crash": "Site de crash", "pose": "Vaisseau posé", "ville": "Attaque de ville",
		"nid": "Nid", "defense": "Défense de base", "fosse1": "La Fosse", "fosse2": "Le cœur de la Fosse"}
	return "%s — %s" % [noms[m["type"]], "Antarctique" if m["type"].begins_with("fosse") else nom_region(m["region"])]


func _mission_visee(id: int) -> bool:
	for a: Dictionary in s["appareils"]:
		if a["cible"] == id and a["etat"] in ["en_route", "sur_place"] and def_appareil(a)["role"] == "transport":
			return true
	return false


func _mission_expiree(m: Dictionary) -> void:
	s["missions"].erase(m)
	var sat: Dictionary = Donnees.lire("economie")["satisfaction"]
	match m["type"]:
		"pose":
			satisfaction(m["region"], int(sat["ignore"]))
			_retirer_ovni(m["ovni"])
			_evt("expire", "Le vaisseau posé est reparti.")
		"ville", "nid":
			satisfaction(m["region"], int(sat["echec"]))
			_evt("expire", "%s : personne n'est venu. La région est furieuse." % nom_mission(m))
		"defense":
			_perdre_base(m["base"])
		"crash":
			_evt("expire", "Le site de crash a été nettoyé par les Arrivants.")


func _perdre_base(id: int) -> void:
	var b := base_par_id(id)
	if b.is_empty():
		return
	s["bases"].erase(b)
	s["appareils"] = s["appareils"].filter(func(a: Dictionary) -> bool: return a["base"] != id)
	_evt("base_perdue", "La base %s est détruite." % b["nom"], true)


func _verifier_fin() -> void:
	if s["fin"] != "":
		return
	var pactes: int = s["regions"].filter(func(r: Dictionary) -> bool: return r["pacte"]).size()
	var raison := ""
	if pactes >= 6:
		raison = "Six régions ont pactisé avec les Arrivants."
	elif s["mois_rouges"] >= 2:
		raison = "Deux mois de suite dans le rouge : VIGIE ferme."
	elif s["bases"].is_empty():
		raison = "La dernière base est détruite."
	if raison != "":
		s["fin"] = "defaite"
		_evt("fin", raison, true)


# --- Vols --------------------------------------------------------------------------

func _cible_vol(a: Dictionary) -> Variant:
	if a["etat"] == "retour":
		var b := base_par_id(a["base"])
		return Vector2(b["lat"], b["lon"])
	if def_appareil(a)["role"] == "transport":
		var m := mission(a["cible"])
		return null if m.is_empty() else Vector2(m["lat"], m["lon"])
	var o := ovni(a["cible"])
	return null if o.is_empty() else Vector2(o["lat"], o["lon"])


func _rentrer(a: Dictionary) -> void:
	a["etat"] = "retour"
	a["cible"] = -1


func _appareils(minutes: int) -> void:
	for a: Dictionary in s["appareils"]:
		if not a["etat"] in ["en_route", "retour"]:
			continue
		var cible: Variant = _cible_vol(a)
		if cible == null:
			_rentrer(a)
			cible = _cible_vol(a)
		var km: float = def_appareil(a)["vitesse"] * minutes / 60.0
		var arrive := _avancer_vers(a, cible.x, cible.y, km)
		a["duree"] += minutes
		if a["etat"] == "retour":
			if arrive:
				a["etat"] = "au_sol"
				a["soldats"] = []
				a["duree"] = 0
		elif def_appareil(a)["role"] == "transport":
			if arrive:
				a["etat"] = "sur_place"
				_evt("arrivee", "%s est sur place." % a["nom"], true, {"appareil": a["id"], "mission": a["cible"]})
		elif distance_km(a["lat"], a["lon"], cible.x, cible.y) < 60.0 and s["interception"].is_empty():
			_engager(a, ovni(a["cible"]))
		elif a["duree"] > 14 * 60:
			_evt("retour", "%s rentre : carburant épuisé." % a["nom"])
			_rentrer(a)


## Envoie un intercepteur sur un ovni détecté.
func intercepter(ovni_id: int, appareil_id: int) -> String:
	var a := appareil(appareil_id)
	var o := ovni(ovni_id)
	if a.is_empty() or o.is_empty() or not o["detecte"] or o["etat"] != "vol":
		return "Cible perdue."
	if def_appareil(a)["role"] != "intercepteur":
		return "Cet appareil n'est pas armé."
	if not a["etat"] in ["au_sol", "retour"]:
		return "Appareil indisponible."
	if a["pv"] * 2 < int(def_appareil(a)["pv"]):
		return "Appareil trop endommagé : il se répare au hangar."
	if def_appareil(a)["vitesse"] <= def_ovni(o)["vitesse"]:
		return "Le %s est plus rapide que le %s. Il faut un Gerfaut, ou attendre qu'il se pose." % [
			def_ovni(o)["nom"], def_appareil(a)["nom"]]
	a["etat"] = "en_route"
	a["cible"] = ovni_id
	a["duree"] = 0
	return ""


## Envoie le transport et jusqu'à 10 soldats sur une mission.
func envoyer(mission_id: int, appareil_id: int, soldats_ids: Array) -> String:
	var a := appareil(appareil_id)
	var m := mission(mission_id)
	if a.is_empty() or m.is_empty():
		return "Mission ou appareil introuvable."
	if def_appareil(a)["role"] != "transport" or not a["etat"] in ["au_sol", "retour"] or not a["soldats"].is_empty():
		return "Transport indisponible."
	if _mission_visee(mission_id):
		return "Un transport est déjà en route."
	if soldats_ids.is_empty() or soldats_ids.size() > int(def_appareil(a)["places"]):
		return "Choisis de 1 à %d soldats." % int(def_appareil(a)["places"])
	var dispo: Array = soldats_disponibles().map(func(f: Dictionary) -> int: return f["id"])
	if not soldats_ids.all(func(id: int) -> bool: return id in dispo):
		return "Un soldat n'est pas disponible."
	a["etat"] = "en_route"
	a["cible"] = mission_id
	a["soldats"] = soldats_ids.duplicate()
	a["duree"] = 0
	return ""


# --- Interception en temps réel -------------------------------------------------

func _engager(a: Dictionary, o: Dictionary) -> void:
	a["etat"] = "combat"
	s["interception"] = {"appareil": a["id"], "ovni": o["id"], "distance": 70.0, "posture": "normale",
		"rechargement": 0.0, "riposte": 1.0, "temps": 0.0}
	_evt("interception", "%s a rejoint %s." % [a["nom"], nom_ovni(o)], true)


func distance_voulue() -> float:
	var i: Dictionary = s["interception"]
	var portee: float = def_appareil(appareil(i["appareil"]))["portee"]
	return portee * {"prudente": 1.0, "normale": 0.7, "agressive": 0.35}[i["posture"]]


## Chance de toucher d'un tir, selon la distance.
func chances_interception() -> Dictionary:
	var i: Dictionary = s["interception"]
	var portee: float = def_appareil(appareil(i["appareil"]))["portee"]
	var d: float = i["distance"]
	return {"nous": clampf(0.95 - d / (portee * 1.6), 0.1, 0.9), "eux": clampf(0.75 - d / 100.0, 0.15, 0.75)}


## Avance l'interception de `dt` secondes réelles. Renvoie les tirs.
func tick_interception(dt: float) -> Array:
	var i: Dictionary = s["interception"]
	if i.is_empty():
		return []
	var a := appareil(i["appareil"])
	var o := ovni(i["ovni"])
	if a.is_empty() or o.is_empty():
		s["interception"] = {}
		return []
	var tirs: Array = []
	i["temps"] += dt
	i["distance"] = move_toward(i["distance"], distance_voulue(), 9.0 * dt)
	var chances := chances_interception()
	var def := def_appareil(a)
	if i["distance"] <= def["portee"] + 0.5:
		i["rechargement"] -= dt
		if i["rechargement"] <= 0.0:
			i["rechargement"] = 1.2
			for arme in int(def["armes"]):
				var touche: bool = rng.randf() < chances["nous"]
				if touche:
					o["pv"] -= int(def["degats"])
				tirs.append({"nous": true, "touche": touche})
	if i["distance"] <= def_ovni(o)["portee"] + 0.5 and o["pv"] > 0:
		i["riposte"] -= dt
		if i["riposte"] <= 0.0:
			i["riposte"] = 2.0
			var touche: bool = rng.randf() < chances["eux"]
			if touche:
				a["pv"] -= int(def_ovni(o)["degats"])
			tirs.append({"nous": false, "touche": touche})
	if o["pv"] <= 0:
		_abattre(a, o)
	elif a["pv"] <= 0:
		_evt("appareil_perdu", "%s est abattu." % a["nom"], true)
		s["appareils"].erase(a)
		s["interception"] = {}
	return tirs


func rompre() -> void:
	var i: Dictionary = s["interception"]
	if i.is_empty():
		return
	var a := appareil(i["appareil"])
	s["interception"] = {}
	_rentrer(a)


func _abattre(a: Dictionary, o: Dictionary) -> void:
	s["interception"] = {}
	s["stats"]["abattus"] += 1
	_rentrer(a)
	var region := region_de(o["lat"], o["lon"])
	var proche: Dictionary = Donnees.lire("economie")["regions"][region]
	var nom := nom_ovni(o)
	_retirer_ovni(o["id"])
	if distance_km(o["lat"], o["lon"], proche["lat"], proche["lon"]) > 3200.0:
		_evt("abattu", "%s abattu en pleine mer : rien à récupérer." % nom, true)
		return
	var m := _creer_mission("crash", Vector2(o["lat"], o["lon"]), o["type"])
	_evt("abattu", "%s abattu ! Site de crash : %s." % [nom, nom_region(region)], true, {"id": m["id"]})


# --- Combat ------------------------------------------------------------------------

## Configuration à passer à regles/combat.gd.
func config_combat(mission_id: int, soldats_ids: Array) -> Dictionary:
	var m := mission(mission_id)
	var biome: Dictionary = Donnees.lire("biomes")[m["biome"]]
	var fiches: Array = []
	for id: int in soldats_ids:
		fiches.append(soldat(id).duplicate(true))
	var nuit: bool = biome["nuit"] if biome["nuit"] != null else nuit_a(m["lon"])
	var cfg := {"type": m["type"], "biome": m["biome"], "graine": rng.randi(), "soldats": fiches,
		"aliens": m["equipage"], "nb_civils": 8 if m["type"] == "ville" else 0, "nuit": nuit,
		"pv_aliens": Donnees.lire("campagne")["difficultes"][s["difficulte"]]["pv"],
		# La menace monte avec les actes ; la Fosse est toujours au niveau le plus dur.
		"degats_aliens": Donnees.lire("campagne")["actes"][2 if m["type"].begins_with("fosse") else indice_acte()]["degats_aliens"]}
	if m["type"] == "defense":
		cfg["base"] = base_par_id(m["base"])["cases"]
	return cfg


## Soldats qui défendent une base attaquée.
func defenseurs() -> Array:
	return soldats_disponibles().slice(0, 12).map(func(f: Dictionary) -> int: return f["id"])


func _ramasser(materiau: String, quantite: int) -> int:
	var place := maxi(0, stock_max() - stock_utilise())
	var pris := mini(place, quantite)
	s["stock"][materiau] += pris
	return pris


func _butin(m: Dictionary) -> Dictionary:
	var fourchettes := {}
	var facteur := 1.0
	match m["type"]:
		"crash":
			fourchettes = Donnees.lire("appareils")["ovnis"][m["ovni_type"]]["butin"]
			facteur = 0.8
		"pose":
			fourchettes = Donnees.lire("appareils")["ovnis"][m["ovni_type"]]["butin"]
		"nid":
			fourchettes = {"alliages": [6, 10], "cristaux": [1, 2]}
		"ville":
			fourchettes = {"alliages": [2, 4]}
		"defense":
			fourchettes = {"alliages": [5, 8], "cristaux": [0, 1]}
	var resultat := {}
	for materiau: String in fourchettes:
		var n := rng.randi_range(int(fourchettes[materiau][0]), int(fourchettes[materiau][1]))
		if materiau == "coeurs" and m["type"] == "pose":
			n = maxi(1, n)
		n = roundi(n * facteur)
		if n > 0:
			resultat[materiau] = n
	return resultat


## Applique le résultat d'un combat. Renvoie le compte rendu à afficher.
func appliquer_bilan(mission_id: int, bilan: Dictionary) -> Dictionary:
	var m := mission(mission_id)
	var victoire: bool = bilan["victoire"]
	var succes := victoire
	if m["type"] == "ville" and bilan["civils_sauves"] * 2 < bilan["civils_total"]:
		succes = false
	var rapport := {"succes": succes, "victoire": victoire, "morts": [], "blesses": [], "progres": [],
		"butin": {}, "captures": [], "cadavres": {}, "civils": [bilan["civils_sauves"], bilan["civils_total"]]}
	s["stats"]["missions"] += 1
	if victoire:
		s["stats"]["victoires"] += 1
	var survivants: Array = []
	for r: Dictionary in bilan["soldats"]:
		var f := soldat(r["soldat"])
		if f.is_empty():
			continue
		f.erase("pv_actuel")
		if not r["vivant"]:
			rapport["morts"].append("%s %s" % [Soldats.nom_grade(f), f["nom"]])
			# Sur un terrain tenu, on récupère l'arme et l'armure.
			if victoire:
				_rendre_equipement(f)
			s["morts"].append({"nom": f["nom"], "grade": f["grade"], "date": texte_date(), "mission": nom_mission(m)})
			s["soldats"].erase(f)
			continue
		survivants.append(f["id"])
		if m["type"] == "fosse1" and victoire:
			# Pansements sur place avant de descendre : la moitié des PV revient.
			f["pv_actuel"] = mini(r["pv_max"], r["pv"] + r["pv_max"] / 2)
		var jours := roundi((1.0 - float(r["pv"]) / r["pv_max"]) * 18.0) + (10 if r["a_terre"] else 0)
		f["blessure_jours"] = maxi(f["blessure_jours"], jours)
		if jours > 0:
			rapport["blesses"].append("%s (%d j)" % [f["nom"], jours])
		var gains: Array = Soldats.progresser(f, r["usage"], r["tues"], rng)
		if not gains.is_empty():
			rapport["progres"].append("%s : %s" % [f["nom"], ", ".join(gains)])

	var sat: Dictionary = Donnees.lire("economie")["satisfaction"]
	if m["type"] != "fosse1" and m["type"] != "fosse2":
		satisfaction(m["region"], int(sat["succes"] if succes else sat["echec"]))

	if victoire:
		var butin := _butin(m)
		for materiau: String in butin:
			var pris := _ramasser(materiau, butin[materiau])
			if pris > 0:
				rapport["butin"][materiau] = pris
			if pris < butin[materiau]:
				rapport["entrepot_plein"] = true
		for espece: String in bilan["tues"]:
			s["cadavres"][espece] = s["cadavres"].get(espece, 0) + bilan["tues"][espece]
			rapport["cadavres"][espece] = bilan["tues"][espece]
		for espece: String in bilan["captures"]:
			if s["specimens"].size() < capacite("specimens"):
				s["specimens"].append(espece)
				rapport["captures"].append(Donnees.lire("aliens")[espece]["nom"])
			else:
				rapport["confinement_plein"] = true
			s["cadavres"][espece] = s["cadavres"].get(espece, 0) + 1
		if m["type"] in ["crash", "pose", "nid"]:
			s["drapeaux"]["site_recupere"] = true

	# Retour du transport, sauf entre les deux étapes de la Fosse.
	for a: Dictionary in s["appareils"]:
		if a["cible"] == mission_id and def_appareil(a)["role"] == "transport":
			if m["type"] == "fosse1" and victoire and not survivants.is_empty():
				a["soldats"] = survivants
				_evt("arrivee", "La voie est ouverte : l'équipe descend vers le cœur.", true,
					{"appareil": a["id"], "mission": mission_id})
			else:
				_rentrer(a)

	match m["type"]:
		"fosse1":
			if victoire:
				m["type"] = "fosse2"
				m["equipage"] = equipage("fosse2", "cathedrale")
		"fosse2":
			if victoire:
				s["fin"] = "victoire"
				s["missions"].erase(m)
				_evt("fin", "Le cœur de la Fosse est détruit. La Terre est libre.", true)
			else:
				m["type"] = "fosse1"
				m["equipage"] = equipage("fosse1", "cathedrale")
		"defense":
			s["missions"].erase(m)
			if not victoire:
				_perdre_base(m["base"])
		"pose":
			s["missions"].erase(m)
			_retirer_ovni(m["ovni"])
		_:
			s["missions"].erase(m)
	_verifier_fin()
	return rapport
