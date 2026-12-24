## Visage dessiné à partir d'un nombre : chaque soldat a le sien.
extends Control

var graine := 0


func _init(graine_: int = 0, taille: float = 52.0) -> void:
	graine = graine_
	custom_minimum_size = Vector2(taille, taille)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func changer(graine_: int) -> void:
	graine = graine_
	queue_redraw()


func _ellipse(centre: Vector2, rayon: Vector2, couleur: Color) -> void:
	var points := PackedVector2Array()
	for i in 24:
		var a := TAU * i / 24.0
		points.append(centre + Vector2(cos(a) * rayon.x, sin(a) * rayon.y))
	draw_colored_polygon(points, couleur)


func _draw() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = graine * 7919 + 13
	var t := minf(size.x, size.y)
	var c := Vector2(size.x / 2.0, size.y / 2.0)
	var teintes := [Color(0.95, 0.78, 0.65), Color(0.86, 0.66, 0.5), Color(0.72, 0.5, 0.36), Color(0.55, 0.37, 0.26), Color(0.38, 0.25, 0.18)]
	var peau: Color = teintes[rng.randi() % teintes.size()]
	var cheveux_c := [Color(0.08, 0.06, 0.05), Color(0.3, 0.18, 0.09), Color(0.6, 0.4, 0.18), Color(0.82, 0.7, 0.45), Color(0.6, 0.2, 0.08), Color(0.55, 0.56, 0.6)]
	var cheveux: Color = cheveux_c[rng.randi() % cheveux_c.size()]
	draw_rect(Rect2(c - Vector2.ONE * t / 2.0, Vector2.ONE * t), Color(0.08, 0.14, 0.23))
	_ellipse(c + Vector2(0, t * 0.48), Vector2(t * 0.38, t * 0.2), Color(0.2, 0.28, 0.24))
	var large := rng.randf_range(0.24, 0.3) * t
	var haut := rng.randf_range(0.31, 0.37) * t
	var coiffure := rng.randi() % 4
	if coiffure == 2:
		_ellipse(c + Vector2(0, t * 0.02), Vector2(large * 1.35, haut * 1.2), cheveux)
	_ellipse(c, Vector2(large, haut), peau)
	if coiffure != 3:
		_ellipse(c + Vector2(0, -haut * 0.72), Vector2(large * 0.98, haut * (0.3 if coiffure == 0 else 0.45)), cheveux)
	var ecart := large * rng.randf_range(0.38, 0.5)
	var yeux := [Color(0.2, 0.12, 0.08), Color(0.2, 0.35, 0.5), Color(0.22, 0.4, 0.25)]
	var iris: Color = yeux[rng.randi() % yeux.size()]
	for s: float in [-1.0, 1.0]:
		var o := c + Vector2(s * ecart, -haut * 0.1)
		_ellipse(o, Vector2(t * 0.052, t * 0.032), Color(0.94, 0.95, 0.96))
		draw_circle(o, t * 0.026, iris)
		draw_line(o + Vector2(-t * 0.065, -t * 0.065 + rng.randf_range(-0.01, 0.01) * t),
			o + Vector2(t * 0.065, -t * 0.065 + rng.randf_range(-0.01, 0.01) * t), cheveux.darkened(0.2), maxf(1.0, t * 0.03))
	draw_line(c + Vector2(0, -haut * 0.05), c + Vector2(t * 0.02, haut * 0.22), peau.darkened(0.25), maxf(1.0, t * 0.025))
	var sourire := rng.randf_range(-0.02, 0.035) * t
	draw_polyline(PackedVector2Array([c + Vector2(-t * 0.09, haut * 0.48), c + Vector2(0, haut * 0.48 + sourire),
		c + Vector2(t * 0.09, haut * 0.48)]), peau.darkened(0.45), maxf(1.0, t * 0.028))
	if rng.randf() < 0.3:
		_ellipse(c + Vector2(0, haut * 0.72), Vector2(large * 0.6, haut * 0.22), cheveux.darkened(0.1))
	if rng.randf() < 0.2:
		var x := c.x + (1.0 if rng.randf() < 0.5 else -1.0) * large * 0.55
		draw_line(Vector2(x, c.y - haut * 0.35), Vector2(x + t * 0.04, c.y + haut * 0.35), peau.darkened(0.35), maxf(1.0, t * 0.02))
	draw_rect(Rect2(c - Vector2.ONE * t / 2.0, Vector2.ONE * t), Color(0.35, 0.75, 0.95, 0.6), false, 1.0)
