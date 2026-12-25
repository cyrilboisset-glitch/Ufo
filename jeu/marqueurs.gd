## Repères dessinés par-dessus le champ de bataille : noms, santé, états,
## zones et indications de déplacement ou de tir. Taille constante à l'écran.
extends Control

const NOM := Color(0.84, 0.93, 1.0)
const AMBRE := Color(1.0, 0.72, 0.3)
const ALIEN := Color(1.0, 0.5, 0.42)
const CIVIL := Color(1.0, 0.88, 0.5)
const ROUGE := Color(1.0, 0.36, 0.3)
const OMBRE := Color(0.0, 0.0, 0.02, 0.85)

var vue: Node3D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	queue_redraw()


func _texte(police: Font, centre: Vector2, texte: String, taille: int, couleur: Color) -> void:
	var base := centre - Vector2(150, 0)
	draw_string_outline(police, base, texte, HORIZONTAL_ALIGNMENT_CENTER, 300, taille, 5, OMBRE)
	draw_string(police, base, texte, HORIZONTAL_ALIGNMENT_CENTER, 300, taille, couleur)


func _pastille(police: Font, centre: Vector2, texte: String, taille: int, couleur: Color) -> void:
	var t := police.get_string_size(texte, HORIZONTAL_ALIGNMENT_LEFT, -1, taille)
	var cadre := Rect2(centre - Vector2(t.x / 2.0 + 8, t.y / 2.0 + 2), t + Vector2(16, 4))
	draw_rect(cadre, Color(0.012, 0.03, 0.05, 0.72))
	draw_rect(Rect2(cadre.position + Vector2(0, cadre.size.y - 2), Vector2(cadre.size.x, 2)), Color(couleur, 0.8))
	draw_string(police, cadre.position + Vector2(8, 1 + police.get_ascent(taille)), texte, HORIZONTAL_ALIGNMENT_LEFT,
		-1, taille, couleur)


func _draw() -> void:
	if vue == null or not vue.camera.is_inside_tree():
		return
	var police := get_theme_default_font()
	var camera: Camera3D = vue.camera
	var visible_ := get_viewport_rect().grow(200.0)
	for r: Dictionary in vue.reperes:
		if r["z"] <= vue.niveau and not camera.is_position_behind(r["p"]):
			_pastille(police, camera.unproject_position(r["p"]), r["texte"], 12, r["couleur"])
	for id: int in vue._etiquettes:
		var info: Dictionary = vue._etiquettes[id]
		var perso: Node3D = vue._persos[id]
		if not info["visible"] or not perso.visible:
			continue
		var haut: Vector3 = perso.global_position + Vector3(0, perso.hauteur_tete + 0.22, 0)
		if camera.is_position_behind(haut):
			continue
		# Près du plan de la caméra, un point peut partir à des kilomètres de l'écran.
		var ecran := camera.unproject_position(haut).round()
		if visible_.has_point(ecran):
			_unite(police, ecran, info)
	for n: Array in vue.notes.values():
		if not n.is_empty() and not camera.is_position_behind(n[0]):
			_pastille(police, camera.unproject_position(n[0]), n[1], 17, n[2])


func _unite(police: Font, p: Vector2, info: Dictionary) -> void:
	var camp: int = info["camp"]
	var ratio: float = info["ratio"]
	var teinte: Color = [NOM, ALIEN, CIVIL][camp]
	if info["choisi"]:
		teinte = AMBRE
		draw_colored_polygon([p + Vector2(-7, -31), p + Vector2(7, -31), p + Vector2(0, -23)], AMBRE)
	if info["choisi"] or info.get("survol", false):
		_texte(police, p + Vector2(0, -9), info["nom"], 15, teinte)
	if camp != 2 or ratio < 1.0:
		var plein := ceili(clampf(ratio, 0.0, 1.0) * 5.0)
		var couleur := ALIEN if camp == 1 else (Color(0.52, 0.94, 0.68) if ratio > 0.6 else
			(AMBRE if ratio > 0.3 else ROUGE))
		draw_rect(Rect2(p + Vector2(-20, -4), Vector2(40, 5)), Color(0, 0, 0.02, 0.6))
		for i in 5:
			draw_rect(Rect2(p + Vector2(-19 + i * 7.7, -3), Vector2(7, 3)),
				couleur if i < plein else Color(1, 1, 1, 0.12))
	if info["statut"] != "":
		_texte(police, p + Vector2(0, 16), info["statut"], 13, ROUGE)
