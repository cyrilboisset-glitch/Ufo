## Aligne les personnages et les photographie.
## xvfb-run -a godot --path . -s tests/photo_modeles.gd -- --sortie=/chemin/nom [--qui=humains|aliens] [--etat=tir]
extends SceneTree

const Personnage := preload("res://jeu/personnage.gd")

var _args := {"sortie": "", "qui": "humains", "etat": "repos", "bas": "", "seuls": ""}


func _init() -> void:
	for a: String in OS.get_cmdline_user_args():
		var c := a.trim_prefix("--").split("=")
		_args[c[0]] = c[1] if c.size() > 1 else "oui"
	_derouler.call_deferred()


func _derouler() -> void:
	create_timer(300.0, true, false, true).timeout.connect(func() -> void: quit(2))
	var scene := Node3D.new()
	root.add_child(scene)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.18, 0.22)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.52, 0.65)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.15
	env.glow_enabled = true
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	scene.add_child(we)
	var soleil := DirectionalLight3D.new()
	soleil.light_energy = 1.6
	soleil.light_color = Color(1.0, 0.93, 0.85)
	soleil.rotation_degrees = Vector3(-42, 35, 0)
	soleil.shadow_enabled = true
	scene.add_child(soleil)
	var contre := DirectionalLight3D.new()
	contre.light_energy = 0.9
	contre.light_color = Color(0.55, 0.7, 1.0)
	contre.rotation_degrees = Vector3(-20, -140, 0)
	scene.add_child(contre)
	var sol := MeshInstance3D.new()
	var plan := PlaneMesh.new()
	plan.size = Vector2(40, 20)
	sol.mesh = plan
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.22, 0.23, 0.25)
	m.roughness = 0.8
	sol.material_override = m
	scene.add_child(sol)

	var qui: Array = []
	if _args["qui"] == "humains":
		for d: Array in [["treillis", "fusil"], ["treillis", "pistolet"], ["composite", "mitrailleuse"], ["composite", "precision"],
				["egide", "resonance"], ["egide", "roquettes"], ["composite", "electro"], ["", ""]]:
			var p := Personnage.new()
			scene.add_child(p)
			if d[0] == "":
				p.camp = 2
				p.creer_humain(Color(0.45, 0.18, 0.16), Color(0.3, 0.3, 0.3), Color.ORANGE, true, "", 3)
			else:
				var tenue: Color = {"treillis": Color(0.19, 0.24, 0.2), "composite": Color(0.16, 0.2, 0.27), "egide": Color(0.1, 0.12, 0.17)}[d[0]]
				var plaques: Color = {"treillis": Color(0.22, 0.27, 0.24), "composite": Color(0.27, 0.4, 0.54), "egide": Color(0.62, 0.66, 0.75)}[d[0]]
				p.creer_humain(tenue, plaques, Color(1.0, 0.65, 0.28), false, d[0], qui.size() + 1)
				p.equiper(d[1])
			qui.append(p)
	else:
		for n: String in ["sondeur", "arpenteur", "echo", "ravisseur", "carapace", "essaim", "choeur", "architecte"]:
			var p := Personnage.new()
			scene.add_child(p)
			p.creer_alien(n)
			qui.append(p)
	if _args["seuls"] != "":
		var plage: PackedStringArray = _args["seuls"].split("-")
		var gardes: Array = []
		for i in qui.size():
			if i >= int(plage[0]) and i <= int(plage[1]):
				gardes.append(qui[i])
			else:
				qui[i].queue_free()
		qui = gardes
	var pas := 1.15 if _args["qui"] == "humains" else 1.75
	for i in qui.size():
		var p: Node3D = qui[i]
		p.position = Vector3((i - (qui.size() - 1) / 2.0) * pas, 0, 0)
		p.rotation.y = PI - 0.5
		p.etat = _args["etat"]
		p.accroupi = _args["bas"] != ""

	var camera := Camera3D.new()
	scene.add_child(camera)
	camera.fov = 26
	var large := pas * qui.size()
	var vues := [Vector3(0, 2.2, large * 1.28), Vector3(-large * 0.55, 3.6, large * 1.0)]
	for n in vues.size():
		camera.position = vues[n]
		camera.look_at(Vector3(0, 1.05, 0))
		for i in int(_args.get("images","50")):
			if _args["etat"] == "tir":
				for p in qui:
					p.etat = "tir"
					p._fin_geste = 500.0
					p._duree_geste = 1000.0
			await process_frame
		await RenderingServer.frame_post_draw
		if _args["sortie"] != "":
			root.get_texture().get_image().save_png("%s_%d.png" % [_args["sortie"], n + 1])
	load("res://scripts/fermeture.gd").fermer(self)
