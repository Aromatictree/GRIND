shader_type spatial;
// The pixel treatment, drawn over the finished low-resolution picture: a dark outline where something stands in front of
// something else, and fewer colours. It only looks at the picture and its depth, so with a still camera nothing crawls.
render_mode unshaded, shadows_disabled, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled;

uniform sampler2D screen : hint_screen_texture, filter_nearest, repeat_disable;
uniform sampler2D depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 ink : source_color = vec3(0.06, 0.04, 0.12);
uniform float outline = 0.9;
uniform float steps = 14.0;      // shades from black to white
uniform float punch = 1.12;      // a little more colour
uniform float near_step = 0.09;  // metres in front before it counts as an edge
uniform float line = 1.0;        // the outline's width in pixels
uniform float fine = 0.0;        // 0 = pixel art, 1 = every pixel of the screen: more shades and soft steps between them

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float far_at(vec2 uv, mat4 inv) {
	float z = texture(depth, uv).x;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	z = z * 2.0 - 1.0;   // OpenGL's depth runs from -1 to 1; without this it had no outlines
#endif
	vec4 v = inv * vec4(uv * 2.0 - 1.0, z, 1.0);
	return -v.z / v.w;
}

vec3 to_srgb(vec3 c) {
	return mix(pow(c, vec3(1.0 / 2.4)) * 1.055 - 0.055, c * 12.92, lessThan(c, vec3(0.0031308)));
}

vec3 to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void fragment() {
	vec2 one = 1.0 / VIEWPORT_SIZE;
	vec2 px = one * line;
	vec2 uv = SCREEN_UV;
	float d = far_at(uv, INV_PROJECTION_MATRIX);
	vec2 lo = one * 0.5;     // the picture's edge has no neighbour: look at itself, not past the end
	vec2 hi = vec2(1.0) - lo;
	float l = far_at(clamp(uv - vec2(px.x, 0.0), lo, hi), INV_PROJECTION_MATRIX);
	float r = far_at(clamp(uv + vec2(px.x, 0.0), lo, hi), INV_PROJECTION_MATRIX);
	float u = far_at(clamp(uv - vec2(0.0, px.y), lo, hi), INV_PROJECTION_MATRIX);
	float b = far_at(clamp(uv + vec2(0.0, px.y), lo, hi), INV_PROJECTION_MATRIX);
	// How much nearer a neighbour is than the surface here would lead you to expect (a sloping floor is no edge)
	float ex = max(d - l - max(0.0, r - d), d - r - max(0.0, l - d));
	float ey = max(d - u - max(0.0, b - d), d - b - max(0.0, u - d));
	float edge = step(near_step, max(ex, ey)) * step(min(min(l, r), min(u, b)), 40.0);

	vec3 c = to_srgb(clamp(texture(screen, uv).rgb, 0.0, 1.0));
	float grey = dot(c, vec3(0.299, 0.587, 0.114));
	c = clamp(mix(vec3(grey), c, punch), 0.0, 1.0);
	// Steps of brightness, with the hue kept: colour blocks instead of smooth shading
	float top = max(max(c.r, c.g), max(c.b, 0.001));
	// At full resolution a hard step draws a line across every soft light (rings round the campfire): there the steps melt together
	float at = top * steps + 0.5;
	float q = (floor(at) + mix(0.0, smoothstep(0.0, 1.0, fract(at)) - 0.5, fine)) / steps;
	c = c / top * max(q, 0.0);
	c = mix(floor(c * 31.0 + 0.5) / 31.0, c, fine);
	c = mix(c, mix(ink, c * 0.25, 0.45), edge * outline);
	ALBEDO = to_linear(c);
}
