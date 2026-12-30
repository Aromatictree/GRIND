shader_type spatial;
render_mode cull_disabled;
// Weeping Willow strands: painted leaf colours, and a breeze that moves the hanging ends more than the tops.
uniform float strength = 0.45;
uniform float top_height = 14.0;

void vertex() {
	float hang = clamp((top_height - VERTEX.y) / 11.0, 0.0, 1.0);
	float phase = VERTEX.x * 0.35 + VERTEX.z * 0.45;
	VERTEX.x += sin(TIME * 1.1 + phase) * strength * hang * hang;
	VERTEX.z += cos(TIME * 0.8 + phase * 1.3) * strength * 0.7 * hang * hang;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.6;
	BACKLIGHT = COLOR.rgb * 0.35;
}
