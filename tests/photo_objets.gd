## Planche de modèles du décor, côte à côte.
## xvfb-run -a godot --path . -s tests/photo_objets.gd -- --sortie=/chemin/nom.png --noms=clim,citerne [--pas=2.5]
extends SceneTree

const Decors := preload("res://jeu/decors.gd")

var _args := {"sortie": "", "noms": "clim", "pas": "2.6", "colonnes": "6"}


func _init() -> void:
	for a: String in OS.get_cmdline_user_args():
		var c := a.trim_prefix("--").split("=")
		_args[c[0]] = c[1] if c.size() > 1 else "oui"
	_derouler.call_deferred()


func _derouler() -> void:
	var monde := Node3D.new()
	root.add_child(monde)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.18, 0.22)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.58, 0.72)
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.15
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	monde.add_child(we)
	var soleil := DirectionalLight3D.new()
	soleil.light_energy = 2.0
	soleil.light_color = Color(1.0, 0.93, 0.85)
	soleil.rotation_degrees = Vector3(-42, 35, 0)
	soleil.shadow_enabled = true
	monde.add_child(soleil)
	Decors.vider()
	var noms: PackedStringArray = String(_args["noms"]).split(",")
	var pas := float(_args["pas"])
	var colonnes := mini(int(_args["colonnes"]), noms.size())
	var lignes := ceili(float(noms.size()) / colonnes)
	for i in noms.size():
		Decors.poser(monde, noms[i], Vector3((i % colonnes - (colonnes - 1) / 2.0) * pas, 0, (i / colonnes - (lignes - 1) / 2.0) * pas), 0.35)
	var sol := Decors.poser(monde, noms[0], Vector3(0, -100, 0))
	sol.mesh = PlaneMesh.new()
	(sol.mesh as PlaneMesh).size = Vector2(60, 60)
	sol.position = Vector3.ZERO
	var gris := StandardMaterial3D.new()
	gris.albedo_color = Color(0.24, 0.25, 0.27)
	sol.material_override = gris
	var camera := Camera3D.new()
	camera.fov = 40
	monde.add_child(camera)
	var large := maxf(colonnes * pas * 0.62, lignes * pas * 1.0)
	camera.look_at_from_position(Vector3(0, large * 1.15, large * 1.65), Vector3(0, pas * 0.18, 0))
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_args["sortie"])
	load("res://scripts/fermeture.gd").fermer(self)
