shader_type spatial;
render_mode unshaded, blend_mix, cull_back;
// A translucent body and a small white reflection read consistently under either renderer.

void fragment() {
	vec3 facing = normalize(NORMAL);
	vec3 key = normalize(vec3(-0.44, 0.55, 0.72));
	float lit = max(dot(facing, key), 0.0);
	float rim = pow(1.0 - max(dot(facing, normalize(VIEW)), 0.0), 2.6);
	float gleam = pow(lit, 27.0);
	vec3 water = mix(vec3(0.20, 0.47, 0.73), vec3(0.61, 0.82, 0.98), 0.66 * lit + 0.26 * rim);
	ALBEDO = mix(water, vec3(0.98, 0.99, 1.0), gleam * 0.92);
	ALPHA = min(0.9, 0.40 + 0.25 * rim + 0.12 * lit + 0.34 * gleam);
}
