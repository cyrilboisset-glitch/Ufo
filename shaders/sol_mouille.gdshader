// Sol mouillé : pavés sombres et flaques lisses qui reflètent les lumières.
shader_type spatial;

uniform sampler2D bruit_flaques : filter_linear_mipmap, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 teinte = vec3(0.20, 0.21, 0.23);

varying vec3 position_monde;

void vertex() {
	position_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = position_monde.xz;
	float flaque = smoothstep(0.50, 0.58, texture(bruit_flaques, uv * 0.045).r);
	vec3 base = texture(grain, uv * 0.22).rgb * teinte;
	ALBEDO = mix(base, base * 0.35, flaque);
	ROUGHNESS = mix(0.55, 0.03, flaque);
	METALLIC = 0.0;
	SPECULAR = mix(0.5, 0.8, flaque);
	// Ondulations des gouttes, seulement dans les flaques.
	vec2 n_sol = texture(relief, uv * 0.22).rg;
	vec2 n_eau = texture(relief, uv * 0.9 + vec2(TIME * 0.23, TIME * 0.17)).rg;
	NORMAL_MAP = vec3(mix(n_sol, mix(vec2(0.5), n_eau, 0.12), flaque), 1.0);
}
