## Téléphones : la netteté baisse quand l'appareil peine, puis remonte, sans jamais osciller.
extends "res://tests/base.gd"

const Cadence := preload("res://jeu/cadence.gd")

var _etapes: Array[int] = []


func _initialize() -> void:
	await process_frame # la fenêtre doit être en place
	var niveau := {"objectif_ips": 30}
	var c := Cadence.new()
	c.alleger.connect(func(e: int) -> void: _etapes.append(e))
	root.scaling_3d_scale = 0.9
	c.regler(niveau, root)
	# Les premières mesures (chargement) ne comptent pas.
	for i in 3:
		c.mesurer(4.0)
	verifier(is_equal_approx(root.scaling_3d_scale, 0.9), "le chargement ne change rien")
	# Appareil à l'aise : rien ne bouge.
	for i in 20:
		c.mesurer(59.0)
	verifier(is_equal_approx(root.scaling_3d_scale, 0.9), "un appareil à l'aise garde toute la netteté")
	# Appareil trop lent quoi qu'on fasse : plancher, puis effets coupés un par un.
	for i in 40:
		c.mesurer(12.0)
	verifier(root.scaling_3d_scale >= 0.9 * Cadence.PLANCHER - 0.001, "la netteté ne passe pas sous le plancher")
	verifier(_etapes == [1, 2, 3], "les effets sont coupés dans l'ordre, une seule fois (%s)" % [_etapes])
	# Appareil limité par le nombre de points : l'image se stabilise.
	root.scaling_3d_scale = 0.9
	c.regler(niveau, root)
	var changements := 0
	for i in 120:
		var avant := root.scaling_3d_scale
		c.mesurer(minf(60.0, 24.0 * pow(0.9 / avant, 2.0)))
		if i > 60 and not is_equal_approx(avant, root.scaling_3d_scale):
			changements += 1
	var ips := 24.0 * pow(0.9 / root.scaling_3d_scale, 2.0)
	verifier(ips >= 27.0, "la cadence visée est tenue (%.0f)" % ips)
	verifier(changements == 0, "la netteté ne change plus une fois trouvée (%d)" % changements)
	c.free()
	terminer()
