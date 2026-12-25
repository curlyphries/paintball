shader_type spatial;
// Paints a body in its team colour. The model's orange turns into the team colour, its dark
// parts take a deep shade of it, and anything within arm's reach of the camera dissolves so
// a teammate standing in front of you is never a wall across the view.

uniform sampler2D colormap : source_color, filter_nearest, repeat_disable;
uniform vec3 team_color : source_color = vec3(0.9, 0.28, 0.3);
// How much of the team colour the dark parts (legs, head, hands) take.
uniform float dark_tint : hint_range(0.0, 1.0) = 0.75;
// Self-lit share of the colour, so a body in shade still shows its team.
uniform float glow : hint_range(0.0, 1.0) = 0.6;
// Metres from the camera: gone inside fade_near, solid beyond fade_far.
// The torso's shoulders, from this height up in the torso mesh's own units, are painted a
// pale tint of the team colour: a light collar between the dark head and the coloured
// chest, which no crate or wall has. No other part of the model reaches this high in its
// own units, so only the torso gets it.
uniform float collar_from = 0.5;
uniform float collar_pale : hint_range(0.0, 1.0) = 0.45;
uniform float fade_near = 1.0;
uniform float fade_far = 1.5;

const mat4 DITHER = mat4(
	vec4(0.0, 8.0, 2.0, 10.0),
	vec4(12.0, 4.0, 14.0, 6.0),
	vec4(3.0, 11.0, 1.0, 9.0),
	vec4(15.0, 7.0, 13.0, 5.0)
);

varying float part_height;

void vertex() {
	part_height = VERTEX.y;
}

void fragment() {
	float solid = smoothstep(fade_near, fade_far, length(VERTEX));
	if (solid < 1.0) {
		ivec2 cell = ivec2(FRAGCOORD.xy) & ivec2(3);
		if (solid < (DITHER[cell.x][cell.y] + 0.5) / 16.0) {
			discard;
		}
	}
	vec3 base = texture(colormap, UV).rgb;
	float high = max(max(base.r, base.g), base.b);
	float low = min(min(base.r, base.g), base.b);
	float painted = smoothstep(0.3, 0.5, (high - low) / max(high, 0.001));
	vec3 bright = team_color * pow(high, 1.5);
	vec3 deep = mix(base, team_color * 0.22, dark_tint);
	vec3 colour = mix(deep, bright, painted);
	float collar = smoothstep(collar_from, collar_from + 0.01, part_height);
	colour = mix(colour, mix(team_color, vec3(1.0), collar_pale), collar);
	ALBEDO = colour;
	EMISSION = colour * glow;
	ROUGHNESS = 0.8;
}
