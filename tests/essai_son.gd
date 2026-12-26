## Fait boucler les sons du jeu, pour les passer au détecteur de mémoire :
##   valgrind godot --headless --path . -s tests/essai_son.gd
extends SceneTree

const Audio := preload("res://jeu/audio.gd")


func _init() -> void:
	_jouer.call_deferred()


func _jouer() -> void:
	var audio := Audio.new()
	root.add_child(audio)
	audio.ambiance("vent")
	audio.humeur("calme")
	var lecteurs: Array = audio.get_children()
	for l: AudioStreamPlayer in lecteurs:
		l.pitch_scale = 4.0 # les boucles reviennent quatre fois plus vite
	var debut := Time.get_ticks_msec()
	while Time.get_ticks_msec() - debut < 12000:
		await process_frame
	print("essai terminé")
	quit()
