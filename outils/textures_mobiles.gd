## Prépare les textures d'Android : compressées à l'avance (ETC2), donc quatre fois plus de détail
## pour la même mémoire, et un chargement plus rapide. À lancer avant l'export Android :
## godot --headless --path . -s outils/textures_mobiles.gd
extends SceneTree

const SORTIE := "res://textures_mobiles/"
## Gardées en WebP : ciels (demi-flottants), globe, et petites images retouchées par le jeu.
const GARDEES: Array[String] = ["ciel_", "globe", "fx_brulure", "fx_trou", "fx_etoile", "fx_pas", "fx_sang", "fx_bouche", "fx_trait"]


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SORTIE))
	var noms: Array[String] = []
	for f in DirAccess.get_files_at("res://textures"):
		var nom := f.get_basename()
		if f.ends_with(".img") and not GARDEES.any(func(g: String) -> bool: return nom.begins_with(g)):
			noms.append(nom)
	for f in DirAccess.get_files_at(SORTIE):
		if not noms.has(f.get_basename()):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(SORTIE + f))
	var tache := WorkerThreadPool.add_group_task(func(i: int) -> void: _preparer(noms[i]), noms.size())
	WorkerThreadPool.wait_for_group_task_completion(tache)
	var total := 0
	for nom in noms:
		total += FileAccess.get_file_as_bytes(SORTIE + nom + ".etc").size()
	print("%d textures, %.1f Mo" % [noms.size(), total / 1048576.0])
	quit()


func _preparer(nom: String) -> void:
	var source := "res://textures/%s.img" % nom
	var sortie := SORTIE + nom + ".etc"
	if FileAccess.file_exists(sortie) and FileAccess.get_modified_time(sortie) > FileAccess.get_modified_time(source):
		return
	var i := Image.new()
	i.load_webp_from_buffer(FileAccess.get_file_as_bytes(source))
	var cote := i.get_width()
	if nom.begins_with("m_"):
		cote = 512 if nom.ends_with("_o") or (nom.begins_with("m_tete_") and nom.ends_with("_n")) else 1024
	if i.get_width() > cote:
		i.resize(cote, cote * i.get_height() / i.get_width(), Image.INTERPOLATE_LANCZOS)
	var relief := nom.ends_with("_n")
	i.generate_mipmaps(relief)
	var canaux := Image.USED_CHANNELS_RGB
	if relief:
		canaux = Image.USED_CHANNELS_RG
	elif i.detect_alpha() != Image.ALPHA_NONE:
		canaux = Image.USED_CHANNELS_RGBA
	i.compress_from_channels(Image.COMPRESS_ETC2, canaux)
	var f := FileAccess.open(sortie, FileAccess.WRITE)
	var brut := i.get_data()
	for v: int in [i.get_width(), i.get_height(), i.get_format(), brut.size()]:
		f.store_32(v)
	f.store_buffer(brut.compress(FileAccess.COMPRESSION_ZSTD))
	f.close()
