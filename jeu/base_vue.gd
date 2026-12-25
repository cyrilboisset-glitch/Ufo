## Base en 3D vue en coupe : une salle par case, avec son personnel.
extends Node3D

signal case_cliquee(case_: Vector2i)

const Materiaux := preload("res://scripts/vitrine/materiaux.gd")
const Personnage := preload("res://jeu/personnage.gd")
const Matieres := preload("res://jeu/matieres.gd")
const Decors := preload("res://jeu/decors.gd")
const Donnees := preload("res://regles/donnees.gd")
const Campagne := preload("res://regles/campagne.gd")

const T := 6.0 # côté d'une salle
const AMBRE := Color(1.0, 0.68, 0.35)
const CYAN := Color(0.3, 0.9, 1.0)

var campagne: RefCounted
var base: Dictionary = {}
var camera := Camera3D.new()

var _salles := Node3D.new()
var _gens: Array = [] # [personnage, centre, but, attente]
var _rng := RandomNumberGenerator.new()
# Un peu devant le centre : la base monte à l'écran et laisse la place aux boutons.
var _cible := Vector3(3 * T, 0, 2.7 * T)
var _distance := 35.0
var _angle := 0.0
var _doigts := {}
var _appui := Vector2.ZERO
var _glisse := false
var _selection := MeshInstance3D.new()
var _etat := ""


func _ready() -> void:
	_rng.seed = 5
	var monde := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.025, 0.04)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.52, 0.72)
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.3 if RenderingServer.get_current_rendering_method() != "gl_compatibility" else 1.25
	env.glow_enabled = true
	env.glow_bloom = 0.05
	env.ssao_enabled = RenderingServer.get_current_rendering_method() == "forward_plus"
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.05
	monde.environment = env
	add_child(monde)
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-60, -25, 0)
	soleil.light_energy = 0.85
	soleil.light_color = Color(0.85, 0.9, 1.0)
	soleil.shadow_enabled = not OS.has_feature("web")
	add_child(soleil)
	add_child(_salles)
	camera.fov = 45
	add_child(camera)
	var t := TorusMesh.new()
	t.inner_radius = 2.9
	t.outer_radius = 3.15
	t.rings = 4
	t.ring_segments = 4
	_selection.mesh = t
	_selection.material_override = Materiaux.lumineux(AMBRE, 2.0)
	_selection.rotation.y = PI / 4
	_selection.visible = false
	add_child(_selection)
	_placer()


## Reconstruit la base si elle a changé (salle ajoutée, terminée, démolie).
func montrer(campagne_: RefCounted, base_: Dictionary) -> void:
	campagne = campagne_
	base = base_
	var etat := "%d %s %d %d %d %d" % [base["id"], str(base["cases"]), campagne.appareils_de(base["id"]).size(),
		campagne.s["scientifiques"], campagne.s["ingenieurs"], campagne.s["soldats"].size()]
	if etat == _etat:
		return
	_etat = etat
	for n in _salles.get_children():
		n.queue_free()
	_gens.clear()
	var reliees := Campagne.connectees(base)
	_creer_roche(reliees)
	var appareils: Array = campagne.appareils_de(base["id"])
	for y in 5:
		for x in 7:
			var c := Vector2i(x, y)
			var centre := Vector3(x * T, 0, y * T)
			if base["cases"].has(c):
				_salle(c, centre, base["cases"][c], appareils)
			else:
				var voisine := false
				for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					voisine = voisine or reliees.has(c + d)
				if voisine:
					# Emplacement libre : quatre équerres au sol, plus discrètes qu'un cadre entier.
					var marque := Materiaux.lumineux(Color(0.2, 0.5, 0.7), 0.8)
					for sx: float in [-1.0, 1.0]:
						for sz: float in [-1.0, 1.0]:
							var coin := centre + Vector3(sx * T * 0.36, 0.1, sz * T * 0.36)
							_boite(_salles, Vector3(0.9, 0.05, 0.09), marque, coin - Vector3(sx * 0.45, 0, 0))
							_boite(_salles, Vector3(0.09, 0.05, 0.9), marque, coin - Vector3(0, 0, sz * 0.45))
					_texte(centre + Vector3(0, 0.3, 0), "+", Color(0.4, 0.8, 1.0, 0.85), 110)


func selectionner(c: Vector2i) -> void:
	_selection.visible = c.x >= 0
	_selection.position = Vector3(c.x * T, 0.1, c.y * T)


func _salle(c: Vector2i, centre: Vector3, salle: Dictionary, appareils: Array) -> void:
	var type: String = salle["type"]
	var def: Dictionary = Donnees.lire("batiments")[type]
	var n := Node3D.new()
	n.position = centre
	_salles.add_child(n)
	var sol := Matieres.materiau("tole")
	var mur := Matieres.materiau("blindage")
	var liseré := Matieres.materiau("cristal")
	_boite(n, Vector3(T - 0.15, 0.3, T - 0.15), sol, Vector3(0, -0.15, 0))
	# Coupe : les murs du fond sont hauts, ceux de devant à peine marqués.
	for d: Array in [[Vector2i(0, -1), Vector3(0, 0, -1), 2.2], [Vector2i(-1, 0), Vector3(-1, 0, 0), 1.4],
			[Vector2i(1, 0), Vector3(1, 0, 0), 1.4], [Vector2i(0, 1), Vector3(0, 0, 1), 0.3]]:
		var ouvert: bool = base["cases"].has(c + d[0])
		var long := Vector3(0.18, d[2], T - 0.15) if d[1].x != 0 else Vector3(T - 0.15, d[2], 0.18)
		var position_: Vector3 = d[1] * (T / 2.0 - 0.12) + Vector3(0, d[2] / 2.0, 0)
		if not ouvert:
			_boite(n, long, mur, position_)
			if d[2] > 1.0:
				var filet := Vector3(long.x * 1.04 if d[1].x != 0 else long.x, 0.05, long.z if d[1].x != 0 else long.z * 1.04)
				_boite(n, filet, liseré, position_ + Vector3(0, d[2] / 2.0 - 0.18, 0))
			continue
		for s: float in [-1.0, 1.0]:
			var morceau := long
			var decal := Vector3.ZERO
			if d[1].x != 0:
				morceau.z = 1.8
				decal.z = s * (T / 2.0 - 1.0)
			else:
				morceau.x = 1.8
				decal.x = s * (T / 2.0 - 1.0)
			_boite(n, morceau, mur, position_ + decal)
	var lumiere := OmniLight3D.new()
	lumiere.position = Vector3(0, 2.6, 0)
	lumiere.omni_range = 6.5
	lumiere.light_energy = 2.3
	lumiere.light_color = AMBRE if type in ["quartiers", "atelier", "entrepot"] else Color(0.7, 0.85, 1.0)
	n.add_child(lumiere)
	if salle["reste"] > 0:
		var jaune := Matieres.materiau("peint_jaune")
		for x: float in [-2.0, 2.0]:
			for z: float in [-2.0, 2.0]:
				_boite(n, Vector3(0.12, 2.0, 0.12), jaune, Vector3(x, 1.0, z))
			_boite(n, Vector3(0.1, 0.1, 4.1), jaune, Vector3(x, 1.9, 0))
		_texte(centre + Vector3(0, 2.6, 0), "%s\ntravaux : %d j" % [def["nom"], salle["reste"]], AMBRE, 56)
		Decors.poser(n, "pile_caisses", Vector3(-1.2, 0, -0.4), 0.4)
		Decors.poser(n, "debris", Vector3(0.6, 0.02, 0.9), 1.0, 1.6)
		_habiter(centre, 2, Color(0.75, 0.55, 0.1))
		return
	_texte(centre + Vector3(0, 2.7, -T * 0.32), def["nom"], Color(0.85, 0.93, 1.0), 52)
	var metal := Matieres.materiau("acier_sombre")
	var ecran := Matieres.materiau("ecran")
	var rng := RandomNumberGenerator.new()
	rng.seed = c.x * 31 + c.y + 3
	match type:
		"puits":
			var t := TorusMesh.new()
			t.inner_radius = 1.5
			t.outer_radius = 1.8
			var m := MeshInstance3D.new()
			m.mesh = t
			m.material_override = metal
			m.position.y = 0.1
			m.scale.y = 0.4
			n.add_child(m)
			_boite(n, Vector3(1.9, 0.1, 1.9), Matieres.materiau("tole"), Vector3(0, 0.08, 0))
			_boite(n, Vector3(1.5, 0.02, 0.12), Matieres.materiau("lampe"), Vector3(0, 0.14, 0.7))
			for x: float in [-1.1, 1.1]:
				_boite(n, Vector3(0.14, 3.0, 0.14), metal, Vector3(x, 1.5, -0.9))
				_boite(n, Vector3(0.05, 2.6, 0.02), Matieres.materiau("cristal"), Vector3(x, 1.5, -0.82))
		"quartiers":
			for i in 3:
				for cote: float in [-1.0, 1.0]:
					var z := -1.8 + i * 1.5
					_boite(n, Vector3(1.9, 0.16, 0.9), metal, Vector3(cote * 1.7, 0.3, z))
					for x: float in [-0.9, 0.9]:
						_boite(n, Vector3(0.08, 0.75, 0.9), metal, Vector3(cote * 1.7 + x, 0.38, z))
					_boite(n, Vector3(1.66, 0.16, 0.78), Matieres.materiau("tissu_bleu"), Vector3(cote * 1.7, 0.45, z))
					_boite(n, Vector3(0.4, 0.12, 0.6), Matieres.materiau("tissu"), Vector3(cote * 2.3, 0.57, z))
			Decors.poser(n, "armoire", Vector3(0, 0, -2.3), PI, 0.9)
			_boite(n, Vector3(0.9, 0.08, 1.5), Matieres.materiau("bois"), Vector3(0, 0.62, 0.9))
			_boite(n, Vector3(0.12, 0.6, 1.1), metal, Vector3(0, 0.3, 0.9))
			_habiter(centre, mini(5, ceili(campagne.s["soldats"].size() / 4.0)), Color(0.19, 0.24, 0.2), true)
		"laboratoire":
			for i in 3:
				Decors.poser(n, "console", Vector3(-1.8 + i * 1.8, 0, -2.0), PI)
			for x: float in [-1.8, 1.8]:
				_boite(n, Vector3(1.3, 0.2, 1.3), metal, Vector3(x, 0.1, 1.0))
				_boite(n, Vector3(1.3, 0.16, 1.3), metal, Vector3(x, 2.1, 1.0))
				var tube := CylinderMesh.new()
				tube.top_radius = 0.5
				tube.bottom_radius = 0.5
				tube.height = 1.9
				var m := MeshInstance3D.new()
				m.mesh = tube
				var verre := StandardMaterial3D.new()
				verre.albedo_color = Color(0.3, 0.9, 0.8, 0.22)
				verre.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				verre.roughness = 0.05
				verre.metallic = 0.5
				verre.emission_enabled = true
				verre.emission = Color(0.1, 0.6, 0.5)
				verre.emission_energy_multiplier = 0.6
				m.material_override = verre
				m.position = Vector3(x, 1.14, 1.0)
				n.add_child(m)
				Decors.poser(n, "organe_1" if x < 0 else "organe_2", Vector3(x, 0.25, 1.0), rng.randf() * TAU, 0.55)
			_habiter(centre, mini(4, ceili(campagne.s["scientifiques"] / 8.0)), Color(0.85, 0.88, 0.92))
		"atelier":
			Decors.poser(n, "console", Vector3(-1.8, 0, -2.0), PI)
			_boite(n, Vector3(2.6, 0.1, 1.2), Matieres.materiau("acier"), Vector3(-1.2, 0.85, -0.3))
			for x: float in [-2.35, -0.05]:
				_boite(n, Vector3(0.12, 0.85, 1.1), metal, Vector3(x, 0.42, -0.3))
			_boite(n, Vector3(0.5, 0.2, 0.4), Matieres.materiau("peint_rouge"), Vector3(-1.7, 1.0, -0.3))
			# Bras de montage.
			_boite(n, Vector3(0.5, 0.4, 0.5), metal, Vector3(1.8, 0.2, -1.4))
			var bas := _boite(n, Vector3(0.24, 1.5, 0.24), Matieres.mobile("peint_jaune"), Vector3(1.65, 1.05, -1.4))
			bas.rotation.z = 0.2
			var haut := _boite(n, Vector3(1.5, 0.18, 0.18), Matieres.mobile("peint_jaune"), Vector3(0.95, 1.86, -1.4))
			haut.rotation.z = 0.14
			_boite(n, Vector3(0.12, 0.34, 0.12), metal, Vector3(0.26, 1.6, -1.4))
			Decors.poser(n, "epave", Vector3(1.4, 0, 1.1), 0.7)
			Decors.poser(n, "barils", Vector3(-2.0, 0, 1.6), 1.6)
			_habiter(centre, mini(4, ceili(campagne.s["ingenieurs"] / 7.0)), Color(0.85, 0.5, 0.1))
		"entrepot":
			# Rayonnages au fond, palettes rangées devant.
			for i in 3:
				Decors.poser(n, "etagere", Vector3(-1.75 + i * 1.75, 0, -2.35), 0.0, 1.05)
			for i in 6:
				var p := Vector3(-1.9 + (i % 3) * 1.9, 0, -0.6 + (i / 3) * 1.7)
				var quoi: String = ["caisses_mili", "pile_caisses", "barils", "cartons", "groupe", "caisses_mili"][(i + c.x) % 6]
				Decors.poser(n, quoi, p, rng.randf_range(-0.2, 0.2), rng.randf_range(0.95, 1.1))
			_habiter(centre, 1, Color(0.3, 0.3, 0.35))
		"hangar":
			var rang := 0
			for autre: Vector2i in base["cases"]:
				if base["cases"][autre]["type"] == "hangar" and base["cases"][autre]["reste"] <= 0 \
						and (autre.y < c.y or (autre.y == c.y and autre.x < c.x)):
					rang += 1
			# Marquage au sol du poste de stationnement.
			for x: float in [-2.3, 2.3]:
				_boite(n, Vector3(0.1, 0.02, 4.6), Matieres.materiau("peint_jaune"), Vector3(x, 0.01, 0))
			if rang < appareils.size():
				var a: Dictionary = appareils[rang]
				if a["etat"] == "au_sol":
					_avion(n, a["type"])
					_texte(centre + Vector3(0, 0.4, T * 0.14), a["nom"], Color.WHITE, 36)
				else:
					_texte(centre + Vector3(0, 1.0, 0), "%s\nen vol" % a["nom"], AMBRE, 44)
			_habiter(centre, 1, Color(0.85, 0.5, 0.1))
		"radar":
			_boite(n, Vector3(1.6, 0.8, 1.6), metal, Vector3(0, 0.4, -1.0))
			var parabole := SphereMesh.new()
			parabole.radius = 1.3
			parabole.height = 0.7
			parabole.is_hemisphere = true
			var m := MeshInstance3D.new()
			m.mesh = parabole
			var blanc := Matieres.mobile("peint_blanc").duplicate() as StandardMaterial3D
			blanc.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.material_override = blanc
			m.position = Vector3(0, 1.6, -1.0)
			m.rotation.x = 2.3
			n.add_child(m)
			m.create_tween().set_loops().tween_property(m, "rotation:y", TAU, 6.0).from(0.0)
			for i in 2:
				Decors.poser(n, "console", Vector3(-1.6 + i * 3.2, 0, 1.2), 0.0)
			Decors.poser(n, "armoire", Vector3(-2.0, 0, -2.2), PI)
			Decors.poser(n, "armoire", Vector3(2.0, 0, -2.2), PI)
			_habiter(centre, 2, Color(0.3, 0.4, 0.6))
		"confinement":
			for x: float in [-1.5, 1.5]:
				var verre := StandardMaterial3D.new()
				verre.albedo_color = Color(0.5, 0.7, 1.0, 0.14)
				verre.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				verre.roughness = 0.04
				verre.metallic = 0.6
				_boite(n, Vector3(2.2, 2.0, 2.2), verre, Vector3(x, 1.0, -1.0))
				_boite(n, Vector3(2.3, 0.1, 2.3), Matieres.materiau("veine"), Vector3(x, 0.05, -1.0))
				for sx: float in [-1.1, 1.1]:
					for sz: float in [-2.1, 0.1]:
						_boite(n, Vector3(0.12, 2.1, 0.12), metal, Vector3(x + sx, 1.05, sz))
				_boite(n, Vector3(2.34, 0.14, 2.34), metal, Vector3(x, 2.1, -1.0)).transparency = 0.55
			var k := 0
			for espece: String in campagne.s["specimens"].slice(0, 2):
				var alien := Personnage.new()
				n.add_child(alien)
				alien.creer_alien(espece)
				alien.position = Vector3(-1.5 + k * 3.0, 0, -1.0)
				alien.scale = Vector3.ONE * 0.7
				alien.rotation.y = PI
				k += 1
			Decors.poser(n, "console", Vector3(0, 0, 1.6))
			_habiter(centre, 1, Color(0.85, 0.88, 0.92))
		"tourelle":
			_boite(n, Vector3(2.4, 0.3, 2.4), Matieres.materiau("beton"), Vector3(0, 0.15, 0))
			Decors.poser(n, "tourelle", Vector3(0, 0.3, 0), PI, 1.6)
			Decors.poser(n, "barils", Vector3(-2.0, 0, -1.8), 0.5)


## La base est creusée dans la montagne : la roche monte entre les salles et tout autour, et
## s'abaisse devant elles pour ne rien cacher. Un seul maillage, éclairé par les salles.
func _creer_roche(reliees: Dictionary) -> void:
	var relief := FastNoiseLite.new()
	relief.seed = 17
	relief.frequency = 0.09
	relief.fractal_octaves = 4
	const PAS := 0.75
	const X0 := -3.0 * T
	const Z0 := -2.5 * T
	var nx := int(12.0 * T / PAS)
	var nz := int(9.5 * T / PAS)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in nz + 1:
		for i in nx + 1:
			var x := X0 + i * PAS
			var z := Z0 + j * PAS
			var haut := _hauteur_roche(x, z, reliees, relief)
			# La couleur fonce avec la profondeur et loin des salles.
			var loin := clampf(maxf(absf(x - 3.0 * T) / (5.0 * T), absf(z - 2.0 * T) / (4.4 * T)), 0.0, 1.0)
			var ton := lerpf(0.62, 0.16, loin * loin) * (0.85 + relief.get_noise_2d(x * 5.0, z * 5.0) * 0.5)
			st.set_color(Color(ton, ton * 0.98, ton * 0.95))
			st.add_vertex(Vector3(x, haut, z))
	for j in nz:
		for i in nx:
			var a := j * (nx + 1) + i
			for k: int in [a, a + 1, a + nx + 1, a + 1, a + nx + 2, a + nx + 1]:
				st.add_index(k)
	st.generate_normals()
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	var roche := Matieres.materiau("roche").duplicate() as StandardMaterial3D
	roche.vertex_color_use_as_albedo = true
	m.material_override = roche
	_salles.add_child(m)


func _hauteur_roche(x: float, z: float, reliees: Dictionary, relief: FastNoiseLite) -> float:
	var haut := 2.6 + relief.get_noise_2d(x, z) * 3.4 + maxf(0.0, 0.5 * T - z) * 0.16
	haut += maxf(0.0, maxf(-0.6 * T - x, x - 6.6 * T)) * 0.22
	for c: Vector2i in base["cases"]:
		var dx := absf(x - c.x * T) - T / 2.0
		var dz := z - c.y * T
		var bord := maxf(dx, absf(dz) - T / 2.0)
		if bord < 0.35:
			return -0.8 # sous le plancher de la salle
		# Devant une salle, la roche reste basse : on la regarde de ce côté.
		if dz > 0.0 and dx < 1.5:
			haut = minf(haut, 0.05 + maxf(0.0, dz - T / 2.0 - 1.0) * 0.5 + maxf(0.0, dx) * 0.8)
		haut = minf(haut, 1.5 + bord * 0.55 + relief.get_noise_2d(x * 2.0, z * 2.0) * 0.8)
	for y in 5:
		for x_ in 7:
			var c := Vector2i(x_, y)
			if base["cases"].has(c):
				continue
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if reliees.has(c + d):
					# Emplacement prêt à creuser : une alvéole à fond plat.
					var bord := maxf(absf(x - c.x * T), absf(z - c.y * T)) - T * 0.42
					haut = minf(haut, maxf(0.0, bord) * 1.6 + relief.get_noise_2d(x * 6.0, z * 6.0) * 0.12)
					break
	return haut


func _avion(n: Node3D, type: String) -> void:
	var echelle: float = {"albatros": 0.56, "faucon": 0.8, "gerfaut": 0.82}.get(type, 0.75)
	Decors.poser(n, type if type in ["albatros", "faucon", "gerfaut"] else "faucon", Vector3.ZERO, 0.0, echelle)


func _habiter(centre: Vector3, nombre: int, tenue: Color, soldat: bool = false) -> void:
	for i in nombre:
		var p := Personnage.new()
		p.camp = 2
		_salles.add_child(p)
		if soldat:
			p.camp = 0
			p.creer_humain(tenue, Color(0.22, 0.27, 0.24), AMBRE, false, "treillis", _rng.randi())
			p.au_repos()
		else:
			p.creer_humain(tenue, tenue, AMBRE, true, "", _rng.randi())
		p.scale = Vector3.ONE * 0.8
		var depart := centre + Vector3(_rng.randf_range(-2.2, 2.2), 0, _rng.randf_range(-0.6, 2.2))
		p.position = depart
		_gens.append([p, centre, depart, _rng.randf_range(0.0, 3.0)])


func _boite(parent: Node3D, taille: Vector3, matiere: Material, position_: Vector3) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = taille
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = matiere
	m.position = position_
	parent.add_child(m)
	return m


func _texte(position_: Vector3, contenu: String, couleur: Color, taille: int) -> void:
	var l := Label3D.new()
	l.text = contenu
	l.modulate = couleur
	l.font_size = taille
	l.outline_size = 14
	l.pixel_size = 0.011
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.position = position_
	_salles.add_child(l)


func _placer() -> void:
	var inclinaison := 0.95
	var direction := Vector3(sin(_angle) * cos(inclinaison), sin(inclinaison), cos(_angle) * cos(inclinaison))
	camera.position = _cible + direction * _distance
	camera.look_at(_cible)


func _process(delta: float) -> void:
	for g: Array in _gens:
		var p: Node3D = g[0]
		var vers: Vector3 = g[2] - p.position
		if vers.length() > 0.1:
			p.position += vers.normalized() * minf(vers.length(), delta * 1.1)
			p.rotation.y = atan2(-vers.x, -vers.z)
			p.etat = "marche"
		else:
			p.etat = "repos"
			g[3] -= delta
			if g[3] <= 0.0:
				g[2] = g[1] + Vector3(_rng.randf_range(-2.2, 2.2), 0, _rng.randf_range(-0.6, 2.2))
				g[3] = _rng.randf_range(1.0, 5.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_doigts[event.index] = event.position
			_appui = event.position
			_glisse = _doigts.size() > 1
		else:
			_doigts.erase(event.index)
			if _doigts.is_empty() and not _glisse and not event.canceled:
				_cliquer(event.position)
	elif event is InputEventScreenDrag:
		var avant := _ecart()
		_doigts[event.index] = event.position
		if event.position.distance_to(_appui) > 12.0:
			_glisse = true
		if _doigts.size() == 1 and _glisse:
			_glisser(event.relative)
		elif _doigts.size() == 2 and avant > 0.0:
			_zoomer(avant / maxf(1.0, _ecart()))
	elif event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	elif event is InputEventMouseMotion and event.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_MIDDLE | MOUSE_BUTTON_MASK_RIGHT):
		if event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			_angle = clampf(_angle - event.relative.x * 0.005, -0.8, 0.8)
			_placer()
		else:
			if event.position.distance_to(_appui) > 6.0:
				_glisse = true
			if _glisse:
				_glisser(event.relative)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_zoomer(0.92)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_zoomer(1.08)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_appui = event.position
				_glisse = false
			elif not _glisse:
				_cliquer(event.position)


func _ecart() -> float:
	if _doigts.size() != 2:
		return 0.0
	var p := _doigts.values()
	return (p[0] as Vector2).distance_to(p[1])


func _glisser(d: Vector2) -> void:
	_cible.x = clampf(_cible.x - d.x * _distance * 0.0018, 0, 6 * T)
	_cible.z = clampf(_cible.z - d.y * _distance * 0.0022, 0, 4 * T)
	_placer()


func _zoomer(f: float) -> void:
	_distance = clampf(_distance * f, 14.0, 65.0)
	_placer()


func _cliquer(point: Vector2) -> void:
	var origine := camera.project_ray_origin(point)
	var direction := camera.project_ray_normal(point)
	if direction.y >= 0:
		return
	var hit := origine + direction * (-origine.y / direction.y)
	var c := Vector2i(roundi(hit.x / T), roundi(hit.z / T))
	if c.x >= 0 and c.y >= 0 and c.x < 7 and c.y < 5:
		case_cliquee.emit(c)
