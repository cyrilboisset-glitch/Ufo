// Chair d'Arrivant : veines lumineuses qui pulsent, liseré, dissolution à la mort.
shader_type spatial;

uniform vec4 couleur : source_color = vec4(0.2, 0.7, 0.8, 1.0);
uniform vec4 lueur : source_color = vec4(0.2, 0.9, 1.0, 1.0);
uniform float eclat = 0.5;
uniform float rugosite = 0.3;
uniform float metal = 0.0;
uniform float veines = 1.0;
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
	float pouls = 0.5 + 0.5 * sin(TIME * 2.4 + pos_locale.y * 3.5);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float m = texture(bruit, uv * 2.6 + vec2(TIME * 0.02, 0.0)).g;
	float veine = smoothstep(0.045, 0.0, abs(m - 0.5)) * veines;
	float tache = texture(bruit, uv * 0.9 + 0.31).b;
	ALBEDO = couleur.rgb * (0.65 + 0.7 * tache) * COLOR.rgb;
	ROUGHNESS = rugosite;
	METALLIC = metal;
	SPECULAR = 0.7;
	EMISSION = lueur.rgb * (eclat * (0.05 + veine * (0.5 + pouls) + fresnel * 0.9) * COLOR.r + bord * 8.0);
}
