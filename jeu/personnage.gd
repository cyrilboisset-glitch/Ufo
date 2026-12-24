## Personnage articulé animé par code : soldat, civil ou Arrivant.
## L'avant est l'axe -Z. Les poses changent en douceur.
extends Node3D

const Materiaux := preload("res://scripts/vitrine/materiaux.gd")
const ALIEN_SHADER := preload("res://jeu/alien.gdshader")

const AMBRE := Color(1.0, 0.65, 0.28)

static var _bruit_peau: Texture2D

var camp := 0
var espece := ""
var etat := "repos"
var accroupi := false
var hauteur_tete := 1.9

var _corps := Node3D.new()
var _bassin := Node3D.new()
var _torse := Node3D.new()
var _tete := Node3D.new()
var _art := {} # nom -> Node3D
var _cible := {} # nom -> Vector3 (rotation voulue)
var _peau: ShaderMaterial
var _halo: OmniLight3D
var _flotte := false
var _nuee: Array = []
var _temps := 0.0
var _recul := 0.0
var _choc := 0.0
var _fin_geste := 0.0
var bouche := Node3D.new() # d'où partent les tirs


func creer_humain(tenue: Color, plaques: Color, visiere: Color, civil: bool, armure: String,
		graine: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = graine
	var toile := Materiaux.matiere(tenue, 0.85, 0.0, 13, 3.0)
	var metal := Materiaux.matiere(plaques, 0.3, 0.8, 14, 3.0)
	var teintes := [Color(0.93, 0.74, 0.6), Color(0.78, 0.57, 0.42), Color(0.55, 0.37, 0.26), Color(0.36, 0.23, 0.16)]
	var chair := Materiaux.matiere(teintes[rng.randi() % teintes.size()], 0.6, 0.0, 15, 4.0)
	var lourd := 1.0 + (0.18 if armure == "egide" else (0.08 if armure == "composite" else 0.0))
	_base(0.95)
	for cote: int in [-1, 1]:
		var cuisse := _pivot("jambe%d" % cote, _bassin, Vector3(0.13 * cote, 0, 0))
		_membre(cuisse, 0.1, 0.46, toile)
		var tibia := _pivot("tibia%d" % cote, cuisse, Vector3(0, -0.45, 0))
		_membre(tibia, 0.085, 0.46, toile)
		_boite(Vector3(0.14, 0.09, 0.26), Materiaux.matiere(Color(0.05, 0.05, 0.06), 0.7, 0.1, 16, 4.0),
			Vector3(0, -0.46, -0.05), tibia)
	_capsule(0.2 * lourd, 0.62, toile, Vector3(0, 0.3, 0), _torse)
	if not civil:
		_boite(Vector3(0.42 * lourd, 0.36, 0.3 * lourd), metal, Vector3(0, 0.34, -0.02), _torse)
		_boite(Vector3(0.3, 0.34, 0.14), toile, Vector3(0, 0.33, 0.22), _torse) # sac
		if armure != "treillis":
			for cote: int in [-1, 1]:
				_boite(Vector3(0.2 * lourd, 0.1, 0.24), metal, Vector3(0.27 * cote, 0.52, 0), _torse)
		if armure == "egide":
			_boite(Vector3(0.05, 0.3, 0.02), Materiaux.lumineux(Color(0.3, 0.9, 1.0), 2.5),
				Vector3(0, 0.34, -0.2), _torse)
	_torse.add_child(_tete)
	_tete.position = Vector3(0, 0.66, 0)
	_capsule(0.12, 0.29, chair, Vector3(0, 0.06, 0), _tete)
	if civil:
		_capsule(0.135, 0.22, Materiaux.matiere(Color(0.2, 0.13, 0.08).lerp(Color(0.6, 0.5, 0.3), rng.randf()), 0.8, 0.0, 17, 4.0),
			Vector3(0, 0.14, 0.02), _tete)
	else:
		_capsule(0.155, 0.24, metal, Vector3(0, 0.13, 0.01), _tete)
		_boite(Vector3(0.2, 0.055, 0.03), Materiaux.lumineux(visiere, 2.0), Vector3(0, 0.09, -0.15), _tete)
	for cote: int in [-1, 1]:
		var bras := _pivot("bras%d" % cote, _torse, Vector3(0.28 * cote * lourd, 0.5, 0))
		_membre(bras, 0.07, 0.32, toile)
		var avant := _pivot("avant%d" % cote, bras, Vector3(0, -0.31, 0))
		_membre(avant, 0.062, 0.3, toile)
		_capsule(0.05, 0.11, chair, Vector3(0, -0.31, 0), avant)
	if not civil:
		var arme := Node3D.new()
		_art["avant1"].add_child(arme)
		arme.position = Vector3(-0.02, -0.3, 0)
		arme.rotation.x = -PI / 2
		var acier := Materiaux.matiere(Color(0.09, 0.1, 0.12), 0.35, 0.9, 18, 6.0)
		_boite(Vector3(0.07, 0.11, 0.6), acier, Vector3(0, 0.03, -0.18), arme)
		_boite(Vector3(0.035, 0.035, 0.3), acier, Vector3(0, 0.05, -0.6), arme)
		_boite(Vector3(0.05, 0.16, 0.07), acier, Vector3(0, -0.07, -0.1), arme)
		arme.add_child(bouche)
		bouche.position = Vector3(0, 0.05, -0.78)
	else:
		add_child(bouche)
		bouche.position = Vector3(0, 1.2, -0.3)
	_poser(true)


func creer_alien(nom: String) -> void:
	camp = 1
	espece = nom
	if _bruit_peau == null:
		_bruit_peau = Materiaux.bruit(21, 0.03)
	var couleurs := {
		"sondeur": [Color(0.35, 0.85, 0.75, 0.5), Color(0.2, 1.0, 0.85)],
		"arpenteur": [Color(0.2, 0.62, 0.8, 0.6), Color(0.15, 0.9, 1.0)],
		"carapace": [Color(0.22, 0.28, 0.5, 0.92), Color(0.45, 0.35, 1.0)],
		"echo": [Color(0.55, 0.4, 0.8, 0.45), Color(0.75, 0.45, 1.0)],
		"ravisseur": [Color(0.45, 0.16, 0.4, 0.75), Color(1.0, 0.25, 0.7)],
		"essaim": [Color(0.6, 0.9, 0.2, 0.7), Color(0.7, 1.0, 0.1)],
		"choeur": [Color(0.75, 0.8, 0.95, 0.5), Color(0.7, 0.8, 1.0)],
		"architecte": [Color(0.3, 0.08, 0.45, 0.8), Color(0.85, 0.3, 1.0)],
	}
	_peau = ShaderMaterial.new()
	_peau.shader = ALIEN_SHADER
	_peau.set_shader_parameter("couleur", couleurs[nom][0])
	_peau.set_shader_parameter("lueur", couleurs[nom][1])
	_peau.set_shader_parameter("bruit", _bruit_peau)
	var coeur := Materiaux.lumineux(Color(0.75, 0.3, 1.0), 4.0)
	var yeux := Materiaux.lumineux(Color(1.0, 0.45, 0.3), 5.0)
	match nom:
		"sondeur":
			_flotte = true
			_base(1.3)
			_sphere(0.32, _peau, Vector3.ZERO, _torse)
			_sphere(0.1, yeux, Vector3(0, 0.02, -0.3), _torse)
			for i in 5:
				var a := TAU * i / 5.0
				var t := _pivot("tent%d" % i, _torse, Vector3(cos(a) * 0.16, -0.22, sin(a) * 0.16))
				_membre(t, 0.04, 0.6, _peau)
			hauteur_tete = 1.9
		"arpenteur", "echo", "ravisseur":
			var grand := 1.12 if nom == "ravisseur" else 1.0
			_base(1.05 * grand)
			for cote: int in [-1, 1]:
				var cuisse := _pivot("jambe%d" % cote, _bassin, Vector3(0.16 * cote, 0, 0))
				_membre(cuisse, 0.08, 0.55 * grand, _peau)
				var tibia := _pivot("tibia%d" % cote, cuisse, Vector3(0, -0.53 * grand, 0))
				_membre(tibia, 0.055, 0.55 * grand, _peau)
			_capsule(0.19 * grand, 0.75, _peau, Vector3(0, 0.34, 0), _torse)
			_capsule(0.065, 0.3, coeur, Vector3(0, 0.34, -0.02), _torse)
			_torse.add_child(_tete)
			_tete.position = Vector3(0, 0.82, -0.08)
			var crane := _capsule(0.14, 0.5, _peau, Vector3(0, 0.05, 0.02), _tete)
			crane.rotation.x = 1.15
			for cote: int in [-1, 1]:
				_sphere(0.035, yeux, Vector3(0.07 * cote, 0.07, -0.2), _tete)
			for cote: int in [-1, 1]:
				var bras := _pivot("bras%d" % cote, _torse, Vector3(0.25 * cote, 0.62, 0))
				_membre(bras, 0.05, 0.48 * grand, _peau)
				var avant := _pivot("avant%d" % cote, bras, Vector3(0, -0.47 * grand, 0))
				_membre(avant, 0.042, 0.46 * grand, _peau)
				if nom == "ravisseur":
					var crochet := _capsule(0.035, 0.34, coeur, Vector3(0, -0.55, -0.1), avant)
					crochet.rotation.x = 0.9
			if nom == "echo":
				for i in 5:
					var voile := _capsule(0.03, 0.55, _peau, Vector3((i - 2) * 0.11, 0.3, 0.1), _tete)
					voile.rotation = Vector3(0.7, 0, (i - 2) * -0.28)
			hauteur_tete = 2.3 * grand
			if nom != "ravisseur":
				_art["avant1"].add_child(bouche)
				bouche.position = Vector3(0, -0.5, 0)
				_capsule(0.07, 0.3, coeur, Vector3(0, -0.42, 0), _art["avant1"])
		"carapace":
			_base(0.95)
			for cote: int in [-1, 1]:
				var cuisse := _pivot("jambe%d" % cote, _bassin, Vector3(0.3 * cote, 0, 0))
				_membre(cuisse, 0.17, 0.5, _peau)
				var tibia := _pivot("tibia%d" % cote, cuisse, Vector3(0, -0.46, 0))
				_membre(tibia, 0.14, 0.48, _peau)
			_capsule(0.45, 1.05, _peau, Vector3(0, 0.35, 0), _torse)
			var plaque := Materiaux.matiere(Color(0.16, 0.14, 0.24), 0.25, 0.7, 19, 2.0)
			_boite(Vector3(0.85, 0.75, 0.18), plaque, Vector3(0, 0.4, -0.45), _torse)
			_boite(Vector3(0.55, 0.3, 0.2), plaque, Vector3(0, 0.88, -0.35), _torse)
			_torse.add_child(_tete)
			_tete.position = Vector3(0, 0.82, -0.3)
			_sphere(0.17, _peau, Vector3.ZERO, _tete)
			_boite(Vector3(0.22, 0.045, 0.03), yeux, Vector3(0, 0, -0.18), _tete)
			for cote: int in [-1, 1]:
				var bras := _pivot("bras%d" % cote, _torse, Vector3(0.56 * cote, 0.65, -0.05))
				_membre(bras, 0.15, 0.45, _peau)
				var avant := _pivot("avant%d" % cote, bras, Vector3(0, -0.44, 0))
				_membre(avant, 0.13, 0.42, _peau)
				for i in 2:
					var pince := _capsule(0.045, 0.34, plaque, Vector3((i - 0.5) * 0.14, -0.55, -0.06), avant)
					pince.rotation.x = 0.4
			hauteur_tete = 2.2
		"essaim":
			_flotte = true
			_base(0.9)
			var rng := RandomNumberGenerator.new()
			rng.seed = 5
			for i in 42:
				var p := Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.7, 0.8), rng.randf_range(-0.6, 0.6))
				var insecte := _sphere(rng.randf_range(0.03, 0.08), _peau if i % 3 else Materiaux.lumineux(Color(0.75, 1.0, 0.2), 3.0), p, _torse)
				_nuee.append([insecte, p, rng.randf_range(2.0, 6.0), rng.randf() * TAU])
			hauteur_tete = 1.9
		"choeur":
			_flotte = true
			_base(1.0)
			var robe := CylinderMesh.new()
			robe.top_radius = 0.16
			robe.bottom_radius = 0.45
			robe.height = 1.1
			_maillage(robe, _peau, Vector3(0, -0.1, 0), _torse)
			for i in 3:
				var x := (i - 1) * 0.3
				_sphere(0.15, _peau, Vector3(x, 0.72 - absf(x) * 0.4, 0), _torse)
				_sphere(0.04, yeux, Vector3(x, 0.72 - absf(x) * 0.4, -0.15), _torse)
			var anneau := TorusMesh.new()
			anneau.inner_radius = 0.52
			anneau.outer_radius = 0.56
			_maillage(anneau, coeur, Vector3(0, 0.5, 0), _torse)
			hauteur_tete = 2.3
		"architecte":
			_flotte = true
			_base(1.35)
			_capsule(0.34, 1.35, _peau, Vector3(0, 0.25, 0), _torse)
			_capsule(0.11, 0.55, coeur, Vector3(0, 0.3, -0.05), _torse)
			_torse.add_child(_tete)
			_tete.position = Vector3(0, 1.1, 0)
			_sphere(0.24, _peau, Vector3.ZERO, _tete)
			for i in 9:
				var a := TAU * i / 9.0
				var pointe := CylinderMesh.new()
				pointe.top_radius = 0.0
				pointe.bottom_radius = 0.05
				pointe.height = 0.45
				var m := _maillage(pointe, coeur, Vector3(cos(a) * 0.25, 0.25, sin(a) * 0.25), _tete)
				m.rotation = Vector3(sin(a) * 0.5, 0, -cos(a) * 0.5)
			for cote: int in [-1, 1]:
				_sphere(0.05, yeux, Vector3(0.09 * cote, 0.02, -0.22), _tete)
				var bras := _pivot("bras%d" % cote, _torse, Vector3(0.45 * cote, 0.75, 0))
				_membre(bras, 0.07, 0.62, _peau)
				var avant := _pivot("avant%d" % cote, bras, Vector3(0, -0.6, 0))
				_membre(avant, 0.05, 0.6, _peau)
			hauteur_tete = 3.0
	if bouche.get_parent() == null:
		_torse.add_child(bouche)
		bouche.position = Vector3(0, 0.35, -0.55)
	_halo = OmniLight3D.new()
	_halo.light_color = couleurs[nom][1]
	_halo.light_energy = 0.8
	_halo.omni_range = 3.5
	_halo.position = Vector3(0, 1.3, 0)
	add_child(_halo)
	_poser(true)


func _base(hauteur: float) -> void:
	add_child(_corps)
	_corps.add_child(_bassin)
	_bassin.position.y = hauteur
	_bassin.set_meta("y", hauteur)
	_bassin.add_child(_torse)


func _pivot(nom: String, parent: Node3D, position_: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = position_
	parent.add_child(n)
	_art[nom] = n
	return n


func _maillage(mesh: Mesh, matiere: Material, position_: Vector3, parent: Node3D) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = matiere
	m.position = position_
	parent.add_child(m)
	return m


func _membre(parent: Node3D, rayon: float, longueur: float, matiere: Material) -> MeshInstance3D:
	return _capsule(rayon, longueur + rayon, matiere, Vector3(0, -longueur / 2.0, 0), parent)


func _capsule(rayon: float, hauteur: float, matiere: Material, position_: Vector3, parent: Node3D) -> MeshInstance3D:
	var m := CapsuleMesh.new()
	m.radius = rayon
	m.height = maxf(hauteur, rayon * 2.0)
	m.radial_segments = 12
	m.rings = 4
	return _maillage(m, matiere, position_, parent)


func _sphere(rayon: float, matiere: Material, position_: Vector3, parent: Node3D) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = rayon
	m.height = rayon * 2.0
	m.radial_segments = 12
	m.rings = 6
	return _maillage(m, matiere, position_, parent)


func _boite(taille: Vector3, matiere: Material, position_: Vector3, parent: Node3D) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = taille
	return _maillage(m, matiere, position_, parent)


# --- Animation ---------------------------------------------------------------

## Joue un geste passager (tir, recharge, soin) puis revient au repos.
func geste(nom: String, duree: float) -> void:
	etat = nom
	_fin_geste = duree
	if nom == "tir":
		_recul = 1.0


func toucher() -> void:
	_choc = 1.0


func mourir(dissoudre: bool) -> void:
	etat = "mort"
	if dissoudre and _peau:
		var t := create_tween()
		t.tween_method(func(v: float) -> void: _peau.set_shader_parameter("dissolution", v), 0.0, 1.0, 1.1)
		if _halo:
			t.parallel().tween_property(_halo, "light_energy", 0.0, 1.1)
		t.tween_callback(hide)


func _vise(nom: String, x: float, y: float = 0.0, z: float = 0.0) -> void:
	_cible[nom] = Vector3(x, y, z)


## Rotations voulues pour la pose en cours. + autour de X = vers l'avant.
func _poser(immediat: bool) -> void:
	var allonge := etat in ["mort", "a_terre"]
	var balancier := sin(_temps * 9.0)
	var marche := etat in ["marche", "course"]
	var ampleur := 0.9 if etat == "course" else 0.6
	var bas := accroupi and not allonge and not _flotte
	for cote: int in [-1, 1]:
		var cuisse := 0.0
		var tibia := 0.0
		if bas:
			cuisse = 1.35 if cote < 0 else 0.35
			tibia = -1.9 if cote < 0 else -1.45
		if marche:
			var b := balancier * cote
			cuisse += b * ampleur * (0.5 if bas else 1.0)
			tibia -= maxf(0.0, -cos(_temps * 9.0) * cote) * ampleur
		_vise("jambe%d" % cote, cuisse)
		_vise("tibia%d" % cote, tibia)
	if camp == 1:
		for cote: int in [-1, 1]:
			var bras := 0.25 + (balancier * -cote * 0.5 if marche else sin(_temps * 1.7 + cote) * 0.07)
			var coude := 0.5
			if etat == "tir" and cote > 0:
				bras = 1.45
				coude = 0.1
			if espece in ["carapace", "ravisseur"] and etat == "tir":
				bras = 2.0 - _recul * 1.3
				coude = 0.6
			if etat == "saisie":
				bras = 1.3
				coude = 1.2
			_vise("bras%d" % cote, bras, 0, 0.12 * cote)
			_vise("avant%d" % cote, coude)
		for i in 5:
			_vise("tent%d" % i, sin(_temps * 3.0 + i) * 0.35, 0, cos(_temps * 2.3 + i * 2) * 0.3)
	else:
		# Fusil tenu à deux mains ; les civils lèvent les bras en courant.
		var civil := camp == 2
		var droit := 0.35
		var coude_d := 1.2
		var gauche := 0.9
		var coude_g := 0.85
		if civil:
			droit = balancier * 0.6 if marche else 0.1
			gauche = -balancier * 0.6 if marche else 0.1
			coude_d = 0.3
			coude_g = 0.3
		elif etat == "tir":
			droit = 1.0 - _recul * 0.18
			coude_d = 0.62 + _recul * 0.25
			gauche = 1.35
			coude_g = 0.3
		elif etat == "recharge":
			droit = 0.5
			coude_d = 1.1
			gauche = 0.55 + sin(_temps * 14.0) * 0.25
			coude_g = 1.5
		elif etat == "soin":
			gauche = 1.1
			coude_g = 0.9
			droit = 1.1
			coude_d = 0.9
		elif marche:
			droit += balancier * 0.08
			gauche += balancier * 0.08
		_vise("bras1", droit, 0, 0.1)
		_vise("avant1", coude_d, 0, -0.1)
		_vise("bras-1", gauche, -0.5, -0.1)
		_vise("avant-1", coude_g, -0.35, 0)
	if immediat:
		for nom: String in _cible:
			if _art.has(nom):
				_art[nom].rotation = _cible[nom]


func _process(delta: float) -> void:
	if not visible:
		return
	_temps += delta
	_recul = move_toward(_recul, 0.0, delta * 6.0)
	_choc = move_toward(_choc, 0.0, delta * 3.5)
	if _fin_geste > 0.0:
		_fin_geste -= delta
		if _fin_geste <= 0.0 and etat in ["tir", "recharge", "soin", "saisie"]:
			etat = "repos"
	_poser(false)
	var k := minf(1.0, delta * 12.0)
	for nom: String in _cible:
		if _art.has(nom):
			var n: Node3D = _art[nom]
			n.rotation = n.rotation.lerp(_cible[nom], k)

	var hauteur: float = _bassin.get_meta("y")
	var y := hauteur + sin(_temps * 2.0) * 0.012
	var penche := Vector3(-0.08 if camp == 0 else -0.14, 0, 0)
	if accroupi and not _flotte:
		y = hauteur * 0.62
		penche.x = -0.32
	if etat in ["marche", "course"]:
		y += absf(cos(_temps * 9.0)) * 0.05
		penche.x -= 0.12 if etat == "course" else 0.03
	if _flotte:
		y = hauteur + sin(_temps * 2.2) * 0.09
	_bassin.position.y = lerpf(_bassin.position.y, y, k)
	penche.x += _choc * 0.35
	penche.z = sin(_temps * 40.0) * _choc * 0.06
	_torse.rotation = _torse.rotation.lerp(penche, k)

	var chute := Vector3.ZERO
	var sol := 0.0
	if etat in ["mort", "a_terre"]:
		chute.x = PI / 2.0 - 0.06
		sol = 0.18
	_corps.rotation = _corps.rotation.lerp(chute, minf(1.0, delta * 7.0))
	_corps.position.y = lerpf(_corps.position.y, sol, k)

	for i: Array in _nuee:
		var p: Vector3 = i[1]
		var t: float = _temps * i[2] + i[3]
		(i[0] as Node3D).position = p + Vector3(sin(t), sin(t * 1.3), cos(t * 0.8)) * 0.16
	if _halo and etat != "mort":
		_halo.light_energy = 0.7 + 0.5 * sin(_temps * 2.4)
