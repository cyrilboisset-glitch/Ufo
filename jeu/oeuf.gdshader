// Œuf translucide : la lueur vient du dedans, une forme sombre y bouge.
shader_type spatial;

uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;

varying vec3 local;
varying float phase;

void vertex() {
	local = VERTEX;
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	phase = o.x * 1.7 + o.z * 2.3;
}

void fragment() {
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec2 q = local.xz * 1.3 + local.y * vec2(0.5, 0.9);
	float taches = texture(bruit, q).r;
	float pouls = 0.75 + 0.25 * sin(TIME * 1.6 + phase);
	float forme = smoothstep(0.42, 0.58, texture(bruit, q * 0.6 + vec2(sin(TIME * 0.5 + phase) * 0.03, 0.2)).g);
	float veines = 1.0 - smoothstep(0.01, 0.05, abs(taches - 0.5));
	vec3 fond = mix(vec3(0.02, 0.16, 0.20), vec3(0.22, 0.85, 0.66), pow(face, 1.6) * smoothstep(0.0, 0.5, local.y + 0.1));
	EMISSION = fond * pouls * mix(1.0, 0.22, forme * face) * (1.0 - 0.5 * veines) * 0.85;
	ALBEDO = vec3(0.10, 0.22, 0.20) * COLOR.rgb;
	ROUGHNESS = 0.16;
	SPECULAR = 0.7;
	RIM = 0.4;
}
