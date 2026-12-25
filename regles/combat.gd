## Combat tactique au tour par tour. Aucune dépendance à l'affichage : chaque action
## modifie l'état `e` (sauvegardable) et ajoute des événements que la vue rejoue.
extends RefCounted

const Donnees := preload("res://regles/donnees.gd")
const Carte := preload("res://regles/carte.gd")
const Formules := preload("res://regles/formules.gd")
const Generateur := preload("res://regles/generateur.gd")
const IA := preload("res://regles/ia.gd")

const SOLDAT := 0
const ALIEN := 1
const CIVIL := 2

const VUE := 18
const VUE_NUIT := 10
const COUT_ACCROUPIR := 4
const COUT_PORTE := 4
const COUT_RAMASSER := 6
const COUT_RECHARGER := 15
const COUT_SOIGNER := 20

var e: Dictionary = {}
var rng := RandomNumberGenerator.new()
var evenements: Array = []


# --- Création et sauvegarde ----------------------------------------------------

## cfg : type, biome, nuit, graine, soldats (fiches), aliens (espèces), nb_civils,
## pv_aliens (difficulté), base (défense), etape.
func creer(cfg: Dictionary) -> void:
	rng.seed = cfg.get("graine", 1)
	var soldats_: Array = cfg["soldats"]
	var aliens_: Array = cfg["aliens"]
	var parametres := cfg.duplicate()
	parametres["nb_soldats"] = soldats_.size()
	parametres["nb_aliens"] = aliens_.size()
	var plan := Generateur.generer(parametres, rng)
	e = {
		"carte": plan["carte"], "type": cfg["type"], "biome": cfg["biome"],
		"nuit": cfg.get("nuit", false), "tour": 1, "camp": SOLDAT, "unites": [],
		"lampes": plan["lampes"], "lumieres": [], "objets_sol": [],
		"transport": plan["transport"], "sortie": plan["sortie"], "objectifs": plan["objectifs"],
		"vus": {}, "faux": [], "fini": false, "resultat": "", "civils_total": 0,
		"tues": {}, "captures": [], "pv_aliens": cfg.get("pv_aliens", 1.0), "rng": 0,
		"especes": aliens_.duplicate(), "degats_aliens": cfg.get("degats_aliens", 1.0),
	}
	var departs: Array = plan["transport"]
	for i in mini(soldats_.size(), departs.size()):
		_ajouter_soldat(soldats_[i], departs[i])
	var positions: Array = plan["aliens"]
	for i in mini(aliens_.size(), positions.size()):
		_ajouter_alien(aliens_[i], positions[i])
	for p: Vector3i in plan["civils"]:
		var civil := _unite(CIVIL, p, 4)
		civil.merge({"nom": "Civil", "pv": 20, "pv_max": 20, "pa_max": 40, "pa": 40,
			"visage": rng.randi() % 100000}, true)
		e["civils_total"] += 1
	for p: Vector3i in plan["tourelles"]:
		_ajouter_tourelle(p)
	_orienter_au_depart()
	maj_vision()


func charger(etat: Dictionary) -> void:
	e = etat
	rng.state = e["rng"]


func etat_a_sauver() -> Dictionary:
	e["rng"] = rng.state
	return e


func prendre_evenements() -> Array:
	var resultat := evenements
	evenements = []
	return resultat


func _evt(t: String, donnees: Dictionary = {}) -> void:
	donnees["t"] = t
	evenements.append(donnees)


func _unite(camp: int, p: Vector3i, direction: int) -> Dictionary:
	var u := {
		"id": e["unites"].size(), "camp": camp, "p": p, "dir": direction, "accroupi": false,
		"pa": 0, "pa_max": 60, "pv": 30, "pv_max": 30, "precision": 50, "reflexes": 40,
		"sang_froid": 50, "force": 30, "moral": 100, "arme": "", "munitions": 0,
		"armure": "treillis", "objets": [], "paralysie": 0, "saigne": false, "a_terre": false,
		"agonie": 0, "mort": false, "capture": false, "evacue": false, "porteur": -1,
		"porte": -1, "nom": "", "espece": "", "marque": 0, "connu": {}, "alerte": null,
		"etat_ia": "patrouille", "usage": {}, "soldat": -1, "visage": 0, "grade": 0,
		"tourelle": false, "panique": "", "tues": 0,
	}
	e["unites"].append(u)
	return u


func _ajouter_soldat(fiche: Dictionary, p: Vector3i) -> void:
	var u := _unite(SOLDAT, p, 0)
	var stats: Dictionary = fiche["stats"]
	u["soldat"] = fiche["id"]
	u["nom"] = fiche["nom"]
	u["visage"] = fiche.get("visage", 0)
	u["grade"] = fiche.get("grade", 0)
	u["pa_max"] = int(stats["pa"])
	u["pa"] = u["pa_max"]
	u["pv_max"] = int(stats["pv"])
	u["pv"] = int(fiche.get("pv_actuel", stats["pv"]))
	for cle: String in ["precision", "reflexes", "sang_froid", "force"]:
		u[cle] = int(stats[cle])
	u["arme"] = fiche["arme"]
	u["armure"] = fiche["armure"]
	u["munitions"] = int(fiche.get("munitions", arme_de(u)["chargeur"]))
	var objets_: Array = fiche.get("objets", [])
	for i in objets_.size():
		var charges: int = int(Donnees.lire("equipement")[objets_[i]]["charges"])
		# Ceinture et jambes d'abord ; au-delà de 4 objets, c'est le sac.
		u["objets"].append({"id": objets_[i], "charges": charges, "sac": i >= 4})


func _ajouter_alien(espece: String, p: Vector3i) -> void:
	var d: Dictionary = Donnees.lire("aliens")[espece]
	var u := _unite(ALIEN, p, 4)
	u["espece"] = espece
	u["nom"] = d["nom"]
	u["pv_max"] = maxi(1, roundi(d["pv"] * e["pv_aliens"]))
	u["pv"] = u["pv_max"]
	u["pa_max"] = int(d["pa"])
	u["pa"] = u["pa_max"]
	for cle: String in ["precision", "reflexes", "sang_froid"]:
		u[cle] = int(d[cle])


func _ajouter_tourelle(p: Vector3i) -> void:
	var u := _unite(SOLDAT, p, 0)
	u.merge({"nom": "Tourelle", "tourelle": true, "pa_max": 70, "pa": 70, "pv": 90, "pv_max": 90,
		"precision": 55, "reflexes": 55, "sang_froid": 100, "arme": "mitrailleuse",
		"munitions": 999}, true)


func _orienter_au_depart() -> void:
	var centre := Vector3i.ZERO
	var n := 0
	for u: Dictionary in e["unites"]:
		if u["camp"] == ALIEN:
			centre += u["p"]
			n += 1
	if n == 0:
		return
	centre /= n
	for u: Dictionary in e["unites"]:
		if u["camp"] == SOLDAT:
			u["dir"] = Carte.dir_vers(u["p"], centre)
		elif u["camp"] == ALIEN and not e["transport"].is_empty():
			u["dir"] = Carte.dir_vers(u["p"], e["transport"][0])


# --- Consultation ---------------------------------------------------------------

func unite(id: int) -> Dictionary:
	return e["unites"][id]


func present(u: Dictionary) -> bool:
	return not u["mort"] and not u["capture"] and not u["evacue"]


func actif(u: Dictionary) -> bool:
	return present(u) and not u["a_terre"] and u["porteur"] < 0


func unites_de(camp: int, seulement_actifs: bool = true) -> Array:
	var resultat: Array = []
	for u: Dictionary in e["unites"]:
		if u["camp"] == camp and (actif(u) if seulement_actifs else present(u)):
			resultat.append(u)
	return resultat


func unite_en(p: Vector3i) -> Dictionary:
	var trouve := {}
	for u: Dictionary in e["unites"]:
		if u["p"] == p and present(u) and u["porteur"] < 0:
			if not u["a_terre"]:
				return u
			trouve = u
	return trouve


## Cases bloquées par une unité (les soldats à terre n'arrêtent personne).
func occupees(sauf: int = -1) -> Dictionary:
	var resultat := {}
	for u: Dictionary in e["unites"]:
		if u["id"] != sauf and actif(u):
			resultat[u["p"]] = true
	return resultat


func arme_de(u: Dictionary) -> Dictionary:
	if u["camp"] == ALIEN:
		return Donnees.lire("aliens")[u["espece"]]["arme"]
	if u["camp"] == CIVIL:
		return {"nom": "", "degats": 0, "coef": 0.0, "portee": 0, "modes": [], "chargeur": 0}
	return Donnees.lire("armes")["armes"][u["arme"]]


func melee(u: Dictionary) -> bool:
	return arme_de(u).get("melee", false)


func modes_de(u: Dictionary) -> Array:
	return arme_de(u)["modes"]


func cout_tir(u: Dictionary, mode: String) -> int:
	if mode == "melee":
		# Deux coups au plus sur place, un seul après une charge.
		return Formules.cout_pa(u["pa_max"], 0.45)
	return Formules.cout_pa(u["pa_max"], Donnees.lire("armes")["modes"][mode]["pa"])


func eclaire(p: Vector3i) -> bool:
	for groupe: String in ["lampes", "lumieres"]:
		for l: Dictionary in e[groupe]:
			if Carte.distance(p, l["p"]) <= l["r"]:
				return true
	var carte: Dictionary = e["carte"]
	for y in range(p.y - 2, p.y + 3):
		for x in range(p.x - 2, p.x + 3):
			var q := Vector3i(x, y, p.z)
			if Carte.dans(carte, q) and carte["feu"][Carte.index(carte, q)] > 0:
				return true
	return false


func _oeil(u: Dictionary) -> float:
	return 0.35 if u["accroupi"] else 0.75


func portee_vue(u: Dictionary, p: Vector3i) -> float:
	if e["nuit"] and not eclaire(p):
		return float(VUE_NUIT) if u["camp"] != ALIEN else 14.0
	return float(VUE)


func voit(u: Dictionary, p: Vector3i) -> bool:
	if Carte.distance(u["p"], p) > portee_vue(u, p):
		return false
	if not u["tourelle"] and not Carte.dans_arc(u["dir"], u["p"], p, 100.0):
		return false
	return Carte.ligne_de_vue(e["carte"], u["p"], p, _oeil(u))


func peut_viser(u: Dictionary, p: Vector3i) -> bool:
	if melee(u):
		return Carte.adjacent(u["p"], p)
	return Carte.distance(u["p"], p) <= arme_de(u)["portee"] * 2.0 \
		and Carte.ligne_de_vue(e["carte"], u["p"], p, _oeil(u))


## Détail de la chance de toucher la case `p` : {chance, mods}.
func calcul_tir(u: Dictionary, p: Vector3i, mode: String) -> Dictionary:
	var cible := unite_en(p)
	var arme := arme_de(u)
	var distance := Carte.distance(u["p"], p)
	var situation := {
		"accroupi": u["accroupi"],
		"hauteur": u["p"].z > p.z,
		"couvert": 0,
		"obscurite": e["nuit"] and distance > 5.0 and not eclaire(p),
		"blesse": u["pv"] < u["pv_max"],
		"cases_au_dela": maxi(0, int(distance - arme["portee"])),
		"immobile": cible.is_empty(),
	}
	if not cible.is_empty():
		situation["couvert"] = Carte.couvert_contre(e["carte"], p, u["p"])
	var coef_mode := 1.0
	if mode == "melee":
		situation = {"blesse": u["pv"] < u["pv_max"]}
	else:
		coef_mode = Donnees.lire("armes")["modes"][mode]["coef"]
	var mods := Formules.modificateurs(situation)
	var precision: float = u["precision"] + (10.0 if mode == "melee" else 0.0)
	return {"chance": Formules.chance_toucher(precision, arme["coef"], coef_mode, Formules.somme(mods)),
		"mods": mods}


func chance(u: Dictionary, p: Vector3i, mode: String) -> int:
	return calcul_tir(u, p, mode)["chance"]


## Cases atteignables avec les PA restants : {case: [coût, précédente]}.
func deplacements(u: Dictionary) -> Dictionary:
	var budget: int = u["pa"]
	return Carte.couts(e["carte"], u["p"], budget, occupees(u["id"]))


# --- Vision et bruit -------------------------------------------------------------

func maj_vision() -> void:
	var vus := {}
	var soldats_ := unites_de(SOLDAT)
	for a: Dictionary in unites_de(ALIEN):
		for s: Dictionary in soldats_:
			if voit(s, a["p"]):
				vus[a["id"]] = true
				break
	for id: int in vus:
		if not e["vus"].has(id):
			_evt("repere", {"id": id, "p": unite(id)["p"]})
	e["vus"] = vus
	e["faux"] = e["faux"].filter(func(f: Dictionary) -> bool:
		for s: Dictionary in soldats_:
			if voit(s, f["p"]):
				return false
		return true)


func _vu_par_soldats(p: Vector3i) -> bool:
	for s: Dictionary in unites_de(SOLDAT):
		if voit(s, p):
			return true
	return false


## Un bruit renseigne ceux du camp adverse qui sont assez près.
func bruit(p: Vector3i, rayon: float, camp: int) -> void:
	if camp == SOLDAT:
		for a: Dictionary in unites_de(ALIEN):
			if Carte.distance(a["p"], p) <= rayon:
				a["alerte"] = p
	elif camp == ALIEN:
		for s: Dictionary in unites_de(SOLDAT):
			if Carte.distance(s["p"], p) <= rayon:
				_evt("bruit", {"p": p, "de": s["id"]})
				return


# --- Actions ------------------------------------------------------------------

func _peut_agir(u: Dictionary) -> bool:
	return not e["fini"] and actif(u) and u["camp"] == e["camp"]


func _payer(u: Dictionary, cout: int) -> bool:
	if u["pa"] < cout:
		return false
	u["pa"] -= cout
	return true


func _fin_action() -> void:
	maj_vision()
	_verifier_fin()


## Avance vers `destination` aussi loin que les PA le permettent.
func deplacer(id: int, destination: Vector3i) -> bool:
	var u := unite(id)
	if not _peut_agir(u) or u["tourelle"]:
		return false
	var occ := occupees(id)
	var couts_ := Carte.couts(e["carte"], u["p"], 3000, occ)
	var chemin := Carte.chemin(couts_, destination)
	if chemin.is_empty():
		return false
	var bouge := false
	var connus: int = e["vus"].size()
	for etape: Vector3i in chemin:
		var cout: int = couts_[etape][0] - couts_[u["p"]][0]
		# Une unité a pu bouger depuis le calcul (réaction, mort).
		if occupees(id).has(etape) or u["pa"] < cout:
			break
		u["pa"] -= cout
		if Carte.objet(e["carte"], etape) == Carte.Obj.PORTE:
			_ouvrir_porte(etape)
		var de: Vector3i = u["p"]
		if etape.x != de.x or etape.y != de.y:
			u["dir"] = Carte.dir_vers(de, etape)
		u["p"] = etape
		bouge = true
		if u["porte"] >= 0:
			unite(u["porte"])["p"] = etape
		_evt("pas", {"id": id, "de": de, "vers": etape, "accroupi": u["accroupi"],
			"vu": u["camp"] != ALIEN or _vu_par_soldats(de) or _vu_par_soldats(etape)})
		u["usage"]["pa"] = u["usage"].get("pa", 0) + cout
		bruit(etape, 2.0 if u["accroupi"] else 6.0, u["camp"])
		_reactions(u)
		if not actif(u) or e["fini"]:
			break
		if u["camp"] == SOLDAT:
			maj_vision()
			if e["vus"].size() > connus:
				# Nouvel ennemi en vue : le joueur reprend la main.
				break
	_fin_action()
	return bouge


func pivoter(id: int, direction: int) -> bool:
	var u := unite(id)
	if not _peut_agir(u) or u["tourelle"]:
		return false
	var ecart := absi(wrapi(direction - u["dir"], -4, 4))
	if ecart == 0 or not _payer(u, ecart):
		return false
	u["dir"] = wrapi(direction, 0, 8)
	_evt("pivot", {"id": id})
	_reactions(u)
	_fin_action()
	return true


func accroupir(id: int) -> bool:
	var u := unite(id)
	if not _peut_agir(u) or u["tourelle"] or not _payer(u, COUT_ACCROUPIR):
		return false
	u["accroupi"] = not u["accroupi"]
	_evt("accroupi", {"id": id})
	_fin_action()
	return true


## Ouvre ou ferme la porte adjacente `p`.
func porte(id: int, p: Vector3i) -> bool:
	var u := unite(id)
	var o := Carte.objet(e["carte"], p)
	if not _peut_agir(u) or not Carte.adjacent(u["p"], p) or not unite_en(p).is_empty():
		return false
	if o != Carte.Obj.PORTE and o != Carte.Obj.PORTE_OUVERTE:
		return false
	if not _payer(u, COUT_PORTE):
		return false
	u["dir"] = Carte.dir_vers(u["p"], p)
	if o == Carte.Obj.PORTE:
		_ouvrir_porte(p)
	else:
		Carte.poser(e["carte"], p, Carte.Obj.PORTE)
		_evt("case", {"p": p})
	_reactions(u)
	_fin_action()
	return true


func _ouvrir_porte(p: Vector3i) -> void:
	e["carte"]["obj"][Carte.index(e["carte"], p)] = Carte.Obj.PORTE_OUVERTE
	_evt("porte", {"p": p})


func recharger(id: int) -> bool:
	var u := unite(id)
	if not _peut_agir(u) or u["camp"] != SOLDAT:
		return false
	var chargeur: int = arme_de(u)["chargeur"]
	if u["munitions"] >= chargeur or not _payer(u, COUT_RECHARGER):
		return false
	u["munitions"] = chargeur
	_evt("recharge", {"id": id})
	_reactions(u)
	_fin_action()
	return true


## Tir (ou coup au corps à corps) sur la case `p`.
func tirer(id: int, p: Vector3i, mode: String) -> bool:
	var u := unite(id)
	if not _peut_agir(u) or not mode in modes_de(u):
		return false
	if not _attaquer(u, p, mode):
		return false
	_reactions(u)
	_fin_action()
	return true


func _attaquer(u: Dictionary, p: Vector3i, mode: String) -> bool:
	if p == u["p"] or not peut_viser(u, p):
		return false
	if u["camp"] == SOLDAT and not u["tourelle"] and u["munitions"] <= 0:
		return false
	if not _payer(u, cout_tir(u, mode)):
		return false
	if not u["tourelle"] and (p.x != u["p"].x or p.y != u["p"].y):
		u["dir"] = Carte.dir_vers(u["p"], p)
	var arme := arme_de(u)
	var tirs := 1
	if mode != "melee":
		tirs = int(Donnees.lire("armes")["modes"][mode]["tirs"])
	var puissance: float = arme["degats"]
	if u["camp"] == ALIEN:
		puissance *= e.get("degats_aliens", 1.0)
	for i in tirs:
		if u["camp"] == SOLDAT and not u["tourelle"]:
			if u["munitions"] <= 0:
				break
			u["munitions"] -= 1
		var chance_ := chance(u, p, mode)
		var touche := rng.randi_range(1, 100) <= chance_
		var cible := unite_en(p)
		_evt("tir", {"id": u["id"], "de": u["p"], "vers": p, "touche": touche, "mode": mode,
			"son": arme.get("son", "tir"), "cible": cible.get("id", -1)})
		if arme.has("zone"):
			var impact := p if touche else _devier(p, 2)
			_exploser(impact, arme["zone"], puissance, u)
		elif touche:
			u["usage"]["precision"] = u["usage"].get("precision", 0) + 1
			if not cible.is_empty():
				_blesser(cible, puissance * rng.randf_range(0.75, 1.25), u["p"], u, false,
					arme.get("perce", false))
			else:
				_endommager(p, puissance * rng.randf_range(0.75, 1.25), u)
		elif mode != "melee" and not cible.is_empty():
			_tir_perdu(u, p, puissance)
	bruit(u["p"], 4.0 if mode == "melee" else 18.0, u["camp"])
	return true


## Un tir raté peut entamer l'abri de la cible.
func _tir_perdu(u: Dictionary, p: Vector3i, degats_: float) -> void:
	var d: Vector3i = u["p"] - p
	for voisine: Vector3i in [p + Vector3i(signi(d.x), 0, 0), p + Vector3i(0, signi(d.y), 0)]:
		if voisine != p and voisine != u["p"] and Carte.objet(e["carte"], voisine) != 0 \
				and rng.randf() < 0.4:
			_endommager(voisine, degats_ * rng.randf_range(0.5, 1.0), u)
			return


func _devier(p: Vector3i, ampleur: int) -> Vector3i:
	var q := p + Vector3i(rng.randi_range(-ampleur, ampleur), rng.randi_range(-ampleur, ampleur), 0)
	return q if Carte.dans(e["carte"], q) else p


# --- Dégâts ------------------------------------------------------------------

func armure_face(u: Dictionary, depuis: Vector3i) -> int:
	var v := Vector2(depuis.x - u["p"].x, depuis.y - u["p"].y)
	var face := Formules.face(Vector2(Carte.DIRS[u["dir"]]), v)
	if u["camp"] == ALIEN:
		var d: Dictionary = Donnees.lire("aliens")[u["espece"]]
		if face == "cotes":
			return int((d["avant"] + d["arriere"]) / 2.0)
		return int(d[face])
	if u["tourelle"]:
		return 10
	if u["camp"] == CIVIL:
		return 0
	return int(Donnees.lire("armures")[u["armure"]][face])


func _blesser(cible: Dictionary, brut: float, depuis: Vector3i, auteur: Dictionary,
		explosion: bool = false, ignore_armure: bool = false) -> void:
	if not present(cible):
		return
	if explosion and cible["camp"] == ALIEN:
		brut *= float(Donnees.lire("aliens")[cible["espece"]].get("faiblesse_explosion", 1.0))
	var armure := 0 if ignore_armure else armure_face(cible, depuis)
	var degats_ := Formules.degats(brut, 1.0, armure)
	cible["pv"] -= degats_
	_evt("degats", {"id": cible["id"], "n": degats_, "p": cible["p"]})
	if degats_ <= 0:
		return
	cible["usage"]["pv"] = cible["usage"].get("pv", 0) + degats_
	if cible["camp"] == SOLDAT and not cible["tourelle"] and degats_ * 3 >= cible["pv_max"]:
		cible["saigne"] = true
	if cible["pv"] <= 0:
		var peut_survivre: bool = cible["camp"] == SOLDAT and not cible["tourelle"] \
			and cible["pv"] > -12 and not cible["a_terre"]
		if peut_survivre:
			_mettre_a_terre(cible)
		else:
			_tuer(cible, auteur)


func _mettre_a_terre(u: Dictionary) -> void:
	u["a_terre"] = true
	u["pv"] = 0
	u["pa"] = 0
	u["agonie"] = Formules.AGONIE_TOURS
	_evt("a_terre", {"id": u["id"]})
	_moral_perte(u["camp"], 5)


func _tuer(u: Dictionary, auteur: Dictionary) -> void:
	u["mort"] = true
	u["pa"] = 0
	_evt("mort", {"id": u["id"]})
	if u["porte"] >= 0:
		_lacher(u)
	if u["camp"] == ALIEN:
		e["tues"][u["espece"]] = e["tues"].get(u["espece"], 0) + 1
		e["vus"].erase(u["id"])
	if not auteur.is_empty() and auteur["camp"] != u["camp"]:
		auteur["tues"] += 1
		auteur["usage"]["tues"] = auteur["usage"].get("tues", 0) + 1
	if u["camp"] == SOLDAT and not u["tourelle"]:
		for o: Dictionary in u["objets"]:
			if o["charges"] > 0:
				e["objets_sol"].append({"p": u["p"], "id": o["id"], "charges": o["charges"]})
		u["objets"] = []
	if not u["tourelle"]:
		_moral_perte(u["camp"], 10)


func _moral_perte(camp: int, points: int) -> void:
	for u: Dictionary in unites_de(camp):
		if not u["tourelle"]:
			u["moral"] = maxi(0, u["moral"] - points)


func _lacher(porteur_: Dictionary) -> void:
	var porte_ := unite(porteur_["porte"])
	porte_["porteur"] = -1
	porte_["p"] = porteur_["p"]
	porteur_["porte"] = -1
	_evt("lache", {"id": porte_["id"]})


## Dégâts au décor. Les murs renforcés résistent à tout sauf à la brèche.
func _endommager(p: Vector3i, degats_: float, auteur: Dictionary) -> void:
	var carte: Dictionary = e["carte"]
	var o := Carte.objet(carte, p)
	if o == 0 or not Carte.propriete(o)["destructible"]:
		return
	var k := Carte.index(carte, p)
	carte["pv"][k] -= roundi(degats_)
	if carte["pv"][k] > 0:
		return
	_detruire(p, auteur)


func _detruire(p: Vector3i, auteur: Dictionary) -> void:
	var carte: Dictionary = e["carte"]
	var o := Carte.objet(carte, p)
	if o == 0:
		return
	var proprietes := Carte.propriete(o)
	var reste := 0
	# Un mur abattu laisse parfois un muret de gravats.
	if o in [Carte.Obj.MUR, Carte.Obj.GROS, Carte.Obj.GLACE, Carte.Obj.COQUE] and rng.randf() < 0.3:
		reste = Carte.Obj.EPAVE
	Carte.poser(carte, p, reste)
	_noter_ruine(p, o)
	_evt("case", {"p": p, "detruit": o})
	e["lampes"] = e["lampes"].filter(func(l: Dictionary) -> bool: return l["p"] != p)
	if proprietes.get("explosif", false):
		_exploser(p, 2, 40.0, auteur)
	if proprietes.get("objectif", false):
		e["objectifs"].erase(p)
		_evt("objectif", {"p": p})


## Garde la nature de ce qui a été détruit : l'affichage y pose les gravats, même après une reprise.
func _noter_ruine(p: Vector3i, o: int) -> void:
	var carte: Dictionary = e["carte"]
	if not carte.has("ruines"):
		carte["ruines"] = {}
	carte["ruines"][Carte.index(carte, p)] = o


func _exploser(centre: Vector3i, rayon: int, degats_: float, auteur: Dictionary) -> void:
	var carte: Dictionary = e["carte"]
	_evt("explosion", {"p": centre, "r": rayon})
	for u: Dictionary in e["unites"]:
		if not present(u) or u["porteur"] >= 0 or u["p"].z != centre.z:
			continue
		var d := Carte.distance(u["p"], centre)
		if d <= rayon + 0.5:
			var attenuation := 1.0 - 0.35 * d / maxf(1.0, rayon)
			_blesser(u, degats_ * attenuation * rng.randf_range(0.75, 1.25), centre, auteur, true)
	for y in range(centre.y - rayon, centre.y + rayon + 1):
		for x in range(centre.x - rayon, centre.x + rayon + 1):
			var p := Vector3i(x, y, centre.z)
			if not Carte.dans(carte, p) or Carte.distance(p, centre) > rayon + 0.5:
				continue
			var inflammable: bool = Carte.objet(carte, p) != 0 \
				and Carte.propriete(Carte.objet(carte, p)).get("inflammable", false)
			_endommager(p, degats_ * rng.randf_range(0.75, 1.25), auteur)
			if (inflammable or Carte.sol(carte, p) == 5) and rng.randf() < 0.3:
				_allumer(p, 3)
	bruit(centre, 24.0, auteur.get("camp", SOLDAT))


func _allumer(p: Vector3i, duree: int) -> void:
	var carte: Dictionary = e["carte"]
	if Carte.sol(carte, p) == 0:
		return
	var k := Carte.index(carte, p)
	carte["feu"][k] = maxi(carte["feu"][k], duree)
	_evt("feu", {"p": p})


# --- Réaction, corps à corps, capture ------------------------------------------

## Tirs de réaction contre celui qui vient d'agir.
func _reactions(acteur: Dictionary) -> void:
	if acteur["camp"] == CIVIL or acteur["camp"] != e["camp"]:
		return
	for r: Dictionary in unites_de(ALIEN if acteur["camp"] == SOLDAT else SOLDAT):
		if not actif(acteur) or e["fini"]:
			return
		if r["panique"] != "" or r["porte"] >= 0:
			continue
		var mode := "melee" if melee(r) else "juge"
		if not mode in modes_de(r) or r["pa"] < cout_tir(r, mode):
			continue
		if r["camp"] == SOLDAT and not r["tourelle"] and r["munitions"] <= 0:
			continue
		if arme_de(r).has("zone"):
			continue
		if not Formules.valeur_reaction(r["reflexes"], r["pa"], r["pa_max"]) \
				> Formules.valeur_reaction(acteur["reflexes"], acteur["pa"], acteur["pa_max"]):
			continue
		if not voit(r, acteur["p"]) or not peut_viser(r, acteur["p"]):
			continue
		_evt("reaction", {"id": r["id"]})
		r["usage"]["reflexes"] = r["usage"].get("reflexes", 0) + 1
		_attaquer(r, acteur["p"], mode)


## Matraque paralysante : la cible tombe quand le total atteint ses PV restants.
func _matraquer(u: Dictionary, cible: Dictionary) -> void:
	var def: Dictionary = Donnees.lire("equipement")["matraque"]
	var touche := rng.randi_range(1, 100) <= clampi(u["precision"] + 25, 5, 95)
	_evt("matraque", {"id": u["id"], "cible": cible["id"], "touche": touche})
	if not touche:
		return
	u["usage"]["precision"] = u["usage"].get("precision", 0) + 1
	cible["paralysie"] += int(def["paralysie"])
	_blesser(cible, def["degats"], u["p"], u, false, true)
	if present(cible) and cible["paralysie"] >= cible["pv"]:
		cible["capture"] = true
		cible["pa"] = 0
		if cible["porte"] >= 0:
			_lacher(cible)
		e["captures"].append(cible["espece"])
		e["vus"].erase(cible["id"])
		_evt("capture", {"id": cible["id"]})
		_moral_perte(ALIEN, 5)


# --- Objets ---------------------------------------------------------------------

func cout_objet(u: Dictionary, k: int) -> int:
	var o: Dictionary = u["objets"][k]
	var def: Dictionary = Donnees.lire("equipement")[o["id"]]
	var cout := COUT_SOIGNER if o["id"] == "trousse" else Formules.cout_pa(u["pa_max"], def.get("pa", 0.25))
	return cout + (4 if o["sac"] else 0)


func portee_lancer(u: Dictionary) -> float:
	return 6.0 + u["force"] / 8.0


## Utilise l'objet n°`k` de l'unité sur la case `p`.
func utiliser(id: int, k: int, p: Vector3i) -> bool:
	var u := unite(id)
	if not _peut_agir(u) or k < 0 or k >= u["objets"].size():
		return false
	var o: Dictionary = u["objets"][k]
	if o["charges"] <= 0 or not Carte.dans(e["carte"], p):
		return false
	var nom: String = o["id"]
	var def: Dictionary = Donnees.lire("equipement")[nom]
	var cible := unite_en(p)
	match nom:
		"grenade", "fumigene", "fusee":
			if Carte.distance(u["p"], p) > portee_lancer(u) or Carte.sol(e["carte"], p) == 0:
				return false
		"trousse":
			if cible.is_empty() or cible["camp"] != SOLDAT or cible["tourelle"] \
					or (cible != u and not Carte.adjacent(u["p"], p) and p != u["p"]):
				return false
			if cible["pv"] >= cible["pv_max"] and not cible["saigne"] and not cible["a_terre"]:
				return false
		"matraque":
			if cible.is_empty() or cible["camp"] != ALIEN or not Carte.adjacent(u["p"], p):
				return false
		"breche":
			if not Carte.adjacent(u["p"], p) or Carte.objet(e["carte"], p) == 0:
				return false
	if not _payer(u, cout_objet(u, k)):
		return false
	if def["charges"] < 99:
		o["charges"] -= 1
	if p != u["p"]:
		u["dir"] = Carte.dir_vers(u["p"], p)
	_evt("objet", {"id": id, "objet": nom, "p": p})
	match nom:
		"grenade":
			var impact := p
			if rng.randi_range(1, 100) > clampi(u["precision"] + 30, 5, 95):
				impact = _devier(p, 1)
			_exploser(impact, def["rayon"], def["degats"], u)
		"fumigene":
			_enfumer(p, def["rayon"], def["duree"])
		"fusee":
			e["lumieres"].append({"p": p, "r": def["rayon"], "t": def["duree"]})
			e["faux"] = e["faux"].filter(func(f: Dictionary) -> bool:
				return Carte.distance(f["p"], p) > def["rayon"])
			_evt("fusee", {"p": p})
		"trousse":
			cible["saigne"] = false
			if cible["a_terre"]:
				cible["a_terre"] = false
				cible["agonie"] = 0
				cible["pv"] = 8
				_evt("releve", {"id": cible["id"]})
			else:
				cible["pv"] = mini(cible["pv_max"], cible["pv"] + int(def["soin"]))
		"matraque":
			_matraquer(u, cible)
		"breche":
			_breche(p, u)
		"detecteur":
			var signaux: Array = []
			for a: Dictionary in unites_de(ALIEN):
				if Carte.distance(a["p"], u["p"]) <= def["rayon"]:
					signaux.append(a["p"])
			_evt("detection", {"cases": signaux, "p": u["p"]})
	if o["charges"] <= 0:
		u["objets"].remove_at(k)
	_reactions(u)
	_fin_action()
	return true


func _breche(p: Vector3i, u: Dictionary) -> void:
	var o := Carte.objet(e["carte"], p)
	if Carte.propriete(o).get("objectif", false):
		_endommager(p, 150.0, u)
		return
	_evt("explosion", {"p": p, "r": 1})
	_detruire(p, u)
	Carte.poser(e["carte"], p, 0)
	_evt("case", {"p": p, "detruit": o})
	var cible := unite_en(p)
	if not cible.is_empty():
		_blesser(cible, 60.0, u["p"], u, true)
	bruit(p, 24.0, u["camp"])


func _enfumer(centre: Vector3i, rayon: int, duree: int) -> void:
	var carte: Dictionary = e["carte"]
	for y in range(centre.y - rayon, centre.y + rayon + 1):
		for x in range(centre.x - rayon, centre.x + rayon + 1):
			var p := Vector3i(x, y, centre.z)
			if Carte.dans(carte, p) and Carte.distance(p, centre) <= rayon + 0.3:
				var k := Carte.index(carte, p)
				carte["fumee"][k] = maxi(carte["fumee"][k], duree)
	_evt("fumee", {"p": centre, "r": rayon})


## Ramasse le premier objet au sol sur la case de l'unité ou à côté.
func ramasser(id: int) -> bool:
	var u := unite(id)
	if not _peut_agir(u) or u["camp"] != SOLDAT or u["tourelle"] or u["objets"].size() >= 8:
		return false
	for i in e["objets_sol"].size():
		var o: Dictionary = e["objets_sol"][i]
		if o["p"] == u["p"] or Carte.adjacent(o["p"], u["p"]):
			if not _payer(u, COUT_RAMASSER):
				return false
			u["objets"].append({"id": o["id"], "charges": o["charges"], "sac": u["objets"].size() >= 4})
			e["objets_sol"].remove_at(i)
			_evt("ramasse", {"id": id})
			_reactions(u)
			_fin_action()
			return true
	return false


# --- Évacuation et fin ----------------------------------------------------------

func peut_evacuer() -> bool:
	if e["fini"] or e["type"] == "defense" or e["camp"] != SOLDAT:
		return false
	for s: Dictionary in unites_de(SOLDAT, false):
		if not s["tourelle"] and s["p"] in e["transport"]:
			return true
	return false


## Décollage : tout soldat hors du transport est perdu.
func evacuer() -> bool:
	if not peut_evacuer():
		return false
	for s: Dictionary in unites_de(SOLDAT, false):
		if s["p"] in e["transport"]:
			s["evacue"] = true
		else:
			s["mort"] = true
	for c: Dictionary in unites_de(CIVIL, false):
		if c["p"] in e["transport"]:
			c["evacue"] = true
	_terminer("evacuation")
	return true


func _terminer(resultat: String) -> void:
	e["fini"] = true
	e["resultat"] = resultat
	_evt("fin", {"resultat": resultat})


func _verifier_fin() -> void:
	if e["fini"]:
		return
	var valides := 0
	for s: Dictionary in unites_de(SOLDAT):
		if not s["tourelle"]:
			valides += 1
	if valides == 0:
		_terminer("defaite")
		return
	var aliens_ := unites_de(ALIEN)
	match e["type"]:
		"nid", "fosse2":
			if e["objectifs"].is_empty():
				_terminer("victoire")
		"fosse1":
			var tous_a_la_porte := true
			for s: Dictionary in unites_de(SOLDAT):
				tous_a_la_porte = tous_a_la_porte and s["p"] in e["sortie"]
			if tous_a_la_porte or aliens_.is_empty():
				_terminer("victoire")
		_:
			if aliens_.is_empty():
				_terminer("victoire")


# --- Tours --------------------------------------------------------------------

## Termine le tour du joueur : tourelles, Arrivants, civils, puis nouveau tour.
func fin_tour() -> void:
	if e["fini"] or e["camp"] != SOLDAT:
		return
	_tourelles()
	_verifier_fin()
	if e["fini"]:
		return
	e["camp"] = ALIEN
	_evt("tour", {"camp": ALIEN})
	_debut_tour(ALIEN)
	IA.jouer(self, ALIEN)
	maj_vision()
	_verifier_fin()
	if e["fini"]:
		return
	_civils()
	e["camp"] = SOLDAT
	e["tour"] += 1
	_environnement()
	_debut_tour(SOLDAT)
	_evt("tour", {"camp": SOLDAT})
	_fin_action()


func _tourelles() -> void:
	for t: Dictionary in unites_de(SOLDAT):
		if not t["tourelle"]:
			continue
		for a: Dictionary in unites_de(ALIEN):
			if e["vus"].has(a["id"]) or voit(t, a["p"]):
				while present(a) and t["pa"] >= cout_tir(t, "juge") and voit(t, a["p"]):
					if not _attaquer(t, a["p"], "juge"):
						break


func _debut_tour(camp: int) -> void:
	var architecte: Dictionary = {}
	for a: Dictionary in unites_de(ALIEN):
		if a["espece"] == "architecte":
			architecte = a
	for u: Dictionary in unites_de(camp, false):
		u["paralysie"] = maxi(0, u["paralysie"] - 8)
		u["marque"] = maxi(0, u["marque"] - 1)
		if u["a_terre"]:
			u["agonie"] -= 1
			u["pa"] = 0
			if u["agonie"] <= 0:
				_tuer(u, {})
			continue
		u["pa"] = u["pa_max"]
		if u["porteur"] >= 0:
			u["pa"] = 0
			continue
		if u["saigne"]:
			_blesser(u, 2.0, u["p"], {}, false, true)
			if not actif(u):
				continue
		if u["tourelle"]:
			continue
		u["panique"] = ""
		if camp == SOLDAT and not architecte.is_empty() and Carte.distance(u["p"], architecte["p"]) <= 14.0:
			u["moral"] = maxi(0, u["moral"] - 6)
			_evt("sape", {"id": u["id"]})
		else:
			u["moral"] = mini(100, u["moral"] + 5)
		var risque := Formules.chance_panique(u["moral"], u["sang_froid"])
		if risque > 0:
			if rng.randi_range(1, 100) <= risque:
				_paniquer(u)
			else:
				u["usage"]["sang_froid"] = u["usage"].get("sang_froid", 0) + 1


func _paniquer(u: Dictionary) -> void:
	var reaction: String = ["panique", "fuite", "tir"][rng.randi_range(0, 2)]
	u["panique"] = reaction
	u["moral"] = mini(100, u["moral"] + 15)
	_evt("panique", {"id": u["id"], "forme": reaction})
	match reaction:
		"fuite":
			fuir(u)
		"tir":
			var visibles: Array = []
			for autre: Dictionary in e["unites"]:
				if autre != u and actif(autre) and voit(u, autre["p"]):
					visibles.append(autre)
			if not visibles.is_empty() and not melee(u):
				var cible: Dictionary = visibles[rng.randi_range(0, visibles.size() - 1)]
				_attaquer(u, cible["p"], "juge")
	u["pa"] = 0


## Déplacement vers la case la plus éloignée des ennemis.
func fuir(u: Dictionary) -> void:
	var menaces := unites_de(ALIEN if u["camp"] != ALIEN else SOLDAT)
	if menaces.is_empty():
		return
	var zone := deplacements(u)
	var meilleure: Vector3i = u["p"]
	var score := -1.0
	for p: Vector3i in zone:
		var proche := 999.0
		for m: Dictionary in menaces:
			proche = minf(proche, Carte.distance(p, m["p"]))
		if proche > score:
			score = proche
			meilleure = p
	if meilleure != u["p"]:
		deplacer(u["id"], meilleure)


func _civils() -> void:
	e["camp"] = CIVIL
	for c: Dictionary in unites_de(CIVIL):
		c["pa"] = c["pa_max"]
		var danger := false
		for a: Dictionary in unites_de(ALIEN):
			if Carte.distance(a["p"], c["p"]) <= 8.0 \
					and Carte.ligne_de_vue(e["carte"], c["p"], a["p"]):
				danger = true
		var guide := {}
		for s: Dictionary in unites_de(SOLDAT):
			if not s["tourelle"] and Carte.distance(s["p"], c["p"]) <= 3.5 \
					and (guide.is_empty() or Carte.distance(s["p"], c["p"]) < Carte.distance(guide["p"], c["p"])):
				guide = s
		if not guide.is_empty():
			var zone := deplacements(c)
			var meilleure: Vector3i = c["p"]
			for p: Vector3i in zone:
				if Carte.distance(p, guide["p"]) < Carte.distance(meilleure, guide["p"]):
					meilleure = p
			if meilleure != c["p"]:
				deplacer(c["id"], meilleure)
		elif danger:
			fuir(c)
		elif rng.randf() < 0.3:
			var zone := deplacements(c).keys()
			deplacer(c["id"], zone[rng.randi_range(0, zone.size() - 1)])
		if actif(c) and c["p"] in e["transport"]:
			c["evacue"] = true
			_evt("sauve", {"id": c["id"]})


func _environnement() -> void:
	var carte: Dictionary = e["carte"]
	var feux: PackedByteArray = carte["feu"]
	var fumee: PackedByteArray = carte["fumee"]
	var w: int = carte["w"]
	var h: int = carte["h"]
	var brasiers: Array = []
	for k in feux.size():
		if fumee[k] > 0:
			fumee[k] -= 1
		if feux[k] > 0:
			brasiers.append(Vector3i(k % w, (k / w) % h, k / (w * h)))
	carte["fumee"] = fumee
	for p: Vector3i in brasiers:
		var k := Carte.index(carte, p)
		var u := unite_en(p)
		if not u.is_empty():
			_blesser(u, 8.0, p, {}, true, true)
		if Carte.objet(carte, p) != 0:
			_endommager(p, 15.0, {})
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q := p + Vector3i(d.x, d.y, 0)
			var o := Carte.objet(carte, q)
			if o != 0 and Carte.propriete(o).get("inflammable", false) and rng.randf() < 0.2:
				_allumer(q, 3)
		carte["feu"][k] = maxi(0, carte["feu"][k] - 1)
		carte["fumee"][k] = 1
	for l: Dictionary in e["lumieres"]:
		l["t"] -= 1
	e["lumieres"] = e["lumieres"].filter(func(l: Dictionary) -> bool: return l["t"] > 0)
	for f: Dictionary in e["faux"]:
		f["t"] -= 1
	e["faux"] = e["faux"].filter(func(f: Dictionary) -> bool: return f["t"] > 0)


# --- Bilan --------------------------------------------------------------------

## Résultat de la mission, à appliquer à la campagne.
func bilan() -> Dictionary:
	var victoire: bool = e["resultat"] == "victoire"
	var soldats_: Array = []
	for u: Dictionary in e["unites"]:
		if u["camp"] != SOLDAT or u["tourelle"]:
			continue
		var vivant: bool = not u["mort"]
		# Sans victoire, un soldat à terre hors du transport est perdu.
		if vivant and not victoire and not u["evacue"]:
			vivant = false
		soldats_.append({"soldat": u["soldat"], "vivant": vivant, "pv": maxi(1, u["pv"]),
			"pv_max": u["pv_max"], "a_terre": u["a_terre"], "usage": u["usage"], "tues": u["tues"],
			"munitions": u["munitions"],
			"objets": u["objets"].map(func(o: Dictionary) -> String: return o["id"])})
	var sauves := 0
	for c: Dictionary in e["unites"]:
		if c["camp"] == CIVIL and not c["mort"]:
			sauves += 1
	return {"victoire": victoire, "resultat": e["resultat"], "type": e["type"], "soldats": soldats_,
		"tues": e["tues"], "captures": e["captures"], "civils_total": e["civils_total"],
		"civils_sauves": sauves, "tours": e["tour"]}
