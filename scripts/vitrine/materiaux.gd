## Matériaux PBR générés par code : aucune ressource externe en phase 0.
extends RefCounted


static func bruit(graine: int, frequence: float, normale: bool = false,
		force: float = 4.0) -> NoiseTexture2D:
	var source := FastNoiseLite.new()
	source.seed = graine
	source.frequency = frequence
	source.fractal_octaves = 4
	var texture := NoiseTexture2D.new()
	texture.width = 1024
	texture.height = 1024
	texture.seamless = true
	texture.as_normal_map = normale
	texture.bump_strength = force
	texture.noise = source
	return texture


static func matiere(couleur: Color, rugosite: float, metal: float = 0.0,
		graine: int = 1, echelle: float = 0.5) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = couleur
	m.albedo_texture = _nuances(graine)
	m.roughness = rugosite
	m.metallic = metal
	m.normal_enabled = true
	m.normal_texture = bruit(graine, 0.02, true)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * echelle
	return m


static func lumineux(couleur: Color, energie: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = couleur
	m.emission_enabled = true
	m.emission = couleur
	m.emission_energy_multiplier = energie
	return m


static func _nuances(graine: int) -> NoiseTexture2D:
	var texture := bruit(graine + 100, 0.012)
	var degrade := Gradient.new()
	degrade.set_color(0, Color(0.55, 0.55, 0.55))
	degrade.set_color(1, Color(1, 1, 1))
	texture.color_ramp = degrade
	return texture
