shader_type spatial;
// Packed dirt: darker damp patches, scattered pebbles and a gritty grain up close.
#include "res://assets/shaders/surface_lib.gdshaderinc"

uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 base_color : source_color = vec3(0.45, 0.33, 0.22);
uniform vec3 dark_color : source_color = vec3(0.33, 0.24, 0.17);
uniform vec3 pebble_color : source_color = vec3(0.56, 0.5, 0.42);
uniform float pebble_gap = 0.34;

void fragment() {
	vec2 uv = surface_uv(world_position, world_normal);
	float px = pixel_size(uv);
	vec3 colour = mix(base_color, dark_color, smoothstep(0.3, 0.72, value_noise(uv / 2.6)));
	colour *= 1.0 + (grain(uv, 0.07) - 0.5) * 0.26 * detail(px, 0.05);
	// At most one pebble per grid cell, kept clear of the cell's edges so none is cut off.
	vec2 grid = uv / pebble_gap;
	vec2 cell = floor(grid);
	vec2 inside = fract(grid);
	vec2 centre = 0.3 + 0.4 * vec2(hash21(cell + 5.2), hash21(cell + 9.1));
	float radius = 0.09 + 0.15 * hash21(cell + 2.7);
	float soft = px / pebble_gap;
	float pebble = step(0.5, hash21(cell)) * (1.0 - smoothstep(radius - soft, radius + soft, length(inside - centre)));
	pebble *= detail(px, pebble_gap * 0.25);
	// Lighter toward one side, so a pebble reads as a round stone and not a dot.
	float lit = 0.8 + 0.35 * clamp((centre.y - inside.y) / radius * 0.5 + 0.5, 0.0, 1.0);
	colour = mix(colour, pebble_color * lit, pebble);
	ALBEDO = colour * tint;
	ROUGHNESS = 0.95;
	SPECULAR = 0.12;
}
