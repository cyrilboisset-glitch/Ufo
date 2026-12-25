// Lueurs d'arme sur des cartes : flamme de canon et étoile (planches de quatre variantes), traînée
// d'un projectile (toujours tournée vers la caméra, le long de l'axe x du modèle).
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D motif : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 teinte : source_color = vec4(1.0);
uniform float energie = 3.0;
uniform vec2 coin = vec2(0.0); // variante choisie dans une planche de quatre
uniform float part = 0.5; // 0.5 : planche de quatre ; 1 : image entière
uniform bool long_axe = false;
uniform bool continu = false; // rayon : même éclat sur toute la longueur

void vertex() {
	if (long_axe) {
		vec3 axe = normalize(MODEL_MATRIX[0].xyz);
		vec3 centre = MODEL_MATRIX[3].xyz + MODEL_MATRIX[0].xyz * VERTEX.x;
		vec3 cote = normalize(cross(axe, CAMERA_POSITION_WORLD - centre));
		VERTEX = (inverse(MODEL_MATRIX) * vec4(centre + cote * VERTEX.y * length(MODEL_MATRIX[1].xyz), 1.0)).xyz;
	}
	UV = UV * part + coin;
}

void fragment() {
	vec4 q = texture(motif, UV);
	if (continu) {
		float y = abs(UV.y * 2.0 - 1.0);
		q = vec4(vec3(1.0 - smoothstep(0.05, 0.4, y)), exp(-y * y * 9.0) * (1.0 - smoothstep(0.75, 1.0, y))
				* smoothstep(0.0, 0.03, UV.x) * (1.0 - smoothstep(0.96, 1.0, UV.x)));
	}
	// Le cœur reste blanc, le bord prend la couleur de l'arme.
	ALBEDO = mix(teinte.rgb, vec3(1.0), q.b * q.b * 0.8) * q.a * energie * teinte.a;
	ALPHA = 1.0;
}
