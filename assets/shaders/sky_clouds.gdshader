shader_type sky;
// The sky every map uses: a colour that runs from the horizon up to the top of the sky, a
// sun with a soft halo, soft clouds lit from the sun's side, and stars for night themes.
// MapEnvironment fills the colours in from the map's MapTheme.
//
// Nothing here moves. A sky that uses TIME makes the engine redraw the sky's light map
// every frame, which is far too slow in a browser. Keep it still.

uniform vec3 top_color : source_color = vec3(0.2, 0.45, 0.9);
uniform vec3 horizon_color : source_color = vec3(0.7, 0.8, 0.9);
uniform vec3 ground_horizon_color : source_color = vec3(0.45, 0.42, 0.36);
uniform vec3 ground_bottom_color : source_color = vec3(0.2, 0.18, 0.15);
uniform vec3 cloud_color : source_color = vec3(1.0);
uniform vec3 cloud_shade : source_color = vec3(0.62, 0.68, 0.8);
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.35;
uniform float cloud_size = 1.0;
uniform float sun_halo : hint_range(0.0, 2.0) = 0.6;
uniform float star_amount : hint_range(0.0, 1.0) = 0.0;

// This is hash12 from "Hash without Sine" (MIT licence, see CREDITS.md).
float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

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

// Three layers of noise, written out so there is no loop.
float cloud_noise(vec2 p) {
	float n = value_noise(p) * 0.55;
	n += value_noise(p * 2.13 + vec2(11.7, 5.3)) * 0.3;
	n += value_noise(p * 4.31 + vec2(3.1, 27.9)) * 0.15;
	return n;
}

void sky() {
	float up = EYEDIR.y;
	vec3 above = mix(horizon_color, top_color, pow(clamp(up, 0.0, 1.0), 0.45));
	vec3 below = mix(ground_horizon_color, ground_bottom_color, pow(clamp(-up, 0.0, 1.0), 0.5));
	vec3 colour = mix(below, above, smoothstep(-0.03, 0.03, up));

	if (star_amount > 0.0 && up > 0.0) {
		// One star in some of the cells of a grid laid over the sky dome.
		vec2 grid = EYEDIR.xz / (up + 0.4) * 70.0;
		vec2 cell = floor(grid);
		float chance = hash21(cell);
		vec2 centre = vec2(hash21(cell + 7.1), hash21(cell + 13.7)) * 0.6 + 0.2;
		float dot_size = 0.06 + 0.1 * hash21(cell + 3.3);
		float star = 1.0 - smoothstep(0.0, dot_size, length(fract(grid) - centre));
		star *= step(1.0 - 0.35 * star_amount, chance) * smoothstep(0.02, 0.3, up);
		colour += vec3(0.9, 0.95, 1.0) * star * (0.6 + 0.8 * chance);
	}

	vec3 sun_colour = vec3(0.0);
	float toward_sun = 0.0;
	if (LIGHT0_ENABLED) {
		toward_sun = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
		float angle = acos(clamp(toward_sun, 0.0, 1.0));
		float disc = 1.0 - smoothstep(0.035, 0.045, angle);
		float halo = pow(toward_sun, 48.0 / max(sun_halo, 0.05)) * 0.55 * step(0.001, sun_halo);
		float wide = pow(toward_sun, 6.0) * 0.12 * sun_halo;
		sun_colour = LIGHT0_COLOR * (disc * 2.5 + halo + wide) * smoothstep(-0.06, 0.02, up);
	}
	colour += sun_colour;

	if (cloud_cover > 0.0 && up > 0.0) {
		// Lay the clouds on a flat sheet above the map. Dividing by the height squashes
		// them toward the horizon the way real clouds bunch up in the distance.
		vec2 sheet = EYEDIR.xz / (up + 0.14) * 1.6 / max(cloud_size, 0.05);
		float body = cloud_noise(sheet);
		vec2 sun_side = LIGHT0_ENABLED ? LIGHT0_DIRECTION.xz : vec2(0.5, 0.5);
		// The same noise a step toward the sun: thicker there means this point is in shade.
		float toward = cloud_noise(sheet + sun_side * 0.22);
		float edge = mix(0.78, 0.2, cloud_cover);
		float amount = smoothstep(edge, edge + 0.22, body);
		float lit = clamp(0.62 + (body - toward) * 3.2, 0.0, 1.0);
		vec3 cloud = mix(cloud_shade, cloud_color, lit);
		// Clouds near the sun catch its light.
		cloud += LIGHT0_COLOR * pow(toward_sun, 10.0) * 0.25 * (LIGHT0_ENABLED ? 1.0 : 0.0);
		// Fade into the horizon colour far away, so the sheet has no hard end.
		float far = smoothstep(0.0, 0.22, up);
		cloud = mix(horizon_color, cloud, 0.35 + 0.65 * far);
		colour = mix(colour, cloud, amount * smoothstep(0.0, 0.07, up) * 0.96);
	}

	COLOR = colour;
}
