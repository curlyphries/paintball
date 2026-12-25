shader_type spatial;
// A chequered show floor in two colours with scuffed, worn squares.
#include "res://assets/shaders/surface_lib.gdshaderinc"

uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 first_color : source_color = vec3(0.58, 0.53, 0.4);
uniform vec3 second_color : source_color = vec3(0.4, 0.2, 0.48);
uniform float square_size = 1.0;

void fragment() {
	vec2 uv = surface_uv(world_position, world_normal);
	float px = pixel_size(uv);
	vec2 grid = uv / square_size;
	// A wave that is +1 in one square and -1 in the next, softened by a pixel at the edges.
	vec2 wave = abs(fract(grid * 0.5) - 0.5) * 4.0 - 1.0;
	float soft = max(px / square_size * 2.0, 0.001);
	vec2 side = smoothstep(-soft, soft, wave) * 2.0 - 1.0;
	float which = mix(0.5, side.x * side.y * 0.5 + 0.5, detail(px, square_size * 0.5));
	vec3 colour = mix(first_color, second_color, which);
	float square = hash21(floor(grid));
	colour *= 1.0 + (square - 0.5) * 0.1 * detail(px, square_size * 0.5);
	// Scuffs: paler streaks where shoes have worn the paint.
	float scuff = value_noise(uv * vec2(1.3, 4.0) + 5.0);
	colour = mix(colour, colour * 1.25 + 0.03, smoothstep(0.62, 0.85, scuff) * 0.35 * detail(px, 0.2));
	colour *= 1.0 + (grain(uv, 0.05) - 0.5) * 0.1 * detail(px, 0.04);
	ALBEDO = colour * tint;
	ROUGHNESS = 0.6;
	SPECULAR = 0.4;
}
