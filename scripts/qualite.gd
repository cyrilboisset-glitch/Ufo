## Niveaux de qualité, lus dans data/qualite.json.
extends RefCounted

const CHEMIN := "res://data/qualite.json"
const ORDRE: Array[String] = ["ultra", "eleve", "moyen", "bas"]


static func charger() -> Dictionary:
	var donnees: Variant = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	assert(donnees is Dictionary, "data/qualite.json illisible")
	return donnees


## Niveaux mesurables avec le moteur de rendu en cours.
static func compatibles(tous: Dictionary, rendu: String) -> Array[String]:
	var liste: Array[String] = []
	for cle: String in ORDRE:
		if tous.has(cle) and tous[cle]["rendu"] == rendu:
			liste.append(cle)
	return liste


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
	env.tonemap_exposure = niveau["exposition"]
	env.ambient_light_energy = niveau["ambiance"]
	soleil.shadow_enabled = niveau["ombres"]
	for lampe: Light3D in lampes:
		lampe.shadow_enabled = niveau["ombres"] and niveau["rendu"] == "forward_plus"
	RenderingServer.directional_shadow_atlas_set_size(int(niveau["taille_ombres"]), true)
	vue.msaa_3d = int(niveau["msaa"]) as Viewport.MSAA
	pluie.amount = int(niveau["gouttes"])
