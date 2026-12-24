## Intelligence des unités adverses. Aucune triche : elle n'utilise que ce que
## ses unités voient ou entendent. `c` est le combat (regles/combat.gd).
## Sert aussi à jouer les soldats dans les parties simulées des tests.
extends RefCounted

const Donnees := preload("res://regles/donnees.gd")
const Carte := preload("res://regles/carte.gd")
const Formules := preload("res://regles/formules.gd")

const SOLDAT := 0
const ALIEN := 1
const MEMOIRE := 3
const CANDIDATES_MAX := 36


static func jouer(c: RefCounted, camp: int) -> void:
	var ids: Array = []
	for u: Dictionary in c.unites_de(camp):
		if not u["tourelle"]:
			ids.append(u["id"])
	for id: int in ids:
		if c.e["fini"]:
			return
		jouer_unite(c, c.unite(id))


static func jouer_unite(c: RefCounted, u: Dictionary) -> void:
	if not c.actif(u) or u["panique"] != "":
		return
	percevoir(c, u)
	var comportement := "tireur"
	if u["camp"] == ALIEN:
		comportement = Donnees.lire("aliens")[u["espece"]]["comportement"]
	match comportement:
		"charge":
			_charger(c, u)
		"essaim":
			_charger(c, u)
			if c.actif(u):
				c._enfumer(u["p"], 1, 2)
		"ravisseur":
			_ravir(c, u)
		"sondeur":
			_sonder(c, u)
		"echo":
			_imiter(c, u)
			_tirer_et_manoeuvrer(c, u)
		_:
			_tirer_et_manoeuvrer(c, u)


# --- Perception -----------------------------------------------------------------

static func _ennemis(c: RefCounted, u: Dictionary) -> Array:
	return c.unites_de(SOLDAT if u["camp"] == ALIEN else ALIEN)


static func _choeur_present(c: RefCounted) -> bool:
	for a: Dictionary in c.unites_de(ALIEN):
		if a["espece"] == "choeur":
			return true
	return false


static func percevoir(c: RefCounted, u: Dictionary) -> void:
	var tour: int = c.e["tour"]
	for cible: Dictionary in _ennemis(c, u):
		var vu: bool = c.voit(u, cible["p"])
		if u["camp"] == SOLDAT:
			vu = c.e["vus"].has(cible["id"])
		if vu or (u["camp"] == ALIEN and cible["marque"] > 0):
			if not u["connu"].has(cible["id"]):
				_crier(c, u, cible)
			u["connu"][cible["id"]] = {"p": cible["p"], "t": tour}
	if u["camp"] == ALIEN and _choeur_present(c):
		# Le Chœur met en commun ce que chacun voit.
		for autre: Dictionary in c.unites_de(ALIEN):
			for id: int in autre["connu"]:
				var info: Dictionary = autre["connu"][id]
				if not u["connu"].has(id) or u["connu"][id]["t"] < info["t"]:
					u["connu"][id] = info.duplicate()
	for id: int in u["connu"].keys():
		var info: Dictionary = u["connu"][id]
		var cible: Dictionary = c.unite(id)
		if not c.present(cible) or tour - info["t"] > MEMOIRE \
				or (cible["p"] != info["p"] and c.voit(u, info["p"])):
			u["connu"].erase(id)


## Les voisins entendent l'alerte.
static func _crier(c: RefCounted, u: Dictionary, cible: Dictionary) -> void:
	if u["camp"] != ALIEN:
		return
	for autre: Dictionary in c.unites_de(ALIEN):
		if autre != u and Carte.distance(autre["p"], u["p"]) <= 9.0:
			autre["alerte"] = cible["p"]


static func _connus(c: RefCounted, u: Dictionary) -> Array:
	var resultat: Array = []
	for id: int in u["connu"]:
		if c.actif(c.unite(id)):
			resultat.append({"u": c.unite(id), "p": u["connu"][id]["p"]})
	return resultat


static func _plus_proche(u: Dictionary, liste: Array) -> Dictionary:
	var meilleur := {}
	for info: Dictionary in liste:
		if meilleur.is_empty() or Carte.distance(u["p"], info["p"]) < Carte.distance(u["p"], meilleur["p"]):
			meilleur = info
	return meilleur


# --- Déplacements ----------------------------------------------------------------

## Avance vers `but` en gardant au moins `reserve` PA.
static func _approcher(c: RefCounted, u: Dictionary, but: Vector3i, reserve: int = 0) -> bool:
	var budget: int = u["pa"] - reserve
	if budget < 4:
		return false
	var carte: Dictionary = c.e["carte"]
	var occ: Dictionary = c.occupees(u["id"])
	var zone := Carte.couts(carte, u["p"], budget, occ)
	var meilleure: Vector3i = u["p"]
	# Distance par les chemins réels, sinon l'unité bute contre les murs.
	var vers_but := Carte.couts(carte, but, 700, {})
	var score := _ecart(vers_but, u["p"], but)
	for p: Vector3i in zone:
		var s: float = _ecart(vers_but, p, but) + zone[p][0] * 0.001
		if s < score:
			score = s
			meilleure = p
	if meilleure == u["p"]:
		return false
	return c.deplacer(u["id"], meilleure)


static func _ecart(vers_but: Dictionary, p: Vector3i, but: Vector3i) -> float:
	if vers_but.has(p):
		return vers_but[p][0]
	return 1000.0 + Carte.distance(p, but) * 4.0


static func _patrouiller(c: RefCounted, u: Dictionary) -> void:
	if u["alerte"] != null:
		u["etat_ia"] = "alerte"
		var but: Vector3i = u["alerte"]
		if Carte.distance(u["p"], but) <= 2.0:
			u["alerte"] = null
		else:
			_approcher(c, u, but, _cout_reserve(c, u))
			return
	u["etat_ia"] = "patrouille"
	if not u.has("ronde") or Carte.distance(u["p"], u["ronde"]) <= 3.0:
		var carte: Dictionary = c.e["carte"]
		for essai in 20:
			var p := Vector3i(c.rng.randi_range(0, carte["w"] - 1), c.rng.randi_range(0, carte["h"] - 1), 0)
			if Carte.libre(carte, p):
				u["ronde"] = p
				break
	if u.has("ronde"):
		var avant: Vector3i = u["p"]
		_approcher(c, u, u["ronde"], int(u["pa_max"] * 0.6))
		if u["p"] == avant:
			u.erase("ronde")


static func _cout_reserve(c: RefCounted, u: Dictionary) -> int:
	return 0 if c.melee(u) else c.cout_tir(u, "juge")


static func _tourner_vers(c: RefCounted, u: Dictionary, p: Vector3i) -> void:
	var direction := Carte.dir_vers(u["p"], p)
	if direction != u["dir"]:
		c.pivoter(u["id"], direction)


# --- Tireurs --------------------------------------------------------------------

static func _tirer_et_manoeuvrer(c: RefCounted, u: Dictionary) -> void:
	if u["camp"] == SOLDAT and u["munitions"] <= 0:
		c.recharger(u["id"])
	var cibles := _connus(c, u)
	if cibles.is_empty():
		_patrouiller(c, u)
		return
	var blesse: bool = u["pv"] * 100 < u["pv_max"] * 35
	var portee: int = c.arme_de(u)["portee"]
	var cout_min: int = c.cout_tir(u, "juge")
	var carte: Dictionary = c.e["carte"]
	var zone: Dictionary = Carte.couts(carte, u["p"], maxi(0, u["pa"] - cout_min), c.occupees(u["id"]))

	var candidates: Array = [u["p"]]
	var abritees: Array = []
	var autres: Array = []
	for p: Vector3i in zone:
		if p == u["p"]:
			continue
		var abri := false
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			abri = abri or Carte.couvert(carte, p + Vector3i(d.x, d.y, 0)) > 0
		if abri:
			abritees.append(p)
		else:
			autres.append(p)
	while candidates.size() < CANDIDATES_MAX and not (abritees.is_empty() and autres.is_empty()):
		var liste: Array = abritees if not abritees.is_empty() and (autres.is_empty() or c.rng.randf() < 0.75) else autres
		var i: int = c.rng.randi_range(0, liste.size() - 1)
		candidates.append(liste[i])
		liste.remove_at(i)

	var origine: Vector3i = u["p"]
	var meilleure: Vector3i = origine
	var score_max := -INF
	var flanc_choisi := false
	for p: Vector3i in candidates:
		var abri := 0.0
		var proche := 999.0
		var tir := 0.0
		var flanc := false
		for info: Dictionary in cibles:
			var q: Vector3i = info["p"]
			var d := Carte.distance(p, q)
			proche = minf(proche, d)
			abri += Carte.couvert_contre(carte, p, q) * 12.0
			if d <= portee * 1.5 and Carte.ligne_de_vue(carte, p, q, 0.75, 0.6, 2):
				var couvert := Carte.couvert_contre(carte, q, p)
				var valeur := 60.0 - couvert * 18.0 - maxf(0.0, d - portee) * 3.0 + (8.0 if p.z > q.z else 0.0)
				if valeur > tir:
					tir = valeur
					flanc = couvert == 0
		abri /= cibles.size()
		var score: float = tir + abri - zone.get(p, [0])[0] * 0.15
		if proche < 3.0:
			score -= 30.0
		if blesse:
			score = abri * 3.0 + minf(proche, 25.0) * 3.0 - tir * 0.2
		elif tir == 0.0:
			score -= proche * 2.0
		if score > score_max:
			score_max = score
			meilleure = p
			flanc_choisi = flanc
	if meilleure != origine:
		c.deplacer(u["id"], meilleure)
	if not c.actif(u) or c.e["fini"]:
		return
	u["etat_ia"] = "repli" if blesse else ("contournement" if flanc_choisi and meilleure != origine else "attaque")
	percevoir(c, u)
	var a_tire := _tirer(c, u)
	if not a_tire and c.actif(u) and not c.e["fini"]:
		var cible := _plus_proche(u, _connus(c, u))
		if cible.is_empty():
			return
		u["etat_ia"] = "embuscade"
		if not blesse and Carte.distance(u["p"], cible["p"]) > 5.0:
			_approcher(c, u, cible["p"], cout_min)
		if c.actif(u):
			_tourner_vers(c, u, cible["p"])
			percevoir(c, u)
			_tirer(c, u)


## Tire tant qu'il reste des PA, sur la cible la plus rentable.
static func _tirer(c: RefCounted, u: Dictionary) -> bool:
	var a_tire := false
	for essai in 6:
		if not c.actif(u) or c.e["fini"]:
			break
		if u["camp"] == SOLDAT and u["munitions"] <= 0 and not c.recharger(u["id"]):
			break
		var meilleur_p := Vector3i.ZERO
		var meilleur_mode := ""
		var meilleur := 0.0
		for info: Dictionary in _connus(c, u):
			var cible: Dictionary = info["u"]
			# Cible à prendre vivante : on arrête de tirer quand elle est affaiblie.
			if cible["pv"] <= cible.get("epargner_sous", 0):
				continue
			if not c.voit(u, cible["p"]) and not (u["camp"] == SOLDAT and c.e["vus"].has(cible["id"])):
				continue
			if not c.peut_viser(u, cible["p"]):
				continue
			for mode: String in c.modes_de(u):
				if u["pa"] < c.cout_tir(u, mode):
					continue
				var chance_: int = c.chance(u, cible["p"], mode)
				var tirs := 1
				if mode != "melee":
					tirs = int(Donnees.lire("armes")["modes"][mode]["tirs"])
				var rendement: float = float(chance_ * tirs) / c.cout_tir(u, mode)
				if chance_ >= 12 and rendement > meilleur and not _ami_en_danger(c, u, cible["p"]):
					meilleur = rendement
					meilleur_p = cible["p"]
					meilleur_mode = mode
		if meilleur_mode == "" or not c.tirer(u["id"], meilleur_p, meilleur_mode):
			break
		a_tire = true
	return a_tire


static func _ami_en_danger(c: RefCounted, u: Dictionary, p: Vector3i) -> bool:
	var zone: int = c.arme_de(u).get("zone", 0)
	if zone == 0:
		return false
	for ami: Dictionary in c.unites_de(u["camp"]):
		if Carte.distance(ami["p"], p) <= zone + 1.5:
			return true
	return false


# --- Comportements propres à une espèce ------------------------------------------

static func _charger(c: RefCounted, u: Dictionary) -> void:
	var cible := _plus_proche(u, _connus(c, u))
	if cible.is_empty():
		_patrouiller(c, u)
		return
	u["etat_ia"] = "attaque"
	var cout: int = c.cout_tir(u, "melee")
	if not Carte.adjacent(u["p"], cible["p"]):
		_approcher(c, u, cible["p"], 0)
	percevoir(c, u)
	_frapper(c, u, cout)


static func _frapper(c: RefCounted, u: Dictionary, cout: int) -> void:
	for essai in 3:
		if not c.actif(u) or c.e["fini"] or u["pa"] < cout:
			return
		var frappe := false
		for cible: Dictionary in _ennemis(c, u):
			if Carte.adjacent(u["p"], cible["p"]):
				frappe = c.tirer(u["id"], cible["p"], "melee")
				break
		if not frappe:
			return


static func _ravir(c: RefCounted, u: Dictionary) -> void:
	if u["porte"] >= 0:
		u["etat_ia"] = "repli"
		var carte: Dictionary = c.e["carte"]
		var p: Vector3i = u["p"]
		# Arrivé au bord, il disparaît avec sa proie.
		if p.x <= 1 or p.y <= 1 or p.x >= carte["w"] - 2 or p.y >= carte["h"] - 2:
			var proie: Dictionary = c.unite(u["porte"])
			proie["mort"] = true
			u["porte"] = -1
			u["evacue"] = true
			c._evt("enleve", {"id": proie["id"], "par": u["id"]})
			return
		var sorties: Array = [Vector3i(1, p.y, 0), Vector3i(carte["w"] - 2, p.y, 0),
			Vector3i(p.x, 1, 0), Vector3i(p.x, carte["h"] - 2, 0)]
		sorties.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return Carte.distance(p, a) < Carte.distance(p, b))
		_approcher(c, u, sorties[0], 0)
		return
	for s: Dictionary in c.unites_de(SOLDAT, false):
		if s["a_terre"] and s["porteur"] < 0 and (Carte.distance(s["p"], u["p"]) <= 2.0 or c.voit(u, s["p"])):
			if not Carte.adjacent(u["p"], s["p"]):
				_approcher(c, u, s["p"], 10)
			if c.actif(u) and Carte.distance(u["p"], s["p"]) <= 1.5 and u["pa"] >= 10:
				u["pa"] -= 10
				u["porte"] = s["id"]
				s["porteur"] = u["id"]
				s["p"] = u["p"]
				c._evt("saisi", {"id": s["id"], "par": u["id"]})
				_ravir(c, u)
			return
	_charger(c, u)


static func _sonder(c: RefCounted, u: Dictionary) -> void:
	for s: Dictionary in c.unites_de(SOLDAT):
		if c.voit(u, s["p"]):
			if s["marque"] <= 0:
				c._evt("marque", {"id": s["id"]})
			s["marque"] = 3
	var cibles := _connus(c, u)
	if cibles.is_empty():
		_patrouiller(c, u)
		return
	var cible := _plus_proche(u, cibles)
	if Carte.distance(u["p"], cible["p"]) < 10.0:
		u["etat_ia"] = "repli"
		c.fuir(u)
	if c.actif(u) and not c.e["fini"]:
		_tourner_vers(c, u, cible["p"])
		percevoir(c, u)
		_tirer(c, u)


## L'Écho crée un faux contact près des soldats.
static func _imiter(c: RefCounted, u: Dictionary) -> void:
	var soldats_: Array = c.unites_de(SOLDAT)
	if soldats_.is_empty():
		return
	var proche := _plus_proche(u, soldats_)
	if Carte.distance(u["p"], proche["p"]) > 25.0:
		return
	var p: Vector3i = proche["p"] + Vector3i(c.rng.randi_range(-7, 7), c.rng.randi_range(-7, 7), 0)
	if Carte.dans(c.e["carte"], p) and Carte.sol(c.e["carte"], p) != 0:
		c.e["faux"].append({"p": p, "t": 2})
		c._evt("faux_contact", {"p": p})
