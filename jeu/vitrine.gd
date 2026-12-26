## Vitrine : un soldat, un Arrivant ou une arme en 3D, à tourner du doigt ou à la souris.
extends Control

const Matieres := preload("res://jeu/matieres.gd")
const Personnage := preload("res://jeu/personnage.gd")
const UI := preload("res://jeu/ui.gd")

const FOND := Color(0.018, 0.032, 0.048)

var _vue := SubViewport.new()
var _pivot := Node3D.new()
var _objectif := Camera3D.new()
var _cle := ""
var _cible := Vector3(0, 0.95, 0) # point regardé
var _hauteur := 2.1 # hauteur visible, en mètres
var _pres := false
var _zoom := 0.0 # 0 : en pied ; 1 : visage
var _regard := 1.6
var _angle := 0.35
var _elan := 0.0
var _attente := 0.0
var _glisse := 0.0
var _tient := false
var _aide: Label
var _perso: Node3D
var _montre := "" # soldat, arrivant ou objet
var _casque: Button # tête nue par défaut, pour voir le visage


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_vue.own_world_3d = true
	if not Matieres.etc: # voir jeu/portrait.gd
		_vue.msaa_3d = Viewport.MSAA_4X
	_vue.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_vue)
	_vue.add_child(_pivot)
	_vue.add_child(_objectif)
	_objectif.fov = 22.0
	_eclairer()
	var image := TextureRect.new()
	image.texture = _vue.get_texture()
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_SCALE
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(image)
	_aide = UI.texte("", UI.DOUX, 0.75)
	_aide.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_aide.offset_top = -24
	_aide.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_aide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_aide.add_theme_constant_override("outline_size", 5)
	_aide.add_theme_color_override("font_outline_color", Color(0.01, 0.02, 0.03, 0.9))
	add_child(_aide)
	_casque = UI.bouton("Casque", _changer_casque)
	_casque.toggle_mode = true
	_casque.visible = false
	_casque.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	add_child(_casque)
	resized.connect(_ajuster)


func _changer_casque() -> void:
	if _montre == "soldat":
		_perso.coiffer(not _casque.button_pressed)


func _eclairer() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = FOND
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.58, 0.78)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.fog_enabled = true
	env.fog_light_color = FOND
	env.fog_density = 0.0
	var monde := WorldEnvironment.new()
	monde.environment = env
	_vue.add_child(monde)
	# Trois lumières de studio : face chaude, liserés froid et ambré.
	for l: Array in [[Vector3(-1.9, 3.0, -2.6), Color(1.0, 0.92, 0.83), 4.1, true], [Vector3(2.2, 2.3, 2.0), Color(0.40, 0.78, 1.0), 6.5, false],
			[Vector3(-2.2, 1.0, 1.9), Color(1.0, 0.62, 0.30), 2.4, false]]:
		var s := SpotLight3D.new()
		s.light_color = l[1]
		s.light_energy = l[2]
		s.shadow_enabled = l[3]
		s.shadow_blur = 1.6
		s.shadow_bias = 0.08
		s.shadow_normal_bias = 2.5
		s.spot_range = 9.0
		s.spot_angle = 38.0
		s.spot_attenuation = 0.8
		_vue.add_child(s)
		s.look_at_from_position(l[0], Vector3(0, 1.1, 0))
	# Socle éclairé.
	var socle := MeshInstance3D.new()
	var disque := CylinderMesh.new()
	disque.top_radius = 0.78
	disque.bottom_radius = 0.84
	disque.height = 0.08
	disque.radial_segments = 72
	socle.mesh = disque
	socle.position.y = -0.04
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.09, 0.105, 0.125)
	m.metallic = 0.6
	m.roughness = 0.42
	socle.material_override = m
	_vue.add_child(socle)
	for r: Array in [[0.70, 0.006, 1.6], [0.86, 0.010, 0.8]]:
		var anneau := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = r[0]
		t.outer_radius = r[0] + r[1]
		t.rings = 72
		t.ring_segments = 6
		anneau.mesh = t
		var lum := StandardMaterial3D.new()
		lum.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lum.albedo_color = UI.CYAN * r[2]
		anneau.material_override = lum
		anneau.position.y = 0.002 if r[0] < 0.8 else -0.06
		_vue.add_child(anneau)


func _vider(cle: String) -> bool:
	if cle == _cle:
		return false
	_cle = cle
	_casque.visible = false
	for n in _pivot.get_children():
		_pivot.remove_child(n)
		n.queue_free()
	return true


func montrer_soldat(graine: int, armure: String, arme: String) -> void:
	if not _vider("%d %s %s" % [graine, armure, arme]):
		return
	var p := Personnage.new()
	_pivot.add_child(p)
	p.creer_humain(Color(0.19, 0.24, 0.2), Color(0.22, 0.27, 0.24), Color.WHITE, false, armure, graine)
	p.equiper(arme)
	p.coiffer(not _casque.button_pressed)
	_casque.visible = true
	_perso = p
	_montre = "soldat"
	_cible = Vector3(0, 0.93, 0)
	_hauteur = 2.16
	_regard = 1.58 if graine % 2 == 1 else 1.66
	_aide.text = "Glisser : tourner · Toucher : visage"
	_ajuster()


func montrer_arrivant(espece: String) -> void:
	if not _vider(espece):
		return
	var p := Personnage.new()
	_pivot.add_child(p)
	p.creer_alien(espece)
	_montre = "arrivant"
	var h: float = Personnage.ESPECES[espece][1]
	_cible = Vector3(0, h * 0.48, 0)
	_hauteur = h * 1.16
	_regard = h * 0.86
	_aide.text = "Glisser : tourner · Toucher : détail"
	_ajuster()


func montrer_arme(nom: String) -> void:
	if not _vider("arme " + nom) or not Personnage.ARMES.has(nom):
		return
	# Le soldat au cadre, vue rapprochée sur l'arme qu'il tient.
	var p := Personnage.new()
	_pivot.add_child(p)
	p.creer_humain(Color.WHITE, Color.WHITE, Color.WHITE, false, "treillis", 4)
	p.equiper(nom)
	_montre = "objet"
	_cible = Vector3(0, 1.22, 0)
	_hauteur = 1.25
	_regard = 1.25
	_aide.text = "Glisser : tourner"
	_ajuster()


func _ajuster() -> void:
	if size.x < 8 or size.y < 8:
		return
	# L'image suit la densité de l'écran, sans dépasser ce que le mobile supporte.
	var echelle := clampf(get_viewport_transform().get_scale().x if is_inside_tree() else 1.0, 1.0, 2.0)
	_vue.size = Vector2i((size * echelle).clamp(Vector2(64, 64), Vector2(1100, 1400)))
	_placer()


func _placer() -> void:
	var t := smoothstep(0.0, 1.0, _zoom)
	var pres := 0.46 if _montre == "soldat" else _hauteur * 0.42
	var haut := lerpf(_hauteur, pres, t)
	# Sur une vitrine étroite, le recul évite de couper les épaules et l'arme.
	var large := lerpf(1.05 if _montre == "soldat" else _hauteur * 0.52, pres * 0.85, t)
	haut = maxf(haut, large * size.y / maxf(size.x, 1.0))
	var c := _cible.lerp(Vector3(0, _regard, 0), t)
	var d := haut * 0.5 / tan(deg_to_rad(_objectif.fov * 0.5))
	_objectif.look_at_from_position(c + Vector3(0, haut * 0.07, -d), c)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_attente += delta
	if not _tient:
		_angle += _elan * delta
		_elan = move_toward(_elan, 0.0, delta * 4.0)
		if _attente > 4.0 and not _pres: # au repos, il tourne lentement
			_angle += delta * 0.22 * smoothstep(4.0, 6.0, _attente)
	_pivot.rotation.y = _angle
	var but := 1.0 if _pres else 0.0
	if _zoom != but:
		_zoom = move_toward(_zoom, but, delta * 2.6)
		_placer()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var b := event as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_LEFT:
			_tient = b.pressed
			_attente = 0.0
			if b.pressed:
				_glisse = 0.0
				_elan = 0.0
			elif _glisse < 8.0 and _montre != "objet":
				_basculer()
			accept_event()
		elif b.pressed and b.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and _montre != "objet":
			if _pres != (b.button_index == MOUSE_BUTTON_WHEEL_UP):
				_basculer()
			accept_event()
	elif event is InputEventMouseMotion and _tient:
		var x := (event as InputEventMouseMotion).relative.x
		_glisse += absf(x)
		_angle += x * 0.011
		_elan = clampf(x * 0.35, -4.0, 4.0)
		_attente = 0.0
		accept_event()


func _basculer() -> void:
	_pres = not _pres
	_attente = 0.0
	if _pres:
		_angle = wrapf(_angle, -PI, PI)
		_elan = 0.0
		create_tween().tween_property(self, "_angle", 0.28, 0.4).set_trans(Tween.TRANS_SINE)
	if _montre == "soldat":
		_aide.text = "Glisser : tourner · Toucher : " + ("en pied" if _pres else "visage")
