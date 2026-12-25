// Œil : iris en retrait derrière une cornée humide, ombre des paupières.
shader_type spatial;

uniform sampler2D dessin : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 iris : source_color = vec3(0.30, 0.19, 0.10);

void fragment() {
	vec2 d = UV - 0.5;
	float r = length(d);
	// La cornée dévie le regard : l'iris paraît enfoncé.
	vec3 v = vec3(dot(VIEW, TANGENT), dot(VIEW, BINORMAL), max(dot(VIEW, NORMAL), 0.25));
	float bombe = 1.0 - smoothstep(0.10, 0.165, r);
	vec4 t = texture(dessin, UV - v.xy / v.z * vec2(1.0, 1.0) * 0.016 * bombe);
	float ombre = mix(0.22, 1.0, smoothstep(0.05, 0.75, COLOR.r));
	vec3 blanc = t.rgb * vec3(0.92, 0.88, 0.85);
	ALBEDO = mix(blanc, t.rgb * iris * 2.6, t.a) * ombre;
	ROUGHNESS = mix(0.16, 0.04, bombe);
	SPECULAR = 0.6;
	AO = ombre;
	AO_LIGHT_AFFECT = 0.5;
}
