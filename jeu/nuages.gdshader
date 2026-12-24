shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never;

uniform sampler2D bruit : filter_linear, repeat_enable;
uniform vec3 soleil = vec3(0.0, 0.0, 1.0);

varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	vec3 n = normalize(local);
	vec2 uv = vec2(atan(n.x, n.z) / TAU + 0.5 + TIME * 0.002, 0.5 - asin(clamp(n.y, -1.0, 1.0)) / PI);
	float a = smoothstep(0.55, 0.82, textureLod(bruit, uv * vec2(2.0, 1.0), 0.0).r);
	float jour = smoothstep(-0.2, 0.3, dot(n, soleil));
	ALBEDO = mix(vec3(0.05, 0.07, 0.12), vec3(0.95), jour);
	ALPHA = a * 0.55;
}
