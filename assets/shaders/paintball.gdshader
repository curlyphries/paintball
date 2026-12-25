shader_type spatial;
render_mode unshaded;
// A paintball in flight: a round, white-hot nose with a tail stretched back along its path.
// The mesh is a sphere one unit across with its nose at -Z. INSTANCE_CUSTOM.r is the tail
// length in ball widths. COLOR is the paint colour.

varying float nose;

void vertex() {
	nose = 1.0 - smoothstep(-0.5, 0.35, VERTEX.z);
	if (VERTEX.z > 0.0) {
		VERTEX.z *= 1.0 + 2.0 * INSTANCE_CUSTOM.r;
	}
}

void fragment() {
	ALBEDO = mix(COLOR.rgb, vec3(1.0), 0.6 * nose);
}
