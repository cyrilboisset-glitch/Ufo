## Tout le son du jeu, fabriqué par code : aucun fichier, donc aucune licence tierce.
extends Node

const Options := preload("res://jeu/options.gd")

const HZ := 22050
const HZ_LENT := 11025

var _cache := {}
var _musiques: Array[AudioStreamPlayer] = []
var _active := 0
var _humeur := ""
var _ambiance := AudioStreamPlayer.new()
var _ambiance_nom := ""
var _hasard := RandomNumberGenerator.new()


func _ready() -> void:
	_hasard.seed = 7
	for bus: String in Options.VOLUMES:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	appliquer_volumes()
	for i in 2:
		var m := AudioStreamPlayer.new()
		m.bus = "Musique"
		m.volume_db = -60
		add_child(m)
		_musiques.append(m)
	_ambiance.bus = "Ambiance"
	add_child(_ambiance)


func appliquer_volumes() -> void:
	for bus: String in Options.VOLUMES:
		var i := AudioServer.get_bus_index(bus)
		if i >= 0:
			var v: float = Options.volumes[bus]
			AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.001)))
			AudioServer.set_bus_mute(i, v <= 0.01)


## Son d'interface ou sans position.
func jouer(nom: String, bus: String = "Effets", volume: float = 0.0) -> void:
	var lecteur := AudioStreamPlayer.new()
	lecteur.stream = son(nom)
	lecteur.bus = bus
	lecteur.volume_db = volume
	lecteur.pitch_scale = _hasard.randf_range(0.95, 1.05)
	lecteur.finished.connect(lecteur.queue_free)
	add_child(lecteur)
	lecteur.play()


## Son placé dans le décor : on l'entend venir d'un côté.
func jouer_en(parent: Node, position_: Vector3, nom: String, volume: float = 0.0) -> void:
	var lecteur := AudioStreamPlayer3D.new()
	lecteur.stream = son(nom)
	lecteur.bus = "Effets"
	lecteur.volume_db = volume
	lecteur.unit_size = 14.0
	lecteur.max_distance = 90.0
	lecteur.pitch_scale = _hasard.randf_range(0.92, 1.08)
	lecteur.finished.connect(lecteur.queue_free)
	parent.add_child(lecteur)
	lecteur.position = position_
	lecteur.play()


## Musique adaptative : "calme", "tension", "combat" ou "" (silence).
func humeur(nom: String) -> void:
	if nom == _humeur:
		return
	_humeur = nom
	var ancien := _musiques[_active]
	_active = 1 - _active
	var nouveau := _musiques[_active]
	var fondu := create_tween().set_parallel()
	fondu.tween_property(ancien, "volume_db", -60.0, 1.5)
	if nom != "":
		nouveau.stream = son("musique_" + nom)
		nouveau.volume_db = -40
		nouveau.play()
		fondu.tween_property(nouveau, "volume_db", -8.0, 1.5)


func ambiance(nom: String) -> void:
	if nom == _ambiance_nom:
		return
	_ambiance_nom = nom
	_ambiance.stop()
	if nom != "":
		_ambiance.stream = son("ambiance_" + nom)
		_ambiance.volume_db = -10
		_ambiance.play()


func son(nom: String) -> AudioStreamWAV:
	if not _cache.has(nom):
		_cache[nom] = _fabriquer(nom)
	return _cache[nom]


# --- Synthèse -----------------------------------------------------------------

func _wav(echantillons: PackedFloat32Array, hz: int, boucle: bool = false) -> AudioStreamWAV:
	var octets := PackedByteArray()
	octets.resize(echantillons.size() * 2)
	for i in echantillons.size():
		octets.encode_s16(i * 2, int(clampf(echantillons[i], -1.0, 1.0) * 32000.0))
	var flux := AudioStreamWAV.new()
	flux.format = AudioStreamWAV.FORMAT_16_BITS
	flux.mix_rate = hz
	flux.data = octets
	if boucle:
		flux.loop_mode = AudioStreamWAV.LOOP_FORWARD
		# Dernier échantillon compris : un de plus, et le moteur lit hors du son (le téléphone plante).
		flux.loop_end = echantillons.size() - 1
	return flux


func _tampon(duree: float, hz: int = HZ) -> PackedFloat32Array:
	var t := PackedFloat32Array()
	t.resize(int(duree * hz))
	t.fill(0.0)
	return t


## Souffle filtré, avec attaque et décroissance exponentielle.
func _souffle(t: PackedFloat32Array, debut: float, duree: float, volume: float, grave: float,
		chute: float, hz: int = HZ) -> void:
	var i0 := int(debut * hz)
	var n := mini(int(duree * hz), t.size() - i0)
	var y := 0.0
	var a := clampf(grave, 0.01, 1.0)
	for i in n:
		var x := _hasard.randf_range(-1.0, 1.0)
		y += a * (x - y)
		var env := exp(-chute * i / hz) * minf(1.0, i / (0.004 * hz))
		t[i0 + i] += y * volume * env


## Note dont la hauteur glisse de f0 à f1. forme : 0 sinus, 1 carré doux, 2 dent de scie.
func _note(t: PackedFloat32Array, debut: float, duree: float, f0: float, f1: float, volume: float,
		chute: float, forme: int = 0, hz: int = HZ, attaque: float = 0.004) -> void:
	var i0 := int(debut * hz)
	var n := mini(int(duree * hz), t.size() - i0)
	var phase := 0.0
	for i in n:
		var u := float(i) / maxf(1, n)
		phase += lerpf(f0, f1, u) / hz
		var v := 0.0
		if forme == 0:
			v = sin(phase * TAU)
		elif forme == 1:
			v = clampf(sin(phase * TAU) * 3.0, -1.0, 1.0)
		else:
			v = fposmod(phase, 1.0) * 2.0 - 1.0
		var env := exp(-chute * i / hz) * minf(1.0, i / (attaque * hz)) * minf(1.0, (n - i) / (0.01 * hz))
		t[i0 + i] += v * volume * env


func _fabriquer(nom: String) -> AudioStreamWAV:
	if nom.begins_with("musique_"):
		return _musique(nom.trim_prefix("musique_"))
	if nom.begins_with("ambiance_"):
		return _fond(nom.trim_prefix("ambiance_"))
	var t: PackedFloat32Array
	match nom:
		"tir":
			t = _tampon(0.35)
			_souffle(t, 0, 0.35, 0.9, 0.55, 18)
			_note(t, 0, 0.2, 160, 60, 0.6, 18)
		"tir_leger":
			t = _tampon(0.22)
			_souffle(t, 0, 0.22, 0.7, 0.8, 28)
			_note(t, 0, 0.1, 260, 120, 0.35, 30)
		"tir_lourd":
			t = _tampon(0.8)
			_souffle(t, 0, 0.8, 0.9, 0.25, 6)
			_note(t, 0, 0.5, 90, 35, 0.8, 7)
		"electro":
			t = _tampon(0.35)
			_note(t, 0, 0.3, 2200, 240, 0.45, 9, 1)
			_souffle(t, 0, 0.2, 0.35, 0.95, 16)
		"resonance":
			t = _tampon(0.7)
			for f: float in [220.0, 227.0, 441.0, 663.0]:
				_note(t, 0, 0.7, f, f * 0.93, 0.22, 4)
		"alien_tir":
			t = _tampon(0.4)
			_note(t, 0, 0.35, 900, 180, 0.4, 7, 2)
			_note(t, 0, 0.35, 1340, 260, 0.25, 9)
		"griffe":
			t = _tampon(0.35)
			_souffle(t, 0, 0.14, 0.8, 0.9, 22)
			_souffle(t, 0.16, 0.18, 0.8, 0.7, 20)
		"essaim":
			t = _tampon(0.6)
			for i in 14:
				_note(t, _hasard.randf() * 0.4, 0.2, _hasard.randf_range(170, 420), _hasard.randf_range(170, 420), 0.12, 8, 2)
		"explosion":
			t = _tampon(1.4)
			_souffle(t, 0, 1.4, 1.0, 0.12, 3.2)
			_souffle(t, 0, 0.2, 0.7, 0.8, 16)
			_note(t, 0, 1.0, 70, 28, 0.9, 3.5)
		"pas_herbe":
			t = _tampon(0.12)
			_souffle(t, 0, 0.12, 0.35, 0.3, 35)
		"pas_dur":
			t = _tampon(0.1)
			_souffle(t, 0, 0.1, 0.35, 0.6, 55)
			_note(t, 0, 0.06, 140, 90, 0.25, 50)
		"pas_neige":
			t = _tampon(0.18)
			_souffle(t, 0, 0.18, 0.3, 0.85, 18)
		"pas_sable":
			t = _tampon(0.15)
			_souffle(t, 0, 0.15, 0.25, 0.2, 22)
		"pas_metal":
			t = _tampon(0.2)
			_souffle(t, 0, 0.05, 0.25, 0.7, 60)
			_note(t, 0, 0.2, 620, 600, 0.12, 22)
			_note(t, 0, 0.2, 987, 970, 0.08, 26)
		"porte":
			t = _tampon(0.4)
			_note(t, 0, 0.3, 120, 190, 0.25, 4, 2)
			_souffle(t, 0.28, 0.12, 0.6, 0.2, 30)
		"recharge":
			t = _tampon(0.45)
			_souffle(t, 0, 0.04, 0.6, 0.8, 90)
			_souffle(t, 0.22, 0.05, 0.8, 0.5, 70)
			_note(t, 0.22, 0.1, 900, 700, 0.15, 40)
		"soin":
			t = _tampon(0.6)
			_note(t, 0.0, 0.35, 660, 660, 0.22, 6)
			_note(t, 0.12, 0.45, 990, 990, 0.2, 5)
		"clic":
			t = _tampon(0.05)
			_note(t, 0, 0.05, 1500, 1200, 0.25, 80)
		"confirmer":
			t = _tampon(0.16)
			_note(t, 0, 0.07, 700, 700, 0.25, 20)
			_note(t, 0.07, 0.09, 1050, 1050, 0.25, 20)
		"refus":
			t = _tampon(0.2)
			_note(t, 0, 0.18, 180, 150, 0.3, 8, 1)
		"alarme":
			t = _tampon(1.0)
			for i in 4:
				_note(t, i * 0.24, 0.2, 880 if i % 2 == 0 else 660, 880 if i % 2 == 0 else 660, 0.3, 1.5, 1)
		"radar":
			t = _tampon(0.7)
			_note(t, 0, 0.7, 1250, 1250, 0.3, 7)
		"mort_alien":
			t = _tampon(0.9)
			for i in 6:
				_note(t, i * 0.09, 0.3, 700 - i * 90, 400 - i * 55, 0.22, 7)
			_souffle(t, 0.1, 0.8, 0.25, 0.4, 4)
		"cri":
			t = _tampon(0.3)
			_note(t, 0, 0.28, 320, 210, 0.3, 7, 2)
			_note(t, 0, 0.28, 640, 430, 0.12, 9)
		"bruit_alien":
			t = _tampon(0.8)
			for i in 9:
				var d := i * 0.07 + _hasard.randf() * 0.03
				_note(t, d, 0.05, _hasard.randf_range(300, 900), 200, 0.3, 40, 1)
			_note(t, 0.2, 0.6, 130, 90, 0.2, 3, 2)
		"capture":
			t = _tampon(0.5)
			for i in 8:
				_note(t, i * 0.05, 0.05, 1600 - i * 110, 900, 0.25, 30, 1)
		"victoire":
			t = _tampon(1.6)
			var notes := [392.0, 494.0, 587.0, 784.0]
			for i in 4:
				_note(t, i * 0.18, 0.9, notes[i], notes[i], 0.2, 2.5)
		"defaite":
			t = _tampon(1.8)
			var notes := [330.0, 262.0, 220.0, 165.0]
			for i in 4:
				_note(t, i * 0.28, 1.0, notes[i], notes[i] * 0.98, 0.22, 2.2)
		_:
			t = _tampon(0.05)
	return _wav(t, HZ)


func _fond(nom: String) -> AudioStreamWAV:
	var duree := 6.0
	var t := _tampon(duree, HZ_LENT)
	var n := t.size()
	var y := 0.0
	match nom:
		"vent", "pluie":
			var a := 0.05 if nom == "vent" else 0.55
			for i in n:
				y += a * (_hasard.randf_range(-1.0, 1.0) - y)
				# La modulation boucle exactement sur la durée.
				var lfo := 0.65 + 0.35 * sin(TAU * i / n * 2.0) * sin(TAU * i / n * 3.0)
				t[i] = y * lfo * (0.9 if nom == "vent" else 0.28)
			if nom == "pluie":
				for i in 260:
					_note(t, _hasard.randf() * (duree - 0.1), 0.02, _hasard.randf_range(1500, 3500), 900, 0.07, 120, 0, HZ_LENT)
		"sirene":
			for i in n:
				y += 0.03 * (_hasard.randf_range(-1.0, 1.0) - y)
				t[i] = y * 0.5
			_note(t, 0.2, 2.8, 420, 640, 0.045, 0.2, 0, HZ_LENT, 0.5)
			_note(t, 3.0, 2.8, 640, 420, 0.045, 0.2, 0, HZ_LENT, 0.5)
		"industrie":
			for i in n:
				y += 0.02 * (_hasard.randf_range(-1.0, 1.0) - y)
				t[i] = y * 0.6 + sin(TAU * 55.0 * i / HZ_LENT) * 0.05 + sin(TAU * 110.0 * i / HZ_LENT) * 0.025
			for d: float in [1.3, 4.1]:
				_note(t, d, 0.8, 510, 500, 0.07, 6, 0, HZ_LENT)
				_souffle(t, d, 0.3, 0.12, 0.4, 14, HZ_LENT)
		"organique":
			for i in n:
				var battement := pow(maxf(0.0, sin(TAU * i / n * 5.0)), 6.0)
				y += 0.04 * (_hasard.randf_range(-1.0, 1.0) - y)
				t[i] = sin(TAU * 41.0 * i / HZ_LENT) * (0.05 + 0.2 * battement) + y * 0.3
			for i in 7:
				_note(t, _hasard.randf() * (duree - 0.4), 0.3, _hasard.randf_range(90, 160), _hasard.randf_range(200, 320), 0.08, 8, 0, HZ_LENT, 0.05)
	return _wav(t, HZ_LENT, true)


func _musique(nom: String) -> AudioStreamWAV:
	var temps := {"calme": 2.0, "tension": 0.75, "combat": 0.4286}[nom] as float
	var mesures := {"calme": 8, "tension": 16, "combat": 32}[nom] as int
	var t := _tampon(temps * mesures, HZ_LENT)
	match nom:
		"calme":
			# La mineur, Fa, Do, Sol : nappes lentes et quelques notes claires.
			var accords := [[220.0, 261.6, 329.6], [174.6, 220.0, 261.6], [196.0, 261.6, 329.6], [196.0, 246.9, 293.7]]
			for m in 4:
				for f: float in accords[m]:
					_note(t, m * temps * 2, temps * 2.0, f / 2.0, f / 2.0, 0.09, 0.15, 0, HZ_LENT, 0.9)
					_note(t, m * temps * 2, temps * 2.0, f, f * 1.003, 0.035, 0.3, 0, HZ_LENT, 1.2)
				_note(t, m * temps * 2 + 1.0, 1.6, accords[m][2] * 2, accords[m][2] * 2, 0.05, 2.0, 0, HZ_LENT, 0.01)
				_note(t, m * temps * 2 + 2.5, 1.4, accords[m][1] * 2, accords[m][1] * 2, 0.04, 2.0, 0, HZ_LENT, 0.01)
		"tension":
			_note(t, 0, temps * mesures, 55.0, 55.0, 0.14, 0.0, 0, HZ_LENT, 1.0)
			_note(t, 0, temps * mesures, 58.3, 58.3, 0.08, 0.0, 0, HZ_LENT, 2.0)
			for i in mesures:
				_note(t, i * temps, 0.2, 90, 40, 0.22, 16, 0, HZ_LENT)
				if i % 4 == 2:
					_note(t, i * temps, 1.2, 466.2, 440.0, 0.03, 2.0, 0, HZ_LENT, 0.3)
		"combat":
			var basse := [55.0, 55.0, 65.4, 55.0, 73.4, 55.0, 65.4, 49.0]
			for i in mesures:
				_note(t, i * temps, 0.3, basse[i % 8] * 2, basse[i % 8] * 2, 0.14, 8, 2, HZ_LENT)
				_note(t, i * temps + temps / 2, 0.2, basse[i % 8] * 2, basse[i % 8] * 2, 0.08, 12, 2, HZ_LENT)
				_note(t, i * temps, 0.18, 110, 38, 0.4, 18, 0, HZ_LENT)
				if i % 2 == 1:
					_souffle(t, i * temps, 0.18, 0.24, 0.7, 22, HZ_LENT)
				_souffle(t, i * temps + temps / 2, 0.05, 0.1, 1.0, 60, HZ_LENT)
				if i % 8 == 0:
					for f: float in [220.0, 261.6, 311.1]:
						_note(t, i * temps, temps * 4, f, f, 0.035, 0.6, 2, HZ_LENT, 0.05)
	return _wav(t, HZ_LENT, true)
