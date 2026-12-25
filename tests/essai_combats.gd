## Fait jouer chaque type de mission à l'écran par le robot, et prend des photos.
## xvfb-run -a godot --path . -s tests/essai_combats.gd -- --photos=/chemin [--types=ville,nid]
extends SceneTree

const Bot := preload("res://tests/bot.gd")
const Campagne := preload("res://regles/campagne.gd")
const Combat := preload("res://regles/combat.gd")

const TYPES := ["crash", "pose", "ville", "nid", "defense", "fosse1", "fosse2"]

var _dossier := ""
var _types: Array = TYPES
var _jeu: Node


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--photos="):
			_dossier = a.trim_prefix("--photos=")
		if a.begins_with("--types="):
			_types = Array(a.trim_prefix("--types=").split(","))
	_derouler.call_deferred()


func _photo(nom: String) -> void:
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	if _dossier != "":
		root.get_texture().get_image().save_png("%s/%s.png" % [_dossier, nom])


func _derouler() -> void:
	_jeu = load("res://scenes/jeu.tscn").instantiate()
	root.add_child(_jeu)
	Engine.time_scale = 12.0
	await process_frame
	for type: String in _types:
		var campagne := Campagne.new()
		campagne.nouvelle("veteran", false, 11)
		var base: Dictionary = campagne.s["bases"][0]
		var m: Dictionary = campagne._creer_mission("fosse1" if type == "fosse2" else type,
			Vector2(base["lat"] + 2.0, base["lon"]), "cathedrale" if type.begins_with("fosse") else "porteur")
		if type == "fosse2":
			m["type"] = "fosse2"
			m["equipage"] = campagne.equipage("fosse2", "cathedrale")
		if type == "defense":
			m["base"] = base["id"]
			m["equipage"] = ["arpenteur", "carapace", "essaim", "ravisseur", "echo", "choeur"]
		if type == "nid":
			m["equipage"] = ["choeur", "architecte", "essaim", "arpenteur", "ravisseur", "carapace"]
		# Tout l'équipement, pour montrer tous les effets.
		var ids: Array = []
		var armes := ["resonance", "roquettes", "electro", "mitrailleuse", "precision", "fusil", "resonance", "electro"]
		var objets := [["grenade", "grenade", "trousse"], ["fumigene", "fusee", "grenade"], ["matraque", "detecteur", "grenade"],
			["breche", "grenade", "trousse"]]
		for i in mini(8, campagne.s["soldats"].size()):
			var f: Dictionary = campagne.s["soldats"][i]
			f["arme"] = armes[i]
			f["armure"] = "egide"
			f["objets"] = objets[i % objets.size()].duplicate()
			f["stats"]["precision"] = 75
			f["stats"]["force"] = 60
			ids.append(f["id"])
		var combat := Combat.new()
		combat.creer(campagne.config_combat(m["id"], ids))
		_jeu._fermer_menu()
		_jeu.campagne = campagne
		_jeu.combat = combat
		_jeu.mission = m["id"]
		_jeu._ecran_combat()
		var e: Node = _jeu.ecran
		for i in 20:
			await process_frame
		await _photo(type + "_1")
		var tours := 0
		var photo_2 := false
		while not combat.e["fini"] and tours < 40:
			tours += 1
			_essayer_objets(combat)
			Bot.jouer_tour(combat)
			await e._derouler()
			if combat.e["fini"]:
				break
			combat.fin_tour()
			await e._derouler()
			if not photo_2 and (not combat.e["vus"].is_empty() or tours >= 6):
				photo_2 = true
				e._suivant_et_maj()
				if not combat.e["vus"].is_empty():
					e.vue.centrer(combat.unite(combat.e["vus"].keys()[0])["p"], true)
				await _photo(type + "_2")
		await _photo(type + "_3")
		print("%s : %s en %d tours" % [type, combat.e["resultat"] if combat.e["fini"] else "interrompu", combat.e["tour"]])
	load("res://scripts/fermeture.gd").fermer(self, 0)


## Lance grenades, fumigènes et fusées dès que possible.
func _essayer_objets(c: RefCounted) -> void:
	for u: Dictionary in c.unites_de(0):
		if c.e["fini"] or not c.actif(u) or u["tourelle"]:
			continue
		for k in u["objets"].size():
			var id: String = u["objets"][k]["id"]
			if id in ["fumigene", "fusee", "detecteur"] and c.e["tour"] == 2:
				var p: Vector3i = u["p"]
				if id != "detecteur":
					p += Vector3i(0, -4, 0)
				c.utiliser(u["id"], k, p)
				break
			if id == "grenade" and not c.e["vus"].is_empty():
				var cible: Dictionary = c.unite(c.e["vus"].keys()[0])
				if c.utiliser(u["id"], k, cible["p"]):
					break
