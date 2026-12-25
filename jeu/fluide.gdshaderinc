// Gaz animé : planches de 8 × 8 images simulées (outils/effets/fluide.py), posées sur des
// particules face à la caméra. Rouge : chaleur, vert et bleu : lumière reçue d'en haut et de la
// droite, alpha : opacité. À inclure après « shader_type », avec DOUX pour fondre les bords
// dans le décor (lecture de la profondeur, trop chère sur mobile).

uniform sampler2D planche : filter_linear_mipmap, repeat_disable;
uniform vec4 teinte : source_color = vec4(0.4, 0.39, 0.38, 1.0);
uniform vec3 braise : source_color = vec3(0.55, 0.04, 0.0);
uniform vec3 flamme : source_color = vec3(1.0, 0.34, 0.03);
uniform vec3 coeur : source_color = vec3(1.0, 0.80, 0.42);
uniform float energie = 0.0; // 0 : fumée froide
uniform float chaleur = 1.0; // au-delà de 1, le feu va vers le jaune
uniform float debut_fondu = 0.6; // part de la vie où l'image commence à s'effacer
uniform bool couche = false; // à plat sur le sol, au lieu de faire face à la caméra
uniform float bord_doux = 0.5;
#ifdef DOUX
uniform sampler2D profondeur : hint_depth_texture, filter_nearest, repeat_disable;
#endif

varying flat vec4 images; // coin des deux images à mélanger
varying flat vec2 avancement; // mélange, puis fondu final
varying flat vec2 tour; // cosinus et sinus de la rotation de la particule
varying vec2 clair; // lumière d'en haut et de la droite

void vertex() {
	float vie = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
	float f = fract(INSTANCE_CUSTOM.z * 0.9999) * 63.0;
	float a = floor(f);
	float b = energie > 0.0 && debut_fondu > 1.0 ? mod(a + 1.0, 64.0) : min(a + 1.0, 63.0);
	images = vec4(mod(a, 8.0), floor(a / 8.0), mod(b, 8.0), floor(b / 8.0)) / 8.0;
	avancement = vec2(f - a, debut_fondu < 1.0 ? 1.0 - smoothstep(debut_fondu, 1.0, vie) : 1.0);
	tour = vec2(cos(INSTANCE_CUSTOM.x), sin(INSTANCE_CUSTOM.x));
	if (!couche) {
		mat4 m = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
		m = m * mat4(vec4(tour.x, tour.y, 0.0, 0.0), vec4(-tour.y, tour.x, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_MATRIX = VIEW_MATRIX * m * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
				vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}

void fragment() {
	vec2 uv = UV / 8.0;
	vec4 q = mix(texture(planche, uv + images.xy), texture(planche, uv + images.zw), avancement.x);
	float a = q.a * avancement.y * COLOR.a * teinte.a;
#ifdef DOUX
	float z = textureLod(profondeur, SCREEN_UV, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 fond = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, z) * 2.0 - 1.0, 1.0);
#else
	vec4 fond = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
#endif
	a *= clamp((VERTEX.z - fond.z / fond.w) / bord_doux, 0.0, 1.0);
#endif
	if (a < 0.004) {
		discard;
	}
	clair = q.gb;
	ALBEDO = teinte.rgb * COLOR.rgb;
	AO = 0.35 + 0.65 * q.g;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	if (energie > 0.0) {
		// Du rouge sombre au blanc chaud ; la suie garde les creux noirs.
		float t = q.r * 1.6 * chaleur;
		vec3 feu = braise * smoothstep(0.02, 0.35, t);
		feu = mix(feu, flamme, smoothstep(0.15, 0.62, t));
		feu = mix(feu, coeur, smoothstep(0.7, 1.35, t));
		// Le feu qui refroidit s'éteint vite : il ne reste que la suie, pas une masse rouge.
		EMISSION = feu * (0.015 + min(t * t * t * 1.7, 4.0)) * energie * COLOR.rgb;
	}
	ALPHA = a;
}

void light() {
	vec3 l = vec3(dot(LIGHT.xy, tour), dot(LIGHT.xy, vec2(-tour.y, tour.x)), LIGHT.z);
	float k = max(l.y, 0.0) * clair.x + max(-l.y, 0.0) * 0.25
			+ abs(l.x) * (l.x > 0.0 ? clair.y : 1.05 - 0.8 * clair.y)
			+ max(l.z, 0.0) * (0.35 + 0.45 * clair.x) + max(-l.z, 0.0) * 0.45;
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * min(k, 1.2) / PI;
}
