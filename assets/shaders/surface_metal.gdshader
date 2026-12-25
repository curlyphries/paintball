shader_type spatial;
// Corrugated metal sheet: rounded ridges that catch the sun, joins where sheets overlap
// and patches of rust.
#include "res://assets/shaders/surface_lib.gdshaderinc"

uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 metal_color : source_color = vec3(0.58, 0.63, 0.67);
uniform vec3 rust_color : source_color = vec3(0.5, 0.29, 0.17);
uniform float ridge_gap = 0.15;
uniform vec2 sheet_size = vec2(1.05, 2.4);
uniform float rust_amount : hint_range(0.0, 1.0) = 0.35;

void fragment() {
	vec2 uv = surface_uv(world_position, world_normal);
	float px = pixel_size(uv);
	float near = detail(px, ridge_gap * 0.5);
	float turn = uv.x / ridge_gap * 6.2832;
	// Lean the surface's facing left and right across each ridge. The sun then lights
	// one side of every ridge, which is what makes the sheet look folded.
	vec3 facing = normalize(world_normal);
	vec3 bent = normalize(facing + surface_tangent(facing) * cos(turn) * 0.6 * near);
	NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz);
	vec3 colour = metal_color * (0.93 + 0.07 * sin(turn) * near);
	float sheet = hash21(vec2(floor(uv.x / sheet_size.x), floor(uv.y / sheet_size.y)));
	colour *= 1.0 + (sheet - 0.5) * 0.1 * detail(px, 0.5);
	float rust = value_noise(uv / 0.8) * 0.6 + value_noise(uv / 0.22 + 14.0) * 0.4;
	float rusty = smoothstep(1.0 - rust_amount * 0.75, 1.02 - rust_amount * 0.45, rust);
	colour = mix(colour, rust_color, rusty * 0.85);
	float join = max(seam(uv.x, sheet_size.x, 0.014, px), seam(uv.y, sheet_size.y, 0.02, px));
	colour = mix(colour, colour * 0.45, join);
	ALBEDO = colour * tint;
	METALLIC = 0.35 * (1.0 - rusty);
	ROUGHNESS = mix(0.42, 0.9, rusty);
	SPECULAR = 0.5;
}
