## Repère les fermetures brutales sur téléphone.
##
## Un témoin est posé tant que le jeu est à l'écran. S'il est encore là au démarrage suivant, le jeu
## s'était arrêté tout seul : on baisse les graphismes, et on montre au joueur où il en était.
extends RefCounted

const TEMOIN := "user://temoin.cfg"
const SECOURS := "user://override.cfg" # lu par le moteur au démarrage (project.godot)

static var actif := false
static var plantages := 0 # fermetures brutales de suite
static var rapport := "" # à montrer après une fermeture brutale
static var _etape := "démarrage"


static func demarrer() -> void:
	actif = OS.has_feature("mobile") or "--garde" in OS.get_cmdline_user_args()
	rapport = ""
	if not actif:
		return
	var f := ConfigFile.new()
	f.load(TEMOIN)
	plantages = int(f.get_value("jeu", "plantages", 0))
	if f.get_value("jeu", "ouvert", false):
		plantages += 1
		rapport = _rapport(str(f.get_value("jeu", "etape", "?")), str(f.get_value("jeu", "version", "?")))
	_etape = "démarrage"
	_ecrire(true)


## À appeler avant chaque moment délicat : c'est ce qu'on lira après un plantage.
static func etape(nom: String) -> void:
	_etape = nom
	_ecrire(true)


## Application en arrière-plan : Android peut la fermer sans que ce soit un plantage.
static func pause() -> void:
	_ecrire(false)


static func reprise() -> void:
	_ecrire(true)


## Une mission menée à son terme prouve que les réglages actuels tiennent.
static func reussite() -> void:
	plantages = 0
	_ecrire(true)


## Après deux plantages de suite, le prochain lancement passe par OpenGL au lieu de Vulkan.
static func secourir() -> bool:
	if plantages < 2 or RenderingServer.get_current_rendering_method() == "gl_compatibility":
		return false
	var f := ConfigFile.new()
	f.set_value("rendering", "renderer/rendering_method", "gl_compatibility")
	f.set_value("rendering", "renderer/rendering_method.mobile", "gl_compatibility")
	return f.save(SECOURS) == OK


static func _ecrire(ouvert: bool) -> void:
	if not actif:
		return
	var f := ConfigFile.new()
	f.set_value("jeu", "ouvert", ouvert)
	f.set_value("jeu", "etape", _etape)
	f.set_value("jeu", "plantages", plantages)
	f.set_value("jeu", "version", ProjectSettings.get_setting("application/config/version", "?"))
	f.save(TEMOIN)


static func _rapport(etape_: String, version: String) -> String:
	var memoire: int = OS.get_memory_info().get("physical", 0)
	var lignes := PackedStringArray([
		"Version %s · arrêt à l'étape : %s" % [version, etape_],
		"Appareil : %s · %s %s" % [OS.get_model_name(), OS.get_name(), OS.get_version()],
		"Image : %s · %s · %s" % [RenderingServer.get_video_adapter_name(),
			RenderingServer.get_video_adapter_api_version(), RenderingServer.get_current_rendering_method()],
		"Mémoire : %.1f Go · arrêt n° %d" % [memoire / 1073741824.0, plantages],
	])
	lignes.append_array(_dernieres_erreurs())
	return "\n".join(lignes)


## Les dernières erreurs écrites par le moteur pendant la séance précédente.
static func _dernieres_erreurs() -> PackedStringArray:
	var dossier := "user://logs/"
	var avant := ""
	for nom in DirAccess.get_files_at(dossier):
		# Le moteur renomme l'ancien journal « godot<date>.log » : le plus récent est le dernier.
		if nom.begins_with("godot") and nom != "godot.log" and nom > avant:
			avant = nom
	var trouvees := PackedStringArray()
	if avant != "":
		for l in FileAccess.get_file_as_string(dossier + avant).split("\n"):
			if "ERROR" in l:
				trouvees.append(l.strip_edges().left(160))
	return trouvees.slice(maxi(0, trouvees.size() - 6))
