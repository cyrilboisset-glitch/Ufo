shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_draw_never;

void fragment() {
	float bord = clamp(dot(-NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = vec3(0.25, 0.6, 1.0);
	ALPHA = pow(bord, 2.2) * 0.9;
}
