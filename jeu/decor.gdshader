// Matières du décor sans dépliage : texture projetée sur trois axes, dans le monde ou sur l'objet.
shader_type spatial;
// OPTIONS

uniform sampler2D couleurs : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 teinte : source_color = vec3(1.0);
uniform float echelle = 0.5; // répétitions par mètre
uniform float rugosite = 1.0;
uniform float metal = 0.0;
uniform float force = 1.0;
uniform bool objet = false;
uniform float ampleur = 0.0; // grandes surfaces : une deuxième échelle casse la répétition

#include "res://jeu/surface.gdshaderinc"

varying vec3 monde;
varying vec3 pos;
varying vec3 axe;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	pos = (objet ? VERTEX : monde) * echelle;
	axe = objet ? NORMAL : normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 a = normalize(axe);
	vec3 w = pow(abs(a), vec3(5.0));
	w /= w.x + w.y + w.z;
	vec3 s = sign(a);
	vec3 c = vec3(0.0), o = vec3(0.0), n = vec3(0.0);
	// Chaque face n'utilise que les projections utiles.
	if (w.x > 0.02) {
		vec2 uv = vec2(-pos.z * s.x, -pos.y);
		c += texture(couleurs, uv).rgb * w.x;
		o += texture(surface, uv).rgb * w.x;
		vec2 t = (texture(relief, uv).xy * 2.0 - 1.0) * force;
		n += vec3(0.0, t.y, -t.x * s.x) * w.x;
	}
	if (w.y > 0.02) {
		vec2 uv = vec2(pos.x, pos.z * s.y);
		c += texture(couleurs, uv).rgb * w.y;
		o += texture(surface, uv).rgb * w.y;
		vec2 t = (texture(relief, uv).xy * 2.0 - 1.0) * force;
		n += vec3(t.x, 0.0, -t.y * s.y) * w.y;
	}
	if (w.z > 0.02) {
		vec2 uv = vec2(pos.x * s.z, -pos.y);
		c += texture(couleurs, uv).rgb * w.z;
		o += texture(surface, uv).rgb * w.z;
		vec2 t = (texture(relief, uv).xy * 2.0 - 1.0) * force;
		n += vec3(t.x * s.z, t.y, 0.0) * w.z;
	}
	float k = 1.0 / (w.x * step(0.02, w.x) + w.y * step(0.02, w.y) + w.z * step(0.02, w.z));
	c *= k;
	if (ampleur > 0.0) {
		vec2 q = (monde.xz + monde.y * vec2(0.6, 0.4)) * echelle;
		vec3 moyenne = textureLod(couleurs, vec2(0.5), 12.0).rgb;
		vec3 g1 = texture(couleurs, mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * q * 0.23).rgb;
		vec3 g2 = texture(couleurs, mat2(vec2(0.28, 0.96), vec2(-0.96, 0.28)) * q * 0.61).rgb;
		vec3 v = (g1 / moyenne) * mix(vec3(1.0), g2 / moyenne, 0.7);
		c = mix(c, moyenne, 0.35 * ampleur) * mix(vec3(1.0), v, 0.85 * ampleur);
		// Veines ocre et froides.
		c *= mix(vec3(1.10, 1.0, 0.88), vec3(0.90, 0.98, 1.10), texture(bruit, monde.xz * 0.035).g);
	}
	c *= teinte * COLOR.rgb;
	o *= k;
	// Relief ajouté à la normale du modèle, dans le même repère que la projection.
	vec3 nv;
	vec3 nm;
	if (objet) {
		nm = normalize(mat3(MODEL_MATRIX) * normalize(a + n * k));
	} else {
		nm = normalize(a + n * k);
	}
	nv = normalize(mat3(VIEW_MATRIX) * nm);
	float r = clamp(o.g * rugosite, 0.03, 1.0);
	float m = metal * o.b;
	float brillance;
	vivre(monde, nm, TIME, c, r, m, brillance);
	ALBEDO = c;
	NORMAL = FRONT_FACING ? nv : -nv;
	ROUGHNESS = r;
	METALLIC = m;
	SPECULAR = brillance;
	AO = o.r;
	AO_LIGHT_AFFECT = 0.3;
#ifdef VERNIS
	// Carrosseries : une couche de vernis sur la peinture, ternie par la saleté et la neige.
	CLEARCOAT = 0.7 * (1.0 - smoothstep(0.55, 0.85, r));
	CLEARCOAT_ROUGHNESS = 0.10;
#endif
}
