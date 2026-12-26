## Écran de combat : relie les règles, la vue 3D et l'interface.
## Chaque ordre montre d'abord son effet (chemin, coût, vue, chances) avant confirmation.
extends Node

signal termine

const Carte := preload("res://regles/carte.gd")
const Donnees := preload("res://regles/donnees.gd")
const Formules := preload("res://regles/formules.gd")
const Soldats := preload("res://regles/soldats.gd")
const Vue := preload("res://jeu/combat_vue.gd")
const UI := preload("res://jeu/ui.gd")
const Options := preload("res://jeu/options.gd")
const Portrait := preload("res://jeu/portrait.gd")

const HORS := Vector3i(-1, -1, -1)
const NOMS_TYPE := {"crash": "Site de crash", "pose": "Vaisseau posé", "ville": "Attaque de ville",
	"nid": "Nid", "defense": "Défense de base", "fosse1": "La Fosse", "fosse2": "Cœur de la Fosse"}
const BUTS := {"crash": "Neutraliser les Arrivants", "pose": "Prendre le vaisseau",
	"ville": "Sauver les civils (la moitié au moins)", "nid": "Détruire le noyau", "defense": "Tenir la base",
	"fosse1": "Atteindre le passage", "fosse2": "Détruire le cœur"}

var combat: RefCounted
var audio: Node
var vue: Node3D
var sauvegarder := Callable()
var ouvrir_menu := Callable()
var guidee := false
var interface: Control

var _selection := -1
var _mode := "" # "", "pivot", "objet:n"
var _cible := HORS
var _defaut := Callable()

var _tour := UI.titre("", UI.AMBRE, 1.35)
var _lieu := UI.titre("", UI.TEXTE, 1.35)
var _haut := UI.texte("", UI.DOUX, 0.95)
var _messages := UI.colonne()
var _ennemis := GridContainer.new() # deux colonnes sur petit écran
var _fiche := PanelContainer.new()
var _portrait := Portrait.new(0, 84)
var _nom := UI.titre("", UI.TEXTE, 1.3)
var _grade := UI.texte("", UI.AMBRE, 0.85)
var _pa := UI.barre(1, 1, UI.AMBRE)
var _pa_texte := UI.texte("", UI.TEXTE, 0.85)
var _pv := UI.barre(1, 1, UI.VERT)
var _pv_texte := UI.texte("", UI.TEXTE, 0.85)
var _detail := UI.texte("", UI.DOUX, 0.85)
var _fiche_ligne: HBoxContainer
var _actions := HFlowContainer.new()
var _confirmation := PanelContainer.new()
var _confirmation_texte := UI.texte("", UI.TEXTE, 0.9, true)
var _confirmation_boutons := HFlowContainer.new()
var _conseil := PanelContainer.new()
var _conseil_texte := UI.texte("", UI.TEXTE, 0.9, true)
var _etape := 0
var _petit := false # écran bas : boutons plus compacts
var _boutons_etage: Array = []


func demarrer(combat_: RefCounted, audio_: Node, qualite: Dictionary) -> void:
	combat = combat_
	audio = audio_
	vue = Vue.new()
	add_child(vue)
	vue.ouvrir(combat, audio, qualite)
	vue.case_cliquee.connect(_sur_case)
	vue.case_survolee.connect(_sur_survol)
	_creer_interface()
	var meteo: String = Donnees.lire("biomes")[combat.e["biome"]]["ambiance"]
	audio.ambiance(meteo)
	combat.prendre_evenements()
	_suivant()
	_maj()
	if guidee and Options.aide:
		_conseiller(0)


# --- Interface ----------------------------------------------------------------

func _creer_interface() -> void:
	var calque := CanvasLayer.new()
	add_child(calque)
	interface = Control.new()
	interface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	interface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	calque.add_child(interface)

	var haut := MarginContainer.new()
	haut.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	haut.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.marges(haut)
	interface.add_child(haut)
	var page := UI.colonne(haut)
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var bandeau := UI.ligne(page)
	bandeau.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gauche := UI.colonne(bandeau)
	gauche.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gauche.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cadre := PanelContainer.new()
	cadre.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	cadre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gauche.add_child(cadre)
	var but := UI.colonne(cadre)
	but.add_theme_constant_override("separation", 0)
	var ligne_tour := UI.ligne(but)
	ligne_tour.add_theme_constant_override("separation", 10)
	ligne_tour.add_child(_tour)
	ligne_tour.add_child(_lieu)
	var ligne_but := UI.ligne(but)
	ligne_but.add_child(UI.image("tir", UI.CYAN, 16))
	ligne_but.add_child(_haut)
	_messages.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_messages.add_theme_constant_override("separation", 2)
	var sous_le_but := Control.new() # hauteur nulle : les messages ne poussent rien
	sous_le_but.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gauche.add_child(sous_le_but)
	_messages.set_anchors_preset(Control.PRESET_TOP_WIDE)
	sous_le_but.add_child(_messages)
	var droite := UI.colonne(bandeau)
	droite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var outils := UI.ligne(droite)
	outils.alignment = BoxContainer.ALIGNMENT_END
	if combat.e["carte"]["n"] > 1:
		_boutons_etage = [UI.bouton("Étage", func() -> void: _etage(-1), outils, "Voir l'étage du dessous", "descendre"),
			UI.bouton("Étage", func() -> void: _etage(1), outils, "Voir l'étage du dessus", "monter")]
	UI.bouton("", func() -> void: vue.angle -= PI / 4, outils, "Tourner la vue", "gauche")
	UI.bouton("", func() -> void: vue.angle += PI / 4, outils, "Tourner la vue", "droite")
	UI.bouton("Menu", func() -> void: ouvrir_menu.call(), outils, "", "menu")
	_ennemis.size_flags_horizontal = Control.SIZE_SHRINK_END
	_ennemis.add_theme_constant_override("h_separation", 4)
	_ennemis.add_theme_constant_override("v_separation", 4)
	_ennemis.mouse_filter = Control.MOUSE_FILTER_IGNORE
	droite.add_child(_ennemis)

	var milieu := Control.new()
	milieu.size_flags_vertical = Control.SIZE_EXPAND_FILL
	milieu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(milieu)

	_conseil.visible = false
	_conseil.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var c := UI.ligne(_conseil)
	_conseil_texte.custom_minimum_size.x = 320
	c.add_child(_conseil_texte)
	UI.bouton("OK", func() -> void: _conseil.visible = false, c)
	page.add_child(_conseil)

	_confirmation.visible = false
	_confirmation.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var colonne := UI.colonne(_confirmation)
	_confirmation_texte.custom_minimum_size.x = 420
	_confirmation_texte.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	colonne.add_child(_confirmation_texte)
	_confirmation_boutons.alignment = FlowContainer.ALIGNMENT_CENTER
	colonne.add_child(_confirmation_boutons)
	page.add_child(_confirmation)

	var bas := UI.ligne(page)
	bas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bas.add_child(_fiche)
	_fiche.size_flags_vertical = Control.SIZE_SHRINK_END
	_fiche.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var f := UI.ligne(_fiche)
	_fiche_ligne = f
	f.add_child(_portrait)
	_portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var infos := UI.colonne(f)
	infos.alignment = BoxContainer.ALIGNMENT_CENTER
	infos.add_theme_constant_override("separation", 1)
	infos.add_child(_grade)
	infos.add_child(_nom)
	for paire: Array in [["action", _pa, _pa_texte, UI.AMBRE], ["vie", _pv, _pv_texte, UI.VERT]]:
		var l := UI.ligne(infos)
		l.add_child(UI.image(paire[0], paire[3], 15))
		l.add_child(paire[1])
		l.add_child(paire[2])
	var l_arme := UI.ligne(infos)
	l_arme.add_child(UI.image("munitions", UI.DOUX, 15))
	l_arme.add_child(_detail)
	# Les ordres en bas à droite ; sur petit écran, la confirmation prend leur place.
	var ordres := UI.colonne(bas)
	ordres.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ordres.size_flags_vertical = Control.SIZE_SHRINK_END
	ordres.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_actions.alignment = FlowContainer.ALIGNMENT_END
	_actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ordres.add_child(_actions)
	_confirmation.visibility_changed.connect(_maj_ordres)

	# Téléphone : tout est resserré, pour tenir sur 360 unités de haut sans cacher le terrain.
	var placer := func() -> void:
		var petit := UI.petit(interface)
		_petit = petit
		var cote := 48.0 if petit else 84.0
		_portrait.custom_minimum_size = Vector2(cote, cote)
		# Le but de la mission passe à la ligne plutôt que de pousser les boutons hors de l'écran.
		_haut.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if petit else TextServer.AUTOWRAP_OFF
		_haut.custom_minimum_size.x = 250.0 if petit else 0.0
		var taille := ThemeDB.get_default_theme().default_font_size
		for paire: Array in [[_tour, 1.05, 1.35], [_lieu, 1.05, 1.35], [_haut, 0.85, 0.95],
				[_nom, 1.1, 1.3], [_detail, 0.75, 0.85], [_pa_texte, 0.75, 0.85], [_pv_texte, 0.75, 0.85],
				[_confirmation_texte, 0.85, 0.9], [_conseil_texte, 0.8, 0.9]]:
			paire[0].add_theme_font_size_override("font_size", int(taille * (paire[1] if petit else paire[2])))
		_grade.visible = not petit
		_fiche_ligne.add_theme_constant_override("separation", 8 if petit else 14)
		_fiche.remove_theme_stylebox_override("panel")
		if petit:
			var cadre_: StyleBox = _fiche.get_theme_stylebox("panel").duplicate()
			cadre_.content_margin_left = 8
			cadre_.content_margin_right = 8
			cadre_.content_margin_top = 5
			cadre_.content_margin_bottom = 5
			_fiche.add_theme_stylebox_override("panel", cadre_)
		_pa.custom_minimum_size.x = 70.0 if petit else 90.0
		_pv.custom_minimum_size.x = 70.0 if petit else 90.0
		_ennemis.columns = 2 if petit else 1
		for f_: Control in [_actions, _confirmation_boutons]:
			f_.add_theme_constant_override("h_separation", 4 if petit else 6)
			f_.add_theme_constant_override("v_separation", 4 if petit else 6)
		for b: Button in _boutons_etage:
			b.text = "" if petit else "Étage"
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER if petit else HORIZONTAL_ALIGNMENT_LEFT
		_conseil_texte.custom_minimum_size.x = 500.0 if petit else 320.0
		page.move_child(_conseil, 1 if petit else page.get_child_count() - 2)
		var parent_: Control = ordres if petit else page
		if _confirmation.get_parent() != parent_:
			_confirmation.reparent(parent_, false)
		if petit:
			ordres.move_child(_confirmation, 0)
		else:
			page.move_child(_confirmation, page.get_child_count() - 2)
		_confirmation.size_flags_horizontal = Control.SIZE_FILL if petit else Control.SIZE_SHRINK_CENTER
		_confirmation_texte.custom_minimum_size.x = 300.0 if petit else 420.0
		_maj_ordres()
	placer.call()
	get_viewport().size_changed.connect(placer)


## Sur petit écran, les ordres et la confirmation ne s'empilent pas : l'un remplace l'autre.
func _maj_ordres() -> void:
	_actions.visible = not (_petit and _confirmation.visible)


func _contour(l: Label) -> void:
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 5)


func annoncer(texte: String) -> void:
	var l := UI.texte(texte, UI.AMBRE, 0.75 if _petit else 0.9, true)
	_contour(l)
	_messages.add_child(l)
	while _messages.get_child_count() > (2 if _petit else 3):
		var vieux := _messages.get_child(0)
		_messages.remove_child(vieux)
		vieux.queue_free()
	var t := l.create_tween()
	t.tween_interval(4.5)
	t.tween_property(l, "modulate:a", 0.0, 1.0)
	t.tween_callback(l.queue_free)


func _soldat() -> Dictionary:
	if _selection < 0:
		return {}
	var u: Dictionary = combat.unite(_selection)
	return u if combat.actif(u) else {}


func _libre() -> bool:
	return not vue.occupe and not combat.e["fini"] and combat.e["camp"] == 0


func _maj() -> void:
	var e: Dictionary = combat.e
	_tour.text = "TOUR %d" % e["tour"]
	_lieu.text = "%s · %s" % [NOMS_TYPE[e["type"]], "nuit" if e["nuit"] else "jour"]
	var texte: String = BUTS[e["type"]]
	if e["type"] == "ville":
		var sauves := 0
		var vivants := 0
		for c: Dictionary in e["unites"]:
			if c["camp"] == 2:
				sauves += 1 if c["evacue"] else 0
				vivants += 1 if not c["mort"] and not c["evacue"] else 0
		texte += " — à l'abri %d, à guider %d" % [sauves, vivants]
	if e["objectifs"].size() > 0:
		var p: Vector3i = e["objectifs"][0]
		texte += " — résistance %d" % e["carte"]["pv"][Carte.index(e["carte"], p)]
	_haut.text = texte
	audio.humeur("combat" if not e["vus"].is_empty() else "tension")

	UI.vider(_ennemis)
	var n := 0
	var montres := 4 if _petit else 5
	for id: int in e["vus"]:
		var a: Dictionary = combat.unite(id)
		if not combat.present(a):
			continue
		n += 1
		if n > montres:
			_ennemis.add_child(UI.texte("+ %d autres" % (e["vus"].size() - montres), UI.ROUGE, 0.75 if _petit else 0.85))
			break
		var b := UI.bouton("%s  %d" % [a["nom"], a["pv"]], _viser_ennemi.bind(id), _ennemis, "Voir cet Arrivant", "alien")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		for couleur: String in ["font_color", "icon_normal_color"]:
			b.add_theme_color_override(couleur, UI.ROUGE)
		b.custom_minimum_size.y = 34
		if _petit:
			b.add_theme_font_size_override("font_size", int(12 * UI.echelle()))
			b.add_theme_constant_override("h_separation", 3)
			b.add_theme_constant_override("icon_max_width", int(15 * UI.echelle()))
			for etat: String in ["normal", "hover", "pressed", "disabled"]:
				var boite: StyleBox = b.get_theme_stylebox(etat).duplicate()
				boite.content_margin_left = 6
				boite.content_margin_right = 6
				b.add_theme_stylebox_override(etat, boite)

	var u := _soldat()
	_fiche.visible = not u.is_empty()
	UI.vider(_actions)
	if u.is_empty():
		vue.selectionner({})
		if _libre():
			_bouton_fin()
		return
	vue.selectionner(u)
	_portrait.changer(u["visage"])
	var fiche_grade: String = Donnees.lire("soldats")["grades"][u["grade"]]["nom"]
	_grade.text = fiche_grade.to_upper()
	_nom.text = _nom_court(u["nom"])
	_pa.max_value = u["pa_max"]
	_pa.value = u["pa"]
	_pa_texte.text = "%d/%d PA" % [u["pa"], u["pa_max"]]
	_pv.max_value = u["pv_max"]
	_pv.value = u["pv"]
	_pv_texte.text = "%d/%d PV%s" % [u["pv"], u["pv_max"], " · saigne" if u["saigne"] else ""]
	var arme: Dictionary = combat.arme_de(u)
	# Sur téléphone, l'image des munitions remplace le nom de l'arme.
	_detail.text = "%s%d/%d · moral %d%s" % ["" if _petit else arme["nom"] + " ", u["munitions"], arme["chargeur"],
		u["moral"], " · marqué" if u["marque"] > 0 else ""]

	if _libre() and not u["tourelle"]:
		_action("Se lever" if u["accroupi"] else "S'accroupir", 4, u["pa"] >= 4,
			func() -> void: _ordre(func() -> bool: return combat.accroupir(_selection)),
			"debout" if u["accroupi"] else "accroupir")
		_action("Recharger", 15, u["pa"] >= 15 and u["munitions"] < arme["chargeur"],
			func() -> void: _ordre(func() -> bool: return combat.recharger(_selection)), "recharger")
		_action("Se tourner", 1, u["pa"] >= 1, func() -> void:
			_annuler()
			_mode = "pivot"
			_confirmer_message("Touche une case : le soldat se tourne vers elle.", [])
			_maj(), "tourner", _mode == "pivot").tooltip_text = "1 PA par cran"
		for k in u["objets"].size():
			var o: Dictionary = u["objets"][k]
			var def: Dictionary = Donnees.lire("equipement")[o["id"]]
			var suffixe := " ×%d" % o["charges"] if o["charges"] < 99 else ""
			var b := _action(def["nom"].get_slice(" ", 0) + suffixe, combat.cout_objet(u, k),
				u["pa"] >= combat.cout_objet(u, k), _choisir_objet.bind(k), o["id"], _mode == "objet:%d" % k)
			b.tooltip_text = "%s — %s" % [def["nom"], def["description"]]
		for o: Dictionary in e["objets_sol"]:
			if o["p"] == u["p"] or Carte.adjacent(o["p"], u["p"]):
				_action("Ramasser", 6, u["pa"] >= 6,
					func() -> void: _ordre(func() -> bool: return combat.ramasser(_selection)), "ramasser")
				break
	if _libre():
		_action("Suivant", 0, true, _suivant_et_maj, "suivant").tooltip_text = \
			"Soldat suivant (%s)" % Options.nom_touche("soldat_suivant")
		if combat.peut_evacuer():
			_action("Évacuer", 0, true, _demander_evacuation, "evacuer")
		_bouton_fin()
	_maj_portee()


func _bouton_fin() -> void:
	var b := _action("Fin du tour", 0, true, _fin_tour, "fin")
	for couleur: String in ["font_color", "icon_normal_color"]:
		b.add_theme_color_override(couleur, UI.AMBRE)


## Bouton d'action : icône, nom, et coût en points d'action dans le coin.
func _action(nom: String, cout: int, possible: bool, action: Callable, icone: String, actif: bool = false) -> Button:
	var b := UI.bouton(nom, action, _actions, "", icone)
	b.disabled = not possible
	b.add_theme_font_size_override("font_size", int(13 * UI.echelle()))
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.custom_minimum_size = Vector2(94, 66)
	if _petit:
		UI.compacter(b, Vector2(62, 50), 3)
		b.add_theme_constant_override("icon_max_width", int(17 * UI.echelle()))
		if cout > 0:
			# Une bande en haut pour le prix : l'icône reste au milieu et le bouton étroit.
			for etat: String in ["normal", "hover", "pressed", "disabled"]:
				b.get_theme_stylebox(etat).content_margin_top = 12.0 * UI.echelle()
	if actif:
		b.add_theme_stylebox_override("normal", b.get_theme_stylebox("pressed"))
		b.add_theme_color_override("icon_normal_color", UI.AMBRE)
	if cout > 0:
		var prix := UI.texte("%d PA" % cout, UI.AMBRE if possible else UI.DOUX, 0.66)
		prix.mouse_filter = Control.MOUSE_FILTER_IGNORE
		prix.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		prix.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		prix.offset_right = -4
		prix.offset_top = 1
		b.add_child(prix)
	return b


## « M. Vandenberghe » : un long nom ne doit pas élargir la fiche sur un téléphone.
func _nom_court(nom: String) -> String:
	var mots := nom.split(" ", false)
	if not _petit or nom.length() <= 16 or mots.size() < 2:
		return nom
	return "%s. %s" % [mots[0].left(1), " ".join(mots.slice(1))]


func _maj_portee() -> void:
	var u := _soldat()
	if u.is_empty() or u["tourelle"] or not _libre() or _mode != "":
		vue.montrer_portee({}, 0, 0, {})
		return
	vue.montrer_portee(combat.deplacements(u), u["pa"], combat.cout_tir(u, "juge"), combat.occupees(u["id"]))


func _suivant_et_maj() -> void:
	_suivant()
	_maj()


func _suivant() -> void:
	_annuler()
	var liste: Array = combat.unites_de(0).filter(func(u: Dictionary) -> bool: return not u["tourelle"])
	if liste.is_empty():
		_selection = -1
		return
	var debut := 0
	for i in liste.size():
		if liste[i]["id"] == _selection:
			debut = i + 1
	# De préférence un soldat à qui il reste des points.
	for k in liste.size():
		var u: Dictionary = liste[(debut + k) % liste.size()]
		if u["pa"] >= 4:
			_choisir(u)
			return
	_choisir(liste[debut % liste.size()])


func _choisir(u: Dictionary) -> void:
	_selection = u["id"]
	if u["p"].z != vue.niveau:
		vue.changer_niveau(u["p"].z)
	vue.centrer(u["p"])


func _etage(d: int) -> void:
	_annuler()
	vue.changer_niveau(vue.niveau + d)
	_maj()


# --- Aperçus et ordres --------------------------------------------------------

func _annuler() -> void:
	_mode = ""
	_cible = HORS
	_defaut = Callable()
	_confirmation.visible = false
	if vue:
		vue.effacer_aides()


func _confirmer_message(texte: String, boutons: Array) -> void:
	# Une seule fenêtre à la fois au-dessus des commandes.
	_conseil.visible = false
	_confirmation.visible = true
	_confirmation_texte.text = texte
	UI.vider(_confirmation_boutons)
	for b: Array in boutons:
		var bouton := UI.bouton(b[0], b[1], _confirmation_boutons)
		bouton.disabled = b.size() > 2 and not b[2]
	UI.bouton("Annuler", func() -> void:
		_annuler()
		_maj(), _confirmation_boutons)


func _sur_survol(p: Vector3i) -> void:
	# Sur ordinateur, le chemin se dessine sous la souris.
	var u := _soldat()
	if not _libre() or u.is_empty() or _confirmation.visible or _mode != "" or p == HORS:
		return
	var zone := Carte.couts(combat.e["carte"], u["p"], 3000, combat.occupees(u["id"]))
	if zone.has(p) and p != u["p"] and combat.unite_en(p).is_empty():
		vue.montrer_chemin(Carte.chemin(zone, p), "%d PA" % zone[p][0])
	else:
		vue.montrer_chemin([], "")


func _sur_case(p: Vector3i) -> void:
	if not _libre():
		return
	var u := _soldat()
	var cible: Dictionary = combat.unite_en(p)
	var cible_visible: bool = not cible.is_empty() and (cible["camp"] != 1 or combat.e["vus"].has(cible["id"]))
	if p == _cible and _defaut.is_valid():
		_defaut.call()
		return
	if _mode.begins_with("objet:") and not u.is_empty():
		_apercu_objet(u, int(_mode.get_slice(":", 1)), p)
		return
	if _mode == "pivot" and not u.is_empty():
		if p.x != u["p"].x or p.y != u["p"].y:
			var direction := Carte.dir_vers(u["p"], p)
			_annuler()
			_ordre(func() -> bool: return combat.pivoter(_selection, direction))
		return
	if cible_visible and cible["camp"] == 0 and not cible["tourelle"]:
		if not cible["a_terre"]:
			audio.jouer("clic")
			_annuler()
			_choisir(cible)
			_maj()
		return
	if u.is_empty() or u["tourelle"]:
		return
	if cible_visible and cible["camp"] == 1:
		_apercu_tir(u, p)
		return
	var objet := Carte.objet(combat.e["carte"], p)
	if (objet == Carte.Obj.PORTE or objet == Carte.Obj.PORTE_OUVERTE) and Carte.adjacent(u["p"], p):
		_apercu_porte(u, p)
		return
	if objet != 0 and not Carte.propriete(objet)["passe"]:
		_apercu_tir(u, p)
		return
	if not cible.is_empty() and cible["camp"] != 1:
		return
	_apercu_deplacement(u, p)


func _apercu_deplacement(u: Dictionary, p: Vector3i) -> void:
	var zone := Carte.couts(combat.e["carte"], u["p"], 3000, combat.occupees(u["id"]))
	if not zone.has(p) or p == u["p"]:
		_annuler()
		_maj()
		return
	audio.jouer("clic", "Effets", -6.0)
	var cout: int = zone[p][0]
	vue.montrer_chemin(Carte.chemin(zone, p), "%d PA" % cout)
	vue.montrer_visee(u["p"], u["p"], true, "")
	var vues: Array = []
	for id: int in combat.e["vus"]:
		var a: Dictionary = combat.unite(id)
		if combat.present(a) and Carte.ligne_de_vue(combat.e["carte"], p, a["p"]):
			var couvert := Carte.couvert_contre(combat.e["carte"], p, a["p"])
			vues.append("%s (%s)" % [a["nom"], ["à découvert", "à demi couvert", "bien couvert"][couvert]])
	var texte := "Aller ici : %d PA, il en restera %d." % [cout, u["pa"] - cout]
	if cout > u["pa"]:
		texte = "Trop loin pour ce tour (%d PA) : le soldat fera une partie du chemin." % cout
	texte += "\nDe là, vue sur : %s." % (", ".join(vues) if not vues.is_empty() else "aucun ennemi connu")
	_cible = p
	_defaut = func() -> void:
		_annuler()
		_ordre(func() -> bool: return combat.deplacer(_selection, p))
	_confirmer_message(texte, [["Aller", _defaut, u["pa"] >= 4]])


func _apercu_tir(u: Dictionary, p: Vector3i) -> void:
	audio.jouer("clic", "Effets", -6.0)
	var cible: Dictionary = combat.unite_en(p)
	var arme: Dictionary = combat.arme_de(u)
	var degagee: bool = combat.peut_viser(u, p)
	var boutons: Array = []
	var meilleur := ""
	var details := ""
	for mode: String in combat.modes_de(u):
		var nom: String = "Frapper" if mode == "melee" else Donnees.lire("armes")["modes"][mode]["nom"]
		var calcul: Dictionary = combat.calcul_tir(u, p, mode)
		var cout: int = combat.cout_tir(u, mode)
		var possible: bool = degagee and u["pa"] >= cout and u["munitions"] > 0
		var action := func() -> void:
			_annuler()
			_ordre(func() -> bool: return combat.tirer(_selection, p, mode))
		# Sur téléphone, sur deux lignes : les trois tirs tiennent côte à côte.
		var forme := "%s\n%d %% · %d PA" if _petit else "%s · %d %% · %d PA"
		boutons.append([forme % [nom, calcul["chance"], cout], action, possible])
		if possible and meilleur == "":
			meilleur = mode
			_defaut = action
		if details == "" or mode == "juge":
			var morceaux: Array = []
			for cle: String in calcul["mods"]:
				morceaux.append("%s %+d" % [cle, calcul["mods"][cle]])
			details = ", ".join(morceaux)
	if meilleur == "":
		_defaut = Callable()
	var titre := "Décor : %s" % Carte.propriete(Carte.objet(combat.e["carte"], p))["nom"]
	if not cible.is_empty():
		titre = "%s — %d PV" % [cible["nom"], cible["pv"]]
		if cible["camp"] == 1 and _autopsie(cible["espece"]):
			var d: Dictionary = Donnees.lire("aliens")[cible["espece"]]
			titre += " · armure avant %d, dos %d. %s" % [d["avant"], d["arriere"], d["parade"]]
	var etat := "Ligne de vue dégagée" if degagee else "Pas de ligne de vue ou hors de portée"
	if u["munitions"] <= 0:
		etat = "Chargeur vide : recharge"
	_cible = p
	vue.montrer_chemin([], "")
	if arme.has("zone"):
		vue.montrer_zone(p, arme["zone"], Color(1.0, 0.45, 0.2, 0.3))
	else:
		vue.montrer_visee(u["p"], p, degagee, "%d %%" % combat.chance(u, p, meilleur if meilleur != "" else combat.modes_de(u)[0]))
	_confirmer_message("%s\n%s%s" % [titre, etat, ". " + details if details != "" else ""], boutons)


func _autopsie(espece: String) -> bool:
	var campagne: Variant = get_meta("campagne", null)
	return campagne != null and campagne.faite("autopsie_" + espece)


func _apercu_porte(u: Dictionary, p: Vector3i) -> void:
	var ouverte := Carte.objet(combat.e["carte"], p) == Carte.Obj.PORTE_OUVERTE
	_cible = p
	_defaut = func() -> void:
		_annuler()
		_ordre(func() -> bool: return combat.porte(_selection, p))
	var boutons: Array = [["%s · 4 PA" % ("Fermer" if ouverte else "Ouvrir"), _defaut, u["pa"] >= 4]]
	if ouverte:
		boutons.append(["Passer", func() -> void:
			_annuler()
			_ordre(func() -> bool: return combat.deplacer(_selection, p))])
	_confirmer_message("Porte %s." % ("ouverte" if ouverte else "fermée"), boutons)
	vue.montrer_visee(u["p"], p, true, "")


func _choisir_objet(k: int) -> void:
	var u := _soldat()
	if u.is_empty():
		return
	var nom: String = u["objets"][k]["id"]
	var def: Dictionary = Donnees.lire("equipement")[nom]
	_annuler()
	_mode = "objet:%d" % k
	_maj()
	if def["cible"] == "soi":
		_apercu_objet(u, k, u["p"])
		return
	var consigne: String = {"case": "Touche la case visée.", "allie": "Touche le blessé (ou le soldat lui-même).",
		"ennemi": "Touche l'ennemi au contact.", "mur": "Touche l'obstacle à côté du soldat."}[def["cible"]]
	_confirmer_message("%s — %s\n%s" % [def["nom"], def["description"], consigne], [])
	if def["cible"] == "allie":
		_apercu_objet(u, k, u["p"])


func _apercu_objet(u: Dictionary, k: int, p: Vector3i) -> void:
	var nom: String = u["objets"][k]["id"]
	var def: Dictionary = Donnees.lire("equipement")[nom]
	var cible: Dictionary = combat.unite_en(p)
	var raison := ""
	match def["cible"]:
		"case":
			if Carte.distance(u["p"], p) > combat.portee_lancer(u):
				raison = "Trop loin pour un lancer."
			vue.montrer_zone(p, def["rayon"], Color(1.0, 0.45, 0.2, 0.28) if nom == "grenade" else Color(0.6, 0.75, 1.0, 0.25))
		"allie":
			if cible.is_empty() or cible["camp"] != 0 or (cible["id"] != u["id"] and not Carte.adjacent(u["p"], p)):
				raison = "Il faut être à côté du blessé."
			elif cible["pv"] >= cible["pv_max"] and not cible["saigne"] and not cible["a_terre"]:
				raison = "%s n'a pas besoin de soins." % cible["nom"]
		"ennemi":
			if cible.is_empty() or cible["camp"] != 1 or not Carte.adjacent(u["p"], p):
				raison = "Il faut toucher l'ennemi."
		"mur":
			if not Carte.adjacent(u["p"], p) or Carte.objet(combat.e["carte"], p) == 0:
				raison = "Il faut un obstacle à côté."
	var cout: int = combat.cout_objet(u, k)
	_cible = p
	var action := func() -> void:
		_annuler()
		_ordre(func() -> bool: return combat.utiliser(_selection, k, p))
	_defaut = action if raison == "" else Callable()
	var texte := "%s : %d PA." % [def["nom"], cout]
	if nom == "matraque" and raison == "":
		texte += " Paralysie %d / %d nécessaire." % [cible["paralysie"], cible["pv"]]
	if nom == "trousse" and raison == "":
		texte += " Soigner %s (%d/%d PV)." % [cible["nom"], cible["pv"], cible["pv_max"]]
	_confirmer_message(texte if raison == "" else raison, [["Confirmer", action, raison == "" and u["pa"] >= cout]])


func _viser_ennemi(id: int) -> void:
	if not _libre():
		return
	var a: Dictionary = combat.unite(id)
	if a["p"].z != vue.niveau:
		vue.changer_niveau(a["p"].z)
	vue.centrer(a["p"])
	var u := _soldat()
	if not u.is_empty() and not u["tourelle"]:
		_mode = ""
		_apercu_tir(u, a["p"])
		_maj()


func _ordre(action: Callable) -> void:
	if not _libre():
		return
	if not action.call():
		audio.jouer("refus")
		annoncer("Impossible : pas assez de PA, ou la voie est bloquée.")
		_maj()
		return
	await _derouler()


func _fin_tour() -> void:
	if not _libre():
		return
	_annuler()
	audio.jouer("confirmer")
	combat.fin_tour()
	await _derouler()
	if not combat.e["fini"]:
		_suivant()
		_maj()


func _derouler() -> void:
	_confirmation.visible = false
	UI.vider(_actions)
	await vue.rejouer(combat.prendre_evenements(), annoncer)
	if not is_inside_tree():
		return
	if sauvegarder.is_valid():
		sauvegarder.call()
	if combat.e["fini"]:
		_fin()
		return
	if _soldat().is_empty():
		_suivant()
	if guidee and Options.aide:
		_conseiller(_etape + 1)
	_maj()


func _demander_evacuation() -> void:
	var dehors := 0
	for s: Dictionary in combat.unites_de(0, false):
		if not s["tourelle"] and not s["p"] in combat.e["transport"]:
			dehors += 1
	_annuler()
	_confirmer_message("Décoller maintenant ? %s" % ("Tout le monde est à bord." if dehors == 0 else
		"%d soldat(s) hors du transport seront perdus." % dehors), [["Décoller", func() -> void:
			_annuler()
			_ordre(func() -> bool: return combat.evacuer())]])


func _fin() -> void:
	_annuler()
	UI.vider(_actions)
	_fiche.visible = false
	vue.effacer_aides()
	var resultat: String = combat.e["resultat"]
	audio.humeur("calme")
	audio.jouer("victoire" if resultat == "victoire" else "defaite", "Musique")
	var titres := {"victoire": "Mission réussie", "defaite": "Équipe perdue", "evacuation": "Évacuation"}
	var f := UI.fenetre(titres[resultat], Callable(), 420, 220)
	interface.add_child(f[0])
	var bilan: Dictionary = combat.bilan()
	var morts: int = bilan["soldats"].filter(func(s: Dictionary) -> bool: return not s["vivant"]).size()
	f[1].add_child(UI.texte("%d tour(s). Soldats perdus : %d." % [combat.e["tour"], morts], UI.TEXTE, 1.0, true))
	UI.bouton("Continuer", func() -> void: termine.emit(), f[1])


# --- Mission guidée -------------------------------------------------------------

func _conseiller(etape: int) -> void:
	var conseils := [
		"Première mission. Un soldat est sélectionné. Les cases ambre sont à sa portée : touche-en une pour voir le chemin, puis touche « Aller ».",
		"Chaque action coûte des points (PA). Glisse pour déplacer la vue, molette ou deux doigts pour zoomer. « Suivant » passe au soldat d'après.",
		"Avance à couvert : derrière une caisse, un mur ou un rocher, un soldat est bien plus dur à toucher.",
		"Quand un ennemi apparaît, touche-le : tu vois tes chances selon le type de tir, avant de décider.",
		"Garde quelques PA : un soldat qui en a encore peut tirer pendant le tour des Arrivants.",
		"Quand tout le monde a joué, « Fin du tour ».",
	]
	if etape >= conseils.size():
		_conseil.visible = false
		return
	_etape = etape
	_conseil_texte.text = conseils[etape]
	_conseil.visible = true


func _unhandled_input(event: InputEvent) -> void:
	if not _libre():
		return
	if Options.touche(event, "soldat_suivant"):
		_suivant_et_maj()
	elif Options.touche(event, "confirmer"):
		if _defaut.is_valid():
			_defaut.call()
	elif Options.touche(event, "accroupir") and _selection >= 0:
		_ordre(func() -> bool: return combat.accroupir(_selection))
	elif Options.touche(event, "recharger") and _selection >= 0:
		_ordre(func() -> bool: return combat.recharger(_selection))
	elif Options.touche(event, "niveau_haut"):
		_etage(1)
	elif Options.touche(event, "niveau_bas"):
		_etage(-1)
	elif Options.touche(event, "fin_tour"):
		_fin_tour()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_annuler()
		_maj()
	else:
		return
	get_viewport().set_input_as_handled()
