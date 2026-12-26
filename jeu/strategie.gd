## Écran de stratégie : globe, temps, et toutes les fenêtres de gestion.
extends Node

signal combat_demande(mission_id: int, soldats: Array)
signal menu_demande
signal partie_finie

const Campagne := preload("res://regles/campagne.gd")
const Donnees := preload("res://regles/donnees.gd")
const Soldats := preload("res://regles/soldats.gd")
const Globe := preload("res://jeu/globe.gd")
const BaseVue := preload("res://jeu/base_vue.gd")
const UI := preload("res://jeu/ui.gd")
const Options := preload("res://jeu/options.gd")
const Vitrine := preload("res://jeu/vitrine.gd")
const Portrait := preload("res://jeu/portrait.gd")

## Minutes de jeu par seconde.
const VITESSES := [0.0, 60.0, 360.0, 1440.0]
const MOIS := ["janv.", "févr.", "mars", "avril", "mai", "juin", "juil.", "août", "sept.", "oct.", "nov.", "déc."]

var campagne: RefCounted
var audio: Node
var sauvegarder := Callable()

var _vue: Node3D
var _en_base := false
var _base_id := -1
var _vitesse := 0
var _reserve := 0.0
var _interface: Control
var _date := UI.texte("", UI.TEXTE)
var _argent := UI.texte("", UI.AMBRE)
var _temps: Array[Button] = []
var _onglets := HFlowContainer.new()
var _messages := UI.colonne()
var _indication := UI.texte("", UI.AMBRE)
var _barre_base := UI.flux() # à la ligne quand les bases sont nombreuses
var _fenetre: Control
var _rafraichir := Callable()
var _file: Array = [] # événements à présenter
var _boite_evenement: Control
var _interception: Control
var _combat_2d: Control
var _ligne_tir := []
var _horloge := 0.0
var _fin_signalee := false


func ouvrir(campagne_: RefCounted, audio_: Node) -> void:
	campagne = campagne_
	audio = audio_
	_creer_interface()
	_montrer_globe()
	audio.humeur("calme")
	audio.ambiance("")
	_maj_haut()


# --- Interface générale --------------------------------------------------------

func _creer_interface() -> void:
	var calque := CanvasLayer.new()
	calque.layer = 2
	add_child(calque)
	_interface = Control.new()
	_interface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_interface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	calque.add_child(_interface)
	var marges := MarginContainer.new()
	marges.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	marges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.marges(marges)
	_interface.add_child(marges)
	var page := UI.colonne(marges)
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var haut := PanelContainer.new()
	page.add_child(haut)
	var h := UI.ligne(haut)
	h.add_theme_constant_override("separation", 8 if UI.petit(self) else 14)
	h.add_child(UI.image("globe", UI.CYAN, 20))
	h.add_child(_date)
	h.add_child(VSeparator.new())
	h.add_child(UI.image("argent", UI.AMBRE, 20))
	_argent.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_argent.clip_text = true
	h.add_child(_argent)
	var icones := ["pause", "vitesse1", "vitesse2", "vitesse3"]
	var aides := ["Pause", "1 heure par seconde", "6 heures par seconde", "1 jour par seconde"]
	for i in 4:
		var b := UI.bouton("", _regler_vitesse.bind(i), h, aides[i], icones[i])
		b.toggle_mode = true
		_temps.append(b)

	_messages.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(_messages)
	var milieu := Control.new()
	milieu.size_flags_vertical = Control.SIZE_EXPAND_FILL
	milieu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(milieu)
	_indication.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_indication.add_theme_color_override("font_outline_color", Color.BLACK)
	_indication.add_theme_constant_override("outline_size", 5)
	page.add_child(_indication)
	_barre_base.alignment = FlowContainer.ALIGNMENT_CENTER
	_barre_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(_barre_base)
	_onglets.alignment = FlowContainer.ALIGNMENT_CENTER
	_onglets.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(_onglets)
	_maj_onglets()


func _maj_onglets() -> void:
	UI.vider(_onglets)
	var urgences: int = campagne.s["missions"].size() + campagne.s["ovnis"].filter(
		func(o: Dictionary) -> bool: return o["detecte"]).size()
	UI.bouton("Globe" if _en_base else "Base", func() -> void:
		_fermer()
		if _en_base:
			_montrer_globe()
		else:
			_montrer_base(), _onglets, "", "globe" if _en_base else "base")
	var alertes := UI.bouton("Alertes (%d)" % urgences, _fenetre_missions, _onglets, "", "alerte")
	if urgences > 0:
		alertes.add_theme_color_override("icon_normal_color", UI.AMBRE)
	UI.bouton("Soldats", _fenetre_soldats, _onglets, "", "soldats")
	UI.bouton("Recherche" + (" !" if campagne.s["recherche"]["choix"] == "" and not campagne.recherches_disponibles().is_empty() else ""),
		_fenetre_recherche, _onglets, "", "recherche")
	UI.bouton("Fabrication", _fenetre_fabrication, _onglets, "", "fabrication")
	UI.bouton("Régions", _fenetre_regions, _onglets, "", "regions")
	UI.bouton("Encyclopédie", _fenetre_encyclopedie, _onglets, "", "encyclopedie")
	UI.bouton("Menu", func() -> void: menu_demande.emit(), _onglets, "", "menu")
	# Écran bas (téléphone) : une seule rangée d'onglets, pour laisser voir le globe et la base.
	if get_viewport().get_visible_rect().size.y < 520:
		for b: Button in _onglets.get_children():
			UI.compacter(b, Vector2(80, 54))


func _maj_haut() -> void:
	var d: Dictionary = campagne.date()
	_date.text = "%d %s %d · %02d h" % [d["day"], MOIS[d["month"] - 1], d["year"], d["hour"]]
	var solde: int = campagne.recettes() - campagne.charges()["total"]
	_argent.text = "%d k€  (%+d/mois)" % [campagne.s["argent"], solde]
	_argent.add_theme_color_override("font_color", UI.ROUGE if campagne.s["argent"] < 0 else UI.AMBRE)
	for i in _temps.size():
		_temps[i].set_pressed_no_signal(i == _vitesse)


func _regler_vitesse(i: int) -> void:
	_vitesse = i
	audio.jouer("clic")
	_maj_haut()


func message(texte: String, couleur: Color = UI.TEXTE) -> void:
	if texte == "":
		return
	var l := UI.texte(texte, couleur, 0.9, true)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 5)
	_messages.add_child(l)
	while _messages.get_child_count() > 3:
		var vieux := _messages.get_child(0)
		_messages.remove_child(vieux)
		vieux.queue_free()
	var t := l.create_tween()
	t.tween_interval(5.0)
	t.tween_property(l, "modulate:a", 0.0, 1.0)
	t.tween_callback(l.queue_free)


# --- Globe et base ------------------------------------------------------------

func _changer_vue(vue: Node3D) -> void:
	if _vue:
		remove_child(_vue)
		_vue.queue_free()
	_vue = vue
	add_child(vue)
	move_child(vue, 0)


func _montrer_globe() -> void:
	_en_base = false
	var globe := Globe.new()
	globe.campagne = campagne
	_changer_vue(globe)
	globe.repere_clique.connect(_sur_repere)
	globe.point_clique.connect(_placer_base)
	var b: Array = campagne.s["bases"]
	if not b.is_empty():
		globe.voir(b[0]["lat"] - 8.0, b[0]["lon"] + 8.0)
	_indication.text = ""
	UI.vider(_barre_base)
	_maj_onglets()


func _montrer_base(id: int = -1) -> void:
	if campagne.s["bases"].is_empty():
		return
	_en_base = true
	_base_id = id if not campagne.base_par_id(id).is_empty() else campagne.s["bases"][0]["id"]
	var vue := BaseVue.new()
	_changer_vue(vue)
	vue.case_cliquee.connect(_sur_case_base)
	vue.montrer(campagne, campagne.base_par_id(_base_id))
	_indication.text = "Touche une case « + » pour construire, une salle pour la gérer."
	_maj_barre_base()
	_maj_onglets()


func _maj_barre_base() -> void:
	UI.vider(_barre_base)
	if not _en_base:
		return
	var petit := UI.petit(self)
	for b: Dictionary in campagne.s["bases"]:
		var nom: String = b["nom"].trim_prefix("Vigie ") if petit else b["nom"]
		var bouton := UI.bouton(nom, _montrer_base.bind(b["id"]), _barre_base)
		bouton.disabled = b["id"] == _base_id
	UI.bouton("+ Base", _commencer_placement, _barre_base,
		"Nouvelle base : %d k€" % int(Donnees.lire("economie")["cout_nouvelle_base"]))
	UI.bouton("Personnel" if petit else "Personnel et appareils", _fenetre_personnel, _barre_base,
		"Personnel et appareils")


func _commencer_placement() -> void:
	_fermer()
	_montrer_globe()
	(_vue as Globe).mode_placement = true
	_indication.text = "Touche le globe à l'endroit de la nouvelle base (%d k€)." % int(Donnees.lire("economie")["cout_nouvelle_base"])
	UI.bouton("Annuler", _montrer_globe, _barre_base)


func _placer_base(lat: float, lon: float) -> void:
	var erreur: String = campagne.nouvelle_base(lat, lon)
	if erreur != "":
		audio.jouer("refus")
		message(erreur, UI.ROUGE)
		_montrer_globe()
		return
	audio.jouer("confirmer")
	_montrer_base(campagne.s["bases"][-1]["id"])
	_maj_haut()


func _sur_repere(type: String, id: int) -> void:
	audio.jouer("clic")
	match type:
		"base":
			_montrer_base(id)
		"mission":
			_fenetre_preparation(id)
		"ovni":
			_fenetre_missions()


func _sur_case_base(c: Vector2i) -> void:
	if _fenetre or _boite_evenement:
		return
	var base: Dictionary = campagne.base_par_id(_base_id)
	var vue := _vue as BaseVue
	audio.jouer("clic")
	var batiments: Dictionary = Donnees.lire("batiments")
	if base["cases"].has(c):
		var salle: Dictionary = base["cases"][c]
		var def: Dictionary = batiments[salle["type"]]
		vue.selectionner(c)
		var contenu := _ouvrir(def["nom"], 420, 320)
		contenu.add_child(UI.texte("%s\nEntretien : %d k€ par mois.%s" % [def["effet"], int(def["entretien"]),
			"\nTravaux : encore %d jour(s)." % salle["reste"] if salle["reste"] > 0 else ""], UI.TEXTE, 1.0, true))
		if salle["type"] != "puits":
			UI.bouton("Démolir", func() -> void:
				var erreur: String = campagne.demolir(base, c)
				if erreur != "":
					message(erreur, UI.ROUGE)
					audio.jouer("refus")
				_fermer()
				vue.montrer(campagne, base), contenu)
		return
	var voisine := false
	var reliees := Campagne.connectees(base)
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		voisine = voisine or reliees.has(c + d)
	if not voisine:
		return
	vue.selectionner(c)
	var contenu := _ouvrir("Construire", 560, 460)
	for type: String in batiments:
		var def: Dictionary = batiments[type]
		if def.get("unique", false):
			continue
		var ligne := UI.ligne(contenu)
		var info := UI.texte("%s — %s\n%d k€ · %d jours · entretien %d" % [def["nom"], def["effet"],
			int(def["cout"]), int(def["jours"]), int(def["entretien"])], UI.TEXTE, 0.95, true)
		ligne.add_child(info)
		var b := UI.bouton("Construire", func() -> void:
			var erreur: String = campagne.construire(base, c, type)
			if erreur != "":
				message(erreur, UI.ROUGE)
				audio.jouer("refus")
				return
			audio.jouer("confirmer")
			_fermer()
			vue.montrer(campagne, base)
			_maj_haut(), ligne)
		b.disabled = campagne.s["argent"] < int(def["cout"])


# --- Fenêtres -----------------------------------------------------------------

func _ouvrir(titre: String, largeur: float = 640, hauteur: float = 520, cote: Control = null) -> VBoxContainer:
	_fermer()
	_regler_vitesse(0)
	var f := UI.fenetre(titre, _fermer, largeur, hauteur, cote)
	_fenetre = f[0]
	_interface.add_child(_fenetre)
	return f[1]


func _fermer() -> void:
	_rafraichir = Callable()
	if _fenetre:
		_interface.remove_child(_fenetre)
		_fenetre.queue_free()
		_fenetre = null
	if _vue is BaseVue:
		_vue.selectionner(Vector2i(-1, -1))
		_vue.montrer(campagne, campagne.base_par_id(_base_id))
	_maj_onglets()
	_maj_haut()


## Fenêtre qui se reconstruit après chaque action.
func _fenetre_vivante(titre: String, remplir: Callable, largeur: float = 640, hauteur: float = 520,
		cote: Control = null) -> void:
	var contenu := _ouvrir(titre, largeur, hauteur, cote)
	_rafraichir = func() -> void:
		UI.vider(contenu)
		remplir.call(contenu)
		_maj_haut()
	_rafraichir.call()


func _essayer(erreur: String) -> void:
	if erreur != "":
		audio.jouer("refus")
		message(erreur, UI.ROUGE)
	else:
		audio.jouer("confirmer")
	if _rafraichir.is_valid():
		_rafraichir.call()


func _fenetre_missions() -> void:
	_fenetre_vivante("Alertes et appareils", func(c: VBoxContainer) -> void:
		var rien := true
		for m: Dictionary in campagne.s["missions"]:
			rien = false
			var ligne := UI.ligne(c)
			var reste := "sans limite" if m["expire"] >= Campagne.INFINI else "encore %s" % _duree(m["expire"] - campagne.s["t"])
			ligne.add_child(UI.texte("◆ %s · %s" % [campagne.nom_mission(m), reste], UI.AMBRE, 1.0, true))
			UI.bouton("Préparer", _fenetre_preparation.bind(m["id"]), ligne)
		for o: Dictionary in campagne.s["ovnis"]:
			if not o["detecte"] or o["etat"] != "vol":
				continue
			rien = false
			var def: Dictionary = campagne.def_ovni(o)
			c.add_child(UI.texte("▲ %s · %d km/h · zone « %s »" % [campagne.nom_ovni(o), int(def["vitesse"]),
				campagne.nom_region(campagne.region_de(o["lat"], o["lon"]))], UI.ROUGE, 1.0, true))
			var boutons := UI.flux(c)
			for a: Dictionary in campagne.s["appareils"]:
				if campagne.def_appareil(a)["role"] == "intercepteur":
					var b := UI.bouton("Intercepter : " + a["nom"], func() -> void:
						var erreur: String = campagne.intercepter(o["id"], a["id"])
						_essayer(erreur)
						if erreur == "":
							_fermer()
							_montrer_globe()
							_regler_vitesse(1), boutons)
					b.disabled = not a["etat"] in ["au_sol", "retour"]
		if rien:
			c.add_child(UI.texte("Aucune alerte. Fais avancer le temps avec ▶.", UI.DOUX, 1.0, true))
		c.add_child(UI.titre("Appareils"))
		for a: Dictionary in campagne.s["appareils"]:
			var etats := {"au_sol": "au hangar", "en_route": "en vol", "sur_place": "sur place", "retour": "retour", "combat": "au combat"}
			var def: Dictionary = campagne.def_appareil(a)
			c.add_child(UI.texte("● %s — %s · coque %d/%d%s" % [a["nom"], etats[a["etat"]], a["pv"], int(def["pv"]),
				" · %d soldats à bord" % a["soldats"].size() if not a["soldats"].is_empty() else ""], UI.TEXTE, 0.95, true)))


func _duree(minutes: int) -> String:
	if minutes >= 2 * Campagne.JOUR:
		return "%d jours" % (minutes / Campagne.JOUR)
	return "%d h" % maxi(1, minutes / 60)


func _fenetre_preparation(mission_id: int) -> void:
	var m: Dictionary = campagne.mission(mission_id)
	if m.is_empty():
		return
	var transports: Array = campagne.s["appareils"].filter(func(a: Dictionary) -> bool:
		return campagne.def_appareil(a)["role"] == "transport" and a["etat"] == "au_sol")
	var choisis := {}
	if m["type"] != "defense":
		for f: Dictionary in _meilleurs(8):
			choisis[f["id"]] = true
	_fenetre_vivante(campagne.nom_mission(m), func(c: VBoxContainer) -> void:
		var biome: Dictionary = Donnees.lire("biomes")[m["biome"]]
		var nuit: bool = biome["nuit"] if biome["nuit"] != null else campagne.nuit_a(m["lon"])
		var infos := "%s · %s à l'arrivée ou presque · environ %d Arrivants signalés." % [
			biome["nom"], "nuit" if nuit else "jour", m["equipage"].size()]
		if m["expire"] < Campagne.INFINI:
			infos += " Temps restant : %s." % _duree(m["expire"] - campagne.s["t"])
		c.add_child(UI.texte(infos, UI.TEXTE, 0.95, true))
		if transports.is_empty():
			c.add_child(UI.texte("Aucun transport disponible au hangar.", UI.ROUGE, 1.0, true))
			return
		var a: Dictionary = transports[0]
		var vol: float = Campagne.distance_km(a["lat"], a["lon"], m["lat"], m["lon"]) / campagne.def_appareil(a)["vitesse"]
		var places := int(campagne.def_appareil(a)["places"])
		var entete := UI.ligne(c)
		var compte := UI.texte("%s : vol de %s · %d/%d soldats" % [a["nom"], _duree(int(vol * 60)), choisis.size(), places], UI.AMBRE, 1.0, true)
		entete.add_child(compte)
		var b := UI.bouton("Décoller", func() -> void:
			var erreur: String = campagne.envoyer(mission_id, a["id"], choisis.keys())
			if erreur != "":
				_essayer(erreur)
				return
			audio.jouer("confirmer")
			_fermer()
			_montrer_globe()
			_regler_vitesse(2), entete)
		b.disabled = choisis.is_empty()
		for f: Dictionary in campagne.s["soldats"]:
			var dispo: bool = f["blessure_jours"] <= 0 and not campagne.en_vol(f["id"])
			var ligne := UI.ligne(c)
			var case_ := CheckBox.new()
			case_.button_pressed = choisis.has(f["id"])
			case_.disabled = not dispo or (not choisis.has(f["id"]) and choisis.size() >= places)
			case_.focus_mode = Control.FOCUS_NONE
			case_.toggled.connect(func(coche: bool) -> void:
				if coche:
					choisis[f["id"]] = true
				else:
					choisis.erase(f["id"])
				_rafraichir.call.call_deferred())
			ligne.add_child(case_)
			ligne.add_child(Portrait.new(f["visage"], 36))
			var etat := "" if dispo else (" — blessé %d j" % f["blessure_jours"] if f["blessure_jours"] > 0 else " — en mission")
			ligne.add_child(UI.texte("%s %s%s\n%s" % [Soldats.nom_grade(f), f["nom"], etat, _resume(f)],
				UI.TEXTE if dispo else UI.DOUX, 0.9, true))
			var fiche := UI.bouton("Équiper", _fenetre_soldat.bind(f["id"], mission_id), ligne)
			fiche.disabled = not dispo)


func _meilleurs(n: int) -> Array:
	var liste: Array = campagne.soldats_disponibles()
	liste.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["stats"]["precision"] + a["stats"]["pv"] + a["xp"] * 4 > b["stats"]["precision"] + b["stats"]["pv"] + b["xp"] * 4)
	return liste.slice(0, n)


func _resume(f: Dictionary) -> String:
	var s: Dictionary = f["stats"]
	return "Préc %d · PV %d · PA %d — %s, %s" % [s["precision"], s["pv"], s["pa"],
		Donnees.lire("armes")["armes"][f["arme"]]["nom"], Donnees.lire("armures")[f["armure"]]["nom"]]


func _fenetre_soldats() -> void:
	_fenetre_vivante("Soldats", func(c: VBoxContainer) -> void:
		var haut := UI.ligne(c)
		haut.add_child(UI.texte("%d soldats · personnel %d/%d" % [campagne.s["soldats"].size(),
			campagne.effectif(), campagne.capacite("personnel")], UI.AMBRE, 1.0, true))
		UI.bouton("Recruter (%d k€)" % int(Donnees.lire("economie")["recrutement"]["soldats"]),
			func() -> void: _essayer(campagne.recruter("soldats")), haut)
		for f: Dictionary in campagne.s["soldats"]:
			var ligne := UI.ligne(c)
			ligne.add_child(Portrait.new(f["visage"], 36))
			var etat := ""
			if f["blessure_jours"] > 0:
				etat = " — blessé %d j" % f["blessure_jours"]
			elif campagne.en_vol(f["id"]):
				etat = " — en mission"
			ligne.add_child(UI.texte("%s %s%s\n%s" % [Soldats.nom_grade(f), f["nom"], etat, _resume(f)], UI.TEXTE, 0.9, true))
			UI.bouton("Fiche", _fenetre_soldat.bind(f["id"], -1), ligne)
		if not campagne.s["morts"].is_empty():
			c.add_child(UI.titre("Mémorial"))
			for mort: Dictionary in campagne.s["morts"]:
				c.add_child(UI.texte("✝ %s %s — %s, %s" % [Donnees.lire("soldats")["grades"][mort["grade"]]["nom"],
					mort["nom"], mort["mission"], mort["date"]], UI.DOUX, 0.85, true)))


func _fenetre_soldat(id: int, retour_mission: int) -> void:
	if campagne.soldat(id).is_empty():
		return
	var vitrine := Vitrine.new()
	_fenetre_vivante("Fiche", func(c: VBoxContainer) -> void:
		var f: Dictionary = campagne.soldat(id)
		vitrine.montrer_soldat(f["visage"], f["armure"], f["arme"])
		if retour_mission >= 0:
			UI.bouton("Retour à la préparation", _fenetre_preparation.bind(retour_mission), c, "", "retour")
		else:
			UI.bouton("Retour à la liste", _fenetre_soldats, c, "", "retour")
		var nom := LineEdit.new()
		nom.text = f["nom"]
		nom.max_length = 28
		nom.text_changed.connect(func(t: String) -> void:
			if t.strip_edges() != "":
				f["nom"] = t.strip_edges())
		c.add_child(nom)
		c.add_child(UI.texte("%s · %d mission(s) · %d Arrivant(s) abattu(s)" % [Soldats.nom_grade(f), f["missions"], f["tues"]], UI.DOUX, 0.9, true))
		var carac: Dictionary = Donnees.lire("soldats")["caracteristiques"]
		var grille := GridContainer.new()
		grille.columns = 3
		c.add_child(grille)
		for cle: String in carac:
			grille.add_child(UI.texte(carac[cle]["nom"], UI.DOUX, 0.9))
			grille.add_child(UI.barre(f["stats"][cle], carac[cle]["plafond"], UI.CYAN, 120 if UI.petit(self) else 180))
			grille.add_child(UI.texte("%d" % f["stats"][cle], UI.TEXTE, 0.9))

		var poids := Soldats.poids(f["arme"], f["armure"], f["objets"])
		c.add_child(UI.texte("Charge portée : %d / %d (force)" % [poids, f["stats"]["force"]], UI.AMBRE))
		var armes: Dictionary = Donnees.lire("armes")["armes"]
		var armures: Dictionary = Donnees.lire("armures")
		for paire: Array in [["Arme", armes, "arme"], ["Armure", armures, "armure"]]:
			var ligne := UI.ligne(c)
			ligne.add_child(UI.texte(paire[0] + " :", UI.DOUX))
			var liste := OptionButton.new()
			liste.focus_mode = Control.FOCUS_NONE
			liste.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			# Sur téléphone, la liste ouverte montre tout ; le bouton, lui, peut abréger.
			liste.fit_to_longest_item = not UI.petit(self)
			liste.clip_text = UI.petit(self)
			var cles: Array = []
			for cle: String in paire[1]:
				var def: Dictionary = paire[1][cle]
				var stock: int = campagne.s["stock"].get(cle, -1)
				if def.get("fabrique", false) and stock <= 0 and f[paire[2]] != cle:
					continue
				var suffixe := " (stock %d)" % stock if def.get("fabrique", false) else ""
				var detail := " · %d dégâts, portée %d" % [int(def["degats"]), int(def["portee"])] if paire[2] == "arme" \
					else " · %d/%d/%d" % [int(def["avant"]), int(def["cotes"]), int(def["arriere"])]
				liste.add_item("%s%s · poids %d%s" % [def["nom"], detail, int(def["poids"]), suffixe])
				cles.append(cle)
				if f[paire[2]] == cle:
					liste.select(cles.size() - 1)
			liste.item_selected.connect(func(i: int) -> void:
				var arme: String = cles[i] if paire[2] == "arme" else f["arme"]
				var armure: String = cles[i] if paire[2] == "armure" else f["armure"]
				_essayer.call_deferred(campagne.equiper(id, arme, armure, f["objets"])))
			ligne.add_child(liste)
		var equipement: Dictionary = Donnees.lire("equipement")
		c.add_child(UI.texte("Mains : %s. Ceinture et jambes : 2 objets chacune, à portée de main. Sac : le reste, +4 PA pour les sortir." % armes[f["arme"]]["nom"], UI.DOUX, 0.85, true))
		var portes := UI.flux(c)
		for i in f["objets"].size():
			var emplacement := "Ceinture" if i < 2 else "Jambes" if i < 4 else "Sac"
			UI.bouton("✕ %s : %s" % [emplacement, equipement[f["objets"][i]]["nom"]], func() -> void:
				var liste: Array = f["objets"].duplicate()
				liste.remove_at(i)
				_essayer(campagne.equiper(id, f["arme"], f["armure"], liste)), portes, "Retirer")
		var ajouts := UI.flux(c)
		for cle: String in equipement:
			var liste: Array = f["objets"].duplicate()
			liste.append(cle)
			var b := UI.bouton("+ %s (%d)" % [equipement[cle]["nom"], int(equipement[cle]["poids"])],
				func() -> void: _essayer(campagne.equiper(id, f["arme"], f["armure"], liste)), ajouts, equipement[cle]["description"])
			b.disabled = not Soldats.peut_porter(f, f["arme"], f["armure"], liste)
		UI.bouton("Renvoyer ce soldat", func() -> void:
			var erreur: String = campagne.renvoyer("soldats", id)
			if erreur == "":
				_fenetre_soldats()
			else:
				_essayer(erreur), c), 980, 600, vitrine)


func _fenetre_personnel() -> void:
	_fenetre_vivante("Personnel et appareils", func(c: VBoxContainer) -> void:
		var eco: Dictionary = Donnees.lire("economie")
		var charges: Dictionary = campagne.charges()
		c.add_child(UI.texte("Lits occupés : %d / %d. Salaires : %d k€ par mois. Entretien : %d k€." % [
			campagne.effectif(), campagne.capacite("personnel"), charges["salaires"], charges["entretien"]], UI.TEXTE, 0.95, true))
		for paire: Array in [["scientifiques", "Scientifiques", "scientifiques"], ["ingenieurs", "Ingénieurs", "ingenieurs"]]:
			var ligne := UI.ligne(c)
			ligne.add_child(UI.texte("%s : %d (places : %d)" % [paire[1], campagne.s[paire[0]], campagne.capacite(paire[2])], UI.TEXTE, 1.0, true))
			UI.bouton("−", func() -> void: _essayer(campagne.renvoyer(paire[0])), ligne, "Renvoyer")
			UI.bouton("+ (%d k€)" % int(eco["recrutement"][paire[0]]), func() -> void: _essayer(campagne.recruter(paire[0])), ligne)
		c.add_child(UI.titre("Appareils"))
		var hangars: int = campagne.capacite("appareils")
		c.add_child(UI.texte("Hangars : %d occupés sur %d." % [campagne.s["appareils"].size(), hangars], UI.DOUX, 0.9))
		var appareils: Dictionary = Donnees.lire("appareils")["joueur"]
		for type: String in appareils:
			var def: Dictionary = appareils[type]
			if not def.has("achat"):
				continue
			var ligne := UI.ligne(c)
			ligne.add_child(UI.texte("%s — %d km/h, entretien %d" % [def["nom"], int(def["vitesse"]), int(def["entretien"])], UI.TEXTE, 0.95, true))
			UI.bouton("Acheter (%d k€)" % int(def["achat"]), func() -> void: _essayer(campagne.acheter(type)), ligne))


func _fenetre_recherche() -> void:
	_fenetre_vivante("Recherche", func(c: VBoxContainer) -> void:
		var r: Dictionary = campagne.s["recherche"]
		c.add_child(UI.texte("%d scientifiques au travail (sur %d)." % [campagne.scientifiques_actifs(), campagne.s["scientifiques"]], UI.DOUX, 0.9))
		var disponibles: Array = campagne.recherches_disponibles()
		if disponibles.is_empty():
			c.add_child(UI.texte("Rien à étudier pour l'instant : rapporte des débris, des corps ou des prisonniers.", UI.DOUX, 1.0, true))
		for id: String in disponibles:
			var info: Dictionary = campagne.info_recherche(id)
			var fait: int = r["points"].get(id, 0)
			var ligne := UI.ligne(c)
			var colonne := UI.colonne(ligne)
			colonne.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var jours := ceili(float(int(info["cout"]) - fait) / maxi(1, campagne.scientifiques_actifs()))
			colonne.add_child(UI.texte("%s — %s\n%d jour(s) restant(s)" % [info["nom"], info["debloque"], jours],
				UI.AMBRE if r["choix"] == id else UI.TEXTE, 0.95, true))
			colonne.add_child(UI.barre(fait, int(info["cout"]), UI.CYAN, 200))
			var b := UI.bouton("En cours" if r["choix"] == id else "Étudier", func() -> void:
				campagne.choisir_recherche(id)
				_essayer(""), ligne)
			b.disabled = r["choix"] == id
		if not r["faites"].is_empty():
			c.add_child(UI.titre("Terminées"))
			for id: String in r["faites"]:
				c.add_child(UI.texte("✓ " + campagne.info_recherche(id)["nom"], UI.DOUX, 0.9, true)))


func _fenetre_fabrication() -> void:
	_fenetre_vivante("Fabrication et entrepôt", func(c: VBoxContainer) -> void:
		var s: Dictionary = campagne.s
		c.add_child(UI.texte("%d ingénieurs au travail · entrepôt %d/%d\nAlliages %d · cristaux %d · cœurs %d" % [
			campagne.ingenieurs_actifs(), campagne.stock_utilise(), campagne.stock_max(),
			s["stock"]["alliages"], s["stock"]["cristaux"], s["stock"]["coeurs"]], UI.AMBRE, 0.95, true))
		var defs: Dictionary = Donnees.lire("fabrications")
		for i in s["fabrication"].size():
			var item: Dictionary = s["fabrication"][i]
			var def: Dictionary = defs[item["id"]]
			var ligne := UI.ligne(c)
			var jours := ceili(float(item["reste"]) / maxi(1, campagne.ingenieurs_actifs() * 8))
			ligne.add_child(UI.texte("%d. %s — %s" % [i + 1, def["nom"], "%d jour(s)" % jours], UI.TEXTE, 0.95, true))
			ligne.add_child(UI.barre(int(def["heures"]) - item["reste"], int(def["heures"]), UI.CYAN))
			UI.bouton("Annuler", func() -> void:
				campagne.annuler_fabrication(i)
				_essayer(""), ligne)
		c.add_child(UI.titre("Disponible"))
		for id: String in defs:
			var def: Dictionary = defs[id]
			var raison: String = campagne.fabrication_possible(id)
			var materiaux: Array = []
			for m: String in def["materiaux"]:
				materiaux.append("%d %s" % [int(def["materiaux"][m]), m])
			var ligne := UI.ligne(c)
			ligne.add_child(UI.texte("%s — %d k€, %s, %d h%s\nEn stock : %d" % [def["nom"], int(def["cout"]),
				", ".join(materiaux), int(def["heures"]), "" if raison == "" else " · " + raison, s["stock"].get(id, 0)],
				UI.TEXTE if raison == "" else UI.DOUX, 0.9, true))
			var b := UI.bouton("Fabriquer", func() -> void: _essayer(campagne.fabriquer(id)), ligne)
			b.disabled = raison != "")


func _fenetre_regions() -> void:
	_fenetre_vivante("Régions et budget", func(c: VBoxContainer) -> void:
		var charges: Dictionary = campagne.charges()
		c.add_child(UI.texte("Versements prévus : %d k€. Dépenses : %d k€. Sous 20 de satisfaction, une région pactise avec les Arrivants ; à la sixième, c'est la fin." % [
			campagne.recettes(), charges["total"]], UI.TEXTE, 0.95, true))
		var rapport: Dictionary = campagne.s["rapport"]
		if not rapport.is_empty():
			c.add_child(UI.texte("Dernier mois : +%d recettes, −%d salaires, −%d entretien." % [
				rapport["recettes"], rapport["salaires"], rapport["entretien"]], UI.DOUX, 0.9, true))
		var grille := GridContainer.new()
		grille.columns = 4
		c.add_child(grille)
		for i in campagne.s["regions"].size():
			var r: Dictionary = campagne.s["regions"][i]
			var nom := UI.texte(campagne.nom_region(i), UI.TEXTE, 0.9, true)
			grille.add_child(nom)
			grille.add_child(UI.barre(r["satisfaction"], 100, UI.ROUGE if r["satisfaction"] < 35 else UI.VERT, 100))
			grille.add_child(UI.texte("✕ pacte" if r["pacte"] else "%d" % r["satisfaction"], UI.ROUGE if r["satisfaction"] < 35 else UI.TEXTE, 0.9))
			grille.add_child(UI.texte("%d k€" % campagne.versement(i), UI.AMBRE, 0.9))
		c.add_child(UI.titre("Journal"))
		var journal: Array = campagne.s["journal"]
		for i in range(journal.size() - 1, maxi(-1, journal.size() - 16), -1):
			c.add_child(UI.texte(journal[i], UI.DOUX, 0.85, true)))


func _fenetre_encyclopedie() -> void:
	var vitrine := Vitrine.new()
	var choix := {"vu": false} # la première fiche connue s'affiche d'elle-même
	var voir := func(c: Node, texte: String, montrer: Callable) -> void:
		var ligne := UI.ligne(c)
		ligne.add_child(UI.texte(texte, UI.TEXTE, 0.9, true))
		UI.bouton("Voir", montrer, ligne)
		if not choix["vu"]:
			choix["vu"] = true
			montrer.call()
	_fenetre_vivante("Encyclopédie", func(c: VBoxContainer) -> void:
		c.add_child(UI.titre("Arrivants"))
		var connus := 0
		var aliens: Dictionary = Donnees.lire("aliens")
		for espece: String in aliens:
			var d: Dictionary = aliens[espece]
			if campagne.faite("autopsie_" + espece):
				voir.call(c, "▲ %s — %d PV, armure avant %d, dos %d\n%s Parade : %s" % [d["nom"], int(d["pv"]),
					int(d["avant"]), int(d["arriere"]), d["description"], d["parade"]], vitrine.montrer_arrivant.bind(espece))
				connus += 1
			elif campagne.s["cadavres"].get(espece, 0) > 0:
				c.add_child(UI.texte("▲ %s — à autopsier." % d["nom"], UI.DOUX, 0.9, true))
				connus += 1
		if connus == 0:
			c.add_child(UI.texte("Aucune créature étudiée.", UI.DOUX, 0.9))
		c.add_child(UI.titre("Découvertes"))
		for id: String in campagne.s["recherche"]["faites"]:
			if not id.begins_with("autopsie_"):
				var info: Dictionary = campagne.info_recherche(id)
				c.add_child(UI.texte("%s. %s" % [info["nom"], info.get("texte", "")], UI.TEXTE, 0.9, true))
		c.add_child(UI.titre("Armes et équipement"))
		var armes: Dictionary = Donnees.lire("armes")["armes"]
		for cle: String in armes:
			var d: Dictionary = armes[cle]
			if not d.get("fabrique", false) or campagne.faite(cle):
				voir.call(c, "%s — %d dégâts, précision ×%.2f, portée %d cases, %d coups, poids %d" % [
					d["nom"], int(d["degats"]), d["coef"], int(d["portee"]), int(d["chargeur"]), int(d["poids"])], vitrine.montrer_arme.bind(cle))
		var equipement: Dictionary = Donnees.lire("equipement")
		for cle: String in equipement:
			c.add_child(UI.texte("%s — %s" % [equipement[cle]["nom"], equipement[cle]["description"]], UI.TEXTE, 0.85, true))
		c.add_child(UI.titre("Règles de combat"))
		c.add_child(UI.texte("Tir : précision × arme × mode. Accroupi +10, en hauteur +10, cible à demi couverte −20, très couverte −40, nuit sans lumière −15, tireur blessé −10, au-delà de la portée −3 par case. Un tir de flanc annule le couvert. Des PA gardés permettent de tirer pendant le tour adverse.", UI.DOUX, 0.85, true)), 980, 600, vitrine)


# --- Événements ----------------------------------------------------------------

func traiter(evenements: Array) -> void:
	for ev: Dictionary in evenements:
		if ev["t"] in ["arrivee", "defense"]:
			_file.push_front(ev)
		elif ev["pause"]:
			_file.append(ev)
		else:
			message(ev["texte"])
	if not evenements.is_empty():
		_maj_onglets()
		if _vue is BaseVue:
			_vue.montrer(campagne, campagne.base_par_id(_base_id))
		if evenements.any(func(ev: Dictionary) -> bool: return ev["pause"]):
			_regler_vitesse(0)
			if sauvegarder.is_valid():
				sauvegarder.call()


func _evenement_suivant() -> void:
	if _boite_evenement or _fenetre or _interception or _file.is_empty():
		return
	var ev: Dictionary = _file.pop_front()
	var titres := {"ovni": "Contact radar", "mission": "Alerte", "defense": "Base attaquée", "arrivee": "Sur place",
		"mois": "Bilan mensuel", "recherche": "Recherche terminée", "fabrication": "Atelier", "pacte": "Région perdue",
		"acte": "La menace évolue", "abattu": "Vaisseau abattu", "interception": "Interception", "appareil_perdu": "Perte",
		"base_perdue": "Base détruite", "fin": "Fin", "expire": "Trop tard"}
	if ev["t"] == "interception":
		_ouvrir_interception()
		return
	if ev["t"] == "fin":
		return
	if ev["t"] == "arrivee" and campagne.mission(ev["mission"]).is_empty():
		return
	if ev["t"] == "defense" and campagne.mission(ev.get("id", -1)).is_empty():
		return
	audio.jouer("alarme" if ev["t"] == "defense" else "radar" if ev["t"] == "ovni" else "confirmer")
	var f := UI.fenetre(titres.get(ev["t"], "Information"), Callable(), 520, 240)
	_boite_evenement = f[0]
	_interface.add_child(_boite_evenement)
	var c: VBoxContainer = f[1]
	c.add_child(UI.texte(ev["texte"], UI.TEXTE, 1.05, true))
	var boutons := UI.flux(c)
	match ev["t"]:
		"arrivee":
			var m: Dictionary = campagne.mission(ev["mission"])
			var a: Dictionary = campagne.appareil(ev["appareil"])
			c.add_child(UI.texte(campagne.nom_mission(m), UI.AMBRE, 1.0, true))
			UI.bouton("Débarquer", func() -> void:
				_fermer_evenement()
				combat_demande.emit(m["id"], a["soldats"].duplicate()), boutons)
			UI.bouton("Rentrer à la base", func() -> void:
				campagne._rentrer(a)
				_fermer_evenement(), boutons)
		"defense":
			var defenseurs: Array = campagne.defenseurs()
			c.add_child(UI.texte("%d soldat(s) valide(s) prennent position." % defenseurs.size(), UI.AMBRE, 1.0, true))
			if defenseurs.is_empty():
				UI.bouton("Évacuer la base", func() -> void:
					campagne._perdre_base(campagne.mission(ev["id"]).get("base", -1))
					campagne.s["missions"].erase(campagne.mission(ev["id"]))
					_fermer_evenement(), boutons)
			else:
				UI.bouton("Défendre", func() -> void:
					_fermer_evenement()
					combat_demande.emit(ev["id"], defenseurs), boutons)
		_:
			if ev["t"] == "mission" and ev.has("id") and not campagne.mission(ev["id"]).is_empty():
				UI.bouton("Préparer la mission", func() -> void:
					_fermer_evenement()
					_fenetre_preparation(ev["id"]), boutons)
			if ev["t"] == "ovni":
				UI.bouton("Voir les alertes", func() -> void:
					_fermer_evenement()
					_fenetre_missions(), boutons)
			if ev["t"] == "recherche":
				UI.bouton("Choisir la suivante", func() -> void:
					_fermer_evenement()
					_fenetre_recherche(), boutons)
			UI.bouton("Continuer", _fermer_evenement, boutons)
	# Les boutons sous les explications.
	c.move_child(boutons, -1)


func _fermer_evenement() -> void:
	if _boite_evenement:
		_interface.remove_child(_boite_evenement)
		_boite_evenement.queue_free()
		_boite_evenement = null
	_maj_haut()
	_maj_onglets()


# --- Interception ----------------------------------------------------------------

func _ouvrir_interception() -> void:
	_fermer()
	_regler_vitesse(0)
	var f := UI.fenetre("Interception", Callable(), 560, 340)
	_interception = f[0]
	_interface.add_child(_interception)
	var c: VBoxContainer = f[1]
	var infos := UI.texte("", UI.TEXTE, 0.95, true)
	c.add_child(infos)
	_combat_2d = Control.new()
	_combat_2d.custom_minimum_size = Vector2(300, 90)
	_combat_2d.draw.connect(_dessiner_interception)
	c.add_child(_combat_2d)
	_combat_2d.set_meta("infos", infos)
	var boutons := UI.flux(c)
	for paire: Array in [["prudente", "Prudente", "Tir de loin, peu de risques, peu de chances"],
			["normale", "Normale", "Un équilibre"], ["agressive", "Agressive", "Au plus près : plus de chances, plus de dégâts subis"]]:
		var b := UI.bouton(paire[1], func() -> void:
			if not campagne.s["interception"].is_empty():
				campagne.s["interception"]["posture"] = paire[0]
				audio.jouer("clic"), boutons, paire[2])
		b.set_meta("posture", paire[0])
		b.toggle_mode = true
	UI.bouton("Rompre le combat", func() -> void:
		campagne.rompre()
		_fermer_interception(), boutons)
	_combat_2d.set_meta("boutons", boutons)
	audio.humeur("combat")


func _fermer_interception() -> void:
	if _interception:
		_interface.remove_child(_interception)
		_interception.queue_free()
		_interception = null
		_combat_2d = null
		_ligne_tir.clear()
		audio.humeur("calme")
		traiter(campagne.prendre_evenements())
		_maj_haut()


func _dessiner_interception() -> void:
	var i: Dictionary = campagne.s["interception"]
	if i.is_empty():
		return
	var l := _combat_2d.size.x
	var y := _combat_2d.size.y / 2.0
	_combat_2d.draw_rect(Rect2(Vector2.ZERO, _combat_2d.size), Color(0.02, 0.05, 0.1, 0.9))
	for k in 9:
		_combat_2d.draw_line(Vector2(l * k / 8.0, 0), Vector2(l * k / 8.0, _combat_2d.size.y), Color(0.2, 0.4, 0.6, 0.25))
	var nous := Vector2(40, y)
	var eux := Vector2(40 + (l - 80) * clampf(i["distance"] / 70.0, 0.05, 1.0), y)
	_combat_2d.draw_colored_polygon(PackedVector2Array([nous + Vector2(18, 0), nous + Vector2(-12, -11), nous + Vector2(-6, 0), nous + Vector2(-12, 11)]), UI.CYAN)
	_combat_2d.draw_colored_polygon(PackedVector2Array([eux + Vector2(-16, 0), eux + Vector2(0, -10), eux + Vector2(16, 0), eux + Vector2(0, 10)]), UI.ROUGE)
	for t: Dictionary in _ligne_tir:
		var de := nous if t["nous"] else eux
		var vers := eux if t["nous"] else nous
		if not t["touche"]:
			vers += Vector2(0, -22)
		var u: float = 1.0 - t["t"] / 0.35
		_combat_2d.draw_line(de.lerp(vers, maxf(0.0, u - 0.25)), de.lerp(vers, u), UI.AMBRE if t["nous"] else Color(0.3, 1.0, 0.7), 3.0)


func _maj_interception(delta: float) -> void:
	for t: Dictionary in _ligne_tir:
		t["t"] -= delta
	_ligne_tir = _ligne_tir.filter(func(t: Dictionary) -> bool: return t["t"] > 0.0)
	for tir: Dictionary in campagne.tick_interception(delta):
		tir["t"] = 0.35
		_ligne_tir.append(tir)
		audio.jouer("tir_leger" if tir["nous"] else "alien_tir", "Effets", -6.0)
		if tir["touche"]:
			audio.jouer("griffe", "Effets", -10.0)
	var i: Dictionary = campagne.s["interception"]
	if i.is_empty():
		_fermer_interception()
		return
	var a: Dictionary = campagne.appareil(i["appareil"])
	var o: Dictionary = campagne.ovni(i["ovni"])
	var chances: Dictionary = campagne.chances_interception()
	(_combat_2d.get_meta("infos") as Label).text = "%s : coque %d/%d · tir %d %%\n%s : coque %d/%d · tir %d %%\nDistance : %d km" % [
		a["nom"], maxi(0, a["pv"]), int(campagne.def_appareil(a)["pv"]), int(chances["nous"] * 100),
		campagne.nom_ovni(o), maxi(0, o["pv"]), int(campagne.def_ovni(o)["pv"]), int(chances["eux"] * 100), int(i["distance"])]
	for b: Button in (_combat_2d.get_meta("boutons") as Control).get_children():
		if b.has_meta("posture"):
			b.set_pressed_no_signal(b.get_meta("posture") == i["posture"])
	_combat_2d.queue_redraw()


# --- Boucle ----------------------------------------------------------------------

func _process(delta: float) -> void:
	if campagne == null:
		return
	if campagne.s["fin"] != "":
		# Le rapport de mission, s'il est ouvert, passe d'abord.
		if not _fin_signalee and not _boite_evenement and not _fenetre:
			_fin_signalee = true
			partie_finie.emit()
		return
	if _interception:
		_maj_interception(delta)
		return
	_evenement_suivant()
	if _boite_evenement or _fenetre or _vitesse == 0 or _interception:
		return
	_reserve += VITESSES[_vitesse] * minf(delta, 0.1)
	if _reserve < Campagne.PAS:
		return
	var minutes := int(_reserve / Campagne.PAS) * Campagne.PAS
	_reserve -= minutes
	var avant: int = campagne.s["t"]
	traiter(campagne.avancer(minutes))
	_horloge += delta
	if avant / 60 != campagne.s["t"] / 60:
		_maj_haut()
	if _horloge > 1.0:
		_horloge = 0.0
		_maj_onglets()
	# Les transports arrivés sans alerte (rechargement) sont proposés de nouveau.


func _unhandled_input(event: InputEvent) -> void:
	if Options.touche(event, "pause"):
		if not _fenetre and not _boite_evenement:
			_regler_vitesse(1 if _vitesse == 0 else 0)
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if _fenetre:
			_fermer()
		else:
			menu_demande.emit()
		get_viewport().set_input_as_handled()


## Après un chargement : propose à nouveau les missions en attente d'une réponse.
func reprendre() -> void:
	for a: Dictionary in campagne.s["appareils"]:
		if a["etat"] == "sur_place" and not campagne.mission(a["cible"]).is_empty():
			_file.append({"t": "arrivee", "pause": true, "texte": "%s est sur place." % a["nom"],
				"appareil": a["id"], "mission": a["cible"]})
	for m: Dictionary in campagne.s["missions"]:
		if m["type"] == "defense":
			_file.push_front({"t": "defense", "pause": true, "texte": "Une base est attaquée !", "id": m["id"]})
	if not campagne.s["interception"].is_empty():
		_file.push_front({"t": "interception", "pause": true, "texte": ""})


func rapport_mission(rapport: Dictionary) -> void:
	var f := UI.fenetre("Rapport de mission", Callable(), 560, 420)
	_boite_evenement = f[0]
	_interface.add_child(_boite_evenement)
	var c: VBoxContainer = f[1]
	c.add_child(UI.texte("Succès" if rapport["succes"] else "Échec", UI.VERT if rapport["succes"] else UI.ROUGE, 1.4))
	if rapport["civils"][1] > 0:
		c.add_child(UI.texte("Civils sauvés : %d sur %d." % rapport["civils"], UI.TEXTE, 1.0, true))
	for paire: Array in [["Morts au combat", "morts", UI.ROUGE], ["Blessés", "blesses", UI.AMBRE], ["Progrès", "progres", UI.VERT]]:
		if not rapport[paire[1]].is_empty():
			c.add_child(UI.texte(paire[0] + " :", paire[2]))
			for ligne: String in rapport[paire[1]]:
				c.add_child(UI.texte("• " + ligne, UI.TEXTE, 0.9, true))
	if not rapport["butin"].is_empty():
		var morceaux: Array = []
		for m: String in rapport["butin"]:
			morceaux.append("%d %s" % [rapport["butin"][m], m])
		c.add_child(UI.texte("Récupéré : " + ", ".join(morceaux), UI.CYAN, 1.0, true))
	if not rapport["captures"].is_empty():
		c.add_child(UI.texte("Prisonniers : " + ", ".join(rapport["captures"]), UI.CYAN, 1.0, true))
	if rapport.get("entrepot_plein", false):
		c.add_child(UI.texte("Entrepôt plein : une partie du butin est perdue.", UI.ROUGE, 0.95, true))
	if rapport.get("confinement_plein", false):
		c.add_child(UI.texte("Confinement plein ou absent : les prisonniers n'ont pas pu être gardés.", UI.ROUGE, 0.95, true))
	UI.bouton("Continuer", _fermer_evenement, c)
