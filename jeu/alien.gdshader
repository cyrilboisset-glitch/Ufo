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
	// Une onde remonte le corps ; elle ne s'éteint jamais tout à fait.
	float onde = 0.62 + 0.38 * sin(TIME * 1.9 - pos_locale.y * 4.5);
	float grain = 0.75 + 0.5 * texture(bruit, uv * 2.1 + vec2(0.0, TIME * 0.03)).g;
	float eclairage = etat.b * etat.b * onde * grain;
	NORMAL_MAP = texture(relief, UV).rgb;
	ALBEDO = teinte * 0.8 * (1.0 - 0.7 * etat.b);
	AO = etat.r;
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = etat.g;
	SPECULAR = 0.55;
	RIM = 0.12;
	RIM_TINT = 0.6;
	BACKLIGHT = teinte * 0.18;
	EMISSION = lueur.rgb * (eclairage * eclat + bord * 8.0);
}
