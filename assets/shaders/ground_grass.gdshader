shader_type spatial;
// Mown grass: wide patches of sunnier green, darker clumps and a fine blade speckle up close.
#include "res://assets/shaders/surface_lib.gdshaderinc"

uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 base_color : source_color = vec3(0.3, 0.52, 0.2);
uniform vec3 patch_color : source_color = vec3(0.46, 0.58, 0.22);
uniform vec3 clump_color : source_color = vec3(0.19, 0.4, 0.18);
uniform float patch_size = 6.0;
uniform float clump_size = 0.9;

void fragment() {
	vec2 uv = surface_uv(world_position, world_normal);
	float px = pixel_size(uv);
	float patches = value_noise(uv / patch_size);
	float clumps = value_noise(uv / clump_size + 31.7);
	float blades = grain(uv * vec2(1.6, 1.0), 0.11);
	vec3 colour = mix(base_color, patch_color, smoothstep(0.35, 0.75, patches));
	colour = mix(colour, clump_color, smoothstep(0.5, 0.78, clumps) * 0.75 * detail(px, clump_size * 0.5));
	colour *= 1.0 + (blades - 0.5) * 0.24 * detail(px, 0.08);
	ALBEDO = colour * tint;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
}
