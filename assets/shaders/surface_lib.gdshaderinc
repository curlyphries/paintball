// Shared by every ground_*.gdshader and surface_*.gdshader.
//
// The patterns are worked out from where a point is in the world, not from the mesh's own
// texture coordinates. So a box of any size shows bricks or planks at their true size with
// no stretching, and two boxes side by side line up.

varying vec3 world_position;
varying vec3 world_normal;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// A steady random number from 0 to 1 for a grid cell. No sin(), so it gives the same
// answer on every graphics card.
// This is hash12 from "Hash without Sine" (MIT licence, see CREDITS.md).
float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Soft blotchy noise from 0 to 1. One call costs four hashes.
float value_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(cell);
	float b = hash21(cell + vec2(1.0, 0.0));
	float c = hash21(cell + vec2(0.0, 1.0));
	float d = hash21(cell + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// Fine grain from 0 to 1: two layers of noise, the second turned, so the grid the noise is
// built on does not show as little squares up close. `size` is the grain's size in metres.
float grain(vec2 uv, float size) {
	vec2 p = uv / size;
	vec2 turned = vec2(p.x * 0.8 - p.y * 0.6, p.x * 0.6 + p.y * 0.8) * 1.9 + 7.3;
	return value_noise(p) * 0.6 + value_noise(turned) * 0.4;
}

// Flat coordinates in metres for a point on a surface. Floors, roofs and gentle slopes
// use the ground plan. Walls use the distance along the wall and the height, whichever
// way the wall is turned.
vec2 surface_uv(vec3 position, vec3 normal) {
	if (abs(normal.y) > 0.7) {
		return position.xz;
	}
	vec2 along = normalize(vec2(-normal.z, normal.x));
	return vec2(dot(position.xz, along), position.y);
}

// The world direction that surface_uv's first coordinate runs along.
vec3 surface_tangent(vec3 normal) {
	if (abs(normal.y) > 0.7) {
		return vec3(1.0, 0.0, 0.0);
	}
	return normalize(vec3(-normal.z, 0.0, normal.x));
}

// How many metres of surface one screen pixel covers here.
float pixel_size(vec2 uv) {
	vec2 spread = fwidth(uv);
	return max(spread.x, spread.y);
}

// 1 while a detail `size` metres across is big enough on screen to draw cleanly, falling
// to 0 as it shrinks under a couple of pixels. Fading fine detail out with distance is
// what stops far ground from shimmering.
float detail(float px, float size) {
	return 1.0 - smoothstep(0.25, 0.6, px / size);
}

// How much of this pixel a line covers. The lines are `width` metres wide and repeat
// every `period` metres along `coord`. A line thinner than a pixel fades and never flickers.
float seam(float coord, float period, float width, float px) {
	float distance_to_line = abs(fract(coord / period + 0.5) - 0.5) * period;
	float drawn = max(width, px);
	float cover = 1.0 - smoothstep(drawn * 0.5 - px * 0.5, drawn * 0.5 + px * 0.5, distance_to_line);
	return cover * min(1.0, width / drawn) * detail(px, period * 0.5);
}
