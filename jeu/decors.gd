## Modèles du décor (modeles/) habillés des matières de jeu/matieres.gd, et
## dressage du champ de bataille : objets des cases, détails au sol, horizon.
extends RefCounted

const Matieres := preload("res://jeu/matieres.gd")
const Carte := preload("res://regles/carte.gd")

const C := 1.5
const H := 3.0

## biome : [mur, encadrement, porte]
const STYLES := {
	"village": ["bois", "encadrement_bois", "porte_bois"],
	"foret": ["bois", "encadrement_bois", "porte_bois"],
	"desert": ["gres", "encadrement_pierre", "porte_bois"],
	"ville": ["brique", "encadrement_pierre", "porte_bois"],
	"industriel": ["acier", "encadrement_metal", "porte_metal"],
	"nid": ["organique", "encadrement_metal", "porte_metal"],
	"fosse": ["glace", "encadrement_metal", "porte_metal"],
	"base": ["beton", "encadrement_metal", "porte_metal"],
}
const CARROSSERIES: Array[String] = ["peint_rouge", "peint_bleu", "peint_blanc", "peint_jaune", "peint_vert"]
const AUTOS: Array[String] = ["auto_gris", "auto_noir", "auto_blanc", "auto_bleu", "auto_rouge"]

static var _maillages := {}
static var fenetres_eclairees := 0 # lueurs déjà posées sur la carte en cours


## Le maillage d'un modèle avec ses matières. `remplacer` change des surfaces.
static func maillage(nom: String, remplacer: Dictionary = {}) -> Mesh:
	var cle := nom + str(remplacer)
	if not _maillages.has(cle):
		var scene: Node3D = load("res://modeles/%s.scn" % nom).instantiate()
		var source: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
		var mesh: ArrayMesh = source.mesh.duplicate()
		for s in mesh.get_surface_count():
			var surface := mesh.surface_get_name(s)
			mesh.surface_set_material(s, matiere(remplacer.get(surface, surface)))
		_maillages[cle] = mesh
		scene.free()
	return _maillages[cle]


static func matiere(nom: String) -> Material:
	if Matieres.connait(nom):
		return Matieres.materiau(nom)
	# Une surface sans matière connue (« carrosserie ») prend une peinture.
	return Matieres.materiau("peint_bleu")


static func vider() -> void:
	_maillages.clear()


static func poser(parent: Node3D, nom: String, position_: Vector3 = Vector3.ZERO, lacet: float = 0.0,
		echelle: float = 1.0, remplacer: Dictionary = {}) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = maillage(nom, remplacer)
	m.position = position_
	m.rotation.y = lacet
	m.scale = Vector3.ONE * echelle
	m.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	parent.add_child(m)
	return m


## Rocher d'une case (« 1 », « 2 » ou « bloc ») : scanné, sauf la glace de la Fosse.
static func _roche(taille: String, biome: String) -> String:
	if biome == "fosse":
		return "bloc_rocheux" if taille == "bloc" else "rocher_" + taille
	return ("roc_sable_" if biome == "desert" else "roc_") + taille


## Couvert bas d'une case, selon le lieu.
const CAISSES := {
	"village": ["pile_caisses", "tonneaux", "caisses_mili", "tonneaux"],
	"foret": ["pile_caisses", "caisses_mili", "tonneaux"],
	"desert": ["caisses_mili", "sacs_ciment", "tonneaux", "pile_caisses"],
	"ville": ["poubelles", "sacs_ciment", "pile_caisses", "poubelles", "caisses_mili"],
	"industriel": ["barils", "sacs_ciment", "outillage", "barils", "pile_caisses"],
	"base": ["barils", "caisses_mili", "outillage", "caisses_mili"],
	"nid": ["barils", "caisses_mili"],
	"fosse": ["barils", "caisses_mili"],
}


# --- Destruction ----------------------------------------------------------------------

## Matière d'un mur : [gravats, éclats, surface touchée].
const RESTES := {
	"bois": ["gravats_bois", ["eclat_bois", "eclat_planche", "eclat_bois"], "bois"],
	"brique": ["gravats_brique", ["eclat_brique", "eclat_pan_brique", "eclat_brique", "eclat_beton"], "brique"],
	"gres": ["gravats_gres", ["eclat_gres", "eclat_gres", "eclat_planche"], "sable"],
	"acier": ["gravats_acier", ["eclat_acier", "eclat_acier", "eclat_ferraille"], "metal"],
	"blindage": ["gravats_acier", ["eclat_acier", "eclat_beton"], "metal"],
	"beton": ["gravats_beton", ["eclat_beton", "eclat_beton", "eclat_pan_brique"], "beton"],
	"organique": ["gravats_organique", ["eclat_organique"], "organique"],
	"glace": ["gravats_glace", ["eclat_glace", "eclat_glace", "eclat_roc"], "glace"],
	"coque": ["gravats_coque", ["eclat_coque", "eclat_organique"], "organique"],
	"caisse": ["gravats_caisse", ["eclat_planche", "eclat_bois"], "bois"],
	"ferraille": ["gravats_ferraille", ["eclat_ferraille", "eclat_acier"], "metal"],
	"roc": ["gravats_roc", ["eclat_roc"], "pierre"],
	"arbre": ["gravats_caisse", ["eclat_bois"], "bois"],
	"verre": ["gravats_verre", ["eclat_glace"], "verre"],
}


## Famille de restes d'un objet, selon le lieu.
static func famille(carte: Dictionary, p: Vector3i, o: int, biome: String) -> String:
	var mur: String = STYLES.get(biome, STYLES["base"])[0]
	match o:
		Carte.Obj.MUR, Carte.Obj.FENETRE:
			return mur
		Carte.Obj.MUR_FORT:
			return mur if biome in ["nid", "fosse"] else ("beton" if biome == "base" else "blindage")
		Carte.Obj.COQUE:
			return "coque"
		Carte.Obj.PORTE, Carte.Obj.PORTE_OUVERTE:
			return "acier" if biome in ["industriel", "nid", "fosse", "base"] else "caisse"
		Carte.Obj.GROS:
			if Carte.sol(carte, p) == 5 and biome != "industriel":
				return "caisse"
			return {"ville": "ferraille", "industriel": "ferraille", "base": "ferraille", "nid": "organique", "fosse": "glace"}.get(biome, "roc")
		Carte.Obj.ARBRE:
			return "organique" if biome == "nid" else "arbre"
		Carte.Obj.ROCHER:
			return "glace" if biome == "fosse" else "roc"
		Carte.Obj.CLOTURE:
			return "caisse" if biome in ["village", "foret", "desert"] else "acier"
		Carte.Obj.CUVE, Carte.Obj.LAMPE, Carte.Obj.CONSOLE, Carte.Obj.EPAVE, Carte.Obj.ESCALIER:
			return "ferraille"
		Carte.Obj.ORGANE, Carte.Obj.NOYAU, Carte.Obj.COEUR:
			return "organique"
		Carte.Obj.GLACE:
			return "glace"
	return "caisse"


## Matière d'un sol, pour les impacts et la poussière.
static func surface_sol(sol: int) -> String:
	return ["terre", "terre", "neige", "sable", "beton", "bois", "metal", "organique", "glace", "beton"][clampi(sol, 0, 9)]


## Gravats laissés sur une case par un objet détruit ; `muret` : ils forment encore un abri.
static func _ruine(n: Node3D, carte: Dictionary, p: Vector3i, o: int, biome: String, rng: RandomNumberGenerator, muret: bool) -> void:
	var f := famille(carte, p, o, biome)
	var modele: String = RESTES[f][0]
	var mur := o in [Carte.Obj.MUR, Carte.Obj.MUR_FORT, Carte.Obj.COQUE]
	var lacet := _axe(carte, p) if mur or o == Carte.Obj.FENETRE else rng.randf() * TAU
	var options := {"roche": "glace"} if biome == "fosse" else ({"roche": "roche_rouge"} if biome == "desert" else {})
	if o == Carte.Obj.CUVE:
		options = {"carrosserie": "peint_rouge"}
	elif f == "ferraille":
		options = {"carrosserie": ["auto_noir", "rouille", "auto_gris"][rng.randi() % 3]}
	if o == Carte.Obj.ARBRE and biome != "nid":
		poser(n, "souche", Vector3.ZERO, lacet, rng.randf_range(0.8, 1.0))
		return
	if o == Carte.Obj.FENETRE:
		poser(n, "gravats_verre", Vector3(0, 0.03, 0), lacet)
	var tas := poser(n, modele, Vector3.ZERO, lacet + (PI if rng.randf() < 0.5 else 0.0), 1.0, options)
	if muret:
		tas.scale = Vector3(1.0, 1.75, 1.0)
		poser(n, modele, Vector3(0, 0.05, 0), lacet + PI / 2.0, 0.8, options)
	elif not mur:
		tas.scale = Vector3(0.9, 0.8, 0.9)


# --- Objets des cases ---------------------------------------------------------------

static func cloison(carte: Dictionary, p: Vector3i) -> bool:
	return Carte.dans(carte, p) and Carte.objet(carte, p) in [Carte.Obj.MUR, Carte.Obj.MUR_FORT, Carte.Obj.FENETRE,
		Carte.Obj.PORTE, Carte.Obj.PORTE_OUVERTE, Carte.Obj.COQUE]


## Lacet d'une porte, d'une fenêtre ou d'une barrière selon ses voisines.
static func _axe(carte: Dictionary, p: Vector3i) -> float:
	if cloison(carte, p + Vector3i(1, 0, 0)) or cloison(carte, p + Vector3i(-1, 0, 0)):
		return 0.0
	return PI / 2.0


## Mur relié à ses voisins : travée droite, ou poteau avec des bras.
static func _mur(n: Node3D, carte: Dictionary, p: Vector3i, style: String, enneige: bool) -> void:
	var voisins: Array[Vector2i] = []
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if cloison(carte, p + Vector3i(d.x, d.y, 0)):
			voisins.append(d)
	var haut: float = {"blindage": 2.42, "coque": 2.03}.get(style, 2.24)
	var neige := enneige and style in ["bois", "brique", "beton", "gres"] \
		and not cloison(carte, p + Vector3i(0, 0, 1))
	var droit := voisins.is_empty() or (voisins.size() == 2 and voisins[0] == -voisins[1])
	if droit:
		var lacet := 0.0 if voisins.is_empty() or voisins[0].x != 0 else PI / 2.0
		poser(n, "travee_" + style, Vector3.ZERO, lacet)
		if neige:
			for l: float in [lacet, lacet + PI]:
				poser(n, "neige_bras", Vector3(0, haut - 0.02, 0), l, 0.92)
		return
	poser(n, "poteau_" + style)
	for d in voisins:
		poser(n, "bras_" + style, Vector3.ZERO, atan2(-d.y, d.x))
		if neige:
			poser(n, "neige_bras", Vector3(0, haut - 0.02, 0), atan2(-d.y, d.x), 0.92)
	if neige:
		poser(n, "neige_poteau", Vector3(0, haut + 0.04, 0))
	# Dans un massif, les quarts de case entourés de murs sont comblés.
	for sx: int in [-1, 1]:
		for sy: int in [-1, 1]:
			if cloison(carte, p + Vector3i(sx, 0, 0)) and cloison(carte, p + Vector3i(0, sy, 0)) \
					and cloison(carte, p + Vector3i(sx, sy, 0)):
				poser(n, "plein_" + style, Vector3(sx * 0.375, 0, sy * 0.375))


## Construit l'objet d'une case dans `n`, placé au centre de la case.
static func case(n: Node3D, carte: Dictionary, p: Vector3i, biome: String, nuit: bool,
		rng: RandomNumberGenerator) -> void:
	var o := Carte.objet(carte, p)
	var style: Array = STYLES.get(biome, STYLES["base"])
	var enneige := biome in ["village", "fosse"]
	var bois := biome in ["village", "foret", "desert", "ville"]
	var roc := {"roche": "glace"} if biome == "fosse" else {}
	var quart := rng.randi() % 4 * PI / 2.0
	var libre := rng.randf() * TAU
	var ruines: Dictionary = carte.get("ruines", {})
	if o in [Carte.Obj.RIEN, Carte.Obj.EPAVE] and ruines.has(Carte.index(carte, p)):
		_ruine(n, carte, p, ruines[Carte.index(carte, p)], biome, rng, o == Carte.Obj.EPAVE)
		return
	match o:
		Carte.Obj.MUR when biome in ["nid", "fosse"] and p.z == 0:
			pass # paroi continue, faite par jeu/massif.gd
		Carte.Obj.MUR_FORT when biome in ["nid", "fosse"] and p.z == 0:
			pass
		Carte.Obj.MUR:
			_mur(n, carte, p, style[0], enneige)
			_habiller(n, carte, p, o, biome, rng)
		Carte.Obj.MUR_FORT:
			if biome == "base":
				poser(n, "massif", Vector3.ZERO, quart)
			else:
				_mur(n, carte, p, style[0] if biome in ["nid", "fosse"] else "blindage", enneige)
		Carte.Obj.COQUE:
			# Les flancs du transport viennent avec son modèle, posé par la vue.
			if p.y < carte["h"] - 10 or p.x / 10 != carte["w"] / 20:
				_mur(n, carte, p, "coque", false)
		Carte.Obj.FENETRE:
			_habiller(n, carte, p, o, biome, rng)
			var allumee := nuit and biome in ["village", "ville", "foret"] and rng.randf() < 0.45
			poser(n, "fenetre_" + style[0], Vector3.ZERO, _axe(carte, p), 1.0, {"vitre": "fenetre_allumee"} if allumee else {})
			if allumee and not Matieres.sobre and fenetres_eclairees < 14:
				fenetres_eclairees += 1
				var lueur := OmniLight3D.new()
				lueur.light_specular = 0.3
				lueur.position = Vector3(0, 1.5, 0)
				lueur.light_color = Color(1.0, 0.66, 0.32)
				lueur.light_energy = 1.4
				lueur.omni_range = 3.8
				lueur.light_volumetric_fog_energy = 0.5
				n.add_child(lueur)
		Carte.Obj.PORTE, Carte.Obj.PORTE_OUVERTE:
			var cadre := Node3D.new()
			cadre.rotation.y = _axe(carte, p)
			n.add_child(cadre)
			poser(cadre, style[1])
			var battant := poser(cadre, style[2], Vector3(-0.6, 0, 0))
			if o == Carte.Obj.PORTE_OUVERTE:
				battant.rotation.y = PI / 2.0
		Carte.Obj.CAISSE:
			var choix: Array = CAISSES.get(biome, CAISSES["base"])
			var tour := rng.randf_range(-0.22, 0.22)
			if Carte.sol(carte, p) == 5 and biome in ["village", "foret", "ville"]:
				choix = ["commode", "table", "table", "pile_caisses"] # une maison est meublée
				tour *= 0.2
			poser(n, choix[rng.randi() % choix.size()], Vector3.ZERO, quart + tour, rng.randf_range(0.95, 1.06))
		Carte.Obj.GROS:
			_gros(n, carte, p, biome, rng, quart, libre, roc)
		Carte.Obj.ARBRE:
			var arbre := "sapin_1"
			var taille := rng.randf_range(0.88, 1.08)
			match biome:
				"village", "fosse":
					arbre = "sapin_neige"
				"foret":
					arbre = ["sapin_1", "sapin_1", "sapin_2", "feuillu"][rng.randi() % 4]
				"desert":
					arbre = "palmier"
					taille *= 0.9
				"ville", "industriel":
					arbre = "feuillu" if rng.randf() < 0.7 else "arbre_mort"
					taille *= 0.85
				"nid":
					arbre = "spire"
					taille *= 0.75
			poser(n, arbre, Vector3.ZERO, libre, taille)
		Carte.Obj.ROCHER:
			poser(n, _roche("1" if rng.randf() < 0.5 else "2", biome), Vector3.ZERO, libre, rng.randf_range(0.9, 1.1), roc)
			if biome == "village":
				poser(n, "neige_tas", Vector3(0, 0.62, 0), libre, 0.75)
		Carte.Obj.CLOTURE:
			var ax := 0.0
			var voisin := func(d: Vector3i) -> bool:
				return Carte.dans(carte, p + d) and Carte.objet(carte, p + d) == Carte.Obj.CLOTURE
			if not (voisin.call(Vector3i(1, 0, 0)) or voisin.call(Vector3i(-1, 0, 0))):
				ax = PI / 2.0
			poser(n, "cloture_bois" if bois and biome != "ville" else "cloture_metal", Vector3.ZERO, ax)
		Carte.Obj.CUVE:
			poser(n, "cuve", Vector3.ZERO, quart)
		Carte.Obj.LAMPE:
			# Le mât n'arrête pas sa propre lumière (voir « _creer_lampes »).
			poser(n, "reverbere" if biome in ["village", "foret", "ville"] else "lampadaire", Vector3.ZERO, quart).layers = 4
		Carte.Obj.ESCALIER:
			poser(n, "escalier_bois" if bois else "escalier_metal")
		Carte.Obj.NOYAU:
			poser(n, "noyau", Vector3.ZERO, libre)
		Carte.Obj.COEUR:
			poser(n, "coeur_fosse")
		Carte.Obj.EPAVE:
			poser(n, "epave", Vector3.ZERO, libre)
		Carte.Obj.CONSOLE:
			poser(n, "console", Vector3.ZERO, quart)
		Carte.Obj.ORGANE:
			poser(n, "organe_1" if rng.randf() < 0.5 else "organe_2", Vector3.ZERO, libre, rng.randf_range(0.85, 1.05))
		Carte.Obj.GLACE:
			poser(n, "bloc_glace", Vector3.ZERO, libre, rng.randf_range(0.85, 1.05))


static func _est_gros(carte: Dictionary, q: Vector3i) -> bool:
	return Carte.dans(carte, q) and Carte.objet(carte, q) == Carte.Obj.GROS


## Suite de gros obstacles dans une direction : [rang de la case, longueur].
## En profondeur, une case qui a un voisin en largeur appartient déjà à une autre suite.
static func _suite(carte: Dictionary, p: Vector3i, d: Vector3i) -> Array:
	var x := Vector3i(1, 0, 0)
	var est := func(q: Vector3i) -> bool:
		return _est_gros(carte, q) and (d.x != 0 or not (_est_gros(carte, q + x) or _est_gros(carte, q - x)))
	var avant := 0
	while est.call(p - d * (avant + 1)):
		avant += 1
	var apres := 0
	while est.call(p + d * (apres + 1)):
		apres += 1
	return [avant, avant + apres + 1]


## Un gros obstacle : voisins alignés, ils forment une seule voiture ou un seul conteneur,
## dessiné par la première case de la suite.
static func _gros(n: Node3D, carte: Dictionary, p: Vector3i, biome: String, rng: RandomNumberGenerator,
		quart: float, libre: float, roc: Dictionary) -> void:
	if Carte.sol(carte, p) == 5 and biome != "industriel":
		var meubles: Array = ["etagere", "biblio"] if biome == "ville" else ["foin", "biblio"]
		poser(n, meubles[rng.randi() % 2], Vector3.ZERO, quart)
		return
	match biome:
		"ville", "industriel":
			var en_x := _suite(carte, p, Vector3i(1, 0, 0))
			var bas := _est_gros(carte, p + Vector3i(0, 1, 0))
			if biome == "ville" and en_x[1] == 2 and (bas or _est_gros(carte, p - Vector3i(0, 1, 0))):
				var coin := p - Vector3i(en_x[0], 0 if bas else 1, 0)
				var entier := true
				for q: Vector3i in [coin, coin + Vector3i(1, 0, 0), coin + Vector3i(0, 1, 0), coin + Vector3i(1, 1, 0)]:
					entier = entier and _est_gros(carte, q)
				if entier:
					if p == coin:
						poser(n, "fontaine", Vector3(C / 2.0, 0, C / 2.0))
					return
			var suite: Array = en_x if en_x[1] > 1 else _suite(carte, p, Vector3i(0, 1, 0))
			var axe := Vector3(1, 0, 0) if en_x[1] > 1 else Vector3(0, 0, 1)
			var rang: int = suite[0] % 3
			var reste: int = mini(3, suite[1] - (suite[0] - rang))
			if rang != 0:
				return
			var lacet := 0.0 if axe.x > 0.0 else -PI / 2.0
			var milieu := axe * C * (reste - 1) / 2.0
			if biome == "industriel":
				if reste == 1 and rng.randf() < 0.4:
					poser(n, "groupe", Vector3.ZERO, quart, 1.05)
					return
				poser(n, "conteneur_%d" % reste, milieu, lacet + (PI if rng.randf() < 0.5 else 0.0), 1.0,
					{"carrosserie": CARROSSERIES[rng.randi() % CARROSSERIES.size()]})
				return
			var modele: String = ["benne", "citadine", "fourgon"][reste - 1]
			var teinte: String = "peint_vert" if reste == 1 else ("auto_blanc" if reste == 3 else AUTOS[rng.randi() % AUTOS.size()])
			poser(n, modele, milieu, (quart if reste == 1 else lacet + (PI if rng.randf() < 0.5 else 0.0))
				+ rng.randf_range(-0.05, 0.05), 1.0, {"carrosserie": teinte})
		"base":
			poser(n, "armoire", Vector3.ZERO, quart)
		"nid":
			poser(n, "organe_1" if rng.randf() < 0.5 else "organe_2", Vector3.ZERO, libre, 1.2)
		_:
			poser(n, _roche("bloc", biome), Vector3.ZERO, libre, rng.randf_range(0.92, 1.05), roc)
			if biome == "village":
				poser(n, "neige_tas", Vector3(0, 1.62, 0), libre, 0.9)


# --- Façades --------------------------------------------------------------------------

## Côté extérieur d'un mur droit, ou zéro.
static func _dehors(carte: Dictionary, p: Vector3i) -> Vector3i:
	for d: Vector3i in [Vector3i(0, 1, 0), Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, -1, 0)]:
		var q := p + d
		if not Carte.dans(carte, q) or Carte.objet(carte, q) != 0 or Carte.sol(carte, q) in [5, 6]:
			continue
		var cote := Vector3i(d.y, d.x, 0)
		if cloison(carte, p + cote) and cloison(carte, p - cote) and not cloison(carte, p - d):
			return d
	return Vector3i.ZERO


## Accroche à la façade ce qui la fait vivre : stores, volets, climatiseurs, tuyaux, bûches…
static func _habiller(n: Node3D, carte: Dictionary, p: Vector3i, o: int, biome: String, rng: RandomNumberGenerator) -> void:
	if not biome in ["ville", "village", "foret", "desert", "industriel"]:
		return
	var tirage := rng.randf()
	var nom := ""
	var options := {}
	var fenetre := o == Carte.Obj.FENETRE
	match biome:
		"ville":
			if fenetre:
				if p.z == 0 and tirage < 0.55:
					nom = "auvent_rouge" if (p.x / 6 + p.y / 6) % 2 == 0 else "auvent_bleu"
			elif tirage < 0.12:
				nom = "clim_murale"
			elif tirage < 0.24:
				nom = "descente"
		"village", "foret":
			if fenetre:
				nom = "volets"
			elif p.z == 0 and tirage < 0.12:
				nom = "tas_bois"
				options = {} if biome == "village" else {"neige": "bois_sombre"}
		"industriel":
			if not fenetre and p.z == 0:
				# Les tuyaux suivent tout un côté.
				if posmod(hash(Vector2i(p.x / 9, p.y / 9)), 3) > 0:
					nom = "tuyaux_mur"
				elif tirage < 0.3:
					nom = "projecteur_mur"
			elif not fenetre and tirage < 0.12:
				nom = "descente"
		"desert":
			if not fenetre and tirage < 0.22:
				nom = "jarres" if tirage < 0.12 else "toile"
	if nom == "":
		return
	var d := _dehors(carte, p)
	if d == Vector3i.ZERO:
		return
	var piece := poser(n, nom, Vector3.ZERO, atan2(d.x, d.y), 1.0, options)
	if not nom.begins_with("auvent") and nom != "tas_bois" and nom != "toile":
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF # trop petites pour qu'on le voie


# --- Détails au sol -----------------------------------------------------------------

## type de sol : [modèle, chance par case, exemplaires, matières remplacées]
static func _details(sol: int, biome: String) -> Array:
	match sol:
		1:
			return [["touffe", 0.85, 4, {}], ["touffe_haute", 0.42, 2, {}], ["cailloux_p", 0.12, 1, {}], ["fougere", 0.10, 1, {}]]
		2:
			return [["neige_tas", 0.06, 1, {}], ["cailloux_p", 0.03, 1, {}], ["touffe", 0.1, 1, {"brin": "brin_sec"}]]
		3:
			return [["cailloux_sable", 0.20, 1, {}], ["touffe", 0.12, 2, {"brin": "brin_sec"}], ["touffe_haute", 0.07, 1, {"brin": "brin_sec"}]]
		4, 9:
			if biome == "base":
				return [["debris", 0.02, 1, {}]]
			return [["debris", 0.07, 1, {}], ["regard" if sol == 4 else "plaque", 0.014, 1, {}], ["touffe", 0.02, 1, {}]]
		7:
			return [["champignons", 0.2, 1, {}], ["cristaux", 0.04, 1, {"cristal": "veine"}]]
		8:
			return [["cristaux", 0.13, 1, {}], ["neige_tas", 0.08, 1, {}]]
	return []


## Parsème les cases libres ; un MultiMesh par modèle et par étage. `rampe` : zone à laisser nue.
static func parsemer(etages: Array, carte: Dictionary, biome: String, terrain: RefCounted, rampe := Rect2()) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 97
	for z in carte["n"]:
		var lots := {}
		for y in carte["h"]:
			for x in carte["w"]:
				var p := Vector3i(x, y, z)
				if Carte.objet(carte, p) != 0:
					continue
				for d: Array in _details(Carte.sol(carte, p), biome):
					if rng.randf() > d[1]:
						continue
					var cle: String = d[0] + str(d[3])
					if not lots.has(cle):
						lots[cle] = [d[0], d[3], []]
					for i in d[2]:
						var px: float = x * C + rng.randf_range(-0.6, 0.6)
						var pz: float = y * C + rng.randf_range(-0.6, 0.6)
						if z == 0 and rampe.has_point(Vector2(px, pz)):
							continue
						var sol: float = terrain.hauteur(px, pz) if z == 0 else 0.0
						var taille := Vector3.ONE * rng.randf_range(0.7, 1.15)
						if d[0] == "neige_tas":
							taille.y *= 0.55
						var base := Basis(Vector3.UP, rng.randf() * TAU).scaled(taille)
						lots[cle][2].append(Transform3D(base, Vector3(px, z * H + sol, pz)))
				if z == 0 and biome in ["ville", "industriel"]:
					_adosser(lots, carte, p, rng)
				elif z == 0 and biome == "nid":
					_couver(etages[0], lots, carte, p, rng)
		for cle: String in lots:
			var lot: Array = lots[cle]
			_semer(etages[z], lot[0], lot[1], lot[2], lot[0] in ["sacs", "cartons", "coffret", "pneus", "borne"])


## Petits objets posés au pied des murs, dehors.
static func _adosser(lots: Dictionary, carte: Dictionary, p: Vector3i, rng: RandomNumberGenerator) -> void:
	if Carte.sol(carte, p) in [5, 6] or rng.randf() > 0.2:
		return
	for d: Vector3i in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0)]:
		if not Carte.dans(carte, p + d) or Carte.objet(carte, p + d) != Carte.Obj.MUR:
			continue
		var quoi: String = ["sacs", "sacs", "cartons", "coffret", "pneus", "borne"][rng.randi() % 6]
		if not lots.has(quoi):
			lots[quoi] = [quoi, {}, []]
		var ecart := 0.34 if quoi != "borne" else 0.2
		var cote := rng.randf_range(-0.4, 0.4)
		var o := Vector3((p.x + d.x * ecart) * C + d.y * cote, 0.0, (p.y + d.y * ecart) * C + d.x * cote)
		lots[quoi][2].append(Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.y) + PI), o))
		return


## Nid : tendons qui courent sur les parois et grappes d'œufs à leur pied.
static func _couver(etage: Node3D, lots: Dictionary, carte: Dictionary, p: Vector3i, rng: RandomNumberGenerator) -> void:
	var tirage := rng.randf()
	if tirage > 0.42:
		return
	for d: Vector3i in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0)]:
		if not Carte.dans(carte, p + d) or not Carte.objet(carte, p + d) in [Carte.Obj.MUR, Carte.Obj.MUR_FORT]:
			continue
		var quoi := "tendons" if tirage > 0.13 else "oeufs"
		if not lots.has(quoi):
			lots[quoi] = [quoi, {}, []]
		var cote := rng.randf_range(-0.45, 0.45)
		var ecart := 0.50 if quoi == "tendons" else 0.36
		var o := Vector3((p.x + d.x * ecart) * C + d.y * cote, 0.0, (p.y + d.y * ecart) * C + d.x * cote)
		var taille := rng.randf_range(0.9, 1.25) if quoi == "tendons" else rng.randf_range(0.6, 0.95)
		lots[quoi][2].append(Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.y)).scaled(Vector3.ONE * taille), o))
		if quoi == "oeufs" and not Matieres.sobre and lots[quoi][2].size() % 2 == 1 and lots[quoi][2].size() < 28:
			var l := OmniLight3D.new()
			l.light_color = Color(0.30, 0.95, 0.85)
			l.light_energy = 1.3
			l.omni_range = 4.2
			l.light_specular = 0.35
			l.position = o + Vector3(-d.x * 0.35, 0.75, -d.y * 0.35)
			etage.add_child(l)
		return


static func _semer(parent: Node3D, nom: String, remplacer: Dictionary, places: Array, ombres: bool) -> void:
	if places.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = maillage(nom, remplacer)
	mm.instance_count = places.size()
	for i in places.size():
		mm.set_instance_transform(i, places[i])
	var m := MultiMeshInstance3D.new()
	m.multimesh = mm
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if ombres else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)


# --- Horizon -------------------------------------------------------------------------

## [modèle, nombre, distance mini, distance maxi (en mètres), échelle mini, maxi, matières]
static func _horizon(biome: String) -> Array:
	match biome:
		"village":
			return [["chalet", 7, 6.0, 20.0, 0.9, 1.1, {}], ["sapin_neige", 170, 3.5, 31.0, 0.9, 1.7, {}],
				["roc_1", 26, 2.0, 20.0, 0.8, 2.2, {}], ["neige_tas", 60, 0.8, 16.0, 1.0, 2.4, {}],
				["falaise", 14, 22.0, 31.0, 1.4, 2.6, {}]]
		"foret":
			return [["sapin_1", 160, 3.5, 31.0, 0.9, 1.7, {}], ["sapin_2", 110, 3.0, 30.0, 0.9, 1.5, {}],
				["feuillu", 45, 4.0, 30.0, 0.9, 1.4, {}], ["roc_2", 30, 1.5, 20.0, 0.8, 2.0, {}],
				["souche", 22, 1.0, 16.0, 0.9, 1.4, {}], ["tronc", 14, 1.5, 18.0, 0.8, 1.3, {}],
				["fougere", 150, 0.6, 18.0, 0.8, 1.6, {}], ["buisson", 60, 1.0, 20.0, 0.8, 1.8, {}], ["touffe", 500, 0.4, 12.0, 0.9, 1.6, {}],
				["touffe_haute", 160, 0.4, 14.0, 0.9, 1.5, {}]]
		"desert":
			var rouge := {"roche": "roche_rouge"}
			return [["roc_sable_1", 55, 1.5, 24.0, 0.8, 2.6, {}], ["roc_sable_bloc", 26, 4.0, 30.0, 1.0, 2.6, {}],
				["falaise", 18, 20.0, 31.0, 1.2, 2.8, rouge], ["palmier", 16, 4.0, 22.0, 0.9, 1.2, {}],
				["cailloux_sable", 130, 0.5, 18.0, 1.0, 2.2, {}], ["touffe", 90, 0.5, 16.0, 1.0, 1.8, {"brin": "brin_sec"}]]
		"ville":
			return [["immeuble_1", 24, 7.0, 24.0, 0.95, 1.25, {}], ["immeuble_2", 12, 12.0, 31.0, 0.95, 1.3, {}], ["tour", 9, 19.0, 32.0, 0.9, 1.35, {}],
				["citadine", 9, 2.5, 8.0, 1.0, 1.05, {"carrosserie": "auto_gris"}],
				["citadine", 6, 2.5, 8.0, 1.0, 1.05, {"carrosserie": "auto_rouge"}],
				["fourgon", 5, 3.0, 8.0, 1.0, 1.05, {"carrosserie": "auto_blanc"}], ["benne", 8, 2.0, 7.0, 1.0, 1.0, {"carrosserie": "peint_vert"}],
				["reverbere", 14, 2.5, 6.0, 1.0, 1.1, {}], ["sacs", 26, 1.0, 9.0, 1.0, 1.2, {}], ["barriere", 30, 1.2, 9.0, 1.0, 1.1, {}],
				["barils", 14, 2.0, 12.0, 0.9, 1.1, {}], ["debris", 90, 0.5, 14.0, 1.0, 2.0, {}]]
		"industriel":
			return [["cheminee_usine", 3, 16.0, 30.0, 0.9, 1.2, {}], ["reservoir", 12, 6.0, 26.0, 0.8, 1.4, {}], ["conteneur_3", 34, 5.0, 24.0, 1.0, 1.3, {"carrosserie": "rouille"}],
				["conteneur_3", 14, 4.0, 20.0, 1.0, 1.2, {"carrosserie": "peint_bleu"}], ["fourgon", 5, 3.0, 9.0, 1.0, 1.05, {"carrosserie": "auto_blanc"}],
				["immeuble_2", 10, 16.0, 31.0, 1.0, 1.3, {"brique": "tole"}], ["cuve", 24, 2.0, 12.0, 1.0, 1.5, {}],
				["barils", 40, 1.0, 14.0, 0.9, 1.2, {}], ["pile_caisses", 30, 1.0, 14.0, 0.9, 1.3, {}],
				["barriere", 24, 1.2, 10.0, 1.0, 1.1, {}],
				["debris", 70, 0.5, 14.0, 1.0, 2.0, {}]]
		"nid":
			return [["spire", 90, 3.5, 31.0, 0.8, 2.4, {}], ["organe_1", 60, 1.5, 24.0, 0.8, 2.2, {}],
				["champignons", 140, 0.5, 18.0, 1.0, 3.0, {}], ["falaise", 14, 22.0, 31.0, 1.4, 2.6, {"roche": "chair_sombre"}]]
		"fosse":
			return [["cristal_geant", 40, 4.0, 31.0, 0.7, 2.2, {}], ["bloc_glace", 70, 2.0, 22.0, 0.8, 2.0, {}],
				["falaise", 26, 14.0, 31.0, 1.2, 2.8, {"roche": "glace"}], ["neige_tas", 60, 0.8, 16.0, 1.0, 2.4, {}]]
	return [["reservoir", 8, 6.0, 22.0, 0.9, 1.3, {}], ["conteneur_3", 20, 3.0, 16.0, 1.0, 1.2, {"carrosserie": "peint_vert"}],
		["immeuble_2", 10, 14.0, 30.0, 1.0, 1.2, {}]]


static func horizon(parent: Node3D, carte: Dictionary, biome: String, terrain: RefCounted) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 131
	var mini := Vector2(-C / 2.0, -C / 2.0)
	var maxi_ := Vector2((carte["w"] - 0.5) * C, (carte["h"] - 0.5) * C)
	var pris: Array[Vector3] = [] # x, z, rayon des grandes pièces
	if biome != "base": # le nez et les rotors du transport dépassent au sud de la carte
		var axe: float = ((carte["w"] / 20) * 10 + 4.5) * C
		pris.append_array([Vector3(axe, maxi_.y + 1.5, 5.5), Vector3(axe - 6.0, maxi_.y + 1.7, 2.6), Vector3(axe + 6.0, maxi_.y + 1.7, 2.6)])
	for d: Array in _horizon(biome):
		var places: Array = []
		var grand: float = {"chalet": 3.4, "immeuble_1": 3.6, "immeuble_2": 3.2, "tour": 5.4, "cheminee_usine": 2.6, "reservoir": 2.2, "falaise": 3.5,
			"conteneur_3": 2.4, "citadine": 1.6, "fourgon": 2.2, "benne": 0.9}.get(d[0], 0.5)
		var essais := 0
		while places.size() < d[1] and essais < d[1] * 12:
			essais += 1
			var x := rng.randf_range(mini.x - d[3], maxi_.x + d[3])
			var z := rng.randf_range(mini.y - d[3], maxi_.y + d[3])
			var dehors := Vector2(maxf(0.0, maxf(mini.x - x, x - maxi_.x)), maxf(0.0, maxf(mini.y - z, z - maxi_.y)))
			var ecart := dehors.length()
			if ecart < d[2] or ecart > d[3]:
				continue
			var echelle := rng.randf_range(d[4], d[5])
			var r: float = grand * echelle
			if ecart < d[2] + r * 0.5 or pris.any(func(q: Vector3) -> bool: return Vector2(q.x - x, q.y - z).length() < q.z + r * 0.6):
				continue
			if grand > 0.6:
				pris.append(Vector3(x, z, r))
			var lacet := rng.randf() * TAU
			if d[0] in ["immeuble_1", "immeuble_2", "tour", "chalet", "conteneur_3", "citadine", "fourgon", "benne"]:
				lacet = rng.randi() % 4 * PI / 2.0 + rng.randf_range(-0.06, 0.06)
			var y: float = terrain.hauteur_dehors(x, z) - (0.3 if d[0] == "falaise" else 0.02)
			places.append(Transform3D(Basis(Vector3.UP, lacet).scaled(Vector3.ONE * echelle), Vector3(x, y, z)))
		# Le menu décor du lointain ne projette pas d'ombre : elle coûte plus qu'elle ne se voit.
		var menu: bool = d[0] in ["debris", "barriere", "barils", "pile_caisses", "cailloux_sable", "touffe",
			"touffe_haute", "fougere"]
		_semer(parent, d[0], d[6], places, biome != "base" and not menu)
