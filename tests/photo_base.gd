## Photographie la base avec toutes ses salles.
## xvfb-run -a godot --path . -s tests/photo_base.gd -- --sortie=/chemin/nom
extends SceneTree

const Campagne := preload("res://regles/campagne.gd")

var _sortie := ""


func _init() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--sortie="):
			_sortie = a.trim_prefix("--sortie=")
	_derouler.call_deferred()


func _derouler() -> void:
	create_timer(420.0, true, false, true).timeout.connect(func() -> void: quit(2))
	var jeu: Node = load("res://scenes/jeu.tscn").instantiate()
	root.add_child(jeu)
	await process_frame
	var campagne := Campagne.new()
	campagne.nouvelle("veteran", false, 11)
	var base: Dictionary = campagne.s["bases"][0]
	var types := ["quartiers", "laboratoire", "atelier", "entrepot", "hangar", "radar", "confinement", "tourelle"]
	var i := 0
	for y in 3:
		for x in 4:
			var c := Vector2i(1 + x, 1 + y)
			if base["cases"].has(c) or i >= types.size():
				continue
			base["cases"][c] = {"type": types[i], "reste": 0}
			i += 1
	campagne.s["specimens"] = ["arpenteur", "sondeur"]
	jeu._fermer_menu()
	jeu.campagne = campagne
	jeu._strategie()
	var e: Node = jeu.ecran
	for k in 10:
		await process_frame
	e._montrer_base()
	for k in 40:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_sortie + "_1.png")
	load("res://scripts/fermeture.gd").fermer(self)
