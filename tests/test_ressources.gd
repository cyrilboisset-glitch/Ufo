## Tous les modèles, textures et décors demandés par le jeu existent, dans chaque milieu.
extends "res://tests/base.gd"

const Donnees := preload("res://regles/donnees.gd")
const Generateur := preload("res://regles/generateur.gd")
const Carte := preload("res://regles/carte.gd")
const Decors := preload("res://jeu/decors.gd")
const Matieres := preload("res://jeu/matieres.gd")
const Terrain := preload("res://jeu/terrain.gd")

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
	_modeles()
	for biome: String in MISSIONS:
		_milieu(biome)
	OS.remove_logger(_releve)
	terminer()


func _modeles() -> void:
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
	verifier(_releve.erreurs.is_empty(), "%s : %s" % [biome, " | ".join(_releve.erreurs.slice(0, 3))])
	racine.free()
