// Vie des surfaces du décor : nuances, coulures, boue au pied, pluie, neige ou sable posés.
uniform sampler2D bruit : filter_linear_mipmap, repeat_enable;
uniform sampler2D abri : filter_nearest, repeat_disable; // rouge : case couverte (étages l'un sous l'autre)
uniform vec3 abri_dims = vec3(1.0, 1.0, 0.0); // largeur, hauteur, étages (0 : tout est dehors)
uniform vec3 depot : source_color = vec3(0.80, 0.85, 0.92);
uniform float depot_force = 0.0;
uniform float depot_mat = 0.85;
uniform vec4 propre = vec4(0.0); // le transport vient de se poser : rien dessus (x0, z0, x1, z1)
uniform float pluie = 0.0;
uniform float usure = 1.0;

float dehors(vec3 p) {
	if (abri_dims.z < 0.5) {
		return 1.0;
	}
	vec2 c = floor(p.xz / 1.5 + 0.5);
	float z = clamp(floor((p.y + 0.35) / 3.0), 0.0, abri_dims.z - 1.0);
	if (c.x < 0.0 || c.y < 0.0 || c.x >= abri_dims.x || c.y >= abri_dims.y) {
		return 1.0;
	}
	return 1.0 - texelFetch(abri, ivec2(int(c.x), int(c.y + z * abri_dims.y)), 0).r;
}

// n : normale du monde, relief compris.
void vivre(vec3 p, vec3 n, float temps, inout vec3 c, inout float r, inout float m, inout float brillance) {
	vec3 g = texture(bruit, p.xz * 0.13 + p.y * vec2(0.09, 0.05)).rgb;
	float mur = 1.0 - smoothstep(0.35, 0.75, abs(n.y));
	c *= 1.0 + (g.b - 0.5) * 0.40 * usure;
	// Coulures sombres le long des murs.
	vec2 h = vec2(p.x * abs(n.z) + p.z * abs(n.x), p.y);
	float coulure = smoothstep(0.50, 0.72, texture(bruit, h * vec2(0.75, 0.05)).g) * smoothstep(0.30, 0.60, texture(bruit, h * 0.21 + 0.3).r);
	c *= 1.0 - 0.38 * coulure * mur * usure;
	// Projections de terre au pied.
	float pied = (1.0 - smoothstep(0.02, 0.60, p.y + (g.r - 0.44) * 0.9)) * step(-0.5, p.y) * (0.35 + 0.65 * mur) * usure;
	c = mix(c, c * vec3(0.60, 0.53, 0.46), pied * 0.75);
	r = mix(r, 0.92, pied * 0.6);
	brillance = 0.5;
	if (pluie + depot_force <= 0.0) {
		return;
	}
	float d = dehors(p);
	if (pluie > 0.0) {
		float plat = smoothstep(0.55, 0.95, n.y);
		float eau = pluie * d * mix(0.55 + 0.45 * smoothstep(0.35, 0.6, texture(bruit, h * vec2(0.9, 0.11) + 0.5).r), 1.0, plat);
		c *= 1.0 - 0.36 * eau * (1.0 - m);
		r = mix(r, max(r * 0.42, 0.10), eau);
	}
	if (depot_force > 0.0) {
		float grain = texture(bruit, p.xz * 0.9 + p.y * 0.4).r * 0.55 + texture(bruit, p.xz * 4.3).g * 0.45;
		float f = smoothstep(0.62, 0.86, n.y + (grain - 0.46) * 1.1) * depot_force * d;
		if (all(greaterThan(p.xz, propre.xy)) && all(lessThan(p.xz, propre.zw))) {
			f *= 0.12;
		}
		c = mix(c, depot * (0.90 + 0.20 * g.g), f);
		r = mix(r, depot_mat, f);
		m *= 1.0 - f;
		brillance = mix(brillance, 0.3, f);
	}
}
