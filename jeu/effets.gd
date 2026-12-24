## Effets visuels brefs ou persistants : tirs, impacts, explosions, feu, fumée, débris.
extends RefCounted

const Materiaux := preload("res://scripts/vitrine/materiaux.gd")
const Matieres := preload("res://jeu/matieres.gd")

static var _rond: GradientTexture2D
static var _disques := {}
static var _barres := {}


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
	_disques.clear()
	_barres.clear()


## Carré face à la caméra portant une image d'effet.
static func _disque(taille: float, couleur: Color, lumineux: bool, image := "bouffee", opaque := false) -> QuadMesh:
	var cle := "%f %s %s %s %s" % [taille, couleur.to_html(), lumineux, image, opaque]
	if not _disques.has(cle):
		var q := QuadMesh.new()
		q.size = Vector2.ONE * taille
		var m := StandardMaterial3D.new()
		m.albedo_texture = rond() if image == "rond" else Matieres.texture(image + "_a")
		# Au-delà de 1, les flammes débordent en halo.
		m.albedo_color = Color(couleur.r * 1.5, couleur.g * 1.5, couleur.b * 1.5, couleur.a) if opaque else couleur
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.particles_anim_h_frames = 1
		m.particles_anim_v_frames = 1
		m.vertex_color_use_as_albedo = true
		if lumineux:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			# Les flammes masquent le fond : ajoutées à la neige, elles deviendraient blanches.
			if not opaque:
				m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		else:
			m.roughness = 1.0
		q.material = m
		_disques[cle] = q
	return _disques[cle]


## Petit trait lumineux, pour les étincelles : orienté suivant sa vitesse.
static func _barre(couleur: Color, epais: float, long: float) -> BoxMesh:
	var cle := "%s %f %f" % [couleur.to_html(), epais, long]
	if not _barres.has(cle):
		var b := BoxMesh.new()
		b.size = Vector3(epais, long, epais)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = couleur
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		b.material = m
		_barres[cle] = b
	return _barres[cle]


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
	p.angle_min = -180.0
	p.angle_max = 180.0
	return p


static func _une_fois(parent: Node3D, p: CPUParticles3D, position_: Vector3) -> void:
	p.one_shot = true
	p.explosiveness = 0.95
	parent.add_child(p)
	p.position = position_
	p.emitting = true
	parent.get_tree().create_timer(p.lifetime + 0.3).timeout.connect(p.queue_free)


## Gerbe de particules qui se supprime toute seule.
static func gerbe(parent: Node3D, position_: Vector3, couleur: Color, nombre: int, vitesse: float,
		duree: float, taille: float, lumineux: bool = true, gravite: float = -9.0) -> void:
	var p := _particules(_disque(taille * 1.3, couleur, lumineux, "rond" if taille < 0.2 else "bouffee"), nombre, duree)
	p.direction = Vector3.UP
	p.spread = 75.0
	p.initial_velocity_min = vitesse * 0.4
	p.initial_velocity_max = vitesse
	p.gravity = Vector3(0, gravite, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.4
	p.color_ramp = _degrade([Color.WHITE, Color(1, 1, 1, 0)], [0.0, 1.0])
	_une_fois(parent, p, position_)


## Étincelles filantes.
static func etincelles(parent: Node3D, position_: Vector3, couleur: Color, nombre: int, vitesse: float,
		direction: Vector3 = Vector3.UP, ouverture: float = 65.0) -> void:
	var p := _particules(_barre(couleur.lightened(0.35), 0.018, 0.16), nombre, 0.45)
	p.angle_min = 0.0
	p.angle_max = 0.0
	p.particle_flag_align_y = true
	p.direction = direction
	p.spread = ouverture
	p.initial_velocity_min = vitesse * 0.35
	p.initial_velocity_max = vitesse
	p.gravity = Vector3(0, -12.0, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	p.color_ramp = _degrade([Color.WHITE, Color(1, 1, 1, 0.8), Color(1, 0.6, 0.4, 0)], [0.0, 0.5, 1.0])
	_une_fois(parent, p, position_)


## Flamme au bout du canon, avec un peu de fumée.
static func bouche(parent: Node3D, position_: Vector3, direction: Vector3, couleur: Color, taille: float) -> void:
	var etoile := _particules(_disque(taille, couleur.lightened(0.25), true, "etoile"), 3, 0.13)
	etoile.spread = 0.0
	etoile.initial_velocity_min = 0.0
	etoile.initial_velocity_max = 0.0
	etoile.gravity = Vector3.ZERO
	etoile.scale_amount_min = 0.8
	etoile.scale_amount_max = 1.2
	_une_fois(parent, etoile, position_ + direction * 0.12)
	var fumet := _particules(_disque(0.28, Color(0.6, 0.62, 0.68, 0.3), false), 5, 0.8)
	fumet.direction = direction
	fumet.spread = 22.0
	fumet.initial_velocity_min = 0.3
	fumet.initial_velocity_max = 1.6
	fumet.damping_min = 1.5
	fumet.damping_max = 2.5
	fumet.gravity = Vector3(0, 0.4, 0)
	fumet.scale_amount_min = 0.6
	fumet.scale_amount_max = 1.5
	fumet.color_ramp = _degrade([Color.WHITE, Color(1, 1, 1, 0)], [0.0, 1.0])
	_une_fois(parent, fumet, position_ + direction * 0.15)


## Choc d'un tir : éclat, étincelles et poussière.
static func impact(parent: Node3D, position_: Vector3, direction: Vector3, couleur: Color, touche: bool) -> void:
	etincelles(parent, position_, couleur, 14 if touche else 9, 6.0, -direction + Vector3(0, 0.5, 0), 60.0)
	gerbe(parent, position_, Color(couleur, 0.8), 3, 0.4, 0.16, 0.45, true, 0.0)
	if not touche:
		gerbe(parent, position_, Color(0.55, 0.52, 0.48, 0.5), 6, 1.2, 0.9, 0.4, false, -0.6)


## Éclaboussure quand une unité est blessée, et tache au sol.
static func sang(parent: Node3D, sol: Node3D, position_: Vector3, sol_y: float, couleur: Color, lumineux: bool) -> void:
	gerbe(parent, position_, couleur, 14, 2.6, 0.55, 0.11, lumineux, -10.0)
	gerbe(parent, position_, Color(couleur, couleur.a * 0.55), 4, 0.6, 0.45, 0.4, lumineux, -1.0)
	var tache := Vector3(position_.x + randf_range(-0.45, 0.45), 0.0, position_.z + randf_range(-0.45, 0.45))
	tache.y = sol_y + 0.022
	marque(sol, tache, randf_range(0.45, 0.85), Color(couleur.darkened(0.15 if lumineux else 0.45), 0.8), lumineux)


## Explosion complète : boule de feu, onde de choc, étincelles, fumée qui monte.
static func explosion(parent: Node3D, centre: Vector3, rayon: float) -> void:
	var feu := _particules(_disque(1.1, Color.WHITE, true, "bouffee", true), 26, 0.55)
	feu.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	feu.emission_sphere_radius = 0.25 * rayon
	feu.spread = 180.0
	feu.initial_velocity_min = 0.8
	feu.initial_velocity_max = 2.6 + rayon
	feu.damping_min = 3.0
	feu.damping_max = 6.0
	feu.gravity = Vector3(0, 1.5, 0)
	feu.scale_amount_min = 0.6 + rayon * 0.15
	feu.scale_amount_max = 1.1 + rayon * 0.4
	feu.scale_amount_curve = _courbe([Vector2(0, 0.5), Vector2(0.35, 1.3), Vector2(1, 1.6)])
	feu.color_ramp = _degrade([Color(1.0, 0.8, 0.32, 0.95), Color(0.95, 0.36, 0.03, 0.85), Color(0.45, 0.07, 0.01, 0.6),
		Color(0.1, 0.04, 0.02, 0.0)], [0.0, 0.25, 0.6, 1.0])
	_une_fois(parent, feu, centre)
	var fumees := _particules(_disque(1.3, Color(0.22, 0.21, 0.22, 0.75), false), 18, 2.6)
	fumees.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fumees.emission_sphere_radius = 0.4 * rayon
	fumees.spread = 180.0
	fumees.initial_velocity_min = 0.2
	fumees.initial_velocity_max = 1.4
	fumees.damping_min = 0.6
	fumees.damping_max = 1.4
	fumees.gravity = Vector3(0.15, 0.55, 0)
	fumees.scale_amount_min = 0.7
	fumees.scale_amount_max = 1.2 + rayon * 0.3
	fumees.scale_amount_curve = _courbe([Vector2(0, 0.4), Vector2(0.3, 1.1), Vector2(1, 1.7)])
	fumees.color_ramp = _degrade([Color(1, 0.75, 0.5, 0.0), Color(1, 0.9, 0.8, 1.0), Color(1, 1, 1, 0.0)], [0.0, 0.18, 1.0])
	_une_fois(parent, fumees, centre)
	etincelles(parent, centre, Color(1.0, 0.7, 0.25), 46, 8.0 + rayon * 2.0, Vector3.UP, 85.0)
	var onde := MeshInstance3D.new()
	var plan := PlaneMesh.new()
	plan.size = Vector2.ONE
	onde.mesh = plan
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.albedo_texture = Matieres.texture("choc_a")
	matiere.albedo_color = Color(1.0, 0.75, 0.45, 0.8)
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	onde.material_override = matiere
	onde.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(onde)
	onde.position = centre + Vector3(0, -0.6, 0)
	var t := onde.create_tween().set_parallel()
	t.tween_property(onde, "scale", Vector3.ONE * rayon * 5.5, 0.38).from(Vector3.ONE * 0.4).set_ease(Tween.EASE_OUT) \
		.set_trans(Tween.TRANS_CUBIC)
	t.tween_property(matiere, "albedo_color:a", 0.0, 0.38)
	t.chain().tween_callback(onde.queue_free)


## Foyer qui brûle : flammes, braises, fumée noire et lueur qui vacille.
static func flammes(position_: Vector3) -> Node3D:
	var foyer := Node3D.new()
	foyer.position = position_
	var langue := _disque(1.0, Color.WHITE, true, "flamme", true)
	langue.size = Vector2(0.75, 1.15)
	var base := _particules(langue, 24, 0.7)
	base.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	base.emission_box_extents = Vector3(0.5, 0.05, 0.5)
	base.preprocess = 0.7
	base.direction = Vector3.UP
	base.spread = 8.0
	base.initial_velocity_min = 0.6
	base.initial_velocity_max = 1.5
	base.gravity = Vector3(0, 0.9, 0)
	base.angle_min = -12.0
	base.angle_max = 12.0
	base.scale_amount_min = 0.6
	base.scale_amount_max = 1.25
	base.scale_amount_curve = _courbe([Vector2(0, 0.6), Vector2(0.25, 1.1), Vector2(1, 0.15)])
	base.color_ramp = _degrade([Color(1.0, 0.7, 0.2, 0.0), Color(1.0, 0.46, 0.04, 0.9), Color(0.7, 0.13, 0.01, 0.7),
		Color(0.18, 0.03, 0.01, 0.0)], [0.0, 0.18, 0.6, 1.0])
	foyer.add_child(base)
	var coeur := _particules(_disque(0.5, Color(1.0, 0.72, 0.25, 0.8), true, "flamme"), 10, 0.45)
	coeur.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	coeur.emission_box_extents = Vector3(0.36, 0.02, 0.36)
	coeur.preprocess = 0.45
	coeur.direction = Vector3.UP
	coeur.spread = 6.0
	coeur.initial_velocity_min = 0.5
	coeur.initial_velocity_max = 1.1
	coeur.gravity = Vector3(0, 0.8, 0)
	coeur.angle_min = -10.0
	coeur.angle_max = 10.0
	coeur.scale_amount_curve = _courbe([Vector2(0, 0.7), Vector2(0.3, 1.0), Vector2(1, 0.2)])
	coeur.color_ramp = _degrade([Color(1, 1, 1, 0), Color.WHITE, Color(1, 0.5, 0.2, 0)], [0.0, 0.25, 1.0])
	foyer.add_child(coeur)
	var braises := _particules(_disque(0.06, Color(1.0, 0.6, 0.2), true, "rond"), 10, 1.6)
	braises.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	braises.emission_box_extents = Vector3(0.45, 0.1, 0.45)
	braises.direction = Vector3.UP
	braises.spread = 28.0
	braises.initial_velocity_min = 0.8
	braises.initial_velocity_max = 2.4
	braises.gravity = Vector3(0.2, 0.2, 0)
	braises.color_ramp = _degrade([Color.WHITE, Color(1, 0.5, 0.3, 0)], [0.0, 1.0])
	foyer.add_child(braises)
	var noire := _particules(_disque(1.0, Color(0.12, 0.11, 0.12, 0.45), false), 8, 2.4)
	noire.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	noire.emission_box_extents = Vector3(0.3, 0.1, 0.3)
	noire.preprocess = 2.0
	noire.direction = Vector3.UP
	noire.spread = 12.0
	noire.initial_velocity_min = 0.5
	noire.initial_velocity_max = 1.0
	noire.gravity = Vector3(0.2, 0.2, 0)
	noire.scale_amount_curve = _courbe([Vector2(0, 0.4), Vector2(1, 1.6)])
	noire.color_ramp = _degrade([Color(1, 1, 1, 0), Color.WHITE, Color(1, 1, 1, 0)], [0.0, 0.3, 1.0])
	noire.position.y = 1.1
	foyer.add_child(noire)
	return foyer


static func fumee(position_: Vector3) -> CPUParticles3D:
	var p := _particules(_disque(2.3, Color(0.6, 0.62, 0.68, 0.6), false), 16, 3.0)
	p.preprocess = 3.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.45, 0.4, 0.45)
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 0.05
	p.initial_velocity_max = 0.18
	p.gravity = Vector3.ZERO
	p.angular_velocity_min = -14.0
	p.angular_velocity_max = 14.0
	p.color_ramp = _degrade([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)], [0.0, 0.2, 0.75, 1.0])
	p.position = position_ + Vector3(0, 0.9, 0)
	return p


static func eclair(parent: Node3D, position_: Vector3, couleur: Color, energie: float,
		portee: float, duree: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = couleur
	l.light_energy = energie
	l.omni_range = portee
	l.light_volumetric_fog_energy = 0.1
	parent.add_child(l)
	l.position = position_
	var t := l.create_tween()
	t.tween_property(l, "light_energy", 0.0, duree)
	t.tween_callback(l.queue_free)


## Projectile : un cœur brillant entouré d'un halo, qui file vers sa cible.
static func trace(parent: Node3D, de: Vector3, vers: Vector3, couleur: Color, epais: float) -> float:
	var longueur := de.distance_to(vers)
	if longueur < 0.2:
		return 0.0
	var trait_ := Node3D.new()
	var long := minf(1.8, longueur)
	for couche: Array in [[epais * 0.6, long, couleur.lightened(0.6), 1.0], [epais * 2.6, long * 1.15, couleur, 0.35]]:
		var m := MeshInstance3D.new()
		var b := CapsuleMesh.new()
		b.radius = couche[0] / 2.0
		b.height = couche[1]
		b.radial_segments = 6
		b.rings = 2
		m.mesh = b
		var matiere := StandardMaterial3D.new()
		matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		matiere.albedo_color = Color(couche[2], couche[3])
		m.material_override = matiere
		m.rotation.x = PI / 2.0
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		trait_.add_child(m)
	parent.add_child(trait_)
	trait_.position = de
	trait_.look_at(parent.to_global(vers))
	var duree := clampf(longueur / 80.0, 0.06, 0.26)
	var t := trait_.create_tween()
	t.tween_property(trait_, "position", vers, duree)
	t.tween_callback(trait_.queue_free)
	return duree


## Petit corps soumis à la physique : douilles et débris.
static func debris(parent: Node3D, position_: Vector3, taille: Vector3, matiere: Material,
		vitesse: Vector3, duree: float) -> void:
	var corps := RigidBody3D.new()
	corps.mass = 0.1
	corps.collision_layer = 2
	corps.collision_mask = 1
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = taille
	forme.shape = boite
	corps.add_child(forme)
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = taille
	m.mesh = mesh
	m.material_override = matiere
	corps.add_child(m)
	parent.add_child(corps)
	corps.position = position_
	corps.linear_velocity = vitesse
	corps.angular_velocity = Vector3(vitesse.z, vitesse.x, vitesse.y) * 3.0
	parent.get_tree().create_timer(duree).timeout.connect(corps.queue_free)


## Brûlure, tache ou impact qui reste au sol jusqu'à la fin de la mission.
static func marque(parent: Node3D, position_: Vector3, taille: float, couleur: Color, lueur := false) -> void:
	var m := MeshInstance3D.new()
	var plan := PlaneMesh.new()
	plan.size = Vector2.ONE * taille * 1.25
	m.mesh = plan
	var matiere := StandardMaterial3D.new()
	matiere.albedo_texture = Matieres.texture("bouffee_a")
	matiere.albedo_color = couleur
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.roughness = 0.25 if lueur else 0.9
	if lueur:
		matiere.emission_enabled = true
		matiere.emission = Color(couleur, 1.0)
		matiere.emission_energy_multiplier = 0.5
	m.material_override = matiere
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	m.position = position_
	m.rotation.y = randf() * TAU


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
