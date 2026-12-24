## Dessins au sol : contours de zones, tracés et pastilles.
extends RefCounted

const SHADER := preload("res://shaders/zone.gdshader")
const C := 1.5
const H := 3.0

static var _matieres := {}


static func matiere(tirets: float) -> ShaderMaterial:
	if not _matieres.has(tirets):
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("tirets", tirets)
		m.render_priority = 1
		_matieres[tirets] = m
	return _matieres[tirets]


static func _noeud(st: SurfaceTool, tirets: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = matiere(tirets)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


static func _quad(st: SurfaceTool, coins: Array, uv: Array, couleur: Color) -> void:
	for i: int in [0, 1, 2, 0, 2, 3]:
		st.set_color(couleur)
		st.set_uv(uv[i])
		st.add_vertex(coins[i])


## Contour d'un ensemble de cases (dictionnaire Vector3i -> quelconque) et léger voile.
static func zone(parent: Node3D, cases: Dictionary, couleur: Color, voile: float, y: float,
		largeur: float = 0.3) -> void:
	if cases.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var d := C / 2.0
	for p: Vector3i in cases:
		var c := Vector3(p.x * C, p.z * H + y, p.y * C)
		if voile > 0.0:
			var teinte := Color(couleur, voile)
			_quad(st, [c + Vector3(-d, 0, -d), c + Vector3(d, 0, -d), c + Vector3(d, 0, d), c + Vector3(-d, 0, d)],
				[Vector2(0.2, 0), Vector2(0.2, 0), Vector2(0.2, 0), Vector2(0.2, 0)], teinte)
		for cote: Array in [[Vector3i(0, -1, 0), Vector3(-d, 0, -d), Vector3(d, 0, -d), Vector3(0, 0, 1)],
				[Vector3i(1, 0, 0), Vector3(d, 0, -d), Vector3(d, 0, d), Vector3(-1, 0, 0)],
				[Vector3i(0, 1, 0), Vector3(d, 0, d), Vector3(-d, 0, d), Vector3(0, 0, -1)],
				[Vector3i(-1, 0, 0), Vector3(-d, 0, d), Vector3(-d, 0, -d), Vector3(1, 0, 0)]]:
			if cases.has(p + cote[0]):
				continue
			var a: Vector3 = c + cote[1]
			var b: Vector3 = c + cote[2]
			var dedans: Vector3 = cote[3] * largeur
			_quad(st, [a, b, b + dedans, a + dedans], [Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0)], couleur)
	parent.add_child(_noeud(st, 0.0))


## Ruban à tirets mobiles passant par les points donnés.
static func trace(parent: Node3D, points: Array, couleur: Color, largeur: float = 0.16) -> void:
	if points.size() < 2:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var long := 0.0
	for i in points.size() - 1:
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var sens := (b - a).normalized()
		var cote := Vector3(sens.z, 0, -sens.x).normalized() * largeur / 2.0
		var suite := long + a.distance_to(b)
		_quad(st, [a - cote, a + cote, b + cote, b - cote],
			[Vector2(0, long), Vector2(1, long), Vector2(1, suite), Vector2(0, suite)], couleur)
		long = suite
	parent.add_child(_noeud(st, 1.6))


## Anneau plat (destination, cible).
static func anneau(parent: Node3D, centre: Vector3, rayon: float, couleur: Color, largeur: float = 0.14) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 40
	for i in n:
		var a := TAU * i / n
		var b := TAU * (i + 1) / n
		var va := Vector3(cos(a), 0, sin(a))
		var vb := Vector3(cos(b), 0, sin(b))
		_quad(st, [centre + va * rayon, centre + vb * rayon, centre + vb * (rayon - largeur), centre + va * (rayon - largeur)],
			[Vector2(0, 0), Vector2(0, 1), Vector2(0.2, 1), Vector2(0.2, 0)], couleur)
	parent.add_child(_noeud(st, 0.0))
