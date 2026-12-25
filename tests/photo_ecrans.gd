## Photographie les écrans de la partie stratégie, sans combat.
## xvfb-run -a godot --path . -s tests/photo_ecrans.gd -- --sortie=/chemin [--ecrans=titre,globe,…]
extends SceneTree

const Campagne := preload("res://regles/campagne.gd")

var _args := {"sortie": "", "ecrans": "titre,globe,alertes,preparation,soldats,fiche,recherche,regions", "heure": "14"}
var _campagne: RefCounted
var _mission := -1


func _init() -> void:
	for a: String in OS.get_cmdline_user_args():
		var c := a.trim_prefix("--").split("=")
		_args[c[0]] = c[1] if c.size() > 1 else "oui"
	_derouler.call_deferred()


func _photo(nom: String) -> void:
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_args["sortie"], nom])
	print("photo ", nom)


func _derouler() -> void:
	create_timer(240.0, true, false, true).timeout.connect(func() -> void: quit(2))
	var jeu: Node = load("res://scenes/jeu.tscn").instantiate()
	root.add_child(jeu)
	await process_frame
	var ecrans := String(_args["ecrans"]).split(",")
	if "titre" in ecrans:
		await _photo("titre")
	_campagne = Campagne.new()
	_campagne.nouvelle("veteran", false, 11)
	_campagne.s["t"] = int(_campagne.s["t"] / 1440) * 1440 + int(_args["heure"]) * 60
	var base: Dictionary = _campagne.s["bases"][0]
	var m: Dictionary = _campagne._creer_mission("crash", Vector2(base["lat"] - 9.0, base["lon"] + 11.0), "porteur")
	_campagne._creer_mission("ville", Vector2(base["lat"] + 6.0, base["lon"] - 9.0), "porteur")
	_mission = m["id"]
	var armures := ["treillis", "composite", "egide"]
	for i in _campagne.s["soldats"].size():
		_campagne.s["soldats"][i]["armure"] = armures[i % 3]
	jeu._fermer_menu()
	jeu.campagne = _campagne
	jeu._strategie()
	var e: Node = jeu.ecran
	var fenetres := {
		"globe": func() -> void: e._fermer(),
		"alertes": func() -> void: e._fenetre_missions(),
		"preparation": func() -> void: e._fenetre_preparation(_mission),
		"soldats": func() -> void: e._fenetre_soldats(),
		"fiche": func() -> void: e._fenetre_soldat(_campagne.s["soldats"][1]["id"], -1),
		"recherche": func() -> void: e._fenetre_recherche(),
		"fabrication": func() -> void: e._fenetre_fabrication(),
		"regions": func() -> void: e._fenetre_regions(),
		"encyclopedie": func() -> void:
			_campagne.s["recherche"]["faites"].append_array(["autopsie_arpenteur", "autopsie_ravisseur"])
			e._fenetre_encyclopedie(),
		"base": func() -> void:
			e._fermer()
			e._montrer_base(),
	}
	for nom: String in fenetres:
		if nom in ecrans:
			fenetres[nom].call()
			await _photo(nom)
	load("res://scripts/fermeture.gd").fermer(self)
