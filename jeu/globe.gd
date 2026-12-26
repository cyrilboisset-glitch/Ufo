## Globe en 3D : image satellite, jour et nuit, nuages, repères et commandes.
extends Node3D

signal repere_clique(type: String, id: int)
signal point_clique(lat: float, lon: float)

const Campagne := preload("res://regles/campagne.gd")
const UI := preload("res://jeu/ui.gd")
const Matieres := preload("res://jeu/matieres.gd")

const RAYON := 10.0
const HEXAGONE: PackedVector2Array = [Vector2(0, -10), Vector2(8.7, -5), Vector2(8.7, 5), Vector2(0, 10), Vector2(-8.7, 5), Vector2(-8.7, -5)]
const LOSANGE: PackedVector2Array = [Vector2(0, -11), Vector2(10, 0), Vector2(0, 11), Vector2(-10, 0)]
const TRIANGLE: PackedVector2Array = [Vector2(0, -11), Vector2(10.5, 8), Vector2(-10.5, 8)]
const FLECHE: PackedVector2Array = [Vector2(0, -9), Vector2(7, 8), Vector2(0, 4), Vector2(-7, 8)]

static var _images := {}

var campagne: RefCounted
var camera := Camera3D.new()
var latitude := 30.0
var longitude := 5.0
var distance := 31.0
var mode_placement := false

var _terre := ShaderMaterial.new()
var _nuages := ShaderMaterial.new()
var _halo := ShaderMaterial.new()
var _calque := Control.new()
var _reperes: Array = [] # {type, id, pos}
var _cartouches: Array[Rect2] = []
var _doigts := {}
var _appui := Vector2.ZERO
var _glisse := false


func _ready() -> void:
	var monde := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.004, 0.006, 0.013)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.04
	monde.environment = env
	add_child(monde)
	_creer_etoiles()
	_terre.shader = preload("res://jeu/globe.gdshader")
	_terre.set_shader_parameter("terre", _image("globe"))
	_terre.set_shader_parameter("masques", _image("globe_masques"))
	_terre.set_shader_parameter("couverture", _image("globe_nuages"))
	_sphere(RAYON, _terre, 128)
	_nuages.shader = preload("res://jeu/nuages.gdshader")
	_nuages.set_shader_parameter("couverture", _image("globe_nuages"))
	_sphere(RAYON * 1.007, _nuages, 128)
	_halo.shader = preload("res://jeu/atmosphere.gdshader")
	_halo.set_shader_parameter("rayon", RAYON)
	_sphere(RAYON * 1.10, _halo, 96)
	camera.fov = 45
	add_child(camera)
	var calque := CanvasLayer.new()
	calque.layer = 0
	add_child(calque)
	_calque.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_calque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_calque.draw.connect(_dessiner)
	calque.add_child(_calque)
	_placer()


func _sphere(rayon: float, matiere: Material, segments: int) -> void:
	var s := SphereMesh.new()
	s.radius = rayon
	s.height = rayon * 2.0
	s.radial_segments = segments
	s.rings = segments / 2
	var m := MeshInstance3D.new()
	m.mesh = s
	m.material_override = matiere
	add_child(m)


## Les images restent en mémoire tant qu'on ne part pas au combat.
static func _image(nom: String) -> ImageTexture:
	if not _images.has(nom):
		var i := Image.new()
		i.load_webp_from_buffer(FileAccess.get_file_as_bytes("res://textures/%s.img" % nom))
		if (Matieres.petit or Matieres.etc) and i.get_width() > 2048:
			i.resize(2048, 1024, Image.INTERPOLATE_BILINEAR)
		i.generate_mipmaps()
		_images[nom] = ImageTexture.create_from_image(i)
	return _images[nom]


static func liberer() -> void:
	_images.clear()


## Ciel étoilé, plus dense le long d'une voie lactée.
func _creer_etoiles() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var q := QuadMesh.new()
	var m := ShaderMaterial.new()
	m.shader = preload("res://jeu/etoile.gdshader")
	q.material = m
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = q
	mm.instance_count = 2600
	var axe := Vector3(0.45, 0.8, 0.35).normalized()
	for i in mm.instance_count:
		var v := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		var voie := i % 5 < 3
		if voie:
			v = (v - axe * v.dot(axe) * (1.0 - absf(rng.randfn()) * 0.16)).normalized()
		var eclat := pow(rng.randf(), 5.0)
		var taille := (0.8 if voie else 1.0) + eclat * 2.2
		var teinte := Color(0.72, 0.82, 1.0).lerp(Color(1.0, 0.82, 0.62), pow(rng.randf(), 2.0))
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * taille), v * 300.0))
		mm.set_instance_color(i, teinte * ((0.22 if voie else 0.4) + eclat))
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)


func _placer() -> void:
	var v: Vector3 = Campagne.vecteur(latitude, longitude)
	camera.position = v * distance
	camera.look_at(Vector3.ZERO, Vector3.UP)


func voir(lat: float, lon: float) -> void:
	latitude = clampf(lat, -80.0, 80.0)
	longitude = lon
	_placer()


## Direction du soleil à l'heure et à la saison du jeu.
func maj_soleil() -> void:
	if campagne == null:
		return
	var heure := fposmod(campagne.s["t"] / 60.0, 24.0)
	var d: Dictionary = campagne.date()
	var jour: float = (d["month"] - 1) * 30.4 + d["day"]
	var declinaison := -23.4 * cos(TAU * (jour + 10.0) / 365.0)
	var soleil: Vector3 = Campagne.vecteur(declinaison, (12.0 - heure) * 15.0)
	_terre.set_shader_parameter("soleil", soleil)
	_nuages.set_shader_parameter("soleil", soleil)
	_halo.set_shader_parameter("soleil", soleil)
	var derive := fposmod(campagne.s["t"] / 60.0 * 0.0006, 1.0)
	_terre.set_shader_parameter("derive", derive)
	_nuages.set_shader_parameter("derive", derive)


func _process(_delta: float) -> void:
	maj_soleil()
	_calque.queue_redraw()


func _projeter(lat: float, lon: float, altitude: float = 1.01) -> Variant:
	var p: Vector3 = Campagne.vecteur(lat, lon) * RAYON * altitude
	# Caché derrière l'horizon.
	if p.normalized().dot((camera.position - p).normalized()) < 0.05 or camera.is_position_behind(p):
		return null
	return camera.unproject_position(p)


func _cercle(lat: float, lon: float, rayon_km: float, couleur: Color) -> void:
	var centre: Vector3 = Campagne.vecteur(lat, lon)
	var axe := centre.cross(Vector3.UP).normalized()
	var bord := centre.rotated(axe, rayon_km / Campagne.RAYON_TERRE)
	var points := PackedVector2Array()
	for i in 49:
		var q: Vector2 = Campagne.coordonnees(bord.rotated(centre, TAU * i / 48.0))
		var e: Variant = _projeter(q.x, q.y, 1.006)
		if e == null:
			if points.size() > 1:
				_calque.draw_polyline(points, couleur, 1.2, true)
			points = PackedVector2Array()
		else:
			points.append(e)
	if points.size() > 1:
		_calque.draw_polyline(points, couleur, 1.2, true)


## Nom sur un cartouche sombre, à côté du repère.
func _etiquette(p: Vector2, texte: String, couleur: Color) -> void:
	var police := ThemeDB.get_default_theme().default_font
	var taille := int(ThemeDB.get_default_theme().default_font_size * 0.86)
	var t := police.get_string_size(texte, HORIZONTAL_ALIGNMENT_LEFT, -1, taille)
	# Deux repères voisins : le second nom descend d'une ligne.
	var cadre := Rect2(p + Vector2(15, -t.y / 2.0 - 1), t + Vector2(12, 2))
	for essai in 6:
		var pris := false
		for autre: Rect2 in _cartouches:
			pris = pris or autre.intersects(cadre)
		if not pris:
			break
		cadre.position.y += t.y + 5.0
	_cartouches.append(cadre)
	_calque.draw_rect(cadre, Color(0.01, 0.025, 0.045, 0.78))
	_calque.draw_rect(Rect2(cadre.position, Vector2(2, cadre.size.y)), couleur)
	_calque.draw_string(police, cadre.position + Vector2(7, 1 + police.get_ascent(taille)), texte, HORIZONTAL_ALIGNMENT_LEFT,
		-1, taille, UI.TEXTE)


## Repère au trait, avec une onde qui s'élargit pour ce qui demande une décision.
func _repere(p: Vector2, points: PackedVector2Array, couleur: Color, onde: bool = false) -> void:
	var forme := PackedVector2Array()
	for q in points:
		forme.append(p + q)
	_calque.draw_colored_polygon(forme, Color(couleur, 0.28))
	forme.append(forme[0])
	_calque.draw_polyline(forme, Color(0, 0, 0, 0.6), 4.0, true)
	_calque.draw_polyline(forme, couleur, 1.8, true)
	_calque.draw_circle(p, 2.2, couleur, true, -1.0, true)
	if onde:
		var phase := fposmod(Time.get_ticks_msec() / 1600.0, 1.0)
		_calque.draw_arc(p, 9.0 + phase * 20.0, 0, TAU, 40, Color(couleur, 0.7 * (1.0 - phase)), 1.5, true)


func _dessiner() -> void:
	_reperes.clear()
	_cartouches.clear()
	if campagne == null:
		return
	var s: Dictionary = campagne.s
	for b: Dictionary in s["bases"]:
		if b["cases"].values().any(func(c: Dictionary) -> bool: return c["type"] == "radar" and c["reste"] <= 0):
			_cercle(b["lat"], b["lon"], 2000.0, Color(0.3, 0.85, 1.0, 0.35))
		var p: Variant = _projeter(b["lat"], b["lon"])
		if p != null:
			_repere(p, HEXAGONE, UI.CYAN)
			_etiquette(p, b["nom"], UI.CYAN)
			_reperes.append({"type": "base", "id": b["id"], "pos": p})
	for m: Dictionary in s["missions"]:
		var p: Variant = _projeter(m["lat"], m["lon"])
		if p != null:
			_repere(p, LOSANGE, UI.AMBRE, true)
			_etiquette(p, campagne.nom_mission(m).get_slice(" — ", 0), UI.AMBRE)
			_reperes.append({"type": "mission", "id": m["id"], "pos": p})
	for o: Dictionary in s["ovnis"]:
		if not o["detecte"]:
			continue
		var p: Variant = _projeter(o["lat"], o["lon"], 1.04)
		if p != null:
			_repere(p, TRIANGLE, UI.ROUGE, true)
			_etiquette(p, campagne.nom_ovni(o), UI.ROUGE)
			_reperes.append({"type": "ovni", "id": o["id"], "pos": p})
	for a: Dictionary in s["appareils"]:
		if a["etat"] == "au_sol":
			continue
		var p: Variant = _projeter(a["lat"], a["lon"], 1.03)
		if p != null:
			_repere(p, FLECHE, Color.WHITE)
			_etiquette(p, a["nom"], Color.WHITE)
			var b: Dictionary = campagne.base_par_id(a["base"])
			if not b.is_empty():
				var q: Variant = _projeter(b["lat"], b["lon"])
				if q != null:
					_calque.draw_dashed_line(q, p, Color(1, 1, 1, 0.4), 1.0, 6.0)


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
			_tourner(event.relative)
		elif _doigts.size() == 2 and avant > 0.0:
			_zoomer(avant / maxf(1.0, _ecart()))
	elif event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	elif event is InputEventMouseMotion and event.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT):
		if event.position.distance_to(_appui) > 6.0:
			_glisse = true
		if _glisse:
			_tourner(event.relative)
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


func _tourner(d: Vector2) -> void:
	var k := (distance - RAYON) / 100.0
	voir(latitude + d.y * k, wrapf(longitude - d.x * k, -180.0, 180.0))


func _zoomer(f: float) -> void:
	distance = clampf(distance * f, 17.0, 55.0)
	_placer()


func _cliquer(point: Vector2) -> void:
	if mode_placement:
		var origine := camera.project_ray_origin(point)
		var direction := camera.project_ray_normal(point)
		var b := origine.dot(direction)
		var delta := b * b - origine.length_squared() + RAYON * RAYON
		if delta >= 0.0:
			var q: Vector2 = Campagne.coordonnees(origine + direction * (-b - sqrt(delta)))
			point_clique.emit(q.x, q.y)
		return
	var meilleur := {}
	var ecart := 30.0
	for r: Dictionary in _reperes:
		var d: float = r["pos"].distance_to(point)
		if d < ecart:
			ecart = d
			meilleur = r
	if not meilleur.is_empty():
		repere_clique.emit(meilleur["type"], meilleur["id"])
