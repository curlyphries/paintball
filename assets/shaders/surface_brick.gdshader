shader_type spatial;
// Chunky brickwork: rows offset by half a brick, each brick its own shade, pale mortar
// between them and a lit top edge so the bricks look raised.
#include "res://assets/shaders/surface_lib.gdshaderinc"

uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 brick_color : source_color = vec3(0.66, 0.3, 0.22);
uniform vec3 second_color : source_color = vec3(0.5, 0.22, 0.17);
uniform vec3 mortar_color : source_color = vec3(0.72, 0.68, 0.62);
uniform vec2 brick_size = vec2(0.46, 0.17);
uniform float mortar_width = 0.018;

void fragment() {
	vec2 uv = surface_uv(world_position, world_normal);
	float px = pixel_size(uv);
	float row = floor(uv.y / brick_size.y);
	float along = uv.x + 0.5 * brick_size.x * mod(row, 2.0);
	float brick = hash21(vec2(floor(along / brick_size.x), row));
	float near = detail(px, brick_size.y * 0.5);
	vec3 colour = mix(brick_color, second_color, brick * near + 0.4 * (1.0 - near));
	colour *= 0.92 + 0.16 * value_noise(uv / 0.7);
	colour *= 1.0 + (grain(uv, 0.04) - 0.5) * 0.16 * detail(px, 0.03);
	// Brighter just under the top joint, darker just above the bottom one.
	float height_in_brick = fract(uv.y / brick_size.y);
	colour *= 1.0 + (smoothstep(0.78, 0.95, height_in_brick) - smoothstep(0.22, 0.05, height_in_brick)) * 0.12 * near;
	float mortar = max(seam(along, brick_size.x, mortar_width, px), seam(uv.y, brick_size.y, mortar_width, px));
	colour = mix(colour, mortar_color, mortar);
	ALBEDO = colour * tint;
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
}
