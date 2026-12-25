## Porte d'entrée de la compression des textures.
##
## Le calcul est dans compression_gpu.gd, chargé seulement là où il peut fonctionner : le navigateur
## ne connaît pas RenderingDevice et refuserait le script entier.
extends RefCounted

static var forcer := false # pour les essais sans carte graphique
static var _outil: GDScript


## Image avec ses niveaux réduits → même image compressée (ou l'originale si c'est impossible).
static func compresser(image: Image, relief: bool) -> Image:
	if OS.has_feature("web"):
		return image
	if _outil == null:
		_outil = load("res://jeu/compression_gpu.gd")
	_outil.set("forcer", forcer)
	return _outil.call("compresser", image, relief)


## À appeler en quittant.
static func fermer() -> void:
	if _outil != null:
		_outil.call("fermer")
		_outil = null
