// Couche de nuages du globe : volume suggéré par la lumière rasante.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never;

uniform sampler2D couverture : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 soleil = vec3(0.0, 0.0, 1.0);
uniform float derive = 0.0;

varying vec3 local;

vec2 carte(vec3 n) {
	return vec2(atan(n.x, n.z) / TAU + 0.5, 0.5 - asin(clamp(n.y, -1.0, 1.0)) / PI);
}

void vertex() {
	local = VERTEX;
}

void fragment() {
	vec3 n = normalize(local);
	vec2 uv = carte(n);
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	dx.x -= round(dx.x);
	dy.x -= round(dy.x);
	float a = textureGrad(couverture, uv + vec2(derive, 0.0), dx, dy).r;
	float e = dot(n, soleil);
	// Côté soleil plus dégagé que le point : versant éclairé.
	float voisin = textureGrad(couverture, carte(normalize(n + (soleil - n * e) * 0.010)) + vec2(derive, 0.0), dx, dy).r;
	float versant = clamp(0.80 + (a - voisin) * 2.4, 0.35, 1.25);
	float jour = smoothstep(-0.12, 0.30, e);
	vec3 teinte = mix(vec3(1.0, 0.56, 0.34), vec3(1.0), smoothstep(0.02, 0.35, e));
	ALBEDO = mix(vec3(0.016, 0.024, 0.045), teinte * (0.22 + 0.78 * max(e, 0.0)) * versant, jour);
	ALPHA = smoothstep(0.02, 0.85, a) * 0.92;
}
