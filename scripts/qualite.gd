## Niveaux de qualité, lus dans data/qualite.json.
extends RefCounted

const CHEMIN := "res://data/qualite.json"
const ORDRE: Array[String] = ["ultra", "eleve", "moyen", "bas",
	"mobile_beau", "mobile_equilibre", "mobile_leger"]


static func charger() -> Dictionary:
	var donnees: Variant = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	assert(donnees is Dictionary, "data/qualite.json illisible")
	return donnees


## PC : les niveaux du moteur de rendu lancé.
## Mobile et web : les niveaux mobiles, quel que soit le moteur de rendu.
static func compatibles(tous: Dictionary, rendu: String, mobile: bool = false) -> Array[String]:
	var liste: Array[String] = []
	for cle: String in ORDRE:
		if not tous.has(cle) or tous[cle].get("mobile", false) != mobile:
			continue
		if mobile or tous[cle]["rendu"] == rendu:
			liste.append(cle)
	return liste


## Part de la résolution de l'écran utilisée pour la 3D (l'interface reste nette).
static func echelle_3d(niveau: Dictionary, ecran: Vector2i) -> float:
	var cible: float = niveau.get("petit_cote_3d", 0)
	if cible <= 0:
		return 1.0
	return clampf(cible / maxi(1, mini(ecran.x, ecran.y)), 0.25, 1.0)


static func appliquer(niveau: Dictionary, env: Environment, soleil: DirectionalLight3D,
		lampes: Array[Light3D], pluie: GPUParticles3D, vue: Viewport) -> void:
	env.sdfgi_enabled = niveau["sdfgi"]
	env.ssil_enabled = niveau["ssil"]
	env.ssao_enabled = niveau["ssao"]
	env.ssr_enabled = niveau["ssr"]
	env.volumetric_fog_enabled = niveau["volumetrique"]
	# Brouillard simple quand le volumétrique est coupé.
	env.fog_enabled = not niveau["volumetrique"]
	env.glow_enabled = niveau["halo"]
	# Le mode Compatibilité est plus sombre : ses propres valeurs si elles existent.
	var suffixe := "_compat" if RenderingServer.get_current_rendering_method() == "gl_compatibility" else ""
	env.tonemap_exposure = niveau.get("exposition" + suffixe, niveau["exposition"])
	env.ambient_light_energy = niveau.get("ambiance" + suffixe, niveau["ambiance"])
	vue.scaling_3d_scale = echelle_3d(niveau, DisplayServer.window_get_size())
	soleil.shadow_enabled = niveau["ombres"]
	for lampe: Light3D in lampes:
		lampe.shadow_enabled = niveau["ombres"] and niveau["rendu"] == "forward_plus"
	RenderingServer.directional_shadow_atlas_set_size(int(niveau["taille_ombres"]), true)
	vue.msaa_3d = int(niveau["msaa"]) as Viewport.MSAA
	# Contours lissés après coup : efface l'escalier des feuillages et des reflets.
	vue.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA if niveau.get("lissage", false) else Viewport.SCREEN_SPACE_AA_DISABLED
	pluie.amount = int(niveau["gouttes"])
