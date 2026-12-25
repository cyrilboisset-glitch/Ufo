// Objets scannés : textures photographiées posées selon leur dépliage, puis vie des surfaces.
shader_type spatial;

uniform sampler2D couleurs : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float metal = 0.0;

#include "res://jeu/surface.gdshaderinc"

varying vec3 monde;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 c = texture(couleurs, UV).rgb;
	vec3 o = texture(surface, UV).rgb;
	vec2 t = texture(relief, UV).xy * 2.0 - 1.0;
	vec3 nv = normalize(TANGENT * t.x + BINORMAL * t.y + NORMAL);
	vec3 nm = mat3(INV_VIEW_MATRIX) * nv;
	float r = o.g, m = metal * o.b, brillance;
	vivre(monde, nm, TIME, c, r, m, brillance);
	ALBEDO = c;
	NORMAL = nv;
	ROUGHNESS = r;
	METALLIC = m;
	SPECULAR = brillance;
	AO = o.r;
	AO_LIGHT_AFFECT = 0.3;
}
