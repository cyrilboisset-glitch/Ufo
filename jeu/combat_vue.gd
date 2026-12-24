## Champ de bataille en 3D : décor, unités, lumières, météo, brouillard de guerre,
## caméra, et lecture animée des événements produits par regles/combat.gd.
extends Node3D

signal case_cliquee(p: Vector3i)
signal case_survolee(p: Vector3i)

const Materiaux := preload("res://scripts/vitrine/materiaux.gd")
const Carte := preload("res://regles/carte.gd")
const Donnees := preload("res://regles/donnees.gd")
const Personnage := preload("res://jeu/personnage.gd")
const Effets := preload("res://jeu/effets.gd")
const Options := preload("res://jeu/options.gd")
const Qualite := preload("res://scripts/qualite.gd")

const C := 1.5
const H := 3.0
const HORS := Vector3i(-1, -1, -1)
const AMBRE := Color(1.0, 0.65, 0.28)
const CYAN := Color(0.25, 0.9, 1.0)
const ROUGE := Color(1.0, 0.3, 0.25)

var combat: RefCounted
var audio: Node
var niveau := 0
var occupe := false
var biome: Dictionary = {}
var nuit := false

var cible_camera := Vector3.ZERO
var angle := 0.0
var inclinaison := 0.95
var distance := 24.0
var camera := Camera3D.new()

var _env := Environment.new()
var _soleil := DirectionalLight3D.new()
var _lampes: Array[Light3D] = []
var _meteo := GPUParticles3D.new()
var _etages: Array[Node3D] = []
var _cases := {} # indice -> Node3D
var _persos := {} # id -> Personnage
var _etiquettes := {}
var _anneau := MeshInstance3D.new()
var _brume := MeshInstance3D.new()
var _brume_image: Image
var _brume_texture: ImageTexture
var _explore := PackedByteArray()
var _vu := PackedByteArray()
var _surlignage := Node3D.new()
var _trajet := Node3D.new()
var _visee := Node3D.new()
var _feux := {}
var _fumees := {}
var _lueurs := {} # fusées éclairantes
var _fantomes := Node3D.new()
var _matieres := {}
var _hasard := RandomNumberGenerator.new()
var _secousse := 0.0
var _doigts := {}
var _appui := Vector2.ZERO
var _glisse := false
var _temps := 0.0
var _survol := HORS


func ouvrir(combat_: RefCounted, audio_: Node, qualite: Dictionary) -> void:
	combat = combat_
	audio = audio_
	var e: Dictionary = combat.e
	biome = Donnees.lire("biomes")[e["biome"]]
	nuit = e["nuit"]
	_hasard.seed = 11
	_creer_ambiance()
	var carte: Dictionary = e["carte"]
	for z in carte["n"]:
		var etage := Node3D.new()
		add_child(etage)
		_etages.append(etage)
	_creer_sol()
	for z in carte["n"]:
		for y in carte["h"]:
			for x in carte["w"]:
				_construire_case(Vector3i(x, y, z))
	_creer_lampes()
	for u: Dictionary in e["unites"]:
		_creer_unite(u)
	_creer_zones()
	_creer_anneau()
	add_child(_surlignage)
	add_child(_trajet)
	add_child(_visee)
	add_child(_fantomes)
	add_child(camera)
	camera.fov = 48
	_creer_brume()
	_creer_meteo()
	appliquer_qualite(qualite)
	_explore.resize(carte["w"] * carte["h"] * carte["n"])
	_explore.fill(0)
	_vu.resize(_explore.size())
	for u: Dictionary in combat.unites_de(0, false):
		centrer(u["p"], true)
		break
	# Vue depuis le sud-ouest, orientée vers le fond de la carte.
	angle = 0.25
	synchroniser()
	_placer_camera()


func appliquer_qualite(niveau_q: Dictionary) -> void:
	Qualite.appliquer(niveau_q, _env, _soleil, _lampes, _meteo, get_viewport())
	if String(biome["meteo"]) == "":
		_meteo.emitting = false


# --- Construction du décor --------------------------------------------------------

func monde(p: Vector3i) -> Vector3:
	return Vector3(p.x * C, p.z * H, p.y * C)


func _creer_ambiance() -> void:
	var ciel := ProceduralSkyMaterial.new()
	var teinte := Color(biome["ciel"])
	ciel.sky_top_color = teinte.darkened(0.5)
	ciel.sky_horizon_color = teinte
	ciel.ground_horizon_color = teinte.darkened(0.3)
	ciel.ground_bottom_color = teinte.darkened(0.8)
	if not nuit:
		ciel.sky_top_color = Color(0.25, 0.42, 0.7)
		ciel.sky_horizon_color = teinte.lerp(Color(0.8, 0.85, 0.9), 0.5)
	_env.background_mode = Environment.BG_SKY
	_env.sky = Sky.new()
	_env.sky.sky_material = ciel
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	if nuit:
		# Nuit lisible : une lumière bleutée uniforme en plus de la lune.
		_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		_env.ambient_light_color = Color(biome["lumiere"]).lerp(Color(0.4, 0.5, 0.75), 0.6).darkened(0.3)
	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env.glow_intensity = 0.7
	_env.glow_bloom = 0.04
	_env.fog_light_color = teinte.lightened(0.1)
	_env.fog_density = biome["brouillard"] * 0.45
	_env.volumetric_fog_density = biome["brouillard"]
	_env.volumetric_fog_albedo = Color(biome["lumiere"]).lightened(0.3)
	_env.adjustment_enabled = true
	_env.adjustment_contrast = 1.06
	_env.adjustment_saturation = biome.get("saturation", 1.0)
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	_soleil.light_color = Color(biome["lumiere"]) if nuit or biome["nom"] == "Désert" else Color(1.0, 0.95, 0.88)
	_soleil.light_energy = 0.8 if nuit else 1.15
	_soleil.rotation_degrees = Vector3(-42, -35, 0) if nuit else Vector3(-55, 28, 0)
	_soleil.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_soleil.directional_shadow_max_distance = 90
	add_child(_soleil)


func _mat(nom: String) -> Material:
	if _matieres.has(nom):
		return _matieres[nom]
	var m: Material
	match nom:
		"herbe": m = Materiaux.matiere(Color(0.13, 0.17, 0.09), 0.85, 0.0, 2, 0.35)
		"neige": m = Materiaux.matiere(Color(0.82, 0.86, 0.93), 0.75, 0.0, 3, 0.25)
		"sable": m = Materiaux.matiere(Color(0.66, 0.49, 0.29), 0.9, 0.0, 4, 0.3)
		"route": m = Materiaux.matiere(Color(0.14, 0.15, 0.17), 0.45, 0.0, 5, 0.6)
		"plancher": m = Materiaux.matiere(Color(0.36, 0.24, 0.14), 0.55, 0.0, 6, 0.8)
		"tole": m = Materiaux.matiere(Color(0.24, 0.28, 0.33), 0.45, 0.35, 7, 0.7)
		"organique": m = Materiaux.matiere(Color(0.3, 0.14, 0.34), 0.2, 0.1, 8, 0.45)
		"glace": m = Materiaux.matiere(Color(0.45, 0.62, 0.75), 0.12, 0.1, 9, 0.3)
		"beton": m = Materiaux.matiere(Color(0.34, 0.35, 0.37), 0.7, 0.0, 10, 0.5)
		"bois": m = Materiaux.matiere(Color(0.33, 0.21, 0.12), 0.7, 0.0, 11, 0.9)
		"pierre": m = Materiaux.matiere(Color(0.3, 0.31, 0.33), 0.65, 0.0, 12, 0.7)
		"gres": m = Materiaux.matiere(Color(0.62, 0.44, 0.27), 0.85, 0.0, 13, 0.6)
		"brique": m = Materiaux.matiere(Color(0.42, 0.21, 0.16), 0.75, 0.0, 14, 1.2)
		"acier": m = Materiaux.matiere(Color(0.3, 0.38, 0.46), 0.4, 0.45, 15, 1.0)
		"blindage": m = Materiaux.matiere(Color(0.24, 0.29, 0.38), 0.45, 0.3, 16, 0.6)
		"rouge": m = Materiaux.matiere(Color(0.55, 0.1, 0.07), 0.35, 0.5, 17, 1.0)
		"jaune": m = Materiaux.matiere(Color(0.85, 0.62, 0.1), 0.45, 0.3, 18, 1.0)
		"feuillage": m = Materiaux.matiere(Color(0.05, 0.13, 0.09), 0.7, 0.0, 19, 1.5)
		"caillou": m = Materiaux.matiere(Color(0.25, 0.26, 0.28), 0.8, 0.0, 20, 0.8)
		"coque": m = Materiaux.matiere(Color(0.12, 0.16, 0.2), 0.18, 0.95, 21, 0.6)
		"vitre":
			var v := StandardMaterial3D.new()
			v.albedo_color = Color(0.55, 0.7, 0.9, 0.28)
			v.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			v.roughness = 0.05
			v.metallic = 0.6
			m = v
		"glacon":
			var v := StandardMaterial3D.new()
			v.albedo_color = Color(0.55, 0.8, 0.95, 0.6)
			v.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
			v.roughness = 0.04
			v.metallic = 0.3
			m = v
		"lampe": m = Materiaux.lumineux(AMBRE, 4.0)
		"ecran": m = Materiaux.lumineux(CYAN, 2.2)
		"veine": m = Materiaux.lumineux(Color(0.65, 0.25, 1.0), 2.5)
		"douille": m = Materiaux.matiere(Color(0.85, 0.62, 0.2), 0.3, 0.7, 17, 4.0)
		"coeur": m = Materiaux.lumineux(Color(1.0, 0.2, 0.55), 3.0)
		"mouille", "mouille_terre":
			var s := ShaderMaterial.new()
			s.shader = preload("res://shaders/sol_mouille.gdshader")
			s.set_shader_parameter("bruit_flaques", Materiaux.bruit(7, 0.008))
			s.set_shader_parameter("relief", Materiaux.bruit(8, 0.03, true, 6.0))
			s.set_shader_parameter("grain", Materiaux.bruit(9, 0.05))
			if nom == "mouille_terre":
				s.set_shader_parameter("teinte", Vector3(0.2, 0.2, 0.13))
			m = s
		_: m = Materiaux.matiere(Color(0.3, 0.3, 0.3), 0.7)
	_matieres[nom] = m
	return m


func _nom_sol(sol: int) -> String:
	var mouille := String(biome["meteo"]) == "pluie"
	match sol:
		1: return "mouille_terre" if mouille else "herbe"
		2: return "neige"
		3: return "sable"
		4: return "mouille" if mouille else "route"
		5: return "plancher"
		6: return "tole"
		7: return "organique"
		8: return "glace"
		9: return "mouille" if mouille else "beton"
	return "beton"


## Les sols sont regroupés : un seul objet dessiné par matière et par étage.
func _creer_sol() -> void:
	var carte: Dictionary = combat.e["carte"]
	var dalle := BoxMesh.new()
	dalle.size = Vector3(C, 0.2, C)
	for z in carte["n"]:
		var groupes := {}
		for y in carte["h"]:
			for x in carte["w"]:
				var sol := Carte.sol(carte, Vector3i(x, y, z))
				if sol != 0:
					if not groupes.has(sol):
						groupes[sol] = []
					groupes[sol].append(Vector3(x * C, z * H - 0.1, y * C))
		for sol: int in groupes:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = dalle
			mm.instance_count = groupes[sol].size()
			for i in groupes[sol].size():
				mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, groupes[sol][i]))
			var m := MultiMeshInstance3D.new()
			m.multimesh = mm
			m.material_override = _mat(_nom_sol(sol))
			_etages[z].add_child(m)
	# Terrain autour de la carte et sol pour la physique.
	var autour := PlaneMesh.new()
	autour.size = Vector2(carte["w"] * C + 80, carte["h"] * C + 80)
	var plan := MeshInstance3D.new()
	plan.mesh = autour
	plan.material_override = _mat(_nom_sol(int(biome["sol"])))
	plan.position = Vector3((carte["w"] - 1) * C / 2.0, -0.22, (carte["h"] - 1) * C / 2.0)
	add_child(plan)
	var corps := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = WorldBoundaryShape3D.new()
	corps.add_child(forme)
	add_child(corps)


func _bloc(parent: Node3D, taille: Vector3, matiere: String, position_: Vector3) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = taille
	return _piece(parent, mesh, matiere, position_)


func _piece(parent: Node3D, mesh: Mesh, matiere: String, position_: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = _mat(matiere)
	m.position = position_
	m.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	parent.add_child(m)
	return m


func _cylindre(parent: Node3D, haut: float, bas: float, h: float, matiere: String, position_: Vector3) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = haut
	mesh.bottom_radius = bas
	mesh.height = h
	mesh.radial_segments = 10
	mesh.rings = 1
	return _piece(parent, mesh, matiere, position_)


func _boule(parent: Node3D, rayon: float, matiere: String, position_: Vector3, echelle: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = rayon
	mesh.height = rayon * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	var m := _piece(parent, mesh, matiere, position_)
	m.scale = echelle
	return m


func _matiere_mur() -> String:
	match combat.e["biome"]:
		"village": return "bois"
		"foret": return "bois"
		"desert": return "gres"
		"ville": return "brique"
		"industriel": return "acier"
		"nid": return "organique"
		"fosse": return "glace"
	return "beton"


func _est_cloison(p: Vector3i) -> bool:
	if not Carte.dans(combat.e["carte"], p):
		return false
	return Carte.objet(combat.e["carte"], p) in [Carte.Obj.MUR, Carte.Obj.MUR_FORT, Carte.Obj.FENETRE,
		Carte.Obj.PORTE, Carte.Obj.PORTE_OUVERTE, Carte.Obj.COQUE]


## Murs fins reliés à leurs voisins.
func _mur(n: Node3D, p: Vector3i, matiere: String, hauteur: float, y0: float, epais: float) -> void:
	_bloc(n, Vector3(epais, hauteur, epais), matiere, Vector3(0, y0 + hauteur / 2.0, 0))
	var voisins := 0
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if _est_cloison(p + Vector3i(d.x, d.y, 0)):
			voisins += 1
			var long := (C - epais) / 2.0
			var taille := Vector3(long if d.x != 0 else epais * 0.85, hauteur, long if d.y != 0 else epais * 0.85)
			_bloc(n, taille, matiere, Vector3(d.x * (epais + long) / 2.0, y0 + hauteur / 2.0, d.y * (epais + long) / 2.0))
	if voisins == 0:
		_bloc(n, Vector3(C, hauteur, epais), matiere, Vector3(0, y0 + hauteur / 2.0, 0))


## Axe d'une porte ou d'une fenêtre : vrai si le mur court d'est en ouest.
func _axe_x(p: Vector3i) -> bool:
	return _est_cloison(p + Vector3i(1, 0, 0)) or _est_cloison(p + Vector3i(-1, 0, 0))


func _construire_case(p: Vector3i) -> void:
	var carte: Dictionary = combat.e["carte"]
	var k := Carte.index(carte, p)
	if _cases.has(k):
		_cases[k].queue_free()
		_cases.erase(k)
	var o := Carte.objet(carte, p)
	if o == 0:
		return
	var n := Node3D.new()
	n.position = monde(p)
	_etages[p.z].add_child(n)
	_cases[k] = n
	var rng := RandomNumberGenerator.new()
	rng.seed = k * 2654435761 + 7
	var mur := _matiere_mur()
	match o:
		Carte.Obj.MUR:
			_mur(n, p, mur, 2.2, 0.0, 0.5)
		Carte.Obj.MUR_FORT:
			_mur(n, p, "blindage", 2.4, 0.0, 0.7)
		Carte.Obj.FENETRE:
			var ax := _axe_x(p)
			_mur(n, p, mur, 0.8, 0.0, 0.5)
			_mur(n, p, mur, 0.45, 1.75, 0.5)
			_bloc(n, Vector3(C if ax else 0.06, 0.95, 0.06 if ax else C), "vitre", Vector3(0, 1.27, 0))
			if nuit and combat.e["biome"] in ["village", "ville"] and rng.randf() < 0.5:
				_bloc(n, Vector3(0.9 if ax else 0.03, 0.1, 0.03 if ax else 0.9), "lampe", Vector3(0, 1.72, 0))
		Carte.Obj.PORTE, Carte.Obj.PORTE_OUVERTE:
			var ax := _axe_x(p)
			var pivot := Node3D.new()
			n.add_child(pivot)
			for cote: float in [-1.0, 1.0]:
				var montant := Vector3(cote * 0.68, 1.1, 0) if ax else Vector3(0, 1.1, cote * 0.68)
				_bloc(n, Vector3(0.14, 2.2, 0.5) if ax else Vector3(0.5, 2.2, 0.14), mur, montant)
			pivot.position = Vector3(-0.6, 0, 0) if ax else Vector3(0, 0, -0.6)
			var battant := _bloc(pivot, Vector3(1.2, 2.05, 0.1) if ax else Vector3(0.1, 2.05, 1.2),
				"acier" if combat.e["biome"] in ["base", "industriel", "nid", "fosse"] else "bois",
				Vector3(0.6, 1.03, 0) if ax else Vector3(0, 1.03, 0.6))
			_bloc(battant, Vector3(0.1, 0.1, 0.16) if ax else Vector3(0.16, 0.1, 0.1), "jaune",
				Vector3(0.42, 0, 0) if ax else Vector3(0, 0, 0.42))
			if o == Carte.Obj.PORTE_OUVERTE:
				pivot.rotation.y = PI / 2.0 if ax else -PI / 2.0
		Carte.Obj.CAISSE:
			var t := rng.randf_range(0.82, 1.02)
			var c_ := _bloc(n, Vector3(t, t * 0.9, t), "acier" if rng.randf() < 0.35 else "bois", Vector3(0, t * 0.45, 0))
			c_.rotation.y = rng.randf_range(-0.3, 0.3)
			_bloc(c_, Vector3(t + 0.02, 0.09, t + 0.02), "blindage", Vector3(0, t * 0.22, 0))
		Carte.Obj.GROS:
			match combat.e["biome"]:
				"ville":
					_bloc(n, Vector3(1.4, 0.6, 1.3), "rouge" if rng.randf() < 0.5 else "acier", Vector3(0, 0.55, 0))
					_bloc(n, Vector3(1.0, 0.55, 1.0), "vitre", Vector3(0, 1.12, 0))
					_bloc(n, Vector3(1.05, 0.08, 1.05), "blindage", Vector3(0, 1.43, 0))
					for x: float in [-0.55, 0.55]:
						for z: float in [-0.5, 0.5]:
							var roue := _cylindre(n, 0.24, 0.24, 0.18, "blindage", Vector3(x, 0.24, z))
							roue.rotation.x = PI / 2.0
				"desert", "foret":
					_boule(n, 0.8, "caillou" if combat.e["biome"] == "foret" else "gres", Vector3(0, 0.6, 0),
						Vector3(0.95, rng.randf_range(1.1, 1.5), 0.9)).rotation.y = rng.randf() * TAU
				_:
					_bloc(n, Vector3(1.4, 1.9, 1.3), "acier" if combat.e["biome"] != "village" else "bois", Vector3(0, 0.95, 0))
					for y: float in [0.5, 1.4]:
						_bloc(n, Vector3(1.43, 0.08, 1.33), "blindage", Vector3(0, y, 0))
		Carte.Obj.ARBRE:
			var t := rng.randf_range(0.85, 1.2)
			_cylindre(n, 0.14, 0.2, 1.4 * t, "bois", Vector3(0, 0.7 * t, 0))
			if combat.e["biome"] == "desert":
				for i in 6:
					var palme := _bloc(n, Vector3(1.5, 0.05, 0.3), "feuillage", Vector3(cos(TAU * i / 6.0) * 0.6, 1.45 * t, sin(TAU * i / 6.0) * 0.6))
					palme.rotation = Vector3(0, -TAU * i / 6.0, -0.35)
			else:
				for etage in 3:
					_cylindre(n, 0.0, (0.95 - etage * 0.22) * t, 1.05 * t, "feuillage", Vector3(0, (1.5 + etage * 0.6) * t, 0))
					if combat.e["biome"] == "village":
						_cylindre(n, 0.0, (0.5 - etage * 0.12) * t, 0.4 * t, "neige", Vector3(0, (1.95 + etage * 0.6) * t, 0))
		Carte.Obj.ROCHER:
			_boule(n, 0.65, "caillou" if combat.e["biome"] != "desert" else "gres", Vector3(0, 0.3, 0),
				Vector3(rng.randf_range(0.85, 1.1), rng.randf_range(0.6, 0.95), rng.randf_range(0.85, 1.1))).rotation.y = rng.randf() * TAU
		Carte.Obj.CLOTURE:
			var ax := _est_objet(p + Vector3i(1, 0, 0), o) or _est_objet(p + Vector3i(-1, 0, 0), o)
			for x: float in [-0.65, 0.0, 0.65]:
				_bloc(n, Vector3(0.1, 1.05, 0.1), "bois", Vector3(x, 0.52, 0) if ax else Vector3(0, 0.52, x))
			for y: float in [0.45, 0.85]:
				_bloc(n, Vector3(C, 0.08, 0.06) if ax else Vector3(0.06, 0.08, C), "bois", Vector3(0, y, 0))
		Carte.Obj.CUVE:
			_cylindre(n, 0.55, 0.55, 1.5, "rouge", Vector3(0, 0.75, 0))
			_cylindre(n, 0.58, 0.58, 0.18, "jaune", Vector3(0, 1.0, 0))
			_cylindre(n, 0.2, 0.2, 0.22, "acier", Vector3(0, 1.6, 0))
			var danger := Label3D.new()
			danger.text = "⚠"
			danger.font_size = 96
			danger.pixel_size = 0.006
			danger.modulate = Color(1.0, 0.85, 0.2)
			danger.outline_size = 16
			danger.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			danger.position = Vector3(0, 2.0, 0)
			n.add_child(danger)
		Carte.Obj.LAMPE:
			_cylindre(n, 0.06, 0.09, 3.0, "blindage", Vector3(0, 1.5, 0))
			_bloc(n, Vector3(0.34, 0.2, 0.34), "lampe", Vector3(0, 3.05, 0))
		Carte.Obj.ESCALIER:
			for i in 6:
				_bloc(n, Vector3(1.3, (i + 1) * 0.5, 0.24), "beton" if combat.e["biome"] != "village" else "bois",
					Vector3(0, (i + 1) * 0.25, 0.6 - i * 0.24))
		Carte.Obj.NOYAU:
			_cylindre(n, 0.45, 0.7, 0.6, "organique", Vector3(0, 0.3, 0))
			_boule(n, 0.62, "veine", Vector3(0, 1.15, 0))
			for i in 5:
				var a := TAU * i / 5.0
				var t := _cylindre(n, 0.05, 0.13, 1.6, "organique", Vector3(cos(a) * 0.6, 0.7, sin(a) * 0.6))
				t.rotation = Vector3(-sin(a) * 0.5, 0, cos(a) * 0.5)
		Carte.Obj.COEUR:
			_cylindre(n, 0.5, 0.75, 0.8, "organique", Vector3(0, 0.4, 0))
			_boule(n, 0.72, "coeur", Vector3(0, 1.6, 0), Vector3(1.0, 1.25, 1.0))
			for i in 7:
				var a := TAU * i / 7.0
				var t := _cylindre(n, 0.06, 0.16, 2.6, "organique", Vector3(cos(a) * 0.75, 1.1, sin(a) * 0.75))
				t.rotation = Vector3(-sin(a) * 0.4, 0, cos(a) * 0.4)
		Carte.Obj.COQUE:
			_mur(n, p, "coque", 2.0, 0.0, 0.8)
			_bloc(n, Vector3(0.84, 0.06, 0.84), "ecran", Vector3(0, 1.5, 0))
		Carte.Obj.EPAVE:
			for i in 4:
				var d := _bloc(n, Vector3(rng.randf_range(0.3, 0.8), rng.randf_range(0.15, 0.55), rng.randf_range(0.2, 0.6)),
					"coque" if rng.randf() < 0.4 else "blindage",
					Vector3(rng.randf_range(-0.45, 0.45), rng.randf_range(0.1, 0.45), rng.randf_range(-0.45, 0.45)))
				d.rotation = Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5))
		Carte.Obj.CONSOLE:
			_bloc(n, Vector3(1.1, 0.85, 0.6), "acier", Vector3(0, 0.43, 0))
			var e_ := _bloc(n, Vector3(0.9, 0.5, 0.06), "ecran", Vector3(0, 1.12, -0.12))
			e_.rotation.x = -0.35
		Carte.Obj.ORGANE:
			for i in 4:
				_boule(n, rng.randf_range(0.28, 0.55), "organique", Vector3(rng.randf_range(-0.35, 0.35), rng.randf_range(0.25, 1.1), rng.randf_range(-0.35, 0.35)))
			_boule(n, 0.12, "veine", Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(0.8, 1.5), rng.randf_range(-0.2, 0.2)))
		Carte.Obj.GLACE:
			var g := _bloc(n, Vector3(1.25, rng.randf_range(1.5, 2.3), 1.25), "glacon", Vector3(0, 0.9, 0))
			g.rotation = Vector3(rng.randf_range(-0.08, 0.08), rng.randf() * TAU, rng.randf_range(-0.08, 0.08))


func _est_objet(p: Vector3i, o: int) -> bool:
	return Carte.dans(combat.e["carte"], p) and Carte.objet(combat.e["carte"], p) == o


func _creer_lampes() -> void:
	var couleur := AMBRE
	if combat.e["biome"] == "nid":
		couleur = Color(0.7, 0.3, 1.0)
	elif combat.e["biome"] == "fosse":
		couleur = Color(0.3, 0.8, 1.0)
	elif combat.e["biome"] == "base":
		couleur = Color(0.85, 0.92, 1.0)
	if not nuit and combat.e["biome"] != "base":
		return
	for l: Dictionary in combat.e["lampes"]:
		var lumiere := OmniLight3D.new()
		lumiere.light_color = couleur
		lumiere.light_energy = 3.2
		lumiere.light_volumetric_fog_energy = 1.6
		lumiere.omni_range = l["r"] * C * 1.25
		lumiere.position = monde(l["p"]) + Vector3(0, 2.8, 0)
		_etages[l["p"].z].add_child(lumiere)
		_lampes.append(lumiere)


func _creer_unite(u: Dictionary) -> void:
	var perso := Personnage.new()
	var id: int = u["id"]
	add_child(perso)
	_persos[id] = perso
	if u["camp"] == 1:
		perso.creer_alien(u["espece"])
	elif u["tourelle"]:
		var pied := CylinderMesh.new()
		pied.top_radius = 0.12
		pied.bottom_radius = 0.4
		pied.height = 1.0
		_piece(perso, pied, "blindage", Vector3(0, 0.5, 0))
		_bloc(perso, Vector3(0.55, 0.4, 0.6), "acier", Vector3(0, 1.2, 0))
		_bloc(perso, Vector3(0.1, 0.1, 0.8), "blindage", Vector3(0, 1.22, -0.6))
		_bloc(perso, Vector3(0.3, 0.06, 0.02), "lampe", Vector3(0, 1.32, -0.31))
		perso.add_child(perso.bouche)
		perso.bouche.position = Vector3(0, 1.22, -1.05)
		perso.hauteur_tete = 1.6
	elif u["camp"] == 2:
		var couleurs := [Color(0.55, 0.2, 0.2), Color(0.2, 0.35, 0.55), Color(0.5, 0.45, 0.25), Color(0.3, 0.45, 0.3)]
		perso.camp = 2
		perso.creer_humain(couleurs[u["visage"] % 4], Color(0.3, 0.3, 0.3), AMBRE, true, "", u["visage"])
	else:
		var armure: String = u["armure"]
		var tenue: Color = {"treillis": Color(0.19, 0.24, 0.2), "composite": Color(0.16, 0.2, 0.27), "egide": Color(0.1, 0.12, 0.17)}[armure]
		var plaques: Color = {"treillis": Color(0.22, 0.27, 0.24), "composite": Color(0.27, 0.4, 0.54), "egide": Color(0.62, 0.66, 0.75)}[armure]
		perso.creer_humain(tenue, plaques, AMBRE, false, armure, u["visage"])
		if nuit:
			var torche := SpotLight3D.new()
			torche.position = Vector3(0.15, 1.35, -0.45)
			torche.rotation_degrees.x = -10
			torche.light_color = Color(0.85, 0.92, 1.0)
			torche.light_energy = 6.0
			torche.light_volumetric_fog_energy = 2.0
			torche.spot_range = 14.0
			torche.spot_angle = 26
			perso.add_child(torche)
			_lampes.append(torche)
	var nom := Label3D.new()
	nom.font_size = 40
	nom.outline_size = 12
	nom.pixel_size = 0.0055
	nom.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	nom.no_depth_test = true
	nom.render_priority = 4
	nom.position.y = perso.hauteur_tete + 0.35
	perso.add_child(nom)
	_etiquettes[id] = nom


func _creer_zones() -> void:
	for paire: Array in [[combat.e["transport"], Color(0.3, 1.0, 0.55, 0.22), "TRANSPORT"],
			[combat.e["sortie"], Color(1.0, 0.7, 0.3, 0.28), "PASSAGE"]]:
		var cases: Array = paire[0]
		if cases.is_empty() or (paire[2] == "TRANSPORT" and combat.e["type"] == "defense"):
			continue
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = paire[1]
		var centre := Vector3.ZERO
		for p: Vector3i in cases:
			var q := PlaneMesh.new()
			q.size = Vector2(C * 0.92, C * 0.92)
			var i := MeshInstance3D.new()
			i.mesh = q
			i.material_override = m
			i.position = monde(p) + Vector3(0, 0.015, 0)
			i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_etages[p.z].add_child(i)
			centre += monde(p)
		var l := Label3D.new()
		l.text = paire[2]
		l.font_size = 64
		l.outline_size = 14
		l.pixel_size = 0.008
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.modulate = Color(paire[1], 1.0)
		l.position = centre / cases.size() + Vector3(0, 3.0, 0)
		add_child(l)


func _creer_anneau() -> void:
	var t := TorusMesh.new()
	t.inner_radius = 0.52
	t.outer_radius = 0.62
	_anneau.mesh = t
	_anneau.material_override = Materiaux.lumineux(AMBRE, 3.0)
	_anneau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_anneau.visible = false
	add_child(_anneau)


func _creer_brume() -> void:
	var carte: Dictionary = combat.e["carte"]
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	var m := ShaderMaterial.new()
	m.shader = preload("res://jeu/brume.gdshader")
	_brume_image = Image.create(carte["w"], carte["h"] * carte["n"], false, Image.FORMAT_R8)
	_brume_image.fill(Color(0.72, 0, 0))
	_brume_texture = ImageTexture.create_from_image(_brume_image)
	m.set_shader_parameter("carte", _brume_texture)
	m.set_shader_parameter("dims", Vector2(carte["w"], carte["h"]))
	m.set_shader_parameter("niveaux", float(carte["n"]))
	m.render_priority = -10
	_brume.mesh = q
	_brume.material_override = m
	_brume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_brume.custom_aabb = AABB(Vector3(-10000, -10000, -10000), Vector3(20000, 20000, 20000))
	add_child(_brume)


func _creer_meteo() -> void:
	var meteo: String = biome["meteo"]
	var grain := QuadMesh.new()
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var chute := ParticleProcessMaterial.new()
	chute.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	chute.emission_box_extents = Vector3(30, 0.5, 30)
	match meteo:
		"neige":
			grain.size = Vector2(0.05, 0.05)
			matiere.albedo_texture = Effets.rond()
			matiere.albedo_color = Color(0.92, 0.95, 1.0, 0.85)
			matiere.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			chute.direction = Vector3(0.3, -1, 0.1)
			chute.spread = 20.0
			chute.initial_velocity_min = 1.0
			chute.initial_velocity_max = 2.2
			chute.gravity = Vector3(0.1, -0.3, 0)
			_meteo.lifetime = 7.0
		"sable":
			grain.size = Vector2(0.35, 0.012)
			matiere.albedo_color = Color(0.85, 0.65, 0.4, 0.3)
			matiere.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
			chute.direction = Vector3(1, -0.05, 0.2)
			chute.spread = 4.0
			chute.initial_velocity_min = 9.0
			chute.initial_velocity_max = 14.0
			chute.gravity = Vector3(0, -0.5, 0)
			chute.emission_box_extents = Vector3(30, 5, 30)
			_meteo.lifetime = 4.0
		_:
			grain.size = Vector2(0.012, 0.45)
			matiere.albedo_color = Color(0.6, 0.72, 0.9, 0.22)
			matiere.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
			chute.direction = Vector3(0.08, -1, 0)
			chute.spread = 1.5
			chute.initial_velocity_min = 13.0
			chute.initial_velocity_max = 16.0
			chute.gravity = Vector3(0, -4, 0)
			_meteo.lifetime = 0.9
	matiere.billboard_keep_scale = true
	grain.material = matiere
	_meteo.process_material = chute
	_meteo.draw_pass_1 = grain
	_meteo.amount = 4000
	_meteo.preprocess = _meteo.lifetime
	_meteo.visibility_aabb = AABB(Vector3(-40, -20, -40), Vector3(80, 30, 80))
	add_child(_meteo)


# --- Visibilité -------------------------------------------------------------------

## Recalcule ce que voient les soldats.
func maj_visibilite() -> void:
	var carte: Dictionary = combat.e["carte"]
	var w: int = carte["w"]
	var h: int = carte["h"]
	_vu.fill(0)
	for s: Dictionary in combat.unites_de(0):
		var oeil := 0.35 if s["accroupi"] else 0.75
		var p0: Vector3i = s["p"]
		for z in carte["n"]:
			for y in range(maxi(0, p0.y - 18), mini(h, p0.y + 19)):
				for x in range(maxi(0, p0.x - 18), mini(w, p0.x + 19)):
					var k: int = x + w * (y + h * z)
					if _vu[k] or (carte["sol"][k] == 0 and carte["obj"][k] == 0):
						continue
					var p := Vector3i(x, y, z)
					var d := Carte.distance(p0, p)
					if d > 18.0 or (nuit and d > 10.0 and not combat.eclaire(p)):
						continue
					if d > 2.0 and not s["tourelle"] and not Carte.dans_arc(s["dir"], p0, p, 100.0):
						continue
					if d <= 1.5 or Carte.ligne_de_vue(carte, p0, p, oeil, 0.6, 2):
						_vu[k] = 1
	for k in _vu.size():
		if _vu[k]:
			_explore[k] = 1
		_brume_image.set_pixel(k % w, k / w, Color(0.0 if _vu[k] else (0.34 if _explore[k] else 0.72), 0, 0))
	_brume_texture.update(_brume_image)


func case_visible(p: Vector3i) -> bool:
	var carte: Dictionary = combat.e["carte"]
	return Carte.dans(carte, p) and _vu[Carte.index(carte, p)] == 1


# --- Mise à jour -------------------------------------------------------------------

## Remet la scène en accord exact avec l'état des règles.
func synchroniser() -> void:
	maj_visibilite()
	var e: Dictionary = combat.e
	for u: Dictionary in e["unites"]:
		var perso: Node3D = _persos[u["id"]]
		perso.position = monde(u["p"])
		if u["porteur"] >= 0:
			perso.position += Vector3(0.35, 0.9, 0)
		perso.rotation.y = -u["dir"] * PI / 4.0
		perso.accroupi = u["accroupi"]
		if u["mort"]:
			perso.etat = "mort"
		elif u["a_terre"] or u["porteur"] >= 0:
			perso.etat = "a_terre"
		elif perso.etat in ["mort", "a_terre", "marche", "course"]:
			perso.etat = "repos"
		var montre: bool = not u["evacue"] and not u["capture"] and u["p"].z <= niveau
		if u["camp"] == 1:
			montre = montre and e["vus"].has(u["id"]) and not u["mort"]
		elif u["camp"] == 2:
			montre = montre and case_visible(u["p"])
		perso.visible = montre
		_maj_etiquette(u)
	for z in _etages.size():
		_etages[z].visible = z <= niveau
	_maj_feux()
	_maj_fantomes()


func _maj_etiquette(u: Dictionary) -> void:
	var l: Label3D = _etiquettes[u["id"]]
	l.visible = not u["mort"]
	var plein := clampi(ceili(5.0 * u["pv"] / maxf(1, u["pv_max"])), 0, 5)
	var jauge := "▮".repeat(plein) + "▯".repeat(5 - plein)
	if u["camp"] == 0:
		var suite := ""
		if u["a_terre"]:
			suite = "\nÀ TERRE (%d)" % u["agonie"]
		elif u["saigne"]:
			suite = "\nSaigne"
		elif u["panique"] != "":
			suite = "\nPanique"
		l.text = "● %s\n%s%s" % [u["nom"].get_slice(" ", 0), jauge, suite]
		l.modulate = Color(0.75, 0.92, 1.0) if not u["a_terre"] else ROUGE
	elif u["camp"] == 1:
		l.text = "▲ %s\n%s%s" % [u["nom"], jauge, "\nParalysie %d" % u["paralysie"] if u["paralysie"] > 0 else ""]
		l.modulate = Color(1.0, 0.55, 0.45)
	else:
		l.text = "◆ Civil"
		l.modulate = Color(1.0, 0.9, 0.55)


func selectionner(u: Dictionary) -> void:
	if u.is_empty():
		_anneau.visible = false
		return
	_anneau.visible = u["p"].z <= niveau
	_anneau.position = monde(u["p"]) + Vector3(0, 0.06, 0)


func changer_niveau(z: int) -> void:
	niveau = clampi(z, 0, combat.e["carte"]["n"] - 1)
	synchroniser()
	cible_camera.y = niveau * H


func _maj_feux() -> void:
	var carte: Dictionary = combat.e["carte"]
	var actifs_feu := {}
	var actifs_fumee := {}
	for k in carte["feu"].size():
		var p := Vector3i(k % carte["w"], (k / carte["w"]) % carte["h"], k / (carte["w"] * carte["h"]))
		if carte["feu"][k] > 0:
			actifs_feu[k] = p
		elif carte["fumee"][k] > 0:
			actifs_fumee[k] = p
	for dico: Array in [[_feux, actifs_feu, true], [_fumees, actifs_fumee, false]]:
		var existants: Dictionary = dico[0]
		var actifs: Dictionary = dico[1]
		for k: int in existants.keys():
			if not actifs.has(k):
				existants[k].queue_free()
				existants.erase(k)
		for k: int in actifs:
			if existants.has(k):
				continue
			var p: Vector3i = actifs[k]
			var n := Node3D.new()
			_etages[p.z].add_child(n)
			n.add_child(Effets.flammes(monde(p)) if dico[2] else Effets.fumee(monde(p)))
			# Une seule lumière pour deux foyers : assez pour l'ambiance.
			if dico[2] and existants.size() % 2 == 0:
				var l := OmniLight3D.new()
				l.light_color = Color(1.0, 0.5, 0.15)
				l.light_energy = 2.5
				l.omni_range = 5.0
				l.position = monde(p) + Vector3(0, 1.0, 0)
				n.add_child(l)
			existants[k] = n
	# Fusées éclairantes.
	var fusees := {}
	for l: Dictionary in combat.e["lumieres"]:
		fusees[l["p"]] = l
	for p: Vector3i in _lueurs.keys():
		if not fusees.has(p):
			_lueurs[p].queue_free()
			_lueurs.erase(p)
	for p: Vector3i in fusees:
		if not _lueurs.has(p):
			var n := OmniLight3D.new()
			n.light_color = Color(1.0, 0.35, 0.3)
			n.light_energy = 5.0
			n.omni_range = fusees[p]["r"] * C * 1.2
			n.position = monde(p) + Vector3(0, 1.0, 0)
			add_child(n)
			_bloc(n, Vector3(0.1, 0.4, 0.1), "coeur", Vector3(0, -0.8, 0))
			_lueurs[p] = n


## Marques « ? » : bruits suspects ou signaux du détecteur.
func _maj_fantomes() -> void:
	for n in _fantomes.get_children():
		if n.has_meta("faux"):
			n.queue_free()
	for f: Dictionary in combat.e["faux"]:
		var l := _fantome(f["p"], "?")
		l.set_meta("faux", true)


func _fantome(p: Vector3i, signe: String) -> Label3D:
	var l := Label3D.new()
	l.text = signe
	l.font_size = 110
	l.outline_size = 24
	l.pixel_size = 0.008
	l.modulate = Color(1.0, 0.45, 0.35)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.position = monde(p) + Vector3(0, 1.6, 0)
	_fantomes.add_child(l)
	return l


# --- Aides visuelles avant de confirmer --------------------------------------------

func effacer_aides() -> void:
	for n: Node3D in [_surlignage, _trajet, _visee]:
		for enfant in n.get_children():
			enfant.queue_free()


func _carreau(parent: Node3D, p: Vector3i, couleur: Color, taille: float, y: float) -> void:
	var cle := "carreau%s%f" % [couleur.to_html(), taille]
	if not _matieres.has(cle):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = couleur
		m.render_priority = 1
		var q := PlaneMesh.new()
		q.size = Vector2.ONE * taille
		q.material = m
		_matieres[cle] = q
	var i := MeshInstance3D.new()
	i.mesh = _matieres[cle]
	i.position = monde(p) + Vector3(0, y, 0)
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(i)


## Cases atteignables : ambre si l'on peut encore tirer ensuite, bleu sinon.
func montrer_portee(zone: Dictionary, pa: int, reserve: int, occupees: Dictionary) -> void:
	for enfant in _surlignage.get_children():
		enfant.queue_free()
	for p: Vector3i in zone:
		if p.z > niveau or zone[p][0] == 0 or occupees.has(p):
			continue
		var apres: int = pa - zone[p][0]
		_carreau(_surlignage, p, Color(1.0, 0.7, 0.3, 0.17) if apres >= reserve else Color(0.3, 0.6, 1.0, 0.13), C * 0.86, 0.03)


func montrer_chemin(chemin: Array, texte: String) -> void:
	for enfant in _trajet.get_children():
		enfant.queue_free()
	for p: Vector3i in chemin:
		_carreau(_trajet, p, Color(0.35, 0.95, 1.0, 0.75), 0.38, 0.06)
	if not chemin.is_empty():
		var l := Label3D.new()
		l.text = texte
		l.font_size = 56
		l.outline_size = 14
		l.pixel_size = 0.006
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.position = monde(chemin[-1]) + Vector3(0, 0.8, 0)
		_trajet.add_child(l)
		_carreau(_trajet, chemin[-1], Color(0.35, 0.95, 1.0, 0.35), C * 0.9, 0.05)


## Ligne de tir : verte si la vue est dégagée, rouge sinon.
func montrer_visee(de: Vector3i, vers: Vector3i, degagee: bool, texte: String) -> void:
	for enfant in _visee.get_children():
		enfant.queue_free()
	var a := monde(de) + Vector3(0, 1.45, 0)
	var b := monde(vers) + Vector3(0, 1.2, 0)
	var long := a.distance_to(b)
	var couleur := Color(0.4, 1.0, 0.55, 0.9) if degagee else Color(1.0, 0.3, 0.25, 0.9)
	var segments := int(long / 0.55)
	for i in segments:
		if not degagee and i % 2 == 1:
			continue
		var m := MeshInstance3D.new()
		var boite := BoxMesh.new()
		boite.size = Vector3(0.035, 0.035, 0.3)
		m.mesh = boite
		m.material_override = Materiaux.lumineux(couleur, 2.0)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_visee.add_child(m)
		m.position = a.lerp(b, (i + 0.5) / segments)
		m.look_at(b)
	_carreau(_visee, vers, Color(couleur, 0.45), C * 0.95, 0.04)
	if texte != "":
		var l := Label3D.new()
		l.text = texte
		l.font_size = 60
		l.outline_size = 16
		l.pixel_size = 0.006
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.modulate = couleur
		l.position = monde(vers) + Vector3(0, 3.1, 0)
		_visee.add_child(l)


func montrer_zone(p: Vector3i, rayon: float, couleur: Color) -> void:
	for enfant in _visee.get_children():
		enfant.queue_free()
	var r := int(ceil(rayon))
	for y in range(p.y - r, p.y + r + 1):
		for x in range(p.x - r, p.x + r + 1):
			var q := Vector3i(x, y, p.z)
			if Carte.dans(combat.e["carte"], q) and Carte.distance(p, q) <= rayon + 0.5:
				_carreau(_visee, q, couleur, C * 0.9, 0.05)


# --- Lecture des événements ----------------------------------------------------

func _attendre(secondes: float) -> void:
	await get_tree().create_timer(secondes).timeout


func _bruit_pas(p: Vector3i) -> String:
	match Carte.sol(combat.e["carte"], p):
		1: return "pas_herbe"
		2: return "pas_neige"
		3: return "pas_sable"
		6: return "pas_metal"
		7: return "pas_herbe"
	return "pas_dur"


## Rejoue les événements dans l'ordre. `annonce` reçoit les textes à afficher.
func rejouer(evenements: Array, annonce: Callable) -> void:
	occupe = true
	effacer_aides()
	_anneau.visible = false
	for ev: Dictionary in evenements:
		if not is_inside_tree():
			return
		await _un(ev, annonce)
	synchroniser()
	occupe = false


func _un(ev: Dictionary, annonce: Callable) -> void:
	var id: int = ev.get("id", -1)
	var perso: Node3D = _persos.get(id)
	var u: Dictionary = combat.unite(id) if id >= 0 else {}
	match ev["t"]:
		"pas":
			var vu: bool = ev["vu"]
			perso.visible = vu and ev["vers"].z <= niveau
			perso.accroupi = ev["accroupi"]
			var but := monde(ev["vers"])
			var plat: Vector3 = but - monde(ev["de"])
			if Vector2(plat.x, plat.z).length() > 0.1:
				perso.rotation.y = atan2(-plat.x, -plat.z)
			if not vu:
				perso.position = but
				return
			perso.etat = "marche"
			var duree := 0.2 * maxf(1.0, plat.length() / C)
			var t := create_tween()
			t.tween_property(perso, "position", but, duree)
			if u["porte"] >= 0:
				t.parallel().tween_property(_persos[u["porte"]], "position", but + Vector3(0.35, 0.9, 0), duree)
			audio.jouer_en(self, but, _bruit_pas(ev["vers"]), -6.0)
			_empreinte(ev["de"], perso.rotation.y)
			if u["camp"] != 0:
				_suivre(but)
			await t.finished
			perso.etat = "repos"
		"pivot", "accroupi":
			perso.accroupi = u["accroupi"]
			perso.rotation.y = -u["dir"] * PI / 4.0
			await _attendre(0.12)
		"porte":
			_construire_case(ev["p"])
			audio.jouer_en(self, monde(ev["p"]), "porte")
			await _attendre(0.2)
		"case":
			var detruit: int = ev.get("detruit", 0)
			if detruit != 0:
				for i in 6:
					Effets.debris(self, monde(ev["p"]) + Vector3(_hasard.randf_range(-0.5, 0.5), _hasard.randf_range(0.3, 1.8), _hasard.randf_range(-0.5, 0.5)),
						Vector3.ONE * _hasard.randf_range(0.1, 0.3), _mat("blindage" if detruit != Carte.Obj.GLACE else "glacon"),
						Vector3(_hasard.randf_range(-3, 3), _hasard.randf_range(1, 5), _hasard.randf_range(-3, 3)), 6.0)
				Effets.gerbe(self, monde(ev["p"]) + Vector3(0, 1.0, 0), Color(0.6, 0.55, 0.5, 0.6), 14, 2.5, 1.0, 0.7, false, -2.0)
			_construire_case(ev["p"])
		"tir":
			await _jouer_tir(ev, u, perso)
		"degats":
			if perso.visible:
				perso.toucher()
				Effets.texte_flottant(self, monde(ev["p"]) + Vector3(0, perso.hauteur_tete, 0),
					"-%d" % ev["n"] if ev["n"] > 0 else "blindage", ROUGE if ev["n"] > 0 else CYAN)
				if u["camp"] != 1 and ev["n"] > 0:
					audio.jouer_en(self, perso.position, "cri", -4.0)
				_maj_etiquette(u)
				await _attendre(0.22)
		"mort":
			if perso.visible:
				if u["camp"] == 1:
					audio.jouer_en(self, perso.position, "mort_alien")
					Effets.gerbe(self, perso.position + Vector3(0, 1.2, 0), Color(0.3, 0.95, 1.0), 40, 3.0, 1.1, 0.14, true, -1.0)
					perso.mourir(true)
				else:
					perso.mourir(false)
				_etiquettes[id].visible = false
				await _attendre(0.55)
		"a_terre":
			perso.etat = "a_terre"
			annonce.call("%s est à terre !" % u["nom"])
			await _attendre(0.4)
		"releve":
			perso.etat = "repos"
			audio.jouer_en(self, perso.position, "soin")
			await _attendre(0.3)
		"recharge":
			if perso.visible:
				perso.geste("recharge", 0.8)
				audio.jouer_en(self, perso.position, "recharge")
				await _attendre(0.6)
		"objet", "ramasse":
			if perso.visible:
				var nom: String = ev.get("objet", "")
				perso.geste("soin" if nom == "trousse" else "tir" if nom == "grenade" else "recharge", 0.6)
				audio.jouer_en(self, perso.position, "soin" if nom == "trousse" else "recharge")
				if nom in ["grenade", "fumigene", "fusee"]:
					await _lancer(perso.position + Vector3(0, 1.6, 0), monde(ev["p"]))
				else:
					await _attendre(0.35)
		"matraque":
			perso.geste("tir", 0.4)
			audio.jouer_en(self, perso.position, "capture" if ev["touche"] else "griffe")
			Effets.gerbe(self, _persos[ev["cible"]].position + Vector3(0, 1.1, 0), Color(0.5, 0.8, 1.0), 16 if ev["touche"] else 4, 2.0, 0.5, 0.1)
			Effets.texte_flottant(self, _persos[ev["cible"]].position + Vector3(0, 2.2, 0),
				"paralysé" if ev["touche"] else "raté", CYAN)
			await _attendre(0.4)
		"capture":
			annonce.call("%s capturé vivant !" % u["nom"])
			audio.jouer("capture")
			Effets.gerbe(self, perso.position + Vector3(0, 1.0, 0), Color(0.6, 0.8, 1.0), 30, 2.0, 0.8, 0.12)
			await _attendre(0.5)
			perso.visible = false
		"explosion":
			await _exploser(ev["p"], ev["r"])
		"feu", "fumee":
			_maj_feux()
		"repere":
			if u["camp"] == 1:
				_persos[id].visible = ev["p"].z <= niveau
				_persos[id].position = monde(ev["p"])
				audio.jouer("radar", "Effets", -8.0)
				annonce.call("Contact : %s !" % u["nom"])
				_suivre(monde(ev["p"]))
				Effets.texte_flottant(self, monde(ev["p"]) + Vector3(0, 2.8, 0), "!", ROUGE)
				await _attendre(0.5)
		"bruit":
			var s: Dictionary = combat.unite(ev["de"])
			var d: Vector3 = monde(ev["p"]) - monde(s["p"])
			audio.jouer_en(self, monde(ev["p"]), "bruit_alien", 4.0)
			var l := _fantome(ev["p"] if case_visible(ev["p"]) else Vector3i(
				s["p"].x + signi(int(d.x)) * 3, s["p"].y + signi(int(d.z)) * 3, s["p"].z), ")))")
			create_tween().tween_property(l, "modulate:a", 0.0, 2.0).finished.connect(l.queue_free)
			annonce.call("%s entend du bruit %s." % [s["nom"].get_slice(" ", 0), _direction(d)])
			await _attendre(0.45)
		"faux_contact":
			audio.jouer_en(self, monde(ev["p"]), "bruit_alien", 2.0)
			await _attendre(0.2)
		"detection":
			audio.jouer("radar")
			for q: Vector3i in ev["cases"]:
				var l := _fantome(q, "◎")
				create_tween().tween_property(l, "modulate:a", 0.0, 4.0).set_delay(2.0).finished.connect(l.queue_free)
			annonce.call("Détecteur : %d signal(aux)." % ev["cases"].size())
			await _attendre(0.6)
		"reaction":
			if perso.visible:
				Effets.texte_flottant(self, perso.position + Vector3(0, perso.hauteur_tete + 0.5, 0), "RÉACTION !", AMBRE)
				await _attendre(0.25)
		"tour":
			annonce.call("Tour des Arrivants" if ev["camp"] == 1 else "À vous de jouer — tour %d" % combat.e["tour"])
			await _attendre(0.5)
		"panique":
			annonce.call("%s : %s !" % [u["nom"], {"panique": "panique", "fuite": "fuite", "tir": "tir incontrôlé"}[ev["forme"]]])
			await _attendre(0.5)
		"marque":
			Effets.texte_flottant(self, perso.position + Vector3(0, 2.4, 0), "MARQUÉ ◎", ROUGE)
			annonce.call("%s est marqué par un Sondeur." % u["nom"])
			await _attendre(0.4)
		"sape":
			Effets.texte_flottant(self, perso.position + Vector3(0, 2.4, 0), "moral -6", Color(0.75, 0.45, 1.0))
		"saisi":
			_persos[ev["par"]].geste("saisie", 0.8)
			annonce.call("Un Ravisseur emporte %s !" % u["nom"])
			await _attendre(0.6)
		"lache":
			perso.position = monde(u["p"])
		"enleve":
			perso.visible = false
			_persos[ev["par"]].visible = false
			annonce.call("%s a été enlevé." % u["nom"])
			await _attendre(0.6)
		"sauve":
			annonce.call("Un civil est à l'abri.")
			perso.visible = false
			await _attendre(0.3)
		"objectif":
			annonce.call("Objectif détruit !")
			await _exploser(ev["p"], 3)
		"fin":
			await _attendre(0.6)


func _direction(d: Vector3) -> String:
	var noms := ["au nord", "au nord-est", "à l'est", "au sud-est", "au sud", "au sud-ouest", "à l'ouest", "au nord-ouest"]
	return noms[wrapi(roundi(atan2(d.x, -d.z) / (PI / 4.0)), 0, 8)]


func _suivre(point: Vector3) -> void:
	var ecran := camera.unproject_position(point)
	var taille := get_viewport().get_visible_rect().size
	if camera.is_position_behind(point) or ecran.x < taille.x * 0.2 or ecran.x > taille.x * 0.8 \
			or ecran.y < taille.y * 0.2 or ecran.y > taille.y * 0.75:
		create_tween().tween_property(self, "cible_camera", Vector3(point.x, niveau * H, point.z), 0.3)


func _empreinte(p: Vector3i, rotation_: float) -> void:
	if Carte.sol(combat.e["carte"], p) != 2 and Carte.sol(combat.e["carte"], p) != 3:
		return
	var cote := Vector3(cos(rotation_), 0, -sin(rotation_)) * 0.17
	for s: float in [-1.0, 1.0]:
		Effets.marque(_etages[p.z], monde(p) + cote * s + Vector3(0, 0.012, 0), 0.3, Color(0.05, 0.08, 0.15, 0.45))


func _jouer_tir(ev: Dictionary, u: Dictionary, perso: Node3D) -> void:
	var visible_ := perso.visible
	var plat: Vector3 = monde(ev["vers"]) - monde(ev["de"])
	var melee: bool = ev["mode"] == "melee"
	if Vector2(plat.x, plat.z).length() > 0.1:
		perso.rotation.y = atan2(-plat.x, -plat.z)
	perso.geste("tir", 0.45)
	if melee:
		audio.jouer_en(self, monde(ev["de"]), ev["son"])
		await _attendre(0.2)
		Effets.gerbe(self, monde(ev["vers"]) + Vector3(0, 1.1, 0), Color(1.0, 0.4, 0.3), 10 if ev["touche"] else 3, 2.5, 0.4, 0.12)
		await _attendre(0.15)
		return
	var cinema: bool = Options.cinematiques and visible_ and u["camp"] == 0 and combat.e["camp"] == 0 \
		and not u["tourelle"] and plat.length() > 6.0 and _hasard.randf() < 0.55
	var avant := [cible_camera, angle, inclinaison, distance]
	if cinema:
		# Caméra à l'épaule du tireur.
		var cap := atan2(-plat.x, -plat.z)
		var t := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
		t.tween_property(self, "cible_camera", monde(ev["de"]) + plat * 0.35, 0.28)
		t.tween_property(self, "angle", angle + wrapf(cap + 0.35 - angle, -PI, PI), 0.28)
		t.tween_property(self, "inclinaison", 0.32, 0.28)
		t.tween_property(self, "distance", clampf(plat.length() * 0.75, 7.0, 16.0), 0.28)
		await t.finished
	else:
		await _attendre(0.08)
	var depart: Vector3 = perso.bouche.global_position if visible_ else monde(ev["de"]) + Vector3(0, 1.4, 0)
	var arrivee := monde(ev["vers"]) + Vector3(0, 1.15, 0)
	if not ev["touche"]:
		arrivee += Vector3(_hasard.randf_range(-0.9, 0.9), _hasard.randf_range(-0.5, 0.9), _hasard.randf_range(-0.9, 0.9))
		arrivee += (arrivee - depart).normalized() * 1.5
	# Les douilles tombent au pied du tireur et y restent un moment.
	if visible_ and str(ev["son"]).begins_with("tir"):
		for i in (3 if ev["mode"] == "rafale" else 1):
			Effets.debris(self, depart - Vector3(0, 0.15, 0), Vector3(0.035, 0.035, 0.09), _mat("douille"),
				Vector3(_hasard.randf_range(-1.6, 1.6), _hasard.randf_range(1.2, 2.4), _hasard.randf_range(-1.6, 1.6)), 25.0)
	var couleur := Color(1.0, 0.75, 0.35)
	var epais := 0.035
	match ev["son"]:
		"electro": couleur = CYAN
		"resonance":
			couleur = Color(0.8, 0.4, 1.0)
			epais = 0.09
		"alien_tir":
			couleur = Color(0.3, 1.0, 0.7)
			epais = 0.08
		"tir_lourd": epais = 0.07
	audio.jouer_en(self, depart, ev["son"])
	Effets.eclair(self, depart, couleur, 5.0, 7.0, 0.14)
	Effets.gerbe(self, depart, couleur, 6, 1.5, 0.12, 0.2)
	var duree := Effets.trace(self, depart, arrivee, couleur, epais)
	if u["camp"] == 0 and visible_ and not u["tourelle"] and ev["son"] != "resonance":
		var droite := Vector3(cos(perso.rotation.y), 0, -sin(perso.rotation.y))
		Effets.debris(self, depart - (arrivee - depart).normalized() * 0.4, Vector3(0.03, 0.03, 0.07), _mat("jaune"),
			droite * _hasard.randf_range(1.5, 2.5) + Vector3(0, 2.0, 0), 4.0)
	await _attendre(duree)
	Effets.gerbe(self, arrivee, couleur, 9 if ev["touche"] else 6, 2.5, 0.35, 0.09)
	Effets.eclair(self, arrivee, couleur, 1.5, 3.0, 0.2)
	if not ev["touche"]:
		var z: int = ev["vers"].z
		Effets.marque(_etages[z], Vector3(arrivee.x, z * H + 0.02, arrivee.z), _hasard.randf_range(0.2, 0.45), Color(0.02, 0.02, 0.02, 0.65))
		Effets.texte_flottant(self, monde(ev["vers"]) + Vector3(0, 2.0, 0), "raté", Color(0.75, 0.78, 0.85))
	await _attendre(0.1)
	if cinema:
		await _attendre(0.25)
		var t := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
		t.tween_property(self, "cible_camera", avant[0], 0.3)
		t.tween_property(self, "angle", avant[1], 0.3)
		t.tween_property(self, "inclinaison", avant[2], 0.3)
		t.tween_property(self, "distance", avant[3], 0.3)
		await t.finished


func _lancer(de: Vector3, vers: Vector3) -> void:
	var m := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.09
	s.height = 0.18
	m.mesh = s
	m.material_override = _mat("acier")
	add_child(m)
	var t := create_tween()
	var haut := 1.0 + de.distance_to(vers) * 0.18
	t.tween_method(func(v: float) -> void:
		m.position = de.lerp(vers, v) + Vector3(0, sin(v * PI) * haut, 0), 0.0, 1.0, 0.45)
	await t.finished
	m.queue_free()


func _exploser(p: Vector3i, rayon: int) -> void:
	var centre := monde(p) + Vector3(0, 0.8, 0)
	audio.jouer_en(self, centre, "explosion", 4.0)
	Effets.eclair(self, centre, Color(1.0, 0.6, 0.25), 14.0, rayon * 5.0, 0.5)
	Effets.gerbe(self, centre, Color(1.0, 0.55, 0.15), 50, 4.0 + rayon * 1.5, 0.6, 0.8)
	Effets.gerbe(self, centre, Color(1.0, 0.85, 0.5), 30, 9.0, 0.7, 0.1)
	Effets.gerbe(self, centre, Color(0.2, 0.2, 0.22, 0.7), 20, 2.0, 1.6, 1.4, false, 0.5)
	for i in 8:
		Effets.debris(self, centre, Vector3.ONE * _hasard.randf_range(0.06, 0.16), _mat("blindage"),
			Vector3(_hasard.randf_range(-6, 6), _hasard.randf_range(2, 8), _hasard.randf_range(-6, 6)), 5.0)
	Effets.marque(_etages[p.z], monde(p) + Vector3(0, 0.025, 0), rayon * C * 1.7, Color(0.015, 0.012, 0.01, 0.8))
	_secousse = 0.35
	await _attendre(0.4)


# --- Caméra et commandes -----------------------------------------------------------

func centrer(p: Vector3i, immediat: bool = false) -> void:
	var but := monde(p)
	if immediat:
		cible_camera = but
		_placer_camera()
	else:
		create_tween().tween_property(self, "cible_camera", but, 0.25)


func _placer_camera() -> void:
	var direction := Vector3(sin(angle) * cos(inclinaison), sin(inclinaison), cos(angle) * cos(inclinaison))
	var centre := cible_camera + Vector3(0, 0.6, 0)
	camera.position = centre + direction * distance
	camera.look_at_from_position(camera.position, centre)
	if _secousse > 0.0:
		camera.position += Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * _secousse


func _process(delta: float) -> void:
	# L'architecture vivante respire.
	if _matieres.has("veine"):
		(_matieres["veine"] as StandardMaterial3D).emission_energy_multiplier = 2.2 + sin(Time.get_ticks_msec() * 0.0024) * 1.3
	_temps += delta
	_secousse = move_toward(_secousse, 0.0, delta)
	var mouvement := Vector2.ZERO
	var touches := Options.touches
	if Input.is_physical_key_pressed(touches.get("gauche", 0)):
		mouvement.x -= 1
	if Input.is_physical_key_pressed(touches.get("droite", 0)):
		mouvement.x += 1
	if Input.is_physical_key_pressed(touches.get("haut", 0)):
		mouvement.y -= 1
	if Input.is_physical_key_pressed(touches.get("bas", 0)):
		mouvement.y += 1
	if mouvement != Vector2.ZERO:
		_deplacer_vue(mouvement * delta * distance * 0.9)
	if Input.is_physical_key_pressed(touches.get("tourner_g", 0)):
		angle -= delta * 1.8
	if Input.is_physical_key_pressed(touches.get("tourner_d", 0)):
		angle += delta * 1.8
	_meteo.position = cible_camera + Vector3(0, 12 if biome.get("meteo", "") != "sable" else 4, 0)
	_placer_camera()


func _deplacer_vue(d: Vector2) -> void:
	var droite := Vector3(cos(angle), 0, -sin(angle))
	var avant := Vector3(sin(angle), 0, cos(angle))
	cible_camera += droite * d.x + avant * d.y
	var carte: Dictionary = combat.e["carte"]
	cible_camera.x = clampf(cible_camera.x, 0, carte["w"] * C)
	cible_camera.z = clampf(cible_camera.z, 0, carte["h"] * C)


func _zoomer(f: float) -> void:
	distance = clampf(distance * f, 8.0, 55.0)


## Case désignée à l'écran : une unité d'abord, sinon le décor, sinon le sol.
func case_sous(point: Vector2) -> Vector3i:
	var meilleur := HORS
	var ecart := 42.0
	for id: int in _persos:
		var perso: Node3D = _persos[id]
		if not perso.visible:
			continue
		for hauteur: float in [0.6, 1.3]:
			var q := perso.position + Vector3(0, hauteur, 0)
			if camera.is_position_behind(q):
				continue
			var d := camera.unproject_position(q).distance_to(point)
			if d < ecart:
				ecart = d
				meilleur = combat.unite(id)["p"]
	if meilleur != HORS:
		return meilleur
	var origine := camera.project_ray_origin(point)
	var direction := camera.project_ray_normal(point)
	if direction.y >= -0.001:
		return HORS
	var carte: Dictionary = combat.e["carte"]
	for z in range(niveau, -1, -1):
		for hauteur: float in [1.0, 0.0]:
			var hit := origine + direction * ((z * H + hauteur - origine.y) / direction.y)
			var p := Vector3i(roundi(hit.x / C), roundi(hit.z / C), z)
			if not Carte.dans(carte, p):
				continue
			if hauteur > 0.0 and Carte.objet(carte, p) == 0:
				continue
			if Carte.sol(carte, p) != 0 or Carte.objet(carte, p) != 0:
				return p
	return HORS


func _ecart_doigts() -> Vector2:
	var positions := _doigts.values()
	return (positions[1] as Vector2) - (positions[0] as Vector2) if positions.size() == 2 else Vector2.ZERO


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_doigts[event.index] = event.position
			if _doigts.size() == 1:
				_appui = event.position
				_glisse = false
			else:
				_glisse = true
		else:
			_doigts.erase(event.index)
			if _doigts.is_empty() and not _glisse and not event.canceled:
				_cliquer(event.position)
	elif event is InputEventScreenDrag:
		var avant := _ecart_doigts()
		_doigts[event.index] = event.position
		if event.position.distance_to(_appui) > 14.0:
			_glisse = true
		if _doigts.size() == 1 and _glisse:
			_deplacer_vue(-event.relative * distance * 0.0016)
		elif _doigts.size() == 2:
			var apres := _ecart_doigts()
			if avant.length() > 1.0 and apres.length() > 1.0:
				_zoomer(avant.length() / apres.length())
				angle += avant.angle_to(apres)
			_deplacer_vue(-event.relative * distance * 0.0005)
	elif event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	elif event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			angle -= event.relative.x * 0.007
			inclinaison = clampf(inclinaison + event.relative.y * 0.005, 0.35, 1.45)
		elif event.button_mask & (MOUSE_BUTTON_MASK_MIDDLE | MOUSE_BUTTON_MASK_LEFT):
			if event.position.distance_to(_appui) > 8.0:
				_glisse = true
			if _glisse:
				_deplacer_vue(-event.relative * distance * 0.0016)
		else:
			var p := case_sous(event.position)
			if p != _survol:
				_survol = p
				case_survolee.emit(p)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			_zoomer(0.9)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			_zoomer(1.1)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_appui = event.position
				_glisse = false
			elif not _glisse:
				_cliquer(event.position)


func _cliquer(point: Vector2) -> void:
	var p := case_sous(point)
	if p != HORS:
		case_cliquee.emit(p)
