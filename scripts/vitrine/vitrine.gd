## Scène vitrine : hameau de montagne, de nuit, sous la pluie.
extends Node3D

const Materiaux := preload("res://scripts/vitrine/materiaux.gd")
const Qualite := preload("res://scripts/qualite.gd")
const Diagnostic := preload("res://scripts/diagnostic.gd")
const InterfaceTactile := preload("res://scripts/interface_tactile.gd")

const CIBLE := Vector3(0, 1.6, 0)
const AMBRE := Color(1.0, 0.62, 0.25)
const CYAN := Color(0.15, 0.95, 1.0)
const VIOLET := Color(0.62, 0.2, 1.0)

var niveaux: Dictionary = Qualite.charger()
var niveau_actif := ""
## Smartphone, tablette et navigateur : boutons à l'écran et commandes au doigt.
var tactile: bool = OS.has_feature("web") or OS.has_feature("mobile") \
		or "--tactile" in OS.get_cmdline_user_args()

var _env := Environment.new()
var _soleil := DirectionalLight3D.new()
var _lampes: Array[Light3D] = []
var _pluie := GPUParticles3D.new()
var _camera := Camera3D.new()
var _aide := Label.new()
var _angle := 0.55
var _hauteur := 0.34
var _distance := 21.0
var _temps := 0.0
var _peau_alien: StandardMaterial3D
var _halo_alien := OmniLight3D.new()
var _hasard := RandomNumberGenerator.new()
var _doigts := {}


func _ready() -> void:
	_hasard.seed = 2041
	if tactile:
		Materiaux.taille = 512
		Materiaux.partage = true
	_creer_ambiance()
	_creer_sol()
	_creer_village()
	_creer_foret()
	_creer_soldat(Vector3(2.4, 0, 4.2), 0.95)
	_creer_soldat(Vector3(4.0, 0, 2.6), 1.2)
	_creer_alien(Vector3(-2.6, 0, 0.6))
	_creer_pluie()
	add_child(_camera)
	_placer_camera()
	get_window().size_changed.connect(_adapter_ecran)
	var rendu: String = RenderingServer.get_current_rendering_method()
	var disponibles := Qualite.compatibles(niveaux, rendu, tactile)
	choisir_niveau("mobile_equilibre" if tactile else disponibles[0])
	_adapter_ecran()
	if tactile:
		var interface := InterfaceTactile.new()
		interface.vitrine = self
		add_child(interface)
		if get_tree().root.has_meta("retour_au_jeu"):
			_bouton_retour()
		return
	_creer_interface()
	if get_tree().root.has_meta("retour_au_jeu"):
		_bouton_retour()
	if "--diagnostic" in OS.get_cmdline_user_args():
		_aide.visible = false
		var diagnostic := Diagnostic.new()
		diagnostic.vitrine = self
		add_child(diagnostic)
		diagnostic.executer_pc.call_deferred()


## Quand la vitrine est ouverte depuis le menu du jeu.
func _bouton_retour() -> void:
	var calque := CanvasLayer.new()
	calque.layer = 3
	add_child(calque)
	var b := Button.new()
	b.text = "Retour au jeu"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(130, 44)
	b.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	b.pressed.connect(func() -> void:
		get_tree().change_scene_to_file.call_deferred("res://scenes/jeu.tscn"))
	calque.add_child(b)


func _exit_tree() -> void:
	Materiaux.vider()


## Portrait ou paysage : la largeur du village doit rester visible.
func _adapter_ecran() -> void:
	var ecran := DisplayServer.window_get_size()
	var portrait := ecran.x < ecran.y
	_camera.keep_aspect = Camera3D.KEEP_WIDTH if portrait else Camera3D.KEEP_HEIGHT
	_camera.fov = 60 if portrait else 55
	get_viewport().scaling_3d_scale = Qualite.echelle_3d(niveaux[niveau_actif], ecran)


func choisir_niveau(cle: String) -> void:
	niveau_actif = cle
	Qualite.appliquer(niveaux[cle], _env, _soleil, _lampes, _pluie, get_viewport())


## Trajet de caméra identique pour chaque mesure.
func regler_orbite(t: float) -> void:
	_angle = 0.55 + sin(t * TAU) * 0.6
	_placer_camera()


func _process(delta: float) -> void:
	_temps += delta
	var pulsation := 0.5 + 0.5 * sin(_temps * 2.4)
	_peau_alien.emission_energy_multiplier = 0.6 + 2.2 * pulsation
	_halo_alien.light_energy = 1.0 + 2.0 * pulsation
	if not tactile:
		_aide.text = "%s — %d images/s\n1 à 4 : qualité · glisser : tourner · molette : zoom · F12 : capture" % [
			niveaux[niveau_actif]["nom"], Engine.get_frames_per_second()]


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_doigts[event.index] = event.position
		else:
			_doigts.erase(event.index)
	elif event is InputEventScreenDrag:
		var avant := _ecart_doigts()
		_doigts[event.index] = event.position
		if _doigts.size() == 1:
			_tourner(event.relative)
		elif _doigts.size() == 2 and avant > 0.0:
			_zoomer(avant / maxf(1.0, _ecart_doigts()))
	elif event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return # Souris simulée par le doigt : déjà traité ci-dessus.
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_tourner(event.relative)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoomer(0.93)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoomer(1.07)
	elif event is InputEventKey and event.pressed and not event.echo and not tactile:
		var rang: int = event.keycode - KEY_1
		if rang >= 0 and rang < Qualite.ORDRE.size():
			var cle := Qualite.ORDRE[rang]
			if cle in Qualite.compatibles(niveaux, RenderingServer.get_current_rendering_method()):
				choisir_niveau(cle)
		elif event.keycode == KEY_F12:
			get_viewport().get_texture().get_image().save_png("user://capture_%d.png" % Time.get_ticks_msec())


func _ecart_doigts() -> float:
	if _doigts.size() != 2:
		return 0.0
	var positions := _doigts.values()
	return (positions[0] as Vector2).distance_to(positions[1])


func _tourner(deplacement: Vector2) -> void:
	_angle -= deplacement.x * 0.006
	_hauteur = clampf(_hauteur + deplacement.y * 0.004, 0.08, 1.3)
	_placer_camera()


func _zoomer(facteur: float) -> void:
	_distance = clampf(_distance * facteur, 6.0, 40.0)
	_placer_camera()


func _placer_camera() -> void:
	var direction := Vector3(sin(_angle) * cos(_hauteur), sin(_hauteur), cos(_angle) * cos(_hauteur))
	_camera.position = CIBLE + direction * _distance
	_camera.look_at(CIBLE)


func _creer_ambiance() -> void:
	var ciel := ProceduralSkyMaterial.new()
	ciel.sky_top_color = Color(0.012, 0.018, 0.035)
	ciel.sky_horizon_color = Color(0.06, 0.08, 0.13)
	ciel.ground_horizon_color = Color(0.04, 0.05, 0.08)
	ciel.ground_bottom_color = Color(0.005, 0.006, 0.01)
	_env.background_mode = Environment.BG_SKY
	_env.sky = Sky.new()
	_env.sky.sky_material = ciel
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env.glow_intensity = 0.7
	_env.glow_bloom = 0.04
	_env.volumetric_fog_density = 0.028
	_env.volumetric_fog_albedo = Color(0.65, 0.72, 0.85)
	_env.fog_light_color = Color(0.07, 0.09, 0.14)
	_env.fog_density = 0.012
	_env.adjustment_enabled = true
	_env.adjustment_contrast = 1.08
	_env.adjustment_saturation = 1.05
	var monde := WorldEnvironment.new()
	monde.environment = _env
	add_child(monde)
	_soleil.light_color = Color(0.55, 0.68, 1.0)
	_soleil.light_energy = 0.45
	_soleil.rotation_degrees = Vector3(-38, -35, 0)
	_soleil.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_soleil.directional_shadow_max_distance = 70
	add_child(_soleil)


func _creer_sol() -> void:
	var matiere := ShaderMaterial.new()
	matiere.shader = preload("res://shaders/sol_mouille.gdshader")
	matiere.set_shader_parameter("bruit_flaques", Materiaux.bruit(7, 0.008))
	matiere.set_shader_parameter("relief", Materiaux.bruit(8, 0.03, true, 6.0))
	matiere.set_shader_parameter("grain", Materiaux.bruit(9, 0.05))
	var plan := PlaneMesh.new()
	plan.size = Vector2(90, 90)
	_objet(plan, matiere, Vector3.ZERO)


func _creer_village() -> void:
	var murs := Materiaux.matiere(Color(0.30, 0.19, 0.11), 0.75, 0.0, 2, 0.45)
	var pierre := Materiaux.matiere(Color(0.28, 0.29, 0.31), 0.6, 0.0, 3, 0.6)
	var toit := Materiaux.matiere(Color(0.10, 0.11, 0.13), 0.22, 0.25, 4, 0.7)
	_chalet(Vector3(-8, 0, -4), 0.5, murs, pierre, toit)
	_chalet(Vector3(0.5, 0, -8), 0.0, murs, pierre, toit)
	_chalet(Vector3(9, 0, -3), -0.65, murs, pierre, toit)
	_chalet(Vector3(-13, 0, 5), 1.4, murs, pierre, toit)
	_chalet(Vector3(15, 0, -1), -1.3, murs, pierre, toit)
	_reverbere(Vector3(-3.5, 0, -2.5))
	_reverbere(Vector3(5.5, 0, 1.0))
	var bois := Materiaux.matiere(Color(0.35, 0.25, 0.14), 0.5, 0.0, 5, 1.2)
	var acier := Materiaux.matiere(Color(0.22, 0.30, 0.38), 0.3, 0.85, 6, 1.0)
	for i in 7:
		var taille := _hasard.randf_range(0.6, 1.1)
		var caisse := _boite(Vector3.ONE * taille, acier if i % 3 == 0 else bois,
			Vector3(_hasard.randf_range(3.0, 7.0), taille / 2.0, _hasard.randf_range(4.0, 7.0)))
		caisse.rotation.y = _hasard.randf() * TAU


func _chalet(position_: Vector3, orientation: float, murs: Material, pierre: Material,
		toit: Material) -> void:
	var chalet := Node3D.new()
	chalet.position = position_
	chalet.rotation.y = orientation
	add_child(chalet)
	_boite(Vector3(5.4, 0.7, 4.4), pierre, Vector3(0, 0.35, 0), chalet)
	_boite(Vector3(5.0, 2.4, 4.0), murs, Vector3(0, 1.9, 0), chalet)
	var pignon := PrismMesh.new()
	pignon.size = Vector3(5.0, 1.7, 4.0)
	_objet(pignon, murs, Vector3(0, 3.95, 0), chalet)
	for cote: float in [-1.0, 1.0]:
		var pan := _boite(Vector3(3.45, 0.18, 4.9), toit, Vector3(cote * 1.42, 3.99, 0), chalet)
		pan.rotation.z = -cote * atan2(1.7, 2.5)
	var vitre := Materiaux.lumineux(AMBRE, 2.6)
	for x: float in [-1.5, 1.5]:
		_boite(Vector3(0.9, 0.8, 0.05), vitre, Vector3(x, 1.95, 2.02), chalet)
		_boite(Vector3(0.07, 0.86, 0.08), murs, Vector3(x, 1.95, 2.04), chalet)
		_boite(Vector3(0.96, 0.07, 0.08), murs, Vector3(x, 1.95, 2.04), chalet)
	_boite(Vector3(1.0, 1.8, 0.08), toit, Vector3(0, 1.6, 2.02), chalet)
	var lueur := OmniLight3D.new()
	lueur.position = Vector3(0, 1.9, 2.9)
	lueur.light_color = AMBRE
	lueur.light_energy = 1.6
	lueur.omni_range = 6.0
	chalet.add_child(lueur)


func _reverbere(position_: Vector3) -> void:
	var fer := Materiaux.matiere(Color(0.12, 0.13, 0.15), 0.35, 0.9, 10, 2.0)
	_cylindre(0.07, 0.1, 4.0, fer, position_ + Vector3(0, 2, 0))
	_boite(Vector3(0.36, 0.22, 0.36), Materiaux.lumineux(AMBRE, 5.0), position_ + Vector3(0, 4.1, 0))
	var lampe := SpotLight3D.new()
	lampe.position = position_ + Vector3(0, 3.95, 0)
	lampe.rotation_degrees.x = -90
	lampe.light_color = AMBRE
	lampe.light_energy = 9.0
	lampe.light_volumetric_fog_energy = 2.0
	lampe.spot_range = 9.0
	lampe.spot_angle = 55
	add_child(lampe)
	_lampes.append(lampe)


func _creer_foret() -> void:
	var tronc := Materiaux.matiere(Color(0.16, 0.11, 0.08), 0.8, 0.0, 11, 1.5)
	var aiguilles := Materiaux.matiere(Color(0.06, 0.13, 0.10), 0.45, 0.0, 12, 1.5)
	for i in 90:
		var angle := _hasard.randf() * TAU
		var rayon := _hasard.randf_range(17.0, 38.0)
		var pied := Vector3(cos(angle) * rayon, 0, sin(angle) * rayon)
		var taille := _hasard.randf_range(0.8, 1.5)
		_cylindre(0.15, 0.22, 1.6 * taille, tronc, pied + Vector3(0, 0.8 * taille, 0))
		for etage in 3:
			_cylindre(0.0, (1.7 - etage * 0.42) * taille, 1.8 * taille, aiguilles,
				pied + Vector3(0, (2.0 + etage * 1.05) * taille, 0))


func _creer_soldat(position_: Vector3, orientation: float) -> void:
	var soldat := Node3D.new()
	soldat.position = position_
	soldat.rotation.y = orientation
	add_child(soldat)
	var toile := Materiaux.matiere(Color(0.20, 0.24, 0.22), 0.8, 0.0, 13, 3.0)
	var plaque := Materiaux.matiere(Color(0.25, 0.36, 0.48), 0.28, 0.85, 14, 3.0)
	for x: float in [-0.14, 0.14]:
		_capsule(0.11, 0.85, toile, Vector3(x, 0.43, 0), soldat)
	_capsule(0.27, 0.8, toile, Vector3(0, 1.15, 0), soldat)
	_boite(Vector3(0.46, 0.45, 0.3), plaque, Vector3(0, 1.22, -0.08), soldat)
	_capsule(0.16, 0.34, plaque, Vector3(0, 1.69, 0), soldat)
	_boite(Vector3(0.22, 0.06, 0.04), Materiaux.lumineux(AMBRE, 3.0), Vector3(0, 1.7, -0.16), soldat)
	_boite(Vector3(0.09, 0.12, 0.85), plaque, Vector3(0.22, 1.18, -0.38), soldat)
	# L'avant du soldat est l'axe -Z.
	var torche := SpotLight3D.new()
	torche.position = Vector3(0.22, 1.2, -0.85)
	torche.rotation_degrees.x = -7
	torche.light_color = Color(0.85, 0.92, 1.0)
	torche.light_energy = 14.0
	torche.light_volumetric_fog_energy = 3.0
	torche.spot_range = 16.0
	torche.spot_angle = 19
	soldat.add_child(torche)
	_lampes.append(torche)


func _creer_alien(position_: Vector3) -> void:
	var alien := Node3D.new()
	alien.position = position_
	alien.rotation.y = -0.9
	add_child(alien)
	_peau_alien = Materiaux.lumineux(CYAN, 1.5)
	_peau_alien.albedo_color = Color(0.2, 0.7, 0.8, 0.55)
	_peau_alien.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	_peau_alien.roughness = 0.12
	_peau_alien.rim_enabled = true
	var coeur := Materiaux.lumineux(VIOLET, 4.0)
	for x: float in [-0.3, 0.3]:
		var patte := _capsule(0.08, 1.2, _peau_alien, Vector3(x, 0.55, 0), alien)
		patte.rotation.z = x * 0.9
		var bras := _capsule(0.06, 1.1, _peau_alien, Vector3(x * 1.6, 1.45, -0.15), alien)
		bras.rotation = Vector3(0.5, 0, x * 1.5)
	_capsule(0.26, 0.95, _peau_alien, Vector3(0, 1.45, 0), alien)
	_capsule(0.08, 0.35, coeur, Vector3(0, 1.5, 0), alien)
	_capsule(0.2, 0.62, _peau_alien, Vector3(0, 2.15, -0.12), alien).rotation.x = 1.1
	for x: float in [-0.09, 0.09]:
		_capsule(0.04, 0.1, coeur, Vector3(x, 2.2, -0.4), alien)
	_halo_alien.position = Vector3(0, 1.5, 0)
	_halo_alien.light_color = CYAN.lerp(VIOLET, 0.35)
	_halo_alien.omni_range = 6.0
	_halo_alien.light_volumetric_fog_energy = 2.0
	alien.add_child(_halo_alien)
	_lampes.append(_halo_alien)


func _creer_pluie() -> void:
	var goutte := QuadMesh.new()
	goutte.size = Vector2(0.012, 0.45)
	var eau := StandardMaterial3D.new()
	eau.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eau.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	eau.albedo_color = Color(0.6, 0.72, 0.9, 0.22)
	eau.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	eau.billboard_keep_scale = true
	goutte.material = eau
	var chute := ParticleProcessMaterial.new()
	chute.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	chute.emission_box_extents = Vector3(24, 0.5, 24)
	chute.direction = Vector3(0.08, -1, 0)
	chute.spread = 1.5
	chute.initial_velocity_min = 13.0
	chute.initial_velocity_max = 16.0
	chute.gravity = Vector3(0, -4, 0)
	_pluie.process_material = chute
	_pluie.draw_pass_1 = goutte
	_pluie.amount = 6000
	_pluie.lifetime = 0.9
	_pluie.preprocess = 1.0
	_pluie.position.y = 13
	_pluie.visibility_aabb = AABB(Vector3(-28, -16, -28), Vector3(56, 20, 56))
	add_child(_pluie)


func _creer_interface() -> void:
	var calque := CanvasLayer.new()
	add_child(calque)
	_aide.position = Vector2(24, 18)
	_aide.add_theme_font_size_override("font_size", 22)
	_aide.add_theme_color_override("font_outline_color", Color.BLACK)
	_aide.add_theme_constant_override("outline_size", 6)
	calque.add_child(_aide)


func _objet(maillage: Mesh, matiere: Material, position_: Vector3, parent: Node = self) -> MeshInstance3D:
	var objet := MeshInstance3D.new()
	objet.mesh = maillage
	objet.material_override = matiere
	objet.position = position_
	objet.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	parent.add_child(objet)
	return objet


func _boite(taille: Vector3, matiere: Material, position_: Vector3, parent: Node = self) -> MeshInstance3D:
	var maillage := BoxMesh.new()
	maillage.size = taille
	return _objet(maillage, matiere, position_, parent)


func _cylindre(haut: float, bas: float, hauteur: float, matiere: Material, position_: Vector3) -> MeshInstance3D:
	var maillage := CylinderMesh.new()
	maillage.top_radius = haut
	maillage.bottom_radius = bas
	maillage.height = hauteur
	maillage.radial_segments = 12
	return _objet(maillage, matiere, position_)


func _capsule(rayon: float, hauteur: float, matiere: Material, position_: Vector3, parent: Node) -> MeshInstance3D:
	var maillage := CapsuleMesh.new()
	maillage.radius = rayon
	maillage.height = hauteur
	return _objet(maillage, matiere, position_, parent)
