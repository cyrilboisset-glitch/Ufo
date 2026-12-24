## Sauvegardes : campagne et, s'il y a lieu, combat en cours.
extends RefCounted

const VERSION := 1
const DOSSIER := "user://sauvegardes"
const EMPLACEMENTS := ["auto", "manuel1", "manuel2", "manuel3", "acier"]


static func chemin(nom: String) -> String:
	return "%s/%s.sav" % [DOSSIER, nom]


static func ecrire(nom: String, campagne: Dictionary, combat: Dictionary = {}, mission: int = -1) -> bool:
	DirAccess.make_dir_recursive_absolute(DOSSIER)
	# Écriture dans un fichier à côté, puis renommage : une coupure ne casse rien.
	var tmp := chemin(nom) + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_var({"version": VERSION, "quand": int(Time.get_unix_time_from_system()),
		"campagne": campagne, "combat": combat, "mission": mission})
	f.close()
	return DirAccess.rename_absolute(tmp, chemin(nom)) == OK


static func lire(nom: String) -> Dictionary:
	if not FileAccess.file_exists(chemin(nom)):
		return {}
	var f := FileAccess.open(chemin(nom), FileAccess.READ)
	if f == null or f.get_length() < 8:
		return {}
	var d: Variant = f.get_var()
	if not d is Dictionary or d.get("version", 0) != VERSION:
		return {}
	return d


static func effacer(nom: String) -> void:
	if FileAccess.file_exists(chemin(nom)):
		DirAccess.remove_absolute(chemin(nom))


## Sauvegardes présentes, la plus récente d'abord : [{nom, quand, date, difficulte}].
static func liste() -> Array:
	var resultat: Array = []
	for nom: String in EMPLACEMENTS:
		var d := lire(nom)
		if not d.is_empty():
			resultat.append({"nom": nom, "quand": d["quand"], "t": d["campagne"]["t"],
				"difficulte": d["campagne"]["difficulte"], "en_combat": not d["combat"].is_empty()})
	resultat.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["quand"] > b["quand"])
	return resultat
