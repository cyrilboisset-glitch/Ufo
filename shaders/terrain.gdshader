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
uniform float humide : hint_range(0.0, 1.0) = 0.0;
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
	return t == 5 || t == 6;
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
	// Grandes nuances pour casser la répétition.
	couleur *= 0.78 + 0.44 * b.b;

	float rugosite = orm.g;
	float metallique = orm.b;
	float flaque = 0.0;
	if (humide > 0.0 && !dur(principal) && principal != 2) {
		float creux = texture(bruit, pos.xz * 0.047 + 0.37).r;
		flaque = smoothstep(0.56, 0.62, creux) * (principal == 1 ? 0.6 : 1.0);
		couleur *= mix(1.0, 0.68, humide);
		rugosite = mix(rugosite, rugosite * 0.45, humide);
		couleur *= mix(1.0, 0.45, flaque);
		rugosite = mix(rugosite, 0.03, flaque);
		normale = mix(normale, vec3(0.5, 0.5, 1.0), flaque);
		if (flaque > 0.05) {
			normale.xy += ondes(pos.xz, TIME) * 0.22 * flaque;
		}
	}

	ALBEDO = couleur;
	ROUGHNESS = rugosite;
	METALLIC = metallique;
	SPECULAR = mix(0.5, 0.75, flaque);
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.35;
	NORMAL_MAP = normale;
	NORMAL_MAP_DEPTH = 1.0;
}
