## Formules du combat. Fonctions pures, testées sans fenêtre.
extends RefCounted

const CHANCE_MIN := 5
const CHANCE_MAX := 95
const AGONIE_TOURS := 5


static func chance_toucher(precision: float, coef_arme: float, coef_mode: float, modificateurs_: float) -> int:
	return clampi(roundi(precision * coef_arme * coef_mode + modificateurs_), CHANCE_MIN, CHANCE_MAX)


## Situation -> {libellé: points}.
static func modificateurs(s: Dictionary) -> Dictionary:
	var m := {}
	if s.get("accroupi", false):
		m["Tireur accroupi"] = 10
	if s.get("hauteur", false):
		m["Tireur en hauteur"] = 10
	var couvert: int = s.get("couvert", 0)
	if couvert == 1:
		m["Cible à demi couverte"] = -20
	elif couvert >= 2:
		m["Cible très couverte"] = -40
	if s.get("obscurite", false):
		m["Nuit sans éclairage"] = -15
	if s.get("blesse", false):
		m["Tireur blessé"] = -10
	var exces: int = s.get("cases_au_dela", 0)
	if exces > 0:
		m["Au-delà de la portée"] = -3 * exces
	if s.get("immobile", false):
		m["Cible immobile"] = 20
	return m


static func somme(m: Dictionary) -> int:
	var total := 0
	for valeur: int in m.values():
		total += valeur
	return total


## Dégâts = arme × hasard (0,75 à 1,25) − armure de la face touchée.
static func degats(base: float, hasard: float, armure: float) -> int:
	return maxi(0, roundi(base * hasard - armure))


static func cout_pa(pa_max: int, fraction: float) -> int:
	return int(ceil(pa_max * fraction))


static func valeur_reaction(reflexes: float, pa: float, pa_max: float) -> float:
	return reflexes * pa / maxf(1.0, pa_max)


## Face de la cible exposée : « avant », « cotes » ou « arriere ».
static func face(direction: Vector2, vers_tireur: Vector2) -> String:
	if vers_tireur.is_zero_approx():
		return "avant"
	var angle := rad_to_deg(absf(direction.angle_to(vers_tireur)))
	if angle <= 46.0:
		return "avant"
	if angle >= 134.0:
		return "arriere"
	return "cotes"


static func chance_panique(moral: float, sang_froid: float) -> int:
	if moral >= 50.0:
		return 0
	return clampi(int((50.0 - moral) + (60.0 - sang_froid) * 0.5), 5, 75)
