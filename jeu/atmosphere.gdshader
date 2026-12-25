// Halo de l'atmosphère : d'autant plus dense que le regard rase la surface.
shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_draw_never;

uniform float rayon = 10.0;
uniform float epaisseur = 0.9;
uniform vec3 soleil = vec3(0.0, 0.0, 1.0);

varying vec3 monde;

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 d = normalize(monde - CAMERA_POSITION_WORLD);
	// Point du rayon le plus proche du centre de la Terre.
	vec3 p = CAMERA_POSITION_WORLD - d * dot(CAMERA_POSITION_WORLD, d);
	float h = max(0.0, length(p) - rayon) / epaisseur;
	float e = dot(normalize(p), soleil);
	float lumiere = smoothstep(-0.30, 0.45, e);
	vec3 teinte = mix(vec3(0.95, 0.42, 0.20), vec3(0.26, 0.55, 1.0), smoothstep(-0.12, 0.22, e));
	ALBEDO = teinte * exp(-h * 7.5) * (1.0 - smoothstep(0.75, 1.0, h)) * (lumiere * 0.72 + 0.02);
}
