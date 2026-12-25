// Brouillard de guerre : assombrit et refroidit à l'écran ce que les soldats ne voient pas.
// La position dans le monde est retrouvée à partir de la profondeur.
shader_type spatial;
render_mode unshaded, blend_mul, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled;

uniform sampler2D profondeur : hint_depth_texture, filter_nearest;
uniform sampler2D carte : filter_linear, repeat_disable;
uniform vec2 dims = vec2(40.0, 40.0);
uniform float niveaux = 1.0;
uniform float jour = 0.0; // en plein jour, l'invisible reste plus clair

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
	float ombre = 1.0;
	if (c.x > 0.0 && c.y > 0.0 && c.x < dims.x && c.y < dims.y) {
		vec2 uv = vec2(c.x / dims.x, (clamp(c.y, 0.5, dims.y - 0.5) + z * dims.y) / (dims.y * niveaux));
		ombre = texture(carte, uv).r;
	}
	// 0 : vu ; 0,5 : déjà exploré ; 1 : inconnu. L'inconnu reste lisible, froid et sombre.
	vec3 explore = mix(vec3(0.55, 0.62, 0.76), vec3(0.66, 0.72, 0.82), jour);
	vec3 inconnu = mix(vec3(0.26, 0.32, 0.45), vec3(0.38, 0.44, 0.55), jour);
	vec3 connu = mix(vec3(1.0), explore, smoothstep(0.0, 0.5, ombre));
	ALBEDO = ciel ? vec3(1.0) : mix(connu, inconnu, smoothstep(0.5, 1.0, ombre));
}
