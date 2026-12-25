// Cheveux : bandes découpées ou couches de poils ras, reflets allongés le long des mèches.
shader_type spatial;
render_mode cull_disabled, alpha_to_coverage_and_one;

uniform sampler2D dessin : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 couleur : source_color = vec3(0.12, 0.08, 0.05);
uniform int canal = 0; // 0 : bandes ; 1 : poils ras ; 2 : petites boucles
uniform float eclat = 1.0;

varying vec4 sommet;
varying vec3 meche;
varying float nuance;

void vertex() {
	sommet = COLOR;
	meche = (MODELVIEW_MATRIX * vec4(BINORMAL, 0.0)).xyz;
}

void fragment() {
	vec4 t = texture(dessin, UV);
	vec2 px = UV * vec2(textureSize(dessin, 0));
	float niveau = max(0.0, 0.5 * log2(max(dot(dFdx(px), dFdx(px)), dot(dFdy(px), dFdy(px)))));
	float a = t.a * (1.0 + niveau * 0.30); // de loin, les mèches ne doivent pas s'éclaircir
	nuance = t.r;
	float ombre = sommet.g;
	if (canal == 1) {
		a = t.r + niveau * 0.05;
		nuance = 0.45 + 0.25 * t.r;
	} else if (canal == 2) {
		a = t.g + niveau * 0.04;
		nuance = 0.35 + 0.35 * t.g;
	} else {
		ombre *= mix(0.72, 1.0, t.g);
	}
	ALPHA = clamp(a, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = sommet.a;
	ALPHA_ANTIALIASING_EDGE = min(sommet.a + 0.25, 1.0);
	ALPHA_TEXTURE_COORDINATE = px;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL; // normales dessinées, les mêmes des deux côtés
	float ton = mix(0.45, 1.55, nuance) * mix(0.80, 1.22, sommet.r);
	ALBEDO = couleur * ton * mix(0.30, 1.0, ombre);
	ROUGHNESS = 0.62;
	SPECULAR = 0.18;
	AO = ombre;
	AO_LIGHT_AFFECT = 0.45;
}

float reflet(vec3 t, vec3 h, float n) {
	float th = dot(t, h);
	return smoothstep(-1.0, 0.0, th) * pow(sqrt(max(1.0 - th * th, 0.0)), n);
}

void light() {
	vec3 t = normalize(meche);
	float nl = dot(NORMAL, LIGHT);
	float tl = dot(t, LIGHT);
	float d = mix(clamp((nl + 0.35) / 1.82, 0.0, 1.0), sqrt(max(1.0 - tl * tl, 0.0)) * smoothstep(-0.5, 0.6, nl), 0.35);
	DIFFUSE_LIGHT += d * ATTENUATION * LIGHT_COLOR / PI;
	vec3 h = normalize(LIGHT + VIEW);
	float decal = (nuance - 0.5) * 0.35;
	float face = smoothstep(-0.25, 0.5, nl) * sommet.g * sommet.b * eclat;
	float r1 = reflet(normalize(t + NORMAL * (decal - 0.10)), h, 90.0);
	float r2 = reflet(normalize(t + NORMAL * (decal + 0.14)), h, 16.0);
	SPECULAR_LIGHT += (vec3(0.055) * r1 + couleur * 0.30 * r2 * mix(0.6, 1.3, nuance)) * face * ATTENUATION * LIGHT_COLOR;
	// Lumière rasante à travers les pointes.
	SPECULAR_LIGHT += couleur * 0.30 * pow(max(dot(VIEW, -LIGHT), 0.0), 5.0) * ATTENUATION * LIGHT_COLOR * sommet.g;
}
