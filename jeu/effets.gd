## Effets visuels brefs ou persistants : tirs, explosions, feu, fumée, débris.
extends RefCounted

const Materiaux := preload("res://scripts/vitrine/materiaux.gd")

static var _rond: GradientTexture2D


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


static func _disque(taille: float, couleur: Color, lumineux: bool) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2.ONE * taille
	var m := StandardMaterial3D.new()
	m.albedo_texture = rond()
	m.albedo_color = couleur
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	if lumineux:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	q.material = m
	return q


## Gerbe de particules qui se supprime toute seule.
static func gerbe(parent: Node3D, position_: Vector3, couleur: Color, nombre: int, vitesse: float,
		duree: float, taille: float, lumineux: bool = true, gravite: float = -9.0) -> void:
	var p := CPUParticles3D.new()
	p.mesh = _disque(taille, couleur, lumineux)
	p.amount = nombre
	p.lifetime = duree
	p.one_shot = true
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = 75.0
	p.initial_velocity_min = vitesse * 0.4
	p.initial_velocity_max = vitesse
	p.gravity = Vector3(0, gravite, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.4
	var fondu := Gradient.new()
	fondu.set_color(0, Color.WHITE)
	fondu.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = fondu
	parent.add_child(p)
	p.position = position_
	p.emitting = true
	parent.get_tree().create_timer(duree + 0.3).timeout.connect(p.queue_free)


static func flammes(position_: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = _disque(0.55, Color(1.0, 0.45, 0.1, 0.8), true)
	p.amount = 18
	p.lifetime = 0.8
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.55, 0.05, 0.55)
	p.direction = Vector3.UP
	p.spread = 10.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.6
	p.gravity = Vector3(0, 0.8, 0)
	p.scale_amount_min = 0.4
	p.scale_amount_max = 1.2
	p.position = position_
	return p


static func fumee(position_: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = _disque(2.3, Color(0.55, 0.57, 0.62, 0.55), false)
	p.amount = 12
	p.lifetime = 3.0
	p.preprocess = 3.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.45, 0.4, 0.45)
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 0.05
	p.initial_velocity_max = 0.18
	p.gravity = Vector3.ZERO
	p.position = position_ + Vector3(0, 0.9, 0)
	return p


static func eclair(parent: Node3D, position_: Vector3, couleur: Color, energie: float,
		portee: float, duree: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = couleur
	l.light_energy = energie
	l.omni_range = portee
	parent.add_child(l)
	l.position = position_
	var t := l.create_tween()
	t.tween_property(l, "light_energy", 0.0, duree)
	t.tween_callback(l.queue_free)


static func trace(parent: Node3D, de: Vector3, vers: Vector3, couleur: Color, epais: float) -> float:
	var longueur := de.distance_to(vers)
	if longueur < 0.2:
		return 0.0
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(epais, epais, minf(1.6, longueur))
	m.mesh = b
	m.material_override = Materiaux.lumineux(couleur, 6.0)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	m.position = de
	m.look_at(parent.to_global(vers))
	var duree := clampf(longueur / 90.0, 0.05, 0.22)
	var t := m.create_tween()
	t.tween_property(m, "position", vers, duree)
	t.tween_callback(m.queue_free)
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


## Brûlure ou impact qui reste au sol jusqu'à la fin de la mission.
static func marque(parent: Node3D, position_: Vector3, taille: float, couleur: Color) -> void:
	var m := MeshInstance3D.new()
	var plan := PlaneMesh.new()
	plan.size = Vector2.ONE * taille
	m.mesh = plan
	var matiere := StandardMaterial3D.new()
	matiere.albedo_texture = rond()
	matiere.albedo_color = couleur
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.roughness = 1.0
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
