shader_type spatial;
// Painted panels in one bold colour: thin joins between panels, a slightly uneven coat
// and a few chips where the paint has worn through. The four painted_* materials are
// this with a different paint_color.
#include "res://assets/shaders/surface_lib.gdshaderinc"

uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 paint_color : source_color = vec3(0.8, 0.2, 0.18);
uniform vec3 under_color : source_color = vec3(0.34, 0.33, 0.32);
uniform vec2 panel_size = vec2(1.2, 2.4);
uniform float chip_amount : hint_range(0.0, 1.0) = 0.3;

void fragment() {
	vec2 uv = surface_uv(world_position, world_normal);
	float px = pixel_size(uv);
	float panel = hash21(floor(uv / panel_size));
	vec3 colour = paint_color * (1.0 + (panel - 0.5) * 0.1 * detail(px, 0.5));
	// Brush streaks run up and down.
	float streaks = value_noise(vec2(uv.x * 4.0, uv.y * 0.5));
	colour *= 1.0 + (streaks - 0.5) * 0.1 * detail(px, 0.12);
	float chips = grain(uv, 0.16);
	float chipped = smoothstep(0.9 - chip_amount * 0.2, 0.92 - chip_amount * 0.2, chips) * detail(px, 0.06);
	colour = mix(colour, under_color, chipped * 0.85);
	float join = max(seam(uv.x, panel_size.x, 0.014, px), seam(uv.y, panel_size.y, 0.014, px));
	colour = mix(colour, colour * 0.4, join);
	ALBEDO = colour * tint;
	ROUGHNESS = mix(0.5, 0.85, chipped);
	SPECULAR = 0.5;
}
