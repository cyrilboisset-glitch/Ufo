## Globe en 3D : continents dessinés par code, jour et nuit, repères et commandes.
extends Node3D

signal repere_clique(type: String, id: int)
signal point_clique(lat: float, lon: float)

const Campagne := preload("res://regles/campagne.gd")
const Donnees := preload("res://regles/donnees.gd")
const UI := preload("res://jeu/ui.gd")

const RAYON := 10.0
## Contours simplifiés des continents : suite de (longitude, latitude).
const TERRES := [
	[-168, 66, -156, 71, -125, 70, -95, 72, -82, 73, -62, 60, -55, 52, -66, 45, -70, 42, -76, 35, -81, 31, -80, 25, -84, 30, -97, 26, -97, 21, -87, 21, -88, 16, -83, 9, -78, 8, -86, 13, -95, 16, -105, 20, -110, 24, -117, 32, -124, 40, -124, 48, -135, 58, -150, 61, -165, 55],
	[-78, 8, -72, 12, -60, 9, -50, 0, -35, -6, -39, -14, -41, -22, -48, -28, -58, -38, -65, -42, -69, -55, -74, -52, -73, -38, -70, -18, -76, -14, -81, -5, -80, 2],
	[-17, 15, -16, 28, -9, 33, -5, 36, 10, 37, 20, 32, 32, 31, 34, 28, 39, 16, 43, 12, 51, 12, 42, -1, 40, -10, 35, -24, 27, -34, 18, -34, 12, -18, 9, -1, 9, 4, -8, 5],
	[-10, 36, -9, 43, -2, 43, -5, 48, 2, 51, 8, 54, 10, 57, 5, 59, 5, 62, 14, 68, 25, 71, 40, 67, 45, 68, 60, 69, 68, 73, 80, 73, 105, 78, 115, 74, 140, 73, 160, 70, 180, 68, 180, 65, 163, 60, 157, 51, 155, 59, 142, 59, 135, 54, 141, 48, 130, 42, 126, 35, 122, 40, 118, 38, 122, 30, 116, 23, 108, 21, 106, 10, 100, 13, 103, 2, 98, 8, 94, 16, 90, 22, 80, 15, 77, 8, 72, 20, 66, 25, 57, 26, 59, 22, 52, 17, 43, 13, 39, 22, 35, 28, 36, 36, 27, 37, 26, 40, 23, 38, 19, 40, 13, 45, 16, 38, 8, 44, 3, 43, -2, 37],
	[113, -22, 122, -18, 130, -12, 136, -12, 142, -11, 146, -19, 153, -27, 150, -37, 140, -38, 131, -32, 115, -34],
	[-45, 60, -22, 70, -18, 80, -35, 83, -68, 78, -55, 68],
	[-5, 50, 1, 51, 2, 53, -2, 56, -3, 58, -6, 58, -5, 55, -3, 53, -5, 52],
	[130, 31, 136, 34, 141, 36, 142, 40, 145, 44, 141, 45, 140, 41, 136, 37, 131, 34],
	[44, -13, 50, -16, 47, -25, 44, -22],
	[95, 5, 105, -5, 115, -8, 125, -9, 141, -9, 134, -2, 120, 1, 117, 7, 108, 2, 100, 2],
	[172, -35, 178, -38, 174, -41, 170, -46, 167, -45, 173, -40],
	[-180, -78, -150, -76, -100, -73, -62, -64, -58, -70, -20, -71, 20, -69, 60, -67, 100, -66, 140, -66, 170, -72, 180, -78, 180, -90, -180, -90],
]

var campagne: RefCounted
var camera := Camera3D.new()
var latitude := 30.0
var longitude := 5.0
var distance := 31.0
var mode_placement := false

var _terre := ShaderMaterial.new()
var _nuages := ShaderMaterial.new()
var _calque := Control.new()
var _reperes: Array = [] # {type, id, pos}
var _doigts := {}
var _appui := Vector2.ZERO
var _glisse := false


func _ready() -> void:
	var monde := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.008, 0.012, 0.028)
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.glow_enabled = true
	env.glow_intensity = 0.6
	monde.environment = env
	add_child(monde)
	_creer_etoiles()
	var images := _peindre()
	_terre.shader = preload("res://jeu/globe.gdshader")
	_terre.set_shader_parameter("terre", images[0])
	_terre.set_shader_parameter("villes", images[1])
	_sphere(RAYON, _terre, 96)
	var bruit := FastNoiseLite.new()
	bruit.seed = 3
	bruit.frequency = 0.012
	bruit.fractal_octaves = 5
	var texture := NoiseTexture2D.new()
	texture.width = 512
	texture.height = 256
	texture.seamless = true
	texture.noise = bruit
	_nuages.shader = preload("res://jeu/nuages.gdshader")
	_nuages.set_shader_parameter("bruit", texture)
	_sphere(RAYON * 1.008, _nuages, 64)
	var halo := ShaderMaterial.new()
	halo.shader = preload("res://jeu/atmosphere.gdshader")
	_sphere(RAYON * 1.09, halo, 64)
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


func _creer_etoiles() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var q := QuadMesh.new()
	q.size = Vector2(0.45, 0.45)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = Color(0.75, 0.82, 1.0)
	q.material = m
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = q
	mm.instance_count = 500
	for i in 500:
		var v := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized() * 300.0
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * rng.randf_range(0.5, 1.6)), v))
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	add_child(n)


## Peint la carte du monde (terre et lumières des villes).
func _peindre() -> Array:
	var w := 1024
	var h := 512
	var rng := RandomNumberGenerator.new()
	rng.seed = 2041
	var bruit := FastNoiseLite.new()
	bruit.seed = 8
	bruit.frequency = 0.03
	var carte := Image.create(w, h, false, Image.FORMAT_RGB8)
	carte.fill(Color(0.03, 0.09, 0.18))
	var terre := PackedByteArray()
	terre.resize(w * h)
	terre.fill(0)
	for t: Array in TERRES:
		var points := PackedVector2Array()
		var n := t.size() / 2
		for i in n:
			var a := Vector2(t[i * 2], t[i * 2 + 1])
			var b := Vector2(t[(i + 1) % n * 2], t[(i + 1) % n * 2 + 1])
			_dentelle(points, a, b, 3, rng)
		var pixels := PackedVector2Array()
		for p in points:
			pixels.append(Vector2((p.x + 180.0) / 360.0 * w, (90.0 - p.y) / 180.0 * h))
		# Remplissage ligne par ligne.
		for y in h:
			var croisements: Array = []
			var cy := y + 0.5
			for i in pixels.size():
				var a := pixels[i]
				var b := pixels[(i + 1) % pixels.size()]
				if (a.y <= cy) != (b.y <= cy):
					croisements.append(a.x + (cy - a.y) * (b.x - a.x) / (b.y - a.y))
			croisements.sort()
			for i in range(0, croisements.size() - 1, 2):
				for x in range(maxi(0, int(croisements[i])), mini(w, int(croisements[i + 1]) + 1)):
					terre[x + y * w] = 1
	for y in h:
		var lat := 90.0 - (y + 0.5) / h * 180.0
		for x in w:
			if not terre[x + y * w]:
				continue
			var v := bruit.get_noise_2d(x, y)
			var couleur := Color(0.13, 0.28, 0.18)
			var al := absf(lat)
			if al > 66.0 or lat < -60.0:
				couleur = Color(0.72, 0.8, 0.88)
			elif al > 50.0:
				couleur = Color(0.16, 0.27, 0.22)
			elif al > 12.0 and al < 34.0 and bruit.get_noise_2d(x * 0.4 + 500, y * 0.4) > -0.05:
				couleur = Color(0.5, 0.4, 0.23)
			elif al <= 12.0:
				couleur = Color(0.08, 0.25, 0.14)
			couleur = couleur.lightened(maxf(0.0, v) * 0.35).darkened(maxf(0.0, -v) * 0.35)
			# Côtes soulignées.
			if x > 0 and y > 0 and x < w - 1 and y < h - 1 \
					and not (terre[x - 1 + y * w] and terre[x + 1 + y * w] and terre[x + (y - 1) * w] and terre[x + (y + 1) * w]):
				couleur = Color(0.3, 0.65, 0.75)
			carte.set_pixel(x, y, couleur)
	var villes := Image.create(w, h, false, Image.FORMAT_R8)
	for region: Dictionary in Donnees.lire("economie")["regions"]:
		for amas in 14:
			var centre := Vector2((region["lon"] + rng.randfn() * 14.0 + 180.0) / 360.0 * w,
				(90.0 - region["lat"] - rng.randfn() * 9.0) / 180.0 * h)
			for i in 26:
				var p := centre + Vector2(rng.randfn(), rng.randfn()) * 5.0
				var x := int(p.x)
				var y := int(p.y)
				if x >= 0 and y >= 0 and x < w and y < h and terre[x + y * w]:
					villes.set_pixel(x, y, Color(rng.randf_range(0.4, 1.0), 0, 0))
	return [ImageTexture.create_from_image(carte), ImageTexture.create_from_image(villes)]


func _dentelle(points: PackedVector2Array, a: Vector2, b: Vector2, profondeur: int, rng: RandomNumberGenerator) -> void:
	if profondeur == 0 or a.distance_to(b) < 2.0 or absf(a.x) >= 180.0 or a.y <= -89.0:
		points.append(a)
		return
	var m := (a + b) / 2.0 + (b - a).orthogonal() * rng.randf_range(-0.16, 0.16)
	_dentelle(points, a, m, profondeur - 1, rng)
	_dentelle(points, m, b, profondeur - 1, rng)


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
				_calque.draw_polyline(points, couleur, 1.0)
			points = PackedVector2Array()
		else:
			points.append(e)
	if points.size() > 1:
		_calque.draw_polyline(points, couleur, 1.0)


func _etiquette(p: Vector2, texte: String, couleur: Color) -> void:
	var police := ThemeDB.fallback_font
	var taille := 13
	taille = int(ThemeDB.get_default_theme().default_font_size * 0.85)
	_calque.draw_string_outline(police, p + Vector2(10, 4), texte, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, 6, Color(0, 0, 0, 0.85))
	_calque.draw_string(police, p + Vector2(10, 4), texte, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, couleur)


func _dessiner() -> void:
	_reperes.clear()
	if campagne == null:
		return
	var s: Dictionary = campagne.s
	for b: Dictionary in s["bases"]:
		if b["cases"].values().any(func(c: Dictionary) -> bool: return c["type"] == "radar" and c["reste"] <= 0):
			_cercle(b["lat"], b["lon"], 2000.0, Color(0.3, 0.85, 1.0, 0.35))
		var p: Variant = _projeter(b["lat"], b["lon"])
		if p != null:
			_calque.draw_rect(Rect2(p - Vector2(6, 6), Vector2(12, 12)), UI.CYAN)
			_calque.draw_rect(Rect2(p - Vector2(8, 8), Vector2(16, 16)), Color.BLACK, false, 1.5)
			_etiquette(p, b["nom"], UI.CYAN)
			_reperes.append({"type": "base", "id": b["id"], "pos": p})
	for m: Dictionary in s["missions"]:
		var p: Variant = _projeter(m["lat"], m["lon"])
		if p != null:
			var losange := PackedVector2Array([p + Vector2(0, -10), p + Vector2(9, 0), p + Vector2(0, 10), p + Vector2(-9, 0)])
			_calque.draw_colored_polygon(losange, UI.AMBRE)
			losange.append(losange[0])
			_calque.draw_polyline(losange, Color.BLACK, 1.5)
			_etiquette(p, "◆ " + campagne.nom_mission(m).get_slice(" — ", 0), UI.AMBRE)
			_reperes.append({"type": "mission", "id": m["id"], "pos": p})
	for o: Dictionary in s["ovnis"]:
		if not o["detecte"]:
			continue
		var p: Variant = _projeter(o["lat"], o["lon"], 1.04)
		if p != null:
			var t := PackedVector2Array([p + Vector2(0, -10), p + Vector2(10, 8), p + Vector2(-10, 8)])
			_calque.draw_colored_polygon(t, UI.ROUGE)
			t.append(t[0])
			_calque.draw_polyline(t, Color.BLACK, 1.5)
			_etiquette(p, "▲ " + campagne.nom_ovni(o), UI.ROUGE)
			_reperes.append({"type": "ovni", "id": o["id"], "pos": p})
	for a: Dictionary in s["appareils"]:
		if a["etat"] == "au_sol":
			continue
		var p: Variant = _projeter(a["lat"], a["lon"], 1.03)
		if p != null:
			_calque.draw_circle(p, 6.0, Color.WHITE)
			_calque.draw_arc(p, 7.5, 0, TAU, 20, Color.BLACK, 1.5)
			_etiquette(p, "● " + a["nom"], Color.WHITE)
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
