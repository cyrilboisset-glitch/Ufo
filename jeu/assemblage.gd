## Construit un maillage en rassemblant des volumes simples et des modèles, rangés par matière.
extends RefCounted

const Matieres := preload("res://jeu/matieres.gd")
const Decors := preload("res://jeu/decors.gd")

var _faces := {} # matière → SurfaceTool des volumes simples
var _modeles := {} # matière → SurfaceTool des modèles recopiés


func _outil(nom: String) -> SurfaceTool:
	if not _faces.has(nom):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_faces[nom] = st
	return _faces[nom]


## Coordonnées en mètres, à plat sur le plan le plus proche : comme pour les modèles sculptés.
static func _uv(p: Vector3, n: Vector3) -> Vector2:
	var a := n.abs()
	if a.y >= a.x and a.y >= a.z:
		return Vector2(p.x, p.z)
	return Vector2(p.z, -p.y) if a.x >= a.z else Vector2(p.x, -p.y)


## Polygone convexe tourné vers `dehors`. `teinte` assombrit (ombrage ambiant).
func face_vers(matiere: String, pts: Array, dehors: Vector3, teinte := 1.0) -> void:
	var n: Vector3 = (pts[1] - pts[0]).cross(pts[2] - pts[0]).normalized()
	var envers := n.dot(dehors) < 0.0
	if envers:
		n = -n
	var st := _outil(matiere)
	st.set_color(Color(teinte, teinte, teinte))
	st.set_normal(n)
	for i in range(1, pts.size() - 1):
		# Godot attend le sens des aiguilles d'une montre.
		for q: Vector3 in ([pts[0], pts[i], pts[i + 1]] if envers else [pts[0], pts[i + 1], pts[i]]):
			st.set_uv(_uv(q, n))
			st.add_vertex(q)


func boite(matiere: String, centre: Vector3, taille: Vector3, teinte := 1.0) -> void:
	_pave(matiere, centre, Vector3(taille.x / 2.0, 0, 0), Vector3(0, taille.y / 2.0, 0), Vector3(0, 0, taille.z / 2.0), teinte)


func _pave(matiere: String, c: Vector3, x: Vector3, y: Vector3, z: Vector3, teinte: float) -> void:
	for t: Array in [[x, y, z], [y, x, z], [z, x, y]]:
		for s: float in [-1.0, 1.0]:
			var o: Vector3 = c + t[0] * s
			face_vers(matiere, [o - t[1] - t[2], o + t[1] - t[2], o + t[1] + t[2], o - t[1] + t[2]], t[0] * s,
				teinte * (0.72 if (t[0] * s).normalized().y < -0.5 else 1.0))


## Pièce droite entre deux points, `large` en travers et `haut` dans le plan vertical.
func poutre(matiere: String, de: Vector3, vers: Vector3, large: float, haut: float, teinte := 1.0) -> void:
	var axe := vers - de
	if axe.length() < 0.01:
		return
	var d := axe.normalized()
	var x := d.cross(Vector3.UP if absf(d.y) < 0.99 else Vector3.RIGHT).normalized()
	_pave(matiere, (de + vers) / 2.0, axe / 2.0, x.cross(d).normalized() * haut / 2.0, x * large / 2.0, teinte)


## Plaque de quatre coins, épaissie de `e`.
func dalle(matiere: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, e: Vector3) -> void:
	face_vers(matiere, [a, b, c, d], -e)
	face_vers(matiere, [a + e, b + e, c + e, d + e], e, 0.6)
	var milieu := (a + b + c + d) / 4.0
	for k: Array in [[a, b], [b, c], [c, d], [d, a]]:
		face_vers(matiere, [k[0], k[1], k[1] + e, k[0] + e], (k[0] + k[1]) / 2.0 - milieu, 0.9)


## Surface lisse passant par une grille de points.
func nappe(matiere: String, pts: Array) -> void:
	var st := _outil(matiere)
	var nj := pts.size()
	var ni: int = pts[0].size()
	var normales: Array = []
	var signe := 0.0
	for j in nj:
		var ligne := PackedVector3Array()
		for i in ni:
			var a: Vector3 = pts[j][mini(i + 1, ni - 1)] - pts[j][maxi(i - 1, 0)]
			var b: Vector3 = pts[mini(j + 1, nj - 1)][i] - pts[maxi(j - 1, 0)][i]
			var n := a.cross(b).normalized()
			ligne.append(n)
			signe += n.y
		normales.append(ligne)
	var haut := signf(signe)
	st.set_color(Color.WHITE)
	for j in nj - 1:
		for i in ni - 1:
			var tour := [[j, i], [j, i + 1], [j + 1, i + 1], [j, i], [j + 1, i + 1], [j + 1, i]]
			if haut < 0.0:
				tour.reverse()
			for k in 6:
				# Même remarque que plus haut sur le sens des faces.
				var c: Array = tour[5 - k]
				var q: Vector3 = pts[c[0]][c[1]]
				st.set_normal(normales[c[0]][c[1]] * haut)
				st.set_uv(Vector2(q.x, q.z))
				st.add_vertex(q)


func maillage(m: Mesh, place: Transform3D) -> void:
	for s in m.get_surface_count():
		var matiere := m.surface_get_material(s)
		if not _modeles.has(matiere):
			_modeles[matiere] = SurfaceTool.new()
		(_modeles[matiere] as SurfaceTool).append_from(m, s, place)


func modele(nom: String, place: Transform3D, remplacer: Dictionary = {}) -> void:
	maillage(Decors.maillage(nom, remplacer), place)


## Recopie tous les maillages d'un nœud, placé en `place`.
func noeud(n: Node3D, place: Transform3D) -> void:
	for enfant: Node in n.get_children():
		if enfant is Node3D:
			var ici := place * (enfant as Node3D).transform
			if enfant is MeshInstance3D and (enfant as MeshInstance3D).mesh != null:
				maillage((enfant as MeshInstance3D).mesh, ici)
			noeud(enfant, ici)


func finir() -> ArrayMesh:
	var m := ArrayMesh.new()
	for nom: String in _faces:
		var st: SurfaceTool = _faces[nom]
		st.index()
		if Matieres.petit:
			st.generate_tangents()
		st.set_material(Decors.matiere(nom))
		st.commit(m)
	for matiere: Material in _modeles:
		var st: SurfaceTool = _modeles[matiere]
		st.set_material(matiere)
		st.commit(m)
	return m
