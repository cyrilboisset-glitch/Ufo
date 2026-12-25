## Téléphones et tablettes : règle la netteté de la 3D pour tenir la cadence visée.
##
## On part de la meilleure image du niveau choisi. Si l'appareil peine, la 3D est calculée avec
## moins de points, puis quelques effets sont coupés ; s'il a de la marge, elle remonte.
extends Node

const FENETRE := 1.2 # secondes de mesure
const PLANCHER := 0.62 # part de la netteté du niveau sous laquelle on préfère couper des effets

signal alleger(etape: int) # 1 : contours et halo, 2 : effets de combat, 3 : ombres des lampes

static var etat := "" # affiché dans les réglages

var _vue: Viewport
var _cible := 30.0
var _maxi := 1.0
var _plafond := 1.0 # dernière netteté qui s'est révélée trop lourde
var _images := 0
var _debut := 0
var _attente := 3 # fenêtres ignorées : chargement et préparation des matières
var _calme := 0
var _etape := 0


func regler(niveau: Dictionary, vue: Viewport) -> void:
	_vue = vue
	_cible = float(niveau["objectif_ips"])
	_maxi = vue.scaling_3d_scale
	_plafond = 9.0
	_attente = 3
	_calme = 0
	_etape = 0
	_debut = Time.get_ticks_usec()
	_images = 0


func _process(_delta: float) -> void:
	if _vue == null:
		return
	_images += 1
	var duree := (Time.get_ticks_usec() - _debut) / 1e6
	if duree < FENETRE:
		return
	mesurer(_images / duree)
	_images = 0
	_debut = Time.get_ticks_usec()


## Décide d'après une cadence mesurée (séparé pour les tests).
func mesurer(ips: float) -> void:
	etat = "%d images/s · 3D en %d lignes" % [roundi(ips), roundi(_vue.scaling_3d_scale * minf(_vue.get_visible_rect().size.x, _vue.get_visible_rect().size.y) * _vue.get_window().content_scale_factor)]
	if _attente > 0:
		_attente -= 1
		return
	var echelle := _vue.scaling_3d_scale
	if ips < _cible * 0.9:
		_calme = 0
		if echelle > _maxi * PLANCHER + 0.01:
			_plafond = echelle
			_vue.scaling_3d_scale = maxf(_maxi * PLANCHER, echelle * clampf(sqrt(ips / _cible), 0.78, 0.94))
		elif _etape < 3:
			_etape += 1
			alleger.emit(_etape)
		_attente = 1
	elif ips > minf(_cible * 1.3, 57.0) and echelle < _maxi:
		_calme += 1
		if _calme >= 4:
			_calme = 0
			var mieux := minf(_maxi, echelle * 1.08)
			if mieux < _plafond * 0.98:
				_vue.scaling_3d_scale = mieux
				_attente = 1
	else:
		_calme = 0
