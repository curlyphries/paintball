shader_type spatial;
render_mode unshaded;
// One paint splat on a flat quad: a wobbly blob in the paint colour with a paler band, a
// darker rim and a pale glint, so it shows on dark walls and on light ones. Unshaded, so
// paint in shadow keeps its colour.
// COLOR is the paint colour. COLOR.a is a random number per splat that picks its shape.

// INSTANCE_CUSTOM is how much of the square has something under it, as shares of half its
// width: x and y are how far the paint reaches along -X and +X, z and w along -Z and +Z.
// All ones shows the whole splat. Less cuts it off at the edge of what it landed on, so a
// splat on a thin post is a strip of paint and not a square hanging in the air.

varying vec4 shown;
varying vec2 spot;

void vertex() {
	shown = INSTANCE_CUSTOM;
	spot = VERTEX.xz * 2.0;
}

void fragment() {
	vec2 point = UV * 2.0 - 1.0;
	float reach = length(point);
	// How much of the shape one pixel covers. A mark that is small or far off has its band
	// and its rim melt into each other, or they would flicker as you walk past.
	float pixel = fwidth(reach);
	if (spot.x < -shown.x || spot.x > shown.y || spot.y < -shown.z || spot.y > shown.w) {
		discard;
	}
	vec3 paint = COLOR.rgb;
	vec3 pale = mix(paint, vec3(1.0), 0.7);
	float angle = atan(point.y, point.x);
	float seed = COLOR.a * 6.2832;
	float edge = 0.8
			+ 0.08 * sin(angle * 5.0 + seed)
			+ 0.06 * sin(angle * 8.0 + seed * 2.3)
			+ 0.03 * sin(angle * 13.0 + seed * 5.1);
	if (reach > edge) {
		discard;
	}
	float band = smoothstep(edge - 0.21 - pixel, edge - 0.15 + pixel, reach);
	float outline = smoothstep(edge - 0.07 - pixel, edge - 0.05 + pixel, reach);
	float shine = 1.0 - smoothstep(0.07, 0.15, length(point - vec2(-0.2, -0.24)));
	vec3 colour = mix(paint, pale, max(band, shine));
	ALBEDO = mix(colour, paint * 0.2, outline);
}
