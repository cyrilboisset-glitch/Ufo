## Base en 3D vue en coupe : une salle par case, avec son personnel.
extends Node3D

signal case_cliquee(case_: Vector2i)

const Materiaux := preload("res://scripts/vitrine/materiaux.gd")
const Personnage := preload("res://jeu/personnage.gd")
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
var _distance := 44.0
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
	env.ambient_light_color = Color(0.4, 0.5, 0.7)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.3 if RenderingServer.get_current_rendering_method() != "gl_compatibility" else 1.6
	env.glow_enabled = true
	monde.environment = env
	add_child(monde)
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-60, -25, 0)
	soleil.light_energy = 0.7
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
	var roche := Materiaux.matiere(Color(0.1, 0.09, 0.09), 0.95, 0.0, 30, 0.25)
	_boite(_salles, Vector3(7 * T + 8, 1.0, 5 * T + 8), roche, Vector3(3 * T, -0.9, 2 * T))
	var reliees := Campagne.connectees(base)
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
					var marque := Materiaux.lumineux(Color(0.2, 0.5, 0.7), 0.7)
					for cote: Array in [[Vector3(T * 0.8, 0.05, 0.08), Vector3(0, 0, T * 0.4)], [Vector3(T * 0.8, 0.05, 0.08), Vector3(0, 0, -T * 0.4)],
							[Vector3(0.08, 0.05, T * 0.8), Vector3(T * 0.4, 0, 0)], [Vector3(0.08, 0.05, T * 0.8), Vector3(-T * 0.4, 0, 0)]]:
						_boite(_salles, cote[0], marque, centre + cote[1] + Vector3(0, -0.35, 0))
					_texte(centre + Vector3(0, 0.2, 0), "+", Color(0.4, 0.8, 1.0), 140)


func selectionner(c: Vector2i) -> void:
	_selection.visible = c.x >= 0
	_selection.position = Vector3(c.x * T, 0.1, c.y * T)


func _salle(c: Vector2i, centre: Vector3, salle: Dictionary, appareils: Array) -> void:
	var type: String = salle["type"]
	var def: Dictionary = Donnees.lire("batiments")[type]
	var n := Node3D.new()
	n.position = centre
	_salles.add_child(n)
	var sol := Materiaux.matiere(Color(0.22, 0.25, 0.3), 0.45, 0.4, 31, 0.8)
	var mur := Materiaux.matiere(Color(0.34, 0.37, 0.43), 0.6, 0.3, 32, 0.6)
	_boite(n, Vector3(T - 0.15, 0.3, T - 0.15), sol, Vector3(0, -0.15, 0))
	# Coupe : les murs du fond sont hauts, ceux de devant à peine marqués.
	for d: Array in [[Vector2i(0, -1), Vector3(0, 0, -1), 2.2], [Vector2i(-1, 0), Vector3(-1, 0, 0), 1.4],
			[Vector2i(1, 0), Vector3(1, 0, 0), 1.4], [Vector2i(0, 1), Vector3(0, 0, 1), 0.3]]:
		var ouvert: bool = base["cases"].has(c + d[0])
		var long := Vector3(0.18, d[2], T - 0.15) if d[1].x != 0 else Vector3(T - 0.15, d[2], 0.18)
		var position_: Vector3 = d[1] * (T / 2.0 - 0.12) + Vector3(0, d[2] / 2.0, 0)
		if not ouvert:
			_boite(n, long, mur, position_)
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
	lumiere.omni_range = 5.5
	lumiere.light_energy = 1.2
	lumiere.light_color = AMBRE if type in ["quartiers", "atelier", "entrepot"] else Color(0.7, 0.85, 1.0)
	n.add_child(lumiere)
	if salle["reste"] > 0:
		var jaune := Materiaux.matiere(Color(0.8, 0.6, 0.1), 0.5, 0.3, 33, 2.0)
		for x: float in [-2.0, 2.0]:
			for z: float in [-2.0, 2.0]:
				_boite(n, Vector3(0.12, 2.0, 0.12), jaune, Vector3(x, 1.0, z))
			_boite(n, Vector3(0.1, 0.1, 4.1), jaune, Vector3(x, 1.9, 0))
		_texte(centre + Vector3(0, 2.6, 0), "%s\ntravaux : %d j" % [def["nom"], salle["reste"]], AMBRE, 56)
		_habiter(centre, 2, Color(0.75, 0.55, 0.1))
		return
	_texte(centre + Vector3(0, 2.7, -T * 0.32), def["nom"], Color(0.85, 0.93, 1.0), 52)
	var metal := Materiaux.matiere(Color(0.18, 0.2, 0.24), 0.35, 0.8, 34, 1.5)
	var bois := Materiaux.matiere(Color(0.36, 0.25, 0.14), 0.6, 0.0, 35, 1.5)
	var ecran := Materiaux.lumineux(CYAN, 1.8)
	match type:
		"puits":
			var t := TorusMesh.new()
			t.inner_radius = 1.5
			t.outer_radius = 1.8
			var m := MeshInstance3D.new()
			m.mesh = t
			m.material_override = metal
			m.position.y = 0.2
			n.add_child(m)
			_boite(n, Vector3(1.6, 0.15, 1.6), Materiaux.lumineux(AMBRE, 1.2), Vector3(0, 0.08, 0))
			for x: float in [-0.9, 0.9]:
				_boite(n, Vector3(0.14, 3.0, 0.14), metal, Vector3(x, 1.5, -0.9))
		"quartiers":
			for i in 3:
				for s: float in [-1.0, 1.0]:
					_boite(n, Vector3(1.9, 0.35, 0.9), metal, Vector3(s * 1.7, 0.3, -1.8 + i * 1.5))
					_boite(n, Vector3(1.7, 0.18, 0.75), Materiaux.matiere(Color(0.2, 0.3, 0.45), 0.9, 0.0, 36, 2.0), Vector3(s * 1.7, 0.56, -1.8 + i * 1.5))
			_habiter(centre, mini(5, ceili(campagne.s["soldats"].size() / 4.0)), Color(0.22, 0.3, 0.22))
		"laboratoire":
			for i in 3:
				_boite(n, Vector3(1.3, 0.9, 0.8), metal, Vector3(-1.8 + i * 1.8, 0.45, -1.9))
				var e_ := _boite(n, Vector3(0.9, 0.55, 0.06), ecran, Vector3(-1.8 + i * 1.8, 1.25, -2.05))
				e_.rotation.x = -0.2
			var cuve := CylinderMesh.new()
			cuve.top_radius = 0.55
			cuve.bottom_radius = 0.55
			cuve.height = 1.8
			var m := MeshInstance3D.new()
			m.mesh = cuve
			var verre := StandardMaterial3D.new()
			verre.albedo_color = Color(0.3, 0.9, 0.8, 0.3)
			verre.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			verre.emission_enabled = true
			verre.emission = Color(0.1, 0.6, 0.5)
			m.material_override = verre
			m.position = Vector3(1.6, 0.9, 0.9)
			n.add_child(m)
			_habiter(centre, mini(4, ceili(campagne.s["scientifiques"] / 8.0)), Color(0.85, 0.88, 0.92))
		"atelier":
			_boite(n, Vector3(2.6, 0.9, 1.2), metal, Vector3(-1.2, 0.45, -1.6))
			_boite(n, Vector3(0.3, 1.8, 0.3), metal, Vector3(1.8, 0.9, -1.6))
			var bras := _boite(n, Vector3(1.6, 0.2, 0.2), Materiaux.matiere(Color(0.85, 0.55, 0.1), 0.4, 0.6, 37, 2.0), Vector3(1.1, 1.8, -1.6))
			bras.rotation.z = 0.2
			_boite(n, Vector3(1.4, 0.5, 1.4), bois, Vector3(1.6, 0.25, 1.2))
			_habiter(centre, mini(4, ceili(campagne.s["ingenieurs"] / 7.0)), Color(0.85, 0.5, 0.1))
		"entrepot":
			var rng := RandomNumberGenerator.new()
			rng.seed = c.x * 31 + c.y
			for i in 9:
				var t := rng.randf_range(0.7, 1.1)
				_boite(n, Vector3(t, t, t), bois if i % 3 else metal, Vector3(-1.8 + (i % 3) * 1.8, t / 2.0, -1.8 + (i / 3) * 1.4))
			_habiter(centre, 1, Color(0.3, 0.3, 0.35))
		"hangar":
			var rang := 0
			for autre: Vector2i in base["cases"]:
				if base["cases"][autre]["type"] == "hangar" and base["cases"][autre]["reste"] <= 0 \
						and (autre.y < c.y or (autre.y == c.y and autre.x < c.x)):
					rang += 1
			if rang < appareils.size():
				var a: Dictionary = appareils[rang]
				if a["etat"] == "au_sol":
					_avion(n, a["type"])
					_texte(centre + Vector3(0, 0.6, T * 0.3), a["nom"], Color.WHITE, 40)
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
			m.material_override = Materiaux.matiere(Color(0.75, 0.78, 0.82), 0.4, 0.5, 38, 1.0)
			m.position = Vector3(0, 1.6, -1.0)
			m.rotation.x = 2.3
			n.add_child(m)
			m.create_tween().set_loops().tween_property(m, "rotation:y", TAU, 6.0).from(0.0)
			for i in 2:
				_boite(n, Vector3(1.1, 0.8, 0.5), metal, Vector3(-1.5 + i * 3.0, 0.4, 1.3))
				_boite(n, Vector3(0.8, 0.45, 0.05), ecran, Vector3(-1.5 + i * 3.0, 1.05, 1.15))
			_habiter(centre, 2, Color(0.3, 0.4, 0.6))
		"confinement":
			for x: float in [-1.5, 1.5]:
				var verre := StandardMaterial3D.new()
				verre.albedo_color = Color(0.5, 0.7, 1.0, 0.18)
				verre.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				_boite(n, Vector3(2.2, 2.0, 2.2), verre, Vector3(x, 1.0, -1.0))
				_boite(n, Vector3(2.3, 0.1, 2.3), Materiaux.lumineux(Color(0.7, 0.3, 1.0), 1.5), Vector3(x, 0.05, -1.0))
			var k := 0
			for espece: String in campagne.s["specimens"].slice(0, 2):
				var alien := Personnage.new()
				n.add_child(alien)
				alien.creer_alien(espece)
				alien.position = Vector3(-1.5 + k * 3.0, 0, -1.0)
				alien.scale = Vector3.ONE * 0.75
				alien.rotation.y = PI
				k += 1
			_habiter(centre, 1, Color(0.85, 0.88, 0.92))
		"tourelle":
			_boite(n, Vector3(1.4, 0.8, 1.4), metal, Vector3(0, 0.4, 0))
			_boite(n, Vector3(0.8, 0.6, 0.9), metal, Vector3(0, 1.1, 0))
			_boite(n, Vector3(0.16, 0.16, 1.4), metal, Vector3(0, 1.15, 1.0))
			_boite(n, Vector3(0.5, 0.08, 0.05), Materiaux.lumineux(Color(1.0, 0.3, 0.2), 3.0), Vector3(0, 1.3, 0.47))


func _avion(n: Node3D, type: String) -> void:
	var coque := Materiaux.matiere(Color(0.3, 0.38, 0.48), 0.25, 0.85, 39, 1.0)
	var verriere := Materiaux.lumineux(AMBRE, 1.0)
	var echelle := 1.25 if type == "albatros" else 1.0
	var fuselage := CapsuleMesh.new()
	fuselage.radius = 0.45 if type != "albatros" else 0.75
	fuselage.height = 3.4 * echelle
	var m := MeshInstance3D.new()
	m.mesh = fuselage
	m.material_override = coque
	m.position = Vector3(0, 0.9, 0)
	m.rotation.x = PI / 2
	n.add_child(m)
	for s: float in [-1.0, 1.0]:
		var aile := _boite(n, Vector3(1.7 * echelle, 0.1, 1.0), coque, Vector3(s * 1.1, 0.85, 0.3))
		aile.rotation.y = s * (0.45 if type != "albatros" else 0.05)
		_boite(n, Vector3(0.1, 0.55, 0.5), coque, Vector3(s * 0.45, 1.35, 1.3 * echelle))
	if type == "gerfaut":
		_boite(n, Vector3(0.2, 0.08, 2.0), Materiaux.lumineux(CYAN, 2.5), Vector3(0, 1.36, 0.2))
	_boite(n, Vector3(0.45, 0.2, 0.7), verriere, Vector3(0, 1.25 if type != "albatros" else 1.55, -1.1 * echelle))


func _habiter(centre: Vector3, nombre: int, tenue: Color) -> void:
	for i in nombre:
		var p := Personnage.new()
		p.camp = 2
		_salles.add_child(p)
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
