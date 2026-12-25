## Soldat, civil ou Arrivant : modèle de modeles/ animé par code.
## L'avant est l'axe -Z. Bras et jambes visent des cibles (cinématique à deux os),
## ce qui tient les mains sur l'arme et les pieds au sol.
extends Node3D

const Matieres := preload("res://jeu/matieres.gd")
const Visages := preload("res://jeu/visages.gd")
const ALIEN_SHADER := preload("res://jeu/alien.gdshader")

const AMBRE := Color(1.0, 0.65, 0.28)
## espèce : [lueur, hauteur de l'étiquette, flotte, force de la lueur]
const ESPECES := {
	"sondeur": [Color(0.10, 0.95, 0.72), 2.05, true, 2.4],
	"arpenteur": [Color(0.08, 0.72, 1.0), 2.45, false, 2.6],
	"carapace": [Color(0.32, 0.22, 1.0), 2.25, false, 3.0],
	"echo": [Color(0.58, 0.24, 1.0), 2.85, false, 2.8],
	"ravisseur": [Color(1.0, 0.10, 0.45), 2.2, false, 2.4],
	"essaim": [Color(0.55, 1.0, 0.06), 2.0, true, 3.0],
	"choeur": [Color(0.35, 0.60, 1.0), 2.6, true, 2.4],
	"architecte": [Color(0.72, 0.14, 1.0), 3.3, true, 2.8],
}
## arme : [tenue, longueur jusqu'à la bouche, poignet gauche dans le repère de l'arme]
const ARMES := {
	"fusil": ["fusil", 0.57, Vector3(-0.055, 0.0, -0.255)],
	"pistolet": ["poing", 0.18, Vector3(-0.035, -0.045, 0.035)],
	"precision": ["fusil", 0.86, Vector3(-0.052, -0.005, -0.29)],
	"mitrailleuse": ["fusil", 0.72, Vector3(-0.072, -0.015, -0.30)],
	"roquettes": ["tube", 0.52, Vector3(-0.07, -0.035, -0.25)],
	"electro": ["fusil", 0.55, Vector3(-0.055, 0.0, -0.25)],
	"resonance": ["fusil", 0.73, Vector3(-0.058, 0.0, -0.26)],
}
const COTES := ["D", "G"]
const LISERE := 0.22

static var _matieres := {}

var camp := 0
var espece := ""
var etat := "repos"
var accroupi := false
var hauteur_tete := 2.05
var arme := ""
var _armure := ""
var bouche := Node3D.new() # d'où partent les tirs

var _corps := Node3D.new()
var _modele: Node3D
var _sq: Skeleton3D
var _repos: Array[Transform3D] = [] # repos global de chaque os
var _local: Array[Transform3D] = []
var _ordre: Array[int] = []
var _parents: Array[int] = []
var _roles: Array = [] # [rôle, côté ou rang]
var _bras_ballants := {} # côté -> [poignet, orientation de la main] bras le long du corps
var _poles := {} # côté -> direction du coude au repos
var _arme_noeud: Node3D
var _peaux: Array[ShaderMaterial] = []
var _halo: OmniLight3D
var _flotte := false
var _nuee: Array = []
var _temps := 0.0
var _recul := 0.0
var _choc := 0.0
var _sens_chute := 1.0 # 1 : sur le dos ; -1 : face contre terre
var _vitesse_chute := 0.0
var _fin_geste := 0.0
var _duree_geste := 1.0

# Pose courante, lissée d'image en image.
var _h := 0.0
var _avance := 0.0
var _penche := 0.0
var _tourne := 0.0
var _tete := Vector3.ZERO
var _pieds := {"D": Vector3.ZERO, "G": Vector3.ZERO}
var _mains := {"D": Vector3.ZERO, "G": Vector3.ZERO}
var _poignets := {"D": Basis.IDENTITY, "G": Basis.IDENTITY}
var _tenue := Transform3D.IDENTITY # arme, dans le repère de la poitrine au repos
var _prise := 0.0 # 0 : bras libres ; 1 : mains sur l'arme


func _init() -> void:
	add_child(_corps)


# --- Construction ---------------------------------------------------------------

## Les couleurs habillent les civils ; les soldats ont celles de leur armure.
func creer_humain(haut: Color, bas: Color, _visiere: Color, civil: bool, armure: String,
		graine: int) -> void:
	if civil:
		camp = 2
	var visage := Visages.choisir(graine)
	_armure = "civil" if civil else (armure if armure != "" else "treillis")
	# Trois tenues civiles : blouson, manteau, chantier.
	_charger((["civil_", "civil2_", "civil3_"][absi(graine / 7) % 3] if civil else "soldat_" + _armure + "_") + visage["sexe"])
	_poser_tete(visage)
	for m: MeshInstance3D in _maillages():
		for s in m.mesh.get_surface_count():
			var nom := (m.mesh as ArrayMesh).surface_get_name(s)
			var matiere: Material
			match nom:
				"lumiere":
					matiere = _lueur(AMBRE, 2.2)
				"oeil":
					matiere = Matieres.oeil(visage["yeux"])
				"cils":
					matiere = Matieres.cheveux("cils", (visage["cheveux"] as Color).lerp(Color(0.03, 0.02, 0.02), 0.7))
				"meches", "ras", "boucles":
					var c: Color = visage["cheveux"]
					# La barbe et les sourcils tirent un peu sur le roux et le sombre.
					matiere = Matieres.cheveux(nom, c.lerp(Color(0.16, 0.07, 0.03), 0.25) if m.name in [&"barbe", &"sourcils"] else c)
				_:
					if nom.begins_with("m_tete_"):
						matiere = Matieres.peau(visage["tete"], visage["teint"], visage["cheveux"],
								2.5 if String(visage["barbe"]).begins_with("barbe") else visage["rase"],
								0.08 if visage["coupe"] == "couronne" else 1.0) # crâne dégarni
					else:
						var teinte := Color.WHITE
						match String(m.get_meta("role", m.name)):
							"peau": # mains des civils
								teinte = visage["teint"]
							"haut":
								teinte = haut.lightened(0.15)
							"bas":
								teinte = bas.lightened(0.1)
						matiere = Matieres.atlas(nom, teinte, LISERE)
			m.set_surface_override_material(s, matiere)
	coiffer(civil)
	if not civil:
		equiper("fusil")
	_initialiser()


## La tête est un modèle à part, monté sur le même squelette ; les cheveux et la barbe suivent son os.
func _poser_tete(visage: Dictionary) -> void:
	var tete: Node3D = load("res://modeles/tete_%s.scn" % visage["tete"]).instantiate()
	for m: MeshInstance3D in tete.find_children("*", "MeshInstance3D", true, false):
		m.get_parent().remove_child(m)
		m.owner = null
		# Le corps a parfois déjà une pièce « peau » (mains) : Godot renommerait celle-ci.
		m.set_meta("role", "visage" if m.name == &"peau" else String(m.name))
		_sq.add_child(m)
		m.skeleton = NodePath("..")
	tete.free()
	var os_ := _sq.find_bone("tete")
	var porteur := BoneAttachment3D.new()
	porteur.bone_name = "tete"
	_sq.add_child(porteur)
	for piece: Array in [["cheveux", visage["coupe"]], ["barbe", visage["barbe"]]]:
		if piece[1] == "":
			continue
		var modele: Node3D = load("res://modeles/cheveux_%s_%s.scn" % [visage["tete"], piece[1]]).instantiate()
		var m: MeshInstance3D = modele.find_children("*", "MeshInstance3D", true, false)[0]
		m.get_parent().remove_child(m)
		m.owner = null
		m.name = piece[0]
		m.set_meta("role", piece[0])
		m.transform = _sq.get_bone_global_rest(os_).affine_inverse()
		porteur.add_child(m)
		modele.free()


## Casque ou chevelure. Sous un casque fermé, la tête n'est pas dessinée.
func coiffer(nue: bool) -> void:
	var ferme := not nue and _armure != "treillis"
	_montrer("casque", not nue)
	_montrer("lueur_casque", not nue)
	for piece: String in ["visage", "yeux", "cils", "sourcils", "barbe"]:
		_montrer(piece, not ferme)
	_montrer("cheveux", nue)


## Tête nue : pour le personnel de la base et les portraits.
func retirer_casque() -> void:
	coiffer(true)


## Soldat hors service : sans arme ni casque, les bras le long du corps.
func au_repos() -> void:
	if bouche.get_parent() != null:
		bouche.get_parent().remove_child(bouche)
	if _arme_noeud != null:
		_arme_noeud.queue_free()
		_arme_noeud = null
	add_child(bouche)
	arme = ""
	camp = 2
	retirer_casque()
	_montrer("sac", false)
	_montrer("lueur_sac", false)
	_initialiser()


func equiper(nom: String) -> void:
	if camp != 0 or _sq == null or nom == arme:
		return
	arme = nom if ARMES.has(nom) else "fusil"
	if bouche.get_parent() != null:
		bouche.get_parent().remove_child(bouche)
	if _arme_noeud != null:
		_arme_noeud.queue_free()
	_arme_noeud = load("res://modeles/%s.scn" % arme).instantiate()
	_sq.add_child(_arme_noeud)
	var couleurs := {
		"arme": _mat(Color(0.125, 0.135, 0.155), 0.45, 0.55, 0.35, "armure", 0.3),
		"arme2": _mat(Color(0.27, 0.30, 0.34), 0.5, 0.4, 0.35, "armure", 0.25),
		"poignee": _mat(Color(0.085, 0.083, 0.08), 0.8, 0.0, 0.25),
		"laiton": _mat(Color(0.8, 0.6, 0.22), 0.3, 0.9, 0.2),
		"peinture": _mat(Color(0.2, 0.26, 0.17), 0.55, 0.3, 0.3),
		"alliage": _mat(Color(0.55, 0.5, 0.68), 0.22, 0.9, 0.5),
		"trou": _mat(Color(0.01, 0.01, 0.012), 0.9, 0.0, 0.0),
		"lentille": _mat(Color(0.05, 0.25, 0.35), 0.02, 0.9, 0.5),
		"viseur": _lueur(Color(1.0, 0.25, 0.15), 3.0),
		"bobine": _mat(Color(0.55, 0.35, 0.18), 0.3, 0.9, 0.3),
		"energie": _lueur(Color(0.25, 0.9, 1.0), 2.6),
		"cristal_arme": _lueur(Color(0.75, 0.35, 1.0), 3.0),
	}
	for m: MeshInstance3D in _arme_noeud.find_children("*", "MeshInstance3D", true, false):
		for s in m.mesh.get_surface_count():
			m.set_surface_override_material(s, couleurs.get((m.mesh as ArrayMesh).surface_get_name(s), couleurs["arme"]))
	_arme_noeud.add_child(bouche)
	bouche.position = Vector3(0, 0.058, -ARMES[arme][1])
	_initialiser()


func creer_alien(nom: String) -> void:
	camp = 1
	espece = nom
	var fiche: Array = ESPECES[nom]
	hauteur_tete = fiche[1]
	_flotte = fiche[2]
	if nom == "essaim":
		_creer_essaim(_chair("m_insecte", fiche[0], 3.0))
	else:
		_charger(nom)
		var chair := _chair("m_" + nom, fiche[0], fiche[3])
		for m: MeshInstance3D in _maillages():
			for s in m.mesh.get_surface_count():
				m.set_surface_override_material(s, chair)
			m.layers = 2
		if nom in ["arpenteur", "echo", "architecte"]:
			_sq.add_child(bouche)
	if bouche.get_parent() == null:
		add_child(bouche)
		bouche.position = Vector3(0, 1.45, -0.45)
	_halo = OmniLight3D.new()
	_halo.light_color = fiche[0]
	_halo.light_energy = 0.25
	_halo.omni_range = 3.2
	_halo.light_volumetric_fog_energy = 0.15
	_halo.light_cull_mask = 0xFFFFF & ~2 # éclaire ce qui l'entoure, sans teinter sa propre peau
	_halo.position = Vector3(0, 1.4, -0.3)
	add_child(_halo)
	_initialiser()


func _creer_essaim(chair: ShaderMaterial) -> void:
	var modele: Node3D = load("res://modeles/insecte.scn").instantiate()
	var sources := modele.find_children("*", "MeshInstance3D", true, false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 56:
		var porteur := Node3D.new()
		_corps.add_child(porteur)
		for source: MeshInstance3D in sources:
			var m := MeshInstance3D.new()
			m.mesh = source.mesh
			for s in m.mesh.get_surface_count():
				m.set_surface_override_material(s, chair)
			porteur.add_child(m)
		porteur.scale = Vector3.ONE * rng.randf_range(0.5, 1.0)
		var p := Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(0.35, 1.8), rng.randf_range(-0.6, 0.6))
		_nuee.append([porteur, p, rng.randf_range(2.0, 6.0), rng.randf() * TAU])
	modele.free()


func _charger(nom: String) -> void:
	_modele = load("res://modeles/%s.scn" % nom).instantiate()
	_corps.add_child(_modele)
	_sq = _modele.get_node_or_null("Squelette")
	if _sq == null:
		return
	var n := _sq.get_bone_count()
	_repos.resize(n)
	_local.resize(n)
	_parents.resize(n)
	_roles.resize(n)
	for i in n:
		_repos[i] = _sq.get_bone_global_rest(i)
		_local[i] = _sq.get_bone_rest(i)
		_parents[i] = _sq.get_bone_parent(i)
		var os_ := _sq.get_bone_name(i)
		var role := [os_, ""]
		for base: String in ["bras", "avant", "main", "cuisse", "tibia", "pied"]:
			if os_.begins_with(base) and os_.length() == base.length() + 1:
				role = [base, os_.right(1)]
		if os_.begins_with("t") and os_.contains("_"):
			role = ["tentacule", os_.trim_prefix("t")]
		elif os_.length() == 4 and os_.begins_with("cou"):
			role = ["col", os_.right(1)]
		elif os_.length() == 5 and os_.begins_with("tete"):
			role = ["visage", os_.right(1)]
		_roles[i] = role
	_mesurer_bras()
	# Les parents d'abord.
	_ordre.clear()
	while _ordre.size() < n:
		for i in n:
			if not _ordre.has(i) and (_parents[i] < 0 or _ordre.has(_parents[i])):
				_ordre.append(i)


## Les modèles sont dessinés bras écartés : on calcule la pose bras le long du corps,
## doigts vers le bas et pouce devant, qui sert de référence aux gestes.
func _mesurer_bras() -> void:
	for k: String in COTES:
		var i := _sq.find_bone("bras" + k)
		if i < 0:
			continue
		var s := 1.0 if k == "D" else -1.0
		var epaule := _repos[i].origin
		var coude := _repos[_sq.find_bone("avant" + k)].origin
		var main := _repos[_sq.find_bone("main" + k)]
		var axe := (main.origin - epaule).normalized()
		if axe.dot(Vector3.DOWN) > 0.93:
			_bras_ballants[k] = [main.origin, main.basis]
			_poles[k] = Vector3(0, 0, 1)
			continue
		var ecart := coude - epaule
		ecart -= axe * ecart.dot(axe)
		_poles[k] = ecart.normalized()
		var longueur := epaule.distance_to(coude) + coude.distance_to(main.origin)
		var doigts := main.basis.y.normalized()
		var pouce := Vector3(-0.38 * s, 0.43, -0.82)
		pouce = (pouce - doigts * pouce.dot(doigts)).normalized()
		var depart := Basis(doigts.cross(pouce), doigts, pouce)
		var arrivee := Basis(Vector3.DOWN.cross(Vector3.FORWARD), Vector3.DOWN, Vector3.FORWARD)
		_bras_ballants[k] = [epaule + Vector3(0.075 * s, -longueur * 0.965, -0.03), arrivee * depart.inverse() * main.basis]


func _maillages() -> Array:
	return _modele.find_children("*", "MeshInstance3D", true, false)


func _montrer(nom: String, visible_: bool) -> void:
	for m: MeshInstance3D in _maillages():
		if String(m.get_meta("role", m.name)) == nom:
			m.visible = visible_


static func _mat(couleur: Color, rugosite: float, metal: float, lisere: float, motif := "",
		periode := 1.0) -> StandardMaterial3D:
	var cle := "%s %f %f %f %s %f" % [couleur.to_html(), rugosite, metal, lisere, motif, periode]
	if not _matieres.has(cle):
		var m := StandardMaterial3D.new()
		m.albedo_color = couleur
		m.roughness = rugosite
		m.metallic = metal
		m.vertex_color_use_as_albedo = true
		if motif != "":
			# Les modèles portent des UV en mètres.
			m.albedo_texture = Matieres.texture(motif + "_a")
			m.normal_enabled = true
			m.normal_texture = Matieres.texture(motif + "_n")
			m.normal_scale = 0.8
			m.uv1_scale = Vector3.ONE / periode
		if lisere > 0.0:
			# Un liseré détache la silhouette du décor sombre.
			m.rim_enabled = true
			m.rim = lisere
			m.rim_tint = 0.3
		_matieres[cle] = m
	return _matieres[cle]


static func _lueur(couleur: Color, energie: float) -> StandardMaterial3D:
	var cle := "lueur %s %f" % [couleur.to_html(), energie]
	if not _matieres.has(cle):
		var m := StandardMaterial3D.new()
		m.albedo_color = couleur.darkened(0.3)
		m.emission_enabled = true
		m.emission = couleur
		m.emission_energy_multiplier = energie
		_matieres[cle] = m
	return _matieres[cle]


## Peau d'Arrivant, propre à chaque individu pour pouvoir le dissoudre seul.
func _chair(nom: String, lueur: Color, eclat: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = ALIEN_SHADER
	m.set_shader_parameter("couleurs", Matieres.texture(nom + "_a"))
	m.set_shader_parameter("relief", Matieres.texture(nom + "_n"))
	m.set_shader_parameter("surface", Matieres.texture(nom + "_o"))
	m.set_shader_parameter("lueur", lueur)
	m.set_shader_parameter("eclat", eclat)
	m.set_shader_parameter("bruit", Matieres.texture("bruit"))
	m.set_shader_parameter("pores", Matieres.texture("grain_peau"))
	_peaux.append(m)
	return m


# --- Gestes ------------------------------------------------------------------------

## Joue un geste passager (tir, recharge, soin, lancer) puis revient au repos.
func geste(nom: String, duree: float) -> void:
	etat = nom
	_fin_geste = duree
	_duree_geste = maxf(duree, 0.05)
	if nom == "tir":
		_recul = 1.0


func toucher() -> void:
	_choc = 1.0


## `depuis` : direction d'où vient le coup ; le corps est projeté à l'opposé.
func mourir(dissoudre: bool, depuis := Vector3.ZERO, elan := 0.45) -> void:
	etat = "mort"
	if depuis.length_squared() > 0.01 and espece != "essaim":
		var plat := Vector3(depuis.x, 0, depuis.z).normalized()
		var devant := plat.dot(-global_transform.basis.z) >= -0.2
		_sens_chute = 1.0 if devant else -1.0
		var cap := atan2(-plat.x, -plat.z) + (0.0 if devant else PI)
		var pousse := create_tween().set_parallel()
		pousse.tween_property(self, "rotation:y", rotation.y + wrapf(cap - rotation.y, -PI, PI), 0.22)
		pousse.tween_property(self, "position", position - plat * elan, 0.42).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	if dissoudre and not _peaux.is_empty():
		var t := create_tween()
		t.tween_method(func(v: float) -> void:
			for m in _peaux:
				m.set_shader_parameter("dissolution", v), 0.0, 1.0, 2.2).set_delay(0.85)
		if _halo:
			t.parallel().tween_property(_halo, "light_energy", 0.0, 2.6)
		t.tween_callback(hide)


## Avancement du geste en cours, de 0 à 1.
func _part_geste() -> float:
	return clampf(1.0 - _fin_geste / _duree_geste, 0.0, 1.0)


## Prend tout de suite la pose voulue, sans transition.
func _initialiser() -> void:
	if _sq == null:
		return
	_prise = 1.0 if camp == 0 else 0.0
	var c := _cibles()
	_h = c["h"]
	_avance = c["avance"]
	_penche = c["penche"]
	_tourne = c["tourne"]
	_tete = c["tete"]
	_prise = c["prise"]
	_pieds = c["pieds"]
	_mains = c["mains"]
	_poignets = c["poignets"]
	_tenue = c["tenue"]
	_resoudre()


# --- Pose voulue ---------------------------------------------------------------

func _os(nom: String) -> Vector3:
	var i := _sq.find_bone(nom)
	return _repos[i].origin if i >= 0 else Vector3.ZERO


## Valeurs visées pour la pose en cours.
func _cibles() -> Dictionary:
	var c := {"h": 0.0, "avance": 0.0, "penche": -0.04, "tourne": 0.0, "tete": Vector3.ZERO,
		"pieds": {}, "mains": {}, "poignets": {}, "tenue": Transform3D.IDENTITY, "prise": 0.0}
	var marche := etat in ["marche", "course"]
	var a_terre := etat in ["mort", "a_terre"]
	var bas := accroupi and not a_terre and not _flotte
	var allure := 11.0 if etat == "course" else 8.4
	var phase := _temps * allure
	var humain := camp != 1
	var grand := 1.0 if humain else clampf(_os("cuisseD").y / 0.95, 0.85, 1.25)
	for k: String in COTES:
		var s := 1.0 if k == "D" else -1.0
		var cheville := _os("pied" + k)
		if humain:
			cheville.x *= 0.62 # les modèles ont les jambes écartées
		var p := cheville + Vector3(0.012 * s, 0, 0.05 if s > 0 else -0.07)
		if bas:
			p = cheville + (Vector3(0.05, 0.05, 0.34) if s > 0 else Vector3(-0.03, 0, -0.27))
		if marche and not a_terre:
			var ph := phase + (0.0 if s > 0 else PI)
			var pas := (0.40 if etat == "course" else 0.29) * grand * (0.7 if bas else 1.0)
			p = cheville + Vector3(0, maxf(0.0, cos(ph)) * (0.20 if etat == "course" else 0.12) * grand, -sin(ph) * pas)
		c["pieds"][k] = p
		var repos_main: Vector3 = _bras_ballants[k][0] if _bras_ballants.has(k) else _os("main" + k)
		var m := repos_main + Vector3(0.01 * s, 0.01 + sin(_temps * 1.6 + s) * 0.008, -0.02 if humain else -0.08)
		if marche:
			m += Vector3(0, 0.05, -sin(phase + (PI if s > 0 else 0.0)) * (0.24 if etat == "course" else 0.16) * grand)
		c["mains"][k] = m
		c["poignets"][k] = Basis.IDENTITY
	if bas:
		c["h"] = -0.36 * grand
		c["penche"] = -0.26
	if marche:
		c["h"] += -0.045 + absf(cos(phase)) * 0.04
		c["penche"] -= 0.17 if etat == "course" else 0.06
		c["tourne"] = sin(phase) * 0.09
	elif not a_terre:
		c["h"] += sin(_temps * 1.9) * 0.006
		c["tete"] = Vector3(0, sin(_temps * 0.43) * sin(_temps * 0.17) * 0.55, 0)
	if _flotte:
		c["h"] = sin(_temps * 2.2) * 0.085
		c["penche"] = sin(_temps * 1.1) * 0.03 - (0.12 if marche else 0.0)
	if camp == 0:
		_cibles_armes(c, marche, bas, phase)
	elif camp == 1:
		_cibles_arrivant(c)
	if etat == "soin":
		c["h"] = -0.47
		c["penche"] = -0.35
		c["pieds"]["D"] = _os("piedD") * Vector3(0.65, 1, 1) + Vector3(0.05, 0.09, 0.42)
		c["pieds"]["G"] = _os("piedG") * Vector3(0.65, 1, 1) + Vector3(-0.02, 0, -0.22)
		for k: String in COTES:
			var s := 1.0 if k == "D" else -1.0
			c["mains"][k] = Vector3(0.11 * s, 0.55 + sin(_temps * 9.0 + s) * 0.03, -0.46)
			c["poignets"][k] = Basis(Vector3.RIGHT, 1.3)
		c["tete"] = Vector3(-0.45, 0, 0)
		c["prise"] = 0.0
	if a_terre:
		c["h"] = 0.0
		c["penche"] = 0.12
		c["tete"] = Vector3(0.1, 0.55, 0)
		c["prise"] = 0.0
		c["pieds"]["D"] = _os("piedD") * Vector3(0.65, 1, 1) + Vector3(0.14, 0.04, -0.08)
		c["pieds"]["G"] = _os("piedG") * Vector3(0.65, 1, 1) + Vector3(-0.08, 0.02, -0.30)
		c["mains"]["D"] = _os("brasD") + Vector3(0.46, -0.22, 0.04)
		c["mains"]["G"] = _os("brasG") + Vector3(-0.42, 0.16, 0.02)
	return c


func _cibles_armes(c: Dictionary, marche: bool, bas: bool, phase: float) -> void:
	var fiche: Array = ARMES.get(arme, ARMES["fusil"])
	var tenue: String = fiche[0]
	var o := Vector3(0.085, 1.19, -0.225)
	var angles := Vector3(-0.5, 0.72, 0)
	c["prise"] = 1.0
	var carrure := _os("brasD").y - 1.457
	if tenue == "poing":
		o = Vector3(0.20, 1.14, -0.20)
		angles = Vector3(-0.75, 0.25, 0)
	elif tenue == "tube":
		o = Vector3(0.175, 1.50, -0.05)
		angles = Vector3(0.05, 0.04, 0)
	if marche and etat == "course":
		o += Vector3(-0.02, 0.05 + sin(phase * 2.0) * 0.012, 0.03)
		if tenue == "fusil":
			angles += Vector3(0.25, 0.25, 0)
	if etat == "tir":
		var visee := {"fusil": Vector3(0.10, 1.415, -0.27), "poing": Vector3(0.05, 1.45, -0.50), "tube": Vector3(0.175, 1.515, -0.08)}
		o = visee[tenue]
		o.z += _recul * 0.07
		o.y += _recul * 0.012
		angles = Vector3(_recul * 0.09, 0, 0)
		c["tete"] = Vector3(-0.12, -0.10, -0.14 if tenue == "fusil" else 0.0)
		c["tourne"] = -0.10
		c["penche"] = -0.10 if not bas else -0.24
	elif etat == "recharge":
		o = Vector3(0.05, 1.25, -0.30)
		angles = Vector3(0.28, 0.75, -0.55)
		c["tete"] = Vector3(-0.35, 0.1, 0)
	o.y += carrure
	var b := Basis.from_euler(angles)
	c["tenue"] = Transform3D(b, o)
	c["poignets"]["D"] = b * Basis(Vector3.RIGHT, 1.35)
	if tenue == "poing":
		c["poignets"]["G"] = b * Basis(Vector3.RIGHT, 1.25) * Basis(Vector3.UP, -0.5)
	else:
		c["poignets"]["G"] = b * Basis(Vector3.UP, 0.25) * Basis(Vector3.BACK, PI / 2.0)
	if etat == "lancer":
		# Le bras droit part en arrière puis lance.
		var t := _part_geste()
		var haut := _os("brasD") + Vector3(0.12, 0.16, 0.22)
		var devant := _os("brasD") + Vector3(-0.02, 0.05, -0.55)
		c["mains"]["D"] = haut.lerp(devant, smoothstep(0.35, 0.65, t))
		c["mains"]["G"] = _os("brasG") + Vector3(0.05, -0.2, -0.35)
		c["poignets"]["D"] = Basis(Vector3.RIGHT, -0.4)
		c["poignets"]["G"] = Basis.IDENTITY
		c["tourne"] = lerpf(-0.6, 0.5, smoothstep(0.3, 0.7, t))
		c["prise"] = 0.0


func _cibles_arrivant(c: Dictionary) -> void:
	var t := _part_geste()
	if espece in ["arpenteur", "echo"]:
		# Le bras droit, armé, reste levé à moitié.
		var e := _os("brasD")
		c["mains"]["D"] = e + Vector3(-0.02, -0.55, -0.34) + Vector3(0, sin(_temps * 1.7) * 0.015, 0)
		if etat == "tir":
			c["mains"]["D"] = e + Vector3(-0.10, -0.05 + _recul * 0.04, -0.68 + _recul * 0.14)
			c["mains"]["G"] = _os("brasG") + Vector3(0.2, -0.35, -0.3)
			c["tourne"] = -0.2
	elif espece in ["ravisseur", "carapace"]:
		if etat == "tir":
			var leve := Vector3(0.0, 0.75, -0.15)
			var frappe := Vector3(0.0, -0.15, -0.75)
			for k: String in COTES:
				var s := 1.0 if k == "D" else -1.0
				c["mains"][k] = _os("bras" + k) + leve.lerp(frappe, smoothstep(0.3, 0.6, t)) + Vector3(0.12 * s, 0, 0)
			c["avance"] = -sin(PI * t) * 0.35
			c["penche"] = lerpf(0.25, -0.5, smoothstep(0.3, 0.6, t))
	elif espece == "architecte":
		for k: String in COTES:
			var s := 1.0 if k == "D" else -1.0
			var e := _os("bras" + k)
			c["mains"][k] = e + Vector3(0.26 * s, -0.82 + sin(_temps * 1.4 + s) * 0.07, -0.30)
			if etat == "tir":
				c["mains"][k] = e + Vector3(0.20 * s, 0.10, -0.92) # bras tendus, sans croiser les griffes
	if etat == "saisie":
		for k: String in COTES:
			var s := 1.0 if k == "D" else -1.0
			c["mains"][k] = _os("bras" + k) + Vector3(-0.2 * s, -0.25, -0.65)
		c["penche"] = -0.3


# --- Résolution du squelette ------------------------------------------------------

static func _repere(direction: Vector3, pole: Vector3) -> Basis:
	var y := direction.normalized()
	var x := y.cross(pole)
	if x.length_squared() < 0.0001:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	return Basis(x, y, x.cross(y))


## Cinématique à deux os : renvoie [orientation haute, orientation basse].
func _deux_os(haut: int, epaule: Vector3, cible: Vector3, pole: Vector3, pole_repos: Vector3,
		bas: int, bout: int) -> Array:
	var r0 := _repos[haut].origin
	var r1 := _repos[bas].origin
	var r2 := _repos[bout].origin
	var a := r0.distance_to(r1)
	var b := r1.distance_to(r2)
	var v := cible - epaule
	var d := clampf(v.length(), absf(a - b) + 0.002, a + b - 0.002)
	var u := v.normalized()
	var n := (pole - u * pole.dot(u)).normalized()
	var cos_a := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
	var coude := epaule + (u * cos_a + n * sqrt(1.0 - cos_a * cos_a)) * a
	var fin := epaule + u * d
	var o_haut := _repere(coude - epaule, n) * _repere(r1 - r0, pole_repos).inverse() * _repos[haut].basis
	var o_bas := _repere(fin - coude, n) * _repere(r2 - r1, pole_repos).inverse() * _repos[bas].basis
	return [o_haut, o_bas]


func _resoudre() -> void:
	var poses: Array[Transform3D] = []
	poses.resize(_repos.size())
	var membres := {} # "brasD" -> résultat de la cinématique
	var arme_t := Transform3D.IDENTITY
	var poitrine := _sq.find_bone("poitrine")
	var fiche: Array = ARMES.get(arme, ARMES["fusil"])
	for i: int in _ordre:
		var p := _parents[i]
		var mere := poses[p] if p >= 0 else Transform3D.IDENTITY
		var t := mere * _local[i]
		var role: String = _roles[i][0]
		var cote: String = _roles[i][1]
		match role:
			"bassin":
				t = _repos[i]
				t.origin += Vector3(0, _h, _avance)
				t.basis = Basis.from_euler(Vector3(_penche * 0.35, _tourne * 0.3, 0)) * t.basis
			"colonne":
				t.basis = Basis.from_euler(Vector3(_penche * 0.35, _tourne * 0.35, 0)) * t.basis
			"poitrine":
				var souffle := sin(_temps * 1.9) * 0.008
				t.basis = Basis.from_euler(Vector3(_penche * 0.3 + souffle + _choc * 0.4, _tourne * 0.35,
					sin(_temps * 42.0) * _choc * 0.08)) * t.basis
			"tete":
				t.basis = Basis.from_euler(Vector3(_tete.x - _penche * 0.6, _tete.y, _tete.z)) * t.basis
			"bras":
				var avant := _sq.find_bone("avant" + cote)
				var main := _sq.find_bone("main" + cote)
				var s := 1.0 if cote == "D" else -1.0
				var cible: Vector3 = _mains[cote]
				if camp == 0 and _prise > 0.001:
					var prise: Vector3 = Vector3(0, -0.008, 0.072) if cote == "D" else fiche[2]
					# Au pistolet, la main gauche ne monte que pour viser.
					var poids := _prise
					if cote == "G" and fiche[0] == "poing" and etat != "tir":
						poids = 0.0
					cible = cible.lerp(arme_t * prise, poids)
				membres["bras" + cote] = _deux_os(i, t.origin, cible, Vector3(0.75 * s, -0.55, 0.45), _poles.get(cote, Vector3(0, 0, 1)),
					avant, main)
				t.basis = membres["bras" + cote][0]
			"avant":
				t.basis = membres["bras" + cote][1]
			"main":
				var voulu: Basis = _poignets[cote]
				var main_repos: Basis = _bras_ballants[cote][1] if _bras_ballants.has(cote) else _repos[i].basis
				if camp == 0 and _prise > 0.001:
					t.basis = t.basis.orthonormalized().slerp((voulu * main_repos).orthonormalized(), _prise)
				elif not voulu.is_equal_approx(Basis.IDENTITY):
					t.basis = voulu * main_repos
			"cuisse":
				var tibia := _sq.find_bone("tibia" + cote)
				var pied := _sq.find_bone("pied" + cote)
				var s := 1.0 if cote == "D" else -1.0
				membres["cuisse" + cote] = _deux_os(i, t.origin, _pieds[cote], Vector3(0.14 * s, 0, -1),
					Vector3(0, 0, -1), tibia, pied)
				t.basis = membres["cuisse" + cote][0]
			"tibia":
				t.basis = membres["cuisse" + cote][1]
			"pied":
				t.basis = _repos[i].basis
				var leve: float = (_pieds[cote] as Vector3).y - _repos[i].origin.y
				if leve > 0.01:
					t.basis = Basis(Vector3.RIGHT, -minf(leve * 2.6, 0.7)) * t.basis
			"tentacule":
				var n: PackedStringArray = cote.split("_")
				var a := float(n[0])
				var k := float(n[1])
				var ampleur := 0.07 + k * 0.045
				var recul := 0.20 if etat in ["marche", "course"] else 0.0
				t.basis = Basis.from_euler(Vector3(sin(_temps * 2.6 + a * 1.7 - k * 0.9) * ampleur + recul, 0,
					cos(_temps * 2.1 + a * 2.3 - k * 0.8) * ampleur)) * t.basis
			"col":
				var a := float(cote)
				t.basis = Basis.from_euler(Vector3(sin(_temps * 1.3 + a * 2.1) * 0.09, 0,
					sin(_temps * 0.9 + a * 3.0) * 0.08)) * t.basis
			"visage":
				var a := float(cote)
				t.basis = Basis.from_euler(Vector3(sin(_temps * 1.7 + a) * 0.06, sin(_temps * 0.8 + a * 2.0) * 0.3, 0)) * t.basis
		poses[i] = t
		var local := mere.affine_inverse() * t
		_sq.set_bone_pose_rotation(i, local.basis.get_rotation_quaternion())
		if role == "bassin":
			_sq.set_bone_pose_position(i, local.origin)
		if i == poitrine:
			arme_t = t * _repos[i].affine_inverse() * _tenue
	if _arme_noeud != null:
		if etat in ["soin", "lancer"]:
			# Arme à la bretelle.
			var dos := Transform3D(Basis.from_euler(Vector3(1.25, 0, 0.5)), Vector3(0.05, 1.2, 0.3))
			_arme_noeud.transform = poses[poitrine] * _repos[poitrine].affine_inverse() * dos
		elif etat in ["mort", "a_terre"]:
			_arme_noeud.transform = Transform3D(Basis.from_euler(Vector3(1.45, 0, 1.0)), Vector3(0.55, 0.75, 0.1))
		else:
			_arme_noeud.transform = arme_t
	if camp == 1 and bouche.get_parent() == _sq:
		if espece == "arpenteur":
			var coude := poses[_sq.find_bone("avantD")].origin
			var poignet := poses[_sq.find_bone("mainD")].origin
			bouche.position = poignet + (poignet - coude).normalized() * 0.24
		elif espece == "echo":
			bouche.position = poses[_sq.find_bone("tete")].origin + Vector3(0, 0.1, -0.25)
		else:
			bouche.position = poses[poitrine].origin + Vector3(0, 0.3, -0.7)


func _process(delta: float) -> void:
	if not visible:
		return
	_temps += delta
	_recul = move_toward(_recul, 0.0, delta * 6.0)
	_choc = move_toward(_choc, 0.0, delta * 3.5)
	if _fin_geste > 0.0:
		_fin_geste -= delta
		if _fin_geste <= 0.0 and etat in ["tir", "recharge", "soin", "saisie", "lancer"]:
			etat = "repos"

	for i: Array in _nuee:
		var p: Vector3 = i[1]
		var t: float = _temps * i[2] + i[3]
		var porteur: Node3D = i[0]
		var avant := porteur.position
		porteur.position = p + Vector3(sin(t), sin(t * 1.3), cos(t * 0.8)) * 0.18
		var sens := porteur.position - avant
		if sens.length_squared() > 0.000001:
			porteur.rotation.y = atan2(-sens.x, -sens.z)
	if _halo and etat != "mort":
		_halo.light_energy = 0.22 + 0.10 * sin(_temps * 1.9)

	var chute := Vector3.ZERO
	var sol := 0.0
	if etat in ["mort", "a_terre"] and espece != "essaim":
		chute.x = (PI / 2.0 - 0.04) * _sens_chute
		sol = 0.17 if camp != 1 else 0.28
	var vite := minf(1.0, delta * 7.0)
	if etat == "mort" and espece != "essaim":
		# Le corps bascule comme un poids : de plus en plus vite, puis un petit rebond.
		_vitesse_chute += delta * (3.2 + 13.0 * absf(sin(_corps.rotation.x)))
		_corps.rotation.x = move_toward(_corps.rotation.x, chute.x, _vitesse_chute * delta)
		if is_equal_approx(_corps.rotation.x, chute.x) and _vitesse_chute > 0.5:
			_corps.rotation.x -= 0.10 * _sens_chute * minf(1.0, _vitesse_chute / 6.0)
			_vitesse_chute = -0.2 if _vitesse_chute > 2.5 else 0.0
		_corps.position.y = lerpf(_corps.position.y, sol, vite * 0.8)
	else:
		_corps.rotation = _corps.rotation.lerp(chute, vite)
		_corps.position.y = lerpf(_corps.position.y, sol, vite)

	if _sq == null:
		return
	var c := _cibles()
	var k := minf(1.0, delta * 13.0)
	_h = lerpf(_h, c["h"], k)
	_avance = lerpf(_avance, c["avance"], k)
	_penche = lerpf(_penche, c["penche"], k)
	_tourne = lerpf(_tourne, c["tourne"], k)
	_tete = _tete.lerp(c["tete"], k)
	_prise = move_toward(_prise, c["prise"], delta * 7.0)
	var marche := etat in ["marche", "course"]
	for cote: String in COTES:
		# Les pieds suivent la foulée sans retard.
		_pieds[cote] = c["pieds"][cote] if marche else (_pieds[cote] as Vector3).lerp(c["pieds"][cote], k)
		_mains[cote] = (_mains[cote] as Vector3).lerp(c["mains"][cote], k)
		_poignets[cote] = (_poignets[cote] as Basis).orthonormalized().slerp((c["poignets"][cote] as Basis).orthonormalized(), k)
	var voulue: Transform3D = c["tenue"]
	_tenue = Transform3D(_tenue.basis.orthonormalized().slerp(voulue.basis.orthonormalized(), k), _tenue.origin.lerp(voulue.origin, k))
	_resoudre()


## Sans arme (un civil), la bouche du canon n'est rattachée à rien : il faut la libérer soi-même.
func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_PREDELETE and is_instance_valid(bouche) and bouche.get_parent() == null:
		bouche.free()
