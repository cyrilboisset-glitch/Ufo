## Joue les soldats à la place du joueur, pour les parties simulées.
extends RefCounted

const IA := preload("res://regles/ia.gd")
const Carte := preload("res://regles/carte.gd")


static func but_de(c: RefCounted, u: Dictionary) -> Variant:
	if not c.e["objectifs"].is_empty():
		return c.e["objectifs"][0]
	if not c.e["sortie"].is_empty() and c.e["type"] == "fosse1":
		return c.e["sortie"][u["id"] % c.e["sortie"].size()]
	var meilleur: Variant = null
	for a: Dictionary in c.unites_de(1):
		if meilleur == null or Carte.distance(u["p"], a["p"]) < Carte.distance(u["p"], meilleur):
			meilleur = a["p"]
	return meilleur


## Approche et matraque les Arrivants qu'il faut prendre vivants.
static func _capturer(c: RefCounted, s: Dictionary, cible: Dictionary) -> void:
	for k in s["objets"].size():
		if s["objets"][k]["id"] != "matraque":
			continue
		if not Carte.adjacent(s["p"], cible["p"]):
			IA._approcher(c, s, cible["p"], c.cout_objet(s, k))
		while c.actif(s) and not c.e["fini"] and c.present(cible) and Carte.adjacent(s["p"], cible["p"]):
			if not c.utiliser(s["id"], k, cible["p"]):
				break
		return


static func jouer_tour(c: RefCounted, a_prendre: Array = []) -> void:
	var proies: Array = []
	for a: Dictionary in c.unites_de(1):
		if a["espece"] in a_prendre and c.e["vus"].has(a["id"]) \
				and c.unites_de(0).any(func(x: Dictionary) -> bool:
					return x["objets"].any(func(o: Dictionary) -> bool: return o["id"] == "matraque")):
			proies.append(a["id"])
			a["epargner_sous"] = 70
	for s: Dictionary in c.unites_de(0):
		if s["tourelle"] or c.e["fini"] or not c.actif(s):
			continue
		var a_matraque: bool = s["objets"].any(func(o: Dictionary) -> bool: return o["id"] == "matraque")
		if a_matraque and not proies.is_empty() and c.present(c.unite(proies[0])):
			_capturer(c, s, c.unite(proies[0]))
		# Soigner les blessés voisins.
		for k in s["objets"].size():
			if s["objets"][k]["id"] != "trousse":
				continue
			for ami: Dictionary in c.unites_de(0, false):
				if (ami["a_terre"] or ami["saigne"]) and (ami == s or Carte.adjacent(ami["p"], s["p"])):
					c.utiliser(s["id"], k, ami["p"])
					break
			break
		if not c.e["vus"].is_empty():
			IA.jouer_unite(c, s)
		elif s["connu"].is_empty():
			var but: Variant = but_de(c, s)
			if but != null:
				IA._approcher(c, s, but, c.cout_tir(s, "juge"))
		else:
			IA.jouer_unite(c, s)
		# Tirer sur l'objectif quand il est à portée.
		for o: Vector3i in c.e["objectifs"]:
			while c.actif(s) and not c.e["fini"] and s["pa"] >= c.cout_tir(s, "juge"):
				if s["munitions"] <= 0:
					c.recharger(s["id"])
				if not c.tirer(s["id"], o, "juge"):
					break
	if not c.e["fini"]:
		c.fin_tour()
	c.prendre_evenements()


## Joue jusqu'à la fin ou `limite` tours ; renvoie le résultat.
static func jouer(c: RefCounted, limite: int = 120, a_prendre: Array = []) -> String:
	while not c.e["fini"] and c.e["tour"] <= limite:
		jouer_tour(c, a_prendre)
	return c.e["resultat"]
