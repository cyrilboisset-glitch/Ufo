// Terre vue de l'espace : jour, nuit, villes éclairées, reflet du soleil sur la mer.
shader_type spatial;
render_mode unshaded;

uniform sampler2D terre : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D masques : filter_linear_mipmap_anisotropic, repeat_enable; // R villes, V eau
uniform sampler2D couverture : filter_linear_mipmap_anisotropic, repeat_enable; // nuages
uniform vec3 soleil = vec3(0.0, 0.0, 1.0);
uniform float derive = 0.0; // déplacement des nuages

varying vec3 local;

vec2 carte(vec3 n) {
	return vec2(atan(n.x, n.z) / TAU + 0.5, 0.5 - asin(clamp(n.y, -1.0, 1.0)) / PI);
}

void vertex() {
	local = VERTEX;
}

void fragment() {
	vec3 n = normalize(local);
	vec3 v = normalize(CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(local, 1.0)).xyz);
	vec2 uv = carte(n);
	// La couture à 180° ne doit pas fausser le choix du niveau de détail.
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	dx.x -= round(dx.x);
	dy.x -= round(dy.x);
	vec3 base = textureGrad(terre, uv, dx, dy).rgb;
	vec3 m = textureGrad(masques, uv, dx, dy).rgb;
	float eau = m.g;
	float e = dot(n, soleil);
	float jour = smoothstep(-0.10, 0.22, e);

	// Ombre des nuages, décalée du côté opposé au soleil.
	vec3 decale = normalize(n + (soleil - n * e) * 0.012);
	float ombre = textureGrad(couverture, carte(decale) + vec2(derive, 0.0), dx, dy).r;
	vec3 eclaire = base * (0.10 + 1.15 * max(e, 0.0)) * (1.0 - 0.45 * ombre);
	// Reflet du soleil sur l'eau.
	float reflet = pow(max(dot(reflect(-soleil, n), v), 0.0), 38.0);
	eclaire += vec3(1.0, 0.86, 0.66) * reflet * eau * 0.55 * (1.0 - ombre);

	float nuage = textureGrad(couverture, uv + vec2(derive, 0.0), dx, dy).r;
	float ville = smoothstep(0.07, 0.95, m.r) * (1.0 - nuage * 0.75);
	vec3 nuit = base * vec3(0.030, 0.045, 0.085) + mix(vec3(1.0, 0.50, 0.17), vec3(1.0, 0.86, 0.60), ville) * ville * 1.9;
	vec3 couleur = mix(nuit, eclaire, jour);
	// Lumière rasante, orangée, sur la limite entre le jour et la nuit.
	couleur += base * vec3(0.55, 0.22, 0.07) * exp(-pow((e - 0.05) / 0.10, 2.0));

	// Air : voile bleu vers le bord éclairé.
	float bord = 1.0 - max(dot(n, v), 0.0);
	couleur = mix(couleur, vec3(0.30, 0.56, 1.0) * (0.12 + 0.88 * smoothstep(-0.15, 0.45, e)), pow(bord, 3.2) * smoothstep(-0.35, 0.3, e) * 0.85);

	// Quadrillage discret, à l'épaisseur constante.
	vec2 g = abs(fract(uv * vec2(24.0, 12.0) + 0.5) - 0.5);
	vec2 epais = (abs(dx) + abs(dy)) * vec2(24.0, 12.0);
	vec2 trait = 1.0 - smoothstep(vec2(0.0), epais * 0.8, g);
	couleur += vec3(0.10, 0.34, 0.46) * max(trait.x * step(abs(n.y), 0.94), trait.y) * 0.13;
	ALBEDO = couleur;
}
