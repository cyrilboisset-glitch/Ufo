// Nappe rasante : brume, neige ou sable soulevés par le vent. Elle s'efface contre les objets.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform sampler2D profondeur : hint_depth_texture, filter_nearest;
uniform vec4 teinte : source_color = vec4(0.6, 0.7, 0.8, 0.3);
uniform vec2 vent = vec2(0.12, 0.05);
uniform float etire = 1.0; // > 1 : longues traînées dans le sens du vent
uniform float couverture = 0.5;

varying vec3 monde;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 d = normalize(vent);
	vec2 p = vec2(dot(monde.xz, d) / etire, dot(monde.xz, vec2(-d.y, d.x)));
	float v = length(vent) * TIME;
	float a = texture(bruit, p * 0.032 - vec2(v * 0.032 / etire, 0.0)).b;
	float b = texture(bruit, p * 0.083 - vec2(v * 0.10 / etire, 0.31)).r;
	float f = smoothstep(1.0 - couverture, 1.32 - couverture, a * 0.62 + b * 0.38 + 0.12);
	float z = texture(profondeur, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 fond = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, z) * 2.0 - 1.0, 1.0);
#else
	vec4 fond = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
#endif
	float epaisseur = VERTEX.z - fond.z / fond.w;
	f *= smoothstep(0.0, 0.7, epaisseur);
	f *= 1.0 - smoothstep(45.0, 80.0, -VERTEX.z);
	ALBEDO = teinte.rgb;
	ALPHA = teinte.a * f;
}
