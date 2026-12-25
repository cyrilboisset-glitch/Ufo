## Essai de bout en bout : clique dans la vraie interface et prend des photos.
## xvfb-run -a godot --path . -s tests/essai_jeu.gd -- --photos=/chemin [--tactile]
extends SceneTree

const Bot := preload("res://tests/bot.gd")
const Carte := preload("res://regles/carte.gd")

var _dossier := ""
var _jeu: Node
var _echecs := 0


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--photos="):
			_dossier = a.trim_prefix("--photos=")
	_derouler.call_deferred()


func _attendre(images: int = 4) -> void:
	for i in images:
		await process_frame


func _photo(nom: String) -> void:
	await _attendre(6)
	await RenderingServer.frame_post_draw
	if _dossier != "":
		root.get_texture().get_image().save_png("%s/%s.png" % [_dossier, nom])
	print("photo ", nom)


func _boutons(noeud: Node, liste: Array) -> void:
	if noeud is Button and noeud.is_visible_in_tree():
		liste.append(noeud)
	for e in noeud.get_children():
		_boutons(e, liste)


func _bouton(debut: String) -> Button:
	var liste: Array = []
	_boutons(root, liste)
	for b: Button in liste:
		if b.text.begins_with(debut) and not b.disabled:
			return b
	return null


func _presser(debut: String, obligatoire: bool = true) -> bool:
	var b := _bouton(debut)
	if b == null:
		if obligatoire:
			_echecs += 1
			var liste: Array = []
			_boutons(root, liste)
			print("ÉCHEC : bouton introuvable « %s » parmi %s" % [debut,
				liste.map(func(x: Button) -> String: return x.text.replace("\n", " "))])
		return false
	b.pressed.emit()
	await _attendre()
	return true


func _attendre_bouton(debut: String, secondes: float = 30.0) -> bool:
	var fin := Time.get_ticks_msec() + int(secondes * 1000)
	while _bouton(debut) == null and Time.get_ticks_msec() < fin:
		await process_frame
	return _bouton(debut) != null


func _attendre_vue(secondes: float = 120.0) -> void:
	var fin := Time.get_ticks_msec() + int(secondes * 1000)
	await _attendre(2)
	while _jeu.ecran and "vue" in _jeu.ecran and _jeu.ecran.vue.occupe and Time.get_ticks_msec() < fin:
		await process_frame


func _derouler() -> void:
	_jeu = load("res://scenes/jeu.tscn").instantiate()
	_jeu.graine = 7
	root.add_child(_jeu)
	Engine.time_scale = 4.0
	await _attendre(10)
	await _photo("01_titre")
	await _presser("Réglages")
	await _photo("02_reglages")
	await _presser("Fermer")
	await _presser("Nouvelle partie")
	await _photo("03_nouvelle_partie")
	await _presser("Commencer")
	await _attendre(20)
	await _photo("04_globe_alerte")
	await _presser("Préparer la mission")
	await _photo("05_preparation")
	await _presser("Fermer")
	for onglet: String in ["Base", "Soldats", "Recherche", "Fabrication", "Régions", "Encyclopédie", "Alertes"]:
		await _presser(onglet)
		if onglet == "Base":
			await _attendre(30)
		await _photo("06_" + onglet.to_lower())
		if onglet == "Soldats":
			await _presser("Fiche")
			await _photo("06_fiche_soldat")
		if onglet == "Base":
			_jeu.ecran._sur_case_base(Vector2i(2, 2))
			await _attendre()
			await _photo("06_base_salle")
			await _presser("Fermer", false)
			await _presser("Globe")
		else:
			await _presser("Fermer")
	await _presser("Alertes")
	await _presser("Préparer")
	await _presser("Décoller")
	_jeu.ecran._regler_vitesse(3)
	if not await _attendre_bouton("Débarquer", 90.0):
		print("ÉCHEC : le transport n'arrive pas")
		load("res://scripts/fermeture.gd").fermer(self, 1)
		return
	await _photo("07_arrivee")
	await _presser("Débarquer")
	await _attendre(30)
	await _attendre_vue()
	await _photo("08_combat")

	var c: RefCounted = _jeu.combat
	var e: Node = _jeu.ecran
	var u: Dictionary = c.unite(e._selection)
	var zone: Dictionary = c.deplacements(u)
	var but: Vector3i = u["p"]
	for p: Vector3i in zone:
		if zone[p][0] <= u["pa"] - 15 and Carte.distance(u["p"], p) > Carte.distance(u["p"], but) and c.unite_en(p).is_empty():
			but = p
	e._sur_case(but)
	await _attendre()
	await _photo("09_apercu_chemin")
	await _presser("Aller")
	await _attendre_vue()
	await _photo("10_apres_marche")
	for nom: String in ["S'accroupir", "Suivant", "Se tourner", "Annuler", "Grenade", "Annuler"]:
		await _presser(nom, false)
		await _attendre_vue()
	await _presser("Fin du tour")
	await _attendre_vue()
	await _photo("11_tour_2")

	# Le robot joue la suite ; l'affichage rejoue chaque tour.
	var photo_tir := false
	var tours := 0
	while _jeu.combat != null and not c.e["fini"] and tours < 60:
		tours += 1
		Bot.jouer_tour(c)
		await e._derouler()
		if c.e["fini"]:
			break
		if not photo_tir and not c.e["vus"].is_empty():
			var vu: int = c.e["vus"].keys()[0]
			e._suivant_et_maj()
			e._viser_ennemi(vu)
			await _attendre(10)
			await _photo("12_visee")
			e._annuler()
			photo_tir = true
		c.fin_tour()
		await e._derouler()
	print("combat : %s en %d tours" % [c.e["resultat"], c.e["tour"]])
	await _attendre(10)
	await _photo("13_fin_combat")
	await _presser("Continuer")
	await _attendre(30)
	await _photo("14_rapport")
	await _presser("Continuer")
	await _attendre(10)

	# Sauvegarde, retour au titre, reprise.
	_jeu.ouvrir_pause()
	await _photo("15_pause")
	await _presser("Retour au titre")
	await _presser("Continuer")
	await _attendre(20)
	await _photo("16_reprise")
	if _jeu.campagne == null or _jeu.campagne.s["stats"]["missions"] != 1:
		_echecs += 1
		print("ÉCHEC : la partie reprise ne correspond pas")
	print("essai terminé, échecs : ", _echecs)
	load("res://scripts/fermeture.gd").fermer(self, 1 if _echecs else 0)
