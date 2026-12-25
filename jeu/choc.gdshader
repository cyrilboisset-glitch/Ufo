// Onde de choc : une bulle d'air qui déforme ce qu'on voit au travers (ordinateur seulement).
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D ecran : hint_screen_texture, filter_linear, repeat_disable;
uniform float avancement : hint_range(0.0, 1.0) = 0.0;
uniform float force = 0.05;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz),
			INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz), INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r = length(d);
	float rayon = 0.15 + 0.8 * avancement;
	float anneau = exp(-pow((r - rayon) / 0.11, 2.0)) * (1.0 - smoothstep(0.9, 1.0, r));
	float k = anneau * (1.0 - avancement);
	if (k < 0.01) {
		discard;
	}
	ALBEDO = textureLod(ecran, SCREEN_UV - normalize(d) * k * force, 0.0).rgb * (1.0 + 0.25 * k);
	ALPHA = clamp(k * 6.0, 0.0, 1.0);
}
