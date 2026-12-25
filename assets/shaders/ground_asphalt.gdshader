shader_type spatial;
// Road asphalt: dark with a fine stony grain, paler worn patches and darker tar patches.
// Road lines are separate strips a map lays on top.
#include "res://assets/shaders/surface_lib.gdshaderinc"

uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 base_color : source_color = vec3(0.23, 0.23, 0.25);
uniform vec3 worn_color : source_color = vec3(0.32, 0.32, 0.33);
uniform vec3 tar_color : source_color = vec3(0.15, 0.15, 0.17);

void fragment() {
	vec2 uv = surface_uv(world_position, world_normal);
	float px = pixel_size(uv);
	vec3 colour = mix(base_color, worn_color, smoothstep(0.4, 0.8, value_noise(uv / 3.5)));
	colour = mix(colour, tar_color, smoothstep(0.62, 0.7, value_noise(uv / 2.2 + 40.0)) * 0.6);
	colour *= 1.0 + (grain(uv, 0.045) - 0.5) * 0.36 * detail(px, 0.035);
	// A few pale stones in the mix.
	colour += vec3(0.07) * smoothstep(0.7, 0.82, grain(uv + 3.7, 0.1)) * detail(px, 0.07);
	ALBEDO = colour * tint;
	ROUGHNESS = 0.85;
	SPECULAR = 0.25;
}
