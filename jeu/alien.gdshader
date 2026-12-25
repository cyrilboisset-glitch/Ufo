// Chair d'Arrivant : modèle cuit (couleur, relief, état), lueurs incrustées qui pulsent,
// lumière qui traverse les bords fins, dissolution à la mort.
shader_type spatial;

uniform sampler2D couleurs : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D surface : filter_linear_mipmap_anisotropic; // occlusion, rugosité, lueur
uniform vec4 lueur : source_color = vec4(0.2, 0.9, 1.0, 1.0);
uniform float eclat = 2.2;
uniform float dissolution : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform sampler2D pores : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable; // grain fin, vu de près
uniform float irise = 1.0; // reflets changeants de la chitine, comme un scarabée

varying vec3 pos_locale;

void vertex() {
	pos_locale = VERTEX;
}

void fragment() {
	vec2 uv = pos_locale.xy + pos_locale.z * vec2(0.73, 0.41);
	float n = texture(bruit, uv * 1.3).r;
	if (n < dissolution) {
		discard;
	}
	float bord = dissolution > 0.0 ? smoothstep(0.1, 0.0, n - dissolution) : 0.0;
	vec3 etat = texture(surface, UV).rgb;
	vec3 teinte = texture(couleurs, UV).rgb;
	// Couleur plus franche : la lumière froide des nuits la ternit.
	teinte = max(mix(vec3(dot(teinte, vec3(0.3, 0.6, 0.1))), teinte, 1.4), vec3(0.0)) * 0.92;
	// Une onde remonte le corps ; elle ne s'éteint jamais tout à fait.
	float onde = 0.62 + 0.38 * sin(TIME * 1.9 - pos_locale.y * 4.5);
	float grain = 0.75 + 0.5 * texture(bruit, uv * 2.1 + vec2(0.0, TIME * 0.03)).g;
	// De loin, les traits fins se diluent dans l'image réduite : on compense pour qu'ils restent visibles.
	vec2 pas = fwidth(UV) * vec2(textureSize(surface, 0));
	float loin = clamp(log2(max(max(pas.x, pas.y), 1.0)) / 3.0, 0.0, 1.0);
	float eclairage = pow(etat.b, mix(3.0, 1.7, loin)) * (1.0 + 0.5 * loin) * onde * grain;
	vec2 grain_fin = texture(pores, UV * 14.0).rg * 2.0 - 1.0;
	vec3 creux = texture(relief, UV).rgb;
	creux.rg += grain_fin * 0.10 * (1.0 - etat.b);
	NORMAL_MAP = creux;
	// La chitine se reconnaît à sa surface lisse et sombre : elle prend des reflets irisés.
	float sombre = 1.0 - smoothstep(0.03, 0.16, dot(teinte, vec3(0.3, 0.6, 0.1)));
	float lisse = 1.0 - smoothstep(0.26, 0.44, etat.g);
	float coque = lisse * sombre * irise * (1.0 - etat.b);
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 arc = 0.5 + 0.5 * cos(6.2832 * (face * 0.9 + n * 0.25 + vec3(0.02, 0.36, 0.62)));
	arc = mix(arc, lueur.rgb, 0.45);
	// Les reflets restent un voile : la teinte peinte (tranches claires, creux sombres) doit se lire.
	ALBEDO = mix(teinte * (1.0 - 0.7 * etat.b), teinte * 0.55 + arc * 0.10, coque * 0.6);
	METALLIC = coque * 0.55;
	AO = etat.r;
	AO_LIGHT_AFFECT = 0.6;
	ROUGHNESS = etat.g;
	SPECULAR = 0.55;
	RIM = 0.16;
	RIM_TINT = 0.6;
	BACKLIGHT = teinte * 0.30 * (1.0 - coque);
	EMISSION = lueur.rgb * (eclairage * eclat + bord * 8.0);
}
