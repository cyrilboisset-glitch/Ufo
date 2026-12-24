// Brouillard de guerre : assombrit à l'écran ce que les soldats ne voient pas.
// La position dans le monde est retrouvée à partir de la profondeur.
shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled;

uniform sampler2D profondeur : hint_depth_texture, filter_nearest;
uniform sampler2D carte : filter_linear, repeat_disable;
uniform vec2 dims = vec2(40.0, 40.0);
uniform float niveaux = 1.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float d = texture(profondeur, SCREEN_UV).x;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	bool ciel = d >= 0.99999;
	vec3 ndc = vec3(SCREEN_UV, d) * 2.0 - 1.0;
#else
	bool ciel = d <= 0.000001;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, d);
#endif
	vec4 v = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	vec3 monde = (INV_VIEW_MATRIX * vec4(v.xyz / v.w, 1.0)).xyz;
	vec2 c = monde.xz / 1.5 + 0.5;
	float z = clamp(floor((monde.y + 0.3) / 3.0), 0.0, niveaux - 1.0);
	float ombre = 0.72;
	if (c.x > 0.0 && c.y > 0.0 && c.x < dims.x && c.y < dims.y) {
		vec2 uv = vec2(c.x / dims.x, (clamp(c.y, 0.5, dims.y - 0.5) + z * dims.y) / (dims.y * niveaux));
		ombre = texture(carte, uv).r;
	}
	ALBEDO = vec3(0.002, 0.006, 0.014);
	ALPHA = ciel ? 0.0 : ombre;
}
