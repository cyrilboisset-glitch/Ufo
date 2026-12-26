## Réglages du joueur, gardés dans user://options.cfg.
extends RefCounted

const CHEMIN := "user://options.cfg"
const VOLUMES := ["Musique", "Effets", "Voix", "Ambiance"]
const TAILLES := [0.85, 1.0, 1.2, 1.4]
## Actions dont la touche se règle : identifiant -> [libellé, touche par défaut].
const TOUCHES := {
	"haut": ["Caméra vers le haut", KEY_W], "bas": ["Caméra vers le bas", KEY_S],
	"gauche": ["Caméra à gauche", KEY_A], "droite": ["Caméra à droite", KEY_D],
	"tourner_g": ["Tourner à gauche", KEY_Q], "tourner_d": ["Tourner à droite", KEY_E],
	"soldat_suivant": ["Soldat suivant", KEY_TAB], "confirmer": ["Confirmer", KEY_ENTER],
	"accroupir": ["S'accroupir", KEY_C], "recharger": ["Recharger", KEY_R],
	"niveau_haut": ["Étage au-dessus", KEY_PAGEUP], "niveau_bas": ["Étage en dessous", KEY_PAGEDOWN],
	"fin_tour": ["Fin du tour", KEY_F], "pause": ["Pause / reprise du temps", KEY_SPACE],
}

static var qualite := ""
static var volumes := {"Musique": 0.6, "Effets": 0.8, "Voix": 0.8, "Ambiance": 0.6}
static var taille_texte := 1.0
static var cinematiques := true
static var aide := true
static var touches := {}


static func charger() -> void:
	var f := ConfigFile.new()
	for cle: String in TOUCHES:
		touches[cle] = TOUCHES[cle][1]
	if f.load(CHEMIN) != OK:
		return
	qualite = f.get_value("image", "qualite", "")
	if OS.has_feature("mobile") and f.get_value("image", "version", "") != ProjectSettings.get_setting("application/config/version", "?"):
		qualite = ""
	for cle: String in VOLUMES:
		volumes[cle] = f.get_value("son", cle, volumes[cle])
	taille_texte = f.get_value("interface", "taille_texte", 1.0)
	cinematiques = f.get_value("image", "cinematiques", true)
	aide = f.get_value("interface", "aide", true)
	for cle: String in TOUCHES:
		touches[cle] = int(f.get_value("touches", cle, touches[cle]))


static func enregistrer() -> void:
	var f := ConfigFile.new()
	f.set_value("image", "qualite", qualite)
	f.set_value("image", "version", ProjectSettings.get_setting("application/config/version", "?"))
	for cle: String in VOLUMES:
		f.set_value("son", cle, volumes[cle])
	f.set_value("interface", "taille_texte", taille_texte)
	f.set_value("image", "cinematiques", cinematiques)
	f.set_value("interface", "aide", aide)
	for cle: String in touches:
		f.set_value("touches", cle, touches[cle])
	f.save(CHEMIN)


static func touche(event: InputEvent, action: String) -> bool:
	return event is InputEventKey and event.pressed and not event.echo \
		and event.physical_keycode == touches.get(action, 0)


static func nom_touche(action: String) -> String:
	var code: int = touches.get(action, 0)
	# Ni le web ni les téléphones ne connaissent la disposition du clavier.
	if OS.has_feature("web") or OS.has_feature("mobile"):
		return OS.get_keycode_string(code)
	var affichee := DisplayServer.keyboard_get_keycode_from_physical(code)
	return OS.get_keycode_string(affichee if affichee != 0 else code)
