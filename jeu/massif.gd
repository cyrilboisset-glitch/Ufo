## Parois continues du nid et de la Fosse : une surface modelée remplace les murs case par case.
## Le contour suit exactement les cases pleines ; un pan détruit fait refaire son voisinage.
extends Node3D

const Carte := preload("res://regles/carte.gd")
const Matieres := preload("res://jeu/matieres.gd")
const Decors := preload("res://jeu/decors.gd")
const SHADER := preload("res://jeu/massif.gdshader")

const C := 1.5
const BLOC := 8 # cases par morceau
const HAUT := 2.24
const TALUS := 0.44 # largeur de la montée, en mètres

var _carte: Dictionary
var _glace := false
var _morceaux := {}
var _bruit := FastNoiseLite.new()
var _dalles := FastNoiseLite.new()
var _pas := 8
var _paroi: Material
var _a_refaire := {}


static func concerne(biome: String) -> bool:
	return biome in ["nid", "fosse"]


func batir(carte: Dictionary, biome: String) -> void:
	_carte = carte
	_glace = biome == "fosse"
	_paroi = _matiere(_glace)
	_pas = 5 if Matieres.petit else 8
	_bruit.seed = 61
	_bruit.frequency = 0.55
	_dalles.seed = 19
	_dalles.noise_type = FastNoiseLite.TYPE_CELLULAR
	_dalles.frequency = 0.95 if _glace else 0.55
	_dalles.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE if _glace else FastNoiseLite.RETURN_DISTANCE
	for y in range(0, carte["h"], BLOC):
		for x in range(0, carte["w"], BLOC):
			_morceau(Vector2i(x / BLOC, y / BLOC))


## À appeler quand la case p a changé.
func refaire(p: Vector3i) -> void:
	if p.z != 0:
		return
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			var q := Vector2i((p.x + dx) / BLOC, (p.y + dy) / BLOC)
			if p.x + dx >= 0 and p.y + dy >= 0 and p.x + dx < _carte["w"] and p.y + dy < _carte["h"]:
				_a_refaire[q] = true


## Une explosion touche plusieurs cases à la fois : chaque morceau n'est refait qu'une fois.
func _process(_delta: float) -> void:
	for q: Vector2i in _a_refaire:
		_morceau(q)
	_a_refaire.clear()


func _plein(x: int, y: int) -> float:
	if x < 0 or y < 0 or x >= _carte["w"] or y >= _carte["h"]:
		return 0.0
	var o := Carte.objet(_carte, Vector3i(x, y, 0))
	if o in [Carte.Obj.MUR, Carte.Obj.MUR_FORT]:
		return 1.0
	# La paroi déborde sur le cadre des ouvertures.
	return 0.32 if o in [Carte.Obj.FENETRE, Carte.Obj.PORTE, Carte.Obj.PORTE_OUVERTE] else 0.0


## Distance (en mètres) jusqu'à la première case libre ; négative dehors.
func _fond(px: float, pz: float, masque: PackedFloat32Array, ox: int, oy: int, large: int) -> float:
	var cx := int(floor(px / C + 0.5))
	var cy := int(floor(pz / C + 0.5))
	var ici := masque[cx - ox + (cy - oy) * large]
	var d := 1.2
	if ici < 1.0:
		return -1.0
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var v := masque[cx + dx - ox + (cy + dy - oy) * large]
			if v >= 1.0:
				continue
			var demi := C / 2.0 - v
			var ex := maxf(absf(px - (cx + dx) * C) - demi, 0.0)
			var ez := maxf(absf(pz - (cy + dy) * C) - demi, 0.0)
			var e := sqrt(ex * ex + ez * ez)
			# Minimum adouci : les angles saillants s'arrondissent.
			var k := 0.30
			var h := clampf(0.5 + 0.5 * (e - d) / k, 0.0, 1.0)
			d = lerpf(e, d, h) - k * h * (1.0 - h)
	return d


func _morceau(m: Vector2i) -> void:
	if _morceaux.has(m):
		_morceaux[m].queue_free()
		_morceaux.erase(m)
	var x0 := m.x * BLOC
	var y0 := m.y * BLOC
	var nx := mini(BLOC, _carte["w"] - x0)
	var ny := mini(BLOC, _carte["h"] - y0)
	var ox := x0 - 2
	var oy := y0 - 2
	var large := nx + 5
	var masque := PackedFloat32Array()
	var des_murs := false
	for y in ny + 5:
		for x in large:
			masque.append(_plein(ox + x, oy + y))
			des_murs = des_murs or (masque[-1] >= 1.0 and x >= 2 and y >= 2 and x < nx + 2 and y < ny + 2)
	if not des_murs:
		return
	var pas := C / _pas
	# Une rangée de plus de chaque côté : les normales se raccordent d'un morceau à l'autre.
	var gx := nx * _pas + 3
	var gy := ny * _pas + 3
	var pts := PackedVector3Array()
	var fonds := PackedFloat32Array()
	var teintes := PackedColorArray()
	pts.resize(gx * gy)
	fonds.resize(gx * gy)
	teintes.resize(gx * gy)
	for j in gy:
		for i in gx:
			var px := (x0 - 0.5) * C + (i - 1) * pas
			var pz := (y0 - 0.5) * C + (j - 1) * pas
			var d := _fond(px + 0.0001, pz + 0.0001, masque, ox, oy, large)
			var k := i + j * gx
			fonds[k] = d
			if d < 0.0:
				pts[k] = Vector3(px, -0.1, pz)
				teintes[k] = Color(0.3, 0.0, 0.0)
				continue
			var n := _bruit.get_noise_2d(px, pz)
			var t := clampf((d - 0.03 + (0.0 if _glace else n * 0.05)) / TALUS, 0.0, 1.0)
			var y: float
			if _glace:
				# Colonnes à sommet plat, plus basses au bord.
				var bloc := _dalles.get_noise_2d(px + n * 0.12, pz)
				y = HAUT * (0.86 + 0.30 * bloc) if t > 0.34 else HAUT * t * (1.1 + 0.8 * bloc)
				y += 0.05 * n
			else:
				var creux := _dalles.get_noise_2d(px + n * 0.3, pz + n * 0.3) # -1 au centre des bosses
				y = HAUT * (sin(pow(t, 0.62) * PI / 2.0)) * (0.98 - 0.16 * (creux + 0.6)) + n * 0.12 * t
			pts[k] = Vector3(px, y if d > 0.03 else -0.1, pz)
			var haut := clampf(y / HAUT, 0.0, 1.0)
			var sommet := smoothstep(0.42, 0.72, d)
			teintes[k] = Color(lerpf(0.42, 1.0, minf(haut * 1.5, 1.0)) * lerpf(1.0, 0.62 if _glace else 0.40, sommet), haut, sommet)
	# Le flanc se bombe : les points à mi-hauteur s'écartent vers le vide.
	var bouges := pts.duplicate()
	for j in range(1, gy - 1):
		for i in range(1, gx - 1):
			var k := i + j * gx
			var d := fonds[k]
			if d <= 0.0 or d > TALUS or _glace:
				continue
			var pente := Vector2(fonds[k + 1] - fonds[k - 1], fonds[k + gx] - fonds[k - gx])
			if pente.length() > 0.001:
				pente = pente.normalized() * 0.11 * sin(clampf(d / TALUS, 0.0, 1.0) * PI)
				bouges[k] -= Vector3(pente.x, 0, pente.y)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var normale := func(k: int) -> Vector3:
		return (bouges[k + gx] - bouges[k - gx]).cross(bouges[k + 1] - bouges[k - 1]).normalized()
	for j in range(1, gy - 2):
		for i in range(1, gx - 2):
			var a := i + j * gx
			var coins: Array[int] = [a, a + 1, a + gx + 1, a + gx]
			if maxf(maxf(fonds[coins[0]], fonds[coins[1]]), maxf(fonds[coins[2]], fonds[coins[3]])) <= 0.03:
				continue
			# La diagonale suit la pente : moins de dents sur les arêtes.
			var tri: Array = [[0, 1, 2], [0, 2, 3]] if absf(bouges[coins[0]].y - bouges[coins[2]].y) < absf(bouges[coins[1]].y - bouges[coins[3]].y) \
				else [[0, 1, 3], [1, 2, 3]]
			for f: Array in tri:
				var plat := (bouges[coins[f[2]]] - bouges[coins[f[0]]]).cross(bouges[coins[f[1]]] - bouges[coins[f[0]]]).normalized()
				for s: int in f:
					var k := coins[s]
					st.set_color(teintes[k])
					st.set_normal(plat if _glace else normale.call(k))
					st.set_uv(Vector2(bouges[k].x, bouges[k].z))
					st.add_vertex(bouges[k])
	st.index()
	st.set_material(_paroi)
	var vue := MeshInstance3D.new()
	vue.mesh = st.commit()
	add_child(vue)
	_morceaux[m] = vue


static func _matiere(glace: bool) -> Material:
	var nom := "glace" if glace else "organique"
	var m: Material
	if Matieres.petit:
		var s := StandardMaterial3D.new()
		s.vertex_color_use_as_albedo = false
		s.albedo_texture = Matieres.texture(nom + "_a")
		s.albedo_color = Color(0.62, 0.80, 0.95) if glace else Color(1.0, 0.50, 0.42)
		s.normal_enabled = true
		s.normal_texture = Matieres.texture(nom + "_n")
		s.roughness = 0.28 if glace else 0.55
		s.uv1_triplanar = true
		s.uv1_world_triplanar = true
		s.uv1_scale = Vector3.ONE * 0.4
		s.emission_enabled = true
		s.emission_texture = s.albedo_texture
		s.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		s.emission = Color(0.3, 0.7, 1.0) if glace else Color(0.55, 0.42, 0.9)
		s.emission_energy_multiplier = 0.11
		m = s
	else:
		var s := ShaderMaterial.new()
		s.shader = SHADER
		for t: Array in [["couleurs", "_a"], ["relief", "_n"], ["surface", "_o"]]:
			s.set_shader_parameter(t[0], Matieres.texture(nom + t[1]))
		s.set_shader_parameter("teinte", Color(0.50, 0.70, 0.86) if glace else Color(1.25, 0.66, 0.62))
		s.set_shader_parameter("lueur", Color(0.35, 0.85, 1.0) if glace else Color(0.25, 0.95, 0.95))
		s.set_shader_parameter("bordure", Color(0.45, 0.85, 1.0) if glace else Color(0.62, 0.30, 1.0))
		s.set_shader_parameter("eclat", 0.7 if glace else 1.1)
		s.set_shader_parameter("glace", 1.0 if glace else 0.0)
		Matieres.habiller(s, 0.35)
		m = s
	return m
