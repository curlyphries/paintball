shader_type spatial;
render_mode cull_disabled;
// Tent canvas in bold stripes with soft folds running down it. Drawn on both sides, so a
// thin sheet works as a tent wall. The two canvas_* materials are this with a different
// stripe_color.
#include "res://assets/shaders/surface_lib.gdshaderinc"

uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 stripe_color : source_color = vec3(0.82, 0.16, 0.16);
uniform vec3 cloth_color : source_color = vec3(0.92, 0.88, 0.78);
uniform float stripe_width = 0.55;

void fragment() {
	vec2 uv = surface_uv(world_position, world_normal);
	float px = pixel_size(uv);
	// A wave that climbs and falls once every two stripes, cut in the middle.
	float wave = abs(fract(uv.x / stripe_width * 0.5) - 0.5) * 2.0;
	float soft = max(px / stripe_width, 0.001);
	float striped = mix(0.5, smoothstep(0.5 - soft, 0.5 + soft, wave), detail(px, stripe_width * 0.5));
	vec3 colour = mix(cloth_color, stripe_color, striped);
	// Folds: slow light and dark bands that drift a little with height.
	float fold = sin(uv.x * 6.2832 / 1.3 + value_noise(uv * vec2(0.4, 0.25)) * 5.0);
	colour *= 1.0 + fold * 0.09 * detail(px, 0.3);
	// The weave, only seen up close.
	float weave = value_noise(uv * vec2(90.0, 12.0)) + value_noise(uv * vec2(12.0, 90.0));
	colour *= 1.0 + (weave - 1.0) * 0.08 * detail(px, 0.012);
	ALBEDO = colour * tint;
	ROUGHNESS = 0.85;
	SPECULAR = 0.15;
}
