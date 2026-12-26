## Style « holographique sobre » et petits composants d'interface.
extends RefCounted

const Icones := preload("res://jeu/icones.gd")

const FOND := Color(0.016, 0.032, 0.052, 0.90)
const BORD := Color(0.42, 0.78, 0.92, 0.30)
const AMBRE := Color(1.0, 0.72, 0.36)
const CYAN := Color(0.40, 0.88, 1.0)
const TEXTE := Color(0.90, 0.94, 0.98)
const DOUX := Color(0.60, 0.70, 0.80)
const ROUGE := Color(1.0, 0.42, 0.36)
const VERT := Color(0.46, 0.92, 0.62)

static var _titres: Font
static var _echelle := 1.0


## Fond uni à coins coupés (haut gauche et bas droite), bordure fine.
static func _boite(fond: Color, bord: Color, marge: float = 10.0, coupe: int = 7, trait_bas: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fond
	s.border_color = bord
	s.set_border_width_all(1)
	s.border_width_bottom = trait_bas
	s.corner_radius_top_left = coupe
	s.corner_radius_bottom_right = coupe
	s.corner_detail = 1
	s.anti_aliasing_size = 0.7
	s.content_margin_left = marge
	s.content_margin_right = marge
	s.content_margin_top = marge * 0.6
	s.content_margin_bottom = marge * 0.6
	return s


static func theme(echelle: float = 1.0) -> Theme:
	_echelle = echelle
	var t := Theme.new()
	t.default_font_size = int(16 * echelle)
	t.set_color("font_color", "Label", TEXTE)
	for type: String in ["Button", "CheckBox", "CheckButton", "OptionButton"]:
		t.set_color("font_color", type, TEXTE)
		t.set_color("font_hover_color", type, Color.WHITE)
		t.set_color("font_pressed_color", type, AMBRE)
		t.set_color("font_hover_pressed_color", type, AMBRE)
		t.set_color("font_disabled_color", type, Color(0.42, 0.48, 0.55))
	for type: String in ["Button", "OptionButton"]:
		t.set_color("icon_normal_color", type, CYAN)
		t.set_color("icon_hover_color", type, Color.WHITE)
		t.set_color("icon_pressed_color", type, AMBRE)
		t.set_color("icon_hover_pressed_color", type, AMBRE)
		t.set_color("icon_disabled_color", type, Color(0.36, 0.43, 0.50))
	t.set_constant("h_separation", "Button", 7)
	t.set_stylebox("normal", "Button", _boite(Color(0.055, 0.105, 0.150, 0.88), BORD, 12.0))
	t.set_stylebox("hover", "Button", _boite(Color(0.10, 0.21, 0.28, 0.94), Color(CYAN, 0.8), 12.0))
	t.set_stylebox("pressed", "Button", _boite(Color(0.22, 0.15, 0.06, 0.94), Color(AMBRE, 0.9), 12.0))
	t.set_stylebox("disabled", "Button", _boite(Color(0.035, 0.055, 0.075, 0.70), Color(0.35, 0.45, 0.52, 0.18), 12.0))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for etat: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		t.set_stylebox(etat, "OptionButton", t.get_stylebox(etat, "Button"))
	for type: String in ["CheckBox", "CheckButton"]:
		for etat: String in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
			t.set_stylebox(etat, type, StyleBoxEmpty.new())
	for etat: String in ["", "_disabled"]:
		t.set_icon("unchecked" + etat, "CheckBox", _teinter(Icones.icone("case_vide", int(24 * echelle)), DOUX))
		t.set_icon("checked" + etat, "CheckBox", _teinter(Icones.icone("case_cochee", int(24 * echelle)), CYAN))
	var panneau := _boite(FOND, BORD, 14.0, 14)
	panneau.shadow_color = Color(0, 0, 0, 0.35)
	panneau.shadow_size = 10
	t.set_stylebox("panel", "PanelContainer", panneau)
	t.set_stylebox("panel", "PopupMenu", _boite(Color(FOND, 0.98), BORD, 6.0, 6))
	t.set_stylebox("normal", "LineEdit", _boite(Color(0.03, 0.055, 0.08, 0.9), BORD, 10.0, 6))
	t.set_stylebox("focus", "LineEdit", _boite(Color(0.05, 0.10, 0.14, 0.9), CYAN, 10.0, 6))
	t.set_stylebox("background", "ProgressBar", _barre_plate(Color(0.55, 0.70, 0.80, 0.16)))
	t.set_stylebox("fill", "ProgressBar", _barre_plate(CYAN))
	for type: String in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", type, _barre_plate(Color(1, 1, 1, 0.04)))
		t.set_stylebox("grabber", type, _barre_plate(Color(CYAN, 0.35)))
		t.set_stylebox("grabber_highlight", type, _barre_plate(Color(CYAN, 0.6)))
		t.set_stylebox("grabber_pressed", type, _barre_plate(CYAN))
	t.set_constant("separation", "VBoxContainer", 6)
	t.set_constant("separation", "HBoxContainer", 6)
	t.set_constant("h_separation", "HFlowContainer", 6)
	t.set_constant("v_separation", "HFlowContainer", 6)
	t.set_constant("h_separation", "GridContainer", 10)
	t.set_constant("v_separation", "GridContainer", 4)
	t.set_stylebox("panel", "TooltipPanel", _boite(Color(FOND, 0.98), Color(AMBRE, 0.7), 9.0, 6))
	t.set_color("font_color", "TooltipLabel", TEXTE)
	return t


## Les cases à cocher n'ont pas de couleur d'icône dans le thème : on peint l'image.
static func _teinter(source: Texture2D, couleur: Color) -> Texture2D:
	var i := source.get_image()
	for y in i.get_height():
		for x in i.get_width():
			i.set_pixel(x, y, Color(couleur, i.get_pixel(x, y).a))
	return ImageTexture.create_from_image(i)


static func _barre_plate(couleur: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = couleur
	s.set_corner_radius_all(1)
	s.content_margin_left = 3
	s.content_margin_right = 3
	return s


static func _police(nom: String) -> FontFile:
	var f := FontFile.new()
	f.data = FileAccess.get_file_as_bytes("res://polices/%s.police" % nom)
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	return f


## Barlow pour les textes, sa version étroite pour les titres. Il lui manque des symboles
## (◆ ✓ …) : une police de secours les fournit. Chargées à la main, sans étape d'import.
static func charger_symboles() -> void:
	var secours: Array[Font] = [_police("symboles"), ThemeDB.fallback_font]
	var texte_ := _police("barlow_500")
	texte_.fallbacks = secours
	var titre_ := FontVariation.new()
	var etroite := _police("barlow_condensed_600")
	etroite.fallbacks = secours
	titre_.base_font = etroite
	titre_.spacing_glyph = 1
	_titres = titre_
	ThemeDB.get_default_theme().default_font = texte_


## Sur un écran bas, un texte trop grand ferait sortir les boutons : la taille choisie est limitée
## par la hauteur. « Grand » tient partout, « Très grand » à partir de 420 unités de haut.
static func taille_possible(voulue: float) -> float:
	var boucle := Engine.get_main_loop() as SceneTree
	return minf(voulue, boucle.root.get_visible_rect().size.y / 300.0) if boucle else voulue


## Taille du texte en cours.
static func echelle() -> float:
	return _echelle


## Le thème devient celui par défaut : il vaut ainsi aussi sous les calques (CanvasLayer),
## où un thème posé sur la fenêtre ne descend pas.
static func appliquer_theme(voulue: float) -> void:
	var echelle := taille_possible(voulue)
	var defaut := ThemeDB.get_default_theme()
	defaut.merge_with(theme(echelle))
	defaut.default_font_size = int(16 * echelle)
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


## Texte dans la police étroite des titres.
static func titre(contenu: String, couleur: Color = TEXTE, taille: float = 1.5) -> Label:
	var l := texte(contenu, couleur, taille)
	if _titres:
		l.add_theme_font_override("font", _titres)
	return l


static func bouton(contenu: String, action: Callable, parent: Node = null, infobulle: String = "",
		icone: String = "") -> Button:
	var b := Button.new()
	b.text = contenu
	if icone != "":
		b.icon = Icones.icone(icone, int(21 * _echelle))
		if contenu == "":
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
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


## Petit écran : icône au-dessus, texte réduit dessous, marges serrées.
static func compacter(b: Button, taille: Vector2, marge: int = 6) -> void:
	b.add_theme_font_size_override("font_size", int(11 * _echelle))
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = taille
	for etat: String in ["normal", "hover", "pressed", "disabled"]:
		var boite: StyleBox = b.get_theme_stylebox(etat).duplicate()
		boite.content_margin_left = marge
		boite.content_margin_right = marge
		boite.content_margin_top = 5
		boite.content_margin_bottom = 3
		b.add_theme_stylebox_override(etat, boite)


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
	p.custom_minimum_size = Vector2(largeur, 6)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_theme_stylebox_override("fill", _barre_plate(couleur))
	return p


## Petite image au trait, teintée.
static func image(icone: String, couleur: Color = CYAN, taille: float = 18.0) -> TextureRect:
	var i := TextureRect.new()
	i.texture = Icones.icone(icone, int(taille * _echelle))
	i.modulate = couleur
	i.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	i.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	i.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return i


## Encoche imposée par les essais (gauche, haut, droite, bas).
static var encoche_essai := Vector4i.ZERO


## Ce qu'il faut laisser libre autour de l'écran (caméra, coins arrondis), en unités d'interface :
## gauche, haut, droite, bas. Le même retrait des deux côtés : le téléphone peut être tourné dans
## un sens ou dans l'autre sans que la taille de la fenêtre change.
static func zone_sure() -> Vector4i:
	var z := encoche_essai
	if OS.has_feature("mobile"):
		var ecran := DisplayServer.window_get_size()
		var sur := DisplayServer.get_display_safe_area()
		var facteur := 1.0
		var boucle := Engine.get_main_loop() as SceneTree
		if boucle:
			facteur = maxf(1.0, boucle.root.content_scale_factor)
		z = Vector4i(int(maxi(0, sur.position.x) / facteur), int(maxi(0, sur.position.y) / facteur),
			int(maxi(0, ecran.x - sur.end.x) / facteur), int(maxi(0, ecran.y - sur.end.y) / facteur))
	var cote := maxi(z.x, z.z)
	return Vector4i(cote, z.y, cote, z.w)


## Téléphone tenu en largeur : moins de 520 unités de haut.
static func petit(noeud: Node) -> bool:
	return noeud.get_viewport().get_visible_rect().size.y < 520


## Marges d'écran, en tenant compte des encoches des téléphones.
static func marges(conteneur: MarginContainer, base: int = 8, gauche_en_plus: int = 0) -> void:
	var z := zone_sure()
	conteneur.add_theme_constant_override("margin_left", base + z.x + gauche_en_plus)
	conteneur.add_theme_constant_override("margin_top", base + z.y)
	conteneur.add_theme_constant_override("margin_right", base + z.z)
	conteneur.add_theme_constant_override("margin_bottom", base + z.w)


static func vider(noeud: Node) -> void:
	for enfant in noeud.get_children():
		noeud.remove_child(enfant)
		enfant.queue_free()


## Fenêtre centrale défilante. Renvoie [calque_complet, contenu].
## `cote` : panneau posé à gauche du contenu, qui ne défile pas.
static func fenetre(titre_: String, fermer: Callable, largeur: float = 640.0, hauteur: float = 520.0,
		cote: Control = null) -> Array:
	var fond := ColorRect.new()
	fond.set_meta("fenetre", true)
	fond.color = Color(0.0, 0.01, 0.02, 0.55)
	fond.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bords := MarginContainer.new()
	bords.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	marges(bords, 0)
	fond.add_child(bords)
	var centre := CenterContainer.new()
	bords.add_child(centre)
	var panneau := PanelContainer.new()
	centre.add_child(panneau)
	var cadre := colonne(panneau)
	var entete := ligne(cadre)
	var t := titre(titre_)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.clip_text = true
	entete.add_child(t)
	if fermer.is_valid():
		bouton("Fermer", fermer, entete, "", "fermer")
	var filet := ColorRect.new()
	filet.color = Color(CYAN, 0.25)
	filet.custom_minimum_size.y = 1
	cadre.add_child(filet)
	var defilement := ScrollContainer.new()
	defilement.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	defilement.scroll_deadzone = 16
	if cote:
		var rangee := ligne(cadre)
		rangee.add_child(cote)
		rangee.add_child(defilement)
	else:
		cadre.add_child(defilement)
	var contenu := colonne(defilement)
	contenu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ajuster := func() -> void:
		var z := zone_sure()
		marges(bords, 0)
		var libre := fond.get_viewport_rect().size - Vector2(z.x + z.z, z.y + z.w)
		var l := minf(largeur, libre.x - 24)
		var h := minf(hauteur, libre.y - 70) - 24
		# Les petites fenêtres (messages) prennent juste la hauteur de leur contenu.
		if hauteur <= 420:
			h = minf(h, contenu.get_combined_minimum_size().y)
		var pris := 0.0
		if cote:
			pris = clampf(l * 0.36, 150.0, 360.0)
			cote.custom_minimum_size = Vector2(pris, h)
			pris += 10.0
		defilement.custom_minimum_size = Vector2(l - 26 - pris, h)
	contenu.minimum_size_changed.connect(func() -> void:
		if hauteur <= 420 and fond.is_inside_tree():
			ajuster.call_deferred())
	fond.tree_entered.connect(func() -> void:
		ajuster.call()
		fond.get_viewport().size_changed.connect(ajuster))
	fond.tree_exiting.connect(func() -> void:
		if fond.get_viewport().size_changed.is_connected(ajuster):
			fond.get_viewport().size_changed.disconnect(ajuster))
	return [fond, contenu]
