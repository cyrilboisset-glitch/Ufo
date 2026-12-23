## Mesure les images/s de chaque niveau compatible avec le moteur de rendu lancé.
## Options (après --) : --diagnostic --chauffe=S --duree=S --sortie=DOSSIER --disque=TYPE
extends Node

const Qualite := preload("res://scripts/qualite.gd")
const Mesures := preload("res://scripts/mesures.gd")

var vitrine: Node3D


func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_executer.call_deferred()


func _option(nom: String, defaut: String) -> String:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--%s=" % nom):
			return argument.split("=", true, 1)[1]
	return defaut


func _executer() -> void:
	var dossier := _option("sortie", ProjectSettings.globalize_path("res://resultats"))
	DirAccess.make_dir_recursive_absolute(dossier)
	var chauffe := float(_option("chauffe", "6"))
	var duree := float(_option("duree", "15"))
	var rendu: String = RenderingServer.get_current_rendering_method()
	for cle: String in Qualite.compatibles(vitrine.niveaux, rendu):
		print("Mesure du niveau %s..." % cle)
		vitrine.choisir_niveau(cle)
		vitrine.regler_orbite(0.0)
		await get_tree().create_timer(chauffe).timeout
		var durees := PackedFloat64Array()
		var debut := Time.get_ticks_usec()
		var avant := debut
		while Time.get_ticks_usec() - debut < duree * 1e6:
			vitrine.regler_orbite((avant - debut) / (duree * 1e6))
			await get_tree().process_frame
			var maintenant := Time.get_ticks_usec()
			durees.append((maintenant - avant) / 1e6)
			avant = maintenant
		vitrine.regler_orbite(0.0)
		await get_tree().create_timer(0.5).timeout
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		image.save_png(dossier.path_join("capture_%s.png" % cle))
		var mesure := Mesures.resumer(durees)
		mesure.merge({"niveau": cle, "nom": vitrine.niveaux[cle]["nom"],
			"objectif_ips": int(vitrine.niveaux[cle]["objectif_ips"]),
			"resolution": "%d×%d" % [image.get_width(), image.get_height()]})
		_ecrire(dossier.path_join("mesure_%s.json" % cle), JSON.stringify(mesure, "  "))
		_ecrire_rapport(dossier)
	get_tree().quit()


func _ecrire_rapport(dossier: String) -> void:
	var resultats: Array = []
	for cle: String in Qualite.ORDRE:
		var chemin := dossier.path_join("mesure_%s.json" % cle)
		if FileAccess.file_exists(chemin):
			resultats.append(JSON.parse_string(FileAccess.get_file_as_string(chemin)))
	var types := ["autre", "intégrée", "dédiée", "virtuelle", "processeur seul"]
	var machine := {
		"carte": RenderingServer.get_video_adapter_name(),
		"type_carte": types[RenderingServer.get_video_adapter_type()],
		"processeur": OS.get_processor_name(),
		"coeurs": OS.get_processor_count(),
		"ram_go": OS.get_memory_info()["physical"] / 1073741824.0,
		"libre_go": DirAccess.open(dossier).get_space_left() / 1073741824.0,
		"disque": _option("disque", "inconnu"),
		"systeme": "%s %s" % [OS.get_name(), OS.get_version()],
	}
	_ecrire(dossier.path_join("diagnostic.md"), Mesures.rapport(machine, resultats))


func _ecrire(chemin: String, texte: String) -> void:
	var fichier := FileAccess.open(chemin, FileAccess.WRITE)
	assert(fichier != null, "Impossible d'écrire " + chemin)
	fichier.store_string(texte)
