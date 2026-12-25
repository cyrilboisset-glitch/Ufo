## Essai de la partie stratégie dans la vraie interface : interception, bases,
## recrutement, fabrication, défense, sauvegardes et fin de partie.
## xvfb-run -a godot --path . -s tests/essai_strategie.gd -- --photos=/chemin
extends "res://tests/essai_jeu.gd"

const Sauvegarde := preload("res://regles/sauvegarde.gd")


func _verifier(condition: bool, quoi: String) -> void:
	if not condition:
		_echecs += 1
		print("ÉCHEC : ", quoi)


func _fermer_alertes() -> void:
	for i in 8:
		if not await _presser("Continuer", false):
			return


func _derouler() -> void:
	_jeu = load("res://scenes/jeu.tscn").instantiate()
	_jeu.graine = 21
	root.add_child(_jeu)
	Engine.time_scale = 4.0
	await _attendre(10)
	await _presser("Nouvelle partie")
	await _presser("Acier", false)
	await _presser("Recrue")
	await _presser("Commencer")
	await _attendre(10)
	await _fermer_alertes()
	var campagne: RefCounted = _jeu.campagne
	var e: Node = _jeu.ecran
	campagne.s["argent"] = 30000

	# Construction.
	await _presser("Base")
	e._sur_case_base(Vector2i(3, 0))
	var vide := Vector2i(-1, -1)
	for y in 5:
		for x in 7:
			if vide.x < 0:
				await _presser("Fermer", false)
				e._sur_case_base(Vector2i(x, y))
				if _bouton("Construire") != null:
					vide = Vector2i(x, y)
	var salles: int = campagne.s["bases"][0]["cases"].size()
	await _photo("s01_construire")
	await _presser("Construire")
	_verifier(campagne.s["bases"][0]["cases"].size() == salles + 1, "la salle est mise en chantier")
	await _photo("s02_chantier")

	# Personnel et appareils.
	var soldats: int = campagne.s["soldats"].size()
	await _presser("Personnel et appareils")
	await _presser("+ (")
	await _presser("Fermer")
	await _presser("Soldats")
	await _presser("Recruter")
	_verifier(campagne.s["soldats"].size() == soldats + 1, "un soldat est recruté")
	await _presser("Fermer")

	# Recherche et fabrication.
	campagne.s["drapeaux"]["site_recupere"] = true
	await _presser("Recherche")
	await _presser("Étudier")
	_verifier(campagne.s["recherche"]["choix"] != "", "une recherche est choisie")
	await _presser("Fermer")
	campagne.s["recherche"]["faites"].append("electro")
	campagne.s["stock"]["alliages"] = 20
	await _presser("Fabrication")
	await _presser("Fabriquer")
	_verifier(campagne.s["fabrication"].size() == 1, "un objet est en fabrication")
	await _photo("s03_fabrication")
	await _presser("Fermer")

	# Nouvelle base.
	await _presser("+ Base")
	await _photo("s04_placement")
	e._placer_base(-23.0, -46.0)
	await _attendre(10)
	_verifier(campagne.s["bases"].size() == 2, "la seconde base existe")
	await _photo("s05_base_2")
	await _presser("Globe")

	# Interception : un vaisseau détecté près de la base.
	var base: Dictionary = campagne.s["bases"][0]
	var ovni: Dictionary = campagne.creer_ovni("reconnaissance", "eclat")
	ovni["lat"] = base["lat"] + 4.0
	ovni["lon"] = base["lon"] + 4.0
	ovni["detecte"] = true
	await _photo("s06_ovni")
	await _presser("Alertes")
	await _photo("s07_alertes")
	await _presser("Intercepter")
	var fin := Time.get_ticks_msec() + 90000
	while campagne.s["interception"].is_empty() and Time.get_ticks_msec() < fin and campagne.ovni(ovni["id"]) != {}:
		await process_frame
	if not campagne.s["interception"].is_empty():
		# Cliquer d'abord : la poursuite avance en temps réel et peut finir pendant la photo.
		await _attendre(2)
		await _presser("Agressive")
		await _photo("s08_interception")
		while not campagne.s["interception"].is_empty() and Time.get_ticks_msec() < fin:
			await process_frame
	else:
		_verifier(false, "l'interception ne commence pas")
	await _attendre(10)
	await _photo("s09_apres_interception")
	await _fermer_alertes()

	# Sauvegarde dans un emplacement, puis rechargement.
	_jeu.ouvrir_pause()
	await _presser("Sauvegarder")
	await _presser("Enregistrer")
	await _photo("s10_sauvegardes")
	_verifier(not Sauvegarde.lire("manuel1").is_empty(), "l'emplacement 1 est écrit")
	var argent: int = campagne.s["argent"]
	_jeu.charger("manuel1")
	await _attendre(10)
	_verifier(_jeu.campagne.s["argent"] == argent and _jeu.campagne.s["bases"].size() == 2, "la sauvegarde se recharge")
	campagne = _jeu.campagne
	e = _jeu.ecran
	await _fermer_alertes()

	# Attaque de la base.
	var m: Dictionary = campagne._creer_mission("defense", Vector2(base["lat"], base["lon"]), "porteur")
	m["base"] = campagne.s["bases"][0]["id"]
	e.traiter([{"t": "defense", "pause": true, "texte": "La base est attaquée !", "id": m["id"]}])
	await _attendre(10)
	await _photo("s11_defense")
	await _presser("Défendre")
	await _attendre(30)
	_verifier(_jeu.combat != null, "le combat de défense commence")
	await _photo("s12_defense_combat")
	# Reprise d'un combat en cours.
	_jeu.ouvrir_pause()
	await _presser("Retour au titre")
	await _presser("Continuer")
	await _attendre(30)
	_verifier(_jeu.combat != null and _jeu.ecran.has_method("demarrer"), "le combat en cours est repris")
	await _photo("s13_combat_repris")

	# Fin de partie.
	_jeu.combat = null
	_jeu._strategie()
	await _attendre(5)
	_jeu.campagne.s["missions"].clear()
	_jeu.campagne.s["fin"] = "victoire"
	await _attendre(20)
	await _photo("s14_victoire")
	await _presser("Retour au titre")
	await _attendre(5)
	_verifier(_bouton("Nouvelle partie") != null, "retour au titre")
	await _photo("s15_titre")
	print("essai terminé, échecs : ", _echecs)
	load("res://scripts/fermeture.gd").fermer(self, 1 if _echecs else 0)
