shader_type spatial;
// Poured slabs or laid pavers: a grid of pieces, each a slightly different shade, with
// dark joints between them and faint stains. Concrete and pavement are both this, with
// different sizes.
#include "res://assets/shaders/surface_lib.gdshaderinc"

uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 base_color : source_color = vec3(0.5, 0.5, 0.48);
uniform vec3 joint_color : source_color = vec3(0.26, 0.26, 0.26);
// Width and length of one piece, in metres.
uniform vec2 slab_size = vec2(3.0, 3.0);
uniform float joint_width = 0.03;
// 0.5 shifts every other row half a piece along, like brickwork. 0 is a plain grid.
uniform float row_shift = 0.0;
// How much one piece may differ in brightness from the next.
uniform float variation = 0.1;

void fragment() {
	vec2 uv = surface_uv(world_position, world_normal);
	float px = pixel_size(uv);
	float row = floor(uv.y / slab_size.y);
	float along = uv.x + row_shift * slab_size.x * mod(row, 2.0);
	vec2 cell = vec2(floor(along / slab_size.x), row);
	float piece = hash21(cell);
	vec3 colour = base_color * (1.0 + (piece - 0.5) * variation * detail(px, min(slab_size.x, slab_size.y) * 0.5));
	colour *= 0.93 + 0.14 * value_noise(uv / 1.9);
	colour *= 1.0 + (grain(uv, 0.05) - 0.5) * 0.14 * detail(px, 0.04);
	float joint = max(seam(along, slab_size.x, joint_width, px), seam(uv.y, slab_size.y, joint_width, px));
	colour = mix(colour, joint_color, joint * 0.85);
	ALBEDO = colour * tint;
	ROUGHNESS = 0.88;
	SPECULAR = 0.25;
}
