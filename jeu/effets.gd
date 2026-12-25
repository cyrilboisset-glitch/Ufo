## Effets visuels brefs ou persistants : tirs, impacts, explosions, feu, fumée, débris.
##
## Les gaz (feu, fumée, poussière) sont des planches d'images calculées par simulation
## (outils/effets/fluide.py) ; les marques et les flammes de canon viennent d'outils/effets/marques.py.
extends RefCounted

const Matieres := preload("res://jeu/matieres.gd")
const GAZ := preload("res://jeu/fluide.gdshader")
const GAZ_DOUX := preload("res://jeu/fluide_doux.gdshader")
const ECLAT := preload("res://jeu/eclat.gdshader")
const CHOC := preload("res://jeu/choc.gdshader")

## Couleurs d'un gaz qui brûle : braise, flamme, cœur, énergie.
const FEU := [Color(0.55, 0.05, 0.0), Color(1.0, 0.34, 0.03), Color(1.0, 0.82, 0.45), 3.4]
const PLASMA := [Color(0.16, 0.02, 0.55), Color(0.10, 0.55, 1.0), Color(0.75, 1.0, 0.95), 3.6]
const SUIE := Color(0.10, 0.095, 0.09)
const MARQUES_MAX := 170

## Ce que soulève un impact : teinte de la poussière, des éclats, étincelles.
const SURFACES := {
	"pierre": [Color(0.55, 0.52, 0.48), Color(0.42, 0.36, 0.32), 5],
	"brique": [Color(0.56, 0.36, 0.28), Color(0.45, 0.17, 0.10), 4],
	"beton": [Color(0.62, 0.61, 0.58), Color(0.45, 0.44, 0.42), 5],
	"bois": [Color(0.46, 0.36, 0.25), Color(0.42, 0.26, 0.13), 1],
	"metal": [Color(0.36, 0.36, 0.38), Color(0.30, 0.31, 0.33), 22],
	"terre": [Color(0.30, 0.23, 0.16), Color(0.16, 0.11, 0.07), 0],
	"neige": [Color(0.86, 0.90, 0.97), Color(0.80, 0.86, 0.95), 0],
	"sable": [Color(0.74, 0.55, 0.36), Color(0.55, 0.38, 0.22), 0],
	"glace": [Color(0.72, 0.88, 0.98), Color(0.55, 0.80, 0.95), 2],
	"verre": [Color(0.75, 0.82, 0.88), Color(0.65, 0.80, 0.88), 6],
	"organique": [Color(0.30, 0.18, 0.40), Color(0.24, 0.10, 0.32), 0],
	"feuilles": [Color(0.24, 0.28, 0.14), Color(0.14, 0.22, 0.07), 0],
}

static var simple := false # niveaux légers : moins de particules, pas de lumières à ombre
static var _rond: GradientTexture2D
static var _maillages := {}
static var _matieres := {}
static var _variantes := {}
static var _marques: Array = []


static func rond() -> GradientTexture2D:
	if _rond == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_rond = GradientTexture2D.new()
		_rond.gradient = g
		_rond.fill = GradientTexture2D.FILL_RADIAL
		_rond.fill_from = Vector2(0.5, 0.5)
		_rond.fill_to = Vector2(0.5, 0.0)
		_rond.width = 64
		_rond.height = 64
	return _rond


static func vider() -> void:
	_maillages.clear()
	_matieres.clear()
	_variantes.clear()
	_marques.clear()


static func _avance() -> bool:
	return RenderingServer.get_current_rendering_method() == "forward_plus"


static func _nombre(n: int) -> int:
	return maxi(1, n / 2) if simple else n


# --- Matières et maillages partagés ---------------------------------------------------

## Carré animé par une planche de gaz. `chaud` : [braise, flamme, cœur, énergie] ou vide.
static func _gaz(planche: String, taille: Vector2, teinte: Color, chaud: Array = [], options: Dictionary = {}) -> Mesh:
	var cle := "%s %s %s %s %s" % [planche, taille, teinte.to_html(), chaud, options]
	if not _maillages.has(cle):
		var m := ShaderMaterial.new()
		m.shader = GAZ_DOUX if _avance() else GAZ
		m.set_shader_parameter("planche", Matieres.texture(planche + "_a"))
		m.set_shader_parameter("teinte", teinte)
		if not chaud.is_empty():
			m.set_shader_parameter("braise", chaud[0])
			m.set_shader_parameter("flamme", chaud[1])
			m.set_shader_parameter("coeur", chaud[2])
			m.set_shader_parameter("energie", chaud[3])
			m.set_shader_parameter("chaleur", options.get("chaleur", 1.0))
		m.set_shader_parameter("debut_fondu", options.get("fondu", 0.6))
		m.set_shader_parameter("couche", options.get("couche", false))
		m.set_shader_parameter("bord_doux", options.get("doux", 0.6))
		m.render_priority = options.get("rang", 0)
		var q: PrimitiveMesh
		if options.get("couche", false):
			var plan := PlaneMesh.new()
			plan.size = taille
			q = plan
		else:
			var carre := QuadMesh.new()
			carre.size = taille
			carre.center_offset = Vector3(0, options.get("haut", 0.0), 0)
			q = carre
		q.material = m
		_maillages[cle] = q
	return _maillages[cle]


## Petit point rond face à la caméra : braises, gouttes, éclats de lumière.
static func _point(taille: float, couleur: Color, lumineux: bool) -> QuadMesh:
	var cle := "point %f %s %s" % [taille, couleur.to_html(), lumineux]
	if not _maillages.has(cle):
		var q := QuadMesh.new()
		q.size = Vector2.ONE * taille
		var m := StandardMaterial3D.new()
		m.albedo_texture = rond()
		m.albedo_color = couleur
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.particles_anim_h_frames = 1
		m.particles_anim_v_frames = 1
		m.vertex_color_use_as_albedo = true
		if lumineux:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.albedo_color = Color(couleur.r * 2.0, couleur.g * 2.0, couleur.b * 2.0, couleur.a)
		else:
			m.roughness = 0.4
		q.material = m
		_maillages[cle] = q
	return _maillages[cle]


## Petit trait lumineux, pour les étincelles : orienté suivant sa vitesse.
static func _barre(couleur: Color, epais: float, long: float) -> BoxMesh:
	var cle := "barre %s %f %f" % [couleur.to_html(), epais, long]
	if not _maillages.has(cle):
		var b := BoxMesh.new()
		b.size = Vector3(epais, long, epais)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(couleur.r * 2.5, couleur.g * 2.5, couleur.b * 2.5, couleur.a)
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		b.material = m
		_maillages[cle] = b
	return _maillages[cle]


## Éclat de matière, éclairé comme le décor.
static func _grain(couleur: Color, forme: Vector3) -> Mesh:
	var cle := "grain %s %s" % [couleur.to_html(), forme]
	if not _maillages.has(cle):
		var b := PrismMesh.new()
		b.size = forme
		var m := StandardMaterial3D.new()
		m.albedo_color = couleur
		m.roughness = 0.85
		m.vertex_color_use_as_albedo = true
		b.material = m
		_maillages[cle] = b
	return _maillages[cle]


## Matière d'une lueur d'arme.
static func _eclat(motif: String, teinte: Color, energie: float, variante := -1) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = ECLAT
	m.set_shader_parameter("motif", Matieres.texture(motif + "_a"))
	m.set_shader_parameter("teinte", teinte)
	m.set_shader_parameter("energie", energie)
	if variante >= 0:
		m.set_shader_parameter("coin", Vector2(variante % 2, variante / 2) * 0.5)
	else:
		m.set_shader_parameter("part", 1.0)
	return m


static func _degrade(couleurs: Array, lieux: Array) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(lieux)
	g.colors = PackedColorArray(couleurs)
	return g


static func _courbe(points: Array) -> Curve:
	var c := Curve.new()
	c.max_value = 4.0
	for p: Vector2 in points:
		c.add_point(p)
	return c


static func _particules(maillage: Mesh, nombre: int, duree: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = maillage
	p.amount = nombre
	p.lifetime = duree
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	p.angle_min = -180.0
	p.angle_max = 180.0
	return p


## Bouffées animées : la planche défile une fois pendant la vie de chaque particule.
static func _bouffees(maillage: Mesh, nombre: int, duree: float, balance := 180.0) -> CPUParticles3D:
	var p := _particules(maillage, nombre, duree)
	p.anim_speed_min = 1.0
	p.anim_speed_max = 1.0
	p.angle_min = -balance
	p.angle_max = balance
	p.gravity = Vector3.ZERO
	p.draw_order = CPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	return p


static func _une_fois(parent: Node3D, p: CPUParticles3D, position_: Vector3, explosif := 0.95) -> void:
	p.one_shot = true
	# Tout à fait à 1, les particules naîtraient avant que la position soit prise en compte.
	p.explosiveness = minf(explosif, 0.98)
	p.position = position_
	parent.add_child(p)
	p.emitting = true
	parent.get_tree().create_timer(p.lifetime * (2.0 - explosif) + 0.3).timeout.connect(p.queue_free)


# --- Gerbes -----------------------------------------------------------------------------

## Gerbe de petits points qui se supprime toute seule.
static func gerbe(parent: Node3D, position_: Vector3, couleur: Color, nombre: int, vitesse: float,
		duree: float, taille: float, lumineux: bool = true, gravite: float = -9.0) -> void:
	var p := _particules(_point(taille * 1.3, couleur, lumineux), _nombre(nombre), duree)
	p.direction = Vector3.UP
	p.spread = 75.0
	p.initial_velocity_min = vitesse * 0.4
	p.initial_velocity_max = vitesse
	p.gravity = Vector3(0, gravite, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.4
	p.color_ramp = _degrade([Color.WHITE, Color(1, 1, 1, 0)], [0.0, 1.0])
	_une_fois(parent, p, position_)


## Bouffée de poussière ou de fumée poussée dans une direction.
static func poussiere(parent: Node3D, position_: Vector3, couleur: Color, nombre: int, taille: float,
		duree: float, direction := Vector3.UP, vitesse := 0.8, ouverture := 60.0) -> void:
	var p := _bouffees(_gaz("fx_fumee", Vector2.ONE * taille, couleur, [], {"fondu": 0.25, "doux": 0.35}), _nombre(nombre), duree)
	p.direction = direction
	p.spread = ouverture
	p.initial_velocity_min = vitesse * 0.3
	p.initial_velocity_max = vitesse
	p.damping_min = vitesse * 0.8
	p.damping_max = vitesse * 1.4
	p.gravity = Vector3(0.05, 0.12, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.25
	p.anim_offset_max = 0.12
	p.anim_speed_min = 0.8
	p.anim_speed_max = 0.88
	_une_fois(parent, p, position_, 0.9)


## Éclats solides qui volent et retombent.
static func eclats(parent: Node3D, position_: Vector3, couleur: Color, nombre: int, vitesse: float,
		direction := Vector3.UP, taille := 0.05, allonge := false) -> void:
	var forme := Vector3(taille * 0.5, taille * 2.6, taille * 0.5) if allonge else Vector3(taille, taille * 0.8, taille * 0.7)
	var p := _particules(_grain(couleur, forme), _nombre(nombre), 0.75)
	p.particle_flag_rotate_y = false
	p.direction = direction
	p.spread = 55.0
	p.initial_velocity_min = vitesse * 0.25
	p.initial_velocity_max = vitesse
	p.gravity = Vector3(0, -11.0, 0)
	p.particle_flag_align_y = true
	p.scale_amount_min = 0.4
	p.scale_amount_max = 1.5
	p.scale_amount_curve = _courbe([Vector2(0, 1), Vector2(0.8, 1), Vector2(1, 0)])
	p.color_initial_ramp = _degrade([Color(0.7, 0.7, 0.7), Color(1.25, 1.2, 1.15)], [0.0, 1.0])
	_une_fois(parent, p, position_, 1.0)


## Étincelles filantes.
static func etincelles(parent: Node3D, position_: Vector3, couleur: Color, nombre: int, vitesse: float,
		direction: Vector3 = Vector3.UP, ouverture: float = 65.0, duree := 0.5) -> void:
	var p := _particules(_barre(couleur.lightened(0.35), 0.016, 0.2), _nombre(nombre), duree)
	p.angle_min = 0.0
	p.angle_max = 0.0
	p.particle_flag_align_y = true
	p.direction = direction
	p.spread = ouverture
	p.initial_velocity_min = vitesse * 0.3
	p.initial_velocity_max = vitesse
	p.gravity = Vector3(0, -12.0, 0)
	p.damping_min = 0.5
	p.damping_max = 3.0
	p.lifetime_randomness = 0.5
	p.scale_amount_min = 0.4
	p.scale_amount_max = 1.3
	p.scale_amount_curve = _courbe([Vector2(0, 1.2), Vector2(1, 0.2)])
	p.color_ramp = _degrade([Color.WHITE, Color(1, 0.85, 0.7, 0.9), Color(1, 0.45, 0.25, 0)], [0.0, 0.45, 1.0])
	_une_fois(parent, p, position_, 1.0)


# --- Tirs --------------------------------------------------------------------------------

static func _repere(direction: Vector3) -> Basis:
	var x := direction.normalized()
	var haut := Vector3.UP if absf(x.y) < 0.98 else Vector3.FORWARD
	var z := x.cross(haut).normalized()
	return Basis(x, z.cross(x), z)


static func _carte(parent: Node3D, matiere: Material, taille: Vector2, decalage := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = taille
	q.center_offset = decalage
	m.mesh = q
	m.material_override = matiere
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	parent.add_child(m)
	return m


## Flamme au bout du canon : langue de feu vue de côté, étoile de face, fumée, étincelles.
static func bouche(parent: Node3D, position_: Vector3, direction: Vector3, couleur: Color, taille: float) -> void:
	var feu := Node3D.new()
	parent.add_child(feu)
	feu.transform = Transform3D(_repere(direction), position_)
	var teinte := couleur.lightened(0.1)
	var langue := _eclat("fx_bouche", teinte, 3.4, randi() % 4)
	for angle: float in [0.0, PI / 2.0]:
		_carte(feu, langue, Vector2(1.25, 0.72) * taille, Vector3(0.6 * taille, 0, 0)).rotation.x = angle + randf() * 0.6
	var etoile := _eclat("fx_etoile", teinte, 3.0, randi() % 4)
	_carte(feu, etoile, Vector2.ONE * taille * 0.95, Vector3.ZERO).rotation = Vector3(0, PI / 2.0, 0)
	var t := feu.create_tween()
	t.tween_property(feu, "scale", Vector3(1.15, 0.75, 0.75), 0.07).from(Vector3(0.75, 1.0, 1.0))
	t.tween_callback(feu.queue_free)
	poussiere(parent, position_ + direction * 0.25, Color(0.42, 0.42, 0.44, 0.16), 3, taille * 0.6, 0.8, direction, 2.0, 16.0)
	if not simple:
		etincelles(parent, position_ + direction * 0.1, couleur, 5, 7.0, direction, 16.0, 0.22)


## Choc d'un tir : éclats, poussière et étincelles selon la matière touchée.
static func impact(parent: Node3D, position_: Vector3, direction: Vector3, couleur: Color, touche: bool,
		surface := "", puissance := 1.0) -> void:
	var retour := (-direction + Vector3(0, 0.55, 0)).normalized()
	var flash := _carte(parent, _eclat("fx_etoile", couleur.lightened(0.2), 2.6, randi() % 4), Vector2.ONE * 0.55 * puissance)
	flash.position = position_ + retour * 0.06
	flash.basis = Basis(Vector3.FORWARD, randf() * TAU) * _repere(retour) * Basis(Vector3.UP, PI / 2.0)
	var t := flash.create_tween()
	t.tween_property(flash, "scale", Vector3.ONE * 0.4, 0.09)
	t.tween_callback(flash.queue_free)
	if touche:
		etincelles(parent, position_, couleur, 8, 5.0, retour, 60.0, 0.35)
		return
	var s: Array = SURFACES.get(surface, SURFACES["pierre"])
	var fin: Color = s[0]
	poussiere(parent, position_, Color(fin, 0.62), 5, 0.75 * puissance, 1.5, retour, 1.5, 38.0)
	eclats(parent, position_, s[1], 14, 5.0 * sqrt(puissance), retour, 0.045, surface in ["bois", "feuilles", "verre"])
	if s[2] > 0:
		etincelles(parent, position_, Color(1.0, 0.72, 0.35).lerp(couleur, 0.3), s[2], 7.0, retour, 55.0)


## Éclaboussure quand une unité est blessée ; elle part dans le sens du tir et tache le sol.
static func sang(parent: Node3D, sol: Node3D, position_: Vector3, sol_y: float, couleur: Color, lumineux: bool,
		direction := Vector3.ZERO) -> void:
	var vers := (direction * 1.2 + Vector3(0, 0.5, 0)).normalized()
	var p := _particules(_point(0.12, couleur, lumineux), _nombre(26), 0.6)
	p.direction = vers
	p.spread = 34.0 if direction != Vector3.ZERO else 80.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 4.6
	p.gravity = Vector3(0, -10.0, 0)
	p.scale_amount_min = 0.3
	p.scale_amount_max = 1.2
	p.color_ramp = _degrade([Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)], [0.0, 0.7, 1.0])
	_une_fois(parent, p, position_, 1.0)
	poussiere(parent, position_, Color(couleur, 0.55), 3, 0.7, 0.55, vers, 1.4, 30.0)
	for i in 2:
		var loin := direction * randf_range(0.25, 1.15) + Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3))
		marque(sol, Vector3(position_.x + loin.x, sol_y + 0.022, position_.z + loin.z), randf_range(0.6, 1.25) * (1.0 - 0.35 * i),
			Color(couleur.darkened(0.1 if lumineux else 0.35), 0.9), lumineux, "fx_sang")


static func eclair(parent: Node3D, position_: Vector3, couleur: Color, energie: float,
		portee: float, duree: float, ombre := false) -> void:
	var l := OmniLight3D.new()
	l.light_color = couleur
	l.light_energy = energie
	l.omni_range = portee
	l.light_volumetric_fog_energy = 0.5
	l.shadow_enabled = ombre and _avance() and not simple
	parent.add_child(l)
	l.position = position_
	var t := l.create_tween()
	t.tween_property(l, "light_energy", 0.0, duree).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	t.tween_callback(l.queue_free)


## Projectile qui file vers sa cible en éclairant le décor. Retourne la durée du trajet.
static func trace(parent: Node3D, de: Vector3, vers: Vector3, couleur: Color, epais: float) -> float:
	var longueur := de.distance_to(vers)
	if longueur < 0.2:
		return 0.0
	var axe := (vers - de) / longueur
	var gros := epais > 0.05
	var long := minf(2.6 if not gros else 1.9, longueur)
	var matiere := _eclat("fx_trait", couleur, 5.0 if gros else 4.0)
	matiere.set_shader_parameter("long_axe", true)
	var trait_ := _carte(parent, matiere, Vector2.ONE, Vector3(-0.5, 0, 0))
	trait_.basis = _repere(axe) * Basis.from_scale(Vector3(long, epais * 5.0, 1.0))
	trait_.position = de
	trait_.custom_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
	var duree := clampf(longueur / (46.0 if gros else 90.0), 0.06, 0.4)
	if gros:
		# Un tir d'énergie porte sa propre lumière et une boule de plasma.
		var boule := _carte(parent, _eclat("fx_etoile", couleur, 4.0, randi() % 4), Vector2.ONE * epais * 6.5)
		var face := boule.material_override as ShaderMaterial
		face.set_shader_parameter("long_axe", false)
		boule.position = de
		boule.basis = _repere(axe) * Basis(Vector3.UP, PI / 2.0)
		var lampe := OmniLight3D.new()
		lampe.light_color = couleur
		lampe.light_energy = 1.8
		lampe.omni_range = 4.5
		boule.add_child(lampe)
		var b := boule.create_tween()
		b.tween_property(boule, "position", vers, duree)
		b.tween_callback(boule.queue_free)
	var t := trait_.create_tween()
	t.tween_property(trait_, "position", vers, duree)
	t.tween_callback(trait_.queue_free)
	return duree


## Rayon continu qui s'éteint : fusil électromagnétique et lance à résonance.
static func rayon(parent: Node3D, de: Vector3, vers: Vector3, couleur: Color, epais: float, duree: float) -> void:
	var longueur := de.distance_to(vers)
	if longueur < 0.2:
		return
	var axe := (vers - de) / longueur
	for couche: Array in [[0.8, 5.0], [3.6, 0.8]]:
		var matiere := _eclat("fx_trait", couleur, couche[1])
		matiere.set_shader_parameter("long_axe", true)
		matiere.set_shader_parameter("continu", true)
		var r := _carte(parent, matiere, Vector2.ONE, Vector3(0.5, 0, 0))
		r.basis = _repere(axe) * Basis.from_scale(Vector3(longueur, epais * couche[0], 1.0))
		r.position = de
		var t := r.create_tween()
		t.tween_method(func(v: float) -> void: matiere.set_shader_parameter("energie", v), couche[1], 0.0, duree)
		t.tween_callback(r.queue_free)
	var n := clampi(int(longueur / 3.0), 1, 4)
	for i in n:
		eclair(parent, de.lerp(vers, (i + 0.5) / n), couleur, 1.3, 4.0, duree)
	# Anneaux d'air ionisé le long du rayon.
	if not simple:
		var p := _particules(_point(0.09, Color(couleur, 0.8), true), int(clampf(longueur * 3.0, 8, 60)), duree * 2.4)
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(longueur / 2.0, 0.03, 0.03)
		p.spread = 180.0
		p.initial_velocity_max = 0.5
		p.gravity = Vector3.ZERO
		p.color_ramp = _degrade([Color.WHITE, Color(1, 1, 1, 0)], [0.0, 1.0])
		_une_fois(parent, p, de.lerp(vers, 0.5), 1.0)
		p.basis = _repere(axe)


## Roquette : le corps de l'engin, sa flamme et sa traînée de fumée. Retourne la durée du trajet.
static func roquette(parent: Node3D, de: Vector3, vers: Vector3) -> float:
	var longueur := de.distance_to(vers)
	if longueur < 0.2:
		return 0.0
	var axe := (vers - de) / longueur
	var engin := Node3D.new()
	parent.add_child(engin)
	engin.transform = Transform3D(_repere(axe), de)
	var corps := MeshInstance3D.new()
	var tube := CapsuleMesh.new()
	tube.radius = 0.055
	tube.height = 0.5
	corps.mesh = tube
	corps.material_override = Matieres.materiau("acier")
	corps.rotation.z = PI / 2.0
	engin.add_child(corps)
	var feu := _eclat("fx_bouche", Color(1.0, 0.6, 0.25), 4.0, randi() % 4)
	for angle: float in [0.0, PI / 2.0]:
		var c := _carte(engin, feu, Vector2(0.95, 0.5), Vector3(0.45, 0, 0))
		c.basis = Basis(Vector3.RIGHT, angle) * Basis(Vector3.UP, PI)
		c.position.x = -0.2
	var lampe := OmniLight3D.new()
	lampe.light_color = Color(1.0, 0.6, 0.25)
	lampe.light_energy = 2.2
	lampe.omni_range = 6.0
	engin.add_child(lampe)
	var duree := clampf(longueur / 26.0, 0.18, 0.9)
	var n := _nombre(clampi(int(longueur * 2.2), 8, 44))
	var file := _bouffees(_gaz("fx_fumee", Vector2.ONE * 0.95, Color(0.62, 0.61, 0.6, 0.62), [], {"fondu": 0.15}), n, 2.0)
	file.one_shot = true
	file.explosiveness = 0.0
	file.local_coords = false
	file.speed_scale = 1.0
	file.lifetime = 2.0
	file.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINT
	file.initial_velocity_max = 0.35
	file.spread = 180.0
	file.scale_amount_min = 0.5
	file.scale_amount_max = 1.1
	file.gravity = Vector3(0.1, 0.18, 0)
	# Une particule par tronçon : elles naissent pendant le vol, pas pendant toute leur vie.
	file.explosiveness = clampf(1.0 - duree / 2.0, 0.0, 0.95)
	engin.add_child(file)
	file.position.x = -0.35
	file.emitting = true
	var t := engin.create_tween()
	t.tween_property(engin, "position", vers, duree).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
	t.tween_callback(func() -> void:
		corps.visible = false
		lampe.visible = false
		for c: Node in engin.get_children():
			if c is MeshInstance3D:
				(c as MeshInstance3D).visible = false)
	t.tween_interval(2.4)
	t.tween_callback(engin.queue_free)
	return duree


# --- Explosions, feu, fumée -----------------------------------------------------------------

## Explosion complète. `rayon` en cases ; `chaud` : FEU ou PLASMA ; `sol` : teinte de la poussière.
static func explosion(parent: Node3D, centre: Vector3, rayon_: float, chaud: Array = FEU,
		sol := Color(0.45, 0.40, 0.34)) -> void:
	var plasma := chaud == PLASMA
	var taille := 2.4 + rayon_ * 2.35
	var suie := Color(0.16, 0.15, 0.24) if plasma else SUIE
	# Éclair blanc de la première image.
	var flash := _particules(_point(taille * 1.25, (chaud[2] as Color), true), 1, 0.12)
	flash.gravity = Vector3.ZERO
	flash.color_ramp = _degrade([Color.WHITE, Color(1, 1, 1, 0)], [0.0, 1.0])
	_une_fois(parent, flash, centre, 1.0)
	# La boule de feu : une grande, puis d'autres décalées autour.
	var grande := _bouffees(_gaz("fx_explosion", Vector2.ONE * taille, suie, chaud, {"fondu": 0.55, "doux": 0.8, "rang": 2}), 1, 1.75, 25.0)
	grande.anim_offset_min = 0.03
	grande.anim_offset_max = 0.03
	grande.anim_speed_min = 0.96
	grande.anim_speed_max = 0.96
	_une_fois(parent, grande, centre + Vector3(0, taille * 0.10, 0), 1.0)
	var autres := _bouffees(_gaz("fx_explosion", Vector2.ONE * taille * 0.62, suie, chaud, {"fondu": 0.5, "doux": 0.8, "rang": 1}),
		_nombre(5), 1.35)
	autres.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	autres.emission_sphere_radius = rayon_ * 0.55
	autres.direction = Vector3.UP
	autres.spread = 80.0
	autres.initial_velocity_min = 0.4
	autres.initial_velocity_max = 1.6
	autres.damping_min = 1.0
	autres.damping_max = 2.0
	autres.scale_amount_min = 0.7
	autres.scale_amount_max = 1.2
	autres.anim_speed_min = 0.99
	autres.anim_speed_max = 0.99
	_une_fois(parent, autres, centre, 0.82)
	# Fumée noire qui s'élève et reste un moment.
	var volutes := _bouffees(_gaz("fx_fumee", Vector2.ONE * taille * 0.72, Color(suie.lightened(0.12), 0.72), [], {"fondu": 0.35, "doux": 0.9}),
		_nombre(8), 4.2)
	volutes.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	volutes.emission_sphere_radius = rayon_ * 0.5
	volutes.direction = Vector3.UP
	volutes.spread = 35.0
	volutes.initial_velocity_min = 0.35
	volutes.initial_velocity_max = 1.1
	volutes.damping_min = 0.1
	volutes.damping_max = 0.3
	volutes.gravity = Vector3(0.14, 0.05, 0.03)
	volutes.scale_amount_min = 0.7
	volutes.scale_amount_max = 1.25
	volutes.anim_speed_min = 0.95
	volutes.anim_speed_max = 0.95
	volutes.color_ramp = _degrade([Color(1, 1, 1, 0), Color(1, 1, 1, 0), Color.WHITE, Color.WHITE], [0.0, 0.10, 0.22, 1.0])
	_une_fois(parent, volutes, centre + Vector3(0, 0.3, 0), 0.75)
	# Souffle de poussière au ras du sol.
	var souffle := _bouffees(_gaz("fx_souffle", Vector2.ONE * (3.0 + rayon_ * 3.6), Color(sol.darkened(0.25), 0.5), [], {"couche": true, "fondu": 0.35, "doux": 0.15}), 1, 1.5)
	souffle.particle_flag_rotate_y = true
	souffle.anim_speed_min = 0.98
	souffle.anim_speed_max = 0.98
	_une_fois(parent, souffle, centre + Vector3(0, -0.55, 0), 1.0)
	etincelles(parent, centre, chaud[1], 46, 9.0 + rayon_ * 2.0, Vector3.UP, 85.0, 0.8)
	eclats(parent, centre, sol.darkened(0.45), 34, 8.0 + rayon_, Vector3.UP, 0.10)
	# Fragments incandescents qui traînent leur fumée.
	if not simple:
		for i in 6:
			_brandon(parent, centre, 3.5 + rayon_ * 1.3, chaud)
	if _avance() and not simple:
		_onde(parent, centre, 3.0 + rayon_ * 3.2)


## Fragment en feu : il décrit une cloche et laisse des bouffées derrière lui.
static func _brandon(parent: Node3D, centre: Vector3, vitesse: float, chaud: Array) -> void:
	var n := Node3D.new()
	parent.add_child(n)
	n.position = centre
	var file := _bouffees(_gaz("fx_fumee", Vector2.ONE * 0.6, Color(0.2, 0.19, 0.19, 0.6), [], {"fondu": 0.1}), 14, 1.3)
	file.local_coords = false
	file.initial_velocity_max = 0.15
	file.scale_amount_min = 0.5
	file.scale_amount_max = 1.0
	file.scale_amount_curve = _courbe([Vector2(0, 0.5), Vector2(1, 1.6)])
	n.add_child(file)
	var tete := _particules(_point(0.05, chaud[1], true), 9, 0.10)
	tete.gravity = Vector3.ZERO
	n.add_child(tete)
	var a := randf() * TAU
	var v := Vector3(cos(a), randf_range(1.0, 2.0), sin(a)) * vitesse * randf_range(0.5, 1.0)
	var duree := (v.y + sqrt(v.y * v.y + 2.0 * 9.8 * centre.y)) / 9.8 if centre.y < 2.5 else 1.1
	var t := n.create_tween()
	t.tween_method(func(s: float) -> void:
		n.position = centre + v * s + Vector3(0, -4.9 * s * s, 0), 0.0, duree, duree)
	t.tween_callback(func() -> void:
		file.emitting = false
		tete.emitting = false)
	t.tween_interval(1.5)
	t.tween_callback(n.queue_free)


## Bulle d'air comprimé qui déforme l'image.
static func _onde(parent: Node3D, centre: Vector3, taille: float) -> void:
	var m := ShaderMaterial.new()
	m.shader = CHOC
	m.render_priority = 4
	var onde := _carte(parent, m, Vector2.ONE * taille)
	onde.position = centre
	var t := onde.create_tween()
	t.tween_method(func(v: float) -> void: m.set_shader_parameter("avancement", v), 0.0, 1.0, 0.42) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	t.tween_callback(onde.queue_free)


## Foyer qui brûle : flammes simulées, braises et fumée noire.
static func flammes(position_: Vector3) -> Node3D:
	var foyer := Node3D.new()
	foyer.position = position_
	var base := _bouffees(_gaz("fx_feu", Vector2(2.7, 2.7), Color(SUIE, 0.95), FEU, {"fondu": 2.0, "haut": 1.08, "doux": 0.3, "rang": 1, "chaleur": 1.75}),
		_nombre(5), 2.13, 5.0)
	base.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	base.emission_box_extents = Vector3(0.45, 0.0, 0.45)
	base.preprocess = 2.2
	base.anim_offset_max = 1.0
	base.anim_speed_min = 1.0
	base.anim_speed_max = 1.0
	base.initial_velocity_max = 0.0
	base.scale_amount_min = 0.55
	base.scale_amount_max = 1.0
	base.color_ramp = _degrade([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)], [0.0, 0.16, 0.82, 1.0])
	foyer.add_child(base)
	var braises := _particules(_point(0.05, Color(1.0, 0.55, 0.18), true), _nombre(14), 1.9)
	braises.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	braises.emission_box_extents = Vector3(0.5, 0.1, 0.5)
	braises.preprocess = 1.0
	braises.direction = Vector3.UP
	braises.spread = 24.0
	braises.initial_velocity_min = 0.9
	braises.initial_velocity_max = 2.8
	braises.gravity = Vector3(0.35, 0.25, 0.1)
	braises.color_ramp = _degrade([Color.WHITE, Color(1, 0.6, 0.35, 0.9), Color(1, 0.3, 0.1, 0)], [0.0, 0.6, 1.0])
	foyer.add_child(braises)
	var noire := _bouffees(_gaz("fx_fumee", Vector2.ONE * 1.9, Color(0.085, 0.08, 0.08, 0.5), [], {"fondu": 0.3, "doux": 0.8}), _nombre(6), 3.6)
	noire.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	noire.emission_box_extents = Vector3(0.25, 0.1, 0.25)
	noire.preprocess = 3.6
	noire.direction = Vector3.UP
	noire.spread = 10.0
	noire.initial_velocity_min = 0.7
	noire.initial_velocity_max = 1.1
	noire.gravity = Vector3(0.16, 0.02, 0.05)
	noire.scale_amount_curve = _courbe([Vector2(0, 0.45), Vector2(1, 1.5)])
	noire.color_ramp = _degrade([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE], [0.0, 0.25, 1.0])
	noire.position.y = 1.5
	foyer.add_child(noire)
	return foyer


## Fumée épaisse d'une case : elle bloque la vue, elle doit se lire comme un mur.
static func fumee(position_: Vector3) -> CPUParticles3D:
	var p := _bouffees(_gaz("fx_fumee", Vector2.ONE * 2.9, Color(0.66, 0.67, 0.70, 0.78), [], {"fondu": 2.0, "doux": 0.8}), _nombre(7), 5.0)
	p.preprocess = 5.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.5, 0.35, 0.5)
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 0.03
	p.initial_velocity_max = 0.14
	p.anim_offset_min = 0.12
	p.anim_offset_max = 0.2
	p.anim_speed_min = 0.55
	p.anim_speed_max = 0.65
	p.angular_velocity_min = -7.0
	p.angular_velocity_max = 7.0
	p.color_ramp = _degrade([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)], [0.0, 0.22, 0.72, 1.0])
	p.position = position_ + Vector3(0, 0.95, 0)
	return p


## Colonne de fumée au loin, ou au-dessus d'une épave. `chaud` éclaire sa base.
static func panache(position_: Vector3, large: float, haut: float, teinte := Color(0.13, 0.125, 0.13, 0.7)) -> CPUParticles3D:
	var duree := haut / 1.5
	var p := _bouffees(_gaz("fx_fumee", Vector2.ONE * large * 1.7, teinte, [], {"fondu": 0.45, "doux": 1.2}), _nombre(int(clampf(haut * 1.5, 8, 26))), duree)
	p.preprocess = duree
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = large * 0.18
	p.direction = Vector3.UP
	p.spread = 5.0
	p.initial_velocity_min = 1.3
	p.initial_velocity_max = 1.7
	p.gravity = Vector3(0.10, 0.0, 0.04)
	p.anim_speed_min = 0.9
	p.anim_speed_max = 0.95
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.2
	p.scale_amount_curve = _courbe([Vector2(0, 0.35), Vector2(1, 1.8)])
	p.color_ramp = _degrade([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE], [0.0, 0.12, 1.0])
	p.position = position_
	return p


# --- Débris et marques ------------------------------------------------------------------------

## Petit corps soumis à la physique : douilles et débris. `maillage` remplace la boîte.
static func debris(parent: Node3D, position_: Vector3, taille: Vector3, matiere: Material,
		vitesse: Vector3, duree: float, maillage: Mesh = null, echelle := 1.0) -> RigidBody3D:
	var corps := RigidBody3D.new()
	corps.mass = 0.1
	corps.collision_layer = 2
	corps.collision_mask = 1
	corps.angular_damp = 1.2
	corps.linear_damp = 0.15
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = taille
	forme.shape = boite
	corps.add_child(forme)
	var m := MeshInstance3D.new()
	if maillage != null:
		m.mesh = maillage
		m.scale = Vector3.ONE * echelle
	else:
		var mesh := BoxMesh.new()
		mesh.size = taille
		m.mesh = mesh
		m.material_override = matiere
	m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	corps.add_child(m)
	parent.add_child(corps)
	corps.position = position_
	corps.rotation = Vector3(randf(), randf(), randf()) * TAU
	corps.linear_velocity = vitesse
	corps.angular_velocity = Vector3(vitesse.z, vitesse.x, vitesse.y) * 2.4
	parent.get_tree().create_timer(duree).timeout.connect(corps.queue_free)
	return corps


## Une des quatre images d'une planche, en texture séparée (les décalcomanies n'en découpent pas).
static func _variante(motif: String, suffixe: String, i: int, sur_noir := false) -> Texture2D:
	var cle := "%s%s%d %s" % [motif, suffixe, i, sur_noir]
	if not _variantes.has(cle):
		var image := Matieres.image(motif + suffixe)
		image.convert(Image.FORMAT_RGBA8)
		var c := image.get_width() / 2
		var coin := image.get_region(Rect2i(i % 2 * c, i / 2 * c, c, c))
		if sur_noir: # la lueur d'une décalcomanie ignore la transparence
			var noir := Image.create(c, c, false, Image.FORMAT_RGBA8)
			noir.fill(Color.BLACK)
			noir.blend_rect(coin, Rect2i(0, 0, c, c), Vector2i.ZERO)
			coin = noir
		coin.generate_mipmaps(suffixe == "_n")
		_variantes[cle] = ImageTexture.create_from_image(coin)
	return _variantes[cle]


## Brûlure, tache ou impact qui reste jusqu'à la fin de la mission. `normale` : face touchée.
static func marque(parent: Node3D, position_: Vector3, taille: float, couleur: Color, lueur := false,
		motif := "fx_brulure", normale := Vector3.UP, tour := INF) -> void:
	var quatre := motif in ["fx_sang", "fx_trou"]
	var i := randi() % 4
	var image: Texture2D = _variante(motif, "_a", i) if quatre else Matieres.texture(motif + "_a")
	var angle := randf() * TAU if tour == INF else tour
	var base := Basis(Vector3.UP, angle)
	if normale != Vector3.UP:
		var x := normale.cross(Vector3.UP).normalized()
		base = Basis(x, normale, x.cross(normale)) * base
	var n: Node3D
	if _avance():
		var d := Decal.new()
		d.size = Vector3(taille, 0.7 if normale == Vector3.UP else 0.4, taille)
		d.texture_albedo = image
		d.modulate = couleur
		d.upper_fade = 0.4
		d.lower_fade = 0.4
		d.normal_fade = 0.35
		d.cull_mask = 1
		if lueur:
			d.texture_emission = _variante(motif, "_a", i, true)
			d.emission_energy = 0.55
		if motif == "fx_trou":
			d.texture_normal = _variante(motif, "_n", i)
		n = d
	else:
		var m := MeshInstance3D.new()
		var plan := PlaneMesh.new()
		plan.size = Vector2.ONE * taille
		m.mesh = plan
		var cle := "marque %s %d %s %s" % [motif, i if quatre else 0, couleur.to_html(), lueur]
		if not _matieres.has(cle):
			var matiere := StandardMaterial3D.new()
			matiere.albedo_texture = image
			matiere.albedo_color = couleur
			matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			matiere.roughness = 0.25 if motif == "fx_sang" else 0.95
			if lueur:
				matiere.emission_enabled = true
				matiere.emission_texture = _variante(motif, "_a", i, true)
				matiere.emission = Color(couleur, 1.0)
				matiere.emission_energy_multiplier = 0.5
			_matieres[cle] = matiere
		m.material_override = _matieres[cle]
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n = m
	parent.add_child(n)
	n.transform = Transform3D(base, position_ + normale * randf_range(0.0, 0.006))
	_marques.append(n)
	while _marques.size() > (MARQUES_MAX if not simple else MARQUES_MAX / 2):
		var vieille: Variant = _marques.pop_front()
		if is_instance_valid(vieille):
			(vieille as Node).queue_free()


## Flaque qui s'étend lentement sous un corps.
static func mare(parent: Node3D, position_: Vector3, couleur: Color, lueur: bool) -> void:
	marque(parent, position_, 1.7, couleur, lueur, "fx_sang")
	var n: Node3D = _marques.back()
	var t := n.create_tween()
	t.tween_property(n, "scale", Vector3.ONE, 3.5).from(Vector3(0.25, 1.0, 0.25)).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


static func texte_flottant(parent: Node3D, position_: Vector3, contenu: String, couleur: Color) -> void:
	var l := Label3D.new()
	l.text = contenu
	l.modulate = couleur
	l.font_size = 72
	l.outline_size = 20
	l.pixel_size = 0.006
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.render_priority = 5
	parent.add_child(l)
	l.position = position_
	var t := l.create_tween().set_parallel()
	t.tween_property(l, "position", position_ + Vector3(0, 0.9, 0), 1.1)
	t.tween_property(l, "modulate:a", 0.0, 1.1).set_delay(0.5)
	t.chain().tween_callback(l.queue_free)
