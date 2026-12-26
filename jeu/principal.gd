## Scène principale : passe d'un écran à l'autre et gère les sauvegardes.
extends Node

const Campagne := preload("res://regles/campagne.gd")
const Combat := preload("res://regles/combat.gd")
const Donnees := preload("res://regles/donnees.gd")
const Sauvegarde := preload("res://regles/sauvegarde.gd")
const Qualite := preload("res://scripts/qualite.gd")
const Tactile := preload("res://scripts/interface_tactile.gd")
const UI := preload("res://jeu/ui.gd")
const Options := preload("res://jeu/options.gd")
const Audio := preload("res://jeu/audio.gd")
const Menu := preload("res://jeu/menu.gd")
const Globe := preload("res://jeu/globe.gd")
const Strategie := preload("res://jeu/strategie.gd")
const CombatEcran := preload("res://jeu/combat_ecran.gd")

const Fermeture := preload("res://scripts/fermeture.gd")
const Garde := preload("res://scripts/garde.gd")
const Matieres := preload("res://jeu/matieres.gd")
const Materiaux := preload("res://scripts/vitrine/materiaux.gd")
const VITRINE := "res://scenes/vitrine.tscn"

var audio: Node
var campagne: RefCounted
var combat: RefCounted
var mission := -1
var ecran: Node
var menu: CanvasLayer
## Graine imposée aux nouvelles parties (essais automatiques). 0 : au hasard.
var graine := 0


func _ready() -> void:
	var arguments := OS.get_cmdline_user_args()
	# Les mesures de performance se font toujours sur la scène vitrine.
	if "--diagnostic" in arguments:
		get_tree().change_scene_to_file.call_deferred(VITRINE)
		return
	# Sur téléphone et web : textures plus petites et partagées, pour charger vite.
	if OS.has_feature("mobile") or OS.has_feature("web"):
		Materiaux.taille = 512
		Materiaux.partage = true
	# La scène de démonstration a pu changer le rendu 3D.
	get_viewport().scaling_3d_scale = 1.0
	Options.charger()
	Garde.demarrer()
	if Garde.rapport != "":
		# Le jeu s'est arrêté tout seul : les graphismes les plus légers.
		Options.qualite = "mobile_leger"
		Options.enregistrer()
	Matieres.adapter(niveau_qualite())
	# Le bouton « retour » d'Android ouvre le menu au lieu de fermer le jeu.
	get_tree().quit_on_go_back = false
	get_tree().auto_accept_quit = false
	audio = Audio.new()
	add_child(audio)
	get_window().size_changed.connect(_adapter)
	_adapter()
	UI.charger_symboles()
	UI.appliquer_theme(Options.taille_texte)
	titre()
	if Garde.rapport != "":
		_signaler_arret()


func _signaler_arret() -> void:
	var texte := "Le jeu s'est arrêté tout seul la dernière fois. J'ai mis les graphismes au niveau Léger."
	if Garde.secourir():
		texte += "\nFerme le jeu et rouvre-le : il essaiera un autre mode d'affichage."
	texte += "\nEnvoie une capture de cet écran pour que le problème soit corrigé."
	var calque := CanvasLayer.new()
	calque.layer = 8
	add_child(calque)
	var f := UI.fenetre("Arrêt du jeu", calque.queue_free, 720, 520)
	calque.add_child(f[0])
	f[1].add_child(UI.texte(texte, UI.AMBRE, 1.0, true))
	f[1].add_child(UI.texte(Garde.rapport, UI.TEXTE, 0.9, true))


func _choisir_qualite() -> void:
	var niveaux := Qualite.charger()
	var rendu := RenderingServer.get_current_rendering_method()
	var mobile := OS.has_feature("mobile") or OS.has_feature("web") or rendu == "mobile" or "--tactile" in OS.get_cmdline_user_args()
	var disponibles := Qualite.compatibles(niveaux, rendu, mobile)
	if Options.qualite in disponibles:
		return
	var voulu := "mobile_equilibre" if mobile else "moyen"
	Options.qualite = voulu if voulu in disponibles else disponibles[0]


func niveau_qualite() -> Dictionary:
	_choisir_qualite()
	return Qualite.charger()[Options.qualite]


## Taille de l'interface selon l'écran.
func _adapter() -> void:
	var taille := DisplayServer.window_get_size()
	var facteur := 1.0
	if "--tactile" in OS.get_cmdline_user_args():
		# Pour voir sur ordinateur la mise en page d'un téléphone (densité 2).
		facteur = Tactile.facteur_interface(taille, 2.0)
	elif OS.has_feature("web"):
		facteur = Tactile.facteur_interface(taille, DisplayServer.screen_get_scale())
	elif OS.has_feature("mobile"):
		facteur = Tactile.facteur_interface(taille, DisplayServer.screen_get_dpi() / 160.0)
	else:
		facteur = clampf(minf(taille.x / 1500.0, taille.y / 850.0), 1.0, 2.5)
	if not is_equal_approx(get_window().content_scale_factor, facteur):
		get_window().content_scale_factor = facteur


func _changer(nouveau: Node) -> void:
	if ecran:
		remove_child(ecran)
		ecran.queue_free()
	ecran = nouveau
	if nouveau:
		add_child(nouveau)


func _fermer_menu() -> void:
	if menu:
		remove_child(menu)
		menu.queue_free()
		menu = null
	if ecran:
		ecran.process_mode = Node.PROCESS_MODE_INHERIT


func _creer_menu(en_jeu: bool) -> void:
	_fermer_menu()
	menu = Menu.new()
	menu.en_jeu = en_jeu
	menu.audio = audio
	menu.acier = campagne != null and campagne.s["acier"]
	menu.nouvelle_partie.connect(commencer)
	menu.charger_partie.connect(charger)
	menu.sauver_partie.connect(func(nom: String) -> void: sauver(nom))
	menu.reprendre.connect(_fermer_menu)
	menu.quitter_vers_titre.connect(func() -> void:
		sauver()
		titre())
	menu.demonstration.connect(func() -> void:
		get_window().content_scale_factor = 1.0
		get_tree().root.set_meta("retour_au_jeu", true)
		get_tree().change_scene_to_file.call_deferred(VITRINE))
	menu.reglages_changes.connect(_appliquer_reglages)
	add_child(menu)


func titre() -> void:
	campagne = null
	combat = null
	var fond := Globe.new()
	_changer(fond)
	fond.distance = 25.5
	fond.camera.h_offset = -4.6
	fond.voir(25.0, 10.0)
	var tourner := fond.create_tween().set_loops()
	tourner.tween_method(func(lon: float) -> void: fond.voir(25.0, lon), 10.0, 370.0, 120.0)
	fond.set_process_unhandled_input(false)
	audio.humeur("calme")
	audio.ambiance("")
	_creer_menu(false)
	Garde.etape("écran titre")


func ouvrir_pause() -> void:
	if menu:
		return
	_creer_menu(true)
	ecran.process_mode = Node.PROCESS_MODE_DISABLED


func _appliquer_reglages() -> void:
	audio.appliquer_volumes()
	UI.appliquer_theme(Options.taille_texte)
	if ecran and ecran.get_script() == CombatEcran:
		ecran.vue.appliquer_qualite(niveau_qualite())


# --- Parties ------------------------------------------------------------------

func commencer(difficulte: String, acier: bool) -> void:
	_fermer_menu()
	campagne = Campagne.new()
	campagne.nouvelle(difficulte, acier, graine if graine != 0 else int(Time.get_unix_time_from_system()) % 1000000)
	combat = null
	mission = -1
	_strategie()
	ecran.traiter(campagne.prendre_evenements())
	sauver()


func sauver(nom: String = "") -> void:
	if campagne == null or campagne.s["fin"] != "":
		return
	if nom == "":
		nom = "acier" if campagne.s["acier"] else "auto"
	var etat := {}
	if combat != null and not combat.e["fini"]:
		etat = combat.etat_a_sauver()
	Sauvegarde.ecrire(nom, campagne.etat_a_sauver(), etat, mission if not etat.is_empty() else -1)


func charger(nom: String) -> void:
	var donnees := Sauvegarde.lire(nom)
	if donnees.is_empty():
		return
	_fermer_menu()
	campagne = Campagne.new()
	campagne.charger(donnees["campagne"])
	combat = null
	mission = -1
	if not donnees["combat"].is_empty():
		var attente: CanvasLayer = await _patienter()
		attente.queue_free()
		combat = Combat.new()
		combat.charger(donnees["combat"])
		mission = donnees["mission"]
		_ecran_combat()
	else:
		_strategie()
		ecran.reprendre()


func _strategie() -> void:
	Garde.etape("globe et base")
	var s := Strategie.new()
	_changer(s)
	s.sauvegarder = sauver
	s.menu_demande.connect(ouvrir_pause)
	s.combat_demande.connect(lancer_mission)
	s.partie_finie.connect(_fin_de_partie)
	s.ouvrir(campagne, audio)


## Affiche « Chargement… » avant de construire une carte (quelques secondes sur disque lent).
func _patienter() -> CanvasLayer:
	var calque := CanvasLayer.new()
	calque.layer = 10
	var fond := ColorRect.new()
	fond.color = Color(0.015, 0.025, 0.045)
	fond.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	calque.add_child(fond)
	var l := UI.texte("Chargement…", UI.AMBRE, 1.4)
	l.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	fond.add_child(l)
	add_child(calque)
	await get_tree().process_frame
	await get_tree().process_frame
	return calque


func lancer_mission(mission_id: int, soldats: Array) -> void:
	var attente: CanvasLayer = await _patienter()
	mission = mission_id
	combat = Combat.new()
	combat.creer(campagne.config_combat(mission_id, soldats))
	_ecran_combat()
	sauver()
	attente.queue_free()


func _ecran_combat() -> void:
	Globe.liberer()
	var c := CombatEcran.new()
	_changer(c)
	c.set_meta("campagne", campagne)
	c.guidee = campagne.mission(mission).get("guidee", false)
	c.sauvegarder = sauver
	c.ouvrir_menu = ouvrir_pause
	c.termine.connect(_retour_de_mission, CONNECT_DEFERRED)
	Matieres.adapter(niveau_qualite())
	var lieu: String = "%s, %s, %s" % [combat.e["type"], combat.e["biome"], Options.qualite]
	Garde.etape("chargement du combat (%s)" % lieu)
	c.demarrer(combat, audio, niveau_qualite())
	Garde.etape("combat chargé, avant la première image (%s)" % lieu)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	Garde.etape("en combat (%s)" % lieu)


func _retour_de_mission() -> void:
	var rapport: Dictionary = campagne.appliquer_bilan(mission, combat.bilan())
	combat = null
	mission = -1
	Garde.reussite()
	_strategie()
	ecran.rapport_mission(rapport)
	ecran.traiter(campagne.prendre_evenements())
	sauver()


func _fin_de_partie() -> void:
	var victoire: bool = campagne.s["fin"] == "victoire"
	var stats: Dictionary = campagne.s["stats"]
	var raison := ""
	var journal: Array = campagne.s["journal"]
	if not journal.is_empty():
		raison = journal[-1]
	# Une partie terminée ne se reprend pas.
	Sauvegarde.effacer("acier" if campagne.s["acier"] else "auto")
	var texte := "%s\n\nMissions : %d, réussies : %d. Soldats morts : %d." % [raison,
		stats["missions"], stats["victoires"], campagne.s["morts"].size()]
	audio.jouer("victoire" if victoire else "defaite", "Musique")
	var calque := CanvasLayer.new()
	calque.layer = 6
	ecran.add_child(calque)
	var f := UI.fenetre("Victoire" if victoire else "Défaite", Callable(), 560, 300)
	calque.add_child(f[0])
	f[1].add_child(UI.texte(texte, UI.TEXTE, 1.05, true))
	UI.bouton("Retour au titre", titre, f[1])


func _notification(quoi: int) -> void:
	# Fermeture de la fenêtre ou application mise en arrière-plan : on enregistre.
	if quoi == NOTIFICATION_WM_CLOSE_REQUEST or quoi == NOTIFICATION_APPLICATION_PAUSED:
		sauver()
		if quoi == NOTIFICATION_APPLICATION_PAUSED:
			Garde.pause()
		if quoi == NOTIFICATION_WM_CLOSE_REQUEST:
			Fermeture.fermer(get_tree())
	elif quoi == NOTIFICATION_APPLICATION_RESUMED:
		Garde.reprise()
	elif quoi == NOTIFICATION_WM_GO_BACK_REQUEST:
		if menu and menu.en_jeu:
			_fermer_menu()
		elif campagne:
			ouvrir_pause()
		else:
			Fermeture.fermer(get_tree())
