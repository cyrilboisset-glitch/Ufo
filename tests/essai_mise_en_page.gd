## Ouvre chaque écran à la taille d'un téléphone et signale ce qui sort de l'écran, se chevauche
## ou est coupé.
## xvfb-run -a -s "-screen 0 1600x720x24" godot --path . --resolution 1600x720 \
##   -s tests/essai_mise_en_page.gd -- --tactile [--texte=1.4] [--encoche=40] [--photos=/chemin]
## Avec --tactile (densité 2), 1600x720 donne 800x360 unités : le plus petit téléphone.
## À passer aussi avec --texte=1.4 --encoche=40, puis en 1972x888 (téléphone courant) et 2560x1600 (tablette).
extends "res://tests/essai_jeu.gd"

const UI := preload("res://jeu/ui.gd")
const Options := preload("res://jeu/options.gd")
const Campagne := preload("res://regles/campagne.gd")
const Garde := preload("res://scripts/garde.gd")

var _texte := 1.0
var _encoche := 0
var _nb := 0


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--texte="):
			_texte = a.trim_prefix("--texte=").to_float()
		elif a.begins_with("--encoche="):
			_encoche = a.trim_prefix("--encoche=").to_int()
	super()


# --- Contrôle -----------------------------------------------------------------

func _fenetres(noeud: Node, calque: int, liste: Array) -> void:
	if noeud is CanvasLayer:
		calque = noeud.layer
		# Le menu de pause couvre tout le jeu.
		if "en_jeu" in noeud and noeud.en_jeu:
			liste.append([calque, noeud])
	if noeud is Control and noeud.has_meta("fenetre") and noeud.is_visible_in_tree():
		liste.append([calque, noeud])
	for e in noeud.get_children():
		_fenetres(e, calque, liste)


func _sommet() -> Node:
	var liste: Array = []
	_fenetres(root, 0, liste)
	var meilleur: Node = root
	var calque := -100
	for f: Array in liste:
		if f[0] >= calque:
			calque = f[0]
			meilleur = f[1]
	return meilleur


func _elements(noeud: Node, liste: Array) -> void:
	if noeud is Control:
		if not noeud.visible:
			return
		if (noeud is BaseButton or noeud is PanelContainer or noeud is ProgressBar or noeud is LineEdit
				or noeud is Slider or noeud is ScrollContainer or (noeud is Label and noeud.text != "")
				or noeud is TextureRect) and noeud.is_visible_in_tree() and noeud.size.x > 1 and noeud.size.y > 1:
			liste.append(noeud)
	for e in noeud.get_children():
		if not e is SubViewport:
			_elements(e, liste)


func _ancetre(n: Node, types: Callable) -> Node:
	var p := n.get_parent()
	while p:
		if types.call(p):
			return p
		p = p.get_parent()
	return null


func _nom(c: Control) -> String:
	var t := ""
	if c is Button:
		t = c.text if c.text != "" else c.tooltip_text
	elif c is Label:
		t = c.text
	else:
		var labels: Array = c.find_children("*", "Label", true, false)
		if not labels.is_empty():
			t = labels[0].text
	return "%s « %s »" % [c.get_class(), t.replace("\n", " ").left(40)]


func _controler(ecran_: String) -> void:
	await _attendre(8)
	var tout := root.get_visible_rect()
	var sur := Rect2(tout.position + Vector2(_encoche, 0), tout.size - Vector2(_encoche, 0))
	var elements: Array = []
	_elements(_sommet(), elements)
	var defauts: Array = []
	var blocs: Array = []
	for c: Control in elements:
		var r := c.get_global_rect()
		var defilant: Control = _ancetre(c, func(p: Node) -> bool: return p is ScrollContainer)
		if defilant:
			var cadre := defilant.get_global_rect()
			if r.position.x < cadre.position.x - 1 or r.end.x > cadre.end.x + 1:
				defauts.append("dépasse en largeur : %s %s hors de %s" % [_nom(c), r, cadre])
		elif not sur.grow(1.0).encloses(r) and not (c is TextureRect and r.size.x > tout.size.x * 0.9):
			defauts.append("sort de l'écran : %s %s" % [_nom(c), r])
		# Une petite fenêtre qui montre tout son contenu n'a pas de défaut.
		if c is ScrollContainer and r.size.y < 150 and c.get_child(0).get_combined_minimum_size().y > r.size.y + 1:
			defauts.append("zone de défilement trop basse : %d" % int(r.size.y))
		if c is Label and c.clip_text:
			var l: Label = c
			var largeur := l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				l.get_theme_font_size("font_size")).x
			if largeur > l.size.x + 1:
				defauts.append("texte coupé : %s (%d sur %d)" % [_nom(l), int(largeur), int(l.size.x)])
		var porte: Node = _ancetre(c, func(p: Node) -> bool: return p is BaseButton or p is PanelContainer or p is ScrollContainer)
		if c is BaseButton or c is PanelContainer or (c is Label and porte == null):
			if not defilant:
				blocs.append(c)
	for i in blocs.size():
		for j in range(i + 1, blocs.size()):
			var a: Control = blocs[i]
			var b: Control = blocs[j]
			if a.is_ancestor_of(b) or b.is_ancestor_of(a):
				continue
			var croix := a.get_global_rect().intersection(b.get_global_rect())
			if croix.size.x > 2 and croix.size.y > 2:
				defauts.append("chevauchement : %s et %s (%dx%d)" % [_nom(a), _nom(b), int(croix.size.x), int(croix.size.y)])
	_nb += 1
	if ecran_ in ["41_combat", "43_tir"]:
		# Part du champ de bataille laissée libre par les commandes.
		var libres := 0
		var avales := {}
		for i in 40:
			for j in 20:
				var point := tout.size * Vector2((i + 0.5) / 40.0, (j + 0.5) / 20.0)
				if not blocs.any(func(b: Control) -> bool: return b.get_global_rect().has_point(point)):
					libres += 1
					# Un toucher hors des commandes doit arriver jusqu'au terrain.
					var geste := InputEventMouseMotion.new()
					geste.position = point * root.content_scale_factor
					root.push_input(geste)
					var sous := root.gui_get_hovered_control()
					if sous != null and sous.mouse_filter == Control.MOUSE_FILTER_STOP:
						avales[_nom(sous)] = point
		print("%s : %d %% de l'écran reste libre" % [ecran_, libres / 8])
		if not avales.is_empty():
			_echecs += 1
			print("— %s : des touchers n'atteignent pas le terrain : %s" % [ecran_, avales])
	if not defauts.is_empty():
		_echecs += 1
		print("— %s : %d défaut(s)" % [ecran_, defauts.size()])
		for d: String in defauts.slice(0, 6):
			print("    ", d)
	if _dossier != "":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [_dossier, ecran_])


# --- Parcours -----------------------------------------------------------------

func _campagne_chargee() -> RefCounted:
	var c := Campagne.new()
	c.nouvelle("veteran", false, 11)
	c.s["argent"] = 30000
	for i in 5:
		c.recruter("soldats")
	c.s["soldats"][0]["nom"] = "Marie-Christine Vandenberghe"
	c.s["soldats"][0]["stats"]["force"] = 60
	c.s["soldats"][0]["objets"] = ["grenade", "trousse", "fumigene", "fusee", "detecteur", "matraque"]
	c.s["soldats"][1]["blessure_jours"] = 12
	c.s["stock"].merge({"alliages": 60, "cristaux": 30, "coeurs": 4}, true)
	c.s["recherche"]["faites"].append_array(["electro", "composite", "autopsie_arpenteur", "autopsie_ravisseur"])
	c.s["cadavres"]["sondeur"] = 1
	c.fabriquer("electro")
	c.fabriquer("composite")
	c.s["morts"].append({"grade": 1, "nom": "Jean-Baptiste Delacroix", "mission": "Attaque de ville", "date": "12 mars 2041"})
	for p: Vector2 in [Vector2(-23, -46), Vector2(35, 139), Vector2(51, 0), Vector2(30, 31), Vector2(-33, 151)]:
		c.nouvelle_base(p.x, p.y)
	return c


func _derouler() -> void:
	create_timer(900.0, true, false, true).timeout.connect(func() -> void: quit(2))
	UI.encoche_essai = Vector4i(_encoche, 0, 0, 0)
	_jeu = load("res://scenes/jeu.tscn").instantiate()
	_jeu.graine = 7
	root.add_child(_jeu)
	await _attendre(4)
	Options.taille_texte = _texte
	UI.appliquer_theme(_texte)
	print("interface : %s unités, texte %s, encoche %d" % [root.get_visible_rect().size, _texte, _encoche])
	var campagne := _campagne_chargee()
	load("res://regles/sauvegarde.gd").ecrire("manuel1", campagne.etat_a_sauver(), {}, -1)
	_jeu.titre()
	await _controler("01_titre")
	await _presser("Réglages")
	await _controler("02_reglages")
	await _presser("Fermer")
	await _presser("Nouvelle partie")
	await _controler("03_nouvelle_partie")
	await _presser("Fermer")
	await _presser("Charger")
	await _controler("04_charger")
	await _presser("Fermer")
	await _strategie(campagne)
	await _combat(campagne)
	_jeu.titre()
	await _attendre(5)
	Garde.rapport = "Version 0.7.3 · arrêt à l'étape : en combat (ville, ville, mobile_equilibre)\nAppareil : Téléphone d'essai · Android 16\nImage : Mali-G615 · 1.3 · mobile\nMémoire : 11.2 Go · arrêt n° 2\nERROR: une très longue ligne d'erreur du moteur pour vérifier le retour à la ligne dans la fenêtre"
	_jeu._signaler_arret()
	await _controler("60_arret")
	_encoche = 0 # la scène de démonstration a ses propres marges, calculées sur l'appareil
	change_scene_to_file("res://scenes/vitrine.tscn")
	_jeu.queue_free()
	root.content_scale_factor = 1.0
	await _attendre(40)
	await _controler("61_demonstration")
	print("écrans vus : %d, écrans avec défauts : %d" % [_nb, _echecs])
	load("res://scripts/fermeture.gd").fermer(self, 1 if _echecs else 0)


func _strategie(campagne: RefCounted) -> void:
	_jeu._fermer_menu()
	_jeu.campagne = campagne
	_jeu._strategie()
	var e: Node = _jeu.ecran
	var base: Dictionary = campagne.s["bases"][0]
	e.traiter(campagne.prendre_evenements())
	var ville: Dictionary = campagne._creer_mission("ville", Vector2(base["lat"] + 6.0, base["lon"] - 9.0), "porteur")
	await _controler("10_evenement")
	e._fermer_evenement()
	e._file.clear()
	for i in 3:
		e.message("Message %d : la région Europe de l'Ouest réclame de l'aide et menace de couper son versement." % i, UI.AMBRE)
	await _controler("11_globe")
	var ovni: Dictionary = campagne.creer_ovni("reconnaissance", "eclat")
	ovni["lat"] = base["lat"] + 4.0
	ovni["lon"] = base["lon"] + 4.0
	ovni["detecte"] = true
	e._fenetre_missions()
	await _controler("12_alertes")
	e._fenetre_preparation(ville["id"])
	await _controler("13_preparation")
	e._fenetre_soldats()
	await _controler("14_soldats")
	e._fenetre_soldat(campagne.s["soldats"][0]["id"], -1)
	await _attendre(20)
	await _controler("15_fiche")
	e._fenetre_recherche()
	await _controler("16_recherche")
	e._fenetre_fabrication()
	await _controler("17_fabrication")
	e._fenetre_regions()
	await _controler("18_regions")
	e._fenetre_encyclopedie()
	await _attendre(20)
	await _controler("19_encyclopedie")
	e._fermer()
	e._montrer_base()
	await _attendre(20)
	await _controler("20_base")
	e._fenetre_personnel()
	await _controler("21_personnel")
	e._fermer()
	var cases: Dictionary = campagne.s["bases"][0]["cases"]
	for c: Vector2i in cases:
		if cases[c]["type"] != "puits":
			e._sur_case_base(c)
			break
	await _controler("22_salle")
	e._fermer()
	for y in 5:
		for x in 7:
			if e._fenetre == null and not cases.has(Vector2i(x, y)):
				e._sur_case_base(Vector2i(x, y))
	await _controler("23_construire")
	e._fermer()
	e._commencer_placement()
	await _controler("24_placement")
	e._montrer_globe()
	for ev: Dictionary in [{"t": "mois", "pause": true, "texte": "Bilan du mois : les régions versent 2 450 k€. Les salaires coûtent 830 k€ et l'entretien 410 k€. L'Asie du Sud-Est est mécontente et pourrait bientôt pactiser."},
			{"t": "defense", "pause": true, "texte": "La base est attaquée !", "id": -5},
			{"t": "recherche", "pause": true, "texte": "Recherche terminée : autopsie de l'Arpenteur. Ses plaques avant sont épaisses : mieux vaut le prendre de flanc ou de dos."}]:
		if ev["t"] == "defense":
			ev["id"] = campagne._creer_mission("defense", Vector2(base["lat"], base["lon"]), "porteur")["id"]
			campagne.mission(ev["id"])["base"] = base["id"]
		e._file.append(ev)
		await _controler("25_evenement_" + ev["t"])
		e._fermer_evenement()
	for a: Dictionary in campagne.s["appareils"]:
		if campagne.def_appareil(a)["role"] == "intercepteur" and campagne.intercepter(ovni["id"], a["id"]) == "":
			break
	for i in 400:
		if not campagne.s["interception"].is_empty():
			break
		campagne.avancer(10)
	campagne.prendre_evenements()
	if not campagne.s["interception"].is_empty():
		e._ouvrir_interception()
		await _controler("26_interception")
		campagne.rompre()
		e._fermer_interception()
	else:
		print("ÉCHEC : pas d'interception à photographier")
		_echecs += 1
	e._file.clear()
	if e._boite_evenement:
		e._fermer_evenement()
	e.rapport_mission({"succes": true, "civils": [5, 8], "morts": ["Sergent Marie-Christine Vandenberghe", "Recrue Paul Martin"],
		"blesses": ["Caporal Jean Dupont : 12 jours", "Recrue Aïcha Benali : 4 jours"], "progres": ["Jean Dupont est promu sergent", "Aïcha Benali : précision +3", "Paul Durand : sang-froid +2"],
		"butin": {"alliages": 12, "cristaux": 5, "coeurs": 1}, "captures": ["Arpenteur"], "entrepot_plein": true, "confinement_plein": true})
	await _controler("27_rapport")
	e._fermer_evenement()
	_jeu.ouvrir_pause()
	await _controler("28_pause")
	await _presser("Sauvegarder")
	await _controler("29_sauvegardes")
	_jeu._fermer_menu()


func _combat(campagne: RefCounted) -> void:
	var base: Dictionary = campagne.s["bases"][0]
	var m: Dictionary = campagne._creer_mission("ville", Vector2(base["lat"] + 3.0, base["lon"] - 3.0), "porteur")
	m["biome"] = "ville"
	m["guidee"] = true
	var ids: Array = []
	for f: Dictionary in campagne.soldats_disponibles().slice(0, 6):
		ids.append(f["id"])
	_jeu.lancer_mission(m["id"], ids)
	for i in 600:
		await process_frame
		if _jeu.combat != null and "vue" in _jeu.ecran and _jeu.ecran.vue != null and not _jeu.ecran.vue.occupe:
			break
	var c: RefCounted = _jeu.combat
	var e: Node = _jeu.ecran
	var u: Dictionary = c.unites_de(0)[0]
	for s: Dictionary in c.unites_de(0):
		if s["objets"].size() > u["objets"].size():
			u = s
	e._choisir(u)
	c.e["objets_sol"].append({"p": u["p"], "id": "trousse", "charges": 1})
	e._maj()
	await _controler("40_conseil")
	e._conseil.visible = false
	for a: Dictionary in c.unites_de(1):
		c.e["vus"][a["id"]] = true
	e._maj()
	for i in 3:
		e.annoncer("Arpenteur touche Marie-Christine Vandenberghe : 14 points de vie perdus.")
	await _controler("41_combat")
	var zone: Dictionary = c.deplacements(u)
	var but: Vector3i = u["p"]
	for p: Vector3i in zone:
		if Carte.distance(u["p"], p) > Carte.distance(u["p"], but) and c.unite_en(p).is_empty():
			but = p
	e._apercu_deplacement(u, but)
	await _controler("42_deplacement")
	e._annuler()
	var alien: Dictionary = c.unites_de(1)[0]
	e._apercu_tir(u, alien["p"])
	await _controler("43_tir")
	e._annuler()
	c.e["recherche_essai"] = true
	campagne.s["recherche"]["faites"].append("autopsie_" + alien["espece"])
	e._apercu_tir(u, alien["p"])
	await _controler("44_tir_etudie")
	e._annuler()
	e._choisir_objet(0)
	e._apercu_objet(u, 0, but)
	await _controler("45_objet")
	e._annuler()
	e._maj()
	e._demander_evacuation()
	await _controler("46_evacuation")
	e._annuler()
	_jeu.ouvrir_pause()
	await _controler("47_pause_combat")
	_jeu._fermer_menu()
	await _attendre(5)
	c.e["resultat"] = "victoire"
	e._fin()
	await _controler("48_fin_combat")
	_jeu.combat = null
