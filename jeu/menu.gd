## Menus : écran titre, pause, nouvelle partie, chargement et réglages.
extends CanvasLayer

signal nouvelle_partie(difficulte: String, acier: bool)
signal charger_partie(nom: String)
signal sauver_partie(nom: String)
signal reprendre
signal quitter_vers_titre
signal demonstration
signal reglages_changes

const Donnees := preload("res://regles/donnees.gd")
const Campagne := preload("res://regles/campagne.gd")
const Sauvegarde := preload("res://regles/sauvegarde.gd")
const Qualite := preload("res://scripts/qualite.gd")
const Cadence := preload("res://jeu/cadence.gd")
const UI := preload("res://jeu/ui.gd")
const Fermeture := preload("res://scripts/fermeture.gd")
const Options := preload("res://jeu/options.gd")

const NOMS_EMPLACEMENTS := {"auto": "Automatique", "manuel1": "Emplacement 1",
	"manuel2": "Emplacement 2", "manuel3": "Emplacement 3", "acier": "Mode Acier"}

## Pendant une partie : menu de pause. Sinon : écran titre.
var en_jeu := false
var acier := false
var audio: Node

var _racine := Control.new()
var _attente := "" # action dont on attend la touche


func _ready() -> void:
	layer = 5
	_racine.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_racine.mouse_filter = Control.MOUSE_FILTER_STOP if en_jeu else Control.MOUSE_FILTER_IGNORE
	add_child(_racine)
	accueil()


func _vider() -> void:
	_attente = ""
	UI.vider(_racine)


func _clic() -> void:
	if audio:
		audio.jouer("clic")


func _bouton(texte: String, action: Callable, parent: Node, icone: String = "") -> Button:
	var b := UI.bouton(texte, func() -> void:
		_clic()
		action.call(), parent, "", icone)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(260, 46)
	return b


func accueil() -> void:
	_vider()
	if en_jeu:
		var voile := ColorRect.new()
		voile.color = Color(0, 0, 0, 0.6)
		voile.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_racine.add_child(voile)
	# Écran titre : colonne à gauche, la Terre reste visible à droite. Pause : au centre.
	var marge := MarginContainer.new()
	marge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	marge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_racine.add_child(marge)
	if not en_jeu:
		UI.marges(marge, 16, int(get_viewport().get_visible_rect().size.x * 0.05))
	var page := UI.colonne(marge)
	page.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if en_jeu else Control.SIZE_SHRINK_BEGIN
	page.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var titre := UI.titre("VIGIE", UI.TEXTE, 5.2 if not en_jeu else 2.4)
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if en_jeu else HORIZONTAL_ALIGNMENT_LEFT
	page.add_child(titre)
	if not en_jeu:
		var filet := ColorRect.new()
		filet.color = UI.AMBRE
		filet.custom_minimum_size = Vector2(64, 3)
		filet.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		page.add_child(filet)
		page.add_child(UI.texte("Stratégie et tactique · 2041 · version %s" % ProjectSettings.get_setting("application/config/version", "?"), UI.DOUX, 1.05))
		var vide := Control.new()
		vide.custom_minimum_size.y = 14 if get_viewport().get_visible_rect().size.y > 520 else 0
		page.add_child(vide)
	var boutons := GridContainer.new()
	boutons.columns = 2 if get_viewport().get_visible_rect().size.y < 520 else 1
	page.add_child(boutons)
	var sauvegardes := Sauvegarde.liste()
	if en_jeu:
		_bouton("Reprendre", func() -> void: reprendre.emit(), boutons, "jouer")
		if not acier:
			_bouton("Sauvegarder", _sauvegardes.bind(true), boutons, "sauver")
			_bouton("Charger", _sauvegardes.bind(false), boutons, "ramasser")
		_bouton("Réglages", _reglages, boutons, "reglages")
		_bouton("Retour au titre", func() -> void: quitter_vers_titre.emit(), boutons, "quitter")
	else:
		if not sauvegardes.is_empty():
			_bouton("Continuer", func() -> void: charger_partie.emit(sauvegardes[0]["nom"]), boutons, "jouer")
		_bouton("Nouvelle partie", _nouvelle, boutons, "plus")
		if not sauvegardes.is_empty():
			_bouton("Charger", _sauvegardes.bind(false), boutons, "ramasser")
		_bouton("Réglages", _reglages, boutons, "reglages")
		_bouton("Scène de démonstration", func() -> void: demonstration.emit(), boutons, "scene")
		if not OS.has_feature("web") and not OS.has_feature("ios"):
			_bouton("Quitter", func() -> void: Fermeture.fermer(get_tree()), boutons, "quitter")


func _fenetre(titre: String, largeur: float = 560.0, hauteur: float = 460.0) -> VBoxContainer:
	_vider()
	var f := UI.fenetre(titre, accueil, largeur, hauteur)
	_racine.add_child(f[0])
	return f[1]


func _nouvelle() -> void:
	var c := _fenetre("Nouvelle partie")
	var difficultes: Dictionary = Donnees.lire("campagne")["difficultes"]
	var choix := {"difficulte": "veteran", "acier": false}
	var groupe := ButtonGroup.new()
	var textes := {"recrue": "Arrivants moins résistants, plus d'argent.", "veteran": "Le jeu comme prévu.",
		"cauchemar": "Arrivants plus résistants, moins d'argent."}
	var ligne := UI.flux(c)
	var description := UI.texte(textes["veteran"], UI.DOUX, 0.95, true)
	for cle: String in difficultes:
		var b := UI.bouton(difficultes[cle]["nom"], func() -> void:
			choix["difficulte"] = cle
			description.text = textes[cle]
			_clic(), ligne)
		b.toggle_mode = true
		b.button_group = groupe
		b.button_pressed = cle == "veteran"
		b.custom_minimum_size.x = 130
	c.add_child(description)
	var case_ := CheckBox.new()
	case_.text = "Mode Acier : une seule sauvegarde, pas de retour en arrière"
	case_.focus_mode = Control.FOCUS_NONE
	case_.toggled.connect(func(v: bool) -> void: choix["acier"] = v)
	c.add_child(case_)
	if not Sauvegarde.lire("auto").is_empty():
		c.add_child(UI.texte("La sauvegarde automatique actuelle sera remplacée.", UI.ROUGE, 0.9, true))
	UI.bouton("Commencer", func() -> void:
		_clic()
		nouvelle_partie.emit(choix["difficulte"], choix["acier"]), c)


func _decrire(info: Dictionary) -> String:
	var d := Time.get_datetime_dict_from_unix_time(Campagne.debut_unix() + int(info["t"]) * 60)
	var quand := Time.get_datetime_dict_from_unix_time(info["quand"] + Time.get_time_zone_from_system()["bias"] * 60)
	return "%s — %s, jeu au %02d/%02d/%d%s\nenregistrée le %02d/%02d à %02d:%02d" % [NOMS_EMPLACEMENTS[info["nom"]],
		Donnees.lire("campagne")["difficultes"][info["difficulte"]]["nom"], d["day"], d["month"], d["year"],
		", en combat" if info["en_combat"] else "", quand["day"], quand["month"], quand["hour"], quand["minute"]]


func _sauvegardes(ecrire: bool) -> void:
	var c := _fenetre("Sauvegarder" if ecrire else "Charger")
	var presentes := {}
	for info: Dictionary in Sauvegarde.liste():
		presentes[info["nom"]] = info
	for nom: String in Sauvegarde.EMPLACEMENTS:
		if ecrire and nom in ["auto", "acier"]:
			continue
		if not ecrire and not presentes.has(nom):
			continue
		var ligne := UI.ligne(c)
		ligne.add_child(UI.texte(_decrire(presentes[nom]) if presentes.has(nom) else NOMS_EMPLACEMENTS[nom] + " — vide",
			UI.TEXTE, 0.95, true))
		UI.bouton("Enregistrer" if ecrire else "Charger", func() -> void:
			_clic()
			if ecrire:
				sauver_partie.emit(nom)
				_sauvegardes(true)
			else:
				charger_partie.emit(nom), ligne)


func _reglages() -> void:
	var c := _fenetre("Réglages", 640, 520)
	var niveaux := Qualite.charger()
	var mobile := OS.has_feature("mobile") or OS.has_feature("web")
	var disponibles := Qualite.compatibles(niveaux, RenderingServer.get_current_rendering_method(), mobile)
	c.add_child(UI.texte("Qualité d'image", UI.AMBRE))
	var ligne := UI.flux(c)
	var groupe := ButtonGroup.new()
	for cle: String in disponibles:
		var b := UI.bouton(niveaux[cle]["nom"], func() -> void:
			Options.qualite = cle
			_appliquer(), ligne)
		b.toggle_mode = true
		b.button_group = groupe
		b.set_pressed_no_signal(cle == Options.qualite)
		b.custom_minimum_size.x = 110
	if mobile:
		var mesure := "La netteté s'ajuste toute seule à la vitesse de l'appareil."
		if Cadence.etat != "":
			mesure += "\nMesuré en combat : %s." % Cadence.etat
		c.add_child(UI.texte(mesure, UI.DOUX, 0.85, true))
	if not mobile and RenderingServer.get_current_rendering_method() != "gl_compatibility":
		c.add_child(UI.texte("Ordinateur trop juste ? Lance LANCER_JEU_BAS.bat (rendu simplifié).", UI.DOUX, 0.85, true))
	var cine := _case("Plans de caméra rapprochés pendant les tirs", Options.cinematiques, c)
	cine.toggled.connect(func(v: bool) -> void:
		Options.cinematiques = v
		_appliquer())

	c.add_child(UI.texte("Son", UI.AMBRE))
	for nom: String in Options.VOLUMES:
		var l := UI.ligne(c)
		var etiquette := UI.texte(nom, UI.TEXTE)
		etiquette.custom_minimum_size.x = 110
		l.add_child(etiquette)
		var curseur := HSlider.new()
		curseur.max_value = 1.0
		curseur.step = 0.05
		curseur.value = Options.volumes[nom]
		curseur.focus_mode = Control.FOCUS_NONE
		curseur.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		curseur.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		curseur.custom_minimum_size = Vector2(180, 32)
		curseur.value_changed.connect(func(v: float) -> void:
			Options.volumes[nom] = v
			_appliquer())
		l.add_child(curseur)

	c.add_child(UI.texte("Taille du texte", UI.AMBRE))
	var tailles := UI.flux(c)
	var noms := ["Petit", "Normal", "Grand", "Très grand"]
	for i in Options.TAILLES.size():
		var b := UI.bouton(noms[i], func() -> void:
			Options.taille_texte = Options.TAILLES[i]
			_appliquer()
			_reglages(), tailles)
		b.toggle_mode = true
		b.set_pressed_no_signal(is_equal_approx(Options.taille_texte, Options.TAILLES[i]))
	if UI.taille_possible(Options.taille_texte) < Options.taille_texte - 0.01:
		c.add_child(UI.texte("Cet écran est petit : le texte est affiché à la plus grande taille qui tienne.", UI.DOUX, 0.85, true))
	var aide := _case("Conseils pendant la première mission", Options.aide, c)
	aide.toggled.connect(func(v: bool) -> void:
		Options.aide = v
		_appliquer())

	if not OS.has_feature("mobile"):
		c.add_child(UI.texte("Touches du clavier", UI.AMBRE))
		var grille := GridContainer.new()
		grille.columns = 2
		c.add_child(grille)
		for action: String in Options.TOUCHES:
			grille.add_child(UI.texte(Options.TOUCHES[action][0], UI.TEXTE, 0.9))
			var b := UI.bouton(Options.nom_touche(action), Callable(), grille)
			b.custom_minimum_size.x = 140
			b.pressed.connect(func() -> void:
				_attente = action
				b.text = "Appuie sur une touche…")


func _case(texte: String, valeur: bool, parent: Node) -> CheckBox:
	var b := CheckBox.new()
	b.text = texte
	b.button_pressed = valeur
	b.focus_mode = Control.FOCUS_NONE
	parent.add_child(b)
	return b


func _appliquer() -> void:
	Options.enregistrer()
	reglages_changes.emit()


func _input(event: InputEvent) -> void:
	if _attente == "" or not event is InputEventKey or not event.pressed:
		return
	get_viewport().set_input_as_handled()
	if event.keycode != KEY_ESCAPE:
		Options.touches[_attente] = event.physical_keycode
		_appliquer()
	_reglages()


func _unhandled_input(event: InputEvent) -> void:
	if en_jeu and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		reprendre.emit()
