// Assombrit doucement les bords de l'image, comme un objectif.
shader_type canvas_item;

void fragment() {
	vec2 d = (UV - 0.5) * vec2(1.0, 0.85);
	COLOR = vec4(0.0, 0.0, 0.015, smoothstep(0.32, 0.68, length(d)) * 0.38);
}
