// Peau translucide qui pulse ; se dissout à la mort.
shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_back;

uniform vec4 couleur : source_color = vec4(0.2, 0.7, 0.8, 0.6);
uniform vec4 lueur : source_color = vec4(0.2, 0.9, 1.0, 1.0);
uniform float dissolution : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;

varying vec3 pos_locale;

void vertex() {
	pos_locale = VERTEX;
}

void fragment() {
	float n = texture(bruit, pos_locale.xy * 1.3 + pos_locale.z * 0.9).r;
	if (n < dissolution) {
		discard;
	}
	float bord = dissolution > 0.0 ? smoothstep(0.1, 0.0, n - dissolution) : 0.0;
	float pouls = 0.5 + 0.5 * sin(TIME * 2.4 + pos_locale.y * 3.0);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	ALBEDO = couleur.rgb;
	ALPHA = mix(couleur.a, 1.0, fresnel);
	ROUGHNESS = 0.14;
	EMISSION = lueur.rgb * (0.15 + pouls * 0.45 + fresnel * 1.6 + bord * 6.0);
}
