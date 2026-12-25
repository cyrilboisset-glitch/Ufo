// Sol continu : les types de sol de la carte se fondent les uns dans les autres,
// avec flaques et ondes sous la pluie.
shader_type spatial;

uniform sampler2DArray albedos : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray normales : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray orms : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D carte : filter_nearest, repeat_disable;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec2 dims = vec2(40.0, 40.0);
uniform float cote = 1.5;
uniform int dehors = 1;
uniform int urbain = 0; // 1 : trottoirs et chaussées ; 2 : dalles de béton
uniform float humide : hint_range(0.0, 1.0) = 0.0;
uniform float gouttes : hint_range(0.0, 1.0) = 0.0; // pluie en cours : ronds dans les flaques
uniform float enneige : hint_range(0.0, 1.0) = 0.0;
uniform float echelles[11];

varying vec3 pos;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

int type_en(ivec2 c) {
	if (c.x < 0 || c.y < 0 || c.x >= int(dims.x) || c.y >= int(dims.y)) {
		return dehors;
	}
	int t = int(texelFetch(carte, c, 0).r * 255.0 + 0.5);
	return t == 0 ? dehors : t;
}

// Planchers et tôles gardent des bords nets.
bool dur(int t) {
	return t == 5 || t == 6 || (urbain == 1 && (t == 9 || t == 4));
}

// Distance (en mètres) au bord de case le plus proche où le sol passe au type voulu.
float bord_vers(vec2 p, int voulu) {
	ivec2 c = ivec2(floor(p + 0.5));
	vec2 l = fract(p + 0.5);
	float d = 9.0;
	if (type_en(c + ivec2(1, 0)) == voulu) { d = min(d, 1.0 - l.x); }
	if (type_en(c + ivec2(-1, 0)) == voulu) { d = min(d, l.x); }
	if (type_en(c + ivec2(0, 1)) == voulu) { d = min(d, 1.0 - l.y); }
	if (type_en(c + ivec2(0, -1)) == voulu) { d = min(d, l.y); }
	if (type_en(c + ivec2(1, 1)) == voulu) { d = min(d, max(1.0 - l.x, 1.0 - l.y)); }
	if (type_en(c + ivec2(-1, 1)) == voulu) { d = min(d, max(l.x, 1.0 - l.y)); }
	if (type_en(c + ivec2(1, -1)) == voulu) { d = min(d, max(1.0 - l.x, l.y)); }
	if (type_en(c + ivec2(-1, -1)) == voulu) { d = min(d, max(l.x, l.y)); }
	return d * cote;
}

// Ronds dans l'eau : un centre par petite case, à des instants différents.
vec2 ondes(vec2 p, float temps) {
	vec2 n = vec2(0.0);
	for (int i = 0; i < 2; i++) {
		vec2 q = p * 2.2 + float(i) * 17.3;
		vec2 c = floor(q);
		float h = fract(sin(dot(c, vec2(127.1, 311.7))) * 43758.5453);
		vec2 centre = c + 0.3 + 0.4 * vec2(h, fract(h * 57.0));
		float age = fract(temps * 1.1 + h);
		vec2 d = q - centre;
		float r = length(d);
		float anneau = sin((r - age * 0.45) * 40.0) * exp(-pow((r - age * 0.45) * 12.0, 2.0)) * (1.0 - age);
		n += normalize(d + 0.0001) * anneau;
	}
	return n;
}

void fragment() {
	vec2 p = pos.xz / cote;
	vec3 b = texture(bruit, pos.xz * 0.09).rgb;
	int types[5] = int[](0, 0, 0, 0, 0);
	float poids[5] = float[](0.0, 0.0, 0.0, 0.0, 0.0);
	int proche = type_en(ivec2(floor(p + 0.5)));
	if (dur(proche)) {
		types[0] = proche;
		poids[0] = 1.0;
	} else {
		vec2 w = p + (texture(bruit, pos.xz * 0.23).rg - 0.5) * 0.9;
		ivec2 c = ivec2(floor(w));
		vec2 f = smoothstep(0.3, 0.7, fract(w));
		types[0] = type_en(c);
		types[1] = type_en(c + ivec2(1, 0));
		types[2] = type_en(c + ivec2(0, 1));
		types[3] = type_en(c + ivec2(1, 1));
		poids[0] = (1.0 - f.x) * (1.0 - f.y);
		poids[1] = f.x * (1.0 - f.y);
		poids[2] = (1.0 - f.x) * f.y;
		poids[3] = f.x * f.y;
		for (int i = 0; i < 4; i++) {
			if (dur(types[i])) {
				types[i] = proche;
			}
		}
	}
	// Variantes : terre dans l'herbe, pierres dans le sable, neige sur la route.
	float grand = texture(bruit, pos.xz * 0.031).b;
	int variante = 0;
	float part = 0.0;
	if (proche == 1) {
		variante = 10;
		part = smoothstep(0.52, 0.66, grand);
	} else if (proche == 3) {
		variante = 11;
		part = smoothstep(0.68, 0.78, grand) * 0.6;
	} else if (proche == 8) {
		variante = 2;
		part = smoothstep(0.55, 0.68, grand);
	} else if (proche == 4 && enneige > 0.0) {
		variante = 2;
		part = smoothstep(0.66 - enneige * 0.3, 0.72, texture(bruit, pos.xz * 0.11).g);
	}
	if (part > 0.001) {
		types[4] = variante;
		poids[4] = part * 1.6;
	}
	for (int i = 1; i < 5; i++) {
		for (int j = 0; j < i; j++) {
			if (types[i] == types[j] && poids[i] > 0.0) {
				poids[j] += poids[i];
				poids[i] = 0.0;
			}
		}
	}

	vec4 couleurs[5];
	vec2 uvs[5];
	float maxi = 0.0;
	float hauteurs[5];
	for (int i = 0; i < 5; i++) {
		hauteurs[i] = -10.0;
		if (poids[i] > 0.001) {
			int couche = types[i] - 1;
			uvs[i] = pos.xz / echelles[couche];
			couleurs[i] = texture(albedos, vec3(uvs[i], float(couche)));
			hauteurs[i] = couleurs[i].a * 0.6 + poids[i] * 1.4;
			maxi = max(maxi, hauteurs[i]);
		}
	}
	vec3 couleur = vec3(0.0);
	vec3 normale = vec3(0.0);
	vec3 orm = vec3(0.0);
	float total = 0.0;
	int principal = proche;
	float meilleur = 0.0;
	for (int i = 0; i < 5; i++) {
		float k = max(hauteurs[i] - maxi + 0.25, 0.0);
		if (k > 0.0) {
			int couche = types[i] - 1;
			couleur += couleurs[i].rgb * k;
			normale += texture(normales, vec3(uvs[i], float(couche))).rgb * k;
			orm += texture(orms, vec3(uvs[i], float(couche))).rgb * k;
			total += k;
			if (k > meilleur) {
				meilleur = k;
				principal = types[i];
			}
		}
	}
	couleur /= total;
	normale /= total;
	orm /= total;
	vec3 lueur = vec3(0.0);
	if (principal == 7) {
		// Chair du nid : terne, humide, les veines ne luisent que par endroits.
		float gris = dot(couleur, vec3(0.3, 0.59, 0.11));
		float eveil = smoothstep(0.5, 0.75, texture(bruit, pos.xz * 0.05).g);
		float nervure = smoothstep(0.16, 0.42, couleur.b) * eveil;
		// Membrane plus claire que les parois : on voit d'un coup d'œil où l'on peut marcher.
		couleur = mix(mix(vec3(gris), couleur, 0.22) * vec3(1.35, 1.02, 1.0), couleur * 0.8, eveil * 0.30);
		lueur = vec3(0.16, 0.62, 0.72) * nervure * (0.55 + 0.45 * sin(TIME * 1.3 + pos.x * 0.7 + pos.z * 0.4 + b.r * 6.0));
		orm.g = mix(0.82, 0.34, smoothstep(0.58, 0.66, texture(bruit, pos.xz * 0.07 + 0.4).r)); // mat, avec des plaques humides
	}
	if (principal == 3) {
		// Rides du vent par bancs, croûtes pâles et creux caillouteux plus sombres.
		vec2 v = vec2(0.86, 0.51);
		float banc = smoothstep(0.44, 0.60, texture(bruit, pos.xz * 0.037 + 0.17).g);
		float onde = dot(pos.xz, v) * 15.0 + (texture(bruit, pos.xz * 0.06).r - 0.5) * 34.0;
		float fin = 1.0 - smoothstep(0.10, 0.5, fwidth(onde) * 0.32);
		normale.xy += v * cos(onde) * 0.16 * banc * fin;
		couleur *= 1.0 + 0.10 * sin(onde) * banc * fin;
		float croute = smoothstep(0.50, 0.66, texture(bruit, pos.xz * 0.021 + 0.6).b);
		float gris3 = dot(couleur, vec3(0.3, 0.59, 0.11));
		couleur = mix(couleur, mix(vec3(gris3), couleur, 0.45) * vec3(1.28, 1.20, 1.10), croute * 0.8);
	}
	// Grandes nuances pour casser la répétition.
	couleur *= 0.78 + 0.44 * b.b;

	float rugosite = orm.g;
	if (urbain > 0 && principal == 9) {
		// Dalles : joints creusés, ton propre à chaque dalle.
		float pas = urbain == 1 ? 0.75 : 3.0;
		vec2 q = pos.xz / pas + vec2(0.5 * floor(pos.z / pas) * (urbain == 1 ? 1.0 : 0.0), 0.0);
		vec2 dalle = floor(q);
		vec2 l = (0.5 - abs(fract(q) - 0.5)) * pas;
		float net = fwidth(pos.x) + fwidth(pos.z);
		float joint = 1.0 - smoothstep(0.010, 0.022 + net, min(l.x, l.y));
		float ton = fract(sin(dot(dalle, vec2(12.99, 78.23))) * 43758.5);
		couleur *= (0.90 + 0.16 * ton) * (1.0 - 0.38 * joint);
		// Usure et coulures : la répétition se perd.
		couleur *= 0.72 + 0.5 * smoothstep(0.25, 0.75, texture(bruit, pos.xz * 0.17 + 0.6).g);
		rugosite = mix(rugosite, 0.95, joint);
		if (urbain == 1) {
			// Bordure de granit, puis caniveau sombre côté chaussée.
			float d = bord_vers(p, 4);
			float bordure = 1.0 - smoothstep(0.17, 0.18 + net, d);
			float coupe = 1.0 - smoothstep(0.008, 0.02 + net, abs(fract((pos.x + pos.z) / 1.0) - 0.5));
			couleur = mix(couleur, vec3(0.36, 0.36, 0.37) * (0.8 + 0.4 * b.r) * (1.0 - 0.4 * coupe), bordure);
			couleur *= 1.0 - 0.6 * (1.0 - smoothstep(0.015, 0.03 + net, abs(d - 0.18)));
		}
	} else if (urbain == 1 && principal == 4) {
		float d = bord_vers(p, 9);
		couleur *= 1.0 - 0.45 * (1.0 - smoothstep(0.02, 0.30, d));
		// Ligne médiane usée.
		ivec2 c = ivec2(floor(p + 0.5));
		int marque = c.x < 0 || c.y < 0 || c.x >= int(dims.x) || c.y >= int(dims.y) ? 0
				: int(texelFetch(carte, c, 0).g * 255.0 + 0.5);
		// Rustines de bitume, plus lisses et plus sombres.
		vec2 carre = floor(pos.xz / 3.7 + 0.3);
		float sort = fract(sin(dot(carre, vec2(41.3, 289.1))) * 43758.5);
		if (sort < 0.30) {
			vec2 r = abs(fract(pos.xz / 3.7 + 0.3) - vec2(0.5, 0.42 + sort)) - vec2(0.10 + sort * 0.7, 0.30 - sort * 0.4);
			float bordr = max(r.x, r.y) * 3.7 + (b.r - 0.5) * 0.06;
			float dans = 1.0 - smoothstep(0.0, 0.03, bordr);
			couleur *= mix(1.0, 0.70 + 0.2 * b.g, dans);
			couleur *= 1.0 - 0.55 * (1.0 - smoothstep(0.02, 0.05, abs(bordr)));
			rugosite *= mix(1.0, 0.86, dans);
		}
		if (marque > 2) {
			// Passage piéton : bandes épaisses, écaillées par les pneus.
			vec2 l = marque == 3 ? vec2(pos.x, pos.z) : vec2(pos.z, pos.x);
			float bande = 1.0 - smoothstep(0.24, 0.26, abs(fract(l.y / 0.98) - 0.5) * 0.98);
			bande *= 0.35 + 0.65 * smoothstep(0.32, 0.56, texture(bruit, pos.xz * 0.45).r + 0.1);
			couleur = mix(couleur, vec3(0.66, 0.65, 0.61), bande * 0.85);
			rugosite = mix(rugosite, 0.6, bande * 0.5);
		} else if (marque > 0) {
			vec2 l = marque == 1 ? vec2(pos.x, (fract(p.y + 0.5) - 0.5) * cote) : vec2(pos.z, (fract(p.x + 0.5) - 0.5) * cote);
			float trait = (1.0 - smoothstep(0.055, 0.07, abs(l.y))) * step(fract(l.x / 3.4), 0.5);
			trait *= smoothstep(0.30, 0.52, texture(bruit, pos.xz * 0.6).r + 0.12);
			couleur = mix(couleur, vec3(0.62, 0.61, 0.56), trait * 0.8);
		}
	}
	if (urbain > 0 && (principal == 4 || principal == 9)) {
		// Fissures : lignes de niveau d'un bruit large, brisées par un bruit fin.
		vec2 q = pos.xz * 0.11 + (texture(bruit, pos.xz * 0.5).rg - 0.5) * 0.09;
		float veine = abs(texture(bruit, q + 0.21).r - 0.5);
		float net = fwidth(veine);
		float fissure = (1.0 - smoothstep(0.004, 0.009 + net, veine)) * smoothstep(0.45, 0.62, b.g);
		couleur *= 1.0 - 0.6 * fissure;
	}
	float metallique = orm.b;
	float flaque = 0.0;
	if (humide > 0.0 && principal != 5 && principal != 6 && principal != 2 && (gouttes > 0.0 || principal == 4 || principal == 9)) {
		float creux = texture(bruit, pos.xz * 0.047 + 0.37).r;
		float seuil = 0.56 + (1.0 - humide) * 0.10;
		flaque = smoothstep(seuil, seuil + 0.05, creux) * (principal == 1 ? 0.6 : 1.0);
		couleur *= mix(1.0, 0.68, humide);
		rugosite = mix(rugosite, rugosite * (principal == 1 ? 0.8 : principal == 10 ? 1.0 : 0.5), humide);
		couleur *= mix(1.0, 0.45, flaque);
		rugosite = mix(rugosite, 0.17, flaque);
		normale = mix(normale, vec3(0.5, 0.5, 1.0), flaque);
		if (flaque > 0.05 && gouttes > 0.0) {
			normale.xy += ondes(pos.xz, TIME) * 0.12 * flaque;
		}
	}

	EMISSION = lueur;
	ALBEDO = couleur;
	ROUGHNESS = max(rugosite, principal == 8 ? 0.30 : 0.14); // jamais de miroir : la lune éblouirait
	METALLIC = metallique;
	SPECULAR = mix(0.5, 0.45, flaque);
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.35;
	NORMAL_MAP = normale;
	NORMAL_MAP_DEPTH = 1.0;
}
