## Petit cadre commun aux tests : godot --headless --path . -s tests/test_xxx.gd
extends SceneTree

var _echecs := 0
var _verifs := 0


func verifier(condition: bool, nom: String) -> void:
	_verifs += 1
	if not condition:
		_echecs += 1
		print("ÉCHEC " + nom)


func egal(obtenu: Variant, attendu: Variant, nom: String) -> void:
	verifier(obtenu == attendu, "%s : attendu %s, obtenu %s" % [nom, attendu, obtenu])


func terminer() -> void:
	print("%d vérification(s), %d échec(s)" % [_verifs, _echecs])
	quit(1 if _echecs else 0)
