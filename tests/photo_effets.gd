## Banc d'essai des effets de combat, sur un sol nu : planche de six instants.
## xvfb-run -a godot --path . --fixed-fps 30 -s tests/photo_effets.gd -- --sortie=/chemin/nom.png --effet=explosion [--jour]
## Effets : explosion, plasma, feu, tir, rayon, roquette, impacts, fumee.
extends SceneTree

const Effets := preload("res://jeu/effets.gd")

var _args := {"sortie": "", "effet": "explosion", "instants": "2,6,12,24,45,80"}


func _init() -> void:
	for a: String in OS.get_cmdline_user_args():
		var c := a.trim_prefix("--").split("=")
		_args[c[0]] = c[1] if c.size() > 1 else "oui"
	_derouler.call_deferred()


func _derouler() -> void:
	var jour := _args.has("jour")
	var monde := Node3D.new()
	root.add_child(monde)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.6, 0.7) if jour else Color(0.02, 0.03, 0.06)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.8, 1.0) if jour else Color(0.3, 0.4, 0.7)
	env.ambient_light_energy = 0.8 if jour else 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.2
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.04
	var we := WorldEnvironment.new()
	we.environment = env
	monde.add_child(we)
	var lune := DirectionalLight3D.new()
	lune.rotation_degrees = Vector3(-45, 150, 0)
	lune.light_energy = 2.2 if jour else 0.7
	lune.light_color = Color(1, 0.95, 0.88) if jour else Color(0.6, 0.7, 1.0)
	lune.shadow_enabled = true
	monde.add_child(lune)
	var corps := StaticBody3D.new()
	var f := CollisionShape3D.new()
	f.shape = WorldBoundaryShape3D.new()
	corps.add_child(f)
	monde.add_child(corps)
	var gris := StandardMaterial3D.new()
	gris.albedo_color = Color(0.35, 0.34, 0.33)
	for b: Array in [[Vector3(40, 0.2, 40), Vector3(0, -0.1, 0)], [Vector3(6, 2.2, 0.3), Vector3(0, 1.1, -3.4)], [Vector3(0.5, 1.75, 0.5), Vector3(2.2, 0.87, 0.6)]]:
		var m := MeshInstance3D.new()
		var boite := BoxMesh.new()
		boite.size = b[0]
		m.mesh = boite
		m.material_override = gris
		m.position = b[1]
		monde.add_child(m)
	var camera := Camera3D.new()
	camera.fov = 48
	monde.add_child(camera)
	camera.look_at_from_position(Vector3(2.0, 7.0, 8.2) if _args["effet"] != "impacts" else Vector3(1.0, 3.6, 4.6), Vector3(0, 0.8, 0) if _args["effet"] != "impacts" else Vector3(-0.3, 0.8, -1))
	for i in 3:
		await process_frame
	_lancer(monde)
	var planche := Image.create(640 * 3, 360 * 2, false, Image.FORMAT_RGB8)
	var k := 0
	var n := 0
	for t: String in String(_args["instants"]).split(","):
		while n < int(t):
			await process_frame
			n += 1
			if n % 14 == 0 and _args["effet"] in ["tir", "rayon"]:
				_lancer(monde)
		await RenderingServer.frame_post_draw
		var i := root.get_texture().get_image()
		i.convert(Image.FORMAT_RGB8)
		i.resize(640, 360, Image.INTERPOLATE_LANCZOS)
		planche.blit_rect(i, Rect2i(0, 0, 640, 360), Vector2i(k % 3 * 640, k / 3 * 360))
		k += 1
	planche.save_png(_args["sortie"])
	Effets.vider()
	load("res://scripts/fermeture.gd").fermer(self)


func _lancer(monde: Node3D) -> void:
	var de := Vector3(-4.5, 1.4, 1.5)
	var vers := Vector3(2.0, 1.2, 0.6)
	match _args["effet"]:
		"explosion", "plasma":
			var centre := Vector3(0, 0.8, 0)
			var chaud: Array = Effets.PLASMA if _args["effet"] == "plasma" else Effets.FEU
			Effets.eclair(monde, centre, (chaud[1] as Color).lerp(chaud[2], 0.45), 7.0, 12.0, 0.7, true)
			Effets.explosion(monde, centre, 2.0, chaud)
			Effets.marque(monde, Vector3(0, 0.02, 0), 5.0, Color(1, 1, 1, 0.95))
		"feu":
			for p: Vector3 in [Vector3(-1.5, 0, 0), Vector3(0, 0, 0), Vector3(0, 0, 1.5)]:
				monde.add_child(Effets.flammes(p))
		"fumee":
			for p: Vector3 in [Vector3(-1.5, 0, 0), Vector3(0, 0, 0), Vector3(0, 0, 1.5), Vector3(-1.5, 0, 1.5)]:
				monde.add_child(Effets.fumee(p))
			monde.add_child(Effets.panache(Vector3(5, 0, -5), 2.5, 9.0))
		"tir":
			for c: Array in [[Color(1.0, 0.75, 0.35), 0.035, 0.0], [Color(0.3, 1.0, 0.7), 0.08, 2.0]]:
				var d := Vector3(0, 0, c[2])
				Effets.bouche(monde, de + d, (vers - de).normalized(), c[0], 0.7)
				Effets.eclair(monde, de + d, c[0], 2.5, 5.0, 0.14)
				Effets.trace(monde, de + d, vers + d, c[0], c[1])
		"rayon":
			Effets.rayon(monde, de, vers, Color(0.3, 0.9, 1.0), 0.09, 0.35)
			Effets.rayon(monde, de + Vector3(0, 0, 2), vers + Vector3(0, 0, 2), Color(0.75, 0.35, 1.0), 0.2, 0.45)
		"roquette":
			Effets.roquette(monde, de + Vector3(-1, 0, 2), Vector3(4, 0.8, -2))
		"impacts":
			var x := -2.6
			for s: String in ["brique", "bois", "metal", "terre", "neige", "verre"]:
				var p := Vector3(x, 1.2, -3.24)
				Effets.impact(monde, p, Vector3(0, 0, -1), Color(1.0, 0.75, 0.35), false, s)
				Effets.marque(monde, p, 0.55, Color(1, 1, 1, 1), false, "fx_trou", Vector3(0, 0, 1))
				x += 1.05
			Effets.sang(monde, monde, Vector3(-1.5, 1.2, 1), 0.0, Color(0.42, 0.02, 0.02, 0.95), false, Vector3(1, 0, 0))
			Effets.sang(monde, monde, Vector3(-1.5, 1.2, 3), 0.0, Color(0.25, 0.85, 0.95, 0.85), true, Vector3(1, 0, 0))
