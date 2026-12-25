shader_type spatial;
// Painted plaster: soft cloudy patches, faint sweeping trowel marks and a fine grain.
#include "res://assets/shaders/surface_lib.gdshaderinc"

uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 base_color : source_color = vec3(0.82, 0.75, 0.62);
uniform vec3 patch_color : source_color = vec3(0.7, 0.63, 0.52);

void fragment() {
	vec2 uv = surface_uv(world_position, world_normal);
	float px = pixel_size(uv);
	float clouds = value_noise(uv / 1.5) * 0.7 + value_noise(uv / 0.45 + 8.0) * 0.3;
	vec3 colour = mix(base_color, patch_color, smoothstep(0.35, 0.8, clouds) * 0.7);
	float sweeps = value_noise(vec2(uv.x * 1.1 + uv.y * 0.4, uv.y * 5.0));
	colour *= 1.0 + (sweeps - 0.5) * 0.1 * detail(px, 0.1);
	colour *= 1.0 + (grain(uv, 0.035) - 0.5) * 0.12 * detail(px, 0.03);
	ALBEDO = colour * tint;
	ROUGHNESS = 0.92;
	SPECULAR = 0.18;
}
