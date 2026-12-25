// Étoile : point rond et doux, toujours face à la caméra.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;

void vertex() {
	float taille = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(INV_VIEW_MATRIX[0].xyz * taille, 0.0), vec4(INV_VIEW_MATRIX[1].xyz * taille, 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz * taille, 0.0), MODEL_MATRIX[3]);
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	ALBEDO = COLOR.rgb * pow(max(0.0, 1.0 - r), 2.2);
}
