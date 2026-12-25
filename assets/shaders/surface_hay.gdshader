shader_type spatial;
// Stacked hay bales: straw strands lying sideways, soft shadowed joins between bales.
#include "res://assets/shaders/surface_lib.gdshaderinc"

uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 straw_color : source_color = vec3(0.8, 0.65, 0.28);
uniform vec3 dark_color : source_color = vec3(0.56, 0.42, 0.16);
uniform vec3 light_color : source_color = vec3(0.93, 0.83, 0.5);
uniform vec2 bale_size = vec2(1.1, 0.5);

void fragment() {
	vec2 uv = surface_uv(world_position, world_normal);
	float px = pixel_size(uv);
	float row = floor(uv.y / bale_size.y);
	float along = uv.x + 0.5 * bale_size.x * mod(row, 2.0);
	float bale = hash21(vec2(floor(along / bale_size.x), row));
	// Noise stretched sideways makes strands.
	float strands = value_noise(vec2(along * 3.0 + bale * 30.0, uv.y * 42.0));
	float wisps = value_noise(vec2(along * 9.0, uv.y * 95.0 + bale * 60.0));
	float near = detail(px, 0.03);
	vec3 colour = mix(dark_color, straw_color, mix(0.6, strands, near));
	colour = mix(colour, light_color, smoothstep(0.62, 0.9, wisps) * 0.7 * detail(px, 0.012));
	colour *= 0.9 + 0.2 * value_noise(uv / 0.6 + 2.0);
	colour *= 1.0 + (bale - 0.5) * 0.14 * detail(px, 0.25);
	float join = max(seam(along, bale_size.x, 0.05, px), seam(uv.y, bale_size.y, 0.05, px));
	colour = mix(colour, dark_color * 0.55, join * 0.8);
	ALBEDO = colour * tint;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
