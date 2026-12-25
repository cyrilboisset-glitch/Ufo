## Fiches des soldats : recrutement, progression, grades et équipement.
extends RefCounted

const Donnees := preload("res://regles/donnees.gd")

const EMPLACEMENTS := 8


static func nouveau(rng: RandomNumberGenerator, id: int) -> Dictionary:
	var d: Dictionary = Donnees.lire("soldats")
	var stats := {}
	for cle: String in d["caracteristiques"]:
		var c: Dictionary = d["caracteristiques"][cle]
		stats[cle] = rng.randi_range(int(c["min"]), int(c["max"]))
	var prenoms: Array = d["prenoms"]
	var noms: Array = d["noms"]
	var prenom: String = prenoms[rng.randi() % prenoms.size()]
	var nom: String = noms[rng.randi() % noms.size()]
	# Un visage impair est celui d'une femme : il suit le prénom, sauf s'il est mixte.
	var visage := rng.randi() % 1000000
	if d["feminins"].has(prenom):
		visage |= 1
	elif d["masculins"].has(prenom):
		visage &= ~1
	return {
		"id": id,
		"nom": "%s %s" % [prenom, nom],
		"visage": visage, "grade": 0, "xp": 0, "missions": 0, "tues": 0,
		"stats": stats, "arme": "fusil", "armure": "treillis", "objets": ["grenade", "trousse"],
		"blessure_jours": 0, "base": 0, "progres": {},
	}


static func poids(arme: String, armure: String, objets: Array) -> int:
	var total := int(Donnees.lire("armes")["armes"][arme]["poids"]) + int(Donnees.lire("armures")[armure]["poids"])
	for o: String in objets:
		total += int(Donnees.lire("equipement")[o]["poids"])
	return total


static func peut_porter(fiche: Dictionary, arme: String, armure: String, objets: Array) -> bool:
	return objets.size() <= EMPLACEMENTS and poids(arme, armure, objets) <= int(fiche["stats"]["force"])


static func grade_pour(xp: int) -> int:
	var grades: Array = Donnees.lire("soldats")["grades"]
	var resultat := 0
	for i in grades.size():
		if xp >= int(grades[i]["xp"]):
			resultat = i
	return resultat


static func nom_grade(fiche: Dictionary) -> String:
	return Donnees.lire("soldats")["grades"][fiche["grade"]]["nom"]


## Chaque caractéristique progresse quand elle est utilisée pendant la mission.
static func progresser(fiche: Dictionary, usage: Dictionary, tues: int, rng: RandomNumberGenerator) -> Array:
	var gains: Array = []
	var carac: Dictionary = Donnees.lire("soldats")["caracteristiques"]
	# caractéristique -> quantité d'usage pour un point assuré
	var seuils := {"precision": 2.0, "reflexes": 1.0, "sang_froid": 1.0, "pa": 80.0, "pv": 20.0, "force": 60.0}
	var sources := {"precision": "precision", "reflexes": "reflexes", "sang_froid": "sang_froid",
		"pa": "pa", "pv": "pv", "force": "pa"}
	for cle: String in seuils:
		var quantite: float = usage.get(sources[cle], 0)
		if quantite <= 0.0:
			continue
		var gain := mini(3, int(quantite / seuils[cle]))
		if gain == 0 and rng.randf() < quantite / seuils[cle]:
			gain = 1
		var avant: int = fiche["stats"][cle]
		fiche["stats"][cle] = mini(int(carac[cle]["plafond"]), avant + gain)
		if fiche["stats"][cle] > avant:
			gains.append("%s +%d" % [carac[cle]["nom"], fiche["stats"][cle] - avant])
	fiche["missions"] += 1
	fiche["tues"] += tues
	fiche["xp"] += 1 + tues
	var grade := grade_pour(fiche["xp"])
	if grade > fiche["grade"]:
		fiche["grade"] = grade
		fiche["stats"]["sang_froid"] = mini(int(carac["sang_froid"]["plafond"]), fiche["stats"]["sang_froid"] + 3)
		gains.append("promu " + nom_grade(fiche))
	return gains
