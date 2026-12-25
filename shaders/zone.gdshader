// Aides au sol : contour des zones et tracé des déplacements.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform float tirets = 0.0; // 0 : contour ; sinon tirets qui avancent

void fragment() {
	ALBEDO = COLOR.rgb;
	float a = COLOR.a;
	if (tirets > 0.0) {
		float t = fract(UV.y * tirets - TIME * 1.6);
		a *= smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.55, 0.67, t));
		a *= 1.0 - smoothstep(0.6, 1.0, abs(UV.x * 2.0 - 1.0));
	} else {
		// Trait fin et discret, puis une lueur à peine visible vers l'intérieur.
		float trait = smoothstep(0.02, 0.06, UV.x) * (1.0 - smoothstep(0.13, 0.17, UV.x));
		float lueur = pow(1.0 - UV.x, 3.0) * 0.12;
		a *= max(trait * 0.8, lueur);
	}
	ALPHA = a;
}
