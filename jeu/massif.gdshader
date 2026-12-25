// Parois du nid (chair, nervures lumineuses) et de la Fosse (glace profonde).
// Couleur de sommet : r ombrage, g hauteur (0 au sol, 1 en haut), b plein sommet.
shader_type spatial;

uniform sampler2D couleurs : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 teinte : source_color = vec3(1.0);
uniform vec3 lueur : source_color = vec3(0.3, 0.9, 1.0);
uniform vec3 bordure : source_color = vec3(0.4, 0.2, 0.9);
uniform float eclat = 1.0;
uniform float echelle = 0.45;
uniform float glace = 0.0;

#include "res://jeu/surface.gdshaderinc"

varying vec3 monde;
varying vec3 axe;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	axe = NORMAL;
}

void fragment() {
	vec3 a = normalize(axe);
	vec3 w = pow(abs(a), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 s = sign(a);
	vec3 q = monde * echelle;
	// Le motif s'étire en hauteur sur les flancs : on lit des muscles, ou des strates de glace.
	vec2 ux = vec2(-q.z * s.x, -q.y * 0.55);
	vec2 uy = vec2(q.x, q.z * s.y) * 0.8;
	vec2 uz = vec2(q.x * s.z, -q.y * 0.55);
	vec3 c = texture(couleurs, ux).rgb * w.x + texture(couleurs, uy).rgb * w.y + texture(couleurs, uz).rgb * w.z;
	vec3 o = texture(surface, ux).rgb * w.x + texture(surface, uy).rgb * w.y + texture(surface, uz).rgb * w.z;
	vec2 tx = texture(relief, ux).xy * 2.0 - 1.0;
	vec2 ty = texture(relief, uy).xy * 2.0 - 1.0;
	vec2 tz = texture(relief, uz).xy * 2.0 - 1.0;
	vec3 n = vec3(0.0, tx.y, -tx.x * s.x) * w.x + vec3(ty.x, 0.0, -ty.y * s.y) * w.y + vec3(tz.x * s.z, tz.y, 0.0) * w.z;
	vec3 nm = normalize(a + n * 1.1);
	vec3 g = texture(bruit, monde.xz * 0.11 + monde.y * vec2(0.05, 0.08)).rgb;
	float gris = dot(c, vec3(0.3, 0.59, 0.11));
	c = mix(vec3(gris), c, mix(0.30, 0.9, glace)) * teinte * (0.7 + 0.6 * g.b);
	c *= COLOR.r;
	float r = mix(mix(0.72, 0.36, smoothstep(0.52, 0.66, g.r)) + 0.15 * COLOR.b, clamp(o.g * 0.35, 0.05, 1.0), glace);
	float m = 0.0;
	float brillance;
	vivre(monde, nm, TIME, c, r, m, brillance);
	float bord = pow(1.0 - clamp(dot(normalize(mat3(VIEW_MATRIX) * nm), VIEW), 0.0, 1.0), 3.0);
	// Nervures : lignes de niveau d'un bruit étiré, qui battent en remontant la paroi.
	vec2 plan = vec2(monde.x + monde.z * 0.7, monde.y * 0.35 + monde.z * 0.3);
	float veine = abs(texture(bruit, plan * 0.10 + (g.rg - 0.5) * 0.12).r - 0.5);
	float ligne = exp(-veine * mix(95.0, 60.0, glace)) * smoothstep(0.40, 0.60, texture(bruit, monde.xz * 0.043).g);
	float flanc = (1.0 - COLOR.b) * (1.0 - smoothstep(0.35, 1.0, COLOR.g));
	float pouls = 0.65 + 0.35 * sin(TIME * 1.7 - monde.y * 2.2 + g.r * 9.0);
	EMISSION = lueur * ligne * flanc * pouls * eclat + bordure * bord * (0.25 + 0.75 * COLOR.g) * COLOR.r * mix(0.10, 0.16, glace);
	ALBEDO = c;
	NORMAL = normalize(mat3(VIEW_MATRIX) * nm);
	ROUGHNESS = r;
	SPECULAR = brillance;
	AO = o.r;
	AO_LIGHT_AFFECT = 0.4;
}
