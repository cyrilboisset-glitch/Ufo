## Bibliothèque des matières : textures de textures/ et matériaux nommés.
## Les modèles de modeles/ désignent leurs matières par ces noms.
extends RefCounted

const Qualite := preload("res://scripts/qualite.gd")
const Compression := preload("res://jeu/compression.gd")
const PEAU := preload("res://jeu/peau.gdshader")
const TENUE := preload("res://jeu/tenue.gdshader")
const OEIL := preload("res://jeu/oeil.gdshader")
const CHEVEUX := preload("res://jeu/cheveux.gdshader")
const DECOR := preload("res://jeu/decor.gdshader")
const DECOR_PHOTO := preload("res://jeu/decor_photo.gdshader")
const FEUILLAGE := preload("res://jeu/feuillage.gdshader")

## biome : [couleur de ce qui se dépose sur le dessus des objets, force, rugosité]
const DEPOTS := {
	"village": [Color(0.80, 0.85, 0.92), 1.0, 0.85],
	"fosse": [Color(0.70, 0.80, 0.90), 0.55, 0.7],
	"desert": [Color(0.66, 0.53, 0.40), 0.42, 0.95],
	"ville": [Color(0.40, 0.38, 0.36), 0.35, 0.95],
}
## Matières vivantes ou gelées : ni coulures, ni boue.
const PROPRES: Array[String] = ["neige", "glace", "organique", "chair_sombre", "carapace", "os_noir"]

## Couches du sol, dans l'ordre du tableau de textures. Le type de sol t de la
## carte utilise la couche t - 1 ; les suivantes servent de variantes.
const SOLS: Array[String] = ["herbe", "neige", "sable", "asphalte", "plancher", "tole",
	"organique", "glace", "beton", "terre", "roche"]
## Mètres couverts par une répétition de texture, par couche.
const ECHELLES: Array[float] = [3.2, 4.0, 4.5, 3.6, 3.0, 3.0, 4.0, 5.0, 2.3, 3.0, 4.0]

## nom : [texture, teinte, mètres par répétition, rugosité, métal, relief]
const DEFINITIONS := {
	"bois": ["bois", Color(1, 1, 1), 1.6, 1.0, 0.0, 1.0],
	"bois_sombre": ["bois", Color(0.55, 0.48, 0.45), 1.6, 1.0, 0.0, 1.0],
	"rondin": ["bois", Color(0.85, 0.72, 0.62), 1.3, 1.0, 0.0, 1.4],
	"planches": ["plancher", Color(0.95, 0.9, 0.85), 1.6, 1.0, 0.0, 1.0],
	"ecorce": ["ecorce", Color(1, 1, 1), 1.2, 1.0, 0.0, 1.5],
	"roche": ["roche", Color(1, 1, 1), 2.4, 1.0, 0.0, 1.2],
	"roche_rouge": ["roche", Color(1.35, 0.95, 0.68), 2.4, 1.0, 0.0, 1.2],
	"gres": ["gres", Color(1, 1, 1), 2.4, 1.0, 0.0, 1.0],
	"brique": ["brique", Color(1, 1, 1), 2.0, 1.0, 0.0, 1.2],
	"beton": ["beton", Color(1.05, 1.05, 1.08), 2.5, 1.0, 0.0, 1.0],
	"acier": ["metal", Color(0.42, 0.50, 0.60), 2.0, 1.0, 1.0, 1.0],
	"acier_sombre": ["metal", Color(0.22, 0.25, 0.30), 1.6, 0.9, 1.0, 1.0],
	"blindage": ["blindage", Color(0.40, 0.46, 0.56), 2.2, 1.0, 1.0, 1.0],
	"carapace": ["organique", Color(0.16, 0.15, 0.21), 1.8, 0.45, 0.35, 0.9],
	"os_noir": ["organique", Color(0.10, 0.09, 0.12), 1.2, 0.40, 0.2, 0.8],
	"fuselage": ["metal", Color(0.33, 0.37, 0.41), 2.6, 0.95, 0.25, 0.5],
	"fuselage2": ["metal", Color(0.17, 0.19, 0.215), 2.2, 0.95, 0.3, 0.6],
	"tole_sol": ["tole", Color(0.42, 0.44, 0.47), 1.5, 1.0, 0.8, 1.0],
	"coupe": ["metal", Color(0.055, 0.06, 0.07), 1.0, 1.1, 0.2, 0.4],
	"pale": ["metal", Color(0.05, 0.055, 0.06), 1.0, 0.9, 0.4, 0.4],
	"pierre": ["beton", Color(0.95, 0.90, 0.82), 1.6, 1.0, 0.0, 1.4],
	"paille": ["tissu", Color(0.86, 0.66, 0.30), 0.5, 1.0, 0.0, 1.6],
	"carton": ["tissu", Color(0.56, 0.40, 0.25), 1.2, 1.0, 0.0, 0.3],
	"sac": ["tissu", Color(0.035, 0.037, 0.042), 1.0, 0.45, 0.0, 0.3],
	"optique": ["metal", Color(0.80, 0.84, 0.88), 1.0, 0.25, 0.6, 0.1],
	"feu_arriere": ["metal", Color(0.42, 0.02, 0.02), 1.0, 0.3, 0.1, 0.1],
	"peint_orange": ["metal", Color(0.86, 0.30, 0.05), 1.6, 0.85, 0.2, 0.6],
	"sangle": ["tissu", Color(0.20, 0.19, 0.16), 0.6, 1.0, 0.0, 1.0],
	"sangle_orange": ["tissu", Color(0.62, 0.20, 0.05), 0.5, 1.0, 0.0, 1.0],
	"peint_blanc": ["metal", Color(0.92, 0.93, 0.95), 2.0, 0.85, 0.3, 0.6],
	"peint_rouge": ["metal", Color(0.72, 0.13, 0.09), 1.8, 0.7, 0.4, 0.6],
	"peint_bleu": ["metal", Color(0.12, 0.27, 0.55), 1.8, 0.7, 0.4, 0.6],
	"peint_jaune": ["metal", Color(0.95, 0.66, 0.08), 1.6, 0.8, 0.3, 0.6],
	"peint_vert": ["metal", Color(0.27, 0.36, 0.24), 1.6, 0.9, 0.3, 0.8],
	"auto_gris": ["metal", Color(0.36, 0.38, 0.42), 2.0, 0.6, 0.7, 0.25],
	"auto_noir": ["metal", Color(0.07, 0.075, 0.09), 2.0, 0.55, 0.6, 0.25],
	"auto_blanc": ["metal", Color(0.70, 0.71, 0.72), 2.0, 0.6, 0.3, 0.25],
	"auto_bleu": ["metal", Color(0.08, 0.16, 0.32), 2.0, 0.55, 0.6, 0.25],
	"auto_rouge": ["metal", Color(0.36, 0.05, 0.04), 2.0, 0.55, 0.5, 0.25],
	"rouille": ["rouille", Color(1, 1, 1), 1.6, 1.0, 0.6, 1.0],
	"tole": ["tole", Color(1.1, 1.1, 1.1), 2.0, 1.0, 1.0, 1.0],
	"caoutchouc": ["tissu", Color(0.05, 0.05, 0.055), 0.8, 0.9, 0.0, 0.4],
	"tissu": ["tissu", Color(0.45, 0.40, 0.30), 1.0, 1.0, 0.0, 1.0],
	"tissu_rouge": ["tissu", Color(0.48, 0.10, 0.09), 1.0, 1.0, 0.0, 1.0],
	"tissu_clair": ["tissu", Color(0.78, 0.74, 0.66), 1.0, 1.0, 0.0, 0.8],
	"tissu_ocre": ["tissu", Color(0.66, 0.34, 0.14), 1.4, 1.0, 0.0, 1.0],
	"terre_cuite": ["gres", Color(1.05, 0.62, 0.44), 0.9, 0.9, 0.0, 0.5],
	"peint_volet": ["bois", Color(0.20, 0.36, 0.30), 1.0, 0.9, 0.0, 0.8],
	"bardeau": ["bois", Color(0.50, 0.44, 0.40), 0.9, 1.1, 0.0, 1.5],
	"bitume": ["asphalte", Color(0.62, 0.63, 0.68), 2.2, 1.0, 0.0, 0.7],
	"tissu_bleu": ["tissu", Color(0.13, 0.20, 0.36), 1.0, 1.0, 0.0, 1.0],
	"neige": ["neige", Color(1, 1, 1), 2.0, 1.0, 0.0, 0.6],
	"glace": ["glace", Color(1, 1, 1), 3.0, 1.0, 0.0, 1.0],
	"organique": ["organique", Color(1, 1, 1), 2.2, 1.0, 0.0, 1.4],
	"chair_sombre": ["organique", Color(0.45, 0.4, 0.55), 1.4, 0.8, 0.1, 1.6],
	"terre": ["terre", Color(1, 1, 1), 2.0, 1.0, 0.0, 1.0],
}

## nom : [couleur, force de l'émission]
const LUMINEUX := {
	"lampe": [Color(1.0, 0.68, 0.32), 4.5],
	"fenetre_allumee": [Color(1.0, 0.62, 0.26), 1.6],
	"ecran": [Color(0.25, 0.9, 1.0), 2.2],
	"neon": [Color(0.75, 0.88, 1.0), 3.0],
	"neon_rose": [Color(1.0, 0.16, 0.46), 4.2],
	"neon_bleu": [Color(0.16, 0.62, 1.0), 4.0],
	"neon_vert": [Color(0.18, 1.0, 0.46), 3.4],
	"neon_ambre": [Color(1.0, 0.52, 0.12), 4.0],
	"voyant_rouge": [Color(1.0, 0.18, 0.12), 3.5],
	"voyant_vert": [Color(0.15, 1.0, 0.4), 3.0],
	"phare": [Color(1.0, 0.94, 0.82), 6.0],
	"lampe_soute": [Color(1.0, 0.74, 0.42), 2.6],
	"lampe_rouge": [Color(1.0, 0.14, 0.08), 1.6],
	"braise": [Color(1.0, 0.36, 0.10), 1.8],
	"veine": [Color(0.55, 0.18, 0.95), 1.0],
	"coeur": [Color(1.0, 0.2, 0.55), 3.0],
	"cristal": [Color(0.35, 0.8, 1.0), 1.4],
}

## Matières des modèles scannés (surfaces « photo_… ») ; celles-ci sont découpées.
const DECOUPES: Array[String] = ["fougere"]

static var meteo := "" # « neige » ou « pluie » : les tenues en portent la trace
static var petit := false # web : textures réduites
static var etc := false # Android : textures déjà compressées (outils/textures_mobiles.gd)
static var sobre := false # matières simples et peu de lumières : web et niveau Léger
static var _depot: Array = []
static var _abri: ImageTexture
static var _abri_dims := Vector3(1, 1, 0)
static var _propre := Vector4()
static var _vernis: Shader
static var _cheveux_sobres: Shader
static var _textures := {}
static var _materiaux := {}
static var _sols: Array = []


## Règle le temps qu'il fait pour les matières créées ensuite. `abris` : cases couvertes, étage par
## étage. `propre` : rectangle au sol sans neige ni sable (le transport).
static func climat(biome: String, meteo_: String, abris: Image = null, dims := Vector3(1, 1, 0),
		propre := Vector4()) -> void:
	_materiaux.clear()
	meteo = meteo_
	_depot = DEPOTS.get(biome, [])
	_abri = ImageTexture.create_from_image(abris) if abris else null
	_abri_dims = dims
	_propre = propre


## Choisit textures et matières selon l'appareil et le niveau de qualité.
static func adapter(niveau: Dictionary) -> void:
	var web := OS.has_feature("web")
	if niveau.get("mobile", false):
		etc = not web and FileAccess.file_exists("res://textures_mobiles/bruit.etc")
		petit = not etc
	sobre = web or niveau.get("sobre", false)


static func image(nom: String) -> Image:
	if etc:
		var toute_prete := _precompressee(nom)
		if toute_prete:
			return toute_prete
	var i := Image.new()
	i.load_webp_from_buffer(FileAccess.get_file_as_bytes("res://textures/%s.img" % nom))
	if petit:
		# La peau des visages reste fine : c'est elle qu'on regarde de près.
		var cote := 1024 if (nom.begins_with("m_tete_") and nom.ends_with("_a")) or nom == "cheveux" else (512 if nom.begins_with("m_") else 256)
		if nom.begins_with("fx_"): # planches animées : chaque image n'en occupe qu'un soixante-quatrième
			cote = 1024 if nom in ["fx_explosion_a", "fx_fumee_a"] else 512
		if i.get_width() > cote:
			i.resize(cote, cote * i.get_height() / i.get_width(), Image.INTERPOLATE_BILINEAR)
	elif i.get_width() > 1024 and nom != "cheveux" and RenderingServer.get_current_rendering_method() == "gl_compatibility":
		# Niveau Bas : ce mode ne sait pas compresser, on y ménage la mémoire.
		i.resize(1024, 1024 * i.get_height() / i.get_width(), Image.INTERPOLATE_BILINEAR)
	return i


static func _precompressee(nom: String) -> Image:
	var f := FileAccess.open("res://textures_mobiles/%s.etc" % nom, FileAccess.READ)
	if f == null:
		return null
	var l := f.get_32()
	var h := f.get_32()
	var format := f.get_32()
	var taille := f.get_32()
	var brut := f.get_buffer(f.get_length() - 16).decompress(taille, FileAccess.COMPRESSION_ZSTD)
	return Image.create_from_data(l, h, true, format as Image.Format, brut)


static func texture(nom: String) -> ImageTexture:
	if not _textures.has(nom):
		var i := image(nom)
		if not i.is_compressed():
			i.generate_mipmaps(nom.ends_with("_n"))
			# Les mèches gardent leur netteté : planche unique, non compressée.
			if not petit and not etc and nom != "cheveux":
				i = Compression.compresser(i, nom.ends_with("_n"))
		_textures[nom] = ImageTexture.create_from_image(i)
	return _textures[nom]


## Ciel photographié d'un biome (256 × 128, demi-flottants compressés), ou rien.
static func ciel(biome: String) -> Texture2D:
	var chemin := "res://textures/ciel_%s.img" % biome
	if not FileAccess.file_exists(chemin):
		return null
	var donnees := FileAccess.get_file_as_bytes(chemin).decompress(256 * 128 * 6, FileAccess.COMPRESSION_DEFLATE)
	var i := Image.create_from_data(256, 128, false, Image.FORMAT_RGBH, donnees)
	i.generate_mipmaps()
	return ImageTexture.create_from_image(i)


## Tableaux de textures du sol : couleur, relief, rugosité.
static func sols() -> Array:
	if _sols.is_empty():
		for suffixe: String in ["a", "n", "o"]:
			var images: Array[Image] = []
			for nom: String in SOLS:
				var i := image("%s_%s" % [nom, suffixe])
				if i.is_compressed():
					images.append(i)
					continue
				i.convert(Image.FORMAT_RGBA8 if suffixe == "a" else Image.FORMAT_RGB8)
				i.generate_mipmaps(suffixe == "n")
				images.append(i if petit else Compression.compresser(i, suffixe == "n"))
			var t := Texture2DArray.new()
			t.create_from_images(images)
			_sols.append(t)
	return _sols


static func materiau(nom: String) -> Material:
	if not _materiaux.has(nom):
		_materiaux[nom] = _creer(nom)
	return _materiaux[nom]


static func connait(nom: String) -> bool:
	return nom.begins_with("photo_") or nom.begins_with("m_") or DEFINITIONS.has(nom) or LUMINEUX.has(nom) \
		or nom in ["vitre", "vitrage", "vitre_sombre", "eau", "jet", "glacon", "sapin", "feuillage", "palme", "douille",
		"brin", "brin_sec", "oeuf"]


static func _decor(m: ShaderMaterial, usure: float, depose := true) -> void:
	m.set_shader_parameter("bruit", texture("bruit"))
	m.set_shader_parameter("usure", usure)
	m.set_shader_parameter("pluie", 1.0 if meteo == "pluie" else 0.0)
	if not _depot.is_empty() and depose:
		m.set_shader_parameter("depot", _depot[0])
		m.set_shader_parameter("depot_force", _depot[1])
		m.set_shader_parameter("depot_mat", _depot[2])
		m.set_shader_parameter("propre", _propre)
	if _abri:
		m.set_shader_parameter("abri", _abri)
		m.set_shader_parameter("abri_dims", _abri_dims)


## Donne à une matière faite ailleurs la saleté, la neige et la pluie du décor.
static func habiller(m: ShaderMaterial, usure: float) -> void:
	_decor(m, usure)


static func _feuillage(motif: String, teinte: Color, travers: Color, seuil: float, vent: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = FEUILLAGE
	if motif == "":
		m.set_shader_parameter("uni", true)
	else:
		m.set_shader_parameter("couleurs", texture(motif + "_a"))
		m.set_shader_parameter("relief", texture(motif + "_n"))
	m.set_shader_parameter("bruit", texture("bruit"))
	m.set_shader_parameter("teinte", teinte)
	m.set_shader_parameter("travers", travers)
	m.set_shader_parameter("seuil", seuil)
	m.set_shader_parameter("vent", vent)
	m.set_shader_parameter("pluie", 1.0 if meteo == "pluie" else 0.0)
	m.set_shader_parameter("neige", 1.0 if meteo == "neige" else 0.0)
	return m


## Matière photographiée d'un modèle scanné : textures posées selon ses UV.
static func _photo(cle: String) -> Material:
	if not sobre:
		if cle in DECOUPES:
			return _feuillage("p_" + cle, Color.WHITE, Color(0.2, 0.24, 0.12), 0.4, 0.05)
		var d := ShaderMaterial.new()
		d.shader = DECOR_PHOTO
		d.set_shader_parameter("couleurs", texture("p_%s_a" % cle))
		d.set_shader_parameter("relief", texture("p_%s_n" % cle))
		d.set_shader_parameter("surface", texture("p_%s_o" % cle))
		d.set_shader_parameter("metal", 1.0 if cle.begins_with("baril") else 0.0)
		_decor(d, 0.6)
		return d
	var m := StandardMaterial3D.new()
	m.albedo_texture = texture("p_%s_a" % cle)
	m.normal_enabled = true
	m.normal_texture = texture("p_%s_n" % cle)
	var orm := texture("p_%s_o" % cle)
	m.ao_enabled = true
	m.ao_texture = orm
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.roughness_texture = orm
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	if cle.begins_with("baril"):
		m.metallic = 1.0
		m.metallic_texture = orm
		m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	if cle in DECOUPES:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.4
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.backlight_enabled = true
		m.backlight = Color(0.2, 0.24, 0.12)
	return m


## Matière d'un modèle cuit (surfaces « m_… ») : couleur, relief et état de surface propres.
## Une teinte la décline (peau, vêtements) ; le liseré détache la silhouette.
static func atlas(nom: String, teinte := Color.WHITE, lisere := 0.0) -> ShaderMaterial:
	var cle := "%s %s %.2f %s" % [nom, teinte.to_html(), lisere, meteo]
	if not _materiaux.has(cle):
		var m := ShaderMaterial.new()
		m.shader = TENUE
		m.set_shader_parameter("couleurs", texture(nom + "_a"))
		m.set_shader_parameter("relief", texture(nom + "_n"))
		m.set_shader_parameter("surface", texture(nom + "_o"))
		m.set_shader_parameter("trame", texture("tissu_n"))
		m.set_shader_parameter("bruit", texture("bruit"))
		m.set_shader_parameter("teinte", teinte)
		m.set_shader_parameter("lisere", lisere)
		m.set_shader_parameter("neige", 0.45 if meteo == "neige" else 0.0)
		m.set_shader_parameter("pluie", 0.9 if meteo == "pluie" else 0.0)
		_materiaux[cle] = m
	return _materiaux[cle]


## Peau d'un visage : teint, couleur des poils, crâne tondu ou non, barbe naissante.
static func peau(tete: String, teint: Color, poils: Color, barbe: float, crane := 1.0) -> ShaderMaterial:
	var cle := "peau %s %s %s %.2f %.2f" % [tete, teint.to_html(), poils.to_html(), barbe, crane]
	if not _materiaux.has(cle):
		var m := ShaderMaterial.new()
		m.shader = PEAU
		m.set_shader_parameter("couleurs", texture("m_tete_%s_a" % tete))
		m.set_shader_parameter("relief", texture("m_tete_%s_n" % tete))
		m.set_shader_parameter("surface", texture("m_tete_%s_o" % tete))
		m.set_shader_parameter("grain", texture("grain_peau"))
		m.set_shader_parameter("teint", teint)
		m.set_shader_parameter("poils", poils)
		m.set_shader_parameter("barbe", barbe)
		m.set_shader_parameter("crane", crane)
		_materiaux[cle] = m
	return _materiaux[cle]


static func oeil(iris: Color) -> ShaderMaterial:
	var cle := "oeil " + iris.to_html()
	if not _materiaux.has(cle):
		var m := ShaderMaterial.new()
		m.shader = OEIL
		m.set_shader_parameter("dessin", texture("oeil"))
		m.set_shader_parameter("iris", iris)
		_materiaux[cle] = m
	return _materiaux[cle]


## surface : « meches », « ras », « boucles » ou « cils ».
## Sans MSAA, l'« alpha to coverage » ne sert à rien, et beaucoup de puces de téléphone n'ont pas
## la fonction qui l'accompagne : on le retire.
static func _cheveux_telephone() -> Shader:
	if _cheveux_sobres == null:
		_cheveux_sobres = Shader.new()
		_cheveux_sobres.code = CHEVEUX.code.replace(", alpha_to_coverage_and_one", "")
	return _cheveux_sobres


static func cheveux(surface: String, couleur: Color) -> ShaderMaterial:
	var cle := "cheveux %s %s" % [surface, couleur.to_html()]
	if not _materiaux.has(cle):
		var m := ShaderMaterial.new()
		m.shader = _cheveux_telephone() if etc else CHEVEUX
		var canal: int = {"ras": 1, "boucles": 2}.get(surface, 0)
		m.set_shader_parameter("dessin", texture("ras" if canal > 0 else "cheveux"))
		m.set_shader_parameter("canal", canal)
		m.set_shader_parameter("couleur", couleur)
		_materiaux[cle] = m
	return _materiaux[cle]


static func _creer(nom: String) -> Material:
	if nom.begins_with("m_"):
		return atlas(nom)
	if nom.begins_with("photo_"):
		return _photo(nom.trim_prefix("photo_"))
	if nom == "oeuf":
		var oeuf := ShaderMaterial.new()
		oeuf.shader = preload("res://jeu/oeuf.gdshader")
		oeuf.set_shader_parameter("bruit", texture("bruit"))
		return oeuf
	if not sobre:
		match nom:
			"sapin":
				return _feuillage("branche_sapin", Color(0.62, 0.74, 0.70), Color(0.16, 0.22, 0.10), 0.3, 0.012)
			"feuillage":
				return _feuillage("feuilles", Color(0.80, 0.82, 0.72), Color(0.16, 0.22, 0.10), 0.3, 0.02)
			"palme":
				return _feuillage("palme", Color.WHITE, Color(0.16, 0.22, 0.10), 0.3, 0.02)
			"brin":
				return _feuillage("", Color(0.3, 0.38, 0.15), Color(0.16, 0.22, 0.10), 0.3, 0.12)
			"brin_sec":
				return _feuillage("", Color(0.62, 0.50, 0.27), Color(0.25, 0.2, 0.1), 0.3, 0.12)
	if not sobre and DEFINITIONS.has(nom):
		return _projete(nom, false)
	return standard(nom)


## Matière projetée sur trois axes, dans le repère du monde ou de l'objet.
static func _projete(nom: String, objet: bool) -> ShaderMaterial:
	var d: Array = DEFINITIONS[nom]
	var m := ShaderMaterial.new()
	m.shader = DECOR
	if nom.begins_with("auto_") or nom in ["peint_bleu", "peint_rouge", "peint_blanc"]:
		if _vernis == null:
			_vernis = Shader.new()
			_vernis.code = DECOR.code.replace("// OPTIONS", "#define VERNIS")
		m.shader = _vernis
	m.set_shader_parameter("couleurs", texture(d[0] + "_a"))
	m.set_shader_parameter("relief", texture(d[0] + "_n"))
	m.set_shader_parameter("surface", texture(d[0] + "_o"))
	m.set_shader_parameter("teinte", d[1])
	m.set_shader_parameter("echelle", 1.0 / float(d[2]))
	m.set_shader_parameter("rugosite", d[3])
	m.set_shader_parameter("metal", d[4])
	m.set_shader_parameter("force", d[5])
	m.set_shader_parameter("objet", objet)
	m.set_shader_parameter("ampleur", 1.0 if nom in ["roche", "roche_rouge"] else 0.0)
	_decor(m, 0.25 if nom in PROPRES else 1.0, not nom in PROPRES)
	return m


## Version simple, pour les petits appareils et les cas particuliers.
static func standard(nom: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	if LUMINEUX.has(nom):
		var c: Color = LUMINEUX[nom][0]
		m.albedo_color = c
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = LUMINEUX[nom][1]
		m.vertex_color_use_as_albedo = false
		return m
	match nom:
		"vitrage", "vitre_sombre": # sombres et brillantes, sans transparence
			m.albedo_color = Color(0.03, 0.045, 0.07)
			m.roughness = 0.06
			m.metallic = 0.6
			return m
		"eau":
			m.albedo_color = Color(0.02, 0.05, 0.07)
			m.roughness = 0.03
			m.metallic = 0.2
			m.normal_enabled = true
			m.normal_texture = texture("glace_n")
			m.normal_scale = 0.25
			m.uv1_triplanar = true
			return m
		"jet":
			m.albedo_color = Color(0.75, 0.88, 1.0, 0.35)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.1
			return m
		"vitre":
			m.albedo_color = Color(0.35, 0.48, 0.65, 0.3)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.04
			m.metallic = 0.7
			return m
		"glacon":
			m.albedo_texture = texture("glace_a")
			m.albedo_color = Color(0.9, 1.0, 1.1, 0.72)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
			m.roughness = 0.05
			m.metallic = 0.25
			m.normal_enabled = true
			m.normal_texture = texture("glace_n")
			m.uv1_triplanar = true
			m.uv1_scale = Vector3.ONE / 2.0
			m.rim_enabled = true
			m.rim = 0.6
			m.emission_enabled = true
			m.emission = Color(0.1, 0.35, 0.55)
			m.emission_energy_multiplier = 0.25
			return m
		"sapin", "feuillage", "palme":
			var t: String = {"sapin": "branche_sapin", "feuillage": "feuilles", "palme": "palme"}[nom]
			m.albedo_texture = texture(t + "_a")
			m.normal_enabled = true
			m.normal_texture = texture(t + "_n")
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = 0.3
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.roughness = 0.75
			m.albedo_color = {"sapin": Color(0.62, 0.74, 0.70), "feuillage": Color(0.80, 0.82, 0.72)}.get(nom, Color.WHITE)
			m.backlight_enabled = true
			m.backlight = Color(0.16, 0.22, 0.10)
			return m
		"brin", "brin_sec":
			m.albedo_color = Color(0.3, 0.38, 0.15) if nom == "brin" else Color(0.62, 0.50, 0.27)
			m.roughness = 0.85
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			return m
		"douille":
			m.albedo_color = Color(0.85, 0.62, 0.2)
			m.roughness = 0.3
			m.metallic = 0.8
			return m
	var d: Array = DEFINITIONS.get(nom, DEFINITIONS["beton"])
	var t: String = d[0]
	m.albedo_texture = texture(t + "_a")
	m.albedo_color = d[1]
	m.normal_enabled = true
	m.normal_texture = texture(t + "_n")
	m.normal_scale = d[5]
	var orm := texture(t + "_o")
	m.roughness = d[3]
	m.roughness_texture = orm
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.metallic = d[4]
	if d[4] > 0.0:
		m.metallic_texture = orm
		m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	m.ao_enabled = true
	m.ao_texture = orm
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / float(d[2])
	return m


## Variante d'une matière dont la texture suit l'objet au lieu du monde.
static func mobile(nom: String) -> Material:
	var cle := "mobile_" + nom
	if not _materiaux.has(cle):
		if not sobre and DEFINITIONS.has(nom):
			_materiaux[cle] = _projete(nom, true)
			return _materiaux[cle]
		var m := standard(nom)
		m.uv1_world_triplanar = false
		_materiaux[cle] = m
	return _materiaux[cle]


## À appeler quand la scène est détruite.
static func vider() -> void:
	_materiaux.clear()
	_textures.clear()
	_sols.clear()
