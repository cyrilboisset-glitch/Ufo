## Toits et étages des bâtiments, montrés tant que personne n'y est entré.
## Un toit s'efface quand il cache quelqu'un, le curseur ou le centre de la vue, et disparaît
## pour de bon quand l'intérieur est exploré ou qu'un mur tombe.
extends Node3D

const Carte := preload("res://regles/carte.gd")
const Decors := preload("res://jeu/decors.gd")
const Matieres := preload("res://jeu/matieres.gd")
const Effets := preload("res://jeu/effets.gd")
const Assemblage := preload("res://jeu/assemblage.gd")

const C := 1.5
const H := 3.0
const HAUT_MUR := 2.24
const PAROIS: Array[int] = [Carte.Obj.MUR, Carte.Obj.FENETRE, Carte.Obj.PORTE, Carte.Obj.PORTE_OUVERTE]
const TOITS := {"village": "neige", "foret": "bardeau", "desert": "terre", "ville": "plat", "industriel": "tole"}
const ENSEIGNES := ["CAFÉ", "HÔTEL", "BAR", "PHARMACIE", "LAVERIE", "TABAC", "LIBRAIRIE", "CINÉMA", "GARAGE"]
const NEONS := ["neon_rose", "neon_bleu", "neon_vert", "neon_ambre"]
const PART_EXPLOREE := 0.6 # part des pièces vues à partir de laquelle le toit disparaît

var batiments: Array = []

var _carte: Dictionary
var _biome := ""
var _nuit := true
var _rng := RandomNumberGenerator.new()
var _fumees := 0
var _lettrage: FontFile


## Repère les bâtiments fermés du rez-de-chaussée : [{cases, murs, interieur, etages}].
static func reperer(carte: Dictionary) -> Array:
	var w: int = carte["w"]
	var h: int = carte["h"]
	var dehors := PackedByteArray()
	dehors.resize(w * h)
	var file: Array[Vector2i] = []
	var entrer := func(q: Vector2i) -> void:
		if q.x < 0 or q.y < 0 or q.x >= w or q.y >= h or dehors[q.x + q.y * w]:
			return
		var p := Vector3i(q.x, q.y, 0)
		if Carte.objet(carte, p) in PAROIS or Carte.sol(carte, p) == 5:
			return
		dehors[q.x + q.y * w] = 1
		file.append(q)
	for x in w:
		entrer.call(Vector2i(x, 0))
		entrer.call(Vector2i(x, h - 1))
	for y in h:
		entrer.call(Vector2i(0, y))
		entrer.call(Vector2i(w - 1, y))
	while not file.is_empty():
		var q: Vector2i = file.pop_back()
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			entrer.call(q + d)
	var resultat: Array = []
	for y in h:
		for x in w:
			if dehors[x + y * w]:
				continue
			var b := {"cases": {}, "murs": {}, "interieur": []}
			var pile: Array[Vector2i] = [Vector2i(x, y)]
			dehors[x + y * w] = 1
			var entame := false
			while not pile.is_empty():
				var q: Vector2i = pile.pop_back()
				var p := Vector3i(q.x, q.y, 0)
				b["cases"][q] = true
				if Carte.objet(carte, p) in PAROIS:
					b["murs"][q] = true
				else:
					b["interieur"].append(q)
				entame = entame or carte.get("ruines", {}).has(Carte.index(carte, p))
				for dx in [-1, 0, 1]:
					for dy in [-1, 0, 1]:
						var v: Vector2i = q + Vector2i(dx, dy)
						if v.x >= 0 and v.y >= 0 and v.x < w and v.y < h and not dehors[v.x + v.y * w]:
							dehors[v.x + v.y * w] = 1
							pile.append(v)
			if entame or b["interieur"].size() < 2 or b["murs"].size() < 8:
				continue
			# Dernier étage qui a de vrais murs.
			b["etages"] = 1
			for z in range(1, carte["n"]):
				var murs := 0
				for q: Vector2i in b["murs"]:
					murs += int(Carte.objet(carte, Vector3i(q.x, q.y, z)) in PAROIS)
				if murs < b["murs"].size() / 2:
					break
				b["etages"] = z + 1
			resultat.append(b)
	return resultat


## Construit les toits. `cases` : nœuds des objets de la carte, par index.
func batir(carte: Dictionary, biome: String, nuit: bool, cases: Dictionary) -> void:
	_carte = carte
	_biome = biome
	_nuit = nuit
	if not TOITS.has(biome):
		return
	for b: Dictionary in reperer(carte):
		_rng.seed = 7919 * (b["cases"].keys()[0].x + 131 * b["cases"].keys()[0].y) + 5
		var mini := Vector2i(9999, 9999)
		var maxi_ := Vector2i(-1, -1)
		for q: Vector2i in b["cases"]:
			mini = Vector2i(mini(mini.x, q.x), mini(mini.y, q.y))
			maxi_ = Vector2i(maxi(maxi_.x, q.x), maxi(maxi_.y, q.y))
		b["mini"] = mini
		b["maxi"] = maxi_
		b["plein"] = b["cases"].size() == (maxi_.x - mini.x + 1) * (maxi_.y - mini.y + 1)
		b["y"] = (b["etages"] - 1) * H + HAUT_MUR
		b["ouvert"] = false # exploré : le toit ne revient plus
		b["gene"] = 0.0 # temps restant pendant lequel il s'écarte
		b["ferme"] = true
		b["noeud"] = Node3D.new()
		add_child(b["noeud"])
		var a := Assemblage.new()
		_etages_hauts(a, b, cases)
		match TOITS[biome]:
			"neige", "bardeau":
				_pente(a, b)
			"tole":
				_tole(a, b)
			_:
				_terrasse(a, b)
		if biome in ["village", "foret", "desert"]:
			_lanternes(b)
		var m := MeshInstance3D.new()
		m.mesh = a.finir()
		b["noeud"].add_child(m)
		b["maillage"] = m
		var haut: float = m.mesh.get_aabb().end.y
		b["boite"] = AABB(Vector3(mini.x * C - 0.5, 0.0, mini.y * C - 0.5),
			Vector3((maxi_.x - mini.x) * C + 1.0, minf(haut, b["y"] + 1.6), (maxi_.y - mini.y) * C + 1.0))
		b["objets"] = []
		for q: Vector2i in b["interieur"]:
			var k := Carte.index(carte, Vector3i(q.x, q.y, 0))
			if cases.has(k):
				b["objets"].append(k)
		batiments.append(b)


## Bâtiment qui couvre cette case, ou un dictionnaire vide.
func couvert(p: Vector3i) -> Dictionary:
	for b: Dictionary in batiments:
		if b["cases"].has(Vector2i(p.x, p.y)):
			return b
	return {}


## Hauteur du toit fermé au-dessus d'une case ; 0 s'il n'y en a pas.
func hauteur(p: Vector3i) -> float:
	var b := couvert(p)
	return b["y"] + 0.25 if not b.is_empty() and b["ferme"] else 0.0


func ouvrir(b: Dictionary) -> void:
	b["ouvert"] = true


## Met les toits à jour. `points` : ce que la caméra doit voir. Retourne vrai si l'un d'eux a changé.
func suivre(camera_: Vector3, points: Array, niveau: int, delta: float) -> bool:
	var change := false
	for b: Dictionary in batiments:
		b["gene"] = maxf(0.0, b["gene"] - delta)
		if not b["ouvert"]:
			var boite: AABB = b["boite"]
			var cache: bool = niveau > 0 and b["etages"] > niveau
			for q: Vector3 in points:
				cache = cache or boite.has_point(q) or boite.intersects_segment(camera_, q) != null
				if cache:
					break
			if cache:
				b["gene"] = 0.45
		var ferme: bool = not b["ouvert"] and b["gene"] <= 0.0
		if ferme != b["ferme"]:
			b["ferme"] = ferme
			change = true
			_montrer(b, ferme)
	return change


func _montrer(b: Dictionary, ferme: bool) -> void:
	var n: Node3D = b["noeud"]
	var m: MeshInstance3D = b["maillage"]
	if b.has("fondu") and b["fondu"].is_valid():
		b["fondu"].kill()
	if RenderingServer.get_current_rendering_method() != "forward_plus" or not is_inside_tree():
		n.visible = ferme
		return
	n.visible = true
	var t := create_tween()
	b["fondu"] = t
	t.tween_property(m, "transparency", 0.0 if ferme else 1.0, 0.22)
	if not ferme:
		t.tween_callback(func() -> void: n.visible = false)


# --- Étages supérieurs et bandeaux ------------------------------------------------------

func _etages_hauts(a: Assemblage, b: Dictionary, cases: Dictionary) -> void:
	var style: String = Decors.STYLES[_biome][0]
	var bandeau: Array = {"bois": ["bois_sombre", 0.36, "bois_sombre"], "brique": ["brique", 0.38, "beton"], "gres": ["gres", 0.42, "gres"],
		"acier": ["tole", 0.24, "acier_sombre"]}.get(style, ["beton", 0.36, "beton"])
	for z in range(1, b["etages"]):
		_bande(a, b, bandeau[0], (z - 1) * H + HAUT_MUR - 0.03, H - HAUT_MUR + 0.06, bandeau[1], z - 1)
		_bande(a, b, bandeau[2], z * H - 0.24, 0.16, bandeau[1] + 0.14, z - 1)
		for q: Vector2i in b["murs"]:
			var k := Carte.index(_carte, Vector3i(q.x, q.y, z))
			if cases.has(k):
				a.noeud(cases[k], Transform3D(Basis.IDENTITY, Vector3(q.x * C, z * H, q.y * C)))


## Poutre continue posée sur les murs, entre les hauteurs y et y + h.
func _bande(a: Assemblage, b: Dictionary, matiere: String, y: float, h: float, epais: float, _z: int = 0) -> void:
	for q: Vector2i in b["murs"]:
		var o := Vector3(q.x * C, y + h / 2.0, q.y * C)
		var liens := 0
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if b["murs"].has(q + d):
				liens += 1
				var v := Vector3(d.x, 0, d.y)
				var taille := Vector3(C / 2.0, h, epais) if d.x != 0 else Vector3(epais, h, C / 2.0)
				a.boite(matiere, o + v * C / 4.0, taille)
		var angle: bool = not (b["murs"].has(q + Vector2i(1, 0)) and b["murs"].has(q + Vector2i(-1, 0))) \
			and not (b["murs"].has(q + Vector2i(0, 1)) and b["murs"].has(q + Vector2i(0, -1)))
		if angle:
			a.boite(matiere, o, Vector3(epais, h * 0.998, epais))


# --- Toits en pente ---------------------------------------------------------------------

## Repère du faîte : centre, axe du faîte, axe de la pente, demi-longueur, demi-largeur.
func _faite(b: Dictionary) -> Array:
	var mini := Vector2(b["mini"]) * C
	var maxi_ := Vector2(b["maxi"]) * C
	var taille := maxi_ - mini
	var centre := Vector3((mini.x + maxi_.x) / 2.0, b["y"], (mini.y + maxi_.y) / 2.0)
	if taille.x >= taille.y:
		return [centre, Vector3(1, 0, 0), Vector3(0, 0, 1), taille.x / 2.0 + 0.2, taille.y / 2.0 + 0.2]
	return [centre, Vector3(0, 0, 1), Vector3(-1, 0, 0), taille.y / 2.0 + 0.2, taille.x / 2.0 + 0.2]


func _pente(a: Assemblage, b: Dictionary) -> void:
	var f := _faite(b)
	var o: Vector3 = f[0] + Vector3(0, 0.10, 0)
	var u: Vector3 = f[1]
	var v: Vector3 = f[2]
	var long_: float = f[3]
	var large: float = f[4]
	var pente := 0.62 if large < 4.6 else 0.48
	var debord := 0.55
	var bout := long_ + 0.5
	var bas := large + debord
	var y := func(x: float) -> float: return (large - absf(x)) * pente
	for s: float in [-1.0, 1.0]:
		# Voliges, chevrons qui dépassent, planches de rive.
		var p0: Vector3 = o - u * bout + v * s * bas + Vector3(0, y.call(bas), 0)
		var p1: Vector3 = o + u * bout + v * s * bas + Vector3(0, y.call(bas), 0)
		var p2: Vector3 = o + u * bout + Vector3(0, y.call(0.0), 0)
		var p3: Vector3 = o - u * bout + Vector3(0, y.call(0.0), 0)
		if s > 0.0:
			a.dalle("bois_sombre", p0, p1, p2, p3, Vector3(0, -0.09, 0))
		else:
			a.dalle("bois_sombre", p1, p0, p3, p2, Vector3(0, -0.09, 0))
		var n := int(long_ * 2.0 / 0.72)
		var dir := (p0 - p3).normalized()
		for i in n + 1:
			var c := o + u * lerpf(-long_, long_, float(i) / n) + v * s * (large + debord * 0.32) + Vector3(0, y.call(large + debord * 0.32) - 0.16, 0)
			a.poutre("bois_sombre", c - dir * 0.36, c + dir * 0.36, 0.09, 0.13, 0.75)
		for t: float in [-1.0, 1.0]:
			var g := u * t * (bout + 0.03)
			a.poutre("bois_sombre", o + g + v * s * (bas + 0.02) + Vector3(0, y.call(bas) - 0.05, 0), o + g + Vector3(0, y.call(0.0) - 0.05, 0), 0.06, 0.24)
	# Pignons bardés, avec une lucarne quand il y a la place.
	var haut: float = y.call(0.0)
	for t: float in [-1.0, 1.0]:
		var g := o + u * t * (long_ - 0.1)
		var x := -large + 0.02
		var lucarne := haut > 1.35
		while x < large - 0.02:
			var x1 := minf(x + 0.24, large - 0.02)
			var h0: float = y.call(x)
			var h1: float = y.call(x1)
			var pts: Array[Vector3] = [g + v * x + Vector3(0, -0.12, 0), g + v * x1 + Vector3(0, -0.12, 0),
				g + v * x1 + Vector3(0, h1, 0), g + v * x + Vector3(0, h0, 0)]
			var e := _rng.randf_range(0.0, 0.025)
			for i in 4:
				pts[i] += u * t * e
			a.face_vers("planches", pts, u * t, _rng.randf_range(0.7, 0.95))
			a.poutre("bois_sombre", (pts[1] + u * t * 0.02), (pts[2] + u * t * 0.02), 0.035, 0.035, 0.8)
			x = x1
		if lucarne:
			var c := g + Vector3(0, haut * 0.36, 0) + u * t * 0.05
			var allume := _nuit and _biome != "foret" and _rng.randf() < 0.6
			a.boite("bois_sombre", c, _oriente(u, 0.08, 0.86, 0.80))
			a.boite("fenetre_allumee" if allume else "vitre", c + u * t * 0.035, _oriente(u, 0.05, 0.70, 0.64))
			a.boite("bois_sombre", c + u * t * 0.06, _oriente(u, 0.03, 0.70, 0.05))
			a.boite("bois_sombre", c + u * t * 0.06, _oriente(u, 0.03, 0.05, 0.64))
	if TOITS[_biome] == "neige":
		_manteau(a, o, u, v, bout, bas, large, pente)
		for s: float in [-1.0, 1.0]:
			var i := -bout + 0.8
			while i < bout - 0.6:
				if _rng.randf() < 0.75:
					a.modele("glacons", Transform3D(Basis(u, Vector3.UP, u.cross(Vector3.UP)), o + u * i + v * s * (bas + 0.03) + Vector3(0, y.call(bas) - 0.07, 0)))
				i += 1.5
	else:
		_bardeaux(a, o, u, v, bout, bas, large, pente)
	var k := long_ * _rng.randf_range(0.35, 0.6) * (1.0 if _rng.randf() < 0.5 else -1.0)
	var pied: Vector3 = o + u * k + v * large * 0.34 + Vector3(0, y.call(large * 0.34) + 0.35, 0)
	a.modele("cheminee", Transform3D(Basis.IDENTITY, pied))
	if _biome == "village":
		a.modele("neige_poteau", Transform3D(Basis.IDENTITY.scaled(Vector3(0.95, 0.8, 0.95)), pied + Vector3(0, 1.80, 0)))
	if _fumees < 4 and not Effets.simple:
		_fumees += 1
		b["noeud"].add_child(Effets.panache(pied + Vector3(0, 1.75, 0), 0.55, 4.2, Color(0.62, 0.64, 0.70, 0.20)))


static func _oriente(u: Vector3, le_long: float, haut: float, travers: float) -> Vector3:
	return Vector3(le_long, haut, travers) if absf(u.x) > 0.5 else Vector3(travers, haut, le_long)


## Neige épaisse, bosselée, arrondie au faîte et en bourrelet au bord.
func _manteau(a: Assemblage, o: Vector3, u: Vector3, v: Vector3, bout: float, bas: float, large: float, pente: float) -> void:
	var bruit := FastNoiseLite.new()
	bruit.seed = _rng.randi()
	bruit.frequency = 0.34
	var long_ := bout + 0.07
	var demi := bas + 0.09
	var ni := int(long_ * 2.0 / 0.32)
	var nj := int(demi * 2.0 / 0.30)
	var pts: Array = []
	for j in nj + 3:
		var ligne := PackedVector3Array()
		var fj := clampf((j - 1.0) / nj, 0.0, 1.0)
		for i in ni + 3:
			var fi := clampf((i - 1.0) / ni, 0.0, 1.0)
			var x := lerpf(-long_, long_, fi)
			var w := lerpf(-demi, demi, fj)
			var bord := minf(minf(fi, 1.0 - fi) * long_ * 2.0, minf(fj, 1.0 - fj) * demi * 2.0)
			var h := (large - sqrt(w * w + 0.09)) * pente + 0.06
			var epais := (0.19 + 0.09 * bruit.get_noise_2d(x * 2.0 + o.x, w * 2.0 + o.z)) * sqrt(clampf(bord / 0.22, 0.0, 1.0))
			if i == 0 or j == 0 or i == ni + 2 or j == nj + 2:
				epais = -0.11 # retombée du bourrelet
			ligne.append(o + u * x + v * w + Vector3(0, h + epais, 0))
		pts.append(ligne)
	a.nappe("neige", pts)


## Rangs de bardeaux de bois qui se recouvrent, un peu irréguliers.
func _bardeaux(a: Assemblage, o: Vector3, u: Vector3, v: Vector3, bout: float, bas: float, large: float, pente: float) -> void:
	var y := func(x: float) -> float: return (large - x) * pente
	var pas := 0.33
	var n := int(ceil(bas * sqrt(1.0 + pente * pente) / pas))
	for s: float in [-1.0, 1.0]:
		for r in n:
			var x0 := bas + 0.05 - (bas + 0.05) * r / n
			var x1 := maxf(0.0, x0 - (bas + 0.05) / n * 1.15)
			var t := -bout - 0.02
			while t < bout:
				var t1 := minf(bout + 0.02, t + _rng.randf_range(0.42, 0.95))
				var leve := 0.055 + _rng.randf_range(0.0, 0.022)
				var tire := _rng.randf_range(-0.025, 0.02)
				var p0: Vector3 = o + u * t + v * s * (x0 + tire) + Vector3(0, y.call(x0 + tire) + leve, 0)
				var p1: Vector3 = o + u * (t1 - 0.012) + v * s * (x0 + tire) + Vector3(0, y.call(x0 + tire) + leve, 0)
				var p2: Vector3 = o + u * (t1 - 0.012) + v * s * x1 + Vector3(0, y.call(x1) + 0.012, 0)
				var p3: Vector3 = o + u * t + v * s * x1 + Vector3(0, y.call(x1) + 0.012, 0)
				var teinte := _rng.randf_range(0.62, 1.08)
				a.face_vers("bardeau", [p0, p1, p2, p3], Vector3(0, 1, 0) + v * s, teinte)
				a.face_vers("bardeau", [p0, p1, p1 - Vector3(0, leve + 0.01, 0), p0 - Vector3(0, leve + 0.01, 0)], v * s, teinte * 0.7)
				t = t1
	var f := o + Vector3(0, y.call(0.0) + 0.05, 0)
	for s: float in [-1.0, 1.0]:
		var bord := v * s * 0.17 + Vector3(0, -0.17 * pente + 0.03, 0)
		var pts: Array[Vector3] = [f - u * (bout + 0.03) + bord, f + u * (bout + 0.03) + bord, f + u * (bout + 0.03) + Vector3(0, 0.05, 0), f - u * (bout + 0.03) + Vector3(0, 0.05, 0)]
		a.face_vers("bois_sombre", pts, Vector3(0, 1, 0) + v * s, 1.0)


## Hangar : tôle nervurée à faible pente, bandes vitrées, extracteurs et feux rouges.
func _tole(a: Assemblage, b: Dictionary) -> void:
	_bande(a, b, "tole", b["y"] - 0.04, 0.34, 0.26)
	_bande(a, b, "acier_sombre", b["y"] + 0.24, 0.12, 0.40)
	var f := _faite(b)
	var o: Vector3 = f[0] + Vector3(0, 0.36, 0)
	var u: Vector3 = f[1]
	var v: Vector3 = f[2]
	var bout: float = f[3] + 0.22
	var bas: float = f[4] + 0.30
	var pente := 0.20
	var y := func(x: float) -> float: return (bas - absf(x)) * pente
	for s: float in [-1.0, 1.0]:
		var p0: Vector3 = o - u * bout + v * s * bas
		var p1: Vector3 = o + u * bout + v * s * bas
		var h := Vector3(0, y.call(0.0), 0)
		if s > 0.0:
			a.dalle("tole", p0, p1, o + u * bout + h, o - u * bout + h, Vector3(0, -0.07, 0))
		else:
			a.dalle("tole", p1, p0, o - u * bout + h, o + u * bout + h, Vector3(0, -0.07, 0))
		var n := int(bout * 2.0 / 0.36)
		for i in n + 1:
			var g := u * lerpf(-bout + 0.05, bout - 0.05, float(i) / n)
			if i % 9 in [4, 5] and n > 12 and i < n - 2: # bande translucide à la place des nervures
				if i % 9 == 4:
					var c0: Vector3 = o + g + u * 0.18 + v * s * bas * 0.86 + Vector3(0, y.call(bas * 0.86) + 0.03, 0)
					var c1: Vector3 = o + g + u * 0.18 + v * s * bas * 0.16 + Vector3(0, y.call(bas * 0.16) + 0.03, 0)
					a.poutre("fenetre_allumee" if _nuit and _rng.randf() < 0.45 else "vitre", c0, c1, 0.62, 0.05)
				continue
			a.poutre("tole", o + g + v * s * bas + Vector3(0, 0.03, 0), o + g + h + Vector3(0, 0.03, 0), 0.07, 0.06, 1.0)
		# Gouttière et pignon.
		a.poutre("acier_sombre", o - u * bout + v * s * (bas + 0.05) + Vector3(0, -0.03, 0), o + u * bout + v * s * (bas + 0.05) + Vector3(0, -0.03, 0), 0.14, 0.12)
	for t: float in [-1.0, 1.0]:
		var g := o + u * t * (bout - 0.24)
		a.face_vers("tole", [g + v * -bas, g + v * bas, g + Vector3(0, y.call(0.0), 0)], u * t, 0.85)
		a.modele("gyrophare", Transform3D(Basis.IDENTITY, o + u * t * (bout - 0.2) + Vector3(0, y.call(0.0) + 0.02, 0)))
	a.poutre("acier_sombre", o - u * bout + Vector3(0, y.call(0.0) + 0.05, 0), o + u * bout + Vector3(0, y.call(0.0) + 0.05, 0), 0.34, 0.06)
	for t: float in [-0.55, 0.05, 0.6]:
		a.modele("extracteur", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.25), o + u * t * bout + Vector3(0, y.call(0.0) + 0.04, 0)))
	a.modele("gaine", Transform3D(Basis(u, Vector3.UP, u.cross(Vector3.UP)), o + u * -0.2 * bout + v * bas * 0.5 + Vector3(0, y.call(bas * 0.5) - 0.02, 0)))
	a.modele("clim", Transform3D(Basis.IDENTITY, o + u * 0.55 * bout - v * bas * 0.45 + Vector3(0, y.call(bas * 0.45) - 0.03, 0)))


# --- Toits plats ------------------------------------------------------------------------

func _terrasse(a: Assemblage, b: Dictionary) -> void:
	var ville := _biome == "ville"
	var y: float = b["y"]
	var dalle := y + (0.34 if ville else 0.24)
	_bande(a, b, "brique" if ville else "gres", y - 0.04, 0.42 if ville else 0.3, 0.38 if ville else 0.42)
	if ville:
		_bande(a, b, "beton", y - 0.02, 0.10, 0.54)
	# Surface du toit, bornée par les murs.
	for q: Vector2i in b["cases"]:
		var c := Vector3(q.x * C, dalle, q.y * C)
		var x0 := -C / 2.0 if b["cases"].has(q + Vector2i(-1, 0)) else -0.18
		var x1 := C / 2.0 if b["cases"].has(q + Vector2i(1, 0)) else 0.18
		var z0 := -C / 2.0 if b["cases"].has(q + Vector2i(0, -1)) else -0.18
		var z1 := C / 2.0 if b["cases"].has(q + Vector2i(0, 1)) else 0.18
		a.face_vers("bitume" if ville else "terre", [c + Vector3(x0, 0, z0), c + Vector3(x1, 0, z0), c + Vector3(x1, 0, z1), c + Vector3(x0, 0, z1)], Vector3.UP, 1.0)
	var garde := 0.52 if ville else 0.36
	_bande(a, b, "brique" if ville else "gres", dalle - 0.02, garde, 0.30 if ville else 0.38)
	if ville:
		_bande(a, b, "beton", dalle + garde - 0.02, 0.09, 0.44)
	var libres: Array = (b["interieur"] as Array).duplicate()
	var place := func(marge: int) -> Vector3:
		for essai in 30:
			if libres.is_empty():
				return Vector3.INF
			var q: Vector2i = libres[_rng.randi() % libres.size()]
			var bien := true
			for dx in range(-marge, marge + 1):
				for dy in range(-marge, marge + 1):
					bien = bien and libres.has(q + Vector2i(dx, dy))
			if bien:
				for dx in range(-marge, marge + 1):
					for dy in range(-marge, marge + 1):
						libres.erase(q + Vector2i(dx, dy))
				return Vector3(q.x * C, dalle, q.y * C)
		return Vector3.INF
	var quart := func() -> Basis: return Basis(Vector3.UP, _rng.randi() % 4 * PI / 2.0)
	var pieces: Array
	if ville:
		pieces = ["clim", "verriere", "extracteur", "parabole", "clim"] if b["etages"] == 1 else \
			["edicule", "citerne", "clim", "verriere", "gaine", "clim", "antenne", "extracteur", "parabole"]
		if (b["interieur"] as Array).size() < 7:
			pieces = ["clim", "extracteur", "antenne"]
	else:
		pieces = ["jarres", "jarres", "tapis"]
	for nom: String in pieces:
		var gros := nom in ["edicule", "citerne", "gaine", "verriere"]
		var ou: Vector3 = place.call(1 if gros and (b["interieur"] as Array).size() > 15 else 0)
		if ou == Vector3.INF:
			continue
		if nom == "tapis":
			a.boite("tissu_rouge", ou + Vector3(0, 0.012, 0), Vector3(1.0, 0.02, 1.7))
		else:
			a.modele(nom, Transform3D(quart.call(), ou + (Vector3(0, 0, -0.5) if nom == "jarres" else Vector3.ZERO)))
	if ville:
		for q: Vector2i in b["murs"]:
			if _rng.randf() < 0.07 and b["murs"].has(q + Vector2i(1, 0)) and b["murs"].has(q + Vector2i(-1, 0)):
				a.modele("souche_brique", Transform3D(Basis.IDENTITY, Vector3(q.x * C, dalle, q.y * C)))
				break
		_enseigne(b)
	else:
		# Bouts de poutres qui percent la façade.
		var f := _faite(b)
		var n := int(f[3] * 2.0 / 0.8)
		for i in range(1, n):
			for s: float in [-1.0, 1.0]:
				var c: Vector3 = f[0] + f[1] * lerpf(-f[3], f[3], float(i) / n) + f[2] * s * (f[4] - 0.05) + Vector3(0, 0.02, 0)
				a.poutre("bois_sombre", c, c + f[2] * s * 0.42, 0.13, 0.13)


func _police() -> FontFile:
	if _lettrage == null:
		_lettrage = FontFile.new()
		_lettrage.data = FileAccess.get_file_as_bytes("res://polices/barlow_condensed_600.police")
	return _lettrage


## Lanterne à côté de chaque porte d'entrée.
func _lanternes(b: Dictionary) -> void:
	var n := 0
	for q: Vector2i in b["murs"]:
		var p := Vector3i(q.x, q.y, 0)
		if n >= 2 or not Carte.objet(_carte, p) in [Carte.Obj.PORTE, Carte.Obj.PORTE_OUVERTE]:
			continue
		for d: Vector2i in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
			if b["cases"].has(q + d) or not Carte.dans(_carte, p + Vector3i(d.x, d.y, 0)):
				continue
			n += 1
			var a := Assemblage.new()
			var o := Vector3(q.x * C + d.y * 0.72, 1.85, q.y * C + d.x * 0.72) + Vector3(d.x, 0, d.y) * 0.42
			a.boite("acier_sombre", o + Vector3(0, 0.15, 0), Vector3(0.20, 0.04, 0.20))
			a.boite("acier_sombre", o + Vector3(0, -0.14, 0), Vector3(0.16, 0.03, 0.16))
			a.poutre("acier_sombre", o + Vector3(0, 0.19, 0), o + Vector3(-d.x * 0.3, 0.19, -d.y * 0.3), 0.03, 0.03)
			for sx: float in [-0.065, 0.065]:
				for sz: float in [-0.065, 0.065]:
					a.boite("acier_sombre", o + Vector3(sx, 0, sz), Vector3(0.018, 0.27, 0.018))
			a.boite("lampe" if _nuit else "vitre", o, Vector3(0.11, 0.23, 0.11))
			var m := MeshInstance3D.new()
			m.mesh = a.finir()
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(m)
			if _nuit and not Matieres.sobre:
				var l := OmniLight3D.new()
				l.light_specular = 0.3
				l.light_color = Color(1.0, 0.62, 0.28)
				l.light_energy = 2.2
				l.omni_range = 5.0
				l.light_volumetric_fog_energy = 1.0
				l.position = o + Vector3(d.x, 0, d.y) * 0.25
				add_child(l)
			break


## Enseigne au néon au-dessus d'une porte donnant sur la rue.
func _enseigne(b: Dictionary) -> void:
	for q: Vector2i in b["murs"]:
		var p := Vector3i(q.x, q.y, 0)
		if not Carte.objet(_carte, p) in [Carte.Obj.PORTE, Carte.Obj.PORTE_OUVERTE]:
			continue
		for d: Vector2i in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
			if b["cases"].has(q + d) or not Carte.dans(_carte, p + Vector3i(d.x, d.y, 0)):
				continue
			var n := Node3D.new()
			n.position = Vector3(q.x * C, HAUT_MUR + 0.16, q.y * C) + Vector3(d.x, 0, d.y) * 0.36
			n.rotation.y = atan2(d.x, d.y)
			add_child(n)
			var texte: String = ENSEIGNES[_rng.randi() % ENSEIGNES.size()]
			var neon: String = NEONS[_rng.randi() % NEONS.size()]
			var lettres := TextMesh.new()
			lettres.text = texte
			lettres.font = _police()
			lettres.font_size = 40
			lettres.pixel_size = 0.0115
			lettres.depth = 0.05
			lettres.material = Matieres.materiau(neon)
			var l := MeshInstance3D.new()
			l.mesh = lettres
			l.position.z = 0.09
			l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.add_child(l)
			var a := Assemblage.new()
			var large := lettres.get_aabb().size.x + 0.34
			a.boite("acier_sombre", Vector3.ZERO, Vector3(large, 0.56, 0.10))
			for y: float in [-0.255, 0.255]:
				a.boite(neon, Vector3(0, y, 0.07), Vector3(large - 0.06, 0.025, 0.03))
			var fond := MeshInstance3D.new()
			fond.mesh = a.finir()
			n.add_child(fond)
			if _nuit and not Matieres.sobre:
				var lueur := OmniLight3D.new()
				lueur.light_specular = 0.3
				lueur.light_color = Matieres.LUMINEUX[neon][0]
				lueur.light_energy = 1.6
				lueur.omni_range = 5.5
				lueur.light_volumetric_fog_energy = 0.8
				lueur.position = Vector3(0, -0.3, 0.8)
				n.add_child(lueur)
			return
