// Membranes translucides.
shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_disabled;

uniform vec4 couleur : source_color = vec4(0.4, 0.3, 0.6, 0.5);
uniform vec4 lueur : source_color = vec4(0.7, 0.4, 1.0, 1.0);
uniform float dissolution : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;

varying vec3 pos_locale;

void vertex() {
	pos_locale = VERTEX;
	float onde = sin(TIME * 3.0 + VERTEX.y * 9.0 + VERTEX.x * 7.0) * 0.012;
	VERTEX += NORMAL * onde;
}

void fragment() {
	vec2 uv = pos_locale.xy + pos_locale.z * vec2(0.73, 0.41);
	if (texture(bruit, uv * 1.3).r < dissolution) {
		discard;
	}
	float fresnel = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.0);
	float m = texture(bruit, uv * 3.1).g;
	float nervure = smoothstep(0.035, 0.0, abs(m - 0.5));
	ALBEDO = couleur.rgb * COLOR.rgb;
	ALPHA = clamp(couleur.a + fresnel * 0.4 + nervure * 0.3, 0.0, 1.0);
	ROUGHNESS = 0.15;
	EMISSION = lueur.rgb * (0.06 + nervure * 0.7 + fresnel * 0.6);
}
