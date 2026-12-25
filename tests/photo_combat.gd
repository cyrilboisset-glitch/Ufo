## Photographie une mission dès le premier tour, sous plusieurs cadrages.
## xvfb-run -a godot --path . -s tests/photo_combat.gd -- --type=foret --sortie=/chemin/nom [--biome=x] [--tout] [--images=5]
extends SceneTree

const Campagne := preload("res://regles/campagne.gd")
const Combat := preload("res://regles/combat.gd")
const Carte := preload("res://regles/carte.gd")

var _args := {"type": "crash", "sortie": "", "biome": "", "tout": "", "dist": "22,11", "qualite": "", "images": "24"}


func _init() -> void:
	for a: String in OS.get_cmdline_user_args():
		var c := a.trim_prefix("--").split("=")
		_args[c[0]] = c[1] if c.size() > 1 else "oui"
	_derouler.call_deferred()


func _derouler() -> void:
	create_timer(420.0, true, false, true).timeout.connect(func() -> void: quit(2))
	var jeu: Node = load("res://scenes/jeu.tscn").instantiate()
	root.add_child(jeu)
	await process_frame
	var type: String = _args["type"]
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
	var ids: Array = []
	var armures := ["treillis", "composite", "egide"]
	var armes := ["fusil", "roquettes", "electro", "mitrailleuse", "precision", "fusil", "resonance", "pistolet"]
	for i in mini(8, campagne.s["soldats"].size()):
		var f: Dictionary = campagne.s["soldats"][i]
		f["arme"] = armes[i]
		f["armure"] = armures[i % 3]
		ids.append(f["id"])
	var config: Dictionary = campagne.config_combat(m["id"], ids)
	if _args["biome"] != "":
		config["biome"] = _args["biome"]
	if _args.has("jour"):
		config["nuit"] = false
	var combat := Combat.new()
	combat.creer(config)
	jeu._fermer_menu()
	jeu.campagne = campagne
	jeu.combat = combat
	jeu.mission = m["id"]
	if _args["qualite"] != "":
		load("res://jeu/matieres.gd").petit = String(_args["qualite"]).begins_with("mobile")
	jeu._ecran_combat()
	var e: Node = jeu.ecran
	var vue: Node3D = e.vue
	if _args["qualite"] != "":
		vue.appliquer_qualite(load("res://scripts/qualite.gd").charger()[_args["qualite"]])
	for i in int(_args["images"]) + 2:
		await process_frame
	if _args["tout"] != "":
		# Décor entier et Arrivants rassemblés devant l'équipe, pour juger l'image.
		var depart: Vector3i = combat.unites_de(0, false)[0]["p"]
		var places: Array = []
		for r in range(3, 12):
			for dx in range(-r, r + 1):
				var p := Vector3i(depart.x + dx, depart.y - r, 0)
				if Carte.libre(combat.e["carte"], p) and places.size() < 20:
					places.append(p)
		var k := 1
		for u: Dictionary in combat.unites_de(1, false):
			if k < places.size():
				u["p"] = places[k]
				u["dir"] = 4
			k += 2
			combat.e["vus"][u["id"]] = true
		vue.synchroniser()
		vue._brume.visible = false
		for id: int in vue._persos:
			vue._persos[id].visible = true
	if _args.has("effets"):
		_retirer(vue)
		await _effets(combat, vue)
		load("res://scripts/fermeture.gd").fermer(self)
		return
	_retirer(vue)
	var n := 1
	for d: String in String(_args["dist"]).split(","):
		var valeurs := d.split("/")
		vue.distance = float(valeurs[0])
		if valeurs.size() > 1:
			vue.angle = float(valeurs[1])
		if valeurs.size() > 2:
			vue.inclinaison = float(valeurs[2])
		for i in int(_args["images"]):
			await process_frame
		await RenderingServer.frame_post_draw
		if _args["sortie"] != "":
			root.get_texture().get_image().save_png("%s_%d.png" % [_args["sortie"], n])
		n += 1
	print("photos prises : ", type, " ", combat.e["biome"], " nuit=", combat.e["nuit"])
	load("res://scripts/fermeture.gd").fermer(self)


## Tirs, explosion et incendie pris sur le vif.
func _effets(combat: RefCounted, vue: Node3D) -> void:
	load("res://jeu/options.gd").cinematiques = false
	var soldats: Array = combat.unites_de(0, false)
	var aliens: Array = combat.unites_de(1, false)
	var carte: Dictionary = combat.e["carte"]
	vue.distance = 15.0
	vue.centrer(soldats[0]["p"] + Vector3i(0, -3, 0), true)
	for i in 20:
		await process_frame
	var foyer: Vector3i = aliens[4]["p"] + Vector3i(2, 1, 0)
	for d: Vector3i in [Vector3i.ZERO, Vector3i(1, 0, 0), Vector3i(0, 1, 0)]:
		carte["feu"][Carte.index(carte, foyer + d)] = 3
	vue._maj_feux()
	for i in 40:
		await process_frame
	_retirer(vue)
	var sons := ["tir", "electro", "resonance", "tir_lourd"]
	for i in 4:
		var ev := {"mode": "juge", "de": soldats[i]["p"], "vers": aliens[i]["p"], "son": sons[i], "touche": i != 3}
		vue._jouer_tir(ev, soldats[i], vue._persos[soldats[i]["id"]])
	await create_timer(0.13).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s_1.png" % _args["sortie"])
	vue._exploser(aliens[2]["p"], 2)
	await create_timer(0.22).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s_2.png" % _args["sortie"])
	await create_timer(1.1).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s_3.png" % _args["sortie"])


## Pour chercher d'où vient un défaut d'image : --sans=torches, brume, halo ou lampes.
func _retirer(vue: Node3D) -> void:
	match _args.get("sans", ""):
		"torches":
			for l: Node in vue.find_children("*", "SpotLight3D", true, false):
				l.visible = false
		"lampes":
			for l: Node in vue.find_children("*", "OmniLight3D", true, false):
				l.visible = false
		"brume":
			vue._env.volumetric_fog_enabled = false
		"halo":
			vue._env.glow_enabled = false
