## Accès aux fichiers de data/ (lus une seule fois).
extends RefCounted

static var _cache := {}


static func lire(nom: String) -> Variant:
	if not _cache.has(nom):
		var contenu: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/%s.json" % nom))
		assert(contenu != null, "Fichier de données illisible : " + nom)
		_cache[nom] = contenu
	return _cache[nom]
