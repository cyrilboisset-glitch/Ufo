## Boutons et mesure sur l'appareil, pour smartphone, tablette et navigateur.
extends CanvasLayer

const Qualite := preload("res://scripts/qualite.gd")
const Mesures := preload("res://scripts/mesures.gd")
const Diagnostic := preload("res://scripts/diagnostic.gd")

const CHAUFFE := 3.0
const DUREE := 8.0

var vitrine: Node3D

var _marges := MarginContainer.new()
var _etat := Label.new()
var _boutons := HFlowContainer.new()
var _panneau := PanelContainer.new()
var _texte := Label.new()
var _mesure_en_cours := ""


## Une unité d'interface = un point de l'écran, avec au moins 360 points sur le petit côté.
static func facteur_interface(ecran: Vector2i, densite: float) -> float:
	return clampf(minf(densite, mini(ecran.x, ecran.y) / 360.0), 1.0, 4.0)


func _ready() -> void:
	_marges.set_anchors_preset(Control.PRESET_FULL_RECT)
	_marges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_marges)
	var colonne := VBoxContainer.new()
	colonne.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marges.add_child(colonne)

	_etat.add_theme_font_size_override("font_size", 15)
	_etat.add_theme_color_override("font_outline_color", Color.BLACK)
	_etat.add_theme_constant_override("outline_size", 4)
	_etat.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	colonne.add_child(_etat)

	var centre := CenterContainer.new()
	centre.size_flags_vertical = Control.SIZE_EXPAND_FILL
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	colonne.add_child(centre)
	_creer_panneau(centre)

	_boutons.alignment = FlowContainer.ALIGNMENT_CENTER
	_boutons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	colonne.add_child(_boutons)
	for cle: String in Qualite.compatibles(vitrine.niveaux, "", true):
		var bouton := _bouton(vitrine.niveaux[cle]["nom"], _boutons)
		bouton.pressed.connect(vitrine.choisir_niveau.bind(cle))
	_bouton("Mesurer", _boutons).pressed.connect(_mesurer)

	get_window().size_changed.connect(_adapter)
	_adapter()


func _process(_delta: float) -> void:
	# Les résultats prennent toute la place, pour tenir dans une capture.
	_etat.visible = not _panneau.visible
	_boutons.visible = not _panneau.visible and _mesure_en_cours == ""
	if _mesure_en_cours != "":
		_etat.text = "Mesure en cours : %s. Ne touche à rien." % _mesure_en_cours
	else:
		_etat.text = "%s · %d images/s\nUn doigt : tourner · deux doigts : zoomer" % [
			vitrine.niveaux[vitrine.niveau_actif]["nom"], Engine.get_frames_per_second()]


func _bouton(texte: String, parent: Control) -> Button:
	var bouton := Button.new()
	bouton.text = texte
	bouton.custom_minimum_size = Vector2(80, 48)
	bouton.add_theme_font_size_override("font_size", 16)
	bouton.focus_mode = Control.FOCUS_NONE
	parent.add_child(bouton)
	return bouton


func _creer_panneau(parent: Control) -> void:
	var fond := StyleBoxFlat.new()
	fond.bg_color = Color(0.03, 0.06, 0.11, 0.94)
	fond.border_color = Color(1.0, 0.7, 0.35, 0.8)
	fond.set_border_width_all(1)
	fond.set_corner_radius_all(8)
	fond.set_content_margin_all(14)
	_panneau.add_theme_stylebox_override("panel", fond)
	_panneau.visible = false
	parent.add_child(_panneau)
	var contenu := VBoxContainer.new()
	contenu.add_theme_constant_override("separation", 10)
	_panneau.add_child(contenu)
	var defilement := ScrollContainer.new()
	defilement.name = "Defilement"
	defilement.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	contenu.add_child(defilement)
	_texte.add_theme_font_size_override("font_size", 14)
	_texte.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_texte.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	defilement.add_child(_texte)
	_bouton("Fermer", contenu).pressed.connect(func() -> void: _panneau.visible = false)


## Taille des boutons selon l'écran, et marges pour les encoches.
func _adapter() -> void:
	var ecran := DisplayServer.window_get_size()
	var densite := 1.0
	if OS.has_feature("web"):
		densite = DisplayServer.screen_get_scale()
	elif OS.has_feature("mobile"):
		densite = DisplayServer.screen_get_dpi() / 160.0
	var facteur := facteur_interface(ecran, densite)
	# Changer ce facteur redéclenche size_changed : seulement s'il change vraiment.
	if not is_equal_approx(get_window().content_scale_factor, facteur):
		get_window().content_scale_factor = facteur

	var marges := {"left": 12.0, "top": 10.0, "right": 12.0, "bottom": 12.0}
	if OS.has_feature("mobile"):
		var sur := DisplayServer.get_display_safe_area()
		marges["left"] += maxf(0, sur.position.x) / facteur
		marges["top"] += maxf(0, sur.position.y) / facteur
		marges["right"] += maxf(0, ecran.x - sur.end.x) / facteur
		marges["bottom"] += maxf(0, ecran.y - sur.end.y) / facteur
	for cote: String in marges:
		_marges.add_theme_constant_override("margin_" + cote, int(marges[cote]))

	var points := Vector2(ecran) / facteur
	var defilement := _panneau.find_child("Defilement", true, false) as ScrollContainer
	defilement.custom_minimum_size = Vector2(minf(520, points.x - 56), minf(240, points.y - 110))


func _mesurer() -> void:
	if _mesure_en_cours != "":
		return
	var choisi: String = vitrine.niveau_actif
	var diagnostic := Diagnostic.new()
	diagnostic.vitrine = vitrine
	add_child(diagnostic)
	var resultats: Array = []
	for cle: String in Qualite.compatibles(vitrine.niveaux, "", true):
		_mesure_en_cours = vitrine.niveaux[cle]["nom"]
		resultats.append(await diagnostic.mesurer(cle, CHAUFFE, DUREE))
	diagnostic.queue_free()
	vitrine.choisir_niveau(choisi)
	_mesure_en_cours = ""
	var ecran := DisplayServer.window_get_size()
	var modele := OS.get_model_name()
	_texte.text = Mesures.rapport_mobile({
		"modele": "navigateur" if OS.has_feature("web") or modele == "GenericDevice" else modele,
		"carte": RenderingServer.get_video_adapter_name(),
		"ecran": "%d×%d" % [ecran.x, ecran.y],
		"rendu": RenderingServer.get_current_rendering_method(),
	}, resultats)
	_panneau.visible = true
