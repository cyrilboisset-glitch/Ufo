## Tests sans fenêtre : godot --headless --path . -s tests/test_phase0.gd
extends SceneTree

const Qualite := preload("res://scripts/qualite.gd")
const Mesures := preload("res://scripts/mesures.gd")
const InterfaceTactile := preload("res://scripts/interface_tactile.gd")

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

	_verifier(Array(Qualite.compatibles(niveaux, "gl_compatibility", true)) == ["mobile_beau", "mobile_equilibre", "mobile_leger"], "niveaux mobiles")
	var lignes: float = niveaux["mobile_equilibre"]["petit_cote_3d"]
	_verifier(lignes < 1170.0 and is_equal_approx(Qualite.echelle_3d(niveaux["mobile_equilibre"], Vector2i(2532, 1170)), lignes / 1170.0), "3D réduite sur grand écran")
	_verifier(Qualite.echelle_3d(niveaux["mobile_beau"], Vector2i(800, 480)) == 1.0, "3D jamais agrandie")
	_verifier(Qualite.echelle_3d(niveaux["ultra"], Vector2i(3840, 2160)) == 1.0, "PC en pleine résolution")
	_verifier(InterfaceTactile.facteur_interface(Vector2i(1170, 2532), 3.0) == 3.0, "boutons sur téléphone")
	_verifier(InterfaceTactile.facteur_interface(Vector2i(720, 1280), 3.0) == 2.0, "petit écran : au moins 360 points")
	var texte := Mesures.rapport_mobile({"modele": "x", "carte": "y", "ecran": "z", "rendu": "w"},
		[{"nom": "Beau", "ips_moyenne": 25.0, "ips_1pc_bas": 20.0, "objectif_ips": 30}])
	_verifier("NON atteint" in texte, "rapport mobile")

	print("%d échec(s)" % _echecs)
	quit(1 if _echecs else 0)


func _verifier(condition: bool, nom: String) -> void:
	print(("ok   " if condition else "ÉCHEC ") + nom)
	if not condition:
		_echecs += 1
