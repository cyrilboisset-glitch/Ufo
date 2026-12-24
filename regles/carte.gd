## Grille de combat : géométrie, ligne de vue et déplacements. Aucun affichage.
## La carte est un dictionnaire (w, h, n, sol, obj, pv, feu, fumee) sauvegardable tel quel.
extends RefCounted

const Donnees := preload("res://regles/donnees.gd")

const DIRS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1),
	Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1)]

enum Obj { RIEN, MUR, MUR_FORT, FENETRE, PORTE, PORTE_OUVERTE, CAISSE, GROS, ARBRE, ROCHER,
	CLOTURE, CUVE, LAMPE, ESCALIER, NOYAU, COEUR, COQUE, EPAVE, CONSOLE, ORGANE, GLACE }

static var _passe := PackedByteArray()
static var _vue := PackedByteArray()
static var _couvert := PackedByteArray()


static func _tables() -> void:
	if not _passe.is_empty():
		return
	for o: Dictionary in Donnees.lire("objets"):
		_passe.append(1 if o["passe"] else 0)
		_vue.append(1 if o["vue"] else 0)
		_couvert.append(int(o["couvert"]))


static func propriete(objet_: int) -> Dictionary:
	return Donnees.lire("objets")[objet_]


static func creer(w: int, h: int, n: int) -> Dictionary:
	_tables()
	var taille := w * h * n
	var c := {"w": w, "h": h, "n": n}
	for cle: String in ["sol", "obj", "feu", "fumee"]:
		var tableau := PackedByteArray()
		tableau.resize(taille)
		tableau.fill(0)
		c[cle] = tableau
	var pv := PackedInt32Array()
	pv.resize(taille)
	pv.fill(0)
	c["pv"] = pv
	return c


static func dans(c: Dictionary, p: Vector3i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.z >= 0 and p.x < c["w"] and p.y < c["h"] and p.z < c["n"]


static func index(c: Dictionary, p: Vector3i) -> int:
	return p.x + c["w"] * (p.y + c["h"] * p.z)


static func sol(c: Dictionary, p: Vector3i) -> int:
	return c["sol"][index(c, p)] if dans(c, p) else 0


static func objet(c: Dictionary, p: Vector3i) -> int:
	return c["obj"][index(c, p)] if dans(c, p) else 0


static func poser(c: Dictionary, p: Vector3i, objet_: int) -> void:
	var k := index(c, p)
	c["obj"][k] = objet_
	c["pv"][k] = int(propriete(objet_)["pv"])


## Case où l'on peut se tenir (porte fermée exclue).
static func libre(c: Dictionary, p: Vector3i) -> bool:
	_tables()
	if not dans(c, p):
		return false
	var k := index(c, p)
	return c["sol"][k] != 0 and _passe[c["obj"][k]] == 1


static func couvert(c: Dictionary, p: Vector3i) -> int:
	_tables()
	return _couvert[c["obj"][index(c, p)]] if dans(c, p) else 0


## Couvert dont profite la cible face à un tireur : 0, 1 (demi) ou 2 (très couverte).
## Un obstacle qui n'est pas entre les deux ne compte pas (tir de flanc).
static func couvert_contre(c: Dictionary, cible: Vector3i, tireur: Vector3i) -> int:
	var dx := tireur.x - cible.x
	var dy := tireur.y - cible.y
	var resultat := 0
	if dx != 0 and absi(dx) * 2 >= absi(dy):
		resultat = maxi(resultat, couvert(c, cible + Vector3i(signi(dx), 0, 0)))
	if dy != 0 and absi(dy) * 2 >= absi(dx):
		resultat = maxi(resultat, couvert(c, cible + Vector3i(0, signi(dy), 0)))
	return resultat


static func distance(a: Vector3i, b: Vector3i) -> float:
	return Vector3(a.x - b.x, a.y - b.y, (a.z - b.z) * 2).length()


static func adjacent(a: Vector3i, b: Vector3i) -> bool:
	return a.z == b.z and absi(a.x - b.x) <= 1 and absi(a.y - b.y) <= 1 and a != b


static func dir_vers(a: Vector3i, b: Vector3i) -> int:
	if a.x == b.x and a.y == b.y:
		return 4
	return wrapi(roundi(atan2(float(b.x - a.x), float(a.y - b.y)) / (PI / 4.0)), 0, 8)


static func dans_arc(direction: int, a: Vector3i, b: Vector3i, demi_angle: float) -> bool:
	var v := Vector2(b.x - a.x, b.y - a.y)
	if v.length() <= 1.5:
		return true
	return rad_to_deg(absf(Vector2(DIRS[direction]).angle_to(v))) <= demi_angle


## Ligne de vue réelle en 3D : murs, objets hauts, planchers et fumée la coupent.
static func ligne_de_vue(c: Dictionary, a: Vector3i, b: Vector3i, ha: float = 0.7, hb: float = 0.6,
		finesse: int = 3) -> bool:
	_tables()
	if a == b:
		return true
	var depart := Vector3(a.x + 0.5, a.y + 0.5, a.z + ha)
	var d := Vector3(b.x + 0.5, b.y + 0.5, b.z + hb) - depart
	var etapes := int(ceil(maxf(maxf(absf(d.x), absf(d.y)), absf(d.z) * 2.0) * finesse))
	var w: int = c["w"]
	var h: int = c["h"]
	var objets_: PackedByteArray = c["obj"]
	var sols: PackedByteArray = c["sol"]
	var fumee: PackedByteArray = c["fumee"]
	var precedente := a
	var nuages := 0
	for i in range(1, etapes):
		var p := depart + d * (float(i) / etapes)
		var q := Vector3i(int(p.x), int(p.y), int(p.z))
		if q == precedente:
			continue
		if q.z != precedente.z and sols[q.x + w * (q.y + h * maxi(q.z, precedente.z))] != 0:
			return false
		precedente = q
		if q == b:
			return true
		var k := q.x + w * (q.y + h * q.z)
		if _vue[objets_[k]] == 0:
			return false
		if fumee[k] > 0:
			nuages += 1
			if nuages >= 2:
				return false
	return true


## Cases voisines atteignables en un pas : [case, coût en PA].
static func voisins(c: Dictionary, p: Vector3i, occupees: Dictionary) -> Array:
	var resultat: Array = []
	var w: int = c["w"]
	var h: int = c["h"]
	var sols: PackedByteArray = c["sol"]
	var objets_: PackedByteArray = c["obj"]
	for i in 8:
		var d := DIRS[i]
		var x := p.x + d.x
		var y := p.y + d.y
		if x < 0 or y < 0 or x >= w or y >= h:
			continue
		var k := x + w * (y + h * p.z)
		if sols[k] == 0:
			continue
		var q := Vector3i(x, y, p.z)
		var o := objets_[k]
		var diagonale := i % 2 == 1
		if o == Obj.PORTE:
			# Ouvrir coûte 4 PA de plus ; on ne passe pas une porte en biais.
			if not diagonale and not occupees.has(q):
				resultat.append([q, 8])
			continue
		if _passe[o] == 0 or occupees.has(q):
			continue
		if diagonale:
			if not libre(c, Vector3i(x, p.y, p.z)) or not libre(c, Vector3i(p.x, y, p.z)):
				continue
			resultat.append([q, 6])
		else:
			resultat.append([q, 4])
	if objets_[index(c, p)] == Obj.ESCALIER:
		var haut := p + Vector3i(0, 0, 1)
		if libre(c, haut) and not occupees.has(haut):
			resultat.append([haut, 8])
	if p.z > 0:
		var bas := p - Vector3i(0, 0, 1)
		if objets_[index(c, bas)] == Obj.ESCALIER and not occupees.has(bas):
			resultat.append([bas, 8])
	return resultat


## Coûts depuis `depart` jusqu'à `budget` PA : {case: [coût, case précédente]}.
static func couts(c: Dictionary, depart: Vector3i, budget: int, occupees: Dictionary) -> Dictionary:
	_tables()
	var resultat := {depart: [0, depart]}
	if budget <= 0:
		return resultat
	var files: Array = []
	files.resize(budget + 1)
	files[0] = [depart]
	for cout in range(budget + 1):
		if files[cout] == null:
			continue
		for p: Vector3i in files[cout]:
			if resultat[p][0] != cout:
				continue
			for v: Array in voisins(c, p, occupees):
				var q: Vector3i = v[0]
				var total: int = cout + v[1]
				if total <= budget and (not resultat.has(q) or total < resultat[q][0]):
					resultat[q] = [total, p]
					if files[total] == null:
						files[total] = []
					files[total].append(q)
	return resultat


static func chemin(couts_: Dictionary, destination: Vector3i) -> Array[Vector3i]:
	var resultat: Array[Vector3i] = []
	if not couts_.has(destination):
		return resultat
	var p := destination
	while couts_[p][1] != p:
		resultat.append(p)
		p = couts_[p][1]
	resultat.reverse()
	return resultat
