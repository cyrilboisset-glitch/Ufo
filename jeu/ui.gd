## Style « holographique sobre » et petits composants d'interface.
extends RefCounted

const FOND := Color(0.035, 0.065, 0.11, 0.95)
const BORD := Color(0.35, 0.75, 0.95, 0.55)
const AMBRE := Color(1.0, 0.7, 0.35)
const CYAN := Color(0.35, 0.9, 1.0)
const TEXTE := Color(0.88, 0.93, 1.0)
const DOUX := Color(0.6, 0.7, 0.82)
const ROUGE := Color(1.0, 0.42, 0.38)
const VERT := Color(0.45, 0.95, 0.6)


static func _boite(fond: Color, bord: Color, marge: float = 10.0, rayon: int = 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fond
	s.border_color = bord
	s.set_border_width_all(1)
	s.set_corner_radius_all(rayon)
	s.content_margin_left = marge
	s.content_margin_right = marge
	s.content_margin_top = marge * 0.6
	s.content_margin_bottom = marge * 0.6
	return s


static func theme(echelle: float = 1.0) -> Theme:
	var t := Theme.new()
	t.default_font_size = int(15 * echelle)
	t.set_color("font_color", "Label", TEXTE)
	for type: String in ["Button", "CheckBox", "CheckButton", "OptionButton"]:
		t.set_color("font_color", type, TEXTE)
		t.set_color("font_hover_color", type, Color.WHITE)
		t.set_color("font_pressed_color", type, AMBRE)
		t.set_color("font_hover_pressed_color", type, AMBRE)
		t.set_color("font_disabled_color", type, Color(0.45, 0.5, 0.58))
	t.set_stylebox("normal", "Button", _boite(Color(0.08, 0.14, 0.22, 0.95), BORD))
	t.set_stylebox("hover", "Button", _boite(Color(0.13, 0.23, 0.34, 0.97), CYAN))
	t.set_stylebox("pressed", "Button", _boite(Color(0.22, 0.18, 0.1, 0.97), AMBRE))
	t.set_stylebox("disabled", "Button", _boite(Color(0.06, 0.08, 0.11, 0.85), Color(0.25, 0.3, 0.38, 0.5)))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for type: String in ["OptionButton"]:
		for etat: String in ["normal", "hover", "pressed", "disabled", "focus"]:
			t.set_stylebox(etat, type, t.get_stylebox(etat, "Button"))
	for type: String in ["CheckBox", "CheckButton"]:
		for etat: String in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
			t.set_stylebox(etat, type, StyleBoxEmpty.new())
	t.set_stylebox("panel", "PanelContainer", _boite(FOND, BORD, 12.0, 8))
	t.set_stylebox("panel", "PopupMenu", _boite(FOND, BORD, 6.0, 4))
	t.set_stylebox("background", "ProgressBar", _boite(Color(0.02, 0.03, 0.05, 0.9), Color(0.3, 0.4, 0.5, 0.6), 0.0, 3))
	t.set_stylebox("fill", "ProgressBar", _boite(Color(0.25, 0.65, 0.85, 0.95), Color.TRANSPARENT, 0.0, 3))
	t.set_constant("separation", "VBoxContainer", 6)
	t.set_constant("separation", "HBoxContainer", 6)
	t.set_constant("h_separation", "HFlowContainer", 6)
	t.set_constant("v_separation", "HFlowContainer", 6)
	t.set_constant("h_separation", "GridContainer", 10)
	t.set_constant("v_separation", "GridContainer", 4)
	t.set_stylebox("panel", "TooltipPanel", _boite(FOND, AMBRE, 8.0, 4))
	t.set_color("font_color", "TooltipLabel", TEXTE)
	return t


## La police intégrée n'a pas tous les symboles (▶ ▲ ◆ ✓…) et le web et les téléphones
## n'ont pas toujours de police de secours. Chargée à la main : aucun import nécessaire.
static func charger_symboles() -> void:
	var symboles := FontFile.new()
	symboles.data = FileAccess.get_file_as_bytes("res://polices/symboles.police")
	var secours: Array[Font] = [symboles]
	ThemeDB.fallback_font.fallbacks = secours


## Le thème devient celui par défaut : il vaut ainsi aussi sous les calques (CanvasLayer),
## où un thème posé sur la fenêtre ne descend pas.
static func appliquer_theme(echelle: float) -> void:
	var defaut := ThemeDB.get_default_theme()
	defaut.merge_with(theme(echelle))
	defaut.default_font_size = int(15 * echelle)
	var boucle := Engine.get_main_loop() as SceneTree
	if boucle:
		boucle.root.propagate_notification(Control.NOTIFICATION_THEME_CHANGED)


static func texte(contenu: String, couleur: Color = TEXTE, taille: float = 1.0,
		retour: bool = false) -> Label:
	var l := Label.new()
	l.text = contenu
	l.add_theme_color_override("font_color", couleur)
	if taille != 1.0:
		var base := ThemeDB.get_default_theme().default_font_size
		l.add_theme_font_size_override("font_size", int(base * taille))
	if retour:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.custom_minimum_size.x = 120
	return l


static func titre(contenu: String) -> Label:
	return texte(contenu, AMBRE, 1.3)


static func bouton(contenu: String, action: Callable, parent: Node = null, infobulle: String = "") -> Button:
	var b := Button.new()
	b.text = contenu
	b.tooltip_text = infobulle
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(44, 40)
	# Dans une liste qui défile, le doigt doit pouvoir glisser en partant d'un bouton.
	b.tree_entered.connect(func() -> void:
		var p_ := b.get_parent()
		while p_ is Control:
			if p_ is ScrollContainer:
				b.mouse_filter = Control.MOUSE_FILTER_PASS
				return
			p_ = p_.get_parent())
	if action.is_valid():
		b.pressed.connect(action)
	if parent:
		parent.add_child(b)
	return b


static func ligne(parent: Node = null) -> HBoxContainer:
	var h := HBoxContainer.new()
	if parent:
		parent.add_child(h)
	return h


static func colonne(parent: Node = null) -> VBoxContainer:
	var v := VBoxContainer.new()
	if parent:
		parent.add_child(v)
	return v


static func flux(parent: Node = null) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if parent:
		parent.add_child(f)
	return f


static func barre(valeur: float, maximum: float, couleur: Color, largeur: float = 90.0) -> ProgressBar:
	var p := ProgressBar.new()
	p.max_value = maxf(1.0, maximum)
	p.value = valeur
	p.show_percentage = false
	p.custom_minimum_size = Vector2(largeur, 8)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_theme_stylebox_override("fill", _boite(couleur, Color.TRANSPARENT, 0.0, 3))
	return p


## Marges d'écran, en tenant compte des encoches des téléphones.
static func marges(conteneur: MarginContainer, base: int = 8) -> void:
	var cotes := {"left": base, "top": base, "right": base, "bottom": base}
	if OS.has_feature("mobile"):
		var ecran := DisplayServer.window_get_size()
		var sur := DisplayServer.get_display_safe_area()
		var facteur := 1.0
		var boucle := Engine.get_main_loop() as SceneTree
		if boucle:
			facteur = maxf(1.0, boucle.root.content_scale_factor)
		cotes["left"] += int(maxi(0, sur.position.x) / facteur)
		cotes["top"] += int(maxi(0, sur.position.y) / facteur)
		cotes["right"] += int(maxi(0, ecran.x - sur.end.x) / facteur)
		cotes["bottom"] += int(maxi(0, ecran.y - sur.end.y) / facteur)
	for cote: String in cotes:
		conteneur.add_theme_constant_override("margin_" + cote, cotes[cote])


static func vider(noeud: Node) -> void:
	for enfant in noeud.get_children():
		noeud.remove_child(enfant)
		enfant.queue_free()


## Fenêtre centrale défilante. Renvoie [calque_complet, contenu].
static func fenetre(titre_: String, fermer: Callable, largeur: float = 640.0, hauteur: float = 520.0) -> Array:
	var fond := ColorRect.new()
	fond.color = Color(0, 0, 0, 0.45)
	fond.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fond.add_child(centre)
	var panneau := PanelContainer.new()
	centre.add_child(panneau)
	var cadre := colonne(panneau)
	var entete := ligne(cadre)
	var t := titre(titre_)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.clip_text = true
	entete.add_child(t)
	if fermer.is_valid():
		bouton("Fermer", fermer, entete)
	var defilement := ScrollContainer.new()
	defilement.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	defilement.scroll_deadzone = 16
	cadre.add_child(defilement)
	var contenu := colonne(defilement)
	contenu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ajuster := func() -> void:
		var libre := fond.get_viewport_rect().size
		var l := minf(largeur, libre.x - 24)
		var h := minf(hauteur, libre.y - 70)
		defilement.custom_minimum_size = Vector2(l - 26, h - 24)
	fond.tree_entered.connect(func() -> void:
		ajuster.call()
		fond.get_viewport().size_changed.connect(ajuster))
	fond.tree_exiting.connect(func() -> void:
		if fond.get_viewport().size_changed.is_connected(ajuster):
			fond.get_viewport().size_changed.disconnect(ajuster))
	return [fond, contenu]
