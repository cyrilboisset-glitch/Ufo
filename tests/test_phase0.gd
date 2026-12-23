## Tests sans fenêtre : godot --headless --path . -s tests/test_phase0.gd
extends SceneTree

const Qualite := preload("res://scripts/qualite.gd")
const Mesures := preload("res://scripts/mesures.gd")

var _echecs := 0


func _init() -> void:
	var niveaux := Qualite.charger()
	_verifier(Array(Qualite.compatibles(niveaux, "forward_plus")) == ["ultra", "eleve", "moyen"], "niveaux Forward+")
	_verifier(Array(Qualite.compatibles(niveaux, "gl_compatibility")) == ["bas"], "niveau Compatibilité")
	_verifier(not niveaux["eleve"]["sdfgi"] and niveaux["ultra"]["sdfgi"], "SDFGI réservé à Ultra")
	_verifier(not niveaux["moyen"]["ssr"] and not niveaux["moyen"]["volumetrique"], "Moyen sans SSR ni volumétrique")

	var durees := PackedFloat64Array()
	for i in 99:
		durees.append(0.01)
	durees.append(0.1)
	var r := Mesures.resumer(durees)
	_verifier(is_equal_approx(r["ips_moyenne"], 91.7), "moyenne")
	_verifier(is_equal_approx(r["ips_1pc_bas"], 10.0), "1 % bas")
	_verifier(Mesures.resumer(PackedFloat64Array())["images"] == 0, "aucune image")

	print("%d échec(s)" % _echecs)
	quit(1 if _echecs else 0)


func _verifier(condition: bool, nom: String) -> void:
	print(("ok   " if condition else "ÉCHEC ") + nom)
	if not condition:
		_echecs += 1
