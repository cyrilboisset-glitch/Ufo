// Terre : jour, nuit, lumières des villes et limite jour/nuit.
shader_type spatial;
render_mode unshaded;

uniform sampler2D terre : source_color, filter_linear, repeat_enable;
uniform sampler2D villes : filter_linear, repeat_enable;
uniform vec3 soleil = vec3(0.0, 0.0, 1.0);

varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	vec3 n = normalize(local);
	vec2 uv = vec2(atan(n.x, n.z) / TAU + 0.5, 0.5 - asin(clamp(n.y, -1.0, 1.0)) / PI);
	vec3 base = textureLod(terre, uv, 0.0).rgb;
	float eclairement = dot(n, soleil);
	float jour = smoothstep(-0.12, 0.18, eclairement);
	vec3 nuit = base * vec3(0.09, 0.12, 0.22) + vec3(1.0, 0.72, 0.35) * textureLod(villes, uv, 0.0).r * 1.6;
	vec3 couleur = mix(nuit, base * (0.45 + 0.75 * max(eclairement, 0.0)), jour);
	// Liseré chaud sur la limite entre le jour et la nuit.
	couleur += vec3(0.25, 0.1, 0.04) * exp(-pow(eclairement / 0.09, 2.0));
	// Quadrillage holographique discret.
	vec2 g = abs(fract(uv * vec2(24.0, 12.0)) - 0.5);
	couleur += vec3(0.05, 0.16, 0.22) * step(0.493, max(g.x, g.y)) * 0.6;
	ALBEDO = couleur;
}
