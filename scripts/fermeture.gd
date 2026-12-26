## Ferme le jeu proprement.
## Godot 4.8 se bloque en quittant tant que des matières sont encore en préparation en tâche de
## fond (juste après un chargement). On retire donc la scène, on laisse ces tâches finir, puis on quitte.
extends RefCounted

const Compression := preload("res://jeu/compression.gd")
const Garde := preload("res://scripts/garde.gd")

const ATTENTE_MAX := 20000 # ms


static func fermer(arbre: SceneTree, code: int = 0) -> void:
	if arbre.has_meta("fermeture"):
		return
	arbre.set_meta("fermeture", true)
	Garde.pause() # fermeture voulue : pas un plantage
	arbre.paused = false
	for n in arbre.root.get_children():
		n.queue_free()
	await arbre.process_frame
	await arbre.process_frame
	# Une tâche de faible priorité passe après toutes celles déjà en attente.
	var tache := WorkerThreadPool.add_task(func() -> void: pass, false)
	var debut := Time.get_ticks_msec()
	while not WorkerThreadPool.is_task_completed(tache) and Time.get_ticks_msec() - debut < ATTENTE_MAX:
		await arbre.process_frame
	Compression.fermer()
	arbre.quit(code)
