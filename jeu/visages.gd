## Choisit l'apparence d'une personne (tête, teint, cheveux, yeux, barbe) à partir d'un numéro.
extends RefCounted

static var _fiches := {}


static func fiches() -> Dictionary:
	if _fiches.is_empty():
		_fiches = JSON.parse_string(FileAccess.get_file_as_string("res://data/visages.json"))
	return _fiches


## Les numéros impairs sont des femmes : les prénoms suivent la même règle.
static func choisir(graine: int) -> Dictionary:
	var f := fiches()
	var sexe := "f" if graine % 2 == 1 else "h"
	var rng := RandomNumberGenerator.new()
	rng.seed = graine * 2654435761 + 11
	var noms: Array = f[sexe].keys()
	# Deux numéros voisins n'ont jamais la même tête.
	var tete: String = noms[posmod((graine >> 1) * 3 + (graine >> 4), noms.size())]
	var fiche: Dictionary = f[sexe][tete]
	rng.randi()
	var barbes: Array = fiche.get("barbes", [""])
	return {
		"sexe": sexe, "tete": tete,
		"teint": _couleur(f["teints"], fiche["teints"], rng),
		"cheveux": _couleur(f["cheveux"], fiche["cheveux"], rng),
		"yeux": _couleur(f["yeux"], fiche["yeux"], rng),
		"coupe": fiche["coupes"][rng.randi() % fiche["coupes"].size()],
		"barbe": barbes[rng.randi() % barbes.size()],
		"rase": clampf(float(fiche.get("rase", 0.0)) + rng.randf_range(-0.15, 0.25), 0.0, 1.0),
	}


static func _couleur(table: Dictionary, noms: Array, rng: RandomNumberGenerator) -> Color:
	var c: Array = table[noms[rng.randi() % noms.size()]]
	var clair := rng.randf_range(0.94, 1.06)
	return Color(c[0] * clair, c[1] * clair, c[2] * clair)
