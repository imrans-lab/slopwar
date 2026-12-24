shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never;
// The hyperspace window: a swirling disc with a hot, ragged rim.

uniform float open = 1.0;
uniform float time = 0.0;
uniform vec3 deep : source_color = vec3(0.28, 0.08, 0.85);
uniform vec3 hot : source_color = vec3(0.85, 0.5, 1.0);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p) / max(open, 0.001);
	float a = atan(p.y, p.x);
	float ragged = 0.86 + 0.035 * sin(a * 7.0 + time * 9.0) + 0.03 * sin(a * 13.0 - time * 14.0);
	float rim = exp(-abs(r - ragged) * 26.0);
	float inside = 1.0 - smoothstep(ragged - 0.04, ragged + 0.02, r);
	// Every arm winds the same way and is bent a little, so it reads as a whirlpool.
	float wound = a + 3.4 * log(r + 0.12) + 0.35 * sin(r * 9.0 - time * 5.0);
	float arms = 0.5 + 0.5 * sin(wound * 3.0 - time * 8.0);
	float fine = pow(0.5 + 0.5 * sin(wound * 8.0 - time * 13.0 + r * 6.0), 2.0);
	vec3 swirl = mix(deep * 0.7, hot, arms * fine) * (0.35 + 0.9 * arms) + hot * 1.4 * exp(-r * 5.0);
	float halo = 0.22 * exp(-max(r - ragged, 0.0) * 9.0) * (1.0 - smoothstep(0.95, 1.12, r));
	ALBEDO = (hot * rim * 4.5 + swirl * inside + deep * halo) * step(0.004, open) * (1.0 - smoothstep(0.96, 1.0, length(p)));
}
