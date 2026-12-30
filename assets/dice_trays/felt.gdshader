shader_type spatial;
render_mode cull_disabled;
// Tray felt: one colour with a soft woven grain.
uniform vec3 felt : source_color = vec3(0.12, 0.35, 0.23);
varying vec3 pos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	pos = VERTEX;
}

void fragment() {
	float fine = hash(floor(pos.xz * 22.0));
	float soft = sin(pos.x * 1.7 + sin(pos.z * 1.3)) * sin(pos.z * 1.9 + sin(pos.x * 1.1));
	ALBEDO = felt * (0.86 + 0.20 * fine + 0.06 * soft);
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
