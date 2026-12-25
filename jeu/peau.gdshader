// Peau des visages : teint, poils peints, grain, et lumière qui diffuse sous la surface.
shader_type spatial;
render_mode cull_back;

uniform sampler2D couleurs : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D surface : filter_linear_mipmap, repeat_disable;
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 teint : source_color = vec3(0.85, 0.65, 0.52);
uniform vec3 poils : source_color = vec3(0.12, 0.08, 0.05);
uniform float crane : hint_range(0.0, 1.0) = 1.0; // cheveux ras peints sur le crâne
uniform float barbe = 0.4; // barbe naissante (0 à 1), ou dessous d'une vraie barbe (2,5)
uniform float force_grain = 0.8;

varying vec3 zones;
varying float fin;

void vertex() {
	zones = COLOR.rgb;
}

void fragment() {
	vec4 a = texture(couleurs, UV);
	vec3 o = texture(surface, UV).rgb;
	vec3 g = texture(grain, UV * vec2(17.0, 15.0)).rgb;
	vec3 peau = a.rgb * 1.25 * teint;
	// Une peau foncée garde des rougeurs, mais moins de contraste.
	peau *= mix(vec3(1.0), vec3(g.b * 0.35 + 0.72), force_grain);
	float poil = clamp(max(a.a * mix(crane, barbe, zones.r), smoothstep(0.06, 0.72, o.b)), 0.0, 0.96);
	ALBEDO = mix(peau, poils * 0.55 + peau * 0.06, poil);
	vec3 n = texture(relief, UV).xyz;
	n.xy += (g.xy - 0.5) * force_grain * (1.0 - poil);
	NORMAL_MAP = n;
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = clamp(o.g + poil * 0.15, 0.1, 1.0);
	SPECULAR = 0.36;
	AO = o.r;
	AO_LIGHT_AFFECT = 0.35;
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	SSS_STRENGTH = 0.22;
#endif
	fin = zones.g;
}

float ggx(float nh, float nl, float nv, float vh, float r) {
	float a = r * r;
	float d = nh * nh * (a * a - 1.0) + 1.0;
	float k = a * 0.5;
	float vis = 0.25 / ((nl * (1.0 - k) + k) * (nv * (1.0 - k) + k));
	return a * a / (PI * d * d) * vis * (0.028 + 0.972 * pow(1.0 - vh, 5.0));
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	// Le rouge pénètre plus loin : passage doux et chaud vers l'ombre.
	vec3 w = vec3(0.26, 0.12, 0.08);
	vec3 d = max((vec3(nl) + w) / ((1.0 + w) * (1.0 + w)), vec3(0.0));
	DIFFUSE_LIGHT += d * ATTENUATION * LIGHT_COLOR / PI;
	// Oreilles et ailes du nez, à contre-jour.
	float contre = pow(max(dot(VIEW, -normalize(LIGHT + NORMAL * 0.35)), 0.0), 3.0);
	DIFFUSE_LIGHT += vec3(0.75, 0.16, 0.07) * contre * fin * ATTENUATION * LIGHT_COLOR / PI;
	if (nl > 0.0) {
		vec3 h = normalize(LIGHT + VIEW);
		float nh = max(dot(NORMAL, h), 0.0);
		float nv = max(dot(NORMAL, VIEW), 0.05);
		float vh = max(dot(VIEW, h), 0.0);
		float s = ggx(nh, nl, nv, vh, ROUGHNESS) * 0.75 + ggx(nh, nl, nv, vh, ROUGHNESS * 0.62) * 0.35;
		SPECULAR_LIGHT += s * nl * ATTENUATION * LIGHT_COLOR * SPECULAR_AMOUNT;
	}
}
