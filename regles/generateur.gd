## Assemble les cartes à partir des modules dessinés à la main (data/modules.json).
extends RefCounted

const Donnees := preload("res://regles/donnees.gd")
const Carte := preload("res://regles/carte.gd")

## caractère -> [sol (0 = sol du biome), objet]
const SIGNES := {
	".": [0, 0], ",": [4, 0], "_": [5, 0], "-": [6, 0], "~": [7, 0], "=": [9, 0],
	"#": [0, 1], "%": [0, 2], "f": [5, 3], "+": [5, 4], "c": [0, 6], "C": [0, 7], "T": [0, 8],
	"r": [0, 9], "w": [0, 10], "E": [0, 11], "L": [0, 12], "s": [0, 13], "N": [0, 14], "K": [0, 15],
	"V": [6, 16], "a": [0, 17], "Q": [6, 18], "O": [0, 19], "G": [0, 20],
	"x": [0, 0], "o": [0, 0], "S": [6, 0], "X": [0, 0], "t": [9, 0],
}
const DIMENSIONS := {"crash": [4, 4], "pose": [4, 4], "ville": [5, 4], "nid": [4, 5],
	"fosse1": [4, 5], "fosse2": [4, 4]}


## cfg : type, biome, nb_aliens, nb_civils, nb_soldats, base (défense).
## Renvoie {carte, transport, aliens, civils, sortie, tourelles, lampes}.
static func generer(cfg: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var plan := {}
	for essai in 30:
		plan = _base(cfg, rng) if cfg["type"] == "defense" else _assembler(cfg, rng)
		if _placer(plan, cfg, rng):
			break
	_incendies(plan, cfg["type"], rng)
	return plan


## Ville en flammes et épave fumante : quelques foyers loin du transport.
static func _incendies(plan: Dictionary, type: String, rng: RandomNumberGenerator) -> void:
	if not type in ["ville", "crash"]:
		return
	var carte: Dictionary = plan["carte"]
	var candidats: Array = []
	for y in carte["h"]:
		for x in carte["w"]:
			var p := Vector3i(x, y, 0)
			var o := Carte.objet(carte, p)
			var convient := false
			if type == "ville":
				convient = o != 0 and Carte.propriete(o).get("inflammable", false)
			elif o == 0 and Carte.sol(carte, p) != 0:
				for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					convient = convient or Carte.objet(carte, p + Vector3i(d.x, d.y, 0)) == Carte.Obj.EPAVE
			if not convient:
				continue
			var loin := true
			for depart: Vector3i in plan["transport"] + plan["aliens"] + plan["civils"]:
				loin = loin and Carte.distance(depart, p) > 3.0
			if loin:
				candidats.append(p)
	for i in mini(6 if type == "ville" else 4, candidats.size()):
		var p: Vector3i = candidats[rng.randi_range(0, candidats.size() - 1)]
		var k := Carte.index(carte, p)
		carte["feu"][k] = rng.randi_range(5, 10)
		carte["fumee"][k] = 2


static func _plan_vide(carte: Dictionary) -> Dictionary:
	return {"carte": carte, "transport": [], "aliens": [], "civils": [], "sortie": [],
		"tourelles": [], "lampes": [], "objectifs": []}


static func _assembler(cfg: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var type: String = cfg["type"]
	var biome: String = cfg["biome"]
	var modules: Dictionary = Donnees.lire("modules")["modules"]
	var taille: Array = DIMENSIONS[type]
	var gw: int = taille[0]
	var gh: int = taille[1]

	var choix := {} # emplacement -> [nom, rotation]
	choix[Vector2i(gw / 2, gh - 1)] = ["transport", 0]
	match type:
		"crash":
			choix[Vector2i(rng.randi_range(0, gw - 1), rng.randi_range(0, 1))] = ["epave", rng.randi_range(0, 3)]
		"pose":
			choix[Vector2i(rng.randi_range(0, gw - 1), rng.randi_range(0, 1))] = ["vaisseau", rng.randi_range(0, 3)]
		"nid":
			choix[Vector2i(rng.randi_range(0, gw - 1), 0)] = ["noyau", rng.randi_range(0, 3)]
		"fosse1":
			choix[Vector2i(rng.randi_range(1, gw - 2), 0)] = ["porte_fosse", 0]
		"fosse2":
			choix[Vector2i(rng.randi_range(1, gw - 2), 0)] = ["coeur", 0]

	var reserve: Array = []
	for nom: String in modules:
		if biome in modules[nom]["tags"]:
			reserve.append(nom)
	var sac: Array = []
	for gy in gh:
		for gx in gw:
			var pos := Vector2i(gx, gy)
			if choix.has(pos):
				continue
			if sac.is_empty():
				sac = reserve.duplicate()
			var i := rng.randi_range(0, sac.size() - 1)
			choix[pos] = [sac[i], rng.randi_range(0, 3)]
			sac.remove_at(i)

	var niveaux := 1
	for c: Array in choix.values():
		niveaux = maxi(niveaux, modules[c[0]]["etages"].size())
	var carte := Carte.creer(gw * 10, gh * 10, niveaux)
	var plan := _plan_vide(carte)
	var sol_biome: int = int(Donnees.lire("biomes")[biome]["sol"])
	for pos: Vector2i in choix:
		var etages: Array = modules[choix[pos][0]]["etages"]
		for z in etages.size():
			var lignes: Array = _tourner(etages[z], choix[pos][1])
			_tracer(plan, lignes, Vector3i(pos.x * 10, pos.y * 10, z), sol_biome if z == 0 else 5)
	return plan


static func _tourner(lignes: Array, quarts: int) -> Array:
	var resultat := lignes
	for q in quarts:
		var nouvelles: Array = []
		for y in 10:
			var ligne := ""
			for x in 10:
				ligne += resultat[9 - x][y]
			nouvelles.append(ligne)
		resultat = nouvelles
	return resultat


static func _tracer(plan: Dictionary, lignes: Array, origine: Vector3i, sol_defaut: int) -> void:
	var carte: Dictionary = plan["carte"]
	for y in lignes.size():
		var ligne: String = lignes[y]
		for x in ligne.length():
			var signe := ligne[x]
			if signe == " ":
				continue
			var p := origine + Vector3i(x, y, 0)
			var sol: int = SIGNES[signe][0]
			var objet: int = SIGNES[signe][1]
			if sol == 0:
				sol = _sol_interieur(lignes, x, y, sol_defaut)
			carte["sol"][Carte.index(carte, p)] = sol
			if objet != 0:
				Carte.poser(carte, p, objet)
			var lumiere: int = int(Carte.propriete(objet).get("lumiere", 0))
			if lumiere > 0:
				plan["lampes"].append({"p": p, "r": lumiere})
			if Carte.propriete(objet).get("objectif", false):
				plan["objectifs"].append(p)
			match signe:
				"x":
					plan["aliens"].append(p)
				"o":
					plan["civils"].append(p)
				"S":
					plan["transport"].append(p)
				"X":
					plan["sortie"].append(p)
				"t":
					plan["tourelles"].append(p)


## Un objet posé dans une pièce garde le plancher de la pièce.
static func _sol_interieur(lignes: Array, x: int, y: int, defaut: int) -> int:
	var compte := {"_": 0, "-": 0}
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var q := Vector2i(x, y) + d
		if q.y >= 0 and q.y < lignes.size() and q.x >= 0 and q.x < lignes[q.y].length():
			var s: String = lignes[q.y][q.x]
			if compte.has(s):
				compte[s] += 1
	if compte["_"] >= 2:
		return 5
	if compte["-"] >= 2:
		return 6
	return defaut


## Défense de base : la carte suit la disposition des salles (8×8 cases chacune).
static func _base(cfg: Dictionary, _rng: RandomNumberGenerator) -> Dictionary:
	var cases: Dictionary = cfg["base"]
	var salles: Dictionary = Donnees.lire("modules")["salles"]
	var carte := Carte.creer(56, 40, 1)
	var plan := _plan_vide(carte)
	for y in 40:
		for x in 56:
			var p := Vector3i(x, y, 0)
			carte["sol"][Carte.index(carte, p)] = 9
			var salle := Vector2i(x / 8, y / 8)
			if not cases.has(salle):
				Carte.poser(carte, p, Carte.Obj.MUR_FORT)
			elif x % 8 == 0 or x % 8 == 7 or y % 8 == 0 or y % 8 == 7:
				Carte.poser(carte, p, Carte.Obj.MUR)
	for salle: Vector2i in cases:
		var type: String = cases[salle]["type"]
		var origine := Vector3i(salle.x * 8 + 1, salle.y * 8 + 1, 0)
		_tracer(plan, salles[type], origine, 9)
		if type in ["puits", "quartiers", "radar"]:
			plan["lampes"].append({"p": origine + Vector3i(3, 3, 0), "r": 5})
		for voisine: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
			if not cases.has(salle + voisine):
				continue
			for i in [3, 4]:
				for j in [7, 8]:
					var q := Vector3i(salle.x * 8 + (j if voisine.x == 1 else i),
						salle.y * 8 + (i if voisine.x == 1 else j), 0)
					carte["obj"][Carte.index(carte, q)] = 0
					carte["pv"][Carte.index(carte, q)] = 0
	return plan


## Choisit les cases de départ et vérifie que tout est accessible.
static func _placer(plan: Dictionary, cfg: Dictionary, rng: RandomNumberGenerator) -> bool:
	var carte: Dictionary = plan["carte"]
	var defense: bool = cfg["type"] == "defense"
	var nb_soldats: int = cfg.get("nb_soldats", 10)
	var nb_aliens: int = cfg.get("nb_aliens", 4)

	var departs: Array = plan["transport"].filter(func(p: Vector3i) -> bool: return Carte.libre(carte, p))
	if defense:
		# Les soldats partent des quartiers, sinon de la salle la plus loin du puits.
		if departs.is_empty():
			departs = []
	if departs.is_empty() and not defense:
		return false
	var origine: Vector3i
	if defense:
		var entree: Vector3i = plan["aliens"][0]
		var atteintes := Carte.couts(carte, entree, 4000, {})
		var toutes: Array = atteintes.keys()
		toutes.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return atteintes[a][0] > atteintes[b][0])
		for p: Vector3i in toutes:
			if departs.size() >= nb_soldats:
				break
			if not p in departs and Carte.libre(carte, p) and Carte.objet(carte, p) == 0:
				departs.append(p)
		if departs.is_empty():
			return false
		origine = departs[0]
	else:
		origine = departs[0]

	var atteignables := Carte.couts(carte, origine, 6000, {})
	var centre := Vector3i.ZERO
	for p: Vector3i in departs:
		centre += p
	centre /= departs.size()

	var candidates: Array = plan["aliens"].filter(
		func(p: Vector3i) -> bool: return atteignables.has(p) and (defense or Carte.distance(p, centre) >= 14.0))
	_melanger(candidates, rng)
	var toutes_cases: Array = atteignables.keys()
	for seuil: float in [18.0, 10.0, 4.0]:
		if candidates.size() >= nb_aliens:
			break
		var libres: Array = toutes_cases.filter(func(p: Vector3i) -> bool:
			return Carte.distance(p, centre) >= seuil and not p in candidates and not p in departs)
		_melanger(libres, rng)
		candidates.append_array(libres.slice(0, nb_aliens - candidates.size()))
	if candidates.size() < nb_aliens:
		return false

	var nb_civils: int = cfg.get("nb_civils", 0)
	var civils: Array = plan["civils"].filter(func(p: Vector3i) -> bool:
		return atteignables.has(p) and not p in candidates)
	_melanger(civils, rng)
	if civils.size() < nb_civils:
		var autres: Array = toutes_cases.filter(func(p: Vector3i) -> bool:
			return Carte.distance(p, centre) >= 10.0 and not p in candidates and not p in civils)
		_melanger(autres, rng)
		civils.append_array(autres.slice(0, nb_civils - civils.size()))

	# L'objectif (noyau, cœur, sortie) doit être accessible.
	for o: Vector3i in plan["objectifs"]:
		var accessible := false
		for d: Vector2i in Carte.DIRS:
			accessible = accessible or atteignables.has(o + Vector3i(d.x, d.y, 0))
		if not accessible:
			return false
	for p: Vector3i in plan["sortie"]:
		if Carte.libre(carte, p) and not atteignables.has(p):
			return false

	plan["transport"] = departs
	plan["aliens"] = candidates.slice(0, nb_aliens)
	plan["civils"] = civils.slice(0, nb_civils)
	return true


static func _melanger(tableau: Array, rng: RandomNumberGenerator) -> void:
	for i in range(tableau.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: Variant = tableau[i]
		tableau[i] = tableau[j]
		tableau[j] = t
