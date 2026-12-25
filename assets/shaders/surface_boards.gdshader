shader_type spatial;
// Wooden boards with gaps, staggered ends and grain. On a floor the boards run along the
// ground. With `upright` on they stand on end, for a fence or a barn wall.
#include "res://assets/shaders/surface_lib.gdshaderinc"

uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 base_color : source_color = vec3(0.55, 0.39, 0.24);
uniform vec3 grain_color : source_color = vec3(0.4, 0.27, 0.16);
uniform vec3 gap_color : source_color = vec3(0.14, 0.1, 0.07);
uniform float board_width = 0.22;
uniform float board_length = 2.6;
uniform float gap_width = 0.014;
// How much one board may differ in brightness from the next.
uniform float variation = 0.28;
uniform bool upright = false;

void fragment() {
	vec2 uv = surface_uv(world_position, world_normal);
	float px = pixel_size(uv);
	// x runs along a board, y runs across the boards.
	vec2 wood = upright ? uv.yx : uv;
	float lane = floor(wood.y / board_width);
	float along = wood.x + hash21(vec2(lane, 3.0)) * board_length;
	float board = hash21(vec2(lane, floor(along / board_length)));
	// Noise stretched hard along the board makes the long streaks of grain.
	float streaks = value_noise(vec2(wood.x * 0.6 + board * 40.0, wood.y * 16.0));
	float fine = value_noise(vec2(wood.x * 1.5 + board * 90.0, wood.y * 70.0));
	vec3 colour = mix(base_color, grain_color, streaks * 0.6 * detail(px, 0.06));
	colour *= 1.0 + (board - 0.5) * variation * detail(px, board_width * 0.5);
	colour *= 1.0 + (fine - 0.5) * 0.2 * detail(px, 0.015);
	float gap = max(seam(wood.y, board_width, gap_width, px), seam(along, board_length, gap_width, px));
	colour = mix(colour, gap_color, gap * 0.9);
	ALBEDO = colour * tint;
	ROUGHNESS = 0.8;
	SPECULAR = 0.25;
}
