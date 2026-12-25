## Range les modèles .glb (outils/modeles/generer.py) en scènes Godot dans modeles/.
## godot --headless --path . -s outils/convertir.gd -- <dossier_des_glb>
extends SceneTree


func _init() -> void:
	var source := OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute("res://modeles")
	var erreurs := 0
	for fichier: String in DirAccess.get_files_at(source):
		if fichier.ends_with(".glb"):
			erreurs += _convertir(source.path_join(fichier), fichier.get_basename())
	print("conversion terminée, erreurs : ", erreurs)
	quit(1 if erreurs else 0)


func _convertir(chemin: String, nom: String) -> int:
	var document := GLTFDocument.new()
	var etat := GLTFState.new()
	if document.append_from_buffer(FileAccess.get_file_as_bytes(chemin), "", etat) != OK:
		print("illisible : ", chemin)
		return 1
	var lu := document.generate_scene(etat)
	var racine := Node3D.new()
	racine.name = nom
	var squelettes := lu.find_children("*", "Skeleton3D", true, false)
	var squelette: Skeleton3D = null
	if not squelettes.is_empty():
		squelette = squelettes[0].duplicate(0)
		for enfant: Node in squelette.get_children():
			squelette.remove_child(enfant)
			enfant.free()
		squelette.name = "Squelette"
		squelette.transform = Transform3D.IDENTITY
		racine.add_child(squelette)
		squelette.owner = racine
	var matieres := {}
	# Selon les cas, Godot rend des MeshInstance3D ou des ImporterMeshInstance3D.
	var parts := lu.find_children("*", "MeshInstance3D", true, false)
	parts.append_array(lu.find_children("*", "ImporterMeshInstance3D", true, false))
	for partie: Node3D in parts:
		var anime: bool = partie.get("skin") != null and squelette != null
		var origine: Resource = partie.get("mesh")
		var source: ImporterMesh
		if origine is ImporterMesh:
			source = origine
		else:
			source = ImporterMesh.new()
			for s in origine.get_surface_count():
				source.add_surface(Mesh.PRIMITIVE_TRIANGLES, origine.surface_get_arrays(s), [], {},
					origine.surface_get_material(s))
		var cheveux := nom.begins_with("cheveux_")
		source = _tangentes(source, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if cheveux else 0)
		# Niveaux de détail pour ce qui est vu de loin (une bande de cheveux ne se simplifie pas).
		if (not anime and not cheveux) or String(partie.name).begins_with("peau") and nom.begins_with("tete_"):
			source.generate_lods(60.0, 25.0, [])
		var maillage := source.get_mesh()
		for s in maillage.get_surface_count():
			var m: Material = maillage.surface_get_material(s)
			# Blender numérote les matières en double (« nom.001 »).
			var cle: String = m.resource_name.get_slice(".", 0) if m else ""
			if not matieres.has(cle):
				var nouvelle := StandardMaterial3D.new()
				nouvelle.resource_name = cle
				nouvelle.vertex_color_use_as_albedo = true
				matieres[cle] = nouvelle
			maillage.surface_set_material(s, matieres[cle])
			maillage.surface_set_name(s, cle)
		var noeud := MeshInstance3D.new()
		noeud.name = _sans_numero(partie.name)
		noeud.mesh = maillage
		if anime:
			noeud.skin = partie.get("skin")
			squelette.add_child(noeud)
			noeud.skeleton = NodePath("..")
		else:
			noeud.transform = _globale(partie, lu)
			racine.add_child(noeud)
		noeud.owner = racine
	var scene := PackedScene.new()
	scene.pack(racine)
	var erreur := ResourceSaver.save(scene, "res://modeles/%s.scn" % nom, ResourceSaver.FLAG_COMPRESS)
	lu.free()
	racine.free()
	return 0 if erreur == OK else 1


## « peau_001 » → « peau ».
func _sans_numero(nom: String) -> String:
	var fin := nom.right(4)
	return nom.left(-4) if fin.length() == 4 and fin[0] in ["_", "."] and fin.right(3).is_valid_int() else nom


## Calcule les tangentes des modèles cuits, comme Blender l'a fait pour le relief.
func _tangentes(source: ImporterMesh, options := 0) -> ImporterMesh:
	var cuit := false
	for s in source.get_surface_count():
		var m := source.get_surface_material(s)
		cuit = cuit or (m != null and (m.resource_name.begins_with("m_") or m.resource_name.get_slice(".", 0) in ["oeil", "cils", "meches", "ras", "boucles"]))
	if not cuit:
		return source
	var neuf := ImporterMesh.new()
	for s in source.get_surface_count():
		var outil := SurfaceTool.new()
		var tableaux := source.get_surface_arrays(s)
		outil.create_from_arrays(tableaux)
		if tableaux[Mesh.ARRAY_TEX_UV] != null:
			outil.generate_tangents()
		neuf.add_surface(Mesh.PRIMITIVE_TRIANGLES, outil.commit_to_arrays(), [], {}, source.get_surface_material(s), "", options)
	return neuf


func _globale(noeud: Node3D, racine: Node) -> Transform3D:
	var t := noeud.transform
	var parent := noeud.get_parent()
	while parent != null and parent != racine and parent is Node3D:
		t = (parent as Node3D).transform * t
		parent = parent.get_parent()
	return t
