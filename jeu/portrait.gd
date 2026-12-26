## Portrait d'un soldat : son personnage en 3D, cadré sur le visage.
extends Control

const Personnage := preload("res://jeu/personnage.gd")
const Matieres := preload("res://jeu/matieres.gd")

var graine := -1

var _vue := SubViewport.new()
var _modele: Node3D
var _objectif := Camera3D.new()
var _a_refaire := 0


func _init(graine_: int = 0, taille: float = 52.0) -> void:
	custom_minimum_size = Vector2(taille, taille)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cote := clampi(int(taille * 2.5), 128, 256)
	_vue.size = Vector2i(cote, cote)
	_vue.own_world_3d = true
	# Sur téléphone, pas de MSAA (certains pilotes plantent) : on calcule l'image deux fois plus grande.
	if Matieres.etc:
		_vue.size *= 2
	else:
		_vue.msaa_3d = Viewport.MSAA_4X
	_vue.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_vue)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.035, 0.06, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.55, 0.75)
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var monde := WorldEnvironment.new()
	monde.environment = env
	_vue.add_child(monde)
	# Lumière chaude de face, liseré froid par derrière.
	for l: Array in [[Vector3(-32, 138, 0), Color(1.0, 0.90, 0.78), 0.85], [Vector3(-20, -28, 0), Color(0.45, 0.8, 1.0), 0.9]]:
		var soleil := DirectionalLight3D.new()
		soleil.rotation_degrees = l[0]
		soleil.light_color = l[1]
		soleil.light_energy = l[2]
		_vue.add_child(soleil)
	_objectif.fov = 17.5
	_vue.add_child(_objectif)
	var image := TextureRect.new()
	image.texture = _vue.get_texture()
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(image)
	changer(graine_)


func changer(graine_: int) -> void:
	if graine_ == graine:
		return
	graine = graine_
	# Les femmes (visages impairs) sont un peu moins grandes : le cadre suit le regard.
	var regard := 1.565 if graine_ % 2 == 1 else 1.645
	_objectif.look_at_from_position(Vector3(-0.32, regard + 0.05, -1.2), Vector3(0, regard, 0))
	if _modele != null:
		_modele.queue_free()
	var p := Personnage.new()
	_modele = p
	_vue.add_child(p)
	p.creer_humain(Color(0.19, 0.24, 0.2), Color(0.22, 0.27, 0.24), Color(1.0, 0.68, 0.35), false, "treillis", graine)
	p.au_repos()
	p.process_mode = Node.PROCESS_MODE_DISABLED
	_vue.render_target_update_mode = SubViewport.UPDATE_ONCE
	_a_refaire = 6
	set_process(true)


## Une image unique peut tomber avant que la tête soit prête (vu une fois, machine saturée) :
## on redessine deux fois de plus, puis on s'arrête.
func _process(_delta: float) -> void:
	_a_refaire -= 1
	if _a_refaire % 3 == 0:
		_vue.render_target_update_mode = SubViewport.UPDATE_ONCE
	if _a_refaire <= 0:
		set_process(false)
