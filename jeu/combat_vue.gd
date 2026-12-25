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
const Terrain := preload("res://jeu/terrain.gd")
const Aides := preload("res://jeu/aides.gd")
const Qualite := preload("res://scripts/qualite.gd")
const Matieres := preload("res://jeu/matieres.gd")
const Decors := preload("res://jeu/decors.gd")
const Marqueurs := preload("res://jeu/marqueurs.gd")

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
var _energie_soleil := 1.0
var _soleil := DirectionalLight3D.new()
var _lampes: Array[Light3D] = []
var _meteo := GPUParticles3D.new()
var _etages: Array[Node3D] = []
var _terrain: RefCounted
var _cases := {} # indice -> Node3D
var _persos := {} # id -> Personnage
var _etiquettes := {} # id -> repère de l'unité
var reperes: Array = [] # zones nommées
var notes := {"chemin": [], "visee": []}
var _eclat := DirectionalLight3D.new() # lumière d'appoint sur les seuls personnages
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
	Decors.fenetres_eclairees = 0
	combat = combat_
	audio = audio_
	var e: Dictionary = combat.e
	biome = Donnees.lire("biomes")[e["biome"]]
	nuit = e["nuit"]
	_hasard.seed = 11
	var carte: Dictionary = e["carte"]
	_regler_climat(carte)
	_creer_ambiance()
	for z in carte["n"]:
		var etage := Node3D.new()
		add_child(etage)
		_etages.append(etage)
	_creer_sol()
	for z in carte["n"]:
		for y in carte["h"]:
			for x in carte["w"]:
				_construire_case(Vector3i(x, y, z))
	var rampe := Rect2()
	if not e["transport"].is_empty() and e["type"] != "defense":
		rampe = Rect2(_centre_transport() - Vector2(3.6, 4.2), Vector2(7.2, 8.0))
	Decors.parsemer(_etages, carte, e["biome"], _terrain, rampe)
	Decors.horizon(self, carte, e["biome"], _terrain)
	_creer_transport()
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
	_eclat.light_cull_mask = 2
	_eclat.light_color = Color(0.86, 0.92, 1.0)
	_eclat.light_energy = 1.1 if nuit else 0.45
	_eclat.shadow_enabled = false
	add_child(_eclat)
	var couche := CanvasLayer.new()
	couche.layer = -1
	add_child(couche)
	var voile_bords := ColorRect.new()
	voile_bords.mouse_filter = Control.MOUSE_FILTER_IGNORE
	voile_bords.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bords := ShaderMaterial.new()
	bords.shader = preload("res://shaders/vignette.gdshader")
	voile_bords.material = bords
	couche.add_child(voile_bords)
	var marqueurs := Marqueurs.new()
	marqueurs.vue = self
	couche.add_child(marqueurs)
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


## La neige et la pluie n'atteignent que les cases à ciel ouvert.
func _regler_climat(carte: Dictionary) -> void:
	Decors.vider()
	var abris := Image.create(carte["w"], carte["h"] * carte["n"], false, Image.FORMAT_R8)
	for z: int in carte["n"]:
		for y: int in carte["h"]:
			for x: int in carte["w"]:
				var couvert: bool = Carte.sol(carte, Vector3i(x, y, z)) in [5, 6]
				for dessus in range(z + 1, carte["n"]):
					couvert = couvert or Carte.sol(carte, Vector3i(x, y, dessus)) != 0
				abris.set_pixel(x, y + z * carte["h"], Color(1.0 if couvert else 0.0, 0, 0))
	var propre := Vector4()
	if not combat.e["transport"].is_empty() and combat.e["type"] != "defense":
		var c := _centre_transport() # la coque déborde de la soute, surtout vers l'arrière
		propre = Vector4(c.x - 7.8, c.y - 3.8, c.x + 7.8, c.y + 9.3)
	Matieres.climat(combat.e["biome"], biome["meteo"], abris, Vector3(carte["w"], carte["h"], carte["n"]), propre)


func appliquer_qualite(niveau_q: Dictionary) -> void:
	Qualite.appliquer(niveau_q, _env, _soleil, _lampes, _meteo, get_viewport())
	_env.tonemap_exposure *= float(biome.get("exposition", 1.0))
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		# Ce mode ajoute les lumières à ombres après coup, sans les compresser : la lune y brûle
		# les tenues claires, les sols pavés et la neige.
		_soleil.light_energy = _energie_soleil * (0.5 if (nuit or combat.e["biome"] == "base") and niveau_q["ombres"] else 1.0)
		if combat.e["biome"] in ["village", "fosse"]:
			_env.tonemap_exposure *= 0.75
	# Léger flou au loin, pour la profondeur, sur les réglages les plus beaux.
	if niveau_q.get("flou", false):
		var objectif := CameraAttributesPractical.new()
		objectif.dof_blur_far_enabled = true
		objectif.dof_blur_far_transition = 14.0
		objectif.dof_blur_amount = 0.06
		camera.attributes = objectif
	else:
		camera.attributes = null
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
	# Un ciel photographié, s'il existe, éclaire et se reflète à la place du ciel calculé.
	var photo := Matieres.ciel(String(combat.e["biome"]))
	if photo:
		var panorama := PanoramaSkyMaterial.new()
		panorama.panorama = photo
		_env.sky.sky_material = panorama
		_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	if nuit:
		# Nuit de cinéma : bleutée mais lisible, la lune dessine les formes.
		_env.ambient_light_color = Color(biome["nuit_ambiante"])
		if photo:
			_env.ambient_light_sky_contribution = 0.25
		else:
			_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env.glow_intensity = 0.7
	_env.glow_bloom = 0.04
	_env.fog_light_color = teinte.lightened(0.1)
	_env.fog_density = biome["brouillard"] * 0.45
	# Vu d'en haut, un brouillard éclairé par la lune blanchit toute l'image : il est léger, et ce
	# sont surtout les lampes et les lueurs des Arrivants qui s'y dessinent.
	_env.volumetric_fog_density = biome["brouillard"] * 0.4
	_env.volumetric_fog_ambient_inject = 0.0
	_env.volumetric_fog_gi_inject = 0.0
	_env.volumetric_fog_sky_affect = 0.0
	_env.volumetric_fog_albedo = Color(biome["lumiere"]).lightened(0.3)
	_env.adjustment_enabled = true
	_env.adjustment_contrast = 1.06
	_env.adjustment_saturation = biome.get("saturation", 1.0)
	_env.adjustment_color_correction = _etalonner(Color(biome.get("ombres", "#0a0d12")), Color(biome.get("clairs", "#fff6ea")))
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	_soleil.light_color = Color(biome["lumiere"]) if nuit or biome["nom"] == "Désert" else Color(1.0, 0.95, 0.88)
	_soleil.light_energy = float(biome["nuit_cle"]) if nuit else float(biome.get("jour_cle", 1.5))
	_energie_soleil = _soleil.light_energy
	_soleil.light_volumetric_fog_energy = 0.05
	# La lune passe derrière la scène et détache les silhouettes ; le jour, ombres longues.
	_soleil.rotation_degrees = Vector3(-40, 152, 0) if nuit else (Vector3(-26, 52, 0) if biome["nom"] == "Désert" else Vector3(-48, 34, 0))
	_soleil.light_angular_distance = 0.6
	_soleil.light_specular = 0.3 if nuit else 0.7 # sinon les sols mouillés virent au blanc
	_soleil.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_soleil.directional_shadow_max_distance = 90
	add_child(_soleil)
	# Appoint sans ombre, du côté de la caméra : les faces sombres gardent leur dessin.
	var appoint := DirectionalLight3D.new()
	appoint.light_color = Color(biome["nuit_ambiante"]).lightened(0.35) if nuit else Color(0.72, 0.82, 1.0)
	appoint.light_energy = float(biome["nuit_appoint"]) if nuit else float(biome.get("jour_appoint", 0.25))
	appoint.light_specular = 0.15
	appoint.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	appoint.rotation_degrees = Vector3(-50, 10, 0) if nuit else Vector3(-35, -140, 0)
	add_child(appoint)


## Étalonnage de cinéma : les ombres prennent une teinte, les clairs une autre, les gris restent en place.
static func _etalonner(ombres: Color, clairs: Color) -> GradientTexture1D:
	var g := Gradient.new()
	var lieux := PackedFloat32Array()
	var teintes := PackedColorArray()
	for i in 17:
		var t := i / 16.0
		var o := pow(1.0 - t, 3.0)
		var c := smoothstep(0.45, 1.0, t)
		lieux.append(t)
		teintes.append(Color(t * lerpf(1.0, clairs.r, c) + ombres.r * o, t * lerpf(1.0, clairs.g, c) + ombres.g * o,
			t * lerpf(1.0, clairs.b, c) + ombres.b * o))
	g.offsets = lieux
	g.colors = teintes
	var image := GradientTexture1D.new()
	image.gradient = g
	image.width = 256
	return image


func _mat(nom: String) -> Material:
	return Matieres.materiau({"jaune": "peint_jaune", "rouge": "peint_rouge"}.get(nom, nom))


func _creer_sol() -> void:
	var carte: Dictionary = combat.e["carte"]
	_terrain = Terrain.new(carte, biome, combat.e["biome"])
	for z in carte["n"]:
		var sol_etage: MeshInstance3D = _terrain.etage(z)
		if sol_etage != null:
			_etages[z].add_child(sol_etage)
	add_child(_terrain.paysage())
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
	Decors.case(n, carte, p, combat.e["biome"], nuit, rng)
	if o == Carte.Obj.CUVE:
		var danger := Label3D.new()
		danger.text = "⚠"
		danger.font_size = 72
		danger.pixel_size = 0.005
		danger.modulate = Color(1.0, 0.85, 0.2)
		danger.outline_size = 14
		danger.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		danger.position = Vector3(0, 2.25, 0)
		n.add_child(danger)


## Le transport posé derrière sa zone, hors de la carte quand elle touche un bord.
func _centre_transport() -> Vector2:
	var cases: Array = combat.e["transport"]
	var bas := Vector2(cases[0].x, cases[0].y)
	var haut := bas
	for p: Vector3i in cases:
		bas = bas.min(Vector2(p.x, p.y))
		haut = haut.max(Vector2(p.x, p.y))
	return (bas + haut) / 2.0 * C


func _creer_transport() -> void:
	var cases: Array = combat.e["transport"]
	if cases.is_empty() or combat.e["type"] == "defense":
		return
	# La soute est toujours au sud de la carte, ouverte vers le nord.
	var centre := _centre_transport()
	Decors.poser(self, "navette", Vector3(centre.x, 0, centre.y), PI)
	for z: float in [-1.2, 1.2]:
		var lampe := OmniLight3D.new()
		lampe.light_color = Color(1.0, 0.72, 0.42)
		lampe.light_energy = 1.5
		lampe.omni_range = 5.0
		lampe.position = Vector3(centre.x, 1.9, centre.y + z)
		add_child(lampe)
	# Phares et rampe : la sortie se lit tout de suite.
	var seuil := SpotLight3D.new()
	seuil.light_color = Color(1.0, 0.86, 0.66)
	seuil.light_energy = 5.0
	seuil.spot_range = 13.0
	seuil.spot_angle = 44.0
	seuil.position = Vector3(centre.x, 2.4, centre.y - 2.2)
	seuil.rotation = Vector3(-0.42, 0, 0)
	seuil.light_volumetric_fog_energy = 0.6
	add_child(seuil)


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
		lumiere.light_energy = 5.5 if combat.e["biome"] in ["ville", "industriel"] else 4.2
		lumiere.light_size = 0.12
		lumiere.shadow_caster_mask = 0xFFFFF & ~4
		lumiere.light_volumetric_fog_energy = 1.6
		lumiere.omni_range = l["r"] * C * 1.5
		lumiere.omni_attenuation = 1.2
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
		Decors.poser(perso, "tourelle")
		perso.add_child(perso.bouche)
		perso.bouche.position = Vector3(0, 1.22, -0.98)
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
		perso.equiper(u["arme"])
		if nuit:
			var torche := SpotLight3D.new()
			torche.position = Vector3(0.15, 1.35, -0.45)
			torche.rotation_degrees.x = -10
			torche.light_color = Color(0.85, 0.92, 1.0)
			torche.light_energy = 3.0
			torche.light_volumetric_fog_energy = 0.25
			torche.spot_range = 14.0
			torche.spot_angle = 26
			perso.add_child(torche)
			_lampes.append(torche)
	for m: MeshInstance3D in perso.find_children("*", "MeshInstance3D", true, false):
		m.layers = 3
	_etiquettes[id] = {"camp": u["camp"], "nom": "", "ratio": 1.0, "statut": "", "visible": true, "choisi": false}


func _creer_zones() -> void:
	for paire: Array in [[combat.e["transport"], Color(0.3, 1.0, 0.55, 0.8), "TRANSPORT"],
			[combat.e["sortie"], Color(1.0, 0.7, 0.3, 0.9), "PASSAGE"]]:
		var cases: Array = paire[0]
		if cases.is_empty() or (paire[2] == "TRANSPORT" and combat.e["type"] == "defense"):
			continue
		var ensemble := {}
		var centre := Vector3.ZERO
		for p: Vector3i in cases:
			ensemble[p] = true
			centre += monde(p)
		for z in _etages.size():
			var ici := {}
			for p: Vector3i in ensemble:
				if p.z == z:
					ici[p] = true
			Aides.zone(_etages[z], ici, Color(paire[1], 0.55), 0.0, 0.055, 0.2)
		var milieu := centre / cases.size()
		reperes.append({"p": milieu + Vector3(0, 0.15, 0), "z": roundi(milieu.y / H), "texte": paire[2],
			"couleur": Color(paire[1], 1.0)})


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
	_brume_image.fill(Color(1, 0, 0))
	_brume_texture = ImageTexture.create_from_image(_brume_image)
	m.set_shader_parameter("carte", _brume_texture)
	m.set_shader_parameter("jour", 0.0 if nuit or combat.e["biome"] == "base" else 1.0)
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
		_brume_image.set_pixel(k % w, k / w, Color(0.0 if _vu[k] else (0.5 if _explore[k] else 1.0), 0, 0))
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
	var info: Dictionary = _etiquettes[u["id"]]
	info["visible"] = not u["mort"]
	info["ratio"] = float(u["pv"]) / maxf(1.0, u["pv_max"])
	info["statut"] = ""
	if u["camp"] == 0:
		info["nom"] = String(u["nom"]).get_slice(" ", 0)
		if u["a_terre"]:
			info["statut"] = "À TERRE (%d)" % u["agonie"]
		elif u["saigne"]:
			info["statut"] = "Saigne"
		elif u["panique"] != "":
			info["statut"] = "Panique"
	elif u["camp"] == 1:
		info["nom"] = u["nom"]
		if u["paralysie"] > 0:
			info["statut"] = "Paralysie %d" % u["paralysie"]
	else:
		info["nom"] = "Civil"


func selectionner(u: Dictionary) -> void:
	for id: int in _etiquettes:
		_etiquettes[id]["choisi"] = not u.is_empty() and id == u["id"]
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
				l.light_color = Color(1.0, 0.38, 0.06)
				l.light_energy = 0.7
				l.light_volumetric_fog_energy = 0.15
				l.omni_range = 4.5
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
	notes = {"chemin": [], "visee": []}
	for n: Node3D in [_surlignage, _trajet, _visee]:
		for enfant in n.get_children():
			enfant.queue_free()


## Contour des cases atteignables : ambre si l'on peut encore tirer ensuite, bleu au-delà.
func montrer_portee(zone: Dictionary, pa: int, reserve: int, _occupees: Dictionary) -> void:
	for enfant in _surlignage.get_children():
		enfant.queue_free()
	var proches := {}
	var toutes := {}
	for p: Vector3i in zone:
		if p.z > niveau:
			continue
		toutes[p] = true
		if pa - zone[p][0] >= reserve:
			proches[p] = true
	if toutes.size() < 2:
		return
	Aides.zone(_surlignage, _sans_trous(proches), Color(1.0, 0.70, 0.30, 0.85), 0.0, 0.07, 0.3)
	Aides.zone(_surlignage, _sans_trous(toutes), Color(0.45, 0.78, 1.0, 0.5), 0.0, 0.065, 0.3)


func _sans_trous(cases: Dictionary) -> Dictionary:
	var plein := cases.duplicate()
	var voisines := [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0)]
	for passe in 2:
		for p: Vector3i in plein.keys():
			for d: Vector3i in voisines:
				var q: Vector3i = p + d
				if plein.has(q) or not Carte.dans(combat.e["carte"], q) or Carte.objet(combat.e["carte"], q) == 0:
					continue
				var autour := 0
				for d2: Vector3i in voisines:
					autour += 1 if plein.has(q + d2) else 0
				if autour >= 3:
					plein[q] = true
	return plein


func montrer_chemin(chemin: Array, texte: String) -> void:
	for enfant in _trajet.get_children():
		enfant.queue_free()
	notes["chemin"] = []
	if chemin.is_empty():
		return
	var points: Array = []
	for p: Vector3i in chemin:
		points.append(monde(p) + Vector3(0, 0.09, 0))
	Aides.trace(_trajet, points, Color(0.45, 0.95, 1.0, 0.95))
	Aides.anneau(_trajet, points[-1], 0.55, Color(0.45, 0.95, 1.0, 0.95))
	notes["chemin"] = [monde(chemin[-1]) + Vector3(0, 0.7, 0), texte, Color(0.6, 0.95, 1.0)]


## Ligne de tir : verte si la vue est dégagée, rouge sinon.
func montrer_visee(de: Vector3i, vers: Vector3i, degagee: bool, texte: String) -> void:
	for enfant in _visee.get_children():
		enfant.queue_free()
	notes["visee"] = []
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
	Aides.anneau(_visee, monde(vers) + Vector3(0, 0.08, 0), 0.7, Color(couleur, 0.95))
	if texte != "":
		notes["visee"] = [monde(vers) + Vector3(0, 3.0, 0), texte, Color(couleur, 1.0)]


func montrer_zone(p: Vector3i, rayon: float, couleur: Color) -> void:
	for enfant in _visee.get_children():
		enfant.queue_free()
	notes["visee"] = []
	var r := int(ceil(rayon))
	var cases := {}
	for y in range(p.y - r, p.y + r + 1):
		for x in range(p.x - r, p.x + r + 1):
			var q := Vector3i(x, y, p.z)
			if Carte.dans(combat.e["carte"], q) and Carte.distance(p, q) <= rayon + 0.5:
				cases[q] = true
	Aides.zone(_visee, cases, Color(couleur, 0.95), 0.14, 0.08)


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
			# Une voiture ou un conteneur couvre plusieurs cases : ses voisines se redessinent.
			if detruit == Carte.Obj.GROS:
				for d: Vector3i in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0)]:
					for k in range(1, 4):
						var q: Vector3i = ev["p"] + d * k
						if not Carte.dans(combat.e["carte"], q) or Carte.objet(combat.e["carte"], q) != Carte.Obj.GROS:
							break
						_construire_case(q)
		"tir":
			await _jouer_tir(ev, u, perso)
		"degats":
			if perso.visible:
				perso.toucher()
				if ev["n"] > 0:
					var alien: bool = u["camp"] == 1
					var z: int = u["p"].z
					Effets.sang(self, _etages[z], perso.position + Vector3(0, 1.1, 0), z * H,
						Color(0.25, 0.85, 0.95, 0.85) if alien else Color(0.45, 0.02, 0.02, 0.95), alien)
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
				perso.geste("soin" if nom == "trousse" else "lancer" if nom in ["grenade", "fumigene", "fusee"] else "recharge",
					0.9 if nom == "trousse" else 0.7)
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
	Effets.eclair(self, depart, couleur, 2.2, 5.0, 0.14)
	var axe := (arrivee - depart).normalized()
	Effets.bouche(self, depart, axe, couleur, 0.95 if epais > 0.05 else 0.7)
	var duree := Effets.trace(self, depart, arrivee, couleur, epais)
	if u["camp"] == 0 and visible_ and not u["tourelle"] and ev["son"] != "resonance":
		var droite := Vector3(cos(perso.rotation.y), 0, -sin(perso.rotation.y))
		Effets.debris(self, depart - (arrivee - depart).normalized() * 0.4, Vector3(0.03, 0.03, 0.07), _mat("jaune"),
			droite * _hasard.randf_range(1.5, 2.5) + Vector3(0, 2.0, 0), 4.0)
	await _attendre(duree)
	Effets.impact(self, arrivee, axe, couleur, ev["touche"])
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
	Effets.eclair(self, centre, Color(1.0, 0.55, 0.2), 6.0, rayon * 4.5, 0.5)
	Effets.explosion(self, centre, float(rayon))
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
	_eclat.rotation = Vector3(-0.6, angle + 0.55, 0)
	if camera.attributes is CameraAttributesPractical:
		(camera.attributes as CameraAttributesPractical).dof_blur_far_distance = distance + 13.0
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
				for u: Dictionary in combat.e["unites"]:
					if _etiquettes.has(u["id"]):
						_etiquettes[u["id"]]["survol"] = u["p"] == p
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
