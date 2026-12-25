## Icônes de l'interface, dessinées au trait (SVG de 24 × 24) et rendues à la taille voulue.
extends RefCounted

const TRAIT := '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24" fill="none" stroke="#fff" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">%s</svg>'

const DESSINS := {
	"case_vide": '<path d="M4 4h13l3 3v13H4z"/>',
	"case_cochee": '<path d="M4 4h13l3 3v13H4zM8 12.2l3 3 5.5-6.4"/>',
	# Combat.
	"accroupir": '<circle cx="9" cy="6" r="2.2"/><path d="M9 9.5 7.5 14l5 1.2-.8 4.8M7.5 14 5 20M9.3 10.5l4.7 2.3 4-1.6M18.5 4v5m-2-2 2 2 2-2"/>',
	"debout": '<circle cx="9" cy="4.5" r="2.2"/><path d="M9 8v6l-2.5 6.5M9 14l2.5 6.5M9 9.5l5 2.5M18.5 11V5m-2 2 2-2 2 2"/>',
	"recharger": '<path d="M8 21V9.5L10 7h4l2 2.5V21zM8 13h8M8 17h8M12 7V3"/>',
	"tourner": '<path d="M4.5 12a7.5 7.5 0 0 1 13-5.1M19.5 12a7.5 7.5 0 0 1-13 5.1M18 3v4h-4M6 21v-4h4"/>',
	"grenade": '<circle cx="11" cy="14.5" r="6"/><path d="M9 8.7V6h4v2.7M13 6h3l2.5 3.5M7 6h2M5.5 13h11M8.5 9.3v10.4M13.5 9.3v10.4"/>',
	"fumigene": '<path d="M7 21v-8h6v8zM8.5 13v-2.5h3V13M7 17h6M12 8c-1.5-2 .5-3.5 2-3 .5-2 3.5-2 4 0 2 0 2.5 3 .5 3.6-.5 1.4-2.5 1.4-3.2.4-1 .8-2.7.4-3.300-1z"/>',
	"fusee": '<path d="m6 20 5.500-9M12 5v2.500M12 14.500V17M16.500 6.500l-1.700 1.800M18 11h-2.500M16.500 15.500l-1.700-1.800M7.500 6.500l1.700 1.800M6 11h2.500"/><circle cx="12" cy="11" r="1.600"/>',
	"trousse": '<path d="M3.500 8h17v12h-17zM9 8V5h6v3M12 11v6M9 14h6"/>',
	"detecteur": '<path d="M12 20a1.200 1.200 0 1 0 0-.01M7.800 15.500a6 6 0 0 1 8.400 0M5 12.300a10 10 0 0 1 14 0M2.500 9a13.600 13.600 0 0 1 19 0"/>',
	"matraque": '<path d="m4 20 3.500-3.500M7.500 16.500 17 7M9 18l9.500-9.500L15.500 5.500 6 15zM19 2.500l-1 2.500 2.500.5-1.500 2.500"/>',
	"breche": '<path d="M4 5h16v6H4zM4 11h7l-2 3 3 1-2 5H4zM20 11h-5l1.500 3.500-2 1.500 1.500 4h4zM9.500 5v6M15 5v6"/>',
	"ramasser": '<path d="M12 3v10M8 9.500l4 4 4-4M4 15v5h16v-5"/>',
	"suivant": '<circle cx="8" cy="7" r="2.600"/><path d="M3 19c0-4 2-6.500 5-6.500 1.500 0 2.800.6 3.700 1.700M14 18h7M18 14.500l3.500 3.500-3.500 3.500"/>',
	"evacuer": '<path d="M12 3v11M8 7l4-4 4 4M5 12l-2 8h18l-2-8"/>',
	"fin": '<path d="M7 3h10M7 21h10M8 3v3.500c0 2.500 4 3.500 4 5.500s-4 3-4 5.500V21M16 3v3.500c0 2.500-4 3.500-4 5.500s4 3 4 5.500V21"/>',
	"tir": '<circle cx="12" cy="12" r="7"/><path d="M12 2v6M12 16v6M2 12h6M16 12h6"/>',
	"alien": '<path d="M12 3c-4.500 0-7.500 3-7.500 7.300C4.500 15 9 21 12 21s7.500-6 7.500-10.700C19.500 6 16.500 3 12 3zM7.500 10.500c1.800 0 3.200 1.200 3.500 3-1.900.2-3.400-1-3.500-3zM16.500 10.500c-1.800 0-3.200 1.200-3.500 3 1.900.2 3.400-1 3.500-3z"/>',
	"munitions": '<path d="M5 20v-9l1.700-4L8.400 11v9zM10.300 20v-9l1.700-4 1.700 4v9zM15.600 20v-9l1.700-4 1.700 4v9z"/>',
	"action": '<path d="M13.500 2.500 5 13.500h6l-1 8 8.500-11h-6z"/>',
	"vie": '<path d="M12 20.500C5 15.500 3.500 12 3.500 9a4.500 4.500 0 0 1 8.500-2 4.500 4.500 0 0 1 8.500 2c0 3-1.500 6.500-8.500 11.500z"/>',
	"monter": '<path d="m5 15 7-7 7 7M5 20h14"/>',
	"descendre": '<path d="m5 9 7 7 7-7M5 4h14"/>',
	"gauche": '<path d="M5 12a7 7 0 1 1 2.500 5.400M5 6v6h6"/>',
	"droite": '<path d="M19 12a7 7 0 1 0-2.500 5.400M19 6v6h-6"/>',
	"menu": '<path d="M4 6.500h16M4 12h16M4 17.500h16"/>',
	# Stratégie.
	"globe": '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c3 2.500 4 5.500 4 9s-1 6.500-4 9c-3-2.500-4-5.500-4-9s1-6.500 4-9z"/>',
	"base": '<path d="M3 9.500 12 4l9 5.500M5 9v11h14V9M5 14.500h14M12 9v11"/>',
	"alerte": '<path d="M12 3.500 2.500 20h19zM12 10v4.500M12 17.300v.1"/>',
	"soldats": '<circle cx="9" cy="7.500" r="3"/><path d="M3 20c0-4.500 2.400-7 6-7s6 2.500 6 7M15.500 4.800a3 3 0 0 1 0 5.400M17 13.300c2.500.7 4 3.200 4 6.700"/>',
	"recherche": '<path d="M9.500 3h5M10.500 3v6L5 18.500A1.700 1.700 0 0 0 6.500 21h11a1.700 1.700 0 0 0 1.500-2.500L13.500 9V3M7.500 15h9"/>',
	"fabrication": '<path d="M14.500 6.500a4 4 0 0 1 5-3.800L17 5.200l1.800 1.800 2.500-2.500a4 4 0 0 1-5.300 5L7 18.500a1.800 1.800 0 0 1-2.500-2.500L13.500 7M12 13l5.500 6a1.800 1.800 0 0 0 2.500-2.500L14.500 11"/>',
	"regions": '<path d="M3 6.500 9 4l6 2.500L21 4v13.500L15 20l-6-2.500L3 20zM9 4v13.500M15 6.500V20"/>',
	"encyclopedie": '<path d="M12 6c-2-1.700-5-2-8.500-2v14c3.500 0 6.500.3 8.500 2 2-1.700 5-2 8.500-2V4C17 4 14 4.300 12 6zM12 6v14"/>',
	"pause": '<path d="M8.500 5v14M15.500 5v14" stroke-width="3"/>',
	"vitesse1": '<path d="M8 5l10 7-10 7z"/>',
	"vitesse2": '<path d="M4 6l8 6-8 6zM12 6l8 6-8 6z"/>',
	"vitesse3": '<path d="M2.500 7l6 5-6 5zM8.500 7l6 5-6 5zM14.500 7l6 5-6 5z"/>',
	"fermer": '<path d="m6 6 12 12M18 6 6 18"/>',
	"valider": '<path d="m4.500 12.500 5 5 10-11"/>',
	"retour": '<path d="M10 5l-7 7 7 7M3 12h18"/>',
	"argent": '<ellipse cx="12" cy="6.500" rx="7.500" ry="3"/><path d="M4.500 6.500v5.500c0 1.700 3.400 3 7.500 3s7.500-1.300 7.500-3V6.500M4.500 12v5.500c0 1.700 3.400 3 7.500 3s7.500-1.300 7.500-3V12"/>',
	"plus": '<path d="M12 5v14M5 12h14"/>',
	"reglages": '<path d="M4 7h9M17 7h3M4 17h3M11 17h9"/><circle cx="15" cy="7" r="2"/><circle cx="9" cy="17" r="2"/>',
	"sauver": '<path d="M4 4h13l3 3v13H4zM8 4v5h7V4M7.500 20v-6h9v6"/>',
	"quitter": '<path d="M10 4H5v16h5M9 12h12M17 8l4 4-4 4"/>',
	"jouer": '<path d="M7 4.500 19 12 7 19.500z"/>',
	"scene": '<path d="M3 6h13v12H3zM16 11l5-3v8l-5-3"/>',
}

static var _cache := {}


static func icone(nom: String, taille: int = 22) -> Texture2D:
	if not DESSINS.has(nom):
		return null
	var cle := "%s_%d" % [nom, taille]
	if not _cache.has(cle):
		var i := Image.new()
		i.load_svg_from_string(TRAIT % DESSINS[nom], taille / 24.0)
		_cache[cle] = ImageTexture.create_from_image(i)
	return _cache[cle]
