// Feuillages, branches et herbes : découpés, traversés par la lumière, bercés par le vent, enneigés.
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D couleurs : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 teinte : source_color = vec3(1.0);
uniform vec3 travers : source_color = vec3(0.3, 0.38, 0.2);
uniform float seuil = 0.3;
uniform float vent = 0.03; // écart en mètres à un mètre de haut
uniform bool uni = false; // brins sans texture
uniform float neige = 0.0;
uniform float pluie = 0.0;
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;

varying vec3 monde;
varying vec3 normale;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normale = normalize(mat3(MODEL_MATRIX) * NORMAL);
	float h = clamp(VERTEX.y, 0.0, 6.0);
	vec2 rafale = textureLod(bruit, monde.xz * 0.02 + TIME * vec2(0.035, 0.02), 0.0).rg - 0.45;
	vec2 fremi = vec2(sin(TIME * 2.3 + monde.x * 1.7 + monde.y * 2.1), cos(TIME * 1.9 + monde.z * 1.9 + monde.y * 1.3));
	vec3 d = vec3(0.0);
	d.xz = (rafale * 3.0 + fremi * 0.35) * vent * h;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * d;
}

void fragment() {
	vec4 c = vec4(COLOR.rgb, 1.0);
	if (!uni) {
		c *= texture(couleurs, UV);
		ALPHA_SCISSOR_THRESHOLD = seuil;
		ALPHA = c.a;
		NORMAL_MAP = texture(relief, UV).xyz;
	}
	vec3 g = texture(bruit, monde.xz * 0.11).rgb;
	vec3 t = c.rgb * teinte * (0.80 + 0.42 * g.b);
	float r = 0.78 - 0.32 * pluie;
	t *= 1.0 - 0.18 * pluie;
	float f = 0.0;
	if (neige > 0.0) {
		float n = texture(bruit, monde.xz * 1.3 + monde.y * 0.7).r * 0.6 + texture(bruit, monde.zx * 5.1).g * 0.4;
		f = smoothstep(0.38, 0.62, abs(normale.y) * 0.75 + (n - 0.45) * 1.3) * neige;
		t = mix(t, vec3(0.74, 0.80, 0.89), f);
		r = mix(r, 0.85, f);
	}
	ALBEDO = t;
	ROUGHNESS = r;
	SPECULAR = 0.35;
	BACKLIGHT = travers * (1.0 - f) * 0.55;
}
