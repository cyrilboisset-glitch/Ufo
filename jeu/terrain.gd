## Sol du champ de bataille : une surface continue par étage, puis le paysage autour.
extends RefCounted

const Matieres := preload("res://jeu/matieres.gd")
const Carte := preload("res://regles/carte.gd")
const SHADER := preload("res://shaders/terrain.gdshader")

const C := 1.5
const H := 3.0
const MARGE := 22 # cases de paysage autour de la carte
## Relief du sol selon le biome, en mètres.
const RELIEF := {"village": 0.05, "foret": 0.035, "desert": 0.05, "nid": 0.05, "fosse": 0.025,
	"ville": 0.0, "industriel": 0.0, "base": 0.0}

var carte: Dictionary
var biome: Dictionary
var nom := ""
var _bruit := FastNoiseLite.new()
var _collines := FastNoiseLite.new()
var _amplitude := 0.0


func _init(carte_: Dictionary, biome_: Dictionary, nom_: String) -> void:
	carte = carte_
	biome = biome_
	nom = nom_
	_bruit.seed = 41
	_bruit.frequency = 0.45
	_collines.seed = 43
	_collines.frequency = 0.035
	_amplitude = RELIEF.get(nom_, 0.0)


func matiere(z: int) -> ShaderMaterial:
	var image := Image.create(carte["w"], carte["h"], false, Image.FORMAT_RG8)
	var vus := _sols_vus(z)
	for y: int in carte["h"]:
		for x: int in carte["w"]:
			image.set_pixel(x, y, Color(vus[x + y * carte["w"]] / 255.0,
				(_marque(Vector3i(x, y, z)) if nom == "ville" else 0) / 255.0, 0))
	var m := ShaderMaterial.new()
	m.shader = SHADER
	var sols := Matieres.sols()
	m.set_shader_parameter("albedos", sols[0])
	m.set_shader_parameter("normales", sols[1])
	m.set_shader_parameter("orms", sols[2])
	m.set_shader_parameter("carte", ImageTexture.create_from_image(image))
	m.set_shader_parameter("bruit", Matieres.texture("bruit"))
	m.set_shader_parameter("dims", Vector2(carte["w"], carte["h"]))
	m.set_shader_parameter("cote", C)
	m.set_shader_parameter("dehors", int(biome.get("dehors", biome["sol"])))
	m.set_shader_parameter("urbain", {"ville": 1, "industriel": 2}.get(nom, 0))
	var pluie := String(biome["meteo"]) == "pluie"
	# En ville, l'averse vient de finir : la chaussée luit sous les enseignes.
	m.set_shader_parameter("humide", 1.0 if pluie else (0.7 if nom == "ville" else 0.0))
	m.set_shader_parameter("gouttes", 1.0 if pluie else 0.0)
	m.set_shader_parameter("enneige", 1.0 if nom == "village" else 0.0)
	m.set_shader_parameter("echelles", PackedFloat32Array(Matieres.ECHELLES))
	return m


## Sols affichés : une voiture garée, ou une case isolée, prend le sol qui l'entoure.
func _sols_vus(z: int) -> PackedByteArray:
	var w: int = carte["w"]
	var h: int = carte["h"]
	var vus := PackedByteArray()
	for y in h:
		for x in w:
			vus.append(Carte.sol(carte, Vector3i(x, y, z)))
	if nom != "ville" and nom != "industriel":
		return vus
	for tour in 3:
		var avant := vus.duplicate()
		for y in h:
			for x in w:
				if avant[x + y * w] != 9:
					continue
				var routes := 0
				for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var q := Vector2i(x, y) + d
					if q.x >= 0 and q.y >= 0 and q.x < w and q.y < h and avant[q.x + q.y * w] == 4:
						routes += 1
				var gros := Carte.objet(carte, Vector3i(x, y, z)) == Carte.Obj.GROS
				if routes >= (2 if gros else 3) or (gros and routes == 1 and tour > 0):
					vus[x + y * w] = 4
	return vus


## Marquage de la chaussée au milieu d'une rue : 1 le long de x, 2 le long de z, 0 rien.
func _marque(p: Vector3i) -> int:
	if Carte.sol(carte, p) != 4:
		return 0
	var portee := func(d: Vector3i) -> int:
		var k := 0
		while Carte.dans(carte, p + d * (k + 1)) and Carte.sol(carte, p + d * (k + 1)) == 4:
			k += 1
		return k
	var ouest: int = portee.call(Vector3i(-1, 0, 0))
	var est: int = portee.call(Vector3i(1, 0, 0))
	var nord: int = portee.call(Vector3i(0, -1, 0))
	var sud: int = portee.call(Vector3i(0, 1, 0))
	# Passage piéton tous les vingt mètres environ, à égale distance des bouts de rue.
	if ouest + est >= 8 and nord + sud <= 7 and p.x % 14 in [6, 7] and mini(ouest, est) >= 2:
		return 3
	if nord + sud >= 8 and ouest + est <= 7 and p.y % 14 in [6, 7] and mini(nord, sud) >= 2:
		return 4
	if ouest + est >= 8 and nord == sud and nord in [1, 2, 3]:
		return 1
	if nord + sud >= 8 and ouest == est and ouest in [1, 2, 3]:
		return 2
	return 0


## Hauteur du sol en un point du monde (nulle au pied des sols durs).
func hauteur(x: float, z: float) -> float:
	if _amplitude == 0.0:
		return 0.0
	for dx: float in [-0.01, 0.01]:
		for dz: float in [-0.01, 0.01]:
			var t := Carte.sol(carte, Vector3i(floori((x + dx) / C + 0.5), floori((z + dz) / C + 0.5), 0))
			if t == 5 or t == 6:
				return 0.0
	return _bruit.get_noise_2d(x * 1.3, z * 1.3) * _amplitude


func _relief_dehors(x: float, z: float) -> float:
	var dx := maxf(0.0, maxf(-x - C / 2.0, x - (carte["w"] - 0.5) * C))
	var dz := maxf(0.0, maxf(-z - C / 2.0, z - (carte["h"] - 0.5) * C))
	var d := Vector2(dx, dz).length()
	var butte := 0.0
	if nom in ["village", "foret", "desert", "fosse", "nid"]:
		var k: float = {"desert": 0.22, "village": 0.14, "fosse": 0.3, "nid": 0.2, "foret": 0.1}[nom]
		butte = maxf(0.0, d - 5.0) * k * (0.55 + _collines.get_noise_2d(x, z))
	return hauteur(x, z) + maxf(butte, 0.0)


func _sommet(st: SurfaceTool, x: float, y: float, z: float, normale: Vector3) -> void:
	st.set_normal(normale)
	st.set_tangent(Plane(1, 0, 0, 1))
	st.add_vertex(Vector3(x, y, z))


func _carreau(st: SurfaceTool, x0: float, z0: float, taille: float, pas: int, base: float,
		f: Callable) -> void:
	var d := taille / pas
	for i in pas:
		for j in pas:
			var coins: Array[Vector2] = []
			for k: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				coins.append(Vector2(x0 + (i + k.x) * d, z0 + (j + k.y) * d))
			for c: Vector2 in coins:
				var n := Vector3(f.call(c.x - 0.15, c.y) - f.call(c.x + 0.15, c.y), 0.3,
					f.call(c.x, c.y - 0.15) - f.call(c.x, c.y + 0.15)).normalized()
				_sommet(st, c.x, base + f.call(c.x, c.y), c.y, n)


## Sol d'un étage (nul si l'étage n'a aucun sol).
func etage(z: int) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var vide := true
	var f := func(x: float, y: float) -> float: return hauteur(x, y) if z == 0 else 0.0
	for y in carte["h"]:
		for x in carte["w"]:
			if Carte.sol(carte, Vector3i(x, y, z)) == 0:
				continue
			vide = false
			var x0: float = x * C - C / 2.0
			var z0: float = y * C - C / 2.0
			_carreau(st, x0, z0, C, 3 if _amplitude > 0.0 and z == 0 else 1, z * H, f)
			if z > 0:
				_tranche(st, Vector3i(x, y, z), x0, z0)
	if vide:
		return null
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = matiere(z)
	return m


## Bord visible d'un plancher d'étage.
func _tranche(st: SurfaceTool, p: Vector3i, x0: float, z0: float) -> void:
	var haut := p.z * H
	var bas := haut - 0.22
	for cote: Array in [[Vector3i(0, -1, 0), Vector2(x0 + C, z0), Vector2(x0, z0)],
			[Vector3i(1, 0, 0), Vector2(x0 + C, z0 + C), Vector2(x0 + C, z0)],
			[Vector3i(0, 1, 0), Vector2(x0, z0 + C), Vector2(x0 + C, z0 + C)],
			[Vector3i(-1, 0, 0), Vector2(x0, z0), Vector2(x0, z0 + C)]]:
		if Carte.sol(carte, p + cote[0]) != 0:
			continue
		var a: Vector2 = cote[1]
		var b: Vector2 = cote[2]
		var n := Vector3(cote[0].x, 0, cote[0].y)
		for v: Vector3 in [Vector3(a.x, haut, a.y), Vector3(b.x, bas, b.y), Vector3(a.x, bas, a.y),
				Vector3(a.x, haut, a.y), Vector3(b.x, haut, b.y), Vector3(b.x, bas, b.y)]:
			_sommet(st, v.x, v.y, v.z, n)


## Terrain autour de la carte, avec un peu de relief au loin.
func paysage() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w: int = carte["w"]
	var h: int = carte["h"]
	var f := func(x: float, y: float) -> float: return _relief_dehors(x, y)
	for y in range(-MARGE, h + MARGE):
		for x in range(-MARGE, w + MARGE):
			if x >= 0 and y >= 0 and x < w and y < h:
				continue
			var pres := x >= -3 and y >= -3 and x < w + 3 and y < h + 3
			_carreau(st, x * C - C / 2.0, y * C - C / 2.0, C, 3 if pres and _amplitude > 0.0 else 1, 0.0, f)
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = matiere(0)
	return m


func hauteur_dehors(x: float, z: float) -> float:
	return _relief_dehors(x, z)
