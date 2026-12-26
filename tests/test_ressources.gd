## Tous les modèles, textures et décors demandés par le jeu existent, dans chaque milieu.
extends "res://tests/base.gd"

const Donnees := preload("res://regles/donnees.gd")
const Generateur := preload("res://regles/generateur.gd")
const Carte := preload("res://regles/carte.gd")
const Decors := preload("res://jeu/decors.gd")
const Matieres := preload("res://jeu/matieres.gd")
const Terrain := preload("res://jeu/terrain.gd")
const Toits := preload("res://jeu/toits.gd")
const Massif := preload("res://jeu/massif.gd")

const MISSIONS := {"village": "crash", "foret": "crash", "desert": "crash", "ville": "ville",
	"industriel": "crash", "nid": "nid", "fosse": "fosse1", "base": "defense"}


## Compte les erreurs du moteur : un modèle absent n'arrête pas le jeu, il laisse un trou.
class Releve extends Logger:
	var erreurs: Array[String] = []

	func _log_error(_fonction: String, fichier: String, ligne: int, code: String, raison: String, _notifier: bool,
			type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type != Logger.ERROR_TYPE_WARNING:
			erreurs.append("%s:%d %s %s" % [fichier, ligne, code, raison])


var _releve := Releve.new()


func _init() -> void:
	OS.add_logger(_releve)
	Matieres.petit = true
	_boucles()
	_modeles()
	for biome: String in MISSIONS:
		_milieu(biome)
	OS.remove_logger(_releve)
	terminer()


## Une boucle qui finit après le dernier échantillon fait planter Android.
func _boucles() -> void:
	var audio: Node = preload("res://jeu/audio.gd").new()
	var noms := ["musique_calme", "musique_tension", "musique_combat", "ambiance_vent", "ambiance_pluie",
		"ambiance_sirene", "ambiance_industrie", "ambiance_organique"]
	for nom: String in noms:
		var son: AudioStreamWAV = audio.son(nom)
		verifier(son.loop_mode != AudioStreamWAV.LOOP_DISABLED and son.loop_end < son.data.size() / 2,
			"boucle de %s dans le son" % nom)
	audio.get("_ambiance").free() # pas encore placé dans l'arbre : à libérer à part
	audio.free()


func _modeles() -> void:
	# Noms composés dans jeu/personnage.gd.
	for sexe: String in ["h", "f"]:
		for corps: String in ["civil_", "civil2_", "civil3_", "soldat_treillis_", "soldat_composite_", "soldat_egide_"]:
			verifier(ResourceLoader.exists("res://modeles/%s%s.scn" % [corps, sexe]), "modèle %s%s" % [corps, sexe])
	for f in DirAccess.get_files_at("res://modeles"):
		if not f.ends_with(".scn"):
			continue
		var scene: Node = load("res://modeles/" + f).instantiate()
		for m: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			for s in m.mesh.get_surface_count():
				var nom := (m.mesh as ArrayMesh).surface_get_name(s)
				var image := ""
				if nom.begins_with("m_"):
					image = nom
				elif nom.begins_with("photo_"):
					image = "p_" + nom.trim_prefix("photo_")
				if image != "":
					for suffixe: String in ["a", "n", "o"]:
						verifier(FileAccess.file_exists("res://textures/%s_%s.img" % [image, suffixe]),
							"%s : texture %s_%s" % [f, image, suffixe])
		scene.free()


func _milieu(biome: String) -> void:
	_releve.erreurs.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var cfg := {"type": MISSIONS[biome], "biome": biome, "nb_soldats": 8, "nb_aliens": 6, "nb_civils": 4}
	if biome == "base":
		cfg["base"] = {Vector2i(3, 2): {"type": "puits", "reste": 0}, Vector2i(2, 2): {"type": "quartiers", "reste": 0},
			Vector2i(4, 2): {"type": "hangar", "reste": 0}, Vector2i(3, 3): {"type": "atelier", "reste": 0}}
	var plan := Generateur.generer(cfg, rng)
	var carte: Dictionary = plan["carte"]
	var racine := Node3D.new()
	# Chaque sorte d'objet, plusieurs fois : le tirage choisit entre des variantes.
	var p := Vector3i(carte["w"] / 2, carte["h"] / 2, 0)
	var avant := Carte.objet(carte, p)
	for objet: int in Carte.Obj.values():
		Carte.poser(carte, p, objet)
		for essai in 24:
			Decors.case(racine, carte, p, biome, essai % 2 == 0, rng)
	Carte.poser(carte, p, avant)
	var etages: Array = []
	for z in carte["n"]:
		etages.append(Node3D.new())
		racine.add_child(etages[z])
	var terrain := Terrain.new(carte, Donnees.lire("biomes")[biome], biome)
	Decors.parsemer(etages, carte, biome, terrain)
	Decors.horizon(racine, carte, biome, terrain)
	_bati(racine, carte, biome)
	verifier(_releve.erreurs.is_empty(), "%s : %s" % [biome, " | ".join(_releve.erreurs.slice(0, 3))])
	racine.free()


## Toits et parois : complets dès le départ, ouverts dès qu'un mur tombe ou que quelqu'un est dedans.
func _bati(racine: Node3D, carte: Dictionary, biome: String) -> void:
	if Massif.concerne(biome):
		var parois := Massif.new()
		racine.add_child(parois)
		parois.batir(carte, biome)
		verifier(parois.get_child_count() > 0, "%s : des parois" % biome)
		return
	var toits := Toits.new()
	racine.add_child(toits)
	toits.batir(carte, biome, true, {})
	if biome in ["ville", "village", "foret", "industriel"]:
		verifier(not toits.batiments.is_empty(), "%s : des bâtiments ont un toit" % biome)
	for b: Dictionary in toits.batiments:
		for q: Vector2i in b["interieur"]:
			verifier(not Carte.objet(carte, Vector3i(q.x, q.y, 0)) in Toits.PAROIS, "%s : intérieur sans mur" % biome)
	if toits.batiments.is_empty():
		return
	var premier: Dictionary = toits.batiments[0]
	var dedans: Vector2i = premier["interieur"][0]
	var ou := Vector3(dedans.x * 1.5, 0.9, dedans.y * 1.5)
	var ciel := ou + Vector3(0, 30, 0)
	verifier(toits.suivre(ciel, [ou], 0, 0.08) and not premier["ferme"], "%s : le toit s'écarte" % biome)
	for i in 8:
		toits.suivre(ciel, [], 0, 0.08)
	verifier(premier["ferme"], "%s : le toit revient" % biome)
	var avant := toits.batiments.size()
	var mur: Vector2i = premier["murs"].keys()[0]
	carte["ruines"] = {Carte.index(carte, Vector3i(mur.x, mur.y, 0)): Carte.Obj.MUR}
	verifier(Toits.reperer(carte).size() == avant - 1, "%s : pas de toit sur une maison éventrée" % biome)
	carte.erase("ruines")
