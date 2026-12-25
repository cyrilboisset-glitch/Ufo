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
	if _args.has("especes"): # une créature de chaque sorte, pour les comparer
		var noms := ["ravisseur", "carapace", "echo", "architecte", "arpenteur", "choeur", "sondeur", "essaim"]
		var rang := 0
		for u: Dictionary in combat.unites_de(1, false):
			u["espece"] = noms[rang % noms.size()]
			rang += 1
	jeu._fermer_menu()
	jeu.campagne = campagne
	jeu.combat = combat
	jeu.mission = m["id"]
	if _args["qualite"] != "":
		load("res://jeu/options.gd").qualite = _args["qualite"]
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
			vue._persos[id].visible = combat.unite(id)["camp"] != 2 # les civils ouvriraient tous les toits
	if _args.has("effets"):
		print("scène prête à ", Time.get_ticks_msec() / 1000, " s")
		_retirer(vue)
		await _effets(combat, vue)
		load("res://scripts/fermeture.gd").fermer(self)
		return
	_retirer(vue)
	var n := 1
	for d: String in String(_args["dist"]).split(","):
		var valeurs := d.split("/")
		if valeurs[0] != "0": # 0 : la distance choisie par le jeu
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


## Tirs, explosion, murs abattus et incendie. À lancer avec --fixed-fps 15 : le temps avance alors
## d'un quinzième de seconde par image, même si l'ordinateur met plus longtemps à la calculer.
func _effets(combat: RefCounted, vue: Node3D) -> void:
	load("res://jeu/options.gd").cinematiques = false
	var soldats: Array = combat.unites_de(0, false)
	var aliens: Array = combat.unites_de(1, false)
	var carte: Dictionary = combat.e["carte"]
	vue.distance = float(_args.get("recul", "15"))
	# On vise le mur le plus proche devant l'équipe, pour voir la destruction.
	var depart: Vector3i = soldats[0]["p"]
	var mur := depart + Vector3i(0, -5, 0)
	var ecart := 1e9
	for y in range(maxi(1, depart.y - 14), depart.y - 3):
		for x in range(maxi(1, depart.x - 9), mini(carte["w"] - 1, depart.x + 13)):
			var p := Vector3i(x, y, 0)
			var o := Carte.objet(carte, p)
			if o in [Carte.Obj.MUR, Carte.Obj.GROS] and Carte.distance(p, depart) < ecart:
				ecart = Carte.distance(p, depart)
				mur = p
	var milieu := (depart + mur) / 2 + Vector3i(0, -1, 0)
	if _args.has("nu"):
		milieu = mur # sans interface, cadré sur le mur qui va tomber
		for enfant: Node in vue.get_parent().get_children():
			if enfant is Control or enfant is CanvasLayer:
				enfant.visible = false
	vue.centrer(milieu, true)
	vue.angle = float(_args.get("angle", str(vue.angle)))
	vue.inclinaison = float(_args.get("pente", str(vue.inclinaison)))
	var foyer: Vector3i = depart + Vector3i(4, -4, 0)
	for d: Vector3i in [Vector3i.ZERO, Vector3i(1, 0, 0), Vector3i(0, 1, 0)]:
		carte["feu"][Carte.index(carte, foyer + d)] = 3
	vue._maj_feux()
	_retirer(vue)
	for i in 3:
		await process_frame
	var sons := ["tir", "electro", "resonance", "tir"]
	for i in 4:
		var ev := {"mode": "juge", "de": soldats[i]["p"], "vers": aliens[i]["p"], "son": sons[i], "touche": i != 3,
			"cible": aliens[i]["id"]}
		vue._jouer_tir(ev, soldats[i], vue._persos[soldats[i]["id"]])
	await _pose(3, 1)
	for d: Vector3i in [Vector3i.ZERO, Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0)]:
		combat._detruire(mur + d, {})
	vue._exploser(mur, 2)
	for ev: Dictionary in combat.vider() if combat.has_method("vider") else []:
		pass
	for d: Vector3i in [Vector3i.ZERO, Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0)]:
		var o: int = carte.get("ruines", {}).get(Carte.index(carte, mur + d), 0)
		if o != 0:
			vue._demolir(mur + d, o)
		vue._construire_case(mur + d)
	await _pose(3, 2)
	await _pose(9, 3)
	# La fumée se dissipe : on accélère le temps plutôt que de calculer toutes les images.
	Engine.max_physics_steps_per_frame = 24
	Engine.time_scale = 3.0
	await _pose(9, 4)
	Engine.time_scale = 1.0


func _pose(images: int, n: int) -> void:
	for i in images:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s_%d.png" % [_args["sortie"], n])
	print("pose ", n, " à ", Time.get_ticks_msec() / 1000, " s")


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
