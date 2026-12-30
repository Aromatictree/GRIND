shader_type spatial;
// The soft dark patch under a character's feet: where it stands, at any size.
render_mode unshaded, shadows_disabled, depth_draw_never, cull_disabled;
uniform float strength = 0.5;

void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	ALBEDO = vec3(0.03, 0.02, 0.07);
	ALPHA = strength * smoothstep(1.0, 0.35, d);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALPHA = 1.0 - pow(1.0 - ALPHA, 1.0 / 2.4);   // OpenGL mixes screen values, not light: the same number would be twice as dark
#endif
}
