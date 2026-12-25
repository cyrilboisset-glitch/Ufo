// Tenues et armures : textures cuites, trame du tissu visible de près, neige posée, tissu mouillé.
shader_type spatial;
render_mode cull_disabled; // un col ouvert montre sa doublure, pas le décor

uniform sampler2D couleurs : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D surface : filter_linear_mipmap_anisotropic, repeat_disable; // ombre, rugosité, métal
uniform sampler2D trame : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform vec3 teinte : source_color = vec3(1.0);
uniform float lisere = 0.2;
uniform float neige : hint_range(0.0, 1.0) = 0.0;
uniform float pluie : hint_range(0.0, 1.0) = 0.0;

varying vec3 locale;
varying vec3 dessus;

void vertex() {
	locale = VERTEX;
	dessus = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 e = texture(surface, UV).rgb;
	vec3 c = texture(couleurs, UV).rgb * teinte;
	vec3 n = texture(relief, UV).xyz;
	// Seuls les tissus (mats, sans métal) ont une trame.
	float tissu = smoothstep(0.62, 0.80, e.g) * (1.0 - e.b);
	vec2 t = texture(trame, UV * 30.0).xy - 0.5;
	n.xy += t * tissu * 0.55;
	c *= 1.0 - tissu * 0.35 * smoothstep(0.02, 0.22, length(t));
	float r = e.g;
	float m = e.b;
	if (pluie > 0.0) {
		float eau = pluie * (0.55 + 0.45 * texture(bruit, locale.xy * 1.7 + locale.z).r);
		c *= 1.0 - 0.42 * eau * tissu;
		r = mix(r, r * 0.55, eau);
	}
	if (neige > 0.0) {
		float g = texture(bruit, locale.xz * 5.0).r * 0.6 + texture(bruit, locale.xz * 17.0 + locale.y).g * 0.4;
		vec3 haut = normalize(dessus) * (FRONT_FACING ? 1.0 : -1.0);
		float f = smoothstep(0.80, 1.05, haut.y + (g - 0.5) * 0.9 + (n.y - 0.5) * 0.5) * neige;
		c = mix(c, vec3(0.72, 0.78, 0.86), f);
		r = mix(r, 0.85, f);
		m *= 1.0 - f;
	}
	ALBEDO = c;
	NORMAL_MAP = n;
	AO = e.r;
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = r;
	METALLIC = m;
	RIM = lisere;
	RIM_TINT = 0.4;
}
