shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back;
// The glow around a body that has just come back into play and cannot be tagged yet.

uniform vec3 tint : source_color = vec3(1.0, 0.97, 0.8);

void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.0);
	float pulse = 0.8 + 0.2 * sin(TIME * 10.0);
	ALBEDO = tint;
	ALPHA = clamp((0.2 + 0.8 * rim) * pulse, 0.0, 1.0);
}
